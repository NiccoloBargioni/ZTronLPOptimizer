// What the repair of `aModelWithAPointIsNotCalledInfeasible` does not reach (`Simplex.pastTheCertificate`): the
// models of nearly parallel rows, of the first 1,500, that have a point and that the default solve still
// calls infeasible. Bare failing tests, red on purpose.

import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct StillCalledInfeasibleFindingTests {
    /// Medium: critical by the letter (a wrong "infeasible" of the default LP solve), and the reference's pick
    /// too. HiGHS 1.16.1 with presolve says "Infeasible" on all of them but 474, and "Unbounded" there.
    ///
    /// In exact arithmetic on the numbers as stored 176, 846, 1218 and 1300 are unbounded and the others have
    /// an optimum. The size of the nearest point (the least of the largest entry of a point) is behind each
    /// seed. On 157, 614, 846 and 1287 the certificate of the claim leaves out a multiplier of more than
    /// `leftOutShare` of its terms; the run past it ends at nothing that holds with no tolerance, or, on 614, at
    /// a certificate that leaves out only rounding. On the others it leaves out less than that share, which
    /// is mostly the rounding of its terms, and nothing looks at the claim.
    @Test(arguments: [
        60,  // 2.0e15
        146,  // 9.0e16
        157,  // 6.7e9
        176,  // 4.5e10
        388,  // 4.5e10
        474,  // 1.3e9
        614,  // 7.9e9
        730,  // 1.3e17
        846,  // 9,999.99
        923,  // 6.8e15
        941,  // 2.2e15
        1073,  // 4.5e16
        1211,  // 4.5e15
        1218,  // 2.2e9
        1287,  // 2.2e10
        1300,  // 9.0e16
        1414,  // 2.3e15
    ] as [UInt64])
    func aModelLeftByTheStepIsNotCalledInfeasible(_ seed: UInt64) async throws {
        let answer = try await Simplex().solve(ReviewPRE14GroupFamilies.lp(seed), context: SolveContext())
        #expect(answer.status != .infeasible)
    }
}
