import SwiftUI

/// 写算式的那张纸。从上往下写，算过的留在上面：式子点一下拿下来接着改，答案点一下当一个数用。
struct PadPaper: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    @State private var seat = ScrollPosition(edge:.bottom)
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let c = desk.c, side = 16*u, room = wide-side*2
        let fold = CalcFold(c,room:room,high:max(110*u,high*0.72),u:u*1.42)
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                ForEach(c.past.indices,id:\.self) { i in
                    PadPast(desk:desk,p:c.past[i],room:room,u:u,on:desk.browse == i).id(i)
                }
                now(c,fold,room).padding(.top,10*u)
            }
            .padding(.horizontal,side).padding(.vertical,6*u)
            .frame(maxWidth:.infinity,minHeight:high,alignment:.top)
            // 空白处按住也有单子。垫在底下：算式上的按住归光标，答案有自己的一份
            .background { Color.clear.modifier(InkTouch(ink:nil,corner:.zero,aim:.constant(InkAim()),menu:{ rows }) { _ in }) }
        }
        .scrollPosition($seat)
        .defaultScrollAnchor(.bottom,for:.initialOffset).defaultScrollAnchor(.bottom,for:.sizeChanges)
        .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
        .modifier(SoftEnds(tall:18*u))
        .frame(width:wide,height:high)
        .onChange(of:high,initial:true) { if !seat.isPositionedByUser, let i = desk.browse { seat.scrollTo(id:i,anchor:.center) } }      // 从侧拉换回大窗口，正在翻看的那一行还要露着
        .onChange(of:c.line) { seat.scrollTo(edge:.bottom) }
        .onChange(of:c.now) { seat.scrollTo(edge:.bottom) }
        .onChange(of:desk.browse) { _,i in
            withAnimation(still ? nil : Moves.fade(0.14)) {
                if let i { seat.scrollTo(id:i,anchor:.center) } else { seat.scrollTo(edge:.bottom) }
            }
        }
    }
    @ViewBuilder private func now(_ c: Calculator,_ f: CalcFold,_ room: CGFloat) -> some View {
        let row = c.now?.row ?? c.line.row, spot = c.now == nil ? c.line.spot : nil
        if f.beside {
            HStack(spacing:0) {
                CalcNowLine(ink:f.ink,row:row,spot:spot,room:f.ink.box.width+7,high:f.line,u:u,calm:c.say != nil)
                Spacer(minLength:0)
                answer(c,f,room)
            }
        } else {
            VStack(alignment:.leading,spacing:6*u) {
                // 底下整片空白也接得住：手指点得低一点，光标照样去最近的那一处
                CalcNowLine(ink:f.ink,row:row,spot:spot,room:room,high:f.line,u:u,calm:c.say != nil,below:c.now == nil ? high : 0)
                VStack(alignment:.trailing,spacing:2*u) {
                    if let say = c.say {
                        Text(desk.tr(say)).font(Ink.font(17*u)).fixedSize(horizontal:false,vertical:true)
                            .frame(maxWidth:.infinity,alignment:.leading).contentShape(.rect).contextMenu { menu }      // 光标还在出错的地方，不动它
                    } else if c.now != nil { answer(c,f,room); beside(c) }
                    else if !c.word.isEmpty {                            // 键盘敲了一半的 si，也显示出来
                        Text(c.word).font(Ink.font(18*u,Ink.exam)).foregroundStyle(Ink.grey).frame(maxWidth:.infinity,alignment:.leading).contentShape(.rect).contextMenu { menu }
                    }
                }.frame(maxWidth:.infinity,minHeight:f.foot,alignment:.topTrailing)
                    .animation(still ? nil : Moves.fade(0.11),value:desk.output)
            }
        }
    }
    @ViewBuilder private func answer(_ c: Calculator,_ f: CalcFold,_ room: CGFloat) -> some View {
        if let n = c.now {
            CalcAnswer(tree:CalcFold.tree(n),size:f.size,room:room)
                .accessibilityLabel(desk.tr("等于")+" "+(desk.output ?? n.value.plain)).accessibilityIdentifier("答案")
                .id(desk.output).transition(still ? .opacity : .opacity.combined(with:.offset(y:4*u)))
                .draggable(desk.output ?? n.value.plain).contextMenu { menu }
        }
    }
    /// 答案的另一种写法：写着根号、分数时给小数，写着小数时给精确值。点一下两个对调。
    @ViewBuilder private func beside(_ c: Calculator) -> some View {
        if let n = c.now, let tree = other(n) {
            Button { CalcClicks.key(.shift); desk.flipOutput() } label: {
                MathLine(tree:tree,size:18*u).fixedSize().foregroundStyle(Ink.grey)
                    .frame(minWidth:44*u,minHeight:40*u,alignment:.trailing).contentShape(.rect)
            }.buttonStyle(.plain).firstClick().contextMenu { menu }.accessibilityLabel(desk.tr("标准 ↔ 小数"))
        }
    }
    private func other(_ n: Calculator.Past) -> MathTree? {
        guard n.extra == .normal, !desk.prefs.io.linear, desk.engShift == 0, let shown = desk.output,
              [.standard,.decimal].contains(desk.panel.format), let exact = n.value.cwExact else { return nil }
        // 跟 flipOutput 走同一条路：现在是小数就换回精确值，是精确值就换成平常用的那种小数
        let back = n.flat || desk.panel.format != .standard || desk.prefs.io.decimal && !desk.forceExact
        var p = n, options = desk.prefs
        if back { p.flat = false; options.io = .math; options.symbols = false }
        let text = p.rendered(style:back ? .standard : desk.panel.preferred == .standard ? .decimal : desk.panel.preferred,options:options,digits:desk.panel.digits)
        return text == shown ? nil : text == exact ? n.value.tree(cw:true) : .txt(text,"n")
    }
    private var rows: [CalcPop.Row] {
        let copy = desk.output.map { text in CalcPop.Row(desk.tr("复制")) { CalcClip.copy(text,desk.c.now?.value) } }
        let store = desk.c.now.map { n in CalcMemory.names.map { name in CalcPop.Row(desk.tr("存入")+" "+name) { desk.store(n.value,in:name) } } }
        return [copy,.init(desk.tr("粘贴")) { if let text = CalcClip.text { desk.paste(text) } }].compactMap { $0 }+(store ?? [])
    }
    @ViewBuilder private var menu: some View {
        if let text = desk.output {
            Button(desk.tr("复制"),systemImage:"doc.on.doc") { CalcClip.copy(text,desk.c.now?.value) }
        }
        Button(desk.tr("粘贴"),systemImage:"doc.on.clipboard") {
            if let text = CalcClip.text { desk.paste(text) }
        }
        if let n = desk.c.now {
            Menu(desk.tr("存入变量"),systemImage:"arrow.down.to.line") {
                ForEach(CalcMemory.names,id:\.self) { name in Button(name) { desk.store(n.value,in:name) } }
            }
        }
    }
}

/// 上面算过的一行。式子靠左，答案靠右。
private struct PadPast: View {
    let desk: CalcDesk, p: Calculator.Past, room: CGFloat, u: CGFloat, on: Bool
    @State private var aim = InkAim()
    var body: some View {
        let ink = InkFit.ink(p.row,19*u,room:room*0.54), pan = InkTouch.Pan(old:ink,room:room*0.54,aim)
        let value = p.rendered(style:desk.panel.preferred,options:desk.prefs,digits:desk.panel.digits,shift:0)
        let exact = p.extra == .normal && !desk.prefs.io.linear && value == p.value.exactly
        let tree = MathTree.row([.txt("=","n"),.txt(" ","o"),exact ? p.value.tree() : .txt(value,"n")])
        let box = MathTypesetter().box(tree,19*u,inline:false)
        let fit = max(0.45,min(1,room*0.42/max(box.width+2,1),72*u/max(box.height+2,1)))
        HStack(spacing:12*u) {
            InkCaret(ink:ink,row:p.row,spot:nil,aim:aim,calm:false).offset(x:-pan.push).frame(maxWidth:room*0.54,alignment:.leading).clipped().frame(maxWidth:.infinity,minHeight:44*u,alignment:.leading)
                .modifier(InkTouch(ink:ink,corner:CGPoint(x:-pan.push,y:(max(44*u,ink.box.height+2)-ink.box.height-2)/2),what:AnyHashable(p.row),aim:$aim,pan:pan) { CalcClicks.key(.shift); desk.recall(p,at:$0) })
                .accessibilityElement(children:.ignore).accessibilityAddTraits(.isButton).accessibilityAction { desk.recall(p) }
                .accessibilityLabel("↺ "+desk.tr(p.row.spoken)).accessibilityHint(desk.tr("拿下来接着改"))
            Button { CalcClicks.key(.shift); desk.take(p.value) } label: {
                MathLine(tree:tree,size:19*u*fit).fixedSize().frame(width:box.width*fit > room*0.42 ? room*0.42 : nil,alignment:.leading).clipped().frame(minWidth:44*u,minHeight:44*u,alignment:.trailing).contentShape(.rect)
            }.foregroundStyle(Ink.black).accessibilityLabel("= "+value).accessibilityHint(desk.tr("当一个数放进现在这一行"))
                .draggable(value)
                .contextMenu {
                    Button(desk.tr("复制"),systemImage:"doc.on.doc") { CalcClip.copy(value,p.value) }
                    Menu(desk.tr("存入变量"),systemImage:"arrow.down.to.line") {
                        ForEach(CalcMemory.names,id:\.self) { name in Button(name) { desk.store(p.value,in:name) } }
                    }
                }
        }
        .buttonStyle(.plain).foregroundStyle(Ink.grey).firstClick()
        .padding(.horizontal,8*u).background(on ? Ink.pen.opacity(0.10) : .clear,in:.rect(cornerRadius:10*u)).padding(.horizontal,-8*u)
    }
}
