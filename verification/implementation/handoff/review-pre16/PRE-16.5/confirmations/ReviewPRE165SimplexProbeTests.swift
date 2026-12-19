// Review of PRE-16.5 (statuses through a merge of duplicate columns): probes through the
// simplex. The reduced problem of P8 is solved with the presolve off, its basis expanded in
// the form the engine uses (duals and point), and the problem as given re-solved from it.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport



private func dense(
    _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: 0, sense: .minimize,
        xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [], names: nil)
}

private func onItsBound(_ s: BasisStatus, _ v: Double, _ l: Double, _ u: Double) -> Bool {
    switch s {
    case .basic: return true
    case .atLower: return v == l
    case .atUpper: return v == u
    case .fixed: return l == u && v == l
    case .free: return l == -inf && u == inf && v == 0
    }
}

/// What the expansion of the engine's reduced answer gives on `lp`: (basic count, columns off
/// the bound their status names, worst reduced cost against its status, iterations of the
/// re-solve from the expanded basis, objective gap of the re-solve).
private func probe(_ lp: CompiledLP, rules: Presolve.Options.Rules) async throws -> (
    merged: Int, basic: Int, off: Int, worstDual: Double, iterations: Int, gap: Double, statuses: [BasisStatus]
)? {
    let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
    guard pre.outcome == .reduced else { return nil }
    let through = try await Simplex(.dual, presolve: false).solve(pre.reduced)
    guard let x = through.primal, let y = through.dual, through.status == .optimal else { return nil }
    let expanded = pre.expandBasis(through.basis, duals: y, primal: x)
    let point = pre.expandPrimal(x)
    let duals = pre.expandDual(y)
    let d = lp.reducedCosts(forDuals: duals)
    var off = 0
    var worst = 0.0
    for j in 0..<lp.n {
        if !onItsBound(expanded.status[j], point[j], lp.xl[j], lp.xu[j]) { off += 1 }
        switch expanded.status[j] {
        case .basic, .free: worst = max(worst, abs(d[j]))
        case .atLower: worst = max(worst, -d[j])
        case .atUpper: worst = max(worst, d[j])
        case .fixed: break
        }
    }
    var context = SolveContext()
    context.warmStart = .basis(expanded)
    let again = try await Simplex(.dual, presolve: false).solve(lp, context: context)
    let gap = abs((again.objectiveValue ?? .nan) - (through.objectiveValue ?? .nan))
    return (
        pre.statistics.fired(.duplicateColumns), expanded.status.filter { $0 == .basic }.count, off, worst,
        again.iterations, gap, expanded.status
    )
}

@Suite struct ReviewPRE165SimplexProbeTests {
    static let p8 = Presolve.Options.Rules([.duplicateColumns])
    static let allP8 = Presolve.Options.Rules.all.union([.duplicateColumns])

    /// λ = −2: x1's column is −2 times x0's, c1 = −2·c0. z = x0 − 2·x1 in [−7, 9]; the
    /// optimum z = −1 leaves x0 below its bound, so x0 goes to 1 and x1 = 1 is basic.
    @Test(arguments: [p8, allP8])
    func aNegativeRatioThroughTheEngine(_ rules: Presolve.Options.Rules) async throws {
        let lp = dense(
            [[1, -2, 1], [2, -4, -1]], rl: [4, -inf], ru: [inf, 10], c: [3, -6, 1], xl: [1, 0.5, 0], xu: [10, 4, 5])
        guard let r = try await probe(lp, rules: rules) else {
            Issue.record("no probe")
            return
        }
        print("PRE-16.5 review, λ = −2, \(rules == Self.p8 ? "P8" : "all+P8"): \(r)")
        #expect(r.merged >= 1 && r.basic == lp.m && r.off == 0 && r.worstDual <= 1e-9 && r.iterations == 0 && r.gap <= 1e-9, "\(r)")
    }

    /// A free merged column x⁺ − x⁻ (both ≥ 0, ratio −1, costs 1 and −1): z = −3 at the optimum.
    @Test(arguments: [p8, allP8])
    func aFreeMergedColumnThroughTheEngine(_ rules: Presolve.Options.Rules) async throws {
        let lp = dense(
            [[1, -1, 1], [1, -1, -1]], rl: [-3, -inf], ru: [inf, 2], c: [1, -1, 2], xl: [0, 0, 0], xu: [inf, inf, 4])
        guard let r = try await probe(lp, rules: rules) else {
            Issue.record("no probe")
            return
        }
        print("PRE-16.5 review, free, \(rules == Self.p8 ? "P8" : "all+P8"): \(r)")
        #expect(r.merged >= 1 && r.basic == lp.m && r.off == 0 && r.worstDual <= 1e-9 && r.iterations == 0 && r.gap <= 1e-9, "\(r)")
    }

    /// λ = −2 with c1 = −2·c0 + 5e-8 (inside the dual tolerance 1e-7): the merged problem's
    /// optimum is taken; the expanded reduced costs stay within the tolerance.
    @Test(arguments: [p8, allP8])
    func aNegativeRatioWithCostsInsideTheTolerance(_ rules: Presolve.Options.Rules) async throws {
        let lp = dense(
            [[1, -2, 1], [2, -4, -1]], rl: [4, -inf], ru: [inf, 10], c: [3, -6 + 5e-8, 1], xl: [1, 0.5, 0], xu: [10, 4, 5])
        guard let r = try await probe(lp, rules: rules) else {
            Issue.record("no probe")
            return
        }
        print("PRE-16.5 review, λ = −2 tol, \(rules == Self.p8 ? "P8" : "all+P8"): \(r)")
        #expect(r.basic == lp.m && r.off == 0 && r.worstDual <= 1e-7 && r.gap <= 1e-6, "\(r)")
    }

    /// The planted instances of the PRE-15 review through the engine.
    @Test func plantedInstancesThroughTheEngine() async throws {
        var fired = 0, notM = 0, off = 0, nonzero = 0, worstDual = 0.0, worstGap = 0.0, runs = 0
        var iterations: [Int] = []
        for seed in UInt64(0)..<30 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            let base = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
            let lp = InstanceGenerator.planted(base, columns: 6, seed: seed, kinds: [.duplicateProportional]).lp
            for rules in [Self.allP8, Self.p8] {
                guard let r = try await probe(lp, rules: rules) else { continue }
                runs += 1
                fired += r.merged
                if r.basic != lp.m { notM += 1 }
                off += r.off
                if r.iterations != 0 { nonzero += 1; iterations.append(r.iterations) }
                worstDual = max(worstDual, r.worstDual)
                worstGap = max(worstGap, r.gap / (1 + abs(r.gap)))
            }
        }
        print("PRE-16.5 review planted: runs \(runs), merges \(fired), bases not m \(notM), off \(off), re-solves with iterations \(nonzero) \(iterations), worst dual \(worstDual), worst gap \(worstGap)")
        #expect(notM == 0 && off == 0 && nonzero == 0 && worstDual <= 1e-7)
    }
}
