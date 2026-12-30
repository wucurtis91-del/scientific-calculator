import SwiftUI

/// 从一颗键长出来的单子
///   CalcPopKey(rows: { [.init("复制") { … }] }) { Text("编辑") }
///   整块计算器.modifier(CalcPopHost(u: u))        单子摆在这一层，一个窗口挂一次
/// 点单子外面、按 Esc 就收；换了一页也收
@MainActor @Observable final class CalcPop {
    static let now = CalcPop()
    struct Row { let name: String, act: () -> Void; init(_ name: String, act: @escaping () -> Void) { self.name = name; self.act = act } }
    private(set) var open = false
    private(set) var key = CGRect.zero
    private(set) var rows: [Row] = []
    private(set) var on: Int?
    func grow(from: CGRect, _ rows: [Row], on: Int? = nil) { guard !rows.isEmpty else { return }; key = from; self.rows = rows; self.on = on; open = true }
    func shut() { if open { open = false } }
}
struct CalcPopKey<L: View>: View {
    let rows: () -> [CalcPop.Row], on: Int?, label: L
    init(rows: @escaping () -> [CalcPop.Row], on: Int? = nil, @ViewBuilder label: () -> L) { self.rows = rows; self.on = on; self.label = label() }
    @State private var spot = CGRect.zero
    var body: some View {
        Button { CalcPop.now.grow(from: spot, rows(), on: on) } label: { label }.buttonStyle(.plain).firstClick()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spot = $0 }
    }
}
struct CalcPopHost: ViewModifier {
    let u: CGFloat
    func body(content: Content) -> some View {
        let p = CalcPop.now
        content.accessibilityHidden(p.open)
            .overlay {
                Sprout(open: p.open, from: p.key, width: 190 * u, round: 22 * u, shut: { p.shut() }) {
                    PopList(rows: p.rows, on: p.on, u: u) { r in p.shut(); r.act() }
                }
            }
            .onChange(of: CalcDesk.now.panel.page) { p.shut() }.onDisappear { p.shut() }
    }
}
private struct PopList: View {
    let rows: [CalcPop.Row], on: Int?, u: CGFloat, tap: (CalcPop.Row) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    Button { tap(rows[i]) } label: {
                        HStack(spacing: 10) {
                            Text(rows[i].name).fontWeight(on == i ? .semibold : .regular)
                            Spacer(minLength: 0)
                            if on == i { Image(systemName: "checkmark").font(Ink.font(13 * u, nil, .semibold)).accessibilityHidden(true) }
                        }
                        .font(Ink.font(15.5 * u)).foregroundStyle(Ink.black).multilineTextAlignment(.leading)
                        .padding(.horizontal, 14 * u).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(Dabbed(radius: 13 * u)).firstClick().accessibilityAddTraits(on == i ? .isSelected : [])
                }
            }.padding(8 * u)
        }.scrollBounceBehavior(.basedOnSize).modifier(SoftEnds(tall: 22 * u))
    }
}

/// 一片玻璃，从一颗键长出来，收的时候缩回那颗键里。往下长，下面摆不下就往上让
private struct Sprout<V: View>: View {
    let open: Bool, from: CGRect, width: CGFloat, round: CGFloat, shut: () -> Void, inner: V
    init(open: Bool, from: CGRect, width: CGFloat, round: CGFloat, shut: @escaping () -> Void, @ViewBuilder inner: () -> V) {
        self.open = open; self.from = from; self.width = width; self.round = round; self.shut = shut; self.inner = inner()
        _t = State(initialValue: open ? 1 : 0); _up = State(initialValue: open)
    }
    // 收的时候不能靠系统的「移走」：移走的东西大小就定住了，只会整张往键那边飘。所以自己留着它，缩完了才拿掉
    @State private var t: CGFloat                                        // 0 是那颗键，1 是整张单子
    @State private var up: Bool                                          // 还在画面上：开着，或者正缩回去
    @State private var turn = 0                                          // 第几次开关。缩到一半又点开，前一回的「缩完了」不算数
    @State private var kept = Kept()
    @State private var tall: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still
    private final class Kept { var v: V? }                               // 开着的时候里面是什么样。缩回去的那几帧照这个画
    private var held: V { if open { kept.v = inner }; return kept.v ?? inner }
    private var pace: Animation { still ? Moves.fade(0.18) : Moves.key }
    var body: some View {
        GeometryReader { g in
            let o = g.frame(in: .global).origin, key = from.offsetBy(dx: -o.x, dy: -o.y)
            let w = min(width, g.size.width - 24), room = g.size.height - 24, h = min(tall == 0 ? 200 : tall, room)
            let x = key.midX < g.size.width / 2 ? min(key.minX, g.size.width - 12 - w) : min(key.maxX, g.size.width - 12) - w
            let to = CGRect(x: max(12, x), y: max(12, min(key.maxY + 6, g.size.height - 12 - h)), width: w, height: h)
            ZStack(alignment: .topLeading) {
                if open {
                    Color.clear.frame(width: 6000, height: 6000).offset(x: -3000, y: -3000).contentShape(.rect).onTapGesture(perform: shut).accessibilityHidden(true)      // 点到计算器外面也收
                }
                if open || up {
                    held.frame(maxHeight: room).fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                        .frame(width: w, height: h, alignment: .top).accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape, shut)
                        .modifier(Growing(t: still ? 1 : t, from: key, to: to, round: round, out: !open)).opacity(still ? t : 1)
                        .allowsHitTesting(open).accessibilityHidden(!open)
                        .onAppear { up = true; if t < 1 { withAnimation(pace) { t = 1 } } }
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .animation(still ? nil : Moves.key, value: h)
        }
        .onChange(of: open) { _, on in
            turn += 1; let mine = turn
            if on { if up { withAnimation(pace) { t = 1 } } }            // 正缩回去又点开，从眼前这么大接着长
            else { withAnimation(pace, completionCriteria: .logicallyComplete) { t = 0 } completion: { if mine == turn { up = false } } }
        }
    }
}
private struct Growing: ViewModifier, Animatable {
    var t: CGFloat; let from: CGRect, round: CGFloat, out: Bool; var x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
    init(t: CGFloat, from: CGRect, to: CGRect, round: CGFloat, out: Bool) { self.out = out; self.t = t; self.from = from; self.round = round; x = to.minX; y = to.minY; w = to.width; h = to.height }
    nonisolated var animatableData: AnimatablePair<CGFloat, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(t, .init(.init(x, y), .init(w, h))) }
        set { t = newValue.first; x = newValue.second.first.first; y = newValue.second.first.second; w = newValue.second.second.first; h = newValue.second.second.second }
    }
    func body(content: Content) -> some View {
        let r = from.mixed(CGRect(x: x, y: y, width: w, height: h), t), shape = RoundedRectangle(cornerRadius: min(from.height / 2 + (round - from.height / 2) * t, r.height / 2), style: .circular)
        // 长出来：框先有，字后到。收回去：字和框一起淡，不留一块空的在半空
        let word = out ? (t - 0.30) / 0.60 : (t - 0.45) / 0.45, box = out ? (t - 0.22) / 0.45 : t / 0.12
        content.opacity(Double(min(max(word, 0), 1))).frame(width: max(r.width, 1), height: max(r.height, 1), alignment: .top)
            .clipShape(shape).glassEffect(.regular.tint(Ink.card.opacity(0.94)), in: shape).opacity(Double(min(max(box, 0), 1))).offset(x: r.minX, y: r.minY)
    }
}
