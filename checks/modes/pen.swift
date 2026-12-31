import Foundation

/// 格子里用完整键盘写的一行：按出来的样子、存下的文本、读回来的样子，三样要对得上
private func picture(_ r: CalcRow) -> String {
    r.map { a in
        switch a {
        case .frac(let x,let y): return "{"+picture(x)+"/"+picture(y)+"}"
        case .up(let x): return "^{"+picture(x)+"}"
        case .root(let x): return "√{"+picture(x)+"}"
        case .nroot(let n,let x): return "√["+picture(n)+"]{"+picture(x)+"}"
        case .call(let f,let x): return f.rawValue+"{"+picture(x)+"}"
        case .template(let f,let p): return f.rawValue+"{"+p.map(picture).joined(separator:";")+"}"
        case .kept(let v): return "<"+(v.exactly ?? v.plain)+">"
        case .sign(let s):
            switch s {
            case .digit(let n): return String(n)
            case .dot: return "."; case .minus: return "~"; case .add: return "+"; case .sub: return "-"
            case .mul: return "*"; case .div: return "÷"; case .open: return "("; case .close: return ")"
            case .pi: return "π"; case .e: return "e"; case .ans: return "Ans"; case .variable(let n): return "‹"+n+"›"
            case .factorial: return "!"; case .percent: return "%"; case .nPr: return "P"; case .nCr: return "C"
            case .comma: return ","; case .cw(let m): return m.text; case .word(let w): return "«"+w+"»"
            }
        }
    }.joined()
}
private func pen(_ t: CalcTongue,_ s: String = "") -> SciPen { .init(field:"",tongue:t,text:s,angle:.degree) }
private func pressed(_ t: CalcTongue,_ keys: [CalcKey],_ s: String = "") -> SciPen {
    var p = pen(t,s); keys.forEach { p.press($0) }; return p
}

func checkPen(_ note: (String?) -> Void) {
    func same(_ name: String,_ got: String,_ want: String) { note(got == want ? nil : "\(name)：\(got)，该是 \(want)") }
    // 文本 → 样子 → 文本
    for (tongue,text,shape,back) in [
        (CalcTongue.plain,"1/2","{1/2}","1/2"),
        (.plain,"−3/4","~{3/4}","−(3/4)"),
        (.plain,"(x+1)/(2x)","{‹x›+1/2‹x›}","(x+1)/(2x)"),
        (.plain,"((1)÷(2))","{1/2}","1/2"),
        (.plain,"sin(30)+sqrt(2)","sin{30}+√{2}","sin(30)+sqrt(2)"),
        (.plain,"root(3,8)","√[3]{8}","root(3,8)"),
        (.plain,"log(2,8)","log{2;8}","log(2,8)"),
        (.plain,"(1/2)^2","({1/2})^{2}","(1/2)^2"),
        (.plain,"2^(1/2)","2^{{1/2}}","2^(1/2)"),
        (.plain,"dms(5,30,0)","5°30°","dms(5,30,0)"),
        (.plain,"1.5E-4","1.5×10^{~4}","1.5E−4"),
        (.plain,"3×(1.5E4)^2","3*1.5×10^{4}^{2}","3×(1.5E4)^2"),
        (.plain,"3(1/2)","3({1/2})","3(1/2)"),
        (.plain,"Ans/3","{Ans/3}","Ans/3"),
        (.list,"1/2,3/4,log(2,8)","{1/2},{3/4},log{2;8}","1/2,3/4,log(2,8)"),
        (.list,"1\n2\n3","1,2,3","1,2,3"),
        (.equation,"x^2=1/2","‹x›^{2}={1/2}","x^2=1/2"),
        (.complex(check:false),"(1+i)/(2−i)","{1+«i»/2-«i»}","(1+i)/(2−i)"),
        (.complex(check:false),"2∠30","2«∠»30","2∠30"),
        (.complex(check:false),"2∠30/3","2«∠»30÷3","2∠30÷3"),
        (.complex(check:false),"1/2∠30","{1/2«∠»30}","1/(2∠30)"),
        (.complex(check:false),"conj(1+i)","«conj»(1+«i»)","conj(1+i)"),
        (.complex(check:true),"i^2=−1","«i»^{2}=~1","i^2=−1"),
        (.base(hex:true),"1F and [A]","1«F» «and» «[A]»".replacingOccurrences(of:" ",with:""),"1F and [A]"),
        (.base(hex:false),"hA+b11","«h»«A»+«b»11","hA+b11"),
        (.base(hex:false),"not 5","«not»5"," not 5"),
        (.base(hex:false),"x xor 3","‹x›«xor»3","x xor 3"),
        (.matrix,"2MatA+MatAns","2«MatA»+«MatAns»","2MatA+MatAns"),
        (.matrix,"Det(MatB)/2","{«Det»(«MatB»)/2}","(Det(MatB))/2"),
        (.vector,"VctA·VctB","«VctA»«·»«VctB»","VctA·VctB"),
        (.vector,"Angle(VctA,VctB)","«Angle»(«VctA»,«VctB»)","Angle(VctA,VctB)"),
        (.statistic,"[Σx²]/[n]","{«[Σx²]»/«[n]»}","[Σx²]/[n]"),
        (.statistic,"P(1.5)","«P»(1.5)","P(1.5)"),
        (.sheet,"=A1/2+$B$3","={«A»1/2}+«$»«B»«$»3","=(A1/2)+$B$3"),
        (.sheet,"=Sum(A1:A3)","=«Sum»(«A»1«:»«A»3)","=Sum(A1:A3)"),
        (.sheet,"2E3","2×10^{3}","2E3"),
    ] {
        let p = pen(tongue,text)
        same("读「\(text)」",picture(p.row),shape)
        same("写回「\(text)」",p.row.fieldText,back)
        same("再读「\(text)」",picture(pen(tongue,back).row),shape)
    }

    // 按出来的：分数、三角函数、根号在每一种格子里都写得进去
    let half: [CalcKey] = [.digit(1),.frac,.digit(2)]
    for (name,tongue,keys,shape,back) in [
        ("分数",CalcTongue.plain,half,"{1/2}","1/2"),
        ("带负号的三角",.plain,[.minus,.call(.sin),.digit(3),.digit(0),.close,.square],"~sin{30}^{2}","−sin(30)^2"),
        ("根号下的分数",.plain,[.root]+half,"√{{1/2}}","sqrt(1/2)"),
        ("一列分数",.list,half+[.right,.comma,.digit(3),.frac,.digit(4)],"{1/2},{3/4}","1/2,3/4"),
        ("列里的任意底对数",.list,[.template(.log),.digit(2),.comma,.digit(8),.right,.comma,.digit(5)],"log{2;8},5","log(2,8),5"),
        ("等式两边",.equation,[.variable("x"),.square,.cw(.relation(.equal))]+half,"‹x›^{2}={1/2}","x^2=1/2"),
        ("复数的分式",.complex(check:false),[.digit(1),.add,.word("i"),.frac,.digit(2)],"1+{«i»/2}","1+(i/2)"),
        ("辐角",.complex(check:false),[.digit(2),.word("∠"),.call(.sin),.digit(3),.digit(0)],"2«∠»sin{30}","2∠sin(30)"),
        ("矩阵的分数倍",.matrix,half+[.right,.word("MatA")],"{1/2}«MatA»","(1/2)MatA"),
        ("矩阵的逆",.matrix,[.word("MatA"),.reciprocal],"«MatA»^{~1}","MatA^(−1)"),
        ("统计量的根号",.statistic,[.root,.word("[Σx²]"),.frac,.word("[n]")],"√{{«[Σx²]»/«[n]»}}","sqrt([Σx²]/[n])"),
        ("度分秒写到一半",.plain,[.digit(5),.cw(.dms),.digit(3)],"5°3","dms(5,3)"),
        ("写到一半的分数",.plain,[.digit(5),.frac],"{5/}","5/()"),
    ] {
        let p = pressed(tongue,keys)
        same("按 "+name,picture(p.row),shape); same("存 "+name,p.text,back)
        same("读回 "+name,picture(pen(tongue,p.text).row),shape == "5°3" ? "dms{5,3}" : shape)
    }
    // 键盘上敲
    for (tongue,typed,shape) in [
        (CalcTongue.plain,"1/2+3","{1/2}+3"), (.plain,"sin30","sin{30}"), (.list,"1,2,3/4","1,2,{3/4}"),
        (.equation,"x^2=2","‹x›^{2}=2"), (.complex(check:false),"3+4i","3+4«i»"), (.base(hex:true),"1Fand3","1«F»«and»3"),
        (.matrix,"MatA*MatB","«MatA»*«MatB»"), (.vector,"UnitV(VctA)","«UnitV»(«VctA»)"), (.sheet,"=A1+B2","=«A»1+«B»2"),
        (.statistic,"[x̄]+1","«[x̄]»+1"),
    ] {
        var p = pen(tongue); for c in typed { p.type(String(c)) }; p.settle()
        same("敲「\(typed)」",picture(p.row),shape)
    }
    var p = pressed(.plain,half); p.press(.back); p.press(.back)
    same("退两下",picture(p.row),"1"); p.undo(); same("撤销",picture(p.row),"{1/}")
    p = pen(.plain,"1/2+3"); same("光标在末尾",String(p.offset),"5"); p.press(.left); p.press(.left); p.press(.left)
    same("进到分母里，按分数前面算",String(p.offset),"0")
    p = pen(.list,(1...160).map { "0.\($0)" }.joined(separator:",")); p.press(.comma); p.press(.digit(7))
    same("一列 160 个还能接着写",String(SciData.split(p.text).count),"161")

    // 接着写、重新写、撤得回来
    p = pen(.plain,"3"); p.press(.frac); same("3 后面按分数",picture(p.row),"{3/}")
    p = pen(.plain,"3/4"); p.press(.digit(5),over:true); same("选中再按数字",p.text,"5"); p.undo(); same("撤回原来的",p.text,"3/4")
    p.undo(); same("再按一下又回来",p.text,"5")
    same("减号当负号",String(CalcKey.sub.continues),"false"); same("乘号接着写",String(CalcKey.mul.continues),"true")
    // 字母键在各处的意思
    p = pen(.sheet,"=2"); p.press(.variable("E")); p.press(.digit(3)); same("表格的 E 列不当 2E3",p.text,"=2(E3)")
    p = pen(.base(hex:false)); p.press(.variable("A")); same("十进制里是变量",p.text,"[A]")
    p = pen(.base(hex:true)); p.press(.digit(1)); p.press(.variable("F")); same("十六进制里是数位",p.text,"1F")
    p = pen(.base(hex:false),"h1"); p.press(.variable("B")); same("h 后面是数位",p.text,"h1B")
    same("进制里写不了分数",String(pen(.base(hex:false)).refusal(.frac) == nil),"false")
    same("系数格里写得了三角",String(pen(.plain).refusal(.call(.sin)) == nil),"true")
    same("系数格里没有 i",String(pen(.plain).refusal(.word("i")) == nil),"false")
    same("系数格里不能逗号",String(pen(.plain).refusal(.comma) == nil),"false")
    p = pen(.plain); p.press(.call(.gcd)); same("函数里可以逗号",String(p.refusal(.comma) == nil),"true")

    // 每个工具：示例读进来再写回去，算出来的跟原来一样；选一格的走法
    func outcome(_ f: SciForm) -> String {
        do { let r = try f.run(in:.init(angle:.degree)); return r.rows.map { $0.map(\.text).joined(separator:"|") }.joined(separator:"\n").replacingOccurrences(of:"-",with:"−") }
        catch { return "不成："+((error as? CalcFault)?.say ?? (error as? CalcWoe)?.say ?? "\(error)") }
    }
    for tool in SciTool.allCases where tool != .random && tool != .dice && tool != .coin {
        var forms = [SciForm(tool)]
        for (i,c) in forms[0].layout.choices.enumerated() { for v in 1..<max(2,min(c.items.count,14)) where c.items.indices.contains(v) { var f = SciForm(tool); f.choose(i,v); forms.append(f) } }
        for var f in forms {
            f.fillExample(); let want = outcome(f); var g = f
            for i in g.fields.indices {
                g.focus(i); let raw = g.content(g.fields[i])
                if raw.isEmpty { continue }
                let p = SciPen(field:"",tongue:g.tongue,text:raw,angle:.degree)
                g.write(p.row.fieldText,caret:0,from:nil)
            }
            same("\(tool.rawValue) \(f.picks) 的示例",outcome(g),want)
        }
    }
    var f = SciForm(.polynomial); same("二次的 a 往右",String(f.neighbour(1,0) ?? -1),"1"); same("a 往左没有",String(f.neighbour(-1,0) ?? -1),"-1")
    f.focus(1); same("后面的空格",String(f.nextBlank ?? -1),"2"); f.edit("2"); f.focus(2); f.edit("1"); same("再从头找",String(f.nextBlank ?? -1),"0")
    f = SciForm(.simultaneous); same("联立往下",String(f.neighbour(0,1) ?? -1),"3"); f.focus(2); same("行末到下一行",String(f.neighbour(1,0) ?? -1),"3")
    f = SciForm(.solver); same("方程那栏左右归光标",String(f.neighbour(1,0) ?? -1),"-1"); same("方程往下是初值",String(f.neighbour(0,1) ?? -1),"1")
    f = SciForm(.integral); f.focus(2); same("上限往上是函数",String(f.neighbour(0,-1) ?? -1),"0")
    f = SciForm(.stats); try? f.openGrid(); f.focus(0); f.edit("7"); try? f.descend(); same("到底添一行",f.fields[f.selected].name+" 共\(f.grid!.count)","x 2 共2")
    f = SciForm(.table); f.choose(1,1); f.focus(2); f.write("1,2,3",caret:5,from:nil); f.entries["verifyF"] = "a,b,c"; f.focus(2)
    f.write("1,3",caret:2,from:2); same("删掉一个 x，核对的那列跟着走",f.entries["verifyF"] ?? "","a,c")

    // 键盘上有的根号、任意底对数，复数和矩阵、向量的算式里也算得出
    var root = SciForm(.complex)
    for (typed,want) in [("root(3,8)+i","2+i"),("root(3,−8)","−2"),("log(2,8)i","3i"),("(1/2)+(1/2)i","1/2+1/2i"),("cbrt(27)i","3i")] {
        root.focus(0); root.edit("AC"); root.edit(typed)
        let got = outcome(root).replacingOccurrences(of:" ",with:"")
        note(got.contains(want) ? nil : "复数 \(typed)：\(got)，该有 \(want)")
    }
    var line = SciForm(.vector); line.choose(0,8); line.fillExample()
    for (typed,want) in [("root(3,8)VctA·VctA","10"),("log(2,8)","3"),("(1/2)×4","2"),("mix(1,2,3)VctA·VctA","25/3"),("dms(3,30,0)","7/2"),("5 npr 2","20"),("5 ncr 2×VctA·VctA","50"),("intg(−2.5)","−3"),("rep(0.1,6)","1/6"),("180°","180"),("rndfix(2/3,2)","67/100")] {
        line.focus(0); line.edit("AC"); line.edit(typed); same("向量 "+typed,outcome(line).components(separatedBy:"|").last ?? "",want)
    }
    line = SciForm(.matrix); line.choose(line.layout.choices.firstIndex { $0.id == "operation" } ?? 0,12); line.fillExample()
    note(line.fields.contains { $0.id == "linearExpression" } ? nil : "矩阵没有算式那一格，下面几条等于没查")
    for (typed,want) in [("mix(1,2,3)","5/3"),("5 npr 2","20"),("6 ncr 2×2","30"),("dms(3,30,0)","7/2"),("int(2.7)","2"),("30ʳ","1718.873385")] where line.fields.contains(where:{ $0.id == "linearExpression" }) {
        line.focus(line.fields.firstIndex { $0.id == "linearExpression" }!); line.edit("AC"); line.edit(typed); same("矩阵 "+typed,outcome(line).components(separatedBy:"|").last ?? "",want)
    }
    for (typed,want) in [("mix(1,2,3)+i","5/3+i"),("5 npr 2","20"),("(5 ncr 2)i","10i"),("dms(3,30,0)+i","7/2+i"),("rep(0.1,6)","1/6"),("rep(2+i)","2"),("int(2.7)i","2i"),("intg(−2.5)","−3"),("3E","科学记数法的指数")] {
        root.focus(0); root.edit("AC"); root.edit(typed)
        let got = outcome(root).replacingOccurrences(of:" ",with:"")
        note(got.contains(want) ? nil : "复数 \(typed)：\(got)，该有 \(want)")
    }

    // 写回文本以后，一个因子还是一个因子
    let square = CalcKey.square, right = CalcKey.right
    for (name,tongue,keys,back) in [
        ("地址的平方乘地址",CalcTongue.sheet,[.cw(.relation(.equal)),.variable("A"),.digit(1),square,.variable("B"),.digit(1)] as [CalcKey],"=(A1^2)B1"),
        ("绝对地址乘十的几次方",.sheet,[.cw(.relation(.equal)),.word("$"),.variable("B"),.word("$"),.digit(2),.scientific,.digit(3)],"=($B$2×10^(3))"),
        ("求和的平方乘地址",.sheet,[.cw(.relation(.equal)),.word("Sum"),.open,.variable("A"),.digit(1),.word(":"),.variable("B"),.digit(1),.close,square,.variable("A"),.digit(1)],"=(Sum(A1:B1)^2)A1"),
        ("实部的平方乘 i",.complex(check:false),[.word("Re"),.open,.digit(2),.add,.word("i"),.close,square,.word("i")],"(Re(2+i)^2)i"),
        ("行列式乘十的几次方",.matrix,[.word("Det"),.open,.word("MatA"),.close,.scientific,.digit(2)],"(Det(MatA)×10^(2))"),
        ("变量后面的地址",.sheet,[.cw(.relation(.equal)),.variable("x"),.variable("A"),.digit(1)],"=x(A1)"),
        ("Ans 后面的地址",.sheet,[.cw(.relation(.equal)),.ans,.word("$"),.variable("A"),.digit(1)],"=Ans($A1)"),
        ("A 乘余弦",.plain,[.variable("A"),.call(.cos),.variable("x")],"(A)cos(x)"),
        ("根号里少一个右括号",.plain,[.root,.open,.digit(9),.add,.digit(16 % 10),right,.add,.digit(1)],"sqrt((9+6))+1"),
        ("次方里少一个",.plain,[.digit(2),.power,.open,.digit(1),.add,.digit(1),right,.add,.digit(3)],"2^((1+1))+3"),
        ("分母里少一个",.plain,[.digit(1),.frac,.open,.digit(2),.add,.digit(3),right,.add,.digit(3)],"(1/((2+3)))+3"),
        ("指数是一个式子",.plain,[.digit(2),.scientific,.digit(3),.add,.digit(4)],"2E(3+4)"),
        ("指数还空着",.matrix,[.digit(3),.scientific,right,.add,.digit(4)],"(3E())+4"),
    ] {
        let p = pressed(tongue,keys); same(name,p.text,back)
        let again = pen(tongue,p.text).row.fieldText; same("再存 "+name,pen(tongue,again).row.fieldText,again)
    }
    // 走开再回来，不多出括号
    for (tongue,keys) in [(CalcTongue.plain,[.digit(5),.e] as [CalcKey]),(.plain,[.variable("x"),square,.variable("y")]),(.plain,[.variable("x"),square,.e,.power,.variable("x")]),(.plain,[.digit(4),.variable("E")]),
                          (.plain,[.variable("A"),.call(.sin),.digit(3),.digit(0)]),(.sheet,[.template(.sigma),.variable("x"),square,.comma,.digit(1),.comma,.digit(3)])] {
        let p = pressed(tongue,keys); same("回来还是 "+p.text,picture(pen(tongue,p.text).row),picture(p.row))
    }
    // 外接键盘逐个字母敲。小写、大写开头的都认，敲错的留在格子里
    for (tongue,typed,back) in [
        (CalcTongue.base(hex:true),"1f+1","1F+1"),(.base(hex:true),"ff","FF"),(.base(hex:true),"abc","ABC"),(.base(hex:true),"dead","DEAD"),(.base(hex:true),"DEAD","DEAD"),(.base(hex:true),"bad","BAD"),
        (.base(hex:true),"ff xor 0f","FF xor 0F"),(.base(hex:true),"a and b","A and B"),(.base(hex:true),"1 AND 3","1 and 3"),(.base(hex:true),"Ans+1","Ans+1"),(.base(hex:true),"ans+a","Ans+A"),
        (.base(hex:false),"h1f","h1F"),(.base(hex:false),"hff+1","hFF+1"),(.base(hex:false),"b101 or d7","b101 or d7"),(.base(hex:false),"Ans+1","Ans+1"),(.base(hex:false),"not(5)"," not (5)"),
        (.sheet,"=a1+a2","=A1+A2"),(.sheet,"=2*e1","=2×E1"),(.sheet,"=Ans+A1","=Ans+A1"),(.sheet,"=sum(a1:b1)","=Sum(A1:B1)"),(.sheet,"=Sum(a1:a2)","=Sum(A1:A2)"),(.sheet,"=2e3","=2E3"),(.sheet,"=$a$1+a$2","=$A$1+A$2"),(.sheet,"=A1^2B1","=(A1^2)B1"),
        (.matrix,"Det(MatA)","Det(MatA)"),(.matrix,"det(MatA)","Det(MatA)"),(.matrix,"Ans+1","Ans+1"),(.matrix,"Abs(3)","abs(3)"),(.vector,"Angle(VctA,VctB)","Angle(VctA,VctB)"),(.vector,"dot(VctA,VctB)","dot(VctA,VctB)"),(.vector,"cross(VctA,VctB)","cross(VctA,VctB)"),
        (.complex(check:false),"Conj(1+i)","conj(1+i)"),(.complex(check:false),"Arg(1+i)","arg(1+i)"),(.complex(check:false),"Abs(1+i)","abs(1+i)"),
        (.plain,"Cos30","cos(30)"),(.plain,"Ans/2","Ans/2"),(.plain,"A+B","A+B"),(.plain,"ACx","ACx"),(.plain,"DEF","D(E)F"),(.plain,"Asin30","(A)sin(30)"),(.plain,"asin1","asin(1)"),
        (.list,"1, 2, 3","1,2,3"),(.list,"1 2 3","1,2,3"),(.list,"1 , 2","1,2"),
        (.complex(check:false),"2∠-30/3","2∠−30÷3"),(.complex(check:false),"2∠30/2/5","2∠30÷2÷5"),(.plain,"8/2/5","(8/2)/5"),
        (.plain,"12si","12si"),(.plain,"3k+1","3k+1"),
    ] {
        var p = pen(tongue); for c in typed { p.type(String(c)) }; p.settle()
        same("逐字敲「\(typed)」",p.text,back); same("再读「\(typed)」",pen(tongue,p.text).row.fieldText,back)
    }
    // 在分数、根号、函数里放一段，就在那里，撤一次就没了
    p = pressed(.sheet,[.cw(.relation(.equal)),.digit(1),.frac]); p.refer("A1"); same("分母里引用",p.text,"=1/A1"); p.undo(); same("撤掉引用",p.text,"=1/()")
    p = pressed(.sheet,[.cw(.relation(.equal)),.root]); p.refer("E2"); same("根号里引用",p.text,"=sqrt(E2)")
    p = pressed(.sheet,[.cw(.relation(.equal)),.digit(2)]); p.refer("E2"); same("2 后面引用 E 列",p.text,"=2(E2)"); p = pen(.sheet); p.refer("B3"); same("空格子引用",p.text,"=B3")
    p = pressed(.plain,[.digit(1),.frac]); p.paste("25"); same("粘在分母里",p.text,"1/25"); p.undo(); same("撤掉粘的",p.text,"1/()")
    p = pen(.plain); p.paste("1/2+3"); p.press(.digit(4)); same("粘完接着写",p.text,"(1/2)+34")
    for (text,back) in [("1 2/3","mix(1,2,3)"),("0.1(6)","rep(0.1,6)"),("0.(3)","rep(0.,3)"),("1,234","1234"),("x²+1","x^2+1"),("sum(x,1,3)=1","sum(x,1,3)=1"),("3x","3x")] { p = pen(.plain); p.paste(text); same("粘「\(text)」",p.text,back) }
    p = pen(.list); p.paste("1,234,567"); same("一列里的逗号不是三位一分",p.text,"1,234,567")
    p = pressed(.plain,[.digit(3),.mul,.open,.digit(1),.frac,.digit(2),right,.close,.left]); same("括号里的分数后面，不超出整段",String(p.offset <= p.text.count),"true")

    // 审查时查出来的，一样一条：写进格子、粘进格子，算出来的都得是看见的那个意思
    var env = SciEnvironment(); env.memory.cw = true
    env.memory.values["x"] = try? .scalar(8.0); env.memory.values["A"] = try? .scalar(2.0)
    func paper(_ t: CalcTongue,_ text: String,paste: Bool) -> String { var p = pen(t); if paste { p.paste(text) } else { for c in text { p.type(String(c)) }; p.settle() }; return p.text }
    func cell(_ cells: [String:String],_ key: String = "B1") -> String {
        do { return try SciSheet(cells,env).values()[key]?.plain ?? "空" } catch { return (error as? CalcWoe)?.say ?? (error as? CalcFault)?.say ?? "\(error)" }
    }
    func number(_ text: String) -> String { do { return try env.value(text).plain } catch { return (error as? CalcWoe)?.say ?? (error as? CalcFault)?.say ?? "\(error)" } }
    for paste in [true,false] {
        let how = paste ? "粘" : "敲"
        for (text,want) in [("=2^A1","8"),("=√A1","1.732050808"),("=2^$A$1","8"),("=2E$1","12"),("=2e$1","12"),("=2E3","2000"),("=2^(A1)","8"),("=6÷2A1","1"),("=1/2A1","1/6"),("=√$A$1+1","2.732050808"),("=2^A1+1","9"),("=A1E1","18"),("=a1e1","18"),("=$A$1E1","18"),("=A1E$1","18"),("=A1(E1)","18"),("=A1+2E3","2003")] {
            same("表格里\(how)「\(text)」",cell(["A1":"3","E1":"6","B1":paper(.sheet,text,paste:paste)]).replacingOccurrences(of:"0.1666666667",with:"1/6"),want)
        }
        same("一列里\(how)空格隔开的",paper(.list,"1 2 3",paste:paste),"1,2,3")
        same("一列里\(how)负数",paper(.list,"1 -2 3",paste:paste),"1,−2,3")
        same("\(how) Acos(0) 是 A 乘余弦",number(paper(.plain,"Acos(0)",paste:paste)),"2")
        same("\(how) Asin(90) 是 A 乘正弦",number(paper(.plain,"Asin(90)",paste:paste)),"2")
        if paste { same("粘 ACOS(0) 是反余弦",number(paper(.plain,"ACOS(0)",paste:true)),"90") }
        same("\(how)辐角带正号",(try? SciComplex.evaluate(paper(.complex(check:false),"2∠+30/3",paste:paste),env:env).radius).map { String(format:"%.6f",$0) } ?? "算不出","0.666667")
        for radix in [2,8,10,16] { same("\(radix) 进制\(how) [x]",(try? SciBase.evaluate(paper(.base(hex:radix == 16),"[x]",paste:paste),radix,env:env)).map(String.init) ?? "算不出","8") }
        same("\(how) [Σx²]",paper(.statistic,"[Σx²]",paste:paste),"[Σx²]")
        same("\(how) rep 里有 log(2,8)",(try? SciComplex.evaluate(paper(.complex(check:false),"rep(log(2,8)+i)",paste:paste),env:env).re).map { "\($0)" } ?? "算不出","3.0")
        same("\(how) 10 的 −3i 次方",(try? SciComplex.evaluate(paper(.complex(check:false),"10^−3i",paste:paste),env:env)).map { String(format:"%.6f,%.6f",$0.re,$0.im) } ?? "算不出","0.000000,0.001000")
    }
    for (text,want) in [("3 + 4,5","3+4,5"),("1 2/3 4","mix(1,2,3),4"),("5 npr 2","5 npr 2"),("sin(30) 2","sin(30),2"),("1,2\n3","1,2,3"),("1 1/2 2 1/2","mix(1,1,2),mix(2,1,2)"),("1/2 3/4","1/2,3/4"),("1/2 2 1/2","1/2,mix(2,1,2)"),("100 200 300","100,200,300"),("3 1 1/2 4","3,mix(1,1,2),4"),("1.5 2 1/2, 3","1.5,mix(2,1,2),3")] { same("粘一列「\(text)」",paper(.list,text,paste:true).replacingOccurrences(of:"  ",with:" "),want) }
    for (text,want) in [("10 000/250","40"),("1 234 567/100","12345.67"),("10 500/250","42"),("1 000 000/250","4000"),("1 2/3","5/3"),("2 125/999","2 125/999"),("0.1(6)×10²","50/3"),("0.1(6)×10^2","50/3"),("0.1(6)*10^(-1)","1/60"),("1 234 1/2","1234.5"),("12 345 678 1/2","12345678.5"),("0.5(2)×101","101"),("2.5(3)×1000","7500"),("0.5(2)×10.5","10.5"),("0.5(2)×10","10")] {
        same("粘「\(text)」",number(paper(.plain,text,paste:true)),number(want == "2 125/999" ? "mix(2,125,999)" : want))
    }
    // ×10ˣ 那颗键设成 ×10^ 的，2E$1 的 E 也是一列
    for text in ["=2E$1","=2e$1"] {
        var p = SciPen(tongue:.sheet,text:"",angle:.degree,scientific:false); for c in text { p.type(String(c)) }; p.settle()
        same("×10^ 的键，敲「\(text)」",cell(["E1":"3","B1":p.text]),"6")
    }
    var c = Calculator(); c.cw = true
    for (text,want) in [("10 000/250","40"),("1 234 567/100","12345.67"),("10 500/250","42"),("1 2/3","5/3")] { c.press(.clear); c.paste(text); c.press(.equals); same("主屏粘「\(text)」",c.now?.value.plain ?? "算不出",number(want)) }
    // 一格的数原样交给另一格。先写成十几位再读回来，除以 0 会变成一个很大的数
    same("另一格的 e 减 e 是 0",cell(["A1":"=e","B1":"=1/(A1-(e))"]).contains("不能除以 0") ? "是" : cell(["A1":"=e","B1":"=1/(A1-(e))"]),"是")
    same("隔着一格，大数的零头还在",cell(["A1":"=1E40+1E20","B1":"=A1-1E40"]),cell(["B1":"=1E40+1E20-1E40"]))
    same("很多格相乘",cell(["A1":"2","A2":"3","A3":"5","B1":"=A1A2A3^A1/Sum(A1:A3)"]),"15")
    // 6÷2D1 往右拖一格还是先算 2E1
    same("位移到 E 列不改先后",(try? SciSheet.shift("=6÷2D1",down:0,right:1)) ?? "不成","=6÷2(E1)")
    var sheetForm = SciForm(.sheet); sheetForm.entries = ["A1":"3","B1":"=6÷x"]; sheetForm.focus(1)
    var q0 = sheetForm.pen(.degree); try? sheetForm.refer(to:"A1",with:&q0); same("x 后面引用 A1，先算 x 乘 A1",cell(sheetForm.entries),"0.25")
    for paste in [true,false] {
        var p = pen(.sheet,"=2"); p.place(.init(at:1)); if paste { p.paste("A1") } else { p.refer("A1") }
        same("2 前面\(paste ? "粘" : "引用") A1",cell(["A1":"3","B1":p.text]),"6"); p.undo(); same("撤一次就回去",p.text,"=2")
    }
    p = pen(.plain,"123"); p.paste(String(repeating:"7",count:161),over:true); same("放不下的，原来的留着",p.text,"123"); same("放不下要说一声",p.say == nil ? "没说" : "说了","说了")
    // 只列 f(x) 的时候，g 的预计值也跟着那一行排
    var tableForm = SciForm(.table); tableForm.choose(tableForm.layout.choices.firstIndex { $0.id == "series" } ?? 0,1)
    tableForm.choose(tableForm.layout.choices.firstIndex { $0.id == "verify" } ?? 0,1)
    if let i = tableForm.layout.choices.firstIndex(where:{ $0.id == "columns" }) {
        tableForm.entries["tableX"] = "3,1,2"; tableForm.entries["verifyF"] = "9,1,4"; tableForm.entries["verifyG"] = "30,10,20"
        let only = tableForm.layout.choices[i].items.firstIndex { $0.contains("f") && !$0.contains("g") } ?? 1
        tableForm.choose(i,only); try? tableForm.openGrid()
        same("g 收起来了",tableForm.dataColumns.contains { $0.id == "verifyG" } ? "没收" : "收了","收了")
        try? tableForm.sortColumn(descending:false,env:env); tableForm.closeGrid()
        same("排完 g 跟着各自的 x",(tableForm.entries["tableX"] ?? "")+"|"+(tableForm.entries["verifyG"] ?? ""),"1,2,3|10,20,30")
    } else { note("函数表没有「列哪几个」，这一条没查到") }

    // 敲了一半就去点别处：敲的字先落下，点的那一处跟着往后挪
    p = pen(.plain,"123"); p.place(.init(path:[],at:1)); for c in "pi" { p.type(String(c)) }; p.place(.init(path:[],at:3)); p.press(.digit(9)); same("点别处，敲好的留着",p.text,"1π293")
    p = pen(.complex(check:false),"12"); p.place(.init(path:[],at:0)); for c in "co" { p.type(String(c)) }; p.place(.init(path:[],at:2)); p.press(.digit(9)); same("敲了一半的也留着",p.text,"co129")

    // 表单这一头：换进制、换工具另起一支笔；撤消把旁边的预计值也带回来
    var g = SciForm(.base), q = g.pen(.degree); g.write(with:&q) { p,_ in p.type("12") }
    g.choose(0,1); g.focus(0); g.replace = false; q = g.pen(.degree,after:q); g.write(with:&q) { p,_ in p.press(.variable("A")) }
    same("换到十六进制，A 是数位",g.content(g.fields[0]).hasSuffix("A") ? "是" : g.content(g.fields[0]),"是")
    g = SciForm(.integral); g.focus(0); q = g.pen(.degree); g.write(with:&q) { p,_ in p.type("x") }; g.write(with:&q) { p,_ in p.type("+1") }
    var h = SciForm(.sigma); h.focus(0); h.insert(g.content(g.fields[0])); same("换了工具不接着撤",String(h.pen(.degree,after:q).canUndo),"false")
    g = SciForm(.table); g.choose(1,1); g.choose(2,1)
    if let x = g.fields.firstIndex(where:{ $0.id == "tableX" }) {
        g.entries["tableX"] = "1,2,3"; g.entries["verifyF"] = "1,4,9"; g.focus(x); q = g.pen(.degree)
        g.write(with:&q,cleared:true) { p,_ in p.clear() }; same("清掉 x，预计值也清",g.entries["verifyF"] ?? "空","空")
        g.write(with:&q) { p,_ in p.undo() }; same("撤回来，预计值也回来",(g.entries["tableX"] ?? "")+" "+(g.entries["verifyF"] ?? "空"),"1,2,3 1,4,9")
    } else { note("没有逐项的 x") }

    // 键盘上没有的记号：每个工具、每一格的都按得进去，再读回来还是它
    for tool in SciTool.allCases {
        var base = SciForm(tool), forms = [base]
        for (i,c) in base.layout.choices.enumerated() { for v in 1..<max(2,c.items.count) where c.items.indices.contains(v) { var f = SciForm(tool); f.choose(i,v); forms.append(f) } }
        if tool == .complex { base.choose(0,1); forms.append(base) }
        for f in forms { for n in f.fields.indices {
            var g = f; g.focus(n)
            for mark in g.marks {
                var p = SciPen(field:"",tongue:g.tongue,text:"",angle:.degree)
                for k in mark.keys {
                    if let why = p.refusal(k) { note("\(tool.rawValue) \(mark.text)：\(why)") }
                    p.press(k)
                }
                let again = CalcRow.reading(p.text,g.tongue,angle:.degree)
                note(!p.text.isEmpty && p.say == nil && again.fieldText == p.text ? nil : "\(tool.rawValue) 的 \(mark.text) 写成了「\(p.text)」，再读是「\(again.fieldText)」")
            }
        } }
    }
}
