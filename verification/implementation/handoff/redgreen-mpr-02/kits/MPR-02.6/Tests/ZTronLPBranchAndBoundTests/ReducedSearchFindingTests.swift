// Findings met while group MPR-02 (branch and bound on the reduced problem) was built, in
// code that is not the group's. Each is a bare failing test: nothing here is repaired.
// Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite("MPR-02: findings in other code")
struct ReducedSearchFindingTests {
    /// `ReviewPRE22Models.freedThenLoosened` (specification §13.17 item 57 (b); in the Core
    /// tests `ReduceMILPFindingTests.theExpandedOptimumHoldsTheFreedRowInModeReduceMILP`)
    /// through the search. `.boundsOnly` ends optimal at 0.55, at (1.00000005, 0.95, 1, 0.5).
    /// With `.reduce` the presolve of mode `.reduceMILP` removes the first row and then
    /// fixes x1 at 1 through the missing row, so every point of the reduced problem expands
    /// to a point that misses that row by 0.05. The search drops them all (step MPR-02.3)
    /// and has no answer for a model that has one.
    @Test func theSearchOnTheReducedProblemAnswersTheModelOfItem57b() async throws {
        let lp = ReviewPRE22Models.freedThenLoosened()
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        print(
            "MPR-02 finding, freedThenLoosened: .boundsOnly \(plain.status) \(String(describing: plain.objectiveValue));",
            ".reduce \(reduced.status) \(String(describing: reduced.objectiveValue)), warnings \(reduced.warnings)")
        #expect(reduced.status == plain.status, ".reduce ends \(reduced.status), .boundsOnly \(plain.status)")
        #expect(
            abs((reduced.objectiveValue ?? .nan) - (plain.objectiveValue ?? .nan)) <= 1e-9,
            ".reduce: \(String(describing: reduced.objectiveValue)), .boundsOnly: \(String(describing: plain.objectiveValue))")
    }
}
