// Certificates of unboundedness, checked on a problem's own numbers.
//
// "Unbounded" is a claim, and what proves it is a feasible point and a ray: a direction r that no
// bound stops however far it is followed, and along which the objective falls without end. In
// exact arithmetic that is `r_j ≥ 0` where a column has a lower bound, `r_j ≤ 0` where it has an
// upper bound, the same for `A·r` and the row bounds, and `cᵀr < 0`: every point reached from a
// feasible one along r is feasible, and for every M one of them has an objective below M
// (`verification/lean/RayCheck.lean`, `unbounded_of_ray_rows`). A caller can ask this file about
// any ray it is handed.

extension CompiledLP {
    /// Reads `ray` (one entry per column, as `SimplexAnalysis.primalRay` gives it) as a
    /// direction along which this problem, in its minimization form, improves without end.
    /// `nil` when the ray holds, else the worst excess of the tests it fails.
    ///
    /// The ray is read scaled to a largest entry of 1 in magnitude, so its length does not
    /// matter. With τ = `tolerance`, a column with a lower bound must have `r_j ≥ −τ`, a column
    /// with an upper bound `r_j ≤ τ`; a row with a lower bound must have `(A·r)_i ≥ −τ·s_i`, a
    /// row with an upper bound `(A·r)_i ≤ τ·s_i`, where `s_i = max(1, Σ_j |a_ij·r_j|)` is the
    /// size of the row's terms; and the objective must fall: `cᵀr < −τ·max(1, Σ |c_j·r_j|)`.
    /// A bound other than the missing one (−∞ below, +∞ above) counts as present, a NaN
    /// included; a row with no bound is not read. A tolerance below 0 or not a number is
    /// taken as 0. The matrix is taken to store each position once, as
    /// `SparseCSC.fromTriplets` leaves it: entries stored for one position are added in
    /// `A·r` and counted one by one in `s_i`.
    ///
    /// At τ = 0 these are, in exact arithmetic, the exact conditions on the columns, the rows
    /// and the objective (`passes_zero_iff`, `rowPasses_zero_iff` in
    /// `verification/lean/RayCheck.lean`). In doubles the column tests are then exact as
    /// well: with no tolerance an entry is read as given, so the scaling cannot lose its
    /// sign; its excess, taken on the scaled ray, can then read 0. A row and the objective
    /// are as exact as their sums, which are added in doubles on the scaled ray: at τ = 0 a
    /// scaled entry or a product that underflows reads as nothing, and a sum that rounds can
    /// come out with the other sign, so that a row whose terms cancel is refused for its
    /// rounding alone. Where the size of the terms is not finite, a row that has a bound, and
    /// the objective, refuse the ray at every τ above 0: there is nothing to measure the sum
    /// against. Above 0 the tests are a reading within a tolerance, not a proof. In exact
    /// arithmetic no row refuses an exact ray (`rowPasses_of_rowRecedes`), but a direction
    /// that is no ray can pass and the objective can refuse a ray (`c2_unsound`,
    /// `e1_row_unsound`, `c3_incomplete`).
    ///
    /// The excess of a failed test is the amount an exact ray keeps at zero or below, on the
    /// scaled ray and not net of the tolerance: `−r_j` or `r_j` for a column, `−(A·r)_i` or
    /// `(A·r)_i` for a row, `cᵀr` for the objective, 0 where that is negative. The result is
    /// the largest over the failed tests: 0 for a ray that fails the objective test alone
    /// with `cᵀr ≤ 0`, +∞ when an excess is not a number or a row cannot be measured. A ray
    /// that is zero, not finite or not of length `n` is no ray: +∞. Integrality is not
    /// considered. One pass over the matrix: O(n + m + its nonzeros).
    public func rayCheck(_ ray: [Double], tolerance: Double = Tolerances.default.dualFeasibility) -> Double? {
        guard ray.count == n else { return .infinity }
        var largest = 0.0
        for entry in ray {
            guard entry.isFinite else { return .infinity }
            largest = Swift.max(largest, Swift.abs(entry))
        }
        guard largest > 0 else { return .infinity }
        // A NaN compares false: it is taken as 0, as a negative tolerance is.
        let tau = tolerance > 0 ? tolerance : 0

        var worst: Double?
        /// Records the excess of a test that failed.
        func fail(_ excess: Double) {
            let counted = excess.isNaN ? Double.infinity : excess
            worst = Swift.max(worst ?? counted, counted)
        }
        var objective = 0.0
        var magnitude = 0.0
        // `A·r` and the size of each row's terms, on the scaled ray.
        var activity = [Double](repeating: 0, count: m)
        var size = [Double](repeating: 0, count: m)
        for j in 0..<n {
            let r = ray[j] / largest
            // Where a bound exists the ray must not cross it by more than τ, on the scaled
            // ray: the quotient is rounded once, where τ times the largest entry is not a
            // double for a ray of the smallest ones. With no tolerance the entry is read as
            // given: scaled, it can underflow and lose its sign. A bound that is not a number
            // differs from ∓∞ and so is one that exists.
            if xl[j] != -.infinity && (tau > 0 ? -r > tau : ray[j] < 0) { fail(-r) }
            if xu[j] != .infinity && (tau > 0 ? r > tau : ray[j] > 0) { fail(r) }
            let term = c[j] * r
            objective += term
            magnitude += Swift.abs(term)
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let entry = a.values[p] * r
                activity[i] += entry
                size[i] += Swift.abs(entry)
            }
        }
        for i in 0..<m {
            let below = rl[i] != -.infinity
            let above = ru[i] != .infinity
            guard below || above else { continue }
            var limit = 0.0
            if tau > 0 {
                // The tolerance is in units of the size of the row's terms. A size that is
                // not finite measures nothing, and `∞ ≤ τ·∞` would pass any row: refused.
                guard size[i] < .infinity else {
                    fail(.infinity)
                    continue
                }
                limit = tau * Swift.max(1, size[i])
            }
            // Negated, so that a sum that is not a number fails on each side that has a bound.
            if below && !(activity[i] >= -limit) { fail(-activity[i]) }
            if above && !(activity[i] <= limit) { fail(activity[i]) }
        }
        // With no tolerance the limit is 0 whatever the size of the terms, also one that is
        // not finite. Negated, so that an objective that is not a number fails.
        let limit = tau > 0 ? -tau * Swift.max(1, magnitude) : 0
        if !(objective < limit) {
            fail(objective > 0 || objective.isNaN ? objective : 0)
        }
        return worst
    }
}
