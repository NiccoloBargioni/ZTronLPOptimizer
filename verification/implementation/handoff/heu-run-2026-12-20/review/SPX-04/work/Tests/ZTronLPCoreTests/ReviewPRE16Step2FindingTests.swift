import Testing
@testable import ZTronLPCore

/// Review of PRE-16.2: the promise of rule P6 read over a merge (`impliedFreePromisesHold()`
/// skips `.mergedColumn`), both directions, measured.
@Suite("Review PRE-16.2 findings")
struct ReviewPRE16Step2FindingTests {
    static let inf = Double.infinity

    static func lp(rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// Direction 1 (the author's case): P6's row holds the kept column j only. P6 takes x_f
    /// (x_f = 1 − x_j, x_j in [0, 1], x_f in [0, 1]: implied), then j and k merge
    /// (z in [0, 2]). x_j and x_k come back inside their own boxes, so the promise holds;
    /// the walk reads z's range for x_j and calls it broken, and the rerun keeps every column
    /// and every row. Expected: f taken and the pair merged, one column and two rows left.
    @Test func aPromiseOverTheKeptColumnIsNotCalledBroken() {
        let problem = Self.lp(
            rows: [[1, 1, 0], [3, 3, 0], [1, 0, 1]], rl: [1, -Self.inf, 1], ru: [Self.inf, 20, 1],
            c: [1, 1, 0], xl: [0, 0, 0], xu: [1, 1, 1])
        let options = Presolve.Options(rules: [.freeColumnSingletons, .duplicateColumns])
        var workspace = PresolveWorkspace(problem, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil)
        let merged = workspace.steps.contains { if case .mergedColumn = $0 { true } else { false } }
        let taken = workspace.steps.contains { if case .freeColumnSingleton = $0 { true } else { false } }
        #expect(merged && taken, "steps \(workspace.steps)")
        #expect(workspace.impliedFreePromisesHold(), "the promise holds: x_j stays in [0, 1], so x_f = 1 − x_j in [0, 1]")
        let pre = Presolve.run(problem, options: options)
        #expect(pre.reduced.n == 1 && pre.reduced.m == 2, "reduced \(pre.reduced.m) x \(pre.reduced.n)")
    }

    /// Direction 2: P6's row holds the removed column k only. P6 takes x_f in pass 1
    /// (1e-4·x_f + x_k = 1, x_k in [0, 1], x_f in [0, 1e4]: implied). As the finding was
    /// met (this test was then named `aPromiseOverTheRemovedColumnIsNotCalledKept`, and
    /// red): in pass 2 the singleton row x_k ≥ 1 + 1e-8 (left by P4 fixing x_h) crossed
    /// x_k's bounds by noise, they collapsed to 1 + 5e-9, outside the box P6 read, and k
    /// merged into j; the postsolve then gave x_f = (1 − x_k)/1e-4 = −5e-5, outside its
    /// bound 0 by 500 times τ = 1e-7, and the walk left k out of the row's sum and called
    /// the promise kept.
    ///
    /// For some hours of 2026-12-14 a singleton row that asked its column for a value
    /// outside the column's bounds fixed it at the end of the bounds: x_k stayed at 1,
    /// inside the box P6 read, x_f came back at 0, and this test (then named
    /// `aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds`) was green.
    ///
    /// Since the reading of HiGHS for a column that is not fixed (later that day,
    /// `RowAgainstABoundTests`) x_k takes the row's value 1 + 1e-8 again, outside the box
    /// P6 read. The walk reads a merge step since step PRE-16.6 and calls the promise
    /// broken, which it is; the run is made again, and it ends "infeasible": the bounds of
    /// x_f cross by 1e-4. The model has a point that misses one row by 1e-8 and nothing
    /// else (x_k = 1, the others 0), and with the default rules the answer is "solved"
    /// (`PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`). HiGHS 1.16.1: "infeasible"
    /// with its presolve, "optimal" without. Open: red on the code as it stands.
    @Test func aBrokenPromiseOverTheRemovedColumnDoesNotMakeTheModelInfeasible() {
        let problem = Self.lp(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -Self.inf, 1, 1 + 1e-8], ru: [Self.inf, 20, 1, Self.inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, Self.inf])
        let options = Presolve.Options(
            rules: Presolve.Options.Rules.v01.union([.dominatedColumns, .freeColumnSingletons, .duplicateColumns]))
        var workspace = PresolveWorkspace(problem, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil)
        let merged = workspace.steps.contains { if case .mergedColumn = $0 { true } else { false } }
        let taken = workspace.steps.contains { if case .freeColumnSingleton = $0 { true } else { false } }
        #expect(merged && taken, "steps \(workspace.steps)")
        let pre = Presolve.run(problem, options: options)
        #expect(pre.outcome == .solved, "\(pre.outcome)")
        if pre.outcome == .solved {
            let violation = problem.maxViolation(at: pre.expandPrimal([]))
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "\(violation)")
        }
    }
}
