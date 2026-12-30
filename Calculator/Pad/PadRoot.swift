import SwiftUI

/// iPad 的整个窗口：一台计算器，屏和键各占一块。横着左屏右键，竖着上屏下键。
/// 分屏或台前调度把窗口拉窄了，就换成 iPhone 那一屏。算到一半拉窗口，写着的东西都在 CalcDesk 里，不会丢。
struct PadRoot: View {
    private var desk: CalcDesk { .now }
    var body: some View {
        GeometryReader { g in
            let plan = PadPlan(g.size)
            if plan.kind == .phone { PhoneRoot() }
            else {
                ZStack(alignment:.topLeading) {
                    PadScreen(desk:desk,wide:plan.screen.width,high:plan.screen.height,u:plan.text)
                        .offset(x:plan.screen.minX,y:plan.screen.minY)
                    // 每颗键四周自带一圈空，往外让出这一圈，外沿的键才跟纸边对齐
                    let deck = plan.deck.insetBy(dx:-2.5*plan.key,dy:-2.5*plan.key)
                    CWDeck(desk:desk,wide:deck.width,height:deck.height,u:plan.key,flat:false,
                           send:{ desk.padSend($0) },live:{ desk.padTakes($0) })
                        .offset(x:deck.minX,y:deck.minY)
                }
                .frame(width:g.size.width,height:g.size.height,alignment:.topLeading)
                .modifier(CalcHost(u:min(plan.text,1.3)))
            }
        }
        .background { Ink.desk.ignoresSafeArea() }
        .background { PadEar().accessibilityHidden(true) }
    }
}
