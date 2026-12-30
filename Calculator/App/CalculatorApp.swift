import SwiftUI
import UIKit

@main struct CalculatorApp: App {
    init() {
        #if DEBUG
        if let keys = UserDefaults.standard.string(forKey: "Keys") { Self.press(keys) }
        #endif
    }
    var body: some Scene {
        WindowGroup {
            if UIDevice.current.userInterfaceIdiom == .pad { PadRoot() }
            else { PhoneRoot().background { PadEar().accessibilityHidden(true) } }          // iPhone 也能接外接键盘
        }
    }
    #if DEBUG
    /// 开发版启动参数 -Keys "2+3=⌂62"：一打开就照着按好，用来看某一屏。
    /// = 是 EXE，⌂ 回主屏，⚙ 开设置，⇧ 是 SHIFT，⇥ 下一格，⎋ 返回，其他当外接键盘打的字
    @MainActor private static func press(_ keys: String) {
        let desk = CalcDesk.now
        for k in keys {
            switch k {
            case "=": desk.hear(.enter)
            case "⌂": desk.go(.home)
            case "⚙": desk.go(.settings)
            case "⇧": desk.perform(.shift)
            case "⇥": desk.hear(.tab(back: false))
            case "⎋": desk.hear(.escape)
            default: desk.hear(.text(String(k)))
            }
        }
    }
    #endif
}
