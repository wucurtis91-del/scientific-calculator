// 按的是界面用的那一个 CalcDesk，包含按画面位置走的光标、菜单状态和放在后台算的结果。由 checks/desk.cjs 编
import Foundation

@main @MainActor struct KeyProof {
    struct Problem: Error, CustomStringConvertible { let description: String }
    static var count = 0
    static let d = CalcDesk.now
    static func test(_ message: String,_ yes: @autoclosure () throws -> Bool) throws {
        guard try yes() else {
            let why = (d.panel.isForm ? "\(d.panel.form.values.prefix(8)) 第 \(d.panel.form.selected+1) 格，光标 \(d.panel.form.offset)  " : "") + (d.c.say ?? d.panel.error ?? d.output ?? d.c.line.row.spoken)
            let problem = Problem(description:"\(message)。\(d.panel.page)  \(why)")
            if all { misses += 1; print("没过：\(problem)"); return }
            throw problem
        }
        count += 1
    }
    /// CALC_ALL=1：一处没过也接着往下走，最后一起数
    static let all = ProcessInfo.processInfo.environment["CALC_ALL"] == "1"
    static var misses = 0
    /// 填写页里的一颗键
    static func tap(_ name: String) {
        switch name {
        case "下一格": d.advance()
        case "AC": d.write(.clear)
        case "计算": d.settle(); d.run()
        case "示例": d.toggleExample()
        case "×10ˣ": d.write(.scientific)
        default:
            if name.count == 1, let n = Int(name) { d.write(.digit(n)) }
            else if name.count == 1, name.first!.isUppercase { d.write(.variable(name)) }
            else { d.write(typed:name) }
        }
    }
    static func press(_ names: String...) throws {
        for name in names {
            let keys = d.layout.rows(flat:false).flatMap { $0 }.map { $0.label(d.panel.shift) }
            guard d.panel.page == .keys || d.panel.isForm, let key = keys.first(where:{ $0.text == name || $0.name == name }) else {
                throw Problem(description:"键盘没有 \(name)，\(d.panel.page)。")
            }
            d.perform(key.action)
        }
    }
    static func choose(_ names: String...) throws {
        for name in names {
            guard let i = d.currentOptions.firstIndex(where:{ $0.name == name }) else {
                throw Problem(description:"\(d.panel.page) 没有 \(name)。\(d.currentOptions.map(\.name))")
            }
            d.choose(i)
        }
    }
    static func expect(_ text: String) throws { try test("期望 "+text,d.output == text) }
    static func finish() async throws {
        for _ in 0..<2400 {
            if !d.busy { return }
            try await Task.sleep(nanoseconds:10_000_000)
        }
        throw Problem(description:"计算超时")
    }
    static func restart() {
        d.cancelField(); d.stop(); d.perform(.reset(.all)); d.go(.keys)
    }
    static func main() async {
        do {
            try await exercise()
            guard misses == 0 else { print("没过 \(misses) 项，过了 \(count) 项"); exit(1) }
            print("全过：\(count) 项")
        } catch {
            print("未通过 \(error)")
            exit(1)
        }
    }
    static func exercise() async throws {
        guard CalcDesk.defaults == nil else { throw Problem(description:"请用 checks/desk.cjs 跑，不要碰存着的设置。") }
        restart(); d.prefs.second = true
        try test("键位默认二代",d.prefs.second && d.c.cw)
        try press("1","分数","6","EXE"); try expect("1/6")
        try press("转换"); try expect("0.1666666667")
        try press("转换"); try expect("1/6")
        try press("SHIFT","格式"); try choose("循环小数"); try expect("0.1(6)")
        try press("SHIFT","Ans","+","1","EXE"); try expect("7/6")
        try press("设置")
        try test("用编号打开系统设置",d.shortcut("2") && d.panel.page == .cw(.system))
        try test("选项编号先显示两个选项",d.shortcut("4") && d.currentOptions.map(\.name) == ["开","关"] && d.prefs.hasNumbers)
        try test("选 2 关闭选项编号",d.shortcut("2") && !d.prefs.hasNumbers)
        d.go(.keys); try press("设置")
        try test("隐藏编号时仍可沿原键序打开",d.shortcut("2") && d.shortcut("4") && d.shortcut("1") && d.prefs.hasNumbers)
        d.go(.keys); try press("设置")
        try test("用编号选择 Norm 2",["1","3","3","2"].allSatisfy { d.shortcut($0) })
        d.go(.keys); try press("1","÷","2","0","0","EXE"); try expect("1/200")
        try press("转换"); try expect("0.005")
        try press("转换"); try expect("1/200")
        try press("设置"); try test("用编号选回 Norm 1",["1","3","3","1"].allSatisfy { d.shortcut($0) })
        d.go(.keys); try press("转换"); try expect("5 × 10⁻³")
        try press("7","÷","6","EXE")
        try press("设置"); try choose("计算设置","转换键","转换菜单")
        try test("换成菜单优先",d.prefs.menuFirst)
        d.go(.keys)
        try press("转换"); try test("对于菜单优先，直接按是菜单",d.panel.page == .format)
        try choose("标准"); try press("SHIFT","转换"); try expect("1.166666667")
        try press("设置"); try choose("键位布局","一代键位")
        try test("切换为一代",!d.prefs.second)
        try press("SHIFT","Ans","×","6","EXE"); try expect("7")
        try press("1","÷","4","SHIFT","≈"); try expect("0.25")
        try press("格式"); try choose("标准"); try expect("1/4")
        try press("设置"); try choose("键位布局","二代键位")
        restart()
        try press("SHIFT","e","EXE")
        try test("自然常数 e",abs((d.c.now?.value.d ?? 0) - exp(1.0)) < 1e-13)
        try press("任意底对数","2","→","1","6","EXE"); try expect("4")
        try press("SHIFT","log","1","0","0","EXE"); try expect("2")
        try press("SHIFT","几次根","5","→","3","2","EXE"); try expect("2")
        try press("SHIFT","带分数","3","→","1","↓","2","→","+","SHIFT","带分数","5","→","3","↓","2","EXE")
        try expect("10")
        try press("0",".","1","目录"); try choose("数值计算","循环小数"); try press("6","EXE"); try expect("1/6")
        try press("1","2","目录"); try choose("概率","阶乘"); try press("EXE"); try expect("479001600")
        try press("4","×10ˣ","7","→","分数","3","×10ˣ","8","EXE"); try expect("2/15")
        try press("1","0","SHIFT","倒数","EXE"); try expect("1/10")
        try press("5","目录"); try choose("单位换算","长度","cm → in"); try press("EXE")
        try test("正向换算",abs((d.c.now?.value.d ?? 0)-5/2.54) < 1e-12)
        try press("负号","4","0","目录"); try choose("单位换算","温度","°F → °C"); try press("EXE"); try expect("−40")
        try press("目录"); try choose("科学常数","通用"); d.choose(2); try press("EXE"); try expect("299792458")
        try press("清空","1","2","3","分数","4","5","6","向上")
        try test("分母向上保持屏幕位置",d.c.line.spot.path.last?.slot == 0 && d.c.line.spot.at == 3)
        try press("向下"); try test("分子向下到分母",d.c.line.spot.path.last?.slot == 1)
        try press("SHIFT","⇤"); try test("跳出模板向左",d.c.line.spot.path.isEmpty && d.c.line.spot.at == 0)
        try press("SHIFT","插入","根号","EXE")
        try test("用已有分数做根式",abs((d.c.now?.value.d ?? 0)-sqrt(123.0/456)) < 1e-12)
        restart()
        try press("3","+","4","EXE","8","×","2","EXE","向上")
        try test("向上查历史",d.browse == 0)
        try press("向左","删除","7","EXE"); try expect("10")
        try press("变量"); d.register("A"); try choose("A","调用"); try press("平方","EXE"); try expect("100")
        try press("SHIFT","A","+","2","EXE"); try expect("12")
        try press("1","÷","0","EXE")
        try test("除零显示错误",d.c.say != nil && d.c.now == nil)
        try press("向左")
        try test("返回报错位置",d.c.say == nil && !d.c.line.empty)
        try press("清空","2","+","8","删除","工具"); try choose("撤消"); try press("EXE"); try expect("10")
        try press("清空","工具"); try choose("开启运算验证")
        try press("4","根号","9","→","SHIFT","等号","1","2","EXE"); try expect("True")
        d.go(.cw(.verify)); try choose("<"); try press("1","3","EXE"); try expect("True")
        d.perform(.verify)
        try press("工具"); try choose("分数化简","手动")
        try press("2","3","4","分数","6","7","8","EXE")
        d.perform(.simple); try test("第一次手动化简",d.output?.hasPrefix("117/339") == true)
        d.perform(.simple); try test("第二次手动化简",d.output?.hasPrefix("39/113") == true)
        restart()
        try press("2","+","SHIFT","定积分","x","平方","↓","0","↑","2","EXE"); try await finish()
        try test("行内积分",abs((d.c.now?.value.d ?? 0) - 14.0/3) < 1e-10)
        try press("SHIFT","数值求导","x","平方","→","5","EXE"); try await finish()
        try test("行内求导",abs((d.c.now?.value.d ?? 0) - 10) < 1e-8)
        try press("SHIFT","目录列表"); try choose("求和")
        try press("x","+","1","↓","1","↑","5","EXE"); try await finish(); try expect("20")
        try press("SHIFT","目录列表"); try choose("连乘")
        try press("x","+","1","↓","1","↑","5","EXE"); try await finish(); try expect("720")
        try press("SHIFT","目录列表"); try choose("求和")
        try press("x","↓","1","↑","9","9","9","9","EXE","清空","6","EXE")
        try await Task.sleep(nanoseconds:25_000_000)
        try expect("6")
        try press("2","+","函数")
        try test("函数管理四项",d.currentOptions.map(\.name) == ["f(x)","g(x)","定义 f(x)","定义 g(x)"])
        try choose("定义 f(x)")
        try test("正在定义 f",d.editing?.function == .fx)
        try press("x","平方","+","1","EXE")
        try test("保留进入定义前的未完成算式",d.c.line.row == [.sign(.digit(2)),.sign(.add)])
        try press("函数"); try choose("f(x)"); try press("3","EXE"); try expect("12")
        try press("函数"); try choose("定义 g(x)")
        try press("函数"); try test("只可调用另一个函数",d.currentOptions.map(\.name) == ["f(x)"])
        try choose("f(x)"); try press("x","右括号","×","2","−","x","EXE")
        try press("函数"); try choose("g(x)"); try press("3","EXE"); try expect("17")
        try press("函数"); try choose("定义 f(x)"); try press("清空","1","返回")
        try press("函数"); try choose("f(x)"); try press("3","EXE"); try expect("10")
        try press("清空","目录"); try choose("角度与坐标","Rec")
        try press("2","→","6","0","EXE"); try expect("x=1  y=√3")
        try test("坐标的二次续用",d.c.memory.values["y"]?.exactly == "√3")
        try press("清空","目录"); try choose("角度与坐标","Pol")
        try press("3","→","4","EXE"); try expect("r=5  θ=53.13010235")
        try press("函数"); try choose("定义 f(x)"); try press("清空","7","转换")
        try test("编辑时误按转换不会保存",d.editing?.function == .fx && d.c.line.row == [.sign(.digit(7))])
        try press("返回","函数"); try choose("f(x)"); try press("3","EXE"); try expect("10")
        try press("计算模式"); try test("主屏直达 6",d.shortcut("6") && d.panel.page == .group(.equation))
        try test("方程目录",d.currentOptions.map(\.name) == ["联立方程","多项式","数值求解"])
        try choose("多项式")
        try press("根号","4","→","÷","2","EXE")
        try test("用完整键盘填系数，EXE 去下一格",d.panel.form.values[0].contains("sqrt(") && d.panel.form.selected == 1)
        try press("负号","5","EXE","6","EXE"); try await finish()
        try test("用刚输入的系数求两根",d.panel.report.rows.prefix(2).compactMap { $0.last?.number?.d } == [3,2])
        d.go(.keys)
        try press("清空","1","÷","2","EXE","变量"); d.register("A")
        try test("变量列表恒用 Norm 1",d.currentOptions.first?.detail == "0.5")
        try test("变量列表数字开始编辑",d.shortcut("1") && d.editing != nil)
        try press("EXE")
        try test("编辑 A 后回到变量表",d.panel.page == .memory && d.currentOptions.first?.detail == "1")
        try choose("A"); try test("变量菜单",d.currentOptions.map(\.name) == ["赋值","调用","编辑"])
        try choose("编辑"); try press("7","返回"); try test("取消变量编辑",d.c.memory.read("A").d == 1)
        try choose("A","编辑"); try press("1","÷","2","0","0","EXE")
        try test("极小分数 Norm 1",d.currentOptions.first?.detail == "5 × 10⁻³")
        try choose("A","调用"); try press("×","2","0","0","EXE"); try expect("1")
        d.prefs.io = .lineDecimal
        try press("清空","SHIFT","π","÷","6","EXE")
        d.flipOutput()
        try test("线性输出转换不出现 π",d.output == "0.5235987756")
        d.prefs.io = .math
        try press("清空","2","+","3","SHIFT","虚数单位")
        try test("进入复数保留已经键入的部分",d.panel.page == .form(.complex) && d.panel.form.values.first == "2+3i")
        d.run(); try await finish()
        try test("复数结果",d.panel.report.rows.first?.last?.text == "2 + 3i")
        d.register("B")
        d.go(.keys); try press("变量")
        try test("实数表不丢虚部",d.currentOptions.first(where: { $0.name == "B" })?.detail == "2 + 3i")
        try choose("B","调用"); try press("EXE")
        try test("普通模式防止误读复数",d.c.say?.contains("复数") == true)
        try press("清空","7","EXE")
        d.go(.form(.complex)); tap("AC"); d.panel.form.edit("Ans×2"); d.run(); try await finish()
        try test("实数更新复数界面 Ans",d.panel.report.rows.first?.last?.text == "14")
        d.go(.keys)
        try press("清空","2","SHIFT","复数辐角")
        try test("极坐标入口保留半径",d.panel.page == .form(.complex) && d.panel.form.values.first == "2∠")
        try press("6"); try press("0"); d.run(); try await finish()
        try test("辐角单位跟随 DEG",d.panel.report.rows.first?.last?.text == "1 + √3i")
        restart()
        d.go(.form(.polynomial))
        tap("2")
        try test("不必等所有系数填完，当前格可存值",d.panel.form.canStoreCell(at:0))
        d.storeCell(at:0,in:"B")
        try test("只保存当前格，不改变 Ans",d.c.memory.read("B").d == 2 && d.c.ans == nil)
        tap("下一格"); tap("3"); tap("下一格"); tap("4")
        d.run(); try await finish()
        let originalAnswer = d.c.memory.answer
        try test("方程两行分别携带精确复根",d.panel.report.equationRoots.count == 2)
        d.panel.showRoots(polar:true)
        try test("不重新求解即可切到极坐标",d.panel.report.rows[0].last?.text.contains("√2 ∠ 122.0277601") == true)
        try d.panel.storeRoot(0,in:"A",calc:&d.c)
        try d.panel.storeRoot(1,in:"B",calc:&d.c)
        d.panel.showRoots(polar:false)
        try test("两个复根切换和保存后 Ans 不变",d.c.memory.answer == originalAnswer)
        let env = SciEnvironment(angle:d.c.angle,memory:d.c.memory,ans:d.c.ans)
        let sum = try SciComplex.read("A+B",env:env), product = try SciComplex.read("A*B",env:env)
        try test("两根之和与积仍为精确值",sum.label == "−3/2" && product.label == "2")
        d.panel.prefer(.fixed); d.panel.digits = 2
        let value = try env.value("3/2")
        let checked = SciEntry(verified:true,number:value)
        try test("Fix 不得吞掉表格的验证结论",d.shown(checked) == "True" && checked.number == value)
        try test("同表普通数字应用 Fix",d.shown(SciEntry(value)) == "1.50")
        d.prefs.norm2 = true
        d.store(try env.value("1/200"),in:"A")
        try test("Norm 2 设置下变量仍用 Norm 1",d.prefs.registerText("A",in:d.c.memory) == "5 × 10⁻³")
        d.go(.form(.solver))
        d.panel.form.edit("x=0.001"); tap("下一格"); tap("0")
        d.run(); try await finish()
        try test("Fix 2 下小根不得显示成零",d.panel.report.rows.first?.last.map { d.shown($0) } == "1 × 10⁻³")
        try test("小根保留原值",abs((d.panel.report.rows.first?.last?.number?.d ?? 0)-0.001)<1e-12)
        d.go(.form(.base))
        d.panel.form.edit("2+2"); d.run(); try await finish()
        try test("Fix 下进制 DEC 仍为整数",d.panel.report.rows.first?.last.map { d.shown($0) } == "4")
        try test("其他数值的 Fix 2 设置未被覆盖",d.shown(SciEntry(value)) == "1.50")
        restart()
        d.go(.form(.complex))
        d.panel.form.edit("2+3i"); d.run(); try await finish()
        d.back(); tap("AC"); d.panel.form.edit("4-5i"); d.run(); try await finish()
        try test("复数历史边界",d.panel.replayCount == 2 && d.panel.canGoEarlier && !d.panel.canGoLater)
        d.stepReplay(-1)
        try test("回看旧复数",d.panel.replayText == "2+3i" && d.panel.report.rows.first?.last?.text == "2 + 3i" && !d.panel.canGoEarlier)
        try test("翻看不覆盖 Ans",d.c.complexAns?.real.d == 4 && d.c.complexAns?.imaginary.d == -5)
        d.register("B")
        try test("存下眼前的旧复数，不改变 Ans",d.c.memory.complexValues["B"]?.real.d == 2 && d.c.complexAns?.real.d == 4)
        d.stepReplay(1)
        try test("向下回新复数",d.panel.replayText == "4-5i" && !d.panel.canGoLater)
        d.stepReplay(-1); d.editReplay(atStart:false); try press("+","1"); d.run(); try await finish()
        try test("复数从末尾重放",d.panel.replayText == "2+3i+1" && d.c.complexAns?.real.d == 3)
        d.editReplay(atStart:true); tap("1")
        try test("复数从开头重放",d.panel.form.values.first == "12+3i+1" && d.panel.form.offset == 1)
        d.stepReplay(-1); d.stepReplay(-1); d.stepReplay(1); d.stepReplay(1)
        try test("从历史返回未算的草稿",d.panel.isForm && d.panel.form.values.first == "12+3i+1" && d.panel.form.offset == 1)
        d.go(.home); d.go(.form(.base))
        d.panel.form.edit("2+2"); d.run(); try await finish(); d.back()
        d.panel.form.choose(0,1); tap("AC"); d.panel.form.edit("1F+1"); d.run(); try await finish()
        d.stepReplay(-1)
        try test("DEC 旧式使用当时的进制",d.panel.replayText == "DEC  2+2" && d.panel.report.ans?.d == 4)
        d.stepReplay(1)
        try test("向下查 HEX 原算式",d.panel.replayText == "HEX  1F+1" && d.panel.report.ans?.d == 32)
        d.back(); tap("AC"); d.stepReplay(-1)
        try test("清空输入后仍可查进制历史",d.panel.report.ans?.d == 32 && d.panel.page == .result)
        d.go(.home); d.go(.form(.base))
        try test("主屏清进制历史，保留 Ans",d.panel.replayCount == 0 && d.c.ans?.d == 32)
        d.go(.form(.complex))
        try test("主屏同时清复数历史",d.panel.replayCount == 0)
        d.panel.form.edit("3+i"); d.run(); try await finish(); d.go(.keys)
        d.go(.cw(.io)); d.perform(.io(.line)); d.go(.form(.complex))
        try test("改变输入输出时清复数历史",d.panel.replayCount == 0)
        restart()
        try press("2","+","2","EXE","3","+","3","EXE","清空","清空","向上")
        try test("AC 连按仍可翻看历史",d.browse == 1)
        d.go(.home); d.go(.keys)
        try press("1","EXE")
        try test("主屏清普通历史",d.c.past.isEmpty)
        try press("2","EXE","计算模式"); d.go(.keys); try press("3","EXE")
        try test("切换模式前的结果不会重新进入历史",d.c.past.isEmpty && d.c.ans?.d == 3)
        restart()
        try press("7","EXE")
        d.go(.form(.solver))
        d.panel.form.edit("x^2=9"); tap("下一格"); d.panel.form.edit("10^28")
        d.run(); try await finish()
        try test("一轮用尽保留方程，试值不覆盖答案",d.panel.solverPause != nil && d.panel.isForm && d.c.ans?.d == 7 && d.c.memory.read("x").d == 0)
        d.back()
        try test("退出求解原样保留初值",d.panel.solverPause == nil && d.panel.form.values == ["x^2=9","10^28"])
        d.run(); try await finish()
        guard let pause = d.panel.solverPause else { throw Problem(description:"未出现继续求解") }
        d.run(continuing:pause); try await finish()
        try test("接着上次试值求解",d.panel.page == .result && d.panel.solverPause == nil && d.c.ans?.d == 3 && d.c.memory.read("x").d == 3)
        d.back()
        try test("求解完成尚可换初值重算",d.panel.form.values == ["x^2=9","10^28"])
        d.run(); try await finish(); d.go(.home)
        try test("切换模式后不继续旧问题",d.panel.solverPause == nil && d.panel.page == .home)
        restart()
        try press("设置"); try choose("系统设置","语言","English")
        try test("英文菜单",d.tr("计算模式") == "Calculator modes" && d.tr("分数") == "Fraction")
        d.go(.keys); try press("SHIFT","关机")
        try test("关机锁定",d.sleeping && d.c.ans == nil && d.c.memory.functions.isEmpty)
        d.perform(.key(.digit(1))); try test("关机时忽略键盘",d.c.line.empty)
        try press("ON"); try test("开机进入主屏",d.panel.page == .home && d.prefs.english)
        d.perform(.reset(.all)); d.go(.keys)
        try test("恢复默认",!d.prefs.english && d.prefs.second)
        d.go(.settings); try choose("系统设置")
        try test("按键音和震动排在最后，不占原来的编号",d.currentOptions.suffix(2).map(\.name) == ["按键音","按键震动"])
        try choose("按键音","关"); try test("关掉按键音",!d.prefs.sound && d.prefs.haptic)
        d.go(.settings); try choose("系统设置","按键震动","关"); try test("关掉按键震动",!d.prefs.haptic)
        d.perform(.reset(.all)); try test("恢复默认后都开着",d.prefs.sound && d.prefs.haptic)
        try hardware()
        try quiet()
        try pad(); try await beside(); try await reviewed()
        try await deep()
        try await turning()
        try await fields(); try await touch(); try await inside(); try await twin(); try numbers(); try await decimals(); try await review()
        let homes = d.layout.apps.prefix(12)
        for app in homes {
            d.go(.home)
            try test("主屏 "+app.name, d.shortcut(app.shortcut) && d.panel.page == app.page)
        }
    }
    /// 外接键盘走的那一条路
    static func hardware() throws {
        restart()
        for ch in "1/2+sqrt(9)" { d.hear(.text(String(ch))) }
        d.hear(.enter); try expect("7/2")
        try test("复制结果",d.hear(.copy) && CalcClip.text == "7/2")
        d.hear(.escape); try test("Esc 先清这一行",d.c.line.empty && d.c.now == nil)
        try test("已经空了，Esc 不收",!d.hear(.escape))
        d.hear(.paste("2^10")); d.hear(.enter); try expect("1024")
        for ch in "Ans+1" { d.hear(.text(String(ch))) }
        try test("敲 Ans 不会变成变量 A",d.c.line.row == [.sign(.ans),.sign(.add),.sign(.digit(1))])
        d.hear(.enter); try expect("1025")
        for ch in "A+ 2nCr1" { d.hear(.text(String(ch))) }
        try test("变量 A 和 nCr 照旧",d.c.line.row.first == .sign(.variable("A")) && d.c.line.row.contains(.sign(.nCr)))
        d.hear(.escape)
        d.hear(.text("5")); d.hear(.text("7")); d.hear(.delete); d.hear(.enter); try expect("5")
        d.hear(.text("8")); d.hear(.text("9")); d.hear(.undo); d.hear(.enter); try expect("8")
        try test("功能键的字符不当字收",!d.hear(.text("\u{F704}")) && !d.hear(.text("")))
        try test("算式这一屏不收 Tab",!d.hear(.tab(back:false)))
        d.go(.home); try test("主屏按编号进模式",d.hear(.text("6")) && d.panel.page == .group(.equation))
        d.hear(.escape); try test("Esc 退回上一层",d.panel.page == .home)
        d.go(.form(.polynomial)); tap("AC")
        d.hear(.text("1")); d.hear(.tab(back:false)); d.hear(.text("-")); d.hear(.text("5")); d.hear(.tab(back:false)); d.hear(.text("6"))
        try test("Tab 换格",Array(d.panel.form.values.prefix(3)) == ["1","−5","6"])
        d.hear(.tab(back:true)); try test("Shift Tab 退回一格",d.panel.form.selected == 1)
        CalcPop.now.grow(from:.zero,[.init("一") {}]); d.hear(.escape)
        try test("单子开着，Esc 只收单子",!CalcPop.now.open && d.panel.page == .form(.polynomial))
        d.go(.keys); d.perform(.off); d.hear(.text("1"))
        try test("关机时外接键盘也不收",d.sleeping && d.c.line.empty)
        d.hear(.enter); try test("回车开机",!d.sleeping)
        restart()
    }
    static func say(_ text: String) { for ch in text { d.hear(.text(String(ch))) } }
    static var a: CalcValue { d.c.memory.read("A") }
    /// 存数、撤消、换角度单位、复制再粘回来，都不能悄悄换掉一个数
    static func quiet() throws {
        restart(); d.change(.degree)
        say("1→A"); d.hear(.enter); say("A+1→A"); d.hear(.enter)
        try test("A+1→A 加一次",a.d == 2)
        d.press(.angle); try test("换单位不再加一次",a.d == 2 && d.output == "2")
        d.press(.angle); say("7"); d.hear(.undo); try test("撤消不再加一次",a.d == 2 && d.output == "2")
        d.press(.angle); try test("撤消以后换单位也不加",a.d == 2); d.press(.angle)
        say("sin(30)→A"); d.hear(.enter); d.press(.angle); try test("换单位，存的数跟着答案换",abs(a.d-sin(30)) < 1e-12)
        d.press(.angle); try test("换回来",abs(a.d-0.5) < 1e-12)
        restart(); say("3→x:4→y"); d.hear(.enter); d.hear(.enter); d.hear(.paste("pol(x,y)")); d.hear(.enter); let polar = d.output
        d.press(.angle); try test("Pol 换单位从原来的 x、y 算",d.c.memory.read("x").d == 5 && d.output != polar); d.press(.angle); try expect(polar ?? "")
        restart(); say("1→A"); d.hear(.enter); say("A+1→A"); d.hear(.enter); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:10)); d.press(.angle)
        try test("后来改过的变量不动",a.d == 10); d.press(.angle)
        restart(); say("Ran#"); d.hear(.enter); let roll = d.output; d.press(.angle); try test("随机数换单位不重抽",roll != nil && d.output == roll); d.press(.angle)
        restart(); say("1+1"); d.hear(.enter); d.receive(CalcValue(CalcRatio(whole:9))); d.hear(.undo); say("+1"); d.hear(.enter); try expect("3")
        restart(); d.editExpression(function:.fx); d.press(.variable("x")); d.press(.add); d.hear(.text("Ran#")); d.saveField(); d.go(.keys)
        d.hear(.paste("f(1)")); d.hear(.enter); let hidden = d.output; d.press(.angle); try test("f 里的随机数也不重抽",hidden != nil && d.output == hidden); d.press(.angle)
        restart(); d.editExpression(function:.fx); d.hear(.text("sin(x)")); d.saveField(); d.editExpression(function:.gx); d.hear(.text("Ran#")); d.saveField(); d.go(.keys)
        d.change(.degree); d.hear(.paste("f(30)")); d.hear(.enter); try expect("1/2"); d.press(.angle)
        try test("没用到的 g 有随机数，f 照样换算",abs((d.c.now?.value.d ?? 0)+0.98803162409) < 1e-9); d.press(.angle)
        restart(); d.editExpression(function:.fx); d.press(.variable("x")); d.press(.add); d.hear(.text("Ran#")); d.saveField(); d.go(.keys)
        d.hear(.paste("f(1)")); d.hear(.enter); let first = d.output; d.c.memory.functions[.fx] = [.sign(.variable("x"))]; d.press(.angle)
        try test("改掉 f 以后换单位也不重抽",first != nil && d.output == first); d.press(.angle)
        restart(); d.hear(.paste("pol(1-sin(90),1-sin(90))")); d.hear(.enter); try test("原点没有极角",d.c.memory.values["y"] == nil)
        d.press(.angle); try test("离开原点就有了",abs((d.c.memory.values["y"]?.d ?? 0) - .pi/4) < 1e-9)
        d.press(.angle); try test("回到原点又没有了",d.c.memory.values["y"] == nil)
        restart(); d.hear(.paste("pol(3,4)")); d.hear(.enter); d.c.memory.values["y"] = CalcValue(CalcRatio(whole:99)); d.press(.angle)
        try test("后来改过的 y 不动",d.c.memory.read("y").d == 99 && d.c.memory.read("x").d == 5); d.press(.angle)
        restart(); say("12"); d.press(.angle); let now = d.c.angle; d.hear(.undo)
        try test("撤消不改角度单位",d.c.angle == now && d.c.line.row == [.sign(.digit(1))]); d.press(.angle)
        restart(); say("3="); try expect("3"); say("+4="); try expect("7")
        d.editExpression(variable:"B"); say("5="); try test("改变量时 = 就是存",d.editing == nil && d.c.memory.read("B").d == 5)
        d.editExpression(variable:"B"); let unit = d.c.angle; d.press(.angle)
        try test("改变量时不换单位",d.c.angle == unit); d.cancelField()
        restart(); say("1+1="); d.hear(.escape); d.hear(.up); try test("翻到旧的一行",d.browse != nil)
        d.hear(.escape); try test("Esc 退出翻看",d.browse == nil)
        say("si"); d.hear(.escape); try test("Esc 清掉敲了一半的字",d.c.word.isEmpty)
        for (text,answer) in [("1 2/3","5/3"),("12 3/4","51/4"),("0.(3)","1/3"),("0.1(6)","1/6"),("1\u{202F}234/5","1234/5"),("1 234/5","1234/5"),("1,234","1234"),("2(3)","6")] {
            restart(); d.hear(.paste(text)); d.hear(.enter); try expect(answer)
        }
        restart(); d.prefs.comma = true; d.prefs.group = true
        for sum in ["1/8","12345/8","1.234*10^20"] {
            d.hear(.escape); d.hear(.escape); say(sum); d.hear(.enter); d.panel.format = .decimal
            guard let shown = d.output, let was = d.c.now?.value.d else { throw Problem(description:sum) }
            d.hear(.copy); d.hear(.escape); d.hear(.paste(CalcClip.text ?? "")); d.hear(.enter)
            try test("逗号小数点复制再粘 "+shown,abs((d.c.now?.value.d ?? 0)-was) <= abs(was)*1e-9)
        }
        d.go(.form(.stats)); tap("AC"); d.hear(.paste("0,125")); try test("表单里也一样",d.panel.form.values.first == "0.125")
        restart()
        d.go(.form(.polynomial)); tap("AC")
        d.padSend(.key(.variable("A"))); d.padSend(.key(.variable("C")))
        try test("A × C 不是清空",d.panel.form.values.first == "AC")
        d.go(.form(.polynomial)); say("3"); d.hear(.text("="))
        try test("系数里不写等号",d.panel.form.values.first == "3")
        d.stop(); restart()
    }
    /// 套得很深的式子不能把栈撑爆。检查是不优化编的，跟别人在 Xcode 里直接运行的一样
    static func deep() async throws {
        restart(); say(String(repeating:"(",count:70)+"5"); d.hear(.enter); try await finish()
        try test("七十层括号",d.output == "5" || d.c.say != nil)
        for (sum,answer) in [("integral(1/(1+1/(1+x)),0,1)",1-log(1.5)),("integral(exp(-x^2/2)/√(2π),0,1)",0.341344746068543),("sum(1/(1+1/(1+x)),1,5)",2.0/3+3.0/4+4.0/5+5.0/6+6.0/7)] {
            restart(); d.hear(.paste(sum)); d.hear(.enter); try await finish()
            guard let v = d.c.now?.value.d else { throw Problem(description:"没算出来 "+sum+"  "+(d.c.say ?? "")) }
            try test(sum,abs(v-answer) < 1e-8)
        }
        d.go(.form(.integral)); tap("AC"); d.panel.form.insert("1/(1+1/(1+1/(1+x)))")
        for n in ["0","1"] { tap("下一格"); tap(n) }
        tap("计算"); try await finish()
        try test("定积分表单",d.panel.page == .result)
        // 算到一半不要了，马上停，不接着占着处理器
        restart(); d.hear(.paste("sum(sin(x)*cos(x)*exp(1/x)/ln(x+1),1,9999)")); d.hear(.enter); let begun = Date()
        d.hear(.escape); try test("取消不用等",!d.busy && Date().timeIntervalSince(begun) < 0.3)
        restart()
    }
    /// 长求和亮着的时候换单位：不卡，算完单位和答案都对；半路不要了，单位照新的
    static func turning() async throws {
        func sum(_ rad: Bool) -> Double { (1...9999).reduce(0.0) { $0+sin(Double($1)*(rad ? 1 : .pi/180))/Double($1) } }
        func near(_ x: Double) -> Bool { abs((d.c.now?.value.d ?? .nan)-x) < 1e-6 }
        restart(); d.change(.degree); d.hear(.paste("sum(sin(x)/x,1,9999)")); d.hear(.enter); try await finish()
        try test("长求和",near(sum(false)))
        let start = Date(); d.press(.angle); try test("换单位不卡住",Date().timeIntervalSince(start) < 0.1 && d.busy)
        try await finish(); try test("换完重算",d.c.rad && near(sum(true)))
        d.go(.cw(.units)); guard let i = d.currentOptions.firstIndex(where:{ $0.action == .angle(.degree) }) else { throw Problem(description:"没有角度单位") }
        d.choose(i); try await finish(); try test("在设置里换也重算",!d.c.rad && near(sum(false)))
        d.press(.angle); d.hear(.text("5")); try test("半路接着写，单位照新的",d.c.rad && !d.busy && d.c.line.row == [.sign(.digit(5))])
        d.hear(.undo); try await finish(); d.press(.angle); try await finish()
        let was = d.c.rad; d.press(.angle); d.store(CalcValue(CalcRatio(whole:7)),in:"A"); try await finish()
        try test("换单位换到一半存的数留得住",a.d == 7 && d.c.rad != was)
        restart(); d.change(.degree); d.hear(.paste("sum(sin(x)/x,1,9999)")); d.hear(.enter); try await finish(); d.press(.angle); d.hear(.undo); try await finish()
        try test("换到一半撤消，单位还是新的",d.c.rad && !d.busy)
        d.change(.degree); try await finish()
        d.hear(.escape); d.hear(.escape); d.change(.degree); say("1/59"); d.hear(.enter); d.panel.format = .recurring
        d.hear(.copy); d.hear(.escape); d.hear(.paste(CalcClip.text ?? "")); d.hear(.enter); try test("58 位循环节粘回来",d.output == "1/59")
        d.go(.form(.solver)); d.panel.form.focus(1); tap("AC"); try test("初值栏里不写等号",!d.writesEquals)
        d.panel.form.focus(0); try test("方程栏里写等号",d.writesEquals)
        restart(); d.prefs.comma = true; d.go(.form(.stats)); tap("AC"); d.hear(.paste("0,125\n0,250"))
        try test("两行逗号小数还是两个数",d.panel.form.values.first == "0.125,0.250")
        d.prefs.comma = true; d.go(.form(.sheet)); tap("AC"); d.panel.form.focus(0); d.hear(.paste("1,5\r\n2,5"))
        let cells = d.panel.form.values.filter { !$0.isEmpty }; try test("Windows 表格的换行不多出空行",cells == ["1.5","2.5"])
        restart()
    }
    /// iPad 键盘一直在旁边：菜单开着的时候，不能改到菜单后面那一行
    static func pad() throws {
        restart(); say("12+34"); let line = d.c.line.row
        d.go(.cw(.list))
        for action: CWAction in [.key(.back),.insert,.boundary(false),.equality,.approximate] {
            try test("菜单里没用的键淡下去",!d.padTakes(action)); d.padSend(action)
        }
        try test("后面那一行没动",d.c.line.row == line && !d.c.verify && !d.c.inserting && d.panel.page == .cw(.list))
        d.padHear(.delete); try test("外接键盘的删除只退菜单",d.c.line.row == line)
        d.go(.home); try test("主屏上编号对得上的键才亮",d.layout.apps.allSatisfy { app in app.shortcut.isEmpty || d.answers(app.shortcut) })
        d.go(.cw(.tools)); let list = d.currentOptions
        for i in 0..<9 { try test("工具里第 \(i+1) 项",d.padTakes(.key(.digit(i+1))) == (i < list.count && !list[i].disabled)) }
        d.go(.form(.complex)); try test("复数没有历史，上下键不亮",!d.padTakes(.key(.down)))
        d.go(.form(.simultaneous)); try test("方程组的上下键照样走行",d.padTakes(.key(.down)))
        d.go(.form(.polynomial)); try test("只有一行系数，上下键淡着，OK 还亮",!d.padTakes(.key(.down)) && !d.padTakes(.key(.up)) && d.padTakes(.ok))
        restart()
    }
    /// 键盘和表单、菜单、结果同时在屏幕上，每颗键都要写对地方、写成对的字
    static func beside() async throws {
        func form(_ tool: SciTool,_ fill: () -> Void = {}) { restart(); d.go(.form(tool)); d.panel.form.clearData(); fill() }
        func cell(_ keys: CWAction...) throws -> Double {
            for k in keys { try test("表单里能按 \(k)",d.padTakes(k)); d.padSend(k) }
            return try SciEnvironment(angle:.degree,memory:d.c.memory,ans:d.c.ans).value(d.panel.form.values[d.panel.form.selected]).d
        }
        func n(_ i: Int) -> CWAction { .key(.digit(i)) }
        func near(_ a: Double,_ b: Double) -> Bool { abs(a-b) < 1e-9*max(1,abs(b)) }
        let ten = CWAction.key(.scientific), letterA = CWAction.key(.variable("A"))
        // 写进格子的字
        form(.polynomial); try test("2e+1 里的 e 是自然常数",near(try cell(n(2),.key(.e),.key(.add),n(1)),2*exp(1.0)+1))
        form(.polynomial); try test("数字后面的 ×10ˣ",try cell(n(2),ten,n(3)) == 2000)
        form(.polynomial); try test("空格子里的 ×10ˣ 是 1 × 10³",try cell(ten,n(3)) == 1000)
        form(.polynomial); try test("括号后面的 ×10ˣ",try cell(.key(.open),n(1),.key(.add),n(2),.key(.close),ten,n(3)) == 3000)
        form(.polynomial); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2))
        try test("A 后面的 sin 不是反正弦",near(try cell(letterA,.key(.call(.sin)),n(3),n(0),.key(.close)),1))
        form(.polynomial); d.c.memory.values["E"] = CalcValue(CalcRatio(whole:3)); try test("2E1 里的 E 是变量",try cell(n(2),.key(.variable("E")),.key(.mul),n(1)) == 6)
        form(.base); d.panel.form.choose(0,1); d.padSend(n(1)); d.padSend(.key(.variable("E"))); try test("十六进制的 1E 还是一个数",d.panel.form.values.first?.hasSuffix("1E") == true)
        form(.sheet); tap("="); tap("B"); tap("1"); tap("×10ˣ"); try test("B1 × 10ˣ 不会写成 B1E",d.panel.form.values[0].contains("B1×") && !d.panel.form.values[0].contains("E"))
        form(.complex); for k: CWAction in [.key(.e),.imaginary] { d.padSend(k) }; tap("计算"); try await finish()
        let turned = d.panel.report.complexValue?.number; try test("复数里 e 后面接 i",d.panel.page == .result && turned?.re == 0 && near(turned?.im ?? 0,exp(1.0)))
        form(.matrix); func line() -> Int? { d.panel.form.fields.firstIndex { $0.id == "linearExpression" } }
        for i in SciForm.matrixOps.indices where line() == nil { d.panel.form.choose(0,i) }
        d.panel.form.focus(line() ?? 0); d.padSend(.key(.ans)); try test("印着 Ans 的键写 Ans",line() != nil && d.panel.form.values[line()!] == "Ans" && d.panel.form.marks.contains { $0.text == "MatAns" })
        form(.polynomial); for k: CWAction in [n(5),.key(.factorial),.key(.percent)] { try test("阶乘和百分号写得进格子",d.padTakes(k)); d.padSend(k) }; try test("5!% 照写的留着",d.panel.form.values[0] == "5!%")
        form(.base); d.panel.form.choose(0,1); try test("十六进制里能写别的进制",Set(["d","h","b","o"]).isSubset(of:d.panel.form.marks.map(\.text)))
        // ×10ˣ 先跟前面那个数结合，跟主屏一样
        let two: [CWAction] = [.key(.open),n(1),.key(.add),n(1),.key(.close)]
        for tool: SciTool in [.table,.polynomial,.complex,.sheet] {
            form(tool); if tool == .sheet { tap("=") }
            for k in [n(8),.key(.div)]+two+[ten,n(3)] { d.padSend(k) }
            let s = d.panel.form.values[0], v = tool == .complex ? try SciComplex.evaluate(s,env:.init()).re : tool == .sheet ? try SciSheet(d.panel.form.entries,.init()).values()["A1"]?.d ?? 0 : try SciEnvironment().value(s).d
            try test("8÷(1+1) ×10ˣ 3 在\(tool.rawValue)里是 0.004",near(v,0.004))
        }
        form(.complex); for k in two+[ten,.key(.minus),n(3),.key(.right),.imaginary] { d.padSend(k) }
        let small = try SciComplex.evaluate(d.panel.form.values[0],env:.init()); try test("10 的负 3 次方后面的 i 不进指数",near(small.im,0.002) && small.re == 0)
        try test("手写的 10^−3i 也一样",near(try SciComplex.evaluate("10^−3i",env:.init()).im,0.001) && SciComplex.evaluate("2^−3^2",env:.init()).re == pow(2,-9))
        // 一颗键写下几个字，⌫ 一下全撤掉
        for tool: SciTool in [.table,.complex] {
            form(tool); for k in [n(5),.key(.add),ten,.key(.back),n(3)] { d.padSend(k) }; try test("撤掉 ×10ˣ 不留下 1",d.panel.form.values[0] == "5+3")
            form(tool); for k in [n(1),ten,.key(.back)] { d.padSend(k) }; try test("自己敲的 1 不跟着撤",d.panel.form.values[0] == "1")
            form(tool); for k in [n(2),.key(.e),.key(.back),n(3)] { d.padSend(k) }; try test("撤掉 e 不留下括号",d.panel.form.values[0] == "23")
        }
        form(.sheet); tap("="); d.padSend(n(2)); tap("E"); d.padSend(.key(.back)); try test("撤掉列名 E",d.panel.form.values[0] == "=2")
        tap("E"); tap("3"); d.panel.form.entries["E3"] = "7"; try test("表格里 2E3 是两倍的 E3",try SciSheet(d.panel.form.entries,.init()).values()["A1"]?.d == 14)
        // 回头改的时候也不能连成别的
        form(.table); for k: CWAction in [.key(.e),.key(.add),n(1),.key(.left),.key(.left),.key(.left),n(2)] { d.padSend(k) }
        try test("在 e+1 前面补一个 2",near(try SciEnvironment().value(d.panel.form.values[0]).d,2*exp(1.0)+1))
        form(.table); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2)); for k: CWAction in [.key(.call(.sin)),n(3),n(0),.key(.close),.boundary(false),letterA] { d.padSend(k) }
        try test("在 sin 前面补一个 A",near(try SciEnvironment(angle:.degree,memory:d.c.memory).value(d.panel.form.values[0]).d,1))
        for s in ["2(e)","2(E)"] {                                            // 矩阵和复数是另外两种读法
            var memory = CalcMemory(); memory.values["E"] = CalcValue(CalcRatio(whole:3)); let env = SciEnvironment(angle:.degree,memory:memory), want = s == "2(e)" ? 2*exp(1.0) : 6
            guard case .scalar(let v) = try SciLinearTerm.evaluate(s,env:env,read:{ _ in throw SciLinearTerm.mismatch }) else { throw SciLinearTerm.mismatch }
            try test("\(s) 三种读法一样",near(v.d,want) && near(try SciComplex.evaluate(s,env:env).re,want) && near(try env.value(s).d,want))
        }
        // 三位一分隔的数不是带分数
        for (s,value) in [("10 000/250",40.0),("1 234 567/100",12345.67),("10 500/250",42),("1 000 000/250",4000)] { try test(s,near(try SciEnvironment().value(s).d,value)) }
        // 粘进格子的数
        form(.stats); let clock = ContinuousClock.now; d.hear(.paste(Array(repeating:"1 2/3",count:20000).joined(separator:"\n")))
        try test("一次粘得太多，马上就说",d.panel.error == "一次粘贴的内容过长。" && ContinuousClock.now-clock < .milliseconds(500))
        for (text,value) in [("1 2/3",5.0/3),("−1 2/3",-5.0/3),("0.1(6)",1.0/6),("2.5 × 10⁻³",0.0025),("5²",25),("1\u{202F}234",1234)] {
            form(.polynomial); d.hear(.paste(text)); let v = try SciEnvironment(memory:d.c.memory).value(d.panel.form.values[0]).d
            try test("粘进格子的 "+text,near(v,value))
        }
        form(.polynomial); d.hear(.text("1 2/3")); try test("在格子里敲的带分数",near(try SciEnvironment(memory:d.c.memory).value(d.panel.form.values[0]).d,5.0/3))
        form(.complex); d.hear(.paste("1 2/3")); tap("计算"); try await finish(); try test("复数里也认带分数",near(d.panel.report.complexValue?.number.re ?? 0,5.0/3))
        form(.stats); d.hear(.paste("1 1/2\n2 1/2")); try test("一列带分数还是原来的数",SciData.split(d.panel.form.values[0]).map { try? SciEnvironment(memory:d.c.memory).value($0).d } == [1.5,2.5])
        form(.polynomial); d.prefs.comma = true; d.hear(.paste("0,(3)")); try test("逗号后面直接是循环节",near(try SciEnvironment(memory:d.c.memory).value(d.panel.form.values[0]).d,1.0/3))
        // 走格子
        form(.stats); try d.panel.form.openGrid(); for (i,k) in [1,2,3].enumerated() { if i > 0 { d.padSend(.key(.down)) }; d.padSend(n(k)) }
        d.panel.form.closeGrid(); try test("一行行往下填，每一行都留得住",SciData.split(d.panel.form.entries["line0"] ?? "") == ["1","2","3"])
        form(.stats); try d.panel.form.openGrid(); for (i,k) in [1,2,3].enumerated() { if i > 0 { for _ in d.panel.form.grid!.columns.dropFirst() { d.padHear(.tab(back:false)) }; d.padHear(.tab(back:false)) }; d.padSend(n(k)) }
        d.panel.form.closeGrid(); try test("Tab 走到底也是添一行",SciData.split(d.panel.form.entries["line0"] ?? "") == ["1","2","3"])
        form(.stats); try d.panel.form.openGrid(); for _ in 0..<5 { d.padSend(.key(.down)) }; try test("空着的一行不再往下添",d.panel.form.grid?.count == 1)
        form(.stats); say("10,20"); tap("示例"); try d.panel.form.openGrid(); for _ in 0..<6 { d.padSend(.key(.down)) }; tap("示例")
        try test("看示例走到了底，还原还是自己的数",d.panel.form.values[0] == "10,20")
        form(.stats); try d.panel.form.openGrid(); for k in [3,1,2] { d.padSend(n(k)); d.padSend(.key(.down)) }
        for column in 0..<2 {
            d.panel.form.focus(column); try d.panel.form.sortColumn(descending:false,env:.init())
            try test("底下空着一行也能排序",d.panel.form.grid?.count == 4 && d.panel.form.grid?.blank(3) == true)
        }
        try test("排好的顺序",d.panel.form.grid?.row(0).first == "1" && d.panel.form.grid?.row(2).first == "3")
        form(.stats); try d.panel.form.openGrid(); var seen = [Int](); for _ in 0..<4 { d.padSend(.ok); seen.append(d.panel.form.selected) }; try test("空着的一行里 OK 来回走",seen == [1,0,1,0])
        form(.binomialPD); say(Array(repeating:"1",count:45).joined(separator:",")); try d.panel.form.openGrid(); d.panel.form.focus(44); d.padSend(n(5)); d.padSend(.key(.down)); let limit = d.panel.error
        d.padSend(n(7)); d.hear(.text("7")); d.hear(.paste("7")); try test("行数满了，接着敲的数不接到最后一格后面",limit != nil && d.panel.error == limit && d.panel.form.values[44] == "5")
        d.padSend(.key(.back)); d.padSend(n(6)); try test("退一格就又能写",d.panel.error == nil && d.panel.form.values[44] == "6")
        form(.complex); d.padSend(n(1)); for k: CWAction in [.key(.down),.key(.up)] { try test("只有一格，上下键淡着",!d.padTakes(k)) }
        d.padHear(.tab(back:false)); d.padSend(n(2)); try test("只有一格，按 Tab 接着写",d.panel.form.values[0] == "12")
        for by in [-1,1] { try test("只有一格，翻页键淡着",!d.padTakes(.pageBy(by))) }
        d.padSend(.ok); try await finish(); try test("只有一格，OK 就是算，得 \(d.panel.report.rows.first?.last?.text ?? "")",d.panel.page == .result && d.panel.report.rows.first?.last?.text == "12")
        form(.complex); d.padSend(n(1)); d.padSend(.key(.frac)); d.padSend(n(2)); d.padSend(.ok); try test("光标还在分母里，OK 先走出来",d.panel.isForm && d.writing.spot.path.isEmpty)
        form(.simultaneous); try test("方程组第一行只能往下翻",!d.padTakes(.pageBy(-1)) && d.padTakes(.pageBy(1))); d.padSend(.pageBy(1)); try test("翻到底了换成只能往上",d.padTakes(.pageBy(-1)) && !d.padTakes(.pageBy(1)))
        form(.matrix); let groups = d.panel.form.layout.groups
        if groups.count > 1, groups[0].columns > 1 { d.panel.form.focus(groups[0].fields.count-1); d.padSend(.key(.down)); let at = d.panel.form.selected; d.padSend(.key(.up)); try test("换到下一组再回来，还是原来那格",at >= groups[0].fields.count && d.panel.form.selected == groups[0].fields.count-1) }
        // 结果开着的时候
        restart(); say("5+6"); d.go(.form(.complex)); d.panel.form.clearData(); say("3+4i"); tap("计算"); try await finish(); let was = d.c.ans?.d
        d.go(.memory); d.register("B"); try test("从结果点开变量再存，存的是这份结果",d.c.memory.complexValues["B"]?.number.im == 4 && d.c.ans?.d == was)
        d.padSend(.key(.clear)); try test("AC 收到结果为止",d.panel.page == .result)
        restart(); say("9*11"); d.hear(.enter); say("5+6"); d.go(.form(.polynomial)); d.panel.form.clearData(); for (i,s) in ["1","-5","6"].enumerated() { d.panel.form.focus(i); say(s) }
        tap("计算"); try await finish(); d.go(.memory); d.c.memory.values["B"] = nil; d.register("B"); try test("两个根没有哪一个就是答案，不拿别的数顶替",d.c.memory.values["B"] == nil && d.panel.error != nil)
        form(.polynomial); for (i,s) in ["1","0","1"].enumerated() { d.panel.form.focus(i); say(s) }
        d.change(.degree); tap("计算"); try await finish(); d.press(.angle)
        try test("复根的单位跟着算的时候",d.panel.report.equationRoots.values.first?.angle == .degree && d.c.angle == .radian); d.press(.angle)
        form(.complex); d.go(.cw(.setting(.polar))); if let i = d.currentOptions.firstIndex(where:{ if case .setting(.polar,true) = $0.action { true } else { false } }) { d.choose(i) }
        try test("复数格式改成极坐标，设置存下了",d.prefs.polar)
        while !d.panel.isForm, !d.panel.stack.isEmpty { d.back() }
        try test("底下那张表单也跟着改",d.panel.form.tool == .complex && d.panel.isForm && d.panel.form.choice("polarResult") == 1)
        // 算式这一屏
        restart(); d.prefs.manual = true; say("8/12"); d.hear(.enter); d.go(.cw(.factor)); d.factorKey("5"); d.factorKey("EXE"); let wrong = d.panel.error
        d.factorKey("AC"); d.factorKey("4"); d.factorKey("EXE"); try test("填错一次公因数，再填对的照样约",wrong != nil && d.panel.page == .keys && d.output?.hasPrefix("2/3") == true)
        restart(); d.editExpression(function:.fx); d.press(.variable("A")); d.press(.call(.cos)); d.press(.variable("x")); d.saveField()
        d.go(.form(.table)); d.go(.keys); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2)); d.change(.degree)
        let text = try d.c.memory.functions[.fx]?.formulaText() ?? ""
        try test("A cos(x) 写成字再读回来还是 A cos(x)",near(try SciEnvironment(angle:.degree,memory:d.c.memory).function(text).value(60).d,1))
        restart(); say("5->A"); d.hear(.enter); try test("一颗一颗敲 -> 是存进变量",a.d == 5)
        restart(); say("RanInt#(1,2)+0Ran#"); d.hear(.enter); try test("一个字一个字敲的随机数",[1,2].contains(d.c.now?.value.d))
        restart(); d.c.setVerification(true); say("1<=2"); d.hear(.enter); try test("敲 <= 是小于等于",d.c.line.row.contains(.sign(.cw(.relation(.atMost)))) && d.c.say == nil)
        restart(); d.prefs.comma = true; say("0,5+1"); d.hear(.enter); try test("小数点设成逗号，敲逗号就是小数点",d.c.now?.value.d == 1.5)
        say("log(2,8)"); d.hear(.enter); try test("括号里的逗号还是分隔",d.c.now?.value.d == 3)
        restart(); d.prefs.comma = true; d.change(.degree); say("log(sin(0,5),8)"); d.hear(.enter)
        try test("套在里面的 sin(0,5) 是小数",near(d.c.now?.value.d ?? 0,log(8)/log(sin(0.5 * .pi/180))))
        restart(); say("1+1"); d.hear(.enter); say("2+3"); d.hear(.enter); d.hear(.escape); d.hear(.up); d.hear(.up); d.hear(.copy)
        try test("翻到哪一条，复制哪一条",CalcClip.text == "2")
        restart(); d.prefs.second = false; d.go(.cw(.tools)); d.padHear(.text("s")); d.padHear(.text("i")); d.padHear(.text("n")); d.padHear(.text("(30)")); d.change(.degree); d.hear(.enter)
        try test("菜单开着敲 sin 就写算式",d.panel.page == .keys && d.c.now?.value.d == 0.5)
        restart(); d.editExpression(variable:"A"); d.hear(.text("5")); d.hear(.text("?")); d.saveField(); try test("敲了不认得的字，说过一声就能存",d.editing == nil && a.d == 5)
        restart(); d.prefs.second = true
    }
    /// 三处合在一起才看得出的毛病：存着的草稿、后台在算、几张表共用的数
    static func reviewed() async throws {
        func form(_ tool: SciTool) { restart(); d.go(.form(tool)); d.panel.form.clearData() }
        func send(_ keys: CWAction...) { for k in keys { d.padSend(k) } }
        func n(_ i: Int) -> CWAction { .key(.digit(i)) }
        func near(_ a: Double,_ b: Double) -> Bool { abs(a-b) < 1e-9*max(1,abs(b)) }
        func whole(_ v: Int) -> CalcValue { CalcValue(CalcRatio(whole:Int128(v))) }
        let ten = CWAction.key(.scientific), e = CWAction.key(.variable("E")), out = CWAction.key(.right)      // 写完指数，按 → 出来，跟主屏一样
        // 键盘写进格子的 E
        for text in ["","2"] {
            form(.normalPD); d.c.memory.values["E"] = whole(2); d.panel.form.focus(0); say("1"); d.panel.form.focus(1); say("0"); d.panel.form.focus(2); d.panel.form.edit("AC"); say(text); send(e)
            tap("计算"); try await finish(); try test("正态 PD 算得出",d.panel.page == .result)
            d.c.memory.values["E"] = whole(5); d.go(.form(.normalCD)); let k = d.panel.form.fields.firstIndex { $0.id == d.panel.form.layout.fields[2].id }!
            let kept = try SciEnvironment(memory:d.c.memory).value(d.panel.form.values[k]).d, moved = try SciEnvironment(memory:d.c.memory).value(d.panel.form.values[k+1]).d
            try test("带到别的分布里的是当时的数 "+text,kept == 0 && moved == (text.isEmpty ? 2 : 4))
        }
        form(.complex); say("2+3i→"); send(e); tap("计算"); try await finish()
        try test("箭头后面按 E 是存进 E",d.panel.page == .result && d.c.memory.complexValues["E"]?.number.im == 3)
        // ×10ˣ 还没填指数
        for start in ["(2)","2",""] {
            form(.complex); d.c.memory.values["E"] = whole(7); say(start); send(ten); tap("计算"); try await finish()
            try test("复数里 \(start)×10ˣ 没填指数要说一声",d.panel.error != nil && d.panel.isForm)
            let raw = d.panel.form.values[0]; var said = ""
            do { _ = try SciLinearTerm.evaluate(raw,env:SciEnvironment(memory:d.c.memory),read:{ _ in throw SciLinearTerm.mismatch }) } catch { said = CalcDesk.message(error) }
            try test("矩阵里 \(start)×10ˣ 没填指数要说一声",!said.isEmpty)
        }
        // ×10ˣ 跟前面的数是一个整体，后面的平方、次方、阶乘都作用在整个数上
        for tool: SciTool in [.table,.polynomial,.complex,.sheet,.matrix] {
            func value() throws -> Double {
                let s = d.panel.form.values[d.panel.form.selected]
                if tool == .complex { return try SciComplex.evaluate(s,env:.init()).re }
                if tool == .sheet { return try SciSheet(d.panel.form.entries,.init()).values()["A1"]?.d ?? 0 }
                if tool == .matrix, case .scalar(let v) = try SciLinearTerm.evaluate(s,env:.init(),read:{ _ in throw SciLinearTerm.mismatch }) { return v.d }
                return try SciEnvironment().value(s).d
            }
            func start() {
                form(tool); if tool == .sheet { tap("=") }
                if tool == .matrix { for i in SciForm.matrixOps.indices where !d.panel.form.fields.contains(where:{ $0.id == "linearExpression" }) { d.panel.form.choose(0,i) }; d.panel.form.focus(d.panel.form.fields.firstIndex { $0.id == "linearExpression" } ?? 0) }
                send(.key(.open),n(2),.key(.close),ten,n(3),out)
            }
            start(); send(.key(.square)); try test("(2)×10³ 的平方，\(tool.rawValue)",near(try value(),4_000_000))
            start(); send(.key(.power),n(2)); try test("(2)×10³ 的二次方，\(tool.rawValue)",near(try value(),4_000_000))
            start(); send(.key(.reciprocal)); try test("(2)×10³ 的倒数，\(tool.rawValue)",near(try value(),0.0005))
            start(); send(.key(.div),n(4)); try test("(2)×10³ ÷ 4，\(tool.rawValue)",near(try value(),500))
            start(); send(.key(.clear)); if tool == .sheet { tap("=") }; send(.key(.open),n(2),.key(.close),ten,.key(.minus),n(3),out,.key(.pi)); try test("(2)×10⁻³π，\(tool.rawValue)",near(try value(),0.002 * .pi))
            start(); send(ten,n(2),out); try test("连着按两次 ×10ˣ，\(tool.rawValue)",near(try value(),200_000))
            if tool != .sheet {
                func fresh(_ keys: CWAction...) throws -> Double { start(); d.padSend(.key(.clear)); for k in keys { d.padSend(k) }; return try value() }
                try test("7×10¹×10³，\(tool.rawValue)",try fresh(n(7),ten,n(1),out,ten,n(3)) == 70_000)
                try test("2⁻¹ 再平方，\(tool.rawValue)",near(try fresh(n(2),.key(.reciprocal),.key(.square)),0.25))
                try test("2⁻¹×10³，\(tool.rawValue)",near(try fresh(n(2),.key(.reciprocal),ten,n(3)),500))
                try test("2³×10²，\(tool.rawValue)",near(try fresh(n(2),.key(.power),n(3),out,ten,n(2)),800))
                try test("2²×10³ 再平方，\(tool.rawValue)",near(try fresh(n(2),.key(.square),ten,n(3),out,.key(.square)),16_000_000))
                try test("2⁻¹×10³ 再平方，\(tool.rawValue)",near(try fresh(n(2),.key(.reciprocal),ten,n(3),out,.key(.square)),250_000))
                try test("2×10¹×10² 再平方，\(tool.rawValue)",near(try fresh(n(2),ten,n(1),out,ten,n(2),out,.key(.square)),4_000_000))
                try test("3²5 是 9 乘 5，\(tool.rawValue)",near(try fresh(n(3),.key(.square),n(5)),45))
                try test("8÷(1+1)×10³，\(tool.rawValue)",near(try fresh(n(8),.key(.div),.key(.open),n(1),.key(.add),n(1),.key(.close),ten,n(3)),0.004))
                start(); send(.key(.clear),.key(.variable("A")),.key(.variable("A")),.key(.open),n(1),.key(.add),n(2),.key(.close)); d.c.memory.values["A"] = whole(2)
                let s = d.panel.form.values[d.panel.form.selected], env = SciEnvironment(memory:d.c.memory)
                let got: Double = tool == .complex ? try SciComplex.evaluate(s,env:env).re : tool == .matrix ? { if case .scalar(let v)? = try? SciLinearTerm.evaluate(s,env:env,read:{ _ in throw SciLinearTerm.mismatch }) { v.d } else { .nan } }() : try env.value(s).d
                try test("AA(1+2) 是连乘，\(tool.rawValue)",near(got,12))
            }
        }
        for (first,want) in [(CalcKey.square,16_000_000.0),(.reciprocal,250_000)] {
            restart(); d.prefs.second = true; for k: CalcKey in [.digit(2),first,.scientific,.digit(3),.right,.square] { d.press(k) }
            let text = try d.c.line.row.formulaText(); d.press(.equals)
            try test("主屏上也一样：\(want)",near(d.c.now?.value.d ?? 0,want))
            try test("带进表单也一样：\(text)",near(try SciEnvironment().value(text).d,want) && near(try SciComplex.evaluate(text,env:.init()).re,want))
        }
        // 一次粘进来的数
        let pasted: [(String,Double)] = [("10²³",1e23),("2²²",pow(2,22)),("0.(3)×10²",100.0/3),("1.2(3) × 10⁻²",0.37/30),("0.(3)x10²",100.0/3),("0.(3) x 10^2",100.0/3),("6.02x10^23",6.02e23),("6.02 X 10⁻³",0.00602),("18/(6.02x10²³)",18/6.02e23),("(6.02x10²³)",6.02e23),("6.02×10²²/2",3.01e22),("6.02 x (10^23)",6.02e23),("1.6x10^–19",1.6e-19),("4πx10^-7",4e-7 * Double.pi),("1 234 1/2",1234.5),("12 345 678 1/4",12345678.25),("1 234 567/100",12345.67)]
        for (text,want) in pasted {
            for tool: SciTool? in [.table,.complex,nil] {
                if let tool { form(tool) } else { restart() }
                d.hear(.paste(text)); let raw = d.panel.isForm ? d.panel.form.values[0] : ""
                if tool == nil { d.hear(.enter) }
                let got = tool == nil ? d.c.now?.value.d ?? 0 : tool == .complex ? (try? SciComplex.evaluate(raw,env:.init()).re) ?? .nan : (try? SciEnvironment().value(raw).d) ?? .nan
                try test("粘贴 \(text) 到\(tool?.rawValue ?? "算式")，得 \(got)",near(got,want))
            }
        }
        for tool: SciTool? in [.table,nil] {
            if let tool { form(tool) } else { restart() }
            d.prefs.comma = true; d.hear(.paste("0,(3)×10²")); if tool == nil { d.hear(.enter) }
            let got = tool == nil ? d.c.now?.value.d ?? 0 : try SciEnvironment().value(d.panel.form.values[0]).d
            try test("逗号小数点，粘贴 0,(3)×10² 到\(tool?.rawValue ?? "算式")，得 \(got)",near(got,100.0/3))
        }
        form(.define); d.hear(.paste("2x(1+x)")); try test("函数里的 x 还是自变量",near(try SciEnvironment().function(d.panel.form.values[0]).value(3).d,24))
        form(.complex); d.hear(.paste("2x3x10^4")); try test("一串 x 都是乘号",near(try SciComplex.evaluate(d.panel.form.values[0],env:.init()).re,60000))
        form(.stats); d.prefs.comma = true; d.hear(.paste("1,5x10³")); try test("逗号小数的 1,5x10³ 是一个数，\(d.panel.form.values[0])",near(try SciEnvironment().value(d.panel.form.values[0]).d,1500)); d.prefs.comma = false
        // 行数满了
        form(.poissonPD); say(Array(repeating:"1",count:45).joined(separator:",")); try d.panel.form.openGrid(); d.panel.form.focus(44); d.padSend(n(2)); d.padSend(.key(.down))
        for go: () -> Void in [{ d.go(.memory); d.back() },{ send(.page(.cw(.functions)),.page(.cw(.functions))) }] {
            go(); d.padSend(n(3)); try test("行数满了，换过一排字再敲也不接到最后一格后面，还说一声",d.panel.form.values[44] == "2" && d.panel.error != nil)
        }
        d.panel.form.focus(43); d.padSend(n(3)); try test("换一格就能写",d.panel.form.values[43] == "3")
        // 后台还在算
        restart(); d.change(.degree); d.hear(.paste("sum(sin(x),1,10000)")); d.hear(.enter); try await finish(); let seen = d.c.ans?.d ?? .nan
        d.c.memory.values["B"] = whole(1); d.go(.memory); d.press(.angle); let running = d.busy; d.register("B")
        try await finish(); try await Task.sleep(nanoseconds:300_000_000)
        try test("重算到一半存数，存的是算完亮着的那个答案（在算：\(running)）",running && !d.stored.isEmpty && d.panel.error == nil && d.c.memory.read("B").d == d.c.ans?.d && d.c.ans?.d != seen)
        d.change(.degree)
        form(.random); d.panel.form.toggleExample(); tap("计算"); try await finish()
        if let v = d.panel.report.rows.flatMap({ $0 }).compactMap(\.number).first {
            d.run(inPlace:true); let running = d.busy; d.receive(v); let ans = d.c.ans?.d; try await finish()
            try await Task.sleep(nanoseconds:100_000_000)
            try test("再算一次没算完就点了旧结果，留在算式里（在算：\(running)）",running && d.panel.page == .keys && d.c.ans?.d == ans)
        } else { try test("随机整数有结果",false) }
        // 函数表藏起来的一列也跟着排
        for how in 0..<3 {
            form(.table); func pick(_ id: String,_ i: Int) { if let k = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(k,i) } }
            pick("series",1); pick("verify",1)
            d.panel.form.entries["line0"] = "x"; d.panel.form.entries["line1"] = "2x"; d.panel.form.entries["tableX"] = "3,2,1"; d.panel.form.entries["verifyF"] = "3,2,1"; d.panel.form.entries["verifyG"] = "6,4,2"
            pick("columns",1); try d.panel.form.openGrid(); d.panel.form.focus(0)
            if how == 0 { try d.panel.form.sortColumn(descending:false,env:.init()) } else if how == 1 { d.panel.form.removeRow() } else { d.panel.form.focus(d.panel.form.grid!.columns.count); try d.panel.form.insertRow(atEnd:false); tap("5") }
            d.panel.form.closeGrid(); pick("columns",3)
            let got = ["tableX","verifyF","verifyG"].map { d.panel.form.entries[$0] ?? "" }
            try test("藏着的 g 预计值跟着 x 走：\(["排序","删行","插行"][how]) \(got)",got == [["1,2,3","1,2,3","2,4,6"],["2,1","2,1","4,2"],["3,5,2,1","3,,2,1","6,,4,2"]][how])
        }
        // 预计值比 x 多，也是他填的字
        for how in 0..<7 {
            form(.table); func pick(_ id: String,_ i: Int) { if let k = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(k,i) } }
            pick("series",1); pick("verify",1)
            for (id,text) in ["line0":"x","line1":"2x","tableX":"2,1","verifyF":"2,1","verifyG":"4,2,6"] { d.panel.form.entries[id] = text }
            pick("columns",1); try d.panel.form.openGrid(); d.panel.form.focus(0)
            if how == 1 { try d.panel.form.sortColumn(descending:false,env:.init()) } else if how == 2 { d.panel.form.removeRow() } else if how == 3 { d.panel.form.clearRows() } else if how == 4 { d.panel.form.clearGuesses() }
            else if how == 5 { d.panel.form.focus(2); d.padHear(.down); d.panel.form.closeGrid(); try d.panel.form.openGrid(); d.panel.form.focus(2); d.padHear(.down) } else if how == 6 { d.panel.form.focus(2); d.padHear(.down); d.padHear(.text("3")) }
            d.panel.form.closeGrid(); let got = ["tableX","verifyG"].map { d.panel.form.entries[$0] ?? "" }
            try test("多填的预计值：\(["进去看一眼","排序","删行","清空","清预计值","走到底没写","补上第三个 x"][how]) \(got)",got == [["2,1","4,2,6"],["1,2","2,4,6"],["1","2,6"],["",""],["2,1",""],["2,1","4,2,6"],["2,1,3","4,2,6"]][how])          // 空着的 x 头一回填，配上原来写好的预计值，不清
        }
        // 表格里的随机数，存的是看见的那个
        form(.sheet); say("=Ran#"); try d.panel.form.confirmCell(env:.init()); tap("计算"); try await finish(); if !d.panel.isForm { d.back() }
        d.panel.form.focus(1); let shown = d.panel.form.sheetTools.values["A1"]?.d; d.storeCell(at:0,in:"B")
        try test("随机数存进去还是看见的那个 \(shown ?? -1) \(d.c.memory.read("B").d)",shown != nil && d.c.memory.read("B").d == shown)
        // 覆盖模式
        for (text,sign) in [("<=",CWRelation.atMost),(">=",.atLeast)] {
            restart(); d.c.setVerification(true); say("5+12"); for _ in 0..<3 { d.press(.left) }; d.c.overwrite = true; say(text)
            try test("覆盖着敲 \(text) 只盖一个字",d.c.line.row == [.sign(.digit(5)),.sign(.cw(.relation(sign))),.sign(.digit(1)),.sign(.digit(2))])
        }
        restart(); say("5+12"); for _ in 0..<3 { d.press(.left) }; d.c.overwrite = true; say("->")
        try test("覆盖着敲 -> 只盖一个字",d.c.line.row == [.sign(.digit(5)),.sign(.cw(.store)),.sign(.digit(1)),.sign(.digit(2))]); d.c.overwrite = false
        // 小数点设成逗号
        for (text,want) in [("int(1,5)",1.0),("intg(1,5)",1),("rnd(1,5)",1.5),("gcd(4,6)",2),("log(2,8)",3)] {
            restart(); d.prefs.comma = true; say(text); d.hear(.enter); try test("逗号小数点敲 \(text)，得 \(d.c.now?.value.d ?? -99)",d.c.now?.value.d == want)
        }
        restart(); d.prefs.second = false; d.prefs.comma = true; say("1"); d.go(.cw(.tools)); d.padHear(.text(",")); d.padHear(.text("5")); d.hear(.enter)
        let typed = d.c.now?.value.d; for second in [false,true] {
            restart(); d.prefs.second = second; d.prefs.comma = true; say("7"); d.go(.memory); d.padHear(.text(",")); d.padHear(.text("5"))
            try test("变量列表里敲 ,5 是改选中的 A",d.editing != nil); d.saveField(); try test("A 存成 0.5",a.d == 0.5 && d.c.line.row == [.sign(.digit(7))])
        }
        for second in [false,true] {
            restart(); d.prefs.second = second; d.prefs.comma = true; d.c.memory.values["A"] = whole(7); d.editExpression(variable:"A"); d.padHear(.text("1")); d.go(.memory); d.padHear(.text(",")); d.padHear(.text("5")); d.saveField()
            try test("正在改 A，翻出变量列表再敲 ,5 是接着写 1,5",a.d == 1.5)
            restart(); d.prefs.second = second; d.prefs.comma = true; d.c.memory.values["A"] = whole(7); d.hear(.text("gcd(4")); d.go(.memory); d.padHear(.text(",")); d.padHear(.text("6")); d.hear(.enter)
            try test("gcd(4 后面的逗号隔开参数，不去改 A",d.c.now?.value.d == 2 && a.d == 7)
        }
        try test("菜单开着敲 ,5 得 \(typed ?? -1)",typed == 1.5)
        restart(); d.prefs.second = true
    }
}
