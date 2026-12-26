// Review of the whole group MPR-02 (branch and bound on the problem reduced by a presolve,
// `BranchAndBound(presolve: .reduce)`, specification v0.2 §7.7): what the steps' reviews did
// not run. Two suites: the findings, each a bare failing test that nothing here repairs, and
// the confirmations, green, for what was checked and found sound and no test pinned.
// The group's first finding, a wrong LP optimum in the default path, is in
// `Tests/ZTronLPSimplexTests/ReviewMPR02LPFindingTests.swift`.
// Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// MARK: - Models

enum ReviewMPR02GroupModels {
    static let inf = Double.infinity

    /// The model of item 57 (b) (`ReviewPRE22Models.freedThenLoosened`) with two integer
    /// columns behind it. x0, x1 continuous in [0, 1]; x2, x3 integer in [0, 3].
    ///   R0: `big·x0 + x1 + w·x3 ≤ big + 1 + 3w`  (cannot bind over the box: P2 frees it)
    ///   R1: `1000·x0 ≥ 1000·(1 + eps)`           (x0 takes 1 + eps, outside the box P2 judged)
    ///   R2: `k2·x2 + k3·x3 ≤ rhs`
    /// `min −x1 − 0.5·x2 − x3`. The presolve fixes x1 at 1 and keeps x2, x3 and R2. A reduced
    /// point with x3 = 3 expands outside R0 by `big·eps` = 0.05 and is not admitted; the
    /// model's own optimum has x3 = 3 with x1 = 0.95, a point the reduced problem cannot say.
    static func droppedAndKept(
        big: Double = 1e6, eps: Double = 5e-8, w: Double = 0.1, knapsack: [Double] = [3, 2], rhs: Double = 10
    ) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 4, [(0, 0, big), (0, 1, 1), (0, 3, w), (1, 0, 1000), (2, 2, knapsack[0]), (2, 3, knapsack[1])]),
            c: [0, -1, -0.5, -1], xl: [0, 0, 0, 0], xu: [1, 1, 3, 3],
            rl: [-inf, 1000 * (1 + eps), -inf], ru: [big + 1 + 3 * w, inf, rhs], integerColumns: [2, 3])
    }

    /// The same with R2 `x2 + x3 ≤ 3`: the root LP of the reduced problem is integral, at
    /// (0, 3), the one reduced point of ten that the model does not admit.
    static var droppedAtTheRoot: CompiledLP { droppedAndKept(knapsack: [1, 1], rhs: 3) }

    /// A mixed-integer family with what five rules take: a `randomMILP` (60 % integer columns,
    /// integral data for an even seed and decimal data for an odd one) and behind it a free
    /// continuous column with a cost in an equation of its own (P6), a continuous slack of one
    /// row (P5), an integer column fixed at 2 with the stored cost 5, twice a continuous column
    /// at twice its cost (P8), and a row that cannot bind (P2). Maximization.
    static func mixed(_ seed: UInt64, rows fixedRows: Int? = nil, columns fixedColumns: Int? = nil) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x6772_6F75)
        let rows = fixedRows ?? rng.integer(in: 4...7)
        let columns = fixedColumns ?? rng.integer(in: 10...16)
        let upper = rng.integer(in: 1...3)
        let base = InstanceGenerator.randomMILP(
            rows: rows, columns: columns, seed: seed &+ 77, integerFraction: 0.6, upper: upper, integralData: seed % 2 == 0)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<base.n {
            for p in base.a.colStart[j]..<base.a.colStart[j + 1] { entries.append((Int(base.a.rowIndex[p]), j, base.a.values[p])) }
        }
        var c = base.c, xl = base.xl, xu = base.xu, rl = base.rl, ru = base.ru
        var integer = base.integerColumns
        let isInteger = base.integerMask()
        var n = base.n, m = base.m
        var picks: [Int] = []
        while picks.count < 3 { let j = rng.integer(in: 0...(base.n - 1)); if !picks.contains(j) { picks.append(j) } }
        entries.append((m, n, seed % 3 == 0 ? 2.5 : 1))
        for j in picks { entries.append((m, j, seed % 2 == 0 ? Double(rng.integer(in: 1...5)) : rng.uniform(in: 0.5...5))) }
        rl.append(4); ru.append(4)
        c.append((seed % 5 < 2 ? -1 : 1) * (seed % 2 == 0 ? Double(rng.integer(in: 1...9)) : rng.uniform(in: 0.1...9)))
        xl.append(-inf); xu.append(inf)
        n += 1; m += 1
        entries.append((rng.integer(in: 0...(rows - 1)), n, 1)); c.append(0); xl.append(0); xu.append(4); n += 1
        entries.append((0, n, 1)); c.append(5); xl.append(2); xu.append(2); integer.append(Int32(n)); ru[0] += 2; n += 1
        if let source = (0..<base.n).first(where: { !isInteger[$0] && base.a.colStart[$0 + 1] - base.a.colStart[$0] >= 2 }) {
            for p in base.a.colStart[source]..<base.a.colStart[source + 1] { entries.append((Int(base.a.rowIndex[p]), n, 2 * base.a.values[p])) }
            c.append(2 * base.c[source]); xl.append(0); xu.append(0.5); n += 1
        }
        for j in 0..<base.n { entries.append((m, j, 1)) }
        rl.append(-inf); ru.append(Double(upper * base.n) + 1); m += 1
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, sense: base.sense, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integer)
    }

    /// `mixed(seed)` with the sense and the constant varied by the seed: a third of the models
    /// minimize the same stored costs, a third carry the constant 7.25.
    static func variant(_ seed: UInt64) -> CompiledLP {
        let lp = mixed(seed)
        return CompiledLP(
            a: lp.a, c: lp.c, c0: seed % 3 == 1 ? 7.25 : 0, sense: seed % 3 == 2 ? .minimize : lp.sense, xl: lp.xl, xu: lp.xu,
            rl: lp.rl, ru: lp.ru, integerColumns: lp.integerColumns)
    }

    /// `min x0 − y1 − y2`, `x0 + y1 − y2 ≤ 3`, `−y1 + y2 ≤ 1`, x0 an integer fixed at 2, y1 and
    /// y2 ≥ 0. Unbounded: (2, 1 + t, t) holds both rows for every t ≥ 0 and costs 1 − 2t.
    static let unboundedBehindAFixedInteger = denseMIP(
        c: [1, -1, -1], rows: [[1, 1, -1], [0, -1, 1]], rl: [-inf, -inf], ru: [3, 1], xl: [2, 0, 0], xu: [2, inf, inf],
        integer: [0])

    static let gomoryOnly = Cuts(gomory: true, knapsackCover: false, mir: false)
    static let coverOnly = Cuts(gomory: false, knapsackCover: true, mir: false)
    static let mirOnly = Cuts(gomory: false, knapsackCover: false, mir: true)

    /// The warnings that count dropped candidates.
    static func drops(_ warnings: [String]) -> [String] { warnings.filter { $0.contains("does not admit") } }

    /// The events a listener can compare between two runs: every kind but the iteration
    /// counters, `.finished` without its seconds.
    static func comparable(_ events: [SolverEvent]) -> [String] {
        events.compactMap { event in
            switch event {
            case .finished(let status, _): return "finished \(status)"
            case .started, .presolved, .newIncumbent, .boundImproved, .nodes, .warning: return "\(event)"
            default: return nil
            }
        }
    }

    /// Everything of an answer that a second run of a deterministic search has to repeat.
    static func digest<A: SolutionAnalysis>(_ a: BranchAndBoundAnalysis<A>, events: [SolverEvent]) -> [String] {
        func bits(_ v: Double?) -> String { v.map { String($0.bitPattern, radix: 16) } ?? "none" }
        return [
            "status \(a.status)", "objective \(bits(a.objectiveValue))", "bound \(bits(a.bound))", "gap \(bits(a.gap))",
            "nodes \(a.nodesProcessed) open \(a.nodesOpen) iterations \(a.lpIterations) incumbents \(a.incumbents)",
            "point \(ReducedSearchModels.bits(a.primal))",
            "history \(a.incumbentHistory.map { "\(bits($0.objective))@\($0.node):\($0.source)" })",
            "warnings \(a.warnings)", "root \(a.root.status) \(bits(a.root.objectiveValue)) \(ReducedSearchModels.bits(a.root.primal))",
            "basis \(String(describing: a.finalBasis))", "violation \(String(describing: a.violation))",
        ] + comparable(events)
    }

    static func solveWithEvents<Engine: NodeLPStrategy>(
        _ strategy: BranchAndBound<Engine>, _ lp: CompiledLP, threads: Int? = nil
    ) async throws -> (answer: BranchAndBoundAnalysis<Engine.Analysis>, events: [SolverEvent]) where Engine.Analysis: SolutionAnalysis {
        let tap = EventTap()
        var context = SolveContext()
        if let threads { context.threads = threads }
        context.progress = tap.callback
        let answer = try await strategy.solve(lp, context: context)
        return (answer, await tap.finish())
    }
}

/// What a search hands to `makeWorker`: the columns and the bounds of each problem.
final class ReviewMPR02WorkerLog: @unchecked Sendable {
    private let lock = NSLock()
    private var problems: [(columns: Int, lower: [Double], upper: [Double])] = []

    func record(_ lp: CompiledLP) {
        lock.lock()
        problems.append((lp.n, lp.xl, lp.xu))
        lock.unlock()
    }

    var recorded: [(columns: Int, lower: [Double], upper: [Double])] {
        lock.lock()
        defer { lock.unlock() }
        return problems
    }
}

/// The primal simplex as a node engine of a caller's own that records what it is handed
/// (the pattern of `SizeRecordingEngine` in the review of step 1).
struct ReviewMPR02RecordingEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner = Simplex(.primal)
    let log: ReviewMPR02WorkerLog

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        log.record(lp)
        return inner.makeWorker(lp: lp, context: context)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

// MARK: - Findings

/// Findings of the group review, each a bare failing test. The step reviews' findings are in
/// their own files and are not repeated.
@Suite("Review MPR-02 (group): findings")
struct ReviewMPR02GroupFindingTests {
    typealias Models = ReviewMPR02GroupModels

    /// HIGH (an answer lost), and wider than item 57 (b) and than the remark of step 3's
    /// review ("the dropped leaf's region is lost", read there, not run). In the model of
    /// item 57 (b) no reduced point is admitted, so a search on the reduced problem has
    /// nothing to find. Here nine of the ten integer points of the reduced problem expand to
    /// points the model admits (the best of them, (1, 2), at −3.5), and the search still
    /// ends `.numericalFailure("the search on the presolved problem ended without a point
    /// after it dropped 1 candidate …")`, bound −4.0, after one node, in every configuration
    /// tried (primal, dual and interior-point nodes, cuts, 4 workers, no heuristics): the
    /// root LP is integral at (0, 3), the one point of the ten that is not admitted; its
    /// leaf is closed as an integral leaf, and nothing is left to branch on.
    /// `.boundsOnly` answers `.optimal` −3.9500000001283952 at (1.00000005, 0.95, 0, 3).
    ///
    /// Fails with: `.reduce` has no point.
    ///
    /// Repair (the author's open choice 1, second reading): when the search ends without a
    /// point after a drop, run again with `.boundsOnly`. A search that goes on around a
    /// dropped point would repair this model and not that of item 57 (b).
    @Test func aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched() async throws {
        let lp = Models.droppedAtTheRoot
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.reduced.n == 2 && pre.columnOrigin == [2, 3], "the presolve keeps \(pre.columnOrigin)")
        var admitted: [(point: [Double], objective: Double)] = []
        var all = 0
        if pre.reduced.n == 2 {
            for a in 0...3 {
                for b in 0...3 where IncumbentRule.admits([Double(a), Double(b)], on: pre.reduced, feasibility: 1e-7) {
                    all += 1
                    let expanded = pre.expandPrimal([Double(a), Double(b)])
                    if IncumbentRule.admits(expanded, on: lp, feasibility: 1e-7) { admitted.append((expanded, lp.objective(at: expanded))) }
                }
            }
        }
        #expect(all == 10 && admitted.count == 9, "\(admitted.count) of \(all) reduced points are admitted on the model")
        #expect(admitted.map(\.objective).min() == -3.5)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .optimal && abs((plain.objectiveValue ?? .nan) + 3.95) <= 1e-6, ".boundsOnly: \(plain.status), \(String(describing: plain.objectiveValue))")
        let reduced = try await strategy.solve(lp)
        #expect(
            reduced.primal != nil,
            ".reduce ends \(reduced.status) without a point, bound \(String(describing: reduced.bound)), after \(reduced.nodesProcessed) node; \(admitted.count) reduced points are admitted on the model, the best at \(admitted.map(\.objective).min() ?? .nan); .boundsOnly answers \(String(describing: plain.objectiveValue))")
    }

    /// LOW by the scale of the brief (the status stays honest), a healthy candidate refused.
    /// The expansion of a merged duplicate column (rule P8, `Presolve.splitMergedColumn`)
    /// puts both parts inside their bounds, exactly, also where the merged value is outside
    /// its range by what a solver allows; the excess is dropped, and every row of the column
    /// moves by its entry times that excess. So a point the reduced problem admits can expand
    /// to one the model does not: here the merged column is 1.19e-8 below 0 (allowed: 1e-7),
    /// a row of the reduced problem is 9.2e-8 over (allowed: 1e-7), and after the expansion
    /// the model's row is 2.63e-7 over (its entry there is about 14.3). `TreeSearch.offer`
    /// drops the point. The point below is the candidate that a search of `mixed(17)` with
    /// Gomory cuts offers at node 7 (read from the search with a print, since removed).
    ///
    /// HiGHS 1.16.1 keeps the sum (`HighsPostsolveStack::DuplicateColumn::undo`: the duplicate
    /// on the bound it passes, then `col = mergeVal − colScale·duplicateCol`, not clamped), so
    /// its expanded point misses a column bound by the excess and no row by more than before.
    ///
    /// Fails with: admitted on the reduced problem, not on the model (rows 2.63e-7).
    ///
    /// Repair: in the split, where z is outside the merged range, let the kept column carry
    /// the rest (as HiGHS does); or admit on the model with the excess the expansion removed
    /// times the row's entry added to the allowance (the measured error).
    @Test func theExpansionOfAPointTheReducedProblemAdmitsIsAdmittedByTheModel() {
        let lp = Models.mixed(17)
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        let point: [Double] = [
            0.0, -1.1917037912118175e-08, 1.0, 2.0, 1.9374334042341907, 0.0, 2.0, 2.0, 0.0, 0.0, 0.0, 2.0, 0.0, 2.0,
            1.3556760851341354, 2.0,
        ]
        #expect(pre.reduced.n == point.count && lp.n == 20, "the reduced problem has \(pre.reduced.n) columns")
        guard pre.reduced.n == point.count else { return }
        let onTheReduced = pre.reduced.maxViolation(at: point)
        #expect(IncumbentRule.admits(point, on: pre.reduced, feasibility: 1e-7), "the reduced problem does not admit the point: \(onTheReduced)")
        let expanded = pre.expandPrimal(point)
        let onTheModel = lp.maxViolation(at: expanded)
        #expect(
            IncumbentRule.admits(expanded, on: lp, feasibility: 1e-7),
            "the reduced problem admits the point (bounds \(onTheReduced.bounds), rows \(onTheReduced.rows)); the model does not admit its expansion (bounds \(onTheModel.bounds), rows \(onTheModel.rows))")
    }

    /// The same finding in a search: `mixed(17)` with Gomory cuts. `.reduce` drops the
    /// optimum (342.9610 at node 7, as above) and ends `.feasible(stoppedBy:
    /// .searchExhausted)` at 341.7468032344083, bound 342.96102318393764, gap 0.0036, with
    /// the warning of one dropped candidate (primal and dual nodes alike, with and without
    /// heuristics). Without cuts both modes answer 342.9610226781664. With the cuts,
    /// `.boundsOnly` loses this model too, by the cut lane's known matter
    /// (`.numericalFailure`, "its integral point violates the problem as given"): the cuts
    /// put the node's point on the edge of the tolerance, and the expansion pushes it over.
    ///
    /// Fails with: 341.7468 where the optimum is 342.9610 (0.35 %), one drop.
    @Test func withGomoryCutsTheReducedSearchKeepsTheOptimumOfAHealthyModel() async throws {
        let lp = Models.mixed(17)
        let gap = Gap(relative: 1e-6, absolute: 1e-6)
        let plain = try await BranchAndBound(gap: gap, deterministic: true).solve(lp)
        #expect(plain.status == .optimal && abs((plain.objectiveValue ?? .nan) - 342.9610226781664) <= 1e-6)
        let reduced = try await BranchAndBound(cuts: Models.gomoryOnly, presolve: .reduce, gap: gap, deterministic: true).solve(lp)
        let objective = reduced.objectiveValue ?? .nan
        #expect(
            abs(objective - 342.9610226781664) <= 1e-5 * 342.96 && Models.drops(reduced.warnings).isEmpty,
            ".reduce with Gomory cuts: \(reduced.status), \(objective) (the optimum is 342.9610226781664), bound \(String(describing: reduced.bound)), gap \(String(describing: reduced.gap)), \(Models.drops(reduced.warnings))")
    }

    /// LOW. A search with `.reduce` tells its listener and its answer nowhere what the
    /// presolve removed: `.started` carries the rows and columns of the problem as given, no
    /// `.presolved` event follows (the two linear engines send one after their presolve:
    /// `Simplex.swift` 235, `InteriorPoint.swift` 138), and `BranchAndBoundAnalysis` has no
    /// count. The corpus test of step 8 has to run `rootPresolve` a second time by itself to
    /// print "presolve removed 39 of 98 rows and 70 of 141 columns". The one trace is the
    /// warning "the root analysis describes the presolved relaxation", which is also there
    /// when nothing was removed (4 of the 10 MIPLIB 3 instances).
    ///
    /// Fails with: 0 `.presolved` events on a model that loses 2 rows and 4 columns.
    @Test func aSearchOnTheReducedProblemSaysWhatThePresolveRemoved() async throws {
        let lp = Models.mixed(4)
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.removedRows > 0 && pre.removedColumns > 0, "the presolve removes \(pre.removedRows) rows and \(pre.removedColumns) columns")
        let (answer, events) = try await Models.solveWithEvents(strategy, lp)
        #expect(answer.status == .optimal)
        let presolved = events.filter { if case .presolved = $0 { return true } else { return false } }
        #expect(
            presolved.count == 1,
            "\(presolved.count) .presolved events; the presolve removed \(pre.removedRows) of \(lp.m) rows and \(pre.removedColumns) of \(lp.n) columns, and the events are \(Models.comparable(events))")
    }

    /// MEDIUM (liveness rule L1 not met), in the DEFAULT path, and older than this group: the
    /// group did not make it; it left it and added calls of the same kind (the reducing run,
    /// and the bounds-only run it falls back to).
    ///
    /// `BranchAndBound.rootPresolve` (`BranchAndBound.swift` 800–814) calls `Presolve.run`
    /// without `stop:`, in both modes, so the root presolve of a search is never asked
    /// whether to stop: not by the time limit, not by a cancellation. The search first looks
    /// at its deadline in the root LP, after the presolve, the tree and the worker are
    /// built. The linear engines ask (`Simplex.swift` 224–231: "Presolve is a stage of the
    /// solve: it asks between its passes whether to stop (rule L1)"; `Presolve.run(…, stop:)`
    /// asks before each pass and concludes nothing once the answer is yes).
    ///
    /// Seen without a clock: with the deadline passed before the solve begins (time limit
    /// 0), the node engine's `makeWorker` is still handed the presolved problem. On the model
    /// below (x0, x1 integers in [0, 10], `2·x0 + x1 ≤ 7`, `x0 + x1 ≥ 1`) that is the upper
    /// bounds (3, 7) in place of (10, 10) with the default `.boundsOnly`: the passes ran to
    /// their end after the deadline. The answer itself does not show it with `.boundsOnly`
    /// (`.noSolution(stoppedBy: .timeLimit)`, also on a model that only the presolve proves
    /// infeasible); with `.reduce` it carries "the root analysis describes the presolved
    /// relaxation", which only a finished reducing run can add.
    ///
    /// Measured with a clock (debug, 2026-12-22, time limit 0, seconds until the answer):
    ///
    /// | `randomMILP(rows:columns:seed: 11, integerFraction: 0.7, upper: 3)` | `Simplex(.dual)` | `.boundsOnly` | `.reduce` |
    /// |---|---|---|---|
    /// | 400 × 1500, 0.3 M nonzeros | 0.11 | 1.07 | 1.34 |
    /// | 1500 × 4000, 3.0 M nonzeros | not measured | 12.2 (the presolve alone 8.5) | 14.9 (the presolve alone 10.9) |
    ///
    /// Rule L1 allows 0.8 s in a debug build and 0.2 s in an optimized one (`LatencyBounds`).
    /// The test prints the first row again and asserts nothing about it.
    ///
    /// Fails in both modes (2 issues): the worker is handed the bounds (3, 7).
    ///
    /// Repair: hand `rootPresolve` the search's deadline and stop flag,
    /// `stop: { gate.pendingStop != nil }`, and answer `.noSolution` with the gate's reason
    /// where the run comes back `nil`, as `Simplex.stoppedInSetUp` does.
    @Test func theRootPresolveOfASearchAsksWhetherToStop() async throws {
        let inf = Models.inf
        let lp = denseMIP(c: [-1, -1], rows: [[2, 1], [1, 1]], rl: [-inf, 1], ru: [7, inf], xl: [0, 0], xu: [10, 10], integer: [0, 1])
        var noTime = SolveContext()
        noTime.timeLimit = 0
        // What the passes of the bounds-only presolve do to the model: the upper bounds (3, 7).
        let pre = BranchAndBound().rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.reduced.n == 2 && pre.reduced.xu == [3, 7], "the bounds-only presolve leaves the upper bounds \(pre.reduced.xu)")
        // The linear engine asks its presolve, and answers from the set-up.
        let linear = try await Simplex(.dual).solve(lp.relaxed(), context: noTime)
        #expect(linear.status == .noSolution(stoppedBy: .timeLimit), "Simplex(.dual), time limit 0: \(linear.status)")
        for mode in [MILPPresolve.boundsOnly, .reduce] {
            let log = ReviewMPR02WorkerLog()
            let strategy = BranchAndBound(engine: ReviewMPR02RecordingEngine(log: log), presolve: mode, deterministic: true)
            let answer = try await strategy.solve(lp, context: noTime)
            #expect(answer.status == .noSolution(stoppedBy: .timeLimit) && answer.nodesProcessed == 0, "\(mode), time limit 0: \(answer.status)")
            let handed = log.recorded
            let presolved = handed.filter { $0.columns != lp.n || $0.lower != lp.xl || $0.upper != lp.xu }
            #expect(
                presolved.isEmpty,
                "\(mode), time limit 0: the root presolve ran its passes after the deadline; the worker was handed \(presolved.map { "\($0.columns) columns with the bounds \($0.lower) to \($0.upper)" }), the model has \(lp.xl) to \(lp.xu); warnings \(answer.warnings)")
        }
        // The same with a clock, printed and not asserted (0.3 M nonzeros).
        let large = InstanceGenerator.randomMILP(rows: 400, columns: 1500, seed: 11, integerFraction: 0.7, upper: 3)
        var line = "MPR-02 group, theRootPresolveOfASearchAsksWhetherToStop: \(large.nnz) nonzeros, time limit 0, seconds until the answer:"
        var start = Deadline.now
        let quick = try await Simplex(.dual).solve(large.relaxed(), context: noTime)
        line += " Simplex(.dual) \(secondsSince(start)) (\(quick.status));"
        for mode in [MILPPresolve.boundsOnly, .reduce] {
            start = Deadline.now
            let stopped = try await BranchAndBound(presolve: mode, deterministic: true).solve(large, context: noTime)
            line += " \(mode) \(secondsSince(start)) (\(stopped.status));"
        }
        print(line)
    }
}

// MARK: - Confirmations

/// What the group review checked and found sound and no test pinned. All green.
@Suite("Review MPR-02 (group): confirmations")
struct ReviewMPR02GroupConfirmationTests {
    typealias Models = ReviewMPR02GroupModels

    /// The third question of the brief: a candidate dropped while another is kept. On
    /// `droppedAndKept` the reduced search finds (2, 2) at −4.0 and drops (1, 3) at −4.5
    /// (and (0, 3) by the heuristics). The model's optimum is −4.45, at a point the reduced
    /// problem cannot say (x1 = 0.95). In every configuration the answer is
    /// `.feasible(stoppedBy: .searchExhausted)`, −4.0, bound −4.5: no "optimal", the bound
    /// does not pass the model's optimum, the point is the model's. This also kills the
    /// mutant that closes a dropped leaf without handing its bound over
    /// (`TreeSearch.swift` 296, `pruned: subtreeBound` left out: the answer becomes
    /// `.optimal` −4.0 with the bound −4.0, and the 18 tests of the group stay green).
    @Test func afterADropNoClaimPassesTheModelsOptimum() async throws {
        let lp = Models.droppedAndKept()
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .optimal)
        let optimum = plain.objectiveValue ?? .nan
        #expect(abs(optimum + 4.45) <= 1e-6, "the model's optimum: \(optimum)")
        var four = SolveContext()
        four.threads = 4
        var answers: [(String, SolveRecord)] = []
        answers.append(("primal", try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("primal, gap 0", try await BranchAndBound(presolve: .reduce, gap: Gap(relative: 0, absolute: 0), deterministic: true).solve(lp).base))
        answers.append(("dual", try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("interior point", try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("no heuristics", try await BranchAndBound(heuristics: .none, presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("default cuts", try await BranchAndBound(cuts: .default, presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("mir cuts", try await BranchAndBound(cuts: Models.mirOnly, presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("best bound", try await BranchAndBound(nodeSelection: .bestBound, presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("depth first", try await BranchAndBound(nodeSelection: .depthFirst, presolve: .reduce, deterministic: true).solve(lp).base))
        answers.append(("4 workers", try await BranchAndBound(presolve: .reduce).solve(lp, context: four).base))
        for (name, answer) in answers {
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(name): \(answer.status)")
            #expect(answer.objectiveValue == -4.0, "\(name): objective \(String(describing: answer.objectiveValue))")
            let bound = answer.bound ?? .nan
            #expect(bound <= optimum && bound >= -4.5 - 1e-6, "\(name): bound \(bound), the model's optimum \(optimum)")
            #expect(Models.drops(answer.warnings).count == 1, "\(name): \(answer.warnings)")
            guard let x = answer.primal else { continue }
            #expect(IncumbentRule.admits(x, on: lp, feasibility: 1e-7) && lp.objective(at: x) == -4.0, "\(name): \(x)")
        }
        // The count in the warning: three candidates with the default heuristics (the leaf's
        // and two of the heuristics'), one without.
        #expect(Models.drops(answers[0].1.warnings).first?.contains("dropped 3 candidate points") == true, "\(answers[0].1.warnings)")
        #expect(Models.drops(answers[4].1.warnings).first?.contains("dropped 1 candidate point ") == true, "\(answers[4].1.warnings)")
    }

    /// The same model under the limits, the gap, and as a maximization: a stopped search
    /// says what stopped it and keeps the bound of the reduced problem (−4.5, never past the
    /// model's −4.45); a gap asked wide enough to hold the open 0.125 closes the search as
    /// "optimal" within that gap, one just below it does not.
    @Test func limitsAfterADropKeepTheStatusAndTheBound() async throws {
        let lp = Models.droppedAndKept()
        for limit in [1, 2] {
            let stopped = try await BranchAndBound(presolve: .reduce, nodeLimit: limit, deterministic: true).solve(lp)
            #expect(stopped.status == .noSolution(stoppedBy: .nodeLimit) && stopped.primal == nil, "node limit \(limit): \(stopped.status)")
            #expect(stopped.bound == -4.5 && Models.drops(stopped.warnings).count == 1, "node limit \(limit): bound \(String(describing: stopped.bound)), \(stopped.warnings)")
        }
        var noTime = SolveContext()
        noTime.timeLimit = 0
        let outOfTime = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp, context: noTime)
        #expect(outOfTime.status == .noSolution(stoppedBy: .timeLimit) && outOfTime.primal == nil && outOfTime.bound == nil, "\(outOfTime.status)")
        var noMemory = SolveContext()
        noMemory.memoryBudgetBytes = 1
        let outOfMemory = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp, context: noMemory)
        #expect(outOfMemory.status == .noSolution(stoppedBy: .memoryBudget) && outOfMemory.bound == -4.5, "\(outOfMemory.status), \(String(describing: outOfMemory.bound))")

        let wide = try await BranchAndBound(presolve: .reduce, gap: Gap(relative: 0.13, absolute: 0), deterministic: true).solve(lp)
        #expect(wide.status == .optimal && wide.objectiveValue == -4.0 && wide.bound == -4.5 && wide.gap == 0.125, "gap 0.13: \(wide.status), \(String(describing: wide.gap))")
        let narrow = try await BranchAndBound(presolve: .reduce, gap: Gap(relative: 0.12, absolute: 0), deterministic: true).solve(lp)
        #expect(narrow.status == .feasible(stoppedBy: .searchExhausted) && narrow.gap == 0.125, "gap 0.12: \(narrow.status)")

        let maximize = CompiledLP(
            a: lp.a, c: lp.c, c0: 2.5, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: lp.integerColumns)
        let plain = try await BranchAndBound(deterministic: true).solve(maximize)
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(maximize)
        #expect(plain.status == .optimal && abs((plain.objectiveValue ?? .nan) - 1.95) <= 1e-6)
        #expect(reduced.status == .feasible(stoppedBy: .searchExhausted) && reduced.objectiveValue == 1.5 && reduced.bound == 2.0, "maximize: \(reduced.status), \(String(describing: reduced.objectiveValue)), bound \(String(describing: reduced.bound))")
        #expect((reduced.bound ?? .nan) >= (plain.objectiveValue ?? .nan))
    }

    /// What step 7's test does not compare, on a search that drops candidates (none of its
    /// six models does) and on two with trees of 168 and 140 nodes (its largest has 15):
    /// with `deterministic: true` the whole answer and the listener's events are the same on
    /// 1, 4 and 8 threads and from run to run: status, objective, bound, gap, counts, point,
    /// history, warnings with the count of dropped candidates, root, `finalBasis`,
    /// violation, and every event but the iteration counters.
    @Test func aDeterministicReducedSearchIsTheSameOnEveryThreadCount() async throws {
        let models: [(String, CompiledLP, Gap)] = [
            ("droppedAndKept", Models.droppedAndKept(), Gap()),
            ("mixed(8, 14, 44)", Models.mixed(8, rows: 14, columns: 44), Gap(relative: 0, absolute: 0)),
            ("mixed(21, 10, 30)", Models.mixed(21, rows: 10, columns: 30), Gap(relative: 0, absolute: 0)),
        ]
        for (name, lp, gap) in models {
            let strategy = BranchAndBound(presolve: .reduce, gap: gap, deterministic: true)
            let first = try await Models.solveWithEvents(strategy, lp, threads: 1)
            let reference = Models.digest(first.answer, events: first.events)
            for threads in [4, 8, 1, 4] {
                let again = try await Models.solveWithEvents(strategy, lp, threads: threads)
                let digest = Models.digest(again.answer, events: again.events)
                let different = zip(digest, reference).first { $0 != $1 }
                #expect(digest == reference, "\(name), \(threads) threads: \(String(describing: different))")
            }
        }
    }

    /// The same two searches in another process: the numbers below were read in one run of
    /// the test process and hold in every later one (the presolve's buckets are looked up by
    /// a key of its own, not walked in hash order). A change of the search or of the presolve
    /// moves them; they are then read again, as the `before` numbers of `ReducedSearchTests`.
    /// (Read again on 2026-12-22, when the simplex began to conclude on kept factors by
    /// default: the nodes and the iterations as before, the objectives of the first two one
    /// and two units in the last place lower, `…606d` and `…3ec6` before.)
    @Test func aDeterministicReducedSearchIsTheSameInAnotherProcess() async throws {
        let pinned: [(UInt64, Int, Int, nodes: Int, iterations: Int, objective: UInt64)] = [
            (8, 14, 44, 168, 1263, 0x4095_7dd8_6e12_606c), (21, 10, 30, 140, 714, 0x4084_9501_5171_3ec4),
            (5, 12, 40, 34, 491, 0x4088_62bc_8158_ec66),
        ]
        for (seed, rows, columns, nodes, iterations, objective) in pinned {
            let lp = Models.mixed(seed, rows: rows, columns: columns)
            let answer = try await BranchAndBound(presolve: .reduce, gap: Gap(relative: 0, absolute: 0), deterministic: true).solve(lp)
            #expect(
                answer.nodesProcessed == nodes && answer.lpIterations == iterations && answer.objectiveValue?.bitPattern == objective,
                "mixed(\(seed), \(rows), \(columns)): \(answer.nodesProcessed) nodes, \(answer.lpIterations) iterations, objective \(String(describing: answer.objectiveValue)) (\(String(answer.objectiveValue?.bitPattern ?? 0, radix: 16)))")
        }
    }

    /// Kills the mutant that survived the review of step 5 (M4: the violation of an
    /// interior-point root kept as the engine measured it, on the reduced problem). On
    /// `droppedAndKept` the root of the reduced relaxation is (4/3, 3); expanded, it is
    /// outside row R0 of the model by `big·eps` = 0.05, a row the reduced problem does not
    /// have. The root analysis says so.
    @Test func anInteriorRootsViolationIsMeasuredOnTheModel() async throws {
        let lp = Models.droppedAndKept()
        let answer = try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp)
        #expect(answer.root.status == .optimal && answer.root.primal?.count == lp.n, "root: \(answer.root.status)")
        guard let root = answer.root.primal, root.count == lp.n else { return }
        let onTheModel = lp.maxViolation(at: root)
        #expect(abs(onTheModel.rows - 0.05) <= 1e-6, "the expanded root is outside the model's rows by \(onTheModel.rows)")
        let reported = answer.root.violation
        #expect(reported != nil, "the interior-point root carries no violation")
        #expect(abs((reported?.rows ?? .nan) - onTheModel.rows) <= 1e-9, "the root analysis reports the violation \(String(describing: reported)); on the model it is \(onTheModel)")
    }

    /// On a family of 120 mixed models that loses rows and columns to five rules on every
    /// one (decimal data on half, a third minimized, a third with a constant), `.reduce`
    /// answers what `.boundsOnly` answers: the same status and the same objective to 2e-6,
    /// with primal and dual nodes, on every fourth model with 4 workers and without
    /// `deterministic`, on every eighth with interior-point nodes. Every point is admitted on
    /// the model and its objective is the model's at it, bit for bit; no bound passes the
    /// objective; no candidate is dropped. (The group's own family, `small`, has integral
    /// data, no free singleton with a cost and no duplicate column.)
    @Test func reduceAndBoundsOnlyAgreeOnAMixedFamily() async throws {
        let gap = Gap(relative: 1e-6, absolute: 1e-6)
        var searches = 0, rowsRemoved = 0, columnsRemoved = 0
        var four = SolveContext()
        four.threads = 4
        for seed in UInt64(0)..<120 {
            let lp = Models.variant(seed)
            let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
            #expect(pre.outcome == .reduced && pre.removedRows >= 2 && pre.removedColumns >= 3, "seed \(seed): \(pre.outcome), \(pre.removedRows) rows, \(pre.removedColumns) columns")
            rowsRemoved += pre.removedRows
            columnsRemoved += pre.removedColumns
            let plain = try await BranchAndBound(gap: gap, deterministic: true).solve(lp)
            #expect(plain.status == .optimal, "seed \(seed), .boundsOnly: \(plain.status)")
            var answers: [(String, SolveRecord)] = []
            answers.append(("primal", try await BranchAndBound(presolve: .reduce, gap: gap, deterministic: true).solve(lp).base))
            answers.append(("dual", try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, gap: gap, deterministic: true).solve(lp).base))
            if seed % 4 == 0 { answers.append(("4 workers", try await BranchAndBound(presolve: .reduce, gap: gap).solve(lp, context: four).base)) }
            if seed % 8 == 1 { answers.append(("interior point", try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, gap: gap, deterministic: true).solve(lp).base)) }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            for (name, answer) in answers {
                searches += 1
                #expect(answer.status == plain.status, "seed \(seed), \(name): \(answer.status)")
                #expect(Models.drops(answer.warnings).isEmpty, "seed \(seed), \(name): \(answer.warnings)")
                guard let objective = answer.objectiveValue, let reference = plain.objectiveValue, let x = answer.primal else {
                    Issue.record("seed \(seed), \(name): no point")
                    continue
                }
                #expect(abs(objective - reference) <= 2e-6 * max(1, abs(reference)), "seed \(seed), \(name): \(objective), .boundsOnly \(reference)")
                #expect(x.count == lp.n && IncumbentRule.admits(x, on: lp, feasibility: 1e-7), "seed \(seed), \(name): the model does not admit the point")
                #expect(objective == lp.objective(at: x), "seed \(seed), \(name): \(objective) is not the model's objective at the point, \(lp.objective(at: x))")
                if let bound = answer.bound {
                    #expect(flip * bound <= flip * objective, "seed \(seed), \(name): the bound \(bound) passes the objective \(objective)")
                    #expect(flip * bound <= flip * reference + 2e-6 * max(1, abs(reference)), "seed \(seed), \(name): the bound \(bound) passes the optimum \(reference)")
                }
            }
        }
        print("MPR-02 group, reduceAndBoundsOnlyAgreeOnAMixedFamily: \(searches) searches on 120 models; the presolve removed \(rowsRemoved) rows and \(columnsRemoved) columns")
    }

    /// `.reduce` with each cut family alone, on 60 models of the same family: a search that
    /// says "optimal" is within 1e-5 of the optimum without cuts, its point is admitted on
    /// the model and its objective is the model's there. The cut loop loses models in both
    /// modes at the same rate (on the 160 first seeds: Gomory 10 with `.boundsOnly` and 11
    /// with `.reduce`, MIR 6 and 8, covers 0 and 0, all `.numericalFailure` of the cut lane's
    /// known kind); the test counts them and asks that `.reduce` loses no more than twice
    /// what `.boundsOnly` loses, plus two.
    @Test func eachCutFamilyOnTheReducedProblemClaimsNoOptimumItHasNot() async throws {
        let gap = Gap(relative: 1e-6, absolute: 1e-6)
        var lost: [String: (boundsOnly: Int, reduce: Int)] = [:]
        for seed in UInt64(0)..<60 {
            let lp = Models.mixed(seed)
            let plain = try await BranchAndBound(gap: gap, deterministic: true).solve(lp)
            guard plain.status == .optimal, let optimum = plain.objectiveValue else {
                Issue.record("seed \(seed) without cuts: \(plain.status)")
                continue
            }
            for (name, cuts) in [("gomory", Models.gomoryOnly), ("knapsackCover", Models.coverOnly), ("mir", Models.mirOnly)] {
                let boundsOnly = try await BranchAndBound(cuts: cuts, gap: gap, deterministic: true).solve(lp)
                let reduced = try await BranchAndBound(cuts: cuts, presolve: .reduce, gap: gap, deterministic: true).solve(lp)
                if boundsOnly.status != .optimal { lost[name, default: (0, 0)].boundsOnly += 1 }
                if reduced.status != .optimal { lost[name, default: (0, 0)].reduce += 1 }
                if reduced.status == .optimal {
                    let objective = reduced.objectiveValue ?? .nan
                    #expect(abs(objective - optimum) <= 1e-5 * max(1, abs(optimum)), "seed \(seed), \(name): .reduce says optimal at \(objective), the optimum is \(optimum)")
                }
                if let x = reduced.primal {
                    #expect(IncumbentRule.admits(x, on: lp, feasibility: 1e-7) && reduced.objectiveValue == lp.objective(at: x), "seed \(seed), \(name): the point of .reduce")
                    // Maximization: a bound below the optimum would have cut it off.
                    #expect((reduced.bound ?? .nan) >= optimum - 1e-5 * max(1, abs(optimum)), "seed \(seed), \(name): bound \(String(describing: reduced.bound)), optimum \(optimum)")
                }
            }
        }
        for (name, count) in lost.sorted(by: { $0.key < $1.key }) {
            #expect(count.reduce <= 2 * count.boundsOnly + 2, "\(name): .reduce loses \(count.reduce) of 60, .boundsOnly \(count.boundsOnly)")
        }
        print("MPR-02 group, eachCutFamilyOnTheReducedProblemClaimsNoOptimumItHasNot: not optimal of 60, (.boundsOnly, .reduce): \(lost.sorted(by: { $0.key < $1.key }).map { "\($0.key) (\($0.value.boundsOnly), \($0.value.reduce))" })")
    }

    /// The shapes at the edge: no column and no row, no row, no column, and every row
    /// removed with columns left (the rules that take columns switched off). `.reduce`
    /// answers what `.boundsOnly` answers, with and without cuts, and with interior-point
    /// nodes on the last.
    @Test func theEmptyShapesAnswerAsWithBoundsOnly() async throws {
        let inf = Models.inf
        let empty = CompiledLP(a: SparseCSC.fromTriplets(rows: 0, cols: 0, []), c: [], c0: 3.5, xl: [], xu: [], rl: [], ru: [], integerColumns: [])
        let noRows = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 3, []), c: [1, -2, 0], c0: 1.25, sense: .maximize, xl: [0, 0, 1], xu: [3, 4, 2],
            rl: [], ru: [], integerColumns: [0, 1, 2])
        let noColumns = CompiledLP(a: SparseCSC.fromTriplets(rows: 1, cols: 0, []), c: [], c0: 2, xl: [], xu: [], rl: [-inf], ru: [1], integerColumns: [])
        let noColumnsNoPoint = CompiledLP(a: SparseCSC.fromTriplets(rows: 1, cols: 0, []), c: [], c0: 2, xl: [], xu: [], rl: [1], ru: [inf], integerColumns: [])
        for (name, lp, status) in [
            ("no column, no row", empty, SolveStatus.optimal), ("no row", noRows, .optimal), ("no column", noColumns, .optimal),
            ("no column, a row 0 ≥ 1", noColumnsNoPoint, .infeasible),
        ] {
            for cuts in [Cuts.none, .default] {
                let plain = try await BranchAndBound(cuts: cuts, deterministic: true).solve(lp)
                let reduced = try await BranchAndBound(cuts: cuts, presolve: .reduce, deterministic: true).solve(lp)
                #expect(plain.status == status && reduced.status == status, "\(name): .boundsOnly \(plain.status), .reduce \(reduced.status)")
                #expect(reduced.objectiveValue == plain.objectiveValue && reduced.primal == plain.primal, "\(name): \(String(describing: reduced.objectiveValue)) at \(String(describing: reduced.primal)), .boundsOnly \(String(describing: plain.objectiveValue)) at \(String(describing: plain.primal))")
                if let x = reduced.primal { #expect(x.count == lp.n && reduced.objectiveValue == lp.objective(at: x)) }
            }
        }
        // Every row removed, not every column.
        let rowsGone = denseMIP(c: [1, -1, 0.5], rows: [[1, 1, 1]], rl: [-inf], ru: [100], xl: [0, 0, 0], xu: [3, 3, 2.5], integer: [0, 1])
        let rules = Presolve.Options.Rules.all.subtracting([.emptyColumns, .dominatedColumns])
        let pre = BranchAndBound(presolve: .reduce, presolveRules: rules).rootPresolve(rowsGone, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.outcome == .reduced && pre.reduced.m == 0 && pre.reduced.n == 3, "presolve: \(pre.outcome), \(pre.reduced.m) rows, \(pre.reduced.n) columns")
        var answers: [(String, SolveRecord)] = []
        answers.append(("primal", try await BranchAndBound(presolve: .reduce, deterministic: true, presolveRules: rules).solve(rowsGone).base))
        answers.append(("cuts", try await BranchAndBound(cuts: .default, presolve: .reduce, deterministic: true, presolveRules: rules).solve(rowsGone).base))
        answers.append(("interior point", try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true, presolveRules: rules).solve(rowsGone).base))
        for (name, answer) in answers {
            #expect(answer.status == .optimal && answer.objectiveValue == -3.0 && answer.primal == [0, 3, 0], "rows gone, \(name): \(answer.status), \(String(describing: answer.objectiveValue)) at \(String(describing: answer.primal))")
        }
    }

    /// A status that differed between the modes until group UNB-01, and was right in both.
    /// Where the presolve removes every integer column (here one, fixed at 2) and the
    /// continuous rest is unbounded, the reduced problem is a linear program and `.reduce`
    /// answers `.unbounded`; `.boundsOnly` keeps the integer column and answered
    /// `.infeasibleOrUnbounded` with "the LP relaxation is unbounded". Since group UNB-01
    /// (specification v0.2 §9.5) it looks for a feasible point behind the root's ray and
    /// answers `.unbounded` too, with the warning of that proof and no other. The model is
    /// unbounded: its root point is a point of the
    /// model, and (0, 1, 1) is a ray of it that improves. (HiGHS 1.16.1: "Unbounded" with
    /// presolve off, "Primal infeasible or unbounded" with presolve on.)
    @Test func aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided() async throws {
        let lp = Models.unboundedBehindAFixedInteger
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.columnOrigin == [1, 2] && pre.unboundedColumn == nil && !pre.reduced.hasIntegerColumns, "presolve keeps \(pre.columnOrigin), record \(String(describing: pre.unboundedColumn))")
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .unbounded && plain.warnings == [BranchAndBound<Simplex>.unboundedProofWarning], ".boundsOnly: \(plain.status), \(plain.warnings)")
        for (name, reduced) in [
            ("primal", try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)),
            ("dual", try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(lp)),
        ] {
            #expect(reduced.status == .unbounded && reduced.primal == nil && reduced.objectiveValue == nil, "\(name): \(reduced.status)")
            #expect(reduced.root.status == .unbounded && reduced.root.primalRay == nil, "\(name): root \(reduced.root.status), ray \(String(describing: reduced.root.primalRay))")
            // The claim is true of the model: the root's point is a mixed-integer point of it,
            // and so is the point ten steps along (0, 1, 1), at a better objective.
            guard let x = reduced.root.primal, x.count == 3 else {
                Issue.record("\(name): the root has no point of the model's columns")
                continue
            }
            let further = [x[0], x[1] + 10, x[2] + 10]
            #expect(IncumbentRule.admits(x, on: lp, feasibility: 1e-7) && IncumbentRule.admits(further, on: lp, feasibility: 1e-7), "\(name): \(x)")
            #expect(lp.objective(at: further) == lp.objective(at: x) - 20)
        }
    }
}
