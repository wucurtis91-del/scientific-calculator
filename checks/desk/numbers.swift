import Foundation

extension KeyProof {
    /// 一列数、E、照写的数、没露出来的预计值：怎么粘、怎么敲、怎么存，都是同一个数
    static func numbers() throws {
        let env = SciEnvironment()
        func same<T: Equatable>(_ name: String,_ got: T,_ want: T) throws { try test(name+(got == want ? "" : " 得 \(got)，应 \(want)"),got == want) }
    // 一列数
    let columns: [(String,[Double])] = [("1 1/2 2 1/2",[1.5,2.5]),("1 1/2 -2 1/2",[1.5,-2.5]),("1 1/2 −2 1/2",[1.5,-2.5]),("1 1/2 - 2 1/2",[-1]),("0.1(6)×10^2 2",[50.0/3,2]),("0.1(6)×10² 2",[50.0/3,2]),("0.1(6)×10^2,2",[50.0/3,2]),("0.1(6) 0.2(5)",[1.0/6,23.0/90]),
                    ("0.1(6) -0.2(5)",[1.0/6,-23.0/90]),("0.1(6) 2 1/2",[1.0/6,2.5]),("3 0.1(6) 4",[3,1.0/6,4]),("1 + 0.5(2)",[2]),("1 - 0.5(2) 3",[0,3]),("2.5 0.5(2) 3",[2.5,47.0/90,3]),("0.1(6)×10² sin(30)",[50.0/3,0.5]),("0.5(2)×101",[101]),("0.5(2) × 101",[101]),("2.5(3)×1000",[7500]),("0.1(6)×10^12 3",[1.0/6*1e12,3]),("0.1(6)",[1.0/6]),("1 -2 3",[1,-2,3]),("10² 3",[100,3]),("1/2 3/4",[0.5,0.75])]
    for (s,want) in columns {
        for how in ["粘","敲"] { if how == "敲", s.contains("(") || s.contains("/") || s.contains("²") { continue }
            restart(); form(.stats); if how == "粘" { d.write(pasted:s) } else { for c in s { d.write(typed:String(c)) } }; d.settle()
            let xs = SciData.split(d.writing.text).map { (try? env.value($0).d) ?? .nan }
            try same("\(how) \(s) → \(d.writing.text)",xs.count == want.count && zip(xs,want).allSatisfy { abs($0-$1) <= abs($1)*1e-8 },true) }
    }
    // E：一列还是乘十的几次方
    func sheet(_ cells: [String:String]) -> CalcDesk { restart(); d.change(.degree); form(.sheet); d.panel.form.entries = cells; d.panel.form.focus(1); d.pen = d.writing; return d }
    func b1(_ d: CalcDesk) -> String { d.settle(); return (try? SciSheet(d.panel.form.entries,env).values()["B1"]?.plain) ?? "—"+(d.panel.form.entries["B1"] ?? "") }
    for key in [true,false] {
        let texts: [(String,String)] = [("=A1E1","15"),("=a1e1","15"),("=$A$1E1","15"),("=2E3","2000"),("=2e3","2000"),("=A1+2E3","2003"),("=A1E$1","15"),("=A1E1E1","75"),("=2E$1","10"),("=2e$1","10"),("=A1E-2","0.03"),("=a1e-2","0.03"),("=A1E−2","0.03"),("=A1E+2","300"),("=√A1E-2","0.1732050808"),("=2^A1E-1","1.231144413"),("=√A1e-2","0.1732050808"),("=A1E–2","0.03"),("=A1e—2","0.03"),("=2E–2","0.02"),("=A1E-(2)","0.03"),("=A1E-(2+1)","0.003"),("=A1E+$A$1","3000"),("=A1E-$A$1","0.003"),("=1/A1E-2","33.33333333"),("=(A1E-2)","0.03"),("=2E-3","0.002"),("=E1-2","3"),("=2E1-3","17"),("=A1E1-3","12")]
        for (text,want) in texts {
            for how in ["粘","敲"] { let d = sheet(["A1":"3","E1":"5"]); d.c.scientificKey = key
                if how == "粘" { d.write(pasted:text) } else { for c in text { d.write(typed:String(c)) } }; try same("\(how) \(text) \(key)",b1(d),want) } }
        // 正负号敲错了退掉，还是 E 那一列
        for (head,backs,tail,want) in [("=A1E-",1,"1","15"),("=A1E+",1,"1","15"),("=A1E-1",2,"1","15"),("=A1E-",1,"-2","0.03"),("=√A1E-",1,"1","8.660254038"),("=A1E-12",1,"","0.3")] {
            let d = sheet(["A1":"3","E1":"5"]); d.c.scientificKey = key
            for c in head { d.write(typed:String(c)) }; for _ in 0..<backs { d.write(.back) }; for c in tail { d.write(typed:String(c)) }
            try same("\(head) 退 \(backs) 格 \(tail) \(key)",b1(d),want)
        }
        // 自己按 ×10ˣ 那颗键
        for (before,after,want) in [("=2","3","2000"),("=A1","2","300"),("=A1","-2","0.03"),("=2","-3","0.002")] {
            let d = sheet(["A1":"3","E1":"5"]); d.c.scientificKey = key; for c in before { d.write(typed:String(c)) }; d.write(.scientific); for c in after { d.write(typed:String(c)) }
            try same("按键 \(before)×10ˣ\(after) \(key) 存成 \(d.writing.text)",b1(d),want)
            let text = d.panel.form.entries["B1"]!; d.panel.form.focus(5); d.pick(1); d.pen = d.writing; d.write(.right); d.settle(); try same("再点开还一样 \(text)",b1(d),want)
        }
    }
    let k = sheet(["A1":"3"]); k.c.scientificKey = false; k.write(typed:"="); k.write(.digit(2)); k.write(.scientific); for c in "$A$1" { k.write(typed:String(c)) }; try same("×10^ 里写 $A$1 "+k.writing.text,b1(k),"2000")
    // 照写的数，超过十位的不算照写
    for (s,want) in [("12.34",true),("0.99999999999",false),("12345678909",false),("12345678900",true),("0.0000000001234567891",true),("1234567891",true),("-0.5",true),("0",true),("0.0",true),("1/2",false)] { try same("照写 "+s,SciSheetTools.literal(s),want) }
    let w = sheet([:]); w.panel.form.focus(0); w.pen = w.writing; for c in "0.99999999999" { w.write(typed:String(c)) }; w.enter(); w.pick(1); w.write(typed:"="); w.write(typed:"A"); w.write(typed:"1"); w.write(typed:"-"); w.write(typed:"1"); w.settle(); try w.panel.form.refreshSheet(env:env)
    try same("十一位的小数：存下的跟算的一样",w.panel.form.entries["A1"],"1"); try same("B1",w.panel.form.shownValue("B1")?.plain,"0")
    // 自动重算还没跟上：当场算新，露着的和存的是同一个
    let p = sheet(["A1":"2","B1":"=A1+1","C1":"=Ran#"]); try p.panel.form.refreshSheet(env:env); p.pick(0); p.write(.clear); p.write(.digit(7)); p.enter()
    p.storeCell(at:1,in:"D"); try same("还没重算就存 B1",p.c.memory.values["D"]?.plain,"8"); try same("露着的也是",p.panel.form.shownValue("B1")?.plain,"8")
    p.storeCell(at:2,in:"F"); try same("随机数，存的和露着的是同一个",p.c.memory.values["F"]?.d,p.panel.form.shownValue("C1")?.d); try same("没存的不动",p.panel.form.sheetTools.current(p.panel.form.entries,env),false)
    p.storeCell(at:0,in:"C"); try same("刚改的那一格",p.c.memory.values["C"]?.plain,"7")
    // 没露出来的预计值
    func table(_ x: String,_ f: String,_ g: String,_ show: Int = 1) throws -> CalcDesk {
        restart(); form(.table); for (id,v) in [("series",1),("verify",1),("columns",show)] { d.panel.form.choose(d.panel.form.layout.choices.firstIndex { $0.id == id }!,v) }
        d.panel.form.entries["tableX"] = x; d.panel.form.entries["verifyF"] = f; d.panel.form.entries["verifyG"] = g; try d.panel.form.openGrid(); d.pen = d.writing; return d }
    func shut(_ d: CalcDesk) -> [String] { d.settle(); d.panel.form.closeGrid(); return ["tableX","verifyF","verifyG"].map { d.panel.form.entries[$0] ?? "" } }
    var t = try table("3,1","9,1","30,10,20"); t.pick(2); t.write(.digit(1)); t.enter(); t.write(.digit(1)); t.write(.digit(2)); try same("添一行填 x，配上原来写好的",shut(t),["3,1,12","9,1,","30,10,20"])
    t = try table("3,1","9,1","30,10,20"); t.pick(2); t.write(.digit(1)); t.enter(); t.write(.digit(2)); t.enter(); t.write(.up); t.write(.digit(5)); try same("配上以后再改 x 就清",shut(t),["3,1,5","9,1,","30,10,"])
    t = try table("3,1","9,1","30,10,20"); try t.panel.form.insertRow(atEnd:true); t.panel.form.removeRow(); try same("加一行又删掉",shut(t),["3,1","9,1","30,10,20"])
    t = try table("3,1","9,1","30,10,20"); t.panel.form.clearGuesses(); try same("清除预计值，一个不留",shut(t),["3,1","",""])
    t = try table("3,1","9,1","30,10,20"); try t.panel.form.insertRow(atEnd:false); try same("插一行",shut(t),["0,3,1",",9,1",",30,10,20"])
    t = try table("3,1","9,1","30,10,20"); t.panel.form.removeRow(); try same("删第一行",shut(t),["1","1","10,20"])
    t = try table("3,1","9,1","30,10,20"); t.pick(0); t.write(.clear); t.write(.digit(4)); try same("改第一个 x",shut(t),["4,1",",1",",10,20"])
    let many = Array(repeating:"3",count:45).joined(separator:",")
    t = try table("3,1","9,1",many); try same("推出表外的不让插",(try? t.panel.form.insertRow(atEnd:false)) == nil,true); try same("原样",shut(t),["3,1","9,1",many])
    t.panel.form.choose(t.panel.form.layout.choices.firstIndex { $0.id == "columns" }!,2); try same("还打得开",(try? t.panel.form.openGrid()) != nil,true)
    }
    /// 搬到独立计算器以后，两边审查又找到的
    static func review() async throws {
        restart(); d.change(.degree)
        func fresh() { restart(); form(.table); for (id,v) in [("series",1),("verify",1),("columns",1)] { if let i = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(i,v) } } }
        func near(_ a: Double?,_ b: Double) -> Bool { a.map { abs($0-b) <= 1e-9*max(1,abs(b)) } ?? false }
        func keys(_ list: CalcKey...) { for k in list { d.perform(.key(k)) } }
        for (text,want) in [("0.(3)×10²+1",103.0/3),("0.(3)·10²",100.0/3),("0.1(6)×10^2+1",53.0/3),("0.1(6)x10²−1",47.0/3),("0.5(2)×101",101),("0.5(2)+1",2),("2.5(3)×1000",7500)] {
            for tool: SciTool? in [nil,.polynomial] {
                restart(); if let tool { form(tool); d.write(pasted:text) } else { d.paste(text) }
                let got = tool == nil ? { d.press(.equals); return d.c.now?.value.d }() : try? SciEnvironment().value(d.writing.text).d
                try test("粘贴 \(text) 到\(tool?.rawValue ?? "算式")，得 \(got ?? .nan)",near(got,want))
            }
        }
        for (text,want) in [("0.(3) x 10^2",100.0/3),("6.02x10^23",6.02e23),("6.02 X 10⁻³",0.00602),("18/(6.02x10²³)",18/6.02e23),("6.02 x (10^23)",6.02e23),("4πx10^-7",4e-7 * .pi)] as [(String,Double)] {
            for tool in [SciTool.table,.complex,.stats] { restart(); form(tool); d.write(pasted:text); let got = try? SciEnvironment().value(d.writing.text).d; try test("粘贴 \(text) 到\(tool.rawValue)，得 \(got ?? .nan)",near(got,want)) }
        }
        restart(); form(.define); d.write(pasted:"2x(1+x)"); let own = try SciEnvironment().function(d.writing.text).value(3).d; try test("函数里的 x 还是自变量",near(own,24))
        restart(); form(.matrix); d.write(typed:"2"); d.write(typed:"e"); d.storeCell(at:0,in:"B"); try test("2e 敲完就存",near(d.c.memory.values["B"]?.d,2*exp(1)))
        // 变量后面紧跟函数，不加乘号，跟主屏算出来一样
        var env = SciEnvironment(); for (i,n) in CalcMemory.names.enumerated() { env.memory.values[n] = try .scalar(Double(i+2)) }
        for name in ["A","B","C","D","E","F","x","y","z"] {
            for (call,want) in [("log(2,8)",3),("log(100)",2),("ln(1)",0),("sin(30)",0.5),("cos(60)",0.5),("sqrt(9)",3),("root(3,8)",2),("cbrt(8)",2),("abs(−4)",4),("mix(1,1,2)",1.5),("rep(0.,3)",1.0/3),("gcd(4,6)",2),("exp(0)",1),("(1+2)",3)] as [(String,Double)] {
                var c = Calculator(); c.cw = true; c.holding = true; c.tongue = .matrix; c.press(.variable(name)); c.insert(try Calculator.parse(call,angle:.degree))
                let text = c.line.row.fieldText, v = env.memory.read(name).d*want
                let got = try? SciLinearTerm.evaluate(text,env:env) { _ in throw CalcWoe(say:"没有矩阵") }
                if case .scalar(let r)? = got { try test("\(text) 得 \(r.d)，应 \(v)",near(r.d,v)) } else { try test("\(text) 算不出来",false) }
            }
        }
        // 先存刚改的那一格，再存用到它的一格：补算一格不等于整张算过。改回原来的字也一样
        func sheet(_ cells: [String:String]) throws { restart(); form(.sheet); d.panel.form.entries = cells; d.panel.form.focus(0); d.pen = d.writing; try d.panel.form.refreshSheet(env:.init(angle:.degree,memory:d.c.memory,ans:d.c.ans)) }
        try sheet(["A1":"2","B1":"=A1+1"]); d.write(.clear); keys(.digit(7)); d.enter(); d.storeCell(at:0,in:"x"); d.storeCell(at:1,in:"y")
        try test("先存 A1 再存 B1，得 \(d.c.memory.values["y"]?.plain ?? "空")",d.c.memory.values["y"]?.d == 8)
        d.pick(0); d.write(.clear); keys(.digit(2)); d.enter(); d.storeCell(at:1,in:"z"); try test("改回 2 再存 B1，得 \(d.c.memory.values["z"]?.plain ?? "空")",d.c.memory.values["z"]?.d == 3)
        // 三位一分的逗号去掉，函数自己那一对括号里的留着
        for (text,want) in [("ｌｏｇ(2,128)+log(2,8)",10),("Σ(1,1,100)+log(2,8)",103),("∑(x,1,100)",5050),("Π(1,1,100)+1,234",1235),("∫(1,100,350)",250),("root(3,125)×1,000",5000),("lcm(150,100)+1，000",1300),("Pol(300,400)",500),("log"+String(repeating:" ",count:20)+"(2,128)",7),("2x0.(3)",2.0/3),("3x1 2/3",5),("2 x 0.1(6)×10^1",12),("1 + 0.(3)",4.0/3)] as [(String,Double)] {
            restart(); d.change(.degree); d.paste(text); d.press(.equals); for _ in 0..<100 where d.busy { try await Task.sleep(for:.milliseconds(20)) }
            try test("主屏粘贴 \(text)，得 \(d.c.now?.value.d ?? .nan)，应 \(want)",near(d.c.now?.value.d,want))
        }
        for tool: SciTool? in [nil,.matrix,.polynomial] {
            for (text,want) in [("Blog(2,128)",14),("Bgcd(100,250)",100),("1,234+1",1235),("1,234+Blog(2,8)",1240),("Blog(2,(1,024))",20),("log(2,1024)+sin(1,234−1,204)",10.5),("1,234,567",1234567),("1,234−gcd(1000,250)×1,000",-248766)] as [(String,Double)] {
                restart(); d.change(.degree); if let tool { form(tool) }; d.c.memory.values["B"] = try .scalar(2.0); if tool == nil { d.paste(text) } else { d.write(pasted:text) }
                let got: Double? = if tool == nil { { d.press(.equals); return d.c.now?.value.d }() } else { try? SciEnvironment(angle:.degree,memory:d.c.memory,ans:nil).value(d.writing.text).d }
                try test("粘贴 \(text) 到\(tool?.rawValue ?? "算式")，得 \(got ?? .nan)",near(got,want))
            }
        }
        for (text,want) in [("0.(3) sin(30)",[1.0/3,0.5]),("0.(3) e",[1.0/3,exp(1)]),("2² 0.1(6) −0.(6)",[4,1.0/6,-2.0/3]),("1 + 0.5(2)",[2]),("1 + 0.(3)",[4.0/3]),("0.(3)+1 2",[4.0/3,2]),("1"+String(repeating:" ",count:21)+"0.1(6)",[1,1.0/6]),("1"+String(repeating:" ",count:100)+"0.1(6)",[1,1.0/6]),("1,234 log(2,128)",[1,234,7])] as [(String,[Double])] {
            restart(); d.change(.degree); form(.stats); d.write(pasted:text); let items = SciData.split(d.writing.text), got = items.compactMap { try? SciEnvironment().value($0).d }
            try test("一列数粘贴 \(text)，得 \(got)",got.count == want.count && items.count == want.count && zip(got,want).allSatisfy { near($0,$1) })
        }
        // 改写着的时候换 E 的读法，不多盖一个
        for (old,typed,want) in [("A1+45","E-2","=(A1×10^(−2))45"),("A1+45","E$1","=A1(E$1)"),("2+456","E$1","=2(E$16)")] {
            restart(); form(.sheet); let was = d.prefs.io; d.prefs.io = .line; d.write(typed:"="); for ch in old { d.write(typed:String(ch)) }; d.settle(); for _ in old.drop(while:{ $0 != "+" }) { keys(.left) }; d.perform(.insert)
            for ch in typed { d.write(typed:String(ch)) }; d.settle(); try test("改写着敲 \(typed)，每一下只盖一个，得 \(d.writing.text)",d.writing.text == want); d.prefs.io = was
        }
        // 单独一个 e，也存得了
        for tool in [SciTool.matrix,.polynomial,.sheet,.stats] {
            restart(); form(tool); if tool == .sheet { d.write(typed:"=") }; let empty = d.canStore(d.panel.form.selected); d.write(typed:"e"); let can = d.canStore(d.panel.form.selected); d.storeCell(at:d.panel.form.selected,in:"B")
            try test("\(tool.rawValue)里单独一个 e，存得了",can && (tool == .sheet || !empty) && near(d.c.memory.values["B"]?.d,exp(1)))
        }
        // 次方、根号、十的几次方里接着写表格的函数，括号跟着它
        for (text,want) in [("=2^Sum(A1:A2)",32),("=√Sum(A1:A2)+1",1+sqrt(5)),("=A1E-Sum(A1:A2)",0.00003),("=A1^A2E-Max(A1:A2)",pow(3,0.002)),("=2^Mean(A1:A2)*2",pow(2,3.5)),("=2^3(2)",16)] {
            for how in ["粘","敲"] { try sheet(["A1":"3","A2":"2"]); d.pick(2); if how == "粘" { d.write(pasted:text) } else { for ch in text { d.write(typed:String(ch)) } }; d.settle()
                let at = d.panel.form.active?.id ?? "", got = try? SciSheet(d.panel.form.entries,.init()).values(only:[at])[at]; try test("\(how) \(text) 得 \(got?.plain ?? d.writing.text)，应 \(want)",near(got?.d,want)) }
        }
        // E 是不是刚敲的，照整行认：退格以后又写了别的不算，退格、撤消回到刚敲完的样子还算
        for key in [true,false] {
            func write(_ steps: [String]) { for s in steps { switch s { case "⌫": d.write(.back); case "↶": d.undoWriting(); case "屏7": d.perform(.key(.digit(7))); case "屏×10ˣ": d.write(.scientific); case "AC": d.write(.clear); case "←": d.write(.left); case "→": d.write(.right); case "变量E": d.perform(.load("E")); case "目录10ˣ": d.write(.call(.ten)); default: for ch in s { d.write(typed:String(ch)) } } } }
            var cases: [([String],Double)] = []
            cases += [(["=A1E","⌫","屏7","-2"],7),(["=A1E1","⌫","-2"],0.03),(["=A1E-","↶","+2"],300),(["=A1E7","⌫","⌫","变量E","-2"],13),(["=A1E","-","⌫","⌫","变量E","-2"],13),(["=A1E","屏7","⌫","-2"],0.03),(["=A1EE","⌫","-2"],0.03),(["=A1EE","↶","-2"],0.03)]
            cases += [(["=A1E+","⌫","↶","⌫","1"],15),(["=A1E-A1E-","⌫","⌫","⌫","⌫","⌫","1"],15),(["=A1E","←","→","-2"],0.03),(["=A1E-","s","⌫","⌫","1"],15)]
            // 点进来的 E 又退掉、撤消了，就当没点过：前面敲过的 E 照旧认
            cases += [(["=A1E","变量E","⌫","-2"],0.03),(["=A1E","变量E","↶","-2"],0.03),(["=A1E-","变量E","⌫","⌫","1"],15),(["=A1E+","变量E","⌫","⌫","1"],15),(["=2E","变量E","⌫","$1"],10),(["=A1E","←","←","变量E","⌫","→","→","-2"],0.03)]
            cases += [(["=A1E","←","变量E","⌫","→","-2"],0.03),(["=A1E","←","变量E","↶","→","-2"],0.03),(["=A1E","←","变量E","1","⌫","⌫","→","-2"],0.03)]
            // 改过又撤消、光标右边还有东西、敲了一半的字，都不影响前面敲过的 E
            cases += [(["=A1E","⌫","变量E","⌫","E","↶","↶","-2"],0.03),(["=A1E","⌫","变量E","AC","=A1E","↶","↶","-2"],0.03),(["=C1E1+A1","变量E","1+","变量E","⌫","⌫","⌫","⌫","E1+E","⌫","⌫","⌫","-2"],10.03),(["=A1E1+2E","↶","↶","$1"],25)]
            cases += [(["=A1E","←","e","-","↶","→","-2"],0.03),(["=2+A1E","←","←","←","←","e","3","↶","→","→","→","→","-2"],2.03),(["=A1E+1","←","变量E","→","⌫","⌫","⌫","-2"],0.03),(["=A1E-1","←","变量E","→","⌫","⌫","⌫","1"],15),(["=A1E","←","←","←","Cos","变量E","⌫","⌫","→","→","→","-2"],0.03)]
            // 目录里的 10ˣ 插错了，退掉、撤消：原来敲的那个 E 还认得。插在空着的指数里、后面另写的，也一样
            cases += [(["=A1E","目录10ˣ","⌫","-2"],0.03),(["=A1E","⌫","目录10ˣ","⌫","↶","↶","↶","-2"],0.03),(["=A1E","⌫","目录10ˣ","↶","↶","-2"],0.03),(["=2E","⌫","目录10ˣ","$A$1"],2000),(["=A1E+","目录10ˣ","⌫","⌫","1"],15),(["=A1E-","目录10ˣ","1","⌫","⌫","⌫","1"],15),(["=2E1","⌫","⌫","目录10ˣ","⌫","$A$1"],6)]
            if key { cases += [(["=A1E","←","←","屏×10ˣ","⌫","→","→","-2"],0.03),(["=A1E-","←","←","←","屏×10ˣ","⌫","→","→","→","⌫","1"],15)] }
            else { cases += [(["=A1E","←","←","屏×10ˣ","⌫","⌫","→","→","-2"],0.03),(["=2E","⌫","屏×10ˣ","$A$1"],2000),(["=2E3","⌫","⌫","屏×10ˣ","$A$1"],2000)] }
            for (steps,want) in cases {
                restart(); form(.sheet); d.c.scientificKey = key; d.c.memory.store(try CalcValue.scalar(5.0),in:"E"); d.panel.form.entries = ["A1":"3","C1":"2","A17":"9","E1":"5"]; d.pick(1); write(steps); d.settle()
                let got = try? SciSheet(d.panel.form.entries,.init(angle:.degree,memory:d.c.memory,ans:nil)).values(only:["B1"])["B1"]; try test("\(steps) \(key) 得 \(d.panel.form.entries["B1"] ?? "空")，应 \(want)",near(got?.d,want))
            }
        }
        // 次方里又敲了一列 E，正负号退掉以后，跟一口气敲下来的一样
        for key in [true,false] {
            func typed(_ text: String) -> String { restart(); form(.sheet); d.c.scientificKey = key; d.pick(1); for ch in text { if ch == "⌫" { d.write(.back) } else { d.write(typed:String(ch)) } }; d.settle(); return d.writing.text }
            for (text,plain) in [("=A1E-A1E-⌫1","=A1E-A1E1"),("=A1E+A1E+⌫⌫1","=A1E+A1E⌫1"),("=A1E-A1E-⌫⌫⌫⌫1","=A1E-1"),("=A1EE⌫1","=A1E1"),("=A1E-⌫⌫e-⌫1","=A1e-⌫1")] { let got = typed(text), want = typed(plain); try test("\(text) \(key) 得 \(got)，应 \(want)",got == want) }
        }
        // 清掉重来，自己按 ×10ˣ 再退格：不能把清掉的那一列 E 找回来
        restart(); form(.sheet); d.c.scientificKey = true; d.panel.form.entries = ["A1":"3","A11":"9","E1":"5"]; d.pick(1); for ch in "=A1E+" { d.write(typed:String(ch)) }; d.write(.clear); for ch in "=A1" { d.write(typed:String(ch)) }; d.write(.scientific); d.write(.back); d.write(typed:"1")
        try test("清掉以后自己按 ×10ˣ 再退格，得 \(d.writing.text)",d.writing.text == "=A11")
        d.write(.clear); for ch in "=A1E-" { d.write(typed:String(ch)) }; d.write(.clear); for ch in "=A1" { d.write(typed:String(ch)) }; d.write(.scientific); d.write(typed:"-"); d.write(.back); d.write(typed:"1"); d.settle()
        try test("清掉以后自己按 ×10ˣ、负号，再退格，得 \(d.writing.text)",near(try? SciSheet(d.panel.form.entries,.init(angle:.degree,memory:d.c.memory,ans:nil)).values()["B1"]?.d,30))
        // E 后面的正负号变成的十的几次方删掉了，再从目录里插一个 10ˣ：退掉的是这个 10ˣ，不翻出原来那一列 E
        for key in [true,false] { for sign in ["+","-"] { for after in ["","2"] {
            func line(_ keys: [CalcKey]) -> String { restart(); form(.sheet); d.c.scientificKey = key; d.pick(1); for ch in "=A1E"+sign { d.write(typed:String(ch)) }; for k in keys { d.write(k) }; for ch in after { d.write(typed:String(ch)) }; d.settle(); return d.writing.text }
            let got = line([.right,.back,.call(.ten),.back]), want = line([.right,.back]); try test("=A1E\(sign) \(key)，删掉再插 10ˣ、退掉，接着敲「\(after)」得 \(got)，应 \(want)",got == want && !got.contains("E"))
        } } }
        d.c.scientificKey = true
        // 函数里 x( 后面还有别的，x 是自变量；括号里只有十的几次方，x 是乘号
        for (text,at,want) in [("2x(10²−x²)",3.0,546.0),("2x(10^2+1)",3,606),("6.02x(10^2)",3,602),("6.02x(10²)",3,602),("6.02x10^2x",3,1806),("2 x 10^(2+1)",3,2000),("2x10^((2)+1)",3,2000),("2 x (10^(2+1))",3,2000),("2x(10^((2)+1))",3,2000),("2x(10^(((2)+1)))",3,2000),("2x(10^((((2)+1))))",3,2000),("2x(10^((2)+1)+1)",3,6006)] {
            restart(); form(.define); d.write(pasted:text); let got = try? SciEnvironment().function(d.writing.text).value(at).d; try test("函数里粘贴 \(text)，得 \(got ?? .nan)，应 \(want)",near(got,want))
        }
        restart(); d.paste("π(1,000−900)²"); d.press(.equals); try test("π 后面的括号里，三位一分的逗号去掉",near(d.c.now?.value.d,10000*Double.pi))
        // 同一个数再存一遍，露着的随机数不换
        restart(); form(.sheet); d.panel.form.entries = ["A1":"2","B1":"=Ran#","C1":"=B1"]; d.pick(0); d.storeCell(at:0,in:"x")
        try d.panel.form.refreshSheet(env:.init(angle:d.c.angle,memory:d.c.memory,ans:d.c.ans)); let shown = d.panel.form.shownValue("B1")!.d; d.pick(0); d.storeCell(at:0,in:"x"); d.storeCell(at:1,in:"y")
        try test("重复存 A1 以后，B1 还是露着的那个",d.c.memory.values["y"]?.d == shown && d.panel.form.shownValue("B1")?.d == shown)
        // 用「上行 x ＋ 步长」填空着的 x，跟自己敲进去一样
        for (x,want) in [("3,1",["3,1,2","9,1,4","30,10,20"]),("3,1,7",["3,1,2","9,1,","30,10,"])] {
            restart(); form(.table); for (id,v) in [("series",1),("verify",1),("columns",3)] { if let i = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(i,v) } }
            d.panel.form.entries["tableX"] = x; d.panel.form.entries["verifyF"] = "9,1,4"; d.panel.form.entries["verifyG"] = "30,10,20"
            try d.panel.form.openGrid(); d.pick(2*d.panel.form.grid!.columns.count); try d.panel.form.stepTable(negative:false,env:.init()); d.panel.form.closeGrid()
            let now = ["tableX","verifyF","verifyG"].map { d.panel.form.entries[$0] ?? "" }; try test("上行加步长，x 原来是 \(x)，现在是 \(now)",now == want)
        }
        // 每种算式里都一样：ABsin 不能读成 abs，DEtan 不能读成 det
        for tongue in [CalcTongue.plain,.complex(check:false),.matrix,.vector,.statistic,.list] {
            for (call,want) in [("ABsin(30)",3),("ABsqrt(9)",18),("DEtan(45)",30),("xABsinh(0)",0),("CAbs(−2)",8),("ABS(−2)",2),("abs(−2)",2),("ABln(1)",0),("CDcos(60)",10)] as [(String,Double)] {
                let row = CalcRow.reading(call,tongue,angle:.degree), text = row.fieldText
                let got: Double? = switch tongue {
                case .complex: (try? SciComplex.evaluate(text,env:env))?.re
                case .matrix,.vector: if case .scalar(let r)? = try? SciLinearTerm.evaluate(text,env:env,read:{ _ in throw CalcWoe(say:"") }) { r.d } else { nil }
                default: (try? env.value(text))?.d
                }
                try test("\(tongue) 里 \(call) 写成 \(text)，得 \(got ?? .nan)，应 \(want)",near(got,want))
            }
        }
        for (name,want) in [("x",16),("y",18),("F",14)] as [(String,Double)] {
            restart(); for (n,v) in env.memory.values { d.c.memory.values[n] = v }; form(.sheet); say("="); d.perform(.load(name)); say("2")
            let got = try? SciSheet(d.panel.form.entries,.init(angle:.degree,memory:d.c.memory,ans:nil)).values()["A1"]?.d
            try test("表格里 \(name)2 存成 \(d.panel.form.entries["A1"] ?? "空")，得 \(got ?? .nan)",near(got,want))
        }
        for (text,want) in [("Blog(2,8)",9),("ABlog(2,8)",18),("xabs(−4)",32)] as [(String,Double)] {
            if case .scalar(let r)? = try? SciLinearTerm.evaluate(text,env:env,read:{ _ in throw CalcWoe(say:"") }) { try test("\(text) 得 \(r.d)",near(r.d,want)) } else { try test("\(text) 算不出来",false) }
        }
        // 先把 B1 存进 x，自动重算还没跟上就存用到 x 的 A1：存新的，露着的也换成新的
        restart(); form(.sheet); d.c.memory.values["x"] = try .scalar(1.0); d.panel.form.entries = ["A1":"=x+1","B1":"7","C1":"=Ran#"]; d.panel.form.focus(5); d.pen = d.writing; try d.panel.form.refreshSheet(env:.init(angle:.degree,memory:d.c.memory,ans:d.c.ans))
        let roll = d.panel.form.shownValue("C1")!.d; d.storeCell(at:2,in:"C"); try test("什么都没改，随机数存露着的那个",d.c.memory.values["C"]?.d == roll)
        try d.panel.form.refreshSheet(env:.init(angle:.degree,memory:d.c.memory,ans:d.c.ans)); d.storeCell(at:1,in:"x"); d.storeCell(at:0,in:"y")
        try test("改了变量马上存，得 \(d.c.memory.values["y"]?.plain ?? "空")",d.c.memory.values["y"]?.d == 8 && d.panel.form.shownValue("A1")?.d == 8)
        // 没粘成的一片，不挡着撤消，也不盖掉上一次的
        restart(); form(.sheet); d.pick(4); d.write(typed:"1"); d.write(typed:"2"); d.pasteFields("3\t4"); let told = d.panel.error != nil
        d.undoWriting(); try test("没粘成，撤消撤的是最后敲的那一下，现在是 \(d.panel.form.entries["E1"] ?? "空")",told && d.panel.form.entries["E1"] == "1")
        restart(); form(.sheet); d.pasteFields("3\t4"); d.undoWriting(); try test("粘成的还能整片撤",(d.panel.form.entries["A1"] ?? "").isEmpty && (d.panel.form.entries["B1"] ?? "").isEmpty)
        // 一行写的，插入键切成一直改写，跟主屏一样
        for linear in [true,false] {
            var io = d.prefs.io; for m in CWIO.allCases where m.linear == linear { io = m; break }
            let was = d.prefs.io; restart(); d.prefs.io = io; say("123"); keys(.left,.left); d.perform(.insert); keys(.digit(9),.digit(8)); let main = d.c.line.row.fieldText
            form(.polynomial); say("123"); keys(.left,.left); d.perform(.insert); let lit = d.inserting; keys(.digit(9),.digit(8))
            try test("\(linear ? "一行写" : "立体写")：插入键以后敲 98，格子里 \(d.writing.text)，主屏 \(main)",lit && d.writing.text == main && (!linear || main == "198"))
            if linear { d.pick(1); try test("换一格还是改写",d.inserting); d.perform(.back); try test("返回先关掉改写",!d.inserting && d.panel.isForm) }
            restart(); d.prefs.io = was
        }
        // iPhone 上也一样：只有一格，OK 就是算；有下一格的照旧走过去
        restart(); form(.complex); say("12"); d.perform(.ok); try await finish(); try test("只有一格，OK 就是算",d.panel.page == .result && d.panel.report.rows.first?.last?.text == "12")
        restart(); form(.polynomial); say("1"); d.perform(.ok); try test("有下一格，OK 走过去",d.panel.isForm && d.panel.form.selected == 1)
        // 按了 SHIFT 再去点别处，下一颗键照平常
        restart(); form(.polynomial); d.perform(.shift); d.pick(1); try test("点了另一格，SHIFT 收起来",!d.panel.shift)
        restart(); say("12"); d.perform(.shift); d.place(CalcSpot(path:[],at:1)); try test("主屏点一下，SHIFT 收起来",!d.panel.shift)
        // 变量表里点进来的 E 就是变量，后面敲减号不当乘十的几次方；自己敲的 A1E−2 才是
        restart(); form(.sheet); d.c.memory.store(try CalcValue.scalar(5.0),in:"E"); say("=2"); d.perform(.load("E")); say("-2")
        let less = try SciSheet(d.panel.form.entries,.init(angle:.degree,memory:d.c.memory,ans:nil)).values()["A1"]?.d
        try test("变量 E 后面敲 −2，是 \(d.writing.text)",near(less,8))
        // 露着的数照哪一份算的：换了单位、小数位、变量，存过一格，都得重算
        restart(); form(.sheet); d.c.memory.values["x"] = try .scalar(1.0); d.panel.form.entries = ["A1":"=x+1","B1":"=A1+1"]
        func ground(_ angle: CalcAngle = .degree,_ change: (inout CalcMemory) -> Void = { _ in }) -> SciEnvironment { var m = d.c.memory; change(&m); return .init(angle:angle,memory:m,ans:d.c.ans) }
        func fits(_ e: SciEnvironment) -> Bool { d.panel.form.sheetTools.current(d.panel.form.entries,e) }
        try d.panel.form.refreshSheet(env:ground()); try test("什么都没动，不重算",fits(ground()))
        try test("换单位、换小数位、换变量，都重算",!fits(ground(.radian)) && !fits(ground { $0.rounding = .places(4) }) && !fits(ground { $0.values["x"] = CalcValue(.zero) }))
        d.panel.form.entries["A1"] = "7"; d.storeCell(at:1,in:"y"); let put = d.c.memory.values["y"]?.d; d.panel.form.entries["A1"] = "=x+1"
        try test("存过一格又改回去，还得重算",put == 8 && !fits(ground()))
        // 清掉 x 又撤回来，接着改的是原来那个 x，预计值一起清；从空着填起来的不清
        for undone in [true,false] {
            fresh(); d.panel.form.entries["tableX"] = "3,1"; d.panel.form.entries["verifyF"] = "9,1"; d.panel.form.entries["verifyG"] = "30,10,20"
            try d.panel.form.openGrid(); d.pick(0); d.pick(0,at:CalcSpot(path:[],at:1)); if undone { d.write(.clear); d.undoWriting() }
            say("4"); d.panel.form.closeGrid(); let now = ["tableX","verifyF","verifyG"].map { d.panel.form.entries[$0] ?? "" }
            try test("撤回来再改 x，现在是 \(now)",now[0].hasPrefix("34") && now[1] == ",1" && now[2] == ",10,20")
        }
        // 整张算过再改变量，也不拿旧的
        restart(); form(.sheet); d.c.memory.values["x"] = try .scalar(1.0); d.panel.form.entries = ["A1":"=x+1","B1":"7"]; d.panel.form.focus(5); d.pen = d.writing; d.run(); try await finish(); d.perform(.back)
        try test("整张算完回来，A1 是 \(d.panel.form.shownValue("A1")?.plain ?? "空")",d.panel.isForm && d.panel.form.shownValue("A1")?.d == 2)
        d.storeCell(at:1,in:"x"); d.storeCell(at:0,in:"y"); try test("整张算过再改 x，得 \(d.c.memory.values["y"]?.plain ?? "空")",d.c.memory.values["y"]?.d == 8)
        restart()
    }
}
