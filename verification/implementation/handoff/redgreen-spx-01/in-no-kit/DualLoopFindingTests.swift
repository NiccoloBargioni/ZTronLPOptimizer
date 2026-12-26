import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Findings of the author of group SPX-01 (2026-12-22) in code that is not the group's, each as
/// a bare failing test. Nothing here is repaired, and the file is in none of the group's kits.
@Suite struct DualLoopFindingTests {
    /// The dual loop answers `.cutoff` on the values its pivots left: no residual check stands
    /// between the last factorization and that answer. `.optimal` and `.infeasible` have a
    /// pass of their own that computes the values again and checks them (for the first 8
    /// conclusions of a call of the loop); `.cutoff` has none.
    ///
    /// minimize Σ x_k with x_k ≥ 1 as row k, 60 rows, unscaled: each pivot of the dual method
    /// adds 1 to the objective, so with the cutoff 30.5 the run ends after 31 pivots, on one
    /// factorization. The engine has then made no residual check at all.
    ///
    /// The same before the group for a run this short. What the group changes: until SPX-01.6
    /// the loop checked every 50 iterations, so an answer of cutoff rested on values at most
    /// 50 pivots from a check; since then they are as far from one as the last factorization
    /// (100 updates with the dense LU).
    @Test func anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen() async throws {
        let lp = DualLoopTests.aColumnForEachRow(60)
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: 30.5, iterationLimit: nil, gate: &gate)
        let checks = engine.residualChecks
        // The control: the run is the one described.
        #expect(outcome.status == .cutoff && outcome.iterations == 31, "\(outcome.status) after \(outcome.iterations) iterations")
        #expect(
            checks > 0,
            "answered \(outcome.status) after \(outcome.iterations) pivots and \(outcome.refactorizations) factorizations with \(checks) residual checks")
    }
}
