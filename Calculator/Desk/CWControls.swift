import SwiftUI

@MainActor extension CalcDesk {
    func tr(_ source: String) -> String { prefs.english ? CWLanguage.english(source) : source }
    var layout: CWLayout { .init(options:prefs) }
    var currentOptions: [CWOption] {
        let all = fieldOptions(panel.options(panel.page,calc:c,prefs:prefs))
        guard panel.filling ? !canUndoWriting : undo == nil && !c.canUndo else { return all }                // 没有可撤的，那一行就灰着
        return all.map { $0.action == .undo ? .init($0.name,.undo,$0.detail,disabled:true) : $0 }
    }
    var currentIndex: Int {
        get { min(focus[panel.page] ?? 0,max(0,currentOptions.count-1)) }
        set { focus[panel.page] = newValue }
    }
    func freshLine() {
        browse = nil; engShift = 0; forceExact = false; stored = ""
        panel.shift = false; panel.format = panel.preferred
    }
    func applySettings() {
        c.cw = true; c.manual = prefs.manual
        c.scientificKey = prefs.second && prefs.scientific
        if !prefs.io.linear { c.overwrite = false }
        switch panel.preferred {
        case .fixed: c.memory.rounding = .places(min(panel.digits,9))
        case .scientific: c.memory.rounding = .significant(panel.digits)
        default: c.memory.rounding = .normal
        }
    }
    var rendering: CWPreferences {
        var settings = prefs
        if forceExact { settings.io = prefs.io.linear ? .line : .math; settings.symbols = false }
        return settings
    }
    func flipOutput() {
        panel.shift = false; engShift = 0
        guard let result = c.now else { return }
        if panel.format != .standard || result.flat || prefs.io.decimal && !forceExact {
            if result.flat { c.press(.flip) }
            forceExact = true; panel.format = .standard
        } else {
            forceExact = false; panel.format = panel.preferred == .standard ? .decimal : panel.preferred
        }
        tapped()
    }
    func navigate(_ key: CalcKey) -> Bool {
        if c.say != nil, key == .left || key == .right {
            c.acknowledge(); tapped(); return true
        }
        if let n = c.now, (panel.format == .engineering || panel.format == .engineeringSymbol),
           key == .left || key == .right {
            let next = engShift + (key == .right ? 1 : -1)
            if n.value.eng(next,symbol:prefs.symbols) != nil { engShift = next }
            return true
        }
        if key == .up || key == .down {
            let up = key == .up
            if c.now == nil && browse == nil, let spot = verticalSpot(c.line,up:up) { c.place(spot) }
            else if !c.past.isEmpty {
                let next = (browse ?? c.past.count) + (up ? -1 : 1)
                browse = next >= c.past.count ? nil : max(0,next)
            }
            tapped(); return true
        }
        if let i = browse, c.past.indices.contains(i), [.left,.right,.equals].contains(key) {
            recall(c.past[i])
            if key == .right { c.place(.init()) }
            return true
        }
        return false
    }
    /// 分子到分母、根指数到被开方数：往上往下走到最近的那一处
    func verticalSpot(_ line: CalcLine, up: Bool) -> CalcSpot? {
        guard let target = line.vertical(up:up) else { return nil }
        let stops = CalcInk(line.row,24).stops, x = stops.first { $0.spot == line.spot }?.at.x ?? 0
        return stops.filter { $0.spot.path == target }.min { abs($0.at.x-x) < abs($1.at.x-x) }?.spot
    }
    func openOptions(_ page: SciPage) {
        if page == .keys { go(.keys); return }
        if panel.page == page { back(); return }
        go(page)
    }
    func choose(_ i: Int) {
        let items = currentOptions
        guard items.indices.contains(i), !items[i].disabled else { return }
        currentIndex = i
        perform(items[i].action)
    }
    var allowsMenuKeys: Bool {
        guard prefs.second, !panel.isForm else { return false }
        switch panel.page {
        case .keys,.result,.cw(.factor): return false
        default: return true
        }
    }
    func menuInputName(_ key: String) -> String {
        switch key {
        case "AC": tr("关闭菜单")
        case "↩": tr("返回上一级")
        case "收起编号键盘": tr(key)
        default: tr("选项编号") + " " + key
        }
    }
    func menuInput(_ key: String) {
        guard allowsMenuKeys else { return }
        switch key {
        case "AC":
            if panel.filling {
                while !panel.stack.isEmpty && !panel.isForm && panel.page != .result { back() }
            } else { go(.keys) }
            menuKeys = false
        case "↩": back()
        case "收起编号键盘": menuKeys = false; tapped()
        default: _ = shortcut(key)
        }
    }
    /// 变量列表里直接敲数就是改选中的那个。小数点设成逗号的时候，逗号就是小数点。gcd(4 写到一半还是隔开参数的逗号
    func menuText(_ s: String) -> String { s == "," && prefs.comma && panel.page == .memory && editing == nil && !c.listing ? "." : CWLayout.normalized(s) }
    @discardableResult func shortcut(_ raw: String) -> Bool {
        if panel.page == .memory, editing == nil, !panel.filling {
            guard currentOptions.indices.contains(currentIndex) else { return false }
            let name = currentOptions[currentIndex].name, key = menuText(raw)
            guard (key.count == 1 && Int(key) != nil) || [".","−","-"].contains(key) else { return false }
            editExpression(variable:name)
            if let n = Int(key) { press(.digit(n)) } else { press(key == "." ? .dot : .minus) }
            return true
        }
        guard prefs.second else { return false }
        if panel.page == .home {
            guard let destination = layout.app(raw) else { return false }
            currentIndex = layout.apps.firstIndex(where:{ $0.page == destination }) ?? 0
            go(destination); return true
        }
        guard let index = numbered(raw) else { return false }
        choose(index); return true
    }
    /// 这个编号在当前菜单里是第几项，没有这一项就是 nil
    private func numbered(_ raw: String) -> Int? {
        let key = CWLayout.normalized(raw)
        guard var index = CWLayout.shortcuts.firstIndex(of:key) else { return nil }
        if panel.page == .cw(.list) { index += (currentIndex/15)*15 }
        if case .cw(.count(.fixed)) = panel.page, let value = Int(key) { index = value }
        return currentOptions.indices.contains(index) ? index : nil
    }
    /// 按这颗编号键有没有用，没用的淡下去
    func answers(_ raw: String) -> Bool {
        if panel.page == .memory, editing == nil {
            let key = CWLayout.normalized(raw)
            return !currentOptions.isEmpty && (key.count == 1 && Int(key) != nil || [".","−","-"].contains(key))
        }
        guard prefs.second else { return false }
        if panel.page == .home { return layout.app(raw) != nil }
        return numbered(raw).map { !currentOptions[$0].disabled } ?? false
    }
    func moveMenu(_ action: CWAction) {
        let list = currentOptions, grid = panel.page == .home || panel.page == .cw(.list)
        let stride = grid ? columns : 1
        guard !list.isEmpty else { if action == .back { back() }; return }
        let index = currentIndex, n = list.count
        let by: Int
        switch action {
        case .ok,.key(.equals): choose(index); return
        case .back: back(); return
        case .key(.up): by = -stride
        case .key(.down): by = stride
        case .key(.right): if !grid { choose(index); return }; by = 1
        case .key(.left): if !grid { back(); return }; by = -1
        case .pageBy(let delta):
            let pageSize = panel.page == .cw(.list) ? 15 : (grid ? 6 : 5)
            currentIndex = min(max(0,index+delta*pageSize),n-1); return
        default: return
        }
        currentIndex = (index + by + n) % n
    }

    func perform(_ action: CWAction) {
        if sleeping && action != .power { return }
        if action != .shift { panel.shift = false }
        if inField(action) || inForm(action) { return }
        switch action {
        case .key(let k):
            if panel.page != .keys { go(.keys) }
            press(k)
        case .page(let page): openOptions(page)
        case .shift: tapped(); panel.shift.toggle()
        case .off,.power:
            stop(); panel = SciPanel.keepingDisplay(panel); undo = nil; freshLine()
            c.clearWorkspace(); c.clearVariables(); c.memory = .init(); c.setVerification(false)
            applySettings(); sleeping = action == .off; tapped()
            if !sleeping { go(.home) }
        case .boundary(let after): c.boundary(after:after); tapped()
        case .insert:
            if prefs.io.linear { c.overwrite.toggle() } else { c.inserting.toggle() }
            tapped()
        case .ok:
            if c.say != nil { c.acknowledge() }
            else if browse != nil { press(.equals) }
            else if !c.line.spot.path.isEmpty { press(.right) }
            else { tapped() }
        case .back:
            if panel.page != .keys { back() }
            else if browse != nil { browse = nil }
            else if c.say != nil { c.acknowledge() }
            else if c.inserting { c.inserting = false }
            else { go(.home) }
        case .pageBy(let delta):
            if !c.past.isEmpty {
                let i = (browse ?? c.past.count) + 3*delta
                browse = i >= c.past.count ? nil : max(0,i)
            }
        case .approximate: press(.equals); panel.format = .decimal
        case .imaginary,.polar:
            // 2 + 3 再按 SHIFT i 时，把已输入的系数一起带入复数模式。
            do {
                let raw = try c.now == nil ? c.fieldRow().formulaText() : "Ans"
                go(.form(.complex))
                panel.form.choose(0,0)
                panel.form.focus(0)
                panel.form.edit("AC")
                panel.form.insert(raw + (action == .imaginary ? "i" : "∠"))
                pen = writing
                if !c.line.empty && c.now == nil { c.press(.clear) }
            } catch { c.explain(error) }
        case .equality:
            if !c.verify {
                let line = c.line.row
                c.setVerification(true)
                if !line.isEmpty { c.recall(.init(row:line,value:.init(.zero))) }
            }
            press(.cw(.relation(.equal)))
        case .dms:
            if panel.page != .keys { go(.keys) }
            if c.now != nil { panel.format = panel.format == .dms ? panel.preferred : .dms }
            else { press(.cw(.dms)) }
        default: selectOption(action)
        }
    }

    private func selectOption(_ a: CWAction) {
        switch a {
        case .undo: go(.keys); undoKey()
        case .manual(let v):
            prefs.manual = v
            go(.keys)
            if c.now != nil { retune(c.angle) }
        case .simple:
            go(.keys)
            if c.now == nil { press(.equals) }
            if c.say == nil { c.simplify() }
            panel.format = .standard
        case .verify: c.setVerification(!c.verify); undo = nil; freshLine(); go(.keys)
        case .assign(let name):
            go(.keys); press(.cw(.store)); press(.variable(name))
        case .saveValue(let name):
            back(); register(name)
        case .editValue(let name):
            editExpression(variable:name)
        case .load(let name):
            go(.keys); press(.variable(name))
        case .define(let i):
            editExpression(function:i == 0 ? .fx : .gx)
        case .constant(let i,let j):
            let state = SciConstant.groups[i].1[j]
            if let v = try? CalcValue.scalar(state.value(second:prefs.second)) { go(.keys); take(v) }
        case .style(let style,let permanent):
            if !permanent { engShift = 0; forceExact = style == .standard }
            chooseDisplay(style,permanent:permanent)
        case .precision(let style,let n):
            panel.digits = n
            chooseDisplay(style,permanent:true)
        case .choice(let i,let j): panel.form.choose(i,j); back()
        case .io(let mode):
            if mode != prefs.io {
                if mode.linear != prefs.io.linear {
                    c.memory.functions = [:]; c.memory.definitions = [:]
                    panel.invalidateDefinitions()
                }
                c.clearWorkspace(); panel.clearReplays(); c.overwrite = false; undo = nil; prefs.io = mode; panel.turned = nil
                if panel.preferred == .decimal {
                    panel.prefer(.standard); CalcDesk.defaults?.set(SciFormat.standard.rawValue,forKey:"calc.output")
                }
            }
            back()
        case .angle(let unit): back(); change(unit)
        case .reset(let what):
            stop()
            var p = prefs
            p.reset(what,calc:&c)
            if what == .all { p.english = Self.systemEnglish }
            if what == .variables { panel.basic() }
            else {
                panel = SciPanel()
                for k in ["calc.rad","calc.grad","calc.output","calc.places"] { CalcDesk.defaults?.removeObject(forKey:k) }
            }
            prefs = p; undo = nil; focus = [:]; menuKeys = false; freshLine()
            if what != .variables { go(.home) }
        case .contrast(let n): prefs.contrast = n; back()
        case .english(let value): prefs.english = value; back()
        case .layout(let isII): menuKeys = false; prefs.second = isII; go(.keys)
        case .setting(let flag,let value):
            prefs[keyPath:flag.path] = value
            if flag == .symbols || flag == .mixed { panel.turned = nil }
            if flag == .polar, panel.filling { panel.form.setPolar(value) }      // 底下开着的那张表也跟着改
            back()
        default: break
        }
    }
    func factorKey(_ s: String) {
        panel.error = nil
        switch s {
        case "⌫": if !factor.isEmpty { factor.removeLast() }
        case "AC": factor = ""
        case "EXE":
            guard let f = Int64(factor), f > 1 else { panel.error = "填大于 1 的公因数。"; return }
            c.acknowledge()                                              // 上回那句已经看过了，留着会把这回也拦下
            if c.now == nil { c.press(.equals) }
            if c.say == nil { c.simplify(by:f) }
            if let issue = c.say { c.acknowledge(); panel.error = issue; return }
            panel.format = .standard; go(.keys)
        default: if factor.count < 10, s.count == 1, Int(s) != nil { factor += s }
        }
    }
    func store(_ value: CalcValue, in name: String) {
        if calculation != nil { stop() }                                 // 后台算完会整个换掉，先停下，存的数才留得住
        c.memory.store(value,in:name)
        stored = name + " = " + prefs.registerText(name,in:c.memory)
        panel.error = nil; tapped()
    }
}
