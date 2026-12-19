// Closing review of group PRE-10: a finding on the ray of a removed slack (repair B), as a
// test that fails on the code as the group leaves it.
// Compiles inside `pkg/Tests/ZTronLPCoreTests`.

import Testing
@testable import ZTronLPCore

@Suite struct GroupReviewPRE10CoreFindingTests {
    /// G6 (medium). `slackRay` compares the row's direction with 0 exactly, and the
    /// direction is a sum in doubles. `0.1·x + 0.2·y − 0.3·z + a·s = 0` with s in [0, 1] and
    /// the direction (1, 1, 1) of the three other columns: the row's direction is
    /// fl(fl(0.1 + 0.2) − 0.3) = 5.6e-17, a rounding, where three coefficients that sum to 0
    /// were meant. The direction passes `rayCheck` on the reduced problem (the row moves by
    /// 5.6e-17). Expanded, the slack is given −5.6e-17 / a, against its lower bound 0: for
    /// a = 1e-10 that is −5.6e-7 and `rayCheck` refuses the ray on the problem as given. With
    /// the slack left at 0 the same ray passes there, as it passed on the reduced problem.
    @Test func aRoundingOfTheRowsDirectionIsNotMultipliedIntoASlackThatHasABoundThere() {
        let inf = Double.infinity
        for a in [1e-10, -1e-10, 1e-12] {
            let lp = denseLP(
                rows: [[0.1, 0.2, -0.3, a]], rl: [0], ru: [0], c: [-1, -1, -1, 0], xl: [0, 0, 0, a > 0 ? 0 : -1],
                xu: [inf, inf, inf, a > 0 ? 1 : 0])
            let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
            #expect(pre.statistics.fired(.slackColumns) == 1 && pre.reduced.n == 3 && pre.reduced.m == 1)
            let direction: [Double] = [1, 1, 1]
            #expect(pre.reduced.rayCheck(direction) == nil, "the direction is a ray of the reduced problem")
            #expect(lp.rayCheck([1, 1, 1, 0]) == nil, "with the slack at rest the ray passes on the problem as given")
            let ray = pre.expandPrimalRay(direction)
            #expect(
                lp.rayCheck(ray) == nil,
                "entry \(a): expanded ray \(ray), excess \(String(describing: lp.rayCheck(ray)))")
        }
    }
}
