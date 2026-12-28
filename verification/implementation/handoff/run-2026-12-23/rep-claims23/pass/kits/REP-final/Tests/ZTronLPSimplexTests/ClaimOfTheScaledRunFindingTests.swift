// A finding beside the repair of the healthy programs that the run without scaling called infeasible
// (`ProofBesideAnAnswerTests`; specification v0.2 §4.2). Not repaired: a bare failing test, red on purpose.
// Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPSimplex
import ZTronLPCore

@Suite struct ClaimOfTheScaledRunFindingTests {
    /// Healthy programs that the solve without presolve calls infeasible by its first, scaled run. No run without
    /// scaling is made, because there is no answer to repair, so that nothing asks the further runs of §4.2. The
    /// certificates leave out 11, 2 and 6 columns, which make up the whole of their values (2.2e-8, 7.1e-5 and
    /// 1.4e-9) at the planted points; the solve goes on past them (`Simplex.pastTheCertificate`), and what that run
    /// ends at is not taken, because its basis holds within a tolerance only or, for 205,548, misses a bound. The
    /// default solve answers all three. 3 of the 11,640 solves without presolve of the seeds 200,000 to 205,819
    /// end so, and none of the 11,640 with presolve.
    @Test(arguments: [(200_823, Simplex.Method.dual), (204_772, .primal), (205_548, .dual)])
    func aHealthyProgramIsNotCalledInfeasibleByItsScaledRun(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method, presolve: false).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off")
    }
}
