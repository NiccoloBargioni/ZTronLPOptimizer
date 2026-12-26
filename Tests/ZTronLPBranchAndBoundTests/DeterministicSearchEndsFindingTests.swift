import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics

@testable import ZTronLPBranchAndBound

// Found by the repair pass of group UNB-01 (2026-12-25) beside its work, and written by it after its last build from
// what its probe measured before and after the repair; compiled and run by the session when the pass's kit went into
// the checkout (specification v0.2 §13.17, item 105). The root LP of this model is bounded, so the search for a point
// behind an unbounded root has no part in it. Not repaired: it fails as it stands.

/// min −x0 + x2 + 2·x3 + x4 with 9·x0 + 5·x1 − x2 − 8·x3 − 5·x4 = 20, every column whole and at least 0, and a sixth
/// column in no row and without a cost: seed 153 of kind 3 of family B (`PointSearchModels.b`). HiGHS 1.16.1: optimal, 0, one
/// node, with and without its presolve. The default search: optimal, 0, 23 nodes on one worker.
@Suite struct DeterministicSearchEndsFindingTests {
    static func lp() -> CompiledLP {
        let inf = Double.infinity
        let row: [Double] = [9, 5, -1, -8, -5]
        let triplets = row.enumerated().map { (row: 0, col: $0.offset, value: $0.element) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 6, triplets), c: [-1, 0, 1, 2, 1, 0], xl: [0, 0, 0, 0, 0, 0],
            xu: [inf, inf, inf, inf, inf, inf], rl: [20], ru: [20], integerColumns: [0, 1, 2, 3, 4, 5])
    }

    /// What should hold: the deterministic search ends on it with the optimum, as the default one does. Measured: no point
    /// and no end after 3 s, 3,138 to 3,830 nodes with `threads` 1 and 4,424 to 5,205 with 8. The node limit only keeps
    /// the test short.
    @Test func theDeterministicSearchEndsOnOneRowOfFiveColumns() async throws {
        let answer = try await BranchAndBound(nodeLimit: 2_000, deterministic: true).solve(Self.lp(), context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status), \(answer.nodesProcessed) nodes")
        #expect(answer.objectiveValue == 0)
    }
}
