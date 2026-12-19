import Testing
@testable import ZTronLPCore

/// Reviewer's gap test for PRE-10.4: a slack whose entry is not ±1. Every slack of the two
/// tests of the step has |a| = 1 (the planted family plants a = −1; the hand-made model has
/// a = ±1), so a dual postsolve that scales y_i by |a| is not noticed by them.
///
///     min ±x    3 ≤ x + a·s ≤ 8    x in [−20, 20], s in [1, 4], s without cost
///
/// a = 2.5: widened −7 ≤ x ≤ 5.5. min x: x = −7, y = 1, s = 4, d_s = −2.5 (upper).
///          min −x: x = 5.5, y = −1, s = 1, d_s = 2.5 (lower).
/// a = −0.1: widened 3.1 ≤ x ≤ 8.4. min x: x = 3.1, y = 1, s = 1, d_s = 0.1 (lower).
///          min −x: x = 8.4, y = −1, s = 4, d_s = −0.1 (upper).
@Suite struct ReviewPRE104GapTests {
    @Test func aSlackWhoseEntryIsNotOneKeepsTheDualOfItsRow() {
        for (a, cost) in [(2.5, 1.0), (2.5, -1.0), (-0.1, 1.0), (-0.1, -1.0)] {
            let lp = denseLP(rows: [[1, a]], rl: [3], ru: [8], c: [cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: Presolve.Options(rules: [.slackColumns]))
            #expect(pre.columnOrigin == [0] && pre.rowOrigin == [0], "a = \(a)")
            let xr = cost > 0 ? pre.reduced.rl[0] : pre.reduced.ru[0]
            let yr = cost
            let x = pre.expandPrimal([xr])
            let y = pre.expandDual([yr])
            #expect(y == [yr], "a = \(a), cost \(cost): \(y)")
            #expect(optimalityViolation(lp, x: x, y: y) <= 1e-12, "a = \(a), cost \(cost): x \(x) y \(y)")
            #expect(pre.expandDual([yr], objective: false) == [yr], "a = \(a), cost \(cost): ray")
        }
    }
}
