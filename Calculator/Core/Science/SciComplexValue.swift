import Foundation

/// 直角坐标的实部和虚部分开保留精确值。普通运算与复数模式因此使用同一套分数、根式与角度规则。
typealias SciComplexValue = CalcComplex

extension CalcComplex {
    var number: SciComplex { .init(real.d,imaginary.d) }
    init(_ real: CalcValue,_ imaginary: CalcValue = CalcValue(.zero)) {
        self.init(real:real,imaginary:imaginary)
    }
    init(approx z: SciComplex) throws {
        try self.init(.scalar(z.re),.scalar(z.im))
    }
    private init(polar p: Polar) throws {
        let x = try p.radius.times(p.angle.put(into:.cos,angle:p.unit))
        let y = try p.radius.times(p.angle.put(into:.sin,angle:p.unit))
        self.init(real:x,imaginary:y,polarSource:p)
    }
    var conjugate: Self {
        let p = polarSource.map { Polar(radius:$0.radius,angle:$0.angle.negated,unit:$0.unit) }
        return .init(real:real,imaginary:imaginary.negated,polarSource:p)
    }
    var negated: Self {
        let p = polarSource.map { Polar(radius:$0.radius.negated,angle:$0.angle,unit:$0.unit) }
        return .init(real:real.negated,imaginary:imaginary.negated,polarSource:p)
    }
    func normSquared() throws -> CalcValue { try real.times(real).plus(imaginary.times(imaginary)) }
    func magnitude() throws -> CalcValue {
        if let p = polarSource { return p.radius.d < 0 ? p.radius.negated : p.radius }
        if let r = try? normSquared().root(), r.d > 0 { return r }
        return try .scalar(number.radius)
    }
    func plus(_ z: Self) throws -> Self {
        try .init(real.plus(z.real),imaginary.plus(z.imaginary))
    }
    func times(_ z: Self) throws -> Self {
        let a = try real.times(z.real).plus(imaginary.times(z.imaginary).negated)
        let b = try real.times(z.imaginary).plus(imaginary.times(z.real))
        return .init(a,b)
    }
    func over(_ z: Self) throws -> Self {
        if let den = try? z.normSquared(), den.d > 0, let num = try? times(z.conjugate) {
            return try .init(num.real.over(den),num.imaginary.over(den))
        }
        return try .init(approx:number.divide(z.number))
    }
    func power(_ z: Self) throws -> Self {
        if let k = try z.number.integerExponent() {
            guard k != 0 || number.radius != 0 else { throw CalcWoe(say:"0 的 0 次方没有值。") }
            if let p = polarSource {
                // 先按原始单位精确计算 kθ。若逐次乘近似的直角坐标，整圈后实部可能不再等于 1。
                let n = CalcValue(.init(whole:Int128(k)))
                let radius: CalcValue
                if let r = p.radius.exact?.ratio, r.d == 1, abs(r.n) == 1 {
                    // ±1 的任何整数次幂始终精确，包括复数模式允许的十位数指数。
                    radius = k.isMultiple(of:2) ? CalcValue(.one) : p.radius
                } else { radius = try p.radius.to(n) }
                return try .init(polar:.init(radius:radius,angle:p.angle.times(n),unit:p.unit))
            }
            // 对负幂先取倒数，避免正次幂中间值溢出，也不将十位整数幂退回到近似三角函数。
            var n = abs(k), base = try k < 0 ? Self(.init(.one)).over(self) : self
            var answer = Self(.init(.one))
            while n > 0 {
                if n%2 == 1 { answer = try answer.times(base) }
                n /= 2
                if n > 0 { base = try base.times(base) }
            }
            return answer
        }
        return try .init(approx:number.power(z.number))
    }
    func squareRoot() throws -> Self {
        if imaginary.d == 0 {
            return try real.d < 0 ? .init(.init(.zero),real.negated.root()) : .init(real.root())
        }
        // 两式均能精确化简时使用代数形式，其余情形沿用避免相消的数值算法。
        let r = try magnitude(), two = CalcValue(.init(whole:2))
        if let x = try? r.plus(real).over(two).root(), x.exact != nil,
           let y = try? r.plus(real.negated).over(two).root(), y.exact != nil {
            return .init(x,imaginary.d < 0 ? y.negated : y)
        }
        return try .init(approx:number.squareRoot)
    }
    func polar(_ theta: Self, env: SciEnvironment) throws -> Self {
        guard imaginary.d == 0, theta.imaginary.d == 0 else { throw CalcWoe(say:"模和角都要用实数。") }
        return try .init(polar:.init(radius:real,angle:theta.real,unit:env.angle))
    }
    var label: String {
        if imaginary.d == 0 { return real.label }
        let absImag = imaginary.d < 0 ? imaginary.negated : imaginary
        var coefficient = absImag.d == 1 ? "" : absImag.label
        if let shape = absImag.shape, shape.a != 0, shape.b != 0 { coefficient = "("+coefficient+")" }
        if real.d == 0 { return (imaginary.d < 0 ? "−" : "")+coefficient+"i" }
        return real.label+(imaginary.d < 0 ? " − " : " + ")+coefficient+"i"
    }
}
