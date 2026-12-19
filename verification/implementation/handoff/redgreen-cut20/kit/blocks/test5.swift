
    // MARK: CUT-20.5: complementing the other way

    /// One term substituted the other way (`K1_complement`): in `3x̄₁ − 2x̄₂ − 4s ≤ 7.5` with
    /// x̄₁ in [0, 4] at 1.5, x̄₁ = 4 − x̄₁′ gives `−3x̄₁′ − 2x̄₂ − 4s ≤ 7.5 − 12`, x̄₁′ at 2.5,
    /// and the term says the other side. Done twice it is the row again (`K4_twice`). A term
    /// whose range is not known exactly cannot be turned: no upper bound, a NaN, a range
    /// from 2⁵³ on (`K3_range_below_loses`), bounds that cross.
    @Test func oneTermIsSubstitutedTheOtherWay() throws {
        let relaxed = Self.relaxedRow([3, -2], uppers: [4, 6], weights: [4], rhs: 7.5)
        let point = MIRPoint(integer: [1.5, 2], slack: [0.25])
        let turned = try #require(MIRCuts.complemented(relaxed, term: 0, at: point))
        var expected = relaxed
        expected.integerTerms[0] = .init(column: 0, coefficient: -3, complemented: true, upper: 4)
        expected.rhs = -4.5
        #expect(turned.row == expected)
        #expect(turned.point == MIRPoint(integer: [2.5, 2], slack: [0.25]))
        let back = try #require(MIRCuts.complemented(turned.row, term: 0, at: turned.point))
        #expect(back.row == relaxed && back.point == point)
        // The second term: −2x̄₂ with x̄₂ = 6 − x̄₂′ is 2x̄₂′ − 12, so the side is 7.5 + 12.
        let second = try #require(MIRCuts.complemented(relaxed, term: 1, at: point))
        #expect(second.row.integerTerms[1] == .init(column: 1, coefficient: 2, complemented: true, upper: 6))
        #expect(second.row.rhs == 19.5 && second.point.integer == [1.5, 4] && second.row.integerTerms[0] == relaxed.integerTerms[0])
        for upper in [inf, .nan, 9_007_199_254_740_992, -1] {
            let row = Self.relaxedRow([3], uppers: [upper], rhs: 1)
            #expect(MIRCuts.complemented(row, term: 0, at: MIRPoint(integer: [0.5], slack: [])) == nil, "\(upper)")
        }
        // The largest range that is taken, and a side that does not come to a finite number.
        let wide = Self.relaxedRow([3], uppers: [9_007_199_254_740_991], rhs: 1)
        #expect(MIRCuts.complemented(wide, term: 0, at: MIRPoint(integer: [0.5], slack: [])) != nil)
        let overflowing = Self.relaxedRow([-1e300], uppers: [1e15], rhs: 1e300)
        #expect(MIRCuts.complemented(overflowing, term: 0, at: MIRPoint(integer: [0.5], slack: [])) == nil)
    }

    /// The right-hand side of a turned row is not below the exact one: `0.1x̄ ≤ 0.3` with x̄ in
    /// [0, 3] gives the side 0.3 − 0.1·3. The double 0.3 is 10808639105689190·2⁻⁵⁵ and three
    /// times the double 0.1 is 10808639105689191·2⁻⁵⁵, so the side is −2⁻⁵⁵ exactly,
    /// −2.7755575615628914e-17. To nearest the product rounds up to 0.30000000000000004 and
    /// the side comes to −2⁻⁵⁴, below it: a stronger row. Stored: the exact side.
    @Test func theSideOfATurnedRowIsRoundedUpward() throws {
        let relaxed = Self.relaxedRow([0.1], uppers: [3], rhs: 0.3)
        let turned = try #require(MIRCuts.complemented(relaxed, term: 0, at: MIRPoint(integer: [1], slack: [])))
        #expect(0.3 - 0.1 * 3 == -5.551115123125783e-17)
        #expect(turned.row.rhs == -2.7755575615628914e-17, "\(turned.row.rhs)")
    }

    /// Random relaxed row k with a point that satisfies it: 2 to 5 integer terms with
    /// coefficients of 0.5 to 9.5 in magnitude, upper bounds of 1, 2, 3, 5 or none, and values
    /// in [0, upper], one in four at a bound; 0 to 2 slack terms of weight 0.5 to 4 at 0 or at
    /// a distance up to 0.2; the right-hand side is the activity at the point plus 0 to 0.5.
    static func roundingCase(_ k: Int) -> (row: RelaxedRow, point: MIRPoint) {
        var rng = SeededGenerator(seed: UInt64(0x20_05_00 + k))
        var terms: [SubstitutedRow.IntegerTerm] = []
        var values: [Double] = []
        for j in 0..<rng.integer(in: 2...5) {
            let upper = [1, 2, 3, 5, inf][rng.integer(in: 0...4)]
            let value: Double
            switch rng.integer(in: 0...7) {
            case 0: value = 0
            case 1: value = upper.isFinite ? upper : 0
            default: value = (upper.isFinite ? upper : 6) * rng.uniform()
            }
            let coefficient = rng.uniform(in: 0.5...9.5) * (rng.chance(0.5) ? 1 : -1)
            terms.append(.init(column: Int32(j), coefficient: coefficient, complemented: rng.chance(0.5), upper: upper))
            values.append(value)
        }
        var slackTerms: [RelaxedRow.SlackTerm] = []
        var distances: [Double] = []
        for q in 0..<rng.integer(in: 0...2) {
            slackTerms.append(.init(column: Int32(terms.count + q), weight: rng.uniform(in: 0.5...4), kind: .lowerBound))
            distances.append(rng.chance(0.5) ? 0 : rng.uniform(in: 0...0.2))
        }
        var activity = 0.0
        for (p, term) in terms.enumerated() { activity += term.coefficient * values[p] }
        for (q, term) in slackTerms.enumerated() { activity -= term.weight * distances[q] }
        return (
            RelaxedRow(integerTerms: terms, slackTerms: slackTerms, rhs: activity + rng.uniform(in: 0...0.5)),
            MIRPoint(integer: values, slack: distances)
        )
    }

    /// Row CUT-20.5. On 200 random rows (50 in a debug build) the pass never lowers the
    /// efficacy of `bestMIRRow`; what it returns is the best rounding of the row it returns at
    /// the point it returns; a term it turned was strictly between its bounds, has its
    /// coefficient negated and its value mirrored, and every other term is as it was; and
    /// where it turned a term, the efficacy rose by more than 1e-9.
    ///
    /// The hand-built row: `x̄₁ + 2x̄₂ ≤ 4.5`, both in [0, 3], at (2.25, 1).
    /// - As it is: δ = 1 gives `x̄₁ + 2x̄₂ ≤ 4` (f = 0.5), violated by 0.25 with the norm √5;
    ///   δ = 2 gives `(1/3)x̄₁ + x̄₂ ≤ 2` (f = 0.25), not violated. Efficacy 0.25/√5 = 0.1118.
    /// - Column 0 turned: `−x̄₁′ + 2x̄₂ ≤ 1.5` at (0.75, 1). δ = 2: β = 0.75, f = 0.75,
    ///   ā = −0.5 and 1 give −1 (0.5 ≤ f) and 1: `−x̄₁′ + x̄₂ ≤ 0`, violated by 0.25 with the
    ///   norm √2. Efficacy 0.1768: it rose, the change is kept.
    /// - Then column 1 turned as well: `−x̄₁′ − 2x̄₂′ ≤ −4.5` at (0.75, 2). δ = 2: β = −2.25,
    ///   ⌊β⌋ = −3, f = 0.75: `−x̄₁′ − x̄₂′ ≤ −3`, violated by 0.25 with the norm √2. The same
    ///   efficacy: not kept.
    @Test func complementingNeverLowersTheEfficacy() throws {
        #if DEBUG
            let rows = 50
        #else
            let rows = 200
        #endif
        var (withRounding, turnedTerms, gained) = (0, 0, 0)
        for k in 0..<rows {
            let (row, point) = Self.roundingCase(k)
            let before = MIRCuts.bestMIRRow(row, at: point).flatMap { $0.row.efficacy(at: point) } ?? 0
            let passed = MIRCuts.complementationPass(row, at: point)
            let after = passed.best.flatMap { $0.row.efficacy(at: passed.point) } ?? 0
            #expect(after >= before, "row \(k): from \(before) to \(after)")
            let again = MIRCuts.bestMIRRow(passed.row, at: passed.point)
            #expect(again?.row == passed.best?.row && again?.delta == passed.best?.delta, "row \(k)")
            #expect(passed.row.integerTerms.count == row.integerTerms.count && passed.point.integer.count == point.integer.count)
            guard passed.row.integerTerms.count == row.integerTerms.count, passed.point.integer.count == point.integer.count
            else { continue }
            var turned = 0
            for p in row.integerTerms.indices {
                let (was, now) = (row.integerTerms[p], passed.row.integerTerms[p])
                if now.complemented == was.complemented {
                    #expect(now == was && passed.point.integer[p] == point.integer[p], "row \(k), term \(p)")
                } else {
                    turned += 1
                    #expect(point.integer[p] > 0 && point.integer[p] < was.upper, "row \(k), term \(p)")
                    #expect(now.coefficient == -was.coefficient && now.upper == was.upper && now.column == was.column)
                    #expect(passed.point.integer[p] == was.upper - point.integer[p], "row \(k), term \(p)")
                }
            }
            #expect(passed.row.slackTerms == row.slackTerms && passed.point.slack == point.slack, "row \(k)")
            if turned == 0 {
                #expect(passed.row == row && passed.point == point && after == before, "row \(k)")
            } else {
                #expect(after > before + 1e-9, "row \(k): from \(before) to \(after)")
                gained += 1
            }
            if passed.best != nil { withRounding += 1 }
            turnedTerms += turned
        }
        // Measured: of the first 50 rows 31 have a violated rounding after the pass, 13 gained
        // from it and 18 terms were turned; of the 200, 127, 57 and 72.
        #expect(withRounding >= rows / 4 && gained >= rows / 10 && turnedTerms >= gained, "\(withRounding), \(gained), \(turnedTerms)")

        let relaxed = Self.relaxedRow([1, 2], uppers: [3, 3], rhs: 4.5)
        let point = MIRPoint(integer: [2.25, 1], slack: [])
        let before = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(before.delta == 1 && before.row.efficacy(at: point) == 0.25 / 5.0.squareRoot())
        let passed = MIRCuts.complementationPass(relaxed, at: point)
        #expect(passed.row.integerTerms.map(\.complemented) == [true, false])
        #expect(passed.row.integerTerms.map(\.coefficient) == [-1, 2] && passed.row.rhs == 1.5)
        #expect(passed.point == MIRPoint(integer: [0.75, 1], slack: []))
        let best = try #require(passed.best)
        #expect(best.delta == 2 && best.row.integerTerms.map(\.coefficient) == [-1, 1] && best.row.rhs == 0)
        #expect(best.row.efficacy(at: passed.point) == 0.25 / 2.0.squareRoot())
        // Column 1 turned as well gives the same efficacy, which is no rise.
        let both = try #require(MIRCuts.complemented(passed.row, term: 1, at: passed.point))
        let other = try #require(MIRCuts.bestMIRRow(both.row, at: both.point))
        #expect(other.row.integerTerms.map(\.coefficient) == [-1, -1] && other.row.rhs == -3)
        #expect(other.row.efficacy(at: both.point) == best.row.efficacy(at: passed.point))
    }

    /// The pass leaves alone what it cannot turn or need not: a term at a bound, a term
    /// without an upper bound, and a row whose best rounding no change raises. `2x̄ ≤ 1` with
    /// x̄ in [0, 1] at 1/6 (the fixed-charge row of CUT-20.6 on one column): δ = 2 gives
    /// `x̄ ≤ 0`; turned, `−2x̄′ ≤ −1` gives `−x̄′ ≤ −1`, the same cut with the same efficacy
    /// (`K5_multiple`): not kept.
    @Test func whatThePassLeavesAlone() throws {
        let same = Self.relaxedRow([2], uppers: [1], rhs: 1)
        let sixth = MIRPoint(integer: [1.0 / 6], slack: [])
        let passed = MIRCuts.complementationPass(same, at: sixth)
        #expect(passed.row == same && passed.point == sixth)
        #expect(passed.best?.delta == 2 && passed.best?.row.integerTerms.map(\.coefficient) == [1] && passed.best?.row.rhs == 0)
        let turned = try #require(MIRCuts.complemented(same, term: 0, at: sixth))
        let other = try #require(MIRCuts.bestMIRRow(turned.row, at: turned.point))
        #expect(other.row.integerTerms.map(\.coefficient) == [-1] && other.row.rhs == -1)
        #expect(abs((other.row.efficacy(at: turned.point) ?? .nan) - 1.0 / 6) <= 1e-12)
        // The hand-built row of the test above with x̄₁ without an upper bound, and with x̄₁
        // at its upper bound 2.25: the term that gained there is not turned.
        for upper in [inf, 2.25] {
            let relaxed = Self.relaxedRow([1, 2], uppers: [upper, 3], rhs: 4.5)
            let point = MIRPoint(integer: [2.25, 1], slack: [])
            let left = MIRCuts.complementationPass(relaxed, at: point)
            #expect(left.row.integerTerms.first?.complemented == false && left.point.integer.first == 2.25, "\(upper)")
        }
        // A row without a rounding, and without a term to turn: nothing comes back.
        let none = MIRCuts.complementationPass(Self.relaxedRow([2], uppers: [1], rhs: 4), at: MIRPoint(integer: [0], slack: []))
        #expect(none.best == nil && none.row == Self.relaxedRow([2], uppers: [1], rhs: 4))
    }
