import Foundation

extension SciForm {
    var statisticSymbols: [String] {
        let single = ["n","x̄","σx","sx","σx²","sx²","Σx","Σx²","min x","Q₁","Med","Q₃","max x"]
        if tool == .stats && choice("count") == 0 {
            return single + SciNormal.keys + (choice("standard") == 0 ? [] : ["P(t)","Q(t)","R(t)"])
        }
        let pair = single + ["ȳ","σy","sy","σy²","sy²","Σy","Σy²","min y","Q₁ y","Med y","Q₃ y","max y","Σxy","Σx²y","Σx³","Σx⁴"]
        guard tool == .regression else { return pair }
        let model = choice("model") == 1 ? ["a","b","c","ŷ","x̂₁","x̂₂"] : ["a","b","r","ŷ","x̂"]
        return model + pair
    }

    mutating func insertStatistic(_ symbol: String) {
        guard let i = fields.firstIndex(where:{ $0.id == "statExpression" }) else { return }
        if selected != i { focus(i) }
        if symbol.hasSuffix("(") && SciNormal.keys.contains(symbol) { edit(symbol); return }
        // 估计和标准化是后缀操作，重新选中已有算式时保留刚输入的自变量。
        if symbol == "t" || SciRegression.Fit.estimates.contains(symbol) { replace = false }
        edit("["+symbol+"]")
    }

    func statisticsResult(_ env: SciEnvironment) throws -> SciReport {
        let paired = tool == .regression || choice("count") == 1
        let freq = choice("frequency") == 0 ? entries["freq"] ?? "" : ""
        let weighted = !freq.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        let limit = statsRowLimit(for:entries)
        func list(_ source: String) throws -> [Double] {
            try SciData.checked(source,limit:limit).map { try env.value($0).d }
        }
        let xs = try list(entries["line0"] ?? ""), weights = try weighted ? list(freq) : []
        let stats = try SciStats(xs,frequencies:weights)
        let ys = try paired ? list(entries["line1"] ?? "") : []
        if paired && ys.count != xs.count { throw CalcWoe(say:"x 和 y 的个数应相同。") }
        // 第 81–84 页，回归计算式可同时调用同一批数据的求和、均值和回归系数。
        func summary() throws -> SciReport {
            var out = SciReport()
            try out.scalar("n",Double(stats.n))
            try out.statistics(stats,"x")
            out.note = "σ 为总体标准差，s 为样本标准差。"
            if paired {
                try out.statistics(SciStats(ys,frequencies:weights),"y")
                try out.scalar("Σxy",stats.weighted { xs[$0]*ys[$0] })
                try out.scalar("Σx²y",stats.weighted { xs[$0]*xs[$0]*ys[$0] })
                try out.scalar("Σx³",stats.moment(3)); try out.scalar("Σx⁴",stats.moment(4))
            }
            return out
        }
        var out = SciReport()
        var regression: SciRegression.Fit?, standardT: Double?
        if tool == .stats {
            out = try summary()
            let z = choice("standard")
            let input = entries[z == 1 ? "normalX" : "normalT"] ?? ""
            if !paired, z != 0, !input.isEmpty || choice("additional") == 0 {
                let x = try env.value(input).d
                let t = try z == 1 ? stats.standardized(x) : x
                standardT = t
                try out.scalar("t",t)
                for f in SciNormal.allCases { try out.scalar(f.rawValue+"(t)",f.probability(t)) }
            }
        } else {
            let model = SciRegression.allCases[choice("model")], international = choice("order") == 1
            let fit = try stats.fit(ys,model)
            regression = fit
            let cn = !international && (model == .linear || model == .quadratic)
            out.note = "y = "+model.equation(international)
            try out.scalar("a",cn ? fit.c ?? fit.slope : fit.intercept)
            try out.scalar("b",cn && model == .linear ? fit.intercept : fit.slope)
            if let c = fit.c { try out.scalar("c",cn ? fit.intercept : c) }
            if let r = fit.correlation { try out.scalar("r",r) }
            if let x = entries["predict"], !x.isEmpty { try out.scalar("ŷ",fit.predict(env.value(x).d)) }
            if let y = entries["estimate"], !y.isEmpty {
                let roots = try fit.estimate(env.value(y).d)
                let first = model == .quadratic ? "x̂₁" : "x̂"
                for (i,x) in roots.enumerated() { try out.scalar(i == 0 ? first : "x̂₂",x) }
            }
        }
        if choice("additional") == 1 {
            var formula = entries["statExpression"] ?? ""
            var standalone = [String:Double]()
            if !paired { formula = formula.replacingOccurrences(of:"[t]",with:"𝑡") }
            if regression != nil {
                for symbol in SciRegression.Fit.estimates {
                    formula = formula.replacingOccurrences(of:"[\(symbol)]",with:symbol)
                }
            }
            func substitute(_ report: SciReport) {
                for row in report.rows {
                    guard let key = row.first?.text, let number = row.last?.number else { continue }
                    if SciRegression.Fit.estimates.contains(key) {
                        standalone[key] = number.d
                        continue
                    }
                    formula = formula.replacingOccurrences(of:"[\(key)]",with:"("+(number.exactly ?? String(number.d))+")")
                }
            }
            substitute(out)
            if tool == .regression, formula.contains("[") { try substitute(summary()) }
            guard !formula.contains("[") else { throw CalcWoe(say:"算式中有当前数据不能得到的统计量。") }
            if let regression {
                formula = try regression.applyingEstimates(formula,standalone:standalone,env:env)
            } else if !paired {
                formula = try stats.applyingNormal(formula,standalone:standardT,env:env)
            }
            let v = try env.value(formula)
            out.rows.insert([.init("计算"),.init(v)],at:0)
            out.ans = v
        }
        return out
    }

    func distributionResult(_ env: SciEnvironment) throws -> SciReport {
        let raw = values
        var out = SciReport()
        func number(_ i: Int) throws -> Double {
            guard !raw[i].isEmpty else { throw CalcWoe(say:"请填写 \(fields[i].name)。") }
            return try env.value(raw[i]).d
        }
        switch tool {
        case .normalPD: try out.scalar("f(x)",SciProbability.normalPDF(number(0),number(1),number(2)))
        case .normalCD: try out.scalar("P",SciProbability.normalCD(number(0),number(1),number(2),number(3)))
        case .inverseNormal:
            let p = try number(0), mu = try number(1), sigma = try number(2)
            guard sigma > 0 else { throw CalcWoe(say:"标准差 σ 必须大于 0。") }
            if p == 0 || p == 1 { out.put("x",p == 0 ? "−∞" : "+∞") }
            else { try out.scalar("x",SciProbability.inverseNormal(p,mu,sigma)) }
        default:
            let cd = [.binomialCD,.poissonCD].contains(tool)
            let bin = [.binomialCD,.binomialPD].contains(tool)
            let n = try number(1), p = try bin ? number(2) : 0
            let xs = try SciData.checked(raw[0],limit:45)
            func probability(_ x: Double) throws -> Double {
                try bin ? SciProbability.binomial(x,n,p,cd) : SciProbability.poisson(x,n,cd)
            }
            // 共享参数有误时给出参数提示。只有某行 x 越界时依然展示其余行的概率。
            _ = try probability(0)
            out.header = ["x", cd ? "P(X ≤ x)" : "P(X = x)"]
            for item in xs {
                do {
                    let x = try env.value(item)
                    out.rows.append([.init(x),try .numeric(probability(x.d))])
                } catch {
                    if xs.count == 1 { throw error }
                    out.rows.append([.init(item),.init("错误")])
                }
            }
        }
        if out.rows.count == 1 { out.ans = out.rows[0].last?.number }
        return out
    }
}
