// Open findings of group PRE-15 (duplicate columns: detection and domination, rule P8), kept
// as bare failing tests: red on purpose (2026-12-14). Nothing here is repaired; each is put
// to the owner. The rule runs only where `rules` names `.duplicateColumns`, which is not
// among the default rules: neither finding reaches the default solver.

import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct PRE15FindingTests {
    /// A problem given by its columns: `columns[j][i]` is the entry of column j in row i.
    static func problem(
        columns: [[Double]], c: [Double], xl: [Double], xu: [Double], rl: [Double], ru: [Double]
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (j, column) in columns.enumerated() {
            for (i, value) in column.enumerated() where value != 0 { triplets.append((row: i, col: j, value: value)) }
        }
        let a = SparseCSC.fromTriplets(rows: rl.count, cols: columns.count, triplets)
        return CompiledLP(a: a, c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// Known before the build, as for rows (specification §13.17 item 31;
    /// `verification/lean/DuplicateRows.lean`, `rounding_separates`: no rounding keeps close
    /// values together). Row PRE-15.1 says a column and its multiples share a key. The key
    /// is the rows' key: each normalized value rounded to 30 significant bits. The column
    /// (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its multiple by −7 have second
    /// normalized values a last place apart, on the two sides of a midpoint of the 30-bit
    /// grid: the two columns get different keys and are never compared. The rule's own test
    /// calls them proportional with the ratio −7 (the first expectation, which passes).
    /// What should hold: a pair the rule calls proportional is found. A missed pair is a
    /// reduction the presolve does not make, not a wrong answer. The other readings are
    /// item 31's (buckets by pattern alone, or a second key on a shifted grid).
    @Test func aColumnAndItsMultipleAtAMidpointOfTheKeyAreFound() {
        let column = [0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1]
        let lp = Self.problem(
            columns: [column, column.map { -7.0 * $0 }], c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [0, 0], ru: [1, 1])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let ratio = workspace.columnsAreProportional(0, 1)
        #expect(ratio != nil && abs((ratio ?? 0) + 7) <= 7e-10, "the rule's own test: \(String(describing: ratio))")
        let pairs = workspace.duplicateColumnPairs()
        #expect(
            pairs.count == 1 && pairs.first?.kept == 0 && pairs.first?.removed == 1,
            "pairs: \(pairs); keys \(String(describing: workspace.columnKey(column: 0))) and \(String(describing: workspace.columnKey(column: 1)))")
    }

    /// What the residual test leaves open (specification §13.17 item 35, and item 33 for
    /// rows): a rounded multiple is fixed whatever the bounds, and far out the rows move by
    /// more than the feasibility tolerance.
    ///
    /// Columns j = (0.1, 1) and k = (fl(3·0.1), 3) = (0.30000000000000004, 3). The detection
    /// returns the quotient of the first entries, 3.0000000000000004, and the residuals are
    /// 0.5 and 1.33 rounding units of their entries: a rounded multiple. Costs 0 and 1 (j
    /// the cheaper), x_j free, x_k in [0, 2e10]: the rule fixes x_k at 0.
    /// The rows `0.1·x_j + 0.30000000000000004·x_k = 2.7755575615628914e-07` and
    /// `x_j + 3·x_k = 0` have exactly one common point, x_k = 1e10 and x_j = −3e10 (exact
    /// arithmetic, `handoff/redgreen-pre15/exact-duplicate-columns.py`, part 6: row 1 is
    /// met to the last bit of its right side), inside the bounds, with the objective 1e10.
    /// With x_k fixed at 0 the rows say `0.1·x_j = 2.78e-7` and `x_j = 0`: 2.78e-7 apart,
    /// and the rules of v0.1 then answer "infeasible".
    ///
    /// How much this is: the two rows differ from multiples of one another by one rounding,
    /// and one unit in the last place of the largest term of row 1 at that point (3e9) is
    /// 4.8e-7, more than the miss. An engine that evaluates the row in doubles cannot tell
    /// the point from one that misses the row. It is the same open question as the rows'
    /// (`PRE14FindingTests.aRoundedMultipleFarOutKeepsTheRemovedRowWithinTheTolerance`).
    /// What should hold: a problem with a feasible point is not answered infeasible.
    @Test func aRoundedMultipleColumnFarOutDoesNotLoseTheProblemsOnlyPoint() {
        let third = 3 * 0.1
        let lp = Self.problem(
            columns: [[0.1, 1], [third, 3]], c: [0, 1], xl: [-.infinity, 0], xu: [.infinity, 2e10],
            rl: [2.7755575615628914e-07, 0], ru: [2.7755575615628914e-07, 0])
        let workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateColumns]))
        let pairs = workspace.duplicateColumnPairs()
        #expect(pairs.count == 1 && pairs.first?.ratio == 3.0000000000000004, "the pair: \(pairs)")
        let test = workspace.dominationResiduals(kept: 0, removed: 1, ratio: pairs.first?.ratio ?? .nan)
        #expect(test?.rounded == true && test?.residuals.count == 2, "a rounded multiple: \(String(describing: test))")
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.v01.union([.duplicateColumns])))
        if case .infeasible(let reason) = pre.outcome {
            Issue.record("the problem has the point x_j = -3e10, x_k = 1e10 and is answered infeasible: \(reason)")
        }
    }
}
