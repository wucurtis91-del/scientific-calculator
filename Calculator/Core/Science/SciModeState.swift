import Foundation

extension CalcValue {
    /// 显示受十位限制。跨单元格或变量复用时，不能把可精确表示的长分数先改写为 Double。
    var modeStorageText: String {
        if let exactly { return exactly }
        guard let q = exact?.ratio else { return String(d) }
        return q.d == 1 ? String(q.n) : "\(q.n)/\(q.d)"
    }
}

/// 同名分布参数及统计的原始列在同一计算器内共享。只传递成功计算过的输入。
struct SciModeMemory: Sendable {
    struct Value: Sendable {
        let text: String, version: Int
    }
    var entries = [String:Value]()
    var version = 0
}

struct SciTrials: Sendable {
    let seed: Int, metric: Int, output: Int
    let draws: [[Int]]
}

extension SciForm {
    private var sharedKeys: [String:String] {
        let names: [String]
        switch tool {
        case .stats,.regression:
            return ["line0":"dataX","line1":"dataY","freq":"frequency"]
        case .normalPD: names = ["x","mu","sigma"]
        case .normalCD: names = ["lower","upper","mu","sigma"]
        case .inverseNormal: names = ["area","mu","sigma"]
        case .binomialPD,.binomialCD: names = ["discreteX","n","p"]
        case .poissonPD,.poissonCD: names = ["discreteX","lambda"]
        default: return [:]
        }
        return Dictionary(uniqueKeysWithValues:zip(layout.fields.map(\.id),names))
    }

    mutating func prepare(_ history: SciHistory) {
        let shared = history.shared
        guard !canRestore, sharedVersion < shared.version else { return }
        let keys = sharedKeys
        guard !keys.isEmpty else { return }
        // 单变量没有配对的 y，可以给空白回归表预填 x，但不能冲掉已有的成对草稿。
        if tool == .regression, let y = shared.entries["dataY"], y.version > sharedVersion, y.text.isEmpty,
           grid != nil || ["line0","line1","freq"].contains(where:{ !(entries[$0] ?? "").isEmpty }) {
            sharedVersion = shared.version
            return
        }
        for (id,key) in keys {
            var last = shared.entries[key]
            if key == "discreteX", let x = shared.entries["x"], x.version > (last?.version ?? 0) { last = x }
            guard let last, last.version > sharedVersion else { continue }
            closeGrid()
            entries[id] = last.text
            if tool == .stats, id == "line1", !last.text.isEmpty { choose(0,1) }
            // 频数与样本是一批数据。上次关闭过频数时，不能把有权样本悄悄改算成等权。
            if id == "freq", !last.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
               let index = layout.choices.firstIndex(where:{ $0.id == "frequency" }) {
                choose(index,0)
            }
        }
        sharedVersion = shared.version
    }

    mutating func record(_ result: SciReport, history: inout SciHistory, calc: inout Calculator) {
        let context = SciEnvironment(angle:calc.angle,memory:calc.memory,ans:calc.ans)
        if let z = result.complexValue {
            calc.rememberComplex(z,storing:result.variable)
        } else if let v = result.ans {
            calc.remember(v)
            if let key = result.variable { calc.memory.values[key] = v }
        }
        if !result.registerValues.isEmpty { confirmElements(result.registerValues) }
        if let values = result.sheet {
            sheetTools.values = values
            sheetTools.previewError = nil
        }
        if tool == .table { tableEdit = nil }
        if let xs = result.tableInputs { entries["tableX"] = xs }
        if let end = result.tableEnd { calc.memory.values["x"] = end }
        if let samples = result.trials { trials = samples }
        if let rhs = result.rightHandSide { rightHandSide = rhs }

        let keys = sharedKeys
        guard !keys.isEmpty, !canRestore else { return }
        var data = entries
        grid?.write(into:&data)
        let version = history.shared.version + 1
        for (id,key) in keys {
            let raw = layout.fields.first { $0.id == id }.map { data[id] ?? $0.initial } ?? ""
            var shared = raw
            if raw.lowercased().contains("ans") || raw.contains(where:{ $0 == "𝐸" || CalcMemory.names.contains(String($0)) }) {
                // 使用刚才求值时的 Ans 和变量，将该次的数值带到其他模式。
                shared = SciData.split(raw).map { token in
                    guard let v = try? context.value(token) else { return token }
                    return v.modeStorageText
                }.joined(separator:",")
            }
            let value = SciModeMemory.Value(text:shared,version:version)
            history.shared.entries[key] = value
            if key == "discreteX", SciData.split(raw).count == 1 { history.shared.entries["x"] = value }
        }
        history.shared.version = version
        sharedVersion = version
    }
}

extension SciForm {
    func simulate(_ runs: Int) throws -> SciReport {
        let dice = tool == .dice, count = choice(dice ? "dice" : "coins")+1
        let metric = choice("metric"), output = choice("output"), seed = choice("seed")
        var state = UInt64(seed)
        // 同学之间可在本应用复现三组试验。更换视图、统计口径沿用同一组投掷。
        func toss() -> Int {
            let sides = dice ? 6 : 2
            let value: Int
            if seed == 0 { value = Int.random(in:0..<sides) }
            else {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                value = Int((state >> 32) % UInt64(sides))
            }
            return dice ? value+1 : value
        }
        let draws: [[Int]]
        if let trials, trials.seed == seed, trials.draws.count == runs, trials.draws.first?.count == count,
           trials.metric != metric || trials.output != output {
            draws = trials.draws
        } else {
            draws = (0..<runs).map { _ in (0..<count).map { _ in toss() } }
        }
        var out = SciReport()
        out.trials = SciTrials(seed:seed,metric:metric,output:output,draws:draws)
        let diff = dice && count == 2 && metric == 1
        let label = dice ? diff ? "点数差" : count == 1 ? "点数" : "点数和" : "正面"
        let lo = dice && !diff ? count : 0, hi = dice ? diff ? 5 : 6*count : count
        var counts = Array(repeating:0,count:hi+1)
        for (i,sample) in draws.enumerated() {
            let x = diff ? abs(sample[0]-sample[1]) : sample.reduce(0,+)
            counts[x] += 1
            if output == 1 {
                let faces = sample.map { dice ? String($0) : $0 == 1 ? "正" : "反" }
                var row = [String(i+1)] + faces
                if count > 1 || !dice { row.append(String(x)) }
                out.rows.append(row.map(SciEntry.init))
            }
        }
        if output == 1 {
            out.header = ["次数"] + (1...count).map { "#\($0)" }
            if count > 1 || !dice { out.header.append(label) }
        } else {
            out.header = [label,"频数","频率"]
            for i in lo...hi {
                out.rows.append([.init(String(i)),.init(String(counts[i])),try .numeric(Double(counts[i])/Double(runs))])
            }
        }
        return out
    }
}
