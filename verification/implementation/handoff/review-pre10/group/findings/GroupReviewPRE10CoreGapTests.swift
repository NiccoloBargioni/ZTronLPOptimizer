// Closing review of group PRE-10: a gap in the tests of repair A. Passes on the code as the
// group leaves it and fails on the mutant `mutants/widen-second-slack-overwrites.diff`.
// Compiles inside `pkg/Tests/ZTronLPCoreTests`.

import Testing
@testable import ZTronLPCore

@Suite struct GroupReviewPRE10CoreGapTests {
    /// Two slacks of one row, taken in one call of the rule: the first moves 1e10 into the
    /// lower side, the second 1, and nothing moves into the upper side.
    ///
    ///     1e10 + 1 + 100 + 500 ≤ x + s1 + s2 ≤ 3e10,   s1 in [0, 1e10], s2 in [0, 1]
    ///
    /// The number of the lower side is the sum, 1e10 + 1, as two substituted columns of
    /// those sizes leave `rowShift`; the widened bound is 600 exactly. With x leaving at 100
    /// the empty row is missed by 500 and judged at 1e-7·(1 + 100 + 1e10 + 1): not refused,
    /// as with one slack (`aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt`). A second
    /// widening that overwrote the first would leave the number 1 and refuse it.
    @Test func theWideningsOfTwoSlacksOfOneRowAddUp() {
        let lp = denseLP(
            rows: [[1, 1, 1]], rl: [1e10 + 1 + 100 + 500], ru: [3e10], c: [1, 0, 0], xl: [-1000, 0, 0],
            xu: [1000, 1e10, 1])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(!workspace.columnActive[1] && !workspace.columnActive[2])
        #expect(workspace.rl == [600] && workspace.ru == [3e10], "\(workspace.rl) \(workspace.ru)")
        #expect(workspace.shift(row: 0, side: .lower) == 1e10 + 1, "\(workspace.rlWidening)")
        #expect(workspace.shift(row: 0, side: .upper) == 0, "\(workspace.ruWidening)")
        workspace.setBounds(column: 0, lower: 100, upper: 100)
        workspace.substitute(row: 0, coefficient: 1, value: 100)
        workspace.deactivate(column: 0)
        #expect(workspace.rl == [500])
        #expect(workspace.emptyRowViolation(0) == nil, "\(String(describing: workspace.emptyRowViolation(0)))")
    }
}
