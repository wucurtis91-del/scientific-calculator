import SwiftUI

/// 写着的那一行和答案怎么摆，才整个露在小纸条里：平常一上一下；放不下就两样一起缩，左右摆缩得少的就左右摆。分子给切掉一半，看着就是另一个式子
@MainActor struct CalcFold {
    let ink: CalcInk, line: CGFloat, foot: CGFloat, size: CGFloat, beside: Bool      // line、foot：上下摆的时候两样各多高；size：答案多大的字
    static func tree(_ n: Calculator.Past) -> MathTree {
        let desk = CalcDesk.now, style = desk.panel.format, prefs = desk.rendering
        let label = n.rendered(style:style,options:prefs,digits:desk.panel.digits,shift:desk.engShift)
        let result: MathTree
        if n.extra == .normal && label == n.value.cwExact && !prefs.io.linear { result = n.value.tree(cw:true) }
        else if n.extra == .normal && label == n.value.plain && !prefs.io.linear { result = n.value.tree(flat:true) }
        else if case .fraction(let a,let b,let f) = n.extra, style == .standard && !prefs.io.linear && !n.flat {
            let ratio = MathTree.frac(.txt(String(a).replacingOccurrences(of:"-",with:"−"),"n"),.txt(String(b),"n"))
            result = .row([ratio,.txt(f.map { "   F=\($0)" } ?? (n.extra.divisor == nil ? "" : "  ↓"),"n")])
        } else { result = .txt(label,"n") }
        return .row([.txt("=   ","n"),result])
    }
    init(_ c: Calculator, room: CGFloat, high: CGFloat, u: CGFloat) {
        let row = c.now?.row ?? c.line.row, a = CalcInk(row, 24 * u), w = a.box.width + 4, h = a.box.height + 2, set = MathTypesetter()
        var k = min(1, max(0.6, room / w)), far: CGFloat = 1, side = false       // 太长的缩到六成为止，再长就照光标挪着看
        guard let n = c.now else {
            let say = c.say.map { 14 * u * 1.3 * (CGFloat($0.count) * 14 * u > room ? 2 : 1) + 4 * u } ?? (c.word.isEmpty ? 0 : 24 * u)
            k = min(k, (high - say) / h); var i = k > 0.99 ? a : CalcInk(row, 24 * u * k)
            for _ in 0..<4 where i.box.height + 2 > high - say + 0.5 && k > 0.2 { k *= 0.92 * (high - say) / (i.box.height + 2); i = CalcInk(row, 24 * u * k) }      // 小字有最小字号，缩一成高矮不正好矮一成
            ink = i; line = max(i.box.height + 2, min(30 * u, high - say)); foot = max(say, min(32 * u, high - line)); size = 25 * u; beside = false; return
        }
        let t = Self.tree(n), b = set.box(t, 25 * u, inline: false), bw = b.width + 4, bh = b.height + 2; far = max(0.45, min(1, room / bw))
        let down = min(1, high / (h * k + bh * far)), across = min(1, (room - 18 * u) / (w + bw), high / max(h, bh))
        if down < 0.97, across > min(k, far) * down { side = true; k = across; far = max(across, min(1, (room - 18 * u - w * k) / bw, high / bh)) } else { k *= down; far *= down }
        var i = CalcInk(row, 24 * u * k), z = set.box(t, 25 * u * far, inline: false)
        func all() -> CGFloat { side ? max(i.box.height, z.height) + 2 : i.box.height + z.height + 4 }
        for _ in 0..<4 where all() > high + 0.5 && k > 0.2 { let m = 0.96 * high / all(); k *= m; if !side || z.height + 2 > high { far *= m }; i = CalcInk(row, 24 * u * k); z = set.box(t, 25 * u * far, inline: false) }
        ink = i; size = 25 * u * far; beside = side; line = side ? max(i.box.height, z.height) + 2 : max(i.box.height + 2, min(30 * u, high - z.height - 2)); foot = side ? 0 : max(z.height + 2, min(32 * u, high - i.box.height - 2))
    }
}
/// 写着的那一行、答案，往上滚是前面几行。式子点一下拿下来接着改，答案点一下当一个数用
struct CalcSlip: View {
    let wide: CGFloat, high: CGFloat, u: CGFloat
    var edge: CGFloat = 3                                                // 上下各空多少，乘 u
    var alone = false                                                    // 手机横着矮：只露现在这一行，上面几行往下拉才看得见，不留半行
    @State private var seat = ScrollPosition(edge: .bottom)
    @State private var rest = true                                       // 停在最底下
    @Environment(\.accessibilityReduceMotion) private var still
    private var desk: CalcDesk { .now }
    var body: some View {
        let c = desk.c, room = wide - 28 * u, tall = high - (2 * edge + 2) * u, f = CalcFold(c, room: room, high: tall, u: u), full = alone || tall - f.line - f.foot < 26 * u      // full：剩下的高度露不出上面一整行，就只摆现在这一行，不留半行
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(c.past.indices, id: \.self) { i in
                    CalcOldLine(p:c.past[i],room:room,u:u)
                        .background(desk.browse == i ? Ink.pen.opacity(0.10) : .clear,in:.rect(cornerRadius:6*u)).id(i)
                }
                now(c, f, room).frame(minHeight: full ? high - 2 * edge * u : nil, alignment: .center).padding(.top, (full ? c.past.isEmpty ? 0 : edge : 2) * u)
            }
            .padding(.horizontal, 14 * u).padding(.vertical, edge * u).frame(maxWidth: .infinity, minHeight: high, alignment: .bottom)
        }
        .scrollPosition($seat).defaultScrollAnchor(.bottom).scrollIndicators(.never).modifier(SoftEnds(tall: (full && rest ? 4 : 14) * u))
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height - $0.containerSize.height - $0.contentOffset.y < 2 } action: { rest = $1 }
        .frame(height: high).background { RoundedRectangle(cornerRadius: 14 * u, style: .continuous).fill(Ink.sheet) }.clipShape(RoundedRectangle(cornerRadius: 14 * u, style: .continuous))
        .onChange(of: high, initial: true) {                              // 窗口拖矮了、换成侧拉了，现在这一行或者正在翻看的那一行还要露着。手指往上翻着的时候不去动它
            guard !seat.isPositionedByUser else { return }
            if let i = desk.browse { seat.scrollTo(id: i, anchor: .center) } else { seat.scrollTo(edge: .bottom) }
        }
        .onChange(of: c.line) { seat.scrollTo(edge: .bottom) }.onChange(of: c.now) { seat.scrollTo(edge: .bottom) }
        .onChange(of: desk.browse) { _,i in
            if let i { seat.scrollTo(id:i,anchor:.center) } else { seat.scrollTo(edge:.bottom) }
        }
    }
    @ViewBuilder private func now(_ c: Calculator, _ f: CalcFold, _ room: CGFloat) -> some View {
        let row = c.now?.row ?? c.line.row, spot = c.now == nil ? c.line.spot : nil
        if f.beside {
            HStack(spacing: 0) { CalcNowLine(ink: f.ink, row: row, spot: spot, room: f.ink.box.width + 7, high: f.line, u: u, calm: c.say != nil); Spacer(minLength: 0); answer(c, f, room) }.frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                CalcNowLine(ink: f.ink, row: row, spot: spot, room: room, high: f.line, u: u, calm: c.say != nil, below: c.now == nil ? f.foot : 0)
                ZStack(alignment: .trailing) {
                    if let s = c.say { Text(desk.tr(s)).font(Ink.font(14 * u)).foregroundStyle(Ink.black).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading) }
                    else if c.now != nil { answer(c, f, room) }
                    else if !c.word.isEmpty { Text(c.word).font(Ink.font(15 * u, Ink.exam)).foregroundStyle(Ink.grey).frame(maxWidth: .infinity, alignment: .leading) }      // 外接键盘敲了一半的 si，也显示出来
                }
                .frame(maxWidth: .infinity, minHeight: f.foot, maxHeight: f.foot, alignment: .trailing)
                .animation(still ? nil : Moves.fade(0.11),value:desk.output)
            }
        }
    }
    @ViewBuilder private func answer(_ c: Calculator, _ f: CalcFold, _ room: CGFloat) -> some View {
        if let n = c.now {
            CalcAnswer(tree:CalcFold.tree(n),size:f.size,room:room)
                .accessibilityLabel(desk.tr("等于")+" "+(desk.output ?? n.value.plain)).accessibilityIdentifier("答案")
                .id(desk.output).transition(still ? .opacity : .opacity.combined(with:.offset(y:4*u)))
                .contextMenu {
                    if let text = desk.output { Button(desk.tr("复制结果")) { CalcClip.copy(text,n.value) } }
                    ForEach(CalcMemory.names,id:\.self) { name in
                        Button(desk.tr("存入")+" "+name) { desk.store(n.value,in:name) }
                    }
                }
        }
    }
}
/// 答案。缩到最小还放不下的，例如 1÷59 的循环节有 58 位，就左右滚着看，不截掉
struct CalcAnswer: View {
    let tree: MathTree, size: CGFloat, room: CGFloat
    var body: some View {
        if MathTypesetter().box(tree,size,inline:false).width > room {
            ScrollView(.horizontal) { MathLine(tree:tree,size:size).fixedSize() }.scrollIndicatorsFlash(onAppear:true).frame(width:room)
        } else { MathLine(tree:tree,size:size).fixedSize() }
    }
}
/// 上面算过的一行。式子点在哪里，拿下来光标就在哪里
struct CalcOldLine: View {
    let p: Calculator.Past, room: CGFloat, u: CGFloat
    @State private var aim = InkAim()
    var body: some View {
        let desk = CalcDesk.now
        let value = p.rendered(style:desk.panel.preferred,options:desk.prefs,digits:desk.panel.digits,shift:0)
        let tree: MathTree = p.extra == .normal && !desk.prefs.io.linear && value == p.value.exactly ? p.value.tree() : .txt(value,"n")
        let ink = InkFit.ink(p.row, 16 * u, room: room * 0.56), pan = InkTouch.Pan(old: ink, room: room * 0.56, aim)
        HStack(alignment: .center, spacing: 10 * u) {
            InkCaret(ink: ink, row: p.row, spot: nil, aim: aim, calm: false).offset(x: -pan.push).frame(maxWidth: room * 0.56, alignment: .leading).clipped().frame(maxWidth: .infinity, minHeight: 34 * u, alignment: .leading)
                .modifier(InkTouch(ink: ink, corner: CGPoint(x: -pan.push, y: (max(34 * u, ink.box.height + 2) - ink.box.height - 2) / 2), what: AnyHashable(p.row), aim: $aim, pan: pan) { CalcDesk.now.recall(p, at: $0) })
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityAction { CalcDesk.now.recall(p) }
                .accessibilityLabel("↺ "+desk.tr(p.row.spoken)).accessibilityHint(desk.tr("拿下来接着改"))
            Button { CalcDesk.now.take(p.value) } label: { MathFit(tree: .row([.txt("=", "n"), .txt(" ", "o"), tree]), size: 16 * u, room: room * 0.4, most: 60 * u).frame(minHeight: 34 * u).contentShape(.rect) }
                .accessibilityLabel("= "+value).accessibilityHint(desk.tr("当一个数放进现在这一行"))
        }
        .buttonStyle(.plain).foregroundStyle(Ink.grey).firstClick()
    }
}
/// 正在写的那一行，多大由 CalcFold 定。写长了缩到六成还放不下，就让光标那一截露着，藏着字的那一头淡掉。点哪里光标去哪里
struct CalcNowLine: View {
    let ink: CalcInk, row: CalcRow, spot: CalcSpot?, room: CGFloat, high: CGFloat, u: CGFloat
    var calm = false                                                     // 报着错，光标直接到，不滑
    var name = "算式", cell = ""                                          // cell：填写页里是哪一格
    var below: CGFloat = 0                                               // 底下空着的那一截也接得住手指
    var place: (CalcSpot) -> Void = { CalcDesk.now.place($0) }
    var paste: (String) -> Void = { CalcDesk.now.paste($0) }
    @State private var pan = CWScroll()
    @State private var aim = InkAim()
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let clip = CalcPop.Row(CalcDesk.now.tr("粘贴")) { if let s = CalcClip.text { paste(s) } }
        let stop = spot.flatMap { s in ink.stops.first { $0.spot == s } }, over = max(0, ink.box.width + 6 - room), push = aim.push.map { pan.stay($0,overflow:over) } ?? pan.follow(stop?.at.x,width:room,overflow:over)
        InkCaret(ink: ink, row: row, spot: spot, aim: aim, calm: calm)
        .offset(x:-push).animation(still || calm || aim.push != nil ? nil : Moves.fade(0.12),value:push)
        .frame(width:room,height:high,alignment:.leading)
        .mask { HStack(spacing: 0) { LinearGradient(colors: [.black.opacity(push > 1 ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: 16 * u); Color.black; LinearGradient(colors: [.black, .black.opacity(over - push > 1 ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 16 * u) }.padding(.horizontal, -2).padding(.vertical, -6) }
        .modifier(InkTouch(ink: ink, corner: CGPoint(x: -push, y: (high - ink.box.height - 2) / 2), what: [AnyHashable(cell), AnyHashable(row)], live: spot != nil, aim: $aim, below: below, pan: .init(room: room, over: over, push: push),
                           menu: { [clip] }) { if let s = $0 { place(s) } })
        .accessibilityElement(children: .ignore).accessibilityLabel(CalcDesk.now.tr(row.isEmpty ? "还没写" : row.spoken)).accessibilityIdentifier(name)
        .accessibilityAction(named: Text(clip.name), clip.act)
    }
}
/// 填写页里正在写的那一格，跟上面那一行同一套：放不下先缩，再放不下跟着光标挪
struct InkLine: View {
    let cell: String, row: CalcRow, spot: CalcSpot, room: CGFloat, high: CGFloat, u: CGFloat, place: (CalcSpot) -> Void
    var body: some View {
        let a = CalcInk(row, 23 * u); var k = min(1, max(0.6, room / (a.box.width + 6)), high / (a.box.height + 2)), i = k > 0.99 ? a : CalcInk(row, 23 * u * k)
        for _ in 0..<4 where i.box.height + 2 > high + 0.5 && k > 0.2 { k *= 0.92 * high / (i.box.height + 2); i = CalcInk(row, 23 * u * k) }
        return CalcNowLine(ink: i, row: row, spot: spot, room: room, high: high, u: u, name: "输入行", cell: cell, place: place, paste: { CalcDesk.now.pasteFields($0) })
    }
}
