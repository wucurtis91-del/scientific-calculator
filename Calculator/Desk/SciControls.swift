import SwiftUI

@MainActor extension CalcDesk {
    var output: String? {
        c.now?.rendered(style:panel.format,options:rendering,digits:panel.digits,shift:engShift)
    }
    func stop() {
        panel.solverPause = nil
        generation += 1
        operation?.cancel(); operation = nil
        calculation?.cancel(); calculation = nil; busy = false
        if let unit = turning { turning = nil; c.abandon(unit); keepAngle() }
    }
    func go(_ page: SciPage) {
        stop(); tapped(); browse = nil; stored = ""
        menuDirection = page == .home || page == .keys ? 0 : 1
        if page == .cw(.factor) { factor = "" }
        if editing != nil && page == .home { cancelField() }
        if page == .home { c.clearHistory(); undo = nil }
        if case .form = page { c.setVerification(false) }
        panel.open(page,calc:c)
        if case .form = page { panel.form.setPolar(prefs.polar) }
        if page != .home { focus[page] = currentOptions.firstIndex(where:{ $0.selected }) ?? 0 }
    }
    func stepReplay(_ by: Int) {
        guard by < 0 ? panel.canGoEarlier : panel.canGoLater else { return }
        stop(); tapped(); stored = ""
        menuDirection = by
        panel.stepReplay(by)
    }
    func editReplay(atStart: Bool) {
        guard panel.page == .result && panel.supportsReplay else { return }
        stop(); tapped(); stored = ""; menuDirection = -1
        panel.editReplay(atStart:atStart)
    }
    func back() {
        if panel.solverPause != nil { stop(); tapped(); return }
        if panel.page == .result && panel.supportsReplay { editReplay(atStart:false); return }
        stop(); tapped(); menuDirection = -1; panel.back(); stored = ""
    }
    func change(_ unit: CalcAngle) {
        guard editing == nil else { return }                             // 借用按键填一格的时候，单位跟着原来那台
        stop(); tapped(); retune(unit)
    }
    /// 亮着的答案按这个单位重算，长的求和、积分放到后台
    func retune(_ unit: CalcAngle) {
        if c.now != nil && c.needsAnalysis { evaluate { $0.setAngle(unit) }; turning = unit }
        else { c.setAngle(unit); keepAngle() }
    }
    func keepAngle() {
        CalcDesk.defaults?.set(c.rad,forKey:"calc.rad")
        CalcDesk.defaults?.set(c.angle == .gradian,forKey:"calc.grad")
    }
    func chooseDisplay(_ style: SciFormat, permanent: Bool) {
        if c.now?.flat == true { c.press(.flip) }
        if permanent {
            if style == .norm1 || style == .norm2 {
                prefs.norm2 = style == .norm2; panel.prefer(.standard)
            } else {
                if style == .standard { prefs.norm2 = false }
                panel.prefer(style)
            }
            forceExact = false; applySettings()
            CalcDesk.defaults?.set(panel.preferred.rawValue,forKey:"calc.output")
            CalcDesk.defaults?.set(panel.digits,forKey:"calc.places")
            back()
        } else {
            panel.format = style; go(.keys)
        }
    }
    func undoKey() {
        stop()
        if let prior = undo {
            let saved = c.memory, unit = c.angle
            undo = c; c = prior; c.memory = saved
            panel.basic(); freshLine(); applySettings()
            tapped(); c.relight()
            if c.angle != unit { retune(unit) }                      // 撤消的是算式，角度单位照现在的。单位没变就不重算：A+1→A 再算一遍，A 就多加一次
        } else if c.canUndo { c.undo(); panel.basic() }
        else { panel.error = "没有可撤消的输入。" }
    }
    func receive(_ number: CalcValue) {
        undo = c; panel.basic(); freshLine()
        let left = c.line.here.prefix(c.line.spot.at).last
        let unfinished = !c.line.spot.path.isEmpty || left?.op == true || left?.is(.open) == true
        if c.now == nil && unfinished { c.take(number) }
        else { c.accept(number) }
        tapped()
    }
    func register(_ name: String) {
        if panel.page != .result && c.now == nil && !c.line.empty {
            c.press(.equals)
            guard c.now != nil else { panel.error = c.say ?? "先算一个数，再把结果存进变量。"; return }
        }
        do {
            if panel.page == .result, let z = panel.report.complexValue {
                c.memory.store(z,in:name)
            } else { try c.storeAnswer(in:name) }
            stored = name + " = " + prefs.registerText(name,in:c.memory)
            panel.error = nil; tapped()
        } catch { panel.error = Self.message(error) }
    }
    func storeCell(at index: Int, in name: String) {
        stop(); stored = ""
        do {
            try panel.form.storeCell(at:index,in:name,calc:&c)
            stored = name + " = " + prefs.registerText(name,in:c.memory)
            panel.error = nil; tapped()
        } catch { panel.error = Self.message(error) }
    }
    func keyboardKey(_ key: String) {
        guard panel.isForm else { return }
        stop(); panel.error = nil; stored = ""; tapped()
        switch key {
        case "下一格": panel.form.advance()
        case "上一格": panel.form.advance(-1)
        case "计算": run()
        case "示例": panel.form.toggleExample(); panel.bank = 0
        case "函数": panel.bank = 1
        case "字母": panel.bank = 2
        case "数字": panel.bank = 0
        case "清除": panel.form.clearData()
        case "填充":
            do { try panel.form.fillColumn(env:.init(angle:c.angle,memory:c.memory,ans:c.ans)) }
            catch { panel.error = Self.message(error) }
        default:
            let edit = ["x²":"²","xⁿ":"^","√":"sqrt(","(−)":"−","×10ˣ":"E","sin⁻¹":"asin(","cos⁻¹":"acos(","tan⁻¹":"atan("]
            let group = ["sin","cos","tan","ln","log","abs","exp","f","g","conj","arg","Re","Im","Sum","Mean","Max","Min","not","neg"]
            let logic = ["or","and","xor","xnor"]
            let inserted = edit[key] ?? (group.contains(key) ? key+"(" : logic.contains(key) ? " "+key+" " : key)
            panel.form.edit(inserted)
            if panel.bank == 1 && !["◀","▶","⌫","AC"].contains(key)
                || panel.form.tool == .sheet && ["f","g"].contains(key) { panel.bank = 0 }
        }
    }
    static func message(_ error: Error) -> String {
        (error as? CalcFault)?.say ?? (error as? CalcWoe)?.say ?? "请检查输入。"
    }

    /// 计算量随输入变化，离开页面或重新输入时取消旧任务，不能将旧结果写回新页面。
    /// pause：接着上回没解出来的地方算。算的这一会儿那张卡片留着，不先退回表单再闪回来。inPlace：再掷一次，结果原地换，不来回翻页
    func run(continuing pause: SciSolverPause? = nil, inPlace: Bool = false) {
        stop(); panel.solverPause = pause
        stored = ""
        let job = generation, form = panel.form, history = panel.history
        let env = SciEnvironment(angle:c.angle,memory:c.memory,ans:c.ans)
        panel.error = nil; busy = true
        let task = Task.detached(priority:.userInitiated) { try CalcRoom.deep { try form.run(in:env,history:history,continuing:pause) } }
        operation = task
        Task {
            let result = await task.result
            guard job == generation else { return }
            operation = nil; busy = false; panel.solverPause = nil
            do {
                try panel.finish(result.get(),calc:&c,inPlace:inPlace)
                if form.tool == .define && panel.stack.contains(.cw(.functions)) { go(.keys) }
            }
            catch let p as SciSolverPause { panel.solverPause = p }
            catch { panel.error = Self.message(error) }
        }
    }

    func shown(_ entry: SciEntry) -> String {
        if entry.display == .norm1 { return prefs.tokens(entry.text) }
        guard entry.display != .verification, let v = entry.number else { return tr(entry.text) }
        if panel.preferred == .standard && !prefs.io.decimal && !prefs.symbols && !prefs.mixed { return prefs.tokens(entry.text) }
        return Calculator.Past(row:[],value:v).rendered(style:panel.preferred,options:prefs,digits:panel.digits)
    }
    var reportText: String {
        ([panel.report.header.map(tr)] + panel.report.rows.map { $0.map(shown) }).filter { !$0.isEmpty }
            .map { $0.joined(separator:"\t") }.joined(separator:"\n")
    }
    func copyReport() { CalcClip.copy(reportText) }
    /// 小数点设成逗号时，复制出去的 0,125 粘回来还是 0.125。只认整段就是一个数的
    func plain(_ text: String) -> String {
        guard prefs.comma, text.range(of:#"^\s*[−-]?[0-9][0-9\s]*,[0-9]+(\([0-9]+\))?(\s*×\s*10[⁻⁰¹²³⁴-⁹]+)?\s*$"#,options:.regularExpression) != nil else { return text }
        return text.filter { !$0.isWhitespace }.replacingOccurrences(of:",",with:".")
    }
    func pasteFields(_ text: String) {
        stop(); panel.error = nil; stored = ""
        let text = prefs.comma ? text.split(omittingEmptySubsequences:false,whereSeparator:\.isNewline).map { $0.components(separatedBy:"\t").map(plain).joined(separator:"\t") }.joined(separator:"\n") : text
        let rows = text.split(whereSeparator:\.isNewline).map { $0.components(separatedBy:"\t") }
        guard text.count <= 4096 else { panel.error = "一次粘贴的内容过长。"; return }
        do { if try panel.form.pasteGrid(text) { return } }
        catch { panel.error = Self.message(error); return }
        if [.stats,.regression].contains(panel.form.tool), rows.count > 1, let width = rows.first?.count {
            let maxColumns = panel.form.dataColumns.count
            guard rows.allSatisfy({ $0.count == width }), panel.form.selected + width <= maxColumns else { panel.error = "请检查数据的列数。"; return }
            let start = panel.form.selected
            for j in 0..<width {
                panel.form.focus(start+j)
                panel.form.insert(rows.map { $0[j] }.joined(separator:","))
            }
        } else if rows.count > 1 || (rows.first?.count ?? 0) > 1 {
            let cols = panel.form.layout.groups.first?.columns ?? 1
            let start = panel.form.selected
            guard rows.allSatisfy({ start%cols+$0.count <= cols }), start/cols+rows.count <= panel.form.fields.count/cols else {
                panel.error = "数据超出当前表格。"; return
            }
            for (i,row) in rows.enumerated() { for (j,value) in row.enumerated() {
                panel.form.focus(start+i*cols+j); panel.form.insert(value)
            }}
        } else { panel.form.insert(text.trimmingCharacters(in:.whitespacesAndNewlines)) }
    }
}
