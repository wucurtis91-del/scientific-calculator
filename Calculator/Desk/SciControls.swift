import SwiftUI

@MainActor extension CalcDesk {
    var output: String? {
        c.now?.rendered(style:panel.format,options:rendering,digits:panel.digits,shift:engShift)
    }
    func stop() {
        panel.solverPause = nil
        generation += 1
        operation?.cancel(); operation = nil
        calculation?.cancel(); calculation = nil; busy = false; storing = []
        if let unit = turning { turning = nil; c.adopt(unit); keepAngle() }      // 接着按 + 还是接着亮着的答案算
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
        relight()
    }
    /// 换单位算到一半去翻菜单：答案还亮着，按新单位接着算
    func relight() { if let unit = c.lit, c.now != nil, unit != c.angle, calculation == nil, editing == nil { retune(c.angle) } }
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
        stop(); tapped(); menuDirection = -1; panel.back(); stored = ""; relight()
    }
    func change(_ unit: CalcAngle) {
        guard editing == nil else { return }                             // 借用按键填一格的时候，单位跟着原来那台
        let names = storing
        stop(); tapped(); retune(unit)
        names.forEach(register)                                   // 刚按了「存入」还没算完：按新的单位算完再存，不能一声不响就没了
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
            if c.angle != unit || c.lit != unit || prior.manual != c.manual { retune(unit) }      // 撤消的是算式，角度单位、手动化简照现在的。都没变就不重算
        } else if c.canUndo { c.undo(); panel.basic() }
        else { panel.error = "没有可撤消的输入。" }
    }
    /// 点结果页上的一个数，拿回计算那一屏接着算
    func carry(_ entry: SciEntry) {
        guard let number = entry.number else { return }
        receive(number,seen:entry.display == .verification ? nil : shown(entry),fixed:entry.display == .norm1)     // 核对那一格写的是 True，不是数
    }
    /// seen：点的时候页上露着的那串字，回到计算那一屏写法跟它一致。fixed：那一格规定了怎么写，不跟它，照设置
    func receive(_ number: CalcValue,seen: String? = nil,fixed: Bool = false) {
        if calculation != nil || operation != nil { stop() }             // 「再算一次」还没掷完就点了旧的，那一次不要了
        undo = c; panel.basic(); freshLine()
        let left = c.line.here.prefix(c.line.spot.at).last
        let unfinished = !c.line.spot.path.isEmpty || left?.op == true || left?.is(.open) == true
        if c.now == nil && unfinished { c.take(number) }
        else {
            c.accept(number)
            if let seen { follow(seen,fixed:fixed) }
        }
        tapped()
    }
    /// 亮着的答案换成跟 seen 一样的写法
    private func follow(_ seen: String,fixed: Bool) {
        func exact(_ s: String?) -> Bool { s?.contains { "/√π".contains($0) } == true }
        func write(_ style: SciFormat,_ force: Bool) -> String? { panel.format = style; forceExact = force; return output }
        if !fixed {
            // 照设置写出来就一样的不动，不然换成小数或精确值试试。页上是小数、又有精确写法的先试小数，接着按「转换」头一下就换成精确值
            var ways = [(panel.preferred,false),(.decimal,false),(.standard,true)]
            if panel.preferred == .standard && !exact(seen) && exact(write(.standard,true)) { ways.swapAt(0,1) }
            for (style,force) in ways where write(style,force) == seen { return }
            // 计算那一屏有自己的规矩，写不成一模一样的。太长的精确值写十位小数，不照 Fix 截短；太小的小数照 Norm 写成乘十的几次方
            if !exact(seen) { _ = write(.decimal,false) }
        } else if exact(write(panel.preferred,false)) { panel.format = .decimal }      // 照设置，只是不把小数变成分数
    }
    func register(_ name: String) {
        if calculation != nil { if !storing.contains(name) { storing.append(name) }; return }      // 正在算，等它算完。接连存几个的都存
        if !panel.showing && c.now == nil && !c.line.empty {
            if c.needsAnalysis { evaluate { $0.press(.equals) }; storing = [name]; return }
            c.press(.equals)
        }
        keep(name)
    }
    func keep(_ name: String) {
        let over = panel.showing                                         // 从结果上点开变量表再存，存的还是这份结果，不是底下那一行
        guard over || c.now != nil || c.line.empty else { panel.error = c.say ?? "先算一个数，再把结果存进变量。"; return }
        do {
            if over {
                if let z = panel.report.complexValue { c.memory.store(z,in:name) }
                else if let v = panel.report.ans { c.memory.store(try c.memory.checked(v),in:name) }
                else { throw CalcWoe(say:"请在结果里点要存的那个数。") }      // 几个根、一张表，没有哪一个就是答案
            } else { try c.storeAnswer(in:name) }
            stored = name + " = " + prefs.registerText(name,in:c.memory)
            panel.error = nil; tapped()
        } catch { panel.error = Self.message(error) }
    }
    func storeCell(at index: Int, in name: String) {
        stop(); stored = ""
        if index == panel.form.selected { settle() }                     // 存的是别的格子，正在写的这一格敲了一半的字不动
        do {
            try panel.form.storeCell(at:index,in:name,calc:&c)
            stored = name + " = " + prefs.registerText(name,in:c.memory)
            panel.error = nil; tapped()
        } catch { panel.error = Self.message(error) }
    }
    /// ⌘C：正翻着哪一条，复制的就是哪一条
    func copyOutput() -> Bool {
        if let i = browse, c.past.indices.contains(i) {
            let old = c.past[i]
            CalcClip.copy(old.rendered(style:panel.preferred,options:prefs,digits:panel.digits),old.value); return true
        }
        guard let text = output else { return false }
        CalcClip.copy(text,c.now?.value); return true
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

    /// 照设置里的默认写法
    private func usual(_ v: CalcValue,_ display: SciEntry.Display) -> String {
        if panel.preferred == .standard && !prefs.io.decimal && !prefs.symbols && !prefs.mixed {
            return prefs.tokens(display == .decimal ? v.plain : v.label)
        }
        return Calculator.Past(row:[],value:v).rendered(style:panel.preferred,options:prefs,digits:panel.digits)
    }
    /// 写成分数、根号、几分之几的 π
    private func precise(_ v: CalcValue) -> String {
        if let pair = v.cwSurds { return pair.text }
        return prefs.tokens(prefs.mixed ? v.cwRatio(mixed:true) ?? v.label : v.label)
    }
    /// 这份结果里能换写法的数
    private var spots: [(CalcValue,SciEntry.Display)] { panel.report.rows.flatMap { $0.flatMap { e in e.exacts.map { ($0,e.display) } } } }
    /// 默认写的是小数：能换的那几个数，照默认一个都没写成分数、根号、π
    private var usualDecimal: Bool { !spots.contains { usual($0.0,$0.1).contains { "/√π".contains($0) } } }
    /// 这份结果眼前写的是小数
    var decimals: Bool { panel.turned.map { $0 == .decimal } ?? usualDecimal }
    /// 结果页上换写法的那颗键叫什么。换了也还是同一串字的，没有这颗键
    var turnKey: String? {
        let plain = usualDecimal, all = spots
        guard all.contains(where:{ usual($0.0,$0.1) != (plain ? precise($0.0) : prefs.tokens($0.0.plain)) }) else { return nil }
        guard panel.turned.map({ $0 == .decimal }) ?? plain else { return "换成小数" }
        return all.contains { $0.0.shape?.b != 0 } ? "换成精确值" : "换成分数"
    }
    /// 除了普通计算，别的模式的结果也能一下换成小数，再一下换回来。只换写法，接着算、存进变量的还是原来的数
    func turnReport() {
        guard panel.page == .result, turnKey != nil else { return }
        let plain = usualDecimal, to = !decimals
        panel.shift = false
        // 默认就一半写分数、一半写小数的（√2+√3 默认写小数），换成精确值要全换过来
        panel.turned = to ? plain ? nil : .decimal : !plain && spots.allSatisfy { usual($0.0,$0.1) == precise($0.0) } ? nil : .exact
        tapped()
    }
    func shown(_ entry: SciEntry) -> String {
        if entry.display == .norm1 { return prefs.tokens(entry.text) }
        guard entry.display != .verification else { return tr(entry.text) }
        func write(_ v: CalcValue) -> String {
            // 只有近似值的没有另一种写法，位数照设置，不跟着变。解集的两头要写成一路的，不然 1/4 < x < 0.250001 会写成 1/4 < x < 0
            guard v.hasExact else { return panel.turned != nil && entry.phrase?.apart == true ? prefs.tokens(v.plain) : usual(v,entry.display) }
            return switch panel.turned {
            case .decimal: prefs.tokens(v.plain)
            case .exact: precise(v)
            case nil: usual(v,entry.display)
            }
        }
        if let v = entry.number { return write(v) }
        guard let p = entry.phrase else { return tr(entry.text) }
        // 解集的两头不一样，写出来却成了同一个数的，小数多写几位
        guard p.blurs(write) else { return tr(p.text(write)) }
        let places = p.places, plain = decimals
        return tr(p.text { !plain && $0.hasExact ? precise($0) : prefs.tokens($0.plain(places)) })
    }
    var reportText: String {
        ([panel.report.header.map(tr)] + panel.report.rows.map { $0.map(shown) }).filter { !$0.isEmpty }
            .map { $0.joined(separator:"\t") }.joined(separator:"\n")
    }
    func copyReport() { CalcClip.copy(reportText) }
    /// 小数点设成逗号时，复制出去的 0,125 粘回来还是 0.125。只认整段就是一个数的
    func plain(_ text: String) -> String {
        guard prefs.comma else { return text }
        let number = #"[−-]?[0-9][0-9\s]*,(?:[0-9]+(?:\([0-9]+\))?|\([0-9]+\))(?:\s*[×*xX]\s*10(?:[⁻⁰¹²³⁴-⁹]+|\^\(?[-−–+]?[0-9]+\)?))?"#
        let time = #"[−-]?[0-9]+\s*°\s*[0-9]+\s*[′']\s*[0-9]+,[0-9]+\s*[″"]"#
        guard text.range(of:"^\\s*(?:"+number+"|"+time+")\\s*$",options:.regularExpression) != nil else { return text }
        return text.filter { !$0.isWhitespace }.replacingOccurrences(of:",",with:".")
    }
    func pasteFields(_ source: String) {
        if let why = panel.form.grid?.full { panel.error = why; tapped(); return }
        stop(); settle(); panel.error = nil; stored = ""
        guard source.count <= 4096 else { panel.error = "一次粘贴的内容过长。"; return }
        let single = !source.trimmingCharacters(in:.newlines).contains { $0 == "\t" || $0.isNewline }
        if single {
            if let v = CalcClip.long(source) { write(v) } else { write(pasted:plain(source)) }
            return
        }
        // 每一格各自换成这里认的写法：带分数、循环小数、小数逗号
        let tongue = panel.form.tongue, unit = c.angle
        let text = source.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n").components(separatedBy:"\n")
            .map { $0.components(separatedBy:"\t").map { SciPen.cleaned(plain($0),tongue,angle:unit) }.joined(separator:"\t") }.joined(separator:"\n")
        let before = panel.form
        defer { let step = SciPaste(other:before,now:panel.form); if !step.still(before) { pasted = step }; pen = writing }      // 没粘成的不算一步，上一次的还撤得回来
        let rows = text.split(whereSeparator:\.isNewline).map { $0.components(separatedBy:"\t") }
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
        } else {
            let cols = panel.form.layout.groups.first?.columns ?? 1
            let start = panel.form.selected
            guard rows.allSatisfy({ start%cols+$0.count <= cols }), start/cols+rows.count <= panel.form.fields.count/cols else {
                panel.error = "数据超出当前表格。"; return
            }
            for (i,row) in rows.enumerated() { for (j,value) in row.enumerated() {
                panel.form.focus(start+i*cols+j); panel.form.insert(value)
            }}
        }
    }
}
