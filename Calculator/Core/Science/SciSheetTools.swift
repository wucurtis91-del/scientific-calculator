import Foundation

/// 常数在确认时固定，公式保留引用。复制时按目标格位移，剪切时沿用原地址。
struct SciSheetTools: Sendable {
    enum Selection: Sendable {
        case reference, fill, constant
    }
    struct Clip: Sendable {
        let source: String, text: String, cut: Bool
    }
    var clipboard: Clip?
    var selection: Selection?
    var automatic = true, showValues = true
    private(set) var values: [String:CalcValue] = [:]
    private var texts: [String:String] = [:]                             // values 是照哪几格的字算出来的
    private var whole: [String:String]?                                  // 整张是照着这些字算的。补算过一格就不算整张了，等下一次重算
    var previewError: String?

    /// 除了格子里的字，还照着哪些变量、函数、单位算的
    private struct Ground: Equatable, Sendable {
        let angle: CalcAngle, variables: [String:CalcValue], functions: [CalcCall:CalcRow], ans: CalcValue?
        init(_ env: SciEnvironment) { angle = env.angle; variables = env.memory.values; functions = env.memory.functions; ans = env.ans }
    }
    private var ground: Ground?
    mutating func show(_ new: [String:CalcValue], of cells: [String:String],_ env: SciEnvironment? = nil) { values = new; texts = cells; whole = cells; ground = env.map(Ground.init); previewError = nil }
    /// 只这一格先算新了
    mutating func put(_ v: CalcValue, at id: String, of cells: [String:String]) { values[id] = v; texts[id] = cells[id]; whole = nil }
    mutating func hide() { values = [:]; texts = [:]; whole = nil }
    /// 这一格上次算出来的数。算过以后又改过字的不作数
    func value(_ id: String, in cells: [String:String]) -> CalcValue? { texts[id] == cells[id] ? values[id] : nil }
    /// 整张算过以后一格都没改过。给了 env 的，变量、函数、单位也得没变过
    func current(_ cells: [String:String],_ env: SciEnvironment? = nil) -> Bool { whole == cells && (env == nil || ground == nil || ground == env.map(Ground.init)) }
    /// 填的就是一个数：照写的留着、照写的露着，点在哪两位中间，光标就落在哪。常数只算十位，写得更长的会舍掉，露着的就得是舍过的
    static func literal(_ s: String) -> Bool {
        guard s.range(of: #"^[−-]?([0-9]+\.?[0-9]*|\.[0-9]+)$"#, options: .regularExpression) != nil else { return false }
        let digits = s.filter(\.isNumber).drop { $0 == "0" }
        return digits.count - digits.reversed().prefix { $0 == "0" }.count <= 10
    }

    mutating func resetSelection() {
        clipboard = nil; selection = nil; previewError = nil; hide()
    }
}

extension SciForm {
    private var selectedCell: String? {
        guard tool == .sheet, fields.indices.contains(selected) else { return nil }
        return fields[selected].id
    }

    mutating func copyCell(cut: Bool, env: SciEnvironment) throws {
        guard let cell = selectedCell else { return }
        let text = (entries[cell] ?? "").trimmingCharacters(in:.whitespaces)
        guard !text.isEmpty else { throw CalcWoe(say:"请先选择有内容的格子。") }
        var source = text
        if !text.hasPrefix("="), let v = try SciSheet(entries,env).values(only:[cell])[cell] {
            source = Self.frozen(text,v)
        }
        sheetTools.selection = nil
        sheetTools.clipboard = .init(source:cell,text:source,cut:cut)
    }

    mutating func pasteCell() throws {
        guard let clip = sheetTools.clipboard, let cell = selectedCell else { return }
        let (x,y) = try SciSheet.address(clip.source)
        let (c,r) = try SciSheet.address(cell)
        var draft = entries
        if clip.cut {
            draft[clip.source] = nil
            draft[cell] = clip.text
        } else {
            draft[cell] = try clip.text.hasPrefix("=") ? SciSheet.shift(clip.text,down:r-y,right:c-x,markInvalid:true) : clip.text
        }
        // 剪切先移除来源再核算容量。失败时原格、目标格和剪贴板都保持原样。
        _ = try SciSheet.remainingBytes(draft)
        entries = draft
        if clip.cut { sheetTools.clipboard = nil }
        sheetTools.selection = nil
        changed(); focus(!clip.cut && r < 45 ? selected+5 : selected)
    }

    mutating func confirmCell(at index: Int? = nil, env: SciEnvironment) throws {
        let row = index ?? selected
        guard tool == .sheet, fields.indices.contains(row), let raw = entries[fields[row].id] else { return }
        let cell = fields[row].id
        let text = raw.trimmingCharacters(in:.whitespaces)
        guard !text.isEmpty else { return }
        _ = try SciSheet.remainingBytes(entries)
        guard !text.hasPrefix("=") else { return }
        if let value = try SciSheet(entries,env).evaluateDependencies(only:[cell])[cell] {
            let frozen = Self.frozen(text,value)
            if entries[cell] != frozen { entries[cell] = frozen }
            if row == selected { focus(selected) }
        }
    }

    // 键盘「填充」只延伸到本列的第一处已有内容之前。与菜单填充共用相对引用、
    // 数值冻结、单格及总容量校验，整批成功后才替换草稿。
    mutating func fillColumn(env: SciEnvironment) throws {
        let start = selected, list = fields
        guard let cell = selectedCell, let raw = entries[cell]?.trimmingCharacters(in:.whitespacesAndNewlines),
              !raw.isEmpty, start+5 < list.count else {
            throw CalcWoe(say:"请先选含有内容且下方有空格的单元格。")
        }
        var end = start
        while end+5 < list.count, content(list[end+5]).isEmpty { end += 5 }
        guard end > start else { throw CalcWoe(say:"下一格已有内容。") }
        var draft = self
        draft.sheetTools.selection = raw.hasPrefix("=") ? .fill : .constant
        try draft.selectCell(end,env:env)
        draft.focus(start)
        self = draft
    }

    mutating func selectCell(_ index: Int, env: SciEnvironment) throws {
        guard let cell = selectedCell, fields.indices.contains(index) else { return }
        guard let selection = sheetTools.selection else {
            if index != selected { try? confirmCell(env:env) }
            focus(index)
            return
        }
        let target = fields[index].id
        if selection == .reference {
            var p = pen(env.angle)
            try refer(to:target,with:&p)
            return
        }
        let (x,y) = try SciSheet.address(cell)
        let (endX,endY) = try SciSheet.address(target)
        guard x <= endX, y <= endY else { throw CalcWoe(say:"终点应在所选格子的右边或下方。") }
        let source = (entries[cell] ?? "").trimmingCharacters(in:.whitespaces)
        guard !source.isEmpty else { throw CalcWoe(say:"请先填入要复制的值或公式。") }
        let expression = source.hasPrefix("=") ? String(source.dropFirst()) : source
        guard !expression.trimmingCharacters(in:.whitespaces).isEmpty else { throw CalcWoe(say:"请先填入要复制的值或公式。") }
        // 数值填充先依相对地址展开，再逐格固定常数。不能将整批临时当成公式计费。
        let formula = selection == .constant ? expression : "=" + expression
        var draft = entries, filled = [String]()
        for r in y...endY {
            for c in x...endX {
                let id = try SciSheet.label(c,r)
                draft[id] = try SciSheet.shift(formula,down:r-y,right:c-x)
                filled.append(id)
            }
        }
        // 先整批求值，再固定各行的值，某项错误不会留下部分填好的数据。
        let values = try SciSheet(draft,env).values(only:filled)
        if selection == .constant {
            for key in filled {
                if let v = values[key] { draft[key] = Self.frozen(draft[key] ?? "",v) }
            }
        }
        entries = draft
        sheetTools.selection = nil
        changed(); focus(index)
    }

    mutating func refreshSheet(env: SciEnvironment) throws {
        let values = try SciSheet(entries,env).values()
        sheetTools.show(values,of:entries,env)
    }
    /// 常数定下来写成什么。填的就是一个数的不改写，12.34 不变成 617/50
    private static func frozen(_ text: String,_ v: CalcValue) -> String { SciSheetTools.literal(text) ? text : v.written }
    /// 表格里「看数值」：这一格露着哪个数。格子、正在写的那一行右头、存进变量，都用这一个
    func shownValue(_ id: String) -> CalcValue? { tool == .sheet && sheetTools.showValues ? sheetTools.value(id,in:entries) : nil }
}
