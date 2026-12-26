// A finding met beside the repair of `anUnboundedAnswerHasAPointThatTheCheckerAccepts`
// (`Simplex.unboundedWithinTheCheck`): the point that the interior point method gives with an "unbounded" is
// not held to the limit of the checker either. A bare failing test, red on purpose.

import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

@Suite struct UnboundedAnswerPointInteriorFindingTests {
    static let inf = Double.infinity

    /// Models 330, 1205 and 1254 of the nearly parallel rows. In exact arithmetic the first has no point and the
    /// checker of specification v0.2 §13.4 accepts one at 0.82 of its limit; the other two have an optimum.
    static let models: [Int: CompiledLP] = [
        330: WithinTheCheckInteriorPointFindingTests.model(
            [[-1000, -1], [-500, -0.5], [3000, 3]], rl: [1e-06, -inf, 2.7e-07], ru: [1e-06, 4.5e-08, 2.7e-07], c: [0.5, 0.5],
            xl: [-inf, -inf], xu: [inf, inf]),
        1205: WithinTheCheckInteriorPointFindingTests.model(
            [
                [-0.35, -1.5, -0.35], [2.0999999999999996, 9, 2.0999999999999996], [0.7, 3, 0.7], [0.700000000035, 3, 0.7],
            ],
            rl: [2.5e-08, -inf, -9e-08, 1e-06], ru: [2.5e-08, 1.5e-07, 9.999999999999997e-09, inf], c: [1, 0, 0.5],
            xl: [-inf, -1, -inf], xu: [inf, 1, inf]),
        1254: WithinTheCheckInteriorPointFindingTests.model(
            [
                [3000.0000001500002, 1000, 1_000_000], [9, 3, 2999.99999973], [3, 1, 1000],
                [0.8999999999999999, 0.3, 299.999999973],
            ],
            rl: [8.999999999999999e-05, -inf, -inf, -inf], ru: [8.999999999999999e-05, 9e-07, 0.001, 4.5e-08],
            c: [0, -1, 0.5], xl: [-inf, 0, 0], xu: [inf, inf, inf]),
    ]

    /// An "unbounded" comes with a point that the checker accepts. On 1254 the point misses row 1 by 60 times the
    /// limit, with presolve and without; without presolve the point on 330 misses a row by 3.27 times and the
    /// one on 1205 by 2.14 times. Nothing is said of it.
    @Test(arguments: [(1254, true), (1254, false), (330, false), (1205, false)])
    func anUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerAccepts(
        _ set: (model: Int, presolve: Bool)
    ) async throws {
        let lp = try #require(Self.models[set.model])
        let answer = try await InteriorPoint(presolve: set.presolve).solve(lp, context: SolveContext())
        guard answer.status == .unbounded || answer.status == .optimal else { return }
        let x = try #require(answer.primal)
        #expect(WithinTheCheckInteriorPointTests.miss(x, lp) <= 1, "\(answer.status) \(x)")
    }
}
