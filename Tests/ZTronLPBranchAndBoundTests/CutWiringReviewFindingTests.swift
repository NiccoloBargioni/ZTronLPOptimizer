// Open findings of the review of group CUT-14 (the cut loop in the search), each as a test
// that fails until the finding is repaired. SPECIFICATION-v0.2 §13.17, item 48; the report is
// `verification/implementation/handoff/review-cut14/report.md`.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct CutWiringReviewFindingTests {
    /// Finding 1 (high). Two mixed models with fractional data, 8 rows and 20 columns, half of
    /// them integers in [0, 3]: without cuts the search is optimal; with the default cuts it
    /// ends `.numericalFailure`, with both simplex engines.
    ///
    /// On seed 7020: at the node x8 = 3, x4 = 3 of the LP with the two kept cuts the node LP's
    /// point is the optimum, with one integer column basic at 2.99999997, inside the engine's
    /// tolerance of its bound 3. Rounded to 3, the point misses four rows of the model by up to
    /// 6.1e-7 (the allowance is 1e-7); `IncumbentRule` refuses it, no column is left to branch
    /// on, and the tree gives up (`SearchFailure.unresolvedPoint`). The cut rows hold at the
    /// rounded point within their allowance: the tree's rule for a point that is integral
    /// within the tolerance is what fails, and the LP with the cuts, degenerate at the
    /// optimum, is what reaches it.
    @Test(arguments: [UInt64(7017), 7020])
    func cutsLoseNoAnswerOnAMixedModel(seed: UInt64) async throws {
        let lp = InstanceGenerator.randomMILP(
            rows: 8, columns: 20, seed: seed, integerFraction: 0.5, upper: 3, integralData: false)
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let label = "seed \(seed), \(engine.method)"
            let off = try await BranchAndBound(engine: engine, cuts: .none, deterministic: true).solve(lp)
            let on = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
            // The control: the model is healthy.
            #expect(off.status == .optimal, "\(label): without cuts \(off.status)")
            #expect(on.cuts.rounds > 0, "\(label): the loop made no round")
            #expect(on.status == .optimal, "\(label): with cuts \(on.status)")
            if let with = on.objectiveValue, let without = off.objectiveValue {
                // Both within the default gap of the optimum.
                #expect(abs(with - without) <= 2e-4 * max(1, abs(without)), "\(label): \(with) with cuts, \(without) without")
            }
        }
    }
}
