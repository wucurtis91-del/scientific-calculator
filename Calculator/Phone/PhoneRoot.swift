import SwiftUI

/// iPhone 的整屏：顶上一条状态，中间一张纸，底下一片键。大小只看分到的地方，不看是什么设备，窄窗口里也能用。
/// 普通计算和填写页都用同一副键盘。填写页里键矮一点，纸就高一截：上面是格子，紧贴着键盘的是正在写的那一行。
/// 横着的时候格子在键盘左边。菜单和结果盖住整片
struct PhoneRoot: View {
    private var desk: CalcDesk { .now }
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var before = Before()
    private final class Before { var board = true }                     // 换页之前键盘露没露着
    private var swap: AnyTransition { .asymmetric(insertion: .opacity.animation(Moves.fade(0.14).after(0.04)), removal: .opacity.animation(Moves.fade(0.06))) }
    var body: some View {
        GeometryReader { g in
            let p = PhonePlan(g.size), form = desk.panel.isForm, board = form || desk.panel.page == .keys, tall = desk.tall
            let side = tall ? p.side : 0, deck = tall ? p.low : p.deck, wide = p.wide - side
            VStack(spacing: 0) {
                SciStrip(desk: desk, u: p.u).containerCornerOffset(.leading, sizeToFit: true).frame(width: p.wide, height: p.strip)
                // 纸和键盘的位子一直在，菜单盖上来时只是空着：键盘让位的那一下，里头新换上来的东西才不会从别处滑过来
                ZStack(alignment: .bottomTrailing) {
                    paper(p, form, board, wide, p.rest - p.gap - deck).padding(.bottom, deck + p.gap)
                    seat(wide, deck) { if board { CWDeck(desk: desk, wide: wide, height: deck, u: p.flat ? p.u : min(p.u, p.deck * 0.097 / 32.1), flat: p.flat).transition(swap) } }
                    if p.flat {
                        seat(max(0, side - p.gap), p.rest) {
                            if form {
                                cells(p, p.side - p.gap, p.rest)
                                    .background(Ink.sheet, in: .rect(cornerRadius: 14 * p.u, style: .continuous)).transition(swap)
                            }
                        }.clipped().frame(width: p.wide, alignment: .leading)
                    }
                    seat(p.wide, p.rest) { if !board { SciSurface(desk: desk, wide: p.wide, high: p.rest, u: p.u, flat: p.flat).transition(swap) } }.allowsHitTesting(!board)
                }
                .frame(width: p.wide, height: p.rest, alignment: .bottomTrailing)
            }
            // 键盘一直在眼前才滑过去。从菜单里进来的，它跟着格子一起淡出来，位子先摆好
            .animation(still || !before.board ? nil : Moves.long(0.34), value: tall)
            .onChange(of: board, initial: true) { _, now in before.board = now }
            .animation(still ? nil : Moves.fade(0.15), value: desk.panel.page)
            .modifier(CalcHost(u: p.u))
            .frame(width: g.size.width, height: g.size.height)
        }
        .background { Ink.desk.ignoresSafeArea() }
    }
    private func seat(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack(alignment: .bottomLeading) { Color.clear.allowsHitTesting(false); content() }.frame(width: w, height: h, alignment: .bottomLeading).geometryGroup()
    }
    private func cells(_ p: PhonePlan, _ w: CGFloat, _ h: CGFloat) -> some View {
        SciInput(desk: desk, wide: w, high: h, u: p.u).font(Ink.font(15 * p.u)).buttonStyle(.plain)
    }
    /// 键盘上面那张纸。平常是算过的几行和答案；填写页里上面是格子，底下是正在写的那一行
    private func paper(_ p: PhonePlan, _ form: Bool, _ board: Bool, _ wide: CGFloat, _ high: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14 * p.u, style: .continuous)
        return ZStack(alignment: .bottom) {
            if !p.flat {
                ZStack(alignment: .topLeading) {
                    Color.clear.allowsHitTesting(false)
                    if form { cells(p, p.wide, p.tall - p.line).transition(swap) }
                }.frame(width: wide, height: max(0, high - p.line), alignment: .topLeading).geometryGroup().clipped().padding(.bottom, p.line)
            }
            seat(wide, p.slip) {
                if form {
                    SciLine(desk: desk, wide: wide, high: p.line, u: p.u).buttonStyle(.plain)
                        .overlay(alignment: .top) { if !p.flat { Rectangle().fill(Ink.hair.opacity(0.5)).frame(width: wide - 24 * p.u, height: 1) } }.transition(swap)
                } else if board, desk.sleeping {
                    Text(desk.tr("已关机")).font(Ink.font(14 * p.u)).foregroundStyle(Ink.grey).frame(width: wide, height: p.slip)
                } else if board {
                    CalcSlip(wide: wide, high: p.slip, u: p.ink, edge: p.flat ? 3 : 9, alone: p.flat).contrast(1 + Double(desk.prefs.contrast - 5) * 0.08).transition(swap)
                }
            }
        }
        .frame(width: wide, height: high, alignment: .bottom)
        .background { shape.fill(Ink.sheet).animation(still ? nil : Moves.fade(0.14)) { $0.opacity(board && !desk.sleeping ? 1 : 0) } }.clipShape(shape)
        .allowsHitTesting(board)
    }
}

/// 每一块多大。竖着时键先按手指要的大小排，剩下的高度都给显示屏；横着时四排键，显示屏只露现在这一行
struct PhonePlan: Equatable {
    let flat: Bool, wide: CGFloat, u: CGFloat
    let strip: CGFloat, slip: CGFloat, gap: CGFloat, deck: CGFloat
    let ink: CGFloat                                                     // 显示屏里的字放大几倍
    let low: CGFloat                                                     // 填写页里键盘多高
    let line: CGFloat                                                    // 填写页里正在写的那一行多高
    let side: CGFloat                                                    // 横着的填写页，格子那一片占多宽，连同旁边的缝
    var rest: CGFloat { slip + gap + deck }
    var tall: CGFloat { rest - gap - low }                               // 填写页里那张纸多高
    init(_ size: CGSize) {
        flat = size.width > size.height * 1.15 || size.height < 560 && size.width >= 480      // iPad 上接近正方的矮窗口竖着排，键会太矮
        if flat {
            wide = min(size.width - 12, 940); u = max(min(size.height / 370, 1.2, wide / 640), 0.7)      // 矮而窄的 iPad 窗口，字号还得看宽度
            strip = 40 * u; gap = 6 * u
            let room = max(size.height - strip - gap - 4, 200)
            slip = min(max(room * 0.27, 72), 130); deck = room - slip
            ink = min(max(slip / 92, 0.8), 1.3); low = deck; line = slip; side = wide * 0.35
        } else {
            wide = min(size.width - (size.width < 380 ? 12 : 16), 560); u = min(max(wide / 335, 0.88), 1.25)
            strip = 44 * min(u, 1.15); gap = 8 * u
            let room = max(size.height - strip - gap - 4, 300)
            let least = min(max(room * 0.21, 80), 120) * u               // 侧拉的窗口能拖得很矮，显示屏让一点高度给键
            deck = min(max(room - 270 * u, wide * 1.25), room - least); slip = room - deck
            ink = min(max(slip / 150, 1), 1.4) * min(u, 1.15)
            line = 60 * u; side = 0
            low = min(deck, max(room - line - 230 * u, min(room * 0.55, 330 * u)))      // 格子露得出三四行，键还有手指那么高
        }
    }
}
