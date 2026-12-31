import Foundation

// 列表输入一项可能要按多次键，例如先输 log( 再补右括号。
// 按本次编辑开始时的 x 和两列答案重排，避免把暂时并入括号的后续行也清掉。
struct SciTableEdit: Sendable {
    private let old: [String], answers: [String:[String]]
    private var leading: Int
    init(_ entries: [String:String]) {
        old = SciData.split(entries["tableX"] ?? "")
        leading = old.count
        var saved = [String:[String]]()
        for id in ["verifyF","verifyG"] {
            if let raw = entries[id], !raw.isEmpty { saved[id] = SciData.split(raw) }
        }
        answers = saved
    }

    mutating func keepPrefix(of source: String, before offset: Int) {
        let left = SciData.split(String(source.prefix(offset)))
        // 连按退格时光标不断左移，之前未改动的前缀也会相应缩短。
        leading = min(leading,left.count - (left.last == "" ? 1 : 0))
    }

    // 同行替换按位置核对。插入或删除使行号偏移时，先固定光标前没有变化的行，
    // 余下部分从末尾匹配，使相同的 x 也能带着各自不同的答案移动。
    private func sourceRows(_ xs: [String]) -> [Int?] {
        if xs.count == old.count { return xs.indices.map { xs[$0] == old[$0] ? $0 : nil } }
        var first = 0
        while first < min(leading,old.count,xs.count), old[first] == xs[first] { first += 1 }
        var positions = old.indices.dropFirst(first).reversed().map { Optional($0) }
        let changes = Array(xs.dropFirst(first).reversed()).difference(from:Array(old.dropFirst(first).reversed()))
        for change in changes {
            switch change {
            case .remove(let i,_,_): positions.remove(at:i)
            case .insert(let i,_,_): positions.insert(nil,at:i)
            }
        }
        return (0..<first).map { Optional($0) } + positions.reversed()
    }

    func align(with raw: String, in entries: inout [String:String], supplied: Set<String> = []) {
        guard !answers.isEmpty, !old.isEmpty else { return }
        let xs = SciData.split(raw)
        // 超出表格上限时保留草稿，交给原有的行数校验，避免为超长粘贴执行差异计算。
        guard xs.count <= 45, old.count <= 45 else { return }
        let rows = sourceRows(xs)
        for (id,values) in answers where !supplied.contains(id) {
            var next = rows.map { index -> String in
                guard let index, values.indices.contains(index), !old[index].isEmpty else { return "" }
                return values[index]
            }
            while next.last == "" { next.removeLast() }
            entries[id] = next.joined(separator:",")
        }
    }
}

extension SciForm {
    func tableResult(_ env: SciEnvironment) throws -> SciReport {
        let raw = values
        guard !raw[0].isEmpty || !raw[1].isEmpty else { throw CalcWoe(say:"请先填写函数。") }
        var local = env, out = SciReport()
        for (i,key) in [CalcCall.fx,.gx].enumerated() where !raw[i].isEmpty {
            local.memory.functions[key] = try Calculator.parse(raw[i],angle:env.angle)
            out.definitions[key] = raw[i]
        }
        try local.memory.checkFunctions()
        if tool == .define {
            for k in [CalcCall.fx,.gx] {
                if let source = out.definitions[k] { out.put(k.rawValue+"(x)",source) }
            }
            out.note = "已存入函数。回到计算，点「目录」调用。"
            return out
        }
        let columns: [Int] = switch choice("columns") {
        case 1: [0]
        case 2: [1]
        case 3: [0,1]
        default: [0,1].filter { !raw[$0].isEmpty }
        }
        guard !columns.contains(where:{ raw[$0].isEmpty }) else { throw CalcWoe(say:"请填写所选择的函数。") }
        let functions = try columns.map { try local.function(raw[$0]) }
        var rows: [[CalcValue?]]
        if choice("series") == 0 {
            let start = try local.value(raw[2]), end = try local.value(raw[3]), step = try local.value(raw[4])
            rows = try local.table(functions,from:start,through:end,by:step)
            // x 记住指定的终值。步长不整除范围时，最后一行可能尚未到终点。
            out.tableEnd = end
            out.tableInputs = rows.compactMap { $0[0]?.modeStorageText }.joined(separator:",")
        } else {
            let xs = try SciData.checked(raw[2],limit:columns.count == 2 ? 30 : 45)
            rows = try xs.map { item in
                let x = try local.value(item)
                return [x] + functions.map { try? $0.value(x) }
            }
        }
        out.header = ["x"] + columns.map { $0 == 0 ? "f(x)" : "g(x)" }
        let check = choice("verify") == 1
        let guesses = columns.map { col in SciData.split(entries[col == 0 ? "verifyF" : "verifyG"] ?? "") }
        if check, guesses.contains(where: { $0.count > rows.count }) {
            throw CalcWoe(say:"预计值的行数不能超过 x 的个数。")
        }
        for (i,row) in rows.enumerated() {
            var shown = [SciEntry]()
            for (j,value) in row.enumerated() {
                if !check || j == 0 {
                    shown.append(value.map { .init($0,decimal:true) } ?? .init("无定义"))
                    continue
                }
                let inputs = guesses[j-1]
                guard inputs.indices.contains(i), !inputs[i].isEmpty else { shown.append(.init("—")); continue }
                guard let guess = try? local.value(inputs[i]) else { throw CalcWoe(say:"请检查第 \(i+1) 行的 \(out.header[j])。") }
                let ok = value.map { SciModeCheck.same($0,guess) } ?? false
                shown.append(SciEntry(verified:ok,number:guess))
            }
            out.rows.append(shown)
        }
        return out
    }

    mutating func stepTable(negative: Bool, env: SciEnvironment) throws {
        guard tool == .table, var table = grid else { return }
        let index = selected/table.columns.count
        guard index > 0 else { throw CalcWoe(say:"请从第二行起使用上行的 x。") }
        let step = try env.value(entries["row2_2"] ?? "1")
        let previous = try env.value(table.row(index-1)[0])
        let x = try previous.plus(negative ? step.negated : step)
        let old = table.row(index)[0], new = x.modeStorageText
        table.contents[table.fields[index*table.columns.count].id] = new
        if !old.isEmpty, old != new { table.clearGuesses(row:index) }    // 空着的头一回填，是给旁边写好的预计值配上
        grid = table
        changed(); focus(index*table.columns.count)
    }

    mutating func clearGuesses() {
        if var data = grid {
            for i in 0..<data.count { data.clearGuesses(row:i) }
            for (id,cells) in data.tucked { data.tucked[id] = Array(repeating:"",count:cells.count) }
            grid = data
        }
        entries["verifyF"] = nil
        entries["verifyG"] = nil
        changed(); focus(selected)
    }
}

extension SciDataGrid {
    mutating func clearGuesses(row: Int) {
        for (i,column) in columns.enumerated() where column.id.hasPrefix("verify") {
            contents[fields[row*columns.count+i].id] = ""
        }
        for id in tucked.keys { tucked[id]![row] = "" }
    }
}
