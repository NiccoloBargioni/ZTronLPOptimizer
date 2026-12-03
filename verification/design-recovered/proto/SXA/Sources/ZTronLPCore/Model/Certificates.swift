// Certificates of infeasibility, checked on the problem as given.
//
// A status is a claim. "Infeasible" claims that no point satisfies the rows and the bounds,
// and what proves it is a Farkas certificate: a combination r of the rows for which the least
// value the row bounds allow for rᵀ(Ax) is above the greatest value the column bounds allow
// for (Aᵀr)ᵀx. Both are the same number at every feasible point, so there is none.
//
// The two functions here read a problem's own data, unscaled and as it was handed over. An
// engine calls them before it reports "infeasible"; anything that holds a dual ray can call
// them to see whether the ray proves what it is said to prove.

/// What a row combination proves about the feasibility of a problem
/// (`CompiledLP.farkasCheck`).
package struct FarkasCheck: Sendable, Hashable {
    /// The least `rᵀs` the row bounds allow minus the greatest `(Aᵀr)ᵀx` the column bounds
    /// allow. `+∞` when a row or a column has no value between its own bounds; `−∞` when the
    /// combination leans on a bound that does not exist, has the wrong length or is not finite.
    package var value: Double
    /// A bound on the rounding error of `value`: the unit roundoff times the number of terms
    /// summed, times the sum of their magnitudes.
    package var noise: Double

    package init(value: Double, noise: Double) {
        self.value = value
        self.noise = noise
    }

    /// True when `value` stands clear of `noise`: the combination is a Farkas certificate,
    /// and the problem has no feasible point.
    package var certifies: Bool { value > noise }
}

extension CompiledLP {
    /// Whether the interval `[lower, upper]` is empty by more than rounding noise.
    ///
    /// Bounds that cross by at most `tolerance · (1 + |lower|)` are two computations of one
    /// number and describe a fixed value: the rule presolve applies to a column
    /// (`Presolve.run`). A wider crossing leaves no value that satisfies both bounds.
    package static func boundsCross(lower: Double, upper: Double, tolerance: Double) -> Bool {
        guard lower > upper else { return false }
        let gap = lower - upper
        return gap == .infinity || gap > tolerance * (1 + Swift.abs(lower))
    }

    /// The relative size below which a multiplier that leans on a missing bound is read as
    /// zero: a row multiplier against the largest one, a column multiplier `(Aᵀr)_j` against
    /// the column's largest coefficient times the largest row multiplier.
    ///
    /// It protects a valid certificate from the rounding of the solve that produced it, which
    /// leaves multipliers that are zero in exact arithmetic at about 1e-15 of the largest. A
    /// multiplier above it is not rounding: the combination then relies on a bound the
    /// problem does not have, and proves nothing.
    package static let farkasNegligible = 1e-9

    /// Reads the row combination `ray` as a proof that `lower ≤ [x; Ax] ≤ upper` has no
    /// solution. `lower` and `upper` hold the bounds of the `n` columns of `matrix` followed
    /// by those of its `m` rows — the layout of the logical form `[A −I]`.
    ///
    /// Every term that meets a finite bound enters `value` as it is. A multiplier that meets
    /// an infinite bound makes `value` −∞ unless it is negligible (`farkasNegligible`). A
    /// row or column whose own bounds cross (`boundsCross`, with `tolerance`) makes it +∞
    /// whatever the combination: the problem is then infeasible by its bounds alone.
    package static func farkasCheck(
        _ ray: [Double], matrix a: SparseCSC, lower: [Double], upper: [Double], tolerance: Double
    ) -> FarkasCheck {
        let n = Int(a.cols)
        let m = Int(a.rows)
        let unproven = FarkasCheck(value: -.infinity, noise: 0)
        guard ray.count == m, lower.count == n + m, upper.count == n + m else { return unproven }
        for k in 0..<(n + m) where lower[k] > upper[k] {
            if boundsCross(lower: lower[k], upper: upper[k], tolerance: tolerance) {
                return FarkasCheck(value: .infinity, noise: 0)
            }
        }
        var largest = 0.0
        for i in 0..<m {
            guard ray[i].isFinite else { return unproven }
            largest = Swift.max(largest, Swift.abs(ray[i]))
        }
        let negligible = farkasNegligible * largest

        var value = 0.0
        var magnitude = 0.0
        var terms = 0
        var longestColumn = 0
        for i in 0..<m where ray[i] != 0 {
            let bound = ray[i] > 0 ? lower[n + i] : upper[n + i]
            if bound.isInfinite {
                if Swift.abs(ray[i]) <= negligible { continue }
                return unproven
            }
            value += ray[i] * bound
            magnitude += Swift.abs(ray[i] * bound)
            terms += 1
        }
        for j in 0..<n {
            var z = 0.0
            var own = 0.0
            var columnMax = 0.0
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let product = a.values[p] * ray[Int(a.rowIndex[p])]
                z += product
                own += Swift.abs(product)
                columnMax = Swift.max(columnMax, Swift.abs(a.values[p]))
            }
            if z == 0 { continue }
            let bound = z > 0 ? upper[j] : lower[j]
            if bound.isInfinite {
                if Swift.abs(z) <= negligible * columnMax { continue }
                return unproven
            }
            value -= z * bound
            magnitude += own * Swift.abs(bound)
            terms += 1
            longestColumn = Swift.max(longestColumn, a.colStart[j + 1] - a.colStart[j])
        }
        let noise = Double(terms + longestColumn + 2) * Double.ulpOfOne * magnitude
        return FarkasCheck(value: value, noise: noise)
    }

    /// Reads the row combination `ray` (`m` entries) as a proof that this problem has no
    /// feasible point; see the static form for what the result means.
    package func farkasCheck(
        _ ray: [Double], tolerance: Double = Tolerances.default.primalFeasibility
    ) -> FarkasCheck {
        Self.farkasCheck(ray, matrix: a, lower: xl + rl, upper: xu + ru, tolerance: tolerance)
    }
}
