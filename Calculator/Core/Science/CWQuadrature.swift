import Foundation

/// 在同一组采样点上比较七点 Gauss 与十五点 Kronrod 估计。节点、权重来自
/// checks/cw/quadrature.py 的多项式矩条件，不依赖外部计算器或运行库。
enum CWQuadrature {
    static let points: [(Double,Double,Double)] = [
        (0, 0.20948214108472783, 0.41795918367346939),
        (0.20778495500789847, 0.20443294007529889, 0),
        (0.40584515137739717, 0.19035057806478541, 0.38183005050511894),
        (0.58608723546769113, 0.16900472663926790, 0),
        (0.74153118559939444, 0.14065325971552592, 0.27970539148927667),
        (0.86486442335976907, 0.10479001032225018, 0),
        (0.94910791234275852, 0.06309209262997855, 0.12948496616886969),
        (0.99145537112081264, 0.02293532201052922, 0)
    ]
    static func integrate(_ f: SciFunction,from a: Double,to b: Double,tolerance: Double) throws -> Double {
        let bad = CalcWoe(say:"积分不收敛或区间过大，请检查间断点或缩短区间。")
        guard a.isFinite, b.isFinite, tolerance >= 1e-22, tolerance.isFinite else { throw bad }
        if a == b { return 0 }
        if a > b { return try -integrate(f,from:b,to:a,tolerance:tolerance) }
        // 把两端映到开区间内。x 接近上限时由上限倒算，少损失有效位数。
        let width = b-a, halfPi = Double.pi / 2
        guard width.isFinite, a < a+width/2, a+width/2 < b else { throw bad }
        var evaluations = 0
        func sample(_ t: Double) throws -> Double {
            evaluations += 1
            guard evaluations <= 32_000 else { throw bad }
            try Task.checkCancellation()
            let u = (t <= 0.5 ? t : 1-t)*halfPi, s = sin(u)
            let x = t == 0.5 ? a+width/2 : t < 0.5 ? a + width*s*s : b - width*s*s
            let value = try f.value(x).d * (width*Double.pi*s*cos(u))
            guard value.isFinite else { throw bad }
            return value
        }
        func panel(_ l: Double,_ r: Double,_ budget: Double,_ depth: Int) throws -> Double {
            let center = (l+r)/2, half = (r-l)/2
            var gauss = 0.0, kronrod = 0.0, magnitude = 0.0
            for (t,wk,wg) in points {
                let y = try sample(center-t*half)
                let z = t == 0 ? 0 : try sample(center+t*half)
                gauss += (y+z)*wg
                kronrod += (y+z)*wk
                magnitude += (abs(y)+abs(z))*wk
            }
            let estimate = kronrod*half, error = abs(kronrod-gauss)*half
            let roundoff = 100*Double.ulpOfOne*magnitude*half
            if depth > 0 && error <= max(roundoff,budget + min(1e-11,tolerance)*abs(estimate)) {
                guard estimate.isFinite else { throw bad }
                return estimate
            }
            guard depth < 32, center > l, center < r else { throw bad }
            // 初次切开避开固定周期的相位巧合，同时保留对区间中点的采样。
            let split = depth == 0 ? 0.4375 : center
            let first = try panel(l,split,budget*0.5,depth+1)
            let second = try panel(split,r,budget*0.5,depth+1)
            guard (first+second).isFinite else { throw bad }
            return first+second
        }
        return try panel(0,1,min(tolerance,1e-11),0)
    }
}
