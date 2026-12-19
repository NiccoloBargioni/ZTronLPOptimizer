// Gap tests of the review of step PRE-14.2: each passes on the step's code and fails on a
// mutant in this folder that the step's own tests do not notice.

import Testing
@testable import ZTronLPCore

@Suite struct PRE142ReviewGapTests {
    /// Kills `M1-deviation-times-ratio.diff` (the verdict's `E/|λ|` written `E·|λ|`). The
    /// step's only near pair with a gap has λ = 1, where the two agree.
    ///
    /// `2x1 + 2x2 ≤ 2000` and `x1 + (1 + 9e-11)·x2 ≥ 1000 + 1.0005e-4` on [0, 1000]²:
    /// λ = 0.5, E = 9e-8 (inside the removal tolerance 1e-7), the gap 2.001e-4 in the kept
    /// row's units, the verdict tolerance 2e-4. tolerance + E/|λ| = 2.0018e-4: left alone.
    /// tolerance + E·|λ| = 2.00045e-4 would call it infeasible, though (0.9998e-4, 1000)
    /// meets the removed row and misses the kept row by less than the verdict tolerance.
    @Test func aNearPairWithARatioBelowOneAndAGapInsideEOverLambdaIsNotInfeasible() {
        let lower = 1000 + 1.0005e-4
        let lp = denseLP(
            rows: [[2, 2], [1, 1 + 9e-11]], rl: [-inf, lower], ru: [2000, inf], c: [1, 1], xl: [0, 0], xu: [1000, 1000])
        let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
        let pairs = fresh.duplicateRowPairs()
        #expect(pairs.count == 1 && pairs.first?.ratio == 0.5, "\(pairs)")
        let residuals = fresh.mergeResiduals(kept: 0, removed: 1, ratio: 0.5)
        #expect(residuals?.rounded == false && (residuals?.deviation ?? .infinity) <= fresh.removalTolerance(row: 1))
        let point = [0.9998e-4, 1000.0]
        #expect(2 * point[0] + 2 * point[1] - 2000 < fresh.rowMagnitudeTolerance(row: 0))
        #expect(point[0] + (1 + 9e-11) * point[1] >= lower)
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        #expect(pre.outcome == .reduced && pre.rowOrigin == [0, 1], "\(pre.outcome), rows \(pre.rowOrigin)")
    }

    /// Kills `M2-drop-record.diff` (`mergedEndRounding` without the removed row's own
    /// rounding number). The step's tests merge only rows with exact bounds, whose number is 0.
    ///
    /// `x + y ≤ 10` and `3x + 3y + z ≥ 1` with z fixed at 0.1: the fixed column leaves
    /// `rl = fl(1 − 0.1)`, a rounding of 2.8e-17 in the removed row's number; the merged
    /// lower end `fl(0.9/3)` must carry that over 3 beside its own quotient's remainder.
    @Test func theRemovedRowsRoundingNumberFollowsItsEndIntoTheKeptRow() {
        let lp = denseLP(
            rows: [[1, 1, 0], [3, 3, 1]], rl: [-inf, 1], ru: [10, inf], c: [1, 1, 0], xl: [0, 0, 0.1], xu: [9, 9, 0.1])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows)))
        #expect(workspace.runPasses(stop: { false }) == nil)
        let steps = workspace.steps.compactMap { step -> Int? in
            if case .duplicateRow(_, let removed, _, _, _) = step { return removed }
            return nil
        }
        #expect(steps == [1], "\(workspace.steps)")
        let end = 1 - 0.1
        let record = Swift.abs((1 - end) - 0.1)  // exact (Sterbenz): the rounding of 1 − 0.1
        #expect(record > 0)
        let quotient = end / 3
        let remainder = Swift.abs((-end).addingProduct(quotient, 3)) / 3
        #expect(workspace.rl[0] == quotient, "\(workspace.rl[0])")
        #expect(
            workspace.rlRounding[0] >= remainder + record / 3,
            "rounding number \(workspace.rlRounding[0]), remainder \(remainder), record/3 \(record / 3)")
    }
}
