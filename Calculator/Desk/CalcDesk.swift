import SwiftUI

/// 一整台计算器的状态。界面只读它、按它的键，算的那一半在 Core/CalcEngine.swift
///   CalcDesk.now               全软件一台
///   desk.perform(action)       按键盘上的一颗键
///   desk.hear(.text("2+3"))    外接键盘的一下，见 CalcHardKey.swift
/// 角度单位、显示格式和各项设置记在这台设备上
@MainActor @Observable final class CalcDesk {
    static let now = CalcDesk()
    /// 开发版加启动参数 -CleanDesk 1，从默认设置起步，也不改动存着的设置
    static let defaults: UserDefaults? = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey:"CleanDesk") { return nil }
        #endif
        return .standard
    }()
    /// 头一次打开跟系统语言走：中文系统用中文，其他都用英文
    static var systemEnglish: Bool { Locale.preferredLanguages.first?.hasPrefix("zh") != true }
    var c: Calculator = {
        var c = Calculator(rad:CalcDesk.defaults?.bool(forKey:"calc.rad") == true)
        c.cw = true
        if CalcDesk.defaults?.bool(forKey:"calc.grad") == true { c.setAngle(.gradian) }
        return c
    }()
    var pen: SciPen?                                                     // 填写页里正在写的那一格
    @ObservationIgnored var pasted: SciPaste?                            // 填写页里刚粘的一整片
    @ObservationIgnored var touchedCell: Int?                            // 刚才用手点的是哪一格
    private(set) var tall = false                                        // 填写页开着，上面那张纸要高一截。单独记着，每按一下键不用惊动摆位置的那一层
    var panel: SciPanel = {
        var value = SciPanel()
        guard let defaults = CalcDesk.defaults else { return value }
        if let code = defaults.string(forKey:"calc.output"), let style = SciFormat(rawValue:code) { value.prefer(style) }
        if defaults.object(forKey:"calc.places") != nil { value.digits = min(10,max(0,defaults.integer(forKey:"calc.places"))) }
        return value
    }() { didSet { if tall != panel.filling { tall = panel.filling } } }
    var prefs = CWPreferences() {
        didSet {
            if let data = try? JSONEncoder().encode(prefs) { CalcDesk.defaults?.set(data,forKey:"calc.settings") }
            if oldValue.sound && !prefs.sound { CalcClicks.shared.stop() }
            applySettings()
        }
    }
    var browse: Int?
    var focus = [SciPage:Int]()
    var columns = 3
    var menuDirection = 0
    var menuKeys = false
    var engShift = 0
    var sleeping = false
    var forceExact = false
    var editing: CWField?
    var factor = ""
    var stored = ""
    var busy = false
    init() {
        if let d = CalcDesk.defaults?.data(forKey:"calc.settings"),
           let v = try? JSONDecoder().decode(CWPreferences.self,from:d) { prefs = v }
        else { prefs.english = Self.systemEnglish }
        if panel.preferred == .norm1 || panel.preferred == .norm2 {
            prefs.norm2 = panel.preferred == .norm2
            panel.prefer(.standard)
        }
        applySettings()
    }
    @ObservationIgnored var operation: Task<SciReport,Error>?
    @ObservationIgnored var calculation: Task<Calculator,Never>?
    @ObservationIgnored var generation = 0
    @ObservationIgnored var turning: CalcAngle?                          // 正在后台按这个单位重算亮着的答案
    @ObservationIgnored var storing: [String] = []                       // 等着算完存进哪几个变量
    @ObservationIgnored var undo: Calculator?
    private(set) var taps = 0
    func tapped() { taps += 1 }
    func press(_ k: CalcKey) {
        guard !sleeping else { return }
        if calculation != nil, k != .angle || editing != nil { stop() }      // 换单位的自己会停，还要接着存进等着的那几个变量
        if editing != nil && k == .equals { saveField(); return }
        if navigate(k) { return }
        if k == .angle { change((turning ?? c.angle) == .radian ? .degree : .radian); return }      // 正在后台换着单位的，从要换成的那个接着换
        if k == .flip { flipOutput(); return }
        if ![.left,.right,.up,.down].contains(k) { undo = c }
        freshLine()
        if k == .equals && c.needsAnalysis {
            evaluate { $0.press(.equals) }; tapped(); return
        }
        c.press(k); taps += 1
        if k == .equals && c.now?.row.contains(.sign(.cw(.dms))) == true { panel.format = .dms }
    }
    /// 长求和和积分均在主线程外试值。继续编辑、收起或切换菜单时放弃先前的计算。
    func evaluate(_ work: @escaping @Sendable (inout Calculator) -> Void) {
        stop()
        let snapshot = c, token = generation
        busy = true
        let task = Task.detached(priority:.userInitiated) {
            let next = try? CalcRoom.deep { var next = snapshot; work(&next); return next }
            return next ?? snapshot
        }
        calculation = task
        Task {
            let value = await task.value
            guard generation == token else { return }
            let names = storing; storing = []
            c = value; calculation = nil; busy = false; turning = nil; keepAngle(); names.forEach(keep)
        }
    }
    func place(_ s: CalcSpot) { if calculation != nil { stop() }; if panel.shift { panel.shift = false }; browse = nil; c.place(s) }
    func recall(_ p: Calculator.Past, at spot: CalcSpot? = nil) { if calculation != nil { stop() }; undo = c; freshLine(); c.recall(p); if let spot { c.place(spot) }; taps += 1 }
    func take(_ v: CalcValue) { if calculation != nil { stop() }; undo = c; freshLine(); c.take(v); taps += 1 }
    func type(_ s: String) {
        guard !sleeping else { return }
        if s == "=" || s == "＝", !c.verify { press(.equals); return }      // 键盘上的 = 就是 EXE，验算的时候才照字写
        if calculation != nil { stop() }; undo = c; freshLine()
        c.type(prefs.comma && s == "," && !c.listing ? "." : s)          // 小数点设成逗号的，敲的逗号就是小数点。log(2,8) 里还是分隔
    }
    func paste(_ s: String) { guard !sleeping else { return }; if let v = CalcClip.long(s) { take(v); return }; if calculation != nil { stop() }; undo = c; freshLine(); c.paste(plain(s)) }

}
