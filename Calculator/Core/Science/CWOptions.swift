import Foundation

/// 同一份选项同时供触控、方向键、数字直达与测试使用。
struct CWOption: Hashable, Sendable {
    let name: String, detail: String, action: CWAction, selected: Bool, disabled: Bool
    init(_ name: String,_ action: CWAction,_ detail: String = "", selected: Bool = false, disabled: Bool = false) {
        self.name = name; self.action = action; self.detail = detail
        self.selected = selected; self.disabled = disabled
    }
    var navigates: Bool {
        switch action { case .page, .define: true; default: false }
    }
    static func link(_ name: String,_ page: SciPage,_ detail: String = "") -> Self {
        .init(name,.page(page),detail)
    }
    static func menu(_ m: CWMenu,_ detail: String = "") -> Self { link(m.title,.cw(m),detail) }
    static func call(_ f: CalcCall,_ help: String = "") -> Self { .init(f.name,.key((f.numericArguments ?? 0) > 1 ? .template(f) : .call(f)),help) }
    static func tool(_ t: SciTool) -> Self {
        let subtitle: [SciTool:String] = [
            .polynomial:"二次、三次、四次",.simultaneous:"2 至 4 个未知数",.solver:"从初值找一个根",
            .stats:"单变量、双变量",.regression:"拟合和预测",.derivative:"d/dx",.integral:"∫",.sigma:"Σ",
            .product:"Π",.logarithm:"logₐ b",.round:"Rnd",.conversion:"Unit conversion",.angles:"DEG / RAD / GRA",
            .coordinate:"Pol / Rec",.dms:"° ′ ″",.normalCD:"Normal CD",.normalPD:"Normal PD",.inverseNormal:"Inverse Normal",
            .binomialCD:"Binomial CD",.binomialPD:"Binomial PD",.poissonCD:"Poisson CD",.poissonPD:"Poisson PD",
            .dice:"1 至 3 颗",.coin:"1 至 3 枚"
        ]
        return .link(t.rawValue,.form(t),subtitle[t] ?? "")
    }
}

extension CWPreferences {
    func registerText(_ name: String,in memory: CalcMemory) -> String {
        // 变量列表中的实部和虚部总用 Norm 1。
        func text(_ x: CalcValue) -> String { tokens(SciFormat.norm1.label(x) ?? x.plain) }
        if let pair = memory.complexValues[name] {
            let im = pair.imaginary, absIm = im.d < 0 ? im.negated : im
            let tail = (absIm.d == 1 ? "" : text(absIm))+"i"
            if pair.real.d == 0 { return (im.d < 0 ? "−" : "") + tail }
            return text(pair.real) + (im.d < 0 ? " − " : " + ") + tail
        }
        return text(memory.read(name))
    }
}

extension SciPanel {
    func options(_ page: SciPage, calc: Calculator, prefs: CWPreferences) -> [CWOption] {
        typealias O = CWOption
        switch page {
        case .keys,.result,.form: return []
        case .home: return CWLayout(options:prefs).apps.map { .link($0.name,$0.page) }
        case .group(let menu):
            if menu == .calculus { return analysis(calc) + [.tool(.logarithm),.tool(.round)] }
            return menu.items.map { .tool($0) }
        case .catalog:
            var entries = [O.link("函数分析",.group(.calculus),"d/dx   ∫   Σ   Π"),.menu(.probability,"%   !   nPr   nCr"),
                .menu(.numeric,"GCD   LCM   Rnd"),.menu(.angles,"°   Pol   Rec"),.menu(.trig,"sinh   cosh"),
                .menu(.engineering,"m   µ   n   k   M"),.link("科学常数",.constants,"CONST"),
                .menu(.conversions,"in   cm   kg   °C"),.menu(.expressions,":   →"),.menu(.other,"π   e   Ans")]
            if calc.verify { entries.insert(.menu(.verify,"=   ≠   ≤   ≥"),at:0) }
            entries += [.link("变量",.memory,"A – F   x   y   z"),.link("定义函数",.form(.define),"f(x)   g(x)"),
                        .link("结果格式",.format,format.rawValue),.tool(.random),.menu(.tools)]
            return entries
        case .parameters:
            let choices = form.layout.choices
            return choices.indices.map { O.link(choices[$0].name,.choice($0),choices[$0].text) } + [.init("完成",.back)]
        case .choice(let i):
            guard form.layout.choices.indices.contains(i) else { return [] }
            let c = form.layout.choices[i]
            return c.items.indices.map { O(c.items[$0],.choice(i,$0),selected:c.value == $0) }
        case .memory: return CalcMemory.names.map { O.link($0,.cw(.variable($0)),prefs.registerText($0,in:calc.memory)) }
        case .constants: return SciConstant.groups.indices.map { O.menu(.group($0),String(SciConstant.groups[$0].1.count)) }
        case .settings:
            return [.menu(.calculation),.menu(.system),.menu(.reset),.menu(.keyLayout,prefs.second ? "II" : "I"),
                    .menu(.units,calc.angle.rawValue),.link("默认显示",.display,preferred.rawValue),.link("变量",.memory)]
        case .display,.format:
            let permanent = page == .display
            let sample = permanent ? CalcValue(CalcRatio(1,700)!) : calc.now?.value
            let styles: [SciFormat] = permanent ? SciFormat.defaults :
                [.standard,.decimal,.recurring,.mixed,.improper,.factors,.engineering,.engineeringSymbol,.dms,.fixed,.scientific,.norm1,.norm2]
            var entries = styles.compactMap { style -> O? in
                let label = sample.flatMap { style.label($0,digits:digits) }
                if !permanent && sample != nil && label == nil { return nil }
                let precision = style == .fixed || style == .scientific
                let action: CWAction = permanent && precision ? .page(.cw(.count(style))) : .style(style,permanent)
                return O(style.rawValue,action,label ?? "",selected:style == (permanent ? preferred : format),disabled:sample == nil)
            }
            if !permanent { entries.append(.link("默认显示",.display,preferred.rawValue)) }
            return entries
        case .cw(let m): return submenu(m,calc:calc,prefs:prefs)
        }
    }

    private func analysis(_ c: Calculator) -> [CWOption] {
        var items: [CWOption] = [.tool(.derivative),.tool(.integral),.tool(.sigma),.tool(.product),
            .init("求余数",.key(.cw(.quotient)),"÷R")]
        if c.manual { items.append(.init("化简",.simple,"Simp")) }
        return items + [.init("任意底对数",.key(.template(.log)),"log(a,b)"),.call(.log),.call(.ln)]
    }
    private func submenu(_ m: CWMenu, calc c: Calculator, prefs p: CWPreferences) -> [CWOption] {
        typealias O = CWOption
        func setting(_ flag: CWSetting) -> O {
            let label = flag.choices.first { $0.value == p[keyPath:flag.path] }?.name ?? ""
            return .menu(.setting(flag),label)
        }
        switch m {
        case .conversions:
            return SciConversion.groups.indices.map { i in
                O.menu(.conversion(i),String(SciConversion.groups[i].1.count * 2))
            } + [.link("换算",.group(.conversions),"单位、角度、坐标")]
        case .conversion(let i):
            guard SciConversion.groups.indices.contains(i) else { return [] }
            return SciConversion.groups[i].1.flatMap { index in
                [false,true].map { reverse in
                    O(SciConversion.all[index].label(reverse),.key(.cw(.convert(index,reverse))))
                }
            }
        case .tools:
            var items: [O] = [.init("撤消",.undo,"⌘ Z"),.menu(.simplify,c.manual ? "手动" : "自动"),
                              .init(c.verify ? "关闭运算验证" : "开启运算验证",.verify)]
            if c.verify { items += [.menu(.verify,"=   ≠   ≤   ≥")] }
            if c.manual { items += [.init("化简",.simple,"Simp"),.menu(.factor)] }
            return items + [.link("结果格式",.format),.menu(.keyLayout,p.second ? "II" : "I")]
        case .simplify: return [.init("自动",.manual(false),selected:!c.manual),.init("手动",.manual(true),selected:c.manual)]
        case .functions:
            return [.init("f(x)",.key(.call(.fx)),c.memory.definitions[.fx] ?? ""),
                    .init("g(x)",.key(.call(.gx)),c.memory.definitions[.gx] ?? ""),
                    .init("定义 f(x)",.define(0)),.init("定义 g(x)",.define(1))]
        case .probability:
            return [.init("百分号",.key(.percent),"%"),.init("阶乘",.key(.factorial),"!"),.init("排列",.key(.nPr),"nPr"),
                    .init("组合",.key(.nCr),"nCr"),.init("随机小数",.key(.cw(.random)),"Ran#"),.init("随机整数",.key(.template(.ranInt)),"RanInt(a,b)")]
        case .numeric:
            var numbers: [O] = [.call(.gcd,"最大公约数"),.call(.lcm,"最小公倍数"),.call(.abs,"绝对值")]
            if !p.io.linear { numbers.append(.init("循环小数",.key(.template(.repeatPart)),"rep(0.1,6)")) }
            return numbers + [.call(.integer,"取整数部分"),.call(.rnd,"按显示精度取整"),.call(.floor,"向下取整"),.call(.rndFix,"指定小数位"),
                              .call(.mixed,"带分数"),.call(.cbrt,"立方根")]
        case .angles:
            var units: [O] = [.init("度",.key(.cw(.angle(.degree))),"°"),.init("弧度",.key(.cw(.angle(.radian))),"ʳ"),
                              .init("百分度",.key(.cw(.angle(.gradian))),"ᵍ")]
            if !c.verify { units += [.call(.pol,"直角 → 极坐标"),.call(.rec,"极坐标 → 直角")] }
            units += [.init("度分秒",.dms,"° ′ ″"),.tool(.angles),.call(.dms)]
            if !c.verify { units.append(.tool(.coordinate)) }
            return units
        case .trig:
            return [CalcCall.sinh,.cosh,.tanh,.asinh,.acosh,.atanh,.sin,.cos,.tan,.asin,.acos,.atan].map { O.call($0) }
        case .engineering:
            return [-3,-6,-9,-12,-15,3,6,9,12,15,18].map { n in
                .init(CWMark.engineering(n).text,.key(.cw(.engineering(n))),"10"+SciFormat.superscript(n))
            }
        case .expressions: return [.init("多语句",.key(.cw(.next)),":"),.menu(.assignment,"→")]
        case .assignment: return CalcMemory.names.map { O("→ "+$0,.assign($0),p.registerText($0,in:c.memory)) }
        case .variable(let name):
            return [O("赋值",.saveValue(name)),O("调用",.load(name),p.registerText(name,in:c.memory)),O("编辑",.editValue(name))]
        case .other:
            return [.init("Ans",.key(.ans)),.init("π",.key(.pi)),.init("e",.key(.e)),
                    .init("根号",.key(.root),"√"),.init("几次根",.key(.nroot),"ⁿ√"),
                    .init("倒数",.key(.reciprocal),"x⁻¹"),.init("平方",.key(.square),"x²"),.init("次方",.key(.power),"xⁿ"),
                    .init("负号",.key(.minus),"(−)"),.init("逗号",.key(.comma),","),
                    .init("左括号",.key(.open),"("),.init("右括号",.key(.close),")"),
                    .init("x³",.key(.cube)),.init("10ˣ",.key(.call(.ten))),.init("eˣ",.key(.call(.exp)))]
        case .verify: return CWRelation.allCases.map { O($0.rawValue,.key(.cw(.relation($0)))) } + [.init("关闭运算验证",.verify)]
        case .list:
            var result = analysis(c)
            for (i,f) in [CalcCall.diff,.integral,.sigma,.product].enumerated() {
                result[i] = O(result[i].name,.key(.template(f)),result[i].detail)
            }
            for kind in [CWMenu.probability,.numeric,.angles,.trig,.engineering,.expressions,.other] {
                result += submenu(kind,calc:c,prefs:p)
            }
            if c.verify { result = Array(submenu(.verify,calc:c,prefs:p).dropLast()) + result }
            return result
        case .calculation:
            let style = preferred == .standard ? p.norm : preferred
            var entries: [O] = [.menu(.io,p.io.rawValue),.menu(.units,c.angle.rawValue),.menu(.display,style.rawValue),
                                setting(.symbols),setting(.mixed),setting(.polar),setting(.comma),setting(.group)]
            if p.second { entries += [setting(.scientific),setting(.menuFirst)] }
            return entries
        case .setting(let flag):
            return flag.choices.map { O($0.name,.setting(flag,$0.value),selected:$0.value == p[keyPath:flag.path]) }
        case .display:
            return [O("Fix",.page(.cw(.count(.fixed))),selected:preferred == .fixed),
                    O("Sci",.page(.cw(.count(.scientific))),selected:preferred == .scientific),
                    O("Norm",.page(.cw(.norm)),p.norm.rawValue,selected:preferred == .standard),
                    .link("默认显示",.display)]
        case .norm:
            return [SciFormat.norm1,.norm2].map { O($0.rawValue,.style($0,true),selected:p.norm == $0) }
        case .count(let style):
            let range = style == .fixed ? 0...9 : 1...10
            return range.map { O(style.rawValue+" "+String($0),.precision(style,$0),selected:preferred == style && $0 == digits) }
        case .system:
            var a: [O] = [.menu(.contrast,String(p.contrast)),.menu(.language,p.english ? "English" : "中文"),setting(.small)]
            if p.second { a.append(setting(.numbers)) }
            return a + [setting(.sound),setting(.haptic)]
        case .io: return CWIO.allCases.map { O($0.rawValue,.io($0),selected:p.io == $0) }
        case .units: return CalcAngle.allCases.map { O($0.title,.angle($0),$0.rawValue,selected:c.angle == $0) }
        case .reset: return CWReset.allCases.map { O.link($0.rawValue,.cw(.confirm($0)),$0.detail) }
        case .confirm(let w): return [.init("取消",.back),.init("确认复位",.reset(w),w.rawValue)]
        case .language: return [.init("中文",.english(false),selected:!p.english),.init("English",.english(true),selected:p.english)]
        case .contrast: return (1...9).map { O(String(repeating:"▮",count:$0),.contrast($0),String($0),selected:p.contrast == $0) }
        case .keyLayout:
            return [.init("二代键位",.layout(true),"SHIFT EXE  →  Ans",selected:p.second),
                    .init("一代键位",.layout(false),"SHIFT 格式  →  Ans",selected:!p.second)]
        case .group(let i):
            guard SciConstant.groups.indices.contains(i) else { return [] }
            let batch = SciConstant.groups[i].1
            return batch.indices.map { j in
                let v = batch[j]
                return O(v.symbol + "   " + v.name,.constant(i,j),sciText(v.value(second:p.second))+" "+v.unit)
            }
        case .factor: return []
        }
    }
}
