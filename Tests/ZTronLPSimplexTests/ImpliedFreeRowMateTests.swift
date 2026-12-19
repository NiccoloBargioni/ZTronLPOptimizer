// Test attempts for the two paths beside the critical finding of the closing review of group
// PRE-12 (2026-12-13), written before any repair, on the owner's word ("Yes": repair the
// critical finding, with test attempts for the two neighbouring paths first).
//
// The critical finding (`ReviewPRE12GroupSimplexFindingTests`): rule P6 takes a column whose
// bounds its row implies, reading the bounds of the row's other columns while they are
// crossed; the crossed bounds are then collapsed to their midpoint, which is outside the box
// the test read, and the value the postsolve gives the column is outside its bound by the
// ratio of the two entries times half the crossing.
//
// The two paths here reach a row-mate outside the box the test read without crossed bounds
// at the moment of the test.
//
// Results (the tests below are unchanged since they were written):
// - `aRowMateWhoseBoundsCrossInALaterPass`: red with 8 issues on the code of the group
//   ("optimal" with x0 = −0.05 and −0.095 where the run without presolve says
//   "infeasible"), green on the rule as it was before PRE-12.3, green since the repair
//   (verification/implementation/handoff/redgreen-pre12/repair/).
// - `aRowMateLeftOutsideItsBoundWithinTheTolerance`: passed before the repair and passes
//   after it. The simplex does not stop at the basis the comment describes on these two
//   models; that is one attempt and no proof that the path cannot be reached.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct ImpliedFreeRowMateTests {
    /// Path (a), the author's third finding of PRE-12: the bounds of the row-mate are crossed
    /// in a later pass, after the column was taken.
    ///
    ///     min x0 + 2r·x1     x0 + r·x1 = r     x1 + x2 ≥ 6 + eps     x2 = 5
    ///     0 ≤ x0 ≤ r,  0 ≤ x1 ≤ 1,  0 ≤ x2 ≤ 10
    ///
    /// x1 ≤ 1 and x1 ≥ 1 + eps: infeasible by eps, as the model of the critical finding. In
    /// the first pass the second row has two columns; the third row fixes x2; P6 reads
    /// x1 in [0, 1] and takes x0. In the second pass x2 leaves, the second row is a singleton
    /// row and gives x1 the bounds [1 + eps, 1].
    static func laterPass(ratio r: Double, eps: Double) -> CompiledLP {
        let a = SparseCSC.fromTriplets(
            rows: 3, cols: 3,
            [
                (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: r),
                (row: 1, col: 1, value: 1.0), (row: 1, col: 2, value: 1.0),
                (row: 2, col: 2, value: 1.0),
            ])
        return CompiledLP(
            a: a, c: [1, 2 * r, 0], xl: [0, 0, 0], xu: [r, 1, 10], rl: [r, 6 + eps, 5], ru: [r, .infinity, 5])
    }

    /// Path (b): no bound is crossed anywhere. The problem is feasible, and the reduced
    /// problem has a basis the simplex may stop at with the row-mate basic and outside its
    /// bound by less than the feasibility tolerance.
    ///
    ///     min x0 + (r + 1)·x1 + 2·x3     x0 + r·x1 = r     x1 − x2 + x3 = 0
    ///     0 ≤ x0 ≤ r,  0 ≤ x1 ≤ 1,  1 + delta ≤ x2 ≤ 2,  0 ≤ x3 ≤ 1
    ///
    /// The optimum is x = (0, 1, 1 + delta, delta) with objective r + 1 + 2·delta. With x0
    /// taken by P6 the cost of x1 is 1 and x1 = 1 + delta, x3 = 0 is a basis that is dual
    /// feasible and violates x1 ≤ 1 by delta; the postsolve then gives x0 = −r·delta.
    static func withinTolerance(ratio r: Double, delta: Double) -> CompiledLP {
        let a = SparseCSC.fromTriplets(
            rows: 2, cols: 4,
            [
                (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: r),
                (row: 1, col: 1, value: 1.0), (row: 1, col: 2, value: -1.0), (row: 1, col: 3, value: 1.0),
            ])
        return CompiledLP(
            a: a, c: [1, r + 1, 0, 2], xl: [0, 0, 1 + delta, 0], xu: [r, 1, 2, 1], rl: [r, 0], ru: [r, 0])
    }

    /// What should hold on either path: the default presolve gives the status the problem as
    /// given has without it, and an optimal point keeps its bounds and rows to 1e-6.
    static func judge(_ lp: CompiledLP, _ method: Simplex.Method, _ label: String) async throws {
        let answer = try await Simplex(method).solve(lp)
        let plain = try await Simplex(method, presolve: false).solve(lp)
        #expect(answer.status == plain.status, "\(label): presolve: \(answer.status), without: \(plain.status)")
        if answer.status == .optimal, let x = answer.primal {
            let violation = lp.maxViolation(at: x)
            #expect(
                violation.bounds <= 1e-6 && violation.rows <= 1e-6,
                "\(label): x = \(x), \(violation); without presolve: \(plain.status), x = \(String(describing: plain.primal))")
        }
    }

    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRowMateWhoseBoundsCrossInALaterPass(_ method: Simplex.Method) async throws {
        try await Self.judge(Self.laterPass(ratio: 1e6, eps: 1e-7), method, "eps 1e-7")
        try await Self.judge(Self.laterPass(ratio: 1e6, eps: 1.9e-7), method, "eps 1.9e-7")
    }

    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRowMateLeftOutsideItsBoundWithinTheTolerance(_ method: Simplex.Method) async throws {
        try await Self.judge(Self.withinTolerance(ratio: 1e6, delta: 5e-8), method, "delta 5e-8")
        try await Self.judge(Self.withinTolerance(ratio: 1e9, delta: 5e-8), method, "ratio 1e9, delta 5e-8")
    }
}
