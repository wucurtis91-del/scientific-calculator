import Foundation
#if os(iOS)
import UIKit
#endif

/// 外接键盘的一下。界面层把系统的按键换成这个再交给 desk.hear，这里不认具体是哪种键盘
enum CalcHardKey: Equatable {
    case enter, escape, delete, tab(back: Bool), left, right, up, down, pageUp, pageDown
    case copy, paste(String), undo
    case text(String)                                                    // 打出来的字：数字、运算符、sin 这种函数名
}

@MainActor extension CalcDesk {
    /// 收下了就给真；给假的，界面层照系统平常那样处理
    @discardableResult func hear(_ k: CalcHardKey) -> Bool {
        if CalcPop.now.open { CalcPop.now.shut(); if k == .escape { return true } }      // 单子开着，Esc 只收单子
        if sleeping { if k == .enter { perform(.power) }; return true }
        if panel.solverPause != nil {
            if k == .enter { if !busy { run(continuing:panel.solverPause) } } else if k == .escape { back() }
            return true
        }
        // 键盘上的 = 就是 EXE，只有等号本身要写进去的地方才照字收
        let k: CalcHardKey = if case .text(let s) = k, s == "=" || s == "＝", !writesEquals { .enter } else { k }
        if panel.page == .keys { return hearLine(k) }
        if panel.isForm { return hearForm(k) }
        if panel.page == .result { return hearResult(k) }
        if panel.page == .cw(.factor) { return hearFactor(k) }
        return hearMenu(k)
    }

    /// 现在这一格里能写等号：验算、解方程、电子表格的公式
    var writesEquals: Bool {
        if panel.page == .keys { return c.verify }
        guard panel.isForm else { return false }
        let form = panel.form
        return form.tool == .solver && form.selected == 0 || form.tool == .sheet || form.tool == .complex && form.choice("verify") == 1
    }

    private func printable(_ s: String) -> Bool { !s.isEmpty && s.unicodeScalars.allSatisfy { $0.value >= 32 && !(0xF700...0xF8FF).contains($0.value) } }

    /// 写算式的那一屏
    private func hearLine(_ k: CalcHardKey) -> Bool {
        switch k {
        case .enter: press(.equals)
        case .delete: press(.back)
        case .left: press(.left)
        case .right: press(.right)
        case .up: press(.up)
        case .down: press(.down)
        case .pageUp: perform(.pageBy(-1))
        case .pageDown: perform(.pageBy(1))
        case .undo: undoKey()
        case .paste(let s): paste(s)
        case .copy:
            if let i = browse, c.past.indices.contains(i) {              // 正翻着哪一条，复制的就是哪一条
                let old = c.past[i]
                CalcClip.copy(old.rendered(style:panel.preferred,options:prefs,digits:panel.digits),old.value); return true
            }
            guard let text = output else { return false }
            CalcClip.copy(text,c.now?.value)
        case .escape:                                                    // 头一下清这一行，已经空了就不收
            if editing != nil { cancelField() }
            else if browse != nil { browse = nil; tapped() }
            else if c.line.empty && c.word.isEmpty && c.now == nil && c.say == nil { return false }
            else { press(.clear) }
        case .text(let s): guard printable(s) else { return false }; type(s)
        case .tab: return false
        }
        return true
    }
    /// 方程、统计、矩阵这些要填表的
    private func hearForm(_ k: CalcHardKey) -> Bool {
        switch k {
        case .enter: run()
        case .escape: back()
        case .delete: keyboardKey("⌫")
        case .tab(let back): keyboardKey(back ? "上一格" : "下一格")
        case .left: keyboardKey("◀")
        case .right: keyboardKey("▶")
        case .up: if panel.supportsReplay { stepReplay(-1) } else { keyboardKey("上一格") }
        case .down: if panel.supportsReplay { stepReplay(1) } else { keyboardKey("下一格") }
        case .paste(let s): pasteFields(s)
        case .text(let s):
            guard printable(s) else { return false }
            if gridFull() { return true }
            stop(); panel.error = nil; stored = ""; panel.form.insert(s)
        case .copy,.undo,.pageUp,.pageDown: return false
        }
        return true
    }
    private func hearResult(_ k: CalcHardKey) -> Bool {
        switch k {
        case .enter,.escape: back()
        case .copy: copyReport()
        case .up where panel.supportsReplay: stepReplay(-1)
        case .down where panel.supportsReplay: stepReplay(1)
        case .left where panel.supportsReplay: editReplay(atStart:false)
        case .right where panel.supportsReplay: editReplay(atStart:true)
        default: return false
        }
        return true
    }
    private func hearFactor(_ k: CalcHardKey) -> Bool {
        switch k {
        case .enter: factorKey("EXE")
        case .delete: factorKey("⌫")
        case .escape: back()
        case .text(let s): factorKey(s)
        default: return false
        }
        return true
    }
    /// 目录、设置这些一格一格挑的
    private func hearMenu(_ k: CalcHardKey) -> Bool {
        switch k {
        case .enter: moveMenu(.ok)
        case .escape,.delete: back()
        case .left: moveMenu(.key(.left))
        case .right: moveMenu(.key(.right))
        case .up: moveMenu(.key(.up))
        case .down: moveMenu(.key(.down))
        case .pageUp: moveMenu(.pageBy(-1))
        case .pageDown: moveMenu(.pageBy(1))
        case .text(let s): return shortcut(s)
        default: return false
        }
        return true
    }
}

/// 剪贴板
@MainActor enum CalcClip {
    #if os(iOS)
    static func copy(_ s: String,_ value: CalcValue? = nil) { UIPasteboard.general.string = s; keep(s,value) }
    static var text: String? { UIPasteboard.general.string }
    static var any: Bool { UIPasteboard.general.hasStrings }
    #else
    static private(set) var text: String?                                // 命令行检查用，不碰系统的剪贴板
    static func copy(_ s: String,_ value: CalcValue? = nil) { text = s; keep(s,value) }
    static var any: Bool { text != nil }
    #endif
    private static var last: (text: String,value: CalcValue)?
    private static func keep(_ s: String,_ value: CalcValue?) { last = value.map { (s,$0) } }
    /// 1/59 的循环节有 58 位，照字读不回来。粘的就是刚复制出去的那一串，直接用原来的数
    static func long(_ s: String) -> CalcValue? { s.count > 30 && last?.text == s ? last?.value : nil }
}
