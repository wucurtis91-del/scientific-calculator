import Foundation

/// checks/calc.cjs 的另一半：一行一条，照着在真的计算器 (CalcEngine.swift) 上按，把看得见的念回去。格子之间是制表符
///   T D 1/2+3        敲键盘，再按等号。D 角度，R 弧度
///   P D x = 3.5      粘进来，粘得进再按等号
///   K D 1 frac 2 =   一颗一颗按。recall:0 take:0 点上面第几行，type:… paste:… 是敲和粘（空格写成 ␣）
///   F 7 300          乱按：种子、几轮。光标、长度、撤到空，几条规矩一直看着
/// 回来：精确值、小数、那句话、正在写的一行（光标是 |）、上面几行有几行、RAD 还是 DEG
setvbuf(stdout, nil, _IOFBF, 1 << 16)
func text(_ r: CalcRow, _ s: CalcSpot?) -> String {
    var out = ""
    for i in 0...r.count {
        if let s, s.path.isEmpty, s.at == i { out += "|" }; guard i < r.count else { break }
        func slot(_ n: Int) -> String { text(r[i].slots[n], s.flatMap { s in s.path.first.flatMap { $0.i == i && $0.slot == n ? CalcSpot(path: Array(s.path.dropFirst()), at: s.at) : nil } }) }
        switch r[i] {
        case .sign(let g): switch g { case .digit(let n): out += "\(n)"; case .dot: out += "."; case .minus: out += "~"; case .add: out += "+"; case .sub: out += "-"; case .mul: out += "*"; case .div: out += "÷"; case .open: out += "("; case .close: out += ")"; case .pi: out += "π"; case .e: out += "e"; case .ans: out += "Ans"; case .variable(let name): out += name; case .nPr: out += "P"; case .nCr: out += "C"; case .factorial: out += "!"; case .percent: out += "%"; case .comma: out += ","; case .cw(let mark): out += mark.text; case .word(let w): out += w }
        case .frac: out += "{\(slot(0))/\(slot(1))}"
        case .up: out += "^{\(slot(0))}"
        case .root: out += "√{\(slot(0))}"
        case .nroot: out += "√[\(slot(0))]{\(slot(1))}"
        case .template(let f,let parts): out += "\(f.rawValue){\(parts.indices.map(slot).joined(separator:","))}"
        case .call(let f, _): out += "\(f.rawValue){\(slot(0))}"
        case .kept(let v): out += "<\(v.exactly ?? v.plain)>"
        }
    }
    return out
}
func show(_ c: Calculator) -> String { [c.now?.value.exactly ?? "-", c.now.map { $0.flat ? "~" + $0.value.plain : $0.value.plain } ?? "-", c.say ?? "-", text(c.line.row, c.line.spot), "\(c.past.count)", c.rad ? "RAD" : "DEG"].joined(separator: "\t") }
let names: [String: CalcKey] = {
    var d: [String: CalcKey] = [".": .dot, "neg": .minus, "+": .add, "-": .sub, "*": .mul, "/": .div, "(": .open, ")": .close, "frac": .frac, "sq": .square, "pow": .power, "root": .root, "nroot": .nroot, "pi": .pi, "ans": .ans, "back": .back, "clear": .clear, "left": .left, "right": .right, "up": .up, "down": .down, "flip": .flip, "angle": .angle, "=": .equals]
    for n in 0...9 { d["\(n)"] = .digit(n) }
    // root 是纸面平方根键，函数 root(n,x) 需要两个参数，必须另取名字。
    for f in CalcCall.allCases {
        let name = f == .nthRoot ? "rootCall" : f.rawValue
        precondition(d[name] == nil, "同名按键 \(name)")
        d[name] = .call(f)
    }
    return d
}()
func run(_ c: inout Calculator, _ keys: String) {
    for k in keys.split(separator: " ") {
        if let key = names[String(k)] { c.press(key); continue }
        let p = k.split(separator: ":", maxSplits: 1).map(String.init), rest = p.count > 1 ? p[1].replacingOccurrences(of: "␣", with: " ") : ""
        switch p[0] {
        case "recall": c.recall(c.past[Int(rest)!])
        case "take": c.take(c.past[Int(rest)!].value)
        case "now": c.take(c.now!.value)
        case "type": c.type(rest)
        case "paste": c.paste(rest)
        case "home": c.place(CalcSpot())
        default: fatalError("没有这颗键：\(k)")
        }
    }
}
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
/// 乱按。看的是规矩：光标总停在式子里真有的地方；一行不超过上限；往左按到底是开头，往右按到底是末尾；撤回一直按，总能按空
func fuzz(_ seed: Int, _ rounds: Int) -> String {
    var g = Dice(s: UInt64(seed)); let keys = names.keys.sorted().filter { $0 != "clear" }.compactMap { names[$0] }, odd = Array("0123456789.+-*/^()=√π²³°!xeEsincotalgpqr√(({[,;%$ \n\t，。；：？abcXYZ—–−×÷½⅓⁻⁴₂😀中文\u{0}\u{200B}\u{FFFD}\u{E000}")
    func bad(_ c: Calculator) -> String? {
        var r = c.line.row; for p in c.line.spot.path { guard r.indices.contains(p.i), r[p.i].slots.indices.contains(p.slot) else { return "光标不在式子里" }; r = r[p.i].slots[p.slot] }
        if !(0...r.count).contains(c.line.spot.at) { return "光标出了格子" }; if c.line.row.size > CalcLine.most { return "一行太长：\(c.line.row.size)" }; if c.line.spot.path.count > CalcLine.deepest { return "套得太深" }; if c.past.count > Calculator.keep { return "上面留得太多" }
        if let v = c.now?.value, !v.d.isFinite { return "答案不是数" }; if c.now != nil, c.say != nil { return "答案和那句话一起亮着" }
        return nil
    }
    for n in 0..<rounds {
        var c = Calculator(rad: Bool.random(using: &g)), log: [String] = []
        for _ in 0..<Int.random(in: 5...120, using: &g) {
            switch Int.random(in: 0..<40, using: &g) {
            case 0: let s = String((0..<Int.random(in: 1...60, using: &g)).map { _ in odd.randomElement(using: &g)! }); log.append("type:\(s)"); c.type(s)
            case 1: let s = String((0..<Int.random(in: 1...700, using: &g)).map { _ in odd.randomElement(using: &g)! }); log.append("paste:\(s)"); c.paste(s)
            case 2: if let p = c.past.randomElement(using: &g) { log.append("recall"); c.recall(p) }
            case 3: if let p = c.past.randomElement(using: &g) { log.append("take"); c.take(p.value) }
            default: let k = keys.randomElement(using: &g)!; log.append("\(k)"); c.press(k)
            }
            if let b = bad(c), !(b.hasPrefix("答案和") && (log.last!.hasPrefix("type") || log.last!.hasPrefix("paste"))) { return "第 \(n) 轮 \(b)　" + log.suffix(12).joined(separator: " ") }
        }
        var l = c; for _ in 0..<800 { l.press(.left) }; if l.line.spot != CalcSpot() { return "第 \(n) 轮 往左按不到开头　" + text(l.line.row, l.line.spot) }
        for _ in 0..<800 { l.press(.right) }; if l.line.spot != CalcSpot(path: [], at: l.line.row.count) { return "第 \(n) 轮 往右按不到末尾　" + text(l.line.row, l.line.spot) }
        for _ in 0..<800 { l.press(.back) }; if !l.line.empty { return "第 \(n) 轮 撤不空　" + text(l.line.row, l.line.spot) }
    }
    return "好"
}
func cpu() -> Double { var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); return Double(t.tv_sec) * 1000 + Double(t.tv_nsec) / 1e6 }
do { var c = Calculator(rad: false); c.type("sin30+1/3"); c.press(.equals); _ = show(c) }      // 头一条要现搬代码进来，慢的不是算，先空算一条再计时
var slow = (0.0, "")
while let l = readLine() {
    let p = l.split(separator: "\t", omittingEmptySubsequences: false).map(String.init), t = cpu()
    if p[0] == "F" { print(fuzz(Int(p[1])!, Int(p[2])!).map { $0.isNewline || $0 == "\t" ? " " : String($0) }.joined()); continue }
    var c = Calculator(rad: p[1] == "R")
    switch p[0] {
    case "T": c.type(p[2]); let w = c.say; c.press(.equals); if let w, c.say == nil { print(["-", "-", w, text(c.line.row, c.line.spot), "0", ""].joined(separator: "\t")); continue }
    case "P": c.paste(p[2]); if c.say == nil { c.press(.equals) }
    default: run(&c, p[2])
    }
    print(show(c)); let d = cpu() - t; if d > slow.0 { slow = (d, l) }
}
print("最慢\t\(slow.0)\t\(slow.1.prefix(200))")
