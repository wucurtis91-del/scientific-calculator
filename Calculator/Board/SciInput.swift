import SwiftUI

/// 相同的编辑器用于系数、数据列和电子表格。横屏时按键移到输入区旁边。
struct SciInput: View {
    let desk: CalcDesk, wide: CGFloat, high: CGFloat, key: CGFloat, u: CGFloat, flat: Bool
    var bare = false                                                     // 只要输入格，占满 wide × high；键盘由外面给
    private var form: SciForm { desk.panel.form }
    private var keyboardWidth: CGFloat { flat ? 274*u : wide }
    private var fieldWidth: CGFloat { flat && !bare ? wide-keyboardWidth-6*u : wide }
    private var keyboardHeight: CGFloat { key*5 }
    private var fieldHeight: CGFloat { flat || bare ? high : high-keyboardHeight-6*u }
    private var active: SciField? {
        let all = form.fields
        return all.indices.contains(form.selected) ? all[form.selected] : nil
    }
    var body: some View {
        let layout = flat ? AnyLayout(HStackLayout(spacing:6*u)) : AnyLayout(VStackLayout(spacing:6*u))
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
            }.padding(14*u).frame(width:wide,height:high).background(Ink.sheet).clipShape(.rect(cornerRadius:14*u)).transition(.after())
        } else {
            layout {
                editor.frame(width:fieldWidth,height:fieldHeight).background(Ink.sheet).clipShape(.rect(cornerRadius:14*u))
                if !bare { keyboard.frame(width:keyboardWidth,height:keyboardHeight) }
            }.transition(.after())
        }
        }.animation(Moves.fade(0.18),value:desk.panel.solverPause != nil)
    }
    private var editor: some View {
        VStack(alignment:.leading,spacing:0) {
            if form.grid != nil || form.tool == .sheet {
                SciModeActions(desk:desk,u:u).padding(.horizontal,9*u).padding(.top,6*u)
            }
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment:.leading,spacing:5*u) {
                        if (form.tool == .matrix || form.tool == .vector) && form.layout.choices.count > 1 { matrixChoices }
                        else if form.grid == nil && !form.layout.choices.isEmpty { selectors }
                        if form.grid == nil && form.tool != .sheet { SciModeActions(desk:desk,u:u) }
                        if form.grid == nil && !form.layout.hint.isEmpty {
                            Text(desk.tr(form.layout.hint)).font(Ink.font((form.tool == .polynomial || form.tool == .inequality ? 17 : 13)*u))
                                .foregroundStyle(Ink.grey).fixedSize(horizontal:false,vertical:true).padding(.horizontal,4*u)
                                .frame(maxWidth:.infinity,alignment:.leading)
                        }
                        ForEach(form.groups.indices.map { "g\($0)" },id:\.self) { name in     // 组号和格号不能是同一个数，不然滚不到头几格
                            let i = Int(name.dropFirst())!, group = form.groups[i]
                            VStack(alignment:.leading,spacing:5*u) {
                                if !group.title.isEmpty {
                                    Text(group.title).font(Ink.font(13*u,nil,.semibold)).foregroundStyle(Ink.grey).padding(.leading,4*u)
                                }
                                cells(group,start:form.groups.prefix(i).reduce(0) { $0+$1.fields.count })
                            }
                        }
                    }.padding(9*u)
                }.onChange(of:form.selected) { reveal(scroller); DispatchQueue.main.async { reveal(scroller) } }     // 隔得远的格子头一回才排出来，再滚一次才到位
                    .onGeometryChange(for:CGFloat.self) { $0.size.height } action: { _ in reveal(scroller) }      // 窗口变矮、底下多出一行提示，正在填的那一格还要露着
            }
            if let text = desk.panel.error {
                Text(desk.tr(text)).font(Ink.font(13*u,nil,.medium)).foregroundStyle(Ink.red)
                    .lineLimit(3).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,12*u).padding(.vertical,7*u)
                    .accessibilityIdentifier("计算提示")
            } else if !desk.stored.isEmpty {
                Text(desk.stored).font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen)
                    .lineLimit(1).minimumScaleFactor(0.72).padding(.horizontal,12*u).frame(height:34*u)
            } else if let field = active {
                let canStore = form.canStoreCell(at:form.selected)
                let compact = form.groups.contains { $0.columns > 1 && $0.fields.contains(where:{ $0.id == field.id }) }
                if canStore || form.tool == .sheet || form.content(field).count > (compact ? 5 : 16) || !form.replace && form.offset != form.content(field).count {
                    HStack(spacing:0) {
                        editLine(field)
                        if canStore {
                            CalcPopKey(rows:{ storeRows(at:form.selected) }) {
                                Label(desk.tr("存入"),systemImage:"arrow.down.to.line")
                                    .font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen)
                                    .padding(.horizontal,10*u).frame(minHeight:34*u).contentShape(.rect)
                            }.accessibilityLabel(desk.tr("存入变量")).fixedSize()
                        }
                    }
                }
            }
        }
    }
    /// 让正在填的那一格露出来。只有一行的组整组露出来：里面的格子没滚到过就还没排出来，单找它找不着
    private func reveal(_ scroller: ScrollViewProxy) {
        var start = 0
        for (i,group) in form.groups.enumerated() {
            if form.selected < start+group.fields.count {
                if group.fields.count <= group.columns { scroller.scrollTo("g\(i)") } else { scroller.scrollTo(form.selected) }
                return
            }
            start += group.fields.count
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
                    Text(desk.tr(dimensions.isEmpty ? "设置" : dimensions))
                }.frame(maxWidth:.infinity,minHeight:34*u).background(Ink.chip,in:.capsule).contentShape(.rect)
            }.firstClick().accessibilityLabel(desk.tr("设置变量和维数")).accessibilityValue(desk.tr(dimensions))
        }.font(Ink.font(14*u,nil,.medium)).foregroundStyle(Ink.pen).lineLimit(1).minimumScaleFactor(0.78)
    }
    private var selectors: some View {
        let all = form.layout.choices
        let n = all.count == 1 ? 1 : 2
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
                        .padding(.horizontal,5*u).frame(maxWidth:.infinity,minHeight:32*u).contentShape(.rect)
                }.buttonStyle(Dabbed(radius:8*u)).firstClick().accessibilityLabel(desk.tr(choice.name)).accessibilityValue(desk.tr(choice.text))
            }
        }
    }
    private func storeRows(at index: Int) -> [CalcPop.Row] {
        CalcMemory.names.map { name in .init(desk.tr("存入")+" "+name) { desk.storeCell(at:index,in:name) } }
    }
    private func storeActions(at index: Int) -> some View {
        ForEach(CalcMemory.names,id:\.self) { name in
            Button(desk.tr("存入")+" "+name) { desk.storeCell(at:index,in:name) }
        }
    }
    private func cells(_ group: SciGroup, start: Int) -> some View {
        let items = Array(repeating:GridItem(.flexible(minimum:0),spacing:4*u),count:group.columns)
        return LazyVGrid(columns:items,spacing:4*u) {
            ForEach(start..<start+group.fields.count,id:\.self) { index in      // 用整张表里的号，还没排出来的格子也找得到
                let field = group.fields[index-start]
                let raw = form.content(field), on = index == form.selected, single = group.columns == 1
                Button {
                    desk.stop(); desk.tapped(); desk.panel.error = nil; desk.stored = ""
                    if index == form.selected && form.replace && form.sheetTools.selection == nil {
                        desk.panel.form.edit("▶")
                    } else if form.tool == .sheet {
                        let env = SciEnvironment(angle:desk.c.angle,memory:desk.c.memory,ans:desk.c.ans)
                        do { try desk.panel.form.selectCell(index,env:env) }
                        catch { desk.panel.error = CalcDesk.message(error) }
                    } else { desk.panel.form.focus(index) }
                } label: {
                    let flow = single ? AnyLayout(HStackLayout(spacing:8*u)) : AnyLayout(VStackLayout(spacing:1*u))
                    flow {
                        Text(desk.tr(field.name)).font(Ink.font((single ? 14 : 12)*u,nil,.medium)).foregroundStyle(on ? Ink.pen : Ink.grey)
                            .lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
                        Group {
                            if single, ["f(x)","g(x)"].contains(field.name), raw.count <= 24,
                               let math = try? Calculator.parse(raw,angle:desk.c.angle) {
                                InkFit(row:math,size:17*u,room:fieldWidth-92*u,alignment:.trailing)
                            } else {
                                let display = displayValue(field,raw:raw,on:on)
                                Text(display.isEmpty ? " " : display)
                                    .font(Ink.font((single ? 18 : 17)*u,nil,.medium)).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.76).truncationMode(.head)
                            }
                        }.foregroundStyle(on ? Ink.pen : Ink.black)
                            .frame(maxWidth:.infinity,alignment:single ? .trailing : .center)
                    }
                    .padding(.horizontal,(single ? 9 : 3)*u)
                    .frame(maxWidth:.infinity,minHeight:(single ? 42 : 48)*u)
                    .background(on ? Ink.pen.opacity(0.11) : Ink.chip,in:.rect(cornerRadius:10*u,style:.continuous))
                    .overlay { RoundedRectangle(cornerRadius:10*u,style:.continuous).strokeBorder(Ink.pen.opacity(0.75),lineWidth:1.25*u).opacity(on ? 1 : 0) }
                    .animation(Moves.fade(0.12),value:on)
                    .contentShape(.rect)
                }.firstClick().id(index).accessibilityLabel(desk.tr("输入栏")+" "+desk.tr(field.name)).accessibilityValue(raw.isEmpty ? desk.tr("空") : displayValue(field,raw:raw,on:on))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .contextMenu { if form.canStoreCell(at:index) { storeActions(at:index) } }
            }
        }
    }
    private func displayValue(_ f: SciField, raw: String, on: Bool) -> String {
        guard form.tool == .sheet, form.sheetTools.showValues, !on || form.replace,
              !raw.isEmpty, let value = form.sheetTools.values[f.id] else { return raw }
        return value.plain
    }
    private func editLine(_ f: SciField) -> some View {
        let raw = form.content(f), pos = min(form.offset,raw.count)
        return HStack(spacing:6*u) {
            Text(desk.tr(f.name)).font(Ink.font(13*u,nil,.semibold)).foregroundStyle(Ink.pen).lineLimit(1)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing:0) {
                        Text(String(raw.prefix(pos)))
                        Rectangle().fill(Ink.pen).frame(width:2*u,height:18*u).id("caret")
                        Text(String(raw.dropFirst(pos)))
                    }.font(Ink.font(16*u)).fixedSize()
                }.scrollIndicators(.never)
                    .onAppear { reader.scrollTo("caret") }
                    .onChange(of:pos) { reader.scrollTo("caret") }
            }
        }.padding(.horizontal,12*u).frame(height:34*u)
    }
    private var shortcuts: [String] {
        switch form.tool {
        case .sheet: ["=",":","字母","填充"]
        case .complex: ["i","∠","xⁿ","√"]
        case .base: form.choice("radix") == 1 ? ["A","B","C","字母"] : ["[A]","[B]","[C]","字母"]
        case .polynomial where form.choice("verify") == 1 && form.selected >= 3: ["i","∠","xⁿ","√"]
        case .matrix where active?.id == "linearExpression": ["MatA","MatB","MatAns","xⁿ"]
        case .vector where active?.id == "linearExpression": ["VctA","VctB","VctAns","·"]
        case .table where form.selected >= 2 && form.grid == nil: [",","x²","xⁿ","√"]
        case .solver: [form.layout.choices.first?.text ?? "x","x²","xⁿ","="]
        case .stats where active?.id == "statExpression" && form.choice("count") == 0: SciNormal.keys
        case .stats,.regression,.binomialPD,.binomialCD,.poissonPD,.poissonCD: [",","x²","√","×10ˣ"]
        case .table,.define,.derivative,.integral,.sigma,.product: ["x","x²","xⁿ","√"]
        default: ["π","x²","xⁿ","√"]
        }
    }
    private var keys: [[String]] {
        let bank = desk.panel.bank
        if bank == 2 {
            var rows = [["A","B","C","D","E","F"],["x","y","z","f","g","Ans"],["π","e","!","%","(",")"]]
            if form.tool == .base {
                rows[1] = ["and","or","xor","xnor","not","neg"]
                rows[2] = ["d","h","b","o","Ans","x"]
            }
            if form.tool == .sheet { rows = SciSheetTools.letterRows }
            return rows + [["◀","▶","⌫","AC","函数","下一格"],["数字",".","(−)","+","计算"]]
        }
        if bank == 1 {
            var rows = [["sin","cos","tan","log","ln","√"],["sin⁻¹","cos⁻¹","tan⁻¹","abs","exp","xⁿ"],["π","e","×10ˣ","Ans","(",")"]]
            if form.tool == .complex {
                rows[1] = ["conj","arg","Re","Im","abs","exp"]
                if form.choice("verify") == 1 { rows[2] = ["=","≠","<","≤",">","≥"] }
            }
            if active?.id == "linearExpression" {
                rows[0] = form.linearNames+["Ans"]
                if form.tool == .matrix { rows[1] = ["Det","Trn","Identity","Ref","Rref","abs"] }
                else { rows[1] = ["UnitV","Angle","abs","·","×",","] }
            }
            if form.tool == .base {
                rows[0] = ["and","or","xor","xnor","not","neg"]
                rows[1] = ["[A]","[B]","[C]","[D]","[E]","[F]"]
                rows[2] = ["x","y","z","Ans","(",")"]
            }
            if form.tool == .sheet { rows[1] = ["Sum","Mean","Min","Max","$","xⁿ"] }
            return rows + [["◀","▶","⌫","AC","字母","下一格"],["数字","!","%",",","计算"]]
        }
        return [shortcuts+["◀","▶"], ["7","8","9","÷","(",")"], ["4","5","6","×","⌫","AC"],
                ["1","2","3","−","函数","下一格"], ["0",".","(−)","+","计算"]]
    }
    private var keyboard: some View {
        let rows = keys
        return VStack(spacing:0) {
            ForEach(rows.indices,id:\.self) { i in
                HStack(spacing:0) {
                    ForEach(rows[i].indices,id:\.self) { j in
                        let label = rows[i][j]
                        keyButton(label).frame(width:keyboardWidth/6*(label == "计算" ? 2 : 1),height:key)
                    }
                }
            }
        }
    }
    private func keyButton(_ label: String) -> some View {
        let number = Int(label) != nil || [".","(−)"].contains(label)
        let cap: CalcKey = label == "计算" ? .equals : number ? .digit(0) : .add
        let glyph = ["⌫":"delete.left","◀":"chevron.left","▶":"chevron.right"][label]
        let name = ["⌫":"撤回一格","◀":"光标往左","▶":"光标往右",",":"逗号",".":"小数点","(−)":"负号","−":"减","×":"乘","÷":"除以","+":"加","AC":"清空本格"][label] ?? label
        return Button {
            CalcClicks.label(label)
            if active?.id == "statExpression", form.tool == .stats, SciNormal.keys.contains(label) {
                desk.stop(); desk.tapped(); desk.panel.error = nil; desk.stored = ""
                desk.panel.form.insertStatistic(label)
                return
            }
            if label == "下一格", form.tool == .sheet {
                let env = SciEnvironment(angle:desk.c.angle,memory:desk.c.memory,ans:desk.c.ans)
                try? desk.panel.form.confirmCell(env:env)
            }
            let call = ["Det","Trn","Identity","Ref","Rref","UnitV","Angle"].contains(label)
            desk.keyboardKey(call ? label+"(" : label)
        } label: {
            if let glyph { Image(systemName:glyph).font(Ink.font(15*u,nil,.medium)) }
            else if label == "计算" && desk.busy { ProgressView().controlSize(.small).tint(.white) }
            else {
                Text(flat && label == "函数" && desk.prefs.english ? "Func" : desk.tr(label)).font(Ink.font((number || label.count == 1 ? 20 : label == "计算" ? 16 : 13)*u,nil,label.count > 1 ? .medium : .regular))
                    .lineLimit(1).minimumScaleFactor(0.72).padding(.horizontal,3*u)
            }
        }.buttonStyle(CalcCap(key:cap,u:u)).firstClick().accessibilityLabel(desk.tr(name))
            .buttonRepeatBehavior(["⌫","◀","▶"].contains(label) ? .enabled : .disabled)
    }
}
