import SwiftUI

/// iPhone 的整屏：顶上一条状态，中间一张显示屏，底下一片键。大小只看分到的地方，不看是什么设备，窄窗口里也能用
struct PhoneRoot: View {
    private var desk: CalcDesk { .now }
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        GeometryReader { g in
            let p = PhonePlan(g.size)
            VStack(spacing: 0) {
                SciStrip(desk: desk, u: p.u).containerCornerOffset(.leading, sizeToFit: true).frame(width: p.wide, height: p.strip)
                if desk.panel.page == .keys { main(p) } else {
                    SciSurface(desk: desk, wide: p.wide, high: p.rest, key: p.key, u: p.u, flat: p.flat)
                }
            }
            .frame(width: p.wide, height: p.strip + p.rest)
            .animation(still ? nil : Moves.fade(0.15), value: desk.panel.page)
            .modifier(CalcHost(u: p.u))
            .frame(width: g.size.width, height: g.size.height)
        }
        .background { Ink.desk.ignoresSafeArea() }
    }
    private func main(_ p: PhonePlan) -> some View {
        VStack(spacing: p.gap) {
            Group {
                if desk.sleeping {
                    Text(desk.tr("已关机")).font(Ink.font(14 * p.u)).foregroundStyle(Ink.grey).frame(width: p.wide, height: p.slip)
                } else {
                    CalcSlip(wide: p.wide, high: p.slip, u: p.ink, edge: p.flat ? 3 : 9, alone: p.flat).contrast(1 + Double(desk.prefs.contrast - 5) * 0.08)
                }
            }
            CWDeck(desk: desk, wide: p.wide, height: p.deck, u: p.flat ? p.u : min(p.u, p.deck * 0.097 / 32.1), flat: p.flat)
        }
    }
}

/// 每一块多大。竖着时键先按手指要的大小排，剩下的高度都给显示屏；横着时四排键，显示屏只露现在这一行
struct PhonePlan: Equatable {
    let flat: Bool, wide: CGFloat, u: CGFloat
    let strip: CGFloat, slip: CGFloat, gap: CGFloat, deck: CGFloat
    let ink: CGFloat                                                     // 显示屏里的字放大几倍
    let key: CGFloat                                                     // 填表那几屏一颗键多高
    var rest: CGFloat { slip + gap + deck }
    init(_ size: CGSize) {
        flat = size.width > size.height * 1.15 || size.height < 560 && size.width >= 480      // iPad 上接近正方的矮窗口竖着排，键会太矮
        if flat {
            wide = min(size.width - 12, 940); u = max(min(size.height / 370, 1.2, wide / 640), 0.7)      // 矮而窄的 iPad 窗口，字号还得看宽度
            strip = 40 * u; gap = 6 * u
            let room = max(size.height - strip - gap - 4, 200)
            slip = min(max(room * 0.27, 72), 130); deck = room - slip
            ink = min(max(slip / 92, 0.8), 1.3); key = (room + gap) / 5
        } else {
            wide = min(size.width - (size.width < 380 ? 12 : 16), 560); u = min(max(wide / 335, 0.88), 1.25)
            strip = 44 * min(u, 1.15); gap = 8 * u
            let room = max(size.height - strip - gap - 4, 300)
            let least = min(max(room * 0.21, 80), 120) * u               // 侧拉的窗口能拖得很矮，显示屏让一点高度给键
            deck = min(max(room - 270 * u, wide * 1.25), room - least); slip = room - deck
            ink = min(max(slip / 150, 1), 1.4) * min(u, 1.15); key = min(deck / 8.2, 60 * u)
        }
    }
}
