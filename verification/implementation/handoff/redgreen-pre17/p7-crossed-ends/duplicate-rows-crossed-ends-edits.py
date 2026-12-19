#!/usr/bin/env python3 -I
"""Rule P7 where the ends of two parallel rows cross, and the end a near multiple gives:
the edits to Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift.
Usage: python3 -I duplicate-rows-crossed-ends-edits.py <package root>
Every old text must occur exactly once; nothing is written unless all do."""
import sys
root = sys.argv[1]
path = root + "/Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift"
s = open(path).read()
edits = []

# 1. The merged range takes what the removed row's ends are moved out by.
edits.append(('''    /// In doubles. `rl`, `ru` are read as stored: they are shifted by the removed columns
    /// already. Each end of the removed row is the plain quotient, within one rounding of
    /// the exact end (not rounded outward: that would make a range of an equality); an
    /// infinite end stays infinite, with the sign the division gives it. The comparisons
    /// are exact, and a tie keeps the kept row's end. Not proved and not asked here: that
    /// the row's own ends do not cross (`rl ≤ ru`), and that a quotient of finite numbers
    /// is finite; the caller looks at both.
    ///
    /// Reads, changes nothing. O(1).
    ///
    /// - Precondition: `ratio` is finite and not 0, as `duplicateRowPairs()` returns it.
    func mergedRange(kept: Int, removed: Int, ratio: Double) -> MergedRange {
        let fromLower = rl[removed] / ratio
        let fromUpper = ru[removed] / ratio
        // A negative ratio turns the row round: its upper bound makes the lower end.
        let removedLower = ratio > 0 ? fromLower : fromUpper
        let removedUpper = ratio > 0 ? fromUpper : fromLower
''', '''    /// In doubles. `rl`, `ru` are read as stored: they are shifted by the removed columns
    /// already. Each end of the removed row is the plain quotient, within one rounding of
    /// the exact end (not rounded outward: that would make a range of an equality); an
    /// infinite end stays infinite, with the sign the division gives it. The comparisons
    /// are exact, and a tie keeps the kept row's end. Not proved and not asked here: that
    /// the row's own ends do not cross (`rl ≤ ru`), and that a quotient of finite numbers
    /// is finite; the caller looks at both.
    ///
    /// `movedOut` is for a pair that is a near multiple and not a rounded one: what
    /// `movedOut(deviation:ratio:)` gives, E/|λ| in the kept row's units. A removed row
    /// `b` with `|bᵀx − λ·a_iᵀx| ≤ E` over the box that asks `bᵀx ≤ U` says
    /// `a_iᵀx ≤ (U + E)/λ` there and no less (`relaxed_upper_pos` and its three siblings
    /// in `DuplicateRowsCrossedEnds.lean`), so each finite end of the removed row is moved
    /// out by that much, every step rounded away from the row: the end as stored is not
    /// inside the exact one (0 of 200,000 in `exact-crossed-ends.py`). The plain quotient
    /// would be an end the removed row does not imply: a later verdict on it, of this rule
    /// or of another, called a problem with a point infeasible (the chain of the review of
    /// PRE-14.5). With 0, the default, nothing moves.
    ///
    /// Reads, changes nothing. O(1).
    ///
    /// - Precondition: `ratio` is finite and not 0, as `duplicateRowPairs()` returns it.
    func mergedRange(kept: Int, removed: Int, ratio: Double, movedOut: Double = 0) -> MergedRange {
        let fromLower = rl[removed] / ratio
        let fromUpper = ru[removed] / ratio
        // A negative ratio turns the row round: its upper bound makes the lower end.
        var removedLower = ratio > 0 ? fromLower : fromUpper
        var removedUpper = ratio > 0 ? fromUpper : fromLower
        if movedOut > 0 {
            if removedLower.isFinite { removedLower = (removedLower.nextDown - movedOut).nextDown }
            if removedUpper.isFinite { removedUpper = (removedUpper.nextUp + movedOut).nextUp }
        }
'''))

# 2. What an end is moved out by: a helper beside mergedEndRounding.
edits.append(('''    /// A bound on the distance of an end that the kept row takes from the removed row
    /// from the exact end it stands for, in the kept row's units: the sum of
''', '''    /// What each end of a near multiple is moved out by, in the kept row's units: E/|λ|,
    /// a little more than computed. E is a sum of products in doubles and the quotient
    /// rounds once: the factor 1 + 2⁻³⁰ is far above what either can lose (the exact sum
    /// was at most (1 + 3.4e-16) times the computed one on 20,000 pairs). 0 for E = 0;
    /// `+∞` where the quotient overflows, and then no end of the removed row is taken.
    static func movedOut(deviation: Double, ratio: Double) -> Double {
        (deviation / Swift.abs(ratio)) * (1 + 0x1p-30)
    }

    /// A bound on the distance of an end that the kept row takes from the removed row
    /// from the exact end it stands for, in the kept row's units: the sum of
'''))

# 3. The doc comment of the reduction: items 1 and 3.
edits.append(('''    ///    it is a **rounded multiple** (every residual within 4 rounding units of its
    ///    entry, whatever the bounds), or a **near multiple inside its box**
    ///    (`E ≤ removalTolerance(row: removed)`). Any other pair is left: both rows stay
    ///    and nothing is recorded, and no verdict is given on it either. What a merge
    ///    means for the removed row (`removed_lower_pos` and its three siblings): a point
    ///    within τ of the merged row is within `|λ|·τ + E` of the removed row; for a
    ///    rounded multiple within `|λ|·τ + 4·2⁻⁵³·Σ|a_kj|·|x_j|` (`residual_deviation`),
    ///    which has no bound where a column has none (specification §13.17 item 33).
''', '''    ///    it is a **rounded multiple** (every residual within 4 rounding units of its
    ///    entry, whatever the bounds), or a **near multiple inside its box**
    ///    (`2·E ≤ removalTolerance(row: removed)`). Any other pair is left: both rows stay
    ///    and nothing is recorded, and no verdict is given on it either. The ends a near
    ///    multiple gives are moved out by E/|λ| (`mergedRange(kept:removed:ratio:movedOut:)`):
    ///    the merged row is then implied by the two rows, and a point of it is within 2·E
    ///    of the removed row (`merged_point_lower_pos` and its three siblings), which is
    ///    why the test asks for twice E. What a merge means for the removed row otherwise
    ///    (`removed_lower_pos` and its three siblings): a point within τ of the merged row
    ///    is within `|λ|·τ + E` of the removed row; for a rounded multiple within
    ///    `|λ|·τ + 4·2⁻⁵³·Σ|a_kj|·|x_j|` (`residual_deviation`), which has no bound where
    ///    a column has none (specification §13.17 item 33). The ends of a rounded multiple
    ///    are not moved out: it is read as the same row, and its E is counted in this
    ///    rule's verdict on the pair and nowhere else.
'''))
edits.append(('''    /// 3. **The verdict.** Where the ends cross by a gap g (then one end is of each row):
    ///    with g at most `rowMagnitudeTolerance(row: kept)`, the wide tolerance of a
    ///    verdict, the removed row's end is moved onto the kept row's and the merged row
    ///    is an equality there. With g beyond it the pair is not merged, and the run is
    ///    infeasible only when E is finite and `g > tolerance + E/|λ|`
    ///    (`infeasible_pos_upper` and its three siblings: no point of the box satisfies
    ///    both rows; `gap_alone_not_enough`: without E/|λ| that is false).
''', '''    /// 3. **Where the ends cross** by a gap g (then one end is of each row), one of three:
    ///    - **the move:** with g within `removalTolerance(row: kept)` and `|λ|·g` (plus
    ///      2·E for a near multiple) within `removalTolerance(row: removed)`, the removed
    ///      row's end is moved onto the kept row's and the merged row is an equality
    ///      there. Both rows then hold within their own removal tolerance at its points
    ///      (`moved_lower_pos` and its three siblings). The wide tolerance of a verdict
    ///      does not move an end: `−1e6 ≤ x + y ≤ 0` with `x + y ≥ 0.09` came back as
    ///      `x + y = 0` (`wide_move_breaks_the_removed_row`), and a gap of 9e-8 is 9e-5 in
    ///      a removed row a thousand times the kept one;
    ///    - **the verdict:** the run is infeasible where g is beyond the verdict's
    ///      tolerance in both rows' units, `max(rowMagnitudeTolerance(row: kept),
    ///      rowMagnitudeTolerance(row: removed)/|λ|)`, by more than what the crossed ends
    ///      carry: E/|λ| of a rounded multiple, which must be finite, and the rounding
    ///      numbers of the two ends. Then a point of the box that satisfies one row breaks
    ///      the other by more than its tolerance (`verdict_lower_pos` and its three
    ///      siblings). The kept row's units alone are not enough
    ///      (`kept_units_alone_not_enough`): `1000x + 1000y ≥ 9e-5` with `x + y ≤ 0` has
    ///      a gap of 9e-5 there and a point within 9e-8 of both rows. On rows of one scale
    ///      this is the verdict of HiGHS's presolve (288 of 288 runs); on rows of two
    ///      scales HiGHS reads the gap in the units of the row it keeps, and its answer
    ///      changes with the order of the rows;
    ///    - **otherwise** the pair is left: both rows stay, nothing is recorded, and the
    ///      rules and the solve that follow judge it.
'''))

# 4. The merge test and the three outcomes.
edits.append(('''            guard residuals.rounded || residuals.deviation <= removalTolerance(row: removed) else { continue }
            // 2. A row crossed in itself, an end that is not finite: not this rule's.
            guard rl[kept] <= ru[kept], rl[removed] <= ru[removed] else { continue }
            var range = mergedRange(kept: kept, removed: removed, ratio: ratio)
''', '''            let removedAllows = removalTolerance(row: removed)
            guard residuals.rounded || 2 * residuals.deviation <= removedAllows else { continue }
            // 2. A row crossed in itself, an end that is not finite: not this rule's.
            guard rl[kept] <= ru[kept], rl[removed] <= ru[removed] else { continue }
            let movedOut = residuals.rounded ? 0 : Self.movedOut(deviation: residuals.deviation, ratio: ratio)
            var range = mergedRange(kept: kept, removed: removed, ratio: ratio, movedOut: movedOut)
'''))
edits.append(('''            // 3. The verdict.
            let gap = range.gap
            if gap > 0 {
                let tolerance = rowMagnitudeTolerance(row: kept)
                guard gap <= tolerance else {
                    if residuals.deviation.isFinite && gap > tolerance + residuals.deviation / Swift.abs(ratio) {
                        return "rows \\(lp.names.row(kept)) and \\(lp.names.row(removed)) are multiples of one another "
                            + "(factor \\(ratio)) and their ranges do not meet: \\(rl[kept]) to \\(ru[kept]) and "
                            + "\\(rl[removed]) to \\(ru[removed]), a gap of \\(gap) in the units of \\(lp.names.row(kept))"
                    }
                    continue
                }
                range = range.movedOntoTheKeptEnd()
            }
''', '''            // 3. Where the ends cross: the move, the verdict, or both rows left.
            let gap = range.gap
            if gap > 0 {
                let scale = Swift.abs(ratio)
                let inTheRemovedRow = scale * gap + (residuals.rounded ? 0 : 2 * residuals.deviation)
                guard gap <= removalTolerance(row: kept), inTheRemovedRow <= removedAllows else {
                    // What the two crossed ends carry, in the kept row's units: the rounding
                    // number of the kept row's end, and for the removed row's end what its
                    // quotient rounded away and its own number.
                    var carried = residuals.rounded ? residuals.deviation / scale : 0
                    func add(_ part: Double) {
                        if part != 0 { carried = (carried + part).nextUp }
                    }
                    add(
                        range.lowerFromRemoved
                            ? Self.mergedEndRounding(
                                bound: ratio > 0 ? rl[removed] : ru[removed], ratio: ratio,
                                record: ratio > 0 ? rlRounding[removed] : ruRounding[removed], moved: 0)
                            : rlRounding[kept])
                    add(
                        range.upperFromRemoved
                            ? Self.mergedEndRounding(
                                bound: ratio > 0 ? ru[removed] : rl[removed], ratio: ratio,
                                record: ratio > 0 ? ruRounding[removed] : rlRounding[removed], moved: 0)
                            : ruRounding[kept])
                    let allowed = Swift.max(rowMagnitudeTolerance(row: kept), rowMagnitudeTolerance(row: removed) / scale)
                    let threshold = (allowed + carried).nextUp
                    if threshold.isFinite && gap.nextDown > threshold {
                        return "rows \\(lp.names.row(kept)) and \\(lp.names.row(removed)) are multiples of one another "
                            + "(factor \\(ratio)) and their ranges do not meet: \\(rl[kept]) to \\(ru[kept]) and "
                            + "\\(rl[removed]) to \\(ru[removed]), a gap of \\(gap) in the units of \\(lp.names.row(kept))"
                    }
                    continue
                }
                range = range.movedOntoTheKeptEnd()
            }
'''))

for old, new in edits:
    if s.count(old) != 1:
        sys.exit(f"an old text occurs {s.count(old)} times, not once:\n{old[:200]}")
for old, new in edits:
    s = s.replace(old, new)
open(path, "w").write(s)
print(len(edits), "edits written to", path)
