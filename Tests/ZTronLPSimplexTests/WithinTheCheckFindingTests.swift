// A finding met during the repair of `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit`
// (`Simplex.withinTheCheck`): a bare failing test, red on purpose.

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPNumerics
import ZTronLPTestSupport

@Suite struct WithinTheCheckFindingTests {
    /// Medium (a check that passes a wrong answer; no solve was seen to return one through it).
    /// `Simplex.holdsByTheCheck`, by which the certified postsolve keeps an answer (item 95), reads the
    /// floor of `CompiledLP.dualBound(y:tolerance:)`, which leaves out the term of a multiplier within
    /// 1e-7 that leans on a side that is not there. Here rows have terms of 1e11, and what is left out
    /// is worth 11.5: the point is worth −55.796 and called proved, and the optimum (exact arithmetic,
    /// and HiGHS 1.16.1) is −67.266. `CompiledLP.dualBound(y:near:missing:)`, which leaves nothing out,
    /// puts the floor at −67.272.
    @Test func anAnswerFarAboveTheOptimumDoesNotHoldByTheCheck() async throws {
        let lp = CancellingRows.lp(194)
        let first = try await Simplex(.primal).solve(lp, context: SolveContext())
        try #require(abs((first.objectiveValue ?? .nan) + 67.26618481477105) <= 1e-9)
        let strategy = Simplex(.primal, maxIterations: 50, presolve: false, scaling: .none)
        var engine = strategy.engine(on: Scaler.scale(lp, mode: .none), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        let run = try await engine.run(
            method: .primal, warmStart: .incremental(parent: first.basis, changes: []), cutoff: nil, iterationLimit: nil,
            gate: &gate)
        try #require(lp.objective(at: run.x) > -56)
        #expect(!Simplex.holdsByTheCheck(x: run.x, y: run.y, on: lp, tolerances: strategy.tolerances))
    }
}
