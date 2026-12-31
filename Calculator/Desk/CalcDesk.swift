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
    var panel: SciPanel = {
        var value = SciPanel()
        guard let defaults = CalcDesk.defaults else { return value }
        if let code = defaults.string(forKey:"calc.output"), let style = SciFormat(rawValue:code) { value.prefer(style) }
        if defaults.object(forKey:"calc.places") != nil { value.digits = min(10,max(0,defaults.integer(forKey:"calc.places"))) }
        return value
    }()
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
    @ObservationIgnored var undo: Calculator?
    private(set) var taps = 0
    func tapped() { taps += 1 }
    func press(_ k: CalcKey) {
        guard !sleeping else { return }
        if calculation != nil { stop() }
        if editing != nil && k == .equals { saveField(); return }
        if navigate(k) { return }
        if k == .angle { change(c.rad ? .degree : .radian); return }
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
            c = value; calculation = nil; busy = false; turning = nil; keepAngle()
        }
    }
    func place(_ s: CalcSpot) { if calculation != nil { stop() }; browse = nil; c.place(s) }
    func recall(_ p: Calculator.Past) { if calculation != nil { stop() }; undo = c; freshLine(); c.recall(p); taps += 1 }
    func take(_ v: CalcValue) { if calculation != nil { stop() }; undo = c; freshLine(); c.take(v); taps += 1 }
    func type(_ s: String) { guard !sleeping else { return }; if calculation != nil { stop() }; undo = c; freshLine(); c.type(prefs.comma && s == "," && !c.listing ? "." : s) }
    func paste(_ s: String) { guard !sleeping else { return }; if let v = CalcClip.long(s) { take(v); return }; if calculation != nil { stop() }; undo = c; freshLine(); c.paste(plain(s)) }

}
