import Foundation

enum SciModeCheck {
    // 与普通计算器一致，先对原始分数或根式求差。先转 Double 会把相邻大整数合并。
    static func order(_ a: CalcValue,_ b: CalcValue) -> Int {
        if let x = a.exact, let y = b.exact, let delta = x.plus(y.negated) {
            if delta.zero { return 0 }
            if let d = delta.double { return d < 0 ? -1 : 1 }
        }
        return same(a.d,b.d) ? 0 : a.d < b.d ? -1 : 1
    }
    static func same(_ a: CalcValue,_ b: CalcValue) -> Bool { order(a,b) == 0 }
    static func same(_ a: Double,_ b: Double) -> Bool {
        a == b || abs(a-b) <= 8*max(a.ulp,b.ulp)
    }
    static func same(_ a: SciComplex,_ b: SciComplex) -> Bool {
        same(a.re,b.re) && same(a.im,b.im)
    }

    static func relation(_ text: String, env: SciEnvironment) throws -> (Bool,String) {
        let source = (text.applyingTransform(.fullwidthToHalfwidth,reverse:false) ?? text)
            .replacingOccurrences(of:"<=",with:"≤").replacingOccurrences(of:">=",with:"≥")
            .replacingOccurrences(of:"!=",with:"≠").replacingOccurrences(of:"==",with:"=")
        let operators = source.filter { "=≠<>≤≥".contains($0) }
        let parts = source.split(omittingEmptySubsequences:false) { "=≠<>≤≥".contains($0) }.map {
            $0.trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let up = operators.contains("<") || operators.contains("≤")
        let down = operators.contains(">") || operators.contains("≥")
        guard !operators.isEmpty, !parts.contains(""), !up || !down, (!up && !down) || !operators.contains("≠") else {
            throw CalcWoe(say:"请补全关系式，大小关系的方向须一致。")
        }
        // 允许在 EXE 前省略右括号，关系号和赋值箭头前仍需配对。
        let values = try parts.enumerated().map { i,part in
            try SciComplex.read(part,env:env,allowEnd:i+1 == parts.count)
        }
        if up || down, values.contains(where:{ $0.imaginary.d != 0 }) {
            throw CalcWoe(say:"复数不能比较大小，只能判断相等或不等。")
        }
        var ok = true
        for (i,op) in operators.enumerated() {
            let a = values[i], b = values[i+1]
            let real = order(a.real,b.real)
            let equal = real == 0 && same(a.imaginary,b.imaginary)
            let match: Bool = switch op {
            case "=": equal
            case "≠": !equal
            case "≥": real >= 0
            case "≤": real <= 0
            case ">": real > 0
            default: real < 0
            }
            ok = ok && match
        }
        return (ok,parts.last ?? "")
    }
}

extension SciReport {
    static func checked(_ value: Bool) -> SciReport {
        var out = SciReport()
        out.put("验证",value ? "True" : "False")
        out.ans = CalcValue(value ? .one : .zero)
        return out
    }
}

extension SciComplex {
    func polarText(_ angle: CalcAngle) -> String {
        if radius == 0 { return "0" }
        return sciText(radius)+" ∠ "+sciText(angle.units(principalArgument))
    }
}

extension SciForm {
    func complex(_ text: String, env: SciEnvironment) throws -> SciReport {
        if choice("verify") == 1 {
            let (ok,rhs) = try SciModeCheck.relation(text,env:env)
            var out = SciReport.checked(ok)
            out.complexValue = .init(.init(ok ? .one : .zero))
            out.rightHandSide = rhs
            return out
        }
        var out = SciReport()
        let input = text.replacingOccurrences(of:"->",with:"→").replacingOccurrences(of:"￫",with:"→")
        let parts = input.components(separatedBy:"→")
        if parts.count > 1 {
            let key = parts[1].trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:"𝐸",with:"E")
            guard parts.count == 2, CalcMemory.names.contains(key) else { throw CalcWoe(say:"箭头后只填一个变量。") }
            out.variable = key
        }
        let exact = try SciComplex.read(parts[0],env:env,allowEnd:parts.count == 1), z = exact.number
        out.complexValue = exact
        if z.im == 0 { out.ans = exact.real }
        let polar = choice("polarResult") == 1
        if polar { out.put("r∠θ",z.polarText(env.angle)) }
        out.put("a + bi",exact.phrase)
        if z.radius > 0 {
            if !polar { out.put("r∠θ",z.polarText(env.angle)) }
            try out.scalar("arg · "+env.angle.rawValue,env.angle.units(z.principalArgument))
        }
        out.put("|z|",try exact.magnitude())
        out.put("共轭",exact.conjugate.phrase)
        out.put("Re",exact.real); out.put("Im",exact.imaginary)
        return out
    }
}
