import SwiftUI

/// 点哪里，光标就去哪里；iPad 上笔尖靠近还没碰到屏幕，先有一个浅色的光标跟着，笔点下去就落在那儿。
/// 普通计算的算式、算过的旧式子、填写页的每一格和正在写的那一行，用的都是这一份。

extension CalcInk {
    /// p 是这块地方里的一点，corner 是式子左上角在这块地方的哪里
    func stop(under p: CGPoint, corner: CGPoint) -> Stop? { closest(CGPoint(x: p.x - corner.x - 1, y: box.up + 1 - (p.y - corner.y))) }
}

/// 一行式子，连光标和笔的虚影
struct InkCaret: View {
    let ink: CalcInk, row: CalcRow, spot: CalcSpot?, ghost: CalcInk.Stop?, calm: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let stop = spot.flatMap { s in ink.stops.first { $0.spot == s } }
        let shade = ghost.flatMap { g in g.spot == spot ? nil : ink.stops.first { $0.spot == g.spot } }       // 就在光标那儿，不用再画一个
        ZStack(alignment: .topLeading) {
            Drawn(box: ink.box, id: row)
            if let shade { caret(shade, faint: true).transition(.opacity) }
            if let stop { caret(stop, faint: false) }
        }
        .animation(still || calm ? nil : Moves.fade(0.12), value: shade == nil)
    }
    /// 换到另一层（分子到分母）直接到，不从半空飞过去
    private func caret(_ s: CalcInk.Stop, faint: Bool) -> some View {
        Caret(high: s.s * 0.98, faint: faint)
            .offset(x: s.at.x + 0.1, y: ink.box.up + 1 - s.at.y - s.s * 0.76)
            .animation(still || calm ? nil : Moves.fade(0.09), value: s.at.x)
            .id(s.spot.path)
    }
}
/// 光标。不闪
struct Caret: View {
    let high: CGFloat
    var faint = false
    var body: some View {
        Capsule().fill(Ink.pen).opacity(faint ? 0.5 : 1).frame(width: 1.8, height: high).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// 这块地方点得着，点的位置换成式子里的一处交出去。没有式子可定位（长数据列、只显示数值的格子）就交 nil
struct InkTouch: ViewModifier {
    let ink: CalcInk?, corner: CGPoint
    @Binding var ghost: CalcInk.Stop?
    /// 往下多接一截：手指常常点在字的下面一点
    var below: CGFloat = 0
    let place: (CalcSpot?) -> Void
    func body(content: Content) -> some View {
        content.contentShape(Reach(below: below))
            .onTapGesture(coordinateSpace: .local) { p in ghost = nil; place(ink?.stop(under: p, corner: corner)?.spot) }
            .modifier(PencilNear { p in
                let next = p.flatMap { ink?.stop(under: $0, corner: corner) }
                if next?.spot != ghost?.spot { ghost = next }                // 笔一秒报上百次位置，换了一处才重画
            })
    }
    private struct Reach: Shape {
        let below: CGFloat
        func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + below)) }
    }
}

/// 笔尖悬在哪儿，离开了是 nil。只认 Apple Pencil：触控板的指针自己就看得见，手指没有悬停。
/// 不支持悬停的 iPad 和笔收不到这个，点一下照样定位
struct PencilNear: ViewModifier {
    let move: (CGPoint?) -> Void
    init(_ move: @escaping (CGPoint?) -> Void) { self.move = move }
    func body(content: Content) -> some View {
        #if os(iOS)
        content.gesture(Near(move: move))
        #else
        content
        #endif
    }
    #if os(iOS)
    private struct Near: UIGestureRecognizerRepresentable {
        let move: (CGPoint?) -> Void
        func makeUIGestureRecognizer(context: Context) -> UIHoverGestureRecognizer {
            let g = UIHoverGestureRecognizer()
            g.cancelsTouchesInView = false
            return g
        }
        func handleUIGestureRecognizerAction(_ g: UIHoverGestureRecognizer, context: Context) {
            switch g.state {
            // 笔悬着的时候报得出倾角和离屏幕多远，鼠标和触控板的这两个数一直是 0
            case .began, .changed: move(g.altitudeAngle > 0 || g.zOffset > 0 ? context.converter.localLocation : nil)
            default: move(nil)
            }
        }
    }
    #endif
}
