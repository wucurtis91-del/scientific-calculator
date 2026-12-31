import SwiftUI

/// 数据表的工具固定在滚动区域外，浏览长列表时仍可在当前行插入、删除或排序。
struct SciModeActions: View {
    let desk: CalcDesk, u: CGFloat
    private var form: SciForm { desk.panel.form }
    private var env: SciEnvironment { .init(angle:desk.c.angle,memory:desk.c.memory,ans:desk.c.ans) }

    @ViewBuilder var body: some View {
        if form.tool == .sheet { sheet }
        else if form.grid != nil { controls { grid } }
        else if !form.dataColumns.isEmpty || form.tool == .table {
            controls { list }
        } else if (form.tool == .matrix || form.tool == .vector) && form.layout.choices.count > 1 {
            controls { registers }
        } else if form.tool == .complex && form.choice("verify") == 1, let rhs = form.rightHandSide {
            controls {
                action("沿用右式") { draft in
                    draft.focus(0); draft.insert(rhs)
                }
            }
        }
    }

    private func perform(_ change: (inout SciForm) throws -> Void) {
        desk.settle(); desk.stop(); desk.tapped(); desk.panel.error = nil; desk.stored = ""
        var copy = form
        do {
            try change(&copy)
            desk.panel.form = copy; desk.pen = desk.writing
        } catch { desk.panel.error = CalcDesk.message(error) }
    }

    private func controls<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing:4*u,content:content)
            .font(Ink.font(13*u,nil,.medium)).foregroundStyle(Ink.pen)
            .lineLimit(1).minimumScaleFactor(0.72)
    }

    private func label(_ name: String, menu: Bool = false) -> some View {
        HStack(spacing:3*u) {
            Text(desk.tr(name))
            if menu { Image(systemName:"chevron.down").font(Ink.font(10*u,nil,.medium)) }
        }.padding(.horizontal,3*u).frame(maxWidth:.infinity,minHeight:34*u)
            .background(Ink.chip,in:.capsule).contentShape(.rect)
    }

    private func action(_ name: String, _ change: @escaping (inout SciForm) throws -> Void) -> some View {
        Button { perform(change) } label: { label(name) }
            .buttonStyle(.plain).firstClick().accessibilityLabel(desk.tr(name))
    }

    private func menu(_ name: String, on: Int? = nil, items: @escaping () -> [CalcPop.Row]) -> some View {
        CalcPopKey(rows:items,on:on) { label(name,menu:true) }.accessibilityLabel(desk.tr(name))
    }

    private func item(_ name: String, _ change: @escaping (inout SciForm) throws -> Void) -> CalcPop.Row {
        .init(desk.tr(name)) { perform(change) }
    }

    @ViewBuilder private var list: some View {
        action("逐行编辑") { draft in
            if draft.tool == .table && draft.choice("series") == 0,
               let i = draft.layout.choices.firstIndex(where:{ $0.id == "series" }) {
                let xs = try draft.tableResult(env).tableInputs
                draft.changed()
                draft.choose(i,1)
                draft.entries["tableX"] = xs
            }
            try draft.openGrid()
        }
        if form.choice("additional") == 1 {
            menu("插入统计量") {
                form.statisticSymbols.map { symbol in .init(desk.tr(symbol)) { desk.write(form.statistic(symbol),into:"statExpression") } }
            }
        }
        if form.tool == .table && form.choice("verify") == 1 {
            action("清除预计值") { $0.clearGuesses() }
        }
    }

    @ViewBuilder private var grid: some View {
        action("返回") { $0.closeGrid() }
        action("加行") { try $0.insertRow(atEnd:true) }
        action("插行") { try $0.insertRow(atEnd:false) }
        action("删行") { $0.removeRow() }
        menu(form.tool == .table ? "编辑" : "排序") {
            (form.tool == .table ? [
                item("上行 x ＋ 步长") { try $0.stepTable(negative:false,env:env) },
                item("上行 x − 步长") { try $0.stepTable(negative:true,env:env) }
            ] + (form.choice("verify") == 1 ? [item("清除预计值") { $0.clearGuesses() }] : []) : []) + [
                item("按当前列升序") { try $0.sortColumn(descending:false,env:env) },
                item("按当前列降序") { try $0.sortColumn(descending:true,env:env) },
                item("删除全部行") { $0.clearRows() }
            ]
        }
    }

    @ViewBuilder private var registers: some View {
        let slots = form.linearNames
        let active = slots[form.choice("A")], previous = slots[4]
        menu("复制变量") {
            slots.dropLast().filter { $0 != active }.map { target in
                item(active+" → "+target) { try $0.copyRegister(active,to:target,env:env,history:desk.panel.history) }
            } + (active == previous ? [] : slots.dropLast().map { target in
                item(previous+" → "+target) { try $0.copyRegister(previous,to:target,env:env,history:desk.panel.history) }
            })
        }
        if form.fields.contains(where:{ $0.id == "linearExpression" }) {
            menu("插入变量") {
                slots.map { key in
                    .init(desk.tr(key)) { desk.write(.init(key,[.word(key)]),into:"linearExpression") }
                }
            }
        }
    }

    @State private var remaining = SciSheet.capacity
    @State private var sizeWarning: String?
    private var sheet: some View {
        VStack(alignment:.leading,spacing:3*u) {
            controls {
                if let selection = form.sheetTools.selection {
                    Text(desk.tr(selection == .reference ? "点选要引用的格子" : "点选填充范围的右下角"))
                        .layoutPriority(1).padding(.horizontal,5*u)
                    action("取消") { $0.sheetTools.selection = nil }
                } else {
                    menu("编辑") {
                        [item("复制") { try $0.copyCell(cut:false,env:env) },
                         item("剪切") { try $0.copyCell(cut:true,env:env) }]
                        + (form.sheetTools.clipboard == nil ? [] : [item("粘贴") { try $0.pasteCell() }])
                        + [item("填充公式") { $0.sheetTools.selection = .fill },
                           item("填充值") { $0.sheetTools.selection = .constant },
                           item("往下填满") { try $0.fillColumn(env:env) },
                           item("清空本格") { $0.edit("AC") }]
                    }
                    action("引用") { $0.sheetTools.selection = .reference }
                    action(form.sheetTools.showValues ? "看公式" : "看数值") { $0.sheetTools.showValues.toggle() }
                    menu(form.sheetTools.automatic ? "自动" : "手动",on:form.sheetTools.automatic ? 0 : 1) {
                        [item("自动重算") { $0.sheetTools.automatic = true },
                         item("手动重算") { $0.sheetTools.automatic = false },
                         item("立即重算") { try $0.refreshSheet(env:env) }]
                    }
                }
            }
            if let message = sizeWarning ?? form.sheetTools.previewError, desk.panel.error == nil {
                Text(desk.tr(message)).foregroundStyle(Ink.red).font(Ink.font(12*u)).lineLimit(2)
            } else if sizeWarning == nil {
                Text(desk.tr("剩余 \(remaining) 字节")).font(Ink.font(12*u))
                    .monospacedDigit().foregroundStyle(Ink.grey).padding(.horizontal,5*u)
            }
        }.task(id:form.entries) {
            do { remaining = try SciSheet.remainingBytes(form.entries); sizeWarning = nil } catch { sizeWarning = CalcDesk.message(error) }
        }
    }
}

/// 表格自动重算，挂在填写页上。上面那排操作跟着窗口换地方的时候不重来，带随机数的格子不跟着变
struct SciSheetWatch: View {
    let desk: CalcDesk
    private var form: SciForm { desk.panel.form }
    private var env: SciEnvironment { .init(angle:desk.c.angle,memory:desk.c.memory,ans:desk.c.ans) }
    var body: some View {
        Color.clear.allowsHitTesting(false).accessibilityHidden(true).task(id:previewKey) { await preview() }
            .onChange(of:form.selected) { previous,_ in
                // 外接键盘的 Tab 和上下箭头也会提交前一个单元格。
                let snapshot = env
                try? desk.panel.form.confirmCell(at:previous,env:snapshot)
            }
    }

    @MainActor private static var done: PreviewKey?                      // 露着的数是照哪一份算的
    private struct PreviewKey: Equatable {
        let cells: [String:String], automatic: Bool, angle: CalcAngle
        let variables: [String:CalcValue], functions: [CalcCall:CalcRow], ans: CalcValue?
        let complexValues: [String:CalcComplex], complexAns: CalcComplex?
    }
    private var previewKey: PreviewKey {
        PreviewKey(cells:form.entries,automatic:form.sheetTools.automatic,angle:desk.c.angle,
                   variables:desk.c.memory.values,functions:desk.c.memory.functions,ans:desk.c.ans,
                   complexValues:desk.c.memory.complexValues,complexAns:desk.c.complexAns)
    }

    private func preview() async {
        let key = previewKey
        guard (try? SciSheet.remainingBytes(key.cells)) != nil else {
            if key.automatic { desk.panel.form.sheetTools.hide() }
            return
        }
        // 手机转屏整页重摆，字和变量都没动过的不重算，带随机数的格子不跟着变
        guard key.automatic, Self.done != key || !form.sheetTools.current(key.cells) else { return }
        do {
            try await Task.sleep(for:.milliseconds(160))
            let start = env, snapshot = SciSheet(key.cells,start)
            let task = Task.detached(priority:.userInitiated) { try CalcRoom.deep { try snapshot.values() } }
            let values = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            guard !Task.isCancelled, key == previewKey, form.tool == .sheet else { return }
            desk.panel.form.sheetTools.show(values,of:key.cells,start); Self.done = key
        } catch {
            guard !Task.isCancelled, key == previewKey, form.tool == .sheet else { return }
            desk.panel.form.sheetTools.hide()
            desk.panel.form.sheetTools.previewError = CalcDesk.message(error)
        }
    }
}
