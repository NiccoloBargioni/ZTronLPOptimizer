// Findings of the review of group MPR-01 (mode `.reduceMILP`, its primal postsolve), on the
// frozen tree of 2026-12-22. One bare failing test per finding; nothing is repaired. Each
// comment says what fails and by how much, as measured on this tree.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Review MPR-01: findings")
struct ReviewMPR01FindingTests {
    /// R1: M1's settlement of a crossing within the tolerance moves a column out of its own
    /// box, and a large coefficient elsewhere turns that into a lost optimum.
    ///
    /// `min −x1 + y + z` s.t. R0: `1e6·x0 + x1 ≤ 1e6 + 1`, R1: `x0 + y ≥ 1 + 5e-8`,
    /// R2: `z ≥ 0.5`; x0, x1 in [0, 1], y in [−1, 0], z an integer in [0, 3]. The point
    /// (1, 1, 0, 1) misses R1 by 5e-8, within the tolerance; its objective is 0, and it is
    /// what HiGHS 1.x returns with its presolve and without (objective 0, x1 = 1). M1 reads
    /// R1 as x0 ≥ 1 + 5e-8 against x0 ≤ 1, a crossing within the tolerance with one end
    /// replaced, and fixes x0 at 1.00000005, outside its box by 5e-8 (`tighten`, "the column
    /// takes the row's value"). R0 then leaves x1 ≤ 1 − 0.05: the expanded optimum is
    /// (1.00000005, 0.95, 0, 1), objective 0.05 instead of 0 (mode `.full`, without M1:
    /// 5e-8). Measured in mode `.reduceMILP` under `Rules.milp`; mode `.boundsOnly` under the
    /// default rules ends with the same bounds (x1 ≤ 0.95), which predates the group.
    @Test func m1sCrossingSettlementKeepsTheOptimumInModeReduceMILP() {
        let lp = denseLP(
            rows: [[1e6, 1, 0, 0], [1, 0, 1, 0], [0, 0, 0, 1]], rl: [-inf, 1 + 5e-8, 0.5], ru: [1e6 + 1, inf, inf],
            c: [0, -1, 1, 1], xl: [0, 0, -1, 0], xu: [1, 1, 0, 3], integer: [3])
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(pre.outcome == .solved, "\(pre.outcome)")
        let x = pre.expandPrimal([])
        let objective = lp.objective(at: x)
        print("Review MPR-01 R1: expanded \(x), objective \(objective), M1 fired \(pre.statistics.fired(.boundTightening))")
        // Measured: objective 0.04999999993 (x1 = 0.95), 0.05 above the optimum 0.
        #expect(objective <= 1e-6, "the expanded optimum costs \(objective), the model's optimum within the tolerance is 0")
    }

    /// R2: `hasDualPostsolve` is true for a result of mode `.boundsOnly`, where M1 (a member
    /// of the default rules) tightens bounds and records no step, the reason its doc comment
    /// gives for answering false in mode `.reduceMILP`.
    ///
    /// The model of `ReduceMILPFindingTests.boundOfM1AtTheOptimum()`: `min −x − y`,
    /// R0: `2x + 3y ≤ 12.5`, R1: `x − y ≥ −2.5`, x, y in [0, 10]. In mode `.boundsOnly` M1
    /// writes x ≤ 6.25; (−1/3, 0) with x at 6.25 is an optimal pair of the reduced problem.
    /// `expandDual` returns it as it is, and on the model it misses optimality by 1/3 (x leans
    /// on a bound the model does not have), while the result says it has a dual postsolve.
    @Test func aResultThatSaysItHasADualPostsolveExpandsOptimalDualsToDualsOfTheModel() {
        let lp = denseLP(rows: [[2, 3], [1, -1]], rl: [-inf, -2.5], ru: [12.5, inf], c: [-1, -1], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.reduced.xu[0] == 6.25, "M1 did not write x ≤ 6.25: \(pre.reduced.xu)")
        let x = [6.25, 0.0]
        let y = [-1.0 / 3, 0.0]
        #expect(optimalityViolation(pre.reduced, x: x, y: y) <= 1e-9, "the pair is not optimal for the reduced problem")
        let gap = optimalityViolation(lp, x: pre.expandPrimal(x), y: pre.expandDual(y))
        print("Review MPR-01 R2: hasDualPostsolve \(pre.hasDualPostsolve), the expanded pair misses optimality on the model by \(gap)")
        // Measured: hasDualPostsolve true, gap 0.3333333333.
        #expect(!pre.hasDualPostsolve || gap <= 1e-9, "hasDualPostsolve is \(pre.hasDualPostsolve) and the expanded pair misses by \(gap)")
    }
}
