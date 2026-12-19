
    // MARK: CUT-20.2: the rounding for a divisor

    /// A relaxed row from its numbers: shifted integer terms on columns 0, 1, … (with the
    /// upper bounds given, or none), then slack terms on the columns after them, each
    /// measured from its lower bound.
    static func relaxedRow(
        _ coefficients: [Double], uppers: [Double]? = nil, weights: [Double] = [], rhs: Double
    ) -> RelaxedRow {
        RelaxedRow(
            integerTerms: coefficients.indices.map {
                .init(column: Int32($0), coefficient: coefficients[$0], complemented: false, upper: uppers?[$0] ?? inf)
            },
            slackTerms: weights.indices.map {
                .init(column: Int32(coefficients.count + $0), weight: weights[$0], kind: .lowerBound)
            }, rhs: rhs)
    }

    /// Row CUT-20.2 (`M4_example`): `1.9x̄₁ + 2.25x̄₂ − s ≤ 3.75` with δ = 1. β = 3.75, so
    /// ⌊β⌋ = 3, f = 0.75 and 1 − f = 0.25. x̄₁: ⌊1.9⌋ = 1 and f₁ = 0.9 > f: 1 + 0.15/0.25 =
    /// 1.6. x̄₂: ⌊2.25⌋ = 2 and f₂ = 0.25 ≤ f: 2. s: 1/(1·0.25) = 4. So `1.6x̄₁ + 2x̄₂ − 4s ≤ 3`.
    /// With b′ = 3.99 the fraction is 0.99, above 0.95: no row.
    @Test func theFormulaMatchesTheWorkedExample() throws {
        let relaxed = Self.relaxedRow([1.9, 2.25], weights: [1], rhs: 3.75)
        let row = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        #expect(row.integerTerms.count == 2 && row.slackTerms.count == 1)
        #expect(abs((row.integerTerms.first?.coefficient ?? .nan) - 1.6) <= 1e-12)
        #expect(abs((row.integerTerms.last?.coefficient ?? .nan) - 2) <= 1e-12)
        #expect(abs((row.slackTerms.first?.weight ?? .nan) - 4) <= 1e-12)
        #expect(row.rhs == 3)
        #expect(MIRCuts.mirRow(Self.relaxedRow([1.9, 2.25], weights: [1], rhs: 3.99), delta: 1) == nil)
    }

    /// A divisor other than 1, coefficients below 0 and a right-hand side below 0, on numbers
    /// whose quotients are doubles, so that the row stored is the formula's exactly.
    /// `3x̄₁ + 5.25x̄₂ − 2.25x̄₃ − 0.75x̄₄ − 1.5s ≤ 7.5` with δ = 3: β = 2.5, ⌊β⌋ = 2, f = 0.5.
    /// ā = 1, 1.75, −0.75, −0.25. x̄₁: 1. x̄₂: 1 + (0.75 − 0.5)/0.5 = 1.5. x̄₃: ⌊−0.75⌋ = −1
    /// and the fraction 0.25 ≤ f: −1. x̄₄: ⌊−0.25⌋ = −1 and the fraction 0.75: −1 + 0.25/0.5 =
    /// −0.5. s: 1.5/(3·0.5) = 1. The terms keep their column, their side and their upper bound.
    /// `1.5x̄ − s ≤ −2.25` with δ = 1: β = −2.25, ⌊β⌋ = −3, f = 0.75: x̄ gets 1 (0.5 ≤ f),
    /// s gets 1/0.25 = 4.
    @Test func theDivisorScalesTheRow() throws {
        var relaxed = Self.relaxedRow([3, 5.25, -2.25, -0.75], uppers: [4, 1, inf, 7], weights: [1.5], rhs: 7.5)
        relaxed.integerTerms[2].complemented = true
        relaxed.slackTerms[0].kind = .variableUpperBound(binary: 1, bound: 2)
        let row = try #require(MIRCuts.mirRow(relaxed, delta: 3))
        #expect(row.integerTerms.map(\.coefficient) == [1, 1.5, -1, -0.5])
        #expect(row.slackTerms.map(\.weight) == [1] && row.rhs == 2)
        var expected = relaxed.integerTerms
        for (p, coefficient) in [1, 1.5, -1, -0.5].enumerated() { expected[p].coefficient = coefficient }
        #expect(row.integerTerms == expected)
        #expect(row.slackTerms.first?.column == 4 && row.slackTerms.first?.kind == relaxed.slackTerms[0].kind)
        let below = try #require(MIRCuts.mirRow(Self.relaxedRow([1.5], weights: [1], rhs: -2.25), delta: 1))
        #expect(below.integerTerms.map(\.coefficient) == [1] && below.slackTerms.map(\.weight) == [4] && below.rhs == -3)
    }

    /// The window: a row for a fraction of 0.05 to 0.95, none outside it, on `x̄ ≤ b′` with
    /// δ = 1. And none for a divisor that is not above 0 or not finite, a right-hand side, a
    /// coefficient or a weight that is not finite, or a weight below 0.
    @Test func outsideTheWindowThereIsNoRow() {
        func rounds(_ rhs: Double, delta: Double = 1) -> Bool {
            MIRCuts.mirRow(Self.relaxedRow([1], rhs: rhs), delta: delta) != nil
        }
        for rhs in [0.05, 0.0625, 0.5, 0.95, 3.0625, 3.9375, -0.0625, -3.5] { #expect(rounds(rhs), "\(rhs)") }
        for rhs in [0, 0.04, 0.96, 3, 3.03125, 3.99, -0.03125, -4, 1e300, -1e300] { #expect(!rounds(rhs), "\(rhs)") }
        // 3.95 is a double above 3.95, and its fraction is above the double 0.95.
        #expect(!rounds(3.95) && 3.95 - 3 > 0.95)
        for delta in [0, -1, inf, .nan] { #expect(!rounds(0.5, delta: delta), "\(delta)") }
        for rhs in [inf, -inf, .nan] { #expect(!rounds(rhs), "\(rhs)") }
        for coefficient in [inf, -inf, .nan] {
            #expect(MIRCuts.mirRow(Self.relaxedRow([coefficient], rhs: 0.5), delta: 1) == nil)
        }
        for weight in [-1, inf, .nan] {
            #expect(MIRCuts.mirRow(Self.relaxedRow([1], weights: [weight], rhs: 0.5), delta: 1) == nil)
        }
        // A quotient that overflows: no row. One that underflows: a row.
        #expect(MIRCuts.mirRow(Self.relaxedRow([1e300], rhs: 0.5e-300), delta: 1e-300) == nil)
        #expect(MIRCuts.mirRow(Self.relaxedRow([1e-300], weights: [1e-300], rhs: 0.5e300), delta: 1e300) != nil)
    }

    /// The row stored is not stronger than the formula on the row's own numbers: each
    /// coefficient of an integer term is not above the formula's and each weight not below
    /// it, with ⌊β⌋ the same. The formula's numbers are computed in exact fractions of the
    /// doubles (`handoff/redgreen-cut20/witness.py`) and written here as the largest double
    /// not above the coefficient and the least double not below the weight. On each of these
    /// rows the formula evaluated to nearest lands on the wrong side in one number at least:
    /// its coefficient is above the formula's (the first four rows) or its weight below it
    /// (the last three). What the directed rounding gives away is bounded here by 1e-12.
    @Test func theStoredRowIsNotStrongerThanTheFormula() throws {
        // (a′, δ, b′, weight; the coefficient rounded down, the weight rounded up, ⌊β⌋)
        let witnesses: [(a: Double, delta: Double, rhs: Double, weight: Double, g: Double, w: Double, k: Double)] = [
            (-1, 3, 0.5, 2, -0.4, 0.8, 0),
            (2.3, 3, 2, 2, 0.2999999999999998, 2.0, 0),
            (5, 3, 2, 1, 1.0, 1.0, 0),
            (-2, 6, 1, 0.7, -0.4, 0.14, 0),
            (1.1, 0.9, 5, 0.7, 1.0, 1.7499999999999993, 5),
            (4.1, 6, 4.4, 2, 0.0, 1.2500000000000004, 0),
            (4.1, 7, 1, 0.7, 0.5166666666666666, 0.11666666666666667, 0),
        ]
        for witness in witnesses {
            let relaxed = Self.relaxedRow([witness.a], weights: [witness.weight], rhs: witness.rhs)
            let row = try #require(MIRCuts.mirRow(relaxed, delta: witness.delta), "\(witness)")
            let (coefficient, weight) = (row.integerTerms[0].coefficient, row.slackTerms[0].weight)
            #expect(coefficient <= witness.g && coefficient >= witness.g - 1e-12, "\(witness): \(coefficient)")
            #expect(weight >= witness.w && weight <= witness.w + 1e-12, "\(witness): \(weight)")
            #expect(row.rhs == witness.k)
        }
        // To nearest, on the first: −1/3 has the fraction 2/3, f is 1/6, and
        // −1 + (2/3 − 1/6)/(5/6) comes to −0.3999999999999999, above −0.4.
        let (ratio, f) = (-1.0 / 3, 0.5 / 3)
        let n = ratio.rounded(.down)
        #expect(n + ((ratio - n) - f) / (1 - f) > -0.4)
    }

    /// The fraction of a quotient below 0 can be no double: `−1e-20·x̄₁ + x̄₂ ≤ 2.5` with δ = 1
    /// has ⌊−1e-20⌋ = −1 and the fraction 1 − 1e-20, which rounds to 1 to nearest and makes
    /// the coefficient −1 + (1 − 0.5)/0.5 = 0. The formula's is −2e-20, below 0, and the cut
    /// `x̄₂ ≤ 2` that a coefficient of 0 leaves is not valid: x̄₁ = 1e20, x̄₂ = 3 is a point of
    /// the row. The fraction is rounded downward, and the coefficient stays below the formula's.
    /// And a right-hand side just below 0 has a fraction that rounds upward to 1: no row.
    @Test func aFractionThatIsNoDoubleIsRoundedDown() throws {
        let row = try #require(MIRCuts.mirRow(Self.relaxedRow([-1e-20, 1], rhs: 2.5), delta: 1))
        let coefficient = try #require(row.integerTerms.first?.coefficient)
        #expect(coefficient <= -2e-20 && coefficient >= -1e-15, "\(coefficient)")
        #expect(row.integerTerms.last?.coefficient == 1 && row.rhs == 2)
        #expect(-1.0 + (1 - 1e-20) == 0)
        #expect(MIRCuts.mirRow(Self.relaxedRow([1], rhs: -1e-20), delta: 1) == nil)
    }

    /// `quotientDownward` is the greatest double not above the quotient: on 2,000 random
    /// pairs `q·y ≤ x < (q.nextUp)·y`, each read from the sign of a fused multiply-add, which
    /// is exact. 5/3 to nearest is above 5/3; rounded downward it is the double below.
    @Test func theQuotientRoundedDownwardIsNeverAboveTheQuotient() {
        var rng = SeededGenerator(seed: 0x20_02)
        var stepped = 0
        for _ in 0..<2000 {
            let (x, y) = (rng.uniform(in: 0.001...1000), rng.uniform(in: 0.001...1000))
            let q = MIRCuts.quotientDownward(x, y)
            #expect(x.addingProduct(-q, y) >= 0 && x.addingProduct(-q.nextUp, y) < 0, "\(x) / \(y)")
            if q != x / y { stepped += 1 }
        }
        // Measured: 997 of the 2,000 quotients round upward to nearest and are stepped down.
        #expect(stepped >= 500, "\(stepped)")
        #expect(5.0 / 3 == 1.6666666666666667 && MIRCuts.quotientDownward(5, 3) == 1.6666666666666665)
        #expect(MIRCuts.quotientDownward(6, 3) == 2 && MIRCuts.quotientDownward(0, 3) == 0)
        #expect(MIRCuts.quotientDownward(1e-320, 1e10) == 0 && MIRCuts.quotientDownward(1e300, 1e-300) == inf)
        #expect(MIRCuts.quotientDownward(.nan, 1).isNaN)
    }
