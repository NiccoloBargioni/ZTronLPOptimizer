
// MARK: - CUT-21.4: the aggregate

extension MIRCuts {
    /// `base` plus `multiplier` times a side of row i, without `column` (§6.10,
    /// "Aggregation"); or `nil` where that cannot be stored as a base that is implied.
    ///
    /// **The side** is the `≤` form of the row in which the column's coefficient has the
    /// sign opposite to the base's (`side(ofRow:upper:lp:)`: the upper side where the row's
    /// entry has the other sign, else the lower), the one `partner` took the multiplier
    /// from. With `a` the base's coefficients and b its side, r and ρ the row's:
    ///
    ///     Σ_j (a_j + multiplier·r_j)·x_j  ≤  b + multiplier·ρ
    ///
    /// which holds wherever the base and the row do, for any multiplier that is at least 0
    /// (`A1_combine`, `A7_aggregate_holds` of `verification/lean/MIRAggregation.lean`), with
    /// the slack `slack(base) + multiplier·slack(row)` (`A5_slack`). The supports are merged
    /// in ascending order of column.
    ///
    /// **The cancelled column is left out.** For the exact quotient `−a_c / r_c` its
    /// coefficient is 0 (`A2_cancels`). The multiplier handed in is a double, and with it the
    /// column keeps a residue `δ = a_c + multiplier·r_c`, which is computed here to second
    /// order (`Tableau.addProduct`) and is 0 exactly or of the size of a rounding. A residue
    /// that is not 0 is dropped for a price that a bound of the column pays
    /// (`S4a_residue_lower`, `S4b_residue_upper`, `S4c_residue_interval`): for `δ ≥ 0`,
    /// `δ·max(0, −xl_c)`, which is nothing on a column that is at least 0; for `δ ≤ 0`,
    /// `|δ|·max(0, xu_c)`. `partner` rounds its multiplier so that δ has the sign the
    /// column's bound pays for. Where the sign of δ is not known (a product too small for
    /// its remainder to be trusted, below `Tableau.smallestCertifiedProduct`), both bounds
    /// pay: the largest `|δ|` times `max(|xl_c|, |xu_c|)` (`S4d_residue_both`). **`nil`**
    /// where the bound that is needed is none (`S8a_free_residue`): on a free column, unless
    /// the residue is exactly 0.
    ///
    /// **Every other coefficient** `c_j = a_j + multiplier·r_j` is computed to second order.
    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double it
    /// is stored as it is. Where it is not, it is stored on a side and the right-hand side
    /// pays (`S1_round_down`, `S2_round_up`, `S3a_price_lower`, `S3b_price_upper`):
    /// - on a column with a lower bound, the greatest double not above `c_j` where nothing
    ///   rounded on the way, and never above it; the price is `g·max(0, −xl_j)`, with g not
    ///   below the distance between the doubles on the two sides of `c_j`: nothing where the
    ///   column is at least 0;
    /// - else, on a column with an upper bound, a double not below `c_j`, for
    ///   `g·max(0, xu_j)`;
    /// - on a column without a bound: **`nil`** (`S8b_no_upper_bound`,
    ///   `S8c_no_lower_bound`).
    /// A coefficient stored as exactly 0 is left out.
    ///
    /// **The right-hand side** is `b + multiplier·ρ` plus the prices, held to second order
    /// and stored not below the exact sum.
    ///
    /// **Validity.** The base returned is implied by `base`, the row's side and the bounds
    /// of the columns in `lp`, in doubles: `S6_stored_base_implied`, `S7_whole_step`. It
    /// holds at the points that keep those bounds exactly; the bounds read are `lp.xl` and
    /// `lp.xu` as they stand, for the integer columns too. Where every coefficient and the
    /// side are doubles and the column cancels exactly (data of 0 and ±1, as in a flow
    /// balance), the base returned is the aggregate itself and nothing is paid.
    ///
    /// **`nil`** also where the base or the row does not hold the column, the row has no
    /// such side or an entry that is not finite, the multiplier is not above 0 or not
    /// finite, or a number of the result is not finite. Whether the side is tight at a point
    /// is not asked here.
    ///
    /// Cost: O(terms of the base + entries of the row); per column of the row one
    /// `Tableau.addProduct`.
    ///
    /// - Precondition: `lp.scaling == nil`; `0 ≤ i < lp.m`; `base.isWellFormed` and its
    ///   columns are columns of `lp`.
    static func aggregate(
        _ base: MIRBase, row i: Int, multiplier: Double, cancelling column: Int32, lp: CompiledLP
    ) -> MIRBase? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(base.isWellFormed, "MIRCuts: a base with its columns out of order")
        precondition(0 <= i && i < lp.m, "MIRCuts: row \(i) of \(lp.m)")
        guard multiplier > 0, multiplier.isFinite else { return nil }
        guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }
        // The row's entry on the column, as it is stored.
        var entry: Double?
        for k in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] where lp.aT.rowIndex[k] == column { entry = lp.aT.values[k] }
        guard let entry, entry != 0, entry.isFinite else { return nil }
        guard let side = side(ofRow: i, upper: (entry > 0) != (own > 0), lp: lp) else { return nil }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        // What the bounds are asked to pay, summed upward.
        var price = 0.0
        var (p, q) = (0, 0)
        while p < base.columns.count || q < side.columns.count {
            let fromBase = q == side.columns.count || (p < base.columns.count && base.columns[p] <= side.columns[q])
            let fromSide = p == base.columns.count || (q < side.columns.count && side.columns[q] <= base.columns[p])
            let j = fromBase ? base.columns[p] : side.columns[q]
            let a = fromBase ? base.coefficients[p] : 0
            if fromBase { p += 1 }
            guard fromSide else {
                // A column of the base alone: its coefficient, exactly.
                if a != 0 {
                    columns.append(j)
                    coefficients.append(a)
                }
                continue
            }
            let r = side.coefficients[q]
            q += 1
            // c = a + multiplier·r to second order.
            var (high, low, error) = (a, 0.0, 0.0)
            Tableau.addProduct(multiplier, r, high: &high, low: &low, error: &error)
            let sum = Tableau.renormalized(high: high, low: low, error: error)
            guard sum.error.isFinite else { return nil }
            let isExact = sum.low == 0 && sum.error == 0
            let (lower, upper) = (lp.xl[Int(j)], lp.xu[Int(j)])
            if j == column {
                if isExact && sum.value == 0 { continue }
                // δ is within [below, above].
                guard let below = storedDownward(high: high, low: low, error: error),
                    let above = storedUpward(high: high, low: low, error: error)
                else { return nil }
                if below >= 0, lower.isFinite {
                    price = Tableau.sumUpward(price, Tableau.productUpward(above, max(0, -lower)))
                } else if above <= 0, upper.isFinite {
                    price = Tableau.sumUpward(price, Tableau.productUpward(-below, max(0, upper)))
                } else if lower.isFinite, upper.isFinite {
                    // The sign is not known (the sum carries an error): both bounds pay.
                    price = Tableau.sumUpward(price, Tableau.productUpward(max(-below, above), max(abs(lower), abs(upper))))
                } else {
                    return nil
                }
                continue
            }
            var coefficient = sum.value
            if !isExact {
                guard let below = storedDownward(high: high, low: low, error: error),
                    let above = storedUpward(high: high, low: low, error: error)
                else { return nil }
                let gap = Tableau.sumUpward(above, -below)
                if lower.isFinite {
                    coefficient = below
                    price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, -lower)))
                } else if upper.isFinite {
                    coefficient = above
                    price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, upper)))
                } else {
                    return nil
                }
            }
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(j)
                coefficients.append(coefficient)
            }
        }
        var (high, low, error) = (base.rhs, 0.0, 0.0)
        Tableau.addProduct(multiplier, side.rhs, high: &high, low: &low, error: &error)
        Tableau.addProduct(price, 1, high: &high, low: &low, error: &error)
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        return MIRBase(columns: columns, coefficients: coefficients, rhs: rhs)
    }
}
