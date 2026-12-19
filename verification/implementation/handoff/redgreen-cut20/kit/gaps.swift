
    // MARK: Review of CUT-20.1 (the relaxation)

    /// Finding 4: a coefficient below 0 stays however small, down to the smallest double there
    /// is, and the smallest one above 0 is dropped. Mutant: "not c′ ≥ −1e-310" for "not
    /// c′ ≥ 0", which drops the subnormal ones and leaves a row that its base does not imply.
    @Test func theSmallestNegativeCoefficientStays() {
        let tiny = Double.leastNonzeroMagnitude
        let row = SubstitutedRow(
            integerTerms: [.init(column: 0, coefficient: 1, complemented: false, upper: 3)],
            continuousTerms: [
                .init(column: 1, coefficient: -tiny, kind: .lowerBound),
                .init(column: 2, coefficient: tiny, kind: .lowerBound),
                .init(column: 3, coefficient: -1e-310, kind: .upperBound),
            ], rhs: 2.5)
        #expect(
            MIRCuts.relaxed(row).slackTerms == [
                .init(column: 1, weight: tiny, kind: .lowerBound),
                .init(column: 3, weight: 1e-310, kind: .upperBound),
            ])
    }

    // MARK: Review of CUT-20.2 (the rounding)

    /// Finding 1: each rounding of `mirRow` is on its own side. On each of these rows
    /// `a′·x̄ − s ≤ b′` one rounding decides: turned the other way, or taken to nearest, it
    /// puts the coefficient above the formula's or the weight below it. The formula's numbers
    /// are computed in exact fractions of the doubles (`handoff/redgreen-cut20/model/gaps.py`)
    /// and written as the largest double not above the coefficient and the least double not
    /// below the weight. Mutants, one a row and in this order: f to nearest; f downward; the
    /// ratio a′/δ to nearest; the excess g − f upward; the share to nearest; n + share to
    /// nearest; 1 − f downward in the share; 1 − f upward in the weight.
    @Test func eachRoundingOfTheRowIsOnItsOwnSide() throws {
        // (a′, δ, b′; the coefficient rounded down, the weight rounded up, ⌊β⌋)
        let witnesses: [(a: Double, delta: Double, rhs: Double, g: Double, w: Double, k: Double)] = [
            (-4, 1, -0.3, -4, 3.3333333333333335, -1),
            (-1.45, 1, -0.45, -2, 2.2222222222222223, -1),
            (-3.6, 3, -3.95, -1.6315789473684212, 1.0526315789473684, -2),
            (-3.05, 1, 0.1, -3.055555555555556, 1.1111111111111112, 0),
            (-3.05, 1, -3.9, -3.055555555555556, 1.1111111111111114, -4),
            (-3.3, 1, -3.9, -3.3333333333333335, 1.1111111111111114, -4),
            (0.1, 1, 0.05, 0.05263157894736842, 1.0526315789473686, 0),
            (-4, 1, 0.05, -4, 1.0526315789473686, 0),
        ]
        for witness in witnesses {
            let relaxed = Self.relaxedRow([witness.a], weights: [1], rhs: witness.rhs)
            let row = try #require(MIRCuts.mirRow(relaxed, delta: witness.delta), "\(witness)")
            let (coefficient, weight) = (row.integerTerms[0].coefficient, row.slackTerms[0].weight)
            #expect(coefficient <= witness.g && coefficient >= witness.g - 1e-12, "\(witness): \(coefficient)")
            #expect(weight >= witness.w && weight <= witness.w + 1e-12, "\(witness): \(weight)")
            #expect(row.rhs == witness.k)
        }
    }

    /// Finding 2: a quotient whose remainder cannot be trusted is stepped down. Here x/y is
    /// about 8.43e-195 and its product with y is below 2⁻⁹⁶⁸: the remainder `x − q·y` comes
    /// out as 0 and says nothing, and the quotient to nearest is above the exact one (exact
    /// fractions: the reviewer's `qd.py`). Mutant: `|| uncertain` left out.
    @Test func aQuotientWhoseRemainderUnderflowsIsSteppedDown() {
        let (x, y) = (1.4551804149449e-310, 1.726160611769185e-116)
        let nearest = x / y
        #expect(nearest == 8.43015652786489e-195)
        #expect(nearest * y < Tableau.smallestCertifiedProduct && x.addingProduct(-nearest, y) >= 0)
        #expect(MIRCuts.quotientDownward(x, y) == nearest.nextDown)
    }

    /// Finding 3, what is built: the window is read on the fraction of the double. Of the
    /// rows `x̄ ≤ k + 0.05` and of the rows `x̄ ≤ k + 0.95` with k from 0 to 99, 74 of each
    /// hundred are refused: for those k the double nearest to k + 0.95 has a fraction above
    /// the double 0.95, and the one nearest to k + 0.05 a fraction below the double 0.05. In
    /// decimals every one of them is at the window's end, which is inside it; the test that
    /// asks for them is in `MIRCutReviewFindingTests`.
    @Test func decimalSidesAtTheWindowsEndsAreMostlyRefused() {
        for end in [0.05, 0.95] {
            let refused = (0..<100).filter {
                MIRCuts.mirRow(Self.relaxedRow([1], rhs: Double($0) + end), delta: 1) == nil
            }
            #expect(refused.count == 74 && Array(refused.prefix(6)) == [2, 3, 4, 5, 6, 7], "\(end): \(refused)")
        }
        #expect(MIRCuts.mirRow(Self.relaxedRow([1], rhs: 3.05), delta: 1) == nil)
        #expect(MIRCuts.mirRow(Self.relaxedRow([1], rhs: 1.05), delta: 1) != nil)
    }

    // MARK: Review of CUT-20.3 (the divisors)

    /// Finding 4: the tolerance is relative to the larger of the two. The reviewer held that
    /// no test can tell it from "relative to the smaller", the two differing by 1e-18 of the
    /// coefficient; a search found pairs of doubles on which the computed comparisons differ
    /// (2,649 of 2,800,000 tried: `handoff/redgreen-cut20/model/tolerance_side.py`). On this
    /// pair `|c − d| ≤ 1e-9·max(c, d)` holds and `|c − d| ≤ 1e-9·min(c, d)` does not: they are
    /// one divisor, the one met first. Mutant: `min` for `max`.
    @Test func theDivisorToleranceIsRelativeToTheLarger() {
        let (c, d) = (3.9404164371577934, 3.94041644109821)
        #expect(abs(c - d) <= 1e-9 * max(c, d) && !(abs(c - d) <= 1e-9 * min(c, d)))
        let relaxed = Self.relaxedRow([c, d], uppers: [4, 4], rhs: 1.5)
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [2, 1], slack: [])) == [c])
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [1, 2], slack: [])) == [d])
    }

    // MARK: Review of CUT-20.4 (the best rounding)

    /// Finding 3: which divisor is divided, and by what. `3x̄₁ + 0.75x̄₂ + 1.25x̄₃ ≤ 1` at
    /// (0, 3.125, 2.625) has the list 0.75, 1.25. The best of the list is 0.75 (1.3818 against
    /// 1.1739); its parts 0.375, 0.1875 and 0.09375 give 1.3818, 1.3856 and 1.3856 again, and
    /// the answer is δ = 0.1875, `16x̄₁ + 4x̄₂ + 6.5x̄₃ ≤ 5`: the larger of two parts that are
    /// level. Mutants: each part taken of the last holder (δ/2, δ/8, δ/64 = 0.01171875, with
    /// 1.3866); the last divisor of the list divided, or the largest (0.625, with 1.4677).
    /// Both mutants find a more efficacious row than the rule does (§13.17, item 50).
    @Test func theBestOfTheListIsDividedByTwoFourAndEight() throws {
        let relaxed = Self.relaxedRow([3, 0.75, 1.25], uppers: [3, 5, 5], rhs: 1)
        let point = MIRPoint(integer: [0, 3.125, 2.625], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [0.75, 1.25])
        let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(best.delta == 0.1875 && best.row.rhs == 5)
        let coefficients = best.row.integerTerms.map(\.coefficient)
        #expect(coefficients[0] == 16 && coefficients[1] == 4 && abs(coefficients[2] - 6.5) <= 1e-12)
        func efficacy(_ delta: Double) -> Double {
            MIRCuts.mirRow(relaxed, delta: delta)?.efficacy(at: point) ?? .nan
        }
        #expect(efficacy(0.75) > efficacy(1.25) && efficacy(0.1875) > efficacy(0.75))
        #expect(efficacy(0.09375) == efficacy(0.1875), "two parts that are level")
        #expect(efficacy(0.625) > efficacy(0.1875) && efficacy(0.01171875) > efficacy(0.1875), "what the rule passes over")
    }

    // MARK: Review of CUT-20.5 (the complementation pass)

    /// Finding 3: the side of a turned row is not below the exact one where one fused
    /// rounding to nearest is. `0.1x̄ ≤ 1` with R = 3: the exact side `1 − 3·0.1`, of the
    /// doubles, is 0.69999999999999998335…; to nearest, fused or not, it is the double 0.7,
    /// which is 0.69999999999999995559…, below it; stored, it is the next double above 0.7.
    /// Mutant: `rhs.addingProduct(−a′, R)` for the sum held to second order and stored upward.
    @Test func theSideOfATurnedRowIsAboveOneFusedRounding() throws {
        let relaxed = Self.relaxedRow([0.1], uppers: [3], rhs: 1)
        let turned = try #require(MIRCuts.complemented(relaxed, term: 0, at: MIRPoint(integer: [1], slack: [])))
        #expect(turned.row.rhs == (0.7).nextUp)
        #expect((1.0).addingProduct(-0.1, 3) == 0.7 && 1.0 - 0.1 * 3 == 0.7)
    }

    /// Finding 4: a rise that is rounding is not a gain. `0.7x̄₁ + 1.1x̄₂ ≤ 0.3` at
    /// (2.375, 0.375) with the ranges 4 and 1: the best rounding has the efficacy
    /// 1.7764765414828938, and with x̄₁ turned 1.7764765414828945: the same cut, as K5 says of
    /// a term at a multiple of the divisor, and 7e-16 more by rounding. The pass leaves the
    /// term as it is. Mutant: `> held` for `> held + complementationGain`. (863 of 60,000
    /// random rows of this kind have such a rise in their first term.)
    @Test func aRiseWithinTheGainIsNotKept() throws {
        let relaxed = Self.relaxedRow([0.7, 1.1], uppers: [4, 1], rhs: 0.3)
        let point = MIRPoint(integer: [2.375, 0.375], slack: [])
        let held = try #require(MIRCuts.bestMIRRow(relaxed, at: point)?.row.efficacy(at: point))
        let turned = try #require(MIRCuts.complemented(relaxed, term: 0, at: point))
        let other = try #require(MIRCuts.bestMIRRow(turned.row, at: turned.point)?.row.efficacy(at: turned.point))
        #expect(other > held && other - held <= 1e-12, "\(held) and \(other)")
        let passed = MIRCuts.complementationPass(relaxed, at: point)
        #expect(passed.row.integerTerms[0].complemented == false && passed.point.integer[0] == 2.375)
    }
