import Foundation

struct SciStoredElement: Sendable {
    let source: String, value: CalcValue
}

extension SciForm {
    var linearNames: [String] {
        let base = tool == .matrix ? "Mat" : "Vct"
        return ["A","B","C","D","Ans"].map { base+$0 }
    }

    // 同一表达式里的每个元素只读一次。只有整次运算成功，才确认本次用到的元素。
    private func register(_ name: String, _ env: SciEnvironment, _ history: SciHistory,
                          _ stored: inout [String:SciStoredElement]) throws -> SciLinearTerm {
        guard linearNames.contains(name) else { throw SciLinearTerm.mismatch }
        if name == "MatAns" || name == "VctAns" {
            if name == "MatAns", let value = history.matrix { return .matrix(value) }
            if name == "VctAns", let value = history.vector { return .vector(value) }
            throw CalcWoe(say:"还没有 \(name)。")
        }
        let vector = tool == .vector
        let h = vector ? 1 : (selections[name+"H"] ?? 1)+1
        let w = vector ? (selections[name+"V"] ?? 0)+2 : (selections[name+"W"] ?? 1)+1
        var rows = [[CalcValue]]()
        for i in 0..<h {
            let row = try (0..<w).map { j -> CalcValue in
                let id = "\(name)/\(i)/\(j)"
                if let saved = stored[id] { return saved.value }
                guard let text = entries[id], !text.isEmpty else {
                    throw CalcWoe(say:"请先填完 \(name) 的第 \(i+1) 行第 \(j+1) 列。")
                }
                let value = try env.value(text)
                stored[id] = .init(source:text,value:value)
                return value
            }
            rows.append(row)
        }
        return try vector ? .vector(.init(rows[0])) : .matrix(.init(rows))
    }

    mutating func confirmElements(_ stored: [String:SciStoredElement]) {
        guard !canRestore else { return }
        // 变量、Ans 及函数在赋值时求值，不随以后的计算改变。保留纯数字表达式与未确认草稿。
        for (id,item) in stored where entries[id] == item.source && item.source.contains(where:\.isLetter) {
            entries[id] = item.value.modeStorageText
        }
    }

    mutating func copyRegister(_ from: String, to: String, env: SciEnvironment, history: SciHistory) throws {
        guard [.matrix,.vector].contains(tool), linearNames.dropLast().contains(to) else { throw SciLinearTerm.mismatch }
        let rows: [[CalcValue]]
        var stored = [String:SciStoredElement]()
        switch try register(from,env,history,&stored) {
        case .matrix(let matrix): rows = matrix.a
        case .vector(let vector): rows = [vector.a]
        default: throw SciLinearTerm.mismatch
        }
        confirmElements(stored)
        changed()
        assignDimensions(to,rows:rows.count,columns:rows[0].count)
        entries = entries.filter { !$0.key.hasPrefix(to+"/") }
        for (i,row) in rows.enumerated() {
            for (j,v) in row.enumerated() { entries["\(to)/\(i)/\(j)"] = v.modeStorageText }
        }
        if let i = layout.choices.firstIndex(where:{ $0.id == "A" }), let slot = linearNames.firstIndex(of:to) {
            choose(i,slot)
        }
        focus(0)
    }

    func linear(_ env: SciEnvironment,_ history: SciHistory) throws -> SciReport {
        var out = SciReport(), label = "结果"
        let op = choice("operation")
        var stored = [String:SciStoredElement]()
        func read(_ i: Int) throws -> SciLinearTerm { try register(layout.choices[i].text,env,history,&stored) }
        func scalar() throws -> SciLinearTerm { try .scalar(env.value(values.last ?? "")) }
        let result: SciLinearTerm
        if op == (tool == .matrix ? 12 : 8) {
            result = try SciLinearTerm.evaluate(entries["linearExpression"] ?? "",env:env) { key in
                try register(key,env,history,&stored)
            }
        } else if tool == .matrix {
            switch op {
            case 0,1,2: result = try read(1).operation(["*","+","-"][op],read(2))
            case 6: result = try scalar().call("identity",nil,env)
            case 7: result = try read(1).operation("^",scalar())
            case 8: result = try read(1).operation("*",scalar())
            default:
                let name = [3:"det",4:"inv",5:"trn",9:"ref",10:"rref",11:"abs"][op] ?? ""
                label = name
                result = try read(1).call(name,nil,env)
            }
        } else {
            switch op {
            case 0,1,2,3:
                label = "A · B"
                result = try read(1).operation(["·","*","+","-"][op],read(2))
            case 4:
                label = "θ · "+env.angle.rawValue
                result = try read(1).call("angle",read(2),env)
            case 5,6:
                label = "|A|"
                result = try read(1).call(op == 5 ? "abs" : "unitv",nil,env)
            default: result = try read(1).operation("*",scalar())
            }
        }
        out.registerValues = stored
        switch result {
        case .matrix(let val):
            out.matrix = val
            out.rows = val.a.map { $0.map { .init($0) } }
            out.note = "MatAns   \(val.h) × \(val.w)"
        case .vector(let val):
            out.vector = val
            out.rows = [val.a.map { .init($0) }]
            out.note = "VctAns"
        case .scalar(let val):
            out.put(label,val); out.ans = val
        }
        return out
    }
}
