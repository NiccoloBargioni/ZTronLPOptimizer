import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// Reviewer's measurement for PRE-10.4 (not a finding): the reduced problem of P5 solved by
/// the simplex, the engine's pair expanded, and for every planted slack |d_j| × the distance
/// of x_j from the bound the sign of d_j asks; beside it the reduced row's own
/// complementarity error |y_i| × (distance of r from the widened bound).
@Suite struct ReviewPRE104EngineMeasure {
    static func base(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    @Test(arguments: [Simplex.Method.dual, .primal])
    func measureEnginePairs(_ method: Simplex.Method) async throws {
        let sets: [(String, Presolve.Options)] = [
            ("P5", Presolve.Options(rules: [.slackColumns])),
            ("all+P5", Presolve.Options(rules: Presolve.Options.Rules.all.union(.slackColumns))),
        ]
        for (name, options) in sets {
            var worstProduct = 0.0, worstDistance = 0.0, worstReducedRow = 0.0, worstRatio = 0.0
            var withDual = 0, slacks = 0, notOptimal = 0, offBound = 0
            for seed in UInt64(0)..<100 where seed % 5 != 4 {
                let planted = InstanceGenerator.planted(Self.base(seed), columns: 4, seed: seed, kinds: [.slack])
                let lp = planted.lp
                let pre = Presolve.run(lp, options: options)
                guard case .reduced = pre.outcome else { continue }
                let analysis = try await Simplex(method, presolve: false).solve(pre.reduced)
                guard analysis.status == .optimal, let xr = analysis.primal, let yr = analysis.dual else {
                    notOptimal += 1
                    continue
                }
                let x = pre.expandPrimal(xr)
                let y = pre.expandDual(yr)
                let d = lp.reducedCosts(forDuals: y)
                let removed = Set(0..<lp.n).subtracting(pre.columnOrigin.map { Int($0) })
                let act = lp.rowActivity(x)
                for column in planted.plantedColumns where column.kind == .slack && removed.contains(column.index) {
                    let j = column.index
                    let i = column.row!
                    slacks += 1
                    var distance = 0.0
                    if d[j] > 1e-9 { distance = x[j] - lp.xl[j] } else if d[j] < -1e-9 { distance = lp.xu[j] - x[j] } else { continue }
                    withDual += 1
                    if distance != 0 { offBound += 1 }
                    let product = abs(d[j]) * distance
                    worstDistance = max(worstDistance, distance)
                    worstProduct = max(worstProduct, product)
                    // The original row's activity without the slack, against the widened bound the
                    // slack's bound supplies: the reduced row's own complementarity error.
                    let r = act[i] - lp.a.values[lp.a.colStart[j]] * x[j]
                    let a = lp.a.values[lp.a.colStart[j]]
                    let supplied = d[j] < 0 ? lp.xu[j] : lp.xl[j]
                    let w = (y[i] > 0 ? lp.rl[i] : lp.ru[i]) - a * supplied
                    let reducedRow = abs(y[i]) * abs(r - w)
                    worstReducedRow = max(worstReducedRow, reducedRow)
                    if reducedRow > 0 { worstRatio = max(worstRatio, product / reducedRow) }
                }
            }
            print("MEASURE \(method) \(name): slacks \(slacks), |d|>1e-9 \(withDual), off their bound \(offBound), worst distance \(worstDistance), worst |d|*distance \(worstProduct), worst reduced-row |y|*|r-w| \(worstReducedRow), worst ratio \(worstRatio), not optimal \(notOptimal)")
        }
    }
}
