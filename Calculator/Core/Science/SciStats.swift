import Foundation

enum SciRegression: String, CaseIterable, Sendable {
    case linear = "a + bx", quadratic = "a + bx + cx²", logarithmic = "a + b ln(x)"
    case exponential = "a·e^(bx)", geometric = "a·bˣ", power = "a·xᵇ", inverse = "a + b/x"
    var title: String {
        switch self {
        case .linear: "线性"; case .quadratic: "二次"; case .logarithmic: "对数"
        case .exponential: "自然指数"; case .geometric: "指数"; case .power: "幂"; case .inverse: "倒数"
        }
    }
    func equation(_ international: Bool) -> String {
        if !international {
            if self == .linear { return "ax + b" }
            if self == .quadratic { return "ax² + bx + c" }
        }
        return rawValue
    }
    struct Fit {
        let model: SciRegression, intercept: Double, slope: Double, c: Double?, correlation: Double?
        func predict(_ x: Double) throws -> Double {
            let a = intercept, b = slope
            let y: Double = switch model {
            case .linear: a+b*x
            case .quadratic: a+x*(b+x*(c ?? 0))
            case .logarithmic: a+b*log(x)
            case .exponential: a*exp(b*x)
            case .geometric: a*pow(b,x)
            case .power: a*pow(x,b)
            case .inverse: a+b/x
            }
            guard y.isFinite else { throw CalcWoe(say:"这个 x 无法用来预测。") }
            return y
        }
        func estimate(_ y: Double) throws -> [Double] {
            let a = intercept, b = slope
            if let c, c != 0 {
                let roots = try SciPolynomial([c,b,a-y]).roots().filter { $0.im == 0 }.map(\.re)
                guard !roots.isEmpty else { throw CalcWoe(say:"给定 y 找不到对应的实数 x。") }
                // 按正、负根号分支编号。内部 c 是二次项系数，二次项为正时
                // 第一根较大，不能直接沿用多项式求解器的升序。
                return c > 0 ? Array(roots.reversed()) : roots
            }
            // 常数回归没有唯一的反解。倒数回归的 b / (y - a) 在 b 为零时会误给 x=0。
            guard model == .geometric ? b != 1 : b != 0 else { throw CalcWoe(say:"给定 y 无法反求 x。") }
            let x: Double = switch model {
            case .linear, .quadratic: (y-a)/b
            case .logarithmic: exp((y-a)/b)
            case .exponential: log(y/a)/b
            case .geometric: log(y/a)/log(b)
            case .power: exp(log(y/a)/b)
            case .inverse: b/(y-a)
            }
            guard x.isFinite else { throw CalcWoe(say:"给定 y 无法反求 x。") }
            return [x]
        }
    }
}

private enum SciStatisticOperand {
    private static let functionNames = (CalcCall.allCases.map(\.rawValue) + ["sqrt","√","d/dx","arcsin","arccos","arctan"])
        .map { $0.lowercased() }.sorted { $0.count > $1.count }
    private static let ordinary = (functionNames + ["npr","ncr"]).map { $0+"(" }

    // 先读完整的函数名，避免把 sqrt 的 t、exp 的 p 或 nPr 的 r 拆成统计命令。
    static func ordinaryCall(at source: Substring) -> Int? {
        guard source.first?.isLetter == true else { return nil }
        let prefix = source.prefix(ordinary[0].count).lowercased()
        return ordinary.first(where:{ prefix.hasPrefix($0) }).map { $0.count-1 }
    }

    // t 与乘方同级，先于负号。回归估计在负号之后，两者都先于省略乘号的乘法。
    static func start(in before: String, signed: Bool) -> String.Index? {
        var left = before[...]
        while true {
            while let c = left.last, "!%²³°".contains(c) { left.removeLast() }
            if left.last == ")" {
                var depth = 0
                repeat {
                    guard let c = left.popLast() else { return nil }
                    if c == ")" { depth += 1 }
                    if c == "(" { depth -= 1 }
                } while depth > 0
                // 函数名按最长匹配，asin(…) 不可拆成 a × sin(…)。
                if let name = Self.functionNames.first(where:{ name in
                    // F(…) 中大写的 F 是寄存器，与小写的 f(…) 不同。
                    name.count == 1 ? left.hasSuffix(name) : left.suffix(name.count).lowercased() == name
                }) { left.removeLast(name.count) }
            } else if let match = left.range(of:#"(?:[0-9.]+(?:[eE][+−-]?[0-9]+)?|[Aa][Nn][Ss]|pi|[πeA-Fxyz])$"#,options:.regularExpression) {
                left = left[..<match.lowerBound]
            } else { return nil }

            while let sign = left.last, "+−-".contains(sign) {
                if !signed && left.dropLast().last != "^" { break }
                if let prior = left.dropLast().last, !"(,+−-×*/÷^".contains(prior) { break }
                left.removeLast()
            }
            guard left.last == "^" else { return left.endIndex }
            left.removeLast()
        }
    }
}

extension SciRegression.Fit {
    static let estimates = ["ŷ","x̂₁","x̂₂","x̂"]

    func applyingEstimates(_ formula: String, standalone: [String:Double], env: SciEnvironment) throws -> String {
        guard formula.contains("ŷ") || formula.contains("x̂") else { return formula }
        let compact = formula.filter { !$0.isWhitespace }
        var source = compact[...], output = ""
        while let mark = source.firstIndex(where:{ $0 == "ŷ" || $0 == "x̂" }) {
            output += source[..<mark]
            source = source[mark...]
            guard let symbol = Self.estimates.first(where:{ source.hasPrefix($0) }) else {
                throw CalcWoe(say:"算式中有当前数据不能得到的统计量。")
            }
            source.removeFirst(symbol.count)
            if symbol == "x̂₁" || symbol == "x̂₂", model != .quadratic {
                throw CalcWoe(say:"算式中有当前数据不能得到的统计量。")
            }
            let result: Double
            if let start = SciStatisticOperand.start(in:output,signed:true) {
                let x = try env.value(String(output[start...])).d
                output.removeSubrange(start...)
                if symbol == "ŷ" { result = try predict(x) }
                else {
                    let roots = try estimate(x), i = symbol == "x̂₂" ? 1 : 0
                    guard roots.indices.contains(i) else { throw CalcWoe(say:"给定 y 找不到对应的实数 x。") }
                    result = roots[i]
                }
            } else if let value = standalone[symbol == "x̂" && model == .quadratic ? "x̂₁" : symbol] {
                // 保留旧算式中单独用 [ŷ] 引用预测栏数值的用法。
                result = value
            } else { throw CalcWoe(say:"「\(symbol)」前面少了一个数。") }
            output += "("+String(result)+")"
        }
        return output + source
    }
}

// 第 84–85 页。P、R 分别直接算左右尾，避免在远尾做 1 减去接近 1 的数。
enum SciNormal: String, CaseIterable {
    case lower = "P", middle = "Q", upper = "R"
    static let keys = ["t"] + allCases.map { $0.rawValue+"(" }

    func probability(_ t: Double) -> Double {
        switch self {
        case .lower: erfc(-t/sqrt(2))/2
        case .middle: erf(t/sqrt(2))/2
        case .upper: erfc(t/sqrt(2))/2
        }
    }
}

extension SciStats {
    func standardized(_ x: Double) throws -> Double {
        guard variance > 0 else { throw CalcWoe(say:"总体标准差为 0，无法标准化。") }
        return (x-mean)/sqrt(variance)
    }

    // 只在单变量统计的算式内处理正态函数。每个函数的实参仍由普通计算器解析，
    // 这样 P(Ans)、P(2t)、Q(1+R(0)) 和普通函数可共用同一份角度、变量和 Ans。
    func applyingNormal(_ formula: String, standalone: Double?, env: SciEnvironment) throws -> String {
        guard formula.contains(where:{ "t𝑡pPqQrR".contains($0) }) else { return formula }
        var stack = [(String,SciNormal?)](), part = ""
        func close() throws {
            guard let (left,call) = stack.popLast() else { throw CalcWoe(say:"多了一个右括号。") }
            if let call {
                let t = try env.value(part).d
                part = left+"("+String(call.probability(t))+")"
            } else { part = left+"("+part+")" }
        }
        let compact = formula.filter { !$0.isWhitespace }
        var source = compact[...]
        while let first = source.first {
            var call: SciNormal?
            if source.dropFirst().first == "(", let f = SciNormal(rawValue:first.uppercased()) {
                call = f; source.removeFirst()
            } else if let n = SciStatisticOperand.ordinaryCall(at:source) {
                part += source.prefix(n); source.removeFirst(n)
            }
            let c = source.removeFirst()
            switch c {
            case "(":
                guard stack.count < 64 else { throw CalcWoe(say:"算式太长或嵌套太多。") }
                stack.append((part,call)); part = ""
            case ")": try close()
            case "t","𝑡":
                let t: Double
                if let start = SciStatisticOperand.start(in:part,signed:false) {
                    t = try standardized(env.value(String(part[start...])).d)
                    part.removeSubrange(start...)
                } else if let standalone { t = standalone }
                else { throw CalcWoe(say:"「t」前面少了一个数。") }
                part += "("+String(t)+")"
            default: part.append(c)
            }
        }
        while !stack.isEmpty { try close() }
        return part
    }
}

struct SciStats {
    let x: [Double], freq: [Double], n: Int
    private let sorted: [(x:Double, f:Int)]
    let mean: Double, variance: Double
    var sampleVariance: Double? { n > 1 ? variance*Double(n)/Double(n-1) : nil }
    init(_ x: [Double], frequencies: [Double] = []) throws {
        let freq = frequencies.isEmpty ? Array(repeating:1.0,count:x.count) : frequencies
        guard !x.isEmpty, x.count == freq.count, x.count <= 160, x.allSatisfy(\.isFinite) else { throw CalcWoe(say:"每个 x 都要有对应的数据。") }
        guard freq.allSatisfy({ $0 == $0.rounded() && $0 >= 0 && $0 <= 1e9 }), freq.contains(where: { $0 > 0 }) else {
            throw CalcWoe(say:"频数要填非负整数，不能全部是 0。")
        }
        self.x = x; self.freq = freq
        let size = freq.reduce(0,+)
        n = Int(size)
        let order = x.indices.filter { freq[$0] > 0 }.sorted { x[$0] < x[$1] }
        sorted = order.map { (x[$0],Int(freq[$0])) }
        // 零频行不参与运算。先做幂再乘零可能将极端样本变为 NaN。
        let center = Self.average(x,freq,size)
        mean = center
        variance = Self.total(freq) { (x[$0]-center)*(x[$0]-center) } / size
        guard variance.isFinite else { throw CalcWoe(say:"数值过大，请换个单位再计算。") }
    }
    // Neumaier 补偿求和，保留大数相消前后的小项。常数列直接采用原值，方差严格为零。
    private static func total(_ freq: [Double],_ item: (Int) -> Double) -> Double {
        var sum = 0.0, correction = 0.0
        for i in freq.indices where freq[i] > 0 {
            let v = item(i)*freq[i], next = sum+v
            correction += abs(sum) >= abs(v) ? (sum-next)+v : (v-next)+sum
            sum = next
        }
        return sum+correction
    }
    private static func average(_ data: [Double],_ freq: [Double],_ n: Double) -> Double {
        if let i = freq.firstIndex(where:{ $0 > 0 }),
           freq.indices.allSatisfy({ freq[$0] == 0 || data[$0] == data[i] }) { return data[i] }
        return total(freq) { data[$0] } / n
    }
    func weighted(_ item: (Int) -> Double) -> Double { Self.total(freq,item) }
    func moment(_ power: Double) -> Double { weighted { pow(x[$0],power) } }
    func at(_ k: Int) -> Double {
        var i = k
        for pair in sorted { i -= pair.f; if i < 0 { return pair.x } }
        return sorted.last!.x
    }
    private func middle(_ start: Int,_ count: Int) -> Double { (at(start+(count-1)/2)+at(start+count/2))/2 }
    var median: Double { middle(0,n) }
    var q1: Double { n == 1 ? median : middle(0,n/2) }
    var q3: Double { n == 1 ? median : middle((n+1)/2,n/2) }

    func fit(_ y: [Double], _ model: SciRegression) throws -> SciRegression.Fit {
        guard y.count == x.count else { throw CalcWoe(say:"x 和 y 要一一对应。") }
        let valid = freq.indices.filter { freq[$0] > 0 }
        let err = CalcWoe(say:"有效数据不足，无法确定回归系数。")
        let logY = [.exponential,.geometric,.power].contains(model)
        let logX = [.logarithmic,.power].contains(model)
        if logX && valid.contains(where:{ x[$0] <= 0 }) || logY && valid.contains(where:{ y[$0] <= 0 }) {
            throw CalcWoe(say:"要取对数的数据必须大于 0。")
        }
        if model == .inverse, valid.contains(where: { x[$0] == 0 }) { throw CalcWoe(say:"倒数回归的 x 不能为 0。") }
        let u = x.map { logX ? log($0) : model == .inverse ? 1/$0 : $0 }
        let v = y.map { logY ? log($0) : $0 }
        func sum(_ f: (Int)->Double) -> Double { weighted(f) }
        let un = Self.average(u,freq,Double(n)), vn = Self.average(v,freq,Double(n))
        let dx = u.map { $0-un }, dy = v.map { $0-vn }
        let xx = sum { dx[$0]*dx[$0] }, xy = sum { dx[$0]*dy[$0] }, yy = sum { dy[$0]*dy[$0] }
        guard xx > 0, Set(valid.map { u[$0] }).count >= (model == .quadratic ? 3 : 2) else { throw err }
        if model == .quadratic {
            let second = dx.map { $0*$0 - xx/Double(n) }
            let xz = sum { dx[$0]*second[$0] }, zz = sum { second[$0]*second[$0] }, zy = sum { second[$0]*dy[$0] }
            let det = xx*zz-xz*xz
            guard det > 0 else { throw err }
            let d = (xy*zz-zy*xz)/det, c = (xx*zy-xz*xy)/det
            let b = d-2*c*un, a = vn-un*d+c*(un*un-xx/Double(n))
            guard a.isFinite, b.isFinite, c.isFinite else { throw err }
            return .init(model:model, intercept:a, slope:b, c:c, correlation:nil)
        }
        let k = xy/xx, l = vn-un*k
        let a = logY ? exp(l) : l, b = model == .geometric ? exp(k) : k
        guard a.isFinite, b.isFinite else { throw err }
        return .init(model:model, intercept:a, slope:b, c:nil,
                     correlation:yy == 0 ? nil : max(-1,min(1,xy/sqrt(xx)/sqrt(yy))))
    }
}
