
// MARK: - CUT-20.2: the rounding for a divisor

/// A relaxed row rounded for a divisor (§6.10 step 3), as `MIRCuts.mirRow` returns it:
///
///     Σ G_j·x̄_j  −  Σ ω_k·t_k  ≤  rhs
///
/// in the variables of the relaxed row it was made from, term for term: `integerTerms[p]` is
/// that row's `integerTerms[p]` with `G_p` as its coefficient (a coefficient of 0 stays a
/// term, so that the two rows are read with the same point), `slackTerms[q]` its
/// `slackTerms[q]` with `ω_q` as its weight, and `rhs` is `⌊β⌋`.
struct MIRRow: Sendable, Equatable {
    /// The integer terms of the relaxed row; `coefficient` is `G_j`.
    var integerTerms: [SubstitutedRow.IntegerTerm]
    /// The slack terms of the relaxed row; `weight` is `ω_k`, at least 0: the row holds
    /// `−ω_k·t_k`.
    var slackTerms: [RelaxedRow.SlackTerm]
    /// `⌊β⌋`, an integer.
    var rhs: Double
}

extension MIRCuts {
    /// The least fraction of `b′/δ` for which a row is rounded (§6.10 step 3; 0.05,
    /// `BranchAndBoundConstants.mirMinFraction`).
    static let minFraction = BranchAndBoundConstants.mirMinFraction
    /// The largest such fraction (0.95, `BranchAndBoundConstants.mirMaxFraction`).
    static let maxFraction = BranchAndBoundConstants.mirMaxFraction

    /// The mixed-integer rounding of `r` for the divisor `delta` (§6.10 step 3), or `nil`.
    ///
    /// **The formula.** With `β = b′/δ`, `f = β − ⌊β⌋`, `ā_j = a′_j/δ` and
    /// `f_j = ā_j − ⌊ā_j⌋`:
    ///
    ///     Σ (⌊ā_j⌋ + max(0, f_j − f)/(1 − f))·x̄_j  −  Σ (weight_k/(δ·(1 − f)))·t_k  ≤  ⌊β⌋
    ///
    /// It holds at every point of the relaxed row with every `x̄_j` an integer that is at
    /// least 0 and every `t_k` at least 0 (`M3_cut` of `verification/lean/MIRRounding.lean`,
    /// after `D1_divide`). It needs all three: `M5_needs_integers`, `M6a_needs_nonneg_x`,
    /// `M6b_needs_nonneg_s`.
    ///
    /// **`nil`** unless `minFraction ≤ f ≤ maxFraction` (0.05 and 0.95), for the f that is
    /// computed (below); for a `delta` that is not above 0 or not finite; and where a number
    /// of the row or of the result is not finite, or a weight is below 0 or a NaN.
    ///
    /// **Every number is rounded to the side on which the row stays implied.** The doubles
    /// stored are not the formula's numbers; they are numbers for which the row stored is
    /// implied by the relaxed row (`D5_stored_cut_implied`):
    /// - `β̂`, the quotient `b′/δ` rounded upward (`D2_weaker_row`), `k = ⌊β̂⌋`, and
    ///   `f = β̂ − k` rounded upward: `b′/δ ≤ k + f`. The difference is a double for `β̂ ≥ 0`;
    ///   below 0 it can round (`β̂ = −1e-20` has the fraction `1 − 1e-20`);
    /// - per integer term `â`, the quotient `a′/δ` rounded downward, `n = ⌊â⌋`, and
    ///   `g = â − n` rounded downward: `n + g ≤ a′/δ` and `0 ≤ g < 1`. To nearest `g` can
    ///   come to 1, and the coefficient to `n + 1`, above the formula's;
    /// - the coefficient `G(n, g, f)`: `n` where `g ≤ f`, else `n + (g − f)/(1 − f)` with
    ///   the difference rounded downward, `1 − f` upward, the quotient downward and the sum
    ///   downward: not above `G(n, g, f)` (`D3_coefficient_rounded`);
    /// - per slack term `(weight/δ)/(1 − f)` with both quotients rounded upward and `1 − f`
    ///   downward: not below the exact one (`D4_slack_rounded`);
    /// - `rhs = k`, exactly.
    /// A coefficient of an integer term that is smaller, and a weight that is larger, make a
    /// weaker row because `x̄ ≥ 0` and `t ≥ 0`.
    ///
    /// **What is given away.** Against the formula on the row's own numbers, each stored
    /// coefficient is not above the formula's and each weight not below it, and they differ
    /// by rounding: a few units in the last place of `β`, taken over `1 − f`, which is at
    /// least 0.05. Where every quotient and difference is a double (dyadic data, a divisor
    /// that is a power of 2), the row stored is the formula's, exactly.
    ///
    /// **The window is read on the computed f,** which is not below the exact fraction and
    /// is above it by rounding at most: a `b′/δ` with the fraction 0.95 exactly can be
    /// refused (3.95 is a double above 3.95, and its fraction is above the double 0.95).
    ///
    /// Cost: O(terms); per integer term two divisions and a few additions.
    ///
    /// - Parameter delta: the divisor δ.
    static func mirRow(_ r: RelaxedRow, delta: Double) -> MIRRow? {
        guard delta > 0, delta.isFinite, r.rhs.isFinite else { return nil }
        // β̂ is not below b′/δ; f is not below β̂ − k.
        let beta = quotientUpward(signed: r.rhs, delta)
        guard beta.isFinite else { return nil }
        let k = beta.rounded(.down)
        let f = Tableau.sumUpward(beta, -k)
        guard f >= minFraction, f <= maxFraction else { return nil }
        // 1 − f, not below it and not above it.
        let restUpward = Tableau.sumUpward(1, -f)
        let restDownward = -Tableau.sumUpward(f, -1)
        var row = MIRRow(integerTerms: r.integerTerms, slackTerms: r.slackTerms, rhs: k)
        for (p, term) in r.integerTerms.enumerated() {
            // â is not above a′/δ; n + g is not above â.
            let ratio = quotientDownward(signed: term.coefficient, delta)
            guard ratio.isFinite else { return nil }
            let n = ratio.rounded(.down)
            let g = -Tableau.sumUpward(n, -ratio)
            var coefficient = n
            if g > f {
                let excess = -Tableau.sumUpward(f, -g)
                let share = quotientDownward(excess, restUpward)
                coefficient = -Tableau.sumUpward(-n, -share)
            }
            guard coefficient.isFinite else { return nil }
            row.integerTerms[p].coefficient = coefficient
        }
        for (q, term) in r.slackTerms.enumerated() {
            guard term.weight >= 0, term.weight.isFinite else { return nil }
            let weight = Tableau.quotientUpward(Tableau.quotientUpward(term.weight, delta), restDownward)
            guard weight.isFinite else { return nil }
            row.slackTerms[q].weight = weight
        }
        return row
    }

    // MARK: Quotients rounded to a side

    /// `x / y` rounded downward, for `x ≥ 0` and `y > 0`: never above the exact quotient, and
    /// never below 0. The mirror of `Tableau.quotientUpward`: the computed quotient where the
    /// division was exact or rounded down, the next double below it where it rounded up,
    /// which the remainder `x − q·y` says (one fused multiply-add). A quotient whose product
    /// with `y` is below `Tableau.smallestCertifiedProduct`, or that is subnormal, is stepped
    /// down without asking: that remainder is not to be trusted. Infinite or not a number
    /// where the computed quotient is.
    static func quotientDownward(_ x: Double, _ y: Double) -> Double {
        let q = x / y
        if x == 0 || !q.isFinite || q == 0 { return q }
        let uncertain = q * y < Tableau.smallestCertifiedProduct || q.isSubnormal
        return (x.addingProduct(-q, y) < 0 || uncertain) ? q.nextDown : q
    }

    /// `x / y` rounded downward for `x` of either sign and `y > 0`: below 0 it is the
    /// quotient of the magnitudes rounded upward, negated.
    private static func quotientDownward(signed x: Double, _ y: Double) -> Double {
        x >= 0 ? quotientDownward(x, y) : -Tableau.quotientUpward(-x, y)
    }

    /// `x / y` rounded upward for `x` of either sign and `y > 0`.
    private static func quotientUpward(signed x: Double, _ y: Double) -> Double {
        x >= 0 ? Tableau.quotientUpward(x, y) : -quotientDownward(-x, y)
    }
}
