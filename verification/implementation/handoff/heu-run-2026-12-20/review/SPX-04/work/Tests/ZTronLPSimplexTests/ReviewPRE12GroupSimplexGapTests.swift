// Closing review of group PRE-12 (implied free columns): the critical finding against the
// simplex, settled. The test below is the reviewer's, unchanged: red with 4 issues on the
// code of the group (verification/implementation/handoff/redgreen-pre12/repair/red-before.log),
// green since the repair of 2026-12-13 (the promise of an implied free column is checked
// after the passes, `PresolveWorkspace.impliedFreePromisesHold()`; where it fails the
// presolve runs again with free columns only). It was filed as
// `ReviewPRE12GroupSimplexFindingTests`; a settled finding leaves the finding suites. The
// comment of the model describes the answer before the repair.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct ReviewPRE12GroupSimplexGapTests {
    /// The model, r the ratio of the row-mate's entry to the singleton's, eps the crossing:
    ///
    ///     min x0 + 2r·x1    x0 + r·x1 = r    x1 ≥ 1 + eps (a row)    0 ≤ x0 ≤ r, 0 ≤ x1 ≤ 1
    ///
    /// x1 ≤ 1 and x1 ≥ 1 + eps: the problem as given is infeasible by eps. Before PRE-12 the
    /// presolve found it infeasible, and without presolve the simplex says so. With the group:
    /// the singleton row gives x1 the crossed bounds [1 + eps, 1]; in the same pass P6 asks
    /// `isImpliedFree` for x0, which reads the crossed bounds of x1 (it refuses crossed bounds
    /// of the column itself only), implied range [0, −r·eps], and takes x0 with its row; x1 is
    /// then an empty column fixed at 1 + eps, and the postsolve gives x0 = r − r(1 + eps) =
    /// −r·eps. Measured, r = 1e6, eps = 1e-7: "optimal", x0 = −0.05000000016298145, no warning
    /// (both methods; the interior point with `.none` likewise). The bound x0 ≥ 0 is missed
    /// by 5e5 times the feasibility tolerance, and the miss grows with r without limit.
    static func model(ratio r: Double, eps: Double) -> CompiledLP {
        let a = SparseCSC.fromTriplets(
            rows: 2, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: r), (row: 1, col: 1, value: 1.0)])
        return CompiledLP(a: a, c: [1, 2 * r], xl: [0, 0], xu: [r, 1], rl: [r, 1 + eps], ru: [r, .infinity])
    }

    @Test(arguments: [Simplex.Method.dual, .primal])
    func anImpliedFreeColumnIsNotTakenOverTheCrossedBoundsOfARowMate(_ method: Simplex.Method) async throws {
        let lp = Self.model(ratio: 1e6, eps: 1e-7)
        let answer = try await Simplex(method).solve(lp)
        let plain = try await Simplex(method, presolve: false).solve(lp)
        // What should hold: the default presolve gives the status the problem as given has
        // without it, and an optimal point keeps its bounds to the feasibility tolerance.
        #expect(answer.status == plain.status, "presolve: \(answer.status), without: \(plain.status)")
        if answer.status == .optimal, let x = answer.primal {
            #expect(lp.maxViolation(at: x).bounds <= 1e-6, "x = \(x)")
        }
    }
}
