// A cutting plane: its form, its measures and its cleaning (specification v0.2 §6.2, §6.7).

import ZTronLPCore

/// One cutting plane `Σ a_j·x_j ≥ lower` over the structural columns (§6.2).
///
/// **Validity.** A cut is an inequality that every integer-feasible point of the problem
/// satisfies. Nothing in this file may strengthen one: an operation returns the inequality it
/// was given, one that the given inequality and the column bounds imply, or nothing.
///
/// **Form.** `columns` is strictly ascending (so no column twice) and `coefficients[t]`
/// belongs to `columns[t]`. A cut is built through one of the two initializers, which
/// establish that. The fields are `var` as §6.2 has them; code that writes `columns` or
/// `coefficients` directly must keep the form, because `cosine(with:)` walks the two supports
/// in step, `clean` assumes one term per column, and selection compares cuts term by term.
/// `clean` and `cosine` assert it (`isWellFormed`) in debug builds.
struct Cut: Sendable {
    /// Structural columns, strictly ascending. Set by the initializers: see **Form**.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`. No entry is exactly
    /// zero after an initializer. Set by the initializers: see **Form**.
    var coefficients: [Double]
    /// The right-hand side: every cut is stored as `Σ a_j·x_j ≥ lower`.
    var lower: Double
    /// The separator the cut comes from.
    var family: CutFamily
    /// `(lower − a·x*) / ‖a‖₂` at the point the cut was separated from; 0 until
    /// `setEfficacy(at:)` or `clean(against:minEfficacy:at:lower:upper:)` has set it.
    var efficacy: Double

    /// The cut `Σ coefficients[t]·x[columns[t]] ≥ lower`.
    ///
    /// The columns may come in any order. A column listed more than once gets the sum of its
    /// coefficients, added in the order given (what `CompiledLP.appendingRows` does with such a
    /// row). A coefficient that is exactly zero, given or as such a sum, is not stored:
    /// `0·x_j` contributes nothing at any finite `x_j`, so the inequality is the same one;
    /// `appendingRows` would not store the entry either; and a stored zero would count as a
    /// term of the support and as the smallest magnitude of the dynamism test of `clean`.
    /// A coefficient that is NaN or infinite is stored as it is: `clean` rejects such a cut.
    ///
    /// - Precondition: `columns.count == coefficients.count`.
    init(columns: [Int32], coefficients: [Double], atLeast lower: Double, family: CutFamily) {
        precondition(
            columns.count == coefficients.count,
            "Cut: \(columns.count) columns and \(coefficients.count) coefficients")
        // By column, and by position among equal columns: the order of the sums is the order
        // given, whatever the sort does with equal keys.
        let order = columns.indices.sorted { columns[$0] != columns[$1] ? columns[$0] < columns[$1] : $0 < $1 }
        var sortedColumns: [Int32] = []
        var sums: [Double] = []
        sortedColumns.reserveCapacity(order.count)
        sums.reserveCapacity(order.count)
        var t = 0
        while t < order.count {
            let column = columns[order[t]]
            var sum = coefficients[order[t]]
            t += 1
            while t < order.count, columns[order[t]] == column {
                sum += coefficients[order[t]]
                t += 1
            }
            if sum != 0 {                               // a NaN sum is kept, for `clean` to reject
                sortedColumns.append(column)
                sums.append(sum)
            }
        }
        self.columns = sortedColumns
        self.coefficients = sums
        self.lower = lower
        self.family = family
        self.efficacy = 0
    }

    /// The cut `Σ coefficients[t]·x[columns[t]] ≤ upper`, stored in ≥ form as
    /// `Σ −coefficients[t]·x[columns[t]] ≥ −upper`. Negation is exact, so the two forms are the
    /// same inequality.
    ///
    /// - Precondition: `columns.count == coefficients.count`.
    init(columns: [Int32], coefficients: [Double], atMost upper: Double, family: CutFamily) {
        self.init(columns: columns, coefficients: coefficients.map { -$0 }, atLeast: -upper, family: family)
    }

    // MARK: Measures

    /// `lower − a·x`: positive when `x` violates the cut, by that much; zero or negative when
    /// `x` satisfies it.
    ///
    /// - Precondition: `x` is a point of the problem, one value per structural column, so that
    ///   every column of the cut indexes it.
    func violation(at x: [Double]) -> Double {
        var activity = 0.0
        for t in columns.indices { activity += coefficients[t] * x[Int(columns[t])] }
        return lower - activity
    }

    /// The form the type promises: as many coefficients as columns, columns strictly ascending.
    var isWellFormed: Bool {
        columns.count == coefficients.count && zip(columns, columns.dropFirst()).allSatisfy { $0 < $1 }
    }

    /// True when `lower` and every coefficient are finite: neither NaN nor infinite.
    var isFinite: Bool {
        lower.isFinite && coefficients.allSatisfy(\.isFinite)
    }

    /// The largest coefficient magnitude `largest`, and `‖a / largest‖₂`, a number between 1
    /// and the square root of the number of terms. The norm is their product; taking the
    /// largest magnitude out before squaring keeps the squares from underflowing (below about
    /// 1e-154) and from overflowing (above about 1e154). `(0, 0)` for a cut without a nonzero
    /// coefficient, and `(∞, 0)` when a coefficient is infinite.
    private var scaledLength: (largest: Double, length: Double) {
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        guard largest > 0, largest.isFinite else { return (largest, 0) }
        var squares = 0.0
        for a in coefficients {
            let scaled = a / largest
            squares += scaled * scaled
        }
        return (largest, squares.squareRoot())
    }

    /// `‖a‖₂`, the Euclidean norm of the coefficients, computed with the largest magnitude
    /// divided out so that it neither underflows nor overflows where the norm itself is a
    /// double; 0 for a cut without a nonzero coefficient, `+∞` when a coefficient is infinite.
    /// O(terms): nothing is cached, because the fields can be written.
    var norm: Double {
        let (largest, length) = scaledLength
        return largest > 0 && largest.isFinite ? largest * length : largest
    }

    /// Stores `violation(at: x) / norm` in `efficacy`: the Euclidean distance from `x` to the
    /// cut's hyperplane, positive on the violated side. A cut without a nonzero coefficient
    /// has norm 0 and cuts nothing off: its efficacy is 0, not a division by zero.
    ///
    /// - Precondition: as `violation(at:)`.
    mutating func setEfficacy(at x: [Double]) {
        let length = norm
        efficacy = length > 0 ? violation(at: x) / length : 0
    }

    /// The cosine of the angle between the two coefficient vectors, `a·b / (‖a‖·‖b‖)`: 1 for
    /// parallel cuts, 0 for cuts with no column in common, −1 for opposite ones.
    ///
    /// One merge walk over the two ascending supports, O(terms of self + terms of other), and
    /// two passes over each for its length. Each cut is divided by its own largest magnitude
    /// first, which leaves the angle as it is and every number of the computation between 0
    /// and the number of terms: for finite cuts the result is never NaN and never the
    /// quotient of two overflows. A cut without a nonzero coefficient has no direction: its
    /// cosine with anything is 0, not `0 / 0`; so is that of a cut with an infinite coefficient.
    func cosine(with other: Cut) -> Double {
        assert(isWellFormed && other.isWellFormed, "Cut: columns must be strictly ascending, one coefficient each")
        let (largest, length) = scaledLength
        let (otherLargest, otherLength) = other.scaledLength
        guard length > 0, otherLength > 0 else { return 0 }
        var dot = 0.0
        var s = 0
        var t = 0
        while s < columns.count, t < other.columns.count {
            if columns[s] < other.columns[t] {
                s += 1
            } else if columns[s] > other.columns[t] {
                t += 1
            } else {
                dot += (coefficients[s] / largest) * (other.coefficients[t] / otherLargest)
                s += 1
                t += 1
            }
        }
        return dot / length / otherLength
    }

    // MARK: Cleaning (§6.7)

    /// §6.7: the fraction of the cut's largest coefficient magnitude below which a coefficient
    /// is dropped or raised to that fraction: 2 / `maxDynamism`, which is fl(2 / 1e6), a little
    /// below 2e-6. Such an entry is small next to the terms that carry the cut, often the
    /// rounding of a separator, and as an entry of the LP it would make an ill-scaled row for
    /// the factorization. With every coefficient at this fraction of the largest or above, the
    /// largest is at most 5e5 times the smallest (`A3e_spread_2e6` of
    /// `verification/lean/CutAccounting.lean`, for the exact 2 / 10⁶; a little more than 5e5
    /// with the doubles), half of what `maxDynamism` allows.
    static let floorRatio = BranchAndBoundConstants.floorRatio

    /// A product of two doubles of at least this magnitude, 2⁻⁹¹⁸, has a rounding error that is
    /// itself a double, so `fma(a, b, −a·b)` gives that error exactly. Below it the error can
    /// underflow, and `loweredBound` does not rely on it. (Not a tolerance of §6.7: it protects
    /// the direction of rounding in `loweredBound`.)
    static let exactProductFloor = Double.leastNormalMagnitude / (Double.ulpOfOne * Double.ulpOfOne)

    /// §6.7: a cut whose largest coefficient magnitude is more than this many times its
    /// smallest is rejected. A row with that spread makes the basis ill-conditioned, and its
    /// small entries are where a separator's rounding errors sit.
    static let maxDynamism = BranchAndBoundConstants.maxDynamism

    /// §6.7: after the checks, the right-hand side of a Gomory cut is lowered by this much
    /// times `1 + |lower|`. Its coefficients come out of a factorized basis with rounding
    /// errors of that relative order, so the computed inequality can sit that far inside the
    /// true one and cut off an integer point on its boundary. A MIR cut is lowered by as
    /// much, as §6.10 step 5 has it. `MIRCuts` rounds each of its numbers to the safe side,
    /// so no rounding of its own needs this; of a point that the solver admits a little
    /// outside a row or a bound it covers 1e-9·(1 + |lower|) and no more, which is less than
    /// such a point can miss the cut by (v0.2 §13.17, item 50 (a)).
    static let gomoryRelaxation = BranchAndBoundConstants.gomoryRelaxation

    /// §6.7: a cut may have `max(supportFloor, n / 2)` terms, `n` the structural columns of the
    /// problem. A denser cut costs every later factorization and pricing pass more than it
    /// gains at the root.
    static let supportFloor = BranchAndBoundConstants.supportFloor

    /// The cut made fit to become a row of `lp`, or `nil` when it is rejected (§6.7). `x` is the
    /// point the cut was separated from, one value per structural column of `lp`. `lower` and
    /// `upper` are the bounds of the structural columns that the cleaning works against, one
    /// pair per column; those of `lp`, `lp.xl` and `lp.xu`, when none are given.
    ///
    /// **Before anything else** a cut whose `lower` or one of whose coefficients is NaN or
    /// infinite is rejected (a separator's overflow, or an inequality with `lower = +∞` that
    /// holds nowhere). Such a row stops `CompiledLP.appendingRows`, and no step below may turn
    /// it into a finite one. Rejecting a cut is always valid: no inequality is added.
    ///
    /// **Part 1: small coefficients.** The floor is `floorRatio` times the largest coefficient
    /// magnitude. A coefficient at the floor or above stays as it is, and its column is asked
    /// for no bound. A term `a_k·x_k` with `|a_k|` below the floor goes one of two ways, with
    /// `l_k` and `u_k` the bounds of its column:
    /// - **dropped**: the term is left out and `lower` is lowered by the largest value the term
    ///   can take over the bounds, `a_k·u_k` for `a_k > 0` and `a_k·l_k` for `a_k < 0`. For
    ///   every `x` within the bounds `Σ_{j≠k} a_j·x_j ≥ lower − a_k·x_k ≥ lower − that value`
    ///   (`A4a_drop_pos`, `A4a_drop_neg` of `verification/lean/CutAccounting.lean`);
    /// - **raised**: the coefficient becomes the floor with its sign, and `lower` moves by
    ///   what the change of the coefficient is worth at the other bound: by
    ///   `(floor − a_k)·l_k` for `a_k > 0`, where `x_k − l_k ≥ 0` takes a larger coefficient,
    ///   and by `−(floor − |a_k|)·u_k` for `a_k < 0`, where `u_k − x_k ≥ 0` does
    ///   (`A4b_raise_pos`, `A4b_raise_neg`). A column raised about the bound 0 leaves `lower`
    ///   as it is.
    ///
    /// Which of the two: the bound of a drop is the upper one for `a_k > 0` and the lower for
    /// `a_k < 0`, and a raise needs the other. A bound that is infinite, or a NaN, is none.
    /// With both, the way that takes less of the cut's violation at `x` is used, the drop on
    /// a tie: a drop takes `|a_k|` times the distance of `x_k` from the bound it is dropped
    /// at, a raise `(floor − |a_k|)` times its distance from the other (`A4c_drop_pos`,
    /// `A4c_drop_neg`, `A4c_raise_pos`, `A4c_raise_neg`; a distance is `u_k − x_k` or
    /// `x_k − l_k`, negative for a point outside the bounds, as in the theorems; a cost that
    /// is not a number drops the term). With one bound only, the way that bound allows,
    /// whatever it takes: nothing holds the cost of it, and a cut can lose all of its
    /// violation to one coefficient that is far from its only bound (the efficacy test of part
    /// 2 then rejects it). With neither bound the cut is rejected: nothing finite is implied
    /// without the term, and the term cannot stay.
    ///
    /// **When that leaves too many terms.** A raise keeps its term, and a cut can have more than
    /// `max(supportFloor, lp.n / 2)` of them for that alone: 100 coefficients of 1e-15 beside
    /// one of 1, each raised because a raise takes nothing at `x` and a drop 1e-15. Then, and
    /// only then, as many of the raised terms as there are terms too many are dropped instead,
    /// each at its own bound as above, and the others go the way they went: those for which the
    /// drop takes least of the violation at `x` beyond what the raise takes, the lower column
    /// first on a tie. Where fewer raised terms than that have the bound of a drop, no choice
    /// between the two ways is within the limit and the cut is rejected. What the drops take is
    /// in `lower`, and the efficacy tests of parts 2 and 3 decide whether the cut is still
    /// worth its row.
    ///
    /// **Validity does not depend on the choice**, nor on how the floor and the costs round
    /// (they are computed to nearest): each way gives a cut that holds wherever the cut and
    /// the bounds hold, and so do any number of them together, with any right-hand side that
    /// is not above the exact one (`A4d_cleaned`). The new `lower` is computed by
    /// `loweredBound`, which never rounds it up: once for a drop, and twice for a raise, the
    /// term `a_k·x_k` taken out at the bound and the term with the floor put in at it. A
    /// stored zero (the initializers store none) is dropped as it is: `0·x_k` is 0.
    ///
    /// After part 1 the largest coefficient is the one it was (`A3e_largest_unchanged`: only
    /// a coefficient below the floor is touched, and the floor is below the largest) and no
    /// coefficient is below the floor.
    ///
    /// **Part 2: rejections**, of the cut that part 1 left. In this order:
    /// - a `lower` that moving the terms made `−∞`, and a cut without terms
    ///   (`0 ≥ lower` cuts off nothing, or everything on the strength of a rounding error);
    /// - largest over smallest coefficient magnitude above `maxDynamism`. A guard: with no
    ///   coefficient below the floor the ratio is at most 1 / `floorRatio`, and no cut is
    ///   known to reach it;
    /// - more than `max(supportFloor, lp.n / 2)` terms, with the drops of part 1 for that. A
    ///   raised coefficient is a term;
    /// - efficacy at `x` below `minEfficacy`, or NaN. The efficacy is the cleaned cut's and is
    ///   stored in the result.
    ///
    /// **Part 3: relaxation by family.** A `.gomory` cut that passed, and a `.mir` cut as
    /// one (§6.10 step 5 has it so; `gomoryRelaxation` says what that covers), gets
    /// `lower − gomoryRelaxation·(1 + |lower|)` as its right-hand side: a smaller `lower` with
    /// the same terms is implied by the cut (`a·x ≥ lower ≥ lower − δ` for δ ≥ 0, and a
    /// subtraction of a non-negative double never rounds above its first operand). A
    /// `.knapsackCover` cut is returned as part 2 left it: its coefficients are ±1 and its
    /// right-hand side a small integer, exact in doubles, so there is no error to allow for
    /// (which is also why part 1 must not lean on this relaxation), and so is a `.clique` cut,
    /// whose numbers are of the same kind (§6.11). The efficacy of a relaxed cut is then
    /// computed again and tested once more: the relaxation can be larger than the violation,
    /// and a relaxed cut that `x` no longer violates by `minEfficacy` is rejected. The stored
    /// efficacy is always that of the cut returned, at `x`, and is at least `minEfficacy`.
    ///
    /// What comes back has finite coefficients, none zero, on ascending columns, at least one
    /// term and a finite `lower`: it can be handed to `CompiledLP.appendingRows` as
    /// `(columns, coefficients, lower, +∞)`. It holds wherever the cut and the bounds worked
    /// against hold: clean against the bounds of the problem the cut goes into.
    ///
    /// - Precondition: every column of the cut is in `0..<lp.n`, `x.count == lp.n`, and
    ///   `lower` and `upper`, when given, have `lp.n` entries.
    func clean(
        against lp: CompiledLP, minEfficacy: Double, at x: [Double], lower: [Double]? = nil, upper: [Double]? = nil
    ) -> Cut? {
        assert(isWellFormed, "Cut: columns must be strictly ascending, one coefficient each")
        let (xl, xu) = (lower ?? lp.xl, upper ?? lp.xu)
        precondition(xl.count == lp.n && xu.count == lp.n, "Cut: one pair of bounds per structural column")
        guard isFinite else { return nil }

        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        let floor = Cut.floorRatio * largest
        /// Part 1, with the terms at the positions `forced` dropped where the rule would raise
        /// them. `raised`: the terms raised that have the bound of a drop, each with what the
        /// drop would take of the violation at x beyond what the raise takes.
        func settled(dropping forced: Set<Int>) -> (cut: Cut, raised: [(term: Int, price: Double)])? {
            var cleaned = self
            var raised: [(term: Int, price: Double)] = []
            cleaned.columns.removeAll(keepingCapacity: true)
            cleaned.coefficients.removeAll(keepingCapacity: true)
            for t in columns.indices {
                let a = coefficients[t]
                if a == 0 { continue }
                guard abs(a) < floor else {
                    cleaned.columns.append(columns[t])
                    cleaned.coefficients.append(a)
                    continue
                }
                let j = Int(columns[t])
                // A drop needs the bound where the term is largest, a raise the other one.
                let (dropAt, raiseAt) = a > 0 ? (xu[j], xl[j]) : (xl[j], xu[j])
                guard dropAt.isFinite || raiseAt.isFinite else { return nil }
                // What each way takes of the violation at x. Written so that a tie, and a cost that
                // is not a number, drop the term; a way without its bound is not taken.
                let dropCost = abs(a) * (a > 0 ? dropAt - x[j] : x[j] - dropAt)
                let raiseCost = (floor - abs(a)) * (a > 0 ? x[j] - raiseAt : raiseAt - x[j])
                if forced.contains(t) { continue }
                if dropAt.isFinite && (forced.contains(t) || !(raiseAt.isFinite && raiseCost < dropCost)) {
                    cleaned.lower = Cut.loweredBound(cleaned.lower, dropping: a, at: dropAt)
                } else {
                    // The term a·x_j goes out at the bound and the term atFloor·x_j comes in at it:
                    // lower + (atFloor − a)·raiseAt, never above.
                    let atFloor = a > 0 ? floor : -floor
                    cleaned.lower = Cut.loweredBound(
                        Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt), dropping: -atFloor, at: raiseAt)
                    cleaned.columns.append(columns[t])
                    cleaned.coefficients.append(atFloor)
                    if dropAt.isFinite { raised.append((t, dropCost - raiseCost)) }
                }
            }
            return (cleaned, raised)
        }

        let mostTerms = max(Cut.supportFloor, lp.n / 2)
        guard let byTheRule = settled(dropping: []) else { return nil }
        var cleaned = byTheRule.cut
        let excess = cleaned.columns.count - mostTerms
        if excess > 0 {
            guard byTheRule.raised.count >= excess else { return nil }
            let cheapest = byTheRule.raised.sorted { ($0.price, $0.term) < ($1.price, $1.term) }.prefix(excess)
            guard let within = settled(dropping: Set(cheapest.map(\.term))) else { return nil }
            cleaned = within.cut
        }

        guard cleaned.lower.isFinite, !cleaned.columns.isEmpty else { return nil }
        // The largest magnitude is never dropped or raised, so it is the largest of what
        // remains; every remaining magnitude is positive and finite.
        var smallest = largest
        for a in cleaned.coefficients where abs(a) < smallest { smallest = abs(a) }
        if largest / smallest > Cut.maxDynamism { return nil }
        if cleaned.columns.count > mostTerms { return nil }
        cleaned.setEfficacy(at: x)
        guard cleaned.efficacy >= minEfficacy else { return nil }   // false for a NaN as well

        // Exhaustive: a new family does not compile until it is said whether it is relaxed.
        switch cleaned.family {
        case .gomory, .mir:
            cleaned.lower -= Cut.gomoryRelaxation * (1 + abs(cleaned.lower))
            guard cleaned.lower.isFinite else { return nil }        // |lower| at the top of the range
            cleaned.setEfficacy(at: x)
            guard cleaned.efficacy >= minEfficacy else { return nil }
        case .knapsackCover, .clique:
            break
        }
        return cleaned
    }

    /// `lower − a·bound` in doubles, **never above** its exact value: the right-hand side of a
    /// cut after the term `a·x_k` is dropped at `bound`, the end of the column's range where
    /// the term is largest. Rounding the exact value up, by however little, would make the cut
    /// stronger than what was proved; rounding it down only weakens it. (A raise of `clean`
    /// calls it twice at the other end of the range: for the term taken out there, and with
    /// the coefficient negated for the raised term put in. Two results that are not above
    /// their exact values give one that is not above the exact sum.)
    ///
    /// The result is the exact value when the product `a·bound` is a double (and of magnitude
    /// at least `exactProductFloor`, or zero) and the difference is one too: a term such as
    /// `2⁻⁵⁰·4` lowers 10 by exactly `2⁻⁴⁸`. In every other case it is the double below the
    /// exact value or the one below that; in particular, when the product is not a double the
    /// result is one step below the rounded value even if the exact value happens to be a
    /// double (`1 − 1e-13·1e13`).
    ///
    /// - `rounded` is the exact value rounded once, to nearest (a fused multiply-add): it is
    ///   within half a unit in the last place of the exact value, on either side, so
    ///   `rounded.nextDown`, a whole unit lower, is never above the exact value.
    /// - `rounded` itself is returned only when it is proved not to be above: the product is a
    ///   double (its error, by a second fused multiply-add, is zero, and it is too large for
    ///   that error to have underflowed, or one factor is zero), and the error of the one
    ///   subtraction left, by the error-free transformation TwoSum, is not negative.
    ///
    /// A `lower` that is not finite is returned as it is: `±∞` less a finite term is `±∞`, and
    /// stepping `+∞` down would make a finite right-hand side out of an inequality that holds
    /// nowhere. With a finite `lower`, an overflow of the exact value above the largest double
    /// gives that double, which is below the exact value; an overflow below gives `−∞`, which
    /// `clean` rejects.
    ///
    /// - Precondition: `a` and `bound` are finite.
    static func loweredBound(_ lower: Double, dropping a: Double, at bound: Double) -> Double {
        guard lower.isFinite else { return lower }
        let rounded = lower.addingProduct(-a, bound)
        let product = a * bound
        let productIsExact =
            a == 0 || bound == 0
            || (abs(product) >= exactProductFloor && (-product).addingProduct(a, bound) == 0)
        if productIsExact {
            // TwoSum of lower + (−product): `difference + residual` is `lower − product` exactly,
            // and `difference` is `rounded`, the product being exact.
            let difference = lower - product
            let subtracted = difference - lower
            let residual = (lower - (difference - subtracted)) + (-product - subtracted)
            if residual >= 0 { return difference }
        }
        return rounded.nextDown
    }
}
