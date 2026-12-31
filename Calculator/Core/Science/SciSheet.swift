import Foundation

/// 只解析本机表格的 A1:E45 地址和范围命令，不执行脚本。先处理依赖，再用计算器求值。
struct SciSheet {
    let cells: [String:String], env: SciEnvironment
    init(_ cells: [String:String],_ env: SciEnvironment) {
        self.cells = cells.filter { !$0.value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
        self.env = env
    }

    // 这里的字节是计算器输入记号，
    // 不是 Swift 字符串的 UTF-8 长度。Sum(、√( 等命令连同左括号只计一次。
    static let capacity = 2_380
    static let maxInput = 49
    private static let commandRE: NSRegularExpression? = {
        let functions = CalcCall.allCases.map(\.rawValue) + ["√","sqrt","∛","Sum","Mean","Min","Max"]
        let tokens = functions.map { $0+"(" } + ["Ans","pi","nPr","nCr","×10^"]
        let pattern = tokens.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator:"|")
        return try? NSRegularExpression(pattern:pattern,options:.caseInsensitive)
    }()

    static func inputBytes(_ source: String) throws -> Int {
        let text = source.filter { !$0.isWhitespace }
        return try replace(commandRE,in:text) { _,_ in "@" }.count
    }

    static func remainingBytes(_ cells: [String:String]) throws -> Int {
        var remaining = capacity
        for id in cells.keys.sorted() {
            let raw = (cells[id] ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            if raw.isEmpty { continue }
            _ = try address(id)
            let count = try inputBytes(raw)
            guard count <= maxInput else { throw CalcWoe(say:"\(id)  单格最多输入 49 字节。") }
            remaining -= raw.hasPrefix("=") ? count+15 : 14
        }
        guard remaining >= 0 else { throw CalcWoe(say:"表格容量为 2,380 字节，请减少数据或缩短公式。") }
        return remaining
    }

    private static let ref = #"\$?[A-Z]\$?[0-9]+"#
    // 数字后可省略乘号，如 2A1。保留科学计数法 2E3，E 列遇到这种歧义用 2×E3。
    private static let standalone = #"(?<![A-Za-z])(?!(?<=[0-9.])E[0-9])"# + ref
    private static let addressRE = try? NSRegularExpression(pattern:standalone,options:.caseInsensitive)
    private static let formulaRE = try? NSRegularExpression(
        pattern:#"(Sum|Mean|Min|Max)\(\s*"# + ref + #"\s*:\s*"# + ref + #"\s*\)|"# + standalone,
        options:.caseInsensitive)
    private static let out = CalcWoe(say:"格子地址应在 A1 到 E45 之间。")
    static func address(_ ref: String) throws -> (Int,Int) {
        let s = ref.uppercased().filter { $0 != "$" }
        guard let ch = s.first, let col = "ABCDE".firstIndex(of:ch), let row = Int(s.dropFirst()), (1...45).contains(row) else { throw out }
        return ("ABCDE".distance(from:"ABCDE".startIndex,to:col),row)
    }
    static func label(_ c: Int,_ r: Int,_ freezeC: Bool = false,_ freezeR: Bool = false, markInvalid: Bool = false) throws -> String {
        let validC = (0..<5).contains(c), validR = (1...45).contains(r)
        guard markInvalid || validC && validR else { throw out }
        let column = validC ? String(Array("ABCDE")[c]) : "?", row = validR ? String(r) : "?"
        return (freezeC ? "$" : "") + column + (freezeR ? "$" : "") + row
    }
    private static func replace(_ regex: NSRegularExpression?, in text: String, mapper: (String,Character?) throws -> String) throws -> String {
        guard let re = regex else { throw out }
        let s = text as NSString, matches = re.matches(in:text,range:NSRange(location:0,length:s.length))
        var result = "", at = 0
        for match in matches {
            result += s.substring(with:NSRange(location:at,length:match.range.location-at))
            result += try mapper(s.substring(with:match.range),result.last)
            at = NSMaxRange(match.range)
        }
        return result + s.substring(from:at)
    }
    // 2B1 位移到 E 列写成 2(E1)，否则计算器会把 2E1 读成二十。不补乘号，6÷2B1 先算的是 2B1。
    static func reference(_ name: String, after previous: Character?) -> String {
        guard name.hasPrefix("E"), let previous, previous.isNumber || previous == "." else { return name }
        return "("+name+")"
    }
    static func shift(_ text: String, down: Int, right: Int, markInvalid: Bool = false) throws -> String {
        try replace(addressRE,in:text) { cell,previous in
            let (c,r) = try address(cell)
            let fc = cell.first == "$", fr = cell.dropFirst().contains("$")
            let name = try label(fc ? c : c+right, fr ? r : r+down,fc,fr,markInvalid:markInvalid)
            return reference(name,after:previous)
        }
    }

    func values(only selection: [String]? = nil) throws -> [String:CalcValue] {
        _ = try Self.remainingBytes(cells)
        return try evaluateDependencies(only:selection)
    }

    private enum ReferenceFailure: Error { case shiftedOutside }
    // 分离依赖图求值与机器容量校验，便于在底层独立压测全部 225 个地址的引用链。
    func evaluateDependencies(only selection: [String]? = nil) throws -> [String:CalcValue] {
        var memo = [String:CalcValue](), stack = Set<String>()
        func lookup(_ id: String) throws -> CalcValue {
            try CalcRoom.check()
            if let v = memo[id] { return v }
            guard var text = cells[id] else { return .init(.zero) }
            guard stack.insert(id).inserted else { throw CalcWoe(say:"\(id) 循环引用了自己。") }
            defer { stack.remove(id) }
            text = text.trimmingCharacters(in:.whitespacesAndNewlines)
            let formula = text.hasPrefix("=")
            if formula { text.removeFirst() }
            // 复制越界时错误沿依赖传播，其他单元格仍可计算。
            if formula, text.contains("?"), text.range(of:#"\?(?:\?|\$?[0-9]+)|[A-E]\?"#,options:.regularExpression) != nil {
                throw ReferenceFailure.shiftedOutside
            }
            var slips = [CalcValue]()
            let expr = try Self.replace(Self.formulaRE,in:text) { token,_ in
                let token = token.uppercased().filter { !$0.isWhitespace }
                let value: CalcValue
                if let p = token.firstIndex(of:"(") {
                    let coords = token[token.index(after:p)...].dropLast().split(separator:":").map(String.init)
                    let (c1,r1) = try Self.address(coords[0]), (c2,r2) = try Self.address(coords[1])
                    guard c1 <= c2, r1 <= r2 else { throw CalcWoe(say:"范围请从左上角写到右下角。") }
                    var data = [CalcValue]()
                    for r in r1...r2 { for c in c1...c2 { data.append(try lookup(Self.label(c,r))) } }
                    switch token[..<p] {
                    case "MIN": value = data.min { SciData.order($0,$1) < 0 }!
                    case "MAX": value = data.max { SciData.order($0,$1) < 0 }!
                    case "MEAN": value = try data.reduce(CalcValue(.zero)) { try $0.plus($1) }.over(.scalar(Double(data.count)))
                    default: value = try data.reduce(CalcValue(.zero)) { try $0.plus($1) }
                    }
                } else {
                    let (c,r) = try Self.address(token)
                    value = try lookup(Self.label(c,r))
                }
                // 原样交过去。先写成十几位的字再读回来，1/(A1−e) 会从除以 0 变成一个很大的数
                slips.append(value)
                return UnicodeScalar(Calculator.slip+slips.count-1).map { String(Character($0)) } ?? "?"
            }
            do {
                let raw = try env.value(expr,slips:slips)
                // 常数先固定至十位有效数字，再给引用者使用。公式本身保留完整计算精度。
                let result = try formula ? raw : CWRounding.normal.apply(raw)
                memo[id] = result
                return result
            } catch let w as CalcFault { throw CalcWoe(say:"\(id)  \(w.say)") }
        }
        for key in selection ?? cells.keys.sorted() {
            _ = try Self.address(key)
            do { _ = try lookup(key) }
            catch ReferenceFailure.shiftedOutside {
                // 单格确认及区域填充不能写入损坏的常数。整表报告中缺少数值的已填格显示 ERROR。
                if selection != nil { throw Self.out }
            }
        }
        return memo
    }
}
