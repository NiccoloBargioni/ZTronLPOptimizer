// CUT-05.14: three findings of the build, one rule: a small coefficient is dropped or raised
// for whatever it costs. Each is a test that fails as the code stands and says what should
// hold. Ready to paste into `CutReviewFindingTests`
// (Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift); they need nothing but what
// that file imports, and `denseMIP`.

    /// CUT-05.14, the owner's open choice (known before the build; the row's reading is
    /// built and nothing is repaired: "where one of the two bounds is infinite, the one that
    /// is left"). A coefficient below the floor, 2e-6 of the largest, on a column with no
    /// upper bound cannot be dropped and is raised to the floor about its lower bound. The
    /// raise costs `(floor − a)` times the distance of the column from that bound, with
    /// nothing to hold it. Here the coefficient is noise, 1e-16 of the largest, and the
    /// column is at 1e6 from 0: the cut is violated by 1 at the point, and after the cleaning
    /// its left side there is 2 against a right-hand side of 1. `clean` rejects it for its
    /// efficacy: a healthy cut is lost.
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    ///
    /// Measured on the 13 netlib LPs (the preview of
    /// `CutTests.theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`, to nearest): of
    /// 620 cuts violated by 1, the rule leaves 322 with more than 99% of their violation
    /// and 562 with more than 50%, and 46 lose all of it; the 23,332 coefficients that can
    /// only be raised take 508.75 together. With such a coefficient left as it is the three
    /// counts are 540, 616 and 1.
    @Test func aNoiseCoefficientThatCanOnlyBeRaisedDoesNotCostTheCut() {
        // x₀ + 1e-16·x₁ ≥ 1 with x₀ in [0, 10] and x₁ in [0, +∞), at the point (0, 1e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, .infinity], integer: [])
        let point: [Double] = [0, 1e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-16], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.99, "the cut is violated by 1 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }

    /// CUT-05.14, the other side of the same rule, found in the build (not repaired). A
    /// coefficient below the floor that can only be dropped, the bound a raise needs being
    /// infinite, is dropped for `|a|` times the distance of its column from the bound it is
    /// dropped at. Such a coefficient need not be noise: here it is 1e-6 of the largest, half
    /// the floor, on a column at 2e6 from its bound, and its term is worth 2 beside a
    /// right-hand side of 1. The cut is violated by 0.5 at the point; without the term it is
    /// x₀ ≥ 1, which the point satisfies, and `clean` rejects it for its efficacy.
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    ///
    /// Measured on the 13 netlib LPs (the same preview): the 5,313 coefficients that can
    /// only be dropped take 6.13 together; 80 of the 620 cuts lose more than 1% of their
    /// violation to them, and one loses all of it (scagr7, the row of column 69: 1.24). It
    /// is the one cut that is still lost when the coefficients that can only be raised are
    /// left as they are; with those that can only be dropped left as well, no cut loses
    /// anything.
    @Test func aSmallCoefficientThatCanOnlyBeDroppedDoesNotCostTheCut() {
        // x₀ − 1e-6·x₁ ≥ 1 with x₀ in [0, 10] and x₁ in [0, +∞), at the point (2.5, 2e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [10, .infinity], integer: [])
        let point: [Double] = [2.5, 2e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, -1e-6], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.49, "the cut is violated by 0.5 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }

    /// CUT-05.14, the same rule with both bounds finite, found in the build (not repaired;
    /// low: it takes a range of 1e13, and no coefficient of the 83 measured problems loses a
    /// cut this way: on netlib every small coefficient has one infinite bound, and on the 70
    /// generated problems the cheaper way takes 2.8e-6 of a cut at most). The cheaper of the
    /// two ways is taken whatever it costs. Here the coefficient is 1e-13 of the largest on a
    /// column in [0, 1e13] at 1e6: a raise costs 2 and a drop 1, the cut is violated by 0.5,
    /// and the drop leaves x₀ ≥ (about) 0. (`CutTests.lowEfficacyRejects` has the same
    /// numbers, for the efficacy test that then rejects the cut.)
    ///
    /// What should hold: the cleaned cut of a healthy cut is still violated at the point.
    @Test func theCheaperWayOfASmallCoefficientDoesNotCostTheCut() {
        // x₀ + 1e-13·x₁ ≥ 1 with x₀ in [0, 1] and x₁ in [0, 1e13], at the point (0.5, 1e6).
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [.infinity], xl: [0, 0], xu: [1, 1e13], integer: [])
        let point: [Double] = [0.5, 1e6]
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .gomory)
        #expect(cut.violation(at: point) > 0.49, "the cut is violated by 0.5 before the cleaning")
        let cleaned = cut.clean(against: lp, minEfficacy: Cuts.default.minEfficacy, at: point)
        #expect((cleaned?.violation(at: point) ?? -.infinity) > 0)
    }
