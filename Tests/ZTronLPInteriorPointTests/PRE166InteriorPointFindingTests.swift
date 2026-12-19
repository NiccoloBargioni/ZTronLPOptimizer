// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a
// scratch copy, 2026-12-14, written by the session as a test that failed on purpose.
// Repaired the same day on the owner's word ("we make the same pick" as HiGHS;
// `ZTronLPCoreTests.CrossedBoundsRuleTests` has the rule): green since.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

/// `z = B` and `z = B + δ` on one column z ≥ 0 has no point; as the finding was met, the
/// presolve fixed z at the midpoint (v0.1's rule) and the interior point answered
/// "optimal", with and without crossover. Since the repair the presolve answers
/// "infeasible". The same finding as `PRE166SimplexFindingTests`; older than group PRE-16.
/// (The two-column models, which rule P8 would turn into this one, are answered
/// "infeasible" today: `InfeasibleModelTests`.)
@Suite struct PRE166InteriorPointFindingTests {
    @Test func twoRowsThatContradictOnOneColumnAreNotCalledOptimal() async throws {
        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1), (1, 0, 1)]), c: [1], xl: [0], xu: [Double.infinity],
                rl: [big, big + delta], ru: [big, big + delta])
            for crossover in [InteriorPoint.Crossover.lite, .none] {
                let analysis = try await InteriorPoint(crossover: crossover).solve(lp)
                #expect(!analysis.status.hasSolution, "z = \(big), z = \(big) + \(delta), crossover \(crossover): \(analysis.status)")
            }
        }
    }
}
