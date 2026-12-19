
// MARK: - CUT-21.3: the row that cancels it

extension MIRCuts {
    /// One side of row i of `lp` as a base inequality, or `nil` where the row has no such
    /// side: `Σ a_j·x_j ≤ ru_i` for `upper`, else `Σ (−a_j)·x_j ≤ −rl_i`. They are the bases
    /// of `mirBases(row:lp:)`, told apart.
    ///
    /// - Precondition: `0 ≤ i < lp.m`.
    static func side(ofRow i: Int, upper: Bool, lp: CompiledLP) -> MIRBase? {
        let bases = mirBases(row: i, lp: lp)
        if upper { return lp.ru[i].isFinite ? bases.first : nil }
        return lp.rl[i].isFinite ? bases.last : nil
    }

    /// The coefficient of `column` in `base`, or `nil` where the base does not hold it.
    static func coefficient(of column: Int32, in base: MIRBase) -> Double? {
        var (low, high) = (0, base.columns.count)
        while low < high {
            let middle = (low + high) / 2
            if base.columns[middle] < column { low = middle + 1 } else { high = middle }
        }
        return low < base.columns.count && base.columns[low] == column ? base.coefficients[low] : nil
    }

    /// The row that is added to `base` to cancel `column`, and its multiplier (§6.10,
    /// "Aggregation"); or `nil` where no row qualifies.
    ///
    /// **Which rows.** A row of `lp` that is not in `used`, holds the column with an entry
    /// that is finite and not 0, and has a side that
    /// - cancels: in its `≤` form (`side(ofRow:upper:lp:)`) the column's coefficient `a_row`
    ///   has the sign opposite to the base's `a_base`, so that the multiplier
    ///   `−a_base / a_row` is above 0 (`A3_positive_iff` of
    ///   `verification/lean/MIRAggregation.lean`). That is the upper side where the row's
    ///   entry has the other sign than `a_base`, the lower side where it has the same; and
    /// - is tight at `x` (`isTight`).
    /// A row has one side that cancels, so an equality that `x` satisfies always qualifies,
    /// by that side (`A4_one_side`), and an inequality only where its one side is
    /// the cancelling one.
    ///
    /// **Which of them.** The one with the fewest entries that are not 0; among equal
    /// counts the lower row.
    ///
    /// **The multiplier** is `|a_base| / |a_row|`, above 0, and rounded to a side where the
    /// quotient is no double. With the multiplier as it is stored the column keeps a residue
    /// `δ = a_base + multiplier·a_row`, and `aggregate` drops it for a price it takes from a
    /// bound of the column: the lower bound for `δ ≥ 0`, the upper bound for `δ ≤ 0`. The
    /// quotient is rounded so that δ has the sign of a bound the column has, the lower one
    /// where it has both (`S5a_residue_sign` to `S5d_residue_sign`): downward
    /// where the sign wanted is that of `a_base`, upward where it is the other. For a column
    /// without a bound the quotient is taken to nearest, and `aggregate` gives a base only
    /// where it cancels exactly. A row whose multiplier is not finite or not above 0 (a
    /// quotient that overflows or underflows) does not qualify.
    ///
    /// **Validity.** Any row and any multiplier that is at least 0 give a valid aggregate
    /// (`A1_combine`); tightness and the count of entries choose among them. What the
    /// rounding of the multiplier leaves on the column is `aggregate`'s to account for.
    ///
    /// Cost: O(the entries of the rows that hold the column).
    ///
    /// - Parameters:
    ///   - used: the rows already in the aggregate, the start row among them.
    ///   - x: the point to cut off, of which the structural values are read.
    /// - Precondition: `lp.scaling == nil`; `column` is a column of `lp`; `x` has at least
    ///   `lp.n` values.
    static func partner(
        for column: Int32, in base: MIRBase, used: Set<Int>, x: [Double], lp: CompiledLP
    ) -> (row: Int, multiplier: Double)? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(0 <= column && Int(column) < lp.n, "MIRCuts: column \(column) of \(lp.n)")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }
        let j = Int(column)
        // The sign the residue is wanted with: that of the bound the column has.
        let (hasLower, hasUpper) = (lp.xl[j].isFinite, lp.xu[j].isFinite)
        var best: (row: Int, multiplier: Double, entries: Int)?
        for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
            let (i, entry) = (Int(lp.a.rowIndex[k]), lp.a.values[k])
            guard entry != 0, entry.isFinite, !used.contains(i) else { continue }
            guard let side = side(ofRow: i, upper: (entry > 0) != (own > 0), lp: lp), isTight(side, at: x) else { continue }
            let multiplier: Double
            if hasLower || hasUpper {
                // δ = sign(a_base)·(|a_base| − multiplier·|a_row|): rounded downward it has
                // the sign of a_base, upward the other.
                let downward = (own > 0) == hasLower
                multiplier = downward ? quotientDownward(abs(own), abs(entry)) : Tableau.quotientUpward(abs(own), abs(entry))
            } else {
                multiplier = abs(own) / abs(entry)
            }
            guard multiplier > 0, multiplier.isFinite else { continue }
            let entries = side.columns.count
            if let held = best, (held.entries, held.row) <= (entries, i) { continue }
            best = (i, multiplier, entries)
        }
        return best.map { (row: $0.row, multiplier: $0.multiplier) }
    }
}
