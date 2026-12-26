// Review of step DEF-01.7 (specification v0.2 §13.1): the snapshots of an audited presolve
// run and `Presolve.problem(beforeStep:)`. The findings are bare failing tests, red on
// purpose; the confirmations are green. No repair. Target: ZTronLPSimplexTests.

import Foundation
import Testing
@testable import ZTronLPCore          // the trail and `PresolveWorkspace.record` are internal
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum ReviewDEF01Step7 {
    static var asked: Presolve.Options {
        var options = Presolve.Options()
        options.keepsSnapshots = true
        return options
    }

    static func family(_ count: Int) -> [(seed: UInt64, lp: CompiledLP)] {
        PresolveRoundTripTests.plantedFamily(count: count).members.map { ($0.seed, $0.planted.lp) }
    }

    static func same(_ a: CompiledLP?, _ b: CompiledLP) -> Bool {
        guard let a else { return false }
        return a.m == b.m && a.n == b.n && a.a == b.a && a.aT == b.aT && a.c == b.c && a.c0 == b.c0 && a.sense == b.sense
            && a.xl == b.xl && a.xu == b.xu && a.rl == b.rl && a.ru == b.ru
            && a.integerColumns == b.integerColumns && a.names == b.names
    }

    /// `rows` rows without an entry and `columns` columns without one, of cost 1 over [0, 1].
    static func empty(rows: Int, columns: Int) -> CompiledLP {
        CompiledLP(
            a: SparseCSC(
                rows: Int32(rows), cols: Int32(columns), colStart: [Int](repeating: 0, count: columns + 1),
                rowIndex: [], values: []),
            c: [Double](repeating: 1, count: columns), xl: [Double](repeating: 0, count: columns),
            xu: [Double](repeating: 1, count: columns), rl: [Double](repeating: 0, count: rows),
            ru: [Double](repeating: 0, count: rows))
    }

    /// Column 0 is fixed; column 1 is integer with the upper bound 2.5, which rule 6 rounds
    /// to 2 after the step of column 0 was recorded; nothing fires after it.
    static func integerBesideAFixedColumn() -> CompiledLP {
        let dense = denseLP(
            c: [0, -1, -1], rows: [[1, 1, 2], [0, 2, 1]], rl: [-.infinity, -.infinity], ru: [5, 4],
            xl: [1, 0, 0], xu: [1, 2.5, 2.5])
        return CompiledLP(
            a: dense.a, c: dense.c, xl: dense.xl, xu: dense.xu, rl: dense.rl, ru: dense.ru, integerColumns: [1, 2])
    }

    static func source(_ path: String) -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static func seconds(_ body: () -> Void) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        body()
        return Double(DispatchTime.now().uptimeNanoseconds - start) * 1e-9
    }

    /// The smallest of `repeats` measurements.
    static func best(_ repeats: Int, _ body: () -> Void) -> Double {
        (0..<repeats).map { _ in seconds(body) }.min() ?? .nan
    }
}

@Suite(.serialized) struct ReviewDEF01Step7FindingTests {
    typealias R = ReviewDEF01Step7

    /// Finding 1. `problem(beforeStep:)` says "`problem(beforeStep: stepCount)` [is] the
    /// reduced problem", the row's "Done when". What the rules change after the last
    /// recorded step without a step (rule 6; the last collapse of crossed bounds) is in no
    /// snapshot: here the reduced problem has x1 <= 2 and the rebuilt one x1 <= 2.5.
    @Test func theProblemAfterTheLastStepIsTheReducedProblemWithIntegerColumns() {
        let pre = Presolve.run(R.integerBesideAFixedColumn(), tolerances: .default, mode: .full, options: R.asked)
        #expect(
            R.same(pre.problem(beforeStep: pre.stepCount), pre.reduced),
            "\(pre.stepCount) steps; rebuilt xu \(pre.problem(beforeStep: pre.stepCount)?.xu ?? []), reduced xu \(pre.reduced.xu)")
    }

    /// Finding 2. The row: "With `.presolve` in `context.audit`, `Presolve.run` keeps ...".
    /// The interior point's own presolved solve does not hand the audit on, so a solve by it
    /// under `.presolve` keeps nothing. Read in the source: the test target does not link
    /// the interior point, and nothing of its answer shows it.
    @Test func theInteriorPointHandsTheAuditToItsPresolve() {
        let text = R.source("Sources/ZTronLPInteriorPoint/InteriorPoint.swift")
        #expect(text.contains("Presolve.run("), "the source was not read")
        let handsItOn = text.contains("auditing(context.audit)")
        #expect(handsItOn, "InteriorPoint calls Presolve.run without the audit")
    }

    /// Finding 3. The trail is ambient: whatever presolve runs inside the scope writes into
    /// it. `stop` is the caller's code and runs there; when it presolves another problem
    /// with as many steps, the result carries the snapshots of that problem, and nothing
    /// says so. (With the trail a stored property of the workspace this cannot happen.)
    @Test func aPresolveInsideTheStopQuestionLeavesTheSnapshotsAlone() {
        let lp = R.family(1)[0].lp
        let other = CompiledLP(
            a: lp.a, c: lp.c, c0: lp.c0 + 1000, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            names: lp.names)
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked) {
            _ = Presolve.run(other)
            return false
        }
        let rebuilt = pre?.problem(beforeStep: pre?.stepCount ?? 0)
        #expect(
            pre?.snapshots == nil || rebuilt?.c0 == pre?.reduced.c0,
            "the snapshot after the last step has the constant \(rebuilt?.c0 ?? .nan), the reduced problem \(pre?.reduced.c0 ?? .nan)")
    }

    /// Finding 4. An audit that was asked for and could not run says nothing: past the
    /// budget (here 8,000 steps x 8,000) the solve under `.presolve` answers as if the
    /// postsolve had been replayed.
    @Test func anAuditPastTheBudgetSaysThatItDidNotRun() async throws {
        let lp = R.empty(rows: 4000, columns: 4000)
        var context = SolveContext()
        context.audit = [.presolve]
        let answer = try await Simplex(.dual).solve(lp, context: context)
        #expect(answer.status == .optimal)
        #expect(answer.warnings.contains { $0.contains("audit") }, "warnings: \(answer.warnings)")
    }

    /// Finding 5, wording. `CoreConstants.snapshotBudget`: "a snapshot holds five numbers and
    /// a flag for every row or column". It holds three numbers per column and two per row
    /// (`aSnapshotHoldsThreeNumbersPerColumnAndTwoPerRow`).
    @Test func theBudgetsCommentCountsWhatASnapshotHolds() {
        let text = R.source("Sources/ZTronLPCore/Constants.swift")
        #expect(text.contains("snapshotBudget"), "the source was not read")
        let saysFive = text.contains("a snapshot holds five numbers and a flag")
        #expect(!saysFive)
    }
}

@Suite(.serialized) struct ReviewDEF01Step7ConfirmationTests {
    typealias R = ReviewDEF01Step7

    /// Every intermediate problem, not three of them, has the original's optimum: 10
    /// instances, among them maximizations, ranged rows and free columns.
    @Test func everyIntermediateProblemHasTheOptimum() async throws {
        var solved = 0
        var rules = Set<String>()
        for (seed, lp) in R.family(10) {
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked)
            guard let snapshots = pre.snapshots else {
                Issue.record("seed \(seed): no snapshots")
                continue
            }
            guard pre.unboundedColumn == nil else { continue }
            let optimum = try await Simplex(.dual, presolve: false).solve(lp).objectiveValue ?? .nan
            for k in 0...pre.stepCount {
                guard let middle = pre.problem(beforeStep: k) else {
                    Issue.record("seed \(seed): no problem before step \(k)")
                    continue
                }
                if k < pre.stepCount { rules.insert(snapshots[k].rule.name) }
                if middle.n == 0 {
                    #expect(abs(middle.objective(at: []) - optimum) <= 1e-7 * max(1, abs(optimum)), "seed \(seed), step \(k)")
                    continue
                }
                let answer = try await Simplex(.dual, presolve: false).solve(middle)
                let value = answer.objectiveValue ?? .nan
                #expect(
                    answer.status == .optimal && abs(value - optimum) <= 1e-7 * max(1, abs(optimum)),
                    "seed \(seed), before step \(k) (\(snapshots[k].rule.name)): \(answer.status) \(value) \(optimum)")
                solved += 1
            }
        }
        #expect(solved > 60 && rules.count >= 8, "\(solved) solved, rules \(rules.sorted())")
        print("DEF-01.7 review: \(solved) intermediate problems solved, rules \(rules.sorted())")
    }

    /// The rule of snapshot k is the rule of step k, and the state is the one before it: a
    /// row that is empty, a singleton row, a fixed column, by hand. maximize 3x + 2y + z
    /// with z = 2 fixed, 0 <= 0, 2x <= 8, x + y + z <= 7.
    @Test func theStatesByHand() throws {
        let dense = denseLP(
            c: [-3, -2, -1], rows: [[0, 0, 0], [2, 0, 0], [1, 1, 1]], rl: [-1, -.infinity, -.infinity], ru: [1, 8, 7],
            xl: [0, 0, 2], xu: [10, 10, 2])
        let lp = CompiledLP(
            a: dense.a, c: dense.c, c0: 5, sense: .maximize, xl: dense.xl, xu: dense.xu, rl: dense.rl, ru: dense.ru)
        var options = R.asked
        options.rules = .v01
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: options)
        let snapshots = try #require(pre.snapshots)
        try #require(snapshots.map(\.rule) == [.fixedColumns, .singletonRows, .emptyRows, []], "\(snapshots.map(\.rule.name))")
        #expect(R.same(pre.problem(beforeStep: 0), lp))
        let one = try #require(pre.problem(beforeStep: 1))
        #expect(one.n == 2 && one.m == 3 && one.c0 == 3 && one.ru == [1, 8, 5] && one.xu == [10, 10] && one.sense == .maximize)
        let two = try #require(pre.problem(beforeStep: 2))
        #expect(two.n == 2 && two.m == 2 && two.c0 == 3 && two.ru == [1, 5] && two.xu == [4, 10] && two.names.row(1) == lp.names.row(2))
        let three = try #require(pre.problem(beforeStep: 3))
        #expect(three.m == 1 && three.ru == [5] && R.same(three, pre.reduced))
    }

    /// The budget's edge: 5,000 steps x 10,000 rows and columns is 50,000,000 and is kept,
    /// one step more is not. Kills `<` for `<=`.
    @Test func theBudgetsEdgeIsKept() {
        var options = R.asked
        options.rules = .emptyRows
        let at = Presolve.run(R.empty(rows: 5000, columns: 5000), tolerances: .default, mode: .full, options: options)
        #expect(at.stepCount == 5000 && at.snapshots?.count == 5001, "\(at.stepCount), \(String(describing: at.snapshots?.count))")
        let past = Presolve.run(R.empty(rows: 5001, columns: 4999), tolerances: .default, mode: .full, options: options)
        #expect(past.stepCount == 5001 && past.snapshots == nil && past.problem(beforeStep: 0) == nil)
    }

    /// A run that records a doubleton equation has no snapshots, and is otherwise the plain
    /// run. Kills the mutant without the test for the step.
    @Test func aDoubletonEquationDropsTheTrail() {
        var fired = 0
        for seed in UInt64(0)..<5 {
            let lp = DoubletonRoundTripTests.plantedDoubletons(seed).lp
            var options = Presolve.Options(rules: DoubletonRoundTripTests.rules)
            let plain = Presolve.run(lp, tolerances: .default, mode: .full, options: options)
            options.keepsSnapshots = true
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: options)
            #expect(pre.reduced == plain.reduced && pre.statistics == plain.statistics)
            if plain.statistics.fired(.doubletonEquations) > 0 {
                fired += 1
                #expect(pre.snapshots == nil && pre.problem(beforeStep: 0) == nil, "seed \(seed)")
            }
        }
        #expect(fired > 0)
    }

    /// Modes other than `.full` keep nothing; a problem without a step has one snapshot,
    /// which is the original and the reduced problem; a model found infeasible has none or
    /// its own.
    @Test func theOtherModesAndTheRunWithoutAStep() {
        let lp = R.family(1)[0].lp
        for mode in [Presolve.Mode.off, .boundsOnly, .reduceMILP] {
            #expect(Presolve.run(lp, tolerances: .default, mode: mode, options: R.asked).snapshots == nil, "\(mode)")
        }
        var none = R.asked
        none.maxPasses = 0
        let still = Presolve.run(lp, tolerances: .default, mode: .full, options: none)
        #expect(still.stepCount == 0 && still.snapshots?.count == 1)
        #expect(R.same(still.problem(beforeStep: 0), lp) && R.same(still.problem(beforeStep: 0), still.reduced))
        #expect(still.problem(beforeStep: 1) == nil)
    }

    /// A model presolve solves alone: the last problem has no row and no column and the
    /// optimum as its constant.
    @Test func aModelSolvedByPresolveAlone() {
        let lp = R.empty(rows: 3, columns: 4)
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked)
        #expect(pre.outcome == .solved && pre.snapshots?.count == 8)
        #expect(R.same(pre.problem(beforeStep: 7), pre.reduced) && R.same(pre.problem(beforeStep: 0), lp))
    }

    /// The passes that start again (the promise of an implied free column, PRE-12.3) start
    /// the trail again: the snapshots are those of the second run. Kills the mutant that
    /// does not clear the trail at step 0.
    @Test func aWithdrawnFirstRunLeavesNoSnapshot() {
        let r = 1e6
        let eps = 5e-8
        let lp = denseLP(
            c: [1, 2 * r, 0, 0.5], rows: [[1, r, 0, 1], [0, 1, 1, 0], [0, 0, 1, 0]], rl: [r + 1, 6 + eps, 5],
            ru: [r + 1, .infinity, 5], xl: [0, 0, 0, 0], xu: [r + 1, 1, 10, 1])
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        #expect(first.runPasses(stop: { false }) == nil && !first.impliedFreePromisesHold(), "the model no longer shows the case")
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked)
        #expect(pre.stepCount > 0 && pre.snapshots?.count == pre.stepCount + 1, "\(pre.stepCount), \(String(describing: pre.snapshots?.count))")
        #expect(R.same(pre.problem(beforeStep: 0), lp) && R.same(pre.problem(beforeStep: pre.stepCount), pre.reduced))
        #expect(pre.snapshots?.contains { $0.rule == .freeColumnSingletons } == false)
    }

    /// The task-local trail keeps runs apart: 24 audited and plain runs at once give what
    /// each gives alone.
    @Test func runsAtOnceKeepTheirOwnSnapshots() async {
        let family = R.family(6)
        let alone = family.map { Presolve.run($0.lp, tolerances: .default, mode: .full, options: R.asked).snapshots }
        await withTaskGroup(of: (Int, Bool, [Presolve.Snapshot]?).self) { group in
            for index in 0..<24 {
                let lp = family[index % 6].lp
                let audited = index % 4 != 3
                group.addTask {
                    let options = audited ? R.asked : Presolve.Options()
                    return (index % 6, audited, Presolve.run(lp, tolerances: .default, mode: .full, options: options).snapshots)
                }
            }
            for await (index, audited, snapshots) in group {
                #expect(audited ? snapshots == alone[index] : snapshots == nil)
            }
        }
    }

    /// `Simplex.solve` hands the audit to its presolve: with a fault planted on step 7 of
    /// seed 0 the audited solve names a step, which it can only from snapshots. Kills the
    /// mutant of `Simplex.solve` without `auditing`, which the step's own two tests let pass.
    @Test func aSolveUnderTheAuditHasSnapshots() async throws {
        let lp = R.family(1)[0].lp
        var solver = Simplex(.dual)
        solver.presolveOptions.postsolveFault = .flipDual(step: 7)
        var context = SolveContext()
        context.audit = [.presolve]
        let answer = try await solver.solve(lp, context: context)
        guard case .numericalFailure(let text) = answer.status else {
            Issue.record("the audited solve with a fault ends as \(answer.status)")
            return
        }
        #expect(text.contains("step 7 of"))
    }

    /// What a snapshot holds: 3 numbers per column, 2 per row, one flag each, and c0.
    @Test func aSnapshotHoldsThreeNumbersPerColumnAndTwoPerRow() throws {
        let lp = R.family(1)[0].lp
        let snapshots = try #require(Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked).snapshots)
        for s in snapshots {
            #expect(s.xl.count + s.xu.count + s.c.count + s.rl.count + s.ru.count == 3 * lp.n + 2 * lp.m)
            #expect(s.columnActive.count + s.rowActive.count == lp.n + lp.m)
        }
    }

    /// Open choice 1, the cost in every presolve run: one read of the task-local value per
    /// recorded step. Measured by itself, as the difference of the two `record`s, and as a
    /// share of a presolve run whose steps are the cheapest there are (rows without an
    /// entry) and of the planted family.
    @Test func theReadOfTheTrailIsASmallShareOfAPresolveRun() {
        let reads = 50_000
        var found = 0
        let lp = R.empty(rows: 1, columns: 1)
        let asked = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        let read = R.best(3) { for _ in 0..<reads where asked.trail != nil { found += 1 } } / Double(reads)
        let step = Presolve.Step.emptyRow(row: 0)
        let original = R.best(3) {
            var w = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
            for _ in 0..<reads { w.record(Optional(step), rule: .emptyRows) }
        } / Double(reads)
        let overload = R.best(3) {
            var w = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
            for _ in 0..<reads { w.record(step, rule: .emptyRows) }
        } / Double(reads)
        let cheapest = R.empty(rows: 100_000, columns: 1)
        var steps = 0
        let run = R.best(3) { steps = Presolve.run(cheapest).stepCount }
        let family = R.family(20)
        var familySteps = 0
        let familyRun = R.best(3) { familySteps = family.reduce(0) { $0 + Presolve.run($1.lp).stepCount } }
        let share = read * Double(steps) / run
        let familyShare = read * Double(familySteps) / familyRun
        print("DEF-01.7 review, cost: read \(read * 1e9) ns; record \(original * 1e9) ns, overload \(overload * 1e9) ns; "
            + "cheapest run \(steps) steps \(run) s, share \(share); planted 20: \(familySteps) steps \(familyRun) s, share \(familyShare)")
        #expect(found == 0 && steps == 100_001)
        #expect(share < 0.25 && familyShare < 0.02, "shares \(share), \(familyShare)")
    }

    /// What the snapshots cost an audited run: printed, not asserted.
    @Test func theCostOfAnAuditedRun() {
        for size in [500, 1000, 2000] {
            let lp = R.empty(rows: size, columns: size)
            var kept = 0
            let plain = R.best(2) { _ = Presolve.run(lp) }
            let audited = R.best(2) { kept = Presolve.run(lp, tolerances: .default, mode: .full, options: R.asked).snapshots?.count ?? 0 }
            print("DEF-01.7 review, audited: \(2 * size) steps x \(2 * size): plain \(plain) s, with snapshots \(audited) s, kept \(kept)")
            #expect(kept == 2 * size + 1)
        }
    }
}
