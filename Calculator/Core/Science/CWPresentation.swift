import Foundation

/// 光标在中部移动时，算式保持不动。只有离开内侧 70% 才移动视口。
final class CWScroll {
    private var left: CGFloat = 0
    func follow(_ caret: CGFloat?,width: CGFloat,overflow: CGFloat) -> CGFloat {
        if let x = caret {
            if x > left+width*0.85 { left = x-width*0.85 }
            else if x < left+width*0.15 { left = x-width*0.15 }
        } else { left = overflow }
        return stay(left,overflow:overflow)
    }
    /// 光标正给手指拖着：挪到哪由手指定，松手以后从这儿接着算
    func stay(_ at: CGFloat,overflow: CGFloat) -> CGFloat {
        left = min(overflow,max(0,at))
        return left
    }
}

enum CWIO: String, CaseIterable, Codable, Sendable {
    case math = "数学输入 / 数学输出", mathDecimal = "数学输入 / 小数输出"
    case line = "线性输入 / 线性输出", lineDecimal = "线性输入 / 小数输出"
    var linear: Bool { self == .line || self == .lineDecimal }
    var decimal: Bool { self == .mathDecimal || self == .lineDecimal }
}

enum CWReset: String, CaseIterable, Sendable {
    case settings = "设置与数据", variables = "变量存储器", all = "全部初始化"
    var detail: String {
        switch self {
        case .settings: "保留变量、Ans、语言和对比度"
        case .variables: "清除 A–F、x、y、z 和 Ans"
        case .all: "清空计算器的设置、变量和记录"
        }
    }
}

struct CWPreferences: Equatable, Codable, Sendable {
    var io = CWIO.math
    var second = true, numbers = true, menuFirst = false, scientific = true
    var symbols = false, mixed = false, polar = false, comma = false, group = false
    var small = false, english = false
    var contrast = 5
    var manual = false
    var sound = true, haptic = true
    // Norm 控制转小数时的指数门槛，本身不把分数和根式变成小数。
    var norm2: Bool?
    var norm: SciFormat { norm2 == true ? .norm2 : .norm1 }
    var hasNumbers: Bool { second && numbers }
    var menuOnShift: Bool { second && !menuFirst }
    mutating func reset(_ what: CWReset,calc: inout Calculator) {
        if what == .variables { calc.clearVariables(); return }
        let memory = calc.memory, old = self
        self = CWPreferences()
        // 键位布局不随复位改变。
        second = old.second
        calc = Calculator(); calc.cw = true
        if what == .settings {
            english = old.english; contrast = old.contrast
            calc.memory.restoreRegisters(from:memory)
        }
    }
    /// 只修饰结果。保留输入中的小数点和函数参数逗号，也不按三位分隔小数或循环节。
    func tokens(_ raw: String) -> String {
        guard comma || group else { return raw }
        let split = raw.firstIndex { !("−-0123456789".contains($0)) } ?? raw.endIndex
        let integer = raw[..<split], rest = raw[split...]
        var result = ""
        for (i,digit) in integer.enumerated() {
            if group && i > 0 && (integer.count-i)%3 == 0 && result.last?.isNumber == true { result += "\u{202f}" }
            result.append(digit)
        }
        return result + (comma ? rest.replacingOccurrences(of:".",with:",") : String(rest))
    }
}

extension CalcValue {
    /// 位数按带分数形式数，两个分隔符也各占一位。显示小数时继续保留 Ans 的原分数。
    func cwRatio(mixed: Bool) -> String? {
        guard let r = exact?.ratio, r.d > 1 else { return nil }
        let n = r.n.magnitude, den = r.d.magnitude, whole = n/den, remainder = n%den
        let width = (whole == 0 ? 0 : String(whole).count+1) + String(remainder).count + 1 + String(den).count
        guard width <= 10 else { return nil }
        let sign = r.n < 0 ? "−" : ""
        if whole > 0 && mixed { return "\(sign)\(whole) \(remainder)/\(den)" }
        return "\(sign)\(n)/\(den)"
    }

    /// 用余数第一次重复的位置找循环节。有限小数不制造末尾的 (0)。
    var cycle: String? {
        guard let r = exact?.ratio, r.d > 1 else { return nil }
        let whole = String(abs(r.n)/r.d)
        var rem = abs(r.n)%r.d
        guard String(rem).count + 1 + String(r.d).count + (whole == "0" ? 0 : whole.count+1) <= 10 else { return nil }
        var seen = [Int128:Int](), digits = [String]()
        while rem != 0 {
            if let start = seen[rem] {
                let head = (r.n < 0 ? "−" : "") + whole + "." + digits.prefix(start).joined()
                return head + "(" + digits.dropFirst(start).joined() + ")"
            }
            guard whole.count + digits.count < 95 else { return nil }
            seen[rem] = digits.count
            rem *= 10
            digits.append(String(rem/r.d))
            rem %= r.d
        }
        return nil
    }

    /// ENG 的左右移位每次跨三个数量级。只移动显示的小数点，避免重新取近似值。
    func eng(_ shift: Int, symbol: Bool) -> String? {
        if d == 0 { return "0" }
        guard (-4...4).contains(shift) else { return nil }
        let (all,e) = significant()
        let k = Int(floor(Double(e)/3))*3 - 3*shift
        let digits = String(all.reversed().drop(while:{ $0 == "0" }).reversed())
        let index = e-k+1
        guard index <= 10, index >= -8, abs(k) <= 99 else { return nil }
        var head = d < 0 ? "−" : ""
        if index < 1 { head += "0." + String(repeating:"0",count:-index) + digits }
        else if index >= digits.count { head += digits + String(repeating:"0",count:index-digits.count) }
        else { head += digits.prefix(index) + "." + digits.dropFirst(index) }
        if k == 0 { return head }
        if symbol, let prefix = CWMark.prefixes[k] { return head + " " + prefix }
        return head + " × 10" + SciFormat.superscript(k)
    }
}

extension Calculator.Past {
    func rendered(style: SciFormat, options: CWPreferences, digits: Int = 4, shift: Int = 0) -> String {
        if case .truth(let ok) = extra { return ok ? "True" : "False" }
        if case .coordinate(let point) = extra {
            func show(_ x: CalcValue) -> String {
                let part = Calculator.Past(row:[],value:x,flat:flat)
                return part.rendered(style:style,options:options,digits:digits,shift:shift)
            }
            let tail = point.second.map(show) ?? (options.english ? "undefined" : "未定义")
            return (point.polar ? "r=" : "x=") + show(point.first) + (point.polar ? "  θ=" : "  y=") + tail
        }
        if case .remainder(let r) = extra { return options.tokens(value.plain) + "  R=" + options.tokens(r.label) }
        if case .fraction(let n,let d,let factor) = extra, style == .standard && !flat {
            return "\(n < 0 ? "−" : "")\(abs(n))/\(d)" + (factor.map { "  F=\($0)" } ?? "")
        }
        if style == .engineering || style == .engineeringSymbol {
            return options.tokens(value.eng(shift,symbol:style == .engineeringSymbol || options.symbols) ?? value.plain)
        }
        if style == .standard {
            if flat || options.io.decimal { return options.tokens(options.norm.label(value) ?? value.plain) }
            if let r = value.exact?.ratio, r.d > 1, options.mixed || !options.symbols {
                if let text = value.cwRatio(mixed:options.mixed) { return text }
                return options.tokens(options.norm.label(value) ?? value.plain)
            }
            if value.shape?.pi == true && abs(value.d) >= 1e6 {
                return options.tokens(options.norm.label(value) ?? value.plain)
            }
            if options.symbols, let text = value.eng(shift,symbol:true) { return options.tokens(text) }
            if options.io.linear && value.exact?.ratio == nil { return options.tokens(options.norm.label(value) ?? value.plain) }
            return options.tokens(value.cwExact ?? options.norm.label(value) ?? value.plain)
        }
        let selected = style == .decimal ? options.norm : style
        return options.tokens(selected.label(value,digits:digits) ?? value.plain)
    }
}
