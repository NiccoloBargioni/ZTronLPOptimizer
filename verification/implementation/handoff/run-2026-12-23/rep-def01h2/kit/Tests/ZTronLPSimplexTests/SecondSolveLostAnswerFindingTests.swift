// A finding beside the repair of H2 of the group review of DEF-01 (specification v0.2 §13.17 item 84), found
// while its healthy programs were counted. Not repaired. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPSimplex
import ZTronLPCore

/// Two healthy programs over 4 to 8 decades with a known optimum end without an answer in the default
/// solve, no audit asked: the answer that came back through the postsolve misses a place by more than the
/// allowance, and the second solve (`Simplex.certifiedAfterPostsolve`) ends in "primal feasibility could not be
/// maintained" (6541, primal) and at the iteration limit (6224, dual; without presolve that solve ends there too).
/// Finding H1 of the same review was this, and its repair (item 95) counted none left on 1,800 programs.
///
/// Counted on 4,020 programs over 4, 6 and 8 decades (seeds 5,000..<6,700 and 20,000..<25,000, even seeds dual, odd
/// ones primal): 19 end without their optimum, none with a wrong one. 17 of them had no second solve: the first one
/// stopped at its iteration limit or in a numerical failure. 12 of the 19 are solved right without presolve.
@Suite struct SecondSolveLostAnswerFindingTests {
    @Test(arguments: [(6541, Simplex.Method.primal), (6224, .dual)])
    func aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off, \(answer.postsolveRepairs) second solves")
    }
}
