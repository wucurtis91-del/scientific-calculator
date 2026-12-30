import SwiftUI

/// 颜色和字体都在这里。别的文件不写色值，也不写 .system(size:)
///   Text("sin").font(Ink.font(15 * u)).foregroundStyle(Ink.pen)
enum Ink {
    static let desk = pair(0xE6E8EA, 0x0B0B0D)                           // 整屏的底
    static let pad = pair(0xE3E5E6, 0x2A2A2D)                            // 浮起来的一整块计算器兑的灰
    static let sheet = pair(0xFFFEFC, 0x1E1E21)                          // 显示屏、表单、列表的白纸
    static let black = pair(0x16181D, 0xF0EFED)                          // 字
    static let grey = pair(0x4A505B, 0xB4B6BD)                           // 次要的字，不再加透明度
    static let pen = pair(0x1D3BAB, 0xA6C1FF)                            // 蓝：功能键上的字、选中的格、光标
    static let red = pair(0xB3261C, 0xFF9A8E)                            // 清空键和报错
    static let tint = pair(0x1D3BAB, 0x3558D6)                           // 等号那颗键的底色
    static let hair = pair(0x6B727E, 0x8B8E96)                           // 增强对比度时键的描边
    static let faint = pair(0xA4ABB6, 0x5D6068)                          // 不能写字的光标
    static let card = pair(0xFFFFFF, 0x3C3C3F)                           // 弹出的单子垫的颜色
    static let chip = pair(0x16181D, 0xF0EFED, 0.065, 0.10)              // 功能键那抹淡墨
    static let chipOn = pair(0xFFFFFF, 0x5B5B5F)                         // 数字键、选中的页签

    static let body: CGFloat = 17
    static let exam = "STIXTwoText-Regular"                              // 正体数字和函数名
    static let math = "PaperMath-Regular"                                // 式子

    /// face 不传就是系统字
    static func font(_ s: CGFloat, _ face: String? = nil, _ weight: Font.Weight = .regular) -> Font {
        _ = ready
        return face.map { .custom($0, fixedSize: s) } ?? .system(size: s, weight: weight)
    }
    /// iOS 靠 UIAppFonts 登记字体。命令行检查在 Mac 上跑，要自己登记一次
    static let ready: Void = {
        #if os(macOS)
        let folder = ProcessInfo.processInfo.environment["CALC_FONTS"].map { URL(fileURLWithPath: $0) }
        let urls = folder.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        CTFontManagerRegisterFontURLs(urls.filter { $0.pathExtension == "otf" } as CFArray, .process, true, nil)
        #endif
    }()

    /// 日间一个、夜间一个。后两个是透明几成
    static func pair(_ day: Int, _ night: Int, _ a: CGFloat = 1, _ b: CGFloat = 1) -> Color {
        func part(_ v: Int, _ shift: Int) -> CGFloat { CGFloat((v >> shift) & 255) / 255 }
        #if os(iOS)
        return Color(uiColor: UIColor {
            let dark = $0.userInterfaceStyle == .dark, v = dark ? night : day
            return UIColor(red: part(v, 16), green: part(v, 8), blue: part(v, 0), alpha: dark ? b : a)
        })
        #else
        return Color(red: part(day, 16), green: part(day, 8), blue: part(day, 0), opacity: a)
        #endif
    }
}
