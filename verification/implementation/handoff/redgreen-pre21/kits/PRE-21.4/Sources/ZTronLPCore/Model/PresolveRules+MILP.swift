// Rule M1 of specification v0.2 §7.3 (group PRE-21): bound tightening by activity.
//
// A rule of mode `.boundsOnly`, the mode branch and bound uses: every row and column stays,
// no step is recorded and the postsolve is the identity. From row i and column j, with the
// entry a and the activity of the row's other columns, `impliedBounds(column:row:)` gives the
// two bounds the row implies on the column; this file holds what M1 does with them:
// `tighten(row:column:coefficient:)` on one entry, `boundTightening()` over the problem.

extension PresolveWorkspace {
    /// The snap of M1's inward rounding of an integer column's implied bound: upper
    /// `floor(v + snap)`, lower `ceil(v − snap)` (§7.3). An absolute number, not the
    /// relative `integerSnap(_:)` of rule 6.
    static let boundTighteningIntegerSnap = CoreConstants.boundTighteningIntegerSnap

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
        // One range for both ends, of the bounds as they stand. `+∞` when an end is infinite.
        let threshold = Self.boundTighteningImprovement * Swift.max(1, upper - lower)
        var replaced = 0
        if let value = implied.upper, xu[column] == .infinity || xu[column] - value > threshold {
            upper = value
            replaced += 1
        }
        if let value = implied.lower, xl[column] == -.infinity || value - xl[column] > threshold {
            lower = value
            replaced += 1
        }
        guard replaced > 0 else { return 0 }
        setBounds(column: column, lower: lower, upper: upper)
        return replaced
    }

    /// Rule M1 (§7.3) over the problem, once: every active row in index order, and each
    /// active column of the row in the row's stored order, through
    /// `tighten(row:column:coefficient:)`. Returns the reason when the run is infeasible,
    /// `nil` otherwise.
    ///
    /// - Gate: `nil`, and nothing changes, unless `rules` holds `.boundTightening` and the
    ///   run keeps its rows and columns (`removing` is false: mode `.boundsOnly`). In mode
    ///   `.full` the rule does nothing: rows, duals and bases are postsolved there, and a
    ///   tightened bound has no postsolve step.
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
    ///   takes the midpoint, as that function documents.
    ///
    /// O(stored entries of the active rows), plus one column walk for each bound replaced.
    mutating func boundTightening() -> String? {
        guard rules.contains(.boundTightening), !removing else { return nil }
        let aT = lp.aT
        for i in 0..<lp.m where rowActive[i] {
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
}
