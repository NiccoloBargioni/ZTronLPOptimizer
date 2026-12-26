// A finding that the repair of how a side of a row of integer columns is read left open
// (2026-12-24, specification v0.2 §13.17 item 93). A bare failing test: it stays red until the
// finding is repaired, and is not to be changed by the repair.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct SideReadingSearchFindingTests {
    /// Medium (reported by the author of the repair, who had not run it; the search is the same
    /// before the repair by the code). 0.1x + 0.1y = 10⁴ − 5e-6 over whole x, y in 0…200000 has
    /// no point: the activities are the multiples of 0.1, the nearest is 5e-6 beyond the side,
    /// and a side is read within 1e-6 in the row's own units, 1e-7 here. The two rows of
    /// `WholeRowsRepairTests/aSideThatNoWholeActivityIsNearIsAnsweredAtOnce`, with weights of 100
    /// and 37.3, are answered within 10 nodes (`IntegerRow.refusesEveryActivity`); this one,
    /// with a weight below 1, is searched point by point, about 200 000 nodes or the time limit.
    @Test func aSideThatNoWholeActivityIsNearIsAnsweredAtOnceWithSmallWeights() async throws {
        let side = 10_000 - 5e-6
        let lp = denseMIP(
            c: [1, 0], rows: [[0.1, 0.1]], rl: [side], ru: [side], xu: [2e5, 2e5], integer: [0, 1], sense: .maximize)
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 20
        let answer = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp, context: context)
        #expect(
            answer.status == .infeasible && answer.nodesProcessed <= 10,
            "\(answer.status), \(answer.nodesProcessed) nodes")
    }
}
