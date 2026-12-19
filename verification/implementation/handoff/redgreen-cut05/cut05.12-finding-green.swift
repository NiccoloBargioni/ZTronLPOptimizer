// CUT-05.12: the finding of the step, `aCoefficientSteppedOnceIsAtLeastTheGammaOfItsEntry`,
// with its three coefficients taken from the function as built (the decision: every operation
// of the formula toward the weaker cut). It passes: finding-green-run.log. Ready to paste in
// place of the failing test of the same name; it needs nothing but what
// `CutReviewFindingTests.swift` and `CutTests+ReviewGaps.swift` import, and `denseMIP`.

    /// CUT-05.12, the finding on the row's one step (the session; graded high; decided:
    /// every operation of the formula toward the weaker cut). The row computed each
    /// coefficient as γ by `gamma(integer:f0:)` or `gamma(continuous:f0:)`, raised and
    /// "stepped `.nextUp`"; the two formulas round to nearest in up to three operations, and
    /// the result lies up to three doubles below the exact γ of its entry
    /// (`CutTests.theRoundingOfGammaIsMeasured`; `G7_cont`, `G7_int`, `G7_int_near_half` of
    /// `verification/lean/GomoryUpward.lean`), so one step left it below. The cut is proved
    /// for a coefficient that is **at least** the exact γ of the computed entry plus the
    /// exact raise (`G4_coefficient`, `G4_upward_cut`).
    ///
    /// The three coefficients below are the terms of `gomoryRow` for a whole row, each for an
    /// entry without an error in a row whose fraction is given: the same three cases, the
    /// same comparisons. Each comparison is multiplied through by `1 − f₀` and summed exactly
    /// (`Tableau.addProduct`, `Tableau.renormalized`: nothing is lost in these sums, which is
    /// asked too).
    @Test func aCoefficientSteppedOnceIsAtLeastTheGammaOfItsEntry() throws {
        /// Whether `Σ x·y ≥ 0`, with the sum measured.
        func isNotNegative(_ products: [(Double, Double)]) -> Bool {
            var (high, low, lost) = (0.0, 0.0, 0.0)
            for (x, y) in products { Tableau.addProduct(x, y, high: &high, low: &low, error: &lost) }
            let sum = Tableau.renormalized(high: high, low: low, error: lost)
            #expect(abs(sum.value) / 2 > sum.error, "the sum is not known to this precision")
            return sum.value >= 0
        }
        /// The coefficient `gomoryRow` gives the entry `a` in a row whose fraction is `f0`, on
        /// a continuous t or on an integer one. The row is built by hand over two columns:
        /// x₀ fixed at 1 with the entry `−f0`, which makes the right-hand side `f0` with
        /// nothing rounded, and x₁ in [0, 10] at its lower bound with the entry `a`. No entry
        /// has an error, so the coefficient is the formula's, with nothing added.
        func coefficient(of a: Double, f0: Double, integer: Bool) throws -> Double {
            let lp = denseMIP(
                c: [1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [1, 0], xu: [1, 10],
                integer: integer ? [1] : [])
            let basis = Basis(status: [.fixed, .atLower, .basic], basic: [2])
            let row = Tableau.Row(structural: [(0, -f0, 0, 0), (1, a, 0, 0)], logical: [], basicColumn: 2, value: 0)
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [1, 0]).get()
            #expect(cut.fraction == f0 && cut.valueError == 0 && cut.terms.count == 1)
            return try #require(cut.terms.first).gamma
        }
        // A continuous t with a = −1 at f₀ = 0.46: γ = 1 / (1 − f₀), so g·(1 − f₀) ≥ 1 is
        // asked. To nearest `1 − 0.46` rounds up and the quotient down: 1.27 doubles below,
        // 0.27 after one step. Here the difference is taken downward and the quotient upward.
        var g = try coefficient(of: -1, f0: 0.46, integer: false)
        #expect(isNotNegative([(-1, 1), (g, 1), (-g, 0.46)]))
        // An integer t with a = 0.3 at f₀ = 0.2: the fraction is above f₀, γ = (1 − a) / (1 − f₀),
        // so g·(1 − f₀) ≥ 1 − a is asked. To nearest 1.23 doubles below, 0.23 after one step.
        g = try coefficient(of: 0.3, f0: 0.2, integer: true)
        #expect(isNotNegative([(-1, 1), (0.3, 1), (g, 1), (-g, 0.2)]))
        // The same with two entries near 0.5, where both differences and the quotient round
        // the same way: to nearest 2.41 doubles below, 1.41 after one step.
        let (a, f0) = (0x1.f68a626c0fd67p-2, 0x1.ee6af41a144b1p-2)
        g = try coefficient(of: a, f0: f0, integer: true)
        #expect(isNotNegative([(-1, 1), (a, 1), (g, 1), (-g, f0)]))
    }
