import Foundation

enum SciProbability {
    private static func check(_ sigma: Double) throws {
        guard sigma > 0, sigma.isFinite else { throw CalcWoe(say:"标准差 σ 必须大于 0。") }
    }
    static func normalPDF(_ x: Double,_ mean: Double,_ sigma: Double) throws -> Double {
        try check(sigma)
        let z = (x-mean)/sigma
        return exp(-z*z/2) / sqrt(2 * Double.pi)/sigma
    }
    private static func cdf(_ z: Double) -> Double { erfc(-z / sqrt(2))/2 }
    static func normalCD(_ lo: Double,_ hi: Double,_ mean: Double,_ sigma: Double) throws -> Double {
        try check(sigma)
        guard lo <= hi else { throw CalcWoe(say:"下界不能大于上界。") }
        if lo == hi { return 0 }
        let a = (lo-mean)/sigma, b = (hi-mean)/sigma
        // 两个累积概率在极窄区间可能舍入成同一数。改用中点密度积分，包含二阶修正。
        let width = (hi-lo)/sigma, mid = a+width/2
        if width*max(1,abs(mid)) < 1e-3 {
            if abs(mid) > 40 { return 0 }
            return width * exp(-mid*mid/2) / sqrt(2*Double.pi) * (1+(mid*mid-1)*width*width/24)
        }
        return a > 0 ? cdf(-a)-cdf(-b) : cdf(b)-cdf(a)
    }
    static func inverseNormal(_ p: Double,_ mean: Double,_ sigma: Double) throws -> Double {
        try check(sigma)
        guard p > 0, p < 1 else { throw CalcWoe(say:"左尾概率要大于 0 且小于 1。") }
        if p == 0.5 { return mean }
        let tail = min(p,1-p)
        var l = -40.0, r = 0.0
        for _ in 0..<75 {
            let mid = (l+r)/2
            if cdf(mid) < tail { l = mid } else { r = mid }
        }
        return mean + (p > 0.5 ? -1 : 1)*sigma*l
    }

    private static func logFactorial(_ n: Double) -> Double {
        var sign: Int32 = 0
        return lgamma_r(n+1, &sign)
    }
    private static func count(_ x: Double) throws -> Int {
        guard x >= 0, x <= 1_000_000, x.rounded() == x else { throw CalcWoe(say:"次数应为不超过 1,000,000 的非负整数。") }
        return Int(x)
    }
    // 从较短的尾部开始逐项相加。大均值时直接从 P(0) 开始会下溢。
    private static func tail(_ mass: Double, _ n: Int, _ ratio: (Int) -> Double) -> Double {
        var term = mass, total = mass
        for i in 0..<n {
            term *= ratio(i)
            total += term
            if term <= total*1e-16 { break }
        }
        return min(1,max(0,total))
    }
    static func binomial(_ x: Double,_ n: Double,_ p: Double,_ cumulative: Bool) throws -> Double {
        let k = try count(x), trials = try count(n)
        guard (0...1).contains(p), k <= trials else { throw CalcWoe(say:"需要 0 ≤ x ≤ n 且 0 ≤ p ≤ 1。") }
        if p == 0 { return x == 0 || cumulative ? 1 : 0 }
        if p == 1 || (cumulative && n == x) { return n == x ? 1 : 0 }
        func mass(_ j: Double) -> Double {
            let combinations = logFactorial(n) - logFactorial(j) - logFactorial(n-j)
            return exp(combinations + j*log(p) + (n-j)*log1p(-p))
        }
        if !cumulative { return min(1,mass(x)) }
        if x < n*p {
            return tail(mass(x),k) { i in
                let m = x-Double(i)
                return m / (n-m+1) * ((1-p)/p)
            }
        }
        return 1 - tail(mass(x+1),trials-k-1) { i in
            let m = x+1+Double(i)
            return (n-m)/(m+1) * (p/(1-p))
        }
    }
    static func poisson(_ x: Double,_ mean: Double,_ cumulative: Bool) throws -> Double {
        let k = try count(x)
        guard mean > 0, mean.isFinite else { throw CalcWoe(say:"平均次数 λ 必须大于 0。") }
        func mass(_ j: Double) -> Double { exp(j*log(mean) - mean - logFactorial(j)) }
        if !cumulative { return min(1,mass(x)) }
        if x < mean { return tail(mass(x),k) { (x-Double($0))/mean } }
        return 1 - tail(mass(x+1), 100_000) { mean / (x+Double($0)+2) }
    }
}
