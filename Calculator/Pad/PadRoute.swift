import Foundation

/// 键一直摆在旁边，所以同一颗键在算式、菜单、表单和结果里各有各的用处，跟真机一样。
/// takes 说这颗键现在有没有用，没用的淡下去。send 真的去做。外接键盘走 PadKeyboard.swift。
@MainActor extension CalcDesk {
    enum PadTurn { case off, line, menu, form, paused, result, factor }
    var padTurn: PadTurn {
        if sleeping { return .off }
        if panel.solverPause != nil { return .paused }
        switch panel.page {
        case .keys: return .line
        case .form: return .form
        case .result: return .result
        case .cw(.factor): return .factor
        default: return .menu
        }
    }
    /// 二代键位按编号选菜单，变量页按数字直接改值。别的时候按数字就是要写算式。
    private var picks: Bool { prefs.second || panel.page == .memory && editing == nil && !panel.filling }
    private var rolls: Bool { [.dice,.coin,.random].contains(panel.form.tool) }

    // MARK: 这颗键现在有没有用

    func padTakes(_ action: CWAction) -> Bool {
        switch action {
        case .power: return true
        case .shift,.off: return padTurn != .off
        case .page(.home),.page(.settings): return padTurn != .off
        default: break
        }
        switch padTurn {
        case .off: return false
        case .line: return true
        case .paused: return [.back,.key(.equals),.key(.clear)].contains(action)
        case .menu:
            if action.steers || action == .back || action == .key(.clear) { return true }
            if picks, let label = menuDigit(action) { return answers(label) }
            // 这几颗改的是菜单后面那一行，看不见，先收了菜单再按
            if [.key(.back),.insert,.boundary(false),.boundary(true),.equality,.approximate].contains(action) { return false }
            return !panel.filling || formTakes(action)
        case .form: return formTakes(action)
        case .result:
            switch action {
            case .back,.ok,.key(.equals),.key(.clear): return true
            case .key(.up),.pageBy(-1): return panel.canGoEarlier
            case .key(.down),.pageBy(1): return panel.canGoLater
            case .key(.left),.key(.right): return panel.supportsReplay
            case .key(.flip),.page(.format): return turnKey != nil       // 换小数、换分数，跟纸上那颗一样
            case .approximate: return turnKey != nil && !decimals
            default: return false
            }
        case .factor:
            if case .key(.digit) = action { return true }
            return [.back,.ok,.key(.back),.key(.clear),.key(.equals)].contains(action)
        }
    }

    /// 填写页里用得上的键。这一格写不了的、走不过去的，淡着
    private func formTakes(_ action: CWAction) -> Bool {
        switch action {
        case .key(.up): return climbs(-1) || panel.supportsReplay && panel.canGoEarlier
        case .key(.down): return climbs(1) || panel.form.grid != nil || panel.supportsReplay && panel.canGoLater
        case .pageBy(let by): return panel.form.neighbour(0,by) != nil
        case .key(.flip),.page(.format),.simple,.verify,.manual,.assign,.define: return false
        case .key(let k): return !k.writes || writing.refusal(k) == nil
        case .imaginary: return writing.refusal(.word("i")) == nil
        case .polar: return writing.refusal(.word("∠")) == nil
        case .equality: return writing.refusal(.cw(.relation(.equal))) == nil
        case .dms: return writing.refusal(.cw(.dms)) == nil
        default: return true
        }
    }
    /// 分数、根号里能往上往下走，或者上面、下面还有一行格子
    private func climbs(_ by: Int) -> Bool {
        panel.form.neighbour(0,by) != nil || !panel.form.replace && verticalSpot(writing.calc.line,up:by < 0) != nil
    }

    // MARK: 按下去做什么

    func padSend(_ action: CWAction) {
        guard padTakes(action) else { return }
        let turn = padTurn
        switch action {
        case .power,.off,.shift,.page(.home),.page(.settings): perform(action); return
        default: break
        }
        if turn == .line { perform(action); return }
        if panel.shift { panel.shift = false }
        switch turn {
        case .menu: menuKey(action)
        case .form: perform(action)
        case .paused:
            if action == .key(.equals) { if !busy, let pause = panel.solverPause { run(continuing:pause) } }
            else { back() }
        case .result:
            switch action {
            case .key(.equals) where rolls: run(inPlace:true)
            case .key(.up),.pageBy(-1): stepReplay(-1)
            case .key(.down),.pageBy(1): stepReplay(1)
            case .key(.left): editReplay(atStart:false)
            case .key(.right): editReplay(atStart:true)
            case .key(.flip),.page(.format),.approximate: turnReport()
            default: back()
            }
        case .factor:
            switch action {
            case .key(.digit(let n)): factorKey(String(n))
            case .key(.back): factorKey("⌫")
            case .key(.clear): factorKey("AC")
            case .key(.equals),.ok: factorKey("EXE")
            default: back()
            }
        case .off,.line: break
        }
    }

    private func menuKey(_ action: CWAction) {
        if action == .key(.equals) { moveMenu(.ok) }
        else if action == .back { back() }
        else if action.steers { moveMenu(action); tapped() }
        else if action == .key(.clear) { closeMenu() }
        else if picks, let label = menuDigit(action) { _ = shortcut(label) }
        else {                                                           // 菜单开着按 sin：收起菜单，写进算式
            // 正在填一格的时候这几颗只回一句话，话写在算式那一屏，先回去才看得见
            if editing != nil, [.imaginary,.polar,.dms,.key(.flip),.page(.format)].contains(action) { go(.keys) }
            perform(action)
        }
    }
    /// AC 一下收掉整串菜单。从表单里点开的选项，收到表单为止，填了一半的数不丢。
    func closeMenu() {
        if panel.filling { while !panel.stack.isEmpty && !panel.isForm && panel.page != .result { back() } }      // 结果上点开的，收到结果为止
        else { go(.keys) }
    }
    private func menuDigit(_ action: CWAction) -> String? {
        switch action {
        case .key(.digit(let n)): String(n)
        case .key(.dot): "."
        case .key(.add): "+"
        case .key(.sub): "−"
        case .key(.minus) where panel.page == .memory: "−"
        case .key(.mul): "×"
        case .key(.div): "÷"
        default: nil
        }
    }

    // MARK: 外接键盘

    /// 大半照 hear 走。没有编号的菜单里敲数字就是要算数了。
    @discardableResult func padHear(_ k: CalcHardKey) -> Bool {
        if CalcPop.now.open { return hear(k) }
        switch (padTurn,k) {
        case (.line,.tab(let back)): press(back ? .left : .right)
        case (.menu,.tab(let back)): moveMenu(.key(back ? .up : .down))
        case (.result,.delete): back()
        case (.result,.pageUp): stepReplay(-1)
        case (.result,.pageDown): stepReplay(1)
        case (.menu,.text(let s)) where !panel.filling && writes(s) && !(picks && CWLayout.shortcuts.contains(menuText(s))): go(.keys); type(s)
        default: return hear(k)
        }
        return true
    }

    /// 菜单开着敲 sin、+、( 也是要写算式，小数点设成逗号的时候 ,5 也是。编号菜单里的数字和加减归编号
    private func writes(_ s: String) -> Bool { s.first.map { $0.isLetter || $0.isNumber || "+-−*×/÷.,()^√π".contains($0) } ?? false }
}

extension CWAction {
    /// 只管走来走去的那几颗。
    var steers: Bool {
        switch self {
        case .ok,.pageBy,.key(.up),.key(.down),.key(.left),.key(.right),.key(.equals): true
        default: false
        }
    }
}
