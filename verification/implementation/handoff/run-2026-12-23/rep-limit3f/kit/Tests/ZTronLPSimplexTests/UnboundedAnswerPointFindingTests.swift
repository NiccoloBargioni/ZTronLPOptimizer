// A finding met beside the repair of `aModelWithAPointIsNotCalledInfeasible`, on the same family of
// nearly parallel rows: the point that comes with an "unbounded" is not held to the limit that an
// optimum's is held to (`Simplex.withinTheCheck`).

import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedAnswerPointFindingTests {
    static let inf = Double.infinity

    /// Models 330 and 756 of the nearly parallel rows. In exact arithmetic neither has a point, and HiGHS
    /// 1.16.1 calls both infeasible. With the allowance of the checker of specification v0.2 §13.4 both have
    /// points, the nearest at 0.82 and 0.92 of it (exact arithmetic). Over those 330 is unbounded, and 756 has an
    /// optimum. (Corrected on 2026-12-25: this said that both are unbounded over those.)
    @Test(arguments: [330, 756])
    func anUnboundedAnswerHasAPointThatTheCheckerAccepts(_ model: Int) async throws {
        let lp =
            model == 330
            ? denseLP(
                c: [0.5, 0.5], rows: [[-1000, -1], [-500, -0.5], [3000, 3]], rl: [1e-06, -Self.inf, 2.7e-07],
                ru: [1e-06, 4.5e-08, 2.7e-07], xl: [-Self.inf, -Self.inf], xu: [Self.inf, Self.inf])
            : denseLP(
                c: [-1, 0.5], rows: [[14, -7000], [2, -1000.00000005], [14, -7000], [-2, 1000]],
                rl: [-7e-06, 5e-08, -Self.inf, 1.5e-07], ru: [Self.inf, 5e-08, -7e-06, 1.5e-07], xl: [-Self.inf, 0],
                xu: [Self.inf, Self.inf])
        let answer = try await Simplex().solve(lp, context: SolveContext())
        guard answer.status == .unbounded || answer.status == .optimal else { return }
        let x = try #require(answer.primal)
        #expect(WithinTheCheckTests.miss(x, lp) <= 1, "\(answer.status) \(x)")
    }
}
