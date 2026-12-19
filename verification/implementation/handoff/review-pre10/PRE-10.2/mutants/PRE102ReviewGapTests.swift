// Review of PRE-10.2: tests for lines of `widen` that no test of the step notices.
// Green on the code as it stands; red on the mutants in this folder.

import Testing
@testable import ZTronLPCore

// `inf` is the test target's own (`Support/TestModels.swift`).

@Suite struct PRE102ReviewGapTests {

    /// G1 (mutant M1, `M1-infinite-bound-keeps-number.diff`): a side that an infinite bound
    /// of the slack sends to ∓∞ is infinite exactly, and its number becomes 0 (the doc of
    /// `widen`). The step's tests only meet that branch on rows whose number is already 0.
    ///
    ///     1 ≤ x + 0.1·s1 + s2 ≤ 2    s1 in [1, 3], s2 in [0, +∞), no cost on either
    ///
    /// s1 leaves 2⁻⁵⁵ on rl and 1.5·2⁻⁵⁴ on ru (`theRoundingOfAWideningIsAccounted`); s2 then
    /// sends rl to −∞ (a = 1 > 0 takes xu = +∞ off rl) and takes 0 off ru.
    @Test func anInfiniteBoundClearsTheNumberOfTheSideItOpens() {
        let lp = denseLP(rows: [[1, 0.1, 1]], rl: [1], ru: [2], c: [1, 0, 0], xl: [0, 1, 0], xu: [10, 3, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.columnActive == [true, false, false])
        #expect(workspace.rl == [-inf] && workspace.ru == [0x1.e666666666666p+0])
        #expect(workspace.rlRounding == [0] && workspace.ruRounding == [0x1.8p-54], "\(workspace.rlRounding) \(workspace.ruRounding)")
    }

    /// G2 (mutants M2 `M2-overflow-leaves-bound.diff`, M3 `M3-overflow-number-zero.diff`): a
    /// product of two finite factors that overflows. No test of the step has one.
    ///
    ///     1 ≤ x + 1e200·s ≤ 2    s in [0, 1e200], no cost
    ///
    /// a·xu = 1e400 overflows: rl ← 1 − (+∞) = −∞ and its number +∞ (the doc: "as in
    /// `substitute`"); ru ← 2 − 1e200·0 = 2, exact. Not widened, the row would keep x ≥ 1,
    /// which s = 1e-200 does not need.
    @Test func aProductThatOverflowsOpensTheSide() {
        let lp = denseLP(rows: [[1, 1e200]], rl: [1], ru: [2], c: [1, 0], xl: [-10, 0], xu: [10, 1e200])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.columnActive == [true, false])
        #expect(workspace.rl == [-inf] && workspace.ru == [2], "\(workspace.rl) \(workspace.ru)")
        #expect(workspace.rlRounding == [inf] && workspace.ruRounding == [0], "\(workspace.rlRounding) \(workspace.ruRounding)")
        #expect(workspace.rowShift == [0] && workspace.rowCount == [1])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        #expect(pre.reduced.rl == [-inf] && pre.reduced.ru == [2])
    }
}
