import SwiftUI

/// 顶栏保留经常要看的状态，三角计算时不用打开设置才能看到角度单位。
struct SciStrip: View {
    let desk: CalcDesk, u: CGFloat
    var numbers = true                                                   // 菜单里要不要「123」那颗编号键盘的开关
    /// iPad 侧拉时左上角让给了窗口圆点，英文的长标题一行放不下就折成两行。iPhone 照旧缩一缩，摆一行
    private var lines: Int { UIDevice.current.userInterfaceIdiom == .pad ? 2 : 1 }
    private var title: String {
        switch desk.panel.page {
        case .cw(let m): return m.title
        case .home: return "计算模式"
        case .catalog: return "目录"
        case .group(let group): return group.rawValue
        case .form(let t): return t.rawValue
        case .choice(let i):
            let choices = desk.panel.form.layout.choices
            return choices.indices.contains(i) ? choices[i].name : "选择"
        case .result: return desk.panel.form.tool.rawValue+"结果"
        case .parameters: return desk.panel.form.tool.rawValue+"设置"
        case .memory: return "变量"
        case .format: return "结果格式"
        case .constants: return "科学常数"
        case .settings: return "设置"
        case .display: return "默认显示"
        case .keys: return ""
        }
    }
    var body: some View {
        HStack(spacing:0) {
            if desk.panel.page == .keys {
                if let edit = desk.editing {
                    button("取消","取消",width:48) { desk.cancelField() }
                    Spacer(minLength:0)
                    Text(desk.tr(edit.title)+" =").font(Ink.font(16*u,nil,.semibold)).lineLimit(1).minimumScaleFactor(0.67)
                    Spacer(minLength:0)
                    button("完成","完成",width:48,on:true) { desk.saveField() }
                } else if !desk.sleeping { status }
                else { Spacer(minLength:0) }
            } else {
                icon("chevron.left","返回计算器") { desk.back() }
                Text(desk.tr(title)).font(Ink.font(15*u,nil,.semibold)).lineLimit(lines).minimumScaleFactor(0.7).layoutPriority(1).contentTransition(.opacity)
                Spacer(minLength:0)
                if desk.panel.isForm {
                    if desk.panel.canGoEarlier { icon("clock.arrow.circlepath","查看计算历史") { desk.stepReplay(-1) } }
                    if desk.busy {
                        ProgressView().controlSize(.small)
                        button("取消","取消",width:48,on:true) { desk.stop() }
                    } else {
                        let restore = desk.panel.form.canRestore
                        button(restore ? "还原" : "示例",restore ? "还原输入" : "填入示例",width:desk.prefs.english ? 64 : 40) { desk.toggleExample() }
                    }
                }
                if numbers && desk.allowsMenuKeys {
                    button("123","编号键盘",width:43,on:desk.menuKeys) { desk.menuKeys.toggle(); desk.tapped() }
                }
                if desk.panel.page != .home { icon("square.grid.2x2","计算模式") { desk.go(.home) } }
                if desk.panel.page != .result && desk.editing == nil { angle }
            }
        }.buttonStyle(.plain).foregroundStyle(Ink.black)
    }
    @ViewBuilder private var status: some View {
        let c = desk.c
        button(desk.prefs.second ? "II" : "I","键位布局",width:34,on:true) { desk.go(.cw(.keyLayout)) }
        if desk.calculation != nil {
            ProgressView().controlSize(.small)
            button("取消","取消",width:48,on:true) { desk.stop() }
        } else if desk.panel.shift {
            button("x!","阶乘",width:42,on:true) { desk.press(.factorial) }
            button("%","百分号",width:38,on:true) { desk.press(.percent) }
            button("10ˣ","10 的几次方",width:44,on:true) { desk.press(.call(.ten)) }
        } else if !desk.stored.isEmpty {                                  // 长按答案存进了变量：说一声存好了，按下一颗键就收
            Text(desk.stored).font(Ink.font(14*u,Ink.exam)).foregroundStyle(Ink.pen).lineLimit(1).minimumScaleFactor(0.7).padding(.leading,8*u)
        } else if c.hasNext {
            button("下一式","下一式",width:61,on:true) { desk.press(.equals) }
        } else if c.verify {
            button("= ≠ ≤","关系符",width:64,on:true) { desk.go(.cw(.verify)) }
            button("验证","关闭运算验证",width:50,on:true) { desk.perform(.verify) }
        } else if c.overwrite || c.inserting {
            button(c.overwrite ? "OVR" : "INS","插入",width:48,on:true) { desk.perform(.insert) }
        } else if c.manual {
            button("Simp","化简",width:50,on:c.now?.extra.divisor != nil) { desk.perform(.simple) }
            button("÷…","化简因数",width:43) { desk.go(.cw(.factor)) }
        } else {
            let style = desk.panel.format
            let tag = style == .standard ? (desk.prefs.io.linear ? "Line" : desk.prefs.io.decimal ? "Dec" : "Math") : style.rawValue
            button(tag,"本次结果格式",width:57) { desk.go(.format) }
            if desk.prefs.symbols { button("ENG","工程符号",width:43,on:true) { desk.go(.cw(.engineering)) } }
            else { button("Ans","Ans",width:42) { desk.press(.ans) } }
        }
        Spacer(minLength:0)
        if !c.past.isEmpty { icon("clock.arrow.circlepath","查看计算历史") { desk.press(.up) } }
        angle
    }
    private var angle: some View {
        button(desk.c.angle.rawValue,desk.c.angle.rawValue + "，现在用" + desk.c.angle.title,width:48,on:true) { desk.press(.angle) }
            .contextMenu {
                ForEach(CalcAngle.allCases,id:\.self) { item in Button(desk.tr(item.title)) { desk.change(item) } }
            }
    }
    private func button(_ text: String,_ name: String,width: CGFloat,on: Bool = false,_ action: @escaping () -> Void) -> some View {
        Button { CalcClicks.key(.shift); action() } label: {
            Text(desk.tr(text)).font(Ink.font(13*u,nil,.semibold)).lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(on ? Ink.pen : Ink.black).frame(width:(width-3)*u,height:28*u)
                .background(on ? Ink.pen.opacity(0.10) : Color.clear,in:.capsule)
                .frame(width:width*u,height:44*u).contentShape(.rect)
        }.firstClick().accessibilityLabel(desk.tr(name)).help(desk.tr(name))
    }
    private func icon(_ image: String,_ name: String,_ action: @escaping () -> Void) -> some View {
        Button { CalcClicks.key(.shift); action() } label: {
            Image(systemName:image).font(Ink.font(15*u,nil,.medium)).frame(width:(desk.panel.isForm ? 33 : 40)*u,height:44*u).contentShape(.rect)
        }.firstClick().accessibilityLabel(desk.tr(name)).help(desk.tr(name))
    }
}
