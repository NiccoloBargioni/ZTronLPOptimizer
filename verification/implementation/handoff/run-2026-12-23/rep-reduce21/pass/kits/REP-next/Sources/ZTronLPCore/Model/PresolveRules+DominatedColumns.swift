// Rule P4 (specification v0.2 §7.2): dominated columns by dual fixing.
//
// The rule. A column whose cost does not ask it to rise (c_j ≥ 0) and that no row keeps from
// falling (no down-lock: for every active row with a_ij > 0 the working rl_i is −∞, with
// a_ij < 0 the working ru_i is +∞) is fixed at its lower bound and removed; the mirror, for
// c_j ≤ 0 and no up-lock, at its upper bound. That is mode `.full` (`removing`). In mode
// `.boundsOnly` no column is removed: there `dominatedColumns()` hands over to
// `dominatedColumnsAsBounds()` (`PresolveRules+MILP.swift`, M2 of §7.3, group PRE-22), which
// fixes the column through its bounds and keeps it; it reads the same test,
// `dominance(column:)`.
//
// What the rule reads: the working costs `c` (not the problem's: a later rule, P6, changes
// them), the working row bounds `rl`, `ru` over the active rows, the working column bounds
// `xl`, `xu`. Its test is on signs and on "finite or not" alone: §7.2 gives P4 no tolerance
// and none is used. A cost that is NaN is of neither sign and its column is left alone. A
// cost of 0 or −0.0 satisfies both cases: the lower-bound case is asked first, and the
// upper-bound case only when the lower one did not fix the column (no finite lower bound,
// or a down-lock).
//
// The proof: `DominatedColumns.lean` (Lean 4, over the rationals, no tolerance).
//
// - The fixing keeps the optimum: `lower_keeps_feasible`, `lower_cost_exact`,
//   `fixed_optimum_is_optimum`, `optimum_with_lower`, `feasible_iff_with_lower`; the mirrors
//   `raise_keeps_feasible`, `raise_cost_exact`, `fixed_optimum_is_optimum_up`,
//   `optimum_with_upper`, `feasible_iff_with_upper`. With cost 0 and neither lock either
//   bound does (`both_bounds_keep_optimum`); the lower one is taken.
// - The locks are right on the working row bounds, where P2 may have set a redundant side
//   to ∓∞: `relax_same_feasible`, `relax_fixed_optimum_is_optimum`, `relax_keeps_kkt`.
// - Postsolve has nothing to repair when the column's own bounds are consistent:
//   `postsolve_nothing_to_repair`, `postsolve_optimal` (the same duals, the column at its
//   lower bound, d_j ≥ c_j ≥ 0 by `rc_ge_cost_of_no_down_lock`), and for the upper bound
//   `postsolve_nothing_to_repair_up`, `postsolve_optimal_up` (`rc_le_cost_of_no_up_lock`).
//   Without consistent bounds it is false (`postsolve_counterexample`: xl = 1 > xu = 0, no
//   rows, cost 0: the reduced problem is feasible, the original is not). That happens in a
//   pass: the singleton rows run just before this rule and can make a column's bounds
//   cross, and `normalizeBounds` judges the crossing at the start of the next pass, over the
//   active columns only. So the rule judges the bounds of a column before it takes it
//   (`normalizeBounds(j)`, as `emptyColumns()` does) and returns its reason.
// - The sign of the reduced cost needs the dual of a row with both bounds infinite to be 0
//   (`row_sign_free_row`; `rc_by_kind_counterexample` shows it false otherwise). In this
//   package: such a row with two or more active columns is P2's to remove, with the dual 0;
//   with one active column it is a singleton row that tightens nothing, claims nothing and
//   keeps the 0 it starts with; with none it is an empty row (0). With those rules off the
//   row stays in the reduced problem and its dual is the engine's.
//
// The fixing itself does what `forcingRows()` does for a forced column: the value goes into
// every other active row through `substitute(row:coefficient:value:)` (the one place where
// arithmetic changes a row bound, with its rounding accounted there: this file adds no
// arithmetic of its own to a row bound), `c_j·value` goes into `c0`, the column is
// deactivated, `removedValue` is set and one step `.dominatedColumn` is recorded.
//
// A column that improves forever. With c_j ≠ 0 and the bound it would be pushed to infinite
// (c_j > 0, no down-lock, xl_j = −∞; or c_j < 0, no up-lock, xu_j = +∞) the column's own
// direction is a ray of the problem and there is no optimum when a feasible point exists
// (`improves_forever`, `improves_forever_unbounded`, `improves_forever_no_optimum` and the
// `_up` mirrors; a relaxed side cannot have removed a lock of such a column:
// `relax_no_down_lock_of_free_lower`, `relax_no_up_lock_of_free_upper`). The column is
// recorded in `unboundedColumn`, `unboundedDirection` as rule 4 records an empty column
// (the first column recorded wins, whichever rule recorded it) and, unlike rule 4's, it is
// not removed: it stays in the reduced problem, which is then unbounded or infeasible, and
// the engine tells which. The record is not a firing: nothing is counted, no step is
// recorded, `changed` is not set (a pass that only records would otherwise be followed by
// another that records again) and `usedRulesBeyondV01` is not set. The reduced problem is
// in nothing different for the record, so §7.5's second solve has nothing of this rule to
// distrust; and since the reduced problem is unbounded or infeasible whenever the record is
// there, counting it would send every such problem to that second solve. With c_j = 0 the
// rule does not apply (§7.2) and nothing is recorded.
//
// Integer columns (MILP-safe, §7.2). `normalizeBounds(j)` rounds the bounds of an integer
// column inward when `.integerRounding` is among the rules, so the bound taken is whole
// (`set_integral`, `ceil_lower_keeps_mfeasible`, `ceil_optimum_with_lower`). Without that
// rule the column is fixed at its stored bound as it is, like a fixed column and a forced
// one: the bound of the relaxation, which for the integer problem is wrong when it is not
// whole (`fix_at_fractional_l_wrong`).
//
// The step order and the postsolve walk. A `.dominatedColumn` step is recorded after the
// singleton rows of its pass and before its empty rows. Its postsolve writes the value and
// the status of column j and nothing else, and reads nothing: so it commutes with every
// step that does not touch column j. A step recorded later cannot touch j (the column is
// gone). Of the steps recorded earlier only a singleton row of column j does: it is undone
// after this step and then finds the column nonbasic on the bound it took. Where that bound
// is the one the singleton row made, the original problem has no such bound of the column:
// the row's step makes the column basic and its own logical nonbasic, and gives the row the
// column's reduced cost over its coefficient (`singletonClaim`), exactly as for a column of
// the reduced basis and for a forced column (PRE-08.4). Where the bound is the column's own
// the row claims nothing (d_j has the sign of the bound taken) and its logical is basic.
//
// PRE-09.1: the locks of a column, which the rule's test reads.

extension PresolveWorkspace {
    /// The number of active rows that lowering x_j can violate: the rows where column
    /// `column` has a positive entry and the working lower bound `rl` is finite, or a
    /// negative entry and the working upper bound `ru` is finite.
    ///
    /// Counted over the active rows and the working row bounds: a row that was removed locks
    /// nothing, and a side that P2 relaxed to ∓∞ locks nothing (the proof's S10,
    /// `relax_same_feasible`: the relaxed problem has the same feasible points). A stored
    /// entry equal to 0 (and a NaN, which is of neither sign) locks nothing. A column that is
    /// not active is in no row of the working problem and has 0 locks.
    ///
    /// Signs and "finite or not" only; no tolerance (§7.2 gives P4 none).
    /// O(stored entries of the column); no allocation.
    func downLocks(column j: Int) -> Int {
        locks(column: j, down: true)
    }

    /// The number of active rows that raising x_j can violate: a positive entry and a finite
    /// working `ru`, or a negative entry and a finite working `rl`. The mirror of
    /// `downLocks(column:)`, which says what is counted.
    func upLocks(column j: Int) -> Int {
        locks(column: j, down: false)
    }

    /// The count of both lock functions: `down` chooses the side.
    private func locks(column j: Int, down: Bool) -> Int {
        guard columnActive[j] else { return 0 }
        var count = 0
        for entry in entries(ofColumn: j) {
            let i = Int(entry.row)
            guard rowActive[i] else { continue }
            let coefficient = entry.value
            // Moving x_j lowers the row's activity when the entry and the move have opposite
            // signs, and then the row's lower side is the one that can be violated.
            if coefficient > 0 {
                if (down ? rl[i] > -.infinity : ru[i] < .infinity) { count += 1 }
            } else if coefficient < 0 {
                if (down ? ru[i] < .infinity : rl[i] > -.infinity) { count += 1 }
            }
        }
        return count
    }

    /// What P4's test says of one column (`dominance(column:)`).
    enum Dominance: Sendable, Equatable {
        /// The rule does not take the column: a cost of the wrong sign or not a number, a
        /// lock, or no finite bound to take.
        case notDominated
        /// The column is dominated at `value`: its working upper bound when `atUpper`, else its
        /// lower one, or the end that this bound was moved out from (`placed(column:atUpper:)`).
        case bound(value: Double, atUpper: Bool)
        /// The bounds of a column the rule was about to take cross: the reason of
        /// `normalizeBounds`.
        case infeasible(String)
    }

    /// P4's judgement of the active column `column`, the one both forms of the rule read
    /// (`dominatedColumns()` where the column is removed, `dominatedColumnsAsBounds()` where
    /// it is kept). In this order:
    ///
    /// - the test, on signs and on "finite or not" alone: the column may fall when its
    ///   working cost is ≥ 0 and it has no down-lock, and may rise when the cost is ≤ 0 and
    ///   it has no up-lock (`downLocks(column:)`, `upLocks(column:)`: the working row
    ///   bounds). A NaN cost passes neither. A column that may do neither is
    ///   `.notDominated`, and its bounds are not looked at;
    /// - the column's own bounds, before it is taken (`normalizeBounds(column)`; the
    ///   proof's S8: with bounds that cross, a fixed column hides an infeasible problem).
    ///   The singleton rows of the pass can have made them cross. It rounds an integer
    ///   column's bounds first where `.integerRounding` is among the rules; bounds that
    ///   cross by no more than the tolerance become one value; beyond it the answer is
    ///   `.infeasible` with the reason. Where the bounds changed, `changed` is set;
    /// - the bound, the lower-bound case first (a cost of 0 or −0.0 passes both): the lower
    ///   bound when the column may fall and it is finite, else the upper bound when the
    ///   column may rise and it is finite;
    /// - no finite bound to take. With a cost, the bound the column is pushed to is infinite
    ///   and nothing guards it: the column improves forever (`improves_forever_unbounded`,
    ///   `improves_forever_up_unbounded`; on working row bounds
    ///   `relax_improves_forever_unbounded`; for the mixed-integer problem
    ///   `mimproves_forever_unbounded`, `mimproves_forever_up_unbounded` in
    ///   `verification/lean/BoundRulesAsBounds.lean`). It is recorded in `unboundedColumn`,
    ///   `unboundedDirection` like rule 4's empty column, the first one wins whichever rule
    ///   recorded it, and the column stays in the problem. Not a firing: no step, no count,
    ///   no `changed` (nothing changed, and the same column would be found again on every
    ///   pass). Without a cost the rule does not apply. The answer is `.notDominated`. A cost
    ///   that rule P6 has left and that is no more than rounding is no cost
    ///   (`dropRoundedCost(column:)`): it is written as 0 and the column is judged again.
    ///
    /// O(stored entries of the column).
    ///
    /// - Precondition: the column is active.
    mutating func dominance(column j: Int) -> Dominance {
        let cost = c[j]
        // Signs and nothing else. A NaN cost passes neither test.
        let mayFall = cost >= 0 && downLocks(column: j) == 0
        let mayRise = cost <= 0 && upLocks(column: j) == 0
        guard mayFall || mayRise else { return .notDominated }
        let before = (xl[j], xu[j])
        if let reason = normalizeBounds(j) { return .infeasible(reason) }
        if before != (xl[j], xu[j]) { changed = true }
        if mayFall && xl[j].isFinite { return .bound(value: placed(column: j, atUpper: false), atUpper: false) }
        if mayRise && xu[j].isFinite { return .bound(value: placed(column: j, atUpper: true), atUpper: true) }
        let fallsForever = mayFall && cost > 0 && xl[j] == -.infinity
        let risesForever = mayRise && cost < 0 && xu[j] == .infinity
        // A cost that is no more than rounding improves nothing: the column is judged without it.
        if fallsForever || risesForever, dropRoundedCost(column: j) { return dominance(column: j) }
        if (fallsForever || risesForever) && unboundedColumn == nil {
            unboundedColumn = j
            unboundedDirection = fallsForever ? -1 : 1
        }
        return .notDominated
    }

    /// Rule P4 over the active columns (the header of this file has the rule, its proof and
    /// its limits): a column with c_j ≥ 0, no down-lock and a finite lower bound is fixed
    /// there and removed; else one with c_j ≤ 0, no up-lock and a finite upper bound, there.
    /// Returns a reason on failure: the bounds of a column the rule was about to take cross
    /// (`normalizeBounds`).
    ///
    /// An integer column leaves at a whole value only (MPR-01.4, `leavingValue`): at a
    /// bound that is not within `integerSnap` of a whole number the column is not taken
    /// and stays in the problem, no firing (`leave_alone_keeps_opt` in
    /// `verification/lean/BoundRulesAsBounds.lean`; fixing it there loses the optimum,
    /// `fix_at_fractional_l_loses_optimum`); within the snap it leaves at the whole
    /// number. A continuous column, and every column of a linear program, as before.
    ///
    /// - Gate: `rules` holds `.dominatedColumns`. Where columns may be removed (mode `.full`)
    ///   the rule is as said here; where they may not (mode `.boundsOnly`) this function
    ///   calls `dominatedColumnsAsBounds()` and returns what it returns: the column is fixed
    ///   through its bounds and stays, no step is recorded (PRE-22.5).
    ///
    /// One firing is one column removed. O(stored entries of the active columns) per pass.
    mutating func dominatedColumns() -> String? {
        guard removing else { return dominatedColumnsAsBounds() }
        guard rules.contains(.dominatedColumns) else { return nil }
        for j in 0..<lp.n where columnActive[j] {
            let cost = c[j]
            let value: Double
            let atUpper: Bool
            // How far the value lies from the bound it is taken for, as its rows get it.
            let moved: Double
            switch dominance(column: j) {
            case .infeasible(let reason): return reason
            case .notDominated: continue
            case .bound(let bound, let upper):
                // MPR-01.4: an integer column is not taken at a bound that is not whole
                // (`leavingValue`) and stays in the problem, as `dominatedColumnsAsBounds()`
                // leaves it; within the snap it leaves at the whole number.
                guard let leaving = leavingValue(column: j, bound) else { continue }
                value = leaving
                atUpper = upper
                moved = isInteger[j] ? 0 : placedRounding(leaving, column: j, atUpper: upper)
            }
            // As `forcingRows()` removes a forced column: no `setBounds` to the value first.
            // The rows know that the column could stand at its working bound: a row that holds
            // there and not at `value` is a row with that much rounding in its sides.
            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: entry.value, value: value, valueRounding: moved)
            }
            c0 += cost * value
            deactivate(column: j)
            // The primal postsolve: `expandPrimal` gives the column the bound it took.
            removedValue[j] = value
            record(.dominatedColumn(column: j, value: value, atUpper: atUpper), rule: .dominatedColumns)
            changed = true
        }
        return nil
    }
}
