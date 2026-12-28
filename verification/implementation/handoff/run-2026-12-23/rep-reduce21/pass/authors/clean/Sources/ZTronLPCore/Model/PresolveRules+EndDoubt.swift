// What an end that rule M1 computes is known to (specification v0.2 §7.3, §13.17 item 76; the
// two critical by-catch findings of the group review of MPR-03, 2026-12-24).
//
// M1 takes an end of a column from a row: the side of the row less what its other columns
// give at one of their ends, over the entry. A model is typed in decimals and stored in
// doubles, and the arithmetic rounds again. In `0.1·x5 − 0.001·x2 = 77699999.998` the end of
// x2 is the difference of two numbers of 7.77e7, −0.0020000040531158447 in doubles where the
// typed numbers leave −0.002, and over the entry 0.001 it is 2.000004 where it should be 2. The
// integer snap of 1e-7 is no account of that: x2 became 3, the value 2 was gone, and with it the
// optimum. No snap of a fixed size is one: the error is the size of the terms times 2⁻⁵³, over
// the entry (`verification/lean/CancellingEnds.lean`: `nearest_end_cuts_off_the_point`,
// `outward_on_the_stored_numbers_is_not_enough`).
//
// So in mode `.boundsOnly`, the one of the default search, every end M1 writes is given the room
// that its own numbers ask for. In mode `.reduceMILP`, where rows and columns leave, the end of an
// integer column is given that room too (since the repair of finding 4 of item 89), and a side
// that substitutions have moved asks for what they left open in it. The end of a continuous
// column is given what was rounded in the run and no more there, as long as its numbers leave no
// more than `coarseEnd` of a row open: a rule can put the column on that end, or an engine, and room
// for what the model's own numbers leave open is then paid at the column's cost (measured on 40,800
// models of the group review's family, with every end moved: 14 answers moved, among them −9.40925
// for −9.4 behind a cost of 1e12). An end known less well than that has been inside the model's by
// 4.1e-6, and models with a point were called infeasible (seeds 78427 and 94423 of that family): the
// run works with it moved out by all that its numbers leave open (2026-12-28). What they leave open
// is kept beside the end in two measures: the four units below, which the rules are given
// (`PlainEnd.known`), and half a unit for each number, the most that storing it can have moved it,
// which is what an engine is given (`PlainEnd.open`, `handedOnEnd(column:atUpper:)`;
// `verification/lean/OpenEnds.lean`).
//
// - **what was rounded when the model was stored**: `CompiledLP.roundingFloorUnits` units in
//   the last place of the magnitudes of the terms, summed over the terms with a number that
//   was rounded to a double (`isStoredExactly(_:)`): an entry, a side, a bound, and a bound
//   that a singleton row left as a quotient as well. A term of numbers that a double holds as
//   they were typed asks for nothing, so exact data give the end they always gave;
// - **what the ends in the row are known to**: a bound that M1 computed may lie inside the
//   true one, by a number the workspace keeps (`xlDoubt`, `xuDoubt`);
// - **what the arithmetic of the end itself rounds away**, measured
//   (`outwardEnd(_:isLower:row:column:coefficient:doubt:)`).
//
// An integer column is rounded inward from the end so moved, with the snap it always had: the
// tolerance and the rounding add up (`whole_value_kept`). A continuous column takes the end so
// moved, or the end as it was computed where the difference is of no use to anything that
// reads it; `tighten(row:column:coefficient:doubts:)` says when, and which of the two an engine
// sees. An end is never known better for being written: the claims hold along a chain of rows
// (`end_moved_out_is_not_inside`, `inside_ends_add_up`), and behind entries below 1 the next
// end is known better than the one before it (`outside_ends_fade`).

extension PresolveWorkspace {
    /// Whether `value`, a number of the model or a bound of the run, is read as the number it
    /// stands for: a whole number that a double holds with its neighbours, or a whole multiple of
    /// `CoreConstants.exactDifferenceUnits` units in its last place, as short binary fractions
    /// are (0.5, 1.75). A decimal of at most six places below 2³⁴ that was rounded to a double
    /// is never one (`six_places_are_told_apart` in `verification/lean/CancellingEnds.lean`); a
    /// longer one is by chance, once in 8192 times. O(1).
    ///
    /// - Precondition: `value` is finite.
    static func isStoredExactly(_ value: Double) -> Bool {
        if value == value.rounded() { return value.magnitude <= 0x1p53 }
        let units = value / (CoreConstants.exactDifferenceUnits * value.ulp)
        return units == units.rounded()
    }

    /// What the terms of a row leave open in a difference they enter.
    struct Doubt: Sendable, Equatable {
        /// The magnitudes of the terms in which a number was rounded, summed.
        var size = 0.0
        /// What the bounds in the terms may lie inside by, each times its entry, summed.
        var inside = 0.0
        /// What they may lie outside by, in the same way.
        var outside = 0.0
        /// Mode `.reduceMILP`: half a unit in the last place of each rounded number of the terms,
        /// times the other factor of its term, summed (`a_row_of_typed_numbers_is_known_to` in
        /// `verification/lean/OpenEnds.lean`). 0 in the other modes.
        var halves = 0.0

        /// Whether `part` is most of this sum: what is left of it when `part` leaves is then
        /// not to be had by a difference.
        func isMostly(_ part: Doubt) -> Bool {
            part.size > 0.5 * size || part.inside > 0.5 * inside || part.outside > 0.5 * outside
        }

        static func + (a: Doubt, b: Doubt) -> Doubt {
            Doubt(
                size: a.size + b.size, inside: a.inside + b.inside, outside: a.outside + b.outside,
                halves: a.halves + b.halves)
        }
        static func - (a: Doubt, b: Doubt) -> Doubt {
            Doubt(
                size: a.size - b.size, inside: a.inside - b.inside, outside: a.outside - b.outside,
                halves: a.halves - b.halves)
        }
    }

    /// Half a unit in the last place of `value`: the most that the number as typed can lie from its
    /// double. 0 where the double is that number (`isStoredExactly(_:)`). O(1).
    ///
    /// - Precondition: `value` is finite.
    static func halfUnit(of value: Double) -> Double { isStoredExactly(value) ? 0 : 0.5 * value.ulp }

    /// The doubts of the two activities of one row over all its columns. Rule M1 keeps them
    /// while it walks a row, so that a long row in which many ends are replaced is walked for
    /// them once and not once for each.
    struct RowDoubts: Sendable, Equatable {
        var minimum: Doubt
        var maximum: Doubt
        /// The largest magnitude of an entry of the row over its active columns, at least 1
        /// (`isHeld(_:row:coefficient:)`).
        var largestEntry = 1.0
    }

    /// The doubt of one term: the entry `a` of column `k` times the bound at which it is least
    /// (`atMinimum`) or greatest. Nothing for a term that the activity counts as infinite: no
    /// end is computed from it. A bound that rule M1 moved out by its doubt is read like any
    /// other number, which asks for a few of its last places more than it has to. O(1).
    func termDoubt(column k: Int, coefficient a: Double, atMinimum: Bool) -> Doubt {
        let atLower = (a > 0) == atMinimum
        let bound = atLower ? xl[k] : xu[k]
        let size = (a * bound).magnitude
        guard a != 0, size <= RowActivity.largestSummedContribution else { return Doubt() }
        let rounded = !Self.isStoredExactly(a) || !Self.isStoredExactly(bound)
        if tightensWhereItRemoves {
            let halves = Self.halfUnit(of: a) * bound.magnitude + a.magnitude * Self.halfUnit(of: bound)
            return Doubt(size: rounded ? size : 0, halves: halves)
        }
        guard !xlDoubt.isEmpty else { return Doubt(size: rounded ? size : 0) }
        let known = atLower ? xlDoubt[k] : xuDoubt[k]
        return Doubt(
            size: rounded ? size : 0, inside: a.magnitude * known.inside, outside: a.magnitude * known.outside)
    }

    /// The doubt of the least (`atMinimum`) or the greatest activity of row `row` over its
    /// active columns, without the entry `coefficient` of `column` where one is named.
    /// O(row length).
    func activityDoubt(row: Int, atMinimum: Bool, without column: Int? = nil, coefficient: Double = 0) -> Doubt {
        var sum = Doubt()
        var left = column != nil
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            if left, Int(entry.column) == column, entry.value == coefficient {
                left = false
                continue
            }
            sum = sum + termDoubt(column: Int(entry.column), coefficient: entry.value, atMinimum: atMinimum)
        }
        return sum
    }

    /// By how much the numerator of the end `value`, which row `row` gives column `column`
    /// (`impliedBounds`, its lower or its upper one), may differ from what the numbers of the
    /// model give, beside the rounding of its own arithmetic: the first two items of the
    /// header of this file, in the units of the row, towards the inside of the end and
    /// towards its outside. `doubts` is what the caller keeps for the row; it is computed here
    /// where it is `nil`. Nothing where every number is exact. O(1) with `doubts`, and a walk of
    /// the row without, or where the column's own term is most of the row's.
    ///
    /// A side that another rule has tightened (M3, over integer columns) is that rule's own
    /// number, and nothing is asked for it.
    ///
    /// Where columns have left (`removing`), a side that is not the model's any more is a
    /// difference of the terms that moved into it, and asks for what they left open
    /// (`cancellationRounding(row:side:)`; what the run rounded there is `outwardEnd`'s to add).
    ///
    /// - Precondition: as for `impliedBounds(column:row:coefficient:)`, before a bound of the
    ///   column is written.
    func numeratorDoubt(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> EndDoubt {
        let (doubt, moved) = openTerms(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        let rounding = (doubt.size > 0 ? CompiledLP.roundingFloorUnits * doubt.size.ulp : 0) + moved
        return EndDoubt(inside: rounding + doubt.inside, outside: rounding + doubt.outside)
    }

    /// Mode `.reduceMILP`: `numeratorDoubt(_:isLower:row:column:coefficient:doubts:)` for numbers that are
    /// each the double nearest to the one that was typed: half a unit in the last place for each that was
    /// rounded, times the other factor of its term, and not four units of all the terms together
    /// (`a_row_of_typed_numbers_is_known_to`, `the_end_as_computed_is_open_by` in
    /// `verification/lean/OpenEnds.lean`). A side that is not the model's any more asks for the same as there.
    /// A number that the caller computed can lie further from the one it means, and is taken as typed.
    /// Summed to nearest, a few times for each entry of the row (`nearDoubt` rounds up). O(1) with
    /// `doubts`, as there.
    func halfUnits(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> Double {
        let (doubt, moved) = openTerms(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        return doubt.halves + moved
    }

    /// The terms behind the end `value` in which a number was rounded, the ones of the other columns, of
    /// the side and of the entry itself; and what a side that substitutions have moved leaves open
    /// (`cancellationRounding(row:side:)`).
    private func openTerms(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> (terms: Doubt, moved: Double) {
        // The upper side of the row, over the least activity of the others, bounds a·x from above.
        let fromUpperSide = (a > 0) != isLower
        let all =
            doubts
            ?? RowDoubts(
                minimum: activityDoubt(row: row, atMinimum: true), maximum: activityDoubt(row: row, atMinimum: false),
                largestEntry: largestEntry(ofRow: row))
        doubts = all
        let total = fromUpperSide ? all.minimum : all.maximum
        let own = termDoubt(column: column, coefficient: a, atMinimum: fromUpperSide)
        var doubt =
            total.isMostly(own)
            ? activityDoubt(row: row, atMinimum: fromUpperSide, without: column, coefficient: a) : total - own
        let side = fromUpperSide ? ru[row] : rl[row]
        let isAsGiven = side == (fromUpperSide ? lp.ru[row] : lp.rl[row])
        if isAsGiven, !Self.isStoredExactly(side) {
            doubt.size += side.magnitude
            doubt.halves += Self.halfUnit(of: side)
        }
        if !Self.isStoredExactly(a) {
            doubt.size += (a * value).magnitude
            doubt.halves += Self.halfUnit(of: a) * value.magnitude
        }
        let moved = removing && !isAsGiven ? cancellationRounding(row: row, side: fromUpperSide ? .upper : .lower) : 0
        return (doubt, moved)
    }

    /// Whether an end of a continuous column that is too coarse to be written as it was computed
    /// stays with the run, moved out, while the engine keeps the bound the column had
    /// (`hold(column:lower:upper:)`): where the engine reads the end from the row it came from, or
    /// where a point that stops on the end could miss that row by more than a point may.
    ///
    /// An engine reads a row to the feasibility tolerance ε in the row's own scale, which its
    /// largest entry A sets: behind the entry a the column may stand ε·A/|a| from where the row
    /// has it, and the row holds as before for the engine. (Where the column of A gives way by ε
    /// it is the same distance: `the_row_alone_leaves_the_column_open` in
    /// `verification/lean/CancellingEnds.lean`. The column of A need not be able to move: with
    /// one value left for it the search still took a point 0.0133 from the end, behind 3000 and
    /// 0.0001, measured on seed 1305 of the review's family with its columns in another order,
    /// 2026-12-24.) Up to a thousandth (A/|a| ≤ 10⁴) the row says the end, and the end stays
    /// with the run: a stop on the end moved out would cost its distance times the row's
    /// multiplier (`a_stop_on_the_moved_end`). Beyond a thousandth the end is what tells the
    /// engine where the column has to stop. It cuts nothing off (`end_moved_out_is_not_inside`).
    /// A point that stops on it, d out, misses the row by |a|·d at most
    /// (`a_stop_misses_the_row_by_no_more_than_its_distance`). So the end is handed on where |a|·d
    /// is within ε in the units of the row, ε·min(1, A), which is what the rule for incumbents and
    /// the check of an answer let a point miss a row by; the column of the entry A is then over
    /// its bound by no more than ε either (`a_stop_moves_a_bound_by_no_more_than_the_tolerance`).
    /// An end known less well than that stays with the run. Another row may hold the column more
    /// exactly than the end that is handed on: `tighten` takes the end back there
    /// (`takeBackEnds`). O(row length).
    ///
    /// The other rows of the column carry a stop too, and that is not judged here: d out, the
    /// column moves a row in which it has the entry g by |g|·d, and what that row then asks of its
    /// other columns is paid in the objective (seed 20 206 of the PRE-22 review's mixed models: an
    /// end known to 4e-7, an entry of 353 in another row, and an objective 0.0118 below the
    /// 3997.8646 of the model; `LargeSidesRepairSearchFindingTests`). Handing on only where |g|·d
    /// is within a millionth for every entry of the column was built and taken out again on the
    /// same day: it answered that seed and lost the optimum on 68 of the 2184 siblings of seed
    /// 1305, where an end known to less is still what the engine needs.
    ///
    /// - Parameter known: what is known of the end as it is moved out (`EndDoubt.movedOut`).
    func isHeld(_ known: EndDoubt, row: Int, coefficient a: Double) -> Bool {
        var largest = 0.0
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            largest = Swift.max(largest, entry.value.magnitude)
        }
        guard feasibility * Swift.max(1, largest) / a.magnitude > Self.boundTighteningImprovement else { return true }
        return !(known.outside * a.magnitude <= feasibility * Swift.min(1, Swift.max(largest, a.magnitude)))
    }

    /// The largest magnitude of an entry of row `row` over its active columns, at least 1.
    /// O(row length).
    func largestEntry(ofRow row: Int) -> Double {
        var largest = 1.0
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            largest = Swift.max(largest, entry.value.magnitude)
        }
        return largest
    }

    /// The largest magnitude of an entry of column `column`, at least 1: what a distance on the
    /// column is worth, at most, in a row or as a value of the column. O(column length).
    func reach(ofColumn column: Int) -> Double {
        var largest = 1.0
        for entry in entries(ofColumn: column) { largest = Swift.max(largest, entry.value.magnitude) }
        return largest
    }
}
