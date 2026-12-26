// Notes of group PRE-16 (duplicate columns: the merge and its postsolve, rule P8) that the
// steps' tests do not judge, each with its test: green (2026-12-14). Written by the session
// after the build and the step reviews; the numbers are what the tests measured then.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// What was measured beside the findings of group PRE-16 and found right, or found to be
/// another open question's, kept green: the numbers are what the tests measured when they
/// were written (2026-12-14, by the session).
@Suite struct PRE16NoteTests {
    /// The finding `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` cost a reduction,
    /// not the answer, on its own problem. As first measured (before the repair of step
    /// 16.6): the promise was called broken, the run was made again without implied free
    /// columns, and it returned a reduced problem whose points come back inside every bound
    /// and row of the problem as given, with the objective they had, the least of them the
    /// problem's optimum, 10 (f = 10 − A, so the cost is 10 + 2A + 4B). Since the repair
    /// (`impliedFreePromisesHold()` reads a merge step, PRE-16.6) the promise is called
    /// kept and the first run stands, with one column left: the same holds of its points,
    /// which is what this test asks, of whichever run answers.
    @Test func thePromiseCalledBrokenCostsAReductionNotTheAnswerOnItsProblem() {
        let inf = Double.infinity
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 2], [0, 3, 6]], rl: [10, -50, -inf], ru: [10, inf, 200], c: [1, 3, 4],
            xl: [9, 0, 0], xu: [10, 1, 1])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.freeColumnSingletons, .duplicateColumns]))
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        var best = Double.infinity
        var grid: [[Double]] = [[]]
        for column in 0..<pre.reduced.n {
            let lower = pre.reduced.xl[column]
            let upper = pre.reduced.xu[column]
            #expect(lower.isFinite && upper.isFinite, "column \(column) of the reduced problem: [\(lower), \(upper)]")
            guard lower.isFinite, upper.isFinite else { return }
            grid = grid.flatMap { head in [lower, (lower + upper) / 2, upper].map { head + [$0] } }
        }
        var feasible = 0
        for point in grid {
            let reducedViolation = pre.reduced.maxViolation(at: point)
            guard reducedViolation.bounds == 0, reducedViolation.rows <= 1e-9 else { continue }
            feasible += 1
            let x = pre.expandPrimal(point)
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "reduced point \(point) comes back as \(x), violation \(violation)")
            let objective = lp.objective(at: x)
            #expect(Swift.abs(objective - pre.reduced.objective(at: point)) <= 1e-9, "objective \(objective) at \(point)")
            best = Swift.min(best, objective)
        }
        print("PRE-16 note: the reduced problem is \(pre.reduced.m) x \(pre.reduced.n); \(feasible) of \(grid.count) grid points feasible; least objective \(best)")
        #expect(feasible > 0 && Swift.abs(best - 10) <= 1e-9, "\(feasible) feasible points, least objective \(best)")
    }

    /// The finding `aSolvedProblemsPointIsInsideItsBoundsWhereAPromiseWasReadOverTheRemovedColumn`
    /// by rule set. As measured when the finding was met: with the rules of the review
    /// (v0.1, P4, P6, P8) the point came back with x_f = −4.999999969612645e-05 (a bound
    /// missed by 5e-5, a row by 5e-9); with the same rules without P8 the presolve answered
    /// "infeasible" (the promise called broken, the run made again, and the crossing of f's
    /// bounds by 5e-5 above the tolerance); with the default rules, with and without P8,
    /// the point missed a bound by 5e-9 and no more.
    ///
    /// For some hours of 2026-12-14 the row `x1 − x3 ≥ 1 + 1e-8` was judged with x1 at its
    /// bound 1: x1 did not leave its bounds, x_f = 0, and every one of the four rule sets
    /// answered "solved". Since the reading of HiGHS for a column that is not fixed (later
    /// that day, `RowAgainstABoundTests`) x1 takes the row's value 1 + 1e-8, outside the
    /// box P6 read. With the rules of the review, with and without P8, the promise is
    /// called broken (the walk reads a merge step since step PRE-16.6), the run is made
    /// again, and the bounds of f cross by 1e-4: "infeasible". With the default rules, with
    /// and without P8, the answer is "solved": x1 = 1 + 1e-8, a bound and a row missed by
    /// 1e-8 and no more. HiGHS 1.16.1 on this model: "infeasible" with its presolve
    /// (x_f = −1e-4 after its postsolve), "optimal" without. The finding test
    /// (`ReviewPRE16Step2FindingTests`) is red again.
    ///
    /// Since step PRE-14.6 (2026-12-14, rule P7 among the default rules): once the slack x2
    /// has left its row and x3 is fixed, `x1 ≤ 1` and `x1 ≥ 1 + 1e-8` are two rows of one
    /// column, multiples of one another, in the pass that made them; rule P7, at the end
    /// of that pass, takes them before the singleton-row rule of the next pass does, and
    /// keeps the first row's end. With the default rules, with and without P8, the answer
    /// is "solved" at x = (0, 1, 0, 0): no bound is missed, and the last row by 1e-8. The
    /// point above is what the default rules without P7 still answer.
    @Test func thePointOutsideItsBoundsByRuleSet() {
        let inf = Double.infinity
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -inf, 1, 1 + 1e-8], ru: [inf, 20, 1, inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, inf])
        let reviewed = Presolve.Options.Rules.v01.union([.dominatedColumns, .freeColumnSingletons, .duplicateColumns])
        for rules in [reviewed, reviewed.subtracting([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            if case .infeasible = pre.outcome { continue }
            Issue.record("rules \(rules.rawValue): \(pre.outcome)")
        }
        // The default rules as they were before rule P7 joined them (PRE-14.6).
        let defaults = Presolve.Options.Rules.all.subtracting([.duplicateRows])
        for rules in [defaults.subtracting([.duplicateColumns]), defaults.union([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x[1] == 1 + 1e-8 && x[2] == 0, "rules \(rules.rawValue): \(x)")
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "rules \(rules.rawValue): \(violation)")
        }
        // The default rules since PRE-14.6, with and without P8.
        let withDuplicateRows = Presolve.Options.Rules.all
        #expect(withDuplicateRows.contains(.duplicateRows))
        for rules in [withDuplicateRows.subtracting([.duplicateColumns]), withDuplicateRows] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x == [0, 1, 0, 0], "rules \(rules.rawValue): \(x)")
            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, "rules \(rules.rawValue): \(violation)")
        }
    }

    /// The finding of the review of step 16.3 (`ReviewPRE163FindingTests`: on planted seed 29
    /// the default rules with P8 record column 0 as improving forever on a problem with an
    /// optimum) is open question 28 of §13.17, reached through a merge. Columns 9 and 11 of
    /// the instance are singletons of one row, with costs in the ratio of their entries and
    /// both in [0, ∞): the merge makes of them a column without bounds, rule P6 takes it as a
    /// free column singleton and moves its cost onto the other columns of the row, and the
    /// cost left on column 0 is −2.4e-16 where the exact one may be 0: a rounding of the
    /// data, which the default reading of `Presolve.Options.zeroCost` keeps
    /// (`.withinAccountedRounding`) and the other reading writes as 0
    /// (`.withinRoundingFloor`). As measured: under the default reading the record is made,
    /// its ray is refused by the ray check, and the working cost is not 0 and below 1e-15 in
    /// size; under the other reading there is no record and the working cost is 0; without
    /// P8 there is no record under either. (Since step 16.6 the default rules hold P8: the
    /// record is made on every solve of this instance, and the engines refuse it and solve
    /// again without presolve.)
    @Test func theRecordOnSeed29IsARoundingOfTheDataThatTheOtherZeroCostReadingWritesAsZero() {
        let lp = PRE15NoteTests.instance(29).lp
        let withP8 = Presolve.Options.Rules.all.union([.duplicateColumns])
        func run(_ rules: Presolve.Options.Rules, _ zeroCost: Presolve.Options.ZeroCost) -> PresolveWorkspace {
            var workspace = PresolveWorkspace(
                lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: rules, zeroCost: zeroCost))
            #expect(workspace.runPasses(stop: { false }) == nil)
            return workspace
        }
        // Read again on 2026-12-24 (finding C of the closing review of PRE-15, repaired): under the
        // default reading column 0 was recorded, with the working cost −2.4e-16, and the ray of the
        // record was refused by the ray check. The rule that would record it now asks whether the
        // cost is more than what was rounded in its numbers (`dropRoundedCost(column:)`): it is
        // not, there is no record, and the cost is written as 0.
        let kept = run(withP8, .withinAccountedRounding)
        #expect(kept.unboundedColumn == nil && kept.c[0] == 0, "\(String(describing: kept.unboundedColumn)), cost \(kept.c[0])")
        let pre = Presolve.run(lp, options: Presolve.Options(rules: withP8))
        #expect(pre.unboundedColumn == nil && pre.unboundedColumnRay() == nil)
        let written = run(withP8, .withinRoundingFloor)
        #expect(written.unboundedColumn == nil && written.c[0] == 0, "\(String(describing: written.unboundedColumn)), cost \(written.c[0])")
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            #expect(run(Presolve.Options.Rules.all.subtracting([.duplicateColumns]), zeroCost).unboundedColumn == nil, "without P8, \(zeroCost)")
        }
        print("PRE-16 note, seed 29: working cost of column 0 \(kept.c[0]) under .withinAccountedRounding (given \(lp.c[0])), \(written.c[0]) under .withinRoundingFloor")
    }

    /// Two columns that are exact multiples (λ = −2) with costs 1 and −2 + 5e-8: the costs are
    /// outside the band in which a pair counts as proportional (1e-10 relative), so the pair
    /// is not merged, and no column is fixed either: the rule records no step. The merge's
    /// test of costs against the dual tolerance is asked only of pairs inside that band (the
    /// review of step 16.5 met this and did not look into it).
    @Test func costsFiveEMinus8ApartAreNeitherMergedNorFixed() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, -2], [2, -4]], rl: [-10, -inf], ru: [inf, 30], c: [1, -2 + 5e-8], xl: [0, 0], xu: [5, 4])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateColumns]))
        #expect(workspace.runPasses(stop: { false }) == nil)
        #expect(workspace.steps.isEmpty, "\(workspace.steps)")
    }
}
