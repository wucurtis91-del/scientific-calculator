import SwiftUI

/// 正在写的那一行：哪一格、写了什么、光标在哪。紧贴着键盘，换哪个工具都在这儿
struct SciLine: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, u: CGFloat
    /// 矩阵、向量两块都有「1,1」，把哪一块也写上
    private func title(_ form: SciForm) -> String {
        guard form.tool == .matrix || form.tool == .vector else { return "" }
        var left = form.selected
        for group in form.groups { if left < group.fields.count { return group.title.isEmpty ? "" : group.title + " " }; left -= group.fields.count }
        return ""
    }
    var body: some View {
        let form = desk.panel.form, pen = desk.writing, name = title(form) + desk.tr(form.active?.name ?? "")
        let store = desk.canStore(form.selected), pending = pen.calc.pending
        let worth = form.replace && pen.text.hasPrefix("=") ? form.active.flatMap { form.shownValue($0.id) } : nil, tail = 92*u
        let label = min(wide*0.3,name.reduce(10*u) { $0 + ($1.isASCII ? 8.4 : 14.5)*u }), room = wide - 24*u - label - (store ? 36*u : 0) - (pending.isEmpty ? 0 : 54*u) - (worth == nil ? 0 : tail+8*u)
        HStack(spacing:0) {
            Text(name).font(Ink.font(14*u,nil,.semibold)).foregroundStyle(Ink.pen)
                .lineLimit(2).minimumScaleFactor(0.7).frame(width:label,alignment:.leading)
            InkLine(cell:"\(form.tool) \(form.active?.id ?? "")",row:pen.row,spot:pen.spot,room:room,high:high-8*u,u:u) { desk.placePen($0) }
            if !pending.isEmpty {
                Text(pending).font(Ink.font(15*u,Ink.exam)).foregroundStyle(Ink.grey).lineLimit(1).minimumScaleFactor(0.7).frame(width:54*u,alignment:.trailing)
            }
            if let worth { SciWorth(value:worth,room:tail,u:u).padding(.leading,8*u).transition(.opacity) }
            if store {
                CalcPopKey(rows:{ CalcMemory.names.map { name in .init(desk.tr("存入")+" "+name) { desk.storeCell(at:form.selected,in:name) } } }) {
                    Image(systemName:"arrow.down.to.line").font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen)
                        .frame(width:36*u,height:44*u,alignment:.trailing).contentShape(.rect)
                }.accessibilityLabel(desk.tr("存入变量"))
            }
        }.padding(.horizontal,12*u).frame(width:wide,height:high)
    }
}

/// 键盘上没有的记号，一样一颗，紧挨着算式
struct SciMarks: View {
    let desk: CalcDesk, wide: CGFloat, u: CGFloat
    var body: some View {
        let marks = desk.panel.form.marks, few = marks.count > 3 && CGFloat(marks.count)*46*u <= wide
        ScrollView(.horizontal) {
            HStack(spacing:4*u) {
                ForEach(marks,id:\.self) { mark in
                    Button { CalcClicks.key(.key(.add)); desk.write(mark) } label: {
                        Text(mark.text).font(Ink.font(15*u,nil,.medium)).foregroundStyle(Ink.pen).lineLimit(1).fixedSize()
                            .padding(.horizontal,10*u).frame(minWidth:(marks.count > 3 ? 42 : 64)*u,maxWidth:few ? .infinity : nil).frame(height:32*u)
                            .background(Ink.chip,in:.capsule).contentShape(.rect)
                    }.buttonStyle(.plain).firstClick().accessibilityLabel(desk.tr(mark.name))
                }
            }.padding(.horizontal,9*u).frame(minWidth:wide,alignment:.leading)
        }.scrollIndicators(.never).frame(width:wide,height:36*u)
    }
}
