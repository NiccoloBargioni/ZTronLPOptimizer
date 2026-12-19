
    // MARK: CUT-20.4: the best divisor

    /// The measures of a rounded row: `3x̄₁ + 4x̄₂ − 12t ≤ 2` at x̄ = (1, 1.5), t = 0.25 has the
    /// activity 3 + 6 − 3 = 6, the violation 4 and the norm √(9 + 16 + 144) = 13: the efficacy
    /// is 4/13. A row whose coefficients are all 0 has no efficacy, and neither has one whose
    /// norm overflows.
    @Test func theEfficacyIsTheViolationOverTheNorm() {
        let relaxed = Self.relaxedRow([3, 4], weights: [12], rhs: 2)
        let row = MIRRow(integerTerms: relaxed.integerTerms, slackTerms: relaxed.slackTerms, rhs: 2)
        let point = MIRPoint(integer: [1, 1.5], slack: [0.25])
        #expect(row.violation(at: point) == 4)
        #expect(row.efficacy(at: point) == 4.0 / 13)
        #expect(row.violation(at: MIRPoint(integer: [0, 0.25], slack: [1])) == -13)
        #expect(row.efficacy(at: MIRPoint(integer: [0, 0.25], slack: [1])) == -1)
        let empty = Self.relaxedRow([0, 0], weights: [0], rhs: -1)
        #expect(MIRRow(integerTerms: empty.integerTerms, slackTerms: empty.slackTerms, rhs: -1).efficacy(at: point) == nil)
        let huge = Self.relaxedRow([1e200, 1], rhs: 0)
        #expect(MIRRow(integerTerms: huge.integerTerms, slackTerms: [], rhs: 0).efficacy(at: MIRPoint(integer: [1, 1], slack: [])) == nil)
    }

    /// Row CUT-20.4: `x̄₁ − 0.5x̄₂ ≤ 0.25` with x̄₁ in [0, 5] at 5/8 and x̄₂ in [0, 1] at 1, its
    /// upper bound, so that the one divisor is 1.
    /// - δ = 1: β = 0.25, f = 0.25. x̄₁: 1. x̄₂: ⌊−0.5⌋ = −1 and the fraction 0.5 > f:
    ///   −1 + 0.25/0.75 = −2/3. `x̄₁ − (2/3)x̄₂ ≤ 0` has 5/8 − 2/3 = −1/24 at the point: not
    ///   violated.
    /// - δ/2 = 0.5: β = 0.5, f = 0.5; ā = 2 and −1: `2x̄₁ − x̄₂ ≤ 0`, with 5/4 − 1 = 1/4 at the
    ///   point: violated, the efficacy is 0.25/√5.
    /// - δ/4 and δ/8: β = 1 and 2, no fraction, no row.
    /// At x̄₁ = 1/4 the two rows have 1/4 − 2/3 and 1/2 − 1, both below 0: no row is returned.
    @Test func halvingIsTried() throws {
        let relaxed = Self.relaxedRow([1, -0.5], uppers: [5, 1], rhs: 0.25)
        let point = MIRPoint(integer: [0.625, 1], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [1])
        let whole = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        #expect(whole.violation(at: point) < 0 && abs(whole.violation(at: point) + 1.0 / 24) <= 1e-12)
        #expect(MIRCuts.mirRow(relaxed, delta: 0.25) == nil && MIRCuts.mirRow(relaxed, delta: 0.125) == nil)
        let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(best.delta == 0.5)
        #expect(best.row.integerTerms.map(\.coefficient) == [2, -1] && best.row.rhs == 0)
        #expect(best.row == MIRCuts.mirRow(relaxed, delta: 0.5))
        #expect(best.row.violation(at: point) == 0.25 && best.row.efficacy(at: point) == 0.25 / 5.0.squareRoot())
        #expect(MIRCuts.bestMIRRow(relaxed, at: MIRPoint(integer: [0.25, 1], slack: [])) == nil)
        // A row without a divisor, and a row whose point is on the cut and not beyond it:
        // nothing is returned for an efficacy of 0.
        #expect(MIRCuts.bestMIRRow(relaxed, at: MIRPoint(integer: [0, 1], slack: [])) == nil)
        #expect(MIRCuts.bestMIRRow(relaxed, at: MIRPoint(integer: [0.5, 1], slack: [])) == nil)
        #expect(MIRCuts.mirRow(relaxed, delta: 0.5)?.violation(at: MIRPoint(integer: [0.5, 1], slack: [])) == 0)
    }

    /// Of two divisors the more efficacious wins, wherever it is in the list.
    /// `1.75x̄₁ + 1.25x̄₂ ≤ 2.25` at (0.75, 0.5), both strictly inside [0, 2] and [0, 3]; the
    /// list is 1.75, 1.25.
    /// - δ = 1.75: β = 9/7, f = 2/7; x̄₁: 1; x̄₂: 5/7 > f: (3/7)/(5/7) = 0.6. `x̄₁ + 0.6x̄₂ ≤ 1`
    ///   has 0.75 + 0.3 − 1 = 0.05: efficacy 0.05/√1.36 = 0.0429.
    /// - δ = 1.25: β = 1.8, f = 0.8; x̄₁: ⌊1.4⌋ = 1 and 0.4 ≤ f: 1; x̄₂: 1. `x̄₁ + x̄₂ ≤ 1` has
    ///   0.25: efficacy 0.25/√2 = 0.1768. This one wins.
    /// - its parts 0.625, 0.3125, 0.15625 give `2.5x̄₁ + 2x̄₂ ≤ 3`, `5.5x̄₁ + 4x̄₂ ≤ 7` and
    ///   `11x̄₁ + 8x̄₂ ≤ 14`, which the point does not violate.
    /// With the two values exchanged, (0.5, 0.75), the list is 1.25, 1.75 and the rows have
    /// 0.5 + 0.45 − 1 < 0 and 0.25: the same row wins from the other place.
    @Test func theMostEfficaciousDivisorWins() throws {
        let relaxed = Self.relaxedRow([1.75, 1.25], uppers: [2, 3], rhs: 2.25)
        let point = MIRPoint(integer: [0.75, 0.5], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [1.75, 1.25])
        let first = try #require(MIRCuts.mirRow(relaxed, delta: 1.75))
        #expect(abs((first.efficacy(at: point) ?? .nan) - 0.05 / 1.36.squareRoot()) <= 1e-12)
        let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(best.delta == 1.25 && best.row.integerTerms.map(\.coefficient) == [1, 1] && best.row.rhs == 1)
        #expect(abs((best.row.efficacy(at: point) ?? .nan) - 0.25 / 2.0.squareRoot()) <= 1e-12)
        for part in [2.0, 4, 8] {
            let row = try #require(MIRCuts.mirRow(relaxed, delta: 1.25 / part))
            #expect(row.violation(at: point) < 0, "δ = \(1.25 / part)")
        }
        let exchanged = MIRPoint(integer: [0.5, 0.75], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: exchanged) == [1.25, 1.75])
        let again = try #require(MIRCuts.bestMIRRow(relaxed, at: exchanged))
        #expect(again.delta == 1.25 && again.row == best.row)
    }

    /// Among equal efficacies the larger δ wins.
    ///
    /// **Two divisors of the list.** `−x̄₁ + 1.5x̄₂ + 1.75x̄₃ ≤ 0.75` is rounded to the same
    /// row by 1 and by 1.5. δ = 1: β = 0.75, f = 0.75; ā = −1, 1.5, 1.75 give −1, 1 (0.5 ≤ f)
    /// and 1 (0.75 ≤ f); ⌊β⌋ = 0. δ = 1.5: β = 0.5, f = 0.5; ā = −2/3, 1, 7/6 give −1 (the
    /// fraction 1/3 ≤ f), 1 and 1 (1/6 ≤ f); ⌊β⌋ = 0. Both are `−x̄₁ + x̄₂ + x̄₃ ≤ 0`. At
    /// (1.25, 0.5, 1), with x̄₃ at its upper bound, the list is 1 (x̄₁ is the larger), then
    /// 1.5, and the violation is −1.25 + 0.5 + 1 = 0.25 for both: the answer is δ = 1.5, the
    /// second of the list. At (0.5, 0.75, 1) the list is 1.5, then 1, and the violation is
    /// 1.25: the answer is δ = 1.5, the first. (The points are not points of the row: the
    /// choice does not ask that.)
    ///
    /// **A divisor and its part.** `2x̄₁ + 4x̄₂ ≤ 4.5` with x̄₂ at its upper bound 1 and x̄₁
    /// at 0.25. δ = 2: β = 2.25, f = 0.25: `x̄₁ + 2x̄₂ ≤ 2`, violated by 0.25 with the norm √5.
    /// δ/2 = 1: β = 4.5, f = 0.5: `2x̄₁ + 4x̄₂ ≤ 4`, violated by 0.5 with the norm 2√5: the
    /// same efficacy, to the last bit. The answer is δ = 2.
    @Test func amongEqualEfficaciesTheLargerDivisorWins() throws {
        let relaxed = Self.relaxedRow([-1, 1.5, 1.75], uppers: [3, 3, 1], rhs: 0.75)
        #expect(MIRCuts.mirRow(relaxed, delta: 1) == MIRCuts.mirRow(relaxed, delta: 1.5))
        #expect(MIRCuts.mirRow(relaxed, delta: 1)?.integerTerms.map(\.coefficient) == [-1, 1, 1])
        for (values, list, violation) in [([1.25, 0.5, 1], [1, 1.5], 0.25), ([0.5, 0.75, 1], [1.5, 1], 1.25)] {
            let point = MIRPoint(integer: values, slack: [])
            #expect(MIRCuts.divisors(relaxed, at: point) == list)
            let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
            #expect(best.delta == 1.5 && best.row.violation(at: point) == violation, "\(values): δ = \(best.delta)")
        }
        let doubled = Self.relaxedRow([2, 4], uppers: [3, 1], rhs: 4.5)
        let point = MIRPoint(integer: [0.25, 1], slack: [])
        let whole = try #require(MIRCuts.mirRow(doubled, delta: 2))
        let half = try #require(MIRCuts.mirRow(doubled, delta: 1))
        #expect(whole.efficacy(at: point) == half.efficacy(at: point) && whole.efficacy(at: point) == 0.25 / 5.0.squareRoot())
        #expect(MIRCuts.divisors(doubled, at: point) == [2])
        #expect(MIRCuts.bestMIRRow(doubled, at: point)?.delta == 2)
    }

    /// Where no divisor of the list gives a row, nothing is divided and there is no answer,
    /// though a part of the divisor would give a violated row. `4x̄ ≤ 4.125` at x̄ = 1.03125:
    /// δ = 4 has β = 1.03125, a fraction of 0.03125, outside the window. δ = 2 has β = 2.0625,
    /// f = 0.0625, and gives `2x̄ ≤ 2`, which the point violates by 0.0625. This is the reading
    /// of "the best of them divided by 2, 4 and 8" that is built (specification §13.17).
    @Test func whenNoDivisorGivesARowNothingIsHalved() throws {
        let relaxed = Self.relaxedRow([4], uppers: [3], rhs: 4.125)
        let point = MIRPoint(integer: [1.03125], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [4] && MIRCuts.mirRow(relaxed, delta: 4) == nil)
        let half = try #require(MIRCuts.mirRow(relaxed, delta: 2))
        #expect(half.integerTerms.map(\.coefficient) == [2] && half.rhs == 2 && half.violation(at: point) == 0.0625)
        #expect(MIRCuts.bestMIRRow(relaxed, at: point) == nil)
    }
