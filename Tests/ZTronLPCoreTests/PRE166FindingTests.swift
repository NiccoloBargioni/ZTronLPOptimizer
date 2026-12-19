// A finding met while step PRE-16.6 (rule P8 among the default rules) was rehearsed in a
// scratch copy, 2026-12-14, written by the session as a test that failed on purpose.
// Repaired the same day on the owner's word ("we make the same pick" as HiGHS): red
// before (`handoff/redgreen-crossed-bounds/red-before-the-change-findings.log`), green
// since. The rule and its other tests: `CrossedBoundsRuleTests`.

import Testing
@testable import ZTronLPCore

/// `x + y = B` and `x + y = B + δ` with x, y ≥ 0 has no point. Rule P8 makes one column of
/// x and y (identical columns, equal costs); the two rows are then singleton rows of that
/// column. As the finding was met, bounds that crossed by δ ≤ `feasibility·(1 + |lower|)`
/// were read as a fixed column at the midpoint (`normalizeBounds`, v0.1's rule): the
/// presolve answered "solved" with a point that missed each row by δ/2, and every engine
/// that asked it answered "optimal" (or "unbounded", where an empty column improves
/// forever). Since the repair the second row is judged with the column at the first row's
/// value and missed by δ: "infeasible", as without P8, where the rows are left to the
/// engine (`ZTronLPInteriorPointTests.InfeasibleModelTests`, `PRE166SimplexNoteTests`).
@Suite struct PRE166FindingTests {
    static let inf = Double.infinity

    static func twoColumns(_ big: Double, _ delta: Double, improvingEmptyColumn: Bool = false) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, 1)]
        entries.sort { ($0.col, $0.row) < ($1.col, $1.row) }
        let n = improvingEmptyColumn ? 3 : 2
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: n, entries), c: improvingEmptyColumn ? [1, 1, -1] : [1, 1],
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n),
            rl: [big, big + delta], ru: [big, big + delta])
    }

    /// With the rule named, the presolve must not call the model solved: there is no point.
    @Test func withTheMergeTwoRowsThatContradictAreNotCalledSolved() {
        let rules = Presolve.Options.Rules.all.union([.duplicateColumns])
        for (name, lp) in [
            ("x + y = 1e8, x + y = 1e8 + 1", Self.twoColumns(1e8, 1)),
            ("x + y = 1e6, x + y = 1e6 + 0.01", Self.twoColumns(1e6, 1e-2)),
            ("x + y = 1e8, x + y = 1e8 + 1, and an empty column that improves forever", Self.twoColumns(1e8, 1, improvingEmptyColumn: true)),
        ] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome != .solved, "\(name): \(pre.outcome)")
        }
    }
}

/// What was measured beside the finding, kept green (2026-12-14, by the session; the two
/// notes on the midpoint say what the answer is since the repair, and what it was).
@Suite struct PRE166NoteTests {
    /// Without P8 the presolve leaves the three models as they are (two rows, the two
    /// columns): the verdict is the engine's.
    @Test func withoutTheMergeTheRowsAreLeftToTheEngine() {
        let rules = Presolve.Options.Rules.all.subtracting([.duplicateColumns])
        for lp in [PRE166FindingTests.twoColumns(1e8, 1), PRE166FindingTests.twoColumns(1e6, 1e-2), PRE166FindingTests.twoColumns(1e8, 1, improvingEmptyColumn: true)] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .reduced && pre.reduced.m == 2 && pre.columnOrigin.prefix(2) == [0, 1], "\(pre.outcome)")
        }
    }

    /// With P8 named. As measured before the repair: "solved", the kept column at B + δ/2,
    /// each row missed by δ/2 (0.5 and 0.005), no bound missed. Since the repair:
    /// "infeasible", and the reason names the merged column and the two values. With a δ
    /// within the tolerance (5e-8 at B = 1): "solved" at the first row's value, the second
    /// row missed by δ.
    @Test func withTheMergeTheRowsAreJudgedAtTheFirstRowsValue() {
        let rules = Presolve.Options.Rules.all.union([.duplicateColumns])
        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
            let lp = PRE166FindingTests.twoColumns(big, delta)
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            guard case .infeasible(let reason) = pre.outcome else {
                Issue.record("\(big), \(delta): \(pre.outcome)")
                continue
            }
            #expect(reason.hasSuffix("has lower bound \(big + delta) above upper bound \(big)"), "\(reason)")
        }
        let lp = PRE166FindingTests.twoColumns(1, 5e-8)
        let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateColumns) == 1, "\(pre.outcome)")
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let violation = lp.maxViolation(at: x)
        #expect(x == [1, 0] && violation.bounds == 0 && violation.rows == (1 + 5e-8) - 1, "\(x), \(violation)")
    }

    /// The same two rows on ONE column, `z = B` and `z = B + δ`. Until the repair the
    /// presolve answered "solved" at the midpoint, as since v0.1, with any rule set: the
    /// default tolerance (`primalFeasibility`, 1e-7) read a crossing of δ as rounding where
    /// δ ≤ 1e-7·(1 + B + δ), up to 10 at B = 1e8. Since the repair: "infeasible" with any
    /// rule set, for these two and for a crossing a hundred times as wide. (What the
    /// engines answer on this model: `PRE166SimplexFindingTests`,
    /// `PRE166InteriorPointFindingTests`.)
    @Test func onOneColumnTheCrossingWasAMidpointUntilTheRepair() {
        func oneColumn(_ big: Double, _ delta: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1), (1, 0, 1)]), c: [1], xl: [0], xu: [PRE166FindingTests.inf],
                rl: [big, big + delta], ru: [big, big + delta])
        }
        #expect(Tolerances.default.primalFeasibility == 1e-7)
        for rules in [Presolve.Options.Rules.v01, Presolve.Options.Rules.all, Presolve.Options.Rules.all.union([.duplicateColumns])] {
            for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
                let lp = oneColumn(big, delta)
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                var nowInfeasible = false
                if case .infeasible = pre.outcome { nowInfeasible = true }
                #expect(nowInfeasible, "rules \(rules.rawValue): \(pre.outcome)")
                // What the rule was: within the relative tolerance.
                #expect(delta <= 1e-7 * (1 + big + delta))
                var calledInfeasible = false
                if case .infeasible = Presolve.run(oneColumn(big, 100 * delta), options: Presolve.Options(rules: rules)).outcome { calledInfeasible = true }
                #expect(calledInfeasible, "rules \(rules.rawValue): a crossing of \(100 * delta) at \(big)")
            }
        }
    }
}
