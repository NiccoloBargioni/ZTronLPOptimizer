// Findings of group PRE-22 (rules P2, P3 and P4 as bound changes, M2 of §7.3) in code that is
// not the group's own. Each is a bare failing test: nothing is repaired here.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: findings of M2 (PRE-22)")
struct PresolveM2FindingTests {
    /// Mode `.full`'s `forcingRows()` has no guard for column bounds that cross. Called on a
    /// workspace outside a pass it fixes over them: `x + y ≤ 1` with x in [1, 0] and y in
    /// [0, 1] has no point and reads as forcing at upper (L = 1); the row goes, x is fixed
    /// at 1 and y at 0, and the crossing is no longer in the problem
    /// (`forcing_needs_consistent_bounds` in `verification/lean/BoundRulesAsBounds.lean`).
    /// The form of mode `.boundsOnly`, `forcingRowsAsBounds()`, leaves such a row alone.
    ///
    /// Not reached in a run: every pass begins with `normalizeBounds` on every active column,
    /// and in mode `.full` nothing writes a column bound between that and P3
    /// (`PresolveMILPTests/aRowWithCrossedBoundsIsNotForced` has the run, which is
    /// infeasible). So this is the function called by hand, and what a change of the order
    /// of a pass would meet.
    @Test func theFullFormOfP3FixesOverCrossedBounds() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [1], c: [1, 1], xl: [1, 0], xu: [0, 1])
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        ws.forcingRows()
        #expect(ws.rowActive == [true] && ws.columnActive == [true, true])
        #expect(ws.statistics.fired(.forcingRows) == 0 && ws.steps.isEmpty)
    }
}
