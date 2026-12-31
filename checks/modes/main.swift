import Foundation

var checked = 0, failed = 0
func test(_ name: String, _ check: @autoclosure () throws -> Bool) {
    checked += 1
    do { if try check() { return } } catch { print("  \(error)") }
    print("不过  \(name)"); failed += 1
}
func near(_ got: Double, _ want: Double, _ eps: Double = 1e-9) -> Bool {
    got.isFinite && abs(got - want) <= max(1, abs(want)) * eps
}
func rejects<T>(_ work: @autoclosure () throws -> T) -> Bool {
    do { _ = try work(); return false } catch { return true }
}
var memory = CalcMemory()
memory.values["A"] = CalcValue(CalcRatio(whole: 2))
memory.values["x"] = CalcValue(CalcRatio(whole: 3))
func plain(_ source: String, _ angle: CalcAngle = .degree) throws -> CalcValue {
    try Calc.value(Calculator.parse(source, angle: angle), angle: angle, memory: memory)
}
test("系数乘 x 的平方", try plain("Ax^2+1").d == 19)
test("百分度正弦", try plain("sin(100)", .gradian).d == 1)
test("百分度反正切", try plain("atan(1)", .gradian).d == 50)
test("百分度弧线", try near(plain("asin(1)", .gradian).d, 100))
test("直接代入指数", try near(plain("exp(x)").d, 20.085536923187668))
test("未知字符整行拒收", rejects(try plain("2?x+1")))
test("嵌套太深拒收", rejects(try plain(String(repeating:"sin(", count:12)+"0")))
test("无等号的单侧表达式", rejects(try plain("x=2")))
memory.functions[.fx] = try Calculator.parse("x^2+2", angle: .degree)
memory.functions[.gx] = try Calculator.parse("f(x)+1", angle: .degree)
test("复合函数作用域", try plain("g(3)+x").d == 15)
memory.functions[.fx] = try Calculator.parse("g(x)", angle: .degree)
test("循环定义不递归", rejects(try plain("f(4)")))
test("优先识别字母乘号与 x", try plain("2exp(x)").d > 40)
test("键盘科学计数法负指数", try near(plain("1.5e-4").d,0.00015))
test("分母中的 x", try plain("1/(2x)").exactly == "1/6")

func rootsFit(_ coefficients: [Double], _ expected: [(Double,Double)]) throws -> Bool {
    var roots = try SciPolynomial(coefficients).roots()
    guard roots.count == expected.count else { return false }
    for (r,i) in expected {
        guard let k = roots.firstIndex(where: { near($0.re,r) && near($0.im,i) }) else { return false }
        roots.remove(at:k)
    }
    return roots.isEmpty
}
test("二次实根", try rootsFit([1,-5,6], [(2,0),(3,0)]))
test("小根不因相减而丢失", try rootsFit([1,1e8,1], [(-1e8,0),(-1e-8,0)]))
test("二次复根", try rootsFit([1,0,4], [(0,2),(0,-2)]))
test("三次重根", try rootsFit([1,-3,3,-1], [(1,0),(1,0),(1,0)]))
test("有虚根的三次", try rootsFit([1,-1,1,-1], [(1,0),(0,1),(0,-1)]))
test("四个不同实根", try rootsFit([1,0,-5,0,4], [(-2,0),(-1,0),(1,0),(2,0)]))
test("四次两个二重根", try rootsFit([1,2,-3,-4,4], [(-2,0),(-2,0),(1,0),(1,0)]))
test("四次无实根", try rootsFit([1,0,5,0,4], [(0,1),(0,-1),(0,2),(0,-2)]))
test("四次全为复数且不对称", try rootsFit([1,-6,15,-18,10], [(1,1),(1,-1),(2,1),(2,-1)]))
test("四次虚重根", try rootsFit([1,0,2,0,1], [(0,1),(0,-1),(0,1),(0,-1)]))
test("四次有零根", try rootsFit([1,-3,2,0,0], [(0,0),(0,0),(1,0),(2,0)]))
test("零首项报错", rejects(try SciPolynomial([0,3,4]).roots()))
test("严格不等式排除重根", try SciPolynomial([1,-2,1]).inequality(">") == "x < 1 或 x > 1")
test("非严格不等式只剩一点", try SciPolynomial([1,-2,1]).inequality("≤") == "x = 1")
test("非严格不等式覆盖实数", try SciPolynomial([1,-2,1]).inequality("≥") == "全体实数")
test("无解的二次不等式", try SciPolynomial([1,0,2]).inequality("<") == "无解")
test("负首项反向", try SciPolynomial([-1,5,-6]).inequality("≥") == "2 ≤ x ≤ 3")
test("四次三段解集", try SciPolynomial([1,0,-5,0,4]).inequality(">") == "x < −2 或 −1 < x < 1 或 x > 2")
test("三次单点与区间", try SciPolynomial([1,0,-3,2]).inequality("≤") == "x ≤ −2 或 x = 1")

let env = SciEnvironment()
func number(_ x: Double) throws -> CalcValue { try CalcValue(nil,x) }
test("指定点的斜率", try near(env.function("x^3-2x").derivative(2), 10))
test("尖点不可导", rejects(try env.function("abs(x)").derivative(0)))
test("积分正向", try near(env.function("3x^2+1").integral(0,2), 10))
test("积分反向", try near(env.function("3x^2+1").integral(2,0), -10))
test("弧度下的正弦积分", try near(SciEnvironment(angle:.radian).function("sin(x)").integral(0,.pi),2))
test("奇点不返回有限假值", rejects(try env.function("1/x").integral(-1,1)))
test("整数求和", try env.function("x^2").sum(1,100).d == 338350)
test("求和上限保护", rejects(try env.function("x").sum(0,1e9)))
test("正初值", try near(env.solve("x^2=2", guess:1), 1.4142135623730951))
test("负初值", try near(env.solve("x^2=2", guess:-1), -1.4142135623730951))
test("解三角方程", try near(env.solve("sin(x)=0.5", guess:25),30))
test("无解不会返回最后一次试值", rejects(try env.solve("x^2+1=0", guess:0)))
for sign in [1.0,-1.0] {
    test("牛顿法可接着上轮求根",try {
        let initial = sign * 1e28
        do { _ = try env.solve("x^2=9",guess:initial); return false }
        catch let pause as SciSolverPause {
            guard pause.candidate.sign == sign.sign, abs(pause.candidate) < abs(initial), abs(pause.candidate) > 3 else { return false }
            return try near(env.solve("x^2=9",guess:pause.candidate),sign*3)
        }
    }())
}
test("没有可用下一步时不提示继续",{
    do { _ = try env.solve("x-x+1=0",guess:1); return false }
    catch is SciSolverPause { return false }
    catch { return true }
}())
test("极点不是根", rejects(try env.solve("1/(x-2)=0", guess:3)))
test("方程多等号拦住", rejects(try env.solve("x=1=2",guess:0)))
test("表格步长零", rejects(try env.table("x", "", 0,1,0)))
test("表格避免舍入丢掉最后一项", try env.table("x^2","",0,0.3,0.1).count == 4)
test("表格双函数", try env.table("x^2","x+1",-2,2,1).first?[2]?.d == -1)
test("单行定义域错误保留别行", try env.table("1/x","x",-1,1,1)[1][1] == nil)
test("换序的无效范围", rejects(try env.table("x","",3,1,1)))

let plus = try SciMatrix([[1,2],[3,4]])
let singular = try SciMatrix([[1,2],[2,4]])
test("矩阵行列式", try plus.det().d == -2)
test("奇异矩阵", try singular.det().d == 0)
test("奇异矩阵不能求逆", rejects(try singular.inverse()))
test("转置", try plus.transpose().a[0][1].d == 3)
test("矩阵相乘", try plus.multiply(plus).a[1][0].d == 15)
test("有分数的逆矩阵", try plus.inverse().a[1][0].exactly == "3/2")
test("不匹配维数", rejects(try plus.multiply(SciMatrix([[1,0]]))))
test("换行消元", try SciMatrix([[0,1,2],[3,4,5]]).solve().map(\.d) == [-1,2])
test("增广矩阵解三元", try SciMatrix([[1,1,1,6],[2,-1,1,3],[1,-1,2,5]]).solve().map(\.d) == [1,2,3])
test("不相容", rejects(try SciMatrix([[1,1,1],[1,1,2]]).solve()))
test("无穷多个解", rejects(try SciMatrix([[1,1,1],[2,2,2]]).solve()))
test("化简行阶梯形", try singular.reduce(reduced:true).a[1].map(\.d) == [0,0])
test("矩阵四次方", try SciMatrix([[1,1],[0,1]]).power(4).a[0][1].d == 4)
let va = try SciVector([1,2,3]), vb = try SciVector([4,5,6])
test("向量点积", try va.dot(vb).d == 32)
test("向量叉积", try va.cross(vb).a.map(\.d) == [-3,6,-3])
test("向量模", try va.norm().exactly == "√14")
test("向量夹角", try near(SciVector([1,0]).angle(SciVector([0,1]), .degree),90))
test("零向量没有方向", rejects(try SciVector([0,0]).unit()))
test("维数不同", rejects(try va.dot(SciVector([0,1]))))

let weights = try SciStats([1,2,3,4], frequencies:[1,2,1,2])
test("带频数均值", near(weights.mean,16/6))
test("带频数中位数", weights.median == 2.5)
test("上下四分位数", weights.q1 == 2 && weights.q3 == 4)
test("样本与总体方差", try near(SciStats([1,2,3]).sampleVariance!,1) && near(SciStats([1,2,3]).variance,2/3))
test("样本只有一个数",try SciStats([2]).sampleVariance == nil)
test("频数不接受负数", rejects(try SciStats([1],frequencies:[-1])))
test("一元线性回归",try near(weights.fit([3,5,7,9],.linear).slope,2))
test("回归相关系数",try near(weights.fit([3,5,7,9],.linear).correlation!,1))
test("二次回归外推",try near(weights.fit([3,9,19,33],.quadratic).predict(5),51))
test("对数回归",try near(SciStats([1,exp(1),exp(2)]).fit([2,5,8],.logarithmic).slope,3))
test("幂回归",try near(weights.fit([1,4,9,16],.power).predict(5),25))
test("自然指数回归",try near(weights.fit([2,4,8,16],.exponential).slope,log(2)))
test("一般指数回归",try near(weights.fit([2,4,8,16],.geometric).slope,2))
test("倒数回归",try near(weights.fit([12,6,4,3],.inverse).slope,12))
test("常值 x 不猜直线",rejects(try SciStats([2,2]).fit([0,1],.linear)))
test("对数定义域", rejects(try SciStats([0,1]).fit([3,4],.logarithmic)))
test("正态密度",try near(SciProbability.normalPDF(0,0,1),0.398942280401433))
test("正态区间",try near(SciProbability.normalCD(-1,1,0,1),0.682689492137086))
test("正态反查",try near(SciProbability.inverseNormal(0.975,0,1),1.95996398454005))
test("反查避免尾部消失",try near(SciProbability.inverseNormal(1e-12,0,1),-7.03448382530113))
test("正态标准差必须为正",rejects(try SciProbability.normalPDF(1,1,0)))
test("二项正好两次",try near(SciProbability.binomial(2,4,0.5,false),0.375))
test("二项至多两次",try near(SciProbability.binomial(2,4,0.5,true),0.6875))
test("二项退化",try SciProbability.binomial(0,5,0,true)==1)
test("二项极端 p",try SciProbability.binomial(0,5,1,true)==0)
test("二项不能填非整数",rejects(try SciProbability.binomial(2.5,4,0.5,false)))
test("泊松正好两次",try near(SciProbability.poisson(2,2,false),0.270670566473225))
test("泊松至多两次",try near(SciProbability.poisson(2,2,true),0.676676416183063))
test("泊松均值大时不会从零开始累加",try near(SciProbability.poisson(1000,1000,true),0.508409367168506))
test("无效均值",rejects(try SciProbability.poisson(1,-1,true)))

func z(_ source: String) throws -> SciComplex { try SciComplex.evaluate(source, env:env) }
test("复数乘积", try z("(1+2i)(3-4i)").text == "11 + 2i")
test("虚数单位的平方",try z("i^2").text == "−1")
test("负数开方",try z("sqrt(-4)").text == "2i")
test("复数除法",try z("(3+i)/(1-i)").text == "1 + 2i")
test("复数取模",try z("abs(3+4i)").re == 5)
test("极坐标",try near(z("2∠60").im,sqrt(3)))
test("复数零分母",rejects(try z("1/0")))
test("复数共轭",try z("conj(1+2i)").text == "1 − 2i")
test("实数环境不默认为 i=0",rejects(try env.value("3i")))
test("负数补码",try SciBase.evaluate("FFFFFFFF",16) == -1)
test("十六进制加法",try SciBase.evaluate("1F+1",16) == 32)
test("二进制按位与",try SciBase.evaluate("1100 and 1010",2) == 8)
test("八进制按位异或",try SciBase.evaluate("70 xor 7",8) == 63)
test("32 位取反",try SciBase.evaluate("not(1010)",2) == -11)
test("混合进制",try SciBase.evaluate("0x10 + 0b10*0o10 + 0d10",10) == 42)
test("向零截断",try SciBase.evaluate("-5÷2",10) == -2)
test("十进制最小值",try SciBase.evaluate("-2147483648",10) == Int32.min)
test("进制非法数位",rejects(try SciBase.evaluate("120",2)))
test("整数越界报错",rejects(try SciBase.evaluate("7FFFFFFF+1",16)))

func example(_ t: SciTool, _ picks: [Int] = []) throws -> SciReport {
    var form = SciForm(t)
    for (i,v) in picks.enumerated() { form.choose(i,v) }
    form.fillExample()
    return try form.run(in:env)
}
test("二次方程先加后减，依次显示两项实根", try example(.polynomial).rows.prefix(2).map { $0.last!.text } == ["3","2"])
test("联立方程二元例子", try example(.simultaneous).rows.map { $0.last!.text } == ["2","1"])
test("不等式结果含解集",try example(.inequality).rows.first?.last?.text == "x < 2 或 x > 3")
test("从例子计算定积分",try near(example(.integral).rows[0].last!.number!.d, 8.0/3))
test("单项结果可继续计算",try example(.derivative).rows.first?.last?.number?.d.rounded() == 6)
test("双函数表可调用 f 和 g",try example(.table).definitions.count == 2)
test("空系数不当成 0",rejects(try SciForm(.polynomial).run(in:env)))
for t in SciTool.allCases {
    test("每个模式的示例算出结果 \(t.rawValue)", try !example(t).rows.isEmpty)
}

test("英寸到厘米",near(SciConversion.all.first{$0.from=="in"}!.apply(2,false),5.08))
test("摄氏零度",near(SciConversion.all.first{$0.from=="°F"}!.apply(0,true),32))
for u in SciConversion.all { test("\(u.name) 来回换算", near(u.apply(u.apply(3.142,false),true),3.142)) }
test("光速常数", SciConstant.all.first{$0.symbol=="c"}?.value==299792458)
test("电子表格求和与相对引用",try SciSheet(["A1":"2","A2":"=A1+1","B1":"=Sum(A1:A2)^2"],env).values()["B1"]?.d == 25)
test("电子表格循环引用",rejects(try SciSheet(["A1":"=A2","A2":"=A1"],env).values()))
test("填充固定行列",try SciSheet.shift("=$A1+B$1+$A$1",down:2,right:1) == "=$A3+C$1+$A$1")
test("超出可用行",rejects(try SciSheet(["A1":"=B46"],env).values()))
test("空单元格按零参与运算",try SciSheet(["A1":"=A2+2"],env).values()["A1"]?.d == 2)
test("统计范围的最小值",try SciSheet(["A1":"-2","A2":"3","B1":"=Min(A1:A2)"],env).values()["B1"]?.d == -2)
test("负单元格代入平方",try SciSheet(["A1":"-2","A2":"=A1^2"],env).values()["A2"]?.d == 4)
test("一整片求平均",try SciSheet(["A1":"2","A2":"3","B1":"1","B2":"4","E45":"=Mean(A1:B2)"],env).values()["E45"]?.d == 2.5)

var pane = SciPanel()
var keypad = Calculator()
keypad.type("1/7")
keypad.press(.equals)
pane.open(.home,calc:keypad)
pane.open(.group(.equation),calc:keypad)
pane.open(.form(.polynomial),calc:keypad)
pane.form.edit("1"); pane.form.advance(); pane.form.edit("-5"); pane.form.advance(); pane.form.edit("6")
test("下一个字段后先替换",pane.form.values == ["1","-5","6"])
let report = try pane.form.run(in:env)
try pane.finish(report,calc:&keypad)
test("求根结果未抹掉当前的算式",keypad.now?.value.exactly == "1/7")
pane.back()
test("返回可以改系数",pane.form.values == ["1","-5","6"])
pane.basic()
pane.open(.form(.polynomial),calc:keypad)
test("再次打开保留输入",pane.form.values == ["1","-5","6"])
pane.open(.form(.table),calc:keypad)
pane.form.fillExample()
try pane.finish(pane.form.run(in:env),calc:&keypad)
pane.basic()
keypad.type("f(3)")
keypad.press(.equals)
test("函数表注册的式子可在普通模式调用",keypad.now?.value.d == 2)
test("工程计数法压低小数阶",SciFormat.engineering.label(try number(0.000123)) == "123 × 10⁻⁶")
test("度分秒进位",SciFormat.dms.label(try number(59.9999999999999)) == "60° 0′ 0″")
test("带分数取整后余数",SciFormat.mixed.label(try env.value("-7/3")) == "−2 1/3")
test("质因数拆分",SciFormat.factors.label(try env.value("360")) == "2³ × 3² × 5")
test("负数不作正整数分解",SciFormat.factors.label(try env.value("-1")) == nil)


// 逆向造题，非首一、分数重根和零根都要保留重数。
func built(_ factors: [(Int,Int)]) -> [Double] {
    var coefficients: [Double] = [1]
    for (a,b) in factors {
        var next = [Double](repeating:0,count:coefficients.count+1)
        for (i,c) in coefficients.enumerated() { next[i] += c*Double(a); next[i+1] -= c*Double(b) }
        coefficients = next
    }
    return coefficients
}
for i in 1...11 { for j in -9...9 {
    let r = Double(j)/Double(i), f = (i,j)
    test("二重根 \(j)/\(i)",try rootsFit(built([f,f]),[(r,0),(r,0)]))
    test("三重根 \(j)/\(i)",try rootsFit(built([f,f,f]),Array(repeating:(r,0),count:3)))
    test("四重根 \(j)/\(i)",try rootsFit(built([f,f,f,f]),Array(repeating:(r,0),count:4)))
    test("四次混合根 \(j)/\(i)",try rootsFit(built([f,f,(2,1),(3,-2)]),[(r,0),(r,0),(0.5,0),(-2.0/3,0)]))
}}
for tool in SciTool.allCases {
    let layout = SciForm(tool).layout
    for (i,choice) in layout.choices.enumerated() where !["A","B","MatAH","MatBH","MatAW","MatBW","VctAV","VctBV"].contains(choice.id) {
        for n in choice.items.indices {
            let picks = layout.choices.prefix(i).map(\.value)+[n]
            test("\(tool.rawValue) \(choice.items[n]) 示例",try !example(tool,picks).rows.isEmpty)
        }
    }
}
test("十六进制大写 0B 是十一",try SciBase.evaluate("0B",16) == 11)
test("十六进制大写 0D 是十三",try SciBase.evaluate("0D",16) == 13)
test("带前导零的十六进制",try SciBase.evaluate("0B12",16) == 2834)
test("无根的极小正二次式",rejects(try env.solve("x^2+1e-12",guess:0.1)))
test("函数表达式缺少运算项时不保存",try {
    var form = SciForm(.define); form.edit("x+")
    return rejects(try form.run(in:env))
}())

test("省略括号输入 sinx",try near(plain("sinx").d,sin(3*Double.pi/180)))
test("下一个系数紧跟三角函数",try near(plain("cosA").d,cos(2*Double.pi/180)))
test("自然常数乘变量",try near(plain("ex").d,exp(1.0)*3))
test("次数变化不用重填低次项",{
    var f = SciForm(.polynomial); f.fillExample(); f.choose(0,2)
    return f.values == ["","","1","-5","6"]
}())
test("联立方程改变元数不丢常数项",{
    var f = SciForm(.simultaneous); f.fillExample()
    let result = f.values[2]; f.choose(0,2)
    return f.values[4] == result && f.values[2].isEmpty
}())
test("单变量加频数切换到双变量时不把频数当成 y",{
    var f = SciForm(.stats); f.fillExample(); f.choose(0,1)
    return f.values[1].isEmpty && f.values[2] == "1,2,1,2,1"
}())
test("表格底层支持连续 225 次引用，用户表格超容量明确报错",try {
   let fields = SciForm(.sheet).fields, names = fields.map(\.id)
   var refs = [names[0]:"1"]
   for (a,b) in zip(names,names.dropFirst()) { refs[b] = "="+a+"+1" }
   let sheet = SciSheet(refs,env)
   return try sheet.evaluateDependencies()["E45"]?.d == 225 && rejects(try sheet.values())
}())

test("试用示例后还原自己的数据",{
    var f = SciForm(.sheet)
    f.edit("47"); f.advance(); f.edit("=A1-8")
    f.toggleExample()
    let hasSample = f.entries["A1"] == "3" && f.canRestore
    f.toggleExample()
    return hasSample && !f.canRestore && f.entries == ["A1":"47","B1":"=A1-8"]
}())
test("改过示例后当作新输入保存",{
    var f = SciForm(.polynomial)
    f.toggleExample(); f.edit("8")
    return f.values == ["8","-5","6"] && !f.canRestore
}())
test("合法函数在零处无定义也允许保存",try {
    var form = SciForm(.define); form.edit("ln(x-4000)")
    return try form.run(in:env).definitions[.fx] != nil
}())

test("Norm 1 小于 0.01 进入科学计数",SciFormat.norm1.label(try env.value("1/200")) == "5 × 10⁻³")
test("Norm 2 同样的数写成小数",SciFormat.norm2.label(try env.value("1/200")) == "0.005")
test("Norm 2 下边界",SciFormat.norm2.label(try env.value("1/1000000000")) == "0.000000001")
test("Norm 1 十位大数使用指数",SciFormat.norm1.label(try env.value("10^10")) == "1 × 10¹⁰")
test("Norm 2 仍保留十位有效数字",SciFormat.norm2.label(try env.value("-1/3000")) == "−0.0003333333333")
test("Fix 保留前导零及尾零",SciFormat.fixed.label(try env.value("1/2"),digits:4) == "0.5000")
test("Fix 末位刚好 5 向上进位",SciFormat.fixed.label(try env.value("1/8"),digits:2) == "0.13")
test("Sci 进位改变指数",SciFormat.scientific.label(try env.value("9999"),digits:3) == "1.00 × 10⁴")
test("小数格式切回原分数只按一次",{
    var c = Calculator(), panel = SciPanel()
    c.type("1/7"); c.press(.equals)
    panel.format = .decimal
    panel.flip(calc:&c)
    return panel.format == .standard && c.now?.flat == false
}())
test("默认显示精度和一次性切换分开",{
    var c = Calculator(), panel = SciPanel()
    c.type("1/7"); c.press(.equals)
    panel.prefer(.fixed)
    panel.flip(calc:&c)
    let exact = panel.format == .standard && c.now?.flat == false
    panel.flip(calc:&c)
    return exact && panel.format == .fixed && panel.preferred == .fixed
}())

test("创建单位矩阵只要阶数",try {
    var f = SciForm(.matrix); f.choose(0,6)
    guard f.fields.map(\.name) == ["阶数"], f.layout.choices.map(\.name) == ["运算"] else { return false }
    f.edit("3")
    let m = try f.run(in:env).matrix
    return m?.h == 3 && m?.w == 3 && m?.a[1][1].d == 1 && m?.a[1][0].d == 0
}())
test("四舍五入避开二进制尾差",try {
    var f = SciForm(.round); f.edit("1.005")
    return try f.run(in:env).rows[0][1].number?.d == 1.01
}())
test("负数中点往远离零的方向取整",try {
    var f = SciForm(.round); f.edit("-1.005")
    return try f.run(in:env).rows[0][1].number?.d == -1.01
}())
test("余弦定理核对课内公式表",try env.value("sqrt(3^2+4^2-2*3*4*cos(60))").exactly == "√13")
test("从弧度算同一道余弦定理",try SciEnvironment(angle:.radian).value("sqrt(3^2+4^2-2*3*4*cos(pi/3))").exactly == "√13")
test("换成百分度后直角正弦仍为一",try SciEnvironment(angle:.gradian).value("sin(100)").exactly == "1")
test("用户修改角度单位时重算当前显示",{
   var c = Calculator()
   c.type("cos(60)"); c.press(.equals)
   let first = c.now?.value.exactly == "1/2"
   c.setAngle(.radian)
   return first && near(c.now?.value.d ?? 0,cos(60.0))
}())
test("存变量后保留精确值",{
   var c = Calculator()
   c.type("sqrt(13)"); c.press(.equals)
   c.memory.values["A"] = c.ans
   c.press(.variable("A")); c.press(.square); c.press(.equals)
   return c.now?.value.exactly == "13"
}())

checkPen { bad in checked += 1; if let bad { print("不过  "+bad); failed += 1 } }

print("\(checked-failed) 条过，\(failed) 条不过")
if failed != 0 { exit(1) }
