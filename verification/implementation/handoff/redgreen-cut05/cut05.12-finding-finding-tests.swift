// CUT-05.12: one finding on the row, found before the function was built, as a test that
// fails as the code stands and says what should hold. Ready to paste into
// `CutReviewFindingTests` (Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift); it
// needs nothing but what that file imports.

    /// CUT-05.12, the one step of the row (the session: a finding on the row's words, measured
    /// before `gomoryRow` of a whole row was built; nothing is built on it). The row computes
    /// each coefficient as γ by `gamma(integer:f0:)` or `gamma(continuous:f0:)`, raised by
    /// `error / min(f₀, 1 − f₀)` and "stepped `.nextUp`". The cut is proved for a coefficient
    /// that is **at least** the exact γ of the computed entry plus the exact raise
    /// (`W6c_computed_cut`, `F1_pipeline`: `γ(â_j, f₀) + e_j / mu f₀ ≤ g_j`), and §6.5 step 3
    /// asks for it: "γ, e′_j and the quotient upward".
    ///
    /// The two formulas are computed to nearest, and not in one operation: the fraction's
    /// complement and `1 − f₀` round before the quotient does. The computed γ lies up to two
    /// doubles below the exact one for a continuous t (a < 0 and f₀ < 0.5) and up to three for
    /// an integer t, so one step leaves it below: measured in
    /// `CutTests.theRoundingOfGammaIsMeasured` (after one step 1,041 of 120,000 cases are
    /// still below, 293 continuous and 748 integer, by at most 2·2⁻⁵³ of γ).
    ///
    /// The three coefficients below are the row's, for an entry without an error: the
    /// formula, stepped once. When the function exists they are its terms. Each comparison
    /// is multiplied through by `1 − f₀` and summed exactly (`Tableau.addProduct`,
    /// `Tableau.renormalized`: nothing is lost in these sums, which is asked too).
    @Test func aCoefficientSteppedOnceIsAtLeastTheGammaOfItsEntry() throws {
        /// Whether `Σ x·y ≥ 0`, with the sum measured.
        func isNotNegative(_ products: [(Double, Double)]) -> Bool {
            var (high, low, lost) = (0.0, 0.0, 0.0)
            for (x, y) in products { Tableau.addProduct(x, y, high: &high, low: &low, error: &lost) }
            let sum = Tableau.renormalized(high: high, low: low, error: lost)
            #expect(abs(sum.value) / 2 > sum.error, "the sum is not known to this precision")
            return sum.value >= 0
        }
        // A continuous t with a = −1 at f₀ = 0.46: γ = 1 / (1 − f₀), so g·(1 − f₀) ≥ 1 is
        // asked. `1 − 0.46` rounds up and the quotient down: 1.27 doubles below, 0.27 after
        // the step.
        var g = try #require(GomoryCuts.gamma(continuous: -1, f0: 0.46)).nextUp
        #expect(isNotNegative([(-1, 1), (g, 1), (-g, 0.46)]))
        // An integer t with a = 0.3 at f₀ = 0.2: the fraction is above f₀, γ = (1 − a) / (1 − f₀),
        // so g·(1 − f₀) ≥ 1 − a is asked. 1.23 doubles below, 0.23 after the step.
        g = try #require(GomoryCuts.gamma(integer: 0.3, f0: 0.2)).nextUp
        #expect(isNotNegative([(-1, 1), (0.3, 1), (g, 1), (-g, 0.2)]))
        // The same with two entries near 0.5, where both differences and the quotient round
        // the same way: 2.41 doubles below, 1.41 after the step.
        let (a, f0) = (0x1.f68a626c0fd67p-2, 0x1.ee6af41a144b1p-2)
        g = try #require(GomoryCuts.gamma(integer: a, f0: f0)).nextUp
        #expect(isNotNegative([(-1, 1), (a, 1), (g, 1), (-g, f0)]))
    }
