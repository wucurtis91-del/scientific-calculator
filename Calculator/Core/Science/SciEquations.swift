import Foundation

// 一个解绑定一行。切换显示或存入变量始终取求解时的数值，不重新求值系数或解析舍入后的文字。
struct SciEquationRoot: Sendable {
    let value: CalcComplex
    let angle: CalcAngle                                                 // 辐角是按这个单位写的，后来换了单位也不变
    private let polar: SciPhrase

    init(_ value: CalcComplex, angle: CalcAngle) {
        self.value = value; self.angle = angle
        let radius = (try? value.magnitude()).map(SciPhrase.Piece.number) ?? .word(sciText(value.number.radius))
        polar = .init([radius,.word(" ∠ "),.near(angle.units(value.number.principalArgument))])
    }

    func phrase(polar: Bool) -> SciPhrase { polar ? self.polar : value.phrase }
}

extension SciForm {
    func simultaneous(_ num: (Int) throws -> CalcValue) throws -> SciReport {
        let n = choice("n")+2
        let m = try SciMatrix((0..<n).map { i in try (0...n).map { j in try num(i*(n+1)+j) } })
        let solution = try m.solution(), check = choice("verify")
        var out = SciReport()
        switch solution {
        case .unique(let values):
            if check == 1 {
                let guesses = try [num(6),num(7)]
                return .checked(zip(guesses,values).allSatisfy { SciModeCheck.same($0,$1) })
            }
            if check != 0 { return .checked(false) }
            for (i,v) in values.enumerated() { out.put(["x","y","z","w"][i],v) }
        case .none:
            if check != 0 { return .checked(check == 2) }
            out.put("方程组","无解")
        case .many:
            if check != 0 { return .checked(check == 3) }
            out.put("方程组","无穷多解")
        }
        return out
    }

    func polynomial(_ num: (Int) throws -> CalcValue, env: SciEnvironment) throws -> SciReport {
        let n = choice("degree")+3
        let coefficients = try (0..<n).map(num)
        let poly = try SciPolynomial(values:coefficients)
        let roots: [SciComplex]
        var vertex: (CalcValue,CalcValue)?
        var out = SciReport(), exact = [Double:CalcValue](), complexValues = [CalcComplex]()
        if n == 3 {
            let a = coefficients[0], b = coefficients[1], c = coefficients[2]
            let divisor = try a.times(.scalar(2)), negB = b.negated
            let det = try b.times(b).plus(a.times(c).times(.scalar(-4)))
            // 先按精确系数判断根的个数与类别。约 10¹⁶ 的常数项舍入一位，就可能把两个
            // 不同的根或一对共轭复根误判成重根。显示、验证与不等式必须采用同一组根。
            if det.exact != nil, det.d >= 0 {
                let root = try det.root()
                let large = try negB.plus(negB.d < 0 ? root.negated : root)
                let first = try large.over(divisor)
                // 另一个根由根的积反求，避免 −b 和 √Δ 相近时相消。
                let second = try det.d == 0 ? first : c.times(.scalar(2)).over(large)
                let values = [first,second].sorted { $0.d < $1.d }
                if det.d > 0 && first.d == second.d { throw SciPolynomial.unreliable }
                roots = values.map { .init($0.d) }
                for v in values where v.exact != nil { exact[v.d] = v }
            } else if det.exact != nil {
                let real = try negB.over(divisor)
                let im = try det.negated.root().over(divisor.d < 0 ? divisor.negated : divisor)
                let pair = [SciComplexValue(real,im), SciComplexValue(real,im.negated)]
                roots = pair.map(\.number)
                complexValues = pair
            } else {
                roots = try poly.roots()
            }
            if tool == .polynomial {
                let x = try negB.over(divisor), y = try det.negated.over(a.times(.scalar(4)))
                let check = choice("verify")
                let repeated = roots[0].re == roots[1].re && roots[0].im == roots[1].im
                switch check {
                case 1:
                    let guesses = try values.suffix(2).map { try SciComplex.read($0,env:env) }
                    func matches(_ guess: CalcComplex,_ index: Int) -> Bool {
                        if complexValues.indices.contains(index) {
                            let target = complexValues[index]
                            return SciModeCheck.same(guess.real,target.real) && SciModeCheck.same(guess.imaginary,target.imaginary)
                        }
                        if let real = exact[roots[index].re] {
                            return guess.imaginary.d == 0 && SciModeCheck.same(guess.real,real)
                        }
                        return SciModeCheck.same(guess.number,roots[index])
                    }
                    guard guesses[0].real.d != guesses[1].real.d || guesses[0].imaginary.d != guesses[1].imaginary.d else { return .checked(false) }
                    let direct = matches(guesses[0],0) && matches(guesses[1],1)
                    let reverse = matches(guesses[0],1) && matches(guesses[1],0)
                    return .checked(!repeated && (direct || reverse))
                case 2:
                    let guess = try num(3)
                    let same = exact[roots[0].re].map { SciModeCheck.same(guess,$0) } ?? SciModeCheck.same(guess.d,roots[0].re)
                    return .checked(repeated && same)
                case 3: return .checked(roots.allSatisfy { $0.im != 0 })
                case 4,5:
                    let gx = try num(3), gy = try num(4)
                    return .checked((a.d > 0) == (check == 4) && SciModeCheck.same(gx,x) && SciModeCheck.same(gy,y))
                default:
                    vertex = (x,y)
                    out.note = a.d > 0 ? "最低点" : "最高点"
                }
            }
        } else {
            roots = try poly.roots()
        }
        if tool == .inequality {
            out.put("解集",try poly.solution(layout.choices[1].text,exact:exact,knownRoots:roots))
            return out
        }
        var shown = choice("complexRoots") == 1 ? roots.filter { $0.im == 0 } : roots
        // x₁ 先列较大实根。分离显示顺序，区间、重根和反向验证仍用原始根集。
        if n == 3, shown.allSatisfy({ $0.im == 0 }) { shown.sort { $0.re > $1.re } }
        if shown.isEmpty { out.put("解集","无实根") }
        for (i,z) in shown.enumerated() {
            let label = ["x₁","x₂","x₃","x₄"][i]
            if z.im != 0 {
                let value = try complexValues.indices.contains(i) ? complexValues[i] : CalcComplex(approx:z)
                let root = SciEquationRoot(value,angle:env.angle)
                out.equationRoots[out.rows.count] = root
                out.polarRoots = choice("polarResult") == 1
                out.put(label,root.phrase(polar:out.polarRoots))
            } else if let v = exact[z.re] { out.put(label,v) }
            else { try out.scalar(label,z.re) }
        }
        if let (x,y) = vertex {
            out.put("x₀",x)
            out.put("y₀",y)
        }
        if n == 4 {
            let a = coefficients.map(\.d)
            let critical = try SciPolynomial([3*a[0],2*a[1],a[2]]).roots().filter { $0.im == 0 }.map(\.re)
            if critical.count == 2 && critical[0] != critical[1] {
                let labels = critical.map { x -> String in
                    let y = poly.atExtremum(x)
                    let kind = 6*a[0]*x+2*a[1] > 0 ? "局部最低点" : "局部最高点"
                    return "\(kind)  (\(sciText(x)), \(sciText(y)))"
                }
                out.note = labels.joined(separator:"\n")
            } else { out.note = "无极值" }
        }
        return out
    }
}
