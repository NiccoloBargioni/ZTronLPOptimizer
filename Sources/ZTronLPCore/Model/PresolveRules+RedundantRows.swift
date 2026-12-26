// Rule P2 of specification v0.2 §7.2: redundant rows.
//
// A row whose bounds enclose everything it can take over the working bounds of its columns,
// `L_i ≥ rl − τ` and `U_i ≤ ru + τ`, can never bind: it is removed. A row of which one side
// alone can never bind keeps the other: the redundant side is relaxed to ∓∞ and recorded, so
// that the reduced problem has an inequality where the model has a range or an equation.
//
// Which rows. Those with two or more active columns, the line P1's test draws: a row with one
// active column belongs to the singleton-row rule (which removes it whether it tightens a
// bound or not, with a tolerance in the column's units), a row with none to the empty-row
// rule and check. With `.singletonRows` off a redundant row of one column therefore stays.
//
// Which tolerance. `removalTolerance(row:)`: the feasibility tolerance times the smaller of 1
// and the largest coefficient magnitude of the row over its active columns. Absolute, one
// value for both sides, never grown by the row's bounds, by `rowShift` or by the size of the
// contributions (its doc says why, with the models). Every point within the bounds is then at
// most τ ≤ feasibility outside a removed row or a relaxed side, which both engines accept on
// any row. A row that is short by more is not redundant, however large its bounds are:
// `x + y + z ≥ 1e8 + 7` with z fixed at 1e8 and x, y ≤ 1 is short by 5 and stays; P1 gives no
// verdict on it either (its tolerance does count the 1e8), so the engine judges the row. The
// wide tolerances of P1 (`rowMagnitudeTolerance`, `activityVerdictTolerance`) are P1's only:
// for a rule that removes, wider is the unsafe direction. A side whose activity reads ∓∞ is
// unknown and never redundant; a side whose row bound is infinite asks nothing and always is.
//
// Where. In mode `.full` the row is removed, as this file describes. In mode `.boundsOnly`
// no row is removed: there `redundantRows()` hands over to `redundantRowsAsBounds()`
// (`PresolveRules+MILP.swift`, M2 of §7.3, group PRE-22), which makes the sides that cannot
// bind infinite and keeps the row; it reads the same test, `redundantSides(row:)`.
//
// Postsolve (`Presolve.expandDual`, `expandedBasis`): the removed row gets the dual 0 and a
// basic logical; the primal needs nothing. Neither depends on where the step sits among the
// steps of its pass:
//
// - a singleton-row step computes its column's reduced cost from the duals restored so far.
//   A removed redundant row contributes 0 to it before and after its own step is undone,
//   because that step writes the 0 the vector starts with;
// - an empty-row step and this step write the logical of their own row, and a row is removed
//   once;
// - an empty-column step writes its column's value and status, this step a row's dual and
//   logical. A column whose last row was redundant becomes an empty column later in the pass
//   and goes to the bound its cost prefers: with the dual 0 on the redundant row its reduced
//   cost is its cost less what its singleton rows claim, as for v0.1's empty columns.
//
// A relaxed side needs nothing in the primal and nothing in the duals: the reduced row's dual
// has the sign of the side that was kept, which the original row allows too (an equation
// allows either). The basis needs one thing. The reduced problem has no bound on the relaxed
// side, so a nonbasic logical comes back at the side that was kept; where the original row is
// an equation that status is `.fixed` there, and `reduceBasis` turns `.fixed` back into the
// kept side. A status at the relaxed side (no engine returns one) is handed through: the
// original row has that bound. The step commutes with every other step of its pass: it
// writes the logical's status only when the logical is nonbasic at the kept side of an
// equation, and the one other step that can write that status, the removal of the same row
// later (as a redundant, a singleton or an empty row), is undone first and writes `.basic`,
// `.fixed`, or the kept side (a singleton row tightens no bound through a side that is ∓∞).
//
// P1's reason text takes `lp.ru[i] − ru[i]` for what substitution moved into the bound. A
// relaxed side is infinite, and P1 never tests an infinite side, so the text stays true.
//
// What the redundancy rests on. A removed row stays redundant, and a relaxed side relaxed,
// while the working column bounds only tighten, and that is what the rules up to this one do,
// with two exceptions, both for a gap g ≤ feasibility, an absolute number since 2026-12-14.
// `normalizeBounds` collapses bounds that cross by no more than that
// (`CompiledLP.boundsCross`) to their midpoint, which lies g/2 outside the box this rule
// judged. And a singleton row that asks a column that is not fixed for a value g outside
// its bounds gives the column that value (`singletonRows()`, the pick of HiGHS), which lies
// g outside the box. So after either, a removed row i can be missed by at most
// |a_ij|·g ≤ |a_ij|·feasibility (`other_row_loses_at_most` in
// `verification/lean/SingletonRowAgainstABound.lean`), at a point that already misses
// x_j's own bound, as the model gives it, by as much as g. That is within
// `removalTolerance` only where |a_ij| is small. A singleton row that asks for more than
// that ends the run. (Until 2026-12-14 a singleton row could cross the bounds by
// g ≤ feasibility·(1 + |bound|): `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] was
// removed (L = 0), a singleton row `x ≤ 1e6 − 0.05` then collapsed x to 999999.975, and
// z = 1e6 missed the removed row by 0.025. Now that singleton row makes the problem
// infeasible.)
//
// Mode `.boundsOnly` (the repair of group PRE-22's review, finding 2). There the freed side
// is not left to that bound: P4 reads its locks on the freed row, and a column it fixed
// because the row no longer held it turns |a_ij|·g into a miss of any size
// (`big·x0 + x1 ≤ big + 1`, x0 moved to 1 + 5e-8 by a singleton row, x1 then fixed at 1:
// missed by 0.05). So every side `redundantRowsAsBounds()` frees is remembered
// (`freedSides`) and judged again over the final working bounds of the run, by P2's own
// test with the bound back (`rowsWithAFreedSideThatNoLongerHolds()`); where one fails,
// `Presolve.run` makes the passes again with that row kept
// (`freed_sides_redundant_over_box_same_mfeasible`, `end_check_keeps_opt`; giving the side
// back without the second run is wrong: `restoring_alone_is_not_enough`; all in
// `verification/lean/BoundRulesAsBounds.lean`, section F). What stays: a point that stands
// outside a column bound by the tolerance can miss a freed side by |a_ij|·tolerance
// (`point_within_tolerance_of_box_misses_freed_row`; the review's finding 3, open). Mode
// `.full` is as described above.
//
// Where rules remove columns there is a third way out of the box, and it is answered
// (2026-12-24). Rule P6 takes a column whose bounds its equation implies within the
// tolerance, and the postsolve gives the column what the equation says: up to the tolerance
// outside the bound that a row was removed for. That was |a_ij|·tolerance as well, at a
// vertex of the problem and not by an error of an engine: `1000·x0 + 1000·x2 ≤ 0.5` missed
// by 9.9e-5 in the default LP solve. `impliedFreePromisesHold()` reads every row this rule
// removed, and every side it relaxed (`freedSides`), over where its columns come back, and
// where one does not hold `Presolve.run` makes the passes again without implied free columns
// (`removed_rows_hold` in `verification/lean/RemovedRows.lean`; "The rows that left before the
// column" in `PresolveRules+FreeColumnSingletons.swift`).
//
// What a later rule may build on: L_i and U_i as read now are those of the working bounds as
// they are now (`setBounds` keeps the activity current through a collapse too), and between
// collapses bounds only tighten. What it may not build on: that every point of the final box
// satisfies an earlier removed row, relaxed side or forced fixing within `removalTolerance`;
// after a collapse that holds only up to |a_ij|·g. A rule that loosens a working bound in
// any other way has to say why removed rows stay redundant and relaxed sides stay relaxed.

extension PresolveWorkspace {
    /// Rule P2: every active row with two or more active columns that no point within the
    /// working bounds can violate — `L_i ≥ rl − τ` and `U_i ≤ ru + τ`, τ the absolute
    /// `removalTolerance(row:)` — is removed and recorded as `.redundantRow(row:)`.
    ///
    /// Within the tolerance every engine allows on a row, a row that cannot bind is removed
    /// even if it is slightly violated at the extreme: every point within the bounds then
    /// violates the removed row by at most τ ≤ feasibility. τ is one value for both sides
    /// and does not grow with the row's bounds, with `rowShift` or with the contributions
    /// (never a tolerance of P1): a far side does not decide about a near one, and a row
    /// behind large bounds or substituted values is judged like any other.
    ///
    /// `removalTolerance(row:)` walks the row, so each side is tested with `feasibility`
    /// first, its upper limit: a side that is not redundant within that is not redundant
    /// within τ. The row is walked only when a finite side passes.
    ///
    /// A row of which one finite side alone is redundant loses that side: `rl` or `ru`
    /// becomes ∓∞, `freedSides` keeps the bound it had and the step is
    /// `.relaxedRowSide(row:upper:)`. A row left with no finite
    /// side is redundant on both and is removed, in the same pass when the other side was
    /// infinite already. A row has at most one such step: once a side is infinite, the other
    /// side's redundancy removes the row.
    ///
    /// One firing of `.redundantRows` is one row removed or one side relaxed;
    /// `Statistics.rowsRemoved` counts the removed rows only. The `columnCount` of each of a
    /// removed row's active columns goes down by one, so that the singleton search and the
    /// empty-column rule see the column as it is left. Relaxing a side changes no count and
    /// needs no activity update.
    ///
    /// - Gate: `rules` holds `.redundantRows`. Where rows may be removed (mode `.full`) the
    ///   rule is as said here; where they may not (mode `.boundsOnly`) this function calls
    ///   `redundantRowsAsBounds()` and does nothing else: the row is freed and kept, no step
    ///   is recorded (PRE-22.5).
    ///
    /// O(rows), plus one walk of each row of which a finite side is redundant within
    /// `feasibility` (and one more of each row that is removed).
    mutating func redundantRows() {
        guard removing else { return redundantRowsAsBounds() }
        guard rules.contains(.redundantRows) else { return }
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            let (lowerRedundant, upperRedundant) = redundantSides(row: i)
            guard lowerRedundant && upperRedundant else {
                // One side alone, and only a finite one: an infinite side is relaxed already.
                if lowerRedundant && rl[i] > -.infinity {
                    freedSides.append(FreedSide(row: i, side: .lower, bound: rl[i], entries: rewrittenRow(i)))
                    relax(row: i, side: .lower)
                    record(.relaxedRowSide(row: i, upper: false), rule: .redundantRows)
                    changed = true
                } else if upperRedundant && ru[i] < .infinity {
                    freedSides.append(FreedSide(row: i, side: .upper, bound: ru[i], entries: rewrittenRow(i)))
                    relax(row: i, side: .upper)
                    record(.relaxedRowSide(row: i, upper: true), rule: .redundantRows)
                    changed = true
                }
                continue
            }
            rowActive[i] = false
            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
            record(.redundantRow(row: i), rule: .redundantRows)
            changed = true
        }
    }

    /// P2's judgement of the active row `row`, the one both forms of the rule read
    /// (`redundantRows()` where rows are removed, `redundantRowsAsBounds()` where they are
    /// kept): for each side, whether no point within the working bounds can violate it
    /// within the absolute `removalTolerance(row:)`. A side that is infinite already is
    /// redundant; a side whose activity is not known never is.
    ///
    /// The cheap test first, with `feasibility`, the upper limit of the tolerance: an
    /// infinite side is redundant whatever the tolerance is, so the row is walked for its
    /// own tolerance only when a finite side passes. Reads and changes nothing else; says
    /// nothing about how many active columns the row has (the rule asks about rows with two
    /// or more). O(1), plus one walk of the row when a finite side passes the cheap test.
    ///
    /// - Precondition: the row is active.
    func redundantSides(row i: Int) -> (lower: Bool, upper: Bool) {
        var lowerRedundant = lowerSideIsRedundant(row: i, tolerance: feasibility)
        var upperRedundant = upperSideIsRedundant(row: i, tolerance: feasibility)
        if (lowerRedundant && rl[i] > -.infinity) || (upperRedundant && ru[i] < .infinity) {
            let tolerance = removalTolerance(row: i)
            lowerRedundant = lowerRedundant && lowerSideIsRedundant(row: i, tolerance: tolerance)
            upperRedundant = upperRedundant && upperSideIsRedundant(row: i, tolerance: tolerance)
        }
        return (lowerRedundant, upperRedundant)
    }

    /// Whether the lower side of the active row `row` can never bind: it is `−∞`, or the
    /// minimum activity is known (finite) and at least `rl − tolerance`. `tolerance` is
    /// `removalTolerance(row:)`, or `feasibility` for the cheap test before it.
    func lowerSideIsRedundant(row: Int, tolerance: Double) -> Bool {
        lowerSideIsRedundant(row: row, bound: rl[row], tolerance: tolerance)
    }

    /// The same test with `bound` as the row's lower bound: the working one for P2, the one
    /// a freed side had for the judgement at the end of a run (`freedSidesHold(row:)`).
    func lowerSideIsRedundant(row: Int, bound: Double, tolerance: Double) -> Bool {
        if bound == -.infinity { return true }
        let least = minActivity(row: row)
        return least.isFinite && least >= bound - tolerance
    }

    /// Whether the upper side of the active row `row` can never bind: it is `+∞`, or the
    /// maximum activity is known (finite) and at most `ru + tolerance`. `tolerance` as for
    /// the lower side.
    func upperSideIsRedundant(row: Int, tolerance: Double) -> Bool {
        upperSideIsRedundant(row: row, bound: ru[row], tolerance: tolerance)
    }

    /// The same test with `bound` as the row's upper bound (as for the lower side).
    func upperSideIsRedundant(row: Int, bound: Double, tolerance: Double) -> Bool {
        if bound == .infinity { return true }
        let most = maxActivity(row: row)
        return most.isFinite && most <= bound + tolerance
    }
}
