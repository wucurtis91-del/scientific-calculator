import Foundation

/// 专项表单保存算式的文本。显式保留括号、底数、循环节的前导零，避免先代入某个 x 求值。
extension CalcRow {
    /// 2E3 的 3。写成别的（3+4、空着的负号）带上括号，免得读成 2E3+4
    func raised(_ text: String) -> String { exponent ? text : "("+text+")" }
    /// 一格里少写的右括号补在这一格里，不然 √(9+16 后面的 +1 会被算进根号
    func shut(_ text: String) -> String {
        let left = reduce(0) { $1.is(.open) ? $0+1 : $1.is(.close) ? Swift.max(0,$0-1) : $0 }
        return text + String(repeating:")",count:left)
    }
    /// field：专项的格子里正写着的一行。写到一半的照样写出来，由那个工具说哪里不对；分数写成 (1/2)，再读回来还是上下叠的
    func formulaText(field: Bool = false) throws -> String {
        func inner(_ r: CalcRow) throws -> String { r.shut(try field ? r.fieldText : r.formulaText()) }
        /// A 后面紧跟着 cos，连着写会读成 acos
        func merges(_ name: String,_ next: Int) -> Bool {
            guard name == "A", indices.contains(next), case .call(let f,_) = self[next] else { return false }
            return Calculator.names.contains { $0.name == "a"+f.rawValue }
        }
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
                guard first < row.count else {
                    if field { row.append(.sign(.word("°"))); pos += 1; continue }
                    throw CalcWoe(say:"请在度分秒键前填写数字。")
                }
                var parts: [CalcRow] = [Array(row[first...]),[.sign(.digit(0))],[.sign(.digit(0))]]
                row.removeSubrange(first...)
                pos += 1
                var half = false
                for j in 1...2 where !half && pos < endIndex && isDigit(self[pos]) {
                    let start = pos
                    while pos < endIndex && isDigit(self[pos]) { pos += 1 }
                    parts[j] = Array(self[start..<pos])
                    guard pos < endIndex && self[pos] == .sign(.cw(.dms)) else {
                        guard field else { throw CalcWoe(say:"请在分、秒后按度分秒键。") }
                        parts.removeSubrange((j+1)...); half = true; continue            // dms 的格数不对，算的时候会说
                    }
                    pos += 1
                }
                if half, parts.count == 3 { parts.append([]) }
                row.append(.template(.dms,parts))
            }
            return try row.formulaText(field:field)
        }
        // 连续后缀依次作用于左侧因子。保留因子的起点，避免把负号、
        // 隐式乘号左侧的系数一起括进去。上标格内部则递归处理，不改变嵌套幂。
        // 表格的 $A$1 整个是一个因子，Sum(…)、Det(…) 连着前面的词也是一个
        func column(_ n: Int) -> Bool { indices.contains(n) && self[n].word.map { $0.count == 1 && "ABCDE".contains($0) } == true }
        func dollar(_ n: Int) -> Bool { indices.contains(n) && self[n].word == "$" }
        func continues(_ n: Int) -> Bool {
            guard n > 0 else { return false }
            if isDigit(self[n]) { return isDigit(self[n-1]) || column(n-1) || dollar(n-1) && column(n-2) }
            return dollar(n) && column(n-1) || column(n) && dollar(n-1) && !column(n-2)
        }
        var pieces = [String](), groups = [Int](), base = 0, canScale = false
        for (i,atom) in enumerated() {
            let afterDigit = i > 0 && isDigit(self[i-1])
            switch atom {
            case .sign(.open): groups.append(i); canScale = false
            case .sign(.close):
                base = groups.popLast() ?? i; canScale = true
                if base > 0, let name = self[base-1].word, CalcTongue.callers.contains(name) { base -= 1 }
            case .up,.sign(.factorial),.sign(.percent): break
            case .sign(.cw(let mark)) where mark.postfix: break
            case .call(.exponent,_) where canScale: break                 // 跟在平方、另一个 E 后面也一样
            default:
                if !continues(i) { base = i }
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
                case .variable(let name): text += name == "E" && !(i > 0 && self[i-1].is(.cw(.store))) || merges(name,i+1) ? "("+name+")" : name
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
                case .cw(let mark):
                    guard field else { throw CalcWoe(say:"请检查符号位置。") }
                    text += mark.text
                case .word(let name): text += name.count > 1 && CalcTongue.infix.contains(name) || name == "not" || name == "neg" ? " "+name+" " : name
                }
            case .up(let r):
                let power = try inner(r)
                text += power.count == 1 ? "^"+power : "^("+power+")"
                if i+1 < count && !self[i+1].op && !self[i+1].is(.close) { encloseFactor() }
            case .root(let r): text += "sqrt(" + (try inner(r)) + ")"
            case .frac(let a,let b): 
                let alone = i > 0 && i+1 < count && self[i-1].is(.open) && self[i+1].is(.close)      // 外面已经有一对括号
                text += try field ? (alone ? a.fraction(over:b) : "("+a.fraction(over:b)+")") : "(("+inner(a)+")÷("+inner(b)+"))"
            case .nroot(let n,let a): text += try "root("+inner(n)+","+inner(a)+")"
            case .template(let f,let fields):
                text += f.rawValue + "(" + (try fields.map { try inner($0) }).joined(separator:",") + ")"
            case .call(let f,let r):
                let args = try inner(r)
                if f == .exponent, base < i {
                    // 与 Reader.power 一致，只有直接跟在操作数后的 E 才与它组成同一底数。
                    // 变量、分数等后面的 E 在文本中可能被读成变量 E，显式写出乘法。
                    text += afterDigit && isDigit(self[base]) ? "E"+r.raised(args) : "×10^("+args+")"
                    encloseFactor()
                } else if f == .ten || f == .exponent { text += "(10^("+args+"))" }
                else { text += f.rawValue+"("+args+")" }
            case .kept(let v):
                if field { text += "("+(v.exactly ?? v.modeStorageText)+")" }
                else if let q = v.exact?.ratio {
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
