import SwiftUI

/// 顶部三行负责导航，随后两行科学键、四行数字键。横屏时仅重新排列位置。
struct CWDeck: View {
    let desk: CalcDesk, wide: CGFloat, height: CGFloat, u: CGFloat, flat: Bool
    var send: ((CWAction) -> Void)? = nil                                // 按下去交给谁，不传就直接按进 desk
    var live: ((CWAction) -> Bool)? = nil                                // 这一屏用得上哪些键，用不上的变淡、点不着；不传就都能点
    private var shifted: Bool { desk.panel.shift }
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let rows = desk.layout.rows(flat:flat)
        VStack(spacing:0) {
            ForEach(rows.indices,id:\.self) { i in
                let row = rows[i], nav = !flat && i < 3
                let width = !flat && i == 0 ? wide/6 : wide/CGFloat(row.count)
                let high = flat ? height/4 : height * (nav ? 0.097 : i < 5 ? 0.1135 : 0.1205)
                HStack(spacing:0) {
                    ForEach(row.indices,id:\.self) { j in
                        if !flat, i == 0, j == 2 || j == 3 {
                            Color.clear.frame(width:width,height:high)
                        }
                        cap(row[j],at:i,height:high,slim:width < 46*u).frame(width:width,height:high)
                    }
                }
            }
        }.frame(width:wide,height:height)
    }
    private func cap(_ key: CWKey,at row: Int,height h: CGFloat,slim: Bool) -> some View {
        let label = key.label(shifted)
        let nav = key.action.isNavigation
        let accent = key.action == .shift && shifted || key.alt?.action == .insert && desk.inserting
        let repeated = label.action.repeats
        let rich = h >= (nav ? 32 : 35)*u && (!nav || key.action == .page(.catalog))
        let caption = key.alt == nil || shifted ? "" : key.alt!.text
        let on = live?(label.action) ?? true
        return Button {
            CalcClicks.key(label.action)
            if let send { send(label.action) } else { desk.perform(label.action) }
        } label: {
            ZStack(alignment:.center) {
                if !caption.isEmpty && rich {
                    Group { if let icon = key.alt?.action.icon { Image(systemName:icon) } else { Text(desk.tr(caption)) } }.font(Ink.font(9*u,nil,.semibold))
                        .foregroundStyle(key.action == .key(.equals) ? Color.white.opacity(0.87) : Ink.pen)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .padding(.top,3*u).padding(.trailing,7*u)
                }
                face(label,nav:nav,shift:shifted && key.alt != nil,slim:slim)
                    .padding(.top,rich && !caption.isEmpty ? 7*u : 0)
                    .id(label.text).transition(.opacity)
                    .animation(still ? nil : Moves.fade(0.10),value:shifted)
                if accent { RoundedRectangle(cornerRadius:9*u).strokeBorder(Ink.pen,lineWidth:1.6*u).padding(2.4*u) }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(.rect)
        }
        .buttonStyle(CalcCap(key:label.action.cap,u:min(u,h/35)))
        .buttonRepeatBehavior(repeated ? .enabled : .disabled)
        .firstClick().disabled(!on || desk.sleeping && label.action != .power).opacity(on ? 1 : 0.35)
        .accessibilityLabel(desk.tr(label.name)).help(desk.tr(label.name))
        .accessibilityHint(desk.tr(caption).isEmpty ? "" : "SHIFT " + desk.tr(caption))
    }
    /// 手机横着写格子时键很窄，英文整个词放不下，换成短的。念出来的还是整个词
    private static let short = ["Variables":"Vars","Function":"Func","Convert":"Conv"]
    @ViewBuilder private func face(_ label: CWKey.Label,nav: Bool,shift: Bool,slim: Bool) -> some View {
        if let icon = label.action.icon {
            Image(systemName:icon).font(Ink.font(14*u,nil,.semibold))
                .foregroundStyle(Ink.pen)
        } else if label.action == .key(.frac) {
            VStack(spacing:2*u) {
                RoundedRectangle(cornerRadius:1).stroke(lineWidth:1.1*u).frame(width:7*u,height:5*u)
                Rectangle().frame(width:15*u,height:1.1*u)
                RoundedRectangle(cornerRadius:1).stroke(lineWidth:1.1*u).frame(width:7*u,height:5*u)
            }
        } else {
            let full = desk.tr(label.text), title = slim ? Self.short[full] ?? full : full, number = label.action.isLarge
            let size: CGFloat = nav ? 12.5 : number ? 19.5 : title.count > 3 ? 13.5 : 15.5
            Text(title).font(Ink.font(size*u,nil,number ? .medium : .semibold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(slim ? 0.6 : 0.65)
                .foregroundStyle(label.action == .key(.equals) ? Color.white :
                    label.action == .key(.clear) ? Ink.red : shift || nav || !number ? Ink.pen : Ink.black)
                .padding(.horizontal,(slim ? 3.5 : 4)*u)
        }
    }
}

private extension CWAction {
    var cap: CalcKey {
        switch self {
        case .key(let k): return k
        case .approximate: return .equals
        default: return .angle
        }
    }
    var isLarge: Bool {
        switch self {
        case .key(.digit),.key(.add),.key(.sub),.key(.dot),.key(.mul),.key(.div),.key(.root): true
        default: false
        }
    }
    var isNavigation: Bool {
        switch self {
        case .key(.left),.key(.right),.key(.up),.key(.down),.pageBy,.ok,.shift,.back,.power,.page: true
        default: false
        }
    }
    var repeats: Bool {
        switch self { case .key(.left),.key(.right),.key(.up),.key(.down),.pageBy,.key(.back): true; default: false }
    }
    var icon: String? {
        switch self {
        case .page(.home): "house"
        case .page(.settings): "slider.horizontal.3"
        case .key(.left): "chevron.left"
        case .key(.right): "chevron.right"
        case .key(.up): "chevron.up"
        case .key(.down): "chevron.down"
        case .pageBy(let d): d > 0 ? "chevron.down.2" : "chevron.up.2"
        case .back: "arrow.uturn.backward"
        case .key(.back): "delete.backward"
        case .boundary(let end): end ? "arrow.right.to.line" : "arrow.left.to.line"
        case .polar: "angle"
        default: nil
        }
    }
}
