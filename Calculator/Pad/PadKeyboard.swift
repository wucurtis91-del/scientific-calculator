import SwiftUI
import UIKit

/// 外接键盘。这个软件里没有打字框，键盘一直归计算器。每一下换成 CalcHardKey 交给 desk.padHear。
struct PadEar: UIViewRepresentable {
    func makeUIView(context: Context) -> Ear { Ear() }
    func updateUIView(_ view: Ear,context: Context) {}

    final class Ear: UIView {
        private var desk: CalcDesk { .now }
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            becomeFirstResponder()
            NotificationCenter.default.addObserver(self,selector:#selector(listen),name:UIWindow.didBecomeKeyNotification,object:window)
        }
        @objc private func listen() { if !isFirstResponder { becomeFirstResponder() } }

        // 方向键、Tab、回车、删除按住会连着来，也不让系统拿去滚页面、挪焦点。
        private static let steps: [(String,UIKeyModifierFlags,CalcHardKey)] = [
            (UIKeyCommand.inputUpArrow,[],.up),(UIKeyCommand.inputDownArrow,[],.down),
            (UIKeyCommand.inputLeftArrow,[],.left),(UIKeyCommand.inputRightArrow,[],.right),
            (UIKeyCommand.inputPageUp,[],.pageUp),(UIKeyCommand.inputPageDown,[],.pageDown),
            (UIKeyCommand.inputEscape,[],.escape),("\t",[],.tab(back:false)),("\t",.shift,.tab(back:true)),
            ("\r",[],.enter),("\u{8}",[],.delete),(UIKeyCommand.inputDelete,[],.delete)
        ]
        override var keyCommands: [UIKeyCommand]? {
            let quiet = Self.steps.map { input,flags,_ in
                let key = UIKeyCommand(input:input,modifierFlags:flags,action:#selector(step))
                key.wantsPriorityOverSystemBehavior = true
                return key
            }
            // 有名字的这几条，按住 ⌘ 会列出来。
            let named: [(String,String,Selector)] = [("撤消","z",#selector(undoStroke)),("计算模式","m",#selector(home)),("切换角度单位","d",#selector(turnAngle))]
            return quiet + named.map { title,input,action in
                UIKeyCommand(title:desk.tr(title),action:action,input:input,modifierFlags:.command)
            }
        }
        @objc private func step(_ key: UIKeyCommand) {
            guard let hit = Self.steps.first(where:{ $0.0 == key.input && $0.1 == key.modifierFlags }) else { return }
            desk.padHear(hit.2)
        }
        @objc private func undoStroke() { desk.padHear(.undo) }
        @objc private func home() { if !desk.sleeping { desk.perform(.page(.home)) } }
        @objc private func turnAngle() { if desk.panel.page != .result { desk.press(.angle) } }          // 结果是按原来的单位算的，不能只换标签

        override func pressesBegan(_ presses: Set<UIPress>,with event: UIPressesEvent?) {
            let rest = presses.filter { press in
                guard let key = press.key, key.modifierFlags.isDisjoint(with:[.command,.control]) else { return true }
                switch key.keyCode {
                case .keypadEnter: return !desk.padHear(.enter)
                default: break
                }
                let text = key.characters
                guard !text.isEmpty, text.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }),
                      !text.hasPrefix("UIKeyInput") else { return true }
                return !desk.padHear(.text(text))
            }
            if !rest.isEmpty { super.pressesBegan(rest,with:event) }
        }

        // ⌘C、⌘V 和菜单栏的「编辑」走这里。用户自己按的粘贴，系统不会再问一遍。
        override func canPerformAction(_ action: Selector,withSender sender: Any?) -> Bool {
            switch action {
            case #selector(copy(_:)): desk.panel.page == .result || desk.panel.page == .keys && (desk.output != nil || desk.browse != nil)
            case #selector(paste(_:)): !desk.sleeping && (desk.panel.page == .keys || desk.panel.isForm) && CalcClip.any
            default: super.canPerformAction(action,withSender:sender)
            }
        }
        override func copy(_ sender: Any?) {
            desk.padHear(.copy)
        }
        override func paste(_ sender: Any?) {
            if let text = CalcClip.text { desk.padHear(.paste(text)) }
        }
    }
}
