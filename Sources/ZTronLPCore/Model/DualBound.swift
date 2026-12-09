// Lower bounds on a problem's minimum, computed from row multipliers on the problem's own numbers.
//
// A bound is a claim, and what proves it is a vector y with one multiplier per row. With
// `d = c − Aᵀy`, every point has `cᵀx = yᵀ(A·x) + dᵀx`. At a feasible point `y_i·(A·x)_i` is at
// least `y_i` times the row bound that the sign of `y_i` leans on, and `d_j·x_j` at least `d_j`
// times the column bound that the sign of `d_j` leans on. In exact arithmetic the sum of those
// products and of the objective's constant is therefore at most the objective of every
// feasible point, whatever y is (weak duality: `verification/lean/DualBound.lean`,
// `gap_identity`, `weak_duality`). No objective of a solve is read: a caller can ask this file
// about any multipliers it is handed.

/// Neumaier's summation, with the products' share: a sum that keeps what each of its
/// additions rounds away, and what each product added to it rounded away.
///
/// The terms added so far are `sum + lost`, but for what `lost` itself rounded away when it
/// was added to, and for products too small for their rounding to be a double. `slack` is
/// the sum of those amounts in magnitude, rounded upwards at each step: the exact sum of the
/// terms is within `slack` of `sum + lost`, and is `sum + lost` where `slack` is zero.
private struct NeumaierSum {
    var sum = 0.0
    var lost = 0.0
    var slack = 0.0

    /// A product of two doubles of at least this magnitude rounds away an amount that is
    /// itself a double, and a fused multiply-add gives it exactly. Below it that amount can
    /// fall between two doubles, and what is carried is the nearer one: off by half the
    /// smallest double at most.
    static let exactProductFloor = CoreConstants.exactProductFloor

    mutating func add(_ x: Double) {
        let total = sum + x
        // The larger of the two keeps its low bits in the addition, so what the addition
        // rounded away is the smaller one's share, and this difference is that share exactly.
        carry(Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x : (x - total) + sum)
        sum = total
    }

    /// Adds `a·b`: the rounded product, and what its rounding left out.
    mutating func add(_ a: Double, times b: Double) {
        let product = a * b
        carry((-product).addingProduct(a, b))
        // A product with a factor of zero is zero, and nothing is left out of it.
        if Swift.abs(product) < Self.exactProductFloor && a != 0 && b != 0 {
            widen(by: Double.leastNonzeroMagnitude)
        }
        add(product)
    }

    /// Adds to `lost`, and to `slack` what that addition itself rounds away: for two doubles
    /// that amount is a double, and these operations give it exactly, with no branch on the
    /// sizes.
    private mutating func carry(_ error: Double) {
        let kept = lost + error
        let shadow = kept - lost
        let rounded = Swift.abs((lost - (kept - shadow)) + (error - shadow))
        // Nothing rounded away leaves `slack` as it is: zero stays zero.
        if rounded > 0 { widen(by: rounded) }
        lost = kept
    }

    /// Adds to `slack`, upwards: the next double above the rounded sum is not below the
    /// exact one, so `slack` is never less than the amounts it stands for.
    private mutating func widen(by amount: Double) {
        slack = (slack + amount).nextUp
    }

    var value: Double { sum + lost }
}

extension CompiledLP {
    /// A lower bound on the minimum of this problem, in its minimization form, from `y`: one
    /// multiplier per row, in the convention of the row duals (`d = c − Aᵀy` is the vector of
    /// reduced costs). `nil` when `y` gives no bound.
    ///
    /// The bound is `Σ_i y_i·b_i + Σ_j d_j·b_j + c0`, where a positive multiplier takes the
    /// lower bound of its row or column for `b` and a negative one the upper bound:
    /// `Σ_i (y_i⁺·rl_i − y_i⁻·ru_i) + Σ_j (d_j⁺·xl_j − d_j⁻·xu_j) + c0` (`dualBound_formula`).
    /// In exact arithmetic it is at most `cᵀx + c0` at every feasible point, for every `y`
    /// (`weak_duality`). It is equal to it at a feasible point in complementary slackness
    /// with `y`, and at no other (`tight_of_cs`, `cs_of_tight`); such a point is optimal
    /// (`optimal_of_cs`). For a model that maximizes, `reportedObjective(bound)` is an upper
    /// bound on its maximum. Integrality is not read: the bound is the relaxation's, and
    /// holds for the integer points because they are among its points.
    ///
    /// A row's multiplier of zero needs no bound and reads none, and neither does a reduced
    /// cost that is zero with nothing rounded away beside it. In exact arithmetic a
    /// multiplier that leans on a bound that is not a finite number gives no bound
    /// (`dualBound_none_iff`). Here such a multiplier is dropped where it is small: a reduced
    /// cost of magnitude at most `tolerance·max(1, abs(c_j))`, a row's multiplier of
    /// magnitude at most `tolerance·max(1, abs(y_i))`, which for a tolerance below 1 is the
    /// tolerance itself (`row_limit_is_the_tolerance`). Its term is left out of the bound
    /// and its magnitude is added to `droppedMultipliers`. A larger one gives `nil`, and so
    /// does one that is not finite, at every tolerance. So does a `y` that has not one entry
    /// per row, and a sum that is not finite, as a multiplier that is not a number or a
    /// product that overflows leaves it. With every bound of the problem finite, every
    /// finite `y` whose sums stay finite gives a bound, and nothing is dropped.
    ///
    /// What is dropped is not bounded by its magnitude: the term left out is the multiplier
    /// times a variable or a row's value that has no limit on that side, so a bound with
    /// `droppedMultipliers > 0` can be above the minimum (specification v0.2 §13.17 item
    /// 13 (b); `uncertain_zero_unsound`: 4 where the minimum is 0, with 2^-60 dropped;
    /// `e19_drop_grows_with_cost`: 2^29 above a minimum of −2^53).
    ///
    /// In doubles the sums keep what their additions and their products round away, and a
    /// reduced cost meets its bound with both parts of its sum. What the two parts of a
    /// reduced cost may still be off by is kept with them. A reduced cost that is no larger
    /// than that amount has no sign the doubles can vouch for, and may be zero or not: it is
    /// taken as it reads only where its column has both bounds. Where one is missing it
    /// counts as a multiplier on a missing bound, whichever bound it reads as leaning on,
    /// with that amount added to its magnitude: dropped within the limit, `nil` beyond it
    /// (`e17_cancelling_pairs`: a reduced cost that is exactly zero is reported as dropped,
    /// with a magnitude near 1e-36; `refused_one_bound`: one that leans on a bound that is
    /// there is dropped all the same).
    ///
    /// The result is not a proof to its last place. It is the double nearest to the sum the
    /// function carries, half a unit in its last place from it at most (`e8_last_place`: 1
    /// above a minimum of 10^16 − 1). And that sum can be above the exact bound by what each
    /// reduced cost is off by times the bound it meets (`boundWith_slack_le`), and by what
    /// the bound's own sum rounded away beside its two parts. Those amounts are of the
    /// second order in the rounding unit, measured against the products that were summed,
    /// `a_ij·y_i·b_j`, and not against the result (`second_order_excess`: 4 where the exact
    /// bound and the minimum are 0, beside products of 2^115). For a product too small for
    /// its rounding to be a double they are as large as the product (`e18_tiny_product`).
    /// Summed from rounded products the bound would be off by the rounding of one product
    /// times the bound of its column (`e4_rounded_product`: 0 where the minimum is −32).
    ///
    /// The matrix is taken to store each position once, as `SparseCSC.fromTriplets` leaves
    /// it: entries stored for one position are added, as they are in `A·x`. One pass over the
    /// matrix: O(m + n + its nonzeros).
    public func dualBound(
        y: [Double], tolerance: Double = Tolerances.default.dualFeasibility
    ) -> (bound: Double, droppedMultipliers: Double)? {
        guard y.count == m else { return nil }
        var total = NeumaierSum()
        var dropped = 0.0
        total.add(c0)
        for i in 0..<m {
            let multiplier = y[i]
            if multiplier == 0 { continue }
            // A multiplier that is not a number compares false and leans on the upper bound:
            // either that is not finite, or the product is not.
            let bound = multiplier > 0 ? rl[i] : ru[i]
            guard bound.isFinite else {
                // The limit as written is met by ±∞, which is no multiplier to drop.
                let magnitude = Swift.abs(multiplier)
                guard magnitude.isFinite && magnitude <= tolerance * Swift.max(1, magnitude) else { return nil }
                dropped += magnitude
                continue
            }
            total.add(multiplier, times: bound)
        }
        for j in 0..<n {
            var d = NeumaierSum()
            d.add(c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                d.add(-a.values[p], times: y[Int(a.rowIndex[p])])
            }
            // The rounded sum of the two parts has their sign, is zero only where they
            // cancel, and is beyond `slack` only where they are. The exact reduced cost is
            // within `slack` of them, so beyond it its sign is the one read here
            // (`sign_of_slack`).
            let reducedCost = d.value
            let limit = tolerance * Swift.max(1, Swift.abs(c[j]))
            if d.slack > 0 && !(Swift.abs(reducedCost) > d.slack) && !(xl[j].isFinite && xu[j].isFinite) {
                // It may lean either way, or not at all, and one of the two bounds is
                // missing: a multiplier on a missing bound, as large as it may be.
                let magnitude = Swift.abs(reducedCost) + d.slack
                guard magnitude.isFinite && magnitude <= limit else { return nil }
                dropped += magnitude
                continue
            }
            // Zero with nothing rounded away beside the two parts is zero. Zero within what
            // they may be off by adds nothing to the sum the function carries.
            if reducedCost == 0 { continue }
            let bound = reducedCost > 0 ? xl[j] : xu[j]
            guard bound.isFinite else {
                let magnitude = Swift.abs(reducedCost)
                guard magnitude.isFinite && magnitude <= limit else { return nil }
                dropped += magnitude
                continue
            }
            total.add(d.sum, times: bound)
            total.add(d.lost, times: bound)
        }
        // A sum that left the doubles on the way is ±∞ or not a number here: no bound.
        let bound = total.value
        guard bound.isFinite && dropped.isFinite else { return nil }
        return (bound, dropped)
    }
}
