// Open questions of group PRE-14 (duplicate rows, merge and postsolve) kept as bare
// failing tests: each says what should hold and fails on the code as it stands
// (2026-12-13). Nothing here is repaired; the specification lists each (§13.17).

import Testing
@testable import ZTronLPCore

@Suite struct PRE14FindingTests {
    /// §13.17 item 33, the limit of "a rounded multiple is merged whatever the bounds".
    /// `0.1·x1 + x2 = 0` and its triple, entry by entry in doubles
    /// (`fl(3·0.1)·x1 + 3·x2 = 0`), with x1 ≥ 0 and x2 ≤ 0 and no other bound: the second
    /// row is a rounded multiple of the first (residuals of about one rounding unit) and
    /// is merged. At x = (1e10, −1e9) the kept row is within the feasibility tolerance of
    /// its equality and the removed row is not: the two rows differ there by a few
    /// rounding units of their terms, and one unit in the last place of the largest term
    /// is 4.8e-7. What should hold: a point that satisfies the merged row within the
    /// tolerance satisfies the removed row within the tolerance.
    @Test func aRoundedMultipleFarOutKeepsTheRemovedRowWithinTheTolerance() {
        let tenth = 0.1
        let triple = 3 * tenth
        let lp = denseLP(
            rows: [[tenth, 1], [triple, 3]], rl: [0, 0], ru: [0, 0], c: [0, 0],
            xl: [0, -Double.infinity], xu: [Double.infinity, 0])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        #expect(pre.outcome == .reduced && pre.reduced.m == 1, "the pair was not merged: \(pre.outcome), \(pre.reduced.m) rows")
        let x = [1e10, -1e9]
        let tau = Tolerances.default.primalFeasibility
        // Each activity with one rounding: the second product is exact, the sum is fused.
        let kept = (1 * x[1]).addingProduct(tenth, x[0])
        let removed = (3 * x[1]).addingProduct(triple, x[0])
        #expect(abs(kept) <= tau, "the point is not on the kept row: \(kept)")
        #expect(abs(removed) <= tau, "the removed row is off by \(removed) where the kept row is off by \(kept)")
    }
    /// The author's finding b (PRE-14, "Found and not repaired"): what the removed row's
    /// substituted columns moved into its end does not follow the end into the kept row.
    /// `x + y ≤ 10` and `3x + 3y + z ≥ 3e9 + 3` with z fixed at 3e9: the fixed column
    /// leaves `3x + 3y ≥ 3` with 3e9 recorded as moved; the merge gives the kept row the
    /// lower end 1, which is what is left of a subtraction at 1e9 in its own units. What
    /// should hold: the kept row's lower side carries that size (3e9 over the ratio 3), so
    /// that a later verdict on the end reads it.
    @Test func whatWasMovedIntoTheRemovedRowsEndFollowsItIntoTheKeptRow() {
        let inf = Double.infinity
        let lp = denseLP(
            rows: [[1, 1, 0], [3, 3, 1]], rl: [-inf, 3e9 + 3], ru: [10, inf], c: [1, 1, 0],
            xl: [0, 0, 3e9], xu: [9, 9, 3e9])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows)))
        #expect(workspace.runPasses(stop: { false }) == nil)
        let removed = workspace.steps.compactMap { step -> Int? in
            if case .duplicateRow(_, let removed, _, let lowerFromRemoved, _) = step, lowerFromRemoved { return removed }
            return nil
        }
        #expect(removed == [1], "\(workspace.steps)")
        #expect(workspace.rl[0] == 1, "\(workspace.rl[0])")
        #expect(workspace.shift(row: 1, side: .lower) == 3e9, "\(workspace.shift(row: 1, side: .lower))")
        #expect(
            workspace.shift(row: 0, side: .lower) >= 1e9,
            "the kept row's lower side records \(workspace.shift(row: 0, side: .lower)) as moved")
    }

    /// The author's finding h: the rounding number of a merged end is exact only where
    /// the quotient is in the normal range. `1e-280 / 1e30` is below it and is not exact
    /// (the fused remainder is not 0), and the number returned for it is 0. What should
    /// hold: the number is not below what the division lost.
    @Test func theRoundingNumberOfAMergedEndBelowTheNormalRangeIsNotZero() {
        let bound = 1e-280
        let ratio = 1e30
        let quotient = bound / ratio
        #expect(quotient != 0 && !quotient.isNormal, "\(quotient)")
        #expect((-bound).addingProduct(quotient, ratio) != 0, "the quotient is exact")
        let number = PresolveWorkspace.mergedEndRounding(bound: bound, ratio: ratio, record: 0)
        #expect(number > 0, "the rounding number is \(number)")
    }
    /// The author's finding c: the reason text of the activity test (P1) takes "what was
    /// moved" as the row's bound as given minus its bound now, which is not true of a
    /// merged row whose end is the removed row's. `x + y ≥ 0` takes the upper end 1 of
    /// `2x + 2y ≤ 2`; a singleton row then lifts x to 3 and the merged row cannot hold.
    /// What should hold: the reason names a finite activity and the bound that cannot
    /// hold (1, or the removed row's 2), not the kept row's own upper bound, which is +∞.
    @Test func theReasonOfAMergedRowThatCannotHoldNamesFiniteNumbers() {
        let inf = Double.infinity
        let lp = denseLP(
            rows: [[1, 1], [2, 2], [1, 0]], rl: [0, -inf, 3], ru: [inf, 2, inf], c: [1, 1],
            xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(
            lp, options: Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows)))
        guard case .infeasible(let reason) = pre.outcome else {
            Issue.record("not infeasible: \(pre.outcome)")
            return
        }
        #expect(!reason.contains("inf"), "\(reason)")
    }
}
