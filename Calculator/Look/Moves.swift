import SwiftUI

/// 怎么动。只有这两条弹簧和一条淡入淡出的曲线，别的文件不另写
///   withAnimation(Moves.step) { … }
///   .animation(Moves.fade(0.14).after(0.04))       要等一下再动的写 .after，不写 .delay
/// 开发版加启动参数 -SlowMotion 10，所有动作慢十倍，方便逐帧看
enum Moves {
    #if DEBUG
    static let slow = max(UserDefaults.standard.double(forKey: "SlowMotion"), 1)
    #else
    static let slow = 1.0
    #endif
    static let step = Animation.smooth(duration: 0.245 * slow)
    static let key = Animation.spring(duration: 0.245 * slow, bounce: 0.18)
    static func long(_ d: Double) -> Animation { .smooth(duration: d * 0.82 * slow) }      // 纸长高、键盘让位，走得远的用它：d 秒停稳
    static func fade(_ d: Double) -> Animation { .timingCurve(0.2, 0.7, 0.2, 1, duration: d * slow) }
    static func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s * slow)) }
}
extension Animation { func after(_ s: Double) -> Animation { s == 0 ? self : delay(s * Moves.slow) } }
extension AnyTransition {
    /// 旧的先淡掉，新的再来，两份字不会叠在一起
    static func after(_ come: AnyTransition = .opacity) -> AnyTransition {
        .asymmetric(insertion: come.animation(Moves.fade(0.18).after(0.07)), removal: .opacity.animation(Moves.fade(0.07)))
    }
}
