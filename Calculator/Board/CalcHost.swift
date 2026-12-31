import SwiftUI

/// 整块计算器外面包一层：弹出的单子、按键震动、按键音、默认的字色。一个窗口挂一次
///   VStack { … }.modifier(CalcHost(u: u))
struct CalcHost: ViewModifier {
    let u: CGFloat
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        let desk = CalcDesk.now
        content.foregroundStyle(Ink.black).font(Ink.font(15 * u))
            .modifier(CalcPopHost(u: u)).overlay { InkLensHost() }
            .onAppear { CalcClicks.shared.prepare() }
            .onChange(of: phase) { _, now in
                if now == .active { CalcClicks.shared.prepare() } else if now == .background { CalcClicks.shared.stop() }
            }
            .sensoryFeedback(trigger: desk.taps) { _, _ in desk.prefs.haptic ? .impact(weight: .light, intensity: 0.7) : nil }
    }
}
