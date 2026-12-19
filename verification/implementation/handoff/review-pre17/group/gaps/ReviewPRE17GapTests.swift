// Review of group PRE-17 (2026-12-14): green tests that close what no test of the group
// would notice. Target: ZTronLPCoreTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore          // `PresolveWorkspace` is internal

@Suite struct ReviewPRE17GapTests {
    /// The rule sets of the review: the default, the default without each of P2 to P8, and
    /// v0.1 with each of them alone.
    static let ruleSets: [(String, Presolve.Options.Rules)] = {
        let rules: [(String, Presolve.Options.Rules)] = [
            ("P2", .redundantRows), ("P3", .forcingRows), ("P4", .dominatedColumns), ("P5", .slackColumns),
            ("P6", .freeColumnSingletons), ("P7", .duplicateRows), ("P8", .duplicateColumns),
        ]
        var sets: [(String, Presolve.Options.Rules)] = [("default", .all), ("v01", .v01)]
        for (name, rule) in rules {
            sets.append(("default without \(name)", Presolve.Options.Rules.all.subtracting(rule)))
            sets.append(("v01 with \(name)", Presolve.Options.Rules.v01.union(rule)))
        }
        return sets
    }()

    /// Gap G1 (PRE-17.4): the statistics add up against the reduced problem's size under
    /// every rule set and pass limit, not only the default rules with 20 passes: on the 50
    /// instances of step 3, `rowsRemoved == m − rowOrigin.count` and `columnsRemoved ==
    /// n − columnOrigin.count`, `fired` of each P rule is 0 where the rule is off, and the
    /// hashing count is at most 2 and 0 where both hashing rules are off.
    @Test func theStatisticsAddUpUnderEveryRuleSetAndPassLimit() {
        var checked = 0
        for seed in UInt64(0)..<50 {
            let lp = ReviewPRE17FindingTests.everyPlantInstance(seed).lp
            for (name, rules) in Self.ruleSets {
                for passes in [1, 2, 3, 20] {
                    let options = Presolve.Options(rules: rules, maxPasses: passes)
                    var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
                    let halt = workspace.runPasses(stop: { false })
                    #expect(halt == nil, "seed \(seed), \(name), \(passes) passes: \(String(describing: halt))")
                    guard halt == nil else { continue }
                    let hashingOn = rules.contains(.duplicateRows) || rules.contains(.duplicateColumns)
                    #expect(workspace.hashingPasses <= Swift.min(2, passes) && (hashingOn || workspace.hashingPasses == 0),
                            "seed \(seed), \(name), \(passes): hashing passes \(workspace.hashingPasses)")
                    let pre = workspace.assemble()
                    let s = pre.statistics
                    #expect(s.rowsRemoved == lp.m - pre.rowOrigin.count,
                            "seed \(seed), \(name), \(passes): rows removed \(s.rowsRemoved), m \(lp.m), kept \(pre.rowOrigin.count)")
                    #expect(s.columnsRemoved == lp.n - pre.columnOrigin.count,
                            "seed \(seed), \(name), \(passes): columns removed \(s.columnsRemoved), n \(lp.n), kept \(pre.columnOrigin.count)")
                    for rule: Presolve.Options.Rules in [.redundantRows, .forcingRows, .dominatedColumns, .slackColumns,
                                                         .freeColumnSingletons, .duplicateRows, .duplicateColumns]
                    where !rules.contains(rule) {
                        #expect(s.fired(rule) == 0, "seed \(seed), \(name): rule \(rule.rawValue) is off and fired \(s.fired(rule))")
                    }
                    checked += 1
                }
            }
        }
        print("PRE-17 review G1: \(checked) runs checked")
    }

    /// Gap G2 (PRE-17.4, the author's doubt): where the first run is withdrawn, the
    /// statistics are the second workspace's, and they add up against the result
    /// `Presolve.run` returns (nothing of the first run is counted).
    @Test func theStatisticsOfAWithdrawnRunAreTheSecondRunsAndAddUp() {
        let lp = ReviewPRE17FindingTests.withdrawnAndFeasible()
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        let s = pre.statistics
        #expect(s.fired(.freeColumnSingletons) == 0, "P6 fired \(s.fired(.freeColumnSingletons)): the first run's firing is counted")
        #expect(s.rowsRemoved == lp.m - pre.rowOrigin.count && s.columnsRemoved == lp.n - pre.columnOrigin.count,
                "rows \(s.rowsRemoved) vs \(lp.m - pre.rowOrigin.count), columns \(s.columnsRemoved) vs \(lp.n - pre.columnOrigin.count)")
        var second = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        second.takesImpliedFree = false
        #expect(second.runPasses(stop: { false }) == nil)
        #expect(second.assemble().statistics == s, "the result's statistics are not the second workspace's")
    }

    /// Gap G3 (PRE-17.2, "a verdict of P7 or P8 in passes 1 and 2 is still returned", not
    /// tested by the group). Two rows that are multiples with disjoint ranges: P7 answers
    /// "infeasible" in pass 1, through `Presolve.run`. Nothing else could see it: every
    /// column is free, so P1 and P2 read infinite activities. And the same with the
    /// duplicate made only in pass 2 (a column fixed by a singleton row in pass 1 leaves at
    /// the start of pass 2): still answered.
    @Test func aVerdictOfTheHashingRulesInTheirPassesIsReturned() {
        let inf = Double.infinity
        let first = denseLP(
            rows: [[1, 1], [2, 2]], rl: [0, 10], ru: [1, 20], c: [1, 1], xl: [-inf, -inf], xu: [inf, inf])
        let onlyP7 = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.duplicateRows))
        #expect(Self.isInfeasible(Presolve.run(first, options: onlyP7)), "\(Presolve.run(first, options: onlyP7).outcome)")
        #expect(Self.isInfeasible(Presolve.run(first)), "\(Presolve.run(first).outcome)")
        // Pass 2: t = 1 by its singleton row in pass 1, removed at the start of pass 2.
        let second = denseLP(
            rows: [[1, 1, 1], [2, 2, 5], [0, 0, 1]], rl: [0, 10, 1], ru: [1, 20, 1], c: [1, 1, 0],
            xl: [-inf, -inf, 0], xu: [inf, inf, 3])
        var workspace = PresolveWorkspace(second, tolerances: .default, mode: .full, options: onlyP7)
        let halt = workspace.runPasses(stop: { false })
        #expect(halt != nil && workspace.hashingPasses == 2, "\(String(describing: halt)), hashing passes \(workspace.hashingPasses)")
        #expect(Self.isInfeasible(Presolve.run(second)), "\(Presolve.run(second).outcome)")
    }

    /// Gap G4 (PRE-17.3): "a fixed point within 20 passes" is read in step 3 from
    /// `workspace.changed == false`, the flag the loop itself stops on: a loop that stopped
    /// early by another path would pass it, and so would 20 against 40 passes. Here the
    /// finished workspace is given further passes (`runPasses` again, which sets `changed`
    /// and runs while something changes): no rule fires, no step is added, the statistics
    /// do not move. The hashing rules have spent their two passes, so this is the fixed
    /// point of the other rules; a fresh run on the reduced problem, which hashes again, is
    /// measured beside it (printed, not asserted).
    @Test func anotherPassOverTheFinishedWorkspaceChangesNothing() {
        var freshFirings = 0
        var freshOn: [String] = []
        for seed in UInt64(0)..<50 {
            let lp = ReviewPRE17FindingTests.everyPlantInstance(seed).lp
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(maxPasses: 20))
            #expect(workspace.runPasses(stop: { false }) == nil)
            let steps = workspace.steps.count
            let statistics = workspace.statistics
            #expect(workspace.runPasses(stop: { false }) == nil)
            #expect(workspace.steps.count == steps && workspace.statistics == statistics,
                    "seed \(seed): another pass added \(workspace.steps.count - steps) steps")
            let pre = Presolve.run(lp)
            if case .reduced = pre.outcome {
                let again = Presolve.run(pre.reduced)
                let fired = (5...11).reduce(0) { $0 + again.statistics.fired(Presolve.Options.Rules(rawValue: 1 << UInt32($1))) }
                if fired > 0 {
                    freshFirings += fired
                    freshOn.append("seed \(seed): P7 \(again.statistics.fired(.duplicateRows)), P8 \(again.statistics.fired(.duplicateColumns)), all P \(fired)")
                }
            }
        }
        print("PRE-17 review G4: a fresh run on the reduced problem fired \(freshFirings) times: \(freshOn)")
    }

    /// Gap G5 (PRE-17.1): the group's order test pins P7 after the singleton rows only.
    /// Here P7 is pinned after P3, P4 and P5 as well: in each model two rows are multiples
    /// only once a column has left by that rule, and with one pass P7 merges them, which it
    /// can only do if it runs after the rule in the pass (on the order before PRE-17.1, P7
    /// right after P1's test, each count is 0). Columns: x, y, then the column that leaves.
    @Test func duplicateRowsRunAfterTheForcingDominatedAndSlackRules() {
        let inf = Double.infinity
        // P4: d (cost 1, entries in two ≤ rows) falls to 0; then x + y ≤ 10 and 2x + 2y ≤ 30.
        let dominated = denseLP(
            rows: [[1, 1, 1], [2, 2, 5]], rl: [-inf, -inf], ru: [10, 30], c: [-1, -1, 1],
            xl: [0, 0, 0], xu: [100, 100, 100])
        // P5: s the slack of x + y + s = 5, s in [0, 10]; then x + y in [−5, 5] and 2x + 2y ≤ 20.
        let slack = denseLP(
            rows: [[1, 1, 1], [2, 2, 0]], rl: [5, -inf], ru: [5, 20], c: [-1, -1, 0],
            xl: [0, 0, 0], xu: [100, 100, 10])
        // P3: z₁ + z₂ ≤ 0 over [0, 5] forces both to 0; then x + y ≤ 10 and 2x + 2y ≤ 30.
        let forcing = denseLP(
            rows: [[1, 1, 1, 0], [2, 2, 5, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -inf], ru: [10, 30, 0],
            c: [-1, -1, 0, 0], xl: [0, 0, 0, 0], xu: [100, 100, 5, 5])
        for (name, lp, rule) in [("P4", dominated, Presolve.Options.Rules.dominatedColumns),
                                 ("P5", slack, .slackColumns), ("P3", forcing, .forcingRows)] {
            let options = Presolve.Options(rules: Presolve.Options.Rules.v01.union([rule, .duplicateRows]), maxPasses: 1)
            let pre = Presolve.run(lp, options: options)
            #expect(pre.statistics.fired(rule) >= 1 && pre.statistics.fired(.duplicateRows) == 1,
                    "\(name): the rule fired \(pre.statistics.fired(rule)), P7 \(pre.statistics.fired(.duplicateRows)), \(pre.outcome), rows \(pre.rowOrigin)")
        }
    }

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }
}

extension ReviewPRE17GapTests {
    /// Gap G6, the Core side: the fingerprint of the 50 instances of step 3 as the Core
    /// target builds them, the numbers `ReviewPRE17EngineTests` pins its copy to.
    @Test func theEveryPlantInstancesHaveTheirFingerprint() {
        var m = 0, n = 0, nonzeros = 0
        var objective = 0.0
        for seed in UInt64(0)..<50 {
            let planted = ReviewPRE17FindingTests.everyPlantInstance(seed)
            m += planted.lp.m
            n += planted.lp.n
            nonzeros += planted.lp.a.values.count
            objective += planted.objective
        }
        print("PRE-17 review G6 core copy: m \(m), n \(n), nonzeros \(nonzeros), objective \(objective)")
        #expect(m == 1188 && n == 1989 && nonzeros == 6398 && abs(objective - (-1470.471751415757)) <= 1e-9 * 1470, "pin these: m \(m), n \(n), nonzeros \(nonzeros), objective \(objective)")
    }
}
