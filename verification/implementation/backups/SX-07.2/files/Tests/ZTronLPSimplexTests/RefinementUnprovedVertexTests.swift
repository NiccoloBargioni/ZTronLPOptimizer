import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Finding A2-03, where the basis is intact: the refinement pass recomputes the vertex of the
// optimal basis on a fresh factorization, the vertex is outside the tolerances, the pass
// cannot repair it, and `.optimal` stands on that vertex. Staged with `StagedBasis`
// (RefinementBasisSwapTests.swift): from the first refactorization of the pass on, every solve
// with B is off in its first component.

@Suite struct RefinementUnprovedVertexTests {
    /// The reference run, without the pass, and a run whose pass sees the skewed vertex.
    static func runs(
        costScale: Double, skew: Double, configure: (inout SimplexEngine) -> Void
    ) async throws -> (reference: SimplexOutcome, result: SimplexOutcome) {
        let lp = stagedLP(costScale: costScale)
        let reference = try await runStaged(lp, StagedBasis()) { $0.faults.skipRefinement = true }
        try #require(reference.outcome.status == .optimal)
        #expect(abs(reference.outcome.x[0] - 1.6) <= 1e-12 && abs(reference.outcome.x[1] - 1.2) <= 1e-12)
        var staged = StagedBasis()
        staged.skewFrom = reference.calls + 1
        staged.skew = skew
        let result = try await runStaged(lp, staged, configure: configure)
        #expect(result.calls > reference.calls, "the pass refactorized: \(result.calls) after \(reference.calls)")
        return (reference.outcome, result.outcome)
    }

    /// The pass measures the vertex 998 outside a bound and then gives up: its budget is 0, or
    /// a stop is raised inside it.
    @Test(arguments: [false, true])
    func aRecomputedVertexOutsideTheTolerancesIsNotTheAnswer(_ stop: Bool) async throws {
        let (reference, result) = try await Self.runs(costScale: 1, skew: -1000) {
            if stop { $0.faults.stopInsideRefinement = true } else { $0.faults.refinementIterationLimit = 0 }
        }
        withKnownIssue("A2-03: the pass gives up and .optimal stands on the vertex it measured outside its bounds") {
            expectUpdatedAnswer(result, reference, warning: "recomputed on a fresh factorization")
        }
    }

    /// With costs of 1e7 and a vertex at −1e12, rounding is above both tolerances and the pass
    /// has nothing to refine. The vertex still has to be measured.
    @Test func aRecomputedVertexThePassCannotRefineIsStillMeasured() async throws {
        let (reference, result) = try await Self.runs(costScale: 1e7, skew: -1e12) { _ in }
        withKnownIssue("A2-03: the pass returns before measuring the recomputed vertex and .optimal stands on it") {
            expectUpdatedAnswer(result, reference, warning: "recomputed on a fresh factorization")
        }
    }
}
