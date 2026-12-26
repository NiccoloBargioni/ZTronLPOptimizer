// Findings met beside the repair of `aModelWithAPointIsNotCalledInfeasible`. The step past a certificate
// that leaves a column out (`Simplex.pastTheCertificate`) belongs to `Simplex.solve`. The search and the
// interior point take "infeasible" from the certificates of their own runs, and still say it of models
// that have a point.

import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

@Suite struct LeftOutColumnsEnginesFindingTests {
    /// Three of the nearly parallel models whose optimum `Simplex()` has since the repair, at points with no entry
    /// beyond 30,005. The search calls 1205 and 1368 infeasible, and fails on 660.
    @Test(arguments: [660, 1205, 1368] as [UInt64])
    func theSearchFindsTheOptimumThatTheSimplexFinds(_ seed: UInt64) async throws {
        let optimum = try #require(LeftOutColumnsFamiliesTests.reached[seed])
        let answer = try await BranchAndBound().solve(ReviewPRE14GroupFamilies.lp(seed), context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .infinity) - optimum) <= 1e-6 * max(1, abs(optimum)))
    }

    /// The same of the interior point: it calls these three infeasible, and has the optimum of 660 and 1205.
    /// The interior point of HiGHS 1.16.1 calls 399 infeasible as well.
    @Test(arguments: [399, 1306, 1368] as [UInt64])
    func theInteriorPointFindsTheOptimumThatTheSimplexFinds(_ seed: UInt64) async throws {
        let optimum = try #require(LeftOutColumnsFamiliesTests.reached[seed])
        let answer = try await InteriorPoint().solve(ReviewPRE14GroupFamilies.lp(seed), context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .infinity) - optimum) <= 1e-6 * max(1, abs(optimum)))
    }
}
