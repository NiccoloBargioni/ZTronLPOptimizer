import Testing
@testable import ZTronLPCore

/// Findings on group PRE-16 (rule P8, the merge of duplicate columns), kept as failing tests
/// until the owner decides them (the complete MIPLIB 2017 sweep decides which are repaired).
/// Each test says what should hold; none is repaired here.
@Suite struct PRE16FindingTests {
    private static let inf = Double.infinity

    /// Found by the author of the group while building step 16.6 (2026-12-14), in the code of
    /// step 16.2: `impliedFreePromisesHold()` skips a `.mergedColumn` step, so the kept column
    /// is read with the merged range and not with the bounds it had when rule P6 fired.
    ///
    /// Columns f, A, B; `f + A = 10` with f in [9, 10] (the range the row leaves it over A in
    /// [0, 1]: an implied free singleton), `A + 2B ≥ −50`, `3A + 6B ≤ 200`, B in [0, 1],
    /// costs (1, 3, 4). Rule P6 takes f with its row and moves its cost onto A (3 − 1 = 2);
    /// only then are A and B multiples of one another, with costs in the ratio (2, 4), and
    /// P8 merges them into z in [0, 3].
    ///
    /// What should hold: the promise is asked over A in [0, 1], the bounds the merge step
    /// carries, and holds; the run is not made again without implied free columns (f and B
    /// are removed, A stays). As built the promise is read over [0, 3], called broken, and
    /// the reduction of f is given up.
    @Test func anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 2], [0, 3, 6]], rl: [10, -50, -inf], ru: [10, inf, 200], c: [1, 3, 4],
            xl: [9, 0, 0], xu: [10, 1, 1])
        let options = Presolve.Options(rules: [.freeColumnSingletons, .duplicateColumns])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil, "declared infeasible or stopped")
        let kinds = workspace.steps.map { step -> String in
            if case .freeColumnSingleton = step { return "free singleton" }
            if case .mergedColumn = step { return "merge" }
            return "other"
        }
        #expect(kinds == ["free singleton", "merge"], "\(kinds)")
        #expect(workspace.xl[1] == 0 && workspace.xu[1] == 3, "the merged range: [\(workspace.xl[1]), \(workspace.xu[1])]")
        #expect(workspace.impliedFreePromisesHold(), "the promise of f over A in [0, 1]")
        let pre = Presolve.run(lp, options: options)
        #expect(pre.columnOrigin == [1] && pre.rowOrigin == [1, 2], "columns \(pre.columnOrigin), rows \(pre.rowOrigin)")
    }

    /// Found by the review of step 16.2 (finding 1, high) and taken through the postsolve by
    /// the session (2026-12-14). Columns j, k, f, h; rows `x_j + x_k ≥ 1`,
    /// `3x_j + 3x_k ≤ 20`, `1e-4·x_f + x_k = 1`, `x_k − x_h ≥ 1 + 1e-8`; x_j, x_k in [0, 1],
    /// x_f in [0, 1e4], x_h ≥ 0; costs (1, 1, 0, 1). Rule P6 takes f with its row, reading
    /// x_k in [0, 1]. The last row then moves x_k's lower bound to 1 + 1e-8, above its upper
    /// bound by less than the tolerance, the two bounds meet at 1.000000005, and P8 merges k
    /// into j. `impliedFreePromisesHold()` leaves the removed column out of the sum of f's
    /// row, calls the promise kept, and the postsolve returns x_f = (1 − x_k)/1e-4 = −5e-5:
    /// outside its bound 0 by 500 times the tolerance 1e-7.
    ///
    /// What should hold: a point the presolve returns for a problem it calls solved is
    /// within the feasibility tolerance of every bound. (The problem is infeasible by 1e-8
    /// in exact arithmetic and feasible within the tolerance; "infeasible" would be an
    /// answer too, and is the answer of the same rules without P8: `PRE16NoteTests`.)
    @Test func aSolvedProblemsPointIsInsideItsBoundsWhereAPromiseWasReadOverTheRemovedColumn() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -inf, 1, 1 + 1e-8], ru: [inf, 20, 1, inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, inf])
        let rules = Presolve.Options.Rules.v01.union([.dominatedColumns, .freeColumnSingletons, .duplicateColumns])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= Tolerances.default.primalFeasibility, "the point \(x) is outside a bound by \(violation.bounds)")
    }
}
