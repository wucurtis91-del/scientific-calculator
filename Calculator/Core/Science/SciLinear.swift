import Foundation

/// 矩阵和方程组共用带选主元的消元过程。能用分数算完的保留分数。
struct SciMatrix: Sendable {
    let a: [[CalcValue]]
    var h: Int { a.count }
    var w: Int { a[0].count }
    init(_ a: [[Double]]) throws { try self.init(a.map { try $0.map(CalcValue.scalar) }) }
    init(_ a: [[CalcValue]]) throws {
        guard let first = a.first, !first.isEmpty, a.count <= 4, first.count <= 5,
              a.allSatisfy({ $0.count == first.count }) else { throw CalcWoe(say:"每一行需要填相同个数的数。") }
        self.a = a
    }
    static func identity(_ n: Int) throws -> Self {
        guard (1...4).contains(n) else { throw CalcWoe(say:"单位矩阵只支持 1 到 4 阶。") }
        return try Self((0..<n).map { i in (0..<n).map { j in CalcValue(i == j ? .one : .zero) } })
    }
    func absolute() throws -> Self { try Self(a.map { $0.map { $0.d < 0 ? $0.negated : $0 } }) }
    func transpose() throws -> Self { try Self((0..<w).map { j in a.map { $0[j] } }) }
    func scale(_ factor: CalcValue) throws -> Self { try Self(a.map { try $0.map { try $0.times(factor) } }) }
    func add(_ b: Self, minus: Bool = false) throws -> Self {
        guard h == b.h, w == b.w else { throw CalcWoe(say:"相加或相减的矩阵要有相同的行数和列数。") }
        return try Self((0..<h).map { i in
            try (0..<w).map { j in try a[i][j].plus(minus ? b.a[i][j].negated : b.a[i][j]) }
        })
    }
    func multiply(_ b: Self) throws -> Self {
        guard w == b.h else { throw CalcWoe(say:"前一个矩阵的列数要等于后一个矩阵的行数。") }
        return try Self(a.map { row in
            try (0..<b.w).map { col in
                try (0..<w).reduce(CalcValue(.zero)) { try $0.plus(row[$1].times(b.a[$1][col])) }
            }
        })
    }
    private func requireSquare() throws {
        guard w == h else { throw CalcWoe(say:"需要一个行数、列数相等的方阵。") }
    }
    private func elimination(_ augmented: [[CalcValue]]? = nil, columns: Int, reduced: Bool, determinant: Bool = false) throws -> (rows:[[CalcValue]], rank:Int, det:CalcValue) {
        var m = augmented ?? a, pivot = 0, det = CalcValue(.one)
        for j in 0..<columns where pivot < h {
            let index = (pivot..<h).max { abs(m[$0][j].d) < abs(m[$1][j].d) }!
            let p = m[index][j]
            if p.d == 0 { continue }
            if pivot != index { m.swapAt(index,pivot); det = det.negated }
            // 求逆、化简和解方程时并不需要行列式。主元连乘溢出不能使这些运算失败。
            if determinant { det = try det.times(p) }
            for k in j..<m[pivot].count { m[pivot][k] = try m[pivot][k].over(p) }
            for i in (reduced ? 0 : pivot+1)..<h where i != pivot {
                let v = m[i][j].negated
                if v.d == 0 { continue }
                for k in (j+1)..<m[i].count { m[i][k] = try m[i][k].plus(v.times(m[pivot][k])) }
                m[i][j] = CalcValue(.zero)
            }
            pivot += 1
        }
        return (m,pivot,pivot == h ? det : CalcValue(.zero))
    }
    func reduce(reduced: Bool) throws -> Self { try Self(elimination(columns:w,reduced:reduced).rows) }
    func det() throws -> CalcValue {
        try requireSquare()
        return try elimination(columns:w,reduced:false,determinant:true).det
    }
    func inverse() throws -> Self {
        try requireSquare()
        let identity = try Self.identity(h)
        let result = try elimination((0..<h).map { a[$0] + identity.a[$0] },columns:w,reduced:true)
        guard result.rank == w else { throw CalcWoe(say:"这个矩阵没有逆矩阵。") }
        return try Self(result.rows.map { Array($0.suffix(w)) })
    }
    enum Solution {
        case unique([CalcValue]), none, many
    }
    func solution() throws -> Solution {
        guard w == h+1, h >= 2 else { throw CalcWoe(say:"每行末尾都要填等号右边的数。") }
        let result = try elimination(columns:h,reduced:true)
        if result.rank < h {
            let conflict = result.rows.dropFirst(result.rank).contains { $0[h].d != 0 }
            return conflict ? .none : .many
        }
        return .unique(result.rows.map { $0[h] })
    }
    func solve() throws -> [CalcValue] {
        switch try solution() {
        case .none: throw CalcWoe(say:"方程互相矛盾，无解。")
        case .many: throw CalcWoe(say:"方程组有无穷多组解。")
        case .unique(let v): return v
        }
    }
    func power(_ n: Int) throws -> Self {
        try requireSquare()
        guard (-99...99).contains(n) else { throw CalcWoe(say:"指数要在 −99 到 99 之间。") }
        var b = try n < 0 ? inverse() : self, k = abs(n), out = try Self.identity(h)
        while k > 0 {
            if k%2 == 1 { out = try out.multiply(b) }
            k /= 2
            if k > 0 { b = try b.multiply(b) }
        }
        return out
    }
}

struct SciVector: Sendable {
    let a: [CalcValue]
    init(_ a: [Double]) throws { try self.init(a.map(CalcValue.scalar)) }
    init(_ a: [CalcValue]) throws {
        guard (2...3).contains(a.count) else { throw CalcWoe(say:"请输入二维或三维向量。") }
        self.a = a
    }
    private func match(_ b: Self) throws {
        guard a.count == b.a.count else { throw CalcWoe(say:"两个向量的维数要相同。") }
    }
    func add(_ b: Self, minus: Bool = false) throws -> Self {
        try match(b)
        return try Self(a.indices.map { try a[$0].plus(minus ? b.a[$0].negated : b.a[$0]) })
    }
    func scale(_ factor: CalcValue) throws -> Self { try Self(a.map { try $0.times(factor) }) }
    func dot(_ b: Self) throws -> CalcValue {
        try match(b)
        return try a.indices.reduce(CalcValue(.zero)) { try $0.plus(a[$1].times(b.a[$1])) }
    }
    func norm() throws -> CalcValue {
        if let value = try? dot(self).root(), value.d > 0 { return value }
        return try .scalar(a.reduce(0.0) { hypot($0,$1.d) })
    }
    func cross(_ b: Self) throws -> Self {
        try match(b)
        // 二维输入按 z = 0 补成三维，返回垂直于原平面的向量。
        if a.count == 2 {
            let z = try a[0].times(b.a[1]).plus(a[1].times(b.a[0]).negated)
            return try Self([.init(.zero), .init(.zero), z])
        }
        return try Self(a.indices.map { i in
            let j = (i+1)%3, k = (i+2)%3
            return try a[j].times(b.a[k]).plus(a[k].times(b.a[j]).negated)
        })
    }
    func unit() throws -> Self {
        let n = try norm()
        guard n.d != 0 else { throw CalcWoe(say:"零向量没有方向。") }
        return try Self(a.map { try $0.over(n) })
    }
    func angle(_ b: Self, _ angle: CalcAngle) throws -> Double {
        // 夹角接近 0 或 π 时，cos θ 可能已舍入到 ±1，叉积仍保留 sin θ。
        let u = try unit(), v = try b.unit()
        let s = try u.cross(v).a.reduce(0.0) { hypot($0,$1.d) }
        let c = try u.dot(v).d
        return angle.units(atan2(s,c))
    }
}
