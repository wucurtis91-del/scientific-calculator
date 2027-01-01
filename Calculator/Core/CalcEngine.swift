import Foundation

/// 计算器里算的那一半，不碰界面。checks/calc.cjs 单独编它：手写的一百多条，加两万条随机式子跟另写的一份对
///   Calculator   按一颗键 press(.sin)，敲键盘 type("2√3/5")，粘东西 paste(…)。正在写的那一行、上面几行、答案、读不通时的一句话都在里面
///   CalcLine     正在写的那一行：一棵能改的树（分数、根号、次方各是一格一格的），加一个光标
///   CalcValue    算出来的数：能精确的带着精确值，不然只有小数
/// 方程、函数表等模式共用这套输入和运算。微积分只求指定点或区间上的数值。

// MARK: 键

enum CalcKey: Hashable, Sendable {
    case digit(Int), dot, minus, add, sub, mul, div, open, close, frac, square, power, root, nroot, pi, ans, call(CalcCall), template(CalcCall)
    case factorial, percent, nPr, nCr, comma, variable(String), e, reciprocal, cube, scientific
    case back, clear, left, right, up, down, flip, angle, equals
    case cw(CWMark)
    case word(String)                                                    // 专项里的记号：i、∠、MatA、[Σx]。普通计算那一页用不上
    /// 答案亮着的时候按它：从刚才的结果接着算，还是写新的一行，还是不往式子里添东西
    var joins: Bool { switch self { case .cw(let mark): mark != .random; case .add, .sub, .mul, .div, .frac, .square, .power, .factorial, .percent, .nPr, .nCr, .reciprocal, .cube, .scientific: true; default: false } }
    var writes: Bool { switch self { case .back, .clear, .left, .right, .up, .down, .flip, .angle, .equals: false; default: true } }
}
enum CalcCall: String, Hashable, Sendable, CaseIterable { case sin, cos, tan, asin, acos, atan, log, ln, ten, exp
    case abs, cbrt, sinh, cosh, tanh, asinh, acosh, atanh, fx = "f", gx = "g"
    case exponent = "×10^"
    case integral, diff, sigma = "sum", product = "prod"
    var analysisFields: Int? {
        switch self { case .integral,.sigma,.product: 3; case .diff: 2; default: nil }
    }
    var templateCount: Int { self == .log ? 2 : analysisFields ?? numericArguments ?? 1 }
    case gcd = "GCD", lcm = "LCM", integer = "Int", floor = "Intg", rnd = "Rnd", rndFix = "RndFix"
    case pol = "Pol", rec = "Rec"
    case repeatPart = "rep", ranInt = "RanInt", mixed = "mix", dms, nthRoot = "root"
}

enum CalcAngle: String, CaseIterable, Sendable {
    case degree = "DEG", radian = "RAD", gradian = "GRA"
    func validateCW(_ x: Double, exact: CalcRatio? = nil) throws {
        func reaches(_ n: Int128, _ d: Int128 = 1) -> Bool {
            let limit = Double(n)/Double(d)
            guard abs(x) == limit, let exact else { return abs(x) >= limit }
            // 比界限略小的角，转 Double 时也可能正好等于它。
            let magnitude = exact.n < 0 ? exact.negated : exact
            guard let difference = magnitude.plus(CalcRatio(-n,d)!) else { return true }
            return difference.n >= 0
        }
        switch self {
        case .degree where reaches(9_000_000_000):
            throw CalcWoe(say:"角度的绝对值必须小于 9 × 10⁹。")
        case .radian where reaches(1_570_796_327,10):
            throw CalcWoe(say:"弧度的绝对值必须小于 157079632.7。")
        case .gradian where reaches(10_000_000_000):
            throw CalcWoe(say:"百分度的绝对值必须小于 10¹⁰。")
        default: break
        }
    }
    var half: Double { switch self { case .degree: 180; case .radian: .pi; case .gradian: 200 } }
    var title: String { switch self { case .degree: "角度"; case .radian: "弧度"; case .gradian: "百分度" } }
    func radians(_ x: Double) -> Double { x * (.pi / half) }
    func units(_ x: Double) -> Double { x * (half / .pi) }
}

/// Ans 和九个变量共用的精确值。实数和虚数部分各自保留原分数、根式，不经过显示文本。
struct CalcComplex: Hashable, Sendable {
    let real: CalcValue, imaginary: CalcValue
    struct Polar: Sendable {
        let radius: CalcValue, angle: CalcValue, unit: CalcAngle
    }
    let polarSource: Polar?
    init(real: CalcValue, imaginary: CalcValue, polarSource: Polar? = nil) {
        self.real = real; self.imaginary = imaginary; self.polarSource = polarSource
    }
    // 极坐标只用于后续计算。同一组直角坐标用两种方式输入仍是同一个值。
    static func == (a: Self, b: Self) -> Bool { a.real == b.real && a.imaginary == b.imaginary }
    func hash(into hasher: inout Hasher) { hasher.combine(real); hasher.combine(imaginary) }
}

struct CalcMemory: Sendable {
    static let names = ["A","B","C","D","E","F","x","y","z"]
    var values: [String: CalcValue] = [:] {
        didSet {
            // 函数代入、求解器、坐标转换和 →A 都沿用实数赋值入口。
            guard !complexValues.isEmpty else { return }
            for key in values.keys where complexValues[key] != nil { complexValues[key] = nil }
        }
    }
    private(set) var complexValues: [String:CalcComplex] = [:]
    /// 每个变量亲手存过几回。换单位重算的时候，后来又存过的不能盖掉，哪怕存的是同一个数
    private(set) var writes: [String:Int] = [:]
    fileprivate(set) var answer: CalcComplex?
    var complexAns: CalcComplex? {
        guard let answer, answer.imaginary.d != 0 else { return nil }
        return answer
    }
    var rounding = CWRounding.normal
    var cw = false
    var sampling = false
    var functions: [CalcCall: CalcRow] = [:]
    var definitions: [CalcCall: String] = [:]

    /// 用于实数变量的展示。计算入口使用 realValue，不能将复数当作未赋值的零。
    func read(_ name: String) -> CalcValue { values[name] ?? CalcValue(.zero) }
    private func nonReal(_ key: String) -> CalcWoe {
        CalcWoe(say:"\(key) 是复数。请切换到复数模式，或先存入实数。")
    }
    func realValue(_ name: String) throws -> CalcValue {
        guard complexValues[name] == nil else { throw nonReal(name) }
        return read(name)
    }
    func realAnswer(_ prior: CalcValue?) throws -> CalcValue {
        guard complexAns == nil else { throw nonReal("Ans") }
        guard let value = prior ?? answer?.real else { throw CalcWoe(say:"还没有上一次的结果。") }
        return value
    }
    // 选中的单个方程根可直接存入变量，不需要先覆盖 Ans。
    mutating func store(_ value: CalcValue, in name: String) { writes[name,default:0] += 1; values[name] = value }
    mutating func store(_ value: CalcComplex, in name: String) {
        guard Self.names.contains(name) else { return }
        writes[name,default:0] += 1
        if value.imaginary.d == 0 { values[name] = value.real }
        else {
            values[name] = nil
            complexValues[name] = value
        }
    }
    mutating func recordCoordinate(_ point: CWCoordinate) {
        // 原点的极角未定义，写入 nil 不会触发实数键覆盖，需同时丢弃旧的虚部。
        if point.second == nil { complexValues["y"] = nil }
        point.record(in:&self)
    }
    fileprivate mutating func clearRegisters() {
        values.removeAll(); complexValues.removeAll(); answer = nil
    }
    mutating func restoreRegisters(from prior: Self) {
        values = prior.values; complexValues = prior.complexValues; answer = prior.answer
    }
}

// MARK: 写着的那一行

typealias CalcRow = [CalcAtom]
enum CalcSign: Hashable, Sendable {                                      // minus 是负号，sub 是减号
    case digit(Int), dot, minus, add, sub, mul, div, open, close, pi, e, ans, factorial, percent, nPr, nCr, comma, variable(String)
    case cw(CWMark), word(String)
    var figure: Bool { switch self { case .digit, .dot: true; default: false } }
}
/// 一行里的一样东西
indirect enum CalcAtom: Hashable, Sendable {
    case sign(CalcSign), frac(CalcRow, CalcRow), up(CalcRow), root(CalcRow), nroot(CalcRow, CalcRow)                 // up 是右上角那一格，管它前面那样东西
    case template(CalcCall, [CalcRow])
    case call(CalcCall, CalcRow), kept(CalcValue)                        // kept：上面算过的一个数，整个拿下来用
    /// 里头能写字的几格
    var slots: [CalcRow] { switch self { case .sign, .kept: []; case .template(_,let parts): parts; case .frac(let a, let b), .nroot(let a, let b): [a, b]; case .up(let a), .root(let a), .call(_, let a): [a] } }
    func with(_ i: Int, _ r: CalcRow) -> CalcAtom {
        switch self {
        case .sign, .kept: self
        case .frac(let a, let b): i == 0 ? .frac(r, b) : .frac(a, r)
        case .nroot(let a, let b): i == 0 ? .nroot(r, b) : .nroot(a, r)
        case .up: .up(r)
        case .root: .root(r)
        case .call(let f, _): .call(f, r)
        case .template(let f,let parts): .template(f,parts.enumerated().map { $0.offset == i ? r : $0.element })
        }
    }
    var size: Int { slots.reduce(1) { $0 + $1.size } }
    /// 加减乘除，负号也算
    var op: Bool { if case .sign(.cw(let m)) = self { m.infixMark } else if case .sign(.word(let w)) = self { CalcTongue.infix.contains(w) } else if case .sign(let s) = self { [.minus, .add, .sub, .mul, .div, .nPr, .nCr, .comma].contains(s) } else { false } }
    func `is`(_ s: CalcSign) -> Bool { self == .sign(s) }
    /// 一下就撤得掉的：一个字、空着的壳、只写了一个数的次方
    fileprivate var small: Bool { if case .up(let r) = self, r.count == 1, r[0].slots.isEmpty { true } else { slots.allSatisfy(\.isEmpty) } }
}
extension CalcRow {
    var size: Int { reduce(0) { $0 + $1.size } }
    /// 这一行会不会抽随机数，用到的 f、g 也往里看
    func rolls(_ functions: [CalcCall: CalcRow],_ seen: Set<CalcCall> = []) -> Bool { contains { atom in
        if atom.is(.cw(.random)) { return true }
        switch atom {
        case .call(let f,_),.template(let f,_):
            if f == .ranInt { return true }
            if !seen.contains(f), functions[f]?.rolls(functions,seen.union([f])) == true { return true }
        default: break
        }
        return atom.slots.contains { $0.rolls(functions,seen) }
    } }
    /// 科学记数法右上角填得了的：一位或两位整数，可以带正负号
    var exponent: Bool {
        let rest = dropFirst(first?.is(.minus) == true || first?.is(.sub) == true || first?.is(.add) == true ? 1 : 0)
        return (1...2).contains(rest.count) && rest.allSatisfy { if case .sign(.digit) = $0 { true } else { false } }
    }
    /// 换了角度单位，答案会不会跟着变
    func turns(_ functions: [CalcCall: CalcRow],_ seen: Set<CalcCall> = []) -> Bool { contains { atom in
        if case .sign(.cw(.angle)) = atom { return true }
        switch atom {
        case .call(let f,_),.template(let f,_):
            if [.sin,.cos,.tan,.asin,.acos,.atan,.pol,.rec].contains(f) { return true }
            if !seen.contains(f), functions[f]?.turns(functions,seen.union([f])) == true { return true }
        default: break
        }
        return atom.slots.contains { $0.turns(functions,seen) }
    } }
    /// 里头套了几层
    var deep: Int { map { $0.slots.isEmpty ? 0 : 1 + ($0.slots.map(\.deep).max() ?? 0) }.max() ?? 0 }
    var performsAnalysis: Bool {
        contains { item in
            switch item {
            case .call(let f,_),.template(let f,_):
                if f.analysisFields != nil { return true }
            default: break
            }
            return item.slots.contains(where: \.performsAnalysis)
        }
    }
    fileprivate var uses: Bool { contains { a in
        if case .call(.ranInt,_) = a { return true }
        if case .template(.ranInt,_) = a { return true }
        return a.is(.ans) || a.is(.cw(.random)) || a.slots.contains(where: \.uses)
    } }
}
/// 光标在哪：从外往里走哪几步，在那一格的第几样东西前面
struct CalcSpot: Hashable, Sendable { struct Step: Hashable, Sendable { let i: Int, slot: Int }; var path: [Step] = [], at = 0 }

struct CalcLine: Hashable, Sendable {
    private(set) var row: CalcRow = []
    private(set) var spot = CalcSpot()
    static let most = 160, deepest = 7                                   // 一行最多这么多样，最多套这么多层。再按就不动，免得排版排不下、算的时候栈不够
    /// 写的一样，光标也在同一处
    func same(_ l: CalcLine) -> Bool { row == l.row && spot == l.spot }
    private(set) var limit = CalcLine.most                               // 一整列数据写在一行里，放宽到这么多样。套几层不放宽
    init(_ r: CalcRow = [], limit: Int = CalcLine.most) { row = r; spot.at = r.count; self.limit = limit }
    var empty: Bool { row.isEmpty }
    /// 光标在的那一格
    var here: CalcRow { Self.get(row, spot.path[...]) }
    static func get(_ r: CalcRow, _ p: ArraySlice<CalcSpot.Step>) -> CalcRow { guard let s = p.first else { return r }; return get(r[s.i].slots[s.slot], p.dropFirst()) }
    private static func set(_ r: CalcRow, _ p: ArraySlice<CalcSpot.Step>, _ f: (inout CalcRow) -> Void) -> CalcRow {
        var r = r; guard let s = p.first else { f(&r); return r }
        r[s.i] = r[s.i].with(s.slot, set(r[s.i].slots[s.slot], p.dropFirst(), f)); return r
    }
    private mutating func edit(_ f: (inout CalcRow) -> Void) { row = Self.set(row, spot.path[...], f) }
    /// 光标挪到这里。式子已经改过、那个地方没有了的，不动
    mutating func move(_ s: CalcSpot) {
        var r = row; for p in s.path { guard r.indices.contains(p.i), r[p.i].slots.indices.contains(p.slot) else { return }; r = r[p.i].slots[p.slot] }
        if (0...r.count).contains(s.at) { spot = s }
    }
    /// 放一样东西在光标这儿。into：光标跟着进它的第几格
    mutating func put(_ a: CalcAtom, into: Int? = nil) {
        guard row.size + a.size <= limit, spot.path.count + [a].deep <= Self.deepest else { return }
        let at = spot.at; edit { $0.insert(a, at: at) }
        if let into { enter(at, into, a.slots[into].count) } else { spot.at += 1 }
    }
    /// 一整段放在光标这儿，光标停在它后面。放不下就一样也不放
    mutating func put(_ r: CalcRow) -> Bool {
        guard row.size + r.size <= limit, spot.path.count + r.deep <= Self.deepest else { return false }
        let at = spot.at; edit { $0.insert(contentsOf: r, at: at) }; spot.at += r.count; return true
    }
    private mutating func enter(_ i: Int, _ slot: Int, _ at: Int) { spot.path.append(.init(i: i, slot: slot)); spot.at = at }
    /// 分数键：光标前面有数，就把它拿上去当分子，光标到分母里。省了乘号的一串（2√3）整个拿：先乘后除是一样的
    mutating func over() {
        let r = here, n = reach(r), at = spot.at
        guard n < at else { put(.frac([], []), into: 0); return }
        guard spot.path.count + 1 + CalcRow(r[n..<at]).deep <= Self.deepest, row.size < limit else { return }
        edit { $0.replaceSubrange(n..<at, with: [.frac(CalcRow(r[n..<at]), [])]) }; enter(n, 1, 0)
    }
    /// 光标前面连着的那一串从哪儿起：碰到加减乘除、没配上的左括号就停
    private func reach(_ r: CalcRow, _ end: Int? = nil) -> Int {
        let end = end ?? spot.at; var i = end, deep = 0
        while i > 0 { let a = r[i - 1]; if a.is(.close) { deep += 1 } else if a.is(.open) { if deep == 0 { break }; deep -= 1 } else if a.op, deep == 0 { break }; i -= 1 }
        return deep == 0 ? i : end
    }
    /// 光标前面那个数是复数的辐角。2∠30/3 先算 2∠30，不能把 30 单独拿去当分子
    var turned: Bool {
        let r = here; var end = spot.at
        while true {
            var i = reach(r, end); guard i < end else { return false }
            while i > 0, r[i - 1].is(.minus) || r[i - 1].is(.sub) || r[i - 1].is(.add) { i -= 1 }            // 2∠−30/3 的正负号也是辐角的
            guard i > 0 else { return false }
            if r[i - 1].is(.word("∠")) { return true }
            guard r[i - 1].is(.div) else { return false }                               // 2∠30/2/5 从左往右除
            end = i - 1
        }
    }
    /// 这一格里光标前面还有没配上的左括号
    var opened: Bool { Self.opened(here, spot.at) }
    private static func opened(_ r: CalcRow, _ at: Int) -> Bool { r[..<at].reduce(0) { $1.is(.open) ? $0 + 1 : $1.is(.close) ? max(0, $0 - 1) : $0 } > 0 }
    /// 右括号：这一格里配不上，就往外找。在 sin( ) 里就是写完了走出来；外面几层都没有，照样写下，算的时候告诉他多了一个
    mutating func close() {
        if !opened { for n in spot.path.indices.reversed() {
            let i = spot.path[n].i, up = Self.get(row, spot.path[..<n]), called = switch up[i] { case .call,.template: true; default: false }
            guard called || Self.opened(up, i) else { continue }
            spot.path.removeSubrange(n...); spot.at = i + 1; if called { return }; break
        } }
        put(.sign(.close))
    }
    /// 光标那里刚添了几样，原来那一行里的 s 现在在哪
    func shifted(_ s: CalcSpot, since old: CalcLine) -> CalcSpot {
        var s = s
        for n in 0...min(s.path.count, spot.path.count, old.spot.path.count) where s.path.prefix(n) == spot.path.prefix(n) && s.path.prefix(n) == old.spot.path.prefix(n) {
            let more = Self.get(row, s.path.prefix(n)).count - Self.get(old.row, s.path.prefix(n)).count
            guard more > 0 else { continue }
            let from = n < spot.path.count ? spot.path[n].i : spot.at - more
            if n < s.path.count { if s.path[n].i >= from { s.path[n] = .init(i: s.path[n].i + more, slot: s.path[n].slot) } } else if s.at >= from { s.at += more }
            break
        }
        return s
    }
    /// 走到这一层外面，停在它后面
    mutating func leave() { if let s = spot.path.popLast() { spot.at = s.i + 1 } }
    mutating func left() {
        if spot.at > 0 { let i = spot.at - 1, s = here[i].slots; if let last = s.last { enter(i, s.count - 1, last.count) } else { spot.at = i } }
        else if let s = spot.path.popLast() { if s.slot > 0 { enter(s.i, s.slot - 1, here[s.i].slots[s.slot - 1].count) } else { spot.at = s.i } }
    }
    mutating func right() {
        let r = here
        if spot.at < r.count { if r[spot.at].slots.isEmpty { spot.at += 1 } else { enter(spot.at, 0, 0) } }
        else if let s = spot.path.popLast() { if s.slot + 1 < here[s.i].slots.count { enter(s.i, s.slot + 1, 0) } else { spot.at = s.i + 1 } }
    }
    /// 上下箭头：分子分母、几次根和根号里，来回跳
    mutating func hop(_ slot: Int) {
        guard let s = spot.path.last else { return }; let item = Self.get(row,spot.path.dropLast())[s.i]
        guard let dest = Self.target(item,from:s.slot,up:slot == 0) else { return }
        spot.path.removeLast(); enter(s.i, dest, min(spot.at, item.slots[dest].count))
    }
    mutating func eraseAhead() {
        let at = spot.at
        if at < here.count { edit { $0.remove(at:at) } }
    }
    func vertical(up: Bool) -> [CalcSpot.Step]? {
        for n in spot.path.indices.reversed() {
            let s = spot.path[n], a = Self.get(row,spot.path[..<n])[s.i]
            if let slot = Self.target(a,from:s.slot,up:up) {
                return Array(spot.path[..<n]) + [.init(i:s.i,slot:slot)]
            }
        }
        return nil
    }
    private static func target(_ item: CalcAtom,from slot: Int,up: Bool) -> Int? {
        switch item {
        case .frac,.nroot: return up ? (slot == 1 ? 0 : nil) : (slot == 0 ? 1 : nil)
        case .template(.integral,_),.template(.sigma,_),.template(.product,_):
            let dest = up ? 2 : 1
            return slot == dest ? nil : dest
        case .template(.diff,_): return up ? (slot == 1 ? 0 : nil) : (slot == 0 ? 1 : nil)
        case .template(.mixed,_): return up ? (slot == 2 ? 1 : nil) : (slot <= 1 ? 2 : nil)
        case .template(.log,_): return up ? (slot == 0 ? 1 : nil) : (slot == 1 ? 0 : nil)
        default: return nil
        }
    }
    mutating func advanceField() -> Bool {
        guard spot.at == here.count, let s = spot.path.last,
              case .template(_,let fields) = Self.get(row,spot.path.dropLast())[s.i],
              s.slot + 1 < fields.count else { return false }
        right(); return true
    }
    mutating func template(_ f: CalcCall) {
        let count = f.templateCount
        guard count > 1 else { put(.call(f,[]),into:0); return }
        if f == .repeatPart {
            let end = spot.at, r = here
            var start = end
            while start > 0, case .sign(let sign) = r[start-1], sign.figure { start -= 1 }
            if start < end, r[start..<end].contains(.sign(.dot)),
               spot.path.count < Self.deepest, row.size < limit {
                edit { $0.replaceSubrange(start..<end,with:[.template(f,[Array(r[start..<end]),[]])]) }
                enter(start,1,0); return
            }
        }
        put(.template(f,Array(repeating:[],count:count)),into:0)
    }
    mutating func boundary(after: Bool) {
        for n in spot.path.indices.reversed() {
            let step = spot.path[n]
            if case .template = Self.get(row,spot.path[..<n])[step.i] {
                spot.path.removeSubrange(n...); spot.at = step.i + (after ? 1 : 0); return
            }
        }
        if let s = spot.path.popLast() { spot.at = s.i + (after ? 1 : 0) }
        else { spot.at = after ? row.count : 0 }
    }
    /// 插入模式把光标后的一个完整操作数放入模板，保留原表达式。
    mutating func wrap(_ key: CalcKey) -> Bool {
        let r = here, start = spot.at
        guard r.indices.contains(start), !r[start].op, !r[start].is(.close) else { return false }
        var end = start, level = 0
        while end < r.count {
            let a = r[end]
            if level == 0, a.op || a.is(.close) { break }
            if a.is(.open) { level += 1 }
            if a.is(.close) { level -= 1 }
            end += 1
        }
        let body = Array(r[start..<end]), item: CalcAtom
        var slot: Int?
        switch key {
        case .call(let f): item = .call(f,body)
        case .template(let f):
            let count = f.templateCount
            guard count > 1 else { return false }
            var fields = [CalcRow](repeating:[],count:count)
            fields[f == .log ? 1 : 0] = body
            item = .template(f,fields); slot = f == .log ? 0 : 1
        case .root: item = .root(body)
        case .frac: item = .frac(body,[]); slot = 1
        case .nroot: item = .nroot([],body); slot = 0
        case .power: item = .up(body)
        default: return false
        }
        guard row.size+1 <= limit, spot.path.count + [item].deep <= Self.deepest else { return false }
        edit { $0.replaceSubrange(start..<end,with:[item]) }
        if let slot { enter(start,slot,0) } else { spot.at += 1 }
        return true
    }
    /// 撤一格：光标前面那样东西去掉。前面是分数、根号，就走进去撤它里头最后一样；停在一格的开头，就把壳去掉，里头写的留着。连着按总能按空
    mutating func back() {
        if spot.at > 0 {
            let i = spot.at - 1; if here[i].small { edit { $0.remove(at: i) }; spot.at = i } else { left(); back() }
        } else if let s = spot.path.popLast() {
            let a = here[s.i]; if case .nroot(let k, _) = a, s.slot == 1, !k.isEmpty { enter(s.i, 0, k.count); back(); return }
            edit { $0.replaceSubrange(s.i...s.i, with: a.slots.flatMap { $0 }) }; spot.at = s.i + a.slots[..<s.slot].reduce(0) { $0 + $1.count }
        }
    }
}

// MARK: 一整台

struct Calculator: Sendable {
    /// 算过的一行。flat：给他看小数，不看精确值
    struct Past: Hashable, Sendable { let row: CalcRow, value: CalcValue; var flat = false; var extra = CWExtra.normal; var archive = true }
    private(set) var line = CalcLine(), now: Past? = nil, past: [Past] = []       // now 有就是刚按过等号，答案正亮着
    private(set) var ans: CalcValue? {
        get { memory.complexAns == nil ? memory.answer?.real : nil }
        set { memory.answer = newValue.map { CalcComplex(real:$0,imaginary:.init(.zero)) } }
    }
    var complexAns: CalcComplex? { memory.complexAns }
    private(set) var say: String? = nil, word = ""          // say：读不通、算不了时的一句话；word：键盘敲了一半的 si
    private(set) var angle: CalcAngle
    var rad: Bool { angle == .radian }
    var memory = CalcMemory()
    static let keep = 30
    var cw: Bool {
        get { memory.cw }
        set { memory.cw = newValue; variables = newValue }
    }
    private(set) var verify = false
    var manual = false, overwrite = false, inserting = false, scientificKey = true
    private var following: CalcRow?
    var hasNext: Bool { following != nil }
    var needsAnalysis: Bool {
        line.row.performsAnalysis || following?.performsAnalysis == true || memory.functions.values.contains(where:\.performsAnalysis)
            || now != nil && before?.functions.values.contains(where:\.performsAnalysis) == true
    }
    private var previous: CalcLine?
    var canUndo: Bool { previous != nil && now == nil }
    mutating func undo() {
        guard canUndo, let p = previous else { return }
        previous = line; line = p; word = ""; lead = ""; soft = []; say = nil; full = false; inserting = false
    }
    mutating func setVerification(_ enabled: Bool) {
        guard verify != enabled else { return }
        verify = enabled
        clearWorkspace()
    }
    mutating func clearWorkspace() {
        line = CalcLine(); word = ""; lead = ""; bracket = nil; soft = []; odd = ""; say = nil; full = false
        following = nil; now = nil; previous = nil; past = []; inserting = false
    }
    mutating func acknowledge() { say = nil }
    mutating func fieldRow() throws -> CalcRow {
        if !holding { odd = "" }                                         // 没写进去的字敲的时候已经说过了，不能一直拦着不让存
        finish(); if let left = bracket { bracket = nil; stray(left) }
        if !holding, let a = odd.first { throw CalcWoe(say:"不认识「\(a)」。") }
        if full { throw CalcWoe(say:"算式太长或嵌套太多。") }
        return line.row
    }
    /// 敲了一半的字收好
    mutating func collect() { _ = try? fieldRow() }
    /// 换成另一行来写，撤不回上一行去
    mutating func rewrite(_ row: CalcRow, limit: Int) {
        clearWorkspace(); line = CalcLine(row, limit: max(limit, row.size))
    }
    /// 现成的一段放在光标这儿，算一步
    mutating func insert(_ row: CalcRow) {
        finish(); soft = []; lead = ""; say = nil; following = nil
        let was = line
        if line.put(row) { previous = was } else { say = Self.brim }
    }
    private static let brim = "这一行写满了，先算这一段。"
    mutating func explain(_ error: Error) {
        if let f = error as? CalcFault {
            say = f.say; line.move(f.spot)
        } else { say = (error as? CalcWoe)?.say ?? "请检查输入。" }
    }
    mutating func boundary(after: Bool) {
        following = nil; word = ""; lead = ""; soft = []; say = nil; lift()
        line.boundary(after:after)
    }
    mutating func simplify(by factor: Int64? = nil) {
        guard manual, case .fraction(let n,let d,_)? = now?.extra else { say = "在工具里选手动化简，先计算分数。"; return }
        guard let f = factor ?? now?.extra.divisor else { say = "已经是最简分数。"; return }
        guard f > 1, n%f == 0, d%f == 0 else { say = "因数要大于 1，且能整除分子和分母。"; return }
        say = nil
        now?.flat = false
        now?.extra = .fraction(n/f,d/f,f)
    }
    private var base: CalcValue? = nil                                   // 亮着的这个答案是拿哪个 Ans 算的
    private var before: CalcMemory?, landed: String?                     // 按 EXE 之前的变量；亮着的这一行存进了哪个
    private var slips: [CalcValue] = []
    private var odd = "", full = false, strict = false                   // 计算器里没有的字；这一行写满过；正在粘，x 不当乘号
    private var lead = ""                                                // 刚敲下的大写字母已经当变量落下了，后面的字跟上来才知道是 Ans、Det
    private var columns: [Column] = []                                   // 表格里敲过的 E
    private struct Column { let now: CalcLine, rowed: Bool, line: CalcLine, soft: [Bool], start: CalcLine }      // 敲完的样子，前面是不是行号，敲之前的样子，敲 E 之前的样子。退格、撤消回到敲完的样子，照样认得
    private var signed: [Column] = []                                    // E 后面的正负号把它变成了乘十的几次方：退到那一处再退一格，就退回那一列 E
    var tongue = CalcTongue.plain                                        // 这一行认哪些记号
    var saved = false                                                    // 读的是存好的文本：小写的 b、d 是进制记号，数位都存成大写
    var holding = false                                                  // 填写页里只写不算：认不得的字也原样留着，= 不当 EXE。算的时候由那个工具说哪里不对
    /// 敲了一半、还不成一个记号的字
    var pending: String { bracket ?? word }
    private var bracket: String?                                         // 方括号里的统计量、变量，等右括号
    private var soft: [Bool] = []                                        // 敲键盘时自己进去的那几层：遇到加减乘除自己出来，1/2+3 才不会变成 1/(2+3)。真：带着括号进去的，要等右括号
    init(rad: Bool = false) { angle = rad ? .radian : .degree }
    mutating func setAngle(_ unit: CalcAngle) {
        angle = unit
        guard let shown = now else { return }
        // 随机数换单位不重抽。f、g 照按 EXE 那时候的定义看，后来改过的不算。答案要看单位的，收到上面去，免得顶着新单位亮着旧答案
        let defined = (before ?? memory).functions
        guard !shown.row.rolls(defined) else { if shown.row.turns(defined) { retireAnswer() } else { lit = unit }; return }
        guard let start = before else { run(); return }
        // 亮着的这一行已经存过一回数了，重算要从按 EXE 之前的变量算起，不然 A+1→A 会多加一次
        let kept = memory
        memory = start; memory.rounding = kept.rounding
        run()
        memory = kept
        guard let now else { return }
        ans = now.value
        // 存进去的那个变量，后来没改过才跟着换
        func still(_ name: String) -> Bool { kept.writes[name] == start.writes[name] }
        if let name = landed, still(name), kept.values[name] == shown.value { memory.values[name] = now.value }
        guard case .coordinate(let old) = shown.extra, case .coordinate(let new) = now.extra else { return }
        if landed != "x", still("x"), kept.values["x"] == old.first { memory.values["x"] = new.first }
        // 原点没有极角，那时候 y 是空的；y 里后来存过实数或复数就不动
        if landed != "y", still("y"), kept.values["y"] == old.second, kept.complexValues["y"] == nil { memory.values["y"] = new.second }
    }
    /// 换单位重算到一半，又按了别的键：单位先照新的，旧答案还亮着，接着按 + 照样是接着它算
    mutating func adopt(_ unit: CalcAngle) { angle = unit }
    /// 亮着的答案是按哪个单位算的
    private(set) var lit: CalcAngle?
    /// 撤消以后，Ans 跟亮着的答案对上
    mutating func relight() { if let v = now?.value { ans = v } }
    // 更换答案或清空寄存器后，改角度不能再次执行旧的赋值式。未算完的输入原样保留。
    private mutating func retireAnswer() {
        if now != nil { lift(); line = CalcLine() }
        following = nil; base = nil; before = nil
    }
    mutating func clearVariables() { retireAnswer(); memory.clearRegisters() }
    mutating func remember(_ value: CalcValue) { retireAnswer(); ans = value }
    mutating func rememberComplex(_ value: CalcComplex, storing name: String? = nil) {
        retireAnswer()
        memory.answer = value
        if let name, CalcMemory.names.contains(name) { memory.store(value,in:name) }
    }
    mutating func storeAnswer(in name: String) throws {
        guard CalcMemory.names.contains(name) else { throw CalcWoe(say:"请选择 A 到 F、x、y 或 z。") }
        guard let value = memory.answer else { throw CalcWoe(say:"还没有上一次的结果。") }
        memory.store(value,in:name)
    }
    mutating func accept(_ v: CalcValue) {
        following = nil; previous = nil; lift()
        line = CalcLine([.kept(v)])
        say = nil; word = ""; lead = ""; soft = []; base = ans; before = memory; landed = nil; ans = v; lit = angle
        now = Past(row: line.row, value: v)
    }
    /// 表格和求解器用的式子。拒绝读不全的输入，不能把 2x+1 偷偷当成 2+1。
    /// slips：算式里 slip 往后那几个字各代表的数
    static func parse(_ s: String, angle: CalcAngle, slips: [CalcValue] = []) throws -> CalcRow {
        var c = Self()
        c.slips = slips
        c.setAngle(angle)
        guard s.count <= 400, !s.contains(where: { $0.isNewline || "=＝".contains($0) }) else {
            throw CalcFault(say: "请填一行算式。", spot: .init())
        }
        c.cw = true
        // 专项键区输入的 Ans 是上次结果，不能将大写 A 先读成同名变量。
        c.type(s.replacingOccurrences(of:"Ans",with:"ans",options:.caseInsensitive).replacingOccurrences(of:"d/dx(",with:"diff("))
        c.finish()
        if let a = c.odd.first { throw CalcFault(say: "不认识「\(a)」。", spot: c.line.spot) }
        guard !c.full else { throw CalcFault(say: "算式太长或嵌套太多。", spot: c.line.spot) }
        guard !c.line.empty else { throw CalcFault(say: "还没填算式。", spot: .init()) }
        return c.line.row
    }
    private var variables = false

    mutating func press(_ k: CalcKey) {
        if k == .back, let b = bracket { bracket = b.count > 1 ? String(b.dropLast()) : nil; return }
        if k == .back, !word.isEmpty { word.removeLast(); return }       // 键盘上敲了一半的字，先撤它
        // 点进来的 E 就是那一列、那个变量，自己按的 ×10ˣ 就是乘十的几次方：跟以前敲出来的样子一样，也不照那次的认
        let was = line
        defer { if [.variable("E"), .word("E"), .scientific, .call(.ten)].contains(k) { forget(from: was) } }
        if k == .back, let s = signed.last(where: { $0.now.same(line) }) { line = s.line; soft = s.soft; return }
        bracket = nil
        finish(); soft = []; lead = ""
        if k == .frac, now != nil { lift(); line = CalcLine() }          // 刚算完点分数，是要写一个新的；键盘上敲 / 才接着上一个答案除
        hit(k)
    }
    /// 光标放到他点的那里
    mutating func place(_ s: CalcSpot) {
        following = nil; say = nil; odd = ""
        let old = line; finish(); soft = []; lead = ""; lift()
        line.move(old.row == line.row ? s : line.shifted(s, since: old))
        if let c = odd.first, !holding { say = "计算器里没有「\(c)」。" }
    }
    /// 上面那一行点回来：式子拿下来接着改
    mutating func recall(_ p: Past) { following = nil; previous = nil; word = ""; lead = ""; soft = []; say = nil; lift(); line = CalcLine(p.row) }
    /// 上面那个答案点下来：当一个数放在光标这儿。前面紧挨着一个数，替他补上乘号，不然 3 和 5 挨着看成 35
    mutating func take(_ v: CalcValue) {
        following = nil; previous = line
        word = ""; lead = ""; soft = []; say = nil; if now != nil { lift(); line = CalcLine() }
        if line.spot.at > 0 { let a = line.here[line.spot.at - 1]; if !a.op, !a.is(.open) { line.put(.sign(.mul)) } }; line.put(.kept(v))
    }
    /// 亮着的答案收到上面去，式子还在
    // HOME 清掉历史。保留原来的工作行，回到计算后不能再把它当作新记录。
    mutating func clearHistory() {
        past = []
        now?.archive = false
    }
    private mutating func lift() {
        if let n = now, n.archive {
            past.append(n)
            if past.count > Self.keep { past.removeFirst() }
        }
        now = nil
    }

    private mutating func hit(_ k: CalcKey) {
        if k != .angle { say = nil }
        if k != .equals && k != .flip && k != .angle { following = nil }
        if k.writes {
            if let p = now {
                lift(); line = CalcLine()
                if verify, case .cw(.relation) = k, let i = p.row.lastIndex(where:{ $0.relation != nil }) {
                    line = CalcLine(Array(p.row.dropFirst(i+1)))
                } else if k.joins { line.put(.sign(.ans)) }
            }
            let was = line
            if cw { previous = was }
            if inserting {
                inserting = false
                if line.wrap(k) { return }
            }
            if overwrite && k != .close && k != .frac { line.eraseAhead() }
            write(k)
            if line == was, k != .close || line.row.size == line.limit {
                say = Self.brim; full = true
            } else if overwrite && line.spot == was.spot && line.row != was.row {
                line = was; say = Self.brim; full = true
            }
            return
        }
        inserting = false
        if cw, (k == .back || k == .clear), now == nil, !line.empty { previous = line }
        switch k {
        case .left, .back: if now != nil { lift(); line = CalcLine(line.row) } else if k == .left { line.left() } else { line.back() }       // 答案亮着的时候按，是回去接着改这一行
        case .right: if now != nil { lift(); line.move(CalcSpot()) } else { line.right() }
        case .up: if now == nil { line.hop(0) }
        case .down: if now == nil { line.hop(1) }
        case .clear:
            odd = ""; full = false
            if now != nil { lift(); previous = nil; line = CalcLine() }
            else if line.empty { if !cw { past = [] }; previous = nil }
            else { line = CalcLine(limit:line.limit) }
        case .flip: if let v = now?.value, v.shape != nil, !v.whole { now?.flat.toggle() }
        case .angle: setAngle(rad ? .degree : .radian)               // 亮着的答案跟着换，不然跟左上角对不上
        case .equals:
            if let next = following {
                following = nil
                lift(); line = CalcLine(next)
            } else if let n = now {
                guard n.row.uses else { return }
                lift()
            }
            guard !line.empty else { return }
            if cw, let i = line.row.firstIndex(of:.sign(.cw(.next))) {
                guard !verify, i > 0, i+1 < line.row.count, !line.row[i+1].is(.cw(.next)) else {
                    say = "请用冒号分隔两条完整的计算式。"; line.move(.init(at:i)); return
                }
                following = Array(line.row.dropFirst(i+1))
                line = CalcLine(Array(line.row.prefix(i)))
            }
            previous = nil; base = ans; before = memory; run()
        default: break
        }
    }
    private mutating func write(_ k: CalcKey) {
        switch k {
        case .digit(let n): line.put(.sign(.digit(min(max(n, 0), 9))))
        case .dot: line.put(.sign(.dot))
        case .minus: line.put(.sign(.minus))
        case .add: line.put(.sign(.add))
        case .sub: line.put(.sign(.sub))
        case .mul: line.put(.sign(.mul))
        case .div: line.put(.sign(.div))
        case .open: line.put(.sign(.open))
        case .close: line.close()
        case .pi: line.put(.sign(.pi))
        case .ans: line.put(.sign(.ans))
        case .e: line.put(.sign(.e))
        case .variable(let name): line.put(.sign(.variable(name)))
        case .word(let name): line.put(.sign(.word(name)))
        case .factorial: line.put(.sign(.factorial))
        case .percent: line.put(.sign(.percent))
        case .nPr: line.put(.sign(.nPr))
        case .nCr: line.put(.sign(.nCr))
        case .comma: if !line.advanceField() { line.put(.sign(.comma)) }
        case .cw(let mark): line.put(.sign(.cw(mark)))
        case .cube: line.put(.up([.sign(.digit(3))]))
        case .reciprocal: line.put(.up([.sign(.minus), .sign(.digit(1))]))
        case .scientific:
            if cw && scientificKey {
                line.put(.call(.exponent,[]),into:0)
                return
            }
            if line.spot.at > 0 && !line.here[line.spot.at-1].op && !line.here[line.spot.at-1].is(.open) { line.put(.sign(.mul)) }
            line.put(.call(.ten, []), into: 0)
        case .frac: line.over()
        case .square: line.put(.up([.sign(.digit(2))]))
        case .power: line.put(.up([]), into: 0)
        case .root: line.put(.root([]), into: 0)
        case .nroot: line.put(.nroot([], []), into: 0)
        case .call(let f): line.put(.call(f, []), into: 0)
        case .template(let f): line.template(f)
        default: break
        }
    }
    private mutating func run() {
        lit = angle
        do {
            let flat = now?.flat ?? false
            if cw {
                let (result,name) = try CWProgram(angle:angle,ans:base,memory:memory).execute(line.row,verify:verify,manual:manual)
                if case .coordinate(let pair) = result.extra { memory.recordCoordinate(pair) }
                landed = name
                if let name { memory.values[name] = result.value }
                now = result; now?.flat = flat; ans = result.value
            } else {
                let v = try Calc.value(line.row,angle:angle,ans:base,memory:memory)
                now = Past(row:line.row,value:v,flat:flat); ans = v
            }
            say = nil
        } catch {
            let f = error as? CalcFault
            now = nil; say = f?.say ?? (error as? CalcWoe)?.say ?? "这一行读不通。"
            if let s = f?.spot { line.move(s) }
            if let tail = following {
                let s = line.spot
                line = CalcLine(line.row + [.sign(.cw(.next))] + tail)
                line.move(s); following = nil
            }
        }
    }
}

// MARK: 敲键盘、粘东西

extension Calculator {
    private var names: [(name: String, key: CalcKey?)] { tongue.names }
    static let names: [(name: String, key: CalcKey?)] = [("arcsin", .call(.asin)), ("arccos", .call(.acos)), ("arctan", .call(.atan)), ("asin", .call(.asin)), ("acos", .call(.acos)), ("atan", .call(.atan)), ("sin", .call(.sin)), ("cos", .call(.cos)), ("tan", .call(.tan)),
                                                                 ("npr", .nPr), ("ncr", .nCr), ("abs", .call(.abs)), ("cbrt", .call(.cbrt)), ("sinh", .call(.sinh)), ("cosh", .call(.cosh)), ("tanh", .call(.tanh)), ("asinh", .call(.asinh)), ("acosh", .call(.acosh)), ("atanh", .call(.atanh)), ("f", .call(.fx)), ("g", .call(.gx)), ("log", .call(.log)), ("ln", .call(.ln)), ("exp", .call(.exp)), ("sqrt", .root), ("pi", .pi), ("ans", .ans), ("e", nil)]
        + CalcCall.allCases.filter { $0.numericArguments != nil || $0.analysisFields != nil }.map { ($0.rawValue.lowercased(), .call($0)) }
    /// 一串字照一般写法读：1/2+3 是二分之一加三，2^3+1 是八加一，3x4 是三乘四，2E5 是 2×10⁵。计算器里没有的字不写进去，说一声；太长只看前面一截
    mutating func type(_ s: String) {
        odd = ""; var cut = String(s.prefix(400))
        if cw {
            if scientificKey, !tongue.digits, cut.contains("E") || cut.contains("e") {
                // 文本可以带三位以上指数（如 1E−100）。按普通的 10 次幂算，专用键仍限两位。
                cut = cut.replacingOccurrences(of:#"(?<=[0-9.])[eE]([+−\-]?[0-9]{3,})"#,with:"(10^($1))",options:.regularExpression)
            }
            if cut.contains("°") || cut.contains("º") {
                let number = #"([0-9]+(?:\.[0-9]+)?)\s*"#
                let head = number + #"[°º]\s*"# + number + #"[°º′'’]"#
                cut = cut.replacingOccurrences(of:head + #"\s*"# + number + #"[°º″"”]"#,with:"dms($1,$2,$3)",options:.regularExpression)
                cut = cut.replacingOccurrences(of:head,with:"dms($1,$2,0)",options:.regularExpression)
            }
            for (a,b) in [("÷R","⨸"),("->","→"),("<=","≤"),(">=","≥"),("!=","≠"),("Ran#","⚄"),("RanInt#","ranint"),("d/dx(","diff("),("∫(","integral("),("Σ(","sum("),("Π(","prod("),("∑(","sum("),("∏(","prod(")] {
                cut = cut.replacingOccurrences(of:a,with:b)
            }
            for token in names.map(\.name).filter({ $0.count > 1 }) {
                guard let start = token.first, "abcdef".contains(start) else { continue }
                if tongue.leads(token) {                                 // ABsin 是 A × B × sin，不是 abs：头两个字母大写、后面小写的不动
                    cut = cut.replacingOccurrences(of:"["+start.uppercased()+String(start)+"]"+token.dropFirst()+"|"+token.uppercased(),with:token,options:.regularExpression)
                }
                else {                                                   // Acos 是 A × cos，跟一个字一个字敲的一样。整个都是大写的 ACOS 才是反余弦
                    cut = cut.replacingOccurrences(of:String(start)+"(?i:"+token.dropFirst()+")|"+token.uppercased(),with:token,options:.regularExpression)
                }
            }
        }
        for c in cut.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? cut { feed(c) }
        if let c = odd.first { say = c == "°" ? "现在用的是弧度，写不了 °。" : "计算器里没有「\(c)」。" }
    }
    /// 粘进来的一行：x = 3.5 只要那个数，3+4=7 只要前面。有一个字认不得，那一截就整个不要：把 3x+2 写成 3+2，他会当真
    mutating func paste(_ s: String) {
        var bad = "", long = false; let first = s.prefix(4000).split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) } ?? ""
        let segments = verify ? [first] : first.split(whereSeparator: { "=＝".contains($0) })
        for part in segments.map({ Self.tidy($0) }) where !part.isEmpty {
            var t = self; t.word = ""; t.soft = []; t.full = false; t.strict = true; t.type(part); t.finish(); t.strict = false; t.odd = t.odd.filter { $0 != " " }
            if part.count > 400 || t.full { long = true } else if !t.odd.isEmpty { if bad.isEmpty { bad = t.odd } } else if t.line != line || t.now != now { self = t; return }
        }
        let list = bad.reduce(into: [Character]()) { if !$0.contains($1) { $0.append($1) } }
        say = long ? "粘进来的太长，这一行放不下。" : list.isEmpty ? "粘进来的里头没有能算的。" : "没粘进来，计算器不认得" + list.prefix(4).map { "「\($0)」" }.joined() + "。"
    }
    /// 别处抄来的写法换成这里认的：1,234 的逗号、句尾的标点去掉；1.6e-19 是乘十的几次方；3 x 4 的 x 是乘号；10⁻⁴ 的小字是次方
    /// times：3 x 4 的 x 当乘号。填写页里的 x 是变量，只认 6.02x10^23 这种；variable：这一格写的是 x 的函数
    // 一列数里空格隔开的两项：前一项收在什么字上，后一项从什么字起。1 + 2 的空格两边不算
    static let itemEnd = #"[0-9.)%!πe⁰¹²³⁴-⁹\x{E000}]"#, itemStart = #"(?=[0-9.(√πa-zA-Z]|[−-](?:[0-9.(√π]|mix\(|rep\())(?!(?i:npr|ncr)\b)"#
    static func tidy(_ s: Substring, times: Bool = true, list: Bool = false, variable: Bool = false) -> String {
        var t = s.trimmingCharacters(in: .whitespaces); while let c = t.last, "。．.，,；;、".contains(c) { t.removeLast() }
        func swap(_ r: String, _ to: String) { t = t.replacingOccurrences(of: r, with: to, options: .regularExpression) }
        t = ungrouped(t)
        swap("(?<=[0-9])\u{202F}(?=[0-9]{3})", "")                         // 三位一分隔的那个窄空格
        t = mixed(t, list: list)
        // 开头是 0.1(6) 这种循环小数：后面没有了，或者乘着十的几次方（再后面写什么都行）。0.5(2)×101 是普通的乘法。一列数里空格隔开的每一项各认各的
        if list { swap("\\s+", " ") }
        let head = list ? "(?:^|(?<=" + itemEnd + #"\s))"# : "^", next = list ? #"|\s+"# + itemStart : ""
        swap(head + #"([−-]?[0-9]+\.[0-9]*)\(([0-9]+)\)(?=\s*$|\s*[×*·⋅xX]\s*10\s*[\^⁻⁺⁰¹²³⁴-⁹]"# + next + ")", "rep($1,$2)")
        swap("([0-9]\\.?)[eE]([+\\-−]?[0-9])", "$1E$2")
        // 6.02x10^23 的 x 不管在哪儿都是乘号。认出一个，同一段里两个数中间的 x 也是；函数里别的 x 不动，那是自变量
        let left = #"(?<=[0-9.)π\]⁰¹²³⁴-⁹])\s*[xX]\s*"#, was = t
        // 2x(10²−x²) 的括号里还有别的，x 是自变量
        let depth = min(40, t.count { $0 == "(" }), power = (0..<depth).reduce("[^()xX]") { p, _ in #"(?:[^()xX]|\("# + p + #"*\))"# }      // 次方自己的括号，里头还可以再套
        swap(left + #"(?=10\s*(?:\^[\s(]*[-−–+]?[0-9]|[⁻⁺⁰¹²³⁴-⁹])|\(\s*10\s*(?:\^\s*(?:[-−–+]?[0-9]+|\("# + power + #"*\))|[⁻⁺⁰¹²³⁴-⁹]+)\s*\))"#, "*")
        if times { swap("([0-9.)π²³])\\s*[xX]\\s*(?=[0-9.(√πsctlaeSCTLAE]|mix\\(|rep\\()", "$1*") } else if !variable, t != was { swap(left + "(?=[0-9.(π])", "*") }
        swap(#"(?<![0-9.A-WYZa-wyz$])([0-9]+\.)\(([0-9]+)\)"#, "rep($1,$2)")      // 小数点后面直接是括号，不管在哪儿都是循环小数
        let tiny = Array("⁰¹²³⁴⁵⁶⁷⁸⁹"); var out = "", run = false
        var named = false                                                // [Σx²] 里的小字是名字的一部分
        for c in t { if c == "[" { named = true }; if c == "]" { named = false }
            let n = named ? nil : tiny.firstIndex(of: c), sign = named ? nil : c == "⁻" ? "-" : c == "⁺" ? "+" : nil; if n != nil || sign != nil { if !run { out += "^"; run = true }; out += n.map(String.init) ?? sign! } else { if run { out.append(Self.out); run = false }; out.append(c) } }
        return out + (run ? String(Self.out) : "")
    }
    /// 括号里要用逗号隔开几个数的函数，写成符号的也算
    private static let several = "(?i:" + (["log", "root", "rndfix", "ranint#?", "diff", "d/dx"] + CalcCall.allCases.filter { ($0.numericArguments ?? 0) > 1 || $0.analysisFields != nil }.map { NSRegularExpression.escapedPattern(for: $0.rawValue.lowercased()) }).joined(separator: "|") + ")$|[Σ∑Π∏∫]$"
    /// 去掉 1,234 里三位一分的逗号。log(2,128)、Blog(2,128) 自己那一对括号里的逗号隔开两个数，留着
    private static func ungrouped(_ s: String) -> String {
        guard s.contains(where: { ",，".contains($0) }) else { return s }
        let c = Array(s); var out = "", inside: [Bool] = []
        func digit(_ i: Int) -> Bool { c.indices.contains(i) && c[i].isASCII && c[i].isNumber }
        for i in c.indices {
            if "(（".contains(c[i]) {
                let name = String(out.reversed().drop(while: \.isWhitespace).prefix(16).reversed())
                inside.append((name.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? name).range(of: several, options: .regularExpression) != nil)
            } else if ")）".contains(c[i]) { _ = inside.popLast() }
            else if ",，".contains(c[i]), inside.last != true, digit(i - 1), digit(i + 1), digit(i + 2), digit(i + 3), !digit(i + 4) { continue }
            out.append(c[i])
        }
        return out
    }
    /// 带分数 1 2/3，不能连成 12/3。10 000/250、1 234 567/100 里的空格是三位一分，不是带分数；1 234 1/2 两样都有。list：一列数，前面空格隔开的是另一项
    private static func mixed(_ s: String, list: Bool) -> String {
        let c = Array(s); var out = "", i = 0
        func digit(_ i: Int) -> Bool { c.indices.contains(i) && c[i].isASCII && c[i].isNumber }
        func past(_ i: Int,_ yes: (Int) -> Bool) -> Int { var j = i; while c.indices.contains(j), yes(j) { j += 1 }; return j }
        func gap(_ i: Int) -> Int { past(i) { c[$0].isWhitespace } }
        while i < c.count {
            guard digit(i), i == 0 || !digit(i - 1) && c[i - 1] != "." else { out.append(c[i]); i += 1; continue }
            var parts = [i ..< past(i, digit)]                           // 空格隔开的几截数字
            while case let next = gap(parts.last!.upperBound), next > parts.last!.upperBound, digit(next) { parts.append(next ..< past(next, digit)) }
            let n = parts.last!, bar = gap(n.upperBound), from = gap(bar + 1); var end = n.upperBound, d = ""
            if c.indices.contains(bar), "/∕⁄".contains(c[bar]), digit(from) {
                end = past(from, digit); d = String(c[from ..< end])
                while !list, case let next = gap(end), next > end, case let stop = past(next, digit), stop - next == 3 { d += String(c[next ..< stop]); end = stop }
            }
            let lead = parts.dropLast(), top = String(c[n])
            let grouped = n.count == 3 && (lead.count > 1 && !list || d.count < 3 || top.hasPrefix("0") || (Int(top) ?? 0) >= (Int(d) ?? 0))
            if var k = lead.indices.last, !d.isEmpty, !grouped, !c.indices.contains(end) || c[end] != "." {
                while !list, k > 0, parts[k].count == 3, parts[k - 1].count <= 3 { k -= 1 }
                out += String(c[i ..< parts[k].lowerBound]) + "mix(" + parts[k ..< parts.count - 1].map { String(c[$0]) }.joined() + "," + top + "," + d + ")"
            } else { out += String(c[i ..< end]) }
            i = end
        }
        return out
    }
    /// 光标停在 log(2,8) 这种要填几项的括号里，逗号是分隔，不是小数点
    var listing: Bool {
        guard now == nil else { return false }
        var c = self; c.finish(); c.out()                                // 跟真的敲逗号一样：写完了的先出来，再看停在谁的括号里
        let here = c.line.here; var depth = 0
        for i in (0 ..< c.line.spot.at).reversed() {
            if here[i].is(.close) { depth += 1 } else if here[i].is(.open) {
                if depth == 0 { return i > 0 && here[i - 1].word.map(CalcTongue.several.contains) == true }
                depth -= 1
            }
        }
        guard let s = c.line.spot.path.last, case .call(let f, _) = CalcLine.get(c.line.row, c.line.spot.path.dropLast())[s.i] else { return tongue == .list && c.line.spot.path.isEmpty }
        return f.templateCount > 1
    }
    /// 一颗一颗敲的 ->、<=、>=：前一个字已经落下了，跟上来的这个把它换掉
    private func joined(_ c: Character) -> CWMark? {
        guard cw, word.isEmpty, lead.isEmpty, now == nil, line.spot.at > 0 else { return nil }
        let left = line.here[line.spot.at - 1]
        if c == ">", !verify, !holding { return left.is(.sub) || left.is(.minus) ? .store : nil }
        guard c == "=", case .sign(.cw(.relation(let r))) = left, let both = r == .less ? CWRelation.atMost : r == .greater ? .atLeast : nil,
              verify || tongue.relations.contains(both.rawValue) else { return nil }
        return .relation(both)
    }
    /// 表格的地址正写到一半：光标前面是列名或者 $，跟上来的行号还是它的，不能从次方、根号里出来
    private var addressing: Bool { tongue == .sheet && line.spot.at > 0 && line.here[line.spot.at - 1].word.map { $0 == "$" || CalcTongue.sheet.letters.contains($0) } == true }
    /// 光标前面的数是一格的行号：A1、$B$2。后面跟上来的 E 是另一列
    private var rowed: Bool {
        guard tongue == .sheet else { return false }
        let here = line.here[..<line.spot.at]; var rest = here; while rest.last?.figure == true { rest.removeLast() }
        guard rest.count < here.count else { return false }
        if rest.last?.word == "$" { rest.removeLast() }
        return rest.last?.word.map(CalcTongue.sheet.letters.contains) == true
    }
    /// 算式里直接带着的数。表格求值时，一格的数原样交给另一格，不先写成字再读回来
    static let slip: Int = 0xE100
    private static let out: Character = "\u{E000}"                       // 小字写完了，从右上角出来
    private static let signs: Set<Character> = ["+", "-", "−", "–", "—"]
    /// 在 was 那儿又写了一个 E 或 ×10ˣ：以前在同一处敲过的不算了
    private mutating func forget(from was: CalcLine) {
        let l = line, stale = { (c: Column) in c.now.same(l) || c.start.same(was) }; columns.removeAll(where: stale); signed.removeAll(where: stale)
    }
    private static func keep(_ c: Column, in list: inout [Column]) { list.removeAll { $0.now.same(c.now) }; list.append(c); if list.count > 40 { list.removeFirst() } }
    private mutating func feed(_ c: Character) {
        // 表格里敲的 E 是一列还是乘十的几次方，要看后面跟着什么。变量表里点进来的 E 就是变量
        let typed = columns.last { $0.now.same(line) }, start = tongue == .sheet && c == "E" && word.isEmpty ? (rowed, line, soft) : nil
        defer { if let start { Self.keep(Column(now: line, rowed: start.0, line: start.1, soft: start.2, start: start.1), in: &columns) } }
        if !lead.isEmpty, !(c.isASCII && c.isLetter) || lead.count > 1 && c.isLowercase { unlead() }
        if let open = bracket {                                          // [Σx²] 整个是一个记号
            bracket = c == "]" ? nil : open + String(c)
            if c == "]" { settle(); hit(.word((!tongue.digits ? open : "xyz".contains(open.lowercased().dropFirst()) ? open.lowercased() : open.uppercased()) + "]")) }
            return
        }
        if tongue.brackets, c == "[" { finish(); bracket = "["; return }
        if let n = c.unicodeScalars.first.map({ Int($0.value) - Self.slip }), slips.indices.contains(n) { finish(); settle(); hit(.open); line.put(.kept(slips[n])); hit(.close); return }
        if let mark = joined(c) {
            let over = overwrite; overwrite = false                      // 前一个字落下时已经盖掉过一个，不再多盖
            line.back(); hit(.cw(mark)); overwrite = over; return
        }
        // 2E$1 的 E 是一列，不是乘十的几次方。×10ˣ 那颗键设成 ×10^ 的，前面替他补的乘号也拿掉。自己按 ×10ˣ 进去的不动
        if tongue == .sheet, c == "$", word.isEmpty, typed != nil, line.here.isEmpty, let s = line.spot.path.last, case .call(let f, _) = CalcLine.get(line.row, line.spot.path.dropLast())[s.i], f == .exponent || f == .ten {
            let over = overwrite; overwrite = false                      // E 落下时已经盖掉过一个，换个读法不再多盖
            line.back(); if soft.count > line.spot.path.count { soft.removeLast() }
            if f == .ten, line.spot.at > 1, line.here[line.spot.at - 1].is(.mul) { line.back() }
            hit(.word("E")); overwrite = over; hit(.word("$")); return
        }
        // A1E−2：行号后面敲的 E 先当一列，跟上来的是正负号，就是 A1 乘十的负二次方。从敲 E 之前重来，√A1E−2 还在根号里
        if tongue == .sheet, Self.signs.contains(c), let typed, typed.rowed {
            let was = line, kept = soft
            line = typed.line; soft = typed.soft; hit(.scientific); mark(); if c != "+" { hit(.minus) }
            Self.keep(Column(now: line, rowed: true, line: was, soft: kept, start: typed.line), in: &signed); return
        }
        if tongue.digits, c.isASCII, c.isLetter { digit(c); return }
        if tongue.digits, word == "b" || word == "d", c.isASCII, c.isNumber { let name = word; word = ""; hit(.word(name)) }      // HEX 里小写的 d10 是十进制的 10
        // 表格里敲小写的 a1、b$2 也是格子。2e3 还是两千
        if tongue == .sheet, word.count == 1, Self.columns.contains(word), c == "$" || c.isASCII && c.isNumber,
           word != "e" || c == "$" || line.spot.at == 0 || !line.here[line.spot.at - 1].figure || rowed {
            let name = word.uppercased(); word = ""; if !addressing { settle() }; hit(.word(name))
        }
        if let k = tongue.glyph(c) { finish(); if k.infix, k != .word("∠") { out() } else if c != "$" || !addressing { settle() }; hit(k); return }      // ∠ 比乘除先算：1/2∠30 的分母是 2∠30
        if cw {
            // 文本里的 E 只带有符号的整数。输完后，平方等后缀作用于整项。
            if !(c.isASCII && c.isNumber), c != ".", soft.last == false, soft.count == line.spot.path.count, !line.opened,
               case .sign(.digit)? = line.here.last, let s = line.spot.path.last,
               case .call(.exponent,_) = CalcLine.get(line.row,line.spot.path.dropLast())[s.i] {
                line.leave(); soft.removeLast()
            }
            if verify, let op = CWRelation(rawValue:String(c)) { finish(); out(); hit(.cw(.relation(op))); return }
            let mark: CWMark? = switch c {
            case ":": .next
            case "→","￫": .store
            case "⨸": .quotient
            case "°","º": .angle(.degree)
            case "ʳ": .angle(.radian)
            case "ᵍ": .angle(.gradian)
            case "⚄": .random
            default: nil
            }
            if let mark { finish(); if mark.infixMark { out() }; hit(.cw(mark)); return }
        }
        if !tongue.digits, c == "E" && word.isEmpty || word == "e" && (c.isASCII && c.isNumber || variables && Self.signs.contains(c)), now == nil, line.spot.at > 0, case .sign(let s) = line.here[line.spot.at - 1], s.figure, !rowed || Self.signs.contains(c) {      // 1E5，敲的 1e5 也是：数、e、数连着，没有人要的是 1 × e × 5
            let was = line; word = ""; hit(.scientific); mark(); forget(from: was); if let n = c.wholeNumberValue { hit(.digit(n)) } else if c != "+", Self.signs.contains(c) { hit(.minus) }; return
        }
        if variables, "ABCDEFxyz".contains(c), names.contains(where: { $0.name == word }),
           !names.contains(where: { $0.name.hasPrefix(word + c.lowercased()) }) { finish() }
        if word.isEmpty, tongue.letters.contains(c) { if !addressing { settle() }; hit(.word(String(c))); follow(c); return }
        if word.isEmpty, (("ABCDEF".contains(c) && variables) || (variables && !tongue.digits && "xyz".contains(c)) || "𝑥𝑦𝑧".contains(c)) {
            let name = ["𝑥": "x", "𝑦": "y", "𝑧": "z"][String(c)] ?? String(c)
            settle(); hit(.variable(name)); follow(c); return
        }
        // 一个字一个字敲 Ans：A 已经先当变量落下了，n、s 跟上来才知道是 Ans
        if word == "n", c == "s" || c == "S", now == nil, line.spot.at > 0, line.here[line.spot.at - 1].is(.variable("A")) {
            let over = overwrite; overwrite = false                      // A 落下时已经盖掉一个字，换成 Ans 不再多盖一个
            word = ""; line.back(); hit(.ans); overwrite = over; return
        }
        if cw, !tongue.digits, c == "#", word == "ran" { word = ""; feed("⚄"); return }      // 一个字一个字敲 Ran#、RanInt#
        if cw, !tongue.digits, c == "#", word == "ranint" { return }
        if c.isASCII, c.isLetter { letter(Character(c.lowercased())); return }
        finish(); let before = line.spot.at > 0 && now == nil ? line.here[line.spot.at - 1] : nil, bare = now == nil && (before == nil || before!.op || before!.is(.open))      // bare：光标前面没有数
        switch c {
        case "0"..."9", ".": if case .sign(let s)? = before, s.figure {} else if !addressing { settle() }; hit(c == "." ? .dot : .digit(c.wholeNumberValue ?? 0))
        case "+": out(); hit(.add)
        case "-", "−", "–", "—": if bare { hit(.minus) } else { out(); hit(.sub) }
        case "*", "×", "·", "⋅", "∙": out(); hit(.mul)
        case "÷", ":": out(); hit(.div)
        case "/", "∕", "⁄": out(); if bare || tongue.digits || line.turned { hit(.div) } else { hit(.frac); mark() }      // 前面没有数，就照除号写下，算的时候说少了什么
        case "^": hit(.power); mark()
        case "!": hit(.factorial)
        case "%": hit(.percent)
        case ",": out(); if let a = line.spot.path.last, case .call(let f, _) = CalcLine.get(line.row, line.spot.path.dropLast())[a.i], f == .log || f.numericArguments != nil || f.analysisFields != nil { hit(.comma) } else if tongue.commas { hit(.comma) } else { stray(",") }
        case "²": hit(.square)
        case "³": hit(.power); if line.here.isEmpty { hit(.digit(3)); line.leave() }
        case "√": settle(); hit(.root); mark()
        case "π": settle(); hit(.pi)
        case "(": if soft.last == false, soft.count == line.spot.path.count, line.here.isEmpty, let s = line.spot.path.last, wraps(CalcLine.get(line.row, line.spot.path.dropLast())[s.i]) { soft[soft.count - 1] = true } else { if before?.word.map(CalcTongue.callers.contains) != true { settle(call: true) }; hit(.open) }      // √( 和 sin( 的括号就是它自己那一格；2^Sum(A1:A2) 的括号跟着 Sum 留在次方里
        case ")": out(); if soft.last == true, soft.count == line.spot.path.count, !line.opened { line.leave(); soft.removeLast() } else { hit(.close); soft = Array(soft.prefix(line.spot.path.count)) }
        case "=", "\r", "\n": if holding { stray(String(c)) } else { hit(.equals); soft = [] }
        case Self.out: if soft.last == false, soft.count == line.spot.path.count { line.leave(); soft.removeLast() }
        case "°", "º": if rad { stray("°") }                             // 用角度的时候本来就是度，不用写
        default: if !c.isWhitespace { stray(String(c)) }
        }
    }
    private func wraps(_ a: CalcAtom) -> Bool { switch a { case .root, .call: true; default: false } }
    private mutating func mark() { while soft.count < line.spot.path.count - 1 { soft.append(true) }; if soft.count < line.spot.path.count { soft.append(false) } }
    /// 敲了加减乘除：自己进来的那几层，写完了的就出来
    /// 一个根号、一个次方写完了，后面又来一个新的数：√2(3) 是 √2 × 3，2^3π 是 8π，sin30cos60 是两个相乘。分母不出来：1/2π 是 1/(2π)
    private mutating func settle(call: Bool = false) {
        while soft.last == false, soft.count == line.spot.path.count, let s = line.spot.path.last, let z = line.here.last, !z.op, !line.opened {
            switch CalcLine.get(line.row, line.spot.path.dropLast())[s.i] { case .root, .up: break; case .call: if !call { return }; default: return }
            line.leave(); soft.removeLast()
        }
    }
    private mutating func out() { while soft.last == false, soft.count == line.spot.path.count, !line.here.isEmpty, !line.opened { line.leave(); soft.removeLast() } }
    /// 认不得的字：普通计算不写进去，只说一声；填写页里原样留着
    private mutating func stray(_ s: String) {
        odd += s
        if holding { for c in s { hit(c == "," ? .comma : .word(String(c))) } }
    }
    /// 刚落下的大写字母 A–F，会不会是一个词的开头
    private mutating func follow(_ c: Character) {
        let low = c.lowercased()
        lead = c.isASCII && c.isUppercase ? tongue.leads(lead + low) ? lead + low : tongue.leads(low) ? low : "" : ""
    }
    /// 后面的字跟不上来了。正好是一个词就换成它，不然先落下的还是变量，后面的字重新凑
    private mutating func unlead() {
        let first = lead, held = word; lead = ""; word = ""
        if !held.isEmpty, names.contains(where: { $0.name == first + held }) {
            let over = overwrite; overwrite = false                      // 字母落下时已经盖掉一个字，换成词不再多盖一个
            for _ in first { line.back() }
            word = first + held; finish(); overwrite = over
        } else { for c in held { feed(c) } }
    }
    private func begins(_ s: String) -> Bool { names.contains { $0.name.hasPrefix(s) } || tongue == .sheet && Self.columns.contains(s) }
    private static let columns: Set<String> = ["a", "b", "c", "d", "e"]
    /// 字母要凑成 sin、sqrt、pi 才算数，凑不成的不要。单单一个 x 是乘号
    private mutating func letter(_ c: Character) {
        if !lead.isEmpty {
            let all = lead + word + String(c)
            if tongue.leads(all) { word.append(c); if !tongue.leads(all, more: true) { unlead() }; return }
            unlead()
        }
        if c == "x", word.isEmpty, !strict, !tongue.digits { out(); hit(.mul); return }
        if !word.isEmpty, names.contains(where: { $0.name == word }), !begins(word + String(c)) { finish() }                            // e 后面接不成 exp，它自己就是一个
        word.append(c); while !word.isEmpty, !begins(word) { stray(String(word.removeFirst())) }
        if names.contains(where: { $0.name == word }), !names.contains(where: { $0.name != word && $0.name.hasPrefix(word) }) { finish() }
    }
    /// 进制里的字母：十六进制的 a–f 是数位；and、Ans 的 a，b1010、d26 的 b、d，要看后面跟着什么才知道
    private mutating func digit(_ c: Character) {
        if "BCDEF".contains(c), !begins(word + c.lowercased()) || word.isEmpty { finish(); hit(.word(String(c))); return }
        word.append(Character(c.lowercased()))
        while !word.isEmpty {
            let whole = names.contains { $0.name == word }
            if names.contains(where: { $0.name != word && $0.name.hasPrefix(word) }) { return }
            if whole {
                if hexing, word == "b" || word == "d" { if within { hit(.word(word.uppercased())); word = "" }; return }
                finish(); return
            }
            figure(word.removeFirst())
        }
    }
    private mutating func figure(_ c: Character) { if "abcdef".contains(c) { settle(); hit(.word(c.uppercased())) } else { stray(String(c)) } }
    /// 光标前面紧挨着一个数位
    private var within: Bool {
        guard line.spot.at > 0 else { return false }
        let a = line.here[line.spot.at - 1]; return a.figure || a.word == "h" || a.word.map(tongue.letters.contains) == true
    }
    /// 正在写的这个数是不是十六进制：前面带 h，或者整页选的是 HEX
    private var hexing: Bool {
        var at = line.spot.at; let r = line.here
        while at > 0, r[at - 1].figure || r[at - 1].word.map(tongue.letters.contains) == true { at -= 1 }
        if at > 0, let w = r[at - 1].word, w.count == 1, "hdbo".contains(w) { return w == "h" }
        return tongue == .base(hex: true)
    }
    private mutating func finish() {
        if !lead.isEmpty { unlead() }
        if tongue.digits, word == "a" || !saved && hexing && !within && (word == "b" || word == "d") { let c = word.removeFirst(); figure(c); return }
        if word == "ex", !strict { word = "e"; finish(); hit(variables ? .variable("x") : .mul); return }
        let f = names.first { $0.name == word }; if f == nil { let left = word; word = ""; stray(left) }; word = ""; guard let f else { return }
        if case .call? = f.key { settle(call: true) } else { settle() }
        if let k = f.key { if k.infix { out() }; hit(k); if case .word = k {} else if k != .pi, k != .ans, k != .nPr, k != .nCr { mark() } } else { say = nil; if now != nil { lift(); line = CalcLine() }; line.put(.sign(.e)) }
    }
}

// MARK: 专项里的记号

extension CalcKey {
    /// 夹在两个数中间的：敲到它，前面自己进去的那几层先出来
    var infix: Bool { switch self { case .nPr, .nCr: true; case .word(let w): CalcTongue.infix.contains(w); case .cw(let m): m.infixMark; default: false } }
}
extension CalcAtom {
    /// 数字、小数点
    var figure: Bool { if case .sign(let s) = self { s.figure } else { false } }
    /// 专项里的记号，如 MatA
    var word: String? { if case .sign(.word(let w)) = self { w } else { nil } }
}
/// 一行里认哪些记号。普通计算和多数格子是 plain，复数、进制、矩阵、统计量、电子表格在它上面各添几个
enum CalcTongue: Hashable, Sendable {
    case plain, list, equation, complex(check: Bool), base(hex: Bool), matrix, vector, statistic, sheet
    static let infix: Set<String> = ["and", "or", "xor", "xnor", "∠", "·"]
    /// 数位只有 0–9、A–F 的整数，没有分数、根号
    var digits: Bool { if case .base = self { true } else { false } }
    var brackets: Bool { digits || self == .statistic }
    /// 哪些大写字母是记号，不是寄存器：十六进制的数位，表格的列
    var letters: String { switch self { case .base: "ABCDEF"; case .sheet: "ABCDE"; default: "" } }
    /// 括号里要填几项的词
    static let several: Set<String> = ["Angle", "dot", "cross", "Sum"]
    var commas: Bool { switch self { case .plain, .equation, .base: false; default: true } }
    var relations: String { switch self { case .equation, .sheet: "="; case .complex(true): "=≠<≤>≥"; default: "" } }
    private var words: [String] {
        switch self {
        case .plain, .list, .equation: []
        case .complex: ["i", "conj", "arg", "Re", "Im"]
        case .base: ["and", "or", "xor", "xnor", "not", "neg", "d", "h", "b", "o"]
        case .matrix: ["MatAns", "MatA", "MatB", "MatC", "MatD", "Det", "Trn", "Identity", "Ref", "Rref"]
        case .vector: ["VctAns", "VctA", "VctB", "VctC", "VctD", "UnitV", "Angle", "dot", "cross"]
        case .statistic: ["t", "P", "Q", "R"]
        case .sheet: ["Sum", "Mean", "Min", "Max"]
        }
    }
    private static let lexicon: [Self: [(name: String, key: CalcKey?)]] = Dictionary(uniqueKeysWithValues:
        [.complex(check: true), .complex(check: false), .base(hex: true), .base(hex: false), .matrix, .vector, .statistic, .sheet].map { tongue in
            (tongue, tongue.words.map { ($0.lowercased(), .word($0)) } + (tongue.digits ? [("ans", .ans)] + ["x", "y", "z"].map { ($0, .variable($0)) } : Calculator.names))
        })
    var names: [(name: String, key: CalcKey?)] { Self.lexicon[self] ?? Calculator.names }
    /// Ans、Det、Cos 这些词以 A–F 开头，头一个字母敲下去先当了变量。Asin 不算：照旧是 A × sin
    private static let leading: [Self: [String]] = Dictionary(uniqueKeysWithValues: ([.plain] + Array(lexicon.keys)).map { tongue in
        let all = tongue.names.map(\.name), set = Set(all)
        return (tongue, all.filter { $0.count > 1 && "abcdef".contains($0.first!) && !"xyz".contains($0.dropFirst().first!) && !set.contains(String($0.dropFirst())) })
    })
    func leads(_ s: String, more: Bool = false) -> Bool { (Self.leading[self] ?? Self.leading[.plain]!).contains { $0.hasPrefix(s) && (!more || $0 != s) } }
    /// 后面跟着括号的词，整个是一个因子
    static let callers: Set<String> = ["conj", "arg", "Re", "Im", "not", "neg", "Det", "Trn", "Identity", "Ref", "Rref", "UnitV", "Angle", "dot", "cross", "Sum", "Mean", "Min", "Max", "P", "Q", "R"]
    /// 单单一个字符就是一个记号的
    func glyph(_ c: Character) -> CalcKey? {
        if let r = CWRelation(rawValue: String(c)), relations.contains(c) { return .cw(.relation(r)) }
        switch (self, c) {
        case (.complex, "∠"), (.vector, "·"), (.sheet, "$"), (.sheet, ":"): return .word(String(c))
        case (.vector, "•"), (.vector, "⋅"): return .word("·")
        default: return nil
        }
    }
}

// MARK: 读

struct CalcFault: Error, Hashable { let say: String, spot: CalcSpot }
enum Calc {
    static func value(_ r: CalcRow, angle: CalcAngle, ans: CalcValue? = nil, memory: CalcMemory = .init()) throws -> CalcValue {
        try CalcRoom.deep {
            var p = Reader(row: r, path: [], angle: angle, ans: ans, memory: memory)
            return try p.whole("这一行还空着。")
        }
    }

    /// ÷R 与乘除同级。返回这行最后一次 ÷R 的余数，续算和 Ans 使用算式的数值。
    static func result(_ row: CalcRow,angle: CalcAngle,ans: CalcValue?,memory: CalcMemory) throws -> (CalcValue,CalcValue?) {
        try CalcRoom.deep {
            var reader = Reader(row:row,path:[],angle:angle,ans:ans,memory:memory)
            let v = try reader.whole("这一行还空着。")
            return (try memory.checked(v),reader.remainder)
        }
    }

    /// 定义 f、g 时只走一遍语法。不能代入一个随意的 x，合法的函数在该点可能无定义。
    static func checkSyntax(_ row: CalcRow) throws {
        try CalcRoom.deep {
            var reader = Reader(row:row, path:[], angle:.degree, ans:CalcValue(.zero), memory:.init(), syntaxOnly:true)
            _ = try reader.whole("请先填写函数。")
        }
    }

    private struct Reader {
        let row: CalcRow, path: [CalcSpot.Step], angle: CalcAngle, ans: CalcValue?, memory: CalcMemory
        var syntaxOnly = false
        var remainder: CalcValue?
        var i = 0
        func fault(_ s: String, _ at: Int) -> CalcFault { CalcFault(say: s, spot: CalcSpot(path: path, at: at)) }
        /// 算的时候出的毛病（除以 0）不知道自己在哪，在这儿补上
        func at(_ n: Int, _ f: () throws -> CalcValue) throws -> CalcValue {
            if syntaxOnly { return CalcValue(.zero) }
            do {
                let value = try f()
                return try memory.checked(memory.cw ? value.cwBounds() : value)
            } catch let w as CalcWoe { throw fault(w.say, n) }
        }
        func has(_ s: CalcSign) -> Bool { i < row.count && row[i].is(s) }
        mutating func whole(_ blank: String) throws -> CalcValue {
            guard !row.isEmpty else { throw fault(blank, 0) }
            let v = try sum(); guard i == row.count else { throw fault("多了一个右括号。", i) }
            return v
        }
        mutating func sum() throws -> CalcValue {
            var v = try term()
            while i < row.count, case .sign(let s) = row[i], [.add, .sub, .minus].contains(s) { i += 1; let w = try term(), u = v; v = try at(i) { try u.plus(s == .add ? w : w.negated) } }
            return v
        }
        mutating func term() throws -> CalcValue {
            var v = try count()
            while has(.mul) || has(.div) || has(.cw(.quotient)) {
                let by = has(.div), wantsRemainder = has(.cw(.quotient)), op = i
                i += 1
                let w = try count(), u = v
                if wantsRemainder && !syntaxOnly {
                    let divided = try at(op+1) { try u.over(w) }
                    v = divided
                    remainder = nil
                    if u.d > 0, w.d > 0, max(u.d,w.d) < 1e10, (1..<1e10).contains(divided.d) {
                        let n = divided.exact?.ratio.map { $0.n/$0.d } ?? Int128(divided.d)
                        let q = CalcValue(.init(whole:n))
                        let rest = try at(op+1) { try u.plus(w.times(q).negated) }
                        if rest.d > 0 && rest.d < w.d { v = q; remainder = rest }
                    }
                } else {
                    v = try at(i) { try by ? u.over(w) : u.times(w) }
                }
            }
            return v
        }
        mutating func count() throws -> CalcValue {
            var v = try chain()
            while has(.nPr) || has(.nCr) {
                let combinations = has(.nCr), n = v
                i += 1
                let r = try chain()
                v = try at(i) { try n.arrangements(r, combinations: combinations, cw: memory.cw) }
            }
            return v
        }
        /// 省掉的乘号先算：6÷2π 是 6÷(2π)，常见的科学计算器都是这样。负号管一整串：−3² 是 −9
        mutating func chain() throws -> CalcValue {
            var minus = false; while i < row.count, case .sign(let s) = row[i], [.minus, .sub, .add].contains(s) { if s != .add { minus.toggle() }; i += 1 }
            var v = try converted(negative:minus)
            while i < row.count, starts(row[i]) {
                let w = try converted(negative:false), u = v
                v = try at(i) { try u.times(w) }
            }
            return v
        }
        mutating func converted(negative: Bool) throws -> CalcValue {
            var v = try power()
            if negative { v = v.negated }
            while i < row.count, case .sign(.cw(let m)) = row[i], case .convert = m {
                let prior = v, index = i
                i += 1
                v = try at(index) { try m.apply(to:prior,in:angle) }
            }
            return v
        }
        func starts(_ a: CalcAtom) -> Bool { switch a { case .sign(let s): switch s { case .digit, .dot, .open, .pi, .e, .ans, .variable, .cw(.random): true; default: false }; case .up: false; default: true } }
        mutating func power() throws -> CalcValue {
            var v = try one()
            while i < row.count {
                let u = v
                // 科学记数法的 aEn 整体作为底数，a 自己带着平方也一样：2²E3 再平方是 4000 的平方。普通 ×10ⁿ 仍是两个因子。
                if case .call(.exponent,_) = row[i], !(i+1 < row.count && row[i+1].is(.cw(.dms))) { let scale = try one(); v = try at(i) { try u.times(scale) } }
                else if case .up(let r) = row[i] { let e = try inside(r, 0, "右上角还空着。"); i += 1; v = try at(i) { try u.to(e) } }
                else if has(.cw(.dms)) {
                    i += 1
                    for divisor in [60,3600] {
                        guard i < row.count, case .sign(let start) = row[i], start.figure else { break }
                        let amount = try number()
                        guard has(.cw(.dms)) else { throw fault("请在分、秒后按度分秒键。",i) }
                        i += 1
                        let prior = v
                        v = try at(i) { try prior.plus(amount.over(CalcValue(.init(whole:Int128(divisor))))) }
                    }
                    if has(.cw(.dms)) { throw fault("只填度、分、秒三部分。",i) }
                }
                else if case .sign(.cw(let mark)) = row[i], mark.postfix { i += 1; v = try at(i) { try mark.apply(to:u,in:angle) } }
                else if has(.factorial) { i += 1; v = try at(i) { try u.factorial(cw:memory.cw) } }
                else if has(.percent) { i += 1; v = try at(i) { try u.over(CalcValue(CalcRatio(whole: 100))) } }
                else { break }
            }
            return v
        }
        /// 走进第 slot 格里去算
        func inside(_ r: CalcRow, _ slot: Int, _ blank: String) throws -> CalcValue { var p = Reader(row: r, path: path + [.init(i: i, slot: slot)], angle: angle, ans: ans, memory: memory, syntaxOnly:syntaxOnly); return try p.whole(blank) }
        mutating func one() throws -> CalcValue {
            guard i < row.count else { throw fault(lacks(), i) }
            let me = i + 1                                               // 出了毛病，光标停在这样东西后面
            switch row[i] {
            case .sign(.digit), .sign(.dot): return try number()
            case .sign(.cw(.random)): i += 1; return CalcValue(CalcRatio(Int128(Int.random(in:0..<1000)),1000)!)
            case .sign(.pi): i += 1; return .pi
            case .sign(.e): i += 1; return .e
            case .sign(.variable(let name)): i += 1; return try at(me) { try memory.realValue(name) }
            case .sign(.ans): i += 1; return try at(me) { try memory.realAnswer(ans) }
            case .sign(.open):
                i += 1; if i == row.count || has(.close) { throw fault("括号里还空着。", i) }
                let v = try sum(); if memory.cw && i == row.count { return v }; guard has(.close) else { throw fault("少了一个右括号。", i) }
                i += 1; return v
            case .sign(.close): throw fault(i > 0 && row[i - 1].op ? lacks() : "多了一个右括号。", i)
            case .sign: throw fault(lacks(), i)
            case .up: throw fault("右上角那个数，前面少了一个底。", i)
            case .kept(let v): i += 1; return v
            case .frac(let a, let b): let x = try inside(a, 0, "分子还空着。"), y = try inside(b, 1, "分母还空着。"); i += 1; return try at(me) { try x.over(y) }
            case .root(let a): let x = try inside(a, 0, "根号里还空着。"); i += 1; return try at(me) { try x.root() }
            case .nroot(let k, let a): let n = try inside(k, 0, "几次根还没写。"), x = try inside(a, 1, "根号里还空着。"); i += 1; return try at(me) { try x.root(n) }
            case .call(.exponent,let a):
                guard a.exponent else { throw fault(CalcCall.power,i) }
                let n = try inside(a,0,"还没填指数。")
                i += 1
                return try at(me) { try CalcValue(.ten).to(n) }
            case .template(let f,let fields) where f.analysisFields != nil:
                return try analysis(f,fields,template:true)
            case .call(let f,let a) where f.analysisFields != nil:
                let fields = a.split(separator:.sign(.comma),omittingEmptySubsequences:false).map(Array.init)
                return try analysis(f,fields,template:false)
            case .template(let f,let fields):
                let expected = f == .log ? 2 : f.numericArguments ?? 0
                guard fields.count == expected, expected > 1 else { throw fault("请检查函数。",i) }
                let values = try fields.enumerated().map { index,field in
                    let missing = f == .log ? (index == 0 ? "还没填底数。" : "还没填真数。") : "\(f.name) 还有参数没填。"
                    return try inside(field,index,missing)
                }
                i += 1
                if syntaxOnly { return CalcValue(.zero) }
                if f == .log { return try logarithm(values[0],values[1],me) }
                return try at(me) { try f.numeric(values,parts:fields,rounding:memory.rounding) }
            case .call(let f, let a) where f.numericArguments != nil:
                let parts = a.split(separator:.sign(.comma),omittingEmptySubsequences:false).map(Array.init)
                guard parts.count == f.numericArguments else { throw fault("\(f.name) 需要 \(f.numericArguments ?? 1) 个参数。",i) }
                let values = try parts.map { try inside($0,0,"\(f.name) 还有参数没填。") }
                i += 1
                if syntaxOnly { return CalcValue(.zero) }
                return try at(me) { try f.numeric(values,parts:parts,rounding:memory.rounding) }
            case .call(.log, let a) where a.contains(.sign(.comma)):
                let parts = a.split(separator: .sign(.comma), omittingEmptySubsequences: false)
                guard parts.count == 2 else { throw fault("log 只填底数和真数。", i) }
                let b = try inside(Array(parts[0]), 0, "还没填底数。")
                let n = try inside(Array(parts[1]), 0, "还没填真数。"); i += 1
                if syntaxOnly { return CalcValue(.zero) }
                return try logarithm(b,n,me)
            case .call(let f, let a):
                let x = try inside(a, 0, f == .ten || f == .exp ? "右上角还空着。" : "\(f.name) 的括号里还空着。"); i += 1
                if syntaxOnly { return CalcValue(.zero) }
                if f == .fx || f == .gx {
                    var mem = memory
                    guard let def = mem.functions.removeValue(forKey: f) else { throw fault("请先定义 \(f.rawValue)(x)，不能循环引用。", me) }
                    mem.values["x"] = x
                    do { return try Calc.value(def, angle: angle, ans: ans, memory: mem) }
                    catch let bad as CalcFault { throw fault(bad.say, me) }
                }
                return try at(me) {
                    if memory.cw { try x.checkCWInput(f,angle:angle) }
                    return try x.put(into:f,angle:angle)
                }
            }
        }
        /// 这里该有个数却没有：说清楚是哪个符号的前面还是后面
        mutating func analysis(_ f: CalcCall,_ fields: [CalcRow],template: Bool) throws -> CalcValue {
            let start = i
            let count = f.templateCount
            let extra = (f == .diff || f == .integral) && fields.count == count+1
            guard !memory.sampling, fields.count == count || extra else { throw fault("请检查函数参数。",i) }
            let body = fields[0]
            if body.isEmpty { throw CalcFault(say:"请先填写函数。",spot:.init(path:path + [.init(i:i,slot:0)])) }
            do { try Calc.checkSyntax(body) }
            catch let error as CalcFault {
                let spot = CalcSpot(path:path + [.init(i:i,slot:0)] + error.spot.path,at:error.spot.at)
                throw CalcFault(say:error.say,spot:spot)
            }
            var limits = [Double]()
            for j in 1..<fields.count {
                limits.append(try inside(fields[j],template ? j : 0,"请检查函数参数。").d)
            }
            i += 1
            if syntaxOnly { return CalcValue(.zero) }
            var mem = memory
            mem.sampling = true
            let evaluator = SciFunction(row:body,variable:"x",env:.init(angle:angle,memory:mem,ans:ans))
            do {
                return try at(start) {
                    switch f {
                    case .diff:
                        return try .scalar(evaluator.derivative(limits[0],tolerance:extra ? limits[1] : 1e-16))
                    case .integral:
                        return try .scalar(evaluator.integral(limits[0],limits[1],tolerance:extra ? limits[2] : 1e-10))
                    case .sigma,.product:
                        return try evaluator.sum(limits[0],limits[1],product:f == .product)
                    default: throw CalcWoe(say:"请检查函数参数。")
                    }
                }
            } catch let error as CalcFault { throw fault(error.say,start) }
        }
        func logarithm(_ b: CalcValue,_ n: CalcValue,_ me: Int) throws -> CalcValue {
            guard b.d > 0, b.naturalLog != 0 else { throw fault("底数要大于 0 且不能是 1。", me) }
            guard n.d > 0 else { throw fault("真数要大于 0。", me) }
            let t = n.naturalLog / b.naturalLog
            if abs(t) < 1000, let q = try? b.to(CalcValue(CalcRatio(whole:Int128(t.rounded())))), let exact = n.exact, q.exact == exact {
                return CalcValue(CalcRatio(whole:Int128(t.rounded())))
            }
            return try at(me) { try CalcValue(nil,t) }
        }
        func lacks() -> String {
            func mark(_ n: Int) -> String? { guard row.indices.contains(n), case .sign(let s) = row[n] else { return nil }; return switch s { case .add: "+"; case .sub, .minus: "−"; case .mul: "×"; case .div: "÷"; default: nil } }
            switch (mark(i - 1), mark(i)) {
            case (let a?, let b?): return "「\(a)」和「\(b)」中间少了一个数。"
            case (let a?, nil): return "「\(a)」后面少了一个数。"
            case (nil, let b?): return "「\(b)」前面少了一个数。"
            default: return "这里少了一个数。"
            }
        }
        mutating func number() throws -> CalcValue {
            var s = "", dots = 0; let from = i
            loop: while i < row.count, case .sign(let c) = row[i] {
                switch c { case .digit(let n): s.append(String(n)); case .dot: dots += 1; if dots > 1 { throw fault("多了一个小数点。", i + 1) }; s.append("."); default: break loop }
                i += 1
            }
            guard s != "." else { throw fault("小数点两边都没有数。", from + 1) }
            return try at(i) { try CalcValue(typed: s) }
        }
    }
}
extension CalcCall { static let power = "科学记数法的指数填一位或两位整数。"; var name: String { switch self { case .asin: "sin⁻¹"; case .acos: "cos⁻¹"; case .atan: "tan⁻¹"; case .ten: "10ˣ"; case .exp: "eˣ"; default: rawValue } } }

// MARK: 数

/// 算不了的一句话，还不知道在哪
struct CalcWoe: Error { let say: String }

/// 一个分数，分母是正的，约到最简。装不下（一百二十位二进制）就是空，外面改用小数接着算
struct CalcRatio: Hashable, Sendable {
    let n: Int128, d: Int128
    static let zero = CalcRatio(whole: 0), one = CalcRatio(whole: 1), half = CalcRatio(1, 2)!, ten = CalcRatio(whole: 10)
    init(whole: Int128) { n = whole; d = 1 }
    init?(_ a: Int128, _ b: Int128) {
        guard b != 0, a.magnitude >> 120 == 0, b.magnitude >> 120 == 0 else { return nil }
        let g = Int128(Self.gcd(a.magnitude, b.magnitude)); n = b < 0 ? -(a / g) : a / g; d = b < 0 ? -(b / g) : b / g
    }
    private static func gcd(_ a: UInt128, _ b: UInt128) -> UInt128 {
        var a = a, b = b; while b != 0, (a | b) >> 64 != 0 { (a, b) = (b, a % b) }; if b == 0 { return a }
        var x = UInt64(a), y = UInt64(b); while y != 0 { (x, y) = (y, x % y) }; return UInt128(x)
    }
    static func times(_ a: Int128, _ b: Int128) -> Int128? { let r = a.multipliedReportingOverflow(by: b); return r.overflow ? nil : r.partialValue }
    static func plus(_ a: Int128, _ b: Int128) -> Int128? { let r = a.addingReportingOverflow(b); return r.overflow ? nil : r.partialValue }
    // 用最小公分母相加。先消掉约分因子，避免两个 20 位小数相减时中间分母溢出。
    func plus(_ o: Self) -> Self? {
        if d == 1 && o.d == 1 { return Self.plus(n,o.n).flatMap { Self($0,1) } }
        let g = Int128(Self.gcd(d.magnitude,o.d.magnitude)), a = d/g, b = o.d/g
        guard let x = Self.times(n,b), let y = Self.times(o.n,a), let sum = Self.plus(x,y) else { return nil }
        let h = Int128(Self.gcd(sum.magnitude,g.magnitude))
        guard let denominator = Self.times(a,o.d/h) else { return nil }
        return Self(sum/h,denominator)
    }
    func times(_ o: Self) -> Self? {
        if o == .one { return self }
        if self == .one { return o }
        let a = Int128(Self.gcd(n.magnitude,o.d.magnitude)), b = Int128(Self.gcd(o.n.magnitude,d.magnitude))
        guard let x = Self.times(n/a,o.n/b), let y = Self.times(d/b,o.d/a) else { return nil }
        return Self(x,y)
    }
    var flipped: Self? { Self(d, n) }
    var negated: Self { Self(-n, d)! }
    func to(_ k: Int) -> Self? {
        guard k >= 0 else { return flipped?.to(-k) }
        var out = Self.one, b = self, k = k; while k > 0 { if k & 1 == 1 { guard let o = out.times(b) else { return nil }; out = o }; k >>= 1; if k > 0 { guard let s = b.times(b) else { return nil }; b = s } }
        return out
    }
    /// 正好开得尽的 k 次方根。负数只有 k 是单数才有
    func root(_ k: Int) -> Self? {
        guard k >= 1, n >= 0 || k & 1 == 1, let a = Self.root(n < 0 ? -n : n, k), let b = Self.root(d, k) else { return nil }
        return Self(n < 0 ? -a : a, b)
    }
    static func root(_ v: Int128, _ k: Int) -> Int128? {
        if v < 2 || k == 1 { return v }; if k > 120 { return nil }
        var r = Int128(pow(Double(v), 1 / Double(k)).rounded()); if k == 2 { for _ in 0..<3 { r = (r + v / r) / 2 } }                       // 很长的平方数，小数估的根差几个，再逼近几步
        return [r - 1, r, r + 1].first { $0 > 1 && Self(whole: $0).to(k)?.n == v }
    }
    /// 开平方：能搬到根号外面的搬出来，v = out² × inside。太长、分不开的给空
    static func split(_ v: Int128) -> (out: Int128, inside: Int)? {
        if let r = root(v, 2) { return (r, 1) }
        let big: Int128 = 1_000_000_000_000; var m = v, out: Int128 = 1, inside: Int128 = 1, p: Int128 = 2
        while m > big, p < 1000 { while m % (p * p) == 0 { m /= p * p; out *= p }; if m % p == 0 { m /= p; inside *= p; if inside > big { return nil } }; p += p == 2 ? 1 : 2 }
        if m > big { return root(m, 2).map { (out * $0, Int(inside)) } }
        var s = Int(m), q = Int(p); while q * q * q <= s { while s % (q * q) == 0 { s /= q * q; out *= Int128(q) }; if s % q == 0 { s /= q; inside *= Int128(q) }; q += q == 2 ? 1 : 2 }      // 试到立方根就够：剩下的不是质数、两个质数相乘，就是一个平方
        if let r = root(Int128(s), 2) { return (out * r, Int(inside)) }
        inside *= Int128(s); return inside > big ? nil : (out, Int(inside))
    }
}

/// 精确值：几项加起来，每一项是「分数 × √n × π 的几次方」，n 里没有能开出来的
struct CalcExact: Hashable, Sendable {
    struct Kind: Hashable, Sendable { let n: Int, p: Int; static let plain = Kind(n: 1, p: 0), pi = Kind(n: 1, p: 1) }
    private(set) var terms: [Kind: CalcRatio]
    init(_ r: CalcRatio, _ k: Kind = .plain) { terms = r.n == 0 ? [:] : [k: r] }
    private init(all: [Kind: CalcRatio]) { terms = all }
    var zero: Bool { terms.isEmpty }
    /// 只有一个分数
    var ratio: CalcRatio? { zero ? .zero : terms.count == 1 ? terms[.plain] : nil }
    var negated: Self { Self(all: terms.mapValues(\.negated)) }
    func plus(_ o: Self) -> Self? {
        var t = terms; for (k, v) in o.terms { if let w = t[k] { guard let s = w.plus(v) else { return nil }; t[k] = s.n == 0 ? nil : s } else { t[k] = v } }
        return t.count > 8 ? nil : Self(all: t)
    }
    func times(_ o: Self) -> Self? {
        var out = Self(all: [:])
        for (a, x) in terms { for (b, y) in o.terms {
            var g = a.n, h = b.n; while h != 0 { (g, h) = (h, g % h) }                                    // √6 × √10 = 2√15
            let m = (a.n / g).multipliedReportingOverflow(by: b.n / g)
            guard !m.overflow, m.partialValue <= 1_000_000_000_000, abs(a.p + b.p) < 40, let c = x.times(y)?.times(CalcRatio(whole: Int128(g))), let s = out.plus(Self(c, Kind(n: m.partialValue, p: a.p + b.p))) else { return nil }
            out = s
        } }
        return out
    }
    /// 一项的直接倒过来；两项、π 的次数一样的，上下同乘一个 a − b，把分母里的根号去掉。再多就不精确算了
    var flipped: Self? {
        if terms.count == 1, let (k, v) = terms.first { return v.times(CalcRatio(whole: Int128(k.n)))?.flipped.map { Self($0, Kind(n: k.n, p: -k.p)) } }
        guard terms.count == 2, Set(terms.keys.map(\.p)).count == 1, let (k, v) = terms.first, let mate = Self(v, k).plus(Self(all: terms.filter { $0.key != k }).negated), let low = times(mate), low.terms.count == 1, let f = low.flipped else { return nil }
        return mate.times(f)
    }
    func to(_ k: Int) -> Self? {
        guard k >= 0 else { return flipped?.to(-k) }; if let r = ratio { return r.to(k).map { Self($0) } }; guard k <= 200 else { return nil }
        var out = Self(.one), b = self, k = k; while k > 0 { if k & 1 == 1 { guard let o = out.times(b) else { return nil }; out = o }; k >>= 1; if k > 0 { guard let s = b.times(b) else { return nil }; b = s } }
        return out
    }
    /// 开平方，外面已经看过不是负的
    var root: Self? {
        if zero { return self }
        if terms.count == 1, let (k, v) = terms.first { return k.n == 1 && k.p % 2 == 0 ? Self.root(v).flatMap { $0.times(Self(.one, Kind(n: 1, p: k.p / 2))) } : nil }
        // √(a + b√n)：a² − b²n 正好开得尽，就拆得成 √x ± √y。√(3 + 2√2) = 1 + √2
        guard terms.count == 2, let a = terms[.plain], a.n > 0, let (k, b) = terms.first(where: { $0.key != .plain }), k.p == 0,
              let aa = a.times(a), let bb = b.times(b)?.times(CalcRatio(whole: Int128(k.n))), let gap = aa.plus(bb.negated), let s = gap.root(2),
              let x = a.plus(s)?.times(.half), let y = a.plus(s.negated)?.times(.half), let p = Self.root(x), let q = Self.root(y) else { return nil }
        return p.plus(b.n < 0 ? q.negated : q)
    }
    static func root(_ v: CalcRatio) -> Self? {
        guard v.n >= 0, let a = CalcRatio.split(v.n), let b = CalcRatio.split(v.d), let low = CalcRatio.times(b.out, Int128(b.inside)), let r = CalcRatio(a.out, low) else { return nil }      // 分母里不留根号
        let m = a.inside.multipliedReportingOverflow(by: b.inside); return m.overflow || m.partialValue > 1_000_000_000_000 ? nil : Self(r, Kind(n: m.partialValue, p: 0))
    }
    /// 换成小数，三十位的功夫算：减到只剩零头的（99 − 70√2）也准。数大得连三十位都不够看的给空
    var double: Double? {
        var sum = Twin(0), most = 0.0
        for (k, v) in terms { var t = Twin(v.n) / Twin(v.d); if k.n > 1 { t = t * Twin(root: k.n) }; for _ in 0..<abs(k.p) { t = k.p > 0 ? t * .pi : t / .pi }; sum = sum + t; most = max(most, abs(t.hi)) }
        // Twin 约 31 位有效数字，消掉前 20 位后仍能给出显示所需的 10 位。
        return abs(sum.hi) < most * 1e-20 ? wide?.double : sum.hi
    }
}
/// 两个小数接着写的一个数，三十位出头
private struct Twin {
    var hi: Double, lo = 0.0
    init(_ v: Double, _ w: Double = 0) { hi = v; lo = w }
    init(_ v: Int128) { hi = Double(v); lo = Double(v - Int128(hi)) }
    init(root n: Int) { let v = Double(n), r = v.squareRoot(); hi = r; lo = v.addingProduct(-r, r) / (2 * r) }
    static let pi = Twin(3.141592653589793, 1.2246467991473532e-16)
    static func sum(_ a: Double, _ b: Double) -> Twin { let s = a + b, t = s - a; return Twin(s, (a - (s - t)) + (b - t)) }
    static func + (a: Twin, b: Twin) -> Twin { let s = sum(a.hi, b.hi), t = sum(a.lo, b.lo), u = sum(s.hi, s.lo + t.hi); return sum(u.hi, u.lo + t.lo) }
    static func * (a: Twin, b: Twin) -> Twin { let p = a.hi * b.hi; return sum(p, (-p).addingProduct(a.hi, b.hi) + (a.hi * b.lo + a.lo * b.hi)) }
    static func / (a: Twin, b: Twin) -> Twin { let q = a.hi / b.hi, r = a + b * Twin(-q), s = r.hi / b.hi, t = r + b * Twin(-s); return sum(q, s) + Twin(t.hi / b.hi) }
}

/// 分数和根式装不下时才使用。把十进制尾数和数量级分开，避免 10⁻⁹⁹ 附近的除法
/// 撞到系统 Decimal 的指数下限。尾数保留额外保护位，显示和 Rnd 再按十进制舍入。
private struct CalcWide: Hashable, Sendable {
    let m: Decimal, e: Int                   // m × 10^e，非零时 1 ≤ |m| < 10
    init(_ value: Decimal, _ exponent: Int = 0) {
        if value == 0 { m = 0; e = 0; return }
        let digits = value.significand, shift = digits.description.count-1
        m = Decimal(sign:value.sign,exponent:-shift,significand:digits)
        e = exponent + value.exponent + shift
    }
    init(_ r: CalcRatio) {
        let n = Self(Decimal(string:String(r.n))!)
        self = r.d == 1 ? n : n/Self(Decimal(string:String(r.d))!)
    }
    static let pi = Self(Decimal(string:"3.14159265358979323846264338327950288419")!)
    static let euler = Self(Decimal(string:"2.71828182845904523536028747135266249776")!)
    static let upper = Decimal(string:"9.999999999")!
    var double: Double { Double(m.description+"e"+String(e)) ?? .nan }
    var negated: Self { Self(-m,e) }
    static func + (a: Self, b: Self) -> Self {
        if a.m == 0 { return b }
        if b.m == 0 { return a }
        if a.e < b.e { return b + a }
        guard a.e-b.e <= 38 else { return a }
        let sum = a.m + b.m * Decimal(sign:.plus,exponent:b.e-a.e,significand:1)
        // 消去全部 23 位后，循环除法的末尾误差不能放大成一个新的答案。
        return abs(sum) < Decimal(sign:.plus,exponent:-23,significand:1) ? Self(0) : Self(sum,a.e)
    }
    static func * (a: Self, b: Self) -> Self { Self(a.m*b.m,a.e+b.e) }
    static func / (a: Self, b: Self) -> Self {
        // 系统对两个长尾数做除法时可能提前截断。用余数乘倒数补齐商的低位。
        let q = a.m/b.m, remainder = a.m - b.m*q
        return Self(remainder == 0 ? q : q + remainder*(1/b.m),a.e-b.e)
    }
    func power(_ p: Int) -> Self {
        var n = abs(p), factor = self, result = Self(1)
        while n != 0 {
            if n & 1 == 1 { result = result * factor }
            n >>= 1
            if n != 0 { factor = factor * factor }
        }
        return p < 0 ? Self(1)/result : result
    }
    func root() -> Self {
        if m == 0 { return self }
        let odd = e & 1, a = odd == 0 ? m : m*10
        var x = Decimal(NSDecimalNumber(decimal:a).doubleValue.squareRoot())
        for _ in 0..<2 { x += (a - x*x)*(1/x)/2 }
        return Self(x,(e-odd)/2)
    }
    func roundedMagnitude(_ n: Int) -> Decimal {
        var value = abs(m), rounded = Decimal()
        NSDecimalRound(&rounded,&value,n-1,.plain)
        return rounded
    }
    func significant(_ n: Int) -> (String,Int) {
        let rounded = roundedMagnitude(n), digits = rounded.significand.description
        return (digits + String(repeating:"0",count:max(0,n-digits.count)),e + (rounded == 10 ? 1 : 0))
    }
}

private extension CalcExact {
    var wide: CalcWide? {
        if let ratio { return CalcWide(ratio) }
        var sum = CalcWide(0)
        for (kind,r) in terms {
            var value = CalcWide(r)
            if kind.n > 1 { value = value * CalcWide(Decimal(kind.n)).root() }
            if kind.p != 0 { value = value * CalcWide.pi.power(kind.p) }
            sum = sum + value
        }
        return sum.m == 0 ? nil : sum
    }
}

struct CalcValue: Hashable, Sendable {
    let exact: CalcExact?, d: Double
    private let carry: CalcWide?
    private var wide: CalcWide? { carry ?? exact?.wide }
    var decimalCoefficient: Decimal? {
        guard let x = wide else { return nil }
        return Decimal(string:x.m.description+"e"+String(x.e),locale:Locale(identifier:"en_US_POSIX"))
    }
    private var estimated: CalcWide? { wide ?? Decimal(string:String(d)).map { CalcWide($0) } }
    static let pi = CalcValue(CalcExact(.one, .pi)), e = CalcValue(exact:nil,d:2.718281828459045,carry:.euler)
    private init(exact: CalcExact?, d: Double, carry: CalcWide? = nil) { self.exact = exact; self.d = d; self.carry = carry }
    private init(_ x: CalcExact) { self.init(exact:x,d:x.double ?? 0) }
    private init(wide value: CalcWide) throws {
        let number = value.double
        guard number.isFinite else { throw CalcWoe(say:"这个数太大了，装不下。") }
        self.init(exact:nil,d:number,carry:value)
    }
    private func usingWide(_ other: Self, _ operation: (CalcWide,CalcWide) -> CalcWide) throws -> Self? {
        guard other.carry != nil || other.exact != nil, let a = wide, let b = other.wide else { return nil }
        return try Self(wide:operation(a,b))
    }
    fileprivate func cwBounds() throws -> Self {
        // 只在边界处去掉保护位，避免等值的乘除往返被判成越界。
        let high = carry.map { $0.e == 99 && $0.roundedMagnitude(23) > CalcWide.upper } ?? false
        if abs(d) > 9.999999999e99 || high {
            throw CalcWoe(say:"计算结果超出 10⁹⁹ 数量级。")
        }
        if let carry, carry.e < -99, carry.e != -100 || carry.roundedMagnitude(23) < 10 { return Self(.zero) }
        return self
    }
    static func roundedCW(_ n: Int128, exponent: Int) throws -> Self {
        try Self(wide:CalcWide(Decimal(string:String(n))!,exponent))
    }
    init(_ r: CalcRatio) { self.init(CalcExact(r)) }
    /// near：一路用小数算下来的。精确值换得准就用精确值换的，换不准（几十位的根号式）用它
    init(_ x: CalcExact?, _ near: Double) throws {
        let v = x.flatMap(\.double) ?? near; guard v.isFinite else { throw CalcWoe(say: "这个数太大了，装不下。") }
        self.init(exact:x,d:v == 0 ? 0 : v)                                    // 负零也写成 0
    }
    fileprivate init(typed s: String) throws {
        let low = s.firstIndex(of: ".").map { s.distance(from: $0, to: s.endIndex) - 1 } ?? 0, all = s.filter { $0 != "." }
        if all.count <= 36, let n = Int128(all), let ten = CalcRatio.ten.to(low), let r = CalcRatio(n, ten.n) { self.init(r) }
        else if let value = Decimal(string:s), value.isFinite { try self.init(wide:CalcWide(value)) }
        else { try self.init(nil, Double("0" + s + (s.hasSuffix(".") ? "0" : "")) ?? .infinity) }
    }
    fileprivate var zero: Bool { exact?.zero ?? (d == 0) }
    fileprivate var ratio: CalcRatio? { exact?.ratio }
    // 取整、定点舍入、判断定义域时按 23 位内部数值取数，不把近似数标成精确答案。
    var cwNumericInput: Self {
        guard let carry else { return self }
        let (s,e) = carry.significant(23)
        guard let n = Int128(s), let k = CalcRatio.ten.to(e-22),
              let value = k.times(CalcRatio(whole:d < 0 ? -n : n)) else { return self }
        return Self(value)
    }
    private var isInteger: Bool { cwNumericInput.ratio.map { $0.d == 1 } ?? (d.rounded() == d) }
    // 底数接近 ±1 时，先在分数里算 |底数| − 1。大指数会放大这里的舍入误差。
    private var nearOneLog: Double? {
        guard abs(abs(d)-1) <= 0.5, let r = cwNumericInput.ratio else { return nil }
        return log1p(Double(abs(r.n)-r.d) / Double(r.d))
    }
    fileprivate var naturalLog: Double { nearOneLog ?? log(d) }
    var negated: CalcValue { CalcValue(exact:exact?.negated,d:d == 0 ? 0 : -d,carry:carry?.negated) }
    func plus(_ o: Self) throws -> Self {
        if let c = exact.flatMap({ a in o.exact.flatMap { a.plus($0) } }) { return try Self(c, d + o.d) }
        if let value = try usingWide(o,+) { return value }
        // 一个数是近似的函数值，另一项大出六个数量级时，Double 留不住小项的十位有效数字。
        let small = min(abs(d),abs(o.d))
        if small > 0, small*1e6 < max(abs(d),abs(o.d)), let a = estimated, let b = o.estimated {
            return try Self(wide:a+b)
        }
        let s = d + o.d; return try Self(nil, abs(s) < 1e-14 * max(abs(d), abs(o.d)) ? 0 : s)                      // 两个差不多大的减下来只剩零头，零头全是误差，跟真的计算器一样当 0
    }
    func times(_ o: Self) throws -> Self {
        if zero || o.zero { return Self(.zero) }
        if let c = exact.flatMap({ a in o.exact.flatMap { a.times($0) } }) { return try Self(c,d*o.d) }
        return try usingWide(o,*) ?? Self(nil,d*o.d)
    }
    func over(_ o: Self) throws -> Self {
        guard !o.zero else { throw CalcWoe(say: "不能除以 0。") }
        if zero { return Self(.zero) }
        if let c = exact.flatMap({ a in o.exact?.flipped.flatMap { a.times($0) } }) { return try Self(c,d/o.d) }
        return try usingWide(o,/) ?? Self(nil,d/o.d)
    }
    func to(_ e: Self) throws -> Self {
        if zero { if e.zero { throw CalcWoe(say: "0 的 0 次方没有值。") }; if e.d < 0 { throw CalcWoe(say: "0 的负数次方是除以 0，没有值。") }; return Self(.zero) }
        guard let r = e.ratio else {
            if d < 0, e.exact != nil || e.d.rounded() != e.d { throw CalcWoe(say: "负数的这个次方没有值。") }
            return try Self(nil, pow(d, e.d))
        }
        let odd = r.d & 1 == 1
        if d < 0, !odd { throw CalcWoe(say: r.d == 2 ? "负数不能开平方。" : "负数不能开 \(r.d) 次方。") }
        let exponent = Double(r.n) / Double(r.d)
        let magnitude = nearOneLog.map { exp($0 * exponent) } ?? pow(abs(d),exponent)
        let near = d < 0 && r.n % 2 != 0 ? -magnitude : magnitude
        // 负数的实数次幂只取决于最简分母的奇偶，求精确根式的开销上限不能用来判定定义域。
        guard r.d <= 1000, r.n.magnitude < 1_000_000_000 else { return try Self(nil, near) }
        let p = Int(r.n), q = Int(r.d)
        if q == 1 {
            if let answer = exact?.to(p) { return try Self(answer,near) }
            if near.isFinite, near != 0, let wide { return try Self(wide:wide.power(p)) }
            return try Self(nil,near)
        }
        if q == 2 && p == 1 { return try root() }
        guard let x = ratio else { return try Self(q == 2 ? exact?.root?.to(p) : nil, near) }
        return try Self(x.root(q)?.to(p).map { CalcExact($0) } ?? (odd ? nil : x.root(q / 2).flatMap(CalcExact.root)?.to(p)), near)      // 8^(2/3) = 4；2^(3/2) = 2√2
    }
    func root() throws -> Self {
        if d < 0 { throw CalcWoe(say: "负数不能开平方。") }
        if let root = exact?.root { return try Self(root,d.squareRoot()) }
        if let wide, wide.m >= 0 { return try Self(wide:wide.root()) }
        return try Self(nil,d.squareRoot())
    }
    func root(_ k: Self) throws -> Self {
        if k.zero { throw CalcWoe(say: "不能开 0 次方。") }
        if let r = k.ratio { if r == CalcRatio(whole: 2) { return try root() }; if d < 0, r.n % 2 == 0 { throw CalcWoe(say: "负数不能开 \(CalcValue(r).plain) 次方。") } }
        return try to(Self(.one).over(k))
    }

    // MARK: 角和对数

    /// 角换成「几倍的 π」，落在 0 到 2 之间：正好是 30°、45° 的倍数，才有精确值
    private func turns(_ rad: Bool) -> CalcRatio? {
        guard let x = exact else { return nil }; if x.zero { return .zero }
        let r = rad ? x.terms.count == 1 ? x.terms[.pi] : nil : x.ratio?.times(CalcRatio(1, 180)!)
        guard let r, [1, 2, 3, 4, 6].contains(r.d) else { return nil }
        let two = 2 * r.d, m = r.n % two; return CalcRatio(m < 0 ? m + two : m, r.d)
    }
    /// 那几个角的 sin。k：几个 15°，0 到 23，只认 30°、45° 的倍数
    private static func sine(_ k: Int) -> CalcExact? {
        let a = k % 12; let v: CalcExact
        switch min(a, 12 - a) { case 0: v = CalcExact(.zero); case 2: v = CalcExact(.half); case 3: v = CalcExact(.half, .init(n: 2, p: 0)); case 4: v = CalcExact(.half, .init(n: 3, p: 0)); case 6: v = CalcExact(.one); default: return nil }
        return k % 24 >= 12 ? v.negated : v
    }
    /// 先在分数或 π 的系数中减去最近的整象限，最后才转弧度。
    /// 直接把 90° + ε 换成 Double 会丢掉 ε，甚至把正切的符号算反。
    private func reducedTrig(_ f: CalcCall, rad: Bool) -> Double? {
        let quarter = rad ? Double.pi/2 : 90
        guard abs(d) > quarter/2, abs(d) <= 1e10 else { return nil }
        let count = Int128((d/quarter).rounded()), quadrant = Int(count & 3)
        let x: Double
        if let exact {
            let offset = rad ? CalcExact(CalcRatio(-count,2)!, .pi) : CalcExact(CalcRatio(whole:-90*count))
            guard let delta = exact.plus(offset)?.double else { return nil }
            x = rad ? delta : delta * .pi / 180
        } else {
            guard !rad else { return nil }
            x = (d - 90*Double(count)) * .pi / 180
        }
        if f == .tan { return quadrant & 1 == 0 ? tan(x) : -1/tan(x) }
        let k = (quadrant + (f == .cos ? 1 : 0)) & 3
        let v = k & 1 == 0 ? sin(x) : cos(x)
        return k < 2 ? v : -v
    }
    /// 科学键盘的取值范围按角度模式分别检查。
    fileprivate func checkCWInput(_ f: CalcCall, angle: CalcAngle) throws {
        switch f {
        case .sin, .cos, .tan:
            try angle.validateCW(d,exact:ratio)
        case .asin, .acos:
            if let r = cwNumericInput.ratio, r.n.magnitude > r.d.magnitude { throw CalcWoe(say: "\(f.name) 里的数要在 −1 和 1 之间。") }
        case .sinh, .cosh:
            if abs(d) > 230.2585092 { throw CalcWoe(say:"双曲正弦或余弦的输入绝对值不能超过 230.2585092。") }
        case .asinh, .acosh:
            if abs(d) > 4.999999999e99 { throw CalcWoe(say:"反双曲正弦或余弦的输入绝对值不能超过 4.999999999 × 10⁹⁹。") }
        case .atanh:
            if abs(d) > 0.9999999999 { throw CalcWoe(say:"反双曲正切的输入绝对值不能超过 0.9999999999。") }
        case .ten, .exponent:
            if d > 99.99999999 { throw CalcWoe(say:"以 10 为底的指数不能超过 99.99999999。") }
        default: break
        }
    }
    fileprivate func factorial(cw: Bool = false) throws -> Self {
        if cw && !(d >= 0 && d <= 69 && isInteger) { throw CalcWoe(say:"阶乘只接受 0 到 69 的整数。") }
        guard d >= 0, d <= 170, isInteger else { throw CalcWoe(say: "阶乘只接受 0 到 170 的整数。") }
        return try arrangements(self, combinations: false)
    }
    fileprivate func arrangements(_ r: Self, combinations: Bool, cw: Bool = false) throws -> Self {
        if cw && d >= 1e10 { throw CalcWoe(say:"排列组合中的 n 必须小于 10¹⁰。") }
        guard d >= 0, isInteger, d <= 1e10, r.d >= 0, r.isInteger, r.d <= d else {
            throw CalcWoe(say: "n 和 r 取非负整数，r 不超过 n，n ≤ 10¹⁰。")
        }
        let k = Int(combinations ? min(r.d, d-r.d) : r.d)
        var value = Self(.one), numerator = 1.0
        for j in 0..<min(k, 1100) {
            // 取 r 和 n−r 中较小的一边。每轮先除 j! 会掩盖连乘上限。
            if cw && combinations {
                numerator *= d - Double(j)
                guard numerator < 1e100 else { throw CalcWoe(say:"组合数的连乘积超出范围。") }
            }
            let a = Self(CalcRatio(whole: Int128(d)-Int128(j)))
            value = try value.times(a)
            if combinations { value = try value.over(Self(CalcRatio(whole: Int128(j+1)))) }
        }
        return value
    }
    func put(into f: CalcCall, angle: CalcAngle) throws -> Self {
        let rad = angle == .radian
        if angle == .gradian {
            if [.sin,.cos,.tan].contains(f) { return try times(Self(CalcRatio(9,10)!)).put(into: f, angle: .degree) }
            if [.asin,.acos,.atan].contains(f) { return try put(into: f, angle: .degree).times(Self(CalcRatio(10,9)!)) }
        }
        func arc(_ v: Double, _ k: Int?) throws -> Self { try Self(k.flatMap { CalcRatio(Int128($0), 12) }.flatMap { rad ? CalcExact($0, .pi) : $0.times(CalcRatio(whole: 180)).map { CalcExact($0) } }, rad ? v : v * 180 / .pi) }
        switch f {
        case .sin, .cos, .tan:
            let k = turns(rad).map { Int($0.n * 12 / $0.d) }, s = k.flatMap(Self.sine), c = k.flatMap { Self.sine($0 + 6) }, x = rad ? d : d.remainder(dividingBy: 360) * .pi / 180
            if f == .tan, c?.zero == true || (exact == nil && !rad && abs(d.remainder(dividingBy:180)) == 90) {
                throw CalcWoe(say: "tan \(rad ? exactly ?? plain : plain + "°") 没有值，图象在这里断开。")
            }
            if k == nil, let value = reducedTrig(f,rad:rad) { return try Self(nil,value) }
            return switch f { case .sin: try Self(s, sin(x)); case .cos: try Self(c, cos(x)); default: try Self(s.flatMap { s in c?.flipped.flatMap { s.times($0) } }, tan(x)) }
        case .asin, .acos:
            guard abs(d) <= 1 + 1e-14 else { throw CalcWoe(say: "\(f.name) 里的数要在 −1 和 1 之间。") }; let d = min(max(d, -1), 1)      // 算下来比 1 多出一点点零头的，就是 1
            let k = exact.flatMap { x in (0..<24).first { Self.sine($0) == x } }.map { $0 > 12 ? 12 - $0 : $0 }                 // 正的先碰到 0° 到 90°，负的先碰到 180° 到 270°，翻成 −90° 到 0°
            let value: Double
            if let r = cwNumericInput.ratio, abs(d) > 0.5, r.n.magnitude < r.d.magnitude {
                // 接近 ±1 时，用半角公式保留 1 − |x| 的有效数字。
                let gap = Double(r.d.magnitude-r.n.magnitude) / Double(r.d)
                let acute = 2 * asin(sqrt(gap/2))
                value = f == .asin ? (d < 0 ? -1 : 1) * (.pi/2-acute) : (d < 0 ? .pi-acute : acute)
            } else { value = f == .asin ? asin(d) : acos(d) }
            return try arc(value, k.map { f == .asin ? $0 : 6 - $0 })
        case .atan:
            let known = [(CalcExact(.zero), 0), (CalcExact(CalcRatio(1, 3)!, .init(n: 3, p: 0)), 2), (CalcExact(.one), 3), (CalcExact(.one, .init(n: 3, p: 0)), 4)]
            return try arc(atan(d), exact.flatMap { x in known.first { $0.0 == x }.map(\.1) ?? known.first { $0.0.negated == x }.map { -$0.1 } })
        case .log, .ln:
            guard d > 0 else { throw CalcWoe(say: "\(f.name) 里的数要大于 0。") }
            if ratio == .one { return Self(.zero) }
            if f == .log, let r = ratio, r.n == 1 || r.d == 1, let k = (1..<40).first(where: { CalcRatio.ten.to($0)?.n == max(r.n, r.d) }) { return Self(CalcRatio(whole: Int128(r.d == 1 ? k : -k))) }
            if f == .ln { return try Self(nil,naturalLog) }
            return try Self(nil,nearOneLog.map { $0 / log(10.0) } ?? log10(d))
        case .abs: return d < 0 ? negated : self
        case .cbrt: return try root(Self(CalcRatio(whole: 3)))
        case .sinh: return try Self(nil, sinh(d))
        case .cosh: return try Self(nil, cosh(d))
        case .tanh: return try Self(nil, tanh(d))
        case .asinh: return try Self(nil, asinh(d))
        case .acosh:
            guard d >= 1 else { throw CalcWoe(say: "acosh 里的数不能小于 1。") }
            return try Self(nil, acosh(d))
        case .atanh:
            guard abs(d) < 1 else { throw CalcWoe(say: "atanh 里的数要在 −1 和 1 之间，不能取端点。") }
            return try Self(nil, atanh(d))
        case .fx, .gx: throw CalcWoe(say: "请先定义函数。")
        case .pol,.rec,.gcd,.lcm,.integer,.floor,.rnd,.rndFix,.repeatPart,.ranInt,.mixed,.dms,.nthRoot,.diff,.integral,.sigma,.product: throw CalcWoe(say:"请检查函数参数。")
        case .ten, .exponent: return try Self(.ten).to(self)
        case .exp: return zero ? Self(.one) : try Self(nil, Foundation.exp(d))
        }
    }
}

// MARK: 答案怎么写

extension CalcValue {
    /// 精确值摆成 (a + b√n) / d，带 π 的是 bπ / d
    struct Shape: Hashable, Sendable { var a: Int128 = 0, b: Int128 = 0, n = 1, d: Int128 = 1, pi = false }
    /// 写得下的精确值：整数、分数、a√b/c、(a ± b√c)/d、几分之几的 π。数字加起来最多十个，再长没人看，给小数
    var shape: Shape? {
        guard let t = exact?.terms, t.count <= 2 else { return nil }; var s = Shape()
        if t.count == 1, let (k, v) = t.first {
            if k == .plain { s.a = v.n } else if k.p == 0 { s.b = v.n; s.n = k.n } else if k == .pi { s.b = v.n; s.pi = true } else { return nil }
            s.d = v.d
        } else if t.count == 2 {
            guard let a = t[.plain], let (k, b) = t.first(where: { $0.key != .plain }), k.p == 0, let g = CalcRatio(a.d, b.d), let d = CalcRatio.times(a.d, g.d), let x = CalcRatio.times(a.n, g.d), let y = CalcRatio.times(b.n, g.n) else { return nil }
            s = Shape(a: x, b: y, n: k.n, d: d)
        }
        let all = [s.a, s.b.magnitude == 1 ? 0 : s.b, s.n > 1 ? Int128(s.n) : 0, s.d > 1 ? s.d : 0].reduce(0) { $0 + ($1 == 0 ? 0 : String($1.magnitude).count) }; return all > 10 ? nil : s
    }
    /// 保留原本的精确值接口，数学输出另支持两项异根式。
    struct CWSurds {
        struct Term {
            let numerator: Int128, root: Int, denominator: Int128
            var coefficient: String { numerator.magnitude == 1 ? "" : String(numerator.magnitude) }
            var unsigned: String { coefficient + "√\(root)" + (denominator == 1 ? "" : "/\(denominator)") }
        }
        let first: Term, second: Term, denominator: Int128
        var text: String {
            let top = (first.numerator < 0 ? "−" : "") + first.unsigned + (second.numerator < 0 ? "−" : "+") + second.unsigned
            return denominator == 1 ? top : "(\(top))/\(denominator)"
        }
    }
    var cwSurds: CWSurds? {
        guard let terms = exact?.terms, terms.count == 2, terms.allSatisfy({
            $0.key.p == 0 && (2..<1000).contains($0.key.n) && $0.value.n.magnitude < 100 && $0.value.d < 100
        }) else { return nil }
        // 先写正项，同号时根号内较大的在前，避免字典枚举顺序改变答案。
        let ordered = terms.sorted { a,b in
            if (a.value.n < 0) != (b.value.n < 0) { return a.value.n > 0 }
            return a.key.n > b.key.n
        }
        let a = ordered[0], b = ordered[1]
        // 每项已经约分且分子分母均不足 100。通分后超出两位就保留各自的分母。
        guard let ratio = CalcRatio(a.value.d,b.value.d) else { return nil }
        let d = a.value.d * ratio.d, x = a.value.n * ratio.d, y = b.value.n * ratio.n
        let combine = d < 100 && x.magnitude < 100 && y.magnitude < 100
        return CWSurds(
            first: .init(numerator:combine ? x : a.value.n, root:a.key.n, denominator:combine ? 1 : a.value.d),
            second: .init(numerator:combine ? y : b.value.n, root:b.key.n, denominator:combine ? 1 : b.value.d),
            denominator:combine ? d : 1)
    }
    var cwExact: String? {
        if let pair = cwSurds { return pair.text }
        // 99√999 化简为 297√111，系数超出范围，显示小数但保留内部精确值。
        if let s = shape, s.n > 1, s.a == 0, s.b.magnitude >= 100 || s.n >= 1000 || s.d >= 100 { return nil }
        return exactly
    }
    /// 有精确写法，不是只有近似值
    var hasExact: Bool { shape != nil || cwSurds != nil }
    /// 精确值就是个整数：没有另一种写法，来回切的那颗键不管用
    var whole: Bool { shape.map { $0.b == 0 && $0.d == 1 } ?? false }
    /// 小数：10 位有效数字，末尾的 0 不写。太大太小的写成 a × 10 的几次方
    var decimal: (digits: String, power: Int?) { decimal(10) }
    func decimal(_ digits: Int) -> (digits: String, power: Int?) {
        guard d != 0 else { return ("0", nil) }
        let (all, e) = significant(digits), s = String(all.reversed().drop { $0 == "0" }.reversed()), minus = d < 0 ? "−" : ""
        func dotted(_ s: String, _ n: Int) -> String { s.count > n ? s.prefix(n) + "." + s.dropFirst(n) : s + String(repeating: "0", count: n - s.count) }
        guard (-4...9).contains(e) else { return (minus + dotted(s, 1), e) }
        return (minus + (e < 0 ? "0." + String(repeating: "0", count: -e - 1) + s : dotted(s, e + 1)), nil)
    }
    /// 有效数字和首位指数。分数用整数运算，五入时不依赖二进制尾数。
    func significant(_ digits: Int = 10) -> (String, Int) {
        let places = max(1,min(19,digits)), shift = places-1
        if d == 0 { return (String(repeating:"0",count:places),0) }
        if let carry { return carry.significant(places) }
        if let r = ratio {
            var e = Int(log10(abs(d)).rounded(.down)); let n = r.n < 0 ? -r.n : r.n
            for _ in 0..<3 {                                             // n/d × 10^(shift−e) 四舍五入成整数，遇到进位就再移一位
                guard let up = CalcRatio.ten.to(abs(shift - e)), let big = shift - e >= 0 ? CalcRatio.times(n, up.n) : n, let low = shift - e >= 0 ? r.d : CalcRatio.times(r.d, up.n), let twice = CalcRatio.times(big, 2), let two = CalcRatio.times(low, 2), let sum = CalcRatio.plus(twice, low) else { break }
                let m = String(sum / two); if m.count == places { return (m, e) }; e += m.count > places ? 1 : -1
            }
            return CalcWide(r).significant(places)
        }
        let s = String(format: "%.*e", shift, abs(d)).split(separator: "e"); return (s[0].filter { $0 != "." }, Int(s[1]) ?? 0)
    }
    /// 小数写成一行字
    var plain: String { plain(10) }
    func plain(_ digits: Int) -> String { let (s, p) = decimal(digits); return p.map { "\(s)×10^\($0 < 0 ? "−" : "")\(abs($0))" } ?? s }
    /// 存进格子的字：精确的写精确值，别的写小数，大的小的用 E。末尾不带「.0」，也不留小写的 e，免得看成自然常数
    var written: String {
        if let exactly { return exactly }
        let t = String(d); return (t.hasSuffix(".0") ? String(t.dropLast(2)) : t).replacingOccurrences(of:"e+",with:"E").replacingOccurrences(of:"e",with:"E")
    }
    /// 精确值写成一行字：(1+√5)/2、−3√2/4、5π/6
    var exactly: String? {
        guard let s = shape else { return nil }
        func num(_ v: Int128) -> String { (v < 0 ? "−" : "") + String(v.magnitude) }
        let tail = s.pi ? "π" : s.n > 1 ? "√\(s.n)" : "", b = s.b == 0 ? "" : (s.b.magnitude == 1 && !tail.isEmpty ? s.b < 0 ? "−" : "" : num(s.b)) + tail
        let top = s.a == 0 ? b.isEmpty ? "0" : b : num(s.a) + (s.b > 0 ? "+" : "") + b
        return s.d == 1 ? top : (s.a != 0 && s.b != 0 ? "(\(top))" : top) + "/\(s.d)"
    }
}
