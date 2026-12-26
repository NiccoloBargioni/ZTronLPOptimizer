// The finding of GivenUpSlackFindingTests.swift (ZTronLPSimplexTests), asked of the interior point: rule P3
// gives up a slack of the size of rounding, and another row multiplies it (specification v0.2 §13.17
// item 101). Repaired on 2026-12-25. Target: ZTronLPInteriorPointTests.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct GivenUpSlackInteriorPointFindingTests {
    /// HIGH. The model of `aSlackOfRoundingThatARowMultipliesIsNotLostBehindTheEngine`, whose optimum is −29.54,
    /// by the interior point with a crossover and without one, and the finding's own model, which the presolve
    /// solves alone, whose optimum is −18.54.
    @Test(arguments: [InteriorPoint.Crossover.lite, InteriorPoint.Crossover.none], [true, false])
    func aSlackOfRoundingThatARowMultipliesIsNotLost(_ crossover: InteriorPoint.Crossover, _ beside: Bool) async throws {
        let inf = Double.infinity
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 0.1), (0, 1, 1), (1, 1, 5e14), (1, 2, -1)]
        var (c, xl, xu) = ([0.0, 0, -1], [1000.0, 0, 0], [2000.0, 1, 100])
        var (rl, ru) = ([-inf, 0], [100.00000000000004, inf])
        if beside {
            entries += [(2, 3, 1), (2, 4, 1), (3, 3, 1), (3, 4, 3)]
            (c, xl, xu) = (c + [-3, -2], xl + [0, 0], xu + [3, 3])
            (rl, ru) = (rl + [-inf, -inf], ru + [4, 7])
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
        #expect(lp.maxViolation(at: [1000, 3.7e-14, 18.5] + (beside ? [3, 1] : [])) == (0, 0))
        let answer = try await InteriorPoint(crossover: crossover).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        // before the repair: −11 and 0
        #expect((answer.objectiveValue ?? .nan) <= (beside ? -29.499 : -18.499), "\(String(describing: answer.objectiveValue))")
    }
}
