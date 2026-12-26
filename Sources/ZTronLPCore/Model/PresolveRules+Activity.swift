// Rule P1 of specification v0.2 §7.2: activity bounds.
//
// Not a reduction. For every active row i the workspace holds L_i and U_i, the smallest and
// the largest value the row can take over the working bounds of its active columns, in
// `PresolveWorkspace.activity`. The arithmetic is `RowActivity` (§8.2); the workspace keeps
// the one value current: `setBounds(column:lower:upper:)` is the only place where a working
// column bound changes, and `deactivate(column:)` takes a removed column out. This file holds
// what the rules read from it.
//
// How L_i, U_i compare with the row's bounds: a column that is substituted out moves its
// value into `rl[i]`, `ru[i]` at once (`fixedColumns()` subtracts `a·value` from both;
// `rowShift[i]` only remembers the magnitude that was moved, for tolerances), and leaves the
// activity in the same step. So for an active row, `rl[i] ≤ Σ_{active j} a_ij·x_j ≤ ru[i]` is
// the row as it stands, and L_i, U_i are compared with `rl[i]`, `ru[i]` as stored, without a
// shift.

extension PresolveWorkspace {
    /// L_i: the smallest value the active row `row` can take over the working bounds of its
    /// active columns; `-∞` when a contribution is infinite (or too large to be summed).
    ///
    /// - Precondition: the row is active. A removed row keeps stale numbers in `activity`,
    ///   and every reader skips it.
    func minActivity(row: Int) -> Double {
        precondition(rowActive[row], "the activity of a removed row is not read")
        return activity.minActivity(row)
    }

    /// U_i: the largest value the active row `row` can take over the working bounds of its
    /// active columns; `+∞` when a contribution is infinite (or too large to be summed).
    ///
    /// - Precondition: the row is active, as for `minActivity(row:)`.
    func maxActivity(row: Int) -> Double {
        precondition(rowActive[row], "the activity of a removed row is not read")
        return activity.maxActivity(row)
    }

    /// The bounds that row `row` implies on column `column` (rule M1, §7.3), from the row's
    /// bounds and the activity of the row's other columns: with `a` the coefficient, `L'` and
    /// `U'` the minimum and the maximum activity without the column,
    ///
    ///     a > 0:   x ≤ (ru − L') / a,   x ≥ (rl − U') / a
    ///     a < 0:   x ≥ (ru − L') / a,   x ≤ (rl − U') / a
    ///
    /// An end is `nil` when the row says nothing about it: the row bound it comes from is
    /// infinite, the activity without the column is infinite on that side, or the quotient is
    /// not finite. Both are `nil` when the column has no entry in the row. The values are the
    /// plain quotients: rounding inward for an integer column and the rule that a bound is
    /// replaced only when it improves enough are the caller's (M1).
    ///
    /// `L'` and `U'` are read rounded outward (`RowActivity.minActivityBelow`,
    /// `maxActivityAbove`; PRE-12.1), so that the residual never claims more than the data:
    /// a bound from an outward residual is never inside the bound from the exact one
    /// (`ImpliedFreeColumns.lean`: `outward_upper_pos`, `outward_lower_pos`,
    /// `outward_lower_neg`, `outward_upper_neg`). Where the sums are exact and the residual
    /// is a double (integer data of moderate size) it is the same double as before. The
    /// difference and the quotient are rounded to nearest, each by up to half a unit in the
    /// last place, in either direction: the bound as a double can lie up to one unit in the
    /// last place inside the exact implied bound.
    ///
    /// Looks the coefficient up in the column: O(column length). A rule that walks a row has
    /// the coefficient at hand and calls `impliedBounds(column:row:coefficient:)`.
    ///
    /// - Precondition: the row and the column are active.
    func impliedBounds(column: Int, row: Int) -> (lower: Double?, upper: Double?) {
        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return impliedBounds(column: column, row: row, coefficient: entry.value)
        }
        return (nil, nil)
    }

    /// `impliedBounds(column:row:)` for a caller that has the coefficient. O(1).
    ///
    /// - Precondition: the row and the column are active, and `coefficient` is the entry of
    ///   the column in the row as the matrix stores it. A removed column has left the
    ///   activity and its bounds are not the ones the activity holds.
    func impliedBounds(column: Int, row: Int, coefficient: Double) -> (lower: Double?, upper: Double?) {
        precondition(rowActive[row], "the activity of a removed row is not read")
        precondition(columnActive[column], "a removed column has no implied bounds")
        if coefficient == 0 { return (nil, nil) }
        // The row's two sides, each a bound on `coefficient · x`:
        //     coefficient · x ≤ ru − L'      and      coefficient · x ≥ rl − U'.
        var fromUpperSide: Double?
        var fromLowerSide: Double?
        if ru[row] < .infinity {
            let rest = activity.minActivityBelow(row, withoutEntry: coefficient, lower: xl[column], upper: xu[column])
            let bound = (ru[row] - rest) / coefficient
            if rest.isFinite && bound.isFinite { fromUpperSide = bound }
        }
        if rl[row] > -.infinity {
            let rest = activity.maxActivityAbove(row, withoutEntry: coefficient, lower: xl[column], upper: xu[column])
            let bound = (rl[row] - rest) / coefficient
            if rest.isFinite && bound.isFinite { fromLowerSide = bound }
        }
        // Dividing by a negative coefficient turns the inequality round.
        return coefficient > 0 ? (fromLowerSide, fromUpperSide) : (fromUpperSide, fromLowerSide)
    }

    // MARK: - Implied free columns (PRE-12.1)

    /// Whether the bounds of column `column` are implied by row `row` ("implied free", rule
    /// P6 of §7.2 as PRE-12 extends it): each finite working bound of the column lies at or
    /// beyond the bound `impliedBounds(column:row:)` gives for that end, within τ,
    ///
    ///     xl > −∞:   xl − τ ≤ implied lower          xu < +∞:   implied upper ≤ xu + τ,
    ///
    /// and an end the row does not bound (`nil` there) makes it false when the column has a
    /// finite bound at that end. Every value the row leaves the column, over the working
    /// bounds of the row's other columns, is then within τ of the column's own bounds: for
    /// an equation the value the postsolve of P6 gives the column, `(b − Σ a_ik·x_k) / a`,
    /// lies in `[xl − τ, xu + τ]` at every point of the box of the other columns
    /// (`ImpliedFreeColumns.lean`: `expanded_within_bounds_of_box_pos`,
    /// `expanded_within_bounds_of_box_neg`, with the residual range read outward,
    /// `minAct_le_residual`, `residual_le_maxAct`; a row bounds its column by
    /// `implied_upper_pos` and its three siblings).
    ///
    /// - **τ compares two values of the column and is in the column's units:**
    ///   `impliedFreeTolerance(coefficient:)`, the feasibility tolerance over the larger of 1
    ///   and `|a|`. It is the smaller of the two tolerances §7.2 gives that apply here: P2's
    ///   τ of the row (`removalTolerance(row:)`, an activity of the row) carried into the
    ///   column's units by the entry, τ_row / |a|, and the feasibility tolerance itself, what
    ///   an engine allows a column outside its bound. So the value the postsolve gives the
    ///   column lies outside a bound by at most `feasibility / max(1, |a|)` in exact
    ///   arithmetic, which is at most the feasibility tolerance as a value of the column
    ///   and, times `|a|`, at most P2's τ as an activity of the row.
    /// - A column with both bounds infinite is implied free whatever the row says (also by a
    ///   row it has no entry in).
    /// - A NaN anywhere answers false: a bound of the column, the entry, a bound of the row.
    ///   A NaN bound of another column is counted by the activity, which leaves that side
    ///   of the row unknown.
    /// - Bounds that cross (`xl > xu`) are implied by nothing, however close: such a column
    ///   is the bound check's (`normalizeBounds`), and stays for it.
    /// - The implied bounds are those of `impliedBounds`, with the residuals rounded
    ///   outward. Where the sums are not exact that refuses a column whose bound is the
    ///   implied bound to the last place; τ is many orders above that rounding unless the
    ///   bound is of the order of 1e8 or more.
    ///
    /// Looks the coefficient up in the column: O(column length).
    ///
    /// - Precondition: the row and the column are active (as for `impliedBounds`), unless
    ///   the column has both bounds infinite.
    func isImpliedFree(column: Int, row: Int) -> Bool {
        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return isImpliedFree(column: column, row: row, coefficient: entry.value)
        }
        // No entry: the row says nothing about the column.
        return xl[column] == -.infinity && xu[column] == .infinity
    }

    /// `isImpliedFree(column:row:)` for a caller that has the coefficient. O(1).
    ///
    /// - Precondition: as for `impliedBounds(column:row:coefficient:)`, unless the column has
    ///   both bounds infinite.
    func isImpliedFree(column: Int, row: Int, coefficient: Double) -> Bool {
        let lower = xl[column]
        let upper = xu[column]
        if lower.isNaN || upper.isNaN || coefficient.isNaN || rl[row].isNaN || ru[row].isNaN { return false }
        if lower == -.infinity && upper == .infinity { return true }
        // Crossed bounds are the bound check's.
        guard lower <= upper else { return false }
        let implied = impliedBounds(column: column, row: row, coefficient: coefficient)
        let tolerance = impliedFreeTolerance(coefficient: coefficient)
        if lower > -.infinity {
            guard let impliedLower = implied.lower, lower - tolerance <= impliedLower else { return false }
        }
        if upper < .infinity {
            guard let impliedUpper = implied.upper, impliedUpper <= upper + tolerance else { return false }
        }
        return true
    }

    /// τ of `isImpliedFree`, in the units of the column: the feasibility tolerance over the
    /// larger of 1 and `|coefficient|`. That is `min(feasibility, removalTolerance(row) / |a|)`
    /// for every row the column has the entry `a` in (a row that stands for a larger one
    /// aside; this rule's row is closed by the column, not missed): `removalTolerance` is the
    /// feasibility tolerance times `min(1, largest |a_ik|)`, and the largest is at least `|a|`, so for
    /// `|a| ≥ 1` the quotient is `feasibility / |a|` and for `|a| < 1` it is at least
    /// `feasibility`. No walk of the row.
    func impliedFreeTolerance(coefficient: Double) -> Double {
        feasibility / Swift.max(1.0, Swift.abs(coefficient))
    }

    // MARK: - P1's test

    /// Whether P1's infeasibility test runs: only when `rules` holds a member outside
    /// `Rules.v01`. Under `.v01` the presolve stays v0.1's on infeasible problems too: it
    /// hands them on as a reduced problem, and the mapping of a ray of that problem back to
    /// the original one relies on it. `Rules.probing` is not counted: it is no rule of the
    /// pass, in modes `.boundsOnly` and `.full` the bit does nothing, and in mode
    /// `.reduceMILP` a run with it whose probing concludes nothing is the run without it
    /// (PRB-01.6).
    var activityTestRuns: Bool { !Presolve.Options.Rules.v01.isSuperset(of: rules.subtracting(.probing)) }

    // MARK: - The two tolerances

    /// τ of the rules that *remove or fix* (P2 redundant rows, P3 forcing rows, and every later
    /// rule that removes a row or fixes a column because of the row's activity bounds): the
    /// feasibility tolerance times the smaller of 1 and the largest coefficient magnitude
    /// `|a_ij|` of the row over its active columns (v0.2 §7.2, P2).
    ///
    /// A rule that removes a row within τ leaves every point of the box at most τ outside the
    /// row, and no solve looks at the row again. So τ must be something every engine accepts
    /// on that row, whatever the row looks like:
    ///
    /// - **Absolute, and one value for both sides.** A τ that grows with the row's bounds
    ///   lets the far side decide about the near one: in `1 ≤ x + y ≤ 1e9` with x, y in
    ///   [0, 1], a τ of 1e-7·1e9 calls the lower side redundant (0 ≥ 1 − 100), the row goes
    ///   and `min x + y` comes out as 0 instead of 1; in `−1e9 ≤ x + y ≤ 50` with x, y in
    ///   [0, 100] it would call the row forcing. Nor may it grow with one side's own bound:
    ///   `x + y ≥ 1000.00005` with x, y in [500, 600] is short by 5e-5 everywhere, and an
    ///   interior point, whose test of a row is the feasibility tolerance plus the rounding
    ///   of the row's own evaluation, rejects the point a presolve without the row hands it.
    /// - **Inside what both engines accept on a row:** `1e-7·max(1, Σ|a·x|)` for the simplex,
    ///   `1e-7` plus rounding for the interior point. The feasibility tolerance is the
    ///   smaller of the two, so τ never exceeds it.
    /// - **The factor `min(1, max|a|)`.** An engine scales a row of small coefficients up
    ///   before it solves: `1e-8·x + 1e-8·y ≥ 1e-8` with x, y in [0, 1] means x + y ≥ 1 and
    ///   must stay. With a flat 1e-7 it would go (0 ≥ 1e-8 − 1e-7). The factor is never above
    ///   1: large coefficients do not widen τ.
    /// - **A row that stands for others.** Where rule P7 merged a row into this one that is
    ///   |λ| > 1 times as large, that row is missed by |λ| times what this one is missed by,
    ///   and nothing looks at it again: 1/|λ| takes the place of the 1. `x + y ≤ 1.999999901`
    ///   with x, y ≤ 1, a row that stands for `1000x + 1000y ≤ 1999.999901`, is short by
    ///   9.9e-8 and the other one by 9.9e-5
    ///   (`the_kept_rows_tolerance_is_not_enough` in `verification/lean/RemovedRows.lean`).
    ///
    /// No bound magnitude, no `rowShift`, no size of the contributions: those belong to the
    /// verdict of P1 (`activityVerdictTolerance(row:atMinimum:)`), where wider is the safe
    /// direction. Here wider is the unsafe one. Do not merge the two, and do not use
    /// `rowMagnitudeTolerance(row:)` for a rule that removes or fixes.
    ///
    /// Walks the row: O(row length). The value is at most `feasibility`, so a rule tests
    /// with `feasibility` first (a side that is not redundant within it is not redundant
    /// within anything smaller) and asks for this only where that test passes.
    ///
    /// - Precondition: the row is active.
    func removalTolerance(row: Int) -> Double {
        removalTolerance(row: row, largest: largestMagnitude(row: row))
    }

    /// The largest coefficient magnitude of the row over its active columns; 0 for a row that
    /// has none. O(row length).
    ///
    /// - Precondition: the row is active.
    func largestMagnitude(row: Int) -> Double {
        precondition(rowActive[row], "a removed row has no tolerance")
        var largest = 0.0
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            largest = Swift.max(largest, Swift.abs(entry.value))
        }
        return largest
    }

    /// `removalTolerance(row:)` for a caller that has the largest coefficient magnitude, also
    /// of a row that has left. O(1).
    func removalTolerance(row: Int, largest: Double) -> Double {
        feasibility * Swift.min(1.0 / (largestMultiple[row] ?? 1), largest)
    }

    /// The cheap first tolerance of P1's verdict, and nothing else: the feasibility tolerance
    /// times the largest of 1 and the finite magnitudes of the row's bounds, as the model
    /// gives them (`lp.rl`, `lp.ru`) and as the workspace stores them after substitution
    /// (`rl`, `ru`). O(1).
    ///
    /// Only P1 uses it: as the test that decides whether `activityInfeasibility()` walks the
    /// row, and as the first term of `activityVerdictTolerance(row:atMinimum:)`. It takes the
    /// largest magnitude over both sides of the row, which is right for a verdict (wider is
    /// the safe direction there) and wrong for a rule that removes or fixes: those use
    /// `removalTolerance(row:)`.
    ///
    /// `rowShift[row]` is not in it (two substituted columns that cancel, `+1e8` and `−1e8`
    /// in a row whose bound is 7, leave the bound at 7); the verdict's tolerance adds it.
    func rowMagnitudeTolerance(row: Int) -> Double {
        var magnitude = 1.0
        if lp.rl[row].isFinite { magnitude = Swift.max(magnitude, Swift.abs(lp.rl[row])) }
        if lp.ru[row].isFinite { magnitude = Swift.max(magnitude, Swift.abs(lp.ru[row])) }
        if rl[row].isFinite { magnitude = Swift.max(magnitude, Swift.abs(rl[row])) }
        if ru[row].isFinite { magnitude = Swift.max(magnitude, Swift.abs(ru[row])) }
        return feasibility * magnitude
    }

    /// τ of P1's *verdict* on one side of row `row` (`atMinimum`: the test `L_i > ru + τ`;
    /// otherwise `U_i < rl − τ`): the largest of `rowMagnitudeTolerance(row:)`, the feasibility
    /// tolerance times `shift(row:side:)` of the side the test reads (`ru` for the minimum,
    /// `rl` for the maximum: the magnitude that substituted columns moved into the row's
    /// bounds, whose rounding is in the bounds even where the values cancel, and what a
    /// widening moved into that side alone), and the
    /// feasibility tolerance times the sum of the magnitudes `|a_ij·bound_j|` of the summed
    /// contributions of the active columns to that side (the bound that attains L_i or U_i).
    ///
    /// L_i and U_i are exact sums of exact products, but the working bounds carry rounding: a
    /// singleton row's quotient, the midpoint of bounds crossed by noise. A large coefficient
    /// brings that rounding into a row with small bounds (`1e11·fl(1/10) − 1e10` is 5.6e-7,
    /// not 0), and a verdict of infeasibility is final: no solve follows it. So the verdict
    /// asks for a violation that is large against what was summed. Wider is the safe
    /// direction here and the unsafe one for a rule that removes or fixes: P2 and P3 use
    /// `removalTolerance(row:)`. Do not merge the two.
    ///
    /// Walks the row: O(row length). `activityInfeasibility()` calls it only for a row that
    /// the cheap test with `rowMagnitudeTolerance(row:)` has tripped.
    func activityVerdictTolerance(row: Int, atMinimum: Bool) -> Double {
        var contributions = 0.0
        for entry in entries(ofRow: row) {
            let j = Int(entry.column)
            guard columnActive[j] else { continue }
            let a = entry.value
            // As in `RowActivity`: a > 0 meets the lower bound in the minimum and the upper
            // bound in the maximum, any other coefficient the other way round; and a
            // contribution is summed when its magnitude is at most `largestSummedContribution`
            // (false for an infinite or NaN product, which is counted there and left out here).
            let magnitude = Swift.abs(a * ((a > 0) == atMinimum ? xl[j] : xu[j]))
            if magnitude <= RowActivity.largestSummedContribution { contributions += magnitude }
        }
        let moved = shift(row: row, side: atMinimum ? .upper : .lower)
        return Swift.max(rowMagnitudeTolerance(row: row), feasibility * moved, feasibility * contributions)
    }

    /// P1's test: the first active row with at least two active columns that no point within
    /// the working bounds can satisfy, `L_i > ru + τ` or `U_i < rl − τ` with τ the verdict's
    /// tolerance (`activityVerdictTolerance(row:atMinimum:)`), as the reason of an infeasible
    /// result that names the row; `nil` when there is none.
    ///
    /// - Gate: `nil` unless `activityTestRuns`, that is unless `rules` holds a member outside
    ///   `.v01`. The test is not a member of `Presolve.Options.Rules` itself, records nothing
    ///   and does not set `usedRulesBeyondV01`: it only ends the run.
    /// - Rows: a row with one active column belongs to the singleton-row rule and the bound
    ///   normalization, whose noise tolerance is in the column's units; a row with none to the
    ///   empty-row check. Neither is judged here.
    /// - A side that reads `∓∞` (an infinite contribution, or one too large to be summed) is
    ///   unknown and proves nothing.
    ///
    /// - The reason is in the model's terms: the row's bound as the model gives it and the
    ///   activity bound with the values of the substituted columns put back (the workspace's
    ///   `ru`, `rl` are the model's less those values, so the difference is what was moved).
    ///   A later rule that changes a row bound in another way has to keep this true or
    ///   change the text.
    ///
    /// Reads the activity and changes nothing. O(rows), plus one walk of each row that the
    /// cheap test with `rowMagnitudeTolerance(row:)` trips.
    func activityInfeasibility() -> String? {
        guard activityTestRuns else { return nil }
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            switch activityViolation(row: i) {
            case .aboveUpper?:
                let least = minActivity(row: i)
                let moved = ru[i].isFinite ? lp.ru[i] - ru[i] : 0
                return "row \(lp.names.row(i)) cannot hold: its activity is at least \(least + moved), above its upper bound \(lp.ru[i])"
            case .belowLower?:
                let most = maxActivity(row: i)
                let moved = rl[i].isFinite ? lp.rl[i] - rl[i] : 0
                return "row \(lp.names.row(i)) cannot hold: its activity is at most \(most + moved), below its lower bound \(lp.rl[i])"
            case nil:
                continue
            }
        }
        return nil
    }

    /// The side on which P1's verdict says a row cannot hold.
    enum ActivityViolation: Sendable, Equatable {
        /// `L_i > ru + τ`: the least the row can take is above its upper bound.
        case aboveUpper
        /// `U_i < rl − τ`: the most the row can take is below its lower bound.
        case belowLower
    }

    /// P1's verdict on the one active row `row`: the side on which no point within the working
    /// bounds can satisfy it, the upper side tested first, or `nil` when the verdict lets the
    /// row through. τ is the verdict's (`activityVerdictTolerance(row:atMinimum:)`), behind the
    /// cheap test with `rowMagnitudeTolerance(row:)`; a side that reads `∓∞` proves nothing.
    ///
    /// The per-row form of `activityInfeasibility()`, which is this over the rows with two or
    /// more active columns behind its gate. No gate and no count here: the caller says which
    /// rows it asks about (P3 asks before it calls a row forcing).
    ///
    /// O(1), plus one walk of the row for each side the cheap test trips.
    ///
    /// - Precondition: the row is active.
    func activityViolation(row i: Int) -> ActivityViolation? {
        let tolerance = rowMagnitudeTolerance(row: i)
        let least = minActivity(row: i)
        let most = maxActivity(row: i)
        if least.isFinite && least > ru[i] + tolerance
            && least > ru[i] + activityVerdictTolerance(row: i, atMinimum: true) {
            return .aboveUpper
        }
        if most.isFinite && most < rl[i] - tolerance
            && most < rl[i] - activityVerdictTolerance(row: i, atMinimum: false) {
            return .belowLower
        }
        return nil
    }
}
