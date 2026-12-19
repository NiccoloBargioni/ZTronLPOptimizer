// Review of PRE-10.2 (rule P5, the reduction). Findings as bare failing tests.

import Testing
@testable import ZTronLPCore

@Suite struct PRE102ReviewFindingTests {
    static let inf = Double.infinity

    /// F1. `widen(row:coefficient:lower:upper:)` adds the larger of the two products to
    /// `rowShift`, which the empty-row check (`emptyRowViolation`) applies to BOTH sides.
    /// The far side's product (a·xu = 1e10, taken off rl) inflates the tolerance of the near
    /// side (ru, which moved by a·xl = 0) to 1e-7·(1 + 1e10 + 200) ≈ 1000.
    ///
    ///     r0: −5 ≤ x + y + s ≤ 0      r1: x = 100     r2: y = 100
    ///     x, y in [−1000, 1000], s in [0, 1e10] with no cost; min x + y
    ///
    /// Infeasible: 200 + s ≤ 0 with s ≥ 0. Pass 1: singleton rows fix x, y; P5 widens r0 to
    /// [−5 − 1e10, 0]. Pass 2: x, y substituted, r0 empty with ru = −200: 0 ≤ −200 fails by
    /// 200, and the check lets it through with a tolerance of ≈ 1000. Without P5 the run says
    /// infeasible (r0 is the singleton row −205 ≤ s ≤ −200 against s ≥ 0).
    @Test func anEmptyRowAfterAWideningIsJudgedAtTheSizeOfItsOwnSide() {
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 0, 0], [0, 1, 0]], rl: [-5, 100, 100], ru: [0, 100, 100], c: [1, 1, 0],
            xl: [-1000, -1000, 0], xu: [1000, 1000, 1e10])
        let without = Presolve.run(lp, options: .init(rules: .v01))
        guard case .infeasible = without.outcome else {
            Issue.record("without P5: \(without.outcome)")
            return
        }
        for (name, rules) in [("v01+P5", Presolve.Options.Rules.v01.union(.slackColumns)), ("all+P5", Presolve.Options.Rules.all.union(.slackColumns))] {
            let with = Presolve.run(lp, options: .init(rules: rules))
            let isInfeasible: Bool
            if case .infeasible = with.outcome { isInfeasible = true } else { isInfeasible = false }
            #expect(
                isInfeasible,
                "with \(name): \(with.outcome), rows left \(with.reduced.m), columns left \(with.reduced.n), c0 \(with.reduced.c0)")
        }
    }

    /// F1, the mechanism on the workspace: after the widening of `−5 ≤ x + s ≤ 0` by s in
    /// [0, 1e10], the upper side has moved by 0, and an empty row whose upper side misses 0
    /// by 200 must be judged at the size of that side, not at 1e10.
    @Test func theUpperSideOfAWidenedRowCarriesNoShiftFromTheLowerSide() {
        let lp = denseLP(rows: [[1, 1]], rl: [-5], ru: [0], c: [1, 0], xl: [-1000, 0], xu: [1000, 1e10])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        // x leaves at 200 (as a fixed column would): the row is empty with ru = −200.
        workspace.setBounds(column: 0, lower: 200, upper: 200)
        workspace.substitute(row: 0, coefficient: 1, value: 200)
        workspace.deactivate(column: 0)
        #expect(workspace.ru == [-200])
        #expect(workspace.emptyRowViolation(0) != nil, "rowShift \(workspace.rowShift)")
    }
    /// F2 (low, wording). The header of `PresolveRules+SlackColumns.swift` says `substitute`
    /// and the widening "never make a row cross". With a product that overflows the widening
    /// does, by the package's definition (`CompiledLP.boundsCross`: a lower bound of +∞ is
    /// crossed):
    ///
    ///     3 ≤ x + y + 1e10·s ≤ 8    s in [−2e300, −1e300], no cost
    ///
    /// a·xu = −1e310 → −∞, rl ← 3 + ∞ = +∞; a·xl = −2e310 → −∞, ru ← +∞. The row was not
    /// crossed before (3 ≤ 8) and is [+∞, +∞] after. (The verdict "infeasible" that follows is
    /// right for doubles; the sentence is what is false.)
    @Test func aWideningThatOverflowsLeavesARowThatCrosses() {
        let lp = denseLP(rows: [[1, 1, 1e10]], rl: [3], ru: [8], c: [1, 1, 0], xl: [0, 0, -2e300], xu: [10, 10, -1e300])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(
            !CompiledLP.boundsCross(lower: workspace.rl[0], upper: workspace.ru[0], tolerance: 1e-7),
            "rl \(workspace.rl), ru \(workspace.ru)")
    }
}
