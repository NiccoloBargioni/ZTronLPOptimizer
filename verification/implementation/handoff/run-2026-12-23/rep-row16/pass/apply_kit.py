"""apply_kit.py <PKG> <base> [--switch]: writes the repair of row 16 into the lane's sources, from the
unchanged files of S/base. With --switch a temporary environment switch for the measurement of the variants
(ZZROW16 = off | naive | hard, ZZFRAC = a factor on the limit) goes in as well; it is not in the kit."""
import io, sys
P, B = sys.argv[1], sys.argv[2]
switch = '--switch' in sys.argv
M = '/Sources/ZTronLPCore/Model/'
def load(n): return io.open(B + M + n, encoding='utf-8').read()
def save(n, s): io.open(P + M + n, 'w', encoding='utf-8').write(s)
def sub(s, old, new, what):
    assert s.count(old) == 1, (what, s.count(old))
    return s.replace(old, new)

# ---------------------------------------------------------------- the workspace
w = load('PresolveWorkspace.swift')
w = sub(w, '''    /// (`placed(column:atUpper:)`), where rule M1 computes the next end for the engine
    /// (`plainShift(row:)`), and, in mode `.boundsOnly`, handed to the engine once the passes have
    /// ended (`handOnPlainEnds()`).
''', '''    /// (`placed(column:atUpper:)`), where rule M1 computes the next end for the engine
    /// (`plainShift(row:)`), and handed to the engine once the passes have ended
    /// (`handOnPlainEnds()`).
''', 'doc of the dictionaries')
w = sub(w, '''        /// The end as it was computed.
        var plain: Double
    }
''', '''        /// The end as it was computed.
        var plain: Double
        /// By how much `plain` may lie inside the end that the numbers of the model give, in the
        /// units of the column: what the numbers of its row leave open, and what the ends it was
        /// computed from are known to. What the operations of `nearEnd` round themselves is not in
        /// it, nor in what mode `.boundsOnly` reads against the same limit: a bound on it would keep
        /// back ends that are exact (seed 69954 of the family in `ReviewMPR03GroupTests` has the
        /// end (−4000 + 4000) / 0.001). Kept in mode `.reduceMILP`, where every end is noted
        /// (`handedOnEnd(column:atUpper:)` reads it). 0 in mode `.boundsOnly`, where rule M1 notes
        /// only an end that is known well enough to be handed on as it is.
        var known = 0.0
        /// Whether the run did not take this end: `written` is the bound that the column had, and the
        /// end as computed is not better than it by more than it is known to (a doubleton equation,
        /// `doubletonBounds(_:)`). The engine gets no such end (`handedOnEnd(column:atUpper:)`).
        var isKept = false
    }
''', 'PlainEnd')
w = sub(w, '''    /// (a coarse end is held back from the engine, `hold`).
    /// Nothing in mode `.full`, which owes a basis with every column on a bound of the problem
    /// it came from. O(column length), and O(rows) at the first call.
    mutating func notePlainEnd(_ plain: Double, column: Int, isLower: Bool) {
        guard tightensWhereItRemoves || !removing else { return }
        let written = isLower ? xl[column] : xu[column]
        guard plain.isFinite, written.isFinite, plain != written else { return }
        var end = PlainEnd(written: written, plain: plain)
        // Two ends behind one bound: the inner one is where the column has to stop.
        if let other = isLower ? plainLowerEnds[column] : plainUpperEnds[column], other.written == written {
            end.plain = isLower ? Swift.max(plain, other.plain) : Swift.min(plain, other.plain)
        }
''', '''    /// (a coarse end is held back from the engine, `hold`). In mode `.reduceMILP` every end is
    /// noted, with what it is known to (`known`), and `handOnPlainEnds()` judges it; an end that was
    /// written as it was computed is noted there too where it is known to something, for the ends
    /// that are computed from it.
    /// Nothing in mode `.full`, which owes a basis with every column on a bound of the problem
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
''', 'notePlainEnd')
w = sub(w, '''        return Swift.min(Swift.max(end.plain, xl[column]), xu[column])
    }

    /// Mode `.boundsOnly`: gives every continuous column whose working bound stands moved outward
    /// (`notePlainEnd`) the end it was moved out from, as the bound that the engine gets.
''', '''        return Swift.min(Swift.max(end.plain, xl[column]), xu[column])
    }

@@HANDEDON@@
    /// Gives every continuous column whose working bound stands moved outward (`notePlainEnd`)
    /// the end it was moved out from, as the bound that the engine gets
    /// (`handedOnEnd(column:atUpper:)`). In modes `.boundsOnly` and `.reduceMILP`.
''', 'handOn doc head')
handed = '''    /// The bound that the engine gets for the lower or upper end of the continuous column
    /// `column`: the working bound, or the end that it was moved out from where that one is known
    /// well enough.
    ///
    /// - **As it was computed** (`placed(column:atUpper:)`), where what it is known to, times the
    ///   largest entry of the column, is at most `coarseEnd`, in every row that reads the column,
    ///   the rows that have left included, and in the columns that stand on it through a doubleton
    ///   equation (`DoubletonLoad.growth`). It is the limit at which rule M1 keeps an end from the
    ///   engine in mode `.boundsOnly`. No row misses more by such an end than a hundredth of the
    ///   feasibility tolerance.
    /// - **Moved out by what it is known to**, where it is known less well, and never outside the
    ///   working bound. An end as computed can be too far in by what its numbers leave open: with
    ///   `0.3·x3 + 3·x4 ≤ 23310000000.1125` and `15·x3 + 2·x4 = 15540000005.625` the ends of x3 are
    ///   known to 5e-5, and x3 ≥ 0.37493337 beside x4 ≤ 7770000000.0005 left the engine without a
    ///   point, where the working ends, 1.3e-7 and one unit in the last place further out, have the
    ///   optimum (seed 94423 of the family in `ReviewMPR03GroupTests`). What the run has moved an
    ///   end out by is what was rounded in the run, which is less than what the numbers of the model
    ///   leave open: so such an end is the working bound itself, but where it was read from an end
    ///   that is out by its own rounding.
    /// - **The bound that the column had**, where the run kept it (`PlainEnd.isKept`). An end that is
    ///   better by less than it is known to is none to the run, and none to the engine. Handed on,
    ///   0.010101020000009148 for the own bound 0.01010102 of a column was multiplied by 1e8 in a
    ///   presolve of the reduced problem, whose whole column then had to be 2 and not 1: 3.3567 for
    ///   0.4192 (seed 64504).
    ///
    /// The limit was measured on that family (2026-12-25, specification §13.17 item 100 (g)). On all
    /// of its 122,400 models, at a hundredth of the tolerance 16 answers behind `presolve: .reduce`
    /// move, each of them nearer to the exact optimum (the furthest from −7.81 to −3.27), and no
    /// status does; at the whole tolerance 10 more move, by at most 5.1e-8 of the optimum, and none
    /// is lost. Further out, measured on the models that move where every end is handed on as
    /// computed, seed 5911 loses its proof between 3 and 10 tolerances, and seed 94423 its point
    /// between 100 and 1000.
    ///
    /// What the end is still off by in the objective is its cost times what it is known to
    /// (`the_end_as_computed_is_worth_what_it_is_known_to` in `verification/lean/KnownEnds.lean`, with
    /// `a_point_misses_by_no_more_than_the_limit` and `never_outside_the_working_end` for the rest).
    /// O(column length) where an end is noted with something it is known to, O(1) elsewhere.
    func handedOnEnd(column j: Int, atUpper: Bool) -> Double {
        let bound = atUpper ? xu[j] : xl[j]
        guard let end = atUpper ? plainUpperEnds[j] : plainLowerEnds[j], end.written == bound, !end.isKept else {
            return bound
        }
        let plain = placed(column: j, atUpper: atUpper)
        guard end.known > 0 else { return plain }
@@SWITCH@@        let reach = Swift.max(reach(ofColumn: j), doubletonLoads[j]?.growth ?? 1)
        if end.known <= @@FRAC@@coarseEnd / reach { return plain }
@@HARD@@        return atUpper ? Swift.min((plain + end.known).nextUp, bound) : Swift.max((plain - end.known).nextDown, bound)
    }
'''
handed = handed.replace('@@SWITCH@@', '        if Self.zzWay == "naive" { return plain }\n' if switch else '')
handed = handed.replace('@@FRAC@@', 'Self.zzFraction * ' if switch else '')
handed = handed.replace('@@HARD@@', '        if Self.zzWay == "hard" { return bound }\n' if switch else '')
w = w.replace('@@HANDEDON@@\n', handed + '\n')
w = sub(w, '''            var lower = placed(column: j, atUpper: false)
            var upper = placed(column: j, atUpper: true)
            guard lower != xl[j] || upper != xu[j] else { continue }
''', '''            var lower = handedOnEnd(column: j, atUpper: false)
            var upper = handedOnEnd(column: j, atUpper: true)
            guard lower != xl[j] || upper != xu[j] else { continue }
''', 'handOn body')
w = sub(w, '''    /// Two ends that pass each other are one value, their midpoint: the rounding of the run is
    /// all that lies between them, since rule M1 notes no end that is known less well than a
    /// hundredth of the tolerance, and the midpoint is as near to every point as either end
    /// (`the_midpoint_is_near_every_point`). The crossing is not compared with what the two ends
    /// are known to. O(noted ends), plus one walk of each column that moves.
''', '''    /// In mode `.reduceMILP` the reduced problem had such ends as well, and the search behind
    /// `presolve: .reduce` answered −15.52 for −9.3 (seed 47958) and −7.81 for −3.27 (69954) until
    /// 2026-12-25, when they were handed on there too (item 100 (g)).
    ///
    /// Two ends that pass each other are one value, their midpoint: the rounding of the run is
    /// all that lies between them, since an end that is known less well than a hundredth of the
    /// tolerance is not noted (mode `.boundsOnly`) or is moved out by what it is known to first
    /// (mode `.reduceMILP`), and the midpoint is as near to every point as either end
    /// (`the_midpoint_is_near_every_point`). The crossing is not compared with what the two ends
    /// are known to. O(noted ends), plus one walk of each column that is noted.
''', 'handOn doc crossing')
w = sub(w, '''            // The ends the row gives as computed, where the ones it gives are moved out.
            var plain: (lower: Double, upper: Double)? = nil
''', '''            // The ends the row gives as computed, where the ones it gives are moved out, and what
            // each of them is known to.
            var plain: (lower: Double, upper: Double)? = nil
            var known = (lower: 0.0, upper: 0.0)
''', 'singleton plain')
w = sub(w, '''            let tightenedLower = impliedLower > xl[column]
            let tightenedUpper = impliedUpper < xu[column]
            if let takes {
''', '''            let tightenedLower = impliedLower > xl[column]
            let tightenedUpper = impliedUpper < xu[column]
            if let plain {
                var doubts: RowDoubts?
                if tightenedLower, plain.lower.isFinite {
                    known.lower = endDoubt(
                        plain.lower, isLower: true, row: i, column: column, coefficient: coefficient, doubts: &doubts).inside
                }
                if tightenedUpper, plain.upper.isFinite {
                    known.upper = endDoubt(
                        plain.upper, isLower: false, row: i, column: column, coefficient: coefficient, doubts: &doubts).inside
                }
            }
            if let takes {
''', 'singleton known')
w = sub(w, '''                    if tightenedLower { notePlainEnd(plain.lower, column: column, isLower: true) }
                    if tightenedUpper { notePlainEnd(plain.upper, column: column, isLower: false) }
''', '''                    if tightenedLower { notePlainEnd(plain.lower, column: column, isLower: true, known: known.lower) }
                    if tightenedUpper { notePlainEnd(plain.upper, column: column, isLower: false, known: known.upper) }
''', 'singleton notes')
w = sub(w, '''        // The ends it does hand on: as the numbers give them, where the run worked with them
        // moved outward (mode `.boundsOnly`; nothing where there is none).
        if !removing { handOnPlainEnds() }
''', '''        // The ends it does hand on: as the numbers give them, where the run worked with them
        // moved outward and they are known well enough (modes `.boundsOnly` and `.reduceMILP`;
        // nothing where there is none).
        if @@RUN@@ { handOnPlainEnds() }
'''.replace('@@RUN@@', '!removing || tightensWhereItRemoves && Self.zzWay != "off"' if switch else '!removing || tightensWhereItRemoves'), 'runPasses')
if switch:
    head = "/// The state the presolve rules work on. A struct of arrays: `Sendable` by construction.\n"
    w = sub(w, head, '''import Foundation
extension PresolveWorkspace {
    nonisolated(unsafe) static var zzWay = ProcessInfo.processInfo.environment["ZZROW16"] ?? "kit"
    nonisolated(unsafe) static var zzFraction = Double(ProcessInfo.processInfo.environment["ZZFRAC"] ?? "1") ?? 1
}

''' + head, 'switch')
save('PresolveWorkspace.swift', w)

# ---------------------------------------------------------------- rule M1
r = load('PresolveRules+MILP.swift')
r = sub(r, '''        let own = shift.map { _ in plainTerm(column: column, coefficient: coefficient) }
        defer {
            if let own, var all = shift {
                let left = plainTerm(column: column, coefficient: coefficient)
                all.minimum += left.minimum - own.minimum
                all.maximum += left.maximum - own.maximum
                shift = all
            }
        }
        let others = shift.map { PlainShift(minimum: $0.minimum - (own?.minimum ?? 0), maximum: $0.maximum - (own?.maximum ?? 0)) }
''', '''        let own = shift.map { _ in plainTerm(column: column, coefficient: coefficient) }
        defer {
            if let own, var all = shift {
                let left = plainTerm(column: column, coefficient: coefficient)
                all.minimum += left.minimum - own.minimum
                all.maximum += left.maximum - own.maximum
                all.minimumDoubt += left.minimumDoubt - own.minimumDoubt
                all.maximumDoubt += left.maximumDoubt - own.maximumDoubt
                shift = all
            }
        }
        let others = shift.map {
            PlainShift(
                minimum: $0.minimum - (own?.minimum ?? 0), maximum: $0.maximum - (own?.maximum ?? 0),
                minimumDoubt: $0.minimumDoubt - (own?.minimumDoubt ?? 0),
                maximumDoubt: $0.maximumDoubt - (own?.maximumDoubt ?? 0))
        }
''', 'tighten others')
r = sub(r, '''        // Mode `.reduceMILP`: the ends as near as the numbers of the run have them.
        var near = (lower: lower, upper: upper)
        if removing && !isInteger[column] {
            if lowerReplaced {
                near.lower = nearEnd(isLower: true, row: row, column: column, coefficient: coefficient, others: others)
            }
            if upperReplaced {
                near.upper = nearEnd(isLower: false, row: row, column: column, coefficient: coefficient, others: others)
            }
''', '''        // Mode `.reduceMILP`: the ends as near as the numbers of the run have them, and what each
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
''', 'tighten near')
r = sub(r, '''                if lowerReplaced { notePlainEnd(near.lower, column: column, isLower: true) }
                if upperReplaced { notePlainEnd(near.upper, column: column, isLower: false) }
''', '''                if lowerReplaced { notePlainEnd(near.lower, column: column, isLower: true, known: known.lower) }
                if upperReplaced { notePlainEnd(near.upper, column: column, isLower: false, known: known.upper) }
''', 'tighten notes')
r = sub(r, '''    private func endDoubt(
        _ value: Double, isLower: Bool,''', '''    func endDoubt(
        _ value: Double, isLower: Bool,''', 'endDoubt private')
r = sub(r, '''        let inside = distance(doubt.inside)
        return EndDoubt(inside: inside, outside: doubt.outside == doubt.inside ? inside : distance(doubt.outside))
    }
''', '''        let inside = distance(doubt.inside)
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
''', 'nearDoubt')
r = sub(r, '''        /// Never negative: the least activity only rises.
        var minimum = 0.0
        /// Never positive.
        var maximum = 0.0
    }
''', '''        /// Never negative: the least activity only rises.
        var minimum = 0.0
        /// Never positive.
        var maximum = 0.0
        /// What those ends are known to (`PlainEnd.known`), each times the magnitude of its entry,
        /// summed over the ends in the least activity. Never negative.
        var minimumDoubt = 0.0
        /// The same over the ends in the greatest activity.
        var maximumDoubt = 0.0
    }
''', 'PlainShift')
r = sub(r, '''        let low = plainOffset(column: k, atUpper: false)
        let high = plainOffset(column: k, atUpper: true)
        // The least activity has a column with a positive entry at its lower bound.
        return a > 0
            ? PlainShift(minimum: a * low, maximum: a * high) : PlainShift(minimum: a * high, maximum: a * low)
    }
''', '''        let low = plainOffset(column: k, atUpper: false)
        let high = plainOffset(column: k, atUpper: true)
        let lowDoubt = a.magnitude * plainDoubt(column: k, atUpper: false)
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
''', 'plainTerm')
r = sub(r, '''            all.minimum += part.minimum
            all.maximum += part.maximum
        }
        return all
''', '''            all.minimum += part.minimum
            all.maximum += part.maximum
            all.minimumDoubt += part.minimumDoubt
            all.maximumDoubt += part.maximumDoubt
        }
        return all
''', 'plainShift')

r = sub(r, '''    ///   (`HPresolve::updateColImpliedBounds`). A rule that puts the column on such an end puts
    ///   it on the end as computed (`nearEnd`, `placed(column:atUpper:)`): the distance is
    ///   nothing to a row and 3.7e-4 of the objective behind a cost of 30,000.
''', '''    ///   (`HPresolve::updateColImpliedBounds`). A rule that puts the column on such an end puts
    ///   it on the end as computed (`nearEnd`, `placed(column:atUpper:)`): the distance is
    ///   nothing to a row and 3.7e-4 of the objective behind a cost of 30,000. What the numbers
    ///   of the row leave open in that end is noted beside it (`nearDoubt`, 2026-12-25), and the
    ///   engine gets the end as computed where that is little enough (`handedOnEnd`).
''', 'tighten doc 1')
r = sub(r, '''    ///   is kept beside the working one and replaces it when the passes are over. An end that is
    ///   known too coarsely has none (it is held back, above).
''', '''    ///   is kept beside the working one and replaces it when the passes are over. An end that is
    ///   known too coarsely has none in mode `.boundsOnly` (it is held back, above); in mode
    ///   `.reduceMILP`, where nothing is held back, it stays as the run worked with it
    ///   (`handedOnEnd(column:atUpper:)`).
''', 'tighten doc 2')
r = sub(r, '''    /// O(column length + row length) when a bound is replaced, O(1) otherwise. In mode
    /// `.boundsOnly` the row is walked for its doubts (`numeratorDoubt`); a caller that walks the
    /// row itself keeps them from one entry to the next in `doubts`, and the row is then walked
    /// for them once. A row that has a column with a noted end is walked once more, at a
    /// continuous column, for what those ends move its activity by (`plainShift(row:)`); a
    /// caller that walks the row keeps that in `shift` in the same way.
''', '''    /// O(column length + row length) when a bound is replaced, O(1) otherwise. The row is walked
    /// for its doubts (`numeratorDoubt`); a caller that walks the row itself keeps them from one
    /// entry to the next in `doubts`, and the row is then walked for them once. A row that has a
    /// column with a noted end is walked once more, at a continuous column, for what those ends
    /// move its activity by (`plainShift(row:)`); a caller that walks the row keeps that in
    /// `shift` in the same way.
''', 'tighten doc 3')
r = sub(r, '''    ///   the column are written.
    func outwardEnd(''', '''    ///   the column are written.
    func outwardEnd(''', 'outwardEnd stays')
save('PresolveRules+MILP.swift', r)

# ---------------------------------------------------------------- the doubleton equations
d = load('PresolveRules+Doubleton.swift')
d = sub(d, '''        var plainLower: Double? = nil
        /// The same for the upper end.
        var plainUpper: Double? = nil
    }
''', '''        var plainLower: Double? = nil
        /// The same for the upper end.
        var plainUpper: Double? = nil
        /// What `plainLower` and `plainUpper` are known to (`PlainEnd.known`).
        var knownLower = 0.0
        var knownUpper = 0.0
    }
''', 'DoubletonBounds')
d = sub(d, '''        /// The end as the numbers of the run have it.
        var plain: Double
''', '''        /// The end as the numbers of the run have it.
        var plain: Double
        /// How far `plain` may lie from the end that the numbers of the model give.
        var known = 0.0
''', 'SuppliedEnd')
d = sub(d, '''                let kept = doubleton.keptCoefficient.magnitude
                let stored = storedRounding(doubleton, bound: bound)
''', '''                let kept = doubleton.keptCoefficient.magnitude
                let stored = storedRounding(doubleton, bound: bound)
                end.known =
                    rounding
                    + (stored + doubleton.removedCoefficient.magnitude * plainDoubt(column: j, atUpper: !ofLower)) / kept
''', 'end known')
d = sub(d, '''        var plain: (lower: Double?, upper: Double?) = (nil, nil)
''', '''        var plain: (lower: Double?, upper: Double?) = (nil, nil)
        var known = (lower: 0.0, upper: 0.0)
''', 'plain')
d = sub(d, '''                if !isInteger[k] { plain.lower = end.plain }
''', '''                if !isInteger[k] { (plain.lower, known.lower) = (end.plain, end.known) }
''', 'plain.lower')
d = sub(d, '''                if !isInteger[k] { plain.upper = end.plain }
''', '''                if !isInteger[k] { (plain.upper, known.upper) = (end.plain, end.known) }
''', 'plain.upper')
d = sub(d, '''            lowerRounding: lowerRounding, upperRounding: upperRounding, plainLower: plain.lower, plainUpper: plain.upper)
''', '''            lowerRounding: lowerRounding, upperRounding: upperRounding, plainLower: plain.lower, plainUpper: plain.upper,
            knownLower: known.lower, knownUpper: known.upper)
''', 'result')
d = sub(d, '''        if let plain = bounds.plainLower, plan.lower == bounds.lower { notePlainEnd(plain, column: k, isLower: true) }
        if let plain = bounds.plainUpper, plan.upper == bounds.upper { notePlainEnd(plain, column: k, isLower: false) }
''', '''        if let plain = bounds.plainLower, plan.lower == bounds.lower {
            notePlainEnd(
                plain, column: k, isLower: true, known: bounds.knownLower, isKept: !bounds.lowerFromRemoved)
        }
        if let plain = bounds.plainUpper, plan.upper == bounds.upper {
            notePlainEnd(
                plain, column: k, isLower: false, known: bounds.knownUpper, isKept: !bounds.upperFromRemoved)
        }
''', 'notes')
d = sub(d, '''    ///   column is then basic and no bound of it has to be named. The lower end where
    ///   both are the removed column's.
''', '''    ///   column is then basic and no bound of it has to be named. The lower end where
    ///   both are the removed column's. (The record has the ends that the run worked with.
    ///   Two of them a few units in the last place apart can be one value in the reduced
    ///   problem of mode `.reduceMILP`, which has the ends as they were computed
    ///   (`PresolveWorkspace.handOnPlainEnds()`): the status is `.fixed` there.)
''', 'the fixed case behind the hand-on')
save('PresolveRules+Doubleton.swift', d)

# ---------------------------------------------------------------- words only
e = load('PresolveRules+EndDoubt.swift')
e = sub(e, '''// integer column is given that room too (since the repair of finding 4 of item 89), and a side
// that substitutions have moved asks for what they left open in it. The end of a continuous
// column is given what was rounded in the run and no more there: that end is handed to the
// engine and to the rules that put a column on a bound, and room for what the model's own
// numbers leave open is then paid at the column's cost (measured on 40,800 models of the group
// review's family: 14 answers moved, among them −9.40925 for −9.4 behind a cost of 1e12).
''', '''// integer column is given that room too (since the repair of finding 4 of item 89), and a side
// that substitutions have moved asks for what they left open in it. The end of a continuous
// column is given what was rounded in the run and no more there: a rule can put the column on that
// end, or an engine, and room for what the model's own numbers leave open is then paid at the
// column's cost (measured on 40,800 models of the group review's family: 14 answers moved, among
// them −9.40925 for −9.4 behind a cost of 1e12). What they leave open is computed there too, since
// 2026-12-25, and kept beside the end (`PlainEnd.known`): it says whether the engine gets the end
// as it was computed or as the run worked with it (`handedOnEnd(column:atUpper:)`).
''', 'EndDoubt header')
save('PresolveRules+EndDoubt.swift', e)
v = load('PresolveVerdict.swift')
v = sub(v, '''    /// than a few of its last places (`doubletonBounds(_:)`); rule M1 reads the limit in the
    /// rows, over the largest entry of the column, and in mode `.boundsOnly` hands no continuous
    /// end on that is known to more (`tighten(row:column:coefficient:doubts:)`).
''', '''    /// than a few of its last places (`doubletonBounds(_:)`); rule M1 reads the limit in the
    /// rows, over the largest entry of the column, and in mode `.boundsOnly` hands no continuous
    /// end on that is known to more (`tighten(row:column:coefficient:doubts:)`). In mode
    /// `.reduceMILP` the engine gets no end as it was computed that is known to more, read in the
    /// rows in the same way (`handedOnEnd(column:atUpper:)`).
''', 'coarseEnd doc')
save('PresolveVerdict.swift', v)
print('written', '(with the switch)' if switch else '')
