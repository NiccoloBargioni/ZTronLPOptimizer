// Review of PRE-14.1, a test gap: no test of `movedOntoTheKeptEnd()` on a range that crosses
// with both ends from one row. Green on the code as it stands; red on
// `mutants/drop-one-from-each-row.diff`.

import Testing
@testable import ZTronLPCore

@Suite struct PRE141GapTests {
    static func merged(_ rows: [[Double]], rl: [Double], ru: [Double]) -> PresolveWorkspace.MergedRange? {
        let lp = denseLP(rows: rows, rl: rl, ru: ru, c: [0, 0], xl: [0, 0], xu: [9, 9])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        guard pairs.count == 1, pairs[0].kept == 0, pairs[0].removed == 1 else { return nil }
        return workspace.mergedRange(kept: 0, removed: 1, ratio: pairs[0].ratio)
    }

    /// A row crossed in itself is not moved: the removed row 6 ≤ 2x + 2y ≤ 4 (both ends from
    /// it, [3, 2], gap 1) and the kept row 6 ≤ x + y ≤ 5 beside 0 ≤ 2x + 2y ≤ 20 (both ends
    /// the kept row's, gap 1) come back as they are.
    @Test func aRowCrossedInItselfIsNotMoved() {
        let removedCrossed = Self.merged([[1, 1], [2, 2]], rl: [0, 6], ru: [10, 4])
        #expect(removedCrossed?.lowerFromRemoved == true && removedCrossed?.upperFromRemoved == true
            && removedCrossed?.gap == 1, "\(String(describing: removedCrossed))")
        #expect(removedCrossed?.movedOntoTheKeptEnd() == removedCrossed, "\(String(describing: removedCrossed?.movedOntoTheKeptEnd()))")
        let keptCrossed = Self.merged([[1, 1], [2, 2]], rl: [6, 0], ru: [5, 20])
        #expect(keptCrossed?.lowerFromRemoved == false && keptCrossed?.upperFromRemoved == false
            && keptCrossed?.gap == 1, "\(String(describing: keptCrossed))")
        #expect(keptCrossed?.movedOntoTheKeptEnd() == keptCrossed, "\(String(describing: keptCrossed?.movedOntoTheKeptEnd()))")
    }
}
