// An open finding, kept as a bare failing test: red on purpose (2026-12-13). Seen by the
// author of the overflow repair and by the session beside that repair (finding F1 of the
// step review of PRE-11.3; the owner: "Yes, repair the overflow case, then PRE-12"). Not
// repaired: the owner's word covers the overflow case, and this is the simplex's own answer
// without presolve, which the repair made the default answer on such a model. Specification
// v0.2 §13.17 item 29.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct PresolvePointFiniteFindingTests {
    /// `min x`, `x + 1e-300·s = 1e9`, x ≥ 0, s ≥ 0 without cost (the model "a slack" of
    /// `PresolvePointFiniteEngineTests`). In exact arithmetic the optimum is 0 (x = 0,
    /// s = 1e309, no double). Among doubles, s = 1e308 gives 1e-300·1e308 = 1e8 and x = 9e8
    /// satisfies the row to the rounding of a sum at 1e9 (one unit in the last place there
    /// is 1.2e-7): a feasible point with the objective 9e8. The simplex answers "optimal"
    /// with the point (1e9, 0) and the objective 1e9, with and without presolve: the reduced
    /// cost of s is −1e-300, below every tolerance, so s never enters.
    /// What should hold: an answer "optimal" is not above the objective of a feasible point
    /// by a tenth of its own value; or the answer is not "optimal".
    @Test(arguments: [true, false])
    func anOptimalAnswerIsNotAboveAFeasiblePointByATenth(_ presolve: Bool) async throws {
        let (_, lp) = PresolvePointFiniteModels.all[2]
        let witness = [9e8, 1e308]
        // The witness is feasible: its row violation is rounding at 1e9 (at most two units
        // in the last place, 2.4e-7), and both columns are within their bounds.
        let violation = lp.maxViolation(at: witness)
        #expect(violation.rows <= 2.4e-7, "the witness violates the row by \(violation.rows)")
        #expect(lp.objective(at: witness) == 9e8)
        for method in [Simplex.Method.dual, .primal] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp)
            if answer.status == .optimal, let objective = answer.objectiveValue {
                #expect(
                    objective <= 9e8,
                    "\(method), presolve \(presolve): optimal with the objective \(objective); a feasible point has 9e8")
            }
        }
    }
}
