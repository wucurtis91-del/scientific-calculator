import SwiftUI

/// 一行式子排成纸上的样子：分数上下叠，根号盖住，次方在右上角。光标能停的每一处在哪，排完空画一遍就都知道了
@MainActor struct CalcInk {
    struct Stop { let spot: CalcSpot, at: CGPoint, s: CGFloat }          // at：基线上的一点，y 向上；s：这里的字多大，光标照它长短
    private final class Log { var on = true, got: [Stop] = [] }
    let box: MathBox, stops: [Stop]
    private static let set = MathTypesetter()
    init(_ r: CalcRow, _ s: CGFloat) {
        let prefs = CalcDesk.now.prefs
        let size = prefs.io.linear && prefs.small ? s * 0.78 : s
        let log = Log(), b = Self.line(r, [], size, log)
        box = MathBox(width: b.width, up: max(b.up, size * 0.78), down: max(b.down, size * 0.24), draw: b.draw)
        if let c = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) { b.draw(c, .zero) }
        log.on = false; stops = log.got
    }
    /// 离他点的地方最近的一处。竖着差得远的不算近：点分母不许跳到分子去
    func closest(_ p: CGPoint) -> Stop? { Self.near(p, stops) }
    private static func near(_ p: CGPoint, _ all: [Stop]) -> Stop? {
        // 两处一样远的，竖着更对得上的那一处：几次根的左边，点在小字那么高的是小字，点在大字那么高的才是整个根号前面
        func far(_ s: Stop) -> CGFloat { abs(s.at.x - p.x) + 2.4 * max(0, p.y - s.at.y - s.s * 0.74, s.at.y - s.s * 0.2 - p.y) + 0.02 * abs(p.y - s.at.y - s.s * 0.27) }
        return all.min { far($0) < far($1) }
    }
    /// 按住拖着走的时候光标该在哪。手指滑着滑着会偏高偏低，所以先看它在哪一样东西的正上正下，只在那一样里头挑；
    /// 不然手指低一点，光标就给旁边的分母吸过去了
    func along(_ p: CGPoint) -> Stop? {
        let p = CGPoint(x: p.x, y: min(max(p.y, -box.down), box.up))
        var level: [CalcSpot.Step] = []
        while true {
            let n = level.count, row = stops.filter { $0.spot.path == level }.sorted { $0.spot.at < $1.spot.at }
            guard let first = row.first else { return closest(p) }
            if p.x <= first.at.x {                                       // 拖过了最左头就是最前面。不然打头的是分数时，手指低一点只到得了分母里
                // 几次根的小字也顶着最左头：贴着边的看高低，再往左才是整个根号前面
                let edge = p.x < first.at.x - first.s * 0.2 ? [] : stops.filter { $0.spot.path.count > n && Array($0.spot.path.prefix(n)) == level && $0.spot.path[n].i == 0 && abs($0.at.x - first.at.x) < 0.5 }
                return Self.near(p, [first] + edge)
            }
            let left = row.last { $0.at.x <= p.x } ?? first
            let here = stops.filter { s in
                s.spot.path == level ? s.spot.at == left.spot.at || s.spot.at == left.spot.at + 1
                    : s.spot.path.count > n && Array(s.spot.path.prefix(n)) == level && s.spot.path[n].i == left.spot.at
            }
            let (slot, rest) = beside(p.x, here, n, first.s)
            if let slot { level += [slot]; continue }
            guard let hit = Self.near(p, rest), hit.spot.path.count > n else { return Self.near(p, rest) }
            level = Array(hit.spot.path.prefix(n + 1))                  // 落在它里头的，进那一格再照样挑一遍
        }
    }
    /// 一样东西里并排着写的大字那一格（积分号右边的式子、带分数的整数）。手指在它正上正下就进它，高一点低一点也不给旁边的上下限、分母吸过去。
    /// 手指已经到了右边那一格的，左边那几格就不算了：出了求和的正文，不许跳回左边的上限里。分子分母是上下摞着的，不归这里管
    private func beside(_ x: CGFloat, _ here: [Stop], _ n: Int, _ size: CGFloat) -> (CalcSpot.Step?, [Stop]) {
        var span: [Int: ClosedRange<CGFloat>] = [:], big: [Int: CalcSpot.Step] = [:]
        for s in here where s.spot.path.count > n {
            let step = s.spot.path[n], old = span[step.slot] ?? s.at.x...s.at.x
            span[step.slot] = min(old.lowerBound, s.at.x)...max(old.upperBound, s.at.x)
            if s.spot.path.count == n + 1, s.s >= size - 0.01 { big[step.slot] = step }
        }
        let own = big.values.first { b in span[b.slot]!.contains(x) && span.allSatisfy { $0.key == b.slot || !$0.value.overlaps(span[b.slot]!) } }
        let gone = Set(span.filter { a in span.contains { $0.value.lowerBound > a.value.upperBound && x >= $0.value.lowerBound } }.keys)
        return (own, gone.isEmpty ? here : here.filter { $0.spot.path.count > n ? !gone.contains($0.spot.path[n].slot) : $0.at.x > x })      // 这样东西前面的那一处也过了
    }
    private static func line(_ r: CalcRow, _ path: [CalcSpot.Step], _ s: CGFloat, _ log: Log) -> MathBox {
        func stop(_ i: Int) -> MathBox { MathBox(draw: { _, o in if log.on { log.got.append(Stop(spot: CalcSpot(path: path, at: i), at: o, s: s)) } }) }
        func into(_ i: Int, _ slot: Int, _ k: CGFloat) -> MathBox { line(r[i].slots[slot], path + [.init(i: i, slot: slot)], k, log) }
        func bare(_ i: Int) -> Bool { i == 0 || r[i - 1].op || r[i - 1].is(.open) }                                  // 前面没有数：加减号是正负号，贴着后面写
        guard !r.isEmpty else { return path.isEmpty ? stop(0) : hollow(s, stop(0)) }
        let small = MathTypesetter.small(s)
        var open: [(xs: [MathBox], tall: Bool)] = [([], false)]                                                      // 左括号开到第几层，每一层先攒着，等右括号来了一起包
        func add(_ b: MathBox, tall: Bool = false) { open[open.count - 1].xs.append(b); if tall { open[open.count - 1].tall = true } }
        for i in r.indices {
            add(stop(i))
            func fieldList(_ f: CalcCall,_ fields: [CalcRow]) -> MathBox {
                var items = [set.text(f.name+"(","n",s)]
                for n in fields.indices {
                    if n > 0 { items.append(set.text(", ","n",s)) }
                    items.append(into(i,n,s))
                }
                items.append(set.text(")","n",s))
                return .row(items)
            }
            if CalcDesk.now.prefs.io.linear {
                func token(_ t: String) -> MathBox { set.text(t,"n",s) }
                switch r[i] {
                case .sign(let g): add(sign(g,bare(i),s))
                case .kept(let v): add(token("("+v.label+")"))
                case .up: add(.row([token("^("),into(i,0,s),token(")")]))
                case .frac: add(.row([token("("),into(i,0,s),token(")/("),into(i,1,s),token(")")]))
                case .nroot: add(.row([token("root("),into(i,0,s),token(","),into(i,1,s),token(")")]))
                case .root: add(.row([token("√("),into(i,0,s),token(")")]))
                case .template(let f,let fields): add(fieldList(f,fields))
                case .call(let f,_):
                    let name = f == .exponent ? "E" : f == .ten ? "10^" : f == .exp ? "e^" : f.name
                    add(.row([token(name+"("),into(i,0,s),token(")")]))
                }
                continue
            }
            switch r[i] {
            case .sign(.open): open.append(([], false))
            case .sign(.close):
                if open.count > 1 { let a = open.removeLast(); add(set.fence(.row(a.xs), "(", ")", s, stretch: a.tall), tall: a.tall) } else { add(set.glyphs(")", s)) }
            case .sign(let g): add(sign(g, bare(i), s))
            case .up:
                let n = open.count - 1, held = !bare(i) && open[n].xs.count > 1; let base = held ? Array(open[n].xs.suffix(2)) : [hollow(s, MathBox()), open[n].xs.last ?? MathBox()]
                open[n].xs.removeLast(held ? 2 : 1); add(set.raise(.row(base), into(i, 0, small), s))
            case .frac: let k = max(s * 0.88, min(s, 11)); add(set.fraction(into(i, 0, k), into(i, 1, k), s), tall: true)
            case .root: add(set.root(into(i, 0, s), 2, s), tall: high(r[i].slots[0]))
            case .nroot:
                let a = set.root(into(i, 1, s), 2, s), k = into(i, 0, max(s * 0.6, min(s, 9))), push = max(0, k.width - s * 0.26), y = (a.up + a.down) * 0.6 - a.down
                add(MathBox(width: a.width + push, up: max(a.up, y + k.up), down: a.down, draw: { c, o in k.draw(c, CGPoint(x: o.x, y: o.y + y)); a.draw(c, CGPoint(x: o.x + push, y: o.y)) }), tall: high(r[i].slots[1]))
            case .template(.diff,let parts) where parts.count == 2:
                let d = set.fraction(set.text("d","v",small),set.text("dx","v",small),s)
                let body = set.fence(into(i,0,s),"(",")",s,stretch:high(parts[0]))
                let point = MathBox.row([set.text("x=","v",small),into(i,1,small)])
                add(.row([d,body,set.lower(set.text("|","n",s*1.14),point,s)]),tall:true)
            case .template(let f,let parts) where f.analysisFields == 3 && parts.count == 3:
                let integral = f == .integral
                let symbol = set.text(integral ? "∫" : f == .sigma ? "∑" : "∏","o",s*1.2)
                let prefix = integral ? MathBox() : set.text("x=","v",small)
                let low = MathBox.row([prefix,into(i,1,small)]), top = into(i,2,small)
                let w = max(symbol.width,low.width,top.width)
                let down = -symbol.down-low.up-s*0.05, up = symbol.up+top.down+s*0.05
                let limits = MathBox(width:w,up:top.up+up,down:low.down-down,draw:{ c,o in
                    symbol.draw(c,CGPoint(x:o.x+(w-symbol.width)/2,y:o.y))
                    top.draw(c,CGPoint(x:o.x+(w-top.width)/2,y:o.y+up))
                    low.draw(c,CGPoint(x:o.x+(w-low.width)/2,y:o.y+down))
                })
                let body = set.fence(into(i,0,s),"(",")",s,stretch:high(parts[0]))
                let dx = integral ? set.text(" dx","v",s) : MathBox()
                add(.row([limits,.gap(s*0.1),body,dx]),tall:true)
            case .template(.mixed,let parts) where parts.count == 3:
                let k = max(s * 0.84,min(s,11))
                let frac = set.fraction(into(i,1,k),into(i,2,k),s)
                add(.row([into(i,0,s),.gap(s*0.09),frac]),tall:true)
            case .template(.log,let parts) where parts.count == 2:
                let base = set.lower(set.text("log","n",s),into(i,0,small),s)
                let tall = high(parts[1])
                add(.row([base,set.fence(into(i,1,s),"(",")",s,stretch:tall)]),tall:tall)
            case .template(.repeatPart,let parts) where parts.count == 2:
                let cycle = into(i,1,s)
                let bar = MathBox(width:cycle.width,up:cycle.up + 0.14*s,down:cycle.down,draw:{ c,o in
                    cycle.draw(c,o)
                    c.saveGState()
                    c.setLineWidth(max(0.7,0.045*s))
                    let y = o.y + cycle.up + 0.06*s
                    c.move(to:CGPoint(x:o.x,y:y)); c.addLine(to:CGPoint(x:o.x+cycle.width,y:y))
                    c.strokePath(); c.restoreGState()
                })
                let dot = parts[0].contains(.sign(.dot)) ? "" : "."
                add(.row([into(i,0,s),set.text(dot,"n",s),bar]))
            case .template(let f,let parts): add(fieldList(f,parts),tall:parts.contains(where:high))
            case .call(.exponent, _): add(set.raise(set.text("×10", "n", s), into(i, 0, small), s))
            case .call(.ten, _): add(set.raise(set.text("10", "n", s), into(i, 0, small), s))
            case .call(.exp, _): add(set.raise(set.text("e", "v", s), into(i, 0, small), s))
            case .call(let f, let a):
                let word = set.text(f.word, "n", s), name = f.arc ? set.raise(word, set.text("−1", "n", small), s) : word
                add(.row([.gap(bare(i) ? 0 : s * 0.14), name, set.fence(into(i, 0, s), "(", ")", s, stretch: high(a))]), tall: high(a))
            case .kept(let v): let t = v.tree(), b = set.box(t, s, inline: false), tall = MathTypesetter.tall(t); add(wrapped(r, i) ? set.fence(b, "(", ")", s, stretch: tall) : b, tall: tall)
            }
        }
        add(stop(r.count))
        while open.count > 1 { let a = open.removeLast(); add(.row([set.glyphs("(", s)] + a.xs), tall: a.tall) }     // 还没写右括号：左括号先照平常大小放着
        return .row(open[0].xs)
    }
    private static func sign(_ g: CalcSign, _ bare: Bool, _ s: CGFloat) -> MathBox {
        switch g {
        case .digit(let n): set.text(String(n), "n", s)
        case .dot: set.text(".", "n", s)
        case .add: set.text(bare ? "+" : " + ", "o", s)
        case .sub, .minus: set.text(bare ? "−" : " − ", "o", s)
        case .mul: set.text(" × ", "o", s)
        case .div: set.text(" ÷ ", "o", s)
        case .pi: set.text("π", "n", s)
        case .e: set.text("e", "v", s)
        case .ans: set.text("Ans", "n", s)
        case .variable(let name): set.text(name, "v", s)
        case .factorial: set.text("!", "n", s)
        case .percent: set.text("%", "n", s)
        case .nPr: set.text(" P ", "n", s)
        case .nCr: set.text(" C ", "n", s)
        case .comma: set.text(", ", "n", s)
        case .cw(.relation(let r)): set.text(" " + r.rawValue + " ", "n", s)
        case .cw(let mark): set.text(mark.text, "n", s)
        case .word(let w): set.text(CalcTongue.infix.contains(w) && w.count > 1 ? " " + w + " " : w.hasPrefix("[") && w.count > 3 ? String(w.dropFirst().dropLast()) : w, w == "i" ? "v" : "n", s)
        case .open: set.glyphs("(", s)
        case .close: set.glyphs(")", s)
        }
    }
    private static func high(_ r: CalcRow) -> Bool { r.contains { if case .frac = $0 { true } else if case .template(let f,_) = $0, f == .mixed || f.analysisFields != nil { true } else if case .kept(let v) = $0 { MathTypesetter.tall(v.tree()) } else { $0.slots.contains(where: high) } } }
    /// 拿下来的一个数要不要包上括号：紧挨着别的数、自己带负号、后面还有次方的，不包就看成另一个式子
    private static func wrapped(_ r: CalcRow, _ i: Int) -> Bool {
        guard case .kept(let v) = r[i] else { return false }
        func near(_ a: CalcAtom?) -> Bool { switch a { case .sign(.digit), .sign(.dot), .kept: true; default: false } }
        let raised = if i + 1 < r.count, case .up = r[i + 1] { true } else { false }
        return near(i > 0 ? r[i - 1] : nil) || near(i + 1 < r.count ? r[i + 1] : nil) || (raised || r.count > 1) && !v.single
    }
    /// 还空着的一格：一圈细框，光标停在里头
    private static func hollow(_ s: CGFloat, _ stop: MathBox) -> MathBox {
        let w = s * 0.54, h = s * 0.7
        return .row([.gap(s * 0.05), MathBox(width: w, up: h, down: s * 0.06, draw: { c, o in
            c.saveGState(); c.setAlpha(0.45); c.setLineWidth(max(0.8, s * 0.045)); c.addPath(CGPath(roundedRect: CGRect(x: o.x + 0.5, y: o.y - s * 0.05, width: w - 1, height: h), cornerWidth: s * 0.1, cornerHeight: s * 0.1, transform: nil)); c.strokePath(); c.restoreGState()
            stop.draw(c, CGPoint(x: o.x + w / 2, y: o.y))
        }), .gap(s * 0.05)])
    }
}
extension CalcCall {
    fileprivate var arc: Bool { [.asin, .acos, .atan].contains(self) }
    fileprivate var word: String { switch self { case .asin: "sin"; case .acos: "cos"; case .atan: "tan"; default: rawValue } }
}
extension CalcValue {
    /// 摆成式子。flat：只要小数
    func tree(flat: Bool = false, cw: Bool = false) -> MathTree {
        func n(_ v: Int128) -> MathTree { .txt(String(v.magnitude), "n") }
        let minus = MathTree.txt("−", "o")
        if cw && !flat, let pair = cwSurds {
            func term(_ t: CWSurds.Term) -> MathTree {
                let root = MathTree.root(2,.txt(String(t.root),"n"))
                let top = t.coefficient.isEmpty ? root : MathTree.row([n(t.numerator),root])
                return t.denominator == 1 ? top : .frac(top,n(t.denominator))
            }
            let sign = MathTree.txt(pair.second.numerator < 0 ? " − " : " + ","o")
            let top = MathTree.row((pair.first.numerator < 0 ? [minus] : []) + [term(pair.first),sign,term(pair.second)])
            return pair.denominator == 1 ? top : .frac(top,n(pair.denominator))
        }
        guard !flat, let s = shape else {
            let (t, p) = decimal, body = MathTree.txt(t.filter { $0 != "−" }, "n"), ten: [MathTree] = p.map { [.txt(" × ", "o"), .sup(.txt("10", "n"), .txt($0 < 0 ? "−\(-$0)" : "\($0)", "n"))] } ?? []
            return .row((t.hasPrefix("−") ? [minus] : []) + [body] + ten)
        }
        let tail: [MathTree] = s.pi ? [.txt("π", "n")] : s.n > 1 ? [.root(2, .txt("\(s.n)", "n"))] : [], b = s.b == 0 ? [] : (s.b.magnitude == 1 && !tail.isEmpty ? [] : [n(s.b)]) + tail
        let two = s.a != 0 && s.b != 0, top: [MathTree] = two ? (s.a < 0 ? [minus] : []) + [n(s.a), .txt(s.b < 0 ? " − " : " + ", "o")] + b : s.a != 0 || b.isEmpty ? [n(s.a)] : b
        let body: MathTree = s.d == 1 ? .row(top) : .frac(.row(top), n(s.d)); return !two && (s.a < 0 || s.b < 0) ? .row([minus, body]) : body
    }
    /// 单单一个数：没有负号，没有加减，没有乘十的几次方。放进式子里不用括号
    fileprivate var single: Bool { if let s = shape { s.d == 1 && (s.a == 0 || s.b == 0) && s.a >= 0 && s.b >= 0 && s.n == 1 } else { d >= 0 && decimal.power == nil } }
}
extension CalcRow {
    /// 念给旁白听
    var spoken: String {
        map { a in
            switch a {
            case .sign(let g): switch g { case .digit(let n): "\(n)"; case .dot: "点"; case .minus: " 负 "; case .add: " 加 "; case .sub: " 减 "; case .mul: " 乘 "; case .div: " 除以 "; case .open: " 左括号 "; case .close: " 右括号 "; case .pi: " 派 "; case .e: " e "; case .ans: " 上一次的结果 "
            case .variable(let name): " 变量 \(name) "; case .factorial: " 阶乘 "; case .percent: " 百分号 "; case .nPr: " 排列 "; case .nCr: " 组合 "; case .comma: " 逗号 "; case .cw(let mark): " " + mark.text + " "; case .word(let w): " " + w + " " }
            case .frac(let x, let y): " 分数，分子 \(x.heard)，分母 \(y.heard)，"
            case .up(let k): k == [.sign(.digit(2))] ? " 的平方 " : " 的 \(k.heard) 次方 "
            case .root(let x): " 根号下 \(x.heard)，"
            case .nroot(let k, let x): " \(x.heard) 开 \(k.heard) 次方，"
            case .template(let f,let fields): " \(f.name) \(fields.map(\.heard).joined(separator:", "))，"
            case .call(let f, let x): " \(f.name) \(x.heard)，"
            case .kept(let v): " \(v.plain) "
            }
        }.joined().replacing(#/\s+/#, with: " ").trimmingCharacters(in: .whitespaces)
    }
    private var heard: String { isEmpty ? "空着" : spoken }
}

/// 只看不改的一行，放不下就缩，最小四成。most：最高多少。least：因为太宽，最小缩到几成
@MainActor enum InkFit {
    static func ink(_ row: CalcRow, _ size: CGFloat, room: CGFloat, most: CGFloat = .infinity, least: CGFloat = 0.4) -> CalcInk {
        let a = CalcInk(row, size), k = max(0.4, min(1, max(least, (room - 2) / max(a.box.width, 1)), (most - 2) / max(a.box.height, 1)))
        return k > 0.99 ? a : CalcInk(row, size * k)
    }
}
struct MathFit: View {
    let tree: MathTree, size: CGFloat, room: CGFloat, most: CGFloat
    var body: some View { let b = MathTypesetter().box(tree, size, inline: false), k = max(0.45, min(1, room / max(b.width + 2, 1), most / max(b.height + 2, 1))); MathLine(tree: tree, size: size * k).frame(width: b.width * k > room ? room : nil, alignment: .leading).clipped() }
}
