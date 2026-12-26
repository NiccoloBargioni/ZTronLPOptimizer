// Findings met during the repair of `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit`
// (`Simplex.withinTheCheck`): bare failing tests, red on purpose.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct WithinTheCheckFamiliesFindingTests {
    /// Critical by the letter (a wrong answer of the default LP solve), small by its size, and the
    /// answer says so in a warning since the repair: five of the 1,500 nearly parallel models as LPs
    /// are `.optimal`, and no point is within the limit of the checker of §13.4. In exact arithmetic
    /// the sides of the rows have to move out by 1.09, 1.95, 1.67, 1.15 and 3.44 times that limit before
    /// one is, and the certificate of the engine's own run without scaling says the same. HiGHS 1.16.1
    /// answers "Infeasible" on all five, with presolve and without. The last is the relaxation of the
    /// model of `aModelBeyondTheCheckersLimitIsStillCalledInfeasible`.
    @Test(arguments: [235, 335, 395, 769, 1358])
    func aModelWithoutAPointWithinTheCheckersLimitIsNotCalledOptimal(_ seed: UInt64) async throws {
        let answer = try await Simplex().solve(ReviewPRE14GroupFamilies.lp(seed), context: SolveContext())
        #expect(answer.status == .infeasible, "\(answer.status)")
    }

    /// High (a wrong verdict behind an option), older than the repair and not touched by it: the
    /// primal simplex calls model 399 of the same family infeasible, with presolve and without. Its
    /// optimum is 5,566,671.762133344 in exact arithmetic, by the dual simplex and by HiGHS 1.16.1.
    @Test func thePrimalSimplexFindsTheOptimumOfModel399() async throws {
        let answer = try await Simplex(.primal).solve(ReviewPRE14GroupFamilies.lp(399), context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - 5_566_671.762133344) <= 1e-6 * 5_566_671.762133344)
    }
}
