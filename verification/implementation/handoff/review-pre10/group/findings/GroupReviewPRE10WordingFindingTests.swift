// Closing review of group PRE-10: a wording finding (low), as a failing test.
// Compiles inside `pkg/Tests/ZTronLPSimplexTests`.

import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct GroupReviewPRE10WordingFindingTests {
    /// G5 (low). Where the engine withdrew its own "unbounded" and presolve recorded an
    /// improving column, the answer's warning says the model is unbounded "along a column
    /// that is in no row". With rule P5 the column can be in a row of the problem as given
    /// and the ray is not the column alone: here x is in the row `x − s = 0` and the ray is
    /// (1, 1, 0, 0). The second block (`min −1e-5·u + 5e-9·v`, `−1000·u + v = 0`) is a thin
    /// fall whose claim the engine withdraws; v has a cost, so it is no slack.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRow(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, 0, -1e-5, 5e-9], rows: [[1, -1, 0, 0], [0, 0, -1000, 1]], rl: [0, 0], ru: [0, 0])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status)")
        let ray = try #require(answer.primalRay)
        #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
        // x is in row 0 of the problem as given.
        #expect(lp.a.range(ofColumn: 0).count == 1)
        for warning in answer.warnings {
            #expect(!warning.contains("a column that is in no row"), "ray \(ray); warning: \(warning)")
        }
    }
}
