// PRE-10.3 review, a gap: a column that a forcing row (P3) fixes AFTER the slack was taken
// must be summed into r. Mutant mutants/B-forced-not-present.diff drops it; no test noticed.
import Testing
@testable import ZTronLPCore

@Suite struct PRE103Gaps {
    /// row 0: 3 ≤ x + y + s ≤ 3,  row 1: 6 ≤ x + z;  x, y in [1, 5] with cost 1,
    /// s in [0, 4], z in [0, 4] (slacks, cost 0). Pass 1, P5 takes s (−1 ≤ x + y ≤ 3) and z
    /// (2 ≤ x). Pass 2: the singleton row makes x ≥ 2, then P3 finds row 0 forcing at its
    /// upper side: x = 2, y = 1, recorded after both slacks. Back: z sees r = 2 = wl, z = 4;
    /// s sees r = x + y = 3 = wu, s = 0; both rows met exactly. Without the forced columns
    /// s sees r = 0 and takes (3 − 0)/1 = 3: row 0 at 6.
    @Test func aColumnForcedAfterTheSlackIsInItsActivity() {
        let lp = denseLP(rows: [[1, 1, 1, 0], [1, 0, 0, 1]], rl: [3, 6], ru: [3, .infinity],
                         c: [1, 1, 0, 0], xl: [1, 1, 0, 0], xu: [5, 5, 4, 4])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full,
                                          options: .init(rules: [.singletonRows, .forcingRows, .slackColumns]))
        #expect(workspace.runPasses(stop: { false }) == nil)
        let kinds = workspace.steps.map { step -> String in
            switch step { case .slackColumn: "slack"; case .forcingRow: "forcing"; case .singletonRow: "singleton"; default: "other" }
        }
        #expect(kinds.firstIndex(of: "slack")! < kinds.firstIndex(of: "forcing")!, "\(kinds)")
        let pre = workspace.assemble()
        let x = pre.expandPrimal(pre.reducePrimal([2, 1, 0, 4]))
        #expect(x == [2, 1, 0, 4], "\(x)")
        #expect(lp.maxViolation(at: x).rows == 0, "\(lp.maxViolation(at: x))")
    }
}

/// PRE-10.3 review, a gap: the clamp of stage 3 (`insideTheBounds`) is seen by no test of
/// the suite (mutants/E-no-clamp.diff passes all 128). The author's rounding test reaches
/// stage 1, not stage 3. A case the fuzz of PRE103ProbeTests found: an equation, a < 0, r
/// inside the widened row; the plain quotient is one unit in the last place below lower.
@Suite struct PRE103ClampGap {
    @Test func theQuotientOfAnEquationIsClampedIntoTheBounds() {
        let lower = -59083.32743375348, upper = -58970.98455987724
        let a = -8.152081718959081e-05, row = 3.573712050046587, r = -1.242809084633166
        let s = Presolve.slackValue(activity: r, coefficient: a, lower: lower, upper: upper, rowLower: row, rowUpper: row)
        #expect(lower <= s && s <= upper, "s = \(s), plain quotient \((row - r) / a)")
    }
}
