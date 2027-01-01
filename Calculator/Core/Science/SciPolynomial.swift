import Foundation

/// 以实数系数求 2–4 次多项式的根。先将每个单调区间里的实根隔离出来，保留重数。
/// 这样的实根直接供不等式使用，不依赖「把复根几位小数抹掉」来猜根的个数。
struct SciPolynomial {
    private let a: [Double]
    // 在找重根和计算近消去的极值时保留系数录入时的十进制低位。
    private var precise: [Decimal]?
    init(values: [CalcValue]) throws {
        try self.init(values.map(\.d))
        let original = values.compactMap(\.decimalCoefficient)
        precise = original.count == a.count ? original : nil
    }
    init(_ a: [Double]) throws {
        guard (3...5).contains(a.count), a[0] != 0, a.allSatisfy(\.isFinite) else {
            throw CalcWoe(say: "请填 2 到 4 次式，最高次的系数不能为 0。")
        }
        self.a = a
        let d = a.compactMap { Decimal(string:String($0)) }
        precise = d.count == a.count ? d : nil
    }
    private static func asDouble(_ x: Decimal) -> Double { NSDecimalNumber(decimal:x).doubleValue }
    private static func quadratic(_ a: [Double], precise: [Decimal]? = nil) -> [SciComplex] {
        let b = a[1] / a[0], c = a[2] / a[0], h = -b / 2
        var det = h*h - c, scale = max(h*h,abs(c))
        if let p = precise, abs(det) < 1e-6*scale, p[0] != 0 {
            let b2 = p[1]*p[1], ac = 4*p[0]*p[2], divisor = 4*p[0]*p[0]
            if divisor != 0 && !divisor.isNaN {
                let difference = asDouble((b2-ac)/divisor)
                if difference.isFinite {
                    det = abs(difference) < 1e-31*scale ? 0 : difference
                    scale = 0
                }
            }
        }
        // 归一化可能让完全平方差一个浮点尾数。重根必须返回两个完全相同的值，
        // 否则不等式会多出一个区间，三、四次的导数也会多出极值点。
        if abs(det) <= 8 * Double.ulpOfOne * scale {
            return [.init(h),.init(h)]
        }
        if det < 0 {
            let y = sqrt(-det)
            return [.init(h, y), .init(h,-y)]
        }
        // 先算两个同号数的和，另一个根由根的积得到。
        let first = h + (h < 0 ? -1 : 1) * sqrt(det)
        return [.init(first), .init(first == 0 ? 0 : c / first)]
    }
    // 二分过程中须保留正负号。仅在已知导数为零的点，才按横坐标误差的平方判断重根。
    private static func value(_ a: [Double], _ x: Double, _ p: [Decimal]?, stationary: Bool = false) -> Double {
        let y = a.reduce(0.0) { $1.addingProduct($0,x) }
        let size = a.reduce(0.0) { $0 * abs(x) + abs($1) }
        guard abs(y) <= 1e-7*size else { return y }
        if let p, let point = Decimal(string:String(x)) {
            let v = asDouble(p.reduce(Decimal.zero) { $0*point+$1 })
            if v.isFinite { return stationary && abs(v) < 1e-28*size ? 0 : v }
        }
        return stationary && abs(y) <= 16 * Double.ulpOfOne * size ? 0 : y
    }
    func atExtremum(_ x: Double) -> Double { Self.value(a,x,precise,stationary:true) }
    private static func real(_ a: [Double], precise: [Decimal]? = nil) -> [Double] {
        if a.count <= 1 { return [] }
        if a.count == 2 { return [-a[1]/a[0]] }
        if a.count == 3 { return quadratic(a,precise:precise).filter { $0.im == 0 }.map(\.re).sorted() }
        if a.last == 0 { return (real(Array(a.dropLast()),precise:precise.map { Array($0.dropLast()) }) + [0]).sorted() }
        let n = a.count-1
        let derivative = (0..<n).map { a[$0] * Double(n-$0) }
        let exactDerivative = precise.map { p in (0..<n).map { p[$0]*Decimal(n-$0) } }
        let critical = real(derivative,precise:exactDerivative)
        let limit = 2 * (1...n).map { pow(abs(a[$0] / a[0]), 1/Double($0)) }.max()!
        var stops = [-limit], repeated = [0]
        for x in critical where abs(x) < limit {
            if stops.last == x { repeated[repeated.count-1] += 1; continue }
            stops.append(x); repeated.append(1)
        }
        stops.append(limit); repeated.append(0)
        let signs = stops.enumerated().map { i,x in value(a,x,precise,stationary:repeated[i] > 0) }
        var roots = [Double]()
        for i in 0..<(stops.count-1) {
            if signs[i] == 0 {
                roots += Array(repeating: stops[i], count: repeated[i]+1)
                continue
            }
            guard signs[i+1] != 0, signs[i].sign != signs[i+1].sign else { continue }
            var l = stops[i], r = stops[i+1]
            for _ in 0..<400 {
                let m = (l + r)/2
                if m == l || m == r { break }
                let v = value(a,m,precise)
                if v == 0 { l = m; r = m; break }
                if v.sign == signs[i].sign { l = m } else { r = m }
            }
            roots.append((l+r)/2)
        }
        return roots
    }
    private static func quarticPairs(_ a: [Double], precise: [Decimal]?) throws -> [SciComplex] {
        // 没有实根的四次式，平移至 z⁴ + p z² + q z + r，再拆成两个实二次式。
        let b = a[1], c = a[2], d = a[3], e = a[4]
        var p = c - 3*b*b/8, q = d - b*c/2 + b*b*b/8
        var r = e - b*d/4 + b*b*c/16 - 3*b*b*b*b/256
        // 先平移再转浮点，避免 (x−10000)⁴+1 的常数项在 10¹⁶ 附近丢失。
        if let values = precise, abs(b) < 1e25 {
            let shift = values[1]/4, square = shift*shift
            let highP = values[2]-6*square
            let highQ = values[3]-2*values[2]*shift+8*square*shift
            let highR = values[4]-values[3]*shift+values[2]*square-3*square*square
            if !highP.isNaN && !highQ.isNaN && !highR.isNaN {
                p = asDouble(highP); q = asDouble(highQ); r = asDouble(highR)
            }
        }
        if q == 0 {
            return quadratic([1,p,r]).flatMap { v -> [SciComplex] in
                let z = v.squareRoot
                return [.init(z.re - b/4,z.im),.init(-z.re - b/4,-z.im)]
            }
        }
        guard let m = real([1,2*p,p*p-4*r,-q*q]).last, m > 0 else { throw unreliable }
        let s = sqrt(m), t = (p+m-q/s)/2, u = (p+m+q/s)/2
        return (quadratic([1,s,t]) + quadratic([1,-s,u])).map { .init($0.re-b/4,$0.im) }
    }
    static var unreliable: CalcWoe { CalcWoe(say: "系数相差太大，无法可靠区分这些根。") }

    func roots() throws -> [SciComplex] {
        let n = a.count-1
        let norm = a.map { $0/a[0] }
        guard norm.allSatisfy({ $0.isFinite && abs($0) < 1e70 }) else { throw Self.unreliable }
        let expanded = precise.flatMap { p -> [Decimal]? in
            guard p[0] != 0 else { return nil }
            let coefficients = p.map { $0/p[0] }
            guard !coefficients.contains(where:{ $0.isNaN }) else { return nil }
            return coefficients
        }
        let real = Self.real(norm,precise:expanded)
        var out = real.map { SciComplex($0) }, rest = norm
        guard real.count <= n else { throw Self.unreliable }
        for x in real {
            var b = [rest[0]]
            for v in rest.dropFirst().dropLast() { b.append(v.addingProduct(x,b.last!)) }
            rest = b
        }
        switch n-real.count {
        case 0: break
        case 2: out += Self.quadratic(rest)
        case 4: out += try Self.quarticPairs(norm,precise:expanded)
        default: throw Self.unreliable
        }
        for z in out {
            let residual = norm.reduce(SciComplex(0)) { $0 * z + SciComplex($1) }.radius
            let scale = norm.reduce(0.0) { $0 * z.radius + abs($1) }
            guard residual.isFinite, residual <= 5e-8*scale else { throw Self.unreliable }
        }
        return out.sorted { $0.re == $1.re ? $0.im > $1.im : $0.re < $1.re }
    }

    func inequality(_ sign: String) throws -> String { try solution(sign).label }
    /// exact：求根时留下的精确值
    func solution(_ sign: String, exact: [Double:CalcValue] = [:], knownRoots: [SciComplex]? = nil) throws -> SciPhrase {
        guard [">","<","≥","≤"].contains(sign) else { throw CalcWoe(say: "请选择不等号。") }
        let inclusive = sign == "≥" || sign == "≤"
        let positive = sign == ">" || sign == "≥"
        let real = try (knownRoots ?? roots()).filter { $0.im == 0 }.map(\.re)
        let unique = Array(Set(real)).sorted()
        var take = (a[0] > 0) == positive
        if (a.count-1)%2 == 1 { take.toggle() }
        // 区间和端点交替摆放，连续成立的几段合并，可保留单独成立的端点。
        var cells = [take]
        for x in unique {
            if real.filter({ $0 == x }).count%2 == 1 { take.toggle() }
            cells += [inclusive,take]
        }
        func end(_ i: Int) -> SciPhrase.Piece { exact[unique[i]].map(SciPhrase.Piece.number) ?? .near(unique[i]) }
        var spans = [[SciPhrase.Piece]](), i = 0
        while i < cells.count {
            guard cells[i] else { i += 1; continue }
            let lo = i
            while i+1 < cells.count, cells[i+1] { i += 1 }
            if lo == 0, i == cells.count-1 { return .init([.word("全体实数")]) }
            if lo == 0 { spans.append([.word("x \(i%2 == 0 ? "<" : "≤") "),end(i/2)]) }
            else if i == cells.count-1 { spans.append([.word("x \(lo%2 == 0 ? ">" : "≥") "),end((lo-1)/2)]) }
            else if lo == i, i%2 == 1 { spans.append([.word("x = "),end(i/2)]) }
            else { spans.append([end((lo-1)/2),.word(" \(lo%2 == 0 ? "<" : "≤") x \(i%2 == 0 ? "<" : "≤") "),end(i/2)]) }
            i += 1
        }
        var all = SciPhrase(spans.isEmpty ? [.word("无解")] : Array(spans.joined(separator:[.word(" 或 ")])))
        all.apart = true; return all
    }
}
