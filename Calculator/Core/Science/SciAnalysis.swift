import Foundation

/// 只在用完一轮迭代且还可以继续时抛出。试值未必是解，不可写入 Ans。
struct SciSolverPause: Error, Sendable {
    static let limit = 80
    let candidate: Double
}

/// 每次计算拿一份输入时的角度单位、变量和上次结果。试值不改动用户的 x 和 Ans。
struct SciEnvironment: Sendable {
    var angle = CalcAngle.degree
    var memory = CalcMemory()
    var ans: CalcValue?
    func value(_ s: String, slips: [CalcValue] = []) throws -> CalcValue {
        try Calc.value(Calculator.parse(s,angle:angle,slips:slips), angle:angle, ans:ans, memory:memory)
    }
    func function(_ s: String, variable: String = "x") throws -> SciFunction {
        try SciFunction(row: Calculator.parse(s,angle:angle), variable:variable, env:self)
    }
    func table(_ f: String, _ g: String, _ start: Double, _ end: Double, _ step: Double) throws -> [[CalcValue?]] {
        let functions = try [f,g].prefix(g.isEmpty ? 1 : 2).map { try function($0) }
        return try table(functions,from:.scalar(start),through:.scalar(end),by:.scalar(step))
    }

    // 先按原始分数确定整步数，再从起点逐行计算。−0.3 + 3 × 0.1 应落在零点，
    // 直接以 Double 递推会把 1/x 的奇点变成有限值，也会破坏奇分母指数的定义域。
    func table(_ functions: [SciFunction], from start: CalcValue, through end: CalcValue, by step: CalcValue) throws -> [[CalcValue?]] {
        let invalid = CalcWoe(say:"步长不能是 0，方向要从起点指向终点。")
        guard step.d != 0 else { throw invalid }
        let limit = functions.count == 1 ? 45 : 30
        let tooMany = CalcWoe(say:"最多列 \(limit) 行，请增大步长。")
        let last: Int, reachesEnd: Bool
        if start.exact != nil, end.exact != nil, step.exact != nil,
           let count = try end.plus(start.negated).over(step).exact?.ratio {
            guard count.n >= 0 else { throw invalid }
            let steps = count.n / count.d
            guard steps < Int128(limit) else { throw tooMany }
            last = Int(steps)
            reachesEnd = count.d == 1
        } else {
            // 超越函数等近似输入仅对接近整数的末步容许浮点误差。
            let count = (end.d-start.d)/step.d
            guard count >= 0, count.isFinite, start.d == end.d || start.d + step.d != start.d else { throw invalid }
            let tolerance = max(1,count)*1e-13
            let steps = floor(count+tolerance)
            guard steps < Double(limit) else { throw tooMany }
            last = Int(steps)
            reachesEnd = abs(count-steps) <= tolerance
        }
        var rows = [[CalcValue?]]()
        for i in 0...last {
            let x: CalcValue
            if i == 0 { x = start }
            else if i == last && reachesEnd { x = end }
            else { x = try start.plus(step.times(.scalar(Double(i)))) }
            var row: [CalcValue?] = [x]
            for fun in functions { row.append(try? fun.value(x)) }
            rows.append(row)
        }
        for j in functions.indices where !rows.contains(where: { $0[j+1] != nil }) {
            _ = try functions[j].value(start)
        }
        return rows
    }

    /// 带初值的数值求解，收敛时同时检查步长和两边的差，拒绝极点或仅趋近于零的渐近线。
    func solve(_ text: String, guess: Double, variable: String = "x") throws -> Double {
        let parts = text.replacingOccurrences(of:"＝",with:"=").components(separatedBy:"=")
        guard parts.count <= 2 else { throw CalcWoe(say:"一个方程最多一个等号。") }
        let lhs = try function(parts[0], variable:variable)
        let rhs = try function(parts.count == 2 ? parts[1] : "0", variable:variable)
        func residual(_ x: Double) throws -> Double {
            let d = try lhs.value(x).d - rhs.value(x).d
            guard d.isFinite else { throw CalcWoe(say:"试值超出范围。") }
            return d
        }
        let stalled = CalcWoe(say:"未找到实根，请换一个初值或检查方程。")
        var x = guess, y = try residual(guess)
        for _ in 0..<SciSolverPause.limit {
            try CalcRoom.check()
            if y == 0 { return x }
            let h = 5e-6 * max(1,abs(x))
            let plus = try? residual(x+h), minus = try? residual(x-h)
            let slope = ((plus ?? y) - (minus ?? y)) / (plus != nil && minus != nil ? 2*h : h)
            guard slope.isFinite else { throw stalled }
            if slope == 0 {
                guard let p = plus, p != y else { throw stalled }
                x += h; y = p; continue
            }
            var delta = y/slope, accepted = false
            for _ in 0..<28 {
                let candidate = x-delta
                if candidate.isFinite, let v = try? residual(candidate) {
                    if v == 0 || (abs(delta) <= 1e-11 * max(1,abs(candidate)) && abs(v) <= 1e-10) { return candidate }
                    if abs(v) < abs(y) { x = candidate; y = v; accepted = true; break }
                }
                delta /= 2
            }
            if !accepted { throw stalled }
        }
        if y == 0 { return x }
        throw SciSolverPause(candidate:x)
    }
}

struct SciFunction: Sendable {
    let row: CalcRow, variable: String, env: SciEnvironment
    func value(_ x: Double) throws -> CalcValue { try value(.scalar(x)) }
    func value(_ x: CalcValue) throws -> CalcValue {
        var mem = env.memory
        mem.values[variable] = x
        return try Calc.value(row, angle:env.angle, ans:env.ans, memory:mem)
    }
    func sum(_ lo: Double, _ hi: Double, product: Bool = false) throws -> CalcValue {
        guard lo == lo.rounded(), hi == hi.rounded(), abs(lo) <= 1e10, abs(hi) <= 1e10,
              lo <= hi, hi-lo < 10_000 else { throw CalcWoe(say:"上下限要取整数，从小到大，最多 10,000 项。") }
        var s = CalcValue(product ? .one : .zero)
        for x in Int(lo)...Int(hi) {
            try CalcRoom.check()
            let f = try value(Double(x))
            s = try product ? s.times(f) : s.plus(f)
        }
        return s
    }

    func derivative(_ x: Double, tolerance: Double = 1e-16) throws -> Double {
        guard tolerance.isFinite, tolerance >= 1e-22 else { throw CalcWoe(say:"请检查函数参数。") }
        let y = try value(x).d
        var h = 0.001 * max(1,abs(x)), previous: Double?
        for _ in 0..<12 {
            let l = try value(x-h).d, r = try value(x+h).d
            let m = (r-l)/(2*h)
            if let old = previous,
               abs(m-old) < min(1e-7,max(1e-8,sqrt(tolerance))) * max(1,abs(m)),
               abs(r-y - (y-l))/h < 0.005 * max(1,abs(m)) {
                let d = m + (m-old)/3
                guard d.isFinite else { break }
                return d
            }
            previous = m; h /= 2
        }
        throw CalcWoe(say: "这里求不出稳定的导数，请检查函数和取值点。")
    }

    func integral(_ lo: Double, _ hi: Double, tolerance: Double = 1e-10) throws -> Double {
        try CWQuadrature.integrate(self,from:lo,to:hi,tolerance:tolerance)
    }
}
