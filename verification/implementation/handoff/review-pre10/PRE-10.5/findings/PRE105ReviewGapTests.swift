// Review of PRE-10.5: gaps in the step's tests. These pass on the code as it stands and fail
// on the mutants in `mutants/`.

import Testing
import ZTronLPCore
@testable import ZTronLPCore

private let v01AndP5 = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.slackColumns))

@Suite("PRE-10.5 review gaps")
struct PRE105ReviewGapTests {
    /// The `.fixed` logical on a widened range: x + s = 5, s in [1, 4], x in [−20, 20], with v0.1
    /// and P5. P5 widens the row to 1 ≤ x ≤ 4; the singleton row then makes it x's bounds and
    /// writes the logical `.fixed` (an equation of the problem as given); the P5 step must read
    /// the side. min x: x = 1, s = 4 (`.atUpper`); max x: x = 4, s = 1 (`.atLower`).
    @Test func fixedLogicalOnAWidenedRangeReadsTheSide() {
        for (cost, xValue, sValue, sStatus) in [(1.0, 1.0, 4.0, BasisStatus.atUpper), (-1.0, 4.0, 1.0, BasisStatus.atLower)] {
            let lp = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: v01AndP5)
            #expect(pre.outcome == .solved, "cost \(cost): \(pre.outcome)")
            #expect(pre.expandPrimal([]) == [xValue, sValue], "cost \(cost): \(pre.expandPrimal([]))")
            let none = Basis(status: [], basic: [])
            for (name, basis) in [("point", pre.expandBasis(none, primal: [])), ("duals+point", pre.expandBasis(none, duals: [], primal: [])),
                                  ("duals", pre.expandBasis(none, duals: []))] {
                #expect(basis.status[1] == sStatus && basis.status[2] == .fixed, "cost \(cost), \(name): \(basis.status)")
                #expect(basis.status.filter { $0 == .basic }.count == 1, "cost \(cost), \(name)")
            }
        }
    }

    /// A slack whose widened row P2 then removes as redundant: 3 ≤ x + s ≤ 8, s in [1, 4],
    /// x in [0, 1], min x. Widened −1 ≤ x ≤ 7 holds x's range: removed. x = 0, s = 4: with the
    /// point the slack is `.atUpper`, the logical basic.
    @Test func slackOfARowThatP2Removed() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 1], xu: [1, 4])
        let pre = Presolve.run(lp, options: v01AndP5)
        #expect(pre.expandPrimal([]) == [0, 4])
        let none = Basis(status: [], basic: [])
        #expect(pre.expandBasis(none, primal: []).status == [.atLower, .atUpper, .basic])
        #expect(pre.expandBasis(none, duals: [], primal: []).status == [.atLower, .atUpper, .basic])
    }
}
