import Foundation

/// 列输入保留逗号和换行两种习惯，括号里的逗号属于参数，如 log(2,8)。
enum SciData {
    // 相邻浮点数按大小排列。舍入到同一浮点值时，保留原始整数与分数之间的差异。
    static func order(_ a: CalcValue, _ b: CalcValue) -> Int {
        if a.d != b.d { return a.d < b.d ? -1 : 1 }
        return SciModeCheck.order(a,b)
    }
    static func split(_ source: String) -> [String] {
        let source = source.replacingOccurrences(of:"\r\n",with:"\n")
        guard !source.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return [] }
        var depth = 0, output = [String](), item = ""
        for ch in source {
            if ch == "(" || ch == "（" { depth += 1 }
            if ch == ")" || ch == "）" { depth = max(0,depth-1) }
            if depth == 0 && ",，;；\t\n\r".contains(ch) {
                output.append(item.trimmingCharacters(in:.whitespaces)); item = ""
            } else { item.append(ch) }
        }
        output.append(item.trimmingCharacters(in:.whitespaces))
        return output
    }
    static func checked(_ source: String, limit: Int) throws -> [String] {
        let items = split(source)
        guard !items.isEmpty, !items.contains("") else { throw CalcWoe(say:"请逐项填写，列表中不能留空。") }
        guard items.count <= limit else { throw CalcWoe(say:"当前列表最多可填 \(limit) 行。") }
        return items
    }
}

/// 行编辑时每个输入独立保存，正在输入中的括号、逗号不会把后面的数据挤到别行。
struct SciDataGrid: Sendable {
    let columns: [SciField], limit: Int
    private(set) var fields: [SciField] = []
    var contents: [String:String] = [:]
    var full: String?                                                    // 行数满了还往下走过，当时说的那句话
    var tucked: [String:[String]] = [:]                     // 这会儿没露出来的预计值，跟着各自那一行走。比 x 多出来的也留着
    var paired: Int?                                                     // 这一行的 x 是刚从空着填起来的
    private(set) var edition = 0                                         // 插过、删过、排过几次。行挪过了，原来那支笔的撤消就不作数
    var groups: [SciGroup] { [.init(title:"",columns:columns.count,fields:fields)] }
    var count: Int { fields.count/columns.count }

    init(columns: [SciField], raws: [String], limit: Int) throws {
        let source = raws.map(SciData.split)
        self.columns = columns; self.limit = limit
        let count = max(1,source.map(\.count).max() ?? 0)
        guard count <= limit else { throw CalcWoe(say:"当前列表最多可填 \(limit) 行。") }
        for i in 0..<count {
            append(source.indices.map { j in
                source[j].indices.contains(i) ? source[j][i] : (columns[j].id == "freq" && !source[j].isEmpty ? "1" : "")
            })
        }
    }
    private mutating func append(_ row: [String]) {
        let i = count
        for (j,column) in columns.enumerated() {
            let field = SciField("@\(i)/\(j)","\(column.name) \(i+1)","")
            fields.append(field); contents[field.id] = row[j]
        }
    }
    func row(_ i: Int) -> [String] {
        columns.indices.map { contents[fields[i*columns.count+$0].id] ?? "" }
    }
    private mutating func update(_ row: [String], at i: Int) {
        for j in columns.indices { contents[fields[i*columns.count+j].id] = row[j] }
    }
    mutating func insert(_ i: Int, blank: Bool = false) throws {
        guard count < limit else { throw CalcWoe(say:"当前列表最多可填 \(limit) 行。") }
        guard (0...count).contains(i) else { throw CalcWoe(say:"请先选择一行。") }
        // 没露出来的预计值也不能给推出表外，不然再也打不开
        guard i == count || tucked.values.allSatisfy({ ($0.lastIndex { !$0.isEmpty } ?? 0) < limit-1 }) else { throw CalcWoe(say:"当前列表最多可填 \(limit) 行。") }
        edition += 1
        for (id,cells) in tucked where i < count || cells.count == count { tucked[id]!.insert("",at:i) }
        let new = columns.map { $0.id == "freq" ? "1" : blank || $0.id.hasPrefix("verify") ? "" : "0" }
        append(new)
        for k in stride(from:count-1,to:i,by:-1) { update(row(k-1),at:k) }
        update(new,at:i)
    }
    mutating func remove(_ i: Int) {
        guard (0..<count).contains(i) else { return }
        edition += 1
        // 底下那一行空着，删掉它不带走没露出来的那一项：那一项还没配上 x
        if i < count-1 || !blank(i) || i == 0 { for id in tucked.keys { tucked[id]!.remove(at:i); if tucked[id]!.isEmpty { tucked[id] = [""] } } }
        for k in i..<(count-1) { update(row(k+1),at:k) }
        for f in fields.suffix(columns.count) { contents.removeValue(forKey:f.id) }
        fields.removeLast(columns.count)
        if fields.isEmpty { append(Array(repeating:"",count:columns.count)) }
    }
    mutating func sort(column: Int, descending: Bool, env: SciEnvironment) throws {
        guard columns.indices.contains(column) else { throw CalcWoe(say:"请先选择一列。") }
        var tuples = [(n:Int, x:CalcValue, cells:[String])]()
        var filled = count
        while filled > 1, blank(filled-1) { filled -= 1 }                // 底下还没填的行不参加排序
        for i in 0..<filled {
            let cells = row(i)
            let value = cells[column].isEmpty && columns[column].id == "freq" ? "1" : cells[column]
            guard let x = try? env.value(value) else { throw CalcWoe(say:"第 \(i+1) 行没有可排序的值。") }
            tuples.append((i,x,cells))
        }
        tuples.sort { a,b in
            let order = SciData.order(a.x,b.x)
            if order == 0 { return a.n < b.n }
            return descending ? order > 0 : order < 0
        }
        edition += 1
        for (i,t) in tuples.enumerated() { update(t.cells,at:i) }
        for (id,old) in tucked { tucked[id] = tuples.map { old[$0.n] } + old.dropFirst(filled) }
    }
    /// 这一行还没填。频数自己带着 1，不算填过
    func blank(_ i: Int) -> Bool { zip(columns,row(i)).allSatisfy { f,v in v.isEmpty || f.id == "freq" && v == "1" } }
    /// 只列一个函数的时候，另一个函数的预计值不露出来
    mutating func tuck(_ id: String,_ raw: String) {
        let cells = SciData.split(raw)
        guard !cells.isEmpty else { return }
        tucked[id] = (0..<max(count,cells.count)).map { cells.indices.contains($0) ? cells[$0] : "" }
    }
    func write(into entries: inout [String:String]) {
        var n = count
        while n > 0, blank(n-1) { n -= 1 }
        for (id,cells) in tucked { entries[id] = cells.lastIndex { !$0.isEmpty }.map { cells.prefix(max(n,$0+1)).joined(separator:",") } ?? "" }
        for (j,column) in columns.enumerated() {
            var data = (0..<n).map { contents[fields[$0*columns.count+j].id] ?? "" }
            if data.allSatisfy(\.isEmpty) { entries[column.id] = ""; continue }
            if column.id == "freq" { data = data.map { $0.isEmpty ? "1" : $0 } }
            entries[column.id] = data.joined(separator:",")
        }
    }
}

extension SciForm {
    var dataColumns: [SciField] {
        switch tool {
        case .stats,.regression: return layout.fields.filter { ["line0","line1","freq"].contains($0.id) }
        case .binomialPD,.binomialCD,.poissonPD,.poissonCD: return Array(layout.fields.prefix(1))
        case .table where choice("series") == 1: return layout.fields.filter { ["tableX","verifyF","verifyG"].contains($0.id) }
        default: return []
        }
    }
    // 存储的是选中格的数值，
    // 不能要求整张表已填完，也不能把一列逗号分隔的数据当成一个数。
    /// typing：这一格还有没收好的字母（单独一个 e，等着看是不是 exp），存之前会先收好
    func canStoreCell(at index: Int, typing: Bool = false) -> Bool {
        guard fields.indices.contains(index) else { return false }
        let field = fields[index], raw = content(field)
        guard typing || !raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return false }
        if let grid { return !grid.columns[index%grid.columns.count].id.hasPrefix("verify") }
        switch tool {
        case .sheet,.ratio: return true
        case .matrix,.vector,.simultaneous: return field.id.contains("/")
        case .polynomial,.inequality: return field.id.hasPrefix("power")
        case .stats,.regression,.table,.binomialPD,.binomialCD,.poissonPD,.poissonCD:
            return dataColumns.contains(where:{ $0.id == field.id && !$0.id.hasPrefix("verify") }) && SciData.split(raw).count <= 1
        default: return false
        }
    }

    mutating func storeCell(at index: Int, in name: String, calc: inout Calculator) throws {
        guard CalcMemory.names.contains(name) else { throw CalcWoe(say:"请选择 A 到 F、x、y 或 z。") }
        let empty = CalcWoe(say:"请先选择有内容的格子。")
        guard canStoreCell(at:index) else { throw empty }
        let field = fields[index], env = SciEnvironment(angle:calc.angle,memory:calc.memory,ans:calc.ans)
        let value: CalcValue
        if tool == .sheet {
            // 存看得见的那个数：手动模式露着上次重算的，带随机数的再算一遍就变了。正在编辑、看公式的时候按当前输入求值。
            // 自动重算还没跟上的（改了别的格子、改了变量），当场把这一格算新，露着的也换成它，存的和看见的还是同一个
            if index != selected || replace, let displayed = shownValue(field.id), !sheetTools.automatic || sheetTools.current(entries,env) {
                value = displayed
            } else {
                guard let v = try SciSheet(entries,env).values(only:[field.id])[field.id] else { throw empty }
                value = v
                if sheetTools.automatic { sheetTools.put(v,at:field.id,of:entries) }
            }
        } else {
            value = try env.value(content(field))
        }
        calc.memory.store(try env.memory.checked(value),in:name)
    }

    func statsRowLimit(for data: [String:String]) -> Int {
        let paired = tool == .regression || choice("count") == 1
        let weighted = choice("frequency") == 0 && !(data["freq"] ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        return 160/((paired ? 2 : 1)+(weighted ? 1 : 0))
    }
    var dataLimit: Int {
        switch tool {
        case .stats,.regression: 160/max(1,dataColumns.count)
        case .table: choice("columns") == 3 || choice("columns") == 0 && !(entries["line0"] ?? "").isEmpty && !(entries["line1"] ?? "").isEmpty ? 30 : 45
        default: 45
        }
    }
    mutating func openGrid() throws {
        var columns = dataColumns
        guard grid == nil, !columns.isEmpty else { return }
        var limit = dataLimit
        // 频数是可选列。未用频数且原始数据超出带频数的行数时，只在本次编辑里省略空列。
        if columns.last?.id == "freq", statsRowLimit(for:entries) > limit,
           columns.contains(where:{ SciData.split(content($0)).count > limit }) {
            columns.removeLast()
            limit = statsRowLimit(for:entries)
        }
        var data = try SciDataGrid(columns:columns,raws:columns.map(content),limit:limit)
        if tool == .table { for id in ["verifyF","verifyG"] where !columns.contains(where:{ $0.id == id }) { data.tuck(id,entries[id] ?? "") } }
        grid = data
        focus(0)
    }
    mutating func closeGrid() {
        guard let data = grid else { return }
        data.write(into:&entries)
        grid = nil
        focus(0)
    }
    mutating func insertRow(atEnd: Bool) throws {
        guard var data = grid else { return }
        let at = atEnd ? data.count : selected / data.columns.count
        try data.insert(at,blank:atEnd)
        grid = data; changed()
        focus(at*data.columns.count)
    }
    mutating func removeRow() {
        guard var data = grid else { return }
        let at = selected / data.columns.count
        data.remove(at)
        grid = data; changed()
        focus(min(at,data.count-1)*data.columns.count)
    }
    mutating func sortColumn(descending: Bool, env: SciEnvironment) throws {
        guard var data = grid else { return }
        let col = selected%data.columns.count
        try data.sort(column:col,descending:descending,env:env)
        grid = data; changed(); focus(col)
    }
    mutating func clearRows() {
        guard let data = grid else { return }
        for column in data.columns { entries[column.id] = nil }
        for id in data.tucked.keys { entries[id] = nil }
        grid = nil
        changed(); try? openGrid()
    }
    mutating func pasteGrid(_ text: String) throws -> Bool {
        let out = CalcWoe(say:"数据超出当前表格。")
        guard text.count <= 4096 else { throw out }
        var lines = text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n").components(separatedBy:"\n")
        if tool == .sheet {
            if lines.last == "" { lines.removeLast() }
        } else {
            lines.removeAll(where:{ $0.isEmpty })
        }
        let rows = lines.map { $0.components(separatedBy:"\t") }
        guard let width = rows.first?.count, rows.count > 1 || width > 1 else { return false }
        if tool == .sheet {
            let start = selected
            guard fields.indices.contains(start), start/5 + rows.count <= 45,
                  rows.allSatisfy({ start%5 + $0.count <= 5 }) else { throw out }
            var draft = entries
            for (i,row) in rows.enumerated() {
                for (j,value) in row.enumerated() {
                    let key = fields[start+5*i+j].id
                    draft[key] = value.isEmpty ? nil : value
                }
            }
            _ = try SciSheet.remainingBytes(draft)
            entries = draft
            changed(); focus(start)
            return true
        }
        guard var copy = grid else {
            guard fields.indices.contains(selected) else { throw out }
            let key = fields[selected].id, columns = dataColumns
            if let first = columns.firstIndex(where:{ $0.id == key }) {
                guard width+first <= columns.count, rows.allSatisfy({ $0.count == width }) else { throw out }
                var draft = entries
                for j in 0..<width {
                    let id = columns[first+j].id
                    var values = rows.map { $0[j] }
                    if id == "freq" {
                        values = values.map { $0.trimmingCharacters(in:.whitespaces) }
                        values = values.allSatisfy(\.isEmpty) ? [] : values.map { $0.isEmpty ? "1" : $0 }
                    }
                    draft[id] = values.joined(separator:",")
                }
                let limit = tool == .stats || tool == .regression ? statsRowLimit(for:draft) : dataLimit
                let incoming = columns.dropFirst(first).prefix(width)
                guard rows.count <= limit, incoming.allSatisfy({ SciData.split(draft[$0.id] ?? "").count <= limit }) else {
                    throw CalcWoe(say:"当前列表最多可填 \(limit) 行。")
                }
                if tool == .table, key == "tableX", let xs = draft[key] {
                    SciTableEdit(entries).align(with:xs,in:&draft,supplied:Set(incoming.map(\.id)))
                }
                entries = draft
                changed(); focus(selected)
                return true
            }
            // 算式、倍数和矩阵之间有独立的边界，不能用首组的列数定位。
            if [.matrix,.vector,.simultaneous].contains(tool) {
                guard let group = layout.groups.first(where:{ $0.fields.contains(where:{ $0.id == key }) }),
                      let start = group.fields.firstIndex(where:{ $0.id == key }),
                      group.columns > 1 || tool == .matrix && !group.title.isEmpty,
                      rows.allSatisfy({ start%group.columns+$0.count <= group.columns }),
                      start/group.columns+rows.count <= group.fields.count/group.columns else { throw out }
                for (r,row) in rows.enumerated() {
                    for (c,s) in row.enumerated() { entries[group.fields[start+r*group.columns+c].id] = s }
                }
                changed(); focus(selected)
                return true
            }
            return false
        }
        let start = selected/copy.columns.count, col = selected%copy.columns.count
        guard rows.allSatisfy({ $0.count+col <= copy.columns.count }), rows.count+start <= copy.limit else {
            throw CalcWoe(say:"数据超出当前表格。")
        }
        while copy.count < rows.count+start { try copy.insert(copy.count,blank:true) }
        for (r,row) in rows.enumerated() {
            if tool == .table, col == 0, !copy.row(start+r)[0].isEmpty, copy.row(start+r)[0] != row[0] { copy.clearGuesses(row:start+r) }
            for (c,s) in row.enumerated() {
                copy.contents[copy.fields[selected+r*copy.columns.count+c].id] = s
            }
        }
        grid = copy; changed(); focus(selected)
        return true
    }
}
