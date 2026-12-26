// Met beside the repair of the closing review's findings of group PRE-15 (2026-12-24, with Opus
// 5.6), and not repaired: bare failing tests, red on purpose.
//
// Since 2026-12-25 (specification §13.17 item 106) options that name no reading leave a near
// multiple to the engine, and the pair of this test is not merged by them
// (`PRE15SwitchTests.theDefaultTakesNoNearMultipleOfTheReviewsModels`). The test names the
// reading that merges it, `.acceptedInsideRange`, and stays red for that reading.

import Testing
@testable import ZTronLPCore

@Suite struct RepairPRE15FindingTests {
    /// Finding B by the other door of rule P8: the merge. The model of
    /// `ReviewPRE15GroupFindingTests.aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`
    /// with the near multiple at its twin's cost, 1. The pair is merged into z, z = 1 is split into
    /// x_0 = 1 and x_1 = 0, and x_1 is on its lower bound with the reduced cost −9e-11·y_1: −9.0e-7
    /// and −9.0e-3, through every engine. The dual postsolve cannot put it right as it does for a
    /// fixed column: which of the two is on a bound is decided by the split, and `expandDual` has
    /// no point to know it from. What should hold: a column at its lower bound has no reduced cost
    /// below 0 by more than the dual feasibility tolerance.
    @Test(arguments: [-1e4, -1e8])
    func aNearMultipleThatWasMergedKeepsTheSignOfItsReducedCost(costOfM: Double) throws {
        let near = 1 + 9e-11
        let lp = denseLP(
            rows: [[1, 1, 1], [1, near, 0]], rl: [2, 1], ru: [2, 1], c: [1, 1, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange))
        try #require(workspace.runPasses(stop: { false }) == nil)
        let pre = workspace.assemble()
        try #require(pre.columnOrigin == [0, 2] && workspace.steps.count == 1)
        // The optimum of the reduced problem: z = 1, x_m = 1.
        let x = pre.expandPrimal([1, 1])
        let y = pre.expandDual([costOfM, 1 - costOfM])
        let cost = lp.c[1] - y[0] - near * y[1]
        #expect(x[1] > 0 || cost >= -Tolerances.default.dualFeasibility, "x_1 = \(x[1]), reduced cost \(cost)")
    }
}
