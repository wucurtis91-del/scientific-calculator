import SwiftUI

/// 保留原始数值，点中数字时直接传回计算器，避免用显示精度再算一遍。
struct SciOutput: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    var bare = false                                                     // 旁边一直有整套键的，底下不再摆返回那两颗，只留换写法、再算一次
    private var report: SciReport { desk.panel.report }
    private var again: Bool { [.dice,.coin,.random].contains(desk.panel.form.tool) }
    private var reuse: Bool { report.rows.contains { $0.contains { $0.number != nil } } }
    @State private var kept: String?                                     // 复制走的是哪一份，再掷一次骰子就不算复制过
    private var copied: Bool { kept != nil && kept == desk.reportText }
    var body: some View {
        let rows = report.rows, turn = desk.turnKey                      // 按 ON 会当场清掉结果，退场那几帧还在照下标取，得拿着这一份
        return VStack(spacing:5*u) {
            VStack(alignment:.leading,spacing:0) {
                if desk.panel.supportsReplay { replayBar }
                if !report.note.isEmpty {
                    Text(desk.tr(report.note)).font(Ink.font(14*u,nil,.medium)).fixedSize(horizontal:false,vertical:true)
                        .padding(.horizontal,14*u).padding(.top,12*u).frame(maxWidth:.infinity,alignment:.leading)
                }
                if !report.equationRoots.isEmpty { rootFormat }
                if report.tabular { table }
                else {
                    ScrollView {
                        VStack(alignment:.leading,spacing:0) {
                            ForEach(rows.indices,id:\.self) { i in
                                let row = rows[i]
                                HStack(alignment:.firstTextBaseline,spacing:8*u) {
                                    if let name = row.first {
                                        Text(desk.tr(name.text)).font(Ink.font(16*u,Ink.exam)).foregroundStyle(Ink.grey)
                                            .frame(minWidth:26*u,alignment:.leading).fixedSize(horizontal:true,vertical:false)
                                    }
                                    Spacer(minLength:0)
                                    if row.count > 1 { cell(row[1],true) }
                                    if report.equationRoots[i] != nil { rootStorage(i,row.first?.text ?? "") }
                                }.padding(.horizontal,14*u).frame(minHeight:44*u)
                            }
                        }.padding(.vertical,5*u)
                    }.scrollBounceBehavior(.basedOnSize).modifier(SoftEnds(tall:14*u))
                }
                HStack(spacing:0) {
                    if reuse || !desk.stored.isEmpty { Text(desk.stored.isEmpty ? desk.tr("点数值可继续计算") : desk.stored).lineLimit(1).minimumScaleFactor(0.7).font(Ink.font(13*u)).foregroundStyle(Ink.grey).padding(.leading,12*u) }
                    Spacer()
                    if report.complexValue != nil {
                        CalcPopKey(rows:{ CalcMemory.names.map { name in .init(desk.tr("存入")+" "+name) { desk.register(name) } } }) {
                            Text(desk.tr("存入")).font(Ink.font(14*u,nil,.medium))
                                .frame(minWidth:42*u,minHeight:44*u).contentShape(.rect)
                        }.fixedSize().accessibilityLabel(desk.tr("存入变量"))
                    }
                    Button {
                        desk.copyReport(); kept = desk.reportText
                    } label: {
                        Image(systemName:copied ? "checkmark" : "doc.on.doc").foregroundStyle(Ink.pen)
                            .frame(width:44*u,height:44*u).contentShape(.rect)
                    }.firstClick().accessibilityLabel(desk.tr(copied ? "已复制" : "复制结果")).help(desk.tr("复制结果"))
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(Ink.sheet).clipShape(.rect(cornerRadius:14*u))
            if !bare || again || turn != nil {
                HStack(spacing:0) {
                    if !bare || again { key("返回修改",.clear) { desk.back() } }
                    if let turn { key(turn,.add) { desk.turnReport() } }
                    if again { key("再算一次",.equals) { desk.run(inPlace:true) } }
                    else if !bare { key("回到计算",.add) { desk.go(.keys) } }
                }.font(Ink.font(15*u,nil,.medium)).frame(height:46*u)
            }
        }
    }
    private func key(_ name: String,_ k: CalcKey,_ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Text(desk.tr(name)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).padding(.horizontal,6*u)
        }.buttonStyle(CalcCap(key:k,u:u)).firstClick()
    }
    /// 翻看旧结果时直接显示原式。长算式可横向滚动，方向键始终可见。
    private func replayKey(_ icon: String,_ label: String,enabled: Bool = true,_ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(Ink.font(14*u,nil,.semibold))
                .frame(width:38*u,height:44*u).contentShape(.rect)
        }.firstClick().accessibilityLabel(desk.tr(label)).help(desk.tr(label)).disabled(!enabled)
    }
    private var replayBar: some View {
        HStack(spacing:0) {
            replayKey("chevron.up","上一条计算",enabled:desk.panel.canGoEarlier) { desk.stepReplay(-1) }
            replayKey("chevron.down","下一条计算",enabled:desk.panel.canGoLater) { desk.stepReplay(1) }
            Text("\((desk.panel.replayIndex ?? 0)+1)/\(desk.panel.replayCount)")
                .monospacedDigit().font(Ink.font(12*u)).foregroundStyle(Ink.grey).padding(.trailing,8*u)
            ScrollView(.horizontal,showsIndicators:false) {
                Text(verbatim:desk.panel.replayText).font(Ink.font(16*u,nil,.medium)).monospacedDigit()
                    .lineLimit(1).fixedSize().textSelection(.enabled)
            }.id(desk.panel.replayIndex)
            replayKey("chevron.left","从式尾修改") { desk.editReplay(atStart:false) }
            replayKey("chevron.right","从式首修改") { desk.editReplay(atStart:true) }
        }.buttonStyle(.plain).padding(.horizontal,3*u)
    }

    private var rootFormat: some View {
        HStack(spacing:8*u) {
            Text(desk.tr("复数结果")+" · "+(report.equationRoots.values.first?.angle ?? desk.c.angle).rawValue)
                .font(Ink.font(13*u,nil,.medium)).foregroundStyle(Ink.grey).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength:0)
            PaperTabs(tabs:[.init(id:false,name:"a + bi"),.init(id:true,name:"r∠θ")],on:report.polarRoots,u:u) { to in desk.panel.showRoots(polar:to); desk.tapped() }
                .fixedSize().accessibilityElement(children:.contain).accessibilityLabel(desk.tr("本次结果格式"))
        }.padding(.horizontal,14*u).frame(minHeight:44*u)
    }
    private func rootStorage(_ index: Int,_ name: String) -> some View {
        CalcPopKey(rows:{ CalcMemory.names.map { name in
            .init(desk.tr("存入")+" "+name) {
                do {
                    try desk.panel.storeRoot(index,in:name,calc:&desk.c)
                    desk.stored = name+" = "+desk.prefs.registerText(name,in:desk.c.memory)
                    desk.panel.error = nil; desk.tapped()
                } catch { desk.panel.error = CalcDesk.message(error) }
            }
        } }) {
            Text(desk.tr("存入")).font(Ink.font(14*u,nil,.medium))
                .frame(minWidth:44*u,minHeight:44*u).contentShape(.rect)
        }.fixedSize().accessibilityLabel(name+" "+desk.tr("存入变量"))
    }
    private var table: some View {
        let header = report.header, rows = report.rows
        let width = (wide-16*u)/CGFloat(max(1,max(header.count,rows.first?.count ?? 0)))
        return ScrollView([.horizontal,.vertical]) {
            Grid(horizontalSpacing:0,verticalSpacing:0) {
                if !header.isEmpty {
                    GridRow {
                        ForEach(header.indices,id:\.self) { i in
                            Text(desk.tr(header[i])).font(Ink.font(14*u,nil,.semibold)).foregroundStyle(Ink.grey)
                                .frame(minWidth:width,minHeight:40*u)
                        }
                    }
                }
                ForEach(rows.indices,id:\.self) { i in
                    GridRow {
                        ForEach(rows[i].indices,id:\.self) { j in
                            cell(rows[i][j],false).padding(.horizontal,5*u).frame(minWidth:width,minHeight:40*u)
                        }
                    }
                }
            }.padding(8*u)
        }
    }
    @ViewBuilder private func cell(_ entry: SciEntry,_ full: Bool) -> some View {
        let size: CGFloat = full ? 19 : 16
        if let v = entry.number {
            let text = desk.shown(entry)
            Button { desk.receive(v,entry.display) } label: {
                Text(text).font(Ink.font((size+2)*u,Ink.exam)).monospacedDigit().foregroundStyle(Ink.pen)
                    .multilineTextAlignment(.trailing).minimumScaleFactor(full ? 0.72 : 1)
                    .frame(minWidth:32*u,minHeight:44*u,alignment:full ? .trailing : .center).contentShape(.rect)
            }.firstClick().accessibilityLabel(text).help(desk.tr("用这个数继续计算"))
                .contextMenu {
                    ForEach(CalcMemory.names,id:\.self) { name in
                        Button(desk.tr("存入")+" "+name) { desk.store(v,in:name) }
                    }
                }
        } else {
            let text = desk.panel.form.tool == .base && entry.text.count == 32
                ? SciBase.groupBits(entry.text) : desk.shown(entry)
            Text(text).font(Ink.font((full ? 17 : 15)*u)).monospacedDigit().multilineTextAlignment(.trailing)
                .fixedSize(horizontal:!full,vertical:true).textSelection(.enabled)
        }
    }
}
