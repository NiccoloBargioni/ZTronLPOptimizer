// Closing review of group PRE-16 (2026-12-14): the repair of
// `PresolveWorkspace.impliedFreePromisesHold()` (step PRE-16.6), its `case .mergedColumn`.
// Tests that pass on the code and fail on a change no test on file noticed
// (`mutants/`). Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE16GroupGapTests {
    static let inf = Double.infinity

    static func lp(rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    static func check(_ problem: CompiledLP, _ what: String) {
        let options = Presolve.Options(rules: [.freeColumnSingletons, .duplicateColumns])
        var workspace = PresolveWorkspace(problem, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil)
        let kinds = workspace.steps.map { step -> String in
            if case .freeColumnSingleton = step { return "free singleton" }
            if case .mergedColumn = step { return "merge" }
            return "other"
        }
        #expect(kinds == ["free singleton", "merge"], "\(what): \(kinds)")
        #expect(workspace.impliedFreePromisesHold(), "\(what)")
        let pre = Presolve.run(problem, options: options)
        #expect(pre.reduced.n == 1 && pre.reduced.m == 2, "\(what): reduced \(pre.reduced.m) x \(pre.reduced.n)")
        // The default rules reach the same reduction or go further, and never run twice into
        // a larger problem.
        let byDefault = Presolve.run(problem)
        #expect(byDefault.reduced.n <= 1, "\(what), default rules: reduced \(byDefault.reduced.m) x \(byDefault.reduced.n)")
    }

    /// The removed column of the merge is in the row P6 took, and the promise holds only
    /// because of its range: `x_k + x_f = 1` with x_k in [0.5, 1] leaves x_f in [0, 0.5],
    /// its own bounds. Then j and k (columns (1, 3), costs 1) merge. With the removed
    /// column left out of the walk's sum (`present[removed] = true` taken away) the row
    /// reads `x_f = 1`, above 0.5: the promise is called broken and the second run keeps
    /// three columns and three rows.
    @Test func theRemovedColumnOfAMergeIsReadInARowTakenBefore() {
        let problem = Self.lp(
            rows: [[1, 1, 0], [3, 3, 0], [0, 1, 1]], rl: [1, -Self.inf, 1], ru: [Self.inf, 20, 1],
            c: [1, 1, 0], xl: [0, 0.5, 0], xu: [1, 1, 0.5])
        Self.check(problem, "x_f = 1 − x_k over x_k in [0.5, 1]")
    }

    /// The kept column's lower bound as the step carries it. `x_j + x_f = 1` with x_j in
    /// [0, 1] leaves x_f in [0, 1], its own bounds. Then j and k merge, and x_k in [−1, 1]
    /// makes the merged range [−1, 2]. With the lower bound of the merged range read for
    /// x_j (`boxLower[kept] = keptLower` taken away) the row leaves x_f up to 2, above 1:
    /// the promise is called broken. (The tests on file have a merged range whose lower
    /// end is the kept column's own, 0.)
    @Test func theKeptColumnIsReadWithItsOwnLowerBound() {
        let problem = Self.lp(
            rows: [[1, 1, 0], [3, 3, 0], [1, 0, 1]], rl: [1, -Self.inf, 1], ru: [Self.inf, 20, 1],
            c: [1, 1, 0], xl: [0, -1, 0], xu: [1, 1, 1])
        Self.check(problem, "x_f = 1 − x_j over x_j in [0, 1], merged range [−1, 2]")
    }

    /// The kept column's upper bound as the step carries it, with a ratio below zero: the
    /// merged range of `x_j − x_k`, x_k in [−1, 0], is [0, 2].
    @Test func theKeptColumnIsReadWithItsOwnUpperBoundUnderANegativeRatio() {
        let problem = Self.lp(
            rows: [[1, -1, 0], [3, -3, 0], [1, 0, 1]], rl: [1, -Self.inf, 1], ru: [Self.inf, 20, 1],
            c: [1, -1, 0], xl: [0, -1, 0], xu: [1, 0, 1])
        Self.check(problem, "x_f = 1 − x_j over x_j in [0, 1], ratio −1, merged range [0, 2]")
    }
}
