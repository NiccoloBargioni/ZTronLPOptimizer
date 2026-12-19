// The empty-row check of the presolve as the interior point meets it (specification v0.2 §4.3
// as revised 2026-12-12, §13.17 item 27). The interior point returns the presolve's
// "infeasible" as its own answer, with no second solve.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

@Suite struct EmptyRowCheckInteriorPointTests {
    /// A confirmation, written after the repair. `x + y ≥ 3e10 + 1` with x = 1e10 and
    /// y = 2e10 (equal bounds): the row is missed by 1, 3e-11 of its terms and far beyond
    /// what rounding explains (4·ulp(3e10) = 1.5e-5; every number is an integer a double
    /// holds). The presolve refuses the empty row and the interior point answers
    /// infeasible, as the simplex does with and without presolve
    /// (`EmptyRowCheckEngineTests`). Before the repair the presolve solved the model at its
    /// relative tolerance, 1e-7·(1 + 3e10) = 3000.
    @Test func aRowMissedByMoreThanRoundingIsInfeasible() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1)]),
            c: [1, 1], xl: [1e10, 2e10], xu: [1e10, 2e10], rl: [30_000_000_001], ru: [.infinity],
            names: LPNames(columns: ["x", "y"], rows: ["sum"]))
        let answer = try await InteriorPoint().solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(answer.warnings.contains { $0.contains("presolve found the model infeasible") }, "\(answer.warnings)")
    }
}
