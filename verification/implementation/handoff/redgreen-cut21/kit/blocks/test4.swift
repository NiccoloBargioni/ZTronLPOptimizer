
    // MARK: CUT-21.4: the aggregate

    /// Random pair k of row CUT-21.4: two rows over 4 to 7 columns with fractional entries,
    /// a column that both hold, a point inside the bounds that the second row is tight at,
    /// and the first row's side as the base. Every column has a bound: [0, ∞), [l, u] with
    /// l below 0, (−∞, u] or [0, u]. The second row is `≤`, `≥`, an equality or ranged, and
    /// holds the column with the sign that gives it a cancelling side.
    static func aggregationPair(_ k: Int) -> (lp: CompiledLP, base: MIRBase, column: Int32, point: [Double]) {
        var rng = SeededGenerator(seed: UInt64(0x21_04_00 + k))
        let n = 4 + k % 4
        let column = rng.integer(in: 0...(n - 1))
        var (xl, xu, point): ([Double], [Double], [Double]) = ([], [], [])
        for j in 0..<n {
            switch (j + k) % 4 {
            case 0:
                xl.append(0)
                xu.append(inf)
                point.append(rng.uniform(in: 0...6))
            case 1:
                let (low, span) = (rng.uniform(in: -3...(-0.5)), rng.uniform(in: 1...6))
                xl.append(low)
                xu.append(low + span)
                point.append(low + span * rng.uniform())
            case 2:
                let high = rng.uniform(in: -2...5)
                xl.append(-inf)
                xu.append(high)
                point.append(high - rng.uniform(in: 0...6))
            default:
                let high = rng.uniform(in: 1...8)
                xl.append(0)
                xu.append(high)
                point.append(high * rng.uniform())
            }
        }
        func entries() -> [Double] {
            var row = (0..<n).map { _ in rng.chance(0.7) ? rng.uniform(in: -9.5...9.5) : 0 }
            if row[column] == 0 { row[column] = rng.uniform(in: 0.5...9.5) }
            return row
        }
        let first = entries()
        var second = entries()
        var activity = 0.0
        // The second row's side: `≤` needs the sign opposite to the base's, `≥` the same.
        let kind = rng.integer(in: 0...3)
        if kind == 0 { second[column] = -abs(second[column]) * (first[column] > 0 ? 1 : -1) }
        if kind == 1 { second[column] = abs(second[column]) * (first[column] > 0 ? 1 : -1) }
        for j in 0..<n { activity += second[j] * point[j] }
        let (rl, ru): (Double, Double)
        switch kind {
        case 0: (rl, ru) = (-inf, activity)
        case 1: (rl, ru) = (activity, inf)
        case 2: (rl, ru) = (activity, activity)
        default:
            // Ranged: the point is on the side that cancels.
            let upperCancels = (second[column] > 0) != (first[column] > 0)
            (rl, ru) = upperCancels ? (activity - rng.uniform(in: 0.5...3), activity) : (activity, activity + rng.uniform(in: 0.5...3))
        }
        let lp = denseMIP(
            c: [Double](repeating: 0, count: n), rows: [first, second], rl: [-inf, rl], ru: [rng.uniform(in: -5...5), ru],
            xl: xl, xu: xu, integer: [])
        return (lp, MIRCuts.mirBases(row: 0, lp: lp)[0], Int32(column), point)
    }

    /// Row CUT-21.4: on 100 random pairs, with the row and the multiplier that `partner`
    /// finds, the cancelled column is absent from the aggregate, whose columns are otherwise
    /// those of the two rows, in order; and at 5 random points each the aggregate's slack is
    /// `slack(base) + multiplier × slack(row)` to 1e-9 (`A5_slack`), with the row's slack
    /// that of the side that cancels. The points are anywhere within 10 of 0: the identity is
    /// one of the coefficients, and the bounds enter it only through the prices, which are a
    /// few roundings of the coefficients times the bounds.
    @Test func aggregationCancelsTheColumn() throws {
        var (aggregated, compared, worst) = (0, 0, 0.0)
        for k in 0..<100 {
            let (lp, base, column, x) = Self.aggregationPair(k)
            let found = try #require(MIRCuts.partner(for: column, in: base, used: [0], x: x, lp: lp), "pair \(k)")
            #expect(found.row == 1 && found.multiplier > 0, "pair \(k)")
            guard let result = MIRCuts.aggregate(base, row: 1, multiplier: found.multiplier, cancelling: column, lp: lp) else {
                Issue.record("pair \(k): no aggregate, though every column has a bound")
                continue
            }
            aggregated += 1
            #expect(result.isWellFormed && !result.columns.contains(column), "pair \(k)")
            let own = try #require(MIRCuts.coefficient(of: column, in: base))
            var entry = 0.0
            for i in lp.a.colStart[Int(column)]..<lp.a.colStart[Int(column) + 1] where lp.a.rowIndex[i] == 1 { entry = lp.a.values[i] }
            let side = try #require(MIRCuts.side(ofRow: 1, upper: (entry > 0) != (own > 0), lp: lp), "pair \(k)")
            let union = Set(base.columns).union(side.columns).subtracting([column]).sorted()
            #expect(result.columns == union && result.coefficients.allSatisfy { $0 != 0 && $0.isFinite }, "pair \(k)")
            var rng = SeededGenerator(seed: UInt64(0x21_04_50 + k))
            for _ in 0..<5 {
                let at = (0..<lp.n).map { _ in rng.uniform(in: -10...10) }
                let expected = MIRCuts.slack(of: base, at: at) + found.multiplier * MIRCuts.slack(of: side, at: at)
                let difference = abs(MIRCuts.slack(of: result, at: at) - expected)
                #expect(difference <= 1e-9, "pair \(k): the slacks differ by \(difference)")
                worst = max(worst, difference)
                compared += 1
            }
        }
        print("aggregationCancelsTheColumn: \(aggregated) aggregates of 100 pairs, \(compared) points, the largest difference \(worst)")
        #expect(aggregated == 100 && compared == 500)
    }

    /// The lot-sizing step, in which nothing is rounded (`E1_aggregate`): with x, y, s₀, s₁ in
    /// columns 0 to 3, the base `x − 8y ≤ 0` and the lower side `−s₀ − x + s₁ ≤ −2` of the
    /// balance `s₀ + x − s₁ = 2`, with the multiplier 1, give `−8y − s₀ + s₁ ≤ −2`. And the
    /// sides of the equality of CUT-21.3's test: for the base with +c the lower side
    /// `−c − 2t ≤ −4`, which leaves `−4z − 2t ≤ −4`; for the base with −2c twice the upper
    /// side `c + 2t ≤ 4`, which leaves `4z + 4t ≤ 8`.
    @Test func anExactAggregateIsTheSumItself() {
        let lot = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -8, 0, 0], [1, 0, 1, -1]], rl: [-inf, 2], ru: [0, 2], xu: [inf, 1, inf, inf],
            integer: [1])
        let vub = MIRBase(columns: [0, 1], coefficients: [1, -8], rhs: 0)
        #expect(
            MIRCuts.aggregate(vub, row: 1, multiplier: 1, cancelling: 0, lp: lot)
                == MIRBase(columns: [1, 2, 3], coefficients: [-8, -1, 1], rhs: -2))
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -4, 0], [1, 0, 2]], rl: [-inf, 4], ru: [0, 4], xu: [10, 3, 10], integer: [1])
        #expect(
            MIRCuts.aggregate(MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0), row: 1, multiplier: 1, cancelling: 0, lp: lp)
                == MIRBase(columns: [1, 2], coefficients: [-4, -2], rhs: -4))
        #expect(
            MIRCuts.aggregate(MIRBase(columns: [0, 1], coefficients: [-2, 4], rhs: 0), row: 1, multiplier: 2, cancelling: 0, lp: lp)
                == MIRBase(columns: [1, 2], coefficients: [4, 4], rhs: 8))
    }

    /// The supports are merged in the order of the columns; a column of the base alone keeps
    /// its coefficient, a column of the row alone gets the multiplier times the row's, and a
    /// column of both that sums to exactly 0 is left out. Columns 0 to 5, all in [0, 10]; the
    /// base `3x₀ + x₂ + 2x₃ − x₅ ≤ 7` and the row `x₁ − 2x₂ − 4x₃ + 6x₄ ≤ 3` with the
    /// multiplier 0.5, cancelling column 2:
    /// `3x₀ + 0.5x₁ + (1 − 1)x₂ + (2 − 2)x₃ + 3x₄ − x₅ ≤ 7 + 1.5`.
    @Test func theSupportsAreMergedInOrder() {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0, 0], rows: [[0, 1, -2, -4, 6, 0]], rl: [-inf], ru: [3],
            xu: [Double](repeating: 10, count: 6), integer: [])
        let base = MIRBase(columns: [0, 2, 3, 5], coefficients: [3, 1, 2, -1], rhs: 7)
        #expect(
            MIRCuts.aggregate(base, row: 0, multiplier: 0.5, cancelling: 2, lp: lp)
                == MIRBase(columns: [0, 1, 4, 5], coefficients: [3, 0.5, 3, -1], rhs: 8.5))
    }

    /// c in [cl, cu], t in [tl, tu] and z an integer in [0, 3] (columns 0 to 2), with the one
    /// row `−10c + 3t ≤ 0`. The base of the tests below is `c + z ≤ 0`.
    static func pricedModel(c: ClosedRange<Double>, t: ClosedRange<Double>) -> CompiledLP {
        denseMIP(
            c: [0, 0, 0], rows: [[-10, 3, 0]], rl: [-inf], ru: [0], xl: [c.lowerBound, t.lowerBound, 0],
            xu: [c.upperBound, t.upperBound, 3], integer: [2])
    }

    /// What is rounded is paid for by a bound (`S1_round_down`, `S4a_residue_lower`,
    /// `S6_stored_base_implied`). With u = 2⁻⁵⁶: the multiplier `partner` gives for a column
    /// with a lower bound is 0.09999999999999999 = 7205759403792793·u, the double below
    /// 1/10 (2⁵⁶ = 72057594037927936).
    /// - The residue of c is `1 − 10·multiplier` = (72057594037927936 − 72057594037927930)·u
    ///   = 6u, at least 0.
    /// - The coefficient of t is `3·multiplier` = 21617278211378379·u, between the doubles
    ///   21617278211378376·u = 0.29999999999999993 and 21617278211378380·u = 0.3 (doubles
    ///   near 0.3 are multiples of 4u). On a column with a lower bound it is stored as the
    ///   lower one, 3u below it.
    /// With c and t at least 0 both are free: dropping 6u·c and 3u·t from the left-hand side
    /// only lowers it. The aggregate is `0.29999999999999993·t + z ≤ 0`.
    /// With c and t in [−2, 8] the left-hand side can be higher by 6u·2 + 3u·2 = 18u at their
    /// lower bounds, and the side must be at least that. The price charged is the residue
    /// times 2, 12u, and the distance between the two doubles times 2, 8u: 20u = 5·2⁻⁵⁴.
    @Test func aRoundedCoefficientIsPaidForByTheLowerBound() throws {
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0)
        let multiplier = (0.1).nextDown
        let unit = 0x1p-56
        #expect(multiplier == 7205759403792793 * unit && (1.0).addingProduct(multiplier, -10) == 6 * unit)
        #expect((0.3).nextDown == 21617278211378376 * unit && (-(0.3).nextDown).addingProduct(multiplier, 3) == 3 * unit)
        let free = try #require(MIRCuts.aggregate(base, row: 0, multiplier: multiplier, cancelling: 0, lp: Self.pricedModel(c: 0...8, t: 0...8)))
        #expect(free == MIRBase(columns: [1, 2], coefficients: [(0.3).nextDown, 1], rhs: 0))
        let paid = try #require(MIRCuts.aggregate(base, row: 0, multiplier: multiplier, cancelling: 0, lp: Self.pricedModel(c: -2...8, t: -2...8)))
        #expect(paid.columns == [1, 2] && paid.coefficients == [(0.3).nextDown, 1])
        #expect(paid.rhs >= 18 * unit && paid.rhs == 20 * unit, "\(paid.rhs / unit) units")
        // Each bound pays for its own column alone.
        let residue = try #require(MIRCuts.aggregate(base, row: 0, multiplier: multiplier, cancelling: 0, lp: Self.pricedModel(c: -2...8, t: 0...8)))
        #expect(residue.rhs == 12 * unit && residue.coefficients == [(0.3).nextDown, 1])
        let rounded = try #require(MIRCuts.aggregate(base, row: 0, multiplier: multiplier, cancelling: 0, lp: Self.pricedModel(c: 0...8, t: -2...8)))
        #expect(rounded.rhs == 8 * unit && rounded.coefficients == [(0.3).nextDown, 1])
    }

    /// A column with an upper bound alone has its coefficient stored upward and its residue
    /// wanted at most 0 (`S2_round_up`, `S4b_residue_upper`). With u = 2⁻⁵⁶:
    /// - t in (−∞, 4]: `3·multiplier` is stored as 0.3, 1u above it, for the distance between
    ///   the doubles times the bound: 4u·4 = 16u. With t in (−∞, −1] the bound is below 0 and
    ///   nothing is paid.
    /// - c in (−∞, 8]: `partner` gives the multiplier 0.1 = 7205759403792794·u, the double
    ///   above 1/10, and the residue is `1 − 10·0.1` = −4u, at most 0: paid by 4u·8 = 32u.
    ///   The coefficient of t is then `3·0.1` = 21617278211378382·u, stored on t in [0, 8] as
    ///   the double below, 21617278211378380·u = 0.3, for nothing.
    /// - c in (−∞, 8] with the multiplier 0.09999999999999999: the residue 6u is above 0 and
    ///   only a lower bound pays for that: no aggregate. The same for c in [0, ∞) with the
    ///   multiplier 0.1, whose residue −4u needs an upper bound.
    @Test func anUpperBoundPaysForWhatIsRoundedUpward() throws {
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0)
        let unit = 0x1p-56
        let below = (0.1).nextDown
        let upward = try #require(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: Self.pricedModel(c: 0...8, t: -inf...4)))
        #expect(upward == MIRBase(columns: [1, 2], coefficients: [0.3, 1], rhs: 16 * unit))
        let negative = try #require(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: Self.pricedModel(c: 0...8, t: -inf...(-1))))
        #expect(negative == MIRBase(columns: [1, 2], coefficients: [0.3, 1], rhs: 0))
        #expect(0.1 == 7205759403792794 * unit && (1.0).addingProduct(0.1, -10) == -4 * unit)
        #expect((-0.3).addingProduct(0.1, 3) == 2 * unit)
        let residue = try #require(MIRCuts.aggregate(base, row: 0, multiplier: 0.1, cancelling: 0, lp: Self.pricedModel(c: -inf...8, t: 0...8)))
        #expect(residue == MIRBase(columns: [1, 2], coefficients: [0.3, 1], rhs: 32 * unit))
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: Self.pricedModel(c: -inf...8, t: 0...8)) == nil)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: 0.1, cancelling: 0, lp: Self.pricedModel(c: 0...inf, t: 0...8)) == nil)
        // With both bounds either residue is paid: 6u·max(0, 2) and 4u·max(0, 8).
        let both = Self.pricedModel(c: -2...8, t: 0...8)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: both)?.rhs == 12 * unit)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: 0.1, cancelling: 0, lp: both)?.rhs == 32 * unit)
    }

    /// A free column has no bound to pay with (`S8a_free_residue`, `S8b_no_upper_bound`,
    /// `S8c_no_lower_bound`): the aggregate exists only where nothing on it is rounded.
    /// - t free: `3·0.09999999999999999` is no double, and there is no aggregate. With the
    ///   row `−2c + 3t ≤ 0` and the multiplier 0.5 the coefficient is 1.5 and c cancels
    ///   exactly: `1.5t + z ≤ 0`.
    /// - c free: a residue of 6u has no price; with the multiplier 0.5 on `−2c + 3t ≤ 0`
    ///   there is none to pay.
    @Test func aFreeColumnGivesAnAggregateOnlyWhereNothingIsRounded() {
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0)
        let below = (0.1).nextDown
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: Self.pricedModel(c: 0...8, t: -inf...inf)) == nil)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: below, cancelling: 0, lp: Self.pricedModel(c: -inf...inf, t: 0...8)) == nil)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: 0.1, cancelling: 0, lp: Self.pricedModel(c: -inf...inf, t: 0...8)) == nil)
        let exact = denseMIP(
            c: [0, 0, 0], rows: [[-2, 3, 0]], rl: [-inf], ru: [0], xl: [-inf, -inf, 0], xu: [inf, inf, 3], integer: [2])
        #expect(
            MIRCuts.aggregate(base, row: 0, multiplier: 0.5, cancelling: 0, lp: exact)
                == MIRBase(columns: [1, 2], coefficients: [1.5, 1], rhs: 0))
    }

    /// A residue whose sign is not known is paid for by both bounds (`S4d_residue_both`), and
    /// needs both. That is the case of a product too small for its remainder to be trusted
    /// (below 2⁻⁹⁶⁸, `Tableau.smallestCertifiedProduct`): the base `2⁻¹⁰⁰⁰·c + z ≤ 0` and the
    /// row `−2⁻¹⁰⁰⁰·c + 3t ≤ 0` with the multiplier 1 cancel c exactly, and the accounting
    /// holds the residue as 0 give or take the smallest double. With c in [−2, 8] that is
    /// paid for (the smallest double times 8, rounded upward: the side is above 0 and tiny);
    /// with c in [0, ∞) or in (−∞, 8] it is not, and there is no aggregate.
    @Test func aResidueOfUnknownSignNeedsBothBounds() throws {
        let tiny = 0x1p-1000
        func model(_ c: ClosedRange<Double>) -> CompiledLP {
            denseMIP(
                c: [0, 0, 0], rows: [[-tiny, 3, 0]], rl: [-inf], ru: [0], xl: [c.lowerBound, 0, 0], xu: [c.upperBound, 8, 3],
                integer: [2])
        }
        let base = MIRBase(columns: [0, 2], coefficients: [tiny, 1], rhs: 0)
        let both = try #require(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: model(-2...8)))
        #expect(both.columns == [1, 2] && both.coefficients == [3, 1])
        #expect(both.rhs > 0 && both.rhs <= 16 * Double.leastNonzeroMagnitude, "\(both.rhs)")
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: model(0...inf)) == nil)
        #expect(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: model(-inf...8)) == nil)
    }

    /// What gives no aggregate: a multiplier that is not above 0 or not finite; a base or a
    /// row that does not hold the column; a row without the side that cancels (`c + t ≤ 3`
    /// for a base with +c, and `c − t ≥ 1` for a base with −c).
    @Test func whatGivesNoAggregate() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, 1], [1, 0, -1], [0, 1, 1]], rl: [-inf, 1, -inf], ru: [3, inf, 5], xu: [10, 3, 10],
            integer: [1])
        let plus = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let minus = MIRBase(columns: [0, 1], coefficients: [-1, 4], rhs: 0)
        #expect(MIRCuts.aggregate(plus, row: 1, multiplier: 1, cancelling: 0, lp: lp) == MIRBase(columns: [1, 2], coefficients: [-4, 1], rhs: -1))
        #expect(MIRCuts.aggregate(minus, row: 0, multiplier: 1, cancelling: 0, lp: lp) == MIRBase(columns: [1, 2], coefficients: [4, 1], rhs: 3))
        for multiplier in [0, -1, inf, -inf, .nan] {
            #expect(MIRCuts.aggregate(plus, row: 1, multiplier: multiplier, cancelling: 0, lp: lp) == nil, "\(multiplier)")
        }
        #expect(MIRCuts.aggregate(plus, row: 0, multiplier: 1, cancelling: 0, lp: lp) == nil)
        #expect(MIRCuts.aggregate(minus, row: 1, multiplier: 1, cancelling: 0, lp: lp) == nil)
        // Column 2 is not in the base; column 0 is not in row 2.
        #expect(MIRCuts.aggregate(plus, row: 1, multiplier: 1, cancelling: 2, lp: lp) == nil)
        #expect(MIRCuts.aggregate(plus, row: 2, multiplier: 1, cancelling: 0, lp: lp) == nil)
    }
