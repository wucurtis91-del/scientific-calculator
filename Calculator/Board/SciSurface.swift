import SwiftUI

/// 菜单和结果，盖住键盘那一整片。填写页在 PhoneRoot 里，跟键盘摆在一起
struct SciSurface: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat, flat: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    private var panel: SciPanel { desk.panel }
    private var columns: Int { flat ? 5 : 3 }
    private var transition: AnyTransition {
        if still || desk.menuDirection == 0 { return .asymmetric(insertion:.opacity.animation(Moves.fade(0.14).after(0.04)),removal:.opacity.animation(Moves.fade(0.06))) }
        let dx = CGFloat(desk.menuDirection)*u
        // 旧的先快快淡掉，新的带着一点位移进来，两页的字不叠着
        return .asymmetric(insertion:.offset(x:24*dx).combined(with:.opacity).animation(Moves.fade(0.14).after(0.04)),removal:.offset(x:-12*dx).combined(with:.opacity).animation(Moves.fade(0.06)))
    }
    var body: some View {
        Group {
            switch panel.page {
            case .keys,.form: EmptyView()
            case .result: SciOutput(desk:desk,wide:wide,high:high,u:u)
            case .cw(.factor): CWFactor(desk:desk,wide:wide,high:high,u:u)
            default: menu
            }
        }.font(Ink.font(15*u)).buttonStyle(.plain)
            .id(panel.page).transition(transition).frame(width:wide,height:high).clipped()
            .onAppear { desk.columns = columns }
            .onChange(of:flat) { desk.columns = columns }
    }

    private var menu: some View {
        let compact = desk.menuKeys && desk.allowsMenuKeys
        let h = min(43*u,high*0.18)
        let pad = compact ? min(172*u,high*0.45) : 0
        let side = compact && flat ? wide*0.43 : 0
        return HStack(spacing:0) {
            VStack(spacing:0) {
                let viewport = high - h - (flat ? 0 : pad)
                switch panel.page {
                case .home,.cw(.list):
                    CWGrid(desk:desk,wide:wide-side,high:viewport,u:u,columns:columns)
                default:
                    CWList(desk:desk,wide:wide-side,high:viewport,u:u)
                }
                CWNavigation(desk:desk,wide:wide-side,high:h,u:u)
                if compact && !flat { CWShortcutPad(desk:desk,wide:wide,high:pad,u:u) }
            }
            if side > 0 { CWShortcutPad(desk:desk,wide:side,high:high,u:u) }
        }
    }
}

/// 菜单可以按编号直达。点「123」才出现，键序与主键盘一致。
struct CWShortcutPad: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    private static let rows = [["7","8","9","↩","AC"],["4","5","6","×","÷"],["1","2","3","+","−"],["0",".","收起编号键盘"]]
    var body: some View {
        VStack(spacing:0) {
            ForEach(Self.rows.indices,id:\.self) { i in
                HStack(spacing:0) {
                    ForEach(Self.rows[i],id:\.self) { label in
                        let hide = label == "收起编号键盘", digit = Int(label)
                        Button { CalcClicks.label(label); desk.menuInput(label) } label: {
                            Group {
                                if label == "↩" { Image(systemName:"arrow.uturn.backward") }
                                else if hide { Label(desk.tr(label),systemImage:"keyboard.chevron.compact.down") }
                                else { Text(label) }
                            }
                            .font(Ink.font((hide ? 13 : digit == nil ? 15 : 19)*u,nil,.medium))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(label == "AC" ? Ink.red : digit == nil ? Ink.pen : Ink.black)
                            .frame(width:wide/5*(hide ? 3 : 1),height:high/4).contentShape(.rect)
                        }.firstClick().buttonStyle(CalcCap(key:digit.map(CalcKey.digit) ?? .add,u:u))
                            .accessibilityLabel(desk.menuInputName(label))
                    }
                }
            }
        }.frame(width:wide,height:high)
    }
}

struct CWNavigation: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    private static let controls: [(String,String,CWAction)] = [
        ("chevron.up.2","上一页",.pageBy(-1)),("chevron.left","向左",.key(.left)),("chevron.up","向上",.key(.up)),
        ("","OK",.ok),("chevron.down","向下",.key(.down)),("chevron.right","向右",.key(.right)),("chevron.down.2","下一页",.pageBy(1))
    ]
    var body: some View {
        HStack(spacing:0) {
            ForEach(Self.controls.indices,id:\.self) { i in
                let (icon,name,action) = Self.controls[i]
                Button { CalcClicks.key(action); desk.moveMenu(action) } label: {
                    Group {
                        if icon.isEmpty { Text("OK") } else { Image(systemName:icon) }
                    }.font(Ink.font(14*u,nil,.semibold))
                    .foregroundStyle(icon.isEmpty ? Color.white : Ink.pen)
                    .frame(width:wide/7,height:high).contentShape(.rect)
                }.firstClick().accessibilityLabel(desk.tr(name))
                    .buttonRepeatBehavior(icon.isEmpty ? .disabled : .enabled)
                    .buttonStyle(CalcCap(key:icon.isEmpty ? .equals : .add,u:u))
            }
        }.frame(width:wide,height:high)
    }
}

struct CWGrid: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat, columns: Int
    private var home: Bool { desk.panel.page == .home }
    private var height: CGFloat { high/CGFloat(15/columns) }
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let items = desk.currentOptions, index = desk.currentIndex
        let start = (index/15)*15
        VStack(spacing:0) {
            ForEach(0..<(15/columns),id:\.self) { row in
                HStack(spacing:0) {
                    ForEach(0..<columns,id:\.self) { col in
                        let i = start + row*columns + col
                        if items.indices.contains(i) {
                            let item = items[i], current = index == i
                            Button { CalcClicks.key(.ok); desk.choose(i) } label: {
                                tile(item,i,current).frame(width:wide/CGFloat(columns),height:height)
                                    .background { if current {
                                        RoundedRectangle(cornerRadius:13*u).fill(Ink.pen.opacity(0.105))
                                            .matchedGeometryEffect(id:"call",in:highlight).padding(2*u)
                                    } }
                                    .contentShape(.rect)
                            }.firstClick().accessibilityLabel(desk.tr(item.name))
                        } else { Color.clear.frame(width:wide/CGFloat(columns),height:height) }
                    }
                }
            }
        }.frame(width:wide,height:high)
            .animation(still ? nil : Moves.fade(0.16),value:index)
            .gesture(DragGesture(minimumDistance:22).onEnded { value in
                if abs(value.translation.height) > 22 { desk.moveMenu(.pageBy(value.translation.height > 0 ? -1 : 1)) }
            })
    }
    private func tile(_ item: CWOption,_ i: Int,_ current: Bool) -> some View {
        let shortcut = home ? desk.layout.apps[i].shortcut : CWLayout.shortcuts[i%15]
        return VStack(spacing:min(height*0.06,6*u)) {
            if home && height > 49*u {
                Group {
                    switch item.name {
                    case "进制": Text("101").monospacedDigit()
                    case "复数": Text("a+bi").italic()
                    case "方程": Text("x²").italic()
                    case "不等式": Text("≥")
                    default: Image(systemName:desk.layout.apps[i].icon)
                    }
                }.font(Ink.font(min(21*u,height*0.29),nil,.medium)).foregroundStyle(Ink.pen).frame(height:min(25*u,height*0.35))
            }
            Text(desk.tr(item.name)).font(Ink.font(14*u,nil,current ? .semibold : .medium))
                .minimumScaleFactor(0.62).lineLimit(1).padding(.horizontal,(height <= 49*u && desk.prefs.hasNumbers ? 15 : 5)*u)
            if !home && height > 46*u && !item.detail.isEmpty {
                Text(desk.tr(item.detail)).font(Ink.font(11*u)).minimumScaleFactor(0.63).lineLimit(1).foregroundStyle(Ink.grey)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .overlay(alignment:.topLeading) {
            if desk.prefs.hasNumbers && !shortcut.isEmpty {
                Text(shortcut).font(Ink.font(11*u,nil,.semibold)).monospacedDigit()
                    .foregroundStyle(current ? Ink.pen : Ink.grey).padding(.leading,9*u).padding(.top,4*u)
            }
        }
    }
}

struct CWList: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    private var page: SciPage { desk.panel.page }
    /// 变量表里能存数。给填写页挑变量的时候只管插进去，从一份结果上点开的还能存
    private var stores: Bool { page == .memory && desk.editing == nil && (!desk.panel.filling || desk.panel.showing) }
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let items = desk.currentOptions, focus = desk.currentIndex
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    legend
                    ForEach(items.indices,id:\.self) { i in
                        line(items[i],i).id(i)
                            .background(i == focus ? Ink.pen.opacity(0.095) : .clear,in:.rect(cornerRadius:10*u))
                    }
                }.padding(5*u)
            }
            .safeAreaInset(edge:.top,spacing:0) { notice }
            .frame(width:wide,height:high).background(Ink.sheet).clipShape(.rect(cornerRadius:14*u))
            .onChange(of:focus) { _,next in
                withAnimation(still ? nil : Moves.fade(0.1)) { proxy.scrollTo(next) }
            }
            .onAppear { if focus > 0 { proxy.scrollTo(focus,anchor:.center) } }
            .onChange(of:high) { if focus > 0 { proxy.scrollTo(focus) } }      // 窗口拖矮了，选中的那一条还要露着
            .onChange(of:desk.panel.error ?? desk.stored) { DispatchQueue.main.async { proxy.scrollTo(desk.currentIndex) } }    // 上面多了一行字，别把选中的那条盖住
        }
    }
    /// 存好了、出错了，钉在最上面。跟着列表滚的话，在底下按「存入」就看不见
    @ViewBuilder private var notice: some View {
        if let text = desk.panel.error ?? (desk.stored.isEmpty ? nil : desk.stored) {
            Text(desk.tr(text)).font(Ink.font(13*u,nil,.medium)).foregroundStyle(desk.panel.error == nil ? Ink.pen : Ink.red)
                .padding(.horizontal,15*u).padding(.vertical,8*u).frame(maxWidth:.infinity,alignment:.leading).background(Ink.sheet)
        }
    }
    @ViewBuilder private var legend: some View {
        switch page {
        case .cw(.confirm(let what)): detail(desk.tr(what.detail))
        case .memory: detail(desk.tr(stores ? "选中变量可赋值、调用或编辑。" : "插入变量"))
        case .format: if desk.c.now == nil { detail(desk.tr("先按等号得到结果，再选格式。")) }
        case .display: detail(desk.tr("用 1 ÷ 700 预览。选择后用于以后的普通计算。"))
        default: EmptyView()
        }
    }
    private func detail(_ s: String) -> some View {
        Text(s).font(Ink.font(13*u,nil,.medium)).foregroundStyle(Ink.grey)
            .padding(.horizontal,10*u).padding(.vertical,8*u)
    }
    private func line(_ item: CWOption,_ i: Int) -> some View {
        let name = desk.tr(item.name)
        return HStack(spacing:0) {
            Button { CalcClicks.key(.ok); desk.choose(i) } label: {
                HStack(spacing:7*u) {
                    if page != .memory && desk.prefs.hasNumbers && i < CWLayout.shortcuts.count {
                        let shortcut = page == .cw(.count(.fixed)) ? String(i) : CWLayout.shortcuts[i]
                        Text(shortcut).monospacedDigit().font(Ink.font(12*u,nil,.medium))
                            .foregroundStyle(Ink.pen).frame(width:16*u)
                    }
                    Text(name).lineLimit(2).minimumScaleFactor(0.75).layoutPriority(1)
                    Spacer(minLength:0)
                    if !item.detail.isEmpty {
                        Text(desk.tr(item.detail)).font(Ink.font(13*u)).lineLimit(2).minimumScaleFactor(0.7)
                            .multilineTextAlignment(.trailing).foregroundStyle(Ink.grey)
                    }
                    if item.selected || item.navigates {
                        Image(systemName:item.selected ? "checkmark" : "chevron.right").font(Ink.font(12*u,nil,.semibold))
                            .foregroundStyle(item.selected ? Ink.pen : Ink.grey)
                    }
                }.padding(.horizontal,8*u).frame(maxWidth:.infinity,minHeight:44*u).contentShape(.rect)
            }.firstClick().disabled(item.disabled).opacity(item.disabled ? 0.45 : 1)
                .accessibilityLabel(page == .memory ? desk.tr("变量")+" "+name : name)
                .accessibilityValue(desk.tr(item.detail)).accessibilityAddTraits(item.selected ? .isSelected : [])
            if stores {
                Button { CalcClicks.key(.shift); desk.currentIndex = i; desk.register(item.name) } label: {
                    Text(desk.tr("存入")).font(Ink.font(13*u,nil,.semibold)).foregroundStyle(Ink.pen)
                        .frame(width:54*u,height:44*u).contentShape(.rect)
                }.firstClick().accessibilityLabel(desk.tr("存入")+" "+name)
            }
        }
    }
}

struct CWFactor: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    private let buttons = [["7","8","9","⌫"],["4","5","6","AC"],["1","2","3","0"]]
    var body: some View {
        let h = min(52*u,high/5)
        VStack(spacing:0) {
            Spacer(minLength:0)
            HStack {
                Text("Simp").foregroundStyle(Ink.pen)
                Spacer()
                Text(desk.factor.isEmpty ? "…" : desk.factor).monospacedDigit()
            }.font(Ink.font(21*u,nil,.medium)).padding(.horizontal,14*u)
            if let err = desk.panel.error { Text(desk.tr(err)).font(Ink.font(13*u)).foregroundStyle(Ink.red) }
            Spacer(minLength:0)
            ForEach(buttons.indices,id:\.self) { i in
                HStack(spacing:0) {
                    ForEach(buttons[i],id:\.self) { key in
                        Button { CalcClicks.label(key); desk.factorKey(key) } label: { Text(key) }.buttonStyle(CalcCap(key:.digit(0),u:u))
                            .firstClick().frame(width:wide/4,height:h)
                    }
                }
            }
            Button { CalcClicks.key(.key(.equals)); desk.factorKey("EXE") } label: { Text("EXE") }
                .buttonStyle(CalcCap(key:.equals,u:u)).firstClick().frame(height:h)
        }.frame(width:wide,height:high)
    }
}
