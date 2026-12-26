// The finding that the third pass over finding 1 of the closing review of group PRE-08 left
// (specification v0.2 §13.17 item 101), asked of a whole solve: rule P3 gives up a slack of the size of
// rounding, and another row multiplies it. The finding's own test reaches a presolve that solves the model
// alone (`PresolveReviewFindingTests/aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`).
// Here the presolve leaves two columns to the engine, and the answer comes back through the postsolve.
// Repaired on 2026-12-25; GivenUpSlackTests.swift has the seeded proof. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct GivenUpSlackFindingTests {
    /// HIGH. `min −v − 3u − 2t` over the finding's rows, `0.1·x + y ≤ 100.00000000000004` with x ≥ 1000 and
    /// `v ≤ 5e14·y`, and beside them `u + t ≤ 4`, `u + 3t ≤ 7`, whose optimum is 11. The slack of the first row
    /// is 3.7e-14, y takes it, and v is 18.54: the optimum of these doubles is −29.54. The presolve puts y
    /// at 0, the engine solves the rest, and the answer that comes back holds every bound and every
    /// sign: no measure of feasibility sees 3.7e-14. The dual of the first row is −5e14.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSlackOfRoundingThatARowMultipliesIsNotLostBehindTheEngine(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [0, 0, -1, -3, -2],
            rows: [[0.1, 1, 0, 0, 0], [0, 5e14, -1, 0, 0], [0, 0, 0, 1, 1], [0, 0, 0, 1, 3]],
            rl: [-inf, 0, -inf, -inf], ru: [100.00000000000004, inf, 4, 7], xl: [1000, 0, 0, 0, 0], xu: [2000, 1, 100, 3, 3])
        #expect(lp.maxViolation(at: [1000, 3.7e-14, 18.5, 3, 1]) == (0, 0))
        #expect(Presolve.run(lp).outcome == .reduced)
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect((answer.objectiveValue ?? .nan) <= -29.5, "\(String(describing: answer.objectiveValue))")  // before: −11
    }
}
