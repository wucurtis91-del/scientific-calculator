import SwiftUI

// 专项的填写页跟普通计算用同一副键盘。每颗键在填写页里做什么都在这个文件；
// 正在写的那一格是 SciPen，按一下就把文本写回表单，各个工具照旧读文本。

/// 粘一整片之前、之后的样子。后来又改过，就不能整片撤了
struct SciPaste {
    let other: SciForm, now: SciForm
    func still(_ form: SciForm) -> Bool { form.tool == now.tool && form.picks == now.picks && form.entries == now.entries && form.grid?.contents == now.grid?.contents && form.grid?.edition == now.grid?.edition }
}

@MainActor extension CalcDesk {
    /// 选中的那一格。表单的字在别处改过（示例、翻看旧算式），就从文本重新读
    var writing: SciPen {
        var p = panel.form.pen(c.angle,scientific:c.scientificKey,after:pen)
        p.turn(c.angle,scientific:c.scientificKey)
        if p.overwrite, !prefs.io.linear { p.overwrite = false }
        return p
    }
    var inserting: Bool { panel.isForm ? pen?.inserting == true || pen?.overwrite == true : c.inserting || c.overwrite }
    private var sheetEnvironment: SciEnvironment { .init(angle:c.angle,memory:c.memory,ans:c.ans) }

    private func touched() { stop(); panel.error = nil; stored = ""; tapped() }
    private func refuse(_ say: String) { touched(); panel.error = say }
    /// fresh：刚选中这一格，还没动过
    private func pencil(cleared: Bool = false,_ change: (inout SciPen,_ fresh: Bool) -> Void) {
        var p = writing
        if panel.form.grid?.full != nil { panel.form.grid?.full = nil }
        panel.form.write(with:&p,cleared:cleared,change)
        let say = p.say
        if say != nil { p.acknowledge() }
        pen = p
        panel.error = say
    }
    /// 从菜单里选了一样，回到填写页再写进去
    private func returnToForm() {
        guard panel.filling, !panel.isForm else { return }
        menuDirection = -1
        while !panel.isForm { panel.back() }
    }

    func write(_ k: CalcKey) {
        guard !sleeping else { return }
        if let pause = panel.solverPause {
            if k == .equals { if !busy { run(continuing:pause) }; return }
            if k == .clear { back(); return }
        }
        switch k {
        case .left,.right,.up,.down: touched(); step(k)
        case .equals: enter()
        case .angle: change(c.rad ? .degree : .radian)
        case .flip: refuse("算出结果后再选格式。")
        case .clear: touched(); pencil(cleared:true) { p,_ in p.clear() }
        case .back: touched(); pencil { p,_ in p.press(.back) }
        default:
            if let why = panel.form.grid?.full ?? writing.refusal(k) { refuse(why); return }
            touched()
            pencil { p,fresh in p.press(k,over:fresh && !k.continues) }
        }
    }
    /// id：菜单里的统计量、矩阵只能写进算式那一格，光标在别处就先过去
    func write(_ mark: SciMark, into id: String? = nil) {
        guard panel.isForm else { return }
        if let why = panel.form.grid?.full { refuse(why); return }
        touched()
        if let id, panel.form.active?.id != id, let i = panel.form.fields.firstIndex(where:{ $0.id == id }) { land(i) }
        pencil { p,fresh in p.press(mark.keys,over:fresh && !mark.after && mark.keys.first?.continues != true) }
    }
    func write(_ v: CalcValue) {
        if let why = panel.form.grid?.full { refuse(why); return }
        touched(); pencil { p,fresh in p.take(v,over:fresh) }
    }
    /// 外接键盘敲的字
    func write(typed s: String) {
        guard let first = s.first else { return }
        if s.count > 1, s.contains(where:\.isWhitespace) { write(pasted:s); return }      // 一整串一起来的，1 2/3 这种空格有意思，照粘的读
        let p = writing, s = prefs.comma && s == "," && !p.calc.listing ? "." : s          // 小数点设成逗号的，格子里敲的逗号就是小数点
        if s == "=", !p.tongue.relations.contains("=") { enter(); return }
        if let why = panel.form.grid?.full ?? (s == "," || s == "，" ? p.refusal(.comma) : nil) { refuse(why); return }
        touched()
        pencil { p,fresh in p.type(s,over:fresh && !"*/^!%+×÷,，= ".contains(first)) }
    }
    func write(pasted s: String) {
        if let why = panel.form.grid?.full { refuse(why); return }
        touched(); pencil { p,fresh in p.paste(s,over:fresh) }
    }
    /// 敲了一半的字在离开这一格之前收好
    func settle() {
        guard panel.isForm, let p = pen, !p.calc.pending.isEmpty, p.tool == panel.form.tool, p.field == panel.form.active?.id else { return }
        pencil { p,_ in p.settle() }
    }
    var canUndoWriting: Bool { pasted?.still(panel.form) == true || writing.canUndo }
    func undoWriting() {
        touched()
        // 刚粘了一整片：一次全撤回来，再撤一次又回去
        if let step = pasted, step.still(panel.form) {
            pasted = .init(other:panel.form,now:step.other); panel.form = step.other; pen = writing; return
        }
        pencil { p,_ in p.undo() }
    }
    func placePen(_ s: CalcSpot) { touched(); if panel.shift { panel.shift = false }; pencil { p,_ in p.place(s) } }

    /// 去另一格。表格里没写等号的是固定下来的数，按键走开跟手点开一样，走之前先算好
    private func land(_ i: Int) {
        settle()
        if panel.form.tool == .sheet, i != panel.form.selected { try? panel.form.confirmCell(env:sheetEnvironment) }
        panel.form.focus(i); pen = writing
    }
    /// 这一格能不能存进变量。敲了一半的也算
    func canStore(_ i: Int) -> Bool { panel.form.canStoreCell(at:i,typing:i == panel.form.selected && !writing.calc.pending.isEmpty) }
    /// 点了一格，光标落在点的那一处。表格里正在选引用、选填充范围的，点的是终点
    func pick(_ i: Int, at spot: CalcSpot? = nil) {
        touched(); if panel.shift { panel.shift = false }
        func put() { pencil { p,_ in if let spot { p.place(spot) } } }
        let choosing = panel.form.sheetTools.selection != nil
        if i == panel.form.selected, !choosing { put(); return }         // 选中了再点一下，接着原来的写
        touchedCell = i
        // 空格子没有哪里可挑；带着字的，点了哪里就从哪里接着写
        defer { if !choosing, spot != nil, panel.form.selected == i, !writing.row.isEmpty { put() } }
        guard panel.form.tool == .sheet else { land(i); return }
        settle()
        do {
            if panel.form.sheetTools.selection == .reference {
                var p = writing
                try panel.form.refer(to:panel.form.fields[i].id,with:&p); pen = p
            } else { try panel.form.selectCell(i,env:sheetEnvironment); pen = writing }
        } catch { panel.error = Self.message(error) }
    }
    /// 方向键先在分数、根号里走，走到头了去旁边那一格
    private func step(_ k: CalcKey) {
        let form = panel.form, p = writing
        switch k {
        case .up,.down:
            if !form.replace, let s = verticalSpot(p.calc.line,up:k == .up) { pencil { p,_ in p.place(s) } }
            else if let i = form.neighbour(0,k == .up ? -1 : 1) { land(i) }
            else if k == .down, form.grid != nil { descend() }
            else if panel.supportsReplay { stepReplay(k == .up ? -1 : 1) }
        default:
            let back = k == .left
            if form.replace || (back ? p.atStart : p.atEnd), let i = form.neighbour(back ? -1 : 1,0) { land(i) }
            else if back ? !p.atStart : !p.atEnd { pencil { p,_ in p.press(k) } }
            else { pencil { _,_ in } }
        }
    }
    private func descend() {
        settle()
        do { try panel.form.descend() } catch { panel.error = Self.message(error) }
        pen = writing
    }
    /// EXE：表格里写完一格往下走；别的工具，后面还有空着的就去那一格，填齐了就算
    func enter() {
        if let pause = panel.solverPause { if !busy { run(continuing:pause) }; return }
        settle()
        if !panel.form.replace {
            if panel.form.tool == .sheet, let i = panel.form.neighbour(0,1) { touched(); land(i); return }
            if panel.form.grid != nil { touched(); descend(); return }
            if panel.form.grid == nil, panel.form.tool != .sheet, let i = panel.form.nextBlank { touched(); land(i); return }
        }
        run()
    }
    /// Tab、OK：按顺序走。数据表走到底添一行
    func advance(_ by: Int = 1) {
        touched(); settle()
        if panel.form.tool == .sheet { try? panel.form.confirmCell(env:sheetEnvironment) }
        do { try panel.form.hop(by) } catch { panel.error = Self.message(error) }
        pen = writing
    }
    func toggleExample() { touched(); panel.form.toggleExample(); pen = writing }

    /// 填写页，还有从它打开的菜单里，每颗键做什么。true：这里收下了
    func inForm(_ action: CWAction) -> Bool {
        guard panel.filling, panel.page != .result else { return false }
        func insert(_ k: CalcKey) { returnToForm(); write(k) }
        switch action {
        case .key(let k): insert(k)
        case .imaginary: insert(.word("i"))
        case .polar: insert(.word("∠"))
        case .equality: insert(.cw(.relation(.equal)))
        case .dms: insert(.cw(.dms))
        case .load(let name): insert(.variable(name))
        case .constant(let i,let j):
            returnToForm()
            if let v = try? CalcValue.scalar(SciConstant.groups[i].1[j].value(second:prefs.second)) { write(v) }
        case .undo: returnToForm(); undoWriting()
        case .boundary(let after): touched(); pencil { p,_ in p.boundary(after:after) }
        case .insert:
            let over = prefs.io.linear                                   // 跟主屏一样：一行写的切成一直改写，立体写的只包后面那一个
            touched(); pencil { p,_ in if over { p.overwrite.toggle() } else { p.inserting.toggle() } }
        case .ok:
            if !writing.spot.path.isEmpty { write(.right) }
            else if panel.form.fields.count == 1, panel.form.grid == nil { enter() }      // 只有一格，没有下一格可去，OK 就是算
            else { advance() }
        case .pageBy(let by): touched(); for _ in 0..<3 { if let i = panel.form.neighbour(0,by) { land(i) } }
        case .approximate: settle(); run()
        case .page(.format): refuse("算出结果后再选格式。")
        case .back:
            if inserting, panel.isForm { touched(); pencil { p,_ in p.inserting = false; p.overwrite = false } } else { back() }
        case .simple,.verify,.manual,.assign,.define: break
        default: return false
        }
        return true
    }
}
