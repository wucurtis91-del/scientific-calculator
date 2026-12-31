import Foundation

/// 专项表单保存算式的文本。显式保留括号、底数、循环节的前导零，避免先代入某个 x 求值。
extension CalcRow {
    func formulaText() throws -> String {
        func isDigit(_ a: CalcAtom) -> Bool {
            switch a { case .sign(.digit), .sign(.dot): return true; default: return false }
        }
        // ° 也可表示角度单位。表单里显式写为 dms，回读时就不会误当度转弧度。
        if contains(.sign(.cw(.dms))) {
            var row = CalcRow(), pos = startIndex
            while pos < endIndex {
                guard self[pos] == .sign(.cw(.dms)) else { row.append(self[pos]); pos += 1; continue }
                var first = row.count
                while first > 0 && isDigit(row[first-1]) { first -= 1 }
                guard first < row.count else { throw CalcWoe(say:"请在度分秒键前填写数字。") }
                var parts: [CalcRow] = [Array(row[first...]),[.sign(.digit(0))],[.sign(.digit(0))]]
                row.removeSubrange(first...)
                pos += 1
                for j in 1...2 where pos < endIndex && isDigit(self[pos]) {
                    let start = pos
                    while pos < endIndex && isDigit(self[pos]) { pos += 1 }
                    guard pos < endIndex && self[pos] == .sign(.cw(.dms)) else { throw CalcWoe(say:"请在分、秒后按度分秒键。") }
                    parts[j] = Array(self[start..<pos])
                    pos += 1
                }
                row.append(.template(.dms,parts))
            }
            return try row.formulaText()
        }
        // 连续后缀依次作用于左侧因子。保留因子的起点，避免把负号、
        // 隐式乘号左侧的系数一起括进去。上标格内部则递归处理，不改变嵌套幂。
        var pieces = [String](), groups = [Int](), base = 0, canScale = false
        for (i,atom) in enumerated() {
            let afterDigit = i > 0 && isDigit(self[i-1])
            switch atom {
            case .sign(.open): groups.append(i); canScale = false
            case .sign(.close): base = groups.popLast() ?? i; canScale = true
            case .up,.sign(.factorial),.sign(.percent): break
            case .sign(.cw(let mark)) where mark.postfix: break
            case .call(.exponent,_) where canScale: break                 // 跟在平方、另一个 E 后面也一样
            default:
                if !afterDigit || !isDigit(atom) { base = i }
                canScale = !atom.op
            }
            var text = ""
            func encloseFactor() {
                guard base < i else { return }
                pieces[base] = "(" + pieces[base]
                text += ")"
            }
            switch atom {
            case .sign(let s):
                switch s {
                case .digit(let n): text += String(n)
                case .dot: text += "."
                case .add: text += "+"
                case .minus,.sub: text += "−"
                case .mul: text += "×"
                case .div: text += "÷"
                case .open: text += "("
                case .close: text += ")"
                case .pi: text += "π"
                case .e: text += "(e)"
                case .ans: text += "Ans"
                // E 会被读成科学记数法，A 后面跟着 cos( 会被读成反余弦
                case .variable(let name): text += name == "E" || name == "A" && i+1 < count && self[i+1].called ? "("+name+")" : name
                case .factorial: text += "!"
                case .percent: text += "%"
                case .nPr: text += " npr "
                case .nCr: text += " ncr "
                case .comma: text += ","
                case .cw(.angle(let unit)): text += CWMark.angle(unit).text
                case .cw(.engineering(let e)):
                    text += "×10^(\(e))"
                    encloseFactor()
                case .cw(.random): text += "Ran#"
                case .cw: throw CalcWoe(say:"请检查符号位置。")
                }
            case .up(let r):
                let power = try r.formulaText()
                text += power.count == 1 ? "^"+power : "^("+power+")"
                if i+1 < count && !self[i+1].op && !self[i+1].is(.close) { encloseFactor() }
            case .root(let r): text += "sqrt(" + (try r.formulaText()) + ")"
            case .frac(let a,let b): text += try "(("+a.formulaText()+")÷("+b.formulaText()+"))"
            case .nroot(let n,let a): text += try "root("+n.formulaText()+","+a.formulaText()+")"
            case .template(let f,let fields):
                text += f.rawValue + "(" + (try fields.map { try $0.formulaText() }).joined(separator:",") + ")"
            case .call(let f,let r):
                let args = try r.formulaText()
                if f == .exponent, base < i {
                    // 与 Reader.power 一致，只有直接跟在操作数后的 E 才与它组成同一底数。
                    // 变量、分数等后面的 E 在文本中可能被读成变量 E，显式写出乘法。
                    text += afterDigit ? "E"+args : "×10^("+args+")"
                    encloseFactor()
                } else if f == .ten || f == .exponent { text += "(10^("+args+"))" }
                else { text += f.rawValue+"("+args+")" }
            case .kept(let v):
                if let q = v.exact?.ratio {
                    text += q.d == 1 ? "(\(q.n))" : "(\(q.n)÷\(q.d))"
                } else {
                    text += "("+String(v.d).replacingOccurrences(of:"e",with:"E")+")"
                }
            }
            pieces.append(text)
        }
        return pieces.joined()
    }
}

private extension CalcAtom { var called: Bool { if case .call = self { true } else { false } } }

extension CalcMemory {
    /// 两个定义互相引用时，保留提交前的两个函数。
    mutating func define(_ key: CalcCall,as row: CalcRow) throws {
        guard key == .fx || key == .gx else { throw CalcWoe(say:"请先填写函数。") }
        let source = try row.formulaText()
        try Calc.checkSyntax(row)
        try Calc.checkSyntax(Calculator.parse(source,angle:.degree))
        var copy = self
        copy.functions[key] = row
        copy.definitions[key] = source
        try copy.checkFunctions()
        self = copy
    }
}
