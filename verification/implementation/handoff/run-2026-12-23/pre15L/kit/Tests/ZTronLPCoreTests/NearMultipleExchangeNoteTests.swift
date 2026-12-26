// A note for the next repair of finding B of the closing review of group PRE-15 (rule P8, a near
// multiple fixed through its range), written by the session at the audit of the repair pass of
// 2026-12-24 (§13.17 item 104). That pass moved the duals as a pivot of the two columns would,
// whatever ends the pivot. Where the fixed column's own range ends it, the duals of the reduced
// problem are the optimal ones as they are and only the point is wrong: this test holds that
// they stay. It is green on the package as it is, and the pass's repair, which is not in the
// package, is expected to turn it red.
//
// Since 2026-12-25 (§13.17 item 106) the finding is no longer in the default: options that name
// no reading leave a near multiple to the engine. The note is about the reading that fixes it,
// `.acceptedInsideRange`, and names it.

import Testing
@testable import ZTronLPCore

@Suite struct NearMultipleExchangeNoteTests {
    /// The model of
    /// `ReviewPRE15GroupFindingTests.aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`
    /// with the near multiple on [0, 0.5] and not on [0, 10]. Columns j (1, 1) on [0, ∞),
    /// k (1, 1 + δ) on [0, 0.5], m (1, 0) on [0, ∞); rows `x_j + x_k + x_m = 2` and
    /// `x_j + (1 + δ)·x_k = 1`; costs (1, 1 + 1e-9, c_m). Every point has
    /// `x_j = 1 − (1 + δ)·x_k` and `x_m = 1 + δ·x_k`, so the objective is `1 + c_m + s·x_k` with
    /// `s = 1e-9 − δ + c_m·δ`, which is below 0: the optimum has x_k = 0.5, its upper bound, and
    /// is worth `1 + c_m + s/2`. Its basis is {j, m}, the one of the reduced problem, with the
    /// duals `(c_m, 1 − c_m)` that `expandDual` hands back as they are, and the reduced cost s of
    /// column k names the upper bound, where the column belongs. The rule fixed the column at 0:
    /// the point is off the optimum by s/2 (finding B, open), and the duals are right.
    ///
    /// What duals are worth: `Σ y_i·b_i`, and for each column its reduced cost times the bound
    /// that it names. That is a floor under the objective of every point, and here it is the
    /// optimum. A pivot of the two columns (x_j leaves at 0, x_k = 1/(1 + δ)) is not possible:
    /// the column has no room for it. Duals moved as by that pivot are worth `1 + c_m + s`, less
    /// than the optimum by |s|/2: 4.5e-7 and 4.5e-3.
    @Test(arguments: [-1e4, -1e8])
    func whereTheFixedColumnsOwnRangeEndsThePivotTheDualsAreTheOptimalOnes(costOfM: Double) throws {
        let delta = 9e-11
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
            c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 0.5, inf])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full,
            options: Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange))
        try #require(workspace.runPasses(stop: { false }) == nil)
        let pre = workspace.assemble()
        try #require(pre.columnOrigin == [0, 2] && workspace.steps.count == 1, "steps \(workspace.steps)")
        #expect(pre.expandPrimal([1, 1]) == [1, 0, 1])
        let y = pre.expandDual([costOfM, 1 - costOfM])
        var worth = lp.rl[0] * y[0] + lp.rl[1] * y[1]
        var costs: [Double] = []
        for j in 0..<lp.n {
            var cost = lp.c[j]
            var terms = Swift.abs(cost)
            for p in lp.a.range(ofColumn: j) {
                let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
                cost -= part
                terms += Swift.abs(part)
            }
            costs.append(cost)
            // A reduced cost within the rounding of its own sum names no bound.
            guard Swift.abs(cost) > 64 * terms.ulp else { continue }
            let bound = cost > 0 ? lp.xl[j] : lp.xu[j]
            #expect(bound.isFinite, "column \(j): the reduced cost \(cost) names a bound that is not there")
            worth += cost * bound
        }
        let slope = 1e-9 - delta + costOfM * delta
        let optimum = 1 + costOfM + slope / 2
        #expect(costs[1] < 0, "the reduced cost of the near multiple is \(costs[1])")
        #expect(Swift.abs(worth - optimum) <= 1e-7, "duals \(y), reduced costs \(costs): worth \(worth), the optimum is \(optimum)")
    }
}
