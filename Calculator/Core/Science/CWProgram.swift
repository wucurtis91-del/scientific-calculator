import Foundation

enum CWRelation: String, Hashable, Sendable, CaseIterable {
    case equal = "=", notEqual = "≠", less = "<", greater = ">", atMost = "≤", atLeast = "≥"
    fileprivate var direction: Int {
        switch self { case .equal: 0; case .notEqual: 2; case .less, .atMost: -1; case .greater, .atLeast: 1 }
    }
    fileprivate func holds(_ a: CalcValue, _ b: CalcValue) -> Bool {
        let order: Int
        // 精确分数和根式先相减，避免大整数只差 1 却被 Double 合并。
        if let lhs = a.exact, let rhs = b.exact, let delta = lhs.plus(rhs.negated), let d = delta.double {
            order = delta.zero ? 0 : (d < 0 ? -1 : 1)
        } else {
            let diff = a.d - b.d
            let epsilon = 8 * max(a.d.ulp,b.d.ulp)
            order = abs(diff) <= epsilon ? 0 : (diff < 0 ? -1 : 1)
        }
        switch self {
        case .equal: return order == 0
        case .notEqual: return order != 0
        case .less: return order < 0
        case .greater: return order > 0
        case .atMost: return order <= 0
        case .atLeast: return order >= 0
        }
    }
}

enum CWMark: Hashable, Sendable {
    case convert(Int,Bool), dms, relation(CWRelation), quotient, engineering(Int), store, next, angle(CalcAngle), random
    static let prefixes = [-15:"f", -12:"p", -9:"n", -6:"µ", -3:"m", 0:"", 3:"k", 6:"M", 9:"G", 12:"T", 15:"P", 18:"E"]
    var text: String {
        switch self {
        case .convert(let i,let reverse):
            SciConversion.all.indices.contains(i) ? " "+SciConversion.all[i].label(reverse)+" " : "?"
        case .relation(let r): r.rawValue
        case .dms: "°"
        case .quotient: "÷R"
        case .store: "→"
        case .next: ":"
        case .engineering(let n): Self.prefixes[n] ?? "×10^\(n)"
        case .angle(let a): a == .degree ? "°" : (a == .radian ? "ʳ" : "ᵍ")
        case .random: "Ran#"
        }
    }
    var infixMark: Bool {
        switch self { case .relation, .quotient, .store, .next: true; default: false }
    }
    var postfix: Bool {
        switch self { case .angle, .engineering: true; default: false }
    }
    func apply(to value: CalcValue, in unit: CalcAngle) throws -> CalcValue {
        switch self {
        case .convert(let index,let reverse):
            guard SciConversion.all.indices.contains(index) else { throw CalcWoe(say:"请检查符号位置。") }
            return try .scalar(SciConversion.all[index].apply(value.d,reverse))
        case .angle(let source):
            func half(_ angle: CalcAngle) -> CalcValue { angle == .radian ? .pi : CalcValue(.init(whole:Int128(angle.half))) }
            return try value.times(half(unit)).over(half(source))
        case .engineering(let exponent):
            guard Self.prefixes[exponent] != nil, let v = CalcRatio.ten.to(exponent) else {
                throw CalcWoe(say:"工程符号超出范围。")
            }
            return try value.times(CalcValue(v))
        default: throw CalcWoe(say:"请检查符号位置。")
        }
    }
}

enum CWExtra: Hashable, Sendable {
    case normal, truth(Bool), coordinate(CWCoordinate), remainder(CalcValue), fraction(Int64,Int64,Int64?)
    var divisor: Int64? {
        guard case .fraction(let a,let b,_) = self else { return nil }
        var g = abs(a), r = b
        while r != 0 { (g,r) = (r,g%r) }
        guard g > 1 else { return nil }
        if g % 2 == 0 { return 2 }
        var f: Int64 = 3
        while f*f <= g { if g % f == 0 { return f }; f += 2 }
        return g
    }
}

extension CalcAtom {
    var relation: CWRelation? {
        if case .sign(.cw(.relation(let op))) = self { return op }
        return nil
    }
}

struct CWProgram {
    let angle: CalcAngle
    let ans: CalcValue?
    let memory: CalcMemory
    private func error(_ message: String, _ at: Int) -> CalcFault { .init(say:message,spot:.init(at:at)) }

    private func read(_ row: CalcRow, offset: Int = 0) throws -> CalcValue {
        do {
            let v = try Calc.value(row,angle:angle,ans:ans,memory:memory)
            return try memory.checked(v)
        } catch let f as CalcFault {
            var spot = f.spot
            if spot.path.isEmpty { spot.at += offset }
            else { spot.path[0] = .init(i:spot.path[0].i + offset, slot:spot.path[0].slot) }
            throw CalcFault(say:f.say,spot:spot)
        } catch let w as CalcWoe { throw error(w.say,offset+row.count) }
    }

    private func coordinate(_ row: CalcRow) throws -> CWCoordinate? {
        guard row.count == 1 else { return nil }
        let parts: [CalcRow], f: CalcCall, template: Bool
        switch row[0] {
        case .template(let key,let fields) where key == .pol || key == .rec:
            (f,parts,template) = (key,fields,true)
        case .call(let key,let body) where key == .pol || key == .rec:
            (f,parts,template) = (key,body.split(separator:.sign(.comma),omittingEmptySubsequences:false).map(Array.init),false)
        default: return nil
        }
        guard parts.count == 2 else { throw error("坐标转换需要两个参数。",1) }
        func field(_ k: Int) throws -> CalcValue {
            do { return try read(parts[k],offset:template || k == 0 ? 0 : parts[0].count+1) }
            catch let fault as CalcFault {
                var spot = fault.spot
                spot.path.insert(.init(i:0,slot:template ? k : 0),at:0)
                throw CalcFault(say:fault.say,spot:spot)
            }
        }
        do { return try .init(polar:f == .pol,a:field(0),b:field(1),unit:angle,memory:memory) }
        catch let issue as CalcWoe { throw error(issue.say,1) }
    }
    func execute(_ input: CalcRow, verify: Bool, manual: Bool) throws -> (Calculator.Past,String?) {
        let relations = input.indices.filter { input[$0].relation != nil }
        if verify {
            guard !relations.isEmpty else { throw error("用 =、≠、<、≤、> 或 ≥ 连接要验证的式子。",input.count) }
            var direction = 0, a = try read(Array(input.prefix(relations[0]))), yes = true
            for (k,i) in relations.enumerated() {
                guard let op = input[i].relation else { throw error("请检查关系符。",i) }
                if op.direction != 0 {
                    guard direction == 0 || direction == op.direction else { throw error("不等号方向须一致，≠ 只能与 = 连用。",i) }
                    direction = op.direction
                }
                let end = k+1 < relations.count ? relations[k+1] : input.count
                let b = try read(Array(input[(i+1)..<end]),offset:i+1)
                yes = yes && op.holds(a,b)
                a = b
            }
            return (.init(row:input,value:.init(yes ? .one : .zero),extra:.truth(yes)),nil)
        }
        if let i = relations.first { throw error("先在工具里开启运算验证。",i) }
        var row = input, target: String?
        if let i = row.firstIndex(of:.sign(.cw(.store))) {
            guard i+2 == row.count, case .sign(.variable(let name)) = row[i+1], CalcMemory.names.contains(name) else {
                throw error("箭头后只填一个变量。",i+1)
            }
            target = name
            row = Array(input.prefix(i))
        }
        let value: CalcValue
        var extra = CWExtra.normal
        if let point = try coordinate(row) {
            value = point.first
            extra = .coordinate(point)
        } else {
            let (number,remainder) = try Calc.result(row,angle:angle,ans:ans,memory:memory)
            value = number
            if let remainder { extra = .remainder(remainder) }
            else if manual, let fraction = rawFraction(row,value) { extra = fraction }
        }
        return (.init(row:input,value:value,extra:extra),target)
    }

    // 只从输入恢复分母，不再计算可能包含随机数的分子。
    private func rawFraction(_ row: CalcRow,_ value: CalcValue) -> CWExtra? {
        guard let r = value.exact?.ratio else { return nil }
        func denominator(_ digits: CalcRow) -> Int128? {
            var d: Int128 = 0
            for t in digits {
                guard case .sign(.digit(let v)) = t, d < 1_000_000_000 else { return nil }
                d = 10*d + Int128(v)
            }
            return d == 0 ? nil : d
        }
        var d: Int128 = 1
        if let i = row.firstIndex(of:.sign(.div)), let n = denominator(Array(row.dropFirst(i+1))) { d = n }
        else {
            var multiply = false
            for a in row {
                if a.is(.add) || a.is(.sub) { multiply = false; continue }
                if a.is(.mul) { multiply = true; continue }
                if case .frac(_,let bottom) = a, let n = denominator(bottom) {
                    var b = d, q = n
                    while q != 0 { (b,q) = (q,b%q) }
                    d = (multiply ? d : d/b)*n
                    if d >= 10_000_000_000 { return nil }
                }
            }
        }
        guard d > 1, d%r.d == 0, let n = CalcRatio.times(r.n,d/r.d), abs(n) < 10_000_000_000 else { return nil }
        return .fraction(Int64(n),Int64(d),nil)
    }
}

extension CalcMemory {
    func checked(_ v: CalcValue) throws -> CalcValue {
        guard cw else { return v }
        guard abs(v.d) < 1e100 else { throw CalcWoe(say:"计算结果超出 10⁹⁹ 数量级。") }
        return abs(v.d) < 1e-99 && v.d != 0 ? .init(.zero) : v
    }
}
