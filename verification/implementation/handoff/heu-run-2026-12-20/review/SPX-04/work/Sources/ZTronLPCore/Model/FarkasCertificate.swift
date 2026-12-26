// Certificates of infeasibility, checked on a problem's own numbers.
//
// "Infeasible" is a claim, and what proves it is a Farkas certificate: a combination r of the
// rows for which the least value the row bounds allow for rᵀ(Ax) lies above the greatest value
// the column bounds allow for (Aᵀr)ᵀx. Both are the same number at every feasible point, so
// there is none. Every engine asks this file before it reports `.infeasible` with a ray, and a
// caller can ask it about any ray it is handed.

/// What a combination of the rows proves about feasibility (`CompiledLP.farkasCheck`).
public struct FarkasCheck: Sendable, Hashable {
    /// The least `rᵀs` the row bounds allow minus the greatest `(Aᵀr)ᵀx` the column bounds
    /// allow, summed without rounding error and rounded once. −∞ when the combination leans
    /// on a bound that does not exist, has the wrong length or is not finite.
    public let value: Double
    /// A bound on the error of `value`: one rounding, plus a second-order term.
    public let noise: Double

    public init(value: Double, noise: Double) {
        self.value = value
        self.noise = noise
    }

    /// True when `value` is positive beyond `noise`: the combination is a Farkas certificate.
    public var certifies: Bool { value > noise }
}

/// A sum that keeps the rounding error of every addition and every product (Ogita, Rump and
/// Oishi's Sum2 and Dot2): `high + low` is as accurate as a sum in twice the working precision.
/// `high` alone is the plain loop's sum, in the same order. Shared inside ZTronLPCore: the row
/// activities of the record's measure are summed in it too (`CompiledLP.compensatedRowActivity`).
struct CompensatedSum {
    var high = 0.0
    var low = 0.0

    mutating func add(_ x: Double) {
        let sum = high + x
        let shadow = sum - high
        low += (high - (sum - shadow)) + (x - shadow)
        high = sum
    }

    mutating func add(_ a: Double, times b: Double) {
        let product = a * b
        low += (-product).addingProduct(a, b)
        add(product)
    }

    var value: Double { high + low }
}

extension CompiledLP {
    /// The relative size below which a multiplier that leans on a missing bound is read as
    /// zero: a row multiplier against the largest row multiplier, a column multiplier
    /// `(Aᵀr)_j` against the largest row multiplier times the column's largest coefficient.
    ///
    /// It protects a true certificate from the rounding of the solve that produced it, which
    /// leaves multipliers that are zero in exact arithmetic at about 1e-15 of the largest. A
    /// multiplier above it is not rounding: the combination then relies on a bound the
    /// problem does not have, and proves nothing.
    public static let farkasNegligible = CoreConstants.farkasNegligible

    /// Reads `ray` (one multiplier per row of `matrix`) as a proof that no `x` satisfies
    /// `lower ≤ [x; matrix·x] ≤ upper`. `lower` and `upper` hold the bounds of the `n` columns
    /// followed by those of the `m` rows.
    ///
    /// A positive row multiplier leans on the row's lower bound and a negative one on its
    /// upper bound; with `z = matrixᵀ·ray`, a positive `z_j` leans on the column's upper bound
    /// and a negative one on its lower bound. `value` is `Σ r_i·bound_i − Σ z_j·bound_j`.
    /// A multiplier on a bound that is not finite makes the result −∞, unless it is
    /// negligible (`farkasNegligible`): such a row multiplier is set to zero, also inside
    /// `z`; such a column multiplier is skipped. When `certifies` is true and no column was
    /// skipped, no point satisfies the rows and bounds, in exact arithmetic on these numbers;
    /// with skipped columns `D`, every feasible point has `Σ_D |z_j|·|x_j| ≥ value − noise`.
    /// Integrality is not considered. O(nonzeros + m + n).
    public static func farkasCheck(
        _ ray: [Double], matrix a: SparseCSC, lower: [Double], upper: [Double]
    ) -> FarkasCheck {
        let n = Int(a.cols)
        let m = Int(a.rows)
        let unproven = FarkasCheck(value: -.infinity, noise: 0)
        guard ray.count == m, lower.count == n + m, upper.count == n + m else { return unproven }
        var largest = 0.0
        for i in 0..<m {
            guard ray[i].isFinite else { return unproven }
            largest = Swift.max(largest, Swift.abs(ray[i]))
        }
        let negligible = farkasNegligible * largest

        var used = ray
        var total = CompensatedSum()
        var magnitude = 0.0
        var terms = 0
        for i in 0..<m where ray[i] != 0 {
            let bound = ray[i] > 0 ? lower[n + i] : upper[n + i]
            if !bound.isFinite {
                guard Swift.abs(ray[i]) <= negligible else { return unproven }
                used[i] = 0
                continue
            }
            total.add(ray[i], times: bound)
            magnitude += Swift.abs(ray[i] * bound)
            terms += 1
        }
        var longest = 0
        for j in 0..<n {
            var z = CompensatedSum()
            var own = 0.0
            var columnMax = 0.0
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let coefficient = a.values[p]
                let multiplier = used[Int(a.rowIndex[p])]
                z.add(coefficient, times: multiplier)
                own += Swift.abs(coefficient * multiplier)
                columnMax = Swift.max(columnMax, Swift.abs(coefficient))
            }
            let zj = z.value
            if zj == 0 { continue }
            let bound = zj > 0 ? upper[j] : lower[j]
            if !bound.isFinite {
                guard Swift.abs(zj) <= negligible * columnMax else { return unproven }
                continue
            }
            // −z_j·bound, with both parts of z_j.
            total.add(-z.high, times: bound)
            total.add(-z.low, times: bound)
            magnitude += own * Swift.abs(bound)
            terms += 2
            longest = Swift.max(longest, a.colStart[j + 1] - a.colStart[j])
        }
        let value = total.value
        // Sum2/Dot2: one rounding of the result, and the square of (terms · unit roundoff)
        // on the magnitudes summed.
        let secondOrder = Double(2 * (terms + longest) + 4) * Double.ulpOfOne
        let noise = Double.ulpOfOne * Swift.abs(value) + secondOrder * secondOrder * magnitude
        return FarkasCheck(value: value, noise: noise)
    }

    /// Reads `ray` (`m` multipliers, in the convention of `SimplexAnalysis.dualRay`) as a
    /// proof that this problem, as given, has no feasible point. See the static form.
    public func farkasCheck(_ ray: [Double]) -> FarkasCheck {
        Self.farkasCheck(ray, matrix: a, lower: xl + rl, upper: xu + ru)
    }
}
