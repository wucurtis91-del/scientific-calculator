import SwiftUI

// 几个界面都要用的小零件

extension View {
    /// Mac 上窗口没在最前面时，点这里的第一下也算数。iPhone、iPad 上什么也不做
    @ViewBuilder func firstClick() -> some View {
        #if os(macOS)
        allowsWindowActivationEvents(true)
        #else
        self
        #endif
    }
}
extension CGRect {
    func mixed(_ b: CGRect, _ t: CGFloat) -> CGRect { CGRect(x: minX + (b.minX - minX) * t, y: minY + (b.minY - minY) * t, width: width + (b.width - width) * t, height: height + (b.height - height) * t) }
}
/// 指针移上去、按下去，底下浮一抹淡墨
struct Dabbed: ButtonStyle {
    var radius: CGFloat = 12
    func makeBody(configuration c: Configuration) -> some View { Face(c: c, radius: radius) }
    private struct Face: View {
        let c: Configuration, radius: CGFloat
        @State private var over = false
        @Environment(\.isEnabled) private var on
        var body: some View {
            c.label.background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Ink.black.opacity(!on ? 0 : c.isPressed ? 0.09 : over ? 0.045 : 0)) }
                .onHover { h in withAnimation(Moves.fade(0.14)) { over = h } }.animation(Moves.fade(0.14), value: c.isPressed)
        }
    }
}
/// 写在 ScrollView 后面：还藏着字的那一头慢慢淡掉，不齐齐切断；没藏着的那一头不淡
struct SoftEnds: ViewModifier {
    let tall: CGFloat
    @State private var more: [CGFloat] = [0, 0]                          // 上头、底下还藏着的，最多算 tall 那么高
    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: [CGFloat].self) { g in
            [g.contentOffset.y + g.contentInsets.top, g.contentSize.height + g.contentInsets.bottom - g.containerSize.height - g.contentOffset.y].map { min(max($0.rounded(), 0), tall) }
        } action: { more = $1 }
        .mask { VStack(spacing: 0) { end(more[0], .top); Color.black; end(more[1], .bottom) } }
    }
    private func end(_ hid: CGFloat, _ e: UnitPoint) -> some View {
        LinearGradient(colors: [.black.opacity(1 - hid / tall), .black], startPoint: e, endPoint: e == .top ? .bottom : .top).frame(height: tall)
    }
}
/// 印在白纸上的一排页签：一条淡墨，选着的那一片滑过去
struct PaperTabs<T: Hashable>: View {
    struct Tab { let id: T, name: String }
    let tabs: [Tab], on: T, u: CGFloat, tap: (T) -> Void
    @State private var seats: [T: CGRect] = [:]                          // 在这一排里哪，那一片往那里滑
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.id) { t in
                let here = t.id == on
                Button { tap(t.id) } label: {
                    Text(t.name).font(Ink.font(14 * u, nil, here ? .semibold : .medium)).foregroundStyle(here ? Ink.black : Ink.grey).lineLimit(1)
                        .padding(.horizontal, 14 * u).frame(minWidth: 54 * u, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).firstClick()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("tabs")) } action: { seats[t.id] = $0 }
                .accessibilityAddTraits(here ? .isSelected : [])
            }
        }
        .coordinateSpace(.named("tabs"))
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.chip)
                if let r = seats[on] {
                    Capsule().fill(Ink.chipOn).shadow(color: .black.opacity(0.10), radius: 3, y: 1)
                        .overlay { if contrast == .increased { Capsule().strokeBorder(Ink.hair, lineWidth: 1) } }
                        .padding(3).frame(width: r.width).offset(x: r.minX)
                }
            }.frame(height: 34 * u).animation(still ? nil : Moves.step, value: on)
        }
    }
}
