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
        stop()                                                           // 「再算一次」还没算完，算完会把人拉回结果页
        undo = c; panel.basic(); freshLine()
        let left = c.line.here.prefix(c.line.spot.at).last
        let unfinished = !c.line.spot.path.isEmpty || left?.op == true || left?.is(.open) == true
        if c.now == nil && unfinished { c.take(number) }
        else { c.accept(number) }
        tapped()
    }
    func register(_ name: String) {
        if calculation != nil { stop() }                                 // 跟 store 一样：后台算完会整个换掉，先停下
        let over = panel.page == .result || panel.stack.contains(.result)  // 从结果上点开设置再存，存的还是这份结果，不是底下那一行
        if !over && c.now == nil && !c.line.empty {
            c.press(.equals)
            guard c.now != nil else { panel.error = c.say ?? "先算一个数，再把结果存进变量。"; return }
        }
        do {
            if over {
                if let z = panel.report.complexValue { c.memory.store(z,in:name) }
                else if let v = panel.report.ans { c.memory.values[name] = v }
                else { panel.error = "请在结果里点要存的那个数。"; return }      // 几个根、一张表，没有哪一个就是答案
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
        if !["下一格","上一格","计算","示例","函数","字母","数字","清除","填充","◀","▶","⌫","AC"].contains(key), gridFull() { return }
        stop(); panel.error = nil; stored = ""; tapped()
        switch key {
        case "⌫":
            // 表格里 2 后面的列名 E 带着一个空格，撤的时候一起撤
            let form = panel.form
            guard form.tool != .base, form.fields.indices.contains(form.selected) else { panel.form.edit(key); return }
            let before = form.content(form.fields[form.selected]).prefix(form.offset)
            for _ in 0..<(form.tool == .sheet && before.hasSuffix(" E") ? 2 : 1) { panel.form.edit(key) }
        case "下一格","上一格":
            do { try panel.form.hop(key == "下一格" ? 1 : -1) }
            catch { panel.error = Self.message(error) }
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
            panel.form.edit(fitted(key) ?? inserted)
            if panel.bank == 1 && !["◀","▶","⌫","AC"].contains(key)
                || panel.form.tool == .sheet && ["f","g"].contains(key) { panel.bank = 0 }
        }
    }
    /// 数据的行数满了还往下走，接着敲的数不收，再说一声，不然就接到最后一格后面去了。动一动光标、删一个字，又能写
    func gridFull() -> Bool {
        guard let why = panel.form.grid?.full else { return false }
        panel.error = why; tapped(); return true
    }
    /// 格子收的是字，挨在一起会被读成别的：2e+1 成了 20，括号后面接 E3 又读不通
    private func fitted(_ key: String) -> String? {
        let form = panel.form
        guard form.tool != .base, form.fields.indices.contains(form.selected) else { return nil }
        let before = form.replace ? "" : String(form.content(form.fields[form.selected]).prefix(form.offset))
        let digit = before.last.map { "0123456789.".contains($0) } ?? false, sheet = form.tool == .sheet
        switch key {
        case "×10ˣ":
            let closed = before.range(of:sheet ? #"([A-Eᴇ]\$?|[Eᴇ]−)[0-9]+$"# : #"[Eᴇ]−?[0-9]+$"#,options:.regularExpression) != nil     // 前面的数字是格子的名字，或者已经是一个指数
            return digit && !closed ? "E" : "ᴇ"                          // (2)ᴇ3 再平方，平方的是整个数，跟主屏一样
        case "e": return "𝑒"
        case "E": return !sheet ? "𝐸" : digit ? " E" : nil               // 表格里 E 是一列的名字，2 E3 是两倍的 E3 那一格
        default: return nil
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
        guard prefs.comma, text.range(of:#"^\s*[−-]?([0-9][0-9\s]*°\s*[0-9]+\s*′\s*)?[0-9][0-9\s]*,([0-9]+(\([0-9]+\))?|\([0-9]+\))″?(\s*[×xX]\s*10([⁻⁰¹²³⁴-⁹]+|\^\(?[-−–+]?[0-9]+\)?))?\s*$"#,options:.regularExpression) != nil else { return text }
        return text.filter { !$0.isWhitespace }.replacingOccurrences(of:",",with:".")
    }
    /// 粘进格子的一个数。循环小数、小字的次方照字读会变成别的数，换成格子认的写法
    private func readable(_ cell: String) -> String {
        guard panel.form.tool != .base else { return plain(cell) }
        if let v = CalcClip.long(cell) { return "("+v.modeStorageText+")" }
        var s = plain(cell).replacingOccurrences(of:"(?<=[0-9])\u{202F}(?=[0-9]{3})",with:"",options:.regularExpression).replacingOccurrences(of:"–",with:"−")
        if let cycle = s.range(of:Calculator.cycle,options:.regularExpression),
           let v = try? SciEnvironment().value(s[cycle].replacingOccurrences(of:Calculator.cycle+"$",with:"rep($1,$2)",options:.regularExpression)) { s.replaceSubrange(cycle,with:"("+v.modeStorageText+")") }
        // 别处抄来的 6.02x10^23，x 是乘号。格子里单独的 x 是变量，只认后面跟着 10 的几次方的。认出来了，同一格里两个数中间的 x 也是；函数里的不动，那是自变量
        let left = "(?<=[0-9.)π\\]⁰¹²³⁴-⁹])\\s*[xX]\\s*", copied = s.replacingOccurrences(of:left+"(?=\\(?\\s*10\\s*(\\^\\s*\\(?\\s*[-−–+]?[0-9]|[⁻⁺⁰¹²³⁴-⁹]))",with:"×",options:.regularExpression)
        if copied != s { s = [.define,.table].contains(panel.form.tool) ? copied : copied.replacingOccurrences(of:left+"(?=[0-9.(π])",with:"×",options:.regularExpression) }
        while let small = s.range(of:"(?<=[0-9])[⁻⁺]?[⁰¹²³⁴-⁹]+(\\s*$)?",options:.regularExpression) {
            let digits = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
            s.replaceSubrange(small,with:"^("+s[small].filter { !$0.isWhitespace }.map { ch in digits.firstIndex(of:ch).map(String.init) ?? (ch == "⁻" ? "-" : "") }.joined()+")")
        }
        return s
    }
    func pasteFields(_ text: String) {
        if gridFull() { return }
        stop(); panel.error = nil; stored = ""
        guard text.count <= 4096 else { panel.error = "一次粘贴的内容过长。"; return }      // 先看长短，几万行挨个改写会卡住
        let text = text.split(omittingEmptySubsequences:false,whereSeparator:\.isNewline).map { $0.components(separatedBy:"\t").map(readable).joined(separator:"\t") }.joined(separator:"\n")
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
