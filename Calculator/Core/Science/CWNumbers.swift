import Foundation

/// Rnd 改变数值，格式键只改变显示。
enum CWRounding: Hashable, Sendable {
    case normal, places(Int), significant(Int)
    func apply(_ v: CalcValue) throws -> CalcValue {
        if case .places(let n) = self { return try v.cwNumericInput.roundedToPlaces(n) }
        let precision: Int
        if case .significant(let n) = self { precision = n == 0 ? 10 : max(1,min(10,n)) }
        else { precision = 10 }
        let (s, e) = v.significant(precision)
        let shift = e - s.count + 1
        if let h = Int128(s), let factor = CalcRatio.ten.to(shift),
           let r = CalcRatio(whole:v.d < 0 ? -h : h).times(factor) { return CalcValue(r) }
        guard let n = Int128(s) else { throw CalcWoe(say:"这个数超出范围。") }
        return try .roundedCW(v.d < 0 ? -n : n,exponent:shift)
    }
}

/// 一次计算生成整对坐标。只有用户确认结果以后才写入 x、y。
struct CWCoordinate: Hashable, Sendable {
    let polar: Bool
    let first: CalcValue
    let second: CalcValue?
    init(polar: Bool, a: CalcValue, b: CalcValue, unit: CalcAngle, memory: CalcMemory) throws {
        self.polar = polar
        if polar {
            let length = try a.times(a).plus(b.times(b)).root()
            first = try memory.checked(length.exact != nil ? length : .scalar(hypot(a.d,b.d)))
            if a.d == 0 && b.d == 0 { second = nil; return }
            let half = unit == .radian ? CalcValue.pi : CalcValue(.init(whole:Int128(unit.half)))
            if a.d == 0 {
                second = try half.over(.init(.init(whole:b.d > 0 ? 2 : -2)))
            } else if b.d == 0 {
                second = a.d < 0 ? half : .init(.zero)
            } else {
                let acute = try b.over(a).put(into:.atan,angle:unit)
                let value = try a.d > 0 ? acute : acute.plus(b.d > 0 ? half : half.negated)
                // 不用四舍五入后的斜率求第二、三象限中靠近坐标轴的微小角。
                second = try memory.checked(value.exact != nil ? value : .scalar(atan2(b.d,a.d) * unit.half / .pi))
            }
        } else {
            guard a.d >= 0 else { throw CalcWoe(say:"极坐标的半径不能为负。") }
            try unit.validateCW(b.d)
            first = try memory.checked(a.times(b.put(into:.cos,angle:unit)))
            second = try memory.checked(a.times(b.put(into:.sin,angle:unit)))
        }
    }
    func record(in memory: inout CalcMemory) {
        memory.values["x"] = first
        memory.values["y"] = second
    }
}

extension CalcCall {
    var numericArguments: Int? {
        switch self {
        case .integer, .floor, .rnd: 1
        case .gcd, .lcm, .repeatPart, .rndFix, .ranInt, .nthRoot, .pol, .rec: 2
        case .mixed, .dms: 3
        default: nil
        }
    }

    /// 保留循环节或有限部分的前导 0。rep(0.1,06) 表示 0.1060606…
    private func repeating(_ parts: [CalcRow]) throws -> CalcValue {
        var leading = parts[0]
        let negative = leading.first == .sign(.minus) || leading.first == .sign(.sub)
        if negative { leading.removeFirst() }
        let decimals = leading.split(separator:.sign(.dot),omittingEmptySubsequences:false)
        func digits(_ row: CalcRow) throws -> Int128 {
            try row.reduce(Int128(0)) { n,a in
                guard case .sign(.digit(let v)) = a else { throw CalcWoe(say:"循环小数只填数字。") }
                return n*10 + Int128(v)
            }
        }
        let cycle = parts[1]
        guard !leading.isEmpty, leading != [.sign(.dot)], decimals.count <= 2,
              !cycle.isEmpty, leading.count+cycle.count <= 35 else {
            throw CalcWoe(say:"依次填循环节前面的数和循环节，合计最多 35 位。")
        }
        let before = decimals.count > 1 ? decimals[1].count : 0
        let prefix = try digits(leading.filter { $0 != .sign(.dot) })
        guard let order = CalcRatio.ten.to(before), let period = CalcRatio.ten.to(cycle.count) else {
            throw CalcWoe(say:"循环节过长。")
        }
        let block = period.n - 1
        let n = try prefix * block + digits(cycle)
        guard let r = CalcRatio(negative ? -n : n,order.n * block) else { throw CalcWoe(say:"循环节过长。") }
        return CalcValue(r)
    }
    func numeric(_ values: [CalcValue], parts: [CalcRow], rounding: CWRounding) throws -> CalcValue {
        guard let count = numericArguments, values.count == count, parts.count == count else {
            throw CalcWoe(say:"\(name) 的参数个数不对。")
        }
        func integer(_ i: Int) throws -> Int128 {
            let v = values[i].cwNumericInput
            guard let n = Int128(exactly:v.d), Swift.abs(v.d) < 1e10, v.exact == nil || v.exact?.ratio?.d == 1 else {
                throw CalcWoe(say:"请输入绝对值小于 10¹⁰ 的整数。")
            }
            return n
        }
        switch self {
        case .gcd, .lcm:
            let a = try integer(0), b = try integer(1)
            guard self != .lcm || min(a,b) >= 0 else { throw CalcWoe(say:"最小公倍数只填非负整数。") }
            var m = Swift.abs(a), n = Swift.abs(b)
            while n > 0 { (m,n) = (n,m % n) }
            guard m != 0 else { throw CalcWoe(say:"两个数不能都是 0。") }
            return CalcValue(.init(whole:self == .gcd ? m : a/m*b))
        case .ranInt:
            let lo = try integer(0), hi = try integer(1)
            guard lo < hi, hi-lo < 10_000_000_000 else { throw CalcWoe(say:"下限应小于上限，间隔须小于 10¹⁰。") }
            return CalcValue(.init(whole:Int128(Int.random(in:Int(lo)...Int(hi)))))
        case .integer, .floor:
            if let r = values[0].cwNumericInput.exact?.ratio {
                let down = self == .floor && r.n < 0 && r.n % r.d != 0
                return CalcValue(.init(whole:r.n/r.d - (down ? 1 : 0)))
            }
            return try .scalar(values[0].d.rounded(self == .floor ? .down : .towardZero))
        case .rnd: return try rounding.apply(values[0])
        case .rndFix:
            let n = try integer(1)
            guard (0...9).contains(n) else { throw CalcWoe(say:"小数位数填 0 到 9。") }
            return try values[0].cwNumericInput.roundedToPlaces(Int(n))
        case .repeatPart: return try repeating(parts)
        case .nthRoot: return try values[1].root(values[0])
        case .pol,.rec: throw CalcWoe(say:"请单独计算一对坐标，结果会分别存入 x 和 y。")
        case .mixed:
            let a = try integer(0), n = try integer(1), d = try integer(2)
            guard n >= 0, d > 0, let r = CalcRatio(a*d + (a < 0 ? -n : n),d) else {
                throw CalcWoe(say:"分子须非负，分母须为正。")
            }
            return CalcValue(r)
        case .dms:
            let d = values[0], m = values[1], s = values[2]
            guard m.d >= 0, s.d >= 0 else { throw CalcWoe(say:"负号请写在度的前面。") }
            let tail = try m.over(.init(.init(whole:60))).plus(s.over(.init(.init(whole:3600))))
            let negativeZero = d.d == 0 && (parts[0].first == .sign(.minus) || parts[0].first == .sign(.sub))
            return try d.plus(d.d < 0 || negativeZero ? tail.negated : tail)
        default: throw CalcWoe(say:"请检查函数。")
        }
    }
}
