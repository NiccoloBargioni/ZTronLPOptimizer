// A finding met while the slack that forcing rows give up was repaired (specification v0.2 §13.17 item 101): a side
// loses its last digits where a fixed column is put into it, and another row multiplies what it lost. Rule P3 has no
// part in it. Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

@Suite struct SubstitutedSideFindingTests {
    /// MEDIUM (HiGHS 1.16.1 answers the same, with its presolve and without it). `min −v` over
    /// `0.7·x + y ≤ 700.0000000000002` with x fixed at 1000 and `v ≤ 5e14·y`. The side is two units in the last
    /// place above 700 and 0.7·1000 is 4.4e-14 below it, so the doubles leave y 2.72e-13, and the optimum is
    /// −135.89. The presolve takes the product from the side as it is rounded, 700, which leaves 2.27e-13, and
    /// answers −113.69: a point that holds, 22.2 short of the optimum.
    @Test func whatASideLosesToAFixedColumnIsNotMultiplied() {
        let lp = denseLP(
            rows: [[0.7, 1, 0], [0, 5e14, -1]], rl: [-inf, 0], ru: [700.0000000000002, inf], c: [0, 0, -1],
            xl: [1000, 0, 0], xu: [1000, 1, 1000])
        #expect(lp.maxViolation(at: [1000, 2.71e-13, 135.5]) == (0, 0))
        let pre = Presolve.run(lp)
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -135.8)  // today: solved, −113.69
    }
}
