// Closing review of group PRE-16 (2026-12-14). The branch and bound takes the "infeasible"
// of its root presolve (bounds only, so the singleton rows and the rule on bounds that
// cross of 2026-12-14) as its answer (`BranchAndBound.solve`: "bound tightening found the
// model infeasible"), whatever the root problem answers. A finding as a test that fails on
// the code as it stands. Target: ZTronLPBranchAndBoundTests. Nothing is repaired.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

@Suite struct ReviewPRE16GroupBranchAndBoundFindingTests {
    /// min z + w + i:  `1000·z ≥ 1000.000001`,  `z + w ≥ 0`,  `i + w ≥ 1.5`,  0 ≤ z ≤ 1,
    /// w ≥ 0, i integer in [0, 3]. z = 1.000000001 (the bound missed by 1e-9, a hundredth
    /// of the tolerance), w = 0, i = 2 is a point; the simplex answers "optimal" on the
    /// relaxation. The branch and bound should not call the model infeasible.
    @Test func aRowAgainstABoundMissedByLessThanTheToleranceIsNotInfeasible() async throws {
        let inf = Double.infinity
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3, [(0, 0, 1000), (1, 0, 1), (1, 1, 1), (2, 1, 1), (2, 2, 1)]),
            c: [1, 1, 1], xl: [0, 0, 0], xu: [1, inf, 3], rl: [1000.000001, 0, 1.5], ru: [inf, inf, inf],
            integerColumns: [2])
        let relaxation = try await Simplex().solve(lp)
        let search = try await BranchAndBound().solve(lp)
        #expect(relaxation.status.hasSolution, "the relaxation: \(relaxation.status)")
        #expect(search.status.hasSolution, "branch and bound: \(search.status), \(search.warnings)")
    }
}
