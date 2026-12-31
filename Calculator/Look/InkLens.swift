import SwiftUI

/// 靠近窗口顶上用的放大镜。系统的那块总在光标上面飘着，上头不够也不让开，大半截到了窗口外面（iPhone 横着时正好是这样）。
/// 这一块矮一点，贴着光标，一直整块看得见。其他地方都用系统的
@MainActor @Observable final class InkLens {
    static let now = InkLens()
    static let need: CGFloat = 100                                       // 系统的那块连空隙一共要这么高
    struct Look: Equatable {
        let ink: CalcInk, stop: CalcInk.Stop, spot: CGRect               // spot：光标在窗口里的位置
        static func == (a: Look, b: Look) -> Bool { a.stop.spot == b.stop.spot && a.spot == b.spot }
    }
    fileprivate(set) var look: Look?
    fileprivate var turn = 0                                             // 第几次拿出来的，里面的式子跟着重画
    func show(_ next: Look) { if look == nil { turn += 1 }; if look != next { look = next } }
    func hide() { if look != nil { look = nil } }
}
struct InkLensHost: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let lens = InkLens.now
        GeometryReader { g in
            if let l = lens.look {
                let at = l.ink.caret(l.stop), top = l.spot.minY - at.minY      // 整条式子的上沿。光标上下换层，放大镜不跟着跳，也不盖住分子
                let o = g.frame(in: .global).origin, wide = 119.0, high = min(72, max(46, top - 8))
                let x = min(max(l.spot.midX - o.x - wide / 2, 4), g.size.width - wide - 4), y = max(4, top - 4 - high) - o.y
                let whole = l.ink.box.height + 2, zoom = min(1.35, max(1.15, (high - 6) / whole))        // 分式、根号尽量上下都露全，放不下才只照着光标那一层
                let drop = whole * zoom <= high ? (high - whole * zoom) / 2 : min(0, max(high - whole * zoom, high / 2 - at.midY * zoom))
                ZStack(alignment: .topLeading) {
                    Drawn(box: l.ink.box, id: lens.turn, zoom: zoom).foregroundStyle(Ink.black).fixedSize()
                        .offset(x: wide / 2 - at.midX * zoom, y: drop)
                    Caret(high: at.height * zoom).offset(x: wide / 2 - 0.9, y: drop + at.minY * zoom)
                }
                .frame(width: wide, height: high, alignment: .topLeading).clipShape(.capsule)
                .glassEffect(.regular.tint(Ink.card.opacity(0.94)), in: .capsule)
                .overlay { Capsule().strokeBorder(Ink.hair.opacity(0.35), lineWidth: 0.5) }.shadow(color: .black.opacity(0.14), radius: 7, y: 3)
                .transition(still ? .opacity : .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
                .offset(x: x, y: y)
                .animation(still ? nil : Moves.fade(0.09), value: l)
            }
        }
        .animation(Moves.fade(0.16), value: lens.look == nil)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
