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
    var hidden: [String:[String]] = [:]                                  // 没显示的预计值，行怎么动它就怎么动
    var groups: [SciGroup] { [.init(title:"",columns:columns.count,fields:fields)] }
    var count: Int { fields.count/columns.count }

    init(columns: [SciField], raws: [String], limit: Int, hidden: [String:[String]] = [:]) throws {
        let source = raws.map(SciData.split)
        self.columns = columns; self.limit = limit; self.hidden = hidden
        let count = max(1,source.map(\.count).max() ?? 0,min(limit,hidden.values.map(\.count).max() ?? 0))    // 藏着的比 x 多，也给它留着行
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
        let new = columns.map { $0.id == "freq" ? "1" : blank || $0.id.hasPrefix("verify") ? "" : "0" }
        append(new)
        for k in stride(from:count-1,to:i,by:-1) { update(row(k-1),at:k) }
        update(new,at:i)
        for (id,list) in hidden where i < list.count { hidden[id]?.insert("",at:i) }
    }
    mutating func remove(_ i: Int) {
        guard (0..<count).contains(i) else { return }
        for k in i..<(count-1) { update(row(k+1),at:k) }
        for (id,list) in hidden where i < list.count { hidden[id]?.remove(at:i) }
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
        for (i,t) in tuples.enumerated() { update(t.cells,at:i) }
        for (id,list) in hidden { hidden[id] = tuples.map { list.indices.contains($0.n) ? list[$0.n] : "" }+list.dropFirst(tuples.count) }
    }
    /// 这一行还没填。频数自己带着 1，不算填过
    func blank(_ i: Int) -> Bool { zip(columns,row(i)).allSatisfy { f,v in v.isEmpty || f.id == "freq" && v == "1" } }
    func write(into entries: inout [String:String]) {
        var n = count
        while n > 0, blank(n-1) { n -= 1 }
        for (j,column) in columns.enumerated() {
            var data = (0..<n).map { contents[fields[$0*columns.count+j].id] ?? "" }
            if data.allSatisfy(\.isEmpty) { entries[column.id] = ""; continue }
            if column.id == "freq" { data = data.map { $0.isEmpty ? "1" : $0 } }
            entries[column.id] = data.joined(separator:",")
        }
        for (id,list) in hidden {
            var list = list                                              // 比 x 多填的也留着，那是他填的字
            while list.last == "" { list.removeLast() }
            entries[id] = list.joined(separator:",")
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
    func canStoreCell(at index: Int) -> Bool {
        guard fields.indices.contains(index) else { return false }
        let field = fields[index], raw = content(field)
        guard !raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return false }
        if let grid { return !grid.columns[index%grid.columns.count].id.hasPrefix("verify") }
        switch tool {
        case .sheet,.ratio: return true
        case .matrix,.vector,.simultaneous: return field.id.contains("/")
        case .polynomial,.inequality: return field.id.hasPrefix("power")
        case .stats,.regression,.table,.binomialPD,.binomialCD,.poissonPD,.poissonCD:
            return dataColumns.contains(where:{ $0.id == field.id && !$0.id.hasPrefix("verify") }) && SciData.split(raw).count == 1
        default: return false
        }
    }

    func storeCell(at index: Int, in name: String, calc: inout Calculator) throws {
        guard CalcMemory.names.contains(name) else { throw CalcWoe(say:"请选择 A 到 F、x、y 或 z。") }
        let empty = CalcWoe(say:"请先选择有内容的格子。")
        guard canStoreCell(at:index) else { throw empty }
        let field = fields[index], env = SciEnvironment(angle:calc.angle,memory:calc.memory,ans:calc.ans)
        let value: CalcValue
        if tool == .sheet {
            // 格子里看见的是上次算好的数，存的就是它：再算一遍，随机数会换掉。正在编辑或看公式时按当前输入求值。
            if sheetTools.showValues, index != selected || replace,
               let displayed = sheetTools.values[field.id] {
                value = displayed
            } else {
                guard let v = try SciSheet(entries,env).values(only:[field.id])[field.id] else { throw empty }
                value = v
            }
        } else {
            value = try env.value(content(field))
        }
        calc.memory.values[name] = try env.memory.checked(value)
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
        var hidden = [String:[String]]()
        if tool == .table {
            for id in ["verifyF","verifyG"] where !columns.contains(where:{ $0.id == id }) {
                if let raw = entries[id], !raw.isEmpty { hidden[id] = SciData.split(raw) }
            }
        }
        grid = try SciDataGrid(columns:columns,raws:columns.map(content),limit:limit,hidden:hidden)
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
    /// 下一格、上一格。一行行填数据的时候，到底了就添一行；绕回头一行，接着填的数会把它盖掉。只有一格就留在原处，接着写
    mutating func hop(_ by: Int) throws {
        if let data = grid, !fields.indices.contains(selected+by) {
            guard by > 0 else { return }
            if data.blank(data.count-1) { focus((data.count-1)*data.columns.count) }      // 这一行还空着，回到它的头一格
            else { try extend(column:0) }
        } else if fields.count > 1 { advance(by) }
    }
    /// 在最后一行往下走。这一行还空着就不添
    mutating func extend(column: Int) throws {
        guard var data = grid, !data.blank(data.count-1) else { return }
        do { try data.insert(data.count,blank:true) } catch { grid?.full = (error as? CalcWoe)?.say; throw error }
        grid = data                                                      // 只是走到底，没有改数，还原照样留着
        focus((data.count-1)*data.columns.count+column)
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
        for id in data.columns.map(\.id)+data.hidden.keys { entries[id] = nil }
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
            if tool == .table, col == 0, copy.row(start+r)[0] != row[0] { copy.clearGuesses(row:start+r) }
            for (c,s) in row.enumerated() {
                copy.contents[copy.fields[selected+r*copy.columns.count+c].id] = s
            }
        }
        grid = copy; changed(); focus(selected)
        return true
    }
}
