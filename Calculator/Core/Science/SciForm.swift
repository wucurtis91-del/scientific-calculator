import Foundation

/// 一个工具只有一份输入说明。触屏、键盘、示例和求值按同样的顺序读字段。
enum SciTool: String, CaseIterable, Sendable {
    case polynomial = "多项式", simultaneous = "联立方程", solver = "数值求解", inequality = "不等式"
    case table = "函数表", define = "定义函数", derivative = "数值求导", integral = "定积分", sigma = "求和", product = "连乘"
    case stats = "统计", regression = "回归", normalPD = "正态 PD", normalCD = "正态 CD", inverseNormal = "反正态"
    case binomialPD = "二项 PD", binomialCD = "二项 CD", poissonPD = "泊松 PD", poissonCD = "泊松 CD"
    case complex = "复数", base = "进制", ratio = "比例", matrix = "矩阵", vector = "向量", sheet = "电子表格"
    case dice = "掷骰子", coin = "抛硬币", coordinate = "坐标转换", dms = "度分秒", random = "随机整数", conversion = "单位换算"
    case logarithm = "任意底对数", angles = "角度换算", round = "四舍五入"
}

struct SciChoice: Sendable {
    let id: String, name: String, items: [String]
    var value: Int
    var text: String { items[value] }
}

struct SciField: Sendable {
    let id: String, name: String, sample: String, initial: String
    init(_ id: String, _ name: String, _ sample: String, _ start: String = "") {
        self.id = id; self.name = name; self.sample = sample; initial = start
    }
}

struct SciGroup: Sendable {
    var title: String
    var columns: Int
    var fields: [SciField]
}

struct SciLayout: Sendable {
    var hint = ""
    var choices: [SciChoice] = []
    var groups: [SciGroup] = []
    var fields: [SciField] { groups.flatMap(\.fields) }
    mutating func group(_ title: String, _ columns: Int, _ fields: [SciField]) {
        groups.append(.init(title:title, columns:columns, fields:fields))
    }
}

struct SciForm: Sendable {
    let tool: SciTool
    private(set) var selections: [String:Int] = [:]
    var grid: SciDataGrid?
    var tableEdit: SciTableEdit?
    var sheetTools = SciSheetTools()
    var sharedVersion = 0
    var trials: SciTrials?
    var rightHandSide: String?
    private var inheritedPolar: Bool?
    func choice(_ id: String) -> Int { layout.choices.first(where:{ $0.id == id })?.value ?? 0 }
    mutating func setPolar(_ polar: Bool) {
        guard tool == .complex || tool == .polynomial, inheritedPolar != polar else { return }
        inheritedPolar = polar
        selections["polarResult"] = polar ? 1 : 0
        rebuild()
    }
    mutating func changed() { priorEntries = nil }
    mutating func clearData() {
        grid = nil; entries = [:]; priorEntries = nil; sheetTools.resetSelection()
        trials = nil; rightHandSide = nil; focus(0)
    }
    var entries: [String:String] = [:]
    var selected = 0, offset = 0, replace = true
    private var priorEntries: [String:String]?
    var canRestore: Bool { priorEntries != nil }
    mutating func toggleExample() {
        closeGrid()
        sheetTools.resetSelection()
        if let saved = priorEntries { entries = saved; priorEntries = nil; focus(0) }
        else { priorEntries = entries; fillExample() }
    }
    var layout: SciLayout
    init(_ tool: SciTool) {
        self.tool = tool; layout = .init()
        rebuild()
    }
    func content(_ field: SciField) -> String { grid?.contents[field.id] ?? entries[field.id] ?? field.initial }
    var groups: [SciGroup] { grid?.groups ?? layout.groups }
    var fields: [SciField] { grid?.fields ?? layout.fields }
    var values: [String] { fields.map { content($0).trimmingCharacters(in:.whitespacesAndNewlines) } }
    var picks: [Int] { layout.choices.map(\.value) }
    mutating func choose(_ i: Int,_ v: Int) {
        guard layout.choices.indices.contains(i), layout.choices[i].items.indices.contains(v) else { return }
        if v == layout.choices[i].value { return }
        closeGrid()
        selections[layout.choices[i].id] = v
        rebuild()
        if canRestore { fillExample() }
        else { focus(0) }
    }
    mutating func fillExample() {
        closeGrid()
        for f in fields { entries[f.id] = f.sample }
        focus(0)
    }
    mutating func focus(_ index: Int) {
        let list = fields
        guard list.indices.contains(index) else { return }
        tableEdit = nil; grid?.full = nil; grid?.paired = nil
        selected = index; offset = content(list[index]).count; replace = true
    }
    mutating func advance(_ by: Int = 1) {
        let n = fields.count
        if n > 0 { focus((selected + by + n)%n) }
    }
    /// 按一颗键。AC、⌫、◀、▶ 是命令，别的照字写进去
    mutating func edit(_ key: String) { write(key,command:key) }
    /// 写进一段现成的字。A × C 写成字正好是 AC，不能当成清空
    mutating func insert(_ text: String) { write(text,command:"") }
    private mutating func write(_ words: String, command key: String) {
        let list = fields
        guard list.indices.contains(selected) else { return }
        let f = list[selected]
        let initial = content(f)
        var text = Array(initial)
        offset = min(max(0,offset),text.count)
        let editStart = key == "⌫" ? max(0,offset-1) : replace ? nil : offset
        if key != "◀" && key != "▶" { priorEntries = nil }
        switch key {
        case "◀": offset = max(0,offset-1)
        case "▶": offset = min(text.count,offset+1)
        case "⌫":
            if offset > 0 { text.remove(at:offset-1); offset -= 1 }
        case "AC": text = []; offset = 0
        default:
            if replace { text = []; offset = 0 }
            let add = Array(words.prefix(max(0,4096-text.count)))
            text.insert(contentsOf:add,at:offset); offset += add.count
        }
        replace = false
        keep(String(text),from:editStart,cleared:key == "AC")
    }
    /// 选中那一格的字换成 raw。start：从原来第几个字起改的，空着就是整格重写。逐项的 x 改了，后面核对的两列跟着对齐
    mutating func write(_ raw: String, caret: Int, from start: Int?, cleared: Bool = false) {
        guard fields.indices.contains(selected) else { return }
        replace = false; offset = min(caret,raw.count)
        guard raw != content(fields[selected]) || cleared else { return }
        priorEntries = nil
        keep(raw,from:start,cleared:cleared)
    }
    private mutating func keep(_ raw: String, from editStart: Int?, cleared: Bool) {
        let f = fields[selected], initial = content(f)
        if var data = grid, let previous = data.contents[f.id] {
            data.contents[f.id] = raw
            if tool == .table, previous != raw, selected%data.columns.count == 0 {
                // 空着的 x 头一回填，是给旁边写好的预计值配上，不清；改掉原来的 x 才清
                let row = selected/data.columns.count
                if previous.isEmpty, !cleared { data.paired = row }
                if data.paired != row { data.clearGuesses(row:row) }
            }
            grid = data
        } else {
            if tool == .table, f.id == "tableX" {
                if cleared {
                    tableEdit = nil
                    entries["verifyF"] = nil; entries["verifyG"] = nil
                } else if raw != initial {
                    if tableEdit == nil { tableEdit = SciTableEdit(entries) }
                    if let editStart { tableEdit?.keepPrefix(of:initial,before:editStart) }
                    tableEdit?.align(with:raw,in:&entries)
                }
            }
            entries[f.id] = raw
        }
    }

    /// 逐项的 x 旁边两列预计值。x 改了它们跟着挪，撤消的时候一起回去。数据表里只管这一行，没露出来的那一列也在内
    struct Beside: Hashable, Sendable { fileprivate let values: [String:String?], tucked: [String:String], paired: Bool }      // paired：这一行的 x 正从空着填起来
    private var besides: [String]? {
        guard tool == .table, fields.indices.contains(selected) else { return nil }
        if let grid {
            let w = grid.columns.count
            return selected%w == 0 && grid.columns[0].id == "tableX" ? (1..<w).map { grid.fields[selected+$0].id } : nil
        }
        return fields[selected].id == "tableX" ? ["verifyF","verifyG"] : nil
    }
    var beside: Beside? {
        get {
            guard let ids = besides else { return nil }
            let row = grid.map { selected/$0.columns.count } ?? 0
            return .init(values:Dictionary(uniqueKeysWithValues:ids.map { ($0,grid == nil ? entries[$0] : grid?.contents[$0]) }),tucked:grid?.tucked.mapValues { $0[row] } ?? [:],paired:grid?.paired == row)
        }
        set {
            guard let newValue, let ids = besides, Set(ids) == Set(newValue.values.keys) else { return }
            for (id,value) in newValue.values { if grid == nil { entries[id] = value } else { grid?.contents[id] = value } }
            if let grid {
                let row = selected/grid.columns.count; self.grid?.paired = newValue.paired ? row : nil
                for (id,value) in newValue.tucked { self.grid?.tucked[id]?[row] = value }
            }
            tableEdit = nil                                              // 下一次改 x，从撤回来的样子重新对
        }
    }

    mutating func assignDimensions(_ id: String, rows: Int, columns: Int) {
        if tool == .matrix { selections[id+"H"] = rows-1; selections[id+"W"] = columns-1 }
        else { selections[id+"V"] = columns-2 }
        rebuild()
    }

    mutating func rebuild() {
        var s = SciLayout()
        let choices = selections
        @discardableResult func pick(_ id: String, _ title: String, _ items: [String], _ first: Int = 0) -> Int {
            let v = min(choices[id] ?? first,items.count-1)
            s.choices.append(.init(id:id, name:title, items:items, value:v))
            return v
        }
        func line(_ name: String,_ sample: String,_ preset: String = "",id key: String? = nil) {
            let id = key ?? "line" + String(s.groups.count)
            s.group("",1,[SciField(id,name,sample,preset)])
        }
        func row(_ labels: [String],_ samples: [String],_ presets: [String] = []) {
            let id = "row\(s.groups.count)"
            s.group("",labels.count,labels.indices.map { SciField(id+"_\($0)",labels[$0],samples[$0],presets.indices.contains($0) ? presets[$0] : "") })
        }
        switch tool {
        case .polynomial,.inequality:
            let degree = pick("degree","方程次数",["二次","三次","四次"])
            let signs = [">","<","≥","≤"]
            let sign = tool == .inequality ? signs[pick("sign","不等号",signs)] : "="
            s.hint = ["ax² + bx + c","ax³ + bx² + cx + d","ax⁴ + bx³ + cx² + dx + e"][degree] + " \(sign) 0"
            let sample = [["1","-5","6"],["1","-6","11","-6"],["1","0","-5","0","4"]][degree]
            let names = ["a","b","c","d","e"]
            s.group("",sample.count,sample.indices.map { SciField("power\(degree+2-$0)",names[$0],sample[$0]) })
            if tool == .polynomial {
                let roots = pick("complexRoots","复数根",["开启","关闭"])
                if roots == 0 { pick("polarResult","形式",["a + bi","r∠θ"]) }
                if degree == 0 {
                    let check = pick("verify","验证",["关闭","两个解","一个解","无实根","最小值","最大值"])
                    if check == 1 { row(["x₁","x₂"],["2","3"]) }
                    if check == 2 { line("x","2",id:"oneRoot") }
                    if check >= 4 {
                        s.group("",2,[.init("vertexX","x","5/2"),.init("vertexY","y","-1/4")])
                    }
                }
            }
        case .simultaneous:
            let n = pick("n","未知数",["二元","三元","四元"])+2
            s.hint = "每行一个方程，缺的系数填 0"
            let symbols = ["x","y","z","w"]
            var cells = [SciField]()
            for i in 0..<n {
                let co = (0..<n).map { j in i == j ? 2 : 1 }
                let answer = (0..<n).reduce(0) { $0+co[$1]*(n-$1) }
                cells += (0...n).map { j in SciField("\(i)/\(j == n ? -1 : j)", j == n ? "=" : symbols[j],String(j == n ? answer : co[j])) }
            }
            s.group("",n+1,cells)
            if n == 2, pick("verify","验证",["关闭","一组解","无解","无穷多解"]) == 1 {
                row(["x","y"],["2","1"])
            }
        case .solver:
            let name = ["x","y","z","A","B","C","D","E","F"][pick("variable","求解",["x","y","z","A","B","C","D","E","F"])]
            s.hint = "从初值附近找一个根。省略等号即求零点。"
            line("方程","\(name)^3-\(name)=2"); line("\(name) 初值","1.5","0")
        case .table,.define:
            s.hint = tool == .table ? "填一个或两个函数。算过后可切到逐项修改 x。" : "用 x 写函数，两栏至少填一栏。"
            line("f(x)","x^2-3x+2"); line("g(x)","2x-1")
            if tool == .table {
                let single = pick("columns","函数",["自动","f(x)","g(x)","f(x), g(x)"])
                let manual = pick("series","x",["范围","逐项"]) == 1
                let check = pick("verify","验证",["关闭","开启"]) == 1
                if manual { line("x","-2,-1,0,1,2,3",id:"tableX") }
                else { row(["起点","终点","步长"],["-2","3","1"],["0","5","1"]) }
                if check {
                    s.hint = "按行填入预计值，用逗号分隔。不会的可留空。"
                    if single != 2 { line("核对 f(x)","12,6,2,0,0,2",id:"verifyF") }
                    if single != 1 { line("核对 g(x)","-5,-3,-1,1,3,5",id:"verifyG") }
                }
            }
        case .derivative,.integral,.sigma,.product:
            s.hint = [.derivative:"d/dx   在指定点求导",.integral:"∫   在两端点之间积分",.sigma:"Σ   每次将 x 增加 1",.product:"Π   每次将 x 增加 1"][tool]!
            line("f(x)","x^2")
            if tool == .derivative { line("x","3") }
            else { row(["下限","上限"],tool == .integral ? ["0","2"] : ["1","5"]) }
        case .stats,.regression:
            let paired = tool == .regression || pick("count","数据",["单变量","双变量"]) == 1
            if tool == .regression {
                let international = choices["order"] == 1
                let i = pick("model","回归",SciRegression.allCases.map { $0.title+"  y = "+$0.equation(international) })
                if i <= 1 { pick("order","系数",["国行","国际"]) }
            }
            let freq = pick("frequency","频数",["可选","关闭"]) == 0
            s.hint = freq ? "同一列用逗号分开。频数留空即每项 1 次。" : "同一列用逗号分开。"
            line("x","1,2,3,4,5")
            if paired { line("y","3,5,7,9,11") }
            if freq { line("频数","1,2,1,2,1",id:"freq") }
            if tool == .regression {
                s.group("",2,[.init("predict","预测 y，填 x","6"),.init("estimate","反求 x，填 y","7")])
            } else if !paired {
                let z = pick("standard","正态",["关闭","给 x 求 t","直接填 t"])
                if z != 0 {
                    line(z == 1 ? "x" : "t",z == 1 ? "2" : "1",id:z == 1 ? "normalX" : "normalT")
                }
            }
            if pick("additional","统计计算",["关闭","开启"]) == 1 {
                line("算式",tool == .stats ? "[Σx]/[n]" : "[a]+[b]",id:"statExpression")
            }
        case .normalPD,.normalCD,.inverseNormal:
            s.hint = [.normalPD:"概率密度  f(x)", .normalCD:"区间概率  P(a ≤ X ≤ b)", .inverseNormal:"左尾概率  P(X ≤ x) = p"][tool]!
            if tool == .normalCD { row(["下界 a","上界 b"],["-1","1"]) }
            else if tool == .inverseNormal { line("概率 p","0.975") }
            else { line("x","0") }
            // 三个入口均先输入均值，再输入标准差。
            row(["μ","σ"],["0","1"],["0","1"])
        case .binomialPD,.binomialCD,.poissonPD,.poissonCD:
            s.hint = ([.binomialPD,.poissonPD].contains(tool) ? "P(X = x)" : "P(X ≤ x)") + "   多个 x 用逗号分开"
            line("x","2")
            if [.binomialPD,.binomialCD].contains(tool) { row(["次数 n","概率 p"],["4","0.5"]) }
            else { line("均值 λ","2") }
        case .complex:
            let check = pick("verify","验证",["关闭","开启"]) == 1
            if !check { pick("polarResult","形式",["a + bi","r∠θ"]) }
            s.hint = check ? "用 = 或 ≠ 核对复数。实数也可比较大小。" : "a + bi 或 r∠θ，角度单位跟随顶栏"
            line(check ? "关系式" : "z",check ? "(3+i)/(1-i)=1+2i" : "(3+i)/(1-i)",id:check ? "verifyZ" : "line0")
        case .base:
            pick("radix","输入",["DEC","HEX","BIN","OCT"])
            s.hint = "32 位整数。混合进制可写 d10+h10+b10+o10。"
            line("算式",["15×37","1F+1","1100 and 1010","70 xor 7"][s.choices[0].value])
        case .ratio:
            let right = pick("ratio","求解",["a ∶ b = c ∶ x","a ∶ b = x ∶ c"]) == 0
            s.hint = right ? "a ∶ b = c ∶ x" : "a ∶ b = x ∶ c"
            row(["a","b","c"],["2","3","8"])
        case .matrix, .vector:
            let vector = tool == .vector
            let op = pick("operation","运算",vector ? Self.vectorOps : Self.matrixOps)
            if !vector && op == 6 {
                s.hint = "阶数填 1 到 4。主对角线为 1，其他位置为 0。"
                line("阶数","3","2",id:"order")
                break
            }
            if op == (vector ? 8 : 12) {
                s.hint = vector ? "选变量编辑向量。算式可使用 VctA 至 VctD、VctAns。" : "选变量编辑矩阵。算式可使用 MatA 至 MatD、MatAns。"
                line("算式",vector ? "UnitV(VctA)" : "Identity(2)+MatA",id:"linearExpression")
            }
            let binary = (vector ? [0,1,2,3,4] : [0,1,2]).contains(op)
            let bank = vector ? ["VctA","VctB","VctC","VctD","VctAns"] : ["MatA","MatB","MatC","MatD","MatAns"]
            let first = pick("A","A",bank)
            let second = binary ? pick("B","B",bank,1) : first
            for (index,n) in (second == first ? [first] : [first,second]).enumerated() {
                let id = bank[n], title = index == 0 ? "A" : "B"
                if n == 4 { continue }
                let h = vector ? 1 : pick(id+"H", title+" 行",["1","2","3","4"],1)+1
                let w = vector ? pick(id+"V", title+" 维",["2","3"])+2 : pick(id+"W",title+" 列",["1","2","3","4"],1)+1
                var cells = [SciField]()
                for i in 0..<h { for j in 0..<w {
                    let v = vector ? j+1+index*w : i == j ? 2+index : 1
                    cells.append(.init("\(id)/\(i)/\(j)",vector ? ["x","y","z"][j] : "\(i+1),\(j+1)",String(v)))
                }}
                s.group(id,w,cells)
            }
            if !vector && op == 7 { line("指数 n","2") }
            if op == (vector ? 7 : 8) { line("倍数 k","3") }
        case .sheet:
            s.hint = "先选格子。公式以 = 开头，如 =Sum(A1:A3)。"
            let samples = ["A1":"3","A2":"4","A3":"5","B1":"=A1^2","B2":"=A2^2","B3":"=A3^2","C1":"=Sum(B1:B3)"]
            var cells = [SciField]()
            for i in 1...45 { for c in "ABCDE" {
                let ref = "\(c)\(i)"
                cells.append(SciField(ref,ref,samples[ref] ?? ""))
            }}
            s.group("",5,cells)
        case .dice,.coin:
            if tool == .dice {
                let n = pick("dice","骰子",["1 颗","2 颗","3 颗"])
                if n == 1 { pick("metric","记录",["点数之和","点数之差"]) }
            } else { pick("coins","硬币",["1 枚","2 枚","3 枚"]) }
            pick("output","显示",["频率","逐次结果"])
            pick("seed","随机",["每次重投","固定 #1","固定 #2","固定 #3"])
            s.hint = "模拟 1 到 250 次。固定序列供应用内复现。"
            line("次数","100","100")
        case .coordinate:
            let mode = pick("polar","方向",["直角 → 极坐标","极坐标 → 直角"])
            row(mode == 0 ? ["x","y"] : ["r","θ"],mode == 0 ? ["3","4"] : ["2","60"])
        case .dms:
            s.hint = "度、分、秒转小数。负角只在度数前加负号。"
            row(["度 °","分 ′","秒 ″"],["35","24","30"],["","0","0"])
        case .angles:
            pick("from","从",CalcAngle.allCases.map(\.rawValue))
            pick("to","到",CalcAngle.allCases.map(\.rawValue),1)
            line("角","90")
        case .random:
            row(["下限","上限"],["1","6"])
        case .conversion:
            let i = pick("unit","单位",SciConversion.all.map(\.name))
            let unit = SciConversion.all[i]
            let reverse = pick("way","方向",[unit.from+" → "+unit.to,unit.to+" → "+unit.from])
            line(reverse == 0 ? unit.from : unit.to,"1")
        case .logarithm:
            s.hint = "logₐ b"
            row(["底数 a","真数 b"],["2","8"])
        case .round:
            row(["数值","小数位数"],["π","3"],["","2"])
        }
        layout = s
    }
    static let matrixOps = ["A × B","A + B","A − B","det A","A⁻¹","Aᵀ","单位矩阵","Aⁿ","k × A","阶梯形 Ref","最简形 Rref","逐项绝对值","矩阵算式"]
    static let vectorOps = ["A · B","A × B","A + B","A − B","夹角","模 |A|","单位向量","k × A","向量算式"]
}
