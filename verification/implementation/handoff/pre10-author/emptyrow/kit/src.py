import sys
root = '/private/tmp/claude-501/s/917492272677/scratchpad/pre10/pkg/'
stub = len(sys.argv) > 1 and sys.argv[1] == 'stub'

def edit(path, pairs):
    text = open(root + path).read()
    for old, new in pairs:
        assert text.count(old) == 1, (path, old[:70], text.count(old))
        text = text.replace(old, new)
    open(root + path, 'w').write(text)

body = ('''        relativeEmptyRowTolerance(row: row, side: side)   // RED STUB: the tolerance before the revision
''' if stub else '''        let relative = relativeEmptyRowTolerance(row: row, side: side)
        guard let explained = roundingEmptyRowTolerance(row: row, side: side) else { return relative }
        return Swift.min(relative, explained)
''')

edit('Sources/ZTronLPCore/Model/PresolveWorkspace.swift', [
('''    /// Magnitude moved into both bounds of each row by substituted columns. With the row's
    /// two numbers below it is what the empty-row feasibility check and P1's verdict scale
    /// their tolerance by, one side at a time (`shift(row:side:)`).
    var rowShift: [Double]
''', '''    /// Magnitude moved into both bounds of each row by substituted columns. With the row's
    /// two numbers below it is the size the empty-row feasibility check and P1's verdict
    /// read, one side at a time (`shift(row:side:)`): P1 scales its tolerance by it, and the
    /// empty-row check takes from it the relative limit of its tolerance and the rounding
    /// floor of the side (`emptyRowTolerance(row:side:)`).
    var rowShift: [Double]
'''),
('''    /// `+∞` reads "not known": P3 takes no such row. No NaN ever enters the two arrays.
''', '''    /// `+∞` reads "not known": P3 takes no such row, and the empty-row check judges such a
    /// side by its relative tolerance alone. No NaN ever enters the two arrays.
'''),
('''    /// way, or it must keep its rows from P3: a row bound whose rounding is not in these
    /// arrays makes P3's test blind at the size it judges.
''', '''    /// way, or it must keep its rows from P3: a row bound whose rounding is not in these
    /// arrays makes P3's test blind at the size it judges. The empty-row check reads the two
    /// arrays as well (`emptyRowTolerance(row:side:)`): what a row with no column left may
    /// miss by is the accounted rounding of its bound and a floor, so a rounding that is not
    /// accounted here would be read as a violation.
'''),
('''    /// Each side keeps the magnitude of its own product, in `rlWidening[row]` and
    /// `ruWidening[row]`: what the widening moved into that side, the size the empty-row
    /// check and P1's verdict scale that side's tolerance by (`shift(row:side:)`). `rowShift`
''', '''    /// Each side keeps the magnitude of its own product, in `rlWidening[row]` and
    /// `ruWidening[row]`: what the widening moved into that side, the size the empty-row
    /// check and P1's verdict read for that side (`shift(row:side:)`: P1 scales its
    /// tolerance by it; the empty-row check takes its relative limit and the side's rounding
    /// floor from it, and adds the rounding accounted above). `rowShift`
'''),
('''    /// (`rlWidening` for the lower side, `ruWidening` for the upper side). The size a
    /// verdict on that side of the row scales its tolerance by. For a row that no widening
    /// touched it is `rowShift[row]`, bit for bit, on both sides. O(1).
''', '''    /// (`rlWidening` for the lower side, `ruWidening` for the upper side). The size a
    /// verdict on that side of the row reads: P1's verdict scales its tolerance by it
    /// (`activityVerdictTolerance(row:atMinimum:)`), and the empty-row check takes from it
    /// the relative limit of its tolerance and the side's rounding floor
    /// (`emptyRowTolerance(row:side:)`). For a row that no widening touched it is
    /// `rowShift[row]`, bit for bit, on both sides. O(1).
'''),
('''    /// The tolerance of the empty-row check on one side of row `row`: the feasibility
    /// tolerance times one more than what was moved into that side (`shift(row:side:)`).
    /// The lower side's is what `rl ≤ 0` may miss by, the upper side's what `0 ≤ ru` may.
    func emptyRowTolerance(row: Int, side: RowSide) -> Double {
        feasibility * (1 + shift(row: row, side: side))
    }

    /// The reason row `i`, which has no active column left, cannot hold: `rl ≤ 0 ≤ ru` fails,
    /// each side within the feasibility tolerance scaled by what was moved into that side's
    /// bound (`emptyRowTolerance(row:side:)`: substituted columns count for both sides, a
    /// widening for each side by its own product).
    func emptyRowViolation(_ i: Int) -> String? {
''', '''    /// The relative tolerance of one side of row `row`: the feasibility tolerance times one
    /// more than what was moved into that side (`shift(row:side:)`). Until the revision of
    /// specification v0.2 §4.3 of 2026-12-12 it was the whole tolerance of the empty-row
    /// check; since then it is the limit that tolerance never exceeds, and the tolerance
    /// itself where the rounding of the side is not known.
    func relativeEmptyRowTolerance(row: Int, side: RowSide) -> Double {
        feasibility * (1 + shift(row: row, side: side))
    }

    /// What rounding can explain of a miss on one side of row `row` once the row has no
    /// column left, or `nil` where that is not known:
    ///
    ///     max(feasibility, CompiledLP.roundingFloorUnits·ulp(shift)) + E
    ///
    /// with `shift = shift(row:side:)`, what was moved into that bound, and E the accounted
    /// rounding of that bound, `rlRounding[row]` for the lower side and `ruRounding[row]`
    /// for the upper one: an upper bound of what the presolve's own products and differences
    /// rounded away of it (`substitute`, `widen`). The floor, four units in the last place of
    /// what was moved, is the rounding floor of §4.3 for the terms that left the row; it
    /// covers the representation of the data, which E does not hold: coefficients and values
    /// that are each off by a relative u move the sum of their products by at most
    /// (2u + u²) times the sum of the magnitudes (`perturbed_products` in
    /// `EmptyRowCheck.lean`). `0.1·x + 0.2·y − 0.3·z = 0` with x = y = z = 2³⁴ leaves the
    /// stored bound −9.5e-7 with E = 4.8e-7, and holds in intent.
    ///
    /// `nil` where the number is not finite or not a number: a rounding that is not known
    /// (`+∞`, after a product that overflowed) or a shift that is not finite.
    func roundingEmptyRowTolerance(row: Int, side: RowSide) -> Double? {
        let floor = CompiledLP.roundingFloorUnits * shift(row: row, side: side).ulp
        let explained = Swift.max(feasibility, floor) + (side == .lower ? rlRounding[row] : ruRounding[row])
        return floor.isFinite && explained.isFinite ? explained : nil
    }

    /// The tolerance of the empty-row check on one side of row `row`: what `rl ≤ 0` (the
    /// lower side) or `0 ≤ ru` (the upper side) may miss by. The smaller of
    /// `relativeEmptyRowTolerance(row:side:)` and `roundingEmptyRowTolerance(row:side:)`;
    /// the first alone where the second is not known (specification v0.2 §4.3 as revised
    /// 2026-12-12, §13.17 item 27).
    ///
    /// Until that revision the relative number was the whole tolerance, and a row missed by
    /// 200 beside a term of 1e10 was let through at 1010: an infeasible problem came back
    /// solved (closing review of group PRE-10, finding G1). What the check lets through now
    /// is what rounding can explain: the presolve's own arithmetic, by the accounted
    /// rounding, and the representation of the data, by the floor.
    ///
    /// What the proof gives (`EmptyRowCheck.lean`; exact arithmetic, the stored bound within
    /// E of the exact one, f = max(feasibility, floor)): the tolerance is never above the
    /// relative one (`stricter_or_equal`, `never_laxer`); a side that holds in exact
    /// arithmetic and passed before passes (`exact_side_passes_if_it_passed_before`); a side
    /// that the second number refuses is missed in exact arithmetic by more than f
    /// (`refused_by_the_new_term_is_missed`); a side that passes is missed in exact
    /// arithmetic by at most f + 2E (`passed_side_is_missed_by_at_most`).
    ///
    /// This is one verdict of several, and the others keep the relative rule: P1's verdict
    /// (`activityVerdictTolerance(row:atMinimum:)`) and the collapse of a column's crossed
    /// bounds (`normalizeBounds`), through which a singleton row is let through at
    /// feasibility·(1 + the bound's magnitude). The same miss can so be refused where the
    /// row ends empty and let through where it ends as a singleton row (§13.17 item 27 (b)).
    func emptyRowTolerance(row: Int, side: RowSide) -> Double {
''' + body + '''    }

    /// The reason row `i`, which has no active column left, cannot hold: `rl ≤ 0 ≤ ru` fails,
    /// each side within `emptyRowTolerance(row:side:)`: the feasibility tolerance or the
    /// rounding floor of what was moved into that side's bound, plus the accounted rounding
    /// of that bound, and never more than the feasibility tolerance scaled by what was moved
    /// (substituted columns count for both sides, a widening for each side by its own
    /// product). `emptyRows()` reads it, and the last check of `runPasses` for a row that the
    /// rule did not take.
    func emptyRowViolation(_ i: Int) -> String? {
'''),
('''    /// A row with no active column left says `rl ≤ 0 ≤ ru`: checked, each side within the
    /// feasibility tolerance scaled by what was moved into that side's bound, and removed.
''', '''    /// A row with no active column left says `rl ≤ 0 ≤ ru`: checked, each side within what
    /// rounding can explain of a miss and never beyond the feasibility tolerance scaled by
    /// what was moved into that side's bound (`emptyRowTolerance(row:side:)`), and removed.
'''),
])

edit('Sources/ZTronLPCore/Model/Presolve.swift', [
('''//   3. Empty rows: check feasibility of the constant, remove.
''', '''//   3. Empty rows: check `rl ≤ 0 ≤ ru`, remove. A side may miss 0 by what rounding can
//      explain (the feasibility tolerance or the rounding floor of what was moved into the
//      bound, plus the rounding accounted for it), never by more than the relative tolerance
//      it had before (v0.2 §4.3 as revised 2026-12-12; `PresolveWorkspace.emptyRowTolerance`).
'''),
])

edit('Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift', [
('''//     is judged once it is a singleton row (through the bounds of its column) or empty
//     (`emptyRowViolation`), and otherwise by the engine on the problem it is handed
''', '''//     is judged once it is a singleton row (through the bounds of its column, at the
//     relative tolerance of `normalizeBounds`) or empty (`emptyRowViolation`, each side
//     within what rounding can explain of a miss: the two are not equally strict, §13.17
//     item 27), and otherwise by the engine on the problem it is handed
'''),
])

edit('Sources/ZTronLPSimplex/Simplex.swift', [
('''            // Presolve fixed every column and removed every row under its own tolerances: the
            // point is measured, and reported where presolve's relative rule let a row pass
            // (specification v0.2 §4.3).
''', '''            // Presolve fixed every column and removed every row under its own tolerances: the
            // point is measured, and reported where a relative rule of presolve let a row pass
            // (specification v0.2 §4.3: since its revision of 2026-12-12 not the empty-row
            // check, which lets through what rounding explains; still the collapse of a
            // column's crossed bounds, behind a singleton row).
'''),
('''    /// Handed `presolve`, the presolve the point was postsolved from, the rows it removed are
    /// not judged again: presolve accepted them under its own relative rule, which can be wider
    /// than the one written here (tolerance × (1 + t) for a row it found empty), so a point it
    /// accepted between the two would otherwise be returned as optimal, above the threshold,
    /// with no warning (closing review of group STB-04, A7; finding 1 of the review of
    /// STB-04.4). They are still named, where one of them has the largest excess.
''', '''    /// Handed `presolve`, the presolve the point was postsolved from, the rows it removed are
    /// not judged again: presolve accepted them under its own rules, which can be wider than
    /// the one written here, so a point it accepted between the two would otherwise be
    /// returned as optimal, above the threshold, with no warning (closing review of group
    /// STB-04, A7; finding 1 of the review of STB-04.4). They are still named, where one of
    /// them has the largest excess. Which removed rows presolve can still accept beyond the
    /// rule written here, since the revision of §4.3 of 2026-12-12:
    ///
    /// - a singleton row whose column's bounds then cross by less than the tolerance ×
    ///   (1 + the bound's magnitude): the bounds collapse to one value
    ///   (`PresolveWorkspace.normalizeBounds`), and the row, whose terms can be smaller than
    ///   that bound, is missed by the crossing times its coefficient;
    /// - a row P1 did not refuse and a later rule removed (a redundant or a forcing row):
    ///   P1's verdict is wide on purpose;
    /// - a row found empty only where its side's rounding is not known (a product that
    ///   overflowed): there the tolerance × (1 + what was moved into the side) still stands,
    ///   which counts 1 where this rule counts max(1, t). Every other empty row is let
    ///   through by what rounding can explain (the tolerance or four units in the last place
    ///   of what was moved, plus the accounted rounding), never by more than that relative
    ///   number, and no longer by a miss that is a fraction of its terms
    ///   (`PresolveWorkspace.emptyRowTolerance(row:side:)`).
'''),
])
print('ok', 'stub' if stub else 'real')
