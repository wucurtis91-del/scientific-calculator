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
    private var underForm: Bool { panel.stack.contains { if case .form = $0 { true } else { false } } }
    /// 二代键位按编号选菜单，变量页按数字直接改值。别的时候按数字就是要写算式。
    private var picks: Bool { prefs.second || panel.page == .memory && editing == nil }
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
            if case .page = action { return !underForm }
            if picks, let label = menuDigit(action) { return answers(label) }
            // 这几颗改的是菜单后面那一行，看不见，先收了菜单再按
            if [.key(.back),.insert,.boundary(false),.boundary(true),.equality,.approximate].contains(action) { return false }
            return !underForm
        case .form:
            switch action {
            case .back,.ok,.boundary,.approximate,.key(.equals): return true
            case .key(.up): return panel.supportsReplay ? panel.canGoEarlier : climbs
            case .key(.down): return panel.supportsReplay ? panel.canGoLater : climbs
            case .page(let page): return shelf(page) != nil
            default: return padToken(action) != nil
            }
        case .result:
            switch action {
            case .back,.ok,.key(.equals),.key(.clear): return true
            case .key(.up),.pageBy(-1): return panel.canGoEarlier
            case .key(.down),.pageBy(1): return panel.canGoLater
            case .key(.left),.key(.right): return panel.supportsReplay
            default: return false
            }
        case .factor:
            if case .key(.digit) = action { return true }
            return [.back,.ok,.key(.back),.key(.clear),.key(.equals)].contains(action)
        }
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
        case .form: formKey(action)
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
        if underForm { while !panel.stack.isEmpty && !panel.isForm && panel.page != .result { back() } }      // 结果上点开的，收到结果为止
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

    private func formKey(_ action: CWAction) {
        switch action {
        case .back: back()
        case .key(.equals),.approximate: keyboardKey("计算")
        case .ok: if hops { nextCell() } else { keyboardKey("计算") }        // 只有一格，没有下一格可去
        case .key(.up): if panel.supportsReplay { stepReplay(-1) } else { stepRow(-1) }
        case .key(.down): if panel.supportsReplay { stepReplay(1) } else { stepRow(1) }
        case .boundary(let after):
            let form = panel.form
            guard form.fields.indices.contains(form.selected) else { return }
            panel.form.offset = after ? form.content(form.fields[form.selected]).count : 0
            panel.form.replace = false; panel.form.grid?.full = nil; tapped()
        case .page(let page): if let bank = shelf(page) { panel.bank = panel.bank == bank ? 0 : bank; tapped() }
        default: if let label = padToken(action) { padType(label) }
        }
    }
    func nextCell(_ by: Int = 1) {
        if panel.form.tool == .sheet {
            try? panel.form.confirmCell(env:SciEnvironment(angle:c.angle,memory:c.memory,ans:c.ans))
        }
        keyboardKey(by < 0 ? "上一格" : "下一格")
    }
    /// 有没有别的格子可去。只有一格的时候重新选中它，接着敲的数会把写好的盖掉
    private var hops: Bool { panel.form.grid != nil || panel.form.fields.count > 1 }
    /// 有没有别的行可去。只有一行的表单，上下键淡着
    private var climbs: Bool { panel.form.grid != nil || panel.form.groups.count > 1 || panel.form.groups.contains { $0.fields.count > $0.columns } }
    /// 上下走一整行，列不变。一组走到头进下一组，整张表走到头就停。一行行填的数据到底了，添一行
    func stepRow(_ by: Int) {
        let form = panel.form, groups = form.groups
        guard !form.fields.isEmpty else { return }
        stop(); tapped(); panel.error = nil; stored = ""
        var start = 0
        for (i,group) in groups.enumerated() {
            let n = group.fields.count
            guard form.selected < start+n else { start += n; continue }
            let col = (form.selected-start)%group.columns, next = form.selected-start + by*group.columns
            if (0..<n).contains(next) { panel.form.focus(start+next) }
            else if form.grid != nil {
                if by > 0 { do { try panel.form.extend(column:col) } catch { panel.error = Self.message(error) } }
            } else if by > 0 {
                if i+1 < groups.count { panel.form.focus(start+n+min(col,groups[i+1].columns-1,groups[i+1].fields.count-1)) }
            } else if i > 0 {
                let above = groups[i-1], row = (above.fields.count-1)/above.columns*above.columns
                panel.form.focus(start-above.fields.count+min(row+min(col,above.columns-1),above.fields.count-1))
            }
            return
        }
    }

    // MARK: 外接键盘

    /// 大半照 hear 走。iPad 上格子是一整片，上下键走一行，Tab 走一格；没有编号的菜单里敲数字就是要算数了。
    @discardableResult func padHear(_ k: CalcHardKey) -> Bool {
        if CalcPop.now.open { return hear(k) }
        switch (padTurn,k) {
        case (.form,.up): padSend(.key(.up))
        case (.form,.down): padSend(.key(.down))
        case (.form,.tab(let back)): nextCell(back ? -1 : 1)
        case (.line,.tab(let back)): press(back ? .left : .right)
        case (.menu,.tab(let back)): moveMenu(.key(back ? .up : .down))
        case (.result,.delete): back()
        case (.result,.pageUp): stepReplay(-1)
        case (.result,.pageDown): stepReplay(1)
        case (.menu,.text(let s)) where !underForm && writes(s) && !(picks && CWLayout.shortcuts.contains(CWLayout.normalized(s))): go(.keys); type(s)
        default: return hear(k)
        }
        return true
    }

    /// 菜单开着敲 sin、+、( 也是要写算式，小数点设成逗号的时候 ,5 也是。编号菜单里的数字和加减归编号
    private func writes(_ s: String) -> Bool { s.first.map { $0.isLetter || $0.isNumber || "+-−*×/÷.,()^√π".contains($0) } ?? false }

    // MARK: 表单里这颗键写什么字

    /// 表单里的格子收文字。键上印的是什么，格子里就写什么。写不进去的键返回 nil，跟着淡下去。
    func padToken(_ action: CWAction) -> String? {
        let form = panel.form, tool = form.tool
        let linear = form.fields.indices.contains(form.selected) && form.fields[form.selected].id == "linearExpression"
        switch action {
        case .imaginary: return complexField ? "i" : nil
        case .polar: return complexField ? "∠" : nil
        case .equality: return writesEquals ? "=" : nil
        case .key(let key):
            switch key {
            case .digit(let n): return String(n)
            case .dot: return "."
            case .minus: return "(−)"
            case .add: return "+"
            case .sub: return "−"
            case .mul: return "×"
            case .div,.frac: return "÷"
            case .open: return "("
            case .close: return ")"
            case .comma: return ","
            case .back: return "⌫"
            case .clear: return "AC"
            case .left: return "◀"
            case .right: return "▶"
            case .ans: return "Ans"                                      // MatAns、VctAns 在底下那一排，这颗键写的是印着的字
            case .variable(let name):
                // 十六进制里 A 到 F 是数位，别的进制里写成 [A] 才是变量。
                if tool == .base, "ABCDEF".contains(name) { return form.choice("radix") == 1 ? name : "["+name+"]" }
                return name
            default: break
            }
            if tool == .base { return nil }                              // 进制只收整数和逻辑运算
            switch key {
            case .square: return "x²"
            case .power: return "xⁿ"
            case .reciprocal: return "^(−1)"
            case .root: return "√"
            case .pi: return "π"
            case .e: return "e"
            case .scientific: return "×10ˣ"
            case .percent: return "%"
            case .factorial: return "!"
            case .call(.sin): return "sin"
            case .call(.cos): return "cos"
            case .call(.tan): return "tan"
            case .call(.asin): return "sin⁻¹"
            case .call(.acos): return "cos⁻¹"
            case .call(.atan): return "tan⁻¹"
            case .call(.ln): return "ln"
            case .call(.log),.template(.log): return "log"
            case .nPr where !complexField && !linear: return " npr "
            case .nCr where !complexField && !linear: return " ncr "
            default: return nil
            }
        default: return nil
        }
    }
    private var complexField: Bool {
        let form = panel.form
        return form.tool == .complex || form.tool == .polynomial && form.choice("verify") == 1 && form.selected >= 3
    }
    /// 填表时「函数」「变量」两颗键不离开表单，只把底下那一排换成函数或字母，再按一下换回来。
    private func shelf(_ page: SciPage) -> Int? {
        switch page {
        case .cw(.functions) where panel.form.tool != .base: 1
        case .memory: 2
        default: nil
        }
    }
    /// 键盘上没有、这个模式又常用的字，摆在表单底下一排。
    var padExtras: [String] {
        let form = panel.form
        let letters = ["A","B","C","D","E","F"]
        let hex = form.tool == .base && form.choice("radix") == 1
        if panel.bank == 2 { return (hex ? [] : letters)+(form.tool == .base ? letters.map { "["+$0+"]" } : [])+["x","y","z"] }
        if panel.bank == 1 { return ["abs","exp","f","g","!","%"]+(complexField ? ["conj","arg","Re","Im"] : []) }
        let id = form.fields.indices.contains(form.selected) ? form.fields[form.selected].id : ""
        switch form.tool {
        case .sheet: return ["A","B","C","D","E","=",":","$","Sum","Mean","Min","Max","填充"]
        case .complex: return ["i","∠","conj","arg","Re","Im","abs"] + (form.choice("verify") == 1 ? ["=","≠","<","≤",">","≥"] : [])
        case .polynomial where complexField: return ["i","∠"]
        case .base:
            let words = ["and","or","xor","xnor","not","neg"]
            return (hex ? letters : [])+words+["d","h","b","o"]          // 十进制里写 h1F，数位在「变量」那一排
        case .matrix where id == "linearExpression": return form.linearNames+["Det","Trn","Identity","Ref","Rref","abs"]
        case .vector where id == "linearExpression": return form.linearNames+["·","UnitV","Angle","abs"]
        case .stats where id == "statExpression" && form.choice("count") == 0: return SciNormal.keys+[","]
        case .stats,.regression,.binomialPD,.binomialCD,.poissonPD,.poissonCD: return form.grid == nil ? [","] : []
        case .solver: return ["=","f","g","abs"]
        case .table,.define,.derivative,.integral,.sigma,.product: return form.grid == nil ? ["x","f","g","abs"] : []
        default: return []
        }
    }
    func padType(_ label: String) {
        let form = panel.form
        if form.tool == .stats, form.fields.indices.contains(form.selected), form.fields[form.selected].id == "statExpression", SciNormal.keys.contains(label) {
            stop(); tapped(); panel.error = nil; stored = ""
            panel.form.insertStatistic(label)
            return
        }
        keyboardKey(["Det","Trn","Identity","Ref","Rref","UnitV","Angle"].contains(label) ? label+"(" : label)
    }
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
