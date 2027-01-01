import Foundation

// 除了普通计算，别的模式的结果换成小数、换成分数。从 main.swift 里调
extension KeyProof {
    static func decimals() async throws {
        func texts() -> [[String]] { d.panel.report.rows.map { $0.map(d.shown) } }
        func run() async throws { d.settle(); d.run(); try await finish(); guard d.panel.page == .result else { throw Problem(description:"没算出来 \(d.panel.form.tool.rawValue)：\(d.panel.error ?? "")") } }
        func fill(_ tool: SciTool,_ values: [String],_ picks: [(String,Int)] = []) async throws {
            restart(); form(tool); for (id,v) in picks { d.panel.form.choose(d.panel.form.layout.choices.firstIndex { $0.id == id }!,v) }
            for (i,v) in values.enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; d.panel.form.focus(0); d.pick(0)
            try await run()
        }
        /// 换一下、再换回来：能换的都换了，别的字一个不动，Ans 还是原来那个数
        func round(_ name: String) throws -> [[String]] {
            let was = texts(), ans = d.c.memory.answer, exact = d.panel.report.rows.map { $0.map { !$0.exacts.isEmpty } }, began = d.decimals
            d.turnReport(); let now = texts(); try test(name+" 换过来了",d.decimals != began)
            for (r,row) in exact.enumerated() { for (c,can) in row.enumerated() { try test("\(name) 第 \(r+1) 行第 \(c+1) 个：\(was[r][c]) → \(now[r][c])",can ? was[r][c] != now[r][c] : was[r][c] == now[r][c]) } }
            if !began { try test("\(name) 换成小数以后没有分数、根号、π：\(now)",!now.joined().contains { s in s.contains("√") || s.contains("π") && !s.contains(" ") || s.range(of:"[0-9]/[0-9]",options:.regularExpression) != nil }) }
            d.turnReport(); try test("\(name) 换回来跟原来一样",texts() == was && d.c.memory.answer == ans && d.decimals == began); return now
        }
        // 每个工具照它自己的例子算一遍
        var can = [String]()
        for tool in SciTool.allCases where ![.define,.sheet].contains(tool) {
            restart(); form(tool); d.toggleExample(); d.settle(); d.run(); try await finish(); guard d.panel.page == .result else { continue }
            if d.turnKey == nil { let was = texts(); d.turnReport(); try test("\(tool.rawValue) 没有可换的，按不动",d.panel.turned == nil && texts() == was) } else { can.append(tool.rawValue); _ = try round(tool.rawValue) }
        }
        print("照例子算，能换的有 \(can)")
        for (tool,values,picks,want) in [
            (.simultaneous,["1","1","1","1","-2","0"],[],["0.6666666667","0.3333333333"]),
            (.polynomial,["1","-1","-1"],[],["1.618033989","−0.6180339887"]),
            (.ratio,["3","1","5"],[],["1.666666667"]),
            (.complex,["1/2+1/3i"],[],["0.5 + 0.3333333333i"]),
            (.complex,["1/2-√3i"],[],["0.5 − 1.732050808i"]),
            (.matrix,["1/2","1/3","1/4","1/5","1","0","0","1"],[],["0.5","0.3333333333","0.25","0.2"]),
            (.angles,["30"],[],["0.5235987756"]),
        ] as [(SciTool,[String],[(String,Int)],[String])] {
            try await fill(tool,values,picks); let now = try round("\(tool.rawValue) \(values)").joined().joined(separator:"｜")
            for w in want { try test("\(tool.rawValue) \(values) 换成 \(now)，该有 \(w)",now.contains(w)) }
        }
        // 函数表本来就写小数，这颗键换成分数，再按换回小数
        restart(); form(.table); for (id,v) in ["line0":"x/3","start":"1","end":"3","step":"1"] { guard let f = d.panel.form.fields.first(where:{ $0.id == id || $0.name == ["start":"起点","end":"终点","step":"步长"][id] }) else { throw Problem(description:"函数表没有 \(id)：\(d.panel.form.fields.map(\.id))") }; d.panel.form.entries[f.id] = v }; try await run()
        try test("函数表先写小数 \(texts())",d.decimals && texts().joined().contains("0.3333333333")); let table = try round("函数表").joined(); try test("函数表换成分数 \(table)",table.contains("1/3") && table.contains("2/3") && table.contains("1"))
        // 复根切到极坐标、解集里的根，也换
        try await fill(.polynomial,["2","3","4"]); _ = try round("复根"); d.turnReport(); d.panel.showRoots(polar:true); try test("切成极坐标还写小数 \(texts())",d.decimals && texts()[0][1].hasPrefix("1.414213562 ∠")); d.panel.showRoots(polar:false)
        try await fill(.inequality,["1","-1","-1"]); let set = try round("不等式"); try test("解集换成小数 \(set)",set.joined().contains { $0.contains("1.618033989") })
        // 下一份结果从头来，再算一次的不变；改了默认写法也从头来
        try await fill(.ratio,["3","1","5"]); d.turnReport(); d.run(inPlace:true); try await finish(); try test("原地再算一次，还写小数",d.panel.turned == .decimal && d.decimals)
        d.back(); try await run(); try test("回去改完再算，照默认",d.panel.turned == nil && texts()[0][1] == "5/3")
        d.turnReport(); d.panel.prefer(.fixed); try test("改了默认显示，照新的默认",d.panel.turned == nil && d.decimals); d.panel.prefer(.standard)
        // 默认写小数的，这颗键换成分数
        for io in [CWIO.mathDecimal,.lineDecimal] { restart(); d.prefs.io = io; form(.ratio); for (i,v) in ["3","1","5"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; try await run()
            try test("\(io.rawValue) 先写小数 \(texts())",d.decimals && texts()[0][1] == "1.666666667"); d.turnReport(); try test("\(io.rawValue) 换成分数 \(texts())",!d.decimals && texts()[0][1] == "5/3") }
        restart()
        for (flag,path) in [("带分数",\CWPreferences.mixed),("工程符号",\.symbols)] { d.prefs[keyPath:path] = true; form(.ratio); for (i,v) in ["3","1","5"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; try await run(); _ = try round(flag); d.prefs[keyPath:path] = false; d.go(.keys) }
        // 只留整数位的，解集两头不能写成同一个数；换成分数再换回来也一样
        try await fill(.inequality,["100","-30","2"],[("sign",1)]); d.panel.digits = 0; d.panel.prefer(.fixed)
        let ends = texts().joined().joined(); try test("Fix 0 的解集 \(ends)",ends.contains("0.1") && ends.contains("0.2")); d.turnReport(); try test("换成分数的解集 \(texts())",texts().joined().joined().contains("1/10") && texts().joined().joined().contains("1/5")); d.panel.digits = 4; d.panel.prefer(.standard)
        // 两项根式当 i 的系数，要括起来；默认写小数的两项根式也换得成精确值
        for mixed in [false,true] { restart(); d.prefs.mixed = mixed; form(.complex); d.panel.form.edit("(sqrt(2)+sqrt(3))*i"); try await run(); let way = try round("(√2+√3)i \(mixed)"); let all = Array(texts().joined())+Array(way.joined())
            try test("(√2+√3)i \(mixed) 括起来了 \(all)",all.contains("(√3+√2)i") && !all.contains { $0.contains("√3+√2i") }); d.prefs.mixed = false }
        // 实部是分数、虚部是两项根式：换成精确值要全换过来
        restart(); form(.complex); d.panel.form.edit("1/2+(sqrt(2)+sqrt(3))*i"); try await run(); d.turnReport(); try test("先换成小数 \(texts()[0])",texts()[0][1].hasPrefix("0.5 + 3.14626437")); d.turnReport(); try test("再换成精确值 \(texts()[0])",texts()[0][1] == "1/2 + (√3+√2)i")
        d.turnReport(); try test("再换成小数 \(texts()[0])",texts()[0][1].hasPrefix("0.5 + 3.14626437"))
        // 没有精确写法的数，小数位数不跟着变
        restart(); form(.complex); d.panel.form.edit("1/2+i"); try await run(); d.panel.digits = 2; d.panel.prefer(.fixed); let fixed = texts().first { $0[0].hasPrefix("arg") }!; d.turnReport(); let after = texts().first { $0[0].hasPrefix("arg") }!; try test("辐角 \(fixed) → \(after)",fixed[1] == "63.43" && after == fixed && texts()[0][1] == "1/2 + i"); d.panel.digits = 4; d.panel.prefer(.standard)
        // 两头只差 1e-10 的解集
        try await fill(.inequality,["1","-2.0000000001","1.0000000001"],[("sign",1)]); try test("两头只差一点的解集 \(texts())",texts().joined().contains("1 < x < 1.0000000001"))
        // 一头是分数、一头只有近似值：不许左右颠倒，也不许写成 1/2 < x < 0.5
        try await fill(.inequality,["1","-0.500001","0.06250025"],[("sign",1)]); d.panel.digits = 0; d.panel.prefer(.fixed); let low = texts().joined().joined(); d.turnReport(); let turned = texts().joined().joined(); try test("Fix 0，\(low) → \(turned)",low.contains("0.25 < x < 0.250001") && turned.contains("1/4 < x < 0.250001")); d.panel.digits = 4; d.panel.prefer(.standard)
        try await fill(.inequality,["1","-1.00000000001","0.250000000005"],[("sign",1)]); let half = texts().joined().joined(); d.turnReport(); try test("两头差 1e-11：\(half) → \(texts())",half.contains("1/2 < x < 0.50000000001") && texts().joined().joined().contains("0.5 < x < 0.50000000001"))
        // 带分数和工程符号一起开：π 默认写成小数，这颗键照样换得成 π
        restart(); d.prefs.mixed = true; d.prefs.symbols = true; form(.ratio); for (i,v) in ["1","π","1"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; try await run()
        try test("两样都开，π 先写小数 \(texts()) \(d.turnKey ?? "")",d.decimals && d.turnKey == "换成精确值"); d.turnReport(); try test("换成 π \(texts())",texts()[0][1] == "π" && d.turnKey == "换成小数"); d.prefs.mixed = false
        // 工程符号下换成分数，点回计算还是分数
        form(.ratio); for (i,v) in ["2","1","1"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; try await run(); d.turnReport(); try test("500 m 换成分数 \(texts())",texts()[0][1] == "1/2"); d.carry(d.panel.report.rows[0][1]); try expect("1/2"); d.prefs.symbols = false; restart()
        // 小数点设成逗号
        d.prefs.comma = true; try await { form(.ratio); for (i,v) in ["3","1","5"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = v }; try await run() }(); d.turnReport(); try test("逗号小数点 \(texts())",texts()[0][1] == "1,666666667"); d.prefs.comma = false
        // 存进变量、点回计算里的还是原来的数；点的时候写小数，亮出来也写小数
        try await fill(.ratio,["3","1","5"]); d.turnReport(); d.register("A"); try test("存的是 5/3",d.c.memory.read("A").exactly == "5/3")
        d.carry(d.panel.report.rows[0][1]); try test("点回计算，写的是小数 \(d.output ?? "")",d.output == "1.666666667" && d.c.now?.value.exactly == "5/3"); d.flipOutput(); try expect("5/3")
        try await fill(.ratio,["3","1","5"]); d.carry(d.panel.report.rows[0][1]); try expect("5/3")
        // iPad 上键一直在旁边：结果页里「格式」「转换」跟纸上那颗一样，来回换；≈ 只管换成小数。没有可换的，这几颗淡着
        try await fill(.ratio,["3","1","5"]); for k: CWAction in [.page(.format),.key(.flip)] {
            try test("结果页的 \(k) 亮着",d.padTakes(k)); d.padSend(k); try test("\(k) 换成小数 \(texts())",texts()[0][1] == "1.666666667" && d.panel.page == .result)
            d.padSend(k); try test("\(k) 换回来 \(texts())",texts()[0][1] == "5/3" && d.panel.page == .result) }
        try test("写着分数，≈ 亮着",d.padTakes(.approximate)); d.padSend(.approximate); try test("≈ 换成小数 \(texts())",texts()[0][1] == "1.666666667" && !d.padTakes(.approximate)); d.padSend(.approximate); try test("再按不换回去",texts()[0][1] == "1.666666667")
        try await fill(.ratio,["1","2","4"]); try test("得整数 \(texts())，没有可换的",d.turnKey == nil && ![CWAction.page(.format),.key(.flip),.approximate].contains { d.padTakes($0) })
        // 按了 SHIFT 再点纸上那颗，下一颗键照平常
        try await fill(.ratio,["3","1","5"]); d.perform(.shift); d.turnReport(); try test("点了换成小数，SHIFT 收起来",!d.panel.shift)
        // 复制的是眼前看到的写法
        try await fill(.ratio,["3","1","5"]); let exact = d.reportText; d.turnReport(); try test("复制走的也是小数",exact.contains("5/3") && d.reportText.contains("1.666666667") && !d.reportText.contains("5/3"))
        restart(); try await carried()
    }
    /// 结果页上点一个数接着算：页上写成什么样，回到计算那一屏还是什么样，数本身不动
    static func carried() async throws {
        func run() async throws { d.settle(); d.run(); try await finish(); guard d.panel.page == .result else { throw Problem(description:"没算出来 \(d.panel.form.tool.rawValue)：\(d.panel.error ?? "")") } }
        func exact(_ s: String) -> Bool { s.contains { "/√π".contains($0) } }
        typealias Way = (String,() -> Void)
        let ways: [Way] = [("照默认",{}),("Fix 2",{ d.panel.digits = 2; d.panel.prefer(.fixed) }),("Sci 3",{ d.panel.digits = 3; d.panel.prefer(.scientific) }),("Norm 2",{ d.prefs.norm2 = true; d.panel.prefer(.standard) }),
            ("工程计数",{ d.panel.prefer(.engineering) }),("默认写小数",{ d.panel.prefer(.decimal) }),("工程符号",{ d.prefs.symbols = true }),("带分数",{ d.prefs.mixed = true }),("工程符号加带分数",{ d.prefs.symbols = true; d.prefs.mixed = true }),("逗号",{ d.prefs.comma = true }),
            ("数学进小数出",{ d.prefs.io = .mathDecimal }),("单行",{ d.prefs.io = .line }),("单行小数",{ d.prefs.io = .lineDecimal })]
        var odd = [String](), seen = 0, same = 0
        func look(_ name: String) {
            let old = (d.panel,d.prefs,d.c)
            for (way,set) in ways { for turns in 0...2 {
                d.panel = old.0; d.prefs = old.1; d.c = old.2; set(); d.applySettings(); for _ in 0..<turns { d.turnReport() }
                let page = (d.panel,d.c,d.panel.report.rows)
                for (r,row) in page.2.enumerated() { for (c,e) in row.enumerated() where e.number != nil {
                    d.panel = page.0; d.c = page.1; let v = e.number!, was = d.shown(e); d.carry(e); seen += 1
                    let now = d.output ?? "", at = "\(name) \(way) 换 \(turns) 次，第 \(r+1) 行第 \(c+1) 个：页上 \(was)，点回去 \(now)", standard = d.panel.preferred == .standard
                    if d.c.now?.value != v { odd.append(at+"，数变了") }
                    // 计算那一屏该怎么写，在这里另算一遍：照设置的小数、不照 Fix 那些的小数、精确值
                    let plain = d.prefs.tokens(d.prefs.norm.label(v) ?? v.plain), ratio = v.exact?.ratio != nil
                    let set = switch d.panel.preferred { case .standard, .decimal: plain; case .engineering: d.prefs.tokens(v.eng(0,symbol:d.prefs.symbols) ?? v.plain); default: d.prefs.tokens(d.panel.preferred.label(v,digits:d.panel.digits) ?? v.plain) }
                    let can = v.whole || !ratio && (d.prefs.io.linear || v.shape?.pi == true && abs(v.d) >= 1e6) ? nil : ratio ? v.cwRatio(mixed:d.prefs.mixed) : v.cwExact.map(d.prefs.tokens)
                    if now == was { same += 1 }
                    switch e.display {
                    case .verification:                                      // 写的是 True，不是数，照设置
                        let usual = !standard || d.prefs.io.decimal ? set : d.prefs.symbols && !(ratio && !v.whole && d.prefs.mixed) ? d.prefs.tokens(v.eng(0,symbol:true) ?? v.plain) : can ?? plain
                        if now != usual { odd.append(at+"，该写 \(usual)") }
                    case .norm1:                                             // 规定写 Norm 1，回到计算照设置，只是不变成分数
                        let usual = standard && d.prefs.symbols && !d.prefs.io.decimal && !(ratio && !v.whole && d.prefs.mixed) ? d.prefs.tokens(v.eng(0,symbol:true) ?? v.plain) : set
                        if now != usual { odd.append(at+"，该写 \(usual)") }
                    default:                                                 // 跟页上一样。写不下的精确值写十位小数；比 0.01 小的、太大的小数照 Norm 写
                        if now != was && (exact(was) ? can != nil || now != plain : !standard && d.panel.preferred != .decimal || now != plain || abs(v.d) >= 0.01 && abs(v.d) < 1e10) { odd.append(at) }
                    }
                    // 接着按「转换」：头一下换成另一种写法，再一下回到刚才那样
                    guard let can else { continue }
                    let scaled = !exact(now) && standard && d.prefs.symbols && now != plain                                        // 露着工程符号的：先去掉符号，再换精确值
                    d.flipOutput(); let one = d.output ?? ""; d.flipOutput(); let two = d.output ?? ""
                    if scaled ? one != plain || two != can : one != (exact(now) ? set : can) || two != now { odd.append(at+"，转换一下 \(one)，再一下 \(two)") }
                } }
            } }
            d.panel = old.0; d.prefs = old.1; d.c = old.2
        }
        for tool in SciTool.allCases where ![.define,.sheet].contains(tool) { restart(); form(tool); d.toggleExample(); d.settle(); d.run(); try await finish(); if d.panel.page == .result { look(tool.rawValue+"的例子") } }
        for line in ["x/3","sqrt(x)","pi*x","x/7+sqrt(2)","1000*x/3","sin(x)","x/1000","x/100000","1+x/100000"] { restart(); form(.table); for (name,v) in ["起点":"1","终点":"3","步长":"1"] { d.panel.form.entries[d.panel.form.fields.first { $0.name == name }!.id] = v }; d.panel.form.entries["line0"] = line; try await run(); look("函数表 "+line) }
        restart(); form(.table); for (id,i) in [("series",1),("verify",1)] { if let n = d.panel.form.layout.choices.firstIndex(where:{ $0.id == id }) { d.panel.form.choose(n,i) } }
        for (id,v) in ["line0":"x/3","tableX":"1,2,3000","verifyF":"1/3,2/3,1000"] { d.panel.form.entries[id] = v }
        try await run(); try test("核对的格子写着 True",d.panel.report.rows.joined().contains { $0.display == .verification && $0.number != nil }); look("函数表核对")
        for (f,g) in [("1/2","pi/1000"),("x/3","x/100000000"),("sqrt(x)","1/1000")] { restart(); form(.table); for (name,v) in ["起点":"1","终点":"3","步长":"1"] { d.panel.form.entries[d.panel.form.fields.first { $0.name == name }!.id] = v }; d.panel.form.entries["line0"] = f; d.panel.form.entries["line1"] = g; try await run(); try test("两列函数表",d.panel.report.rows[0].count == 3); look("函数表 \(f) 和 \(g)") }
        for text in ["2+2","1000"] { restart(); form(.base); d.panel.form.edit(text); try await run(); look("进制 "+text) }
        for text in ["1/2+i","1/2-sqrt(3)*i","(sqrt(2)+sqrt(3))*i","pi+i/3","100001/100000+i/3"] { restart(); form(.complex); d.panel.form.edit(text); try await run(); look("复数 "+text) }
        for v in [["3","1","5"],["2","1","1"],["1","pi","1"],["1","sqrt(2)+sqrt(3)","1"],["7","1","1"],["1","1/250","1"],["1","7/3000","1"],["3","1000000","1"],["1","297*sqrt(111)","1"],["1","1/100000000","1"],["1","100001/100000","1"],["1","sqrt(2)+sqrt(3)+sqrt(5)","1"],["1","1/3+sqrt(2)","1"],["1","-7/4","1"],["1","ln(2)","1"],["1","10^12","1"],["1","10^(-12)","1"]] { restart(); form(.ratio); for (i,x) in v.enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = x }; try await run(); look("比例 \(v)") }
        for (text,guess) in [("2x-1","1"),("3x-1","1"),("x^2-2","1"),("x-7","1"),("1000x-1","1")] { restart(); form(.solver); d.panel.form.entries[d.panel.form.fields[0].id] = text+"=0"; d.panel.form.entries[d.panel.form.fields[1].id] = guess; try await run(); look("求解 "+text) }
        // 带回来的写法只管这一个数：接着算的、另起一行算的、撤消以后的，都照设置
        func ratio() async throws { restart(); form(.ratio); for (i,x) in ["3","1","5"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = x }; try await run(); d.turnReport(); d.carry(d.panel.report.rows[0][1]); try expect("1.666666667") }
        try await ratio(); say("/5="); try await finish(); try expect("1/3")
        try await ratio(); d.press(.clear); say("1/3="); try await finish(); try expect("1/3")
        try await ratio(); d.hear(.undo); d.press(.clear); say("2/3="); try await finish(); try expect("2/3")
        // 按了 SHIFT 再点纸上的键，SHIFT 收起来
        restart(); form(.polynomial); for (i,x) in ["2","3","4"].enumerated() { d.panel.form.entries[d.panel.form.fields[i].id] = x }; try await run(); d.perform(.shift); try test("SHIFT 亮着",d.panel.shift); d.panel.showRoots(polar:true); try test("切极坐标，SHIFT 收起来",!d.panel.shift)
        d.perform(.shift); d.turnReport(); try test("换成小数，SHIFT 收起来",!d.panel.shift)
        restart(); print("点回去的数看了 \(seen) 个，一字不差的 \(same) 个，不该不一样的 \(odd.count) 个"); odd.prefix(200).forEach { print("  "+$0) }
        try test("点回去的数写法都一样",odd.isEmpty && seen > 2000)
    }
}
