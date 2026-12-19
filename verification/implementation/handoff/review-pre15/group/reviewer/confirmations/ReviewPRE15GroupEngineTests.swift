// Confirmation run of the closing review of PRE-15 (item 5): the engine's answer through
// rule P8. The engines take no presolve options (they run the default rules, which do not
// hold `.duplicateColumns`), so the reduced problem of `.all ∪ [.duplicateColumns]` is
// solved with the presolve off and compared with the engine's own solve of the problem.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE15GroupEngineTests {
    private static func base(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    @Test func theEngineThroughP8MatchesTheEngineWithout() async throws {
        var fired = 0
        var worst = 0.0
        for seed in UInt64(0)..<30 {
            let instance = InstanceGenerator.planted(
                Self.base(seed), columns: 6, seed: seed, kinds: [.duplicateProportional, .duplicateDominated])
            let lp = instance.lp
            for rules in [Presolve.Options.Rules.all.union([.duplicateColumns]), [.duplicateColumns]] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                guard pre.outcome == .reduced else {
                    Issue.record("seed \(seed): outcome \(pre.outcome)")
                    continue
                }
                fired += pre.statistics.fired(.duplicateColumns)
                let through = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                let direct = try await Simplex(.dual).solve(lp)
                guard let a = through.objectiveValue, let b = direct.objectiveValue, let x = through.primal else {
                    Issue.record("seed \(seed): \(through.status), \(direct.status)")
                    continue
                }
                let expanded = pre.expandPrimal(x)
                var value = lp.c0
                for j in 0..<lp.n { value += lp.c[j] * expanded[j] }
                // The compiled costs are in the minimization form (a maximization is negated).
                if lp.sense == .maximize { value = -value }
                let gap = Swift.max(Swift.abs(a - b), Swift.abs(value - b)) / (1 + Swift.abs(b))
                worst = Swift.max(worst, gap)
                #expect(gap <= 1e-7, "seed \(seed): through P8 \(a) (expanded \(value)), direct \(b)")
            }
        }
        print("ReviewPRE15 engine: \(fired) P8 firings over 30 instances x 2 rule sets, worst relative objective gap \(worst)")
        #expect(fired > 0)
    }
}
