// Closing review of group PRE-16 (2026-12-14), the rule on bounds that cross
// (`PresolveWorkspace.singletonRows()`, `singletonRowHolds`). Findings as tests that fail on
// the code as it stands. Target: ZTronLPCoreTests. Nothing is repaired.
//
// Later the same day, on the owner's word ("Yes, make the same pick as HiGHS there too"), a
// row against a bound that is not a fixed value is read as HiGHS reads it, in the column's
// units: the second test below passes since. The first (F3, the order of two rows on one
// column, which HiGHS's presolve answers the same two ways) is open.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE16GroupCrossedBoundsFindingTests {
    static let inf = Double.infinity

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// Two rows on one column z ≥ 0, cost 1: `z = 0.333333333` (a third, written to nine
    /// digits) and `3e6·z = 1e6`. z = 1/3 holds the second row exactly and misses the first
    /// by 3.3e-10, three hundred times inside the feasibility tolerance. With the scaled row
    /// first the presolve finds that point ("solved", miss 3.33e-10, measured). With the
    /// other row first it fixes z at 0.333333333, judges the scaled row there in its own
    /// units (missed by 1e-3) and says "infeasible". Until the rule of 2026-12-14 both orders
    /// were one value (the crossing is 3.3e-10). The verdict on a model should not depend on
    /// the order its rows are written in, and a model with a point that misses nothing by
    /// more than 3.3e-10 should not be called infeasible.
    /// (HiGHS 1.16.1 with its presolve answers the same two ways: infeasible, optimal.)
    @Test func theVerdictOnTwoRowsOfOneColumnDoesNotDependOnTheirOrder() {
        let a = SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1), (1, 0, 3e6)])
        let b = SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 3e6), (1, 0, 1)])
        let unscaledFirst = CompiledLP(a: a, c: [1], xl: [0], xu: [Self.inf], rl: [0.333333333, 1e6], ru: [0.333333333, 1e6])
        let scaledFirst = CompiledLP(a: b, c: [1], xl: [0], xu: [Self.inf], rl: [1e6, 0.333333333], ru: [1e6, 0.333333333])
        let first = Presolve.run(unscaledFirst)
        let second = Presolve.run(scaledFirst)
        #expect(Self.isInfeasible(first) == Self.isInfeasible(second), "unscaled row first: \(first.outcome); scaled row first: \(second.outcome)")
        #expect(!Self.isInfeasible(first), "z = 1/3 misses one row by 3.3e-10 and the other by nothing: \(first.outcome)")
    }

    /// A row against a bound of the model, with a coefficient that is not large:
    /// `1000·z ≥ 1000.000001` with 0 ≤ z ≤ 1 (beside w ≥ 0, `z + w ≥ 0`). z = 1.000000001
    /// holds the row and misses the bound by 1e-9, a hundredth of the tolerance; HiGHS
    /// 1.16.1 answers "optimal" with and without its presolve, both simplex methods here
    /// answer "optimal" (after a second run), and until 2026-12-14 the presolve read the
    /// two bounds as one value. The known exception (`whereThePackageAnswersOtherwiseThanHiGHS`)
    /// is written for a coefficient of 1e6 and a bound missed by half the tolerance; it
    /// holds for every coefficient above 1: `2·z ≥ 2 + 1.5e-7` with z ≤ 1 is refused too
    /// (bound missed by 7.5e-8).
    @Test(arguments: [(1000.0, 1000.000001), (2.0, 2.00000015)])
    func aRowAgainstABoundMissedByLessThanTheToleranceIsNotInfeasible(_ coefficient: Double, _ asked: Double) {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, Self.inf], rl: [asked, 0], ru: [Self.inf, Self.inf])
        let pre = Presolve.run(lp)
        #expect(!Self.isInfeasible(pre), "the bound is missed by \(asked / coefficient - 1): \(pre.outcome)")
    }
}
