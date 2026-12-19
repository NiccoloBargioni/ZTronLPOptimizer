// Review of group PRE-18 (2026-12-14, Opus 5.5 at high effort): gaps no test of the group
// would notice, closed by green tests. Compiles inside pkg/Tests/ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct ReviewPRE18SimplexGapTests {
    /// Gap 1: what the rule costs on healthy families was not measured. No default dual
    /// simplex solve of the 13 netlib fixtures, of the 100 planted problems of PRE-11 or of
    /// the 100 certificate bases without a plant solves twice (measured 0 of 13, 0 of 200).
    @Test func noHealthySolveIsSolvedTwiceForACertificate() async throws {
        let marker = "presolve used rules whose rays are not mapped back"
        for name in NetlibFixtures.names {
            let answer = try await Simplex(.dual).solve(try NetlibFixtures.load(name))
            #expect(!answer.warnings.contains { $0.contains(marker) }, "\(name)")
        }
        for seed in UInt64(0)..<100 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
            for lp in [InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton]).lp,
                       InstanceGenerator.certificateBase(seed).lp] {
                let answer = try await Simplex(.dual).solve(lp)
                #expect(!answer.warnings.contains { $0.contains(marker) }, "seed \(seed)")
            }
        }
    }

    /// Gap 2: the simplex's second solve under the same deadline was claimed, not tested. A
    /// limit of 0.3 s and a listener that takes 0.6 s over the certificate warning: both
    /// methods answer `noSolution(stoppedBy: .timeLimit)` (measured after 0.60 s), with the
    /// warning, one `.finished` (checked in the confirmations).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theCertificateSolveKeepsTheDeadline(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(0), seed: 0).lp
        let warning = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { event in
            if case .warning(let text) = event, text == warning {
                let end = ContinuousClock.now + .milliseconds(600)
                while ContinuousClock.now < end {}
            }
        }
        let answer = try await Simplex(method).solve(lp, context: context)
        #expect(answer.warnings.contains(warning))
        #expect(answer.status == .noSolution(stoppedBy: .timeLimit), "\(answer.status) after \(answer.seconds) s")
    }

    /// Gap 3: why the infeasible plant survives presolve. `a + 2b ≤ 1` with a, b ≥ 0 implies
    /// a ≤ 1 and b ≤ 1/2, and then `a + b ≤ 3/2 < 3`: one pass of bound tightening decides the
    /// plant. It survives because `Presolve.Options.Rules.boundTightening` is reserved and
    /// not among the default rules (and P1's activity test reads the bounds as given, where
    /// a + b is unbounded above). The day the rule joins `.all`, the tests of PRE-18.2 and
    /// 18.4 go through presolve's own "infeasible" instead of the rule they test; this test
    /// turns red first and says why. (The unbounded plant has no such dependence: its rows
    /// u − v ≤ 5, v − w ≤ 5, w − u ≤ 5 imply no finite bound on u, v or w.)
    @Test func theInfeasiblePlantSurvivesOnlyWithoutBoundTightening() {
        #expect(!Presolve.Options.Rules.all.contains(.boundTightening))
        let plant = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(0), seed: 0)
        let lp = plant.lp
        let (a, b) = (plant.columns[0], plant.columns[1])
        let (first, second) = (plant.rows[0], plant.rows[1])
        func entry(_ i: Int, _ j: Int) -> Double {
            for k in lp.aT.range(ofColumn: i) where Int(lp.aT.rowIndex[k]) == j { return lp.aT.values[k] }
            return 0
        }
        // The second row: a + 2b ≤ 1 gives a ≤ 1 and b ≤ 0.5 over a, b ≥ 0.
        #expect(entry(second, a) == 1 && entry(second, b) == 2 && lp.ru[second] == 1)
        let impliedA = lp.ru[second] / entry(second, a)
        let impliedB = lp.ru[second] / entry(second, b)
        // The first row then: a + b ≤ 1.5 against a + b ≥ 3.
        #expect(entry(first, a) == 1 && entry(first, b) == 1 && lp.rl[first] == 3)
        #expect(impliedA + impliedB < lp.rl[first])
        #expect(Presolve.run(lp).outcome == .reduced)
    }
}
