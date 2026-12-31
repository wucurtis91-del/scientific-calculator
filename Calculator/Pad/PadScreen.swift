import SwiftUI

/// 屏。一整张纸：顶上一条状态，底下是算式、菜单、表单或结果。键不在这里，换到哪一页键都不动。
struct PadScreen: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    private var columns: Int { wide > high*1.15 ? 5 : 3 }
    /// 旧的先快快淡掉，新的带着一点位移进来，两页的字不叠着。
    private var turn: AnyTransition {
        let dx = still ? 0 : CGFloat(desk.menuDirection)*u
        return .asymmetric(insertion:.offset(x:24*dx).combined(with:.opacity).animation(Moves.fade(0.14).after(0.04)),
                           removal:.offset(x:-12*dx).combined(with:.opacity).animation(Moves.fade(0.06)))
    }
    var body: some View {
        let edge = 8*u, strip = 44*u
        let w = wide-edge*2, h = high-strip-edge*1.75
        VStack(spacing:0) {
            // 窗口拉小以后左上角有系统那三个圆点，这一条往右让开
            SciStrip(desk:desk,u:u,numbers:false).containerCornerOffset(.leading,sizeToFit:true).frame(width:w,height:strip)
            page(w,h).font(Ink.font(15*u)).buttonStyle(.plain)
                .id(desk.panel.page).transition(turn).frame(width:w,height:h).clipped()
        }
        .padding(.top,edge*0.75).padding(.bottom,edge)
        .frame(width:wide,height:high)
        .background(Ink.sheet,in:.rect(cornerRadius:20*u,style:.continuous))
        .animation(still ? nil : Moves.fade(0.15),value:desk.panel.page)
        .onAppear { desk.columns = columns }
        .onChange(of:columns) { desk.columns = columns }
    }
    @ViewBuilder private func page(_ w: CGFloat,_ h: CGFloat) -> some View {
        switch desk.panel.page {
        case .keys:
            if desk.sleeping {
                Text(desk.tr("已关机")).foregroundStyle(Ink.grey).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                PadPaper(desk:desk,wide:w,high:h,u:u).contrast(1+Double(desk.prefs.contrast-5)*0.08)
            }
        case .form: PadForm(desk:desk,wide:w,high:h,u:u)
        case .result: SciOutput(desk:desk,wide:w,high:h,u:u,bare:true)
        case .cw(.factor): factor
        case .home,.cw(.list): CWGrid(desk:desk,wide:w,high:h,u:u,columns:columns)
        default: CWList(desk:desk,wide:w,high:h,u:u)
        }
    }
    /// 化简用的公因数。数字按旁边的键，等号确认。
    private var factor: some View {
        VStack(alignment:.leading,spacing:12*u) {
            HStack(alignment:.firstTextBaseline) {
                Text("Simp").foregroundStyle(Ink.pen)
                Spacer(minLength:0)
                Text(desk.factor.isEmpty ? "…" : desk.factor).monospacedDigit().contentTransition(.identity)
            }.font(Ink.font(28*u,nil,.medium))
            if let error = desk.panel.error { Text(desk.tr(error)).foregroundStyle(Ink.red) }
            Spacer(minLength:0)
        }.padding(.horizontal,18*u).padding(.top,18*u)
    }
}

/// 填写页。上面是格子，底下是正在写的那一行，键盘用旁边那一片
private struct PadForm: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    var body: some View {
        // 横着的时候纸高，这一行放大一些，分数和次方看得清；竖着先紧着格子
        let big = high > 480*u, line = (big ? 88 : 64)*u
        VStack(spacing:0) {
            SciInput(desk:desk,wide:wide,high:high-line,u:u)
            SciLine(desk:desk,wide:wide,high:line,u:u*(big ? 1.2 : 1))
                .overlay(alignment:.top) { Rectangle().fill(Ink.hair.opacity(0.5)).frame(width:wide-24*u,height:1) }
        }
    }
}
