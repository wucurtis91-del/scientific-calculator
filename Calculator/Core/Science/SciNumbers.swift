import Foundation

extension CalcValue {
    static func scalar(_ x: Double) throws -> Self {
        if abs(x) <= 9e15, x == x.rounded() { return Self(.init(whole: Int128(x))) }
        return try Self(nil,x)
    }
    var label: String { exactly ?? plain }
}


func sciText(_ x: Double) -> String {
    (try? CalcValue(nil,x).plain) ?? "超出范围"
}

struct SciComplex: Sendable {
    let re: Double, im: Double
    init(_ re: Double, _ im: Double = 0) { self.re = re; self.im = im }
    var radius: Double { hypot(re,im) }
    var squareRoot: Self {
        if radius == 0 { return Self(0) }
        let s = sqrt((radius + abs(re))/2)
        return re >= 0 ? .init(s, im/(2*s)) : .init(abs(im)/(2*s), im < 0 ? -s : s)
    }
    static func + (a: Self, b: Self) -> Self { .init(a.re+b.re,a.im+b.im) }
    static func * (a: Self, b: Self) -> Self { .init(a.re*b.re-a.im*b.im,a.re*b.im+a.im*b.re) }
    var text: String {
        if im == 0 { return sciText(re) }
        let imaginary = (abs(im) == 1 ? "" : sciText(abs(im))) + "i"
        if re == 0 { return (im < 0 ? "−" : "") + imaginary }
        return sciText(re) + (im < 0 ? " − " : " + ") + imaginary
    }
}

extension CalcValue {
    /// Rnd 会改变后续参与运算的值。Fix 只改变显示。分数恰好落在半格时按绝对值进位。
    func roundedToPlaces(_ places: Int) throws -> Self {
        guard (0...10).contains(places), let factor = CalcRatio.ten.to(places) else {
            throw CalcWoe(say:"小数位数填 0 到 10。")
        }
        if let scaled = exact?.ratio?.times(factor) {
            var n = scaled.n / scaled.d
            if 2 * abs(scaled.n % scaled.d) >= scaled.d { n += scaled.n < 0 ? -1 : 1 }
            if let r = CalcRatio(n,factor.n) { return Self(r) }
        }
        if abs(d) >= 1e16 { return self }
        let k = Double(factor.n)
        return try .scalar((d*k).rounded()/k)
    }
}
