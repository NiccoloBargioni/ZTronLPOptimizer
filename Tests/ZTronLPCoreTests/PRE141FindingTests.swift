// Review of PRE-14.1, a finding (low, wording): `MergedRange.lowerFromRemoved` says "it is
// strictly above the kept row's" end; after `movedOntoTheKeptEnd()` the flag stays true and
// `lower` is the kept row's own end. Red on the code as it stands.

import Testing
@testable import ZTronLPCore

@Suite struct PRE141FindingTests {
    /// `x + y = 0.1` and `3x + 3y = fl(3·0.1)`: merged [0.1 + 2⁻⁵⁶, 0.1], lower from the
    /// removed row; moved onto the kept end it is [0.1, 0.1] and `lowerFromRemoved` is still
    /// true, while its comment says `lower` is then strictly above the kept row's lower end
    /// (0.1). What should hold: the flag's comment is true of every value the type returns.
    @Test func theFlagOfAMovedEndIsWhatItsCommentSays() {
        let tenth = 0.1
        let lp = denseLP(rows: [[1, 1], [3, 3]], rl: [tenth, 3 * tenth], ru: [tenth, 3 * tenth],
                         c: [0, 0], xl: [0, 0], xu: [9, 9])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let pairs = workspace.duplicateRowPairs()
        #expect(pairs.count == 1)
        guard pairs.count == 1 else { return }
        let moved = workspace.mergedRange(kept: 0, removed: 1, ratio: pairs[0].ratio).movedOntoTheKeptEnd()
        #expect(moved.lower == tenth && moved.upper == tenth)
        // The comment: "Whether `lower` is the removed row's end: it is strictly above the kept row's."
        #expect(!moved.lowerFromRemoved || moved.lower > workspace.rl[0],
                "lowerFromRemoved = \(moved.lowerFromRemoved), lower = \(moved.lower), kept rl = \(workspace.rl[0])")
    }
}
