// Closing review of group PRE-16 (2026-12-14), the rule on bounds that cross:
// `PresolveWorkspace.singletonRowHolds(row:coefficient:at:)` promises that nothing of the
// workspace is changed on return. `CrossedBoundsRuleTests.askingWhetherARowHoldsChangesNothing`
// compares the six arrays the function itself saves and restores, so it cannot fail on
// anything else `substitute` comes to write (`mutants/M6-substitute-writes-one-more-thing.diff`).
// This test reads the rest of the workspace too. Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE16GroupWorkspaceGapTests {
    @Test func askingWhetherARowHoldsChangesNothingElseEither() {
        let inf = Double.infinity
        // 0.7·z + f = 7e8 + 2 with f fixed at 2 (so the row has a shift and a rounding of its
        // own once f is substituted), and 1e6·z = 1e6 + 0.05; z ≥ 0.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 0.7), (0, 1, 1), (1, 0, 1e6)]), c: [1, 1],
            xl: [0, 2], xu: [inf, 2], rl: [7e8 + 2, 1e6 + 0.05], ru: [7e8 + 2, 1e6 + 0.05])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        #expect(workspace.fixedColumns() == nil)
        workspace.changed = false
        func picture(_ w: PresolveWorkspace) -> [[Double]] {
            [
                w.rl, w.ru, w.rlRounding, w.ruRounding, w.rowShift, w.rowCount.map(Double.init), w.rlWidening, w.ruWidening,
                w.xl, w.xu, w.c, [w.c0], w.removedValue, w.columnCount.map(Double.init),
                w.rowActive.map { $0 ? 1 : 0 }, w.columnActive.map { $0 ? 1 : 0 },
                [w.changed ? 1 : 0, w.usedRulesBeyondV01 ? 1 : 0, Double(w.steps.count), w.unboundedDirection],
                [.lower, .upper].flatMap { side in (0..<2).map { w.emptyRowTolerance(row: $0, side: side) } },
                [.lower, .upper].flatMap { side in (0..<2).map { w.shift(row: $0, side: side) } },
            ]
        }
        let before = picture(workspace)
        let statistics = workspace.statistics
        let answers = [
            workspace.singletonRowHolds(row: 0, coefficient: 0.7, at: 1e9),
            workspace.singletonRowHolds(row: 0, coefficient: 0.7, at: 1e9 + 1),
            workspace.singletonRowHolds(row: 1, coefficient: 1e6, at: 1.00000005),
            workspace.singletonRowHolds(row: 1, coefficient: 1e6, at: 1),
        ]
        #expect(answers == [true, false, true, false])
        #expect(picture(workspace) == before)
        #expect(workspace.statistics == statistics)
        // Asked a second time, the same answers: nothing the tolerance reads has grown.
        let again = [
            workspace.singletonRowHolds(row: 0, coefficient: 0.7, at: 1e9),
            workspace.singletonRowHolds(row: 1, coefficient: 1e6, at: 1),
        ]
        #expect(again == [true, false])
        #expect(picture(workspace) == before)
    }
}
