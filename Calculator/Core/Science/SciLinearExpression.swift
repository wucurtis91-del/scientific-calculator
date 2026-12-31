import Foundation

/// 矩阵和向量运算逐项检查维数，标量由普通计算使用的 CalcValue 保留分数和根式。
enum SciLinearTerm {
    case scalar(CalcValue), matrix(SciMatrix), vector(SciVector)

    static let mismatch = CalcWoe(say:"运算的对象或参数不正确。请检查矩阵、向量和数值的位置。")

    func operation(_ op: String, _ b: Self) throws -> Self {
        switch (op,self,b) {
        case ("+",.scalar(let x),.scalar(let y)), ("-",.scalar(let x),.scalar(let y)):
            return try .scalar(x.plus(op == "-" ? y.negated : y))
        case ("+",.matrix(let a),.matrix(let b)), ("-",.matrix(let a),.matrix(let b)):
            return try .matrix(a.add(b,minus:op == "-"))
        case ("+",.vector(let a),.vector(let b)), ("-",.vector(let a),.vector(let b)):
            return try .vector(a.add(b,minus:op == "-"))
        case ("*",.scalar(let x),.scalar(let y)): return try .scalar(x.times(y))
        case ("*",.scalar(let k),.matrix(let a)), ("*",.matrix(let a),.scalar(let k)): return try .matrix(a.scale(k))
        case ("*",.scalar(let k),.vector(let a)), ("*",.vector(let a),.scalar(let k)): return try .vector(a.scale(k))
        case ("*",.matrix(let a),.matrix(let b)): return try .matrix(a.multiply(b))
        case ("*",.vector(let a),.vector(let b)): return try .vector(a.cross(b))
        case ("·",.vector(let a),.vector(let b)): return try .scalar(a.dot(b))
        case ("/",_,.scalar(let y)): return try operation("*",.scalar(CalcValue(.one).over(y)))
        case ("^",.scalar(let x),.scalar(let y)): return try .scalar(x.to(y))
        case ("^",.matrix(let a),.scalar(let y)):
            guard let n = Int(exactly:y.d) else { throw CalcWoe(say:"矩阵指数须为整数。") }
            return try .matrix(a.power(n))
        default: throw Self.mismatch
        }
    }

    func call(_ name: String, _ b: Self?, _ env: SciEnvironment) throws -> Self {
        switch (name,self,b) {
        case ("det",.matrix(let a),nil): return try .scalar(a.det())
        case ("trn",.matrix(let a),nil), ("transpose",.matrix(let a),nil): return try .matrix(a.transpose())
        case ("inv",.matrix(let a),nil): return try .matrix(a.inverse())
        case ("ref",.matrix(let a),nil), ("rref",.matrix(let a),nil):
            return try .matrix(a.reduce(reduced:name == "rref"))
        case ("abs",.matrix(let a),nil): return try .matrix(a.absolute())
        case ("abs",.vector(let v),nil): return try .scalar(v.norm())
        case ("identity",.scalar(let x),nil):
            guard let n = Int(exactly:x.d) else { throw CalcWoe(say:"单位矩阵的阶数须为整数。") }
            return try .matrix(.identity(n))
        case ("unitv",.vector(let v),nil): return try .vector(v.unit())
        case ("angle",.vector(let a),.vector(let b)): return try .scalar(.scalar(a.angle(b,env.angle)))
        case ("dot",.vector(let a),.vector(let b)): return try .scalar(a.dot(b))
        case ("cross",.vector(let a),.vector(let b)): return try .vector(a.cross(b))
        case (_,.scalar(let x),nil):
            return try .scalar(env.value("\(name)(\(x.exactly ?? String(x.d)))"))
        default: throw Self.mismatch
        }
    }

    static func evaluate(_ text: String, env: SciEnvironment, read: (String) throws -> Self) throws -> Self {
        var p = try SciTokens(Calculator.cellText(text).replacingOccurrences(of:"^(−1)",with:"⁻¹")
            .replacingOccurrences(of:"•",with:"·").replacingOccurrences(of:"⋅",with:"·"),postfixPowers:true)
        var depth = 0
        let registers = ["MatAns","VctAns","MatA","MatB","MatC","MatD","VctA","VctB","VctC","VctD"]
        // 省略乘号的乘法先于点积，点积先于普通乘除。
        let dot = 3, implied = 4, power = 5
        let priorities = ["+":1,"-":1,"*":2,"/":2,"·":dot,"^":power]
        func expression(_ min: Int = 0, raised: Bool = false) throws -> Self {
            depth += 1
            guard depth <= 48 else { throw CalcWoe(say:"算式嵌套过深，请拆开计算。") }
            defer { depth -= 1 }
            var a: Self
            if p.pop("-") { a = try Self.scalar(.scalar(-1)).operation("*",expression(power)) }
            else if p.pop("+") { a = try expression(power) }
            else if p.pop("(") { a = try expression(); try p.close(); if raised, p.next == "ᴇ" { return a } }
            else if let key = registers.first(where:{ p.starts($0,foldCase:true) }) {
                p.index += key.count
                a = try read(key)
            } else if p.pop("π") || p.word("pi") { a = .scalar(.pi) }
            else if p.next == "ᴇ" { a = .scalar(.init(.one)) }
            else if p.pop("𝑒") { a = .scalar(.e) }
            else if p.pop("𝐸") { a = try .scalar(env.memory.realValue("E")) }
            else if p.word("ans") {
                a = try .scalar(env.memory.realAnswer(env.ans))
            } else if let c = p.next, c.isLetter || c == "√" {
                let start = p.index
                let token = p.pop("√") ? "sqrt" : p.name()
                if c != "√", p.chars[start..<p.index].allSatisfy({ CalcMemory.names.contains(String($0)) }) {
                    p.index = start+1
                    a = try .scalar(env.memory.realValue(String(c)))      // AB(1+2) 是 A 乘 B 乘括号，不是叫 ab 的函数
                } else if p.pop("(") {
                    let first = try expression(), second = try p.pop(",") ? expression() : nil
                    try p.close()
                    a = try first.call(token,second,env)
                } else if CalcMemory.names.contains(String(c)) || c == "e" {
                    p.index = start+1
                    a = try .scalar(c == "e" ? .e : env.memory.realValue(String(c)))
                } else { throw CalcWoe(say:"无法识别 \(token)。请检查变量名或函数括号。") }
            } else { a = try .scalar(env.value(p.number())) }
            while true {
                p.spaces()
                guard let ch = p.next, ch != ")", ch != "," else { break }
                if ch == "ᴇ" { a = try a.operation("*",.scalar(env.value(p.scale()))); continue }
                // A²5 是 A² 乘 5。写成 A^25 就成了 25 次方
                if ch == "²" || ch == "³" || p.starts("⁻¹") {
                    p.index += ch == "⁻" ? 2 : 1
                    a = try a.operation("^",.scalar(.scalar(ch == "²" ? 2 : ch == "³" ? 3 : -1))); continue
                }
                if ch == "!" || ch == "%" {
                    // 先处理紧前的标量，再做省略乘号的乘法。复用普通模式的阶乘限制与精确分数。
                    guard case .scalar(let v) = a else { throw Self.mismatch }
                    let suffix: CalcSign = ch == "!" ? .factorial : .percent
                    a = try .scalar(Calc.value([.kept(v),.sign(suffix)],angle:env.angle,ans:env.ans,memory:env.memory))
                    p.index += 1
                    continue
                }
                let op: String, level: Int, width: Int
                if let priority = priorities[String(ch)] {
                    op = String(ch); level = priority; width = 1
                } else if p.starts("dot",foldCase:true) { op = "·"; level = dot; width = 3 }
                else { op = "*"; level = implied; width = 0 }
                if level < min { break }
                p.index += width
                let b = try expression(op == "^" ? level : level+1,raised:op == "^")
                a = try a.operation(op,b)
            }
            return a
        }
        let result = try expression()
        try p.end()
        return result
    }
}
