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

/// 表单只留输入格，键盘用旁边那一片。键上没有、这个模式又常用的字，在底下排成一排。
private struct PadForm: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    var body: some View {
        let words = desk.panel.solverPause == nil ? desk.padExtras : []
        // 一颗至少留 45 到 50 点宽，手指点得准就行，能摆成一行就不占两行。摆不下的几行分匀，不留只剩一个的尾巴
        let most = max(1,Int(wide/(words.allSatisfy { $0.count < 3 } ? 45 : 50)))
        let rows = (words.count+most-1)/most, per = rows == 0 ? 1 : (words.count+rows-1)/rows, tall = CGFloat(rows)*42*u
        VStack(spacing:0) {
            SciInput(desk:desk,wide:wide,high:high-tall,key:0,u:u,flat:false,bare:true)
            VStack(spacing:0) {
                ForEach(0..<rows,id:\.self) { i in
                    HStack(spacing:0) {
                        ForEach(words[(i*per)..<min(words.count,(i+1)*per)],id:\.self) { key($0,min(wide/CGFloat(per),84*u)) }
                        Spacer(minLength:0)
                    }.frame(height:42*u)
                }
            }.frame(width:wide,height:tall)
        }
    }
    private func key(_ word: String,_ w: CGFloat) -> some View {
        Button { CalcClicks.label(word); desk.padType(word) } label: {
            Text(desk.tr(word)).font(Ink.font(min(15*u,w*(word.count > 2 ? 0.29 : 0.36)),nil,.medium)).foregroundStyle(Ink.pen)
                .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal,3*u)
        }.buttonStyle(CalcCap(key:.add,u:u)).firstClick().frame(width:w,height:42*u)
    }
}
