import sys
PKG='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/Sources/ZTronLPCore/Model/'
def edit(name, pairs):
    p=PKG+name; s=open(p).read()
    for old,new in pairs:
        n=s.count(old)
        if n!=1: sys.exit(f"{name}: {n} times: {old[:90]!r}")
        s=s.replace(old,new)
    open(p,'w').write(s)
    print("edited",name,len(pairs))

# ---------------------------------------------------------------- EndDoubt
edit('PresolveRules+EndDoubt.swift',[
("""// that substitutions have moved asks for what they left open in it. The end of a continuous
// column is given what was rounded in the run and no more there: a rule can put the column on that
// end, or an engine, and room for what the model's own numbers leave open is then paid at the
// column's cost (measured on 40,800 models of the group review's family: 14 answers moved, among
// them −9.40925 for −9.4 behind a cost of 1e12). What they leave open is computed there too, since
// 2026-12-25, and kept beside the end (`PlainEnd.known`): it says whether the engine gets the end
// as it was computed or as the run worked with it (`handedOnEnd(column:atUpper:)`).
""","""// that substitutions have moved asks for what they left open in it. The end of a continuous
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
"""),
("""        /// What they may lie outside by, in the same way.
        var outside = 0.0

        /// Whether `part` is most of this sum: what is left of it when `part` leaves is then
        /// not to be had by a difference.
        func isMostly(_ part: Doubt) -> Bool {
            part.size > 0.5 * size || part.inside > 0.5 * inside || part.outside > 0.5 * outside
        }

        static func + (a: Doubt, b: Doubt) -> Doubt {
            Doubt(size: a.size + b.size, inside: a.inside + b.inside, outside: a.outside + b.outside)
        }
        static func - (a: Doubt, b: Doubt) -> Doubt {
            Doubt(size: a.size - b.size, inside: a.inside - b.inside, outside: a.outside - b.outside)
        }
    }
""","""        /// What they may lie outside by, in the same way.
        var outside = 0.0
        /// Mode `.reduceMILP`: half a unit in the last place of each rounded number of the terms,
        /// times the other factor of its term, summed (`a_row_of_typed_numbers_is_known_to` in
        /// `verification/lean/OpenEnds.lean`). 0 in the other modes.
        var halves = 0.0

        /// Whether `part` is most of this sum: what is left of it when `part` leaves is then
        /// not to be had by a difference.
        func isMostly(_ part: Doubt) -> Bool {
            part.size > 0.5 * size || part.inside > 0.5 * inside || part.outside > 0.5 * outside
                || part.halves > 0.5 * halves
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
"""),
("""        guard a != 0, size <= RowActivity.largestSummedContribution else { return Doubt() }
        let rounded = !Self.isStoredExactly(a) || !Self.isStoredExactly(bound)
        guard !xlDoubt.isEmpty else { return Doubt(size: rounded ? size : 0) }
""","""        guard a != 0, size <= RowActivity.largestSummedContribution else { return Doubt() }
        let rounded = !Self.isStoredExactly(a) || !Self.isStoredExactly(bound)
        if tightensWhereItRemoves {
            let halves = Self.halfUnit(of: a) * bound.magnitude + a.magnitude * Self.halfUnit(of: bound)
            return Doubt(size: rounded ? size : 0, halves: halves)
        }
        guard !xlDoubt.isEmpty else { return Doubt(size: rounded ? size : 0) }
"""),
("""    func numeratorDoubt(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> EndDoubt {
        // The upper side of the row, over the least activity of the others, bounds a·x from above.
        let fromUpperSide = (a > 0) != isLower
""","""    func numeratorDoubt(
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
    /// O(1) with `doubts`, as there.
    func halfUnits(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> Double {
        let (doubt, moved) = openTerms(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        // Each of the sums was rounded to nearest, a few for each entry of the row: upward again.
        return (doubt.halves + moved) * (1 + Double(4 * rowCount[row] + 8) * .ulpOfOne)
    }

    /// The terms behind the end `value` in which a number was rounded, the ones of the other columns, of
    /// the side and of the entry itself; and what a side that substitutions have moved leaves open
    /// (`cancellationRounding(row:side:)`).
    private func openTerms(
        _ value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, doubts: inout RowDoubts?
    ) -> (terms: Doubt, moved: Double) {
        // The upper side of the row, over the least activity of the others, bounds a·x from above.
        let fromUpperSide = (a > 0) != isLower
"""),
("""        if isAsGiven, !Self.isStoredExactly(side) { doubt.size += side.magnitude }
        if !Self.isStoredExactly(a) { doubt.size += (a * value).magnitude }
        var rounding = doubt.size > 0 ? CompiledLP.roundingFloorUnits * doubt.size.ulp : 0
        if removing && !isAsGiven { rounding += cancellationRounding(row: row, side: fromUpperSide ? .upper : .lower) }
        return EndDoubt(inside: rounding + doubt.inside, outside: rounding + doubt.outside)
    }
""","""        if isAsGiven, !Self.isStoredExactly(side) {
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
"""),
])

# ---------------------------------------------------------------- Workspace
edit('PresolveWorkspace.swift',[
("""        /// (`handedOnEnd(column:atUpper:)` reads it). 0 in mode `.boundsOnly`, where rule M1 notes
        /// only an end that is known well enough to be handed on as it is.
        var known = 0.0
""","""        /// (`handedOnEnd(column:atUpper:)` reads it). 0 in mode `.boundsOnly`, where rule M1 notes
        /// only an end that is known well enough to be handed on as it is.
        var known = 0.0
        /// The same for numbers that are each the double nearest to the one that was typed: half a
        /// unit in the last place for each of them and what the operations of `nearEnd` rounded
        /// (rule M1, `nearDoubt`), and `known` where the rule that noted the end does not tell the two
        /// apart. What the engine is given room for where `known` is more than the limit.
        var open = 0.0
"""),
("""    /// Nothing in mode `.full`, which owes a basis with every column on a bound of the problem
    /// it came from. O(column length), and O(rows) at the first call.
    mutating func notePlainEnd(
        _ plain: Double, column: Int, isLower: Bool, known: Double = 0, isKept: Bool = false
    ) {
        guard tightensWhereItRemoves || !removing else { return }
        let written = isLower ? xl[column] : xu[column]
        guard plain.isFinite, written.isFinite, plain != written || known > 0 else { return }
        var end = PlainEnd(written: written, plain: plain, known: known, isKept: isKept)
        // Two ends behind one bound: the inner one is where the column has to stop.
        if let other = isLower ? plainLowerEnds[column] : plainUpperEnds[column], other.written == written {
            end.plain = isLower ? Swift.max(plain, other.plain) : Swift.min(plain, other.plain)
            if end.plain != plain {
                end.known = other.known
            } else if other.plain == plain {
                end.known = Swift.min(known, other.known)
            }
            end.isKept = isKept && other.isKept
        }
""","""    /// Nothing in mode `.full`, which owes a basis with every column on a bound of the problem
    /// it came from. O(column length), and O(rows) at the first call.
    ///
    /// - Parameter open: what `plain` is known to where every number is the double nearest to the one
    ///   that was typed (`PlainEnd.open`); `nil`: `known`.
    /// - Parameter earlier: the end that was noted behind the bound that the one just written took the
    ///   place of (`standingEnd(column:atUpper:)`), where it counts behind the new one as well: the
    ///   column is no further out than it, whatever tighter bound is written
    ///   (`an_inner_end_stays_behind_a_tighter_bound` in `verification/lean/OpenEnds.lean`).
    mutating func notePlainEnd(
        _ plain: Double, column: Int, isLower: Bool, known: Double = 0, open: Double? = nil, isKept: Bool = false,
        earlier: PlainEnd? = nil
    ) {
        guard tightensWhereItRemoves || !removing else { return }
        let written = isLower ? xl[column] : xu[column]
        guard plain.isFinite, written.isFinite, plain != written || known > 0 else { return }
        var end = PlainEnd(written: written, plain: plain, known: known, open: open ?? known, isKept: isKept)
        let standing = isLower ? plainLowerEnds[column] : plainUpperEnds[column]
        // Two ends behind one bound: the inner one is where the column has to stop.
        if let other = standing?.written == written ? standing : earlier {
            end.plain = isLower ? Swift.max(plain, other.plain) : Swift.min(plain, other.plain)
            if end.plain != plain {
                (end.known, end.open) = (other.known, other.open)
            } else if other.plain == plain {
                (end.known, end.open) = (Swift.min(known, other.known), Swift.min(end.open, other.open))
            }
            end.isKept = isKept && other.isKept
        }
"""),
("""    /// Where a rule puts column `column` that fixes it at its working lower or upper bound: at
    /// that bound, or at the end it was moved out from, which is nearer to the model's. Never
    /// outside the working bounds. O(1).
""","""    /// The end that is noted behind the working lower or upper bound of `column` as it stands, where the
    /// run took that end (not `PlainEnd.isKept`); `nil` where there is none. For
    /// `notePlainEnd(_:column:isLower:known:open:isKept:earlier:)`, before a tighter bound is written. O(1).
    func standingEnd(column: Int, atUpper: Bool) -> PlainEnd? {
        guard let end = atUpper ? plainUpperEnds[column] : plainLowerEnds[column],
            end.written == (atUpper ? xu[column] : xl[column]), !end.isKept
        else { return nil }
        return end
    }

    /// What a distance on column `column` is worth, at most, in a row that reads it, the rows that have
    /// left included, as a value of the column, or in the columns that stand on it through a doubleton
    /// equation (`DoubletonLoad.growth`). O(column length).
    func load(ofColumn column: Int) -> Double {
        Swift.max(reach(ofColumn: column), doubletonLoads[column]?.growth ?? 1)
    }

    /// Where a rule puts column `column` that fixes it at its working lower or upper bound: at
    /// that bound, or at the end it was moved out from, which is nearer to the model's. Never
    /// outside the working bounds. O(1).
"""),
("""    /// - **As it was computed** (`placed(column:atUpper:)`), where what it is known to, times the
    ///   largest entry of the column, is at most `coarseEnd`, in every row that reads the column,
    ///   the rows that have left included, and in the columns that stand on it through a doubleton
    ///   equation (`DoubletonLoad.growth`). It is the limit at which rule M1 keeps an end from the
    ///   engine in mode `.boundsOnly`. No row misses more by such an end than a hundredth of the
    ///   feasibility tolerance.
    /// - **Moved out by what it is known to**, where it is known less well, and never outside the
    ///   working bound. An end as computed can be too far in by what its numbers leave open. With
    ///   2.5e9 of another column in the side of `−3·x1 − 7·x3 ≥ −13.75` the upper end of x3 is
    ///   known to 6.8e-8: at 2.8214285714285716, for the working 2.82142858845847, the whole column
    ///   x1 stood at −1.9999999907 in the engine's LP, whose bound lay above the best point, and
    ///   the search ended without a proof (seed 5911 of the family in `ReviewMPR03GroupTests`).
    ///   What the run has moved an end out by is what was rounded in the run, which is less than
    ///   what the numbers of the model leave open: so such an end is the working bound itself, but
    ///   where it was read from an end that is out by its own rounding.
    ///
    ///   **Such a working bound can be inside the model's, and this does not repair it.** Seed
    ///   94423, `0.3·x3 + 3·x4 ≤ 23310000000.1125` and `15·x3 + 2·x4 = 15540000005.625`, has
    ///   x3 = 0.375 alone, and the working upper end is 0.3749974568684896, known to 5e-5. The
    ///   engine's answer rests on rounding there: "optimal" with the working ends, "infeasible"
    ///   with the two other ends that were computed, known to 1.3e-6 and 5.9e-6, as computed.
""","""    /// - **As it was computed** (`placed(column:atUpper:)`), where what it is known to (`PlainEnd.known`),
    ///   times the largest entry of the column, is at most `coarseEnd`, in every row that reads the
    ///   column, the rows that have left included, and in the columns that stand on it through a
    ///   doubleton equation (`load(ofColumn:)`). It is the limit at which rule M1 keeps an end from the
    ///   engine in mode `.boundsOnly`. No row misses more by such an end than a hundredth of the
    ///   feasibility tolerance.
    /// - **Moved out by what its numbers leave open** (`PlainEnd.open`), where it is known less well, and
    ///   never outside the working bound. An end as computed can be too far in by that much. Seed 94423
    ///   of the family in `ReviewMPR03GroupTests`, `0.3·x3 + 3·x4 ≤ 23310000000.1125` and
    ///   `15·x3 + 2·x4 = 15540000005.625`, has x3 = 0.375 alone; the upper end of x3 as computed is
    ///   0.3749974568684896, and half a unit in the last place of the side is 6.4e-6 of it. Until
    ///   2026-12-28 the run had moved such an end out by its own rounding alone, the engine got it so,
    ///   and an engine or the run itself called that model and its like infeasible. Now rule M1 moves it
    ///   out by four units of the terms for the run (`tighten(row:column:coefficient:)`), and the engine
    ///   gets the nearer of the two: what is out by δ is paid at the cost of the column, and on
    ///   seed 68983 the four units were 9e-6 of an optimum of 1.14 where the half units are 4e-7. It holds
    ///   every value that the column has in the numbers as typed, or misses it by no more than
    ///   `coarseEnd` in a row (`the_engines_end_holds` in `verification/lean/OpenEnds.lean`). An end
    ///   that another rule noted is known to `known` alone, and the working bound is most often nearer
    ///   than that: the singleton rows and the doubleton equations move an end out by what the run
    ///   rounded, the latter by a part of what its numbers leave open as well.
"""),
("""        let plain = placed(column: j, atUpper: atUpper)
        guard end.known > 0 else { return plain }
        let reach = Swift.max(reach(ofColumn: j), doubletonLoads[j]?.growth ?? 1)
        if end.known <= coarseEnd / reach { return plain }
        return atUpper ? Swift.min((plain + end.known).nextUp, bound) : Swift.max((plain - end.known).nextDown, bound)
    }
""","""        let plain = placed(column: j, atUpper: atUpper)
        guard end.known > 0 else { return plain }
        if end.known <= coarseEnd / load(ofColumn: j) { return plain }
        return atUpper ? Swift.min((plain + end.open).nextUp, bound) : Swift.max((plain - end.open).nextDown, bound)
    }
"""),
("""            if let takes {
                if xl[column] != takes || xu[column] != takes { setBounds(column: column, lower: takes, upper: takes) }
            } else if tightenedLower || tightenedUpper {
                setBounds(
                    column: column, lower: tightenedLower ? impliedLower : xl[column],
                    upper: tightenedUpper ? impliedUpper : xu[column])
                if let plain {
                    if tightenedLower { notePlainEnd(plain.lower, column: column, isLower: true, known: known.lower) }
                    if tightenedUpper { notePlainEnd(plain.upper, column: column, isLower: false, known: known.upper) }
                }
            }
""","""            if let takes {
                if xl[column] != takes || xu[column] != takes { setBounds(column: column, lower: takes, upper: takes) }
            } else if tightenedLower || tightenedUpper {
                // (An end of rule M1 stands moved out by all that its numbers leave open, and the end of
                // this row can fall between the two: the inner one still counts.)
                let earlier = (
                    lower: standingEnd(column: column, atUpper: false), upper: standingEnd(column: column, atUpper: true)
                )
                setBounds(
                    column: column, lower: tightenedLower ? impliedLower : xl[column],
                    upper: tightenedUpper ? impliedUpper : xu[column])
                if let plain {
                    if tightenedLower {
                        notePlainEnd(plain.lower, column: column, isLower: true, known: known.lower, earlier: earlier.lower)
                    }
                    if tightenedUpper {
                        notePlainEnd(plain.upper, column: column, isLower: false, known: known.upper, earlier: earlier.upper)
                    }
                }
            }
"""),
])

# ---------------------------------------------------------------- MILP
edit('PresolveRules+MILP.swift',[
("""    /// - **Where columns leave (mode `.reduceMILP`) the end of a continuous column is
    ///   written no further in than the numbers of the row give it exactly**
    ///   (`outwardEnd(_:isLower:row:column:coefficient:)`; which ends are replaced is
    ///   decided on the plain values, as above). Half a unit in its last place is nothing
""","""    /// - **Where columns leave (mode `.reduceMILP`) the end of a continuous column is
    ///   written no further in than the numbers of the row give it exactly**
    ///   (`outwardEnd(_:isLower:row:column:coefficient:)`), and an end that its numbers leave more
    ///   open than `coarseEnd` no further in than any numbers give it that these are the doubles of
    ///   (the next point; which ends are replaced is decided on the plain values, as
    ///   above). Half a unit in its last place is nothing
"""),
("""    ///   of the row leave open in that end is noted beside it (`nearDoubt`, 2026-12-25), and the
    ///   engine gets the end as computed where that is little enough (`handedOnEnd`).
""","""    ///   of the row leave open in that end is noted beside it (`nearDoubt`, 2026-12-25), and the
    ///   engine gets the end as computed where that is little enough (`handedOnEnd`).
    /// - **There an end that is known too coarsely is moved out by all that it is not known to**
    ///   (2026-12-28): where `nearDoubt` times the column's largest entry, or the growth of what stands on
    ///   it (`load(ofColumn:)`), is more than `coarseEnd`. The rounding of the run is less than what the
    ///   model's numbers leave open, and an end moved out by that alone can be inside the model's: from
    ///   `0.003·x3 − 7·x6 = −543899999.99325`, which has x3 = 2.25 with x6 = 77700000, the upper end
    ///   of x3 was written as 2.249995867411296, P6 took x6 and the row on the strength of it, and
    ///   the model was "infeasible" (seed 78427 of the review's family; `the_rounding_of_the_run_is_not_enough`,
    ///   `the_working_end_holds` in `verification/lean/OpenEnds.lean`). An end that is still beyond the
    ///   column's other bound is the row's value or no point at all: it stays as computed and is judged as
    ///   such. One that is no longer worth writing (`improves`) leaves the column its own bound. And two
    ///   ends that meet as computed are one value only where what they are open by is within the
    ///   feasibility tolerance in every row of the column (`one_value_is_near_every_point`): elsewhere the
    ///   column keeps both. Nothing is held back from the engine here, because the rows leave: it gets the
    ///   end moved out by less (`handedOnEnd`).
"""),
("""    ///   known too coarsely has none in mode `.boundsOnly` (it is held back, above); in mode
    ///   `.reduceMILP`, where nothing is held back, it stays as the run worked with it
    ///   (`handedOnEnd(column:atUpper:)`).
""","""    ///   known too coarsely has none in mode `.boundsOnly` (it is held back, above); in mode
    ///   `.reduceMILP`, where nothing is held back, the engine gets it moved out by what its numbers
    ///   leave open (`handedOnEnd(column:atUpper:)`).
"""),
("""                all.minimumDoubt += left.minimumDoubt - own.minimumDoubt
                all.maximumDoubt += left.maximumDoubt - own.maximumDoubt
                shift = all
""","""                all.minimumDoubt += left.minimumDoubt - own.minimumDoubt
                all.maximumDoubt += left.maximumDoubt - own.maximumDoubt
                all.minimumOpen += left.minimumOpen - own.minimumOpen
                all.maximumOpen += left.maximumOpen - own.maximumOpen
                shift = all
"""),
("""                minimumDoubt: $0.minimumDoubt - (own?.minimumDoubt ?? 0),
                maximumDoubt: $0.maximumDoubt - (own?.maximumDoubt ?? 0))
""","""                minimumDoubt: $0.minimumDoubt - (own?.minimumDoubt ?? 0),
                maximumDoubt: $0.maximumDoubt - (own?.maximumDoubt ?? 0),
                minimumOpen: $0.minimumOpen - (own?.minimumOpen ?? 0),
                maximumOpen: $0.maximumOpen - (own?.maximumOpen ?? 0))
"""),
("""        // Mode `.reduceMILP`: the ends as near as the numbers of the run have them, and what each
        // is known to.
        var near = (lower: lower, upper: upper)
        var known = (lower: 0.0, upper: 0.0)
        if removing && !isInteger[column] {
            if lowerReplaced {
                near.lower = nearEnd(isLower: true, row: row, column: column, coefficient: coefficient, others: others)
                known.lower = nearDoubt(
                    of: lower, isLower: true, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
            }
            if upperReplaced {
                near.upper = nearEnd(isLower: false, row: row, column: column, coefficient: coefficient, others: others)
                known.upper = nearDoubt(
                    of: upper, isLower: false, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
            }
            let plain = (lower: lower, upper: upper)
            if lowerReplaced {
                lower = outwardEnd(lower, isLower: true, row: row, column: column, coefficient: coefficient)
                // (A side known to nothing gives no end: the column keeps its own.)
                if !(lower > xl[column]) { (lower, lowerReplaced, replaced) = (xl[column], false, replaced - 1) }
            }
            if upperReplaced {
                upper = outwardEnd(upper, isLower: false, row: row, column: column, coefficient: coefficient)
                if !(upper < xu[column]) { (upper, upperReplaced, replaced) = (xu[column], false, replaced - 1) }
            }
            guard replaced > 0 else { return 0 }
            if plain.lower >= plain.upper && lower < upper {
                // Only the rounding lies between the two ends: one value, the column's own
                // end where the row gave only the other one.
""","""        // Mode `.reduceMILP`: the ends as near as the numbers of the run have them, and what each
        // is known to, in two measures (`PlainEnd.known`, `PlainEnd.open`).
        var near = (lower: lower, upper: upper)
        var known = (lower: 0.0, upper: 0.0)
        var open = (lower: 0.0, upper: 0.0)
        if removing && !isInteger[column] {
            if lowerReplaced {
                near.lower = nearEnd(isLower: true, row: row, column: column, coefficient: coefficient, others: others)
                (known.lower, open.lower) = nearDoubt(
                    of: lower, isLower: true, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
            }
            if upperReplaced {
                near.upper = nearEnd(isLower: false, row: row, column: column, coefficient: coefficient, others: others)
                (known.upper, open.upper) = nearDoubt(
                    of: upper, isLower: false, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
            }
            let plain = (lower: lower, upper: upper)
            let load = load(ofColumn: column)
            // What an end is known to where it is too coarse to work with as the run rounded it.
            let coarse = tightensWhereItRemoves ? coarseEnd / load : .infinity
            if lowerReplaced {
                lower = outwardEnd(lower, isLower: true, row: row, column: column, coefficient: coefficient)
                if known.lower > coarse {
                    let moved = (plain.lower - known.lower).nextDown
                    // (Still beyond the other bound: the row's value or no point, judged below.)
                    if moved <= xu[column] { lower = improves(moved, column: column, isLower: true) ? moved : xl[column] }
                }
                // (A side known to nothing gives no end: the column keeps its own.)
                if !(lower > xl[column]) { (lower, lowerReplaced, replaced) = (xl[column], false, replaced - 1) }
            }
            if upperReplaced {
                upper = outwardEnd(upper, isLower: false, row: row, column: column, coefficient: coefficient)
                if known.upper > coarse {
                    let moved = (plain.upper + known.upper).nextUp
                    if moved >= xl[column] { upper = improves(moved, column: column, isLower: false) ? moved : xu[column] }
                }
                if !(upper < xu[column]) { (upper, upperReplaced, replaced) = (xu[column], false, replaced - 1) }
            }
            guard replaced > 0 else { return 0 }
            if plain.lower >= plain.upper && lower < upper && Swift.max(open.lower, open.upper) * load <= feasibility {
                // Only the rounding lies between the two ends, and no row can tell the values
                // between them apart: one value, the column's own
                // end where the row gave only the other one.
"""),
("""                if lowerReplaced { notePlainEnd(near.lower, column: column, isLower: true, known: known.lower) }
                if upperReplaced { notePlainEnd(near.upper, column: column, isLower: false, known: known.upper) }
""","""                if lowerReplaced {
                    notePlainEnd(near.lower, column: column, isLower: true, known: known.lower, open: open.lower)
                }
                if upperReplaced {
                    notePlainEnd(near.upper, column: column, isLower: false, known: known.upper, open: open.upper)
                }
"""),
("""        let doubt = numeratorDoubt(
            value, isLower: isLower, row: row, column: column, coefficient: coefficient, doubts: &doubts)
        func distance(_ doubt: Double) -> Double {
            (outwardEnd(value, isLower: isLower, row: row, column: column, coefficient: coefficient, doubt: doubt) - value)
                .magnitude
        }
        let inside = distance(doubt.inside)
        return EndDoubt(inside: inside, outside: doubt.outside == doubt.inside ? inside : distance(doubt.outside))
    }

    /// Mode `.reduceMILP`: how far the end that `nearEnd` gives for `value` may lie from the one
    /// that the numbers of the model give, for `notePlainEnd(_:column:isLower:known:)`: what the
    /// numbers of the row leave open in it (`endDoubt`), and what the noted ends of the other
    /// columns are known to, each times its entry, over |a| (`the_next_end_is_known_to_the_sum` in
    /// `verification/lean/KnownEnds.lean`). O(1) with `doubts`, and a walk of the row without.
    private func nearDoubt(
        of value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, others: PlainShift?,
        doubts: inout RowDoubts?
    ) -> Double {
        let own = endDoubt(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts).inside
        guard let others else { return own }
        let theirs = (a > 0) != isLower ? others.minimumDoubt : others.maximumDoubt
        // (A difference of two sums: a part of it that has left can leave a rounding below 0.)
        return own + Swift.max(0, theirs) / a.magnitude
    }
""","""        let doubt = numeratorDoubt(
            value, isLower: isLower, row: row, column: column, coefficient: coefficient, doubts: &doubts)
        func distance(_ doubt: Double) -> Double {
            (outwardEnd(value, isLower: isLower, row: row, column: column, coefficient: coefficient, doubt: doubt) - value)
                .magnitude
        }
        let inside = distance(doubt.inside)
        return EndDoubt(inside: inside, outside: doubt.outside == doubt.inside ? inside : distance(doubt.outside))
    }

    /// Mode `.reduceMILP`: how far the end that `nearEnd` gives for `value` may lie from the one
    /// that the numbers of the model give, for `notePlainEnd`, in two measures. `known`: what the
    /// numbers of the row leave open in it (`endDoubt`), and what the noted ends of the other
    /// columns are known to, each times its entry, over |a| (`the_next_end_is_known_to_the_sum` in
    /// `verification/lean/KnownEnds.lean`). `open`: the same with half a unit for each number that was
    /// rounded (`halfUnits`, `PlainEnd.open`), and with what the operations of `nearEnd` round: the
    /// activity of the other columns to nearest, once more where their noted ends move it, and
    /// the difference and the quotient, a unit of the end each at most. O(1) with `doubts`, and a walk of
    /// the row without.
    private func nearDoubt(
        of value: Double, isLower: Bool, row: Int, column: Int, coefficient a: Double, others: PlainShift?,
        doubts: inout RowDoubts?
    ) -> (known: Double, open: Double) {
        let own = endDoubt(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts).inside
        let fromUpperSide = (a > 0) != isLower
        let bounds = (lower: xl[column], upper: xu[column])
        let rest =
            fromUpperSide
            ? activity.minActivity(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
            : activity.maxActivity(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
        let outer =
            fromUpperSide
            ? activity.minActivityBelow(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
            : activity.maxActivityAbove(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
        var halves = halfUnits(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        halves += (rest - outer).magnitude
        if let others, (fromUpperSide ? others.minimum : others.maximum) != 0 { halves += 0.5 * rest.ulp }
        let moved = outwardEnd(value, isLower: isLower, row: row, column: column, coefficient: a, doubt: halves)
        let open = (moved - value).magnitude + 2 * value.ulp
        guard let others else { return (own, open) }
        // (A difference of two sums: a part of it that has left can leave a rounding below 0.)
        let theirs = Swift.max(0, fromUpperSide ? others.minimumDoubt : others.maximumDoubt)
        let theirOpen = Swift.max(0, fromUpperSide ? others.minimumOpen : others.maximumOpen)
        return (own + theirs / a.magnitude, open + theirOpen / a.magnitude)
    }
"""),
("""        /// The same over the ends in the greatest activity.
        var maximumDoubt = 0.0
    }
""","""        /// The same over the ends in the greatest activity.
        var maximumDoubt = 0.0
        /// `minimumDoubt` and `maximumDoubt` with `PlainEnd.open` for `PlainEnd.known`.
        var minimumOpen = 0.0
        var maximumOpen = 0.0
    }
"""),
("""        let lowDoubt = a.magnitude * plainDoubt(column: k, atUpper: false)
        let highDoubt = a.magnitude * plainDoubt(column: k, atUpper: true)
        // The least activity has a column with a positive entry at its lower bound.
        return a > 0
            ? PlainShift(minimum: a * low, maximum: a * high, minimumDoubt: lowDoubt, maximumDoubt: highDoubt)
            : PlainShift(minimum: a * high, maximum: a * low, minimumDoubt: highDoubt, maximumDoubt: lowDoubt)
    }

    /// What the end that the working lower or upper (`atUpper`) bound of column `k` was moved out
    /// from is known to (`PlainEnd.known`); 0 where the bound has no such end. O(1).
    func plainDoubt(column k: Int, atUpper: Bool) -> Double {
        guard let end = atUpper ? plainUpperEnds[k] : plainLowerEnds[k], end.written == (atUpper ? xu[k] : xl[k]) else { return 0 }
        return end.known
    }
""","""        let lowDoubt = a.magnitude * plainDoubt(column: k, atUpper: false)
        let highDoubt = a.magnitude * plainDoubt(column: k, atUpper: true)
        let lowOpen = a.magnitude * plainOpen(column: k, atUpper: false)
        let highOpen = a.magnitude * plainOpen(column: k, atUpper: true)
        // The least activity has a column with a positive entry at its lower bound.
        return a > 0
            ? PlainShift(
                minimum: a * low, maximum: a * high, minimumDoubt: lowDoubt, maximumDoubt: highDoubt,
                minimumOpen: lowOpen, maximumOpen: highOpen)
            : PlainShift(
                minimum: a * high, maximum: a * low, minimumDoubt: highDoubt, maximumDoubt: lowDoubt,
                minimumOpen: highOpen, maximumOpen: lowOpen)
    }

    /// What the end that the working lower or upper (`atUpper`) bound of column `k` was moved out
    /// from is known to (`PlainEnd.known`); 0 where the bound has no such end. O(1).
    func plainDoubt(column k: Int, atUpper: Bool) -> Double {
        guard let end = atUpper ? plainUpperEnds[k] : plainLowerEnds[k], end.written == (atUpper ? xu[k] : xl[k]) else { return 0 }
        return end.known
    }

    /// `plainDoubt(column:atUpper:)` with `PlainEnd.open`. O(1).
    func plainOpen(column k: Int, atUpper: Bool) -> Double {
        guard let end = atUpper ? plainUpperEnds[k] : plainLowerEnds[k], end.written == (atUpper ? xu[k] : xl[k]) else { return 0 }
        return end.open
    }
"""),
("""            all.minimumDoubt += part.minimumDoubt
            all.maximumDoubt += part.maximumDoubt
        }
        return all
""","""            all.minimumDoubt += part.minimumDoubt
            all.maximumDoubt += part.maximumDoubt
            all.minimumOpen += part.minimumOpen
            all.maximumOpen += part.maximumOpen
        }
        return all
"""),
])
