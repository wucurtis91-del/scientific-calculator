import Foundation

/// 选中的那一格正在写的一行。跟普通计算用同一套按键和光标：分数上下叠，根号、次方各有自己的格子。
/// 表单里存的仍是文本，各个工具照旧读文本；每按一下就写回去一次。
struct SciPen: Sendable {
    /// 哪个工具的哪一格、认哪些记号。换了一样就得另起一支，不然会把别处写过的撤到这里来
    let tool: SciTool?, field: String, tongue: CalcTongue
    private(set) var calc = Calculator()
    private(set) var text: String
    /// 光标在文本的第几个字之前。套在分数里的时候，算到那个分数前面
    private(set) var offset = 0
    /// 逐项的 x 旁边两列预计值，跟着 x 一起撤
    var beside: SciForm.Beside?
    fileprivate var restored: SciForm.Beside?                            // 刚撤回来的那两列
    private var before: (row: CalcRow, spot: CalcSpot, beside: SciForm.Beside?)?
    fileprivate let edition: Int                                             // 数据表插行、删行、排序以后，换一支新的
    private var spaced = false                                           // 数据列里刚敲过空格，已经替他写上了逗号
    private let limit: Int
    /// 一整列数据最多写这么多样，够 160 个五位数
    static let most = 1200

    init(tool: SciTool? = nil, field: String = "", tongue: CalcTongue, text: String, angle: CalcAngle, scientific: Bool = true, edition: Int = 0) {
        self.edition = edition; self.tool = tool; self.field = field; self.tongue = tongue; self.text = text; offset = text.count
        limit = tongue == .list ? Self.most : CalcLine.most
        calc.cw = true; calc.holding = true; calc.scientificKey = scientific && !tongue.digits; calc.tongue = tongue; calc.setAngle(angle)
        calc.rewrite(CalcRow.reading(text, tongue, angle: angle), limit: limit)
    }
    var row: CalcRow { calc.line.row }
    var spot: CalcSpot { calc.line.spot }
    var empty: Bool { row.isEmpty && calc.pending.isEmpty }
    var atStart: Bool { spot.path.isEmpty && spot.at == 0 }
    var atEnd: Bool { spot.path.isEmpty && spot.at == row.count }
    var canUndo: Bool { before != nil }
    /// 按不进去时说的一句话
    var say: String? { calc.say.map { $0.hasPrefix("这一行写满了") ? "这一格写满了。" : $0 } }

    private func written(_ r: CalcRow) -> String { (tongue == .sheet ? r.parted : r).fieldText }
    private mutating func change(_ f: (inout Calculator) -> Void) {
        let was = (row: row, spot: spot, beside: beside)
        spaced = false
        f(&calc)
        if row != was.row { before = was; text = written(row) }
        if row != was.row || spot != was.spot { measure() }
    }
    // (1/2) 的括号里还有一对括号，只写到一半时比整段还长，不能超出去
    private mutating func measure() { offset = atEnd ? text.count : min(text.count, written(CalcRow(row.prefix(spot.path.first?.i ?? spot.at))).count) }
    /// over：整格重写，旧的先擦掉。算一步，一起撤得回来
    mutating func press(_ keys: [CalcKey], over: Bool = false) {
        let n = limit, me = self
        change { c in
            if over { c.rewrite([], limit: n) }
            for k in keys { for real in me.translated(k, in: c.line) { c.press(real) } }
        }
    }
    mutating func press(_ key: CalcKey, over: Bool = false) { press([key], over: over) }
    mutating func type(_ s: String, over: Bool = false) {
        let n = limit, gap = spaced
        var s = s.filter { !$0.isNewline }
        // 逐项的数据列里，空格当逗号。1, 2 只写一个逗号
        if tongue == .list, !over, s == " " {
            let last = calc.pending.isEmpty ? behind : nil
            if last?.is(.comma) == true || last == nil && calc.pending.isEmpty { return }
            s = ","
            change { $0.type(s) }; spaced = true; return
        }
        if gap, s == "," || s == "，" { spaced = false; return }
        change { c in if over { c.rewrite([], limit: n) }; c.type(s) }
    }
    mutating func take(_ v: CalcValue, over: Bool = false) { let n = limit; change { c in if over { c.rewrite([], limit: n) }; c.take(v) } }
    /// 现成的一段放在光标这儿，分数、根号里也一样。放不下就原样不动，整格重写的也不先擦掉
    mutating func insert(_ add: CalcRow, over: Bool = false) {
        let n = limit
        change { c in
            let old = c
            if over { c.rewrite([], limit: n) }
            c.insert(c.tongue == .sheet ? add.fitted(c.line) : add)
            if let why = c.say { c = old; c.explain(CalcWoe(say: why)) }
        }
    }
    /// 写的是 x 的函数，粘进来的 x 是自变量
    private var ofX: Bool { tool.map([.define, .table, .integral, .derivative, .sigma, .product, .solver].contains) ?? false }
    /// 粘进来的一段。带分数、循环小数这些别处抄来的写法先换成这里认的
    mutating func paste(_ s: String, over: Bool = false) { insert(CalcRow.reading(Self.tidied(s, tongue, variable: ofX), tongue, angle: calc.angle, saved: false), over: over) }
    /// 一整片粘进来，每一格各自这样换过再存
    static func cleaned(_ s: String, _ tongue: CalcTongue, angle: CalcAngle) -> String {
        guard s.contains(where: { !($0.isASCII && $0.isNumber || ".-−,; ".contains($0)) || $0 == " " }) else { return s }
        var p = SciPen(tongue: tongue, text: "", angle: angle)
        p.paste(s); return p.say == nil ? p.text : s
    }
    static func tidied(_ s: String, _ tongue: CalcTongue, variable: Bool = false) -> String {
        if tongue.digits { return s }
        guard tongue == .list else { return Calculator.tidy(Substring(s), times: false, variable: variable) }
        // 一列数用空格隔开的，跟一个一个敲一样，一个空格一项。1 2/3 是带分数，3 + 4 是一项
        return SciData.split(s).map { Calculator.tidy(Substring($0), times: false, list: true).replacingOccurrences(of: "(?<=" + Calculator.itemEnd + #")\s+"# + Calculator.itemStart, with: ",", options: .regularExpression) }.joined(separator: ",")
    }
    /// 引用一格。空着的先写等号；会跟旁边的数连成别的，就给它加上括号
    mutating func refer(_ cell: String) {
        change { c in
            c.collect()
            var add = CalcRow(cell.map { a in a.wholeNumberValue.map { .sign(.digit($0)) } ?? .sign(.word(String(a))) }).fitted(c.line)
            if c.line.empty { add.insert(.sign(.cw(.relation(.equal))), at: 0) }
            c.insert(add)
        }
    }
    mutating func clear() { let n = limit; change { $0.rewrite([], limit: n) } }
    mutating func undo() {
        guard let b = before else { return }
        before = (row, spot, beside)
        calc.rewrite(b.row, limit: limit); calc.place(b.spot); beside = b.beside; restored = b.beside; text = written(row); measure()
    }
    /// 整格在别处换过了（粘了一整列），撤得回 old
    mutating func follow(_ old: SciPen) {
        guard old.tool == tool, old.field == field, old.tongue == tongue, old.edition == edition, old.row != row else { return }
        before = (old.row, old.spot, old.beside)
    }
    mutating func place(_ s: CalcSpot) { change { $0.place(s) } }
    /// 光标放到文本的第 n 个字那里，落在一样东西中间的，停在它后面
    mutating func seek(_ n: Int) {
        var at = row.count
        if n < text.count {
            // 数据列一项一项往后数，数到那一项再逐样看
            var start = 0, length = 0
            for (i, item) in row.enumerated() where item.is(.comma) && tongue == .list {
                let more = written(CalcRow(row[start ..< i])).count
                if length + more >= n { break }
                length += more + 1; start = i + 1
            }
            at = start <= row.count && length >= n ? start : (start ... row.count).first { length + written(CalcRow(row[start ..< $0])).count >= n } ?? row.count
        }
        change { $0.place(CalcSpot(path: [], at: at)) }
    }
    mutating func boundary(after: Bool) { change { $0.boundary(after: after) } }
    mutating func acknowledge() { calc.acknowledge() }
    mutating func turn(_ angle: CalcAngle, scientific: Bool) {
        if calc.angle != angle { calc.setAngle(angle) }
        calc.scientificKey = scientific && !tongue.digits
    }
    var inserting: Bool { get { calc.inserting } set { calc.inserting = newValue } }
    var overwrite: Bool { get { calc.overwrite } set { calc.overwrite = newValue } }
    /// 敲了一半的 si，离开这一格之前收好
    mutating func settle() { if !calc.pending.isEmpty { change { $0.collect() } } }

    private var behind: CalcAtom? { spot.at > 0 ? calc.line.here[spot.at - 1] : nil }
    /// 键盘上的 A 在十六进制里是数位，在表格里是一列
    private func translated(_ k: CalcKey, in line: CalcLine) -> [CalcKey] {
        guard case .variable(let name) = k, tongue.letters.contains(name) else { return [k] }
        let here = line.here; var at = line.spot.at
        guard tongue.digits else { return [.word(name)] }                // 2 后面的 E3：看得见的是 2E3，存的时候写成 2(E3)，不当两千
        while at > 0, here[at - 1].figure || here[at - 1].word.map(tongue.letters.contains) == true { at -= 1 }
        return [.word(tongue == .base(hex: true) || at > 0 && here[at - 1].word == "h" ? name : "[" + name + "]")]
    }
    /// 这一格写不了的，说一声为什么
    func refusal(_ k: CalcKey) -> String? {
        let slip = "请检查符号位置。"
        switch k {
        case .word("i"), .word("∠"): if case .complex = tongue { return nil }; return "这一格只填实数。"
        case .cw(.relation(let r)): return tongue.relations.contains(r.rawValue) ? nil : "这一格不用写关系符。"
        case .cw(.store), .cw(.next), .cw(.quotient), .cw(.convert): return slip
        case .template(.pol), .template(.rec), .call(.pol), .call(.rec): return slip
        case .comma where !tongue.commas:
            let within = spot.path.indices.contains { n in
                switch CalcLine.get(row, spot.path[..<n])[spot.path[n].i] { case .call, .template: true; default: false }
            }
            return within ? nil : "这一格只填一个数。"
        case .template(let f), .call(let f):
            if tongue.digits { return "进制计算只算整数，写不了分数和函数。" }
            switch tongue {
            case .complex, .matrix, .vector: return f.analysisFields == nil ? nil : "这里不能用积分、求导和求和。"
            default: return nil
            }
        case .frac, .square, .power, .root, .nroot, .cube, .reciprocal, .scientific, .dot, .pi, .e, .factorial, .percent, .nPr, .nCr, .cw:
            return tongue.digits ? "进制计算只算整数，写不了分数和函数。" : nil
        default: return nil
        }
    }
}
extension CalcKey {
    /// 接在一个数后面的。选中一格就按它，是接着原来的数写；− 当负号，跟数字一样重新写
    var continues: Bool { switch self { case .sub: false; case .word(let w): CalcTongue.infix.contains(w); default: joins } }
}

/// 键盘上没有、只有这个工具才用的记号
struct SciMark: Hashable, Sendable {
    let text: String, name: String, keys: [CalcKey]
    /// 接在一个数后面的，像 2 的估计值 ŷ。选中一格就点它，也是接着原来的写
    let after: Bool
    init(_ text: String, _ keys: [CalcKey], _ name: String? = nil, after: Bool = false) { self.text = text; self.name = name ?? text; self.keys = keys; self.after = after }
}

extension SciForm {
    var marks: [SciMark] {
        func word(_ s: String) -> SciMark { .init(s, [.word(s)]) }
        func call(_ s: String) -> SciMark { .init(s, [.word(s), .open]) }
        func sign(_ r: CWRelation) -> SciMark { .init(r.rawValue, [.cw(.relation(r))]) }
        let abs = SciMark("abs", [.call(.abs)], "绝对值"), comma = SciMark(",", [.comma], "逗号")
        switch tongue {
        case .plain: return []
        case .list: return [comma]
        case .equation: let x = layout.choices.first?.text ?? "x"; return [sign(.equal)] + (x == "x" ? [] : [.init(x, [.variable(x)], "变量 " + x)])      // x 键盘上就有
        case .complex(let check):
            return (check ? CWRelation.allCases.map(sign) : []) + [word("i"), .init("∠", [.word("∠")], "复数辐角")] + (tool == .polynomial ? [] : ["conj", "arg", "Re", "Im"].map(call) + [abs])
        case .base:
            return (choice("radix") == 1 ? "ABCDEF".map { SciMark(String($0), [.variable(String($0))]) } : []) + ["and", "or", "xor", "xnor"].map(word) + ["not", "neg"].map(call) + ["d", "h", "b", "o"].map(word)
        case .matrix: return linearNames.map(word) + ["Det", "Trn", "Identity", "Ref", "Rref"].map(call) + [abs, comma]
        case .vector: return linearNames.map(word) + [.init("·", [.word("·")], "点积"), comma] + ["UnitV", "Angle"].map(call) + [abs]
        case .statistic: return statisticSymbols.map(statistic)
        case .sheet: return [sign(.equal)] + ["A", "B", "C", "D", "E"].map { .init($0, [.variable($0)]) } + [":", "$"].map(word) + ["Sum", "Mean", "Min", "Max"].map(call)
        }
    }
    /// 一个统计量。P( 后面接着写，t 和回归的估计值跟在一个数后面
    func statistic(_ symbol: String) -> SciMark {
        if symbol.hasSuffix("("), SciNormal.keys.contains(symbol) { return .init(symbol, [.word(String(symbol.dropLast())), .open]) }
        return .init(symbol, [.word("[" + symbol + "]")], after: symbol == "t" || SciRegression.Fit.estimates.contains(symbol))
    }
    /// 选中那一格的一支笔。old 还对得上就接着用，光标、撤消都在；字在别处改过，就从文本重新读
    func pen(_ angle: CalcAngle, scientific: Bool = true, after old: SciPen? = nil) -> SciPen {
        let field = active, raw = field.map(content) ?? "", tongue = tongue, edition = grid?.edition ?? 0
        if let old, old.tool == tool, old.field == field?.id, old.tongue == tongue, old.edition == edition, old.text == raw, replace || old.offset == offset { return old }
        var p = SciPen(tool: tool, field: field?.id ?? "", tongue: tongue, text: raw, angle: angle, scientific: scientific, edition: edition)
        if !replace { p.seek(offset) }
        if let old, old.tool == tool { p.overwrite = old.overwrite }     // 改写开着的，换一格还开着
        return p
    }
    /// 用笔改一下选中的那一格，写回文本。fresh：刚选中这一格，还没动过。按数字是重新写，按乘除、次方是接着写
    mutating func write(with p: inout SciPen, cleared: Bool = false, _ change: (inout SciPen, _ fresh: Bool) -> Void) {
        let fresh = replace, was = p.offset, old = p.text
        p.acknowledge(); p.beside = beside; p.restored = nil
        change(&p, fresh)
        write(p.text, caret: p.offset, from: fresh && !p.text.hasPrefix(old) ? nil : min(was, p.offset), cleared: cleared)
        if let kept = p.restored { beside = kept; p.beside = kept }
    }
    /// 引用：点的那一格写到光标那里。表格放不下就不写
    mutating func refer(to cell: String, with p: inout SciPen) throws {
        var draft = self, pen = p
        draft.write(with: &pen) { pen, _ in pen.refer(cell) }
        if let say = pen.say { throw CalcWoe(say: say) }
        _ = try SciSheet.remainingBytes(draft.entries)
        self = draft; p = pen; sheetTools.selection = nil
    }
    var active: SciField? { let all = fields; return all.indices.contains(selected) ? all[selected] : nil }
    /// 选中的这一格认哪些记号
    var tongue: CalcTongue { active.map(tongue(of:)) ?? .plain }
    func tongue(of f: SciField) -> CalcTongue {
        guard grid == nil else { return .plain }
        switch tool {
        case .complex: return .complex(check: choice("verify") == 1)
        case .base: return .base(hex: choice("radix") == 1)
        case .sheet: return .sheet
        case .solver: return f.id == layout.fields.first?.id ? .equation : .plain
        case .polynomial: return choice("verify") == 1 && !f.id.hasPrefix("power") ? .complex(check: false) : .plain
        default: break
        }
        if f.id == "linearExpression" { return tool == .matrix ? .matrix : .vector }
        if f.id == "statExpression" { return .statistic }
        return dataColumns.contains { $0.id == f.id } ? .list : .plain
    }
    /// 往左右上下走一格。只有一栏的，左右留给光标
    func neighbour(_ dx: Int, _ dy: Int) -> Int? {
        let all = groups.filter { !$0.fields.isEmpty }; var start = 0
        for (g, group) in all.enumerated() {
            let n = group.fields.count, w = max(1, group.columns)
            guard selected < start + n else { start += n; continue }
            if dy == 0 { return w > 1 && fields.indices.contains(selected + dx) ? selected + dx : nil }
            let i = selected - start, next = i + dy * w
            if (0..<n).contains(next) { return start + next }
            guard all.indices.contains(g + dy) else { return nil }
            let other = all[g + dy], m = other.fields.count, k = max(1, other.columns)
            return dy > 0 ? start + n + min(i % w, min(k, m) - 1) : start - m + min((m - 1) / k * k + i % w, m - 1)
        }
        return nil
    }
    /// 后面还有哪一格非填不可却空着。后面没有再从头找
    var nextBlank: Int? {
        let optional: Set<String> = ["freq", "predict", "estimate", "verifyF", "verifyG"], all = fields
        func blank(_ i: Int) -> Bool {
            !optional.contains(all[i].id) && !((tool == .table || tool == .define) && all[i].id.hasPrefix("line")) &&
            content(all[i]).allSatisfy(\.isWhitespace)
        }
        return (Array(all.indices).dropFirst(selected + 1) + Array(all.indices).prefix(selected)).first(where: blank)
    }
    /// 数据表往下走一行，到底了就添一行
    mutating func descend() throws {
        guard let table = grid else { return }
        let w = table.columns.count, col = selected % w
        if selected + w < table.fields.count { focus(selected + w) } else { try extend(col) }
    }
    /// 下一格、上一格。数据表走到底就添一行，绕回头一行的话，接着填的数会把它盖掉。只有一格的留在原处接着写
    mutating func hop(_ by: Int) throws {
        guard let table = grid, !fields.indices.contains(selected + by) else { if fields.count > 1 { advance(by) }; return }
        guard by > 0 else { return }
        if table.blank(table.count - 1) { focus((table.count - 1) * table.columns.count) } else { try extend(0) }
    }
    /// 在最后一行往下添一行。这一行还空着就不添。只是走到底，没有改数，看示例之前自己填的那份照样留着
    private mutating func extend(_ col: Int) throws {
        guard var table = grid, !table.blank(table.count - 1) else { return }
        do { try table.insert(table.count, blank: true) } catch { grid?.full = (error as? CalcWoe)?.say; throw error }
        grid = table; focus((table.count - 1) * table.columns.count + col)
    }
}

extension CalcRow {
    // MARK: 写成文本

    /// 各个工具读的那种文本。写到一半的也照样写出来，算的时候由那个工具说哪里不对
    var fieldText: String {
        var out = "", part = CalcRow(), depth = 0
        func flush() {
            // 单单一个分数不用再包一层括号，1/2 就是 1/2
            if part.count == 1, case .frac(let a, let b) = part[0] { out += a.fraction(over: b) }
            else if part.tenfold, case .call(_, let n)? = part.last { out += CalcRow(part.dropLast()).fieldText + "E" + n.raised(n.fieldText) }
            else { out += (try? part.formulaText(field: true)) ?? "" }
            part = []
        }
        for atom in self {
            if atom.is(.open) { depth += 1 }
            if atom.is(.close) { depth = Swift.max(0, depth - 1) }
            switch atom {
            case .sign(.comma) where depth == 0: flush(); out += ","
            case .sign(.cw(.relation(let r))) where depth == 0: flush(); out += r.rawValue
            default: part.append(atom)
            }
        }
        flush(); return out
    }
    /// 从第 i 样起的一个格子地址到哪儿为止：A1、$B$2。不是地址就没有
    private func address(at i: Int) -> Int? {
        var j = i
        if indices.contains(j), self[j].word == "$" { j += 1 }
        guard indices.contains(j), let w = self[j].word, CalcTongue.sheet.letters.contains(w) else { return nil }
        j += 1
        if indices.contains(j), self[j].word == "$" { j += 1 }
        let digits = j; while indices.contains(j), self[j].figure { j += 1 }
        return j > digits ? j : nil
    }
    /// 表格里 2 后面的 E3 是格子，不是两千；x、Ans 后面的 A1 连着写也认不出来。给地址加上括号
    /// 不补乘号：6÷2A1 先算 2A1，写成 6÷2×A1 就变了
    fileprivate var parted: CalcRow {
        var out = CalcRow(), i = 0
        while i < count {
            let a = self[i], last = out.last
            if let end = address(at: i), last?.word != "$", last?.lettered == true || last?.figure == true && (a.word == "E" || a.word == "$" && self[i + 1].word == "E") {
                out += [.sign(.open)] + self[i ..< end] + [.sign(.close)]; i = end; continue
            }
            if a.word == "E", last?.figure == true { out.append(.sign(.mul)) }      // 行号还没写
            if a.figure, case .sign(.variable)? = last { out.insert(.sign(.open), at: out.count - 1); out.append(.sign(.close)) }      // x2 是 x 乘 2，不是一格
            out.append(a.slots.indices.reduce(a) { $0.with($1, a.slots[$1].parted) }); i += 1
        }
        return out
    }
    /// 整段放到光标这儿，两头的地址会不会跟旁边的数连成别的。会就加上括号
    fileprivate func fitted(_ line: CalcLine) -> CalcRow {
        let here = line.here, at = line.spot.at; var out = self
        if here.indices.contains(at), here[at].figure, let start = indices.last(where: { address(at: $0) == count && ($0 == 0 || self[$0 - 1].word != "$") }) {
            out.append(.sign(.close)); out.insert(.sign(.open), at: start)
        }
        if at > 0, here[at - 1].figure, let end = address(at: 0), contains(where: { $0.word == "E" }), self[0].word == "E" || self[0].word == "$" && self[1].word == "E", !out[0].is(.open) {
            out.insert(.sign(.close), at: end); out.insert(.sign(.open), at: 0)
        }
        return out
    }
    /// 1.5E−4 这样的一个数
    fileprivate var tenfold: Bool { if count > 1, case .call(.exponent, _)? = last { dropLast().allSatisfy(\.figure) } else { false } }
    /// 只有一个数、一个字母、一个格子地址，写在分数线上下时不用括号
    private var plainTerm: Bool {
        let body = first?.word != nil && count > 1 ? dropFirst() : self[...]
        return !isEmpty && (body.allSatisfy(\.figure) || count == 1 && slotless)
    }
    private var slotless: Bool { if case .sign(let s) = self[0] { ![.open, .close, .add, .sub, .minus, .mul, .div, .comma, .percent, .factorial].contains(s) } else { false } }
    func fraction(over b: CalcRow) -> String {
        func side(_ r: CalcRow) -> String { let s = r.shut(r.fieldText); return r.plainTerm ? s : "(" + s + ")" }
        return side(self) + "/" + side(b)
    }

    // MARK: 从文本读回来

    static func reading(_ source: String, _ tongue: CalcTongue, angle: CalcAngle, saved: Bool = true) -> CalcRow {
        let text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        if tongue == .list {
            let items = SciData.split(text).map { reading($0, .plain, angle: angle) }
            return CalcRow(items.enumerated().flatMap { $0.offset == 0 ? $0.element : [.sign(.comma)] + $0.element })
        }
        // 一列上百个数，多半只有数字
        if text.utf8.allSatisfy({ (48 ... 57).contains($0) }) { return text.utf8.map { .sign(.digit(Int($0) - 48)) } }
        guard text.count <= 400, !text.contains(where: \.isNewline) else { return loose(text) }
        var c = Calculator()
        c.cw = true; c.holding = true; c.saved = saved; c.scientificKey = !tongue.digits; c.tongue = tongue; c.setAngle(angle)
        // 专项键区输入的 Ans 是上次结果，不能将大写 A 先读成同名变量。
        c.type(text.replacingOccurrences(of: "Ans", with: "ans", options: .caseInsensitive).replacingOccurrences(of: "d/dx(", with: "diff("))
        guard let row = try? c.fieldRow() else { return loose(text) }
        return row.stacked
    }
    /// 读不懂的写法逐字留着，还能接着改
    private static func loose(_ s: String) -> CalcRow {
        let signs: [Character: CalcSign] = [".": .dot, "+": .add, "-": .sub, "−": .sub, "*": .mul, "×": .mul, "÷": .div, "(": .open, ")": .close, ",": .comma, "π": .pi, "!": .factorial, "%": .percent]
        return s.prefix(SciPen.most).map { c in
            if c.isASCII, let n = c.wholeNumberValue { return .sign(.digit(n)) }
            return .sign(signs[c] ?? .word(String(c)))
        }
    }
    /// 存成文本时添的括号去掉，(1/2) 还是上下叠的二分之一；log(2,8)、root(3,8) 换回带格子的写法
    var stacked: CalcRow {
        var out = CalcRow()
        for (i, atom) in map(\.stacked).enumerated() {
            if case .template(.dms, let parts) = atom, parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.figure) }),
               out.last?.figure != true, !(indices.contains(i + 1) && self[i + 1].figure) {
                for (j, part) in parts.enumerated() where j == 0 || parts[j...].contains(where: { $0 != [.sign(.digit(0))] }) { out += part + [.sign(.cw(.dms))] }
                continue
            }
            out.append(atom)
            guard atom.is(.close) else { continue }
            // 表格里竖排的 Σ 存成 sum(…)，跟求一片格子的 Sum(A1:B2) 同名
            if let open = out.opening, open > 0, out[open - 1].word == "Sum" {
                let parts = CalcRow(out[open + 1 ..< out.count - 1]).fields
                if parts.count == 3, !parts.contains(where: { $0.contains { $0.word == ":" } }) { out.replaceSubrange((open - 1)..., with: [.template(.sigma, parts)]); continue }
            }
            // ((a)÷(b))：普通计算那一页定义函数时存的写法
            if let open = out.opening, let bar = out[open + 1 ..< out.count - 1].splitting(.div) {
                let a = CalcRow(out[open + 1 ..< bar]), b = CalcRow(out[bar + 1 ..< out.count - 1])
                if a.wrapped, b.wrapped { out.replaceSubrange(open + 1 ..< out.count - 1, with: [.frac(a.unwrapped, b.unwrapped)]) }
            }
        }
        // 再看括号里是不是只有一样东西。后面跟着次方的、前面紧挨着数或函数名的，括号有用，留着
        var i = 0
        while i + 2 < out.count {
            // (x²)y、(A)cos：存的时候才添的括号
            if out[i].is(.open), let end = out[i...].firstIndex(where: { $0.is(.close) }), end > i + 1 {
                let inside = CalcRow(out[i + 1 ..< end]), next = out.indices.contains(end + 1) ? out[end + 1] : nil
                if i == 0 || out[i - 1].word == nil || out[i - 1].op, inside.squared(after: i > 0 ? out[i - 1] : nil, before: next) || inside.merged(before: next) {
                    out.remove(at: end); out.remove(at: i); continue
                }
            }
            if out[i].is(.open), !(i > 0 && out[i - 1].figure), let end = out[i...].firstIndex(where: { $0.is(.close) }), CalcRow(out[i + 1 ..< end]).tenfold {
                out.remove(at: end); out.remove(at: i); continue
            }
            if out[i].is(.open), out[i + 2].is(.close), out[i + 1].enclosedWhenStored,
               !(i > 0 && (out[i - 1].figure && !out[i + 1].alphabetic || out[i - 1].word != nil && !out[i - 1].op)) {
                if i + 3 < out.count, case .up = out[i + 3], case .frac = out[i + 1] { i += 1; continue }
                out.replaceSubrange(i ... i + 2, with: [out[i + 1]])
            }
            i += 1
        }
        return out
    }
    /// x²、12² 这样一个数带一个次方，后面还接着东西
    private func squared(after last: CalcAtom?, before next: CalcAtom?) -> Bool {
        guard count > 1, case .up = self[count - 1], let next, !next.op, !next.is(.close) else { return false }
        if case .up = next { return false }
        if next.is(.factorial) || next.is(.percent) { return false }
        let base = dropLast()
        return base.allSatisfy(\.figure) ? last?.figure != true : base.count == 1 && base[0].slots.isEmpty && !base[0].op && !base[0].is(.open) && !base[0].is(.close)
    }
    private func merged(before next: CalcAtom?) -> Bool {
        guard self == [.sign(.variable("A"))], case .call(let f, _)? = next else { return false }
        return Calculator.names.contains { $0.name == "a" + f.rawValue }
    }
    private var opening: Int? {
        var depth = 0
        for i in indices.reversed() {
            if self[i].is(.close) { depth += 1 }
            if self[i].is(.open) { depth -= 1; if depth == 0 { return i } }
        }
        return nil
    }
    /// 整行外面有没有一对括号
    fileprivate var wrapped: Bool { count > 2 && first!.is(.open) && last!.is(.close) && opening == 0 }
    fileprivate var unwrapped: CalcRow { wrapped || count == 2 && self[0].is(.open) && self[1].is(.close) ? CalcRow(dropFirst().dropLast()) : self }
    /// 按最外层的逗号分开
    fileprivate var fields: [CalcRow] {
        var depth = 0, out: [CalcRow] = [[]]
        for a in self {
            if a.is(.open) { depth += 1 }; if a.is(.close) { depth -= 1 }
            if depth == 0, a.is(.comma) { out.append([]) } else { out[out.count - 1].append(a) }
        }
        return out
    }
}
extension ArraySlice<CalcAtom> {
    /// 最外层只有一个这样的符号，在第几个
    fileprivate func splitting(_ s: CalcSign) -> Int? {
        var depth = 0, at: Int?
        for i in indices {
            if self[i].is(.open) { depth += 1 } else if self[i].is(.close) { depth -= 1 }
            else if depth == 0 { guard at == nil, self[i].is(s) else { return nil }; at = i }
        }
        return at
    }
}
extension CalcAtom {
    /// 写成文本是一个字母或者 Ans 的
    fileprivate var lettered: Bool { switch self { case .sign(.variable), .sign(.ans): true; default: false } }
    /// 存成文本时外面会添一层括号的
    fileprivate var alphabetic: Bool { self.is(.e) || self.is(.variable("E")) }
    fileprivate var enclosedWhenStored: Bool {
        switch self { case .frac, .sign(.e), .sign(.variable("E")), .call(.ten, _): true; default: false }
    }
    fileprivate var stacked: CalcAtom {
        switch self {
        case .sign, .kept: return self
        case .frac(let a, let b): return .frac(a.stacked.unwrapped, b.stacked.unwrapped)
        case .up(let r): return .up(r.stacked.unwrapped)
        case .root(let r): return .root(r.stacked)
        case .nroot(let k, let r): return .nroot(k.stacked, r.stacked)
        case .template(let f, let parts): return .template(f, parts.map(\.stacked))
        case .call(let f, let r):
            let parts = r.fields.map(\.stacked)
            if f == .nthRoot, parts.count == 2 { return .nroot(parts[0], parts[1]) }
            return f.templateCount > 1 && parts.count == f.templateCount ? .template(f, parts) : .call(f, r.stacked)
        }
    }
}
