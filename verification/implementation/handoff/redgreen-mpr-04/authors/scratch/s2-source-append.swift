
// MARK: - MPR-04.2: the second formula

extension Presolve {
    /// The reduced cost of the kept column `kept` of a doubleton step under the duals `y`
    /// (one per row of the problem as given), read when the reverse walk reaches the step:
    /// the step's equation then has the first formula's dual, so this is the reduced cost
    /// d'_k the column has in the problem after the step (`Y2_xj_basic`). And the end
    /// of the column's box in that problem that it leans on: the lower one for d'_k > 0,
    /// the upper one for d'_k < 0.
    ///
    /// "= 0", neither end, is read as `singletonClaim` reads it, by the same function: a
    /// d'_k that is not above the rounding of its own sum, `(n + 1)·ulp(1)·(|c_k| + Σ|a·y|)`
    /// over the n stored entries of the column. No named tolerance. A d'_k that is not a
    /// number or is infinite leans on neither end.
    ///
    /// With `objective: false`, for a dual ray, the costs are left out, as in `expandDual`.
    /// O(stored entries of the column).
    func doubletonLean(
        kept: Int, y: [Double], objective: Bool = true
    ) -> (reducedCost: Double, lower: Bool, upper: Bool) {
        singletonClaim(column: kept, tightenedLower: true, tightenedUpper: true, y: y, objective: objective)
    }

    /// Whether the dual of a doubleton equation is the second formula's: the end of the
    /// kept column's box that its reduced cost leans on is one a bound of the removed
    /// column gave it. Then `y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k`: the kept column has
    /// the reduced cost 0 and the removed one `−d'_k / q`, of the sign of its bound that
    /// supplied the end, in all four cases of the signs of d'_k and q
    /// (`Y3_transferred`, `Y3_rests_on_its_bound`, `Y3_four_cases` in
    /// `DoubletonDuals.lean`). Otherwise the first formula's dual stays: the end is the
    /// kept column's own bound, or the reduced cost leans on neither end (section Y4 of
    /// the file: the split is needed both ways, and a tie of the suppliers was recorded
    /// as the kept column's own).
    ///
    /// The walk writes the second formula as the first one's dual plus `d'_k / a_k`, with
    /// the entry `a_k` the step recorded: the reduced cost of the kept column falls by
    /// `a_k` per unit of the equation's dual (`Y1_identity`), also where an earlier
    /// substitution changed that entry, which the column of the problem as given does not
    /// show.
    ///
    /// The one rule of `expandDual` and of the basis expansion with duals, on the same
    /// number, so that the two write the same duals.
    static func doubletonDualGoesToRemoved(leansLower: Bool, leansUpper: Bool, record: DoubletonRecord) -> Bool {
        (leansLower && record.lowerFromRemoved) || (leansUpper && record.upperFromRemoved)
    }
}
