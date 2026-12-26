// Rule M1 of specification v0.2 §7.3 (group PRE-21): bound tightening by activity.
//
// A rule of mode `.boundsOnly`, the mode branch and bound uses (every row and column stays,
// no step is recorded and the postsolve is the identity), and since MPR-01.3 of mode
// `.reduceMILP`, where rows and columns are removed around it: M1 records no step there
// either, so the primal postsolve needs nothing from it, and the duals and the basis of the
// reduced problem are not those of the model (`Presolve.hasDualPostsolve`; §13.17 item 58
// (f)). It stays out of mode `.full`. From row i and column j, with the
// entry a and the activity of the row's other columns, `impliedBounds(column:row:)` gives the
// two bounds the row implies on the column; this file holds what M1 does with them:
// `tighten(row:column:coefficient:)` on one entry, `boundTightening()` over the problem.
//
// The second section of the file is M2 of §7.3 (group PRE-22): the rules P2, P3 and P4 as
// bound changes, which the pass of mode `.boundsOnly` runs after M1 (PRE-22.5).

extension PresolveWorkspace {
    /// The snap of M1's inward rounding of an integer column's implied bound `value`: upper
    /// `floor(v + snap)`, lower `ceil(v − snap)` (§7.3). The largest of three terms:
    ///
    /// - the feasibility tolerance of the run, the pick of HiGHS (`floor(value + feastol)`
    ///   in its presolve and in its search): an integer point that lies within the tolerance
    ///   of the implied bound, which the search admits, is kept
    ///   (`verification/lean/BoundTightening.lean`: `snap_keeps_point_within_tolerance`);
    /// - `integerSnap(value)`, the relative term of rule 6 (1e-9 of the value, at most the
    ///   integrality tolerance);
    /// - two units in the last place of the value, which is more than the rounding of the
    ///   difference and of the quotient the value was computed with where the activity of
    ///   the row's other columns is exact: an integer point at the exact bound is kept at
    ///   any magnitude (`snap_keeps_exact_point_under_rounding`).
    ///
    /// The terms do not add up: a point within the tolerance of a bound that is also off by
    /// its rounding can be cut off (`snap_fails_when_tolerance_and_error_add_up`). The
    /// tolerance is read in the column's units, as HiGHS reads it: behind a coefficient
    /// below 1 in magnitude a point that misses the row by less than the tolerance in the
    /// row's units can lie more than the snap above the implied bound, and is cut off
    /// (specification §13.17 item 42; HiGHS answers such a model otherwise with its presolve
    /// than without). The rounded bound admits no point more than the snap beyond the value
    /// (`floor_round_at_most_snap_above`, `ceil_round_at_most_snap_below`). O(1).
    ///
    /// - Precondition: `value` is finite.
    func boundTighteningSnap(_ value: Double) -> Double {
        Swift.max(feasibility, integerSnap(value), 2 * value.ulp)
    }

    /// M1's improvement threshold, as a fraction of max(1, range) of the column's working
    /// bounds: a bound is replaced only when it improves by more than this, or becomes
    /// finite (§7.3).
    static let boundTighteningImprovement = CoreConstants.boundTighteningImprovement

    /// Rule M1 on one entry: `tighten(row:column:coefficient:)` with the coefficient looked
    /// up in the column, as `impliedBounds(column:row:)` does. 0 when the column has no entry
    /// in the row. O(column length).
    ///
    /// - Precondition: the row and the column are active.
    @discardableResult
    mutating func tighten(row: Int, column: Int) -> Int {
        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return tighten(row: row, column: column, coefficient: entry.value)
        }
        return 0
    }

    /// Rule M1 (§7.3) on the entry `coefficient` of column `column` in row `row`: replaces
    /// the column's working bounds by the bounds the row implies, and returns how many of
    /// the two it replaced (0, 1 or 2). With a the entry, L_i and U_i the row's activity
    /// bounds:
    ///
    ///     a > 0:   x ≤ (ru − (L_i − a·xl)) / a,   x ≥ (rl − (U_i − a·xu)) / a
    ///     a < 0:   x ≥ (ru − (L_i − a·xu)) / a,   x ≤ (rl − (U_i − a·xl)) / a
    ///
    /// Every point of the row within the working bounds of its other columns satisfies them
    /// (`verification/lean/ImpliedFreeColumns.lean`: `implied_upper_pos`,
    /// `implied_lower_pos`, `implied_lower_neg`, `implied_upper_neg`).
    ///
    /// - Gate: 0, and nothing changes, unless `rules` holds `.boundTightening`.
    /// - The two values are those of `impliedBounds(column:row:coefficient:)`, from one
    ///   call: the row's activity as it stands before either end is written. An end the row
    ///   says nothing about (`nil` there: an infinite row bound, an infinite activity of the
    ///   other columns, a quotient that is not finite) is left alone, so a bound is written
    ///   only when the activities involved are finite.
    /// - An integer column rounds inward, with M1's own snap (`boundTighteningSnap(_:)` of
    ///   the value: the run's feasibility tolerance, or more for a large value): the upper
    ///   value `v` becomes `floor(v + snap)`, the lower one `ceil(v − snap)`. Not gated by
    ///   `.integerRounding`, which is rule 6. The rounding keeps every integer point of the
    ///   column where the computed `v` is within the snap of the exact implied bound
    ///   (`verification/lean/BoundTightening.lean`: `floor_round_valid`,
    ///   `ceil_round_valid`), and not beyond (`floor_round_invalid_beyond_eps`,
    ///   `ceil_round_invalid_beyond_eps`). A value just below an integer by rounding stays
    ///   that integer (`tolerance_keeps_one_unit_more`: 3 − 1e-12 stays 3). Until the repair
    ///   of 2026-12-20 the snap was an absolute 1e-9 (row PRE-21.2 as written): tighter than
    ///   the tolerance the search admits points at, and smaller than the rounding of `v`
    ///   from about 1e7 on.
    /// - An end is replaced only when it becomes finite or improves by more than
    ///   `boundTighteningImprovement · max(1, range)`, to keep the passes finite: the upper
    ///   bound when `xu` is `+∞` or `xu − new > threshold`, the lower bound when `xl` is
    ///   `−∞` or `new − xl > threshold`. `range` is `xu − xl` of the working bounds as they
    ///   stand when this is called, one range for both ends; for an integer column the
    ///   rounded value is the one judged. A column whose range starts at r₀ is replaced at
    ///   most N times with N·θ ≤ r₀ + τ, θ the fraction and τ what its bounds may cross by
    ///   (`BoundTightening.lean`: `relative_replacements_bounded_le`).
    /// - **Read literally, a column with exactly one infinite end keeps its finite end:**
    ///   its range is `+∞`, so is the threshold, and no finite improvement is more than it.
    ///   Only the infinite end can become finite; once it has, the range is finite and a
    ///   later call judges the other end against it. (A fixed improvement is never enough
    ///   over a range that is large enough: `large_range_defeats_threshold`.)
    /// - **A crossing within the tolerance takes the row's value.** Where one end was
    ///   replaced and it lies beyond the column's other end by no more than the feasibility
    ///   tolerance (`CompiledLP.boundsCross`, the test of `normalizeBounds`), a continuous
    ///   column is fixed at the replaced end, the value the row asks for: there the row holds
    ///   with the other columns at their bounds, and the column's own bound is missed by no
    ///   more than the tolerance (`BoundTightening.lean`, section 9: `row_holds_at_row_value`,
    ///   `row_value_within_bound_tolerance`). It is what the singleton-row rule does for a
    ///   row of one column since 2026-12-14. The midpoint, which `normalizeBounds` takes for
    ///   crossed bounds, misses the row by half the crossing times the entry
    ///   (`midpoint_misses_row_by_half`), and the column's own bound, which HiGHS's search
    ///   keeps, by all of it (`own_bound_misses_row_by_all`): behind an entry of 1000 either
    ///   is more than the search admits, and the default search gave up on such a model
    ///   (review of the group, finding 1; repaired 2026-12-20). The model as given has no
    ///   exact point there (`crossing_no_exact_point`). Where both ends were replaced and
    ///   cross each other, and for an integer column, the bounds are written as they are
    ///   and judged by the caller.
    /// - One call of `setBounds(column:lower:upper:)` with both ends, the one writer of a
    ///   working bound, which keeps the row activities current.
    /// - Counts nothing, does not set `changed`, and does not judge bounds that cross (a new
    ///   lower bound above the upper one is written as it is): all three are the caller's.
    ///
    /// O(column length) when a bound is replaced, O(1) otherwise.
    ///
    /// - Precondition: as for `impliedBounds(column:row:coefficient:)`: the row and the
    ///   column are active and `coefficient` is the entry as the matrix stores it.
    @discardableResult
    mutating func tighten(row: Int, column: Int, coefficient: Double) -> Int {
        guard rules.contains(.boundTightening) else { return 0 }
        var implied = impliedBounds(column: column, row: row, coefficient: coefficient)
        if isInteger[column] {
            implied.upper = implied.upper.map { ($0 + boundTighteningSnap($0)).rounded(.down) }
            implied.lower = implied.lower.map { ($0 - boundTighteningSnap($0)).rounded(.up) }
        }
        var lower = xl[column]
        var upper = xu[column]
        // One range for both ends, of the bounds as they stand. `+∞` when an end is infinite.
        let threshold = Self.boundTighteningImprovement * Swift.max(1, upper - lower)
        var replaced = 0
        var upperReplaced = false
        var lowerReplaced = false
        if let value = implied.upper, xu[column] == .infinity || xu[column] - value > threshold {
            upper = value
            upperReplaced = true
            replaced += 1
        }
        if let value = implied.lower, xl[column] == -.infinity || value - xl[column] > threshold {
            lower = value
            lowerReplaced = true
            replaced += 1
        }
        guard replaced > 0 else { return 0 }
        // A crossing within the tolerance: the column takes the row's value.
        if lower > upper, upperReplaced != lowerReplaced, !isInteger[column],
            !CompiledLP.boundsCross(lower: lower, upper: upper, tolerance: feasibility)
        {
            if lowerReplaced { upper = lower } else { lower = upper }
        }
        setBounds(column: column, lower: lower, upper: upper)
        return replaced
    }

    /// Rule M1 (§7.3) over the problem, once: every active row in index order, and each
    /// active column of the row in the row's stored order, through
    /// `tighten(row:column:coefficient:)`. Returns the reason when the run is infeasible,
    /// `nil` otherwise.
    ///
    /// - Gate: `nil`, and nothing changes, unless `rules` holds `.boundTightening` and the
    ///   run keeps its rows and columns (`removing` is false: mode `.boundsOnly`) or is one
    ///   of mode `.reduceMILP` (`tightensWhereItRemoves`, MPR-01.3: on every problem, a
    ///   linear program too). In mode `.full` the rule does nothing: rows, duals and bases
    ///   are postsolved there, and a tightened bound has no postsolve step. Mode
    ///   `.reduceMILP` owes a primal postsolve only, and a tightened bound needs no step for
    ///   that: it is a bound of the reduced problem. There the rows and columns that have
    ///   left are skipped (`rowActive`, `columnActive`), and the activity a bound is taken
    ///   from is the one the removing rules keep, over the active columns against `rl`, `ru`
    ///   as they stand (`deactivate(column:)`).
    /// - A row of one active column is left to the singleton-row rule where `rules` holds
    ///   `.singletonRows` (it runs later in the same pass): that rule judges a row against
    ///   the bounds of its column in its own way (the pick of 2026-12-14, as HiGHS: within
    ///   the tolerance the column takes the row's value), and M1 taking the row first wrote
    ///   the crossing, had it collapsed to the midpoint and made the row miss it
    ///   (specification §13.17 item 42 (3); repaired 2026-12-20). Without that rule M1 takes
    ///   the row, since nothing else reads it.
    /// - One firing is one entry at which at least one bound of the column was replaced:
    ///   `record(nil, rule: .boundTightening, boundsTightened:)` with the number of bounds
    ///   replaced there (1 or 2), no step, and `changed` is set, so another pass follows. The
    ///   threshold of `tighten` keeps the passes finite (`BoundTightening.lean`:
    ///   `relative_replacements_bounded_le`); `maxPasses` ends them in any case.
    /// - A bound written here is read by the entries that follow in the same pass: the
    ///   activity is current after every `setBounds`.
    /// - Bounds that cross (`xl > xu`) are judged at once by `normalizeBounds(_:)`, the
    ///   package's one judge: beyond the feasibility tolerance, and for any crossing of an
    ///   integer column's rounded bounds, the run is infeasible with that function's reason
    ///   (no point lies between crossed bounds: `crossed_no_point`,
    ///   `floor_below_lower_no_integer_point`); a continuous column within the tolerance
    ///   takes the midpoint, as that function documents. Since the repair of 2026-12-20 only
    ///   a crossing of two ends that the same call replaced reaches that judge inside the
    ///   tolerance: where one end was replaced, `tighten` has fixed the column at the row's
    ///   value and nothing crosses.
    ///
    /// - The above is the reading `.column` of `Presolve.Options.boundTighteningTolerance`,
    ///   the default. In the reading `.row` the pass is
    ///   `boundTighteningByTheRowsAllowance()`, in mode `.boundsOnly` only: in a mode that
    ///   removes the reading `.column` is taken whatever the option says, because the
    ///   reading `.row` feeds a propagator over the problem as given, which is wrong once
    ///   P8 has merged two columns (it reads the merged column's bounds as the kept
    ///   column's and adds the removed column's own).
    ///
    /// O(stored entries of the active rows), plus one column walk for each bound replaced.
    mutating func boundTightening() -> String? {
        guard rules.contains(.boundTightening), !removing || tightensWhereItRemoves else { return nil }
        if boundTighteningTolerance == .row, !removing { return boundTighteningByTheRowsAllowance() }
        let aT = lp.aT
        let singletonRowsRun = rules.contains(.singletonRows)
        for i in 0..<lp.m where rowActive[i] {
            if singletonRowsRun && rowCount[i] == 1 { continue }
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
                guard columnActive[j] else { continue }
                let replaced = tighten(row: i, column: j, coefficient: aT.values[p])
                if replaced > 0 {
                    record(nil, rule: .boundTightening, boundsTightened: replaced)
                    changed = true
                }
                if xl[j] > xu[j], let reason = normalizeBounds(j) { return reason }
            }
        }
        return nil
    }


    /// What a propagation of the reading `.row` may cost in one pass, in the propagator's
    /// units of work (stored entries read): this many times the problem's stored entries,
    /// plus a floor for a small problem. Past it the pass takes the bounds found so far,
    /// which are valid, and the next pass goes on from them.
    static let rowsReadingWorkPerEntry = 50
    static let rowsReadingWorkFloor = 10_000

    /// Rule M1 (§7.3) over the problem in the reading `.row` of
    /// `Presolve.Options.boundTighteningTolerance`: the tolerance in the row's units, as the
    /// search's incumbent rule reads it (§9.5). Returns the reason when the run is
    /// infeasible, `nil` otherwise. Called by `boundTightening()`, behind its gate (the rule
    /// named, mode `.boundsOnly`; never in a mode that removes, MPR-01.3).
    ///
    /// The bounds are not computed here: a `LinearPropagator` (§8.2) is made over the
    /// problem as given, with the run's tolerances, given the working bounds of every
    /// column, and propagated. Its promise is the reading: a bound it sets holds at every
    /// point the incumbent rule admits inside the bounds it was given, each row taken with
    /// its allowance (the feasibility tolerance in the row's unit, what the continuous
    /// columns may lie outside their bounds, and the rounding the rule allows on the row's
    /// sum), and it reports `.infeasible` only where that rule admits no point. No
    /// arithmetic of M1's own is added to it. The problem's rows are read as the model gives
    /// them, whatever the run has done with them: in mode `.boundsOnly` every row and column
    /// stays, and a row of the model is valid whether or not a rule has set it aside.
    ///
    /// - An integer column takes the propagator's bounds where they are tighter than its
    ///   working bounds: one call of `setBounds(column:lower:upper:)`, one firing
    ///   (`record(nil, rule: .boundTightening, boundsTightened:)` with the number of ends
    ///   replaced, 1 or 2), and `changed` is set. The propagator's own thresholds decide
    ///   what is worth taking (`LinearPropagator.accepted`); none is added.
    /// - **A continuous column keeps its working bounds.** Its bound with the row's
    ///   allowance lies a little beyond what the row itself allows the column (on
    ///   `3150·x ≤ 6070.4` by 4e-11), and the row stays in the problem: the bound tells
    ///   the engine nothing the row does not, and written, it is a second face next to the
    ///   row's at which the engine may stop, within its own tolerance on the scaled row and
    ///   beyond what the incumbent rule admits. Measured before this was so, 2026-12-20: on
    ///   the review's 300 mixed models the search gave up at the root on 3 (primal nodes)
    ///   and 8 (dual nodes) that it solves without M1 (the failure of §13.17 item 48). The
    ///   propagator still tightens the continuous columns for itself, so an integer
    ///   column's bound has what they give it. An integer column's bound is an integer and
    ///   is not next to anything.
    /// - **A column whose propagated bounds pass each other keeps its working bounds.**
    ///   The propagator has not called the problem infeasible, so they pass each other
    ///   inside what the incumbent rule allows a column, and the admitted points lie outside
    ///   a bound of the column as given; there is no pair of bounds to write that holds them
    ///   and that an engine takes. The search then meets the column as it does without M1
    ///   (the singleton-row rule and the bound normalization judge it as they do without).
    /// - A row of one column is not left out, as it is in the reading `.column`: its bound
    ///   with the row's allowance is no tighter than the one the singleton-row rule takes
    ///   from it afterwards.
    /// - `.infeasible`: the reason names the row the propagator gives, or says that a
    ///   column's bounds cross where it gives none.
    /// - `.limit`: the bounds found so far are valid and are taken; `changed` is set where
    ///   one was, so another pass follows, from those bounds.
    /// - The passes end: a pass that writes nothing does not set `changed`, a pass that
    ///   writes one has tightened a bound by more than the propagator's threshold, and
    ///   `maxPasses` ends them in any case.
    ///
    /// O(stored entries) to make the propagator, plus its work, at most
    /// `rowsReadingWorkPerEntry` times the stored entries plus `rowsReadingWorkFloor`.
    mutating func boundTighteningByTheRowsAllowance() -> String? {
        var propagator = LinearPropagator(lp, tolerances: tolerances)
        for j in 0..<lp.n where columnActive[j] {
            propagator.setBounds(column: j, lower: xl[j], upper: xu[j])
        }
        let limit = Self.rowsReadingWorkPerEntry * lp.a.values.count + Self.rowsReadingWorkFloor
        if case .infeasible(let row) = propagator.propagate(workLimit: limit) {
            guard let row else {
                return "bound tightening: the bounds of a column cross by more than the tolerances allow"
            }
            return "row \(lp.names.row(row)) cannot hold: no point within the tolerances satisfies it over the bounds (bound tightening, the row's reading)"
        }
        for j in 0..<lp.n where columnActive[j] && isInteger[j] {
            let lower = Swift.max(xl[j], propagator.lower[j])
            let upper = Swift.min(xu[j], propagator.upper[j])
            // Bounds that pass each other inside the tolerance: the column stays as it is.
            guard lower <= upper else { continue }
            let replaced = (lower > xl[j] ? 1 : 0) + (upper < xu[j] ? 1 : 0)
            guard replaced > 0 else { continue }
            setBounds(column: j, lower: lower, upper: upper)
            record(nil, rule: .boundTightening, boundsTightened: replaced)
            changed = true
        }
        return nil
    }
}

// MARK: - M2 of §7.3 (group PRE-22): rules P2, P3 and P4 as bound changes

//
// In mode `.boundsOnly` every row and every column stays, no step is recorded and the primal
// postsolve is the identity. The three rules therefore change bounds and remove nothing: a
// redundant row has its bounds set to ±∞ and stays, a forcing row fixes its columns through
// their bounds and stays, a dominated column is fixed through its bounds. Each form reads the
// judgement of its `.full` form (the same rows or columns, the same tests, the same
// tolerances) from the helper the two share. The proofs, in the mixed-integer setting and in
// exact arithmetic: `verification/lean/BoundRulesAsBounds.lean`; any finite sequence of the
// three, in any order, keeps the optimum (`bound_rules_keep_optimum`).

extension PresolveWorkspace {
    /// Rule P2 as a bound change (M2 of §7.3, row PRE-22.1): every active row with two or
    /// more active columns of which a side can never bind keeps its place and has that side
    /// set to its infinity; a row redundant on both sides ends with the bounds `−∞`, `+∞`.
    ///
    /// - Gate: nothing changes unless `rules` holds `.redundantRows` and the run keeps its
    ///   rows and columns (`removing` is false: mode `.boundsOnly`). In mode `.full` the
    ///   form that removes the row is `redundantRows()`, which is also what the pass calls:
    ///   in mode `.boundsOnly` it hands over to this function (PRE-22.5).
    /// - Every side it frees is remembered in `freedSides` with the bound it had, and
    ///   `Presolve.run` judges it again over the final bounds of the run
    ///   (`rowsWithAFreedSideThatNoLongerHolds()`). A row in `rowsKeptFromFreeing` is left
    ///   alone, and nothing is freed where `freesRedundantRows` is false: the second and the
    ///   third run of `Presolve.run` after such a judgement failed. In a first run the set
    ///   is empty and the flag is set.
    /// - The judgement is `redundantSides(row:)`, the one `redundantRows()` reads: the same
    ///   rows (two or more active columns; a row of one column is the singleton-row rule's),
    ///   the cheap test with `feasibility`, then the absolute `removalTolerance(row:)`. A
    ///   side whose activity is not known is never redundant.
    /// - Each redundant side that is still finite is set to its infinity through
    ///   `relax(row:side:)`, the one place a row side becomes infinite: both sides of a row
    ///   that is redundant on both, the one side of a row that is redundant on one alone.
    /// - One firing is one row of which at least one finite side was set to its infinity:
    ///   `record(nil, rule: .redundantRows)`, no step, no bound counted, and `changed` is
    ///   set, so another pass follows. A row whose redundant sides are infinite already is
    ///   not touched, is no firing and does not set `changed`: the row stays in the problem
    ///   and is met again in every pass, and the passes must end.
    /// - Not touched: `rowActive`, `columnActive`, `rowCount`, `columnCount`, the column
    ///   bounds, the costs, `c0`, `removedValue`, the steps. `Statistics.rowsRemoved` stays
    ///   as it is. The activity needs no update: it does not read the row bounds.
    /// - The proofs (`verification/lean/BoundRulesAsBounds.lean`): a row every point of the
    ///   box satisfies may lose both bounds, and the mixed-integer feasible points and
    ///   optima are the same (`free_row_same_mfeasible`, `free_row_same_moptimal`); one side
    ///   alone likewise (`free_lower_same_mfeasible`, `free_upper_same_mfeasible`); any set
    ///   of redundant sides (`relax_same_mfeasible`, `relax_same_moptimal`); a row redundant
    ///   over a box is redundant over every smaller box, so at every node of the search
    ///   (`redundant_survives_tightening`, `relax_rows_survive_tightening`). Within the
    ///   tolerance a point of the box misses a freed side by at most the tolerance
    ///   (`freed_within_tolerance`, `freed_tolerance_is_reached`). Where it stops: a bound
    ///   that is loosened afterwards (`redundant_lost_when_box_grows`), which in this
    ///   package is the midpoint of bounds that cross within the tolerance and the value a
    ///   singleton row gives a column there (`PresolveRules+RedundantRows.swift` says by
    ///   how much). That is why the freed sides are judged again at the end of the run,
    ///   and why a run of which one fails is made again with the row kept
    ///   (`end_check_keeps_opt`, `restoring_alone_is_not_enough`).
    ///
    /// O(rows), plus one walk of each row of which a finite side is redundant within
    /// `feasibility`.
    mutating func redundantRowsAsBounds() {
        guard !removing, rules.contains(.redundantRows), freesRedundantRows else { return }
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 && !rowsKeptFromFreeing.contains(i) {
            let redundant = redundantSides(row: i)
            var freed = false
            if redundant.lower && rl[i] > -.infinity {
                freedSides.append(FreedSide(row: i, side: .lower, bound: rl[i]))
                relax(row: i, side: .lower)
                freed = true
            }
            if redundant.upper && ru[i] < .infinity {
                freedSides.append(FreedSide(row: i, side: .upper, bound: ru[i]))
                relax(row: i, side: .upper)
                freed = true
            }
            guard freed else { continue }
            record(nil, rule: .redundantRows)
            changed = true
        }
    }

    /// The rows of which `redundantRowsAsBounds()` freed a side in this run that the
    /// working bounds, as they are now, no longer imply. Asked by `Presolve.run` once the
    /// passes of a run of mode `.boundsOnly` have ended; empty when every freed side still
    /// holds, and always in mode `.full` (nothing is remembered there).
    ///
    /// Why it is asked. P2 frees a side that no point of the working box violates, and that
    /// stays true while the box only shrinks (`redundant_survives_tightening`). Two things
    /// move a column out of the box P2 judged, by a gap g ≤ feasibility: the value a
    /// singleton row gives a column, and the midpoint of bounds that cross (M1's, and
    /// `normalizeBounds`'). After either the freed side is no longer implied, and P4 has
    /// read its locks on the freed row meanwhile. A run whose freed sides all hold over its
    /// final box keeps the optimum with the sides given back (`end_check_keeps_opt`,
    /// `freed_sides_redundant_over_box_same_mfeasible` in
    /// `verification/lean/BoundRulesAsBounds.lean`); one of which a side fails is not
    /// mended by giving that side back (`restoring_alone_is_not_enough`: the column P4
    /// fixed then leaves no point), so `Presolve.run` makes the passes again with the row
    /// kept (`rowsKeptFromFreeing`).
    ///
    /// The judgement is P2's (`redundantSides(row:)`), on the row with the bound each freed
    /// side had: the cheap test with `feasibility`, then the absolute
    /// `removalTolerance(row:)`; a side whose activity is not known does not hold. A row
    /// that is freed and stays implied is not refused: it is judged by the test that freed
    /// it.
    ///
    /// O(freed sides), plus one walk of each row with a freed side that passes the cheap
    /// test; allocates the set, and one entry per freed row.
    func rowsWithAFreedSideThatNoLongerHolds() -> Set<Int> {
        guard !freedSides.isEmpty else { return [] }
        // The bounds each freed row had on the sides it lost; a side it kept reads as its
        // infinity, which is redundant whatever the tolerance.
        var had: [Int: (lower: Double, upper: Double)] = [:]
        for freed in freedSides {
            var bounds = had[freed.row] ?? (-.infinity, .infinity)
            switch freed.side {
            case .lower: bounds.lower = freed.bound
            case .upper: bounds.upper = freed.bound
            }
            had[freed.row] = bounds
        }
        var lost = Set<Int>()
        for (i, bounds) in had where rowActive[i] {
            // As `redundantSides(row:)`: the cheap test first, then the row's own tolerance.
            var holds = lowerSideIsRedundant(row: i, bound: bounds.lower, tolerance: feasibility)
                && upperSideIsRedundant(row: i, bound: bounds.upper, tolerance: feasibility)
            if holds {
                let tolerance = removalTolerance(row: i)
                holds = lowerSideIsRedundant(row: i, bound: bounds.lower, tolerance: tolerance)
                    && upperSideIsRedundant(row: i, bound: bounds.upper, tolerance: tolerance)
            }
            if !holds { lost.insert(i) }
        }
        return lost
    }

    /// Rule P3 as a bound change (M2 of §7.3, row PRE-22.2): every active row with two or
    /// more active columns that is forcing (`forcingSide(row:)`) fixes its columns through
    /// their bounds, `xl_j = xu_j` = the forced bound, and stays with its own bounds.
    ///
    /// - Gate: nothing changes unless `rules` holds `.forcingRows` and the run keeps its
    ///   rows and columns (`removing` is false: mode `.boundsOnly`). In mode `.full` the
    ///   form that removes the row and its columns is `forcingRows()`, which is also what the
    ///   pass calls: in mode `.boundsOnly` it hands over to this function (PRE-22.5).
    /// - The judgement is that of `forcingRows()`: the same rows, the same test
    ///   (`forcingSide(row:)`: a distance of rounding size and nothing else, on both
    ///   sides), and the same choice of the bound (`forcedColumns(row:atUpper:)`: forcing at upper a column with
    ///   a positive entry goes to its lower bound and one with a negative entry to its
    ///   upper bound, forcing at lower the other way round). A stored zero forces nothing.
    /// - Rows are judged in index order with the activity as it is then: each fixing goes
    ///   through `setBounds(column:lower:upper:)` with both ends at the forced bound, and a
    ///   row that shares a column with an earlier forcing row is judged with it fixed.
    /// - **A row with an active column whose working bounds cross (`xl_j > xu_j`) is left
    ///   alone**: nothing is fixed, no firing. Such a problem has no point, and the fixing
    ///   would give it one (`forcing_needs_consistent_bounds`: x in [1, 0] under `x ≤ 1`).
    ///   In a pass the crossing is judged before this rule is reached (`normalizeBounds`,
    ///   at the start of the pass and by M1); the guard is for a call outside one.
    /// - **An integer column whose step the row's distance can reach keeps its bounds**
    ///   (`forcingFixes(_:reach:)`: it is fixed only where `|a_ij| > |d| + E`, strictly,
    ///   with `|d| + E` from `forcingReach(row:atMinimum:)`, the number the test of
    ///   `forcingSide(row:)` compares with ρ). The other columns of the row are fixed as
    ///   before, each for itself; a row at which nothing is replaced is no firing. With
    ///   d = 0 and E = 0 every column is fixed: an exactly forcing row is not refused. The
    ///   proofs: `slack_below_step_forces_integer`, `fixing_forced_integers_keeps_opt`,
    ///   `seen_plus_unseen_bounds_slack`; strict because of `slack_equal_step_not_forced`.
    /// - **A row with an integer column whose forced bound is not a whole number is left
    ///   alone**: nothing is fixed, no firing. The problem then has no mixed-integer point,
    ///   fixed or not (`forcing_up_fractional_no_mfeasible`,
    ///   `forcing_down_fractional_no_mfeasible`, `fixed_fractional_no_mfeasible`), and the
    ///   search finds that; the rule writes no fractional fixing on an integer column. With
    ///   `.integerRounding` among the rules the case does not arise in a pass: rule 6 rounds
    ///   at the start of each pass and M1 rounds its own bounds. The test is exact
    ///   (`value == value.rounded()`), with no tolerance.
    /// - One firing is one forcing row at which at least one column bound was replaced:
    ///   `record(nil, rule: .forcingRows, boundsTightened:)` with the number of bounds
    ///   replaced (one for each column that was not fixed yet), no step, and `changed` is
    ///   set, so another pass follows. A forcing row whose columns are all fixed already is
    ///   no firing and does not set `changed`: the row stays in the problem and is met
    ///   again in every pass, and the passes must end.
    /// - Not touched: `rowActive`, `columnActive`, `rowCount`, `columnCount`, the row
    ///   bounds and their rounding numbers, the costs, `c0`, `removedValue`, the steps.
    ///   `Statistics.rowsRemoved` and `columnsRemoved` stay as they are. Nothing is
    ///   substituted: the fixed columns keep their entries, and the activity follows their
    ///   bounds.
    /// - The proofs (`verification/lean/BoundRulesAsBounds.lean`): with L_i = ru_i every
    ///   feasible point has each column of the row at the bound that attains L_i
    ///   (`forcing_up_fixes`, `forcing_down_fixes`); with consistent bounds the fixed
    ///   problem has the same mixed-integer feasible points and optima
    ///   (`forcing_up_same_mfeasible`, `forcing_up_same_moptimal`,
    ///   `forcing_down_same_mfeasible`, `forcing_down_same_moptimal`); in the fixed box the
    ///   row holds with equality and is redundant, so P2 may free it in a later pass
    ///   (`fixed_box_act`, `forcing_up_row_redundant_after`,
    ///   `forcing_down_row_redundant_after`). Where it stops: bounds that cross
    ///   (`forcing_needs_consistent_bounds`), and a row that is forcing only up to a slack,
    ///   which loses the optimum (`forcing_within_slack_loses_optimum`): the reason the
    ///   test of `forcingSide(row:)` admits a distance of rounding size and no tolerance.
    ///   A distance of rounding size is still a slack: a continuous column loses a range
    ///   of at most 1e-10·max(1, |b_j|) to it, and an integer column is fixed only where
    ///   the slack is below its step (the third point above;
    ///   `slack_below_step_forces_integer`, `slack_equal_step_not_forced`).
    ///
    /// O(rows), plus for each forcing row the walks of `forcingSide(row:)`, two walks of
    /// the row and one walk of each column it fixes; allocates one list for each forcing
    /// row.
    mutating func forcingRowsAsBounds() {
        guard !removing, rules.contains(.forcingRows) else { return }
        let aT = lp.aT
        rows: for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            guard let side = forcingSide(row: i) else { continue }
            // Bounds that cross: the problem has no point, and a fixing would make one.
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
                if columnActive[j] && xl[j] > xu[j] { continue rows }
            }
            guard let forced = forcedColumns(row: i, atUpper: side == .upper) else { continue }
            // An integer column is fixed at a whole number or the row fixes nothing.
            for column in forced where isInteger[column.column] && column.value != column.value.rounded() {
                continue rows
            }
            // An integer column whose step the row's distance can reach is not forced and
            // keeps its bounds; the reach is read once, before a bound of the row changes.
            let reach = forcingReach(row: i, atMinimum: side == .upper)
            var replaced = 0
            for column in forced where forcingFixes(column, reach: reach) {
                let j = column.column
                let ends = (xl[j] != column.value ? 1 : 0) + (xu[j] != column.value ? 1 : 0)
                guard ends > 0 else { continue }
                setBounds(column: j, lower: column.value, upper: column.value)
                replaced += ends
            }
            guard replaced > 0 else { continue }
            record(nil, rule: .forcingRows, boundsTightened: replaced)
            changed = true
        }
    }

    /// Rule P4 as a bound change (M2 of §7.3, row PRE-22.3): every active column that is
    /// dominated is fixed through its bounds, `xl_j = xu_j` = the dominated bound, and stays
    /// in its rows. Returns a reason on failure: the bounds of a column the rule was about
    /// to take cross (`normalizeBounds`).
    ///
    /// - Gate: `nil`, and nothing changes, unless `rules` holds `.dominatedColumns` and the
    ///   run keeps its rows and columns (`removing` is false: mode `.boundsOnly`). In mode
    ///   `.full` the form that removes the column is `dominatedColumns()`, which is also what
    ///   the pass calls: in mode `.boundsOnly` it hands over to this function (PRE-22.5).
    /// - The judgement is `dominance(column:)`, the one `dominatedColumns()` reads: the
    ///   signs of the working cost, the locks on the working row bounds (a side that P2 has
    ///   freed locks nothing), the lower-bound case first; and before a column is taken its
    ///   own bounds are judged by `normalizeBounds`, which sets `changed` where it changed
    ///   them.
    /// - A column whose bounds are equal already is skipped: nothing to fix, no firing.
    /// - **An integer column whose bound to be taken is not a whole number is left alone**,
    ///   no firing: fixing there is wrong (`fix_at_fractional_l_wrong` in
    ///   `verification/lean/DominatedColumns.lean`, `fix_at_fractional_l_loses_optimum` in
    ///   `BoundRulesAsBounds.lean`; leaving it keeps the optimum: `leave_alone_keeps_opt`).
    ///   It happens only without `.integerRounding`: with it `normalizeBounds` has rounded
    ///   the bounds inward first and the bound taken is whole (`fix_at_ceil_keeps_opt`).
    ///   The test is exact (`value == value.rounded()`), with no tolerance.
    /// - Else one call of `setBounds(column:lower:upper:)` with both ends at the bound, and
    ///   one firing: `record(nil, rule: .dominatedColumns, boundsTightened: 1)`, no step,
    ///   and `changed` is set, so another pass follows. A second look at the column finds
    ///   its bounds equal and does nothing: the passes end.
    /// - No finite bound to take: as in mode `.full` (row PRE-09.3). With a cost of the
    ///   sign that pushes the column to an infinite bound the column is recorded in
    ///   `unboundedColumn`, `unboundedDirection` where nothing is recorded yet; not a
    ///   firing, no `changed`. Without a cost nothing. `assemble()` hands the record on in
    ///   this mode too. The mixed-integer problem is then unbounded when it has a point
    ///   (`mimproves_forever_unbounded`, `mimproves_forever_up_unbounded`).
    /// - Not touched: `rowActive`, `columnActive`, `rowCount`, `columnCount`, the row
    ///   bounds, the costs, `c0`, `removedValue`, the steps. Nothing is substituted: the
    ///   column keeps its entries and its cost, and the activity follows its bounds.
    ///   `Statistics.columnsRemoved` stays as it is.
    /// - The proofs (`verification/lean/BoundRulesAsBounds.lean`): fixing a column with
    ///   c_j ≥ 0 and no down-lock at a finite lower bound l ≤ xu_j, whole for an integer
    ///   column, keeps the optimum: every optimum of the fixed problem is an optimum of the
    ///   problem, and one has an optimum exactly when the other has
    ///   (`fix_lower_optimum_is_optimum`, `fix_lower_optimum_exists_iff`,
    ///   `fix_lower_keeps_opt`, `fix_lower_keeps_feas`; the mirrors `fix_upper_…`). It does
    ///   not keep every feasible point (`fix_lower_drops_points`). The locks may be read on
    ///   rows P2 has freed (`locks_on_freed_rows`, `locks_on_freed_rows_rows_kept` and the
    ///   `_up` mirrors). Where it stops: bounds that cross (`fix_lower_needs_l_le_u`), which
    ///   `normalizeBounds` judges first, and an integer column at a fractional bound.
    ///
    /// O(stored entries of the active columns), plus one column walk for each column fixed.
    mutating func dominatedColumnsAsBounds() -> String? {
        guard !removing, rules.contains(.dominatedColumns) else { return nil }
        for j in 0..<lp.n where columnActive[j] {
            switch dominance(column: j) {
            case .infeasible(let reason):
                return reason
            case .notDominated:
                continue
            case .bound(let value, _):
                // Fixed already: nothing to do, and no firing (the passes must end).
                guard xl[j] != xu[j] else { continue }
                // An integer column is fixed at a whole number or not at all.
                if isInteger[j] && value != value.rounded() { continue }
                setBounds(column: j, lower: value, upper: value)
                record(nil, rule: .dominatedColumns, boundsTightened: 1)
                changed = true
            }
        }
        return nil
    }
}

// MARK: - M3 of §7.3 (group PRE-23): integer rows

//
// A row whose active columns are all integer and whose coefficients are all whole multiples
// of one number g > 0 takes, at every integer point, a value that is a whole multiple of g
// (`R1_multiple`, `R1_gcd` in `verification/lean/IntegerRows.lean`). Its bounds can then be
// rounded inward to multiples of g and the row holds at exactly the same integer points
// (`R2_row`). This section finds g: `integerScale(row:)` the power of ten s that makes the
// coefficients whole, `rowDivisor(row:scale:)` their greatest common divisor G, g = G/s.

extension PresolveWorkspace {
    /// The largest power of ten `integerScale(row:)` tries: 10⁶ (§7.3).
    static let integerRowsMaxScale = CoreConstants.integerRowsMaxScale
    /// The factor between two scales `integerScale(row:)` tries: 10.
    static let integerRowsScaleStep = CoreConstants.integerRowsScaleStep

    /// Whether `coefficient · scale` is a whole number, as a real number: the double product
    /// is whole and it is the product (the remainder `coefficient·scale − fl(coefficient·scale)`,
    /// which a fused multiply-add gives exactly, is 0). A product that is not finite is not
    /// whole. O(1).
    static func isWhole(_ coefficient: Double, times scale: Double) -> Bool {
        let product = coefficient * scale
        guard product.isFinite, product == product.rounded() else { return false }
        return (-product).addingProduct(coefficient, scale) == 0
    }

    /// Row PRE-23.1: the smallest power of ten s, from 1 up to 10⁶, that makes every
    /// coefficient of row `row` in an active column whole, for a row whose active columns
    /// are all integer; `nil` otherwise.
    ///
    /// - "Active columns" are the columns the workspace still has in the row
    ///   (`columnActive`): a column that has left (fixed and substituted, in a mode that
    ///   removes) is not asked; a fixed column that is still there (mode `.boundsOnly`) is a
    ///   column of the row like any other.
    /// - `nil` when an active column of the row is continuous, whatever its entry (a stored
    ///   0 too: the row is left alone, row PRE-23.4); when an entry is not finite; when the
    ///   row has no active column or every active entry is 0 (there is nothing to divide by:
    ///   `R7d_zero_and_negative`); and when no power of ten up to 10⁶ makes every entry
    ///   whole (`R6_third`: none does for 1/3).
    /// - **"Whole" is exact, not "to 1e-9" as the row words it.** The rounding of the row's
    ///   bounds is proved for coefficients that are exactly g times a whole number, and
    ///   refuted for one that is so only within a tolerance: `2x + (4 + 1e-10)·y ≤ 7`
    ///   rounded to 6 loses a point (`R7a_near_integral_coefficient`). So the test is
    ///   `isWhole(_:times:)`, on the coefficient as the real number the double is. The
    ///   doubles that pass are the whole numbers and the fractions with a power of two up
    ///   to 64 below (0.5, 1.5, 0.25, 0.125, …, 1/64, which 10⁶ makes whole). A decimal
    ///   fraction that no double holds exactly does not pass: the double 0.1 is not a
    ///   tenth, although `0.1 · 10 == 1.0` in doubles, where the product rounds.
    ///
    /// O(7 × the row's stored entries) at most, no allocation.
    ///
    /// - Precondition: `row` is a row of the problem.
    func integerScale(row: Int) -> Double? {
        let aT = lp.aT
        var nonzero = false
        for p in aT.range(ofColumn: row) {
            let j = Int(aT.rowIndex[p])
            guard columnActive[j] else { continue }
            guard isInteger[j], aT.values[p].isFinite else { return nil }
            if aT.values[p] != 0 { nonzero = true }
        }
        guard nonzero else { return nil }
        var scale = 1.0
        while scale <= Self.integerRowsMaxScale {
            var whole = true
            for p in aT.range(ofColumn: row) where columnActive[Int(aT.rowIndex[p])] {
                guard Self.isWhole(aT.values[p], times: scale) else {
                    whole = false
                    break
                }
            }
            if whole { return scale }
            scale *= Self.integerRowsScaleStep
        }
        return nil
    }

    /// 2⁵³: below this magnitude a double holds every whole number, and `Int64` holds it too.
    static let integerRowsLargestWhole = CoreConstants.integerRowsLargestWhole

    /// The greatest common divisor of two numbers that are not negative, by Euclid; 0 for
    /// two zeros, and the other number where one is 0. O(log of the smaller).
    static func greatestCommonDivisor(_ first: Int64, _ second: Int64) -> Int64 {
        var (a, b) = (first, second)
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }

    /// Row PRE-23.2: the greatest common divisor G of the coefficients of row `row` in its
    /// active columns, each times `scale`, by Euclid on `Int64`; `nil` where there is none.
    /// With s the scale, every such coefficient is `(G/s)` times a whole number (`R6_scale`,
    /// `gcdList_dvd` in `verification/lean/IntegerRows.lean`), and no larger number has that
    /// property (`dvd_gcdList`): G/s is the g that gives the tightest rounding
    /// (`R3_gcd_tightest`).
    ///
    /// - The divisor is of the magnitudes; an entry of 0 changes nothing.
    /// - `nil` when a scaled entry is not a whole number exactly (`isWhole(_:times:)`: the
    ///   scale is not one `integerScale(row:)` gives for the row as it stands), or has a
    ///   magnitude of 2⁵³ or more (`integerRowsLargestWhole`): from there on a double no
    ///   longer holds every whole number, well before `Int64` overflows at 2⁶³, so nothing
    ///   traps. `nil` also for a scale that is not finite and above 0, and for a row with
    ///   no active column or with zeros alone, whose divisor would be 0
    ///   (`R7d_zero_and_negative`: the rule must not divide by it).
    /// - Does not ask whether the columns are integer: `integerScale(row:)` has.
    ///
    /// O(the row's stored entries × the bits of an entry), no allocation.
    ///
    /// - Precondition: `row` is a row of the problem.
    func rowDivisor(row: Int, scale: Double) -> Int64? {
        guard scale > 0, scale.isFinite else { return nil }
        let aT = lp.aT
        var divisor: Int64 = 0
        for p in aT.range(ofColumn: row) where columnActive[Int(aT.rowIndex[p])] {
            let scaled = Swift.abs(aT.values[p] * scale)
            guard Self.isWhole(aT.values[p], times: scale), scaled < Self.integerRowsLargestWhole else { return nil }
            divisor = Self.greatestCommonDivisor(divisor, Int64(scaled))
        }
        return divisor > 0 ? divisor : nil
    }

    /// The least snap of M3's rounding: 1e-9 (row PRE-23.3), on the quotient of a row bound
    /// over g. `integerRowsSnap(step:)` gives the snap a row is rounded with.
    static let integerRowsSnap = CoreConstants.integerRowsSnap

    /// The snap t of M3's rounding for a row whose step is `g`, added to the quotient of a
    /// row bound over g before the floor and taken from it before the ceiling: the larger
    /// of 1e-9 (row PRE-23.3) and the run's feasibility tolerance in the row's own units,
    /// `feasibility / g` (PRE-23.4b). `nil` where that is 1 or more, or not a number: the
    /// tolerance is then a whole step of the row, every bound lies within it of a multiple
    /// on either side, and the rule leaves the row alone.
    ///
    /// Why the tolerance: a point the search admits may miss a row by `feasibility`, in the
    /// row's units. A bound that lies that close to a multiple of g must be read as the
    /// multiple, or the points at it are cut off, and where the other side holds them the
    /// model comes out infeasible (an integer x in [2, 3] under `x ≥ 3 + 1.6e-9` did, with
    /// 1e-9 alone). M1's snap is the tolerance for the same reason (`boundTighteningSnap`).
    /// HiGHS adds its tolerance to the scaled side, `floor(rhs·intScale + primal_feastol)`
    /// (`HPresolve.cpp`, `roundRhs`), which is `feasibility·g` in the row's units: more
    /// than this for g above 1, less for g below 1.
    ///
    /// The proofs hold for any such t (`verification/lean/IntegerRows.lean`): no multiple
    /// of g inside a bound is lost and the verdict is sound for every t ≥ 0 (`R5a_keeps`,
    /// `R4_infeasible_tolerance`), the multiple read is the nearest one for t < 1
    /// (`R5b_near_integer`), and with the minimum and the maximum no end is loosened
    /// (`R5b_min_keeps`). O(1).
    ///
    /// - Precondition: `g` is finite and above 0.
    func integerRowsSnap(step g: Double) -> Double? {
        let snap = Swift.max(Self.integerRowsSnap, feasibility / g)
        return snap < 1 ? snap : nil
    }

    /// One side of M3: the whole number k of `g·k`, the multiple of g that the bound
    /// `bound` of that side is rounded inward to, `⌊bound/g + t⌋` for the upper side and
    /// `⌈bound/g − t⌉` for the lower one, with t the snap `snap`
    /// (`integerRowsSnap(step:)`); `nil` where the side has nothing to round.
    ///
    /// - `rounding` is the side's rounding number (`ruRounding`, `rlRounding`): the stored
    ///   bound is within it of the exact shifted bound, so the bound is first moved outward
    ///   by it (and by one unit in the last place for that sum). With 0 the bound is taken
    ///   as it is. The result is then never below (upper side) or above (lower side) the
    ///   exact `⌊·⌋`, `⌈·⌉` of the exact shifted bound: g is exact, the division is rounded
    ///   to nearest, which is monotone, and every whole number below 2⁵³ is a double.
    /// - `nil` for a side at its infinity (it stays there), a bound or a rounding number
    ///   that is not finite, and a quotient of magnitude 2⁵³ or more, which a double no
    ///   longer knows to the unit.
    ///
    /// The snap moves the result outward only (`R5a_monotone`, `R5a_keeps` in
    /// `verification/lean/IntegerRows.lean`): no multiple of g inside the bound is lost.
    /// O(1).
    ///
    /// - Precondition: `g` is finite and above 0; `snap` is at least 0 and below 1.
    static func integerRowsCount(
        bound: Double, rounding: Double, step g: Double, snap: Double, side: RowSide
    ) -> Double? {
        guard bound.isFinite, rounding.isFinite else { return nil }
        var outer = bound
        if rounding > 0 { outer = side == .upper ? (bound + rounding).nextUp : (bound - rounding).nextDown }
        let quotient = outer / g
        guard Swift.abs(quotient) < integerRowsLargestWhole else { return nil }
        switch side {
        case .upper: return (quotient + snap).rounded(.down)
        case .lower: return (quotient - snap).rounded(.up)
        }
    }

    /// The end `g·k` of one side as a double that is never inside the exact product, and
    /// a bound on its distance from it: the product itself with 0 where it is exact (the
    /// remainder a fused multiply-add gives is 0), else the neighbour on the outer side
    /// where the product was rounded inward, with one unit in the last place. O(1).
    static func integerRowsEnd(step g: Double, count k: Double, side: RowSide) -> (end: Double, rounding: Double) {
        let end = g * k
        let remainder = (-end).addingProduct(g, k)
        if remainder == 0 { return (end, 0) }
        switch side {
        case .upper:
            let outer = remainder > 0 ? end.nextUp : end
            return (outer, outer.ulp)
        case .lower:
            let outer = remainder < 0 ? end.nextDown : end
            return (outer, outer.ulp)
        }
    }

    /// Rule M3 (§7.3, rows PRE-23.3 and PRE-23.4) over the problem, once: every active row
    /// whose active columns are all integer and whose coefficients are whole multiples of
    /// one g > 0 has its bounds rounded inward to multiples of g,
    ///
    ///     ru ← min(ru, g·⌊ru/g + t⌋),   rl ← max(rl, g·⌈rl/g − t⌉),
    ///
    /// with g = G/s from `integerScale(row:)` and `rowDivisor(row:scale:)` and the snap
    /// t = max(1e-9, feasibility / g) of `integerRowsSnap(step:)`: row PRE-23.3 words it as
    /// 1e-9 alone; since PRE-23.4b it is the feasibility tolerance in the row's units where
    /// that is more, and a row with t ≥ 1 is left alone. Returns the reason when the run is
    /// infeasible, `nil` otherwise.
    ///
    /// - Gate: `nil`, and nothing changes, unless `rules` holds `.integerRows` and the run
    ///   keeps its rows and columns (mode `.boundsOnly`) or is one of mode `.reduceMILP`
    ///   (`tightensWhereItRemoves`). In mode `.full` the rule does nothing, as M1: rows,
    ///   duals and bases are postsolved there, a rounded row bound is a bound of another
    ///   relaxation, and it has no postsolve step.
    /// - Why it is valid: at every integer point the row's value is g times a whole number
    ///   (`R1_multiple`, `R1_gcd`, `R6_scale` in `verification/lean/IntegerRows.lean`; the
    ///   coefficients are whole multiples of g exactly, which `integerScale` tests), and
    ///   for such a value `g·n ≤ ru` exactly when `g·n ≤ g·⌊ru/g⌋`, `rl ≤ g·n` exactly when
    ///   `g·⌈rl/g⌉ ≤ g·n` (`R2_upper`, `R2_lower`, `R2_row`): the rounded row holds at the
    ///   integer points of the row as given and at no other. g is the largest such number,
    ///   which rounds tightest (`R3_gcd_tightest`).
    /// - **The minimum and the maximum are not in the row's formula.** The snap can put the
    ///   multiple outside the bound as given, by up to g·t (`R5b_outward_bound`,
    ///   `R5b_example`); a rule must not loosen a row, so an end is written only where it
    ///   is tighter (`R5b_min_keeps`: no multiple of g is lost, the row is never loosened).
    /// - An end is written only where it moves by more than `boundTighteningImprovement`
    ///   (1e-3) of g. M1's threshold is that fraction of max(1, range) of a column; a row
    ///   with one side has no range, and what a rounding can move an end by lies between 0
    ///   and g, so g is the unit here.
    /// - A rounded end does not pass the row's other side as it stands: where one side lies
    ///   inside the snap of a multiple and the other is rounded to that multiple, the
    ///   rounded end stops at the first side, and the row is an equation at the bound as
    ///   given. (A looser end than the proved one is valid.)
    /// - The bound that is rounded is the working one, `rl`, `ru`: in a mode that removes,
    ///   the fixed columns have been taken out of it (the shifted bound of `R7c_shift`;
    ///   the pass runs the fixed columns first), moved outward by its rounding number. In
    ///   mode `.boundsOnly` a fixed column is still a column of the row.
    /// - A side at its infinity stays there. An equality and a range row are rounded on
    ///   both sides.
    /// - Row PRE-23.4: where the two counts cross, `⌊ru/g + t⌋ < ⌈rl/g − t⌉`, no
    ///   multiple of g lies between the bounds (`R4_infeasible_tolerance`) and the run is
    ///   infeasible, with a reason that names the row.
    /// - One firing is one row of which at least one end was written:
    ///   `record(nil, rule: .integerRows, boundsTightened:)` with the number of ends (1 or
    ///   2), no step, and `changed` is set. The ends go through
    ///   `tighten(row:side:to:rounding:)`. The rule is idempotent on a row whose columns
    ///   stay, so the passes end.
    ///
    /// O(7 × stored entries of the active rows) at most, no allocation.
    mutating func integerRows() -> String? {
        guard rules.contains(.integerRows), !removing || tightensWhereItRemoves else { return nil }
        for i in 0..<lp.m where rowActive[i] && (rl[i] > -.infinity || ru[i] < .infinity) {
            guard let scale = integerScale(row: i), let divisor = rowDivisor(row: i, scale: scale) else { continue }
            let g = Double(divisor) / scale
            // g is exact: G is a multiple of the fives of the scale. Checked, not assumed.
            guard g > 0, Self.isWhole(g, times: scale), g * scale == Double(divisor) else { continue }
            // PRE-23.4b: the snap is the feasibility tolerance in the row's units, 1e-9 at
            // least; a row whose step the tolerance covers is left alone.
            guard let snap = integerRowsSnap(step: g) else { continue }
            let most = Self.integerRowsCount(
                bound: ru[i], rounding: ruRounding[i], step: g, snap: snap, side: .upper)
            let least = Self.integerRowsCount(
                bound: rl[i], rounding: rlRounding[i], step: g, snap: snap, side: .lower)
            // Row PRE-23.4: no multiple of g between the bounds, the snap included.
            if let most, let least, most < least {
                return "row \(lp.names.row(i)) cannot hold: over its integer columns it takes whole multiples of \(g) alone, and none lies between its bounds \(rl[i]) and \(ru[i]) (integer rows)"
            }
            let threshold = Self.boundTighteningImprovement * g
            var tightened = 0
            if let most {
                let rounded = Self.integerRowsEnd(step: g, count: most, side: .upper)
                let end = Swift.max(rounded.end, rl[i])
                if ru[i] - end > threshold {
                    tighten(row: i, side: .upper, to: end, rounding: rounded.rounding)
                    tightened += 1
                }
            }
            if let least {
                let rounded = Self.integerRowsEnd(step: g, count: least, side: .lower)
                let end = Swift.min(rounded.end, ru[i])
                if end - rl[i] > threshold {
                    tighten(row: i, side: .lower, to: end, rounding: rounded.rounding)
                    tightened += 1
                }
            }
            guard tightened > 0 else { continue }
            record(nil, rule: .integerRows, boundsTightened: tightened)
            changed = true
        }
        return nil
    }
}
