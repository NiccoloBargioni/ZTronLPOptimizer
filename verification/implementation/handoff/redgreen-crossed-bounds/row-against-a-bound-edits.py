#!/usr/bin/env python3 -I
"""A row with one column against a bound that is not a fixed value: the reading of HiGHS.

The owner's word of 2026-12-14 on findings F1 and F2 of the closing review of group PRE-16:
"Yes, make the same pick as HiGHS there too".

Usage: python3 -I row-against-a-bound-edits.py <package root> check|write
`check` counts each anchor (every one must be found once) and writes nothing.
"""
import os
import sys

ROOT, MODE = sys.argv[1], sys.argv[2]
assert MODE in ("check", "write")
EDITS = []


def edit(path, old, new):
    EDITS.append((path, old, new))


W = "Sources/ZTronLPCore/Model/PresolveWorkspace.swift"

# 1. The doc comment of `singletonRows()`.
edit(W, '''    /// **A row that asks for a value outside the column's box** (since 2026-12-14; the
    /// owner's decision of that day on §13.17 items 27 (b) and 37: the pick of HiGHS, which
    /// fixes the column and judges the row as the empty row it then is). The column can
    /// only be at the end of its box nearest to the row, and no point of the box misses the
    /// row by less (`verification/lean/SingletonRowAtTheBoxEnd.lean`). So the row is judged
    /// there, in its own units, by the check of a row with no column left
    /// (`singletonRowHolds(row:coefficient:at:)`, `emptyRowViolation`: the feasibility
    /// tolerance as an absolute number, or the rounding floor of what the row's terms are
    /// where that is larger, plus the accounted rounding). Where it holds, the column is
    /// fixed at that end: the working bounds do not cross and nothing leaves the box the
    /// other rules judged. Where it does not, the run is infeasible, with the wording of a
    /// column whose bounds cross. Until then the crossed bounds were left to
    /// `normalizeBounds`, which read them as one value, the midpoint, when they crossed by
    /// at most `feasibility·(1 + |lower|)`: `z = 1e8` and `z = 1e8 + 1` made a fixed column,
    /// and `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` one that missed both rows by 0.025.
''', '''    /// **A row that asks for a value outside the column's bounds** (the pick of HiGHS: the
    /// owner's decisions of 2026-12-14 on §13.17 items 27 (b) and 37, and, later that day,
    /// on findings F1 and F2 of the closing review of group PRE-16).
    ///
    /// *The column is not fixed* (`xl < xu`). The gap is read in the column's units: the
    /// row's value less the bound it is beyond.
    ///
    /// - Within the feasibility tolerance, as an absolute number, the column takes the
    ///   row's value: the row holds, and the bound (the model's own, or one a rule made) is
    ///   missed by the gap, which is what the engines and HiGHS let a bound be missed by.
    ///   A point within the tolerance of the bounds that holds the row exists exactly then,
    ///   and the row's value is the one that misses the bound least
    ///   (`point_within_tolerance_iff`, `rows_value_misses_the_bound_least` in
    ///   `verification/lean/SingletonRowAgainstABound.lean`). This moves a working bound
    ///   outward, by the gap (what that means for a row removed before is in
    ///   `PresolveRules+RedundantRows.swift`).
    /// - Beyond the tolerance, but within `CompiledLP.roundingFloorUnits` units in the
    ///   last place of the bound, and the row holds with the column at the end of its
    ///   bounds as the row with no column left that it is there: the rounding of the data
    ///   (the rounding floor of §4.3). That is more than the tolerance from 2²⁷ on only:
    ///   `0.7·z ≥ 7e11` with z ≤ 1e12 asks for one unit more than 1e12. The column is fixed
    ///   at the end of its bounds, inside them. HiGHS has no such floor and calls that
    ///   model infeasible.
    /// - Beyond both: the run is infeasible, with the wording of a column whose bounds
    ///   cross.
    ///
    /// *The column is fixed* (`xl == xu`, by the model or by a row before). The row has no
    /// column left and is judged as that, in its own units, with the column at its value
    /// (`singletonRowHolds(row:coefficient:at:)`, `emptyRowViolation`: the feasibility
    /// tolerance as an absolute number, or the rounding floor of what the row's terms are
    /// where that is larger, plus the accounted rounding;
    /// `verification/lean/SingletonRowAtTheBoxEnd.lean`). Where it holds, the column stays
    /// at its value; where it does not, the run is infeasible. HiGHS does the same: it
    /// substitutes the fixed column and judges the row that is left.
    ///
    /// What the rule was. Until 2026-12-14 crossed bounds were left to `normalizeBounds`,
    /// which read them as one value, the midpoint, when they crossed by at most
    /// `feasibility·(1 + |lower|)`: `z = 1e8` and `z = 1e8 + 1` made a fixed column, and
    /// `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` one that missed both rows by 0.025. On
    /// 2026-12-14, for some hours, every such row was judged in its own units with the
    /// column at the end of its bounds, fixed or not: `1000·z ≥ 1000.000001` with z ≤ 1 was
    /// infeasible (missed by 1e-6 of the row, the bound by 1e-9), where the simplex without
    /// presolve and HiGHS answer "optimal", and the interior point and the branch and
    /// bound, which take the presolve's word, answered "infeasible".
''')

# 2. The body.
edit(W, '''                // The row against the box of its column: judged at the end of the box nearest
                // to it. (An end that is not finite is left to `normalizeBounds`, as before.)
                let above = impliedLower > xu[column]
                if above || impliedUpper < xl[column] {
                    let end = above ? xu[column] : xl[column]
                    if end.isFinite {
                        guard singletonRowHolds(row: i, coefficient: coefficient, at: end) else {
                            let (lower, upper) = above ? (impliedLower, xu[column]) : (xl[column], impliedUpper)
                            return "column \\(lp.names.column(column)) has lower bound \\(lower) above upper bound \\(upper)"
                        }
                        impliedLower = end
                        impliedUpper = end
                    }
                }
            }
            let tightenedLower = impliedLower > xl[column]
            let tightenedUpper = impliedUpper < xu[column]
            if tightenedLower || tightenedUpper {
''', '''                // The row against the bounds of its column. (An end that is not finite is
                // left to `normalizeBounds`, as before.)
                let above = impliedLower > xu[column]
                if above || impliedUpper < xl[column] {
                    let end = above ? xu[column] : xl[column]
                    if end.isFinite {
                        let asked = above ? impliedLower : impliedUpper
                        let gap = above ? asked - end : end - asked
                        if xl[column] < xu[column] && gap <= feasibility {
                            // A bound that is not a fixed value, missed by no more than the
                            // tolerance in the column's units: the column takes the row's value.
                            takes = asked
                        } else {
                            // A fixed column: the row has no column left, and is judged so.
                            // A bound that is not a fixed value, beyond the tolerance: only
                            // the rounding of the data keeps the row, at most the floor's
                            // units in the last place of the bound, and then the row must
                            // hold at the end of the bounds as the row with no column left
                            // that it is there (so that where the rows stay, mode
                            // `.boundsOnly`, the next pass over this row agrees).
                            let rounding = xl[column] == xu[column] || gap <= CompiledLP.roundingFloorUnits * end.ulp
                            guard rounding, singletonRowHolds(row: i, coefficient: coefficient, at: end) else {
                                let (lower, upper) = above ? (asked, end) : (end, asked)
                                return "column \\(lp.names.column(column)) has lower bound \\(lower) above upper bound \\(upper)"
                            }
                            takes = end
                        }
                    }
                }
            }
            if let takes {
                impliedLower = takes
                impliedUpper = takes
            }
            // Which of the column's bounds the row made: read before the bounds are written,
            // so a row that asked for more than the upper bound made the lower one, and the
            // upper one stays the model's own (missed by the gap where the column took the
            // row's value).
            let tightenedLower = impliedLower > xl[column]
            let tightenedUpper = impliedUpper < xu[column]
            if let takes {
                if xl[column] != takes || xu[column] != takes { setBounds(column: column, lower: takes, upper: takes) }
            } else if tightenedLower || tightenedUpper {
''')

# 2b. The variable the body sets, declared beside the implied bounds.
edit(W, '''            var (impliedLower, impliedUpper) = singletonBounds(row: i, coefficient: coefficient)
            if !isInteger[column] || !rules.contains(.integerRounding) {
                // The row's own bounds.
''', '''            var (impliedLower, impliedUpper) = singletonBounds(row: i, coefficient: coefficient)
            // The one value the column takes where the row asks for a value outside its bounds.
            var takes: Double? = nil
            if !isInteger[column] || !rules.contains(.integerRounding) {
                // The row's own bounds.
''')

# 3. `singletonRowHolds`: who asks.
edit(W, '''    /// and the difference of this substitution included. `singletonRows()` asks it for a row
    /// that wants its column outside the column's box, at the end of the box.
''', '''    /// and the difference of this substitution included. `singletonRows()` asks it for a row
    /// whose column is fixed at another value than the row wants, at that value.
''')

# 4. `normalizeBounds`: the comment on the midpoint.
edit(W, '''                // the tolerance was relative to the bound). These are bounds the model gives
                // crossed, or that a rule other than the singleton rows left so: a singleton
                // row that asks for a value outside the box is judged in its own rule and
                // leaves no crossing (`singletonRows()`). The one place where a working
                // bound loosens: the midpoint is half the gap, at most half the tolerance,
                // outside the box the rules judged before (what that means for a row P2
                // removed is in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's
                // value.
''', '''                // the tolerance was relative to the bound). These are bounds the model gives
                // crossed, or that a rule other than the singleton rows left so: a singleton
                // row that asks for a value outside the bounds is judged in its own rule and
                // leaves no crossing (`singletonRows()`). One of the two places where a
                // working bound loosens (the other is that rule, where the column takes the
                // row's value): the midpoint is half the gap, at most half the tolerance,
                // outside the box the rules judged before (what that means for a row P2
                // removed is in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's
                // value.
''')

# 5. What the redundancy of a removed row rests on.
edit("Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift", '''// while the working column bounds only tighten, and that is what the rules up to this one do,
// with one exception: `normalizeBounds` collapses bounds that cross by no more than the
// feasibility tolerance (a gap g ≤ feasibility, an absolute number since 2026-12-14,
// `CompiledLP.boundsCross`) to their midpoint. The midpoint lies g/2 outside the box this
// rule judged. So after a collapse of column j a removed row i can be missed by at most
// |a_ij|·g/2 ≤ |a_ij|·feasibility/2, at a point that already misses x_j's own bound, as
// the model gives it, by g/2. That is within `removalTolerance` only where |a_ij| is
// small. Since 2026-12-14 a singleton row no longer makes bounds cross: one that asks for a
// value outside the box fixes the column at the end of the box, inside it, or ends the run
// (`singletonRows()`). (Until then a singleton row could cross the bounds by
// g ≤ feasibility·(1 + |bound|): `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] was
// removed (L = 0), a singleton row `x ≤ 1e6 − 0.05` then collapsed x to 999999.975, and
// z = 1e6 missed the removed row by 0.025. Now that singleton row makes the problem
// infeasible.)
''', '''// while the working column bounds only tighten, and that is what the rules up to this one do,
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
''')

edit("Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift", '''// satisfies an earlier removed row, relaxed side or forced fixing within `removalTolerance`;
// after a collapse that holds only up to |a_ij|·g/2. A rule that loosens a working bound in
// any other way has to say why removed rows stay redundant and relaxed sides stay relaxed.
''', '''// satisfies an earlier removed row, relaxed side or forced fixing within `removalTolerance`;
// after a collapse that holds only up to |a_ij|·g. A rule that loosens a working bound in
// any other way has to say why removed rows stay redundant and relaxed sides stay relaxed.
''')

# 6. The promise of an implied free column: the second place that breaks a box.
edit("Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift", '''// the test read. One place breaks that box: `normalizeBounds` collapses bounds that cross
// by noise to their midpoint, half the gap outside every box read before, whether they
// crossed before the test read them (in the same pass) or in a later pass; the removed
''', '''// the test read. Two places break that box, by no more than the feasibility tolerance:
// a singleton row that asks a column that is not fixed for a value just outside its bounds
// gives it that value (`singletonRows()`), and `normalizeBounds` collapses bounds that cross
// by noise to their midpoint, half the gap outside every box read before, whether they
// crossed before the test read them (in the same pass) or in a later pass; the removed
''')

# 7. The slack columns' note on where a row's own bounds are judged.
edit("Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift", '''//     is judged once it is a singleton row (against the box of its column, by the check
//     of an empty row, since 2026-12-14: `singletonRows()`) or empty (`emptyRowViolation`, each side
''', '''//     is judged once it is a singleton row (its own bounds by the package's definition,
//     then against the bounds of its column: `singletonRows()`) or empty (`emptyRowViolation`, each side
''')

status = 0
texts = {}
for path, old, new in EDITS:
    full = os.path.join(ROOT, path)
    text = texts.get(full)
    if text is None:
        with open(full) as f:
            text = f.read()
    count = text.count(old)
    print(f"{'ok ' if count == 1 else 'BAD'} {count} match(es): {path}: {old.strip().splitlines()[0][:70]}")
    if count != 1:
        status = 1
        continue
    texts[full] = text.replace(old, new)
if status:
    sys.exit("an anchor was not found once: nothing written")
if MODE == "write":
    for full, text in texts.items():
        with open(full, "w") as f:
            f.write(text)
    print(f"written: {len(texts)} file(s), {len(EDITS)} edit(s)")
else:
    print(f"check only: {len(EDITS)} edit(s) in {len(texts)} file(s), nothing written")
