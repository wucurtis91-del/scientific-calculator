import SwiftUI

/// 在定义函数或填表时临时借用按键。整行提交，取消时原样退回到原来的光标和计算记录。
struct CWField {
    let title: String
    let function: CalcCall?
    let variable: String?
    let prior: Calculator
    let panel: SciPanel
    let undo: Calculator?
    let position: [SciPage:Int]
    let engineering: Int
    let exact: Bool
}

@MainActor extension CalcDesk {
    var fieldSupported: Bool {
        let form = panel.form
        guard panel.isForm, form.fields.indices.contains(form.selected) else { return false }
        let selected = form.fields[form.selected]
        if form.tool == .sheet || form.tool == .complex || form.tool == .base { return false }
        if selected.id == "linearExpression" || selected.id == "statExpression" { return false }
        if form.tool == .solver && form.selected == 0 { return false }
        if form.grid == nil && [.stats,.regression,.binomialCD,.binomialPD,.poissonCD,.poissonPD].contains(form.tool),
           form.selected == 0 { return false }
        if form.tool == .table, form.choice("series") != 0, form.selected >= 2 { return false }
        return true
    }

    func editExpression(function: CalcCall? = nil, variable: String? = nil) {
        guard editing == nil else { return }
        stop()
        var original = panel
        let label: String, row: CalcRow
        if let name = variable {
            guard CalcMemory.names.contains(name) else { return }
            if original.page == .cw(.variable(name)) { original.back() }
            label = name
            row = []
        } else if let key = function {
            label = key.rawValue+"(x)"
            row = c.memory.functions[key] ?? []
            original.basic()
        } else {
            guard fieldSupported else { return }
            let form = panel.form, field = form.fields[form.selected]
            label = field.name
            let text = form.content(field).trimmingCharacters(in:.whitespaces)
            if text.isEmpty { row = [] }
            else {
                do { row = try Calculator.parse(text,angle:c.angle) }
                catch { panel.error = Self.message(error); return }
            }
        }
        editing = CWField(title:label,function:function,variable:variable,prior:c,panel:original,undo:undo,position:focus,
                          engineering:engShift,exact:forceExact)
        var scratch = Calculator()
        scratch.cw = true; scratch.setAngle(c.angle); scratch.memory = c.memory
        if let ans = c.ans { scratch.remember(ans) }
        if !row.isEmpty { scratch.recall(.init(row:row,value:.init(.zero))) }
        panel = SciPanel.keepingDisplay(panel)
        c = scratch; undo = nil; freshLine(); applySettings(); tapped()
    }

    private func restore(_ saved: CWField) {
        stop()
        editing = nil
        c = saved.prior; panel = saved.panel; undo = saved.undo; focus = saved.position
        engShift = saved.engineering; forceExact = saved.exact
        panel.shift = false; applySettings(); tapped()
    }

    func cancelField() {
        if let saved = editing { restore(saved) }
    }
    func saveField() {
        guard let saved = editing else { return }
        do {
            let row = try c.fieldRow()
            if let name = saved.variable {
                let v = try Calc.value(row,angle:c.angle,ans:c.ans,memory:c.memory)
                let value = try c.memory.checked(v)
                restore(saved)
                store(value,in:name)
            } else if let key = saved.function {
                var memory = saved.prior.memory
                try memory.define(key,as:row)
                restore(saved)
                c.memory = memory
                panel.updateDefinitions(memory)
            } else {
                let raw = try row.formulaText()
                if !row.isEmpty {
                    try Calc.checkSyntax(row)
                    try Calc.checkSyntax(Calculator.parse(raw,angle:c.angle))
                }
                restore(saved)
                panel.form.edit("AC")
                if !raw.isEmpty { panel.form.insert(raw) }
                panel.error = nil
            }
        } catch { c.explain(error); tapped() }
    }

    func fieldOptions(_ choices: [CWOption]) -> [CWOption] {
        guard let field = editing else { return choices }
        if panel.page == .cw(.functions) {
            return choices.filter {
                if case .key(.call(let f)) = $0.action { return f != field.function }
                return false
            }
        }
        if panel.page == .cw(.tools) { return choices.filter { $0.action == .undo } }
        return choices.compactMap { choice in
            switch choice.action {
            case .page(.cw(.variable(let name))):
                return CWOption(name,.load(name),choice.detail)
            case .page(.form(let tool)):
                let f: CalcCall? = switch tool {
                case .integral: .integral
                case .derivative: .diff
                case .sigma: .sigma
                case .product: .product
                default: nil
                }
                return f.map { CWOption(choice.name,.key(.template($0)),choice.detail) }
            case .page(.format),.page(.cw(.expressions)),.page(.cw(.conversions)),
                 .page(.cw(.verify)),.assign,.define,.simple,.dms,.verify,
                 .key(.template(.pol)),.key(.template(.rec)): return nil
            case .key(.cw(.angle)),.key(.cw(.engineering)),.key(.cw(.random)): return choice
            case .key(.cw): return nil
            default: return choice
            }
        }
    }
    /// true 表示这次操作只影响当前字段。
    func inField(_ action: CWAction) -> Bool {
        guard editing != nil else { return false }
        switch action {
        case .back:
            if panel.page == .keys { cancelField() } else { back() }
        case .key(.equals),.approximate: saveField()
        case .page(.home): cancelField(); go(.home)
        case .page(.settings): cancelField(); go(.settings)
        case .power,.off: cancelField(); return false
        case .page(.format),.key(.flip):
            panel.shift = false
            c.explain(CalcWoe(say:"正在编辑，按 EXE 保存，按返回取消。"))
        case .dms: panel.shift = false; press(.cw(.dms))
        case .imaginary,.polar,.equality: panel.shift = false; c.explain(CalcWoe(say:"请检查符号位置。"))
        default: return false
        }
        return true
    }
}
