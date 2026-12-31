import Foundation

/// 复数和进制模式的线性输入。两种读法都只认数学运算符，输入不交给脚本解释器。
struct SciTokens {
    var chars: [Character], index = 0
    init(_ text: String, postfixPowers: Bool = false) throws {
        guard text.count <= 320 else { throw CalcWoe(say:"算式过长，请拆开计算。") }
        let s = text.applyingTransform(.fullwidthToHalfwidth,reverse:false) ?? text
        let source = s.replacingOccurrences(of:"−",with:"-").replacingOccurrences(of:"÷",with:"/").replacingOccurrences(of:"×",with:"*")
        chars = Array(postfixPowers ? source : source.replacingOccurrences(of:"²",with:"^2").replacingOccurrences(of:"³",with:"^3"))
    }
    var next: Character? { index < chars.count ? chars[index] : nil }
    mutating func spaces() { while next?.isWhitespace == true { index += 1 } }
    mutating func pop(_ token: String) -> Bool {
        spaces()
        guard chars[index...].starts(with:token) else { return false }
        index += token.count; return true
    }
    func starts(_ token: String, foldCase: Bool = false) -> Bool {
        guard chars.count-index >= token.count else { return false }
        if foldCase { return String(chars[index..<(index+token.count)]).lowercased() == token.lowercased() }
        return chars[index...].starts(with:token)
    }
    mutating func word(_ token: String) -> Bool {
        spaces()
        guard starts(token,foldCase:true) else { return false }
        index += token.count; return true
    }
    mutating func number() throws -> String {
        // ²、³ 也符合 isNumber，但它们是已完成的后缀，不是尾数或 E 指数的一部分。
        func digit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
        var n = read(digit)
        if next == "." { index += 1; n += "." + read(digit) }
        guard !n.isEmpty, n != "." else { throw CalcWoe(say:"请在这里填一个数。") }
        if next == "E" || next == "e" {
            let start = index
            index += 1
            var sign = ""
            if next == "-" || next == "+" { sign = String(chars[index]); index += 1 }
            let exp = read(digit)
            if !exp.isEmpty { n += "E"+sign+exp }
            // 变量 E 存成 (E)。数后面光一个 E，是指数还没填，或者填的不是整数
            else if chars[start] == "E", next?.isLetter != true { throw CalcWoe(say:CalcCall.power) }
            else { index = start }
        }
        return n
    }
    mutating func read(_ accept:(Character)->Bool) -> String {
        spaces()
        let start = index
        while let c = next, accept(c) { index += 1 }
        return String(chars[start..<index])
    }
    /// 函数名读完了，停在左括号上：连括号带里面，整段取出来
    mutating func enclosed(allowEnd: Bool = false) throws -> String {
        spaces()
        let start = index
        var depth = 0
        while let c = next {
            index += 1
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1; if depth == 0 { return String(chars[start..<index]) } }
        }
        guard allowEnd, depth > 0 else { throw CalcWoe(say:"还少一个右括号。") }
        return String(chars[start..<index]) + String(repeating:")",count:depth)
    }
    /// rep(0.1,6) 是循环小数，rep(2+i) 是实部
    mutating func literal(_ name: String, allowEnd: Bool) throws -> String? {
        let start = index, raw = try enclosed(allowEnd:allowEnd)
        // 里面的 log(2,8) 也有逗号，只看最外层的
        if name == "rep", SciData.split(String(raw.dropFirst().dropLast())).count < 2 { index = start; return nil }
        return raw
    }
    /// 排列、组合。前后的空格不管
    mutating func choosing() -> String? {
        spaces()
        return ["npr","ncr"].first { starts($0,foldCase:true) }
    }
    mutating func end() throws {
        spaces(); if let c = next { throw CalcWoe(say:"请检查「\(c)」前后的写法。") }
    }
    mutating func close(allowEnd: Bool = false) throws {
        guard pop(")") || (allowEnd && next == nil) else { throw CalcWoe(say:"还少一个右括号。") }
    }
}

extension SciEnvironment {
    /// 只收实数的几个函数：复数、矩阵、向量的算式里也写得了，参数都是实数就交给普通计算
    static let scalarCalls: Set<String> = ["root","cbrt","gcd","lcm","int","intg","rnd"]
    /// 带分数、度分秒、循环小数这几个，里面的数字要照原样读，整段交给普通计算
    static let literalCalls: Set<String> = ["mix","dms","rep","rndfix","ranint"]
    /// 排列、组合只收实数
    func arrange(_ name: String,_ n: CalcValue,_ r: CalcValue) throws -> CalcValue {
        try value("(\(n.exactly ?? String(n.d)))\(name)(\(r.exactly ?? String(r.d)))")
    }
    func scalar(_ name: String,_ args: [CalcValue]) throws -> CalcValue {
        try value(name+"("+args.map { $0.exactly ?? String($0.d) }.joined(separator:",")+")")
    }
}

extension SciComplex {
    static func polar(_ r: Double,_ t: Double) -> Self {
        let c = cos(t), s = sin(t)
        return .init(abs(c) < 1e-15 ? 0 : r*c, abs(s) < 1e-15 ? 0 : r*s)
    }
    var conjugate: Self { .init(re,-im) }
    // 主值区间为 (−π, π]，负实轴上的 −0 也要返回 π。
    var principalArgument: Double {
        let angle = atan2(im,re)
        return angle == -.pi ? .pi : angle
    }
    func integerExponent() throws -> Int? {
        guard im == 0, re.rounded() == re else { return nil }
        guard abs(re) < 1e10 else { throw CalcWoe(say:"复数整数次幂的指数必须满足 |n| < 10¹⁰。") }
        return Int(re)
    }
    func divide(_ b: Self) throws -> Self {
        let r = b.radius
        guard r > 0 else { throw CalcWoe(say:"不能除以 0。") }
        let u = b.re/r, v = b.im/r
        return .init((re*u+im*v)/r, (im*u-re*v)/r)
    }
    func power(_ b: Self) throws -> Self {
        if let k = try b.integerExponent() {
            guard k != 0 || radius > 0 else { throw CalcWoe(say:"0 的 0 次方没有值。") }
            var u = try k < 0 ? Self(1).divide(self) : self, n = abs(k), result = Self(1)
            while n > 0 { if n%2 != 0 { result = result*u }; n /= 2; if n > 0 { u = u*u } }
            return result
        }
        if radius == 0 {
            guard b.im == 0, b.re > 0 else { throw CalcWoe(say:"0 不能取这个次方。") }
            return .init(0)
        }
        let z = Self(log(radius),principalArgument)*b
        return .polar(exp(z.re),z.im)
    }

    static func evaluate(_ text: String, env: SciEnvironment) throws -> Self {
        try read(text,env:env).number
    }

    static func read(_ text: String, env: SciEnvironment, allowEnd: Bool = true) throws -> SciComplexValue {
        var p = try SciTokens(text,postfixPowers:true)
        var depth = 0
        func evaluate(_ name: String,_ input: SciComplexValue,_ second: SciComplexValue?) throws -> SciComplexValue {
            let z = input.number, v = second?.number ?? z
            if SciEnvironment.scalarCalls.contains(name), z.im == 0, v.im == 0 {
                return try .init(env.scalar(name,[input.real] + (second.map { [$0.real] } ?? [])))
            }
            guard second == nil || name == "log" else { throw CalcWoe(say:"\(name) 只接受一个参数。") }
            switch name {
            case "sqrt": return try input.squareRoot()
            case "conj", "conjg": return input.conjugate
            case "abs": return try .init(input.magnitude())
            case "re","rep": return .init(input.real)
            case "im","imp": return .init(input.imaginary)
            case "arg":
                guard z.radius != 0 else { throw CalcWoe(say:"零没有辐角。") }
                return try .init(.scalar(env.angle.units(z.principalArgument)))
            case "exp": return try .init(approx:.polar(exp(z.re),z.im))
            case "ln","log":
                guard v.radius > 0 else { throw CalcWoe(say:"零不能取对数。") }
                let base = name == "log" ? (second == nil ? 10 : z.re) : exp(1.0)
                guard second == nil || (z.im == 0 && base > 0 && base != 1) else { throw CalcWoe(say:"对数底数须为不等于 1 的正实数。") }
                return try .init(.scalar(log(v.radius)/log(base)),.scalar(v.principalArgument/log(base)))
            case "sin" where z.im != 0, "cos" where z.im != 0, "tan" where z.im != 0:
                let x = env.angle.radians(z.re), y = env.angle.radians(z.im)
                let sn = Self(sin(x)*cosh(y),cos(x)*sinh(y))
                let cs = Self(cos(x)*cosh(y),-sin(x)*sinh(y))
                if name == "tan", cs.radius < 1e-15 { throw CalcWoe(say:"这个角的正切没有值。") }
                return try .init(approx:name == "sin" ? sn : name == "cos" ? cs : sn.divide(cs))
            case "sin","cos","tan","asin","acos","atan","sinh","cosh","tanh","asinh","acosh","atanh","f","g":
                guard z.im == 0 else { throw CalcWoe(say:"\(name) 需要实数参数。") }
                return try .init(env.value("\(name)(\(input.real.exactly ?? String(z.re)))"))
            default: throw CalcWoe(say:"复数模式不支持 \(name)。")
            }
        }
        func expression(_ minLevel: Int = 0) throws -> SciComplexValue {
            depth += 1
            guard depth <= 48 else { throw CalcWoe(say:"算式嵌套过深，请拆开计算。") }
            defer { depth -= 1 }
            var a: SciComplexValue
            if p.pop("-") { a = try expression(max(4,minLevel)).negated }           // 10^−3i 的指数到 3 为止
            else if p.pop("+") { a = try expression(max(4,minLevel)) }
            else if p.pop("(") { a = try expression(); try p.close(allowEnd:allowEnd) }
            else if p.pop("√") { a = try expression(6).squareRoot() }
            else if p.pop("π") || p.word("pi") { a = .init(.pi) }
            else if p.word("ran#") { a = try .init(env.value("Ran#")) }
            else if !p.starts("im",foldCase:true), !p.starts("int",foldCase:true), p.word("i") { a = .init(.init(.zero),.init(.one)) }
            else if p.word("ans") {
                if let answer = env.memory.complexAns { a = answer }
                else { a = try .init(env.memory.realAnswer(env.ans)) }
            } else if let key = p.next, CalcMemory.names.contains(String(key)),
                      !["abs","arg","conj","exp","cos","asin","acos","atan"].contains(where:{ [$0,$0.capitalized,$0.uppercased()].contains { p.starts($0) } }) {      // ABsin 是 A × B × sin，不是 abs
                let name = String(key)
                a = env.memory.complexValues[name] ?? .init(env.memory.read(name))
                p.index += 1
            } else if p.next?.isLetter == true {
                let name = p.read(\.isLetter).lowercased()
                if name == "e" { a = .init(.e) }
                else if SciEnvironment.literalCalls.contains(name), let raw = try p.literal(name,allowEnd:allowEnd) { a = try .init(env.value(name+raw)) }
                else {
                    guard p.pop("(") else { throw CalcWoe(say:"\(name) 后面请加括号。") }
                    let z = try expression(), second = try p.pop(",") ? expression() : nil
                    try p.close(allowEnd:allowEnd)
                    a = try evaluate(name,z,second)
                }
            } else { a = try .init(env.value(p.number())) }
            while true {
                p.spaces()
                guard let op = p.next, op != ")", op != "," else { break }
                // ²、³、⁻¹ 依次作用于左边的值。手写 ^ 仍可嵌套右侧的幂。
                if op == "²" || op == "³" || p.starts("⁻¹") {
                    let n: Int128 = op == "²" ? 2 : op == "³" ? 3 : -1
                    p.index += n == -1 ? 2 : 1
                    a = try a.power(.init(CalcValue(.init(whole:n))))
                    continue
                }
                if op == "°" || op == "ʳ" || op == "ᵍ" {
                    p.index += 1
                    guard a.imaginary.d == 0 else { throw CalcWoe(say:"角度需要实数。") }
                    let unit: CalcAngle = op == "°" ? .degree : op == "ʳ" ? .radian : .gradian
                    let from = try unit == .radian ? CalcValue.pi : CalcValue.scalar(unit.half)
                    let to = try env.angle == .radian ? CalcValue.pi : CalcValue.scalar(env.angle.half)
                    a = try .init(a.real.times(to).over(from))
                    continue
                }
                if op == "!" || op == "%" {
                    p.index += 1
                    if op == "%" { a = try a.over(.init(.scalar(100))) }
                    else {
                        guard a.imaginary.d == 0 else { throw CalcWoe(say:"阶乘仅接受非负整数。") }
                        a = try .init(env.value("(\(a.real.exactly ?? String(a.real.d)))!"))
                    }
                    continue
                }
                if let name = p.choosing() {
                    if 3 < minLevel { break }
                    p.index += name.count
                    let b = try expression(4)
                    guard a.imaginary.d == 0, b.imaginary.d == 0 else { throw CalcWoe(say:"排列、组合只收实数。") }
                    a = try .init(env.arrange(name,a.real,b.real))
                    continue
                }
                let level = ["+":1,"-":1,"*":2,"/":2,"∠":3,"^":5][String(op)] ?? 4
                if level < minLevel { break }
                if level != 4 { p.index += 1 }
                let b = try expression(op == "^" ? level : level+1)
                switch op {
                case "+": a = try a.plus(b)
                case "-": a = try a.plus(b.negated)
                case "/": a = try a.over(b)
                case "^": a = try a.power(b)
                case "∠": a = try a.polar(b,env:env)
                default: a = try a.times(b)
                }
            }
            guard a.number.radius.isFinite else { throw CalcWoe(say:"结果超出范围。") }
            return a
        }
        let result = try expression()
        try p.end()
        return result
    }
}

enum SciBase {
    static func format(_ value: Int32, _ radix: Int) -> String {
        if radix == 10 { return String(value).replacingOccurrences(of:"-",with:"−") }
        // 非十进制结果按完整 32 位补码展示，保留高位零。
        let digits = String(UInt32(bitPattern:value),radix:radix,uppercase:true)
        let width = [2:32,8:11,16:8][radix] ?? digits.count
        return String(repeating:"0",count:max(0,width-digits.count))+digits
    }
    // 屏幕每行 16 位、每组四位。复制整份结果仍用连续数位，便于再次计算。
    static func groupBits(_ digits: String) -> String {
        var shown = ""
        for (i,ch) in digits.enumerated() {
            if i > 0 && i.isMultiple(of:4) { shown += i.isMultiple(of:16) ? "\n" : " " }
            shown.append(ch)
        }
        return shown
    }
    static func evaluate(_ text: String,_ radix: Int, env: SciEnvironment = .init()) throws -> Int32 {
        guard [2,8,10,16].contains(radix) else { throw CalcWoe(say:"请选择输入进制。") }
        var p = try SciTokens(text)
        var depth = 0
        let bad = CalcWoe(say:"结果超出 32 位整数的范围。")
        func checked(_ v: Int64) throws -> Int32 {
            guard let x = Int32(exactly:v) else { throw bad }
            return x
        }
        func expression(_ min: Int = 0) throws -> Int32 {
            depth += 1
            guard depth <= 48 else { throw CalcWoe(say:"算式嵌套过深，请拆开计算。") }
            defer { depth -= 1 }
            let negate = p.pop("-") || p.word("neg")
            if !negate { _ = p.pop("+") }
            var a: Int32
            if p.word("not") || p.pop("~") { a = try ~expression(6) }
            else if p.word("ans") {
                let ans = try env.memory.realAnswer(env.ans)
                guard let n = Int32(exactly:ans.d) else { throw CalcWoe(say:"Ans 需要是 32 位整数。") }
                a = n
            } else if p.pop("[") {
                let key = p.read(\.isLetter)
                guard p.pop("]"), CalcMemory.names.contains(key),
                      let n = Int32(exactly:try env.memory.realValue(key).d) else { throw CalcWoe(say:"变量需要是 32 位整数。") }
                a = n
            // A–F 是数码，只有 [A] 到 [F] 表示同名变量。x、y、z 没有这种歧义。
            } else if let ch = p.next, "xyz".contains(ch) {
                guard let n = Int32(exactly:try env.memory.realValue(String(ch)).d) else { throw CalcWoe(say:"变量需要是 32 位整数。") }
                p.index += 1; a = n
            }
            else if p.pop("(") { a = try expression(); try p.close() }
            else {
                let base: Int
                // d/h/b/o 是机身前缀。十六进制下大写 B、D 保持为数位，小写前缀后跟数码。
                if p.word("0x") || p.word("h") { base = 16 }
                else if p.word("0o") || p.word("o") { base = 8 }
                else if radix != 16 && p.word("0b") || (radix != 16 || p.index+1 < p.chars.count && p.chars[p.index+1].isNumber) && p.pop("b") { base = 2 }
                else if radix != 16 && p.word("0d") || (radix != 16 || p.index+1 < p.chars.count && p.chars[p.index+1].isNumber) && p.pop("d") { base = 10 }
                else { base = radix }
                if base != 16, let ch = p.next, "ABCDEF".contains(ch) {
                    throw CalcWoe(say:"A 到 F 是十六进制数位。请用 hA 输入数值，用 [A] 读取变量。")
                }
                // 十六进制中 A 既是数位也是 and 的首字母。识别运算符后再取数位。
                p.spaces()
                let start = p.index
                while let ch = p.next, ch.isNumber || base == 16 && ch.isHexDigit {
                    if base == 16 && p.starts("and",foldCase:true) { break }
                    p.index += 1
                }
                let n = String(p.chars[start..<p.index])
                guard let v = UInt32(n,radix:base) else { throw CalcWoe(say:"检查 \(base) 进制的数位，最多 32 位。") }
                if base == 10 {
                    if negate && v == 2_147_483_648 { a = .min }
                    else { guard let u = Int32(exactly:v) else { throw bad }; a = negate ? -u : u }
                } else { a = Int32(bitPattern:v); if negate { a = try checked(-Int64(a)) } }
                return try tail(a,min)
            }
            if negate { a = try checked(-Int64(a)) }
            return try tail(a,min)
        }
        func tail(_ initial: Int32,_ min: Int) throws -> Int32 {
            var a = initial
            while true {
                p.spaces()
                let ops: [(String,Int)] = [("or",1),("xor",1),("xnor",1),("and",3),("+",4),("-",4),("*",5),("/",5)]
                guard let (op,level) = ops.first(where: { p.starts($0.0,foldCase:true) }), level >= min else { break }
                p.index += op.count
                let b = try expression(level+1)
                switch op {
                case "or": a |= b
                case "and": a &= b
                case "xor": a ^= b
                case "xnor": a = ~(a^b)
                case "+": a = try checked(Int64(a)+Int64(b))
                case "-": a = try checked(Int64(a)-Int64(b))
                case "*": a = try checked(Int64(a)*Int64(b))
                default:
                    guard b != 0 else { throw CalcWoe(say:"不能除以 0。") }
                    a = try checked(Int64(a)/Int64(b))
                }
            }
            return a
        }
        let result = try expression()
        try p.end()
        return result
    }
}
