// Rule P5 (specification v0.2 §7.2): slack column singletons.
//
// A continuous column with no cost that is in one row only does nothing but move that row
// between its bounds: it is a slack. The rule (the later steps of PRE-10) removes it and
// widens the row by the column's range. The proof is `SlackColumns.lean` (Lean 4, over the
// rationals, no tolerance).
//
// What a slack is (PRE-10.1), which the rule's test reads.
//
// - Continuous. For an integer column the rule is wrong (the proof's T7,
//   `integer_slack_counterexample`: one row x = 1/2, x integer in [0, 1]: the widened problem
//   has an integral point and the problem has none). Beside integer columns a continuous
//   slack is right (`continuous_slack_mfeasible`, `continuous_slack_optimal_extends`).
// - One entry: exactly one stored entry of the column that is not 0 lies in an active row.
//   An entry in a row that was removed is no entry of the working problem. A stored entry
//   equal to 0 (stored zeros exist: `SparseCSC`'s memberwise initializer keeps them) says
//   nothing about its row and is not counted; a column whose only entries in active rows
//   are stored zeros is in no row and is not a slack (it is rule 4's, or P4's).
// - That one entry is finite. A NaN or an infinite entry counts as an entry (it is not 0),
//   and a row cannot be widened by it: such a column is not a slack, wherever the entry is.
// - No cost: the working cost `c[j]` is 0 (`c`, not the problem's costs: a later rule, P6,
//   changes them). −0.0 is 0. A NaN cost is not 0.
// - Active. A column that has left the problem is in no row.
//
// The column's bounds are no part of it: a slack whose bounds are equal is a slack (where
// rule 1 is on it has taken the column before), and so is one with infinite bounds.
// Signs, "0 or not" and "finite or not" only: no tolerance (§7.2 gives P5 none).
//
// The reduction (PRE-10.2). With a the entry of slack j in its row i and [xl, xu] the
// column's working bounds, the column is removed and the row widened by its range,
//
//     a > 0:   rl ← rl − a·xu,   ru ← ru − a·xl          a < 0:   rl ← rl − a·xl,   ru ← ru − a·xu
//
// an infinite bound of the column making the side it supplies infinite. Mode `.full` only
// (`removing`): in `.boundsOnly` the rule does nothing. One step `.slackColumn` carries the
// column's and the row's working bounds as they were and the coefficient: the postsolve is
// for the bounds the problem has when the rule runs (the proof's T8).
//
// - The widened row is the projection of the row and the column's bounds onto the other
//   columns (`project_iff`; the reduced problem is the same problem: `slack_same_feasible`,
//   `slack_obj_same`, `slack_feasible_iff`, `slack_optimal_extends`, `slack_unbounded_iff`)
//   only when the column's own bounds do not cross and the row's own bounds do not cross.
//   §7.2 words it without that, and so it is false (`project_crossed_column`,
//   `project_crossed_row`): a slack with crossed bounds, or a row with crossed bounds,
//   widened to a wider or a free row, hides an infeasible problem. So, before a column is
//   taken:
//   - its bounds are judged by `normalizeBounds(j)`, as P4 and the empty-column rule do
//     (the singleton rows of the same pass can have crossed them, and a column that has
//     left is never judged again), and a reason ends the run as infeasible. Bounds that
//     cross by rounding noise become one value there, as everywhere;
//   - the row's bounds are judged. Nothing else in the presolve judges `rl > ru` on a row
//     with two or more columns: P1's test reads the activity, not the two bounds; the row
//     is judged once it is a singleton row (its own bounds by the package's definition,
//     then against the bounds of its column: `singletonRows()`) or empty (`emptyRowViolation`, each side
//     within what rounding can explain of a miss: the two are not equally strict, §13.17
//     item 27), and otherwise by the engine on the problem it is handed
//     (`CompiledLP.firstCrossedBound`). The widening would get there first and leave
//     nothing to judge. So a row that is crossed by the package's one definition
//     (`CompiledLP.boundsCross` with the feasibility tolerance of the run, the engines'
//     own test) ends the run as infeasible, with the engines' wording. A row whose bounds
//     cross by less than that (`rl > ru` within the tolerance, which the engines read as
//     an equation) is neither judged nor widened: its slack stays, and the row reaches the
//     engine as it is. That is the one healthy input the rule declines. It can only be in
//     the model as given: `substitute` and the widening take the same or an ordered pair
//     of products off both sides, and rounding is monotone, so they never make a row cross.
// - A column with `xl = +∞` or `xu = −∞` (no finite value is in its bounds), or with a NaN
//   bound, is left alone: the widening has no meaning for it.
// - The widening is arithmetic on a row bound, which only the workspace does:
//   `widen(row:coefficient:lower:upper:)`, beside `substitute`, accounts the rounding of
//   each product and each difference in `rlRounding`, `ruRounding` with `substitute`'s own
//   code, so that P3's measure E is true of a widened row; it says what an infinite side or
//   bound gives (never a NaN).
// - The counts: the row loses the column (`rowCount`, in `widen`), and so does every other
//   active row in which the column has a stored zero (`substitute` with the value 0, which
//   moves nothing and rounds nothing). The activity loses the column in `deactivate`. There
//   is no cost to move to `c0`. `removedValue` stays 0: the value is the postsolve's.
// - A row left without bounds stays for the next pass (the rule sets `changed`): with two
//   or more columns it is P2's, which removes it with the dual 0 and its logical basic; with
//   one column it is a singleton row that tightens nothing and claims nothing; with none an
//   empty row. In each case its dual is 0, which is what the proof needs of it (T6,
//   `free_widened_dual_zero`; P4's proof needs the same of a row without bounds), and the
//   slack's value is by stages 2 to 4 (`free_widened_value`, `free_row_value`). With those
//   rules off the free row stays in the reduced problem: its dual is the engine's (0 for a
//   row without bounds from an engine whose duals have the signs of the bounds), and the
//   postsolve is the same.
//
// The order in a pass (§7.4): after P4, before the empty rows and columns. A column that no
// row locks on one side and that has a finite bound there is P4's.
//
// The postsolve (`Presolve.swift`). The value (PRE-10.3): `Presolve.slackValue`, the proof's
// four stages (`slack_value_good`), from the row's activity without the slack; it says how
// it decides in doubles and that the value is always inside the column's bounds. The duals
// (PRE-10.4): none moves (`slack_postsolve_kkt`, `slack_postsolve_optimal`); `expandDual`
// does nothing for the step, and d_j = −a·y_i follows. The value rule looks at r only, and in
// exact arithmetic that is enough for a complementary pair: a dual that is not 0 puts r on
// the widened bound and stage 1 gives the supplying bound (`wLo_hit`, `wHi_hit`). In doubles
// r can be a rounding inside the widened bound; for an equation the value is then the
// supplying bound less that rounding over a. `expandPrimal` and `expandDual` are called
// separately by the engines and neither sees the other: the pair they get is complementary
// up to |d_j| times that distance. Measured on the 100 planted instances with their known
// pairs: 0 with P5 alone and beside v0.1 (253 and 246 slacks with |d_j| > 1e-9, each
// exactly on the bound its d_j asks); beside the default rules 3.1e-15 at worst (239 such
// slacks, the largest distance 1.8e-15). No threshold is used to close that.

extension PresolveWorkspace {
    /// The one entry of a slack column singleton (rule P5; the header of this file says what
    /// a slack is): its row and its coefficient, which is finite and not 0. `nil` for a
    /// column that is not a slack: one that is not active, an integer column, one with a
    /// working cost that is not 0 (a NaN too), one with no entry or with two or more entries
    /// that are not 0 in active rows, one whose single entry is not finite.
    ///
    /// Stored zeros are not counted, in whatever row they are. O(stored entries of the
    /// column), and it stops at the second entry; no allocation.
    func slackEntry(column j: Int) -> (row: Int, coefficient: Double)? {
        // `c[j] == 0` is false for a NaN and true for −0.0.
        guard columnActive[j], allows(.slackColumns, column: j), c[j] == 0 else { return nil }
        let a = lp.a
        var row = -1
        var coefficient = 0.0
        for p in a.range(ofColumn: j) {
            let i = Int(a.rowIndex[p])
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(a.values[p] == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = a.values[p]
        }
        guard row >= 0, coefficient.isFinite else { return nil }
        return (row, coefficient)
    }

    /// Whether column `column` is a slack column singleton (rule P5, PRE-10.1): continuous,
    /// active, working cost 0, and exactly one entry that is not 0 in an active row, that
    /// entry finite. `slackEntry(column:)` is the same test and gives the entry.
    func isSlackSingleton(column j: Int) -> Bool {
        slackEntry(column: j) != nil
    }
}

extension PresolveWorkspace {
    /// Rule P5 over the active columns (the header of this file has the rule, its proof and
    /// its limits): a slack column singleton is removed and its row widened by the column's
    /// range. Nothing to do where columns are kept. Returns a reason on failure: the bounds
    /// of a column the rule was about to take cross (`normalizeBounds`), or the bounds of
    /// its row do (`CompiledLP.boundsCross`).
    ///
    /// One firing is one column removed. O(stored entries of the active columns) per pass.
    mutating func slackColumns() -> String? {
        guard removing, rules.contains(.slackColumns) else { return nil }
        let a = lp.a
        for j in 0..<lp.n where columnActive[j] {
            guard let (row, coefficient) = slackEntry(column: j) else { continue }
            // The column's own bounds are judged before it is taken (`project_crossed_column`).
            let before = (xl[j], xu[j])
            if let reason = normalizeBounds(j) { return reason }
            if before != (xl[j], xu[j]) { changed = true }
            // A column no finite value fits, or with a NaN bound, is not the rule's.
            guard xl[j] < .infinity, xu[j] > -.infinity else { continue }
            // The row's own bounds are judged before it is widened (`project_crossed_row`).
            if rl[row] > ru[row] {
                if CompiledLP.boundsCross(lower: rl[row], upper: ru[row], tolerance: feasibility) {
                    return "row \(lp.names.row(row)) has lower bound \(rl[row]) above upper bound \(ru[row])"
                }
                // Crossed by less than the engines call crossed: left to the engine, with its column.
                continue
            }
            let rowLower = rl[row]
            let rowUpper = ru[row]
            for p in a.range(ofColumn: j) where rowActive[Int(a.rowIndex[p])] {
                if a.values[p] == 0 {
                    // A stored zero: the row loses the entry from its count and nothing else.
                    substitute(row: Int(a.rowIndex[p]), coefficient: 0, value: 0)
                } else {
                    widen(row: row, coefficient: coefficient, lower: xl[j], upper: xu[j])
                }
            }
            deactivate(column: j)
            record(
                .slackColumn(
                    column: j, row: row, coefficient: coefficient, lower: xl[j], upper: xu[j],
                    rowLower: rowLower, rowUpper: rowUpper),
                rule: .slackColumns)
            changed = true
        }
        return nil
    }
}
