import Foundation

/// 填写页用的是跟普通计算同一副键盘；点哪里，光标落在哪里
extension KeyProof {
    static func form(_ tool: SciTool) { d.go(.form(tool)); d.panel.form = SciForm(tool); d.write(.clear) }
    /// 方程、矩阵、数据列这些填写页，用的是跟普通计算同一副键盘
    static func fields() async throws {
        restart(); let plain = d.layout.rows(flat:false).flatMap { $0 }.map(\.name)
        // 每一个专项、每一格，每一颗键都按一下：不闪退，写进去的字读得回来，不能写的说一句
        for tool in SciTool.allCases {
            form(tool)
            for i in d.panel.form.fields.indices.prefix(12) { for key in d.layout.rows(flat:false).flatMap({ $0 }) { for shifted in [false,true] {
                let action = key.label(shifted).action
                if case .key(let k) = action, k.writes { } else if ![.imaginary,.polar,.equality,.dms].contains(action) { continue }
                if d.panel.page != .form(tool) { d.go(.form(tool)) }
                d.panel.form.focus(i); d.write(.clear); d.perform(action)
                let field = d.panel.form.active, text = field.map(d.panel.form.content) ?? ""
                try test("\(tool.rawValue) 第 \(i+1) 格按 \(key.label(shifted).name)，写了「\(text)」",d.panel.isForm && (!text.isEmpty || d.panel.error != nil) && d.writing.text == text)
            } } }
        }
        try test("键盘没换过",d.layout.rows(flat:false).flatMap { $0 }.map(\.name) == plain)
        // 联立：1/2 x + y = √9，2x − y = 1
        form(.simultaneous)
        try press("1","分数","2","EXE","1","EXE","根号","9","EXE","2","EXE","负号","1","EXE","1","EXE"); try await finish()
        try test("分数、根号当系数",d.panel.report.rows.prefix(2).compactMap { $0.last?.number?.d } == [1.6,2.2])
        d.back(); try test("返回时格子都在",d.panel.isForm && d.panel.form.values.first == "1/2")
        // 矩阵里的 sin
        form(.matrix)
        try press("1","分数","2","EXE","正弦 sin","3","0","EXE","0","EXE","1","EXE","1","EXE","2","EXE","3","EXE","4","EXE"); try await finish()
        try test("矩阵里用三角函数",d.panel.page == .result && d.panel.report.rows.flatMap { $0.compactMap { $0.number?.d } }.prefix(4) == [2,3,3,4])
        // 统计量：t 接在写好的数后面，P( 开一个括号
        form(.stats); d.panel.form.choose(d.panel.form.layout.choices.firstIndex { $0.id == "additional" }!,1)
        func mark(_ t: String) throws { guard let m = d.panel.form.marks.first(where:{ $0.text == t }) else { throw Problem(description:"没有记号 "+t) }; d.write(m) }
        say("1,2,3,4,5,6,7,8,9,10"); d.advance(); say("1,2,1,2,2,2,3,4,2,1"); d.advance(); try press("2"); try mark("t"); try press("EXE"); try await finish()
        func made() -> Double { d.panel.report.rows.first?.last?.number?.d ?? .nan }
        try test("2 的标准化值",abs(made()+1.555612486) < 1e-9)
        d.back(); d.write(.clear); try mark("P("); try press("SHIFT","Ans","右括号","EXE"); try await finish()
        try test("P( 上一次的结果 )",abs(made()-0.05990013396) < 1e-9)
        // 菜单里挑的函数、常数写进正在填的那一格
        form(.polynomial); try press("2","×","目录"); try choose("概率","阶乘")
        try test("从目录选的写进这一格",d.panel.isForm && d.panel.form.values[0] == "2×!")
        d.write(.clear); try press("变量"); try choose("A"); try test("变量也是",d.panel.isForm && d.panel.form.values[0] == "A")
        // 方向键：先在分数里走，走到头去旁边那一格
        d.write(.clear); try press("1","分数","2","向上"); try test("分母到分子",d.panel.form.selected == 0 && d.writing.spot.path.last?.slot == 0)
        try press("向下","向右","向右"); try test("走出分数，再走去下一格",d.panel.form.selected == 1)
        try press("向左"); try test("往左回来",d.panel.form.selected == 0)
        // 刚选中的一格：按数字是重写，按乘号是接着写
        d.panel.form.focus(0); try press("7"); try test("重写",d.panel.form.values[0] == "7")
        d.panel.form.focus(0); try press("×","3"); try test("接着写",d.panel.form.values[0] == "7×3")
        d.undoWriting(); try test("撤一步，只掉最后那一颗",d.panel.form.values[0] == "7×")
        // 复数、进制的记号，不能写的说清楚
        form(.complex); try press("SHIFT","虚数单位"); try test("i 直接写进来",d.panel.form.values[0] == "i")
        form(.base); try press("分数"); try test("进制里写不了分数",d.panel.error != nil && d.panel.form.values[0].isEmpty)
        form(.polynomial); say("sin(30)"); try test("外接键盘敲函数名",d.panel.form.values[0] == "sin(30)")
        restart()
    }
    /// 粘进来的 root(3,8) 是一行字。换成按键打出来的那种写法，积分号、分数线都竖着排
    static func laid(_ row: CalcRow) -> CalcRow {
        func parts(_ r: CalcRow) -> [CalcRow] { r.split(separator:.sign(.comma),omittingEmptySubsequences:false).map { laid(Array($0)) } }
        return row.map { atom in
            switch atom {
            case .call(.nthRoot,let r): { .nroot($0[0],$0[1]) }(parts(r))
            case .call(let f,let r) where r.contains(.sign(.comma)): .template(f,parts(r))
            case .frac(let a,let b): .frac(laid(a),laid(b))
            case .root(let r): .root(laid(r))
            case .up(let r): .up(laid(r))
            case .call(let f,let r): .call(f,laid(r))
            default: atom
            }
        }
    }
    static func drawn(_ text: String) -> CalcRow { d.press(.clear); d.press(.clear); d.paste(text); return laid(d.c.line.row) }
    /// 点哪里光标去哪里：每一处停得下的地方，点它正中就落在它那儿；分数、根号、指数、积分里的空格也是
    static func touch() async throws {
        restart()
        let shapes: [[String]] = [["1","2","3"],["1","分数","2","向右","+","根号","9","向右","次方","2"],["分数"],["根号"],["正弦 sin","3","0"],["次方","次方"],["分数","分数","1"]]
        for keys in shapes {
            d.press(.clear); d.press(.clear); for k in keys { try press(k) }; let row = d.c.line.row
            for size in [24.0,14.0] {
                let ink = CalcInk(row,size), corner = CGPoint(x:31,y:7)
                for s in ink.stops {
                    let at = CGPoint(x:corner.x+1+s.at.x,y:corner.y+ink.box.up+1-s.at.y-s.s*0.3)
                    let got = ink.stop(under:at,corner:corner)
                    // 挨在同一点上的两处（空格子里外）落在哪一处都行
                    try test("点得准 \(row.spoken) \(s.spot)",got.map { abs($0.at.x-s.at.x) < 0.6 && abs($0.at.y-s.at.y) < s.s*0.3 } == true)
                    d.place(s.spot); try test("光标到位",d.c.line.spot == s.spot)
                }
                try test("每个空格都停得下",Set(ink.stops.map { "\($0.spot)" }).count == ink.stops.count && ink.stops.contains { $0.spot.path.isEmpty })
            }
        }
        // 按住拖着走：每一处都拖得到；手指滑出算式下沿、上沿，光标还在手指正上正下那一样里，不给旁边的分母、次方吸过去；往右拖光标只往右走
        for text in ["1/2+345","sqrt(1/2+345)+6","2^10+sqrt(9)+7","12+root(3,8)/45","1/(2/3+45)+x^2","mix(25,1,3)+46","integral(1/2+345,0,12)+6","sum(x+123,1,45)+6"] {
            let row = drawn(text)
            for size in [24.0,14] {
                let ink = CalcInk(row,size), top = ink.stops.filter { $0.spot.path.isEmpty }
                try test("有得拖 "+text,top.count == row.count+1 && ink.stops.count > top.count)
                for s in ink.stops {
                    let got = ink.along(CGPoint(x:s.at.x,y:s.at.y+s.s*0.27))
                    try test("拖得到 \(row.spoken) \(s.spot)",got.map { abs($0.at.x-s.at.x) < 0.6 && abs($0.at.y-s.at.y) < s.s*0.3 } == true)
                }
                for y in [-400,-ink.box.down,0,size*0.3,ink.box.up,400] {
                    try test("\(text) 高 \(y) 拖过最左头就是最前面",ink.along(CGPoint(x:top[0].at.x-3,y:y))?.spot == top[0].spot)
                    var last = -1.0, before: CalcSpot?
                    for x in stride(from:-20.0,through:ink.box.width+20,by:1.5) {
                        guard let got = ink.along(CGPoint(x:x,y:y)) else { throw Problem(description:"拖着拖着光标没了") }
                        let i = got.spot.path.first?.i ?? got.spot.at, edge = min(max(x,top[0].at.x),top[top.count-1].at.x)
                        let near = got.spot.path.isEmpty ? [i-1,i] : [i]       // 停在两样中间的，手指在左边那样或右边那样里都行
                        try test("\(text) 高 \(y) 拖到 \(x)，光标在手指那一样里",near.contains { row.indices.contains($0) && top[$0].at.x-0.01 <= edge && edge <= top[$0+1].at.x+0.01 })
                        let now = Double(i)+(got.spot.path.isEmpty ? 0 : 0.5); try test("\(text) 高 \(y) 往右拖不倒退",now >= last); last = now
                        if let b = before, b.path == got.spot.path { try test("\(text) 高 \(y) 拖到 \(x)，同一层里也不倒退",got.spot.at >= b.at) }
                        before = got.spot
                    }
                }
            }
        }
        // 并排写着的大字那一格：手指在它哪个字的正底下、正上头，光标就在哪个字，不给旁边的上下限、分母吸过去
        for text in ["integral(123,0,5)","sum(123,1,5)","prod(123,1,5)","mix(25,1,3)"] { for size in [24.0,14] {
            let ink = CalcInk(drawn(text),size)
            let own = ink.stops.filter { $0.spot.path.count == 1 && $0.spot.path[0].slot == 0 }; try test("大字那一格 "+text,own.count >= 3)
            for s in own { for y in [-400,-ink.box.down,ink.box.up,400] { try test("\(text) 手指高 \(y)，在第 \(s.spot.at) 个字底下",ink.along(CGPoint(x:s.at.x,y:y)).map { $0.spot == s.spot || abs($0.at.x-s.at.x) < 0.01 && $0.at.y == s.at.y } == true) } }      // 挨在同一点上的两处落在哪一处都行
        } }
        // 一路往右拖，光标只往右走：出了积分的正文，不许跳回左边的上限里
        for text in ["integral(1,0,12345)+6","sum(1,1,12345)+6","prod(x,12345,3)","mix(2,1,34567)+8","2+integral(x,0,123456)"] { for size in [24.0,14] {
            let ink = CalcInk(drawn(text),size); try test("有得拖 "+text,ink.stops.count > 8)
            for s in ink.stops {
                let y = s.at.y+s.s*0.27; var last = -1.0
                for x in stride(from:-10.0,through:ink.box.width+10,by:1) { guard let got = ink.along(CGPoint(x:x,y:y)) else { throw Problem(description:"拖着拖着光标没了") }
                    try test("\(text) 手指在 \(s.spot) 那么高，拖到 \(x) 光标不往回跳",got.at.x >= last-0.01); last = got.at.x }
            }
        } }
        // 几次根打头：拖到小字左边缘进小字里，再往左才是整个根号前面
        for size in [24.0,14] {
            let ink = CalcInk(drawn("root(3,8)+45"),size)
            guard let tip = ink.stops.first(where:{ $0.spot == CalcSpot(path:[.init(i:0,slot:0)],at:0) }) else { throw Problem(description:"几次根的小字里没有停处") }
            for off in [0.0,-1,0.5] { try test("\(size) 号拖到几次根的小字左边缘 \(off)",ink.along(CGPoint(x:tip.at.x+off,y:tip.at.y+tip.s*0.27))?.spot == tip.spot) }
            for off in [0.0,-1,-8] { try test("\(size) 号拖到几次根左边，大字那么高 \(off)",ink.along(CGPoint(x:off,y:size*0.15))?.spot == CalcSpot(path:[],at:0)) }
            try test("\(size) 号再往左就是最前面",ink.along(CGPoint(x:-8,y:tip.at.y+tip.s*0.27))?.spot == CalcSpot(path:[],at:0))
        }
        // 几次根左边：点在小字那么高，进小字里；点在大字那么高，才在整个根号前面
        for size in [24.0,17,12] {
            let root = CalcInk(drawn("root(3,8)"),size)
            guard let tip = root.stops.first(where:{ $0.spot.path.first?.slot == 0 }) else { throw Problem(description:"几次根的小字里没有停处") }
            for left in [0.5,4,9] {
                for up in [0.1,0.3,0.6] { try test("\(size) 号几次根左边 \(left) 点，小字那么高 \(up)",root.closest(CGPoint(x:tip.at.x-left,y:tip.at.y+tip.s*up))?.spot.path.first?.slot == 0) }
                for up in [0,0.15,0.3] { try test("\(size) 号几次根左边 \(left) 点，大字那么高 \(up)",root.closest(CGPoint(x:-left,y:size*up))?.spot == CalcSpot(path:[],at:0)) }
            }
        }
        // 往分母里插一个数
        d.press(.clear); d.press(.clear); try press("1","分数","2"); let ink = CalcInk(d.c.line.row,24)
        guard let low = ink.stops.min(by:{ ($0.at.y,$0.at.x) < ($1.at.y,$1.at.x) }) else { throw Problem(description:"没有停处") }
        d.place(low.spot); try press("3"); d.press(.equals); try expect("1/32")
        // 算过的式子：点哪里，拿下来就从哪里接着写
        try press("4"); d.press(.equals); try press("5")
        guard let old = d.c.past.first(where:{ $0.row.spoken.contains("分") || $0.row.contains { if case .frac = $0 { true } else { false } } }) else { throw Problem(description:"没有旧式子") }
        d.recall(old,at:CalcSpot(path:[],at:0)); try press("2","+"); d.press(.equals); try expect("65/32")
        // 填写页：没选中的格子点一下，选中它，光标就在点的那一处
        form(.polynomial); try press("1","分数","2","EXE","1","2","3","EXE","7")
        d.pick(1,at:CalcSpot(path:[],at:1)); try press("5"); try test("点在 1 和 2 中间",d.panel.form.selected == 1 && d.panel.form.values[1] == "1523")
        d.pick(0,at:CalcSpot(path:[.init(i:0,slot:0)],at:0)); try press("3"); try test("点在分子里",d.panel.form.selected == 0 && d.panel.form.values[0] == "31/2")
        d.pick(0,at:CalcSpot(path:[.init(i:0,slot:1)],at:1)); try press("0"); try test("同一格再点到分母",d.panel.form.values[0] == "31/20")
        d.panel.form.focus(2); d.pick(1); try press("9"); try test("用旁白选的格子，数字还是重写",d.panel.form.values[1] == "9")
        d.pick(2,at:CalcSpot(path:[],at:99)); try test("乱给一处也不出错",d.panel.form.selected == 2 && d.panel.isForm)
        // 表格里正在选引用：点的是要引用的那一格，不是挪光标
        form(.sheet); try press("5"); d.pick(1); d.write(typed:"="); d.panel.form.sheetTools.selection = .reference; d.pick(0,at:CalcSpot(path:[],at:1))
        try test("点格子引用",d.panel.form.selected == 1 && d.panel.form.content(d.panel.form.fields[1]).contains("A1"))
        // 手动重算：B1 露着上次算的 2，A1 已经改成 5。按住 B1 松手存进去的得是 2，这一格选没选中都一样
        for chosen in [false,true] {
            form(.sheet); try press("1"); d.pick(1); d.write(typed:"=A1+1"); d.enter()
            try d.panel.form.refreshSheet(env:.init(angle:d.c.angle,memory:d.c.memory,ans:d.c.ans)); d.panel.form.sheetTools.automatic = false
            d.pick(0); try press("5"); d.enter(); d.pick(chosen ? 1 : 2); d.c.memory.values["B"] = nil
            try test("露着的还是上次算的",d.panel.form.shownValue(d.panel.form.fields[1].id)?.d == 2)
            if InkTouch.lands(nil,live:chosen,[.init("存入 B") {}]) { d.pick(1) }
            d.storeCell(at:1,in:"B"); try test("存的是看得见的那个（选中了：\(chosen)）",d.c.memory.values["B"]?.d == 2)
            try test("存完还在原来那一格",d.panel.form.selected == (chosen ? 1 : 2))
        }
        let some = CalcInk([.sign(.digit(7))],20).stops.first
        try test("没有单子可弹，按住松手还是选中它",InkTouch.lands(nil,live:false,[]) && InkTouch.lands(some,live:false,[]))
        try test("正写着的按住松手，光标放下去再弹单子",InkTouch.lands(some,live:true,[.init("粘贴") {}]))
        try test("算完的、没选中的只弹单子",!InkTouch.lands(some,live:false,[.init("粘贴") {}]) && !InkTouch.lands(nil,live:true,[.init("存入 A") {}]))
        // 存的是别的格子：正在写的这一格一个字也不动，=2e 还等着看后面是不是次方
        form(.sheet); d.c.scientificKey = false; d.pick(1); d.write(typed:"=1+1"); d.enter(); d.pick(0)
        for ch in "=2e" { d.write(typed:String(ch)) }
        d.storeCell(at:1,in:"D"); try test("存进去的是 2",d.c.memory.values["D"]?.d == 2)
        d.write(typed:"3"); d.settle()
        try test("接着敲还是 2000，得 \(d.panel.form.entries["A1"] ?? "空")",(try? SciSheet(d.panel.form.entries,.init()).values(only:["A1"])["A1"])?.d == 2000)
        // 很长的答案缩到底也放不下：左右滚，算式还整个露着
        restart()
    }
    /// 统计量、引用、粘贴、外接键盘的字，都落在光标那里；换单位换到一半，亮着的答案还在
    static func inside() async throws {
        var missed = [String]()
        func look(_ name: String,_ yes: Bool) {
            if yes { count += 1 } else { missed.append(name+"  "+(d.panel.isForm ? "\(d.panel.form.values.prefix(6))" : d.output ?? d.c.line.row.spoken)+"  "+(d.panel.error ?? d.c.say ?? "")) }
        }
        func value(_ i: Int = 0) -> String { d.panel.form.content(d.panel.form.fields[i]) }
        func env() -> SciEnvironment { .init(angle:.degree,memory:d.c.memory,ans:d.c.ans) }
        func solve() async throws -> Double { d.settle(); d.run(); try await finish(); defer { if d.panel.page == .result { d.back() } }; return d.panel.report.rows.first?.last?.number?.d ?? .nan }
        func near(_ x: Double,_ y: Double) -> Bool { abs(x-y) <= 1e-8*max(1,abs(y)) }
        func set(_ id: String,_ v: Int) { if let i = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(i,v) } }
        func at(_ id: String) -> Int { d.panel.form.fields.firstIndex { $0.id == id } ?? 0 }
        func mark(_ t: String) { if let m = d.panel.form.marks.first(where:{ $0.text == t }) { d.write(m) } else { missed.append("没有 "+t) } }

        // 统计量进得了分数、根号
        restart(); form(.stats); set("additional",1); d.panel.form.focus(0); say("1,2,3,4,5"); d.panel.form.focus(at("statExpression"))
        mark("Σx"); d.write(.frac); mark("n"); look("Σx 除以 n",value(at("statExpression")) == "[Σx]/[n]"); let mean = try await solve(); look("算出平均数",near(mean,3))
        d.panel.form.focus(at("statExpression")); d.write(.clear); d.write(.root); mark("Σx²"); look("根号下的平方和",value(at("statExpression")) == "sqrt([Σx²])")
        d.write(.clear); d.write(.digit(1)); d.write(.frac); mark("P("); d.write(.digit(1)); d.write(.close); look("分母里的 P(1)",value(at("statExpression")) == "1/(P(1))")
        d.write(.clear); d.write(.digit(1)); d.write(.frac); mark("P("); let open = (value(at("statExpression")),d.writing.spot); d.write(.digit(2)); let typed = (value(at("statExpression")),d.writing.spot)
        d.undoWriting(); look("撤一步，式子和光标都回到 P( 那时候",value(at("statExpression")) == open.0 && d.writing.spot == open.1)
        d.undoWriting(); look("再按一下又回来，光标还在 2 后面",value(at("statExpression")) == typed.0 && d.writing.spot == typed.1 && typed.0.contains("2") && typed.1.path.count == 1)

        // 引用、小写地址
        form(.sheet); say("3"); d.pick(5); say("5"); d.pick(2); d.write(typed:"="); d.write(.digit(1)); d.write(.frac)
        d.panel.form.sheetTools.selection = .reference; d.pick(0); look("分母里引用 A1",value(2) == "=1/A1" && d.panel.form.selected == 2)
        d.write(.clear); say("=a1+a2"); look("小写的 a1",value(2) == "=A1+A2")
        d.write(.clear); say("=A1"); d.write(.square); d.write(.variable("A")); d.write(.digit(2)); d.settle()
        look("A1² 乘 A2",near((try? SciSheet(d.panel.form.entries,.init(angle:.degree)).values()["C1"]?.d) ?? .nan,45))

        // 填的就是一个数的格子，露着的是照写的那几位：点在 1 和 2 中间接着写，不能整格重写
        form(.sheet); say("123"); d.pick(1); let shown = CellInk.row(value(0),.sheet,d.c.angle)
        look("放得下的数照写的露着",CellInk.fits(shown,17,room:60,most:29,least:0.6)); d.pick(0,at:CellInk.ink(shown,17,room:60,most:29,least:0.6,keep:true).stops[1].spot); say("9"); look("A1 的 123，点在 1 后面写 9",value(0) == "1923")
        look("看得见的是照写的数，才认得出点在哪两位中间",["12.34","-0.5",".5","5.","−3"].allSatisfy(SciSheetTools.literal) && !["1-2","1.2.3","","−",".","1/2","=1"].contains(where:SciSheetTools.literal))
        // 窄格子里的约数：次方一位不少，舍过的看得出来，大小不变
        for (text,want) in [("-1*10^(-12)","E-12"),("1.5*10^30","E30"),("-1.23456789*10^(-98)","E-98"),("0.999999999","1.00"),("2/3",""),("123456789.123",""),("-0.000012345678","E-5"),("1/3*10^99","E98")] {
            guard let v = try? env().value(text) else { missed.append("算不出 "+text); continue }
            for u in [0.695,0.84,1,1.35] as [CGFloat] { for room in [40,44,60,78,90] as [CGFloat] {      // 40：最窄的五列格子；44：浮着的那一块五列格子；78：半屏
                let one = CellInk.value(v,17*u,room:room*u,most:29*u,least:0.6), back = (try? env().value(one.text))?.d ?? .nan
                look("\(text) 在 \(Int(room)) 点宽、\(u) 倍里写成 \(one.text)",abs(back-v.d) <= abs(v.d)*0.0051)
                look("\(text) 在 \(Int(room)) 点宽、\(u) 倍里放得下 \(one.text)",CellInk.fits(one.row,17*u,room:room*u,most:29*u,least:one.least))
            } }
            for n in 1...9 { let t = v.brief(n), back = Double(t) ?? .nan; look("\(text) 写 \(n) 位：\(t)",abs(back-v.d) <= abs(v.d)*0.5*pow(10,Double(1-n))+1e-300) ; if n == 3, !want.isEmpty { look("\(text) 写三位要有 \(want)：\(t)",t.contains(want)) } }
        }

        // 只写几位的：进位、整十整百、正好在写法换档的地方，都不能错位
        for t in ["9.995","99.95","999.5","0.0009999","0.0010004","0.00099996","1000","100","10","1","999999999.5","1234567890","0.1","0.05","-9.996","-0.00012345","355/113","sqrt(2)*10^8","π*10^(-7)","1/7","2/3*10^50","9.9999*10^98"] {
            guard let v = try? env().value(t) else { missed.append("算不出 "+t); continue }
            for n in 1...9 { let b = v.brief(n), back = Double(b) ?? .nan; look("\(t) 写 \(n) 位：\(b)",abs(back-v.d) <= abs(v.d)*0.5001*pow(10,Double(1-n)) && !b.contains("..") && !b.hasSuffix(".")) }
        }

        // 很大、很小的常数存进格子以后，大小不能变，格子里也读得通
        for (sum,want) in [("1.5E30",1.5e30),("2/3*10^(-30)",2.0/3*1e-30),("123456789012345",1.23456789e14),("0.1",0.1),("π*10^40",Double.pi*1e40)] {
            form(.sheet); d.pasteFields(sum); d.pick(1); d.write(typed:"="); d.write(.variable("A")); d.write(.digit(1)); d.write(.mul); d.write(.digit(2)); d.settle()
            let got = (try? SciSheet(d.panel.form.entries,.init(angle:.degree)).values()["B1"]?.d) ?? .nan
            look("格子里存 "+sum+" 再乘 2，得 \(got)",abs(got/want/2-1) < 1e-9); d.pick(0)
            look("读得回来 "+d.writing.text+"  "+d.writing.row.fieldText,d.writing.row.fieldText == value(0).replacing("-",with:"−") && !value(0).contains("e") && !value(0).hasSuffix(".0"))
        }

        // 粘在光标处，撤一次就没了
        form(.ratio); say("1"); d.write(.frac); d.pasteFields("25"); look("粘在分母里",value() == "1/25"); d.undoWriting(); look("粘的撤得掉",value() == "1/()")
        d.write(.clear); d.pasteFields("1 2/3"); look("粘带分数",value() == "mix(1,2,3)"); d.write(.clear); d.pasteFields("1/2+3"); d.write(.digit(4)); look("粘完接着写",value() == "(1/2)+34")
        form(.sheet); d.pasteFields("1\t2\n3\t4"); look("粘一整片",value(0) == "1" && value(6) == "4"); d.undoWriting(); look("一整片一次撤掉",value(0).isEmpty && value(6).isEmpty)
        d.undoWriting(); look("再按一下又回来",value(0) == "1" && value(6) == "4")

        // 根号里少一个右括号，后面的数不能算进根号
        form(.ratio); d.write(.root); d.write(.open); say("9+16"); d.write(.right); d.write(.add); d.write(.digit(1)); d.advance(); say("1"); d.advance(); say("1")
        let less = try await solve(); look("√(9+16 后面加 1",near(less,1/6.0))
        d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2)); form(.ratio); d.write(.variable("A")); d.write(.call(.cos)); say("60"); d.advance(); say("1"); d.advance(); say("1")
        let cosine = try await solve(); look("A 乘 cos 60",near(cosine,1))

        // 进制：换到十六进制马上认数位；小写也认
        form(.base); say("12"); set("radix",1); d.panel.form.focus(0); d.write(.variable("F")); look("换到 HEX，F 是数位",value() == "F")
        d.write(.clear); say("1f+1"); look("小写的 1f",value().replacingOccurrences(of:" ",with:"") == "1F+1")
        // 换了工具，撤不到上一个工具写的
        form(.integral); say("x"); say("+1"); d.go(.form(.sigma)); d.panel.form = SciForm(.sigma); d.panel.form.focus(0); d.panel.form.insert("x+1"); d.undoWriting(); look("撤消不串到别的工具",value() == "x+1")
        form(.stats); say("1, 2, 3"); look("逗号后面的空格",value() == "1,2,3")
        form(.table); set("series",1); set("verify",1); d.panel.form.entries["tableX"] = "1,2,3"; d.panel.form.entries["verifyF"] = "1,4,9"; d.panel.form.focus(at("tableX")); d.write(.clear); d.undoWriting()
        look("清掉 x 再撤回来，预计值也在",d.panel.form.entries["tableX"] == "1,2,3" && d.panel.form.entries["verifyF"] == "1,4,9")

        // 换单位换到一半
        restart(); d.change(.degree); d.paste("sum(sin(x)/x,1,9999)"); d.press(.equals); try await finish(); let old = d.c.now?.value.d ?? .nan
        d.press(.angle); d.press(.add); d.press(.digit(1)); d.press(.equals); try await finish(); look("换单位半路按 + 1，还接着答案",near(d.c.now?.value.d ?? .nan,old+1))
        restart(); d.change(.degree); d.paste("sum(sin(x)/x,1,9999)"); d.press(.equals); try await finish(); let first = d.output
        d.press(.angle); d.press(.angle); try await finish(); look("换单位按两下，答案回到原来的",d.output == first && !d.c.rad)
        d.press(.angle); d.go(.format); try await finish(); look("换到一半去选格式，答案按新单位算好",d.c.now != nil && d.c.rad && !near(d.c.now?.value.d ?? .nan,old)); d.go(.keys)
        restart(); d.change(.degree); d.type("Ran#*0+sin(30)"); d.press(.equals); look("带随机数的算得出",near(d.c.now?.value.d ?? .nan,0.5)); d.press(.angle); look("带随机数的，不顶着新单位亮旧答案",d.c.now == nil || !near(d.c.now?.value.d ?? 0,0.5)); d.change(.degree)
        restart(); say("sin(30)→A"); d.press(.equals); d.store(a,in:"A"); d.press(.angle); look("亲手又存过一回的数不动",near(a.d,0.5)); d.change(.degree)
        restart(); d.perform(.manual(true)); say("4/6"); d.press(.equals); look("手动化简先不约分",d.output == "4/6"); d.press(.digit(1)); d.perform(.manual(false)); d.undoKey(); look("关了手动化简再撤回来",d.output == "2/3"); d.perform(.manual(false))
        // 长求和直接存进变量，不卡住
        restart(); d.change(.degree); d.paste("sum(sin(x)/x,1,9999)"); let begun = Date(); d.register("B"); look("存长求和不卡",Date().timeIntervalSince(begun) < 0.1); try await finish(); look("算完就存进去",near(d.c.memory.read("B").d,old))
        // 小数点是逗号时，复制的粘得回来
        restart(); d.prefs.comma = true
        for (sum,style) in [("1/3",SciFormat.recurring),("1/6",.recurring),("1.234*10^20",.scientific),("1.017/3600+1/60",.dms)] {
            d.press(.clear); d.press(.clear); say(sum); d.press(.equals); d.panel.format = style; let shown = d.output ?? "", want = d.c.now?.value.d ?? .nan
            d.press(.clear); d.paste(shown); d.press(.equals); look("逗号小数再粘 "+shown,abs((d.c.now?.value.d ?? .nan)-want) <= abs(want)*1e-5)
        }
        d.stop(); restart()
        guard missed.isEmpty else { throw Problem(description:"光标处有 \(missed.count) 处：\n"+missed.joined(separator:"\n")) }
    }
    /// 写进格子的字、走格子、结果和菜单、外接键盘，每一样跟主屏对着按
    static func twin() async throws {
        func near(_ a: Double?,_ b: Double) -> Bool { a.map { abs($0-b) <= 1e-9*max(1,abs(b)) } ?? false }
        func env() -> SciEnvironment { .init(angle:.degree,memory:d.c.memory,ans:d.c.ans) }
        func made() -> Double? {
            let raw = d.panel.form.values[d.panel.form.selected]
            switch d.panel.form.tool {
            case .complex: return try? SciComplex.evaluate(raw,env:env()).re
            case .sheet: return try? SciSheet(d.panel.form.entries,env()).values()[d.panel.form.active?.id ?? ""]?.d
            default: return try? env().value(raw).d
            }
        }
        func keys(_ list: CalcKey...) { for k in list { d.perform(.key(k)) } }
        func fresh(_ tool: SciTool) { restart(); d.change(.degree); form(tool); if tool == .sheet { d.write(typed:"=") } }
        // 1 挨在一起的字不能读成别的
        for tool: SciTool in [.polynomial,.table,.complex,.sheet] {
            let t = tool.rawValue
            fresh(tool); keys(.digit(2),.e,.add,.digit(1)); try test(t+"：2e+1",near(made(),2*exp(1.0)+1))
            fresh(tool); keys(.digit(2),.scientific,.digit(3)); try test(t+"：2×10³",near(made(),2000))
            fresh(tool); keys(.open,.digit(1),.add,.digit(2),.close,.scientific,.digit(3)); try test(t+"：(1+2)×10³",near(made(),3000))
            fresh(tool); keys(.digit(8),.div,.open,.digit(1),.add,.digit(1),.close,.scientific,.digit(3)); let cell = made()
            restart(); keys(.digit(8),.div,.open,.digit(1),.add,.digit(1),.close,.scientific,.digit(3),.equals); try test(t+"：8÷(1+1)×10³ 跟主屏一样，主屏 \(d.output ?? "没有")，格子 \(cell ?? .nan)",near(cell,d.c.now?.value.d ?? .nan))
            fresh(tool); keys(.digit(5),.add,.scientific,.back,.digit(3)); try test(t+"：撤掉 ×10ˣ 不留东西",near(made(),8))
            guard tool != .sheet else { continue }
            fresh(tool); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2)); keys(.variable("A"),.call(.sin),.digit(3),.digit(0),.close); try test(t+"：A 乘 sin 30",near(made(),1))
            fresh(tool); d.c.memory.values["E"] = CalcValue(CalcRatio(whole:3)); keys(.digit(2),.variable("E"),.mul,.digit(1)); try test(t+"：2E 是两倍的变量 E",near(made(),6))
            fresh(tool); d.c.memory.values["E"] = CalcValue(CalcRatio(whole:3)); keys(.digit(2),.variable("E"),.add,.digit(1)); try test(t+"：2E+1 也是",near(made(),7))
        }
        fresh(.sheet); d.panel.form.entries["E3"] = "7"; keys(.digit(2),.variable("E"),.digit(3)); try test("表格里按 2、E、3 是两倍的 E3 那格",near(made(),14))
        fresh(.complex); keys(.digit(1),.digit(0),.power,.minus,.digit(3),.right); d.perform(.imaginary)
        try test("10⁻³ 后面的 i 不进指数",(try? SciComplex.evaluate(d.panel.form.values[0],env:env())).map { near($0.im,0.001) && $0.re == 0 } == true)
        try test("手写的 10^−3i",(try? SciComplex.evaluate("10^−3i",env:env())).map { near($0.im,0.001) } == true)
        fresh(.complex); keys(.digit(2),.e); d.perform(.imaginary); try test("e 后面接 i",(try? SciComplex.evaluate(d.panel.form.values[0],env:env())).map { near($0.im,2*exp(1.0)) } == true)
        fresh(.table); keys(.e,.add,.digit(1),.left,.left,.left,.digit(2)); try test("回头在 e+1 前面补一个 2",near(made(),2*exp(1.0)+1))
        // 2 粘进来、敲进来的数
        let pasted: [(String,Double)] = [("1 2/3",5.0/3),("−1 2/3",-5.0/3),("0.1(6)",1.0/6),("2.5 × 10⁻³",0.0025),("5²",25),("1\u{202F}234",1234),("10 000/250",40),("1 234 567/100",12345.67),("10 500/250",42),("1 000 000/250",4000),("2 13/27",67.0/27)]
        for (text,value) in pasted {
            for tool: SciTool in [.polynomial,.complex,.table] { fresh(tool); d.pasteFields(text); try test("粘进\(tool.rawValue)："+text,near(made(),value)) }
            restart(); d.paste(text); d.press(.equals); try test("粘进主屏："+text,near(d.c.now?.value.d,value))
        }
        fresh(.polynomial); d.write(typed:"1 2/3"); try test("一整段敲进来的带分数",near(made(),5.0/3))
        fresh(.polynomial); say("1 2/3"); let typed = made(); restart(); say("1 2/3"); d.press(.equals); try test("一个字一个字敲的，跟主屏一样",near(typed,d.c.now?.value.d ?? .nan))
        form(.stats); d.pasteFields("1 1/2\n2 1/2"); try test("一列带分数",SciData.split(d.panel.form.values[0]).map { try? env().value($0).d } == [1.5,2.5])
        // 3 存着的函数读回来还是它
        restart(); d.change(.degree); d.editExpression(function:.fx); keys(.variable("A"),.call(.cos),.variable("x"),.close); d.saveField()
        d.go(.form(.table)); d.go(.keys); d.c.memory.values["A"] = CalcValue(CalcRatio(whole:2))
        let words = (try? d.c.memory.functions[.fx]?.formulaText()) ?? ""
        try test("A cos(x) 写成「\(words)」",near(try? env().function(words).value(60).d,1))
        // 4 逗号小数点
        for (text,value) in [("0,(3)",1.0/3),("0,1(6)",1.0/6),("12°34′5,6″",12+34.0/60+5.6/3600)] {
            fresh(.polynomial); d.prefs.comma = true; d.pasteFields(text); try test("逗号粘进格子："+text,near(made(),value))
            restart(); d.prefs.comma = true; d.paste(text); d.press(.equals); try test("逗号粘进主屏："+text,near(d.c.now?.value.d,value))
        }
        // 5 走到底不绕回去盖掉
        func column() -> [String] { var f = d.panel.form; f.closeGrid(); return SciData.split(f.entries["line0"] ?? "") }
        for (name,next) in [("EXE",{ d.enter() }),("↓",{ d.write(.down) })] {
            fresh(.stats); try d.panel.form.openGrid(); for i in 1...3 { if i > 1 { next() }; keys(.digit(i)) }; try test("一行行填，用 "+name,column() == ["1","2","3"])
        }
        for (name,next) in [("Tab",{ d.advance() }),("OK",{ d.perform(.ok) })] {
            fresh(.stats); try d.panel.form.openGrid(); let wide = d.panel.form.grid!.columns.count
            for i in 1...3 { if i > 1 { for _ in 0..<wide { next() } }; keys(.digit(i)) }; try test("走到最后一格再往下，用 "+name,column() == ["1","2","3"])
        }
        fresh(.stats); try d.panel.form.openGrid(); for _ in 0..<5 { d.write(.down); d.enter() }; try test("空着的一行不再往下添",(d.panel.form.grid?.count ?? 0) <= 1); d.stop()
        fresh(.stats); try d.panel.form.openGrid(); for k in [3,1,2] { keys(.digit(k)); d.enter() }; d.panel.form.focus(0)
        try? d.panel.form.sortColumn(descending:false,env:env()); try test("底下空着一行也能排序",column() == ["1","2","3"])
        fresh(.binomialPD); say(Array(repeating:"1",count:45).joined(separator:",")); try d.panel.form.openGrid(); d.panel.form.focus(44); keys(.digit(5)); d.enter()
        keys(.digit(7)); d.write(typed:"7"); d.pasteFields("7"); try test("行数满了，接着敲的数不接到最后一格后面",d.panel.error != nil && d.panel.form.values[44] == "5")
        d.write(.back); keys(.digit(6)); try test("退一格又能写",d.panel.error == nil && d.panel.form.values[44] == "6")
        for (name,next) in [("Tab",{ d.advance() }),("OK",{ d.perform(.ok) }),("↓",{ d.write(.down) })] { fresh(.complex); keys(.digit(1)); next(); keys(.digit(2)); try test("只有一格，按 "+name+" 接着写",d.panel.form.values[0] == "12") }
        // 8 从结果点开变量再存
        restart(); say("5+6"); form(.complex); say("3+4i"); d.enter(); try await finish(); let was = d.c.ans?.d
        d.go(.memory); d.register("B"); try test("结果上点开变量再存，存的是这份结果",near(d.c.memory.complexValues["B"]?.number.im,4) && d.c.ans?.d == was)
        d.perform(.reset(.variables)); restart(); say("9*11"); d.press(.equals); say("5+6"); form(.polynomial); for t in ["1","-5","6"] { say(t); d.advance() }; d.run(); try await finish()
        try test("解出两个根",d.panel.page == .result); d.go(.memory); d.c.memory.values["B"] = nil; d.register("B"); try test("两个根没有哪一个就是答案，不拿别的数顶",d.c.memory.values["B"] == nil && d.panel.error != nil)
        // 9 复根的单位
        fresh(.polynomial); for t in ["1","0","1"] { say(t); d.advance() }; d.run(); try await finish()
        try test("复根记着自己的单位",d.panel.report.equationRoots.values.first.map { Mirror(reflecting:$0).children.contains { $0.label == "angle" && ($0.value as? CalcAngle) == .degree } } == true)
        // 10 设置改了，底下那张表也跟着；公因数
        fresh(.complex); d.go(.cw(.setting(.polar))); if let i = d.currentOptions.firstIndex(where:{ if case .setting(.polar,true) = $0.action { true } else { false } }) { d.choose(i) }
        while !d.panel.isForm && !d.panel.stack.isEmpty { d.back() }
        try test("复数结果改成极坐标，这张表单也跟着",d.prefs.polar && d.panel.isForm && d.panel.form.choice("polarResult") == 1)
        restart(); d.prefs.manual = true; say("8/12"); d.press(.equals); d.go(.cw(.factor)); d.factorKey("5"); d.factorKey("EXE"); let wrong = d.panel.error
        d.factorKey("AC"); d.factorKey("4"); d.factorKey("EXE"); try test("公因数填错一次再填对",wrong != nil && d.panel.page == .keys && d.output?.hasPrefix("2/3") == true)
        // 12 外接键盘
        restart(); say("5->A"); d.press(.equals); try test("一颗一颗敲 ->",a.d == 5)
        restart(); d.c.setVerification(true); say("1<=2"); d.press(.equals); try test("<=",d.c.line.row.contains(.sign(.cw(.relation(.atMost)))) && d.c.say == nil)
        restart(); d.c.setVerification(true); say("2>=1"); d.press(.equals); try test(">=",d.c.line.row.contains(.sign(.cw(.relation(.atLeast)))) && d.c.say == nil)
        form(.inequality); d.panel.form.focus(0); say("2<=3"); try test("系数里不写不等号",!d.panel.form.values[0].contains("≤"))
        restart(); d.prefs.comma = true; say("3,5+1"); d.press(.equals); try test("逗号就是小数点",near(d.c.now?.value.d,4.5))
        say("log(2,8)"); d.press(.equals); try test("括号里的逗号还是分隔",near(d.c.now?.value.d,3))
        restart(); d.change(.degree); d.prefs.comma = true; say("log(sin(0,5),8)"); d.press(.equals); try test("套在里面的 sin(0,5) 是小数",near(d.c.now?.value.d,log(8)/log(sin(0.5 * .pi/180))))
        fresh(.polynomial); d.prefs.comma = true; say("3,5"); try test("格子里的逗号也是小数点",near(made(),3.5))
        fresh(.polynomial); d.prefs.comma = true; say("log(2,8)"); try test("格子里 log 的逗号还是分隔",near(made(),3))
        restart(); d.editExpression(variable:"A"); say("5"); d.type("?"); d.saveField(); try test("敲了不认得的字，说过一声就能存",d.editing == nil && a.d == 5)
        for page: SciPage in [.memory,.cw(.tools),.cw(.list)] {
            restart(); d.prefs.second = true; d.go(page); for t in ["-","5","+","3"] { d.padHear(.text(t)) }
            if page == .memory || d.editing != nil { try test("\(page) 开着敲 -5+3，一个不少",d.editing != nil && (try? d.c.line.row.formulaText()) == "−5+3") } else { print("  \(page) 开着敲 -5+3 → \(d.panel.page) \(d.c.line.row.spoken)") }
        }
        d.cancelField(); restart()
        // 13 表格里走开就把数定下来，跟手点开一样
        for (name,go) in [("EXE",{ d.enter() }),("↓",{ d.write(.down) }),("Tab",{ d.advance() }),("点别的格",{ d.pick(5) })] {
            fresh(.sheet); d.write(.clear); keys(.digit(2)); d.pick(1); keys(.variable("A"),.digit(1)); go(); let left = d.panel.form.selected != 1 && d.panel.form.entries["B1"] == "2"; d.pick(0); keys(.digit(5))
            try test("B1 填 A1，"+name+" 走开就定下来，再改 A1 也不变",left && d.panel.form.entries["B1"] == "2")
        }
        // 14 清掉以后不留上一个大写字母
        fresh(.polynomial); d.write(typed:"A"); d.write(.clear); d.write(typed:"n"); d.write(typed:"s"); d.settle(); try test("A、AC、n、s 读成 \(d.writing.text)",d.writing.text == "ns")
        // 15 放不下的整格重写，原来的留着
        fresh(.polynomial); d.write(typed:"123"); d.pick(1); d.pick(0); d.write(pasted:String(repeating:"7",count:161)); try test("放不下的不先擦掉原来的",d.writing.text == "123" && d.panel.error != nil)
        // 16 表格里带随机数的，存看得见的那个
        fresh(.sheet); d.write(typed:"R"); d.write(.back); d.write(.clear); d.panel.form.entries["A1"] = "=Ran#"; let seen = try SciSheet(d.panel.form.entries,env()).values()["A1"]!
        d.panel.form.sheetTools.show(["A1":seen],of:d.panel.form.entries,.init(angle:d.c.angle,memory:d.c.memory,ans:d.c.ans)); d.panel.form.focus(5); d.storeCell(at:0,in:"B"); try test("随机数存的是看得见的那个",d.c.memory.values["B"]?.d == seen.d)
        // 17 翻着旧的一条，复制的就是那一条
        restart(); say("5+6"); d.press(.equals); say("9*11"); d.press(.equals); say("1+1"); d.press(.equals); d.browse = 0
        _ = d.copyOutput(); let first = CalcClip.text; d.browse = nil; _ = d.copyOutput(); let last = CalcClip.text
        try test("翻着第一条，复制到 \(first ?? "空")，不翻是 \(last ?? "空")",first == "11" && last == "2")
        // 18 「再算一次」还没掷完就点了旧的数：留在算式里，不给新的一次拽回结果页
        form(.random); d.panel.form.fillExample(); d.run(); try await finish()
        if let old = d.panel.report.rows.joined().compactMap(\.number).first { d.run(inPlace:true); d.receive(old); try await Task.sleep(for:.milliseconds(400)); try test("点了旧的随机数，留在 \(d.panel.page)",d.panel.page == .keys && near(d.c.now?.value.d,old.d)) } else { try test("随机数没有结果",false) }
        // 19 从结果上点开的菜单，AC 回到结果
        d.prefs.second = true; fresh(.complex); d.write(typed:"3"); d.write(typed:"+"); d.write(typed:"i"); d.enter(); try await finish(); d.go(.memory); d.menuInput("AC"); try test("AC 回到结果，现在在 \(d.panel.page)",d.panel.page == .result)
        // 20 长的求和按了存入，马上换单位：存进去的跟换完以后亮着的那个是同一个数
        for (name,turn) in [("长按选弧度",{ d.change(.radian) }),("短按",{ d.press(.angle) }),("短按三下",{ for _ in 0..<3 { d.press(.angle) } })] {
            restart(); d.change(.degree); say("sum(sin(x),1,3000)"); d.go(.memory); d.c.memory.values["B"] = nil; d.c.memory.values["C"] = nil; d.register("C"); d.register("B"); turn()
            for _ in 0..<100 where d.busy { try await Task.sleep(for:.milliseconds(50)) }
            let want = (1...3000).reduce(0.0) { $0+sin(Double($1)) }
            try test("存进 C 再存进 B，马上换单位（\(name)）：C 是 \(d.c.memory.values["C"]?.plain ?? "没存")，B 是 \(d.c.memory.values["B"]?.plain ?? "没存")，亮着的是 \(d.c.now?.value.plain ?? "没有")",
                     near(d.c.now?.value.d,want) && near(d.c.memory.values["C"]?.d,want) && near(d.c.memory.values["B"]?.d,want))
        }
        // 21 函数表：插行、排序以后再撤，别的行不动；没露出来的预计值跟着自己那一行走，一个不丢
        for (mode,hide) in [("插行",1),("排序",1),("只撤",1),("只撤，不验证",0)] {
            fresh(.table); func choose(_ id: String,_ v: Int) { if let i = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(i,v) } }
            choose("series",1); choose("verify",hide); choose("columns",1)
            d.panel.form.entries["tableX"] = "1,3,2"; d.panel.form.entries["verifyF"] = "1,9,4"; d.panel.form.entries["verifyG"] = "10,30,20"
            try d.panel.form.openGrid(); d.pen = d.writing; keys(.digit(0)); d.settle()
            if mode == "插行" { try d.panel.form.insertRow(atEnd:false) } else if mode == "排序" { try d.panel.form.sortColumn(descending:false,env:env()) }
            d.pen = d.writing; d.undoWriting()
            if mode == "插行" { d.pick((d.panel.form.grid!.count-1)*d.panel.form.grid!.columns.count); keys(.digit(8)) }      // 从前这里会闪退
            d.panel.form.closeGrid(); let now = ["tableX","verifyF","verifyG"].map { d.panel.form.entries[$0] ?? "" }
            try test("逐项的表，\(mode)以后是 \(now)",now == (mode == "插行" ? ["0,0,3,8",",,9,",",,30,"] : mode == "排序" ? ["0,2,3",",4,9",",20,30"] : ["1,3,2","1,9,4","10,30,20"]))
        }
        fresh(.table); if let i = d.panel.form.layout.choices.firstIndex(where:{ $0.id == "series" }) { d.panel.form.choose(i,1) }
        d.panel.form.entries["tableX"] = "3,1"; d.panel.form.entries["verifyG"] = "30,10,20"; try d.panel.form.openGrid(); d.panel.form.closeGrid()
        try test("打开看一眼，还没配上 x 的预计值也留着",d.panel.form.entries["verifyG"] == "30,10,20")
        // 22 行数满了那句话只拦接着敲的，走开了、删了一行就能写
        for (name,go) in [("↑",{ d.write(.up) }),("删行",{ d.panel.form.removeRow(); d.pen = d.writing })] {
            fresh(.binomialPD); say(Array(repeating:"1",count:45).joined(separator:",")); try d.panel.form.openGrid(); d.panel.form.focus(44); keys(.digit(5)); d.enter(); let full = d.panel.error; go(); keys(.digit(7))
            try test("行数满了，\(name)以后能写",full != nil && d.panel.error == nil && d.panel.form.values[43] == "7")
        }
        // 23 表格露着哪个数，存的就是哪个：手动重算的改过没重算、随机数藏在函数里
        fresh(.sheet); d.write(.clear); keys(.digit(2)); d.enter(); try d.panel.form.refreshSheet(env:env()); d.panel.form.sheetTools.automatic = false
        d.pick(0); d.write(.clear); keys(.digit(7)); d.enter(); try test("改过还没重算，不露旧的数",d.panel.form.shownValue("A1") == nil); d.storeCell(at:0,in:"B"); try test("手动重算，格子里是 7，存的也是 7",d.c.memory.values["B"]?.d == 7)
        fresh(.sheet); d.c.memory.functions[.fx] = try Calculator.parse("Ran#",angle:.degree); d.panel.form.entries = ["A1":"=f(1)","B1":"=A1+1"]; try d.panel.form.refreshSheet(env:env())
        let shown = d.panel.form.shownValue("B1"); d.panel.form.focus(5); d.storeCell(at:1,in:"B"); try test("函数里带随机数，存的还是露着的那个",shown != nil && d.c.memory.values["B"]?.d == shown?.d)
        // 24 写的是小数，走开了也照写的留着，点在两位中间接着写
        for (text,at,want) in [("12.34",1,"192.34"),("0.5",2,"0.95"),("−1.5",2,"−19.5"),("123",1,"1923")] {
            fresh(.sheet); d.write(.clear); say(text); d.enter(); try d.panel.form.refreshSheet(env:env()); d.pick(0,at:CalcSpot(path:[],at:at)); keys(.digit(9))
            try test("\(text) 点在第 \(at) 位后面敲 9，是 \(d.panel.form.entries["A1"] ?? "空")",d.panel.form.entries["A1"] == want)
        }
        restart()
    }
}
