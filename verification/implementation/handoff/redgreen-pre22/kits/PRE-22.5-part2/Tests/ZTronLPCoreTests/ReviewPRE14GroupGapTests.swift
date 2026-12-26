// Closing review of group PRE-14 (2026-12-14): gaps, closed by green tests.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE14GroupGapTests {
    static let inf = Double.infinity
    static let alone = Presolve.Options(rules: [.duplicateRows])

    /// Mode `.boundsOnly` (the branch and bound's root presolve): the rule removes nothing
    /// and gives no verdict, on a pair that merges, on one with an end to move, and on one
    /// whose ranges do not meet; in mode `.full` it does each of the three.
    @Test func inBoundsOnlyTheRuleNeitherMergesNorGivesAVerdict() {
        let inf = Self.inf
        let merges = denseLP(rows: [[1, 2], [3, 6]], rl: [0, 3], ru: [10, 60], c: [1, 1], xl: [0, 0], xu: [9, 9])
        let moves = denseLP(rows: [[1, 2], [1, 2]], rl: [-inf, 1 + 5e-8], ru: [1, inf], c: [1, 1], xl: [0, 0], xu: [9, 9])
        let disjoint = denseLP(rows: [[1, 2], [1, 2]], rl: [5, -inf], ru: [inf, 4], c: [1, 1], xl: [0, 0], xu: [9, 9])
        for (name, lp) in [("merges", merges), ("moves", moves), ("disjoint", disjoint)] {
            // (Brought up to date in PRE-21.6, 2026-12-14: the default rules hold M1 since then, and
            // M1 with P1's test decides the disjoint pair in this mode. The claim on the
            // duplicate-rows rule is tested with the default rules without M1; what the default
            // run does now is asserted after the loop.)
            // (Brought up to date in PRE-22.5, 2026-12-20: since then the rules P2, P3 and P4
            // change bounds in this mode, M2 of §7.3, and P2 frees a side of a row of the pair
            // that merges. The claim on the duplicate-rows rule is tested with the default
            // rules without M1 and without those three; the default run is after the loop.)
            let m2: Presolve.Options.Rules = [.redundantRows, .forcingRows, .dominatedColumns]
            let withoutM1AndM2 = Presolve.Options.Rules.all.subtracting(.boundTightening).subtracting(m2)
            for options in [Presolve.Options(rules: withoutM1AndM2), Self.alone] {
                let pre = Presolve.run(lp, mode: .boundsOnly, options: options)
                #expect(pre.statistics.fired(.duplicateRows) == 0 && pre.reduced.m == 2 && pre.reduced.n == 2, "\(name)")
                #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru, "\(name): \(pre.reduced.rl), \(pre.reduced.ru)")
                if case .infeasible(let reason) = pre.outcome { Issue.record("\(name): a verdict in bounds only: \(reason)") }
            }
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: Self.alone)
            #expect(workspace.duplicateRows() == nil && workspace.rowActive == [true, true], "\(name)")
        }
        // The default rules as they stand since PRE-21.6: the pairs that merge or move are left as
        // before, and the pair whose ranges do not meet (x + 2y ≥ 5 against x + 2y ≤ 4, a model
        // without a feasible point) is decided, by M1 and P1's test, not by the duplicate-rows rule.
        // Since PRE-22.5 the default run frees the sides that cannot bind (P2 in this mode). The
        // pair that merges: `0 ≤ x + 2y ≤ 10` and `3 ≤ 3x + 6y ≤ 60` over [0, 9]²; M1 takes
        // y ≤ 5 from the first row; the first row reaches 0 at least, so its lower side goes,
        // and the second reaches 3·9 + 6·5 = 57 at most, so its upper side goes. The pair with
        // an end to move keeps its rows as they are. Neither is merged, and both rows stay.
        for (name, lp, rl, ru) in [("merges", merges, [-inf, 3], [10, inf]), ("moves", moves, moves.rl, moves.ru)] {
            let pre = Presolve.run(lp, mode: .boundsOnly)
            #expect(pre.outcome == .reduced && pre.statistics.fired(.duplicateRows) == 0, "\(name)")
            #expect(pre.reduced.m == 2 && pre.reduced.n == 2 && pre.isIdentityMapping, "\(name)")
            #expect(pre.reduced.rl == rl && pre.reduced.ru == ru, "\(name): \(pre.reduced.rl), \(pre.reduced.ru)")
        }
        if case .infeasible = Presolve.run(disjoint, mode: .boundsOnly).outcome {} else {
            Issue.record("disjoint: the default rules in bounds only do not decide a model without a feasible point")
        }
        var full = PresolveWorkspace(merges, tolerances: .default, mode: .full, options: Self.alone)
        #expect(full.duplicateRows() == nil && full.rowActive == [true, false] && full.rl[0] == 1 && full.ru[0] == 10)
        full = PresolveWorkspace(moves, tolerances: .default, mode: .full, options: Self.alone)
        #expect(full.duplicateRows() == nil && full.rowActive == [true, false] && full.rl[0] == 1 && full.ru[0] == 1)
        full = PresolveWorkspace(disjoint, tolerances: .default, mode: .full, options: Self.alone)
        #expect(full.duplicateRows() != nil)
    }

    /// A move onto an end that an earlier merge supplied. `0 ≤ x + y ≤ 10`, then
    /// `−2x − 2y = −2` (x + y = 1, exact), then `x + y ≥ 1 + 6e-8`: the third row's end
    /// crosses the end the second row gave by 6e-8 and is moved onto it. The merged row is
    /// the equation x + y = 1 with rounding numbers 0: the second row holds exactly and the
    /// third within its removal tolerance at every point of it.
    @Test func anEndIsMovedOntoAnEndThatAnEarlierMergeSupplied() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1], [-2, -2], [1, 1]], rl: [0, -2, 1 + 6e-8], ru: [10, -2, inf], c: [1, 1], xl: [0, 0], xu: [9, 9])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.alone)
        #expect(workspace.duplicateRows() == nil)
        #expect(workspace.rowActive == [true, false, false] && workspace.rl[0] == 1 && workspace.ru[0] == 1)
        #expect(workspace.rlRounding[0] == 0 && workspace.ruRounding[0] == 0, "\(workspace.rlRounding[0]), \(workspace.ruRounding[0])")
        #expect(lp.maxViolation(at: [1, 0]).rows == (1 + 6e-8) - 1)
    }

    /// The same three rows with the equation last: the kept row has the third row's end by
    /// then, `1 + 6e-8 ≤ x + y ≤ 10`, and the equation's end crosses it by 6e-8, which is
    /// 1.2e-7 in the equation's own units (λ = −2): beyond its removal tolerance, so the end
    /// is not moved, no verdict is given (6e-8 is within the verdict's tolerance), and the
    /// equation stays a row. A rule that judged the move in the kept row's units alone
    /// would merge it.
    @Test func aMoveIsRefusedInTheRemovedRowsUnitsInAChain() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1], [1, 1], [-2, -2]], rl: [0, 1 + 6e-8, -2], ru: [10, inf, -2], c: [1, 1], xl: [0, 0], xu: [9, 9])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.alone)
        #expect(workspace.duplicateRows() == nil)
        #expect(workspace.rowActive == [true, false, true], "\(workspace.rowActive)")
        #expect(workspace.rl[0] == 1 + 6e-8 && workspace.ru[0] == 10 && workspace.rl[2] == -2 && workspace.ru[2] == -2)
    }
}
