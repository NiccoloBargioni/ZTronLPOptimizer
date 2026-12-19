// Closing review of group PRE-14 (2026-12-14), finding 4. A bare failing test: red on
// purpose, nothing is repaired.
//
// Step PRE-14.6 turned the failing test of an open finding green without a repair:
// `SlackColumnsReviewFindingTests.theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumn
// InNoRowWithTheSecondBlockKept` (G5: the warning of a withdrawn claim calls a column that
// is in a row "a column that is in no row"). Its model writes an equation as two
// inequalities so that no rule takes u and v; the two inequalities are multiples of one
// another, rule P7 now makes one equation of them, and the wording is not reached. The
// comment added in step 6 says so and that no model reaching it has been built since.
//
// This is that model with the second inequality's last entry 1 + 1e-9 instead of 1: not a
// multiple within the detection's 1e-10, so the two rows stay two.

import Testing
import ZTronLPCore
import ZTronLPSimplex

@Suite struct ReviewPRE14GroupLostRedFindingTests {
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRowUnderTheDefaultRules(_ method: Simplex.Method) async throws {
        let inf = Double.infinity
        let rows: [[Double]] = [[1, -1, 0, 0], [0, 0, -1000, 1], [0, 0, -1000, 1.000000001]]
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, entries), c: [-1, 0, -1e-5, 5e-9], xl: [0, 0, 0, 0],
            xu: [inf, inf, inf, inf], rl: [0, 0, -inf], ru: [0, inf, 0])
        #expect(Presolve.run(lp).statistics.fired(.duplicateRows) == 0)
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status)")
        for warning in answer.warnings {
            #expect(!warning.contains("a column that is in no row"), "warning: \(warning)")
        }
    }
}
