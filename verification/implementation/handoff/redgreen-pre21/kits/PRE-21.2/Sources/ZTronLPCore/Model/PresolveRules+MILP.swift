// Rule M1 of specification v0.2 §7.3 (group PRE-21): bound tightening by activity.
//
// A rule of mode `.boundsOnly`, the mode branch and bound uses: every row and column stays,
// no step is recorded and the postsolve is the identity. From row i and column j, with the
// entry a and the activity of the row's other columns, `impliedBounds(column:row:)` gives the
// two bounds the row implies on the column; this file holds what M1 does with them.

extension PresolveWorkspace {
    /// The snap of M1's inward rounding of an integer column's implied bound: upper
    /// `floor(v + snap)`, lower `ceil(v − snap)` (§7.3). An absolute number, not the
    /// relative `integerSnap(_:)` of rule 6.
    static let boundTighteningIntegerSnap = CoreConstants.boundTighteningIntegerSnap

    /// Rule M1 on one entry: `tighten(row:column:coefficient:)` with the coefficient looked
    /// up in the column, as `impliedBounds(column:row:)` does. 0 when the column has no entry
    /// in the row. O(column length).
    ///
    /// - Precondition: the row and the column are active.
    @discardableResult
    mutating func tighten(row: Int, column: Int) -> Int {
        let a = lp.a
        for p in a.range(ofColumn: column) where Int(a.rowIndex[p]) == row {
            return tighten(row: row, column: column, coefficient: a.values[p])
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
    /// - An integer column rounds inward, with M1's own snap
    ///   (`boundTighteningIntegerSnap`): the upper value `v` becomes `floor(v + snap)`, the
    ///   lower one `ceil(v − snap)`. Not gated by `.integerRounding`, which is rule 6. The
    ///   rounding keeps every integer point of the column where the computed `v` is within
    ///   the snap of the exact implied bound (`verification/lean/BoundTightening.lean`:
    ///   `floor_round_valid`, `ceil_round_valid`), and not beyond
    ///   (`floor_round_invalid_beyond_eps`, `ceil_round_invalid_beyond_eps`). The snap is
    ///   an absolute number: where the rounding of the difference and the quotient behind
    ///   `v` exceeds it (integer values of about 1e7 and above), an integer point at the
    ///   bound can be cut off. A value just below an integer by rounding stays that integer
    ///   (`tolerance_keeps_one_unit_more`: 3 − 1e-12 stays 3).
    /// - An end is replaced when the implied value (rounded, for an integer column) is
    ///   strictly inside the working bound: an implied upper bound below `xu`, an implied
    ///   lower bound above `xl`.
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
            let snap = Self.boundTighteningIntegerSnap
            implied.upper = implied.upper.map { ($0 + snap).rounded(.down) }
            implied.lower = implied.lower.map { ($0 - snap).rounded(.up) }
        }
        var lower = xl[column]
        var upper = xu[column]
        var replaced = 0
        if let value = implied.upper, value < upper {
            upper = value
            replaced += 1
        }
        if let value = implied.lower, value > lower {
            lower = value
            replaced += 1
        }
        guard replaced > 0 else { return 0 }
        setBounds(column: column, lower: lower, upper: upper)
        return replaced
    }
}
