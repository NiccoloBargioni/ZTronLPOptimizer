// What the presolve alone does with a value that is no double, and why its finding test
// cannot pass. Written by the session on 2026-12-13 beside the repair of finding F1 of the
// step review of PRE-11.3 (the owner: "Yes, repair the overflow case, then PRE-12").
// Confirmations: both pass, before and after the repair, which changes no rule of presolve
// (specification v0.2 §7.5 and §13.17 item 29).

import Testing
import ZTronLPCore
import ZTronLPNumerics

@Suite struct PresolvePointFiniteCoreTests {
    static let inf = Double.infinity

    /// The model of `PresolveReviewFindingTests.aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint`:
    /// `x + 1e-300·t = 1e9`, x in [0, 1] with cost 1, t free without cost.
    static func findingModel() -> CompiledLP {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e-300)])
        return CompiledLP(a: a, c: [1, 0], xl: [0, -inf], xu: [1, inf], rl: [1e9], ru: [1e9])
    }

    /// The claim "that finding test cannot pass under any repair", tested. The test asks
    /// `expandPrimal` for a point with finite coordinates whose row violation is at most
    /// 1e-9. The row's activity is largest at x = 1 with t the largest double:
    /// 1 + 1e-300 · 1.7976931348623157e308 = 179769314.48623157 (the product is exact to
    /// a rounding; by hand 1.7976931348623157e8), which is 8.2e8 below the row's 1e9. So no
    /// pair of doubles in the box satisfies the row, whatever presolve does: the problem
    /// has no feasible point in doubles (its exact ones have t ≥ (1e9 − 1)/1e-300 ≈ 1e309).
    @Test func theModelOfTheOverflowFindingHasNoFeasiblePointInDoubles() {
        let lp = Self.findingModel()
        let best = [1.0, Double.greatestFiniteMagnitude]
        let activity = best[0] + 1e-300 * best[1]
        #expect(activity < 1.8e8, "the largest activity in doubles: \(activity)")
        #expect(lp.maxViolation(at: best).rows > 8e8, "row violation at the best point: \(lp.maxViolation(at: best).rows)")
        // t is free and its coefficient positive: every smaller t and every smaller x gives
        // a smaller activity, so the best point above bounds every other one.
        #expect(lp.maxViolation(at: [0.0, Double.greatestFiniteMagnitude]).rows > 8e8)
    }

    /// What the engines read (§7.5): the postsolve still returns what it computes. For a
    /// finite reduced point whose removed column has no double as its value, the coordinate
    /// comes back as an infinity, never as a finite number that is not the value. The
    /// engines' check for a point that cannot be written rests on this.
    @Test func aValueThatIsNoDoubleComesBackAsAnInfinityNotAsAWrongNumber() {
        let lp = Self.findingModel()
        let pre = Presolve.run(lp)
        #expect(pre.columnOrigin.isEmpty, "presolve leaves \(pre.columnOrigin.count) columns")
        let x = pre.expandPrimal([])
        #expect(x.count == 2)
        #expect(x[0] == 0, "x: \(x[0])")
        #expect(x[1] == .infinity, "t: \(x[1])")
    }
}
