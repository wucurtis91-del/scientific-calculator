import SwiftUI

/// 一格一格填的那一片，系数、数据列、矩阵和电子表格都用它。正在写的那一行和键盘在它下面，手机横着时在它右边
struct SciInput: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var settling: Task<Void,Never>?                       // 滚过去以后再放准的那一下。手一碰就不放了，不跟手抢
    private var form: SciForm { desk.panel.form }
    private var tight: Bool { high < 210*u }                             // 窗口矮，长不到那么高：格子和字都收紧一点，少滚一下
    var body: some View {
        ZStack {
        if let pause = desk.panel.solverPause {
            VStack(spacing:12*u) {
                Text(desk.tr("暂未找到解")).font(Ink.font(18*u,nil,.semibold))
                Text(desk.tr("可以从当前试值继续求解，或退出后更换初值。"))
                    .font(Ink.font(14*u)).foregroundStyle(Ink.grey).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
                HStack(spacing:4*u) {
                    Button(desk.tr("退出求解")) { desk.back() }.buttonStyle(CalcCap(key:.clear,u:u)).firstClick()
                    Button(desk.tr(desk.busy ? "正在求解" : "继续求解")) { desk.run(continuing:pause) }.buttonStyle(CalcCap(key:.equals,u:u)).firstClick().disabled(desk.busy)
                }.font(Ink.font(15*u,nil,.medium)).frame(height:46*u)
            }.padding(12*u).frame(width:wide,height:high).transition(.after())
        } else {
            editor.frame(width:wide,height:high).transition(.after())
        }
        }.animation(still ? nil : Moves.fade(0.18),value:desk.panel.solverPause != nil)
    }
    /// 上面那排操作钉着的话，底下还露不露得出两行格子。露不出来（窗口矮、半屏），那排就跟着格子一起滚，正在写的那一格总得看得见
    static func open(_ high: CGFloat, u: CGFloat, actions: Bool, marks: Bool) -> (pinned: Bool, left: CGFloat) {
        let all = high-(marks ? 39*u : 0), left = all-(actions ? 58*u : 0)
        return actions && left >= 96*u ? (true,left) : (false,all)
    }
    /// 格子那一片多宽。手机横着，五列挤在键盘左边窄得看不清：照平常的宽窄排，左右能滚
    static func span(_ wide: CGFloat, u: CGFloat, sheet: Bool) -> CGFloat { sheet && wide < 268*u ? 288*u : wide }
    private var span: CGFloat { Self.span(wide,u:u,sheet:form.tool == .sheet) }
    private var loose: Bool { span > wide }
    @State private var place = ScrollPosition()                          // 左右也能滚的时候，滚到哪儿自己定
    @State private var seen = Seen()
    private final class Seen { var view = CGRect.zero }                  // 这会儿看得见里头的哪一块
    /// 左右也能滚的那种，格子在哪自己算：五列的格子是一排排现画的，scrollTo 只认得在哪一排。center：放到中间；不是的话露全了就行
    private func glide(center: Bool, quick: Bool = false) {
        let v = seen.view, step = (span-18*u+4*u)/5, tall: CGFloat = tight ? 46 : 52, edge = (tight ? 6 : 9)*u, rows = (form.fields.count+4)/5
        func to(_ from: CGFloat,_ long: CGFloat,_ at: CGFloat,_ room: CGFloat,_ all: CGFloat) -> CGFloat {
            min(max(0,center ? from+(long-room)/2 : min(max(at,from+long+9*u-room),from-9*u)),max(0,all-room))
        }
        let x = to(9*u+step*CGFloat(form.selected%5),step-4*u,v.minX,v.width,span)
        let y = to(edge+(tall+4)*u*CGFloat(form.selected/5),tall*u,v.minY,v.height,edge*2+(tall+4)*u*CGFloat(rows)-4*u)
        withAnimation(still || quick ? nil : Moves.step) { place.scrollTo(x:x,y:y) }
    }
    private var editor: some View {
        let bar = form.grid != nil || form.tool == .sheet, pinned = Self.open(high,u:u,actions:bar,marks:!form.marks.isEmpty).pinned
        return VStack(alignment:.leading,spacing:0) {
            if pinned { SciModeActions(desk:desk,u:u).padding(.horizontal,9*u).padding(.top,6*u) }
            ScrollViewReader { scroller in
                ScrollView(loose ? [.vertical,.horizontal] : .vertical) {
                    VStack(alignment:.leading,spacing:(tight ? 3 : 5)*u) {
                        if bar, !pinned { SciModeActions(desk:desk,u:u).frame(maxWidth:wide-18*u) }
                        if (form.tool == .matrix || form.tool == .vector) && form.layout.choices.count > 1 {
                            // 三颗排得下就排一行，格子多露一排；有「插入变量」时才分两行
                            let one = !form.fields.contains { $0.id == "linearExpression" }
                            let row = one ? AnyLayout(HStackLayout(spacing:4*u)) : AnyLayout(VStackLayout(spacing:4*u))
                            row { matrixChoices; SciModeActions(desk:desk,u:u).frame(width:one ? wide*0.27 : nil) }
                        }
                        else if form.grid == nil && !form.layout.choices.isEmpty { selectors }
                        // 统计、回归上面有两排选项：说明和「逐行编辑」并一排，第一格数据一打开就看得见
                        let abreast = form.grid == nil && [.stats,.regression].contains(form.tool) && form.choice("additional") != 1
                        if abreast { HStack(spacing:6*u) { hint; SciModeActions(desk:desk,u:u).frame(width:84*u) } }
                        else if form.grid == nil, !beside, ![.sheet,.matrix,.vector].contains(form.tool) { SciModeActions(desk:desk,u:u) }
                        if form.grid == nil && !abreast && !form.layout.hint.isEmpty && !loose && !(tight && [.sheet,.table].contains(form.tool)) { hint }
                        ForEach(form.groups.indices,id:\.self) { i in
                            let group = form.groups[i]
                            if !group.title.isEmpty {
                                Text(group.title).font(Ink.font(13*u,nil,.semibold)).foregroundStyle(Ink.grey).padding(.leading,4*u)
                            }
                            cells(group,start:form.groups.prefix(i).reduce(0) { $0+$1.fields.count })
                        }
                    }.padding(.horizontal,9*u).padding(.vertical,(tight ? 6 : 9)*u).frame(width:loose ? span : nil)
                }.modifier(Loosely(on:loose,place:$place) { now in
                    // 转过来、弹出一句话，看得见的那块大小变了：正在写的那一格跟着露出来
                    let fresh = seen.view.size != now.size; seen.view = now
                    if fresh, now.width > 0 { Task { glide(center:false,quick:true) } }
                }).scrollBounceBehavior(.basedOnSize,axes:loose ? [.vertical,.horizontal] : .vertical).modifier(SoftEnds(tall:18*u))
                .onScrollPhaseChange { _,now in if now == .tracking || now == .interacting { settling?.cancel() } }
                .safeAreaInset(edge:.bottom,spacing:0) { notice.allowsHitTesting(false).animation(still ? nil : Moves.fade(0.12),value:desk.panel.error ?? desk.stored) }
                .onChange(of:desk.panel.error) { _,now in                // 正在写的那一格给这句话挡住了，就往上让一点；没挡住的不动
                    if now != nil { reach(scroller,nil) }
                }
                .onChange(of:form.selected) { _,next in
                    // 手点的那一格就在眼前，不挪；按键走过去的，把它放到中间，前后都看得见
                    let by = desk.touchedCell == next
                    desk.touchedCell = nil
                    if !by { reach(scroller,.center) } else if loose { glide(center:false) } else if let id = form.active?.id { scroller.scrollTo(id) }
                }.onChange(of:pinned) { reach(scroller,nil) }            // 窗口拉高拉矮，上面那排换了地方，正在写的那一格别给挤出去
                .onAppear { if !loose, let id = form.active?.id { scroller.scrollTo(id,anchor:form.tool == .sheet && form.selected > 0 ? .center : nil) } }      // 表格里走到中间的格子，只求露全会压在底下那一道渐淡里。别的页不居中，上面还有几颗选项要露着        // 选项多、窗口矮的，一打开正要填的那一格就在眼前
            }
            if !form.marks.isEmpty { SciMarks(desk:desk,wide:wide,u:u).padding(.bottom,3*u) }
        }.background { if form.tool == .sheet { SciSheetWatch(desk:desk) } }
    }
    /// 滚到正在写的那一格。带动画的这一下有时滚不过去，等它该停的时候再放准一次
    private func reach(_ scroller: ScrollViewProxy,_ anchor: UnitPoint?) {
        guard let id = form.active?.id else { return }
        if loose { glide(center:anchor != nil); return }
        withAnimation(still ? nil : Moves.step) { scroller.scrollTo(id,anchor:anchor) }
        settling?.cancel()
        settling = Task { await Moves.wait(0.3); if !Task.isCancelled, form.active?.id == id { scroller.scrollTo(id,anchor:anchor) } }
    }
    private var hint: some View {
        Text(desk.tr(form.layout.hint)).font(Ink.font((form.tool == .polynomial || form.tool == .inequality ? 17 : 13)*u))
            .foregroundStyle(Ink.grey).fixedSize(horizontal:false,vertical:true).padding(.horizontal,4*u)
            .frame(maxWidth:.infinity,alignment:.leading)
    }
    /// 哪里写错了、存好了，在格子下沿说。格子不跟着跳，只有正在写的那一格被挡住时才让一让
    @ViewBuilder private var notice: some View {
        if let text = desk.panel.error {
            Text(desk.tr(text)).font(Ink.font(13*u,nil,.medium)).foregroundStyle(Ink.red)
                .lineLimit(tight ? 2 : 3).minimumScaleFactor(0.8).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,12*u).padding(.vertical,(tight ? 4 : 7)*u)
                .background(Ink.sheet).transition(.opacity).accessibilityIdentifier("计算提示")
        } else if !desk.stored.isEmpty {
            Text(desk.stored).font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen)
                .lineLimit(1).minimumScaleFactor(0.72).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,12*u).frame(height:34*u)
                .background(Ink.sheet).transition(.opacity)
        }
    }
    private var matrixChoices: some View {
        let op = form.layout.choices[0]
        let dimensions = form.layout.groups.filter { !$0.title.isEmpty }.map { group in
            form.tool == .matrix ? "\(group.fields.count/group.columns)×\(group.columns)" : "\(group.columns) 维"
        }.joined(separator:"  ·  ")
        return HStack(spacing:4*u) {
            Button { desk.go(.choice(0)) } label: {
                HStack(spacing:3*u) {
                    Text(desk.tr(op.text))
                    Image(systemName:"chevron.down")
                }.frame(maxWidth:.infinity,minHeight:34*u).background(Ink.chip,in:.capsule).contentShape(.rect)
            }.firstClick().accessibilityLabel(desk.tr("运算")).accessibilityValue(desk.tr(op.text))
            Button { desk.go(.parameters) } label: {
                HStack(spacing:5*u) {
                    Image(systemName:"slider.horizontal.3")
                    Text(dimensions.isEmpty ? desk.tr("设置") : dimensions)
                }.frame(maxWidth:.infinity,minHeight:34*u).background(Ink.chip,in:.capsule).contentShape(.rect)
            }.firstClick().accessibilityLabel(desk.tr("设置变量和维数")).accessibilityValue(dimensions)
        }.font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen).lineLimit(1).minimumScaleFactor(0.78)
    }
    /// 选项是单数、只有「逐行编辑」一颗的，填在选项空着的那一格里，省一排
    private var beside: Bool { form.tool == .table && form.layout.choices.count % 2 == 1 && form.choice("additional") != 1 && form.choice("verify") != 1 }
    private var selectors: some View {
        let all = form.layout.choices
        let n = all.count == 1 || wide < 236*u ? 1 : 2                      // 手机横着，格子在键盘左边，窄：一行一个，字才写得全
        return LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:6*u),count:n),spacing:0) {
            ForEach(all.indices,id:\.self) { i in
                let choice = all[i]
                Button { desk.go(.choice(i)) } label: {
                    HStack(spacing:5*u) {
                        Text(desk.tr(choice.name)).foregroundStyle(Ink.grey)
                        Text(desk.tr(choice.text)).fontWeight(.medium).foregroundStyle(Ink.pen)
                        Image(systemName:"chevron.down").font(Ink.font(9*u,nil,.semibold)).foregroundStyle(Ink.grey)
                        Spacer(minLength:0)
                    }.font(Ink.font(13.5*u)).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal,5*u).frame(maxWidth:.infinity,minHeight:(tight ? 28 : 32)*u).contentShape(.rect)
                }.buttonStyle(Dabbed(radius:8*u)).firstClick().accessibilityLabel(desk.tr(choice.name)).accessibilityValue(desk.tr(choice.text))
            }
            if beside { SciModeActions(desk:desk,u:u) }
        }
    }
    private func storeActions(at index: Int) -> some View {
        ForEach(CalcMemory.names,id:\.self) { name in
            Button(desk.tr("存入")+" "+name) { desk.storeCell(at:index,in:name) }
        }
    }
    /// 认格子认它的名字，不认排第几：矩阵换了行数，后面的格子才不会还记着原来那一格
    @ViewBuilder private func cells(_ group: SciGroup, start: Int) -> some View {
        let all = Array(zip(group.fields.indices,group.fields)), n = max(group.columns,1)
        if all.count > 40 {                                              // 电子表格、长的数据列：露出来的才画
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:4*u),count:n),spacing:4*u) {
                ForEach(all,id:\.1.id) { i,field in cell(field,start+i,n) }
            }
        } else {                                                         // 几格的全画出来。第二个矩阵在下面还没露头，不画就滚不到它那儿
            VStack(spacing:4*u) {
                ForEach(Array(stride(from:0,to:all.count,by:n)),id:\.self) { from in
                    HStack(spacing:4*u) {
                        ForEach(all[from..<min(from+n,all.count)],id:\.1.id) { i,field in cell(field,start+i,n).frame(minWidth:0,maxWidth:.infinity) }
                        ForEach(0..<max(0,from+n-all.count),id:\.self) { _ in Color.clear.frame(minWidth:0,maxWidth:.infinity,maxHeight:1) }
                    }
                }
            }
        }
    }
    private func cell(_ field: SciField,_ index: Int,_ columns: Int) -> some View {
        let raw = form.content(field), on = index == form.selected, single = columns == 1, room = single ? wide-104*u : (span-18*u)/CGFloat(columns)-10*u
        return SciCell(desk:desk,field:field,index:index,value:value(field,raw:raw,on:on,room:room),single:single,tight:tight,room:room,u:u).id(field.id)
            .contextMenu { if form.canStoreCell(at:index) { storeActions(at:index) } }
    }
    /// 表格里「看数值」：这一格露算出来的数，不露写的式子
    private func value(_ f: SciField, raw: String, on: Bool, room: CGFloat) -> CalcValue? {
        guard !on || form.replace, !raw.isEmpty, let shown = form.shownValue(f.id) else { return nil }
        // 填的就是一个数、又放得下的，照写的露着：点在哪两位中间，光标就落在哪
        if SciSheetTools.literal(raw), CellInk.fits(CellInk.row(raw,.sheet,desk.c.angle),17*u,room:room,most:(tight ? 29 : 32)*u,least:0.6) { return nil }
        return shown
    }
}

/// 左右也能滚的那一片。room：看得见的那一块变了
private struct Loosely: ViewModifier {
    let on: Bool
    @Binding var place: ScrollPosition
    let room: (CGRect) -> Void
    func body(content: Content) -> some View {
        if on {
            content.defaultScrollAnchor(.topLeading).scrollPosition($place).onScrollGeometryChange(for:CGRect.self) { g in
                CGRect(x:g.contentOffset.x,y:g.contentOffset.y+g.contentInsets.top,width:g.containerSize.width,height:g.containerSize.height-g.contentInsets.top-g.contentInsets.bottom)
            } action: { _,now in room(now) }
        } else { content }
    }
}

/// 一格：名字和写了的式子。点在式子的哪里，光标就落在哪里
private struct SciCell: View {
    let desk: CalcDesk, field: SciField, index: Int, value: CalcValue?, single: Bool, tight: Bool, room: CGFloat, u: CGFloat
    @State private var corner = CGPoint.zero                             // 式子左上角在这一格的哪里
    @State private var ghost: CalcInk.Stop?
    @State private var pan = CWScroll()
    var body: some View {
        let form = desk.panel.form, raw = form.content(field), on = index == form.selected, pen = on ? desk.writing : nil
        let most = (tight ? 29 : 32)*u, worth = value.map { CellInk.value($0,17*u,room:room,most:most,least:0.6) }, least = worth?.least ?? (single ? 0.85 : 0.6)
        let row = worth?.row ?? pen?.row ?? CellInk.row(raw,form.tongue(of:field),desk.c.angle)
        let ink = CellInk.ink(row,17*u,room:room,most:most,least:least,keep:!on || value != nil), wider = ink.box.width+2-room, over = wider > 1 ? wider : 0
        // 缩小一点还放不下的：正在写的跟着光标挪，别的从头露起，负号和前几位先看得见
        let push = pan.follow(value == nil && on ? pen.flatMap { p in ink.stops.first { $0.spot == p.spot }?.at.x } : 0,width:room,overflow:over)
        let flow = single ? AnyLayout(HStackLayout(spacing:8*u)) : AnyLayout(VStackLayout(spacing:1*u))
        flow {
            Text(desk.tr(field.name)).font(Ink.font((single ? 14 : 12)*u,nil,.medium)).foregroundStyle(on ? Ink.pen : Ink.grey)
                .lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
            InkCaret(ink:ink,row:row,spot:value == nil ? pen?.spot : nil,ghost:ghost,calm:false)
                .onGeometryChange(for:CGPoint.self) { $0.frame(in:.named(CellInk.space)).origin } action: { corner = $0 }      // 挪过的那一截已经算在里面
                .modifier(Peek(push:push,over:over,room:room))
                .foregroundStyle(on ? Ink.pen : Ink.black)
                .frame(maxWidth:.infinity,alignment:single ? .trailing : .center)
        }
        .padding(.horizontal,(single ? 9 : 3)*u)
        .frame(maxWidth:.infinity,minHeight:(single ? tight ? 37 : 42 : tight ? 46 : 52)*u)
        .background(on ? Ink.pen.opacity(0.11) : Ink.chip,in:.rect(cornerRadius:10*u,style:.continuous))
        .overlay { RoundedRectangle(cornerRadius:10*u,style:.continuous).strokeBorder(Ink.pen.opacity(0.75),lineWidth:1.25*u).opacity(on ? 1 : 0) }
        .animation(Moves.fade(0.12),value:on)
        .coordinateSpace(.named(CellInk.space))
        .modifier(InkTouch(ink:value == nil ? ink : nil,corner:corner,ghost:$ghost) { desk.pick(index,at:$0) })
        .firstClick()
        .accessibilityElement(children:.ignore).accessibilityAddTraits(on ? [.isButton,.isSelected] : .isButton).accessibilityAction { desk.pick(index) }
        .accessibilityLabel(desk.tr("输入栏")+" "+desk.tr(field.name)).accessibilityValue(raw.isEmpty ? desk.tr("空") : raw)
    }
}

/// 表格里选中的那一格写着公式：算出来的数在正在写的那一行右头写全，格子里只露得下几位的到这儿看
struct SciWorth: View {
    let value: CalcValue, room: CGFloat, u: CGFloat
    var body: some View {
        let one = CellInk.value(value,17*u,room:room,most:34*u,least:0.6)
        Drawn(box:CellInk.ink(one.row,17*u,room:room,most:34*u,least:one.least,keep:true).box,id:one.row).foregroundStyle(Ink.grey)
            .frame(width:room,alignment:.trailing).accessibilityElement().accessibilityLabel(value.plain)
    }
}
extension CalcValue {
    /// 只写 n 位。舍过的把末尾的 0 留着，1.00 看得出是约的；本来就这么长的不添 0。太大太小的写成几乘十的几次方
    func brief(_ n: Int) -> String {
        let (digits,e) = significant(n), whole = significant(10).0, exact = whole.hasPrefix(digits) && whole.dropFirst(n).allSatisfy { $0 == "0" }
        func tidy(_ s: String) -> String { exact && s.contains(".") ? String(s.reversed().drop { $0 == "0" }.drop { $0 == "." }.reversed()) : s }
        let head = String(digits.prefix(1)), rest = String(digits.dropFirst()), body: String
        if e >= n || e < -3 { body = tidy(rest.isEmpty ? head : head+"."+rest)+"E"+String(e) }
        else if e < 0 { body = tidy("0."+String(repeating:"0",count:-e-1)+digits) }
        else { body = tidy(e+1 == n ? digits : digits.prefix(e+1)+"."+digits.dropFirst(e+1)) }
        return (d < 0 ? "-" : "")+body
    }
}

/// 放不下的露一截，藏着字的那一头淡掉
private struct Peek: ViewModifier {
    let push: CGFloat, over: CGFloat, room: CGFloat
    func body(content: Content) -> some View {
        if over > 0 {
            content.offset(x:-push).frame(width:room,alignment:.leading).clipped().mask {
                LinearGradient(stops:[.init(color:.black.opacity(push > 1 ? 0 : 1),location:0),.init(color:.black,location:0.12),
                                      .init(color:.black,location:0.88),.init(color:.black.opacity(over-push > 1 ? 0 : 1),location:1)],startPoint:.leading,endPoint:.trailing)
            }
        } else { content }
    }
}

/// 格子里的字摆成式子：分数上下叠，次方在右上角。读过、排过的先留着：写一格的时候，别的格子不用重来
@MainActor enum CellInk {
    static let space = "cell"
    private struct Key: Hashable { let text: String, tongue: CalcTongue }
    private struct Size: Hashable { let row: CalcRow, size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat, linear: Bool, small: Bool }
    private static var kept = [Key:CalcRow](), inks = [Size:CalcInk]()
    static func row(_ raw: String,_ tongue: CalcTongue,_ angle: CalcAngle) -> CalcRow {
        let key = Key(text:raw,tongue:tongue)
        if let old = kept[key] { return old }
        if kept.count > 300 { kept = [:] }
        let row = CalcRow.reading(raw,tongue,angle:angle)
        kept[key] = row
        return row
    }
    static func fits(_ r: CalcRow,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat) -> Bool { ink(r,size,room:room,most:most,least:least,keep:true).box.width+2 <= room+1 }
    /// 算出来的数。放不下就少写几位、改写成几乘十的几次方，不把后半截切掉：切了次方，大小就看错了。
    /// 前三位和次方总要看得见：写不下 ×10ⁿ 的写成一行 E，还放不下就把字再缩小一点。least：最小缩到几成
    static func value(_ v: CalcValue,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat) -> (row: CalcRow,text: String,least: CGFloat) {
        let full = row(v.plain,.plain,.radian)
        if !v.d.isFinite || fits(full,size,room:room,most:most,least:least) { return (full,v.plain,least) }
        for n in stride(from:9,through:3,by:-1) { let t = v.brief(n), r = row(t,.plain,.radian); if fits(r,size,room:room,most:most,least:least) { return (r,t,least) } }
        for (n,least) in [(3,least),(3,0.45),(2,0.4)] { let t = v.brief(n), r = flat(t); if fits(r,size,room:room,most:most,least:least) { return (r,t,least) } }
        return (flat(v.brief(1)),v.brief(1),0.4)
    }
    /// 1.23E−5：次方不缩小、不抬高，窄格子里比 ×10⁻⁵ 省地方
    private static func flat(_ text: String) -> CalcRow {
        let parts = text.split(separator:"E"); guard parts.count == 2 else { return row(text,.plain,.radian) }
        return row(String(parts[0]),.plain,.radian)+[.sign(.word(parts[1].hasPrefix("-") ? "E−" : "E"))]+row(String(parts[1].drop { $0 == "-" }),.plain,.radian)
    }
    static func ink(_ row: CalcRow,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat, keep: Bool) -> CalcInk {
        let io = CalcDesk.now.prefs, key = Size(row:row,size:size,room:room,most:most,least:least,linear:io.io.linear,small:io.small)
        if keep, let old = inks[key] { return old }
        if inks.count > 300 { inks = [:] }
        let ink = InkFit.ink(row,size,room:room,most:most,least:least)
        if keep { inks[key] = ink }
        return ink
    }
}
