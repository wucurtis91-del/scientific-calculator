import Foundation

enum CWMenu: Hashable, Sendable {
    case conversions, conversion(Int), list, tools, simplify, functions, probability, numeric, angles, trig, engineering
    case expressions, other, verify, calculation, system, reset, confirm(CWReset), io, units, display
    case variable(String), assignment, factor, language, contrast, count(SciFormat), keyLayout, group(Int)
    case setting(CWSetting), norm
    var title: String {
        switch self {
        case .conversions: "单位换算"
        case .conversion(let i): SciConversion.groups.indices.contains(i) ? SciConversion.groups[i].0 : "单位换算"
        case .list: "目录列表"
        case .tools: "工具"
        case .simplify: "分数化简"
        case .functions: "函数"
        case .probability: "概率"
        case .numeric: "数值计算"
        case .angles: "角度与坐标"
        case .trig: "三角与双曲函数"
        case .engineering: "工程符号"
        case .expressions: "多语句与赋值"
        case .other: "其他"
        case .verify: "运算验证"
        case .calculation: "计算设置"
        case .system: "系统设置"
        case .reset: "复位"
        case .confirm(let what): what.rawValue
        case .io: "输入 / 输出"
        case .units: "角度单位"
        case .display: "显示格式"
        case .setting(let flag): flag.title
        case .norm: "Norm"
        case .assignment: "赋值"
        case .factor: "化简因数"
        case .language: "语言"
        case .contrast: "对比度"
        case .count: "指定显示位数"
        case .keyLayout: "键位布局"
        case .variable(let name): name + " ="
        case .group(let index): SciConstant.groups[index].0
        }
    }
}

enum CWAction: Hashable, Sendable {
    case key(CalcKey), page(SciPage), shift, power, off, back, ok, pageBy(Int)
    case insert, approximate, imaginary, polar, equality, dms, boundary(Bool)
    case undo, simple, manual(Bool), verify, assign(String), define(Int), constant(Int,Int)
    case style(SciFormat,Bool), precision(SciFormat,Int), choice(Int,Int)
    case io(CWIO), angle(CalcAngle), reset(CWReset), contrast(Int), english(Bool), layout(Bool)
    case setting(CWSetting,Bool), load(String), saveValue(String), editValue(String)
}

enum CWSetting: Hashable, Sendable {
    case symbols, mixed, polar, comma, group, scientific, menuFirst, small, numbers, sound, haptic
    var title: String {
        switch self {
        case .symbols: "工程符号"
        case .mixed: "分数结果"
        case .polar: "复数结果"
        case .comma: "小数点"
        case .group: "数字分隔符"
        case .scientific: "×10ˣ 键"
        case .menuFirst: "转换键"
        case .small: "字体大小"
        case .numbers: "选项编号"
        case .sound: "按键音"
        case .haptic: "按键震动"
        }
    }
    /// 顺序决定按 1 和 2 分别选择什么。未显示选项编号时仍应接受原键序。
    var choices: [(name:String,value:Bool)] {
        switch self {
        case .symbols,.numbers,.group,.sound,.haptic: [("开",true),("关",false)]
        case .mixed: [("带分数",true),("假分数",false)]
        case .polar: [("a+bi",false),("r∠θ",true)]
        case .comma: [("句点",false),("逗号",true)]
        case .scientific: [("×10^",false),("科学记数法",true)]
        case .menuFirst: [("标准 ↔ 小数",false),("转换菜单",true)]
        case .small: [("普通字体",false),("小字体",true)]
        }
    }
    var path: WritableKeyPath<CWPreferences,Bool> {
        switch self {
        case .symbols: \.symbols
        case .mixed: \.mixed
        case .polar: \.polar
        case .comma: \.comma
        case .group: \.group
        case .scientific: \.scientific
        case .menuFirst: \.menuFirst
        case .small: \.small
        case .numbers: \.numbers
        case .sound: \.sound
        case .haptic: \.haptic
        }
    }
}

struct CWKey: Hashable, Sendable {
    struct Label: Hashable, Sendable {
        let text: String, name: String, action: CWAction
        init(_ title: String,_ action: CWAction,_ name: String? = nil) {
            self.text = title; self.name = name ?? title; self.action = action
        }
    }
    let main: Label, alt: Label?
    var name: String { main.name }
    var action: CWAction { main.action }
    init(_ title: String,_ action: CWAction,_ name: String? = nil,_ alt: Label? = nil) {
        main = Label(title,action,name); self.alt = alt
    }
    func label(_ shifted: Bool) -> Label { shifted ? alt ?? main : main }
}

struct CWLayout: Sendable {
    let options: CWPreferences
    struct App: Sendable {
        let name: String, icon: String, page: SciPage, shortcut: String
        init(_ name: String,_ icon: String,_ page: SciPage,_ shortcut: String = "") {
            self.name = name; self.icon = icon; self.page = page; self.shortcut = shortcut
        }
    }
    static let shortcuts = ["1","2","3","4","5","6","7","8","9","0","+","−","×","÷","."]
    static func normalized(_ s: String) -> String { ["-":"−","*":"×","/":"÷"][s] ?? s }
    var apps: [App] { Self.orderedApps }
    private static let orderedApps: [App] = [
        .init("计算","plus.forwardslash.minus",.keys,"1"),
        .init("统计","chart.bar.xaxis",.group(.statistics),"2"),
        .init("概率分布","chart.line.uptrend.xyaxis",.group(.distributions),"3"),
        .init("电子表格","square.grid.3x3.topleft.filled",.form(.sheet),"4"),
        .init("函数表","tablecells",.form(.table),"5"),
        .init("方程","function",.group(.equation),"6"),
        .init("不等式","lessthan",.form(.inequality),"7"),
        .init("复数","number",.form(.complex),"8"),
        .init("进制","01.square",.form(.base),"9"),
        .init("矩阵","square.grid.3x3",.form(.matrix),"0"),
        .init("向量","arrow.up.right",.form(.vector),"+"),
        .init("比例","divide",.form(.ratio),"−"),
        .init("数学实验","dice",.group(.chance)),
        .init("目录","list.bullet",.catalog),
        .init("设置","gearshape",.settings)
    ]
    func app(_ shortcut: String) -> SciPage? {
        guard options.second, !shortcut.isEmpty else { return nil }
        return apps.first { $0.shortcut == Self.normalized(shortcut) }?.page
    }
    func rows(flat: Bool) -> [[CWKey]] {
        typealias K = CWKey
        typealias L = CWKey.Label
        func v(_ name: String) -> L { L(name,.key(.variable(name)),"变量 "+name) }
        func digit(_ i: Int,_ alt: L) -> K { K(String(i),.key(.digit(i)),nil,alt) }
        let second = options.second
        let a: [K] = [
            K("ON",.power,"开机"), K("⌂",.page(.home),"计算模式"),
            K("↑",.key(.up),"向上"), K("⇈",.pageBy(-1),"向上翻页")
        ]
        let b: [K] = [
            K("设置",.page(.settings)), K("↩",.back,"返回"), K("←",.key(.left),"向左",L("⇤",.boundary(false),"到行首")),
            K("OK",.ok), K("→",.key(.right),"向右",L("⇥",.boundary(true),"到行尾")), K("⇊",.pageBy(1),"向下翻页")
        ]
        let c: [K] = [
            K("SHIFT",.shift), K("变量",.page(.memory)), K("函数",.page(.cw(.functions))),
            K("↓",.key(.down),"向下"), K("目录",.page(.catalog),nil,second ? L("列表",.page(.cw(.list)),"目录列表") : nil),
            K("工具",.page(.cw(.tools)))
        ]
        let d: [K] = [
            K("x",.key(.variable("x")),"变量 x",L("° ′ ″",.dms,"度分秒")),
            K("▢⁄▢",.key(.frac),"分数",L("a b/c",.key(.template(.mixed)),"带分数")),
            K("√",.key(.root),"根号",L("ⁿ√",.key(.nroot),"几次根")),
            K("xⁿ",.key(.power),"次方",L("x⁻¹",.key(.reciprocal),"倒数")),
            K("x²",.key(.square),"平方",L("log",.key(.call(.log)),"常用对数 log")),
            K("logₐ",.key(.template(.log)),"任意底对数",L("ln",.key(.call(.ln)),"自然对数 ln"))
        ]
        let e: [K] = [
            K("(−)",.key(.minus),"负号",L("e",.key(.e),"e")),
            K("sin",.key(.call(.sin)),"正弦 sin",L("sin⁻¹",.key(.call(.asin)),"反正弦 sin⁻¹")),
            K("cos",.key(.call(.cos)),"余弦 cos",L("cos⁻¹",.key(.call(.acos)),"反余弦 cos⁻¹")),
            K("tan",.key(.call(.tan)),"正切 tan",L("tan⁻¹",.key(.call(.atan)),"反正切 tan⁻¹")),
            K("(",.key(.open),"左括号",L("=",.equality,"等号")),
            K(")",.key(.close),"右括号",L(",",.key(.comma),"逗号"))
        ]
        let f: [K] = [
            digit(7,L("π",.key(.pi))),digit(8,L("∠",.polar,"复数辐角")),digit(9,L("i",.imaginary,"虚数单位")),
            K("⌫",.key(.back),"删除",L("插入",.insert)),K("AC",.key(.clear),"清空",L("OFF",.off,"关机"))
        ]
        let g: [K] = [
            digit(4,v("A")),digit(5,v("B")),digit(6,v("C")),
            K("×",.key(.mul),"乘",L("∫",.key(.template(.integral)),"定积分")),
            K("÷",.key(.div),"除",L("d/dx",.key(.template(.diff)),"数值求导"))
        ]
        let h: [K] = [
            digit(1,v("D")),digit(2,v("E")),digit(3,v("F")),
            K("+",.key(.add),"加",L("nPr",.key(.nPr),"排列")),
            K("−",.key(.sub),"减",L("nCr",.key(.nCr),"组合"))
        ]
        let ans = L("Ans",.key(.ans),"Ans，上一次的结果")
        let change = L("转换",.key(.flip),"S⇔D，精确值和小数来回切")
        let menu = L("格式",.page(.format),"结果格式")
        let base = options.menuOnShift ? change : menu, alt = options.menuOnShift ? menu : change
        let j: [K] = [
            digit(0,v("x")), K(".",.key(.dot),"小数点",v("y")),K("×10ˣ",.key(.scientific),"科学记数法",v("z")),
            K(second ? "转换" : "格式",base.action,base.name,second ? alt : ans),
            K("EXE",.key(.equals),"等于",second ? ans : L("≈",.approximate,"小数结果"))
        ]
        if !flat { return [a,b,c,d,e,f,g,h,j] }
        // 横向把键盘拆成左右两块，数字和运算键的相邻关系不变。
        let nav = [a[0],a[1],a[2],a[3],b[0],b[1],b[5]]
        let extras = [b[2],b[3],b[4]]
        return [nav+f, [extras[0]]+c+g, [extras[1]]+d+h, [extras[2]]+e+j]
    }
}
