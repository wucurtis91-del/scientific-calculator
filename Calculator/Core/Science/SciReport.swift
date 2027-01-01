import Foundation

/// 一句话里夹着几个数的答案：a + bi、r∠θ、解集。数本身留着，换成小数时照数重写，不去拆写好的字
struct SciPhrase: Sendable {
    enum Piece: Sendable {
        case word(String), number(CalcValue), coefficient(CalcValue)
        /// 只有近似值的数
        static func near(_ x: Double) -> Self { (try? CalcValue(nil,x)).map(Piece.number) ?? .word(sciText(x)) }
    }
    let pieces: [Piece]
    init(_ pieces: [Piece]) { self.pieces = pieces }
    var numbers: [CalcValue] {
        pieces.compactMap { switch $0 { case .word: nil; case .number(let v), .coefficient(let v): v } }
    }
    /// 几个不一样的数必须看得出不一样：解集的两头，0.1 < x < 0.2 不能写成 0 < x < 0
    var apart = false
    func blurs(_ show: (CalcValue) -> String) -> Bool { apart && [Set(numbers.map(show)).count,Set(numbers.map(\.plain)).count].contains { $0 < Set(numbers.map(\.d)).count } }
    /// 小数最少写几位有效数字，几个不一样的数才分得开
    var places: Int { (10...17).first { n in Set(numbers.map { $0.plain(n) }).count == Set(numbers.map(\.d)).count } ?? 17 }
    /// 每个数照 show 写。i 前面的系数是 1 就不写，写成两项的要括起来：((1+√5)/2)i、(√3+√2)i
    func text(_ show: (CalcValue) -> String) -> String {
        pieces.map { piece in
            switch piece {
            case .word(let s): return s
            case .number(let v): return show(v)
            case .coefficient(let v):
                if v.d == 1 { return "" }
                let s = show(v), two = v.cwSurds != nil || v.shape.map { $0.a != 0 && $0.b != 0 } == true
                return two && s.contains("√") ? "("+s+")" : s
            }
        }.joined()
    }
    var label: String { text(\.label) }
}

struct SciEntry: Sendable {
    let text: String
    var number: CalcValue?
    private(set) var phrase: SciPhrase?
    /// decimal：表格和电子表格的数，本来就写小数
    enum Display: Sendable { case preference, decimal, verification, norm1 }
    private(set) var display = Display.preference
    init(_ text: String) { self.text = text }
    init(_ phrase: SciPhrase) { text = phrase.label; self.phrase = phrase }
    init(verified ok: Bool, number: CalcValue) {
        text = ok ? "True" : "False"
        self.number = ok ? number : nil
        display = .verification
    }
    init(norm1 value: CalcValue) {
        text = SciFormat.norm1.label(value) ?? value.plain
        number = value
        display = .norm1
    }
    init(_ value: CalcValue, decimal: Bool = false) {
        text = decimal ? value.plain : value.label
        number = value
        if decimal { display = .decimal }
    }
    /// 精确写法和小数不是同一串字的那几个数。验证的结论、规定写 Norm 1 的不算
    var exacts: [CalcValue] {
        guard display != .verification, display != .norm1 else { return [] }
        return (number.map { [$0] } ?? phrase?.numbers ?? []).filter { $0.shape != nil && !$0.whole || $0.cwSurds != nil }
    }
    static func numeric(_ x: Double) throws -> Self { try .init(.scalar(x)) }
}

struct SciHistory: Sendable {
    var matrix: SciMatrix?
    var vector: SciVector?
    var shared = SciModeMemory()
}

struct SciReport: Sendable {
    var header: [String] = []
    var rows: [[SciEntry]] = []
    var note = ""
    var definitions: [CalcCall:String] = [:]
    var matrix: SciMatrix?
    var vector: SciVector?
    var complexValue: CalcComplex?
    var equationRoots: [Int:SciEquationRoot] = [:]
    var polarRoots = false
    var complex: SciComplex? { complexValue?.number }
    var sheet: [String:CalcValue]?
    var ans: CalcValue?
    var variable: String?
    var coordinate: CWCoordinate?
    var tableInputs: String?
    var tableEnd: CalcValue?
    var trials: SciTrials?
    var rightHandSide: String?
    var registerValues = [String:SciStoredElement]()
    var tabular: Bool { !header.isEmpty || matrix != nil || vector != nil }
    mutating func put(_ name: String,_ value: CalcValue) { rows.append([.init(name),.init(value)]) }
    mutating func put(_ name: String,_ text: String) { rows.append([.init(name),.init(text)]) }
    mutating func put(_ name: String,_ phrase: SciPhrase) { rows.append([.init(name),.init(phrase)]) }
    mutating func scalar(_ name: String,_ x: Double) throws { put(name,try .scalar(x)) }
    mutating func statistics(_ s: SciStats,_ axis: String) throws {
        try scalar(axis == "x" ? "x̄" : "ȳ",s.mean)
        try scalar("σ"+axis,sqrt(s.variance))
        if let sample = s.sampleVariance { try scalar("s"+axis,sqrt(sample)) }
        try scalar("σ"+axis+"²",s.variance)
        if let sample = s.sampleVariance { try scalar("s"+axis+"²",sample) }
        try scalar("Σ"+axis,s.moment(1))
        try scalar("Σ"+axis+"²",s.moment(2))
        let suffix = axis == "x" ? "" : " "+axis
        try scalar("min "+axis,s.at(0)); try scalar("Q₁"+suffix,s.q1)
        try scalar("Med"+suffix,s.median); try scalar("Q₃"+suffix,s.q3); try scalar("max "+axis,s.at(s.n-1))
    }
}

extension SciForm {
    func run(in env: SciEnvironment, history: SciHistory = .init(), continuing pause: SciSolverPause? = nil) throws -> SciReport {
        if grid != nil {
            var inline = self
            inline.closeGrid()
            return try inline.run(in:env,history:history)
        }
        let fields = fields, raw = values, picks = picks
        var out = SciReport()
        func num(_ i: Int) throws -> CalcValue {
            guard raw.indices.contains(i) else { throw CalcWoe(say:"请先填完所需的数据。") }
            guard !raw[i].isEmpty else { throw CalcWoe(say:"还没填 \(fields[i].name)。") }
            do { return try env.value(raw[i]) }
            catch let bad as CalcFault { throw CalcWoe(say: fields[i].name+"   "+bad.say) }
        }
        func d(_ i: Int) throws -> Double { try num(i).d }
        func whole(_ i: Int,_ range: ClosedRange<Int>) throws -> Int {
            let x = try d(i)
            guard let n = Int(exactly:x), range.contains(n) else {
                throw CalcWoe(say:"\(fields[i].name) 要填 \(range.lowerBound) 到 \(range.upperBound) 的整数。")
            }
            return n
        }
        switch tool {
        case .polynomial,.inequality: return try polynomial(num,env:env)
        case .simultaneous: return try simultaneous(num)
        case .solver:
            let name = layout.choices[0].text
            let halves = raw[0].replacingOccurrences(of:"＝",with:"=").components(separatedBy:"=")
            func mentions(_ row: CalcRow) -> Bool {
                row.contains { node in
                    if case .sign(.variable(let key)) = node { return key == name }
                    return node.slots.contains(where:mentions)
                }
            }
            let expressions = try halves.map { try env.function($0,variable:name) }
            guard expressions.contains(where:{ mentions($0.row) }) else { throw CalcWoe(say:"方程中没有所选的求解变量。") }
            let x = try env.solve(raw[0],guess:pause?.candidate ?? d(1),variable:name)
            // 显示解时固定用 Norm 1，底层仍存未舍入的解。
            let answer = try CalcValue.scalar(x)
            out.rows.append([.init(name),.init(norm1:answer)])
            out.ans = answer; out.variable = name
            let lhs = try expressions[0].value(x).d
            let rhs = try expressions.count == 1 ? 0 : expressions[1].value(x).d
            try out.scalar("左 − 右",lhs-rhs)
            out.note = "从 \(raw[1]) 出发找到的一组解。换初值可找其他根。"
        case .table,.define: return try tableResult(env)
        case .derivative:
            try out.scalar("d/dx",env.function(raw[0]).derivative(d(1)))
            out.note = "x = \(raw[1]) 处的数值导数"
        case .integral:
            try out.scalar("∫",env.function(raw[0]).integral(d(1),d(2)))
            out.note = "从 \(raw[1]) 到 \(raw[2]) 的定积分"
        case .sigma,.product:
            out.put(tool == .sigma ? "Σ" : "Π",try env.function(raw[0]).sum(d(1),d(2),product:tool == .product))
        case .stats,.regression: return try statisticsResult(env)
        case .normalPD,.normalCD,.inverseNormal,.binomialPD,.binomialCD,.poissonPD,.poissonCD:
            return try distributionResult(env)
        case .complex: return try complex(raw[0],env:env)
        case .base:
            let n = try SciBase.evaluate(raw[0],[10,16,2,8][picks[0]],env:env)
            let answer = try CalcValue.scalar(Double(n))
            out.ans = answer
            out.rows.append([.init("DEC"),.init(norm1:answer)])
            for (k,r) in [("HEX",16),("BIN",2),("OCT",8)] { out.put(k,SciBase.format(n,r)) }
        case .ratio:
            let a = try num(0), b = try num(1), c = try num(2)
            guard a.d != 0, b.d != 0, c.d != 0 else { throw CalcWoe(say:"比例的各项不能为 0。") }
            let x = try picks[0] == 0 ? b.times(c).over(a) : a.times(c).over(b)
            out.ans = x; out.put("x",x)
        case .matrix,.vector: return try linear(env,history)
        case .sheet:
            let sheet = SciSheet(entries,env)
            let remaining = try SciSheet.remainingBytes(sheet.cells)
            let values = try sheet.evaluateDependencies()
            guard !sheet.cells.isEmpty else { throw CalcWoe(say:"先在格子里输入数字或公式。") }
            out.note = "剩余 \(remaining) 字节"
            out.header = ["","A","B","C","D","E"]
            out.sheet = values
            for i in 1...45 where "ABCDE".contains(where:{ sheet.cells["\($0)\(i)"] != nil }) {
                out.rows.append([SciEntry(String(i))] + "ABCDE".map { c in
                    let id = "\(c)\(i)"
                    return values[id].map { SciEntry($0,decimal:true) } ?? SciEntry(sheet.cells[id] == nil ? "" : "ERROR")
                })
            }
        case .dice,.coin: return try simulate(whole(0,1...250))
        case .coordinate:
            let p = try CWCoordinate(polar:picks[0] == 0,a:num(0),b:num(1),unit:env.angle,memory:env.memory)
            out.coordinate = p
            out.put(p.polar ? "r" : "x",p.first)
            if let second = p.second { out.put(p.polar ? "θ · "+env.angle.rawValue : "y",second) }
            else { out.put("θ","未定义") }
        case .dms:
            let parts = try raw.map { try Calculator.parse($0,angle:env.angle) }
            let value = try CalcCall.dms.numeric([num(0),num(1),num(2)],parts:parts,rounding:env.memory.rounding)
            out.put("°",try env.memory.checked(value))
        case .angles:
            let from = CalcAngle.allCases[picks[0]], to = CalcAngle.allCases[picks[1]]
            func piValue(_ angle: CalcAngle) throws -> CalcValue { try angle == .radian ? .pi : .scalar(angle.half) }
            out.put(to.rawValue,try num(0).times(piValue(to)).over(piValue(from)))
        case .random:
            out.put("RanInt",try CalcCall.ranInt.numeric([num(0),num(1)],parts:[[],[]],rounding:env.memory.rounding))
        case .conversion:
            let u = SciConversion.all[picks[0]], back = picks[1] == 1
            try out.scalar(back ? u.from : u.to,u.apply(d(0),back))
        case .logarithm:
            _ = try num(0); _ = try num(1)
            out.put("log",try env.value("log((\(raw[0])),(\(raw[1])))"))
        case .round:
            out.put("Rnd",try num(0).roundedToPlaces(whole(1,0...10)))
        }
        // 标量应用和坐标表单沿用普通计算的 Ans 规则，表格与列表不取任意一个单元格。
        if out.ans == nil, !out.tabular, out.rows.count == 1 || out.coordinate != nil {
            out.ans = out.rows.first?.last?.number
        }
        return out
    }
}

extension CalcMemory {
    func checkFunctions() throws {
        func scan(_ row: CalcRow,_ path: Set<CalcCall>) throws {
            for node in row {
                if case .call(let k,_) = node, k == .fx || k == .gx {
                    guard !path.contains(k) else { throw CalcWoe(say:"函数不能循环引用。") }
                    guard let def = functions[k] else { throw CalcWoe(say:"请先定义 \(k.rawValue)(x)。") }
                    try scan(def,path.union([k]))
                }
                for child in node.slots { try scan(child,path) }
            }
        }
        for (key,row) in functions { try Calc.checkSyntax(row); try scan(row,[key]) }
    }
}
