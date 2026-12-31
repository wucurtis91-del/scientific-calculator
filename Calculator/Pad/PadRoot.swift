import SwiftUI

/// iPad 的整个窗口：一台计算器，屏和键各占一块。横着左屏右键，竖着上屏下键。
/// 侧拉、分屏或者把窗口拉窄了，就换成 iPhone 那一屏。算到一半拉窗口，写着的东西都在 CalcDesk 里，不会丢。
struct PadRoot: View {
    private var desk: CalcDesk { .now }
    var body: some View {
        GeometryReader { g in
            let plan = PadPlan(g.size)
            if plan.kind == .phone { PhoneRoot().padding(.bottom,lift(g)) }
            else {
                ZStack(alignment:.topLeading) {
                    PadScreen(desk:desk,wide:plan.screen.width,high:plan.screen.height,u:plan.text)
                        .offset(x:plan.screen.minX,y:plan.screen.minY)
                    // 每颗键四周自带一圈空，往外让出这一圈，外沿的键才跟纸边对齐
                    let deck = plan.deck.insetBy(dx:-2.5*plan.key,dy:-2.5*plan.key)
                    CWDeck(desk:desk,wide:deck.width,height:deck.height,u:min(plan.key,deck.height*0.097/32.1),flat:false,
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
    /// 侧拉和小窗口的底角画着拖大小的把手，最底下一排键要站到它上面。全屏、分屏时安全区已经够高，不用让。
    private func lift(_ g: GeometryProxy) -> CGFloat {
        let corner = g.containerCornerInsets
        return max(0,max(corner.bottomLeading.height,corner.bottomTrailing.height)-g.safeAreaInsets.bottom-2)
    }
}
