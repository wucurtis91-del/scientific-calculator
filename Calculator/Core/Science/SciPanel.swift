import Foundation

enum SciFormat: String, CaseIterable, Sendable {
    case standard = "标准", decimal = "小数", mixed = "带分数", factors = "质因数", engineering = "工程计数", engineeringSymbol = "工程符号"
    case dms = "度分秒", fixed = "Fix", scientific = "Sci"
    case norm1 = "Norm 1", norm2 = "Norm 2", recurring = "循环小数", improper = "假分数"
    static let defaults: [Self] = [.standard,.decimal,.fixed,.scientific,.norm1,.norm2,.engineering,.engineeringSymbol]
    static func superscript(_ n: Int) -> String {
        String(n).map { ch in ch.wholeNumberValue.map { String(Array("⁰¹²³⁴⁵⁶⁷⁸⁹")[$0]) } ?? "⁻" }.joined()
    }
    func label(_ v: CalcValue, digits: Int = 4) -> String? {
        let x = v.d, d = min(9,max(0,digits))
        switch self {
        case .standard: return v.label
        case .recurring: return v.cycle
        case .improper: return v.cwRatio(mixed:false)
        case .decimal: return v.plain
        case .mixed:
            guard let r = v.exact?.ratio, r.n.magnitude > r.d.magnitude else { return nil }
            return v.cwRatio(mixed:true)
        case .dms:
            guard abs(x) <= 10_000_000.0 - 1.0/3600 else { return nil }
            let ms = Int((abs(x)*3_600_000).rounded())
            let seconds = Double(ms%60_000)/1000
            return "\(x < 0 ? "−" : "")\(ms/3_600_000)° \(ms/60_000%60)′ \(sciText(seconds))″"
        case .engineering, .engineeringSymbol: return v.eng(0,symbol:self == .engineeringSymbol)
        case .fixed:
            guard abs(x) < 1e10 else { return nil }
            let zero = d == 0 ? "0" : "0."+String(repeating:"0",count:d)
            guard x != 0 else { return zero }
            let n = Int(floor(log10(abs(x))))+1+d, sign = x < 0 ? "−" : ""
            if n < 1 {
                guard abs(x) >= 0.5 * pow(10,-Double(d)) else { return zero }
                return sign + zero.dropLast() + "1"
            }
            let (raw,exponent) = v.significant(n)
            let whole = max(1,exponent+1+d)
            let padded = String(repeating:"0",count:max(0,d+1-whole)) + raw + String(repeating:"0",count:max(0,whole-raw.count))
            return sign + (d == 0 ? padded : String(padded.dropLast(d))+"."+String(padded.suffix(d)))
        case .scientific:
            let (s,e) = v.significant(digits == 0 ? 10 : min(10,max(1,digits)))
            return (x < 0 ? "−" : "") + s.prefix(1) + (s.count > 1 ? "." + s.dropFirst() : "") + " × 10" + Self.superscript(e)
        case .norm1, .norm2:
            if x == 0 { return "0" }
            let (all,e) = v.significant(), sign = x < 0 ? "−" : ""
            let s = String(all.reversed().drop { $0 == "0" }.reversed())
            if e < (self == .norm1 ? -2 : -9) || e >= 10 {
                return sign + s.prefix(1) + (s.count > 1 ? "." + s.dropFirst() : "") + " × 10" + Self.superscript(e)
            }
            if e < 0 { return sign+"0."+String(repeating:"0",count:-e-1)+s }
            if e+1 >= s.count { return sign+s+String(repeating:"0",count:e+1-s.count) }
            return sign + s.prefix(e+1) + "." + s.dropFirst(e+1)
        case .factors:
            guard let n = Int(exactly:x), (2...9_999_999_999).contains(n) else { return nil }
            var remaining = n, divisor = 2, terms = [String]()
            while divisor <= 999 && divisor*divisor <= remaining {
                var count = 0
                while remaining%divisor == 0 { count += 1; remaining /= divisor }
                if count > 0 { terms.append(String(divisor) + (count == 1 ? "" : Self.superscript(count))) }
                divisor += divisor == 2 ? 1 : 2
            }
            // 剩下两个四位素因子的最小乘积是 1009²。更大的余项用括号保留。
            if remaining > 1 { terms.append(remaining >= 1_018_081 ? "(\(remaining))" : String(remaining)) }
            return terms.joined(separator:" × ")
        }
    }
}

enum SciMenu: String, Sendable {
    case equation = "方程", distributions = "概率分布", statistics = "统计", chance = "数学实验"
    case calculus = "函数分析", conversions = "换算"
    var items: [SciTool] {
        switch self {
        case .equation: [.simultaneous,.polynomial,.solver]
        case .distributions: [.normalPD,.normalCD,.inverseNormal,.binomialPD,.binomialCD,.poissonPD,.poissonCD]
        case .statistics: [.stats,.regression]
        case .chance: [.dice,.coin]
        case .calculus: [.derivative,.integral,.sigma,.product,.logarithm,.round]
        case .conversions: [.conversion,.angles,.coordinate,.dms]
        }
    }
}

enum SciPage: Hashable, Sendable {
    case cw(CWMenu)
    case keys, home, catalog, group(SciMenu), form(SciTool), result, choice(Int), parameters, memory, format, constants, settings, display
}

struct SciPanel: Sendable {
    var stack = [SciPage]()
    private(set) var drafts: [SciTool:SciForm] = [:]
    var form = SciForm(.polynomial), report = SciReport()
    var history = SciHistory()
    // 复数和进制保留每次算式的进制、格式和结果。翻查时不重算，不改变量或 Ans。
    private struct Replay: Sendable {
        let input: SciForm
        let output: SciReport
    }
    private var replays = [SciTool:[Replay]]()
    private var pendingInput: SciForm?
    private(set) var replayIndex: Int?
    var supportsReplay: Bool { form.tool == .complex || form.tool == .base }
    var replayCount: Int { replays[form.tool]?.count ?? 0 }
    var canGoEarlier: Bool { supportsReplay && (isForm || page == .result) && (replayIndex ?? replayCount) > 0 }
    var canGoLater: Bool {
        guard supportsReplay, page == .result, let i = replayIndex else { return false }
        return i+1 < replayCount || pendingInput != nil
    }
    var replayText: String {
        guard supportsReplay, let text = form.values.first else { return "" }
        if form.tool == .base { return ["DEC","HEX","BIN","OCT"][form.choice("radix")]+"  "+text }
        return text
    }
    mutating func clearReplays() {
        replays.removeAll()
        replayIndex = nil
        pendingInput = nil
    }
    private mutating func archiveResult() {
        pendingInput = nil
        replayIndex = nil
        guard supportsReplay else { return }
        let t = form.tool
        replays[t, default: []].append(Replay(input:form,output:report))
        if replayCount > Calculator.keep { replays[t]?.removeFirst() }
        replayIndex = replayCount-1
    }
    mutating func stepReplay(_ by: Int) {
        guard by == -1 ? canGoEarlier : (by == 1 && canGoLater),
              let items = replays[form.tool] else { return }
        let i = (replayIndex ?? items.count) + by
        if i == items.count, let draft = pendingInput {
            back()
            form = draft
            return
        }
        guard items.indices.contains(i) else { return }
        if isForm { pendingInput = form; stack.append(.result); turned = nil }
        replayIndex = i
        form = items[i].input
        report = items[i].output
        error = nil
    }
    mutating func editReplay(atStart: Bool) {
        guard page == .result && supportsReplay else { return }
        back()
        form.focus(0)
        if atStart { form.offset = 0 }
        form.replace = false
    }

    var shift = false, format = SciFormat.standard, digits = 4
    private(set) var preferred = SciFormat.standard
    /// 眼前这份结果按过「换成小数」「换成分数」。翻看旧结果的时候接着照它写；下一份结果、改了默认写法，都回到默认
    enum Turn: Sendable { case decimal, exact }
    var turned: Turn?
    static func keepingDisplay(_ old: SciPanel) -> Self {
        var p = Self()
        p.digits = old.digits
        p.prefer(old.preferred)
        return p
    }
    mutating func updateDefinitions(_ memory: CalcMemory) {
        for tool in [SciTool.define,.table] {
            drafts[tool]?.entries["line0"] = memory.definitions[.fx]
            drafts[tool]?.entries["line1"] = memory.definitions[.gx]
        }
    }
    mutating func invalidateDefinitions() {
        drafts.removeValue(forKey:.define); drafts.removeValue(forKey:.table)
    }
    mutating func prefer(_ value: SciFormat) {
        guard SciFormat.defaults.contains(value) else { return }
        preferred = value; format = value; turned = nil
    }
    mutating func flip(calc: inout Calculator) {
        guard let now = calc.now else { return }
        if format != .standard {
            format = .standard
            if now.flat { calc.press(.flip) }
        } else if preferred != .standard && !now.flat { format = preferred }
        else { calc.press(.flip) }
    }
    var solverPause: SciSolverPause?
    var error: String?
    var page: SciPage { stack.last ?? .keys }
    /// 填写页开着，或者在它上面打开了菜单、结果
    var filling: Bool { stack.contains { if case .form = $0 { true } else { false } } }
    /// 正看着一份结果，或者从它上面点开了菜单
    var showing: Bool { stack.contains(.result) }
    var isForm: Bool { if case .form = page { return true }; return false }

    mutating func open(_ page: SciPage, calc: Calculator) {
        if page == .keys { basic(); return }
        if page == .home { basic(); clearReplays() }
        if isForm { drafts[form.tool] = form }
        if case .form(let t) = page {
            form = drafts[t] ?? SciForm(t)
            if t == .table || t == .define, drafts[t] == nil {
                form.entries["line0"] = calc.memory.definitions[.fx]
                form.entries["line1"] = calc.memory.definitions[.gx]
            }
            if [.conversion,.angles,.round].contains(t), let v = calc.now?.value {
                form.entries[form.fields[0].id] = v.label
            }
            form.prepare(history)
            form.focus(0)
        }
        error = nil; shift = false
        stack.append(page)
    }
    mutating func back() {
        if page == .result { replayIndex = nil; pendingInput = nil }
        if isForm { drafts[form.tool] = form }
        if !stack.isEmpty { stack.removeLast() }
        shift = false; error = nil
    }
    mutating func basic() {
        replayIndex = nil; pendingInput = nil
        if isForm { drafts[form.tool] = form }
        stack = []; error = nil; shift = false
    }
    // 只改本次解的显示。保留输入、默认复数格式、Ans 和已经保存的寄存器。
    mutating func showRoots(polar: Bool) {
        guard page == .result, !report.equationRoots.isEmpty else { return }
        for (i,root) in report.equationRoots {
            report.rows[i][1] = SciEntry(root.phrase(polar:polar))
        }
        report.polarRoots = polar; shift = false
    }
    func storeRoot(_ row: Int, in name: String, calc: inout Calculator) throws {
        guard page == .result, let root = report.equationRoots[row] else { throw CalcWoe(say:"还没有上一次的结果。") }
        guard CalcMemory.names.contains(name) else { throw CalcWoe(say:"请选择 A 到 F、x、y 或 z。") }
        calc.memory.store(root.value,in:name)
    }
    mutating func finish(_ result: SciReport, calc: inout Calculator, inPlace: Bool = false) throws {
        if !result.definitions.isEmpty {
            var mem = calc.memory
            for (key,source) in result.definitions {
                mem.functions[key] = try Calculator.parse(source,angle:calc.angle)
                mem.definitions[key] = source
            }
            try mem.checkFunctions()
            calc.memory = mem
            let other: SciTool = form.tool == .table ? .define : .table
            drafts[other]?.entries["line0"] = mem.definitions[.fx]
            drafts[other]?.entries["line1"] = mem.definitions[.gx]
        }
        if let m = result.matrix { history.matrix = m }
        if let v = result.vector { history.vector = v }
        if let grid = result.sheet {
            for (id,x) in grid where form.entries[id]?.trimmingCharacters(in:.whitespaces).hasPrefix("=") == false {
                form.entries[id] = x.exactly ?? String(x.d)
            }
        }
        form.record(result,history:&history,calc:&calc)
        if let point = result.coordinate { calc.memory.recordCoordinate(point) }
        report = result
        archiveResult()
        drafts[form.tool] = form
        error = nil; if !inPlace || page != .result { stack.append(.result); turned = nil }
    }
}
