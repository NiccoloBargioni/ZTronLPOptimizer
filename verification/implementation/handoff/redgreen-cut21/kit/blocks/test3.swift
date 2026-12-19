
    // MARK: CUT-21.3: the row that cancels it

    /// c in [0, 10], z an integer in [0, 3], t and u in [0, 10] (columns 0 to 3). Row 0 is
    /// the row the aggregation starts from, `c − 4z ≤ 0`, and three more rows hold c. At
    /// (2, 0.5, 1, 0):
    /// - row 1, `−2c + 2t + u ≤ −2`: tight (−4 + 2 + 0), three entries;
    /// - row 2, `−c − t ≤ 0`: the slack is 3;
    /// - row 3, `−c + t ≤ −1`: tight (−2 + 1), two entries.
    static func partnerModel() -> (lp: CompiledLP, point: [Double], base: MIRBase) {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -4, 0, 0], [-2, 0, 2, 1], [-1, 0, -1, 0], [-1, 0, 1, 0]],
            rl: [-inf, -inf, -inf, -inf], ru: [0, -2, 0, -1], xu: [10, 3, 10, 10], integer: [1])
        return (lp, [2, 0.5, 1, 0], MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0))
    }

    /// Row CUT-21.3: of the three rows that hold c, the used one (row 3) and the slack one
    /// (row 2) are skipped and row 1 is found, with the multiplier −1/(−2) = 0.5. With row 3
    /// not used it is the one, for its two entries against three, though its index is the
    /// higher: the multiplier is −1/(−1) = 1. With both used nothing is left.
    @Test func aTightUnusedRowIsFound() {
        let (lp, x, base) = Self.partnerModel()
        let found = MIRCuts.partner(for: 0, in: base, used: [0, 3], x: x, lp: lp)
        #expect(found?.row == 1 && found?.multiplier == 0.5)
        let fewest = MIRCuts.partner(for: 0, in: base, used: [0], x: x, lp: lp)
        #expect(fewest?.row == 3 && fewest?.multiplier == 1)
        #expect(MIRCuts.partner(for: 0, in: base, used: [0, 1, 3], x: x, lp: lp) == nil)
        // At a point where rows 1 and 3 have slack too (t at 0.5: −3 and −1.5), none is found.
        #expect(MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 0.5, 0], lp: lp) == nil)
        // The row the aggregation started from qualifies by nothing: it holds c with the
        // sign of the base. A column the base does not hold has no partner.
        #expect(MIRCuts.partner(for: 0, in: base, used: [1, 2, 3], x: x, lp: lp) == nil)
        #expect(MIRCuts.partner(for: 2, in: base, used: [0], x: x, lp: lp) == nil)
    }

    /// Row CUT-21.3: an equality always qualifies, by one of its two sides; an inequality by
    /// its one side or not at all. c, z, t, u as above, at (2, 0.5, 1, 0):
    /// - row 1, `c + 2t = 4`: tight on both sides;
    /// - row 2, `c + t ≤ 3`: tight, an upper side alone;
    /// - row 3, `c − t ≥ 1`: tight, a lower side alone (`−c + t ≤ −1`);
    /// - row 4, `1 ≤ c + 3t + u ≤ 5`: the activity is 5, so the upper side is tight and the
    ///   lower has the slack 4.
    /// For the base `c − 4z ≤ 0` (c with +1) the side must hold c with a coefficient below 0:
    /// the lower side of row 1 (multiplier 1/1), then row 3 (1/1); rows 2 and 4 have no such
    /// side that is tight. For the base `−2c + 4z ≤ 0` (c with −2) it is the upper side: row 1
    /// (2/1), then row 2 (2/1), then row 4 (2/1); row 3 has none.
    @Test func anEqualityQualifiesByOneOfItsSides() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -4, 0, 0], [1, 0, 2, 0], [1, 0, 1, 0], [1, 0, -1, 0], [1, 0, 3, 1]],
            rl: [-inf, 4, -inf, 1, 1], ru: [0, 4, 3, inf, 5], xu: [10, 3, 10, 10], integer: [1])
        let x = [2, 0.5, 1, 0]
        func rows(_ base: MIRBase) -> [(row: Int, multiplier: Double)] {
            var (used, found): (Set<Int>, [(row: Int, multiplier: Double)]) = ([0], [])
            while let next = MIRCuts.partner(for: 0, in: base, used: used, x: x, lp: lp) {
                found.append(next)
                used.insert(next.row)
            }
            return found
        }
        let plus = rows(MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0))
        #expect(plus.map(\.row) == [1, 3] && plus.map(\.multiplier) == [1, 1])
        let minus = rows(MIRBase(columns: [0, 1], coefficients: [-2, 4], rhs: 0))
        #expect(minus.map(\.row) == [1, 2, 4] && minus.map(\.multiplier) == [2, 2, 2])
    }

    /// `c − 4z ≤ 0` (row 0) and `entry·c + z ≤ 2·entry + 0.5` (row 1), tight at (2, 0.5), with
    /// c in [xl, xu] and z an integer in [0, 3].
    static func roundingModel(entry: Double, xl: Double, xu: Double) -> CompiledLP {
        denseMIP(
            c: [0, 0], rows: [[1, -4], [entry, 1]], rl: [-inf, -inf], ru: [0, 2 * entry + 0.5], xl: [xl, 0], xu: [xu, 3],
            integer: [1])
    }

    /// The multiplier is rounded to the side that the column's bound pays for
    /// (`S5a_residue_sign` to `S5d_residue_sign` of `verification/lean/MIRAggregation.lean`).
    /// The residue of the column is `δ = a + multiplier·r`, with `a` the base's coefficient
    /// and r the side's; a lower bound pays for `δ ≥ 0`, an upper bound for `δ ≤ 0`.
    ///
    /// 1/10 is no double: the double 0.1 is above it and the one before, 0.09999999999999999,
    /// below. 1/3 is none either: the double 0.3333333333333333 is below it and the next,
    /// 0.33333333333333337, above.
    /// - a = 1, r = −10: δ = 1 − 10·multiplier is at least 0 for the multiplier below 1/10.
    ///   On c in [0, 10] (and wherever c has a lower bound) the multiplier is
    ///   0.09999999999999999; on c in (−∞, 10] it is 0.1; on a free c it is 0.1, the nearest.
    /// - a = 1, r = −3: 0.3333333333333333 with a lower bound and on a free column,
    ///   0.33333333333333337 with an upper bound alone.
    /// - a = −1, r = 10 (the base `−c + 4z ≤ 0`, the row `10c + z ≤ 20.5`): δ = −1 +
    ///   10·multiplier is at least 0 for the multiplier above 1/10: 0.1 with a lower bound,
    ///   0.09999999999999999 with an upper bound alone.
    /// In each case the sign of δ is checked with one fused multiply-add, which rounds a
    /// number that is not 0 to one that is not 0, of the same sign.
    @Test func theMultiplierIsRoundedToTheSideTheBoundPays() throws {
        let x = [2, 0.5]
        let plus = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let minus = MIRBase(columns: [0, 1], coefficients: [-1, 4], rhs: 0)
        func multiplier(_ base: MIRBase, entry: Double, xl: Double, xu: Double) throws -> Double {
            let lp = Self.roundingModel(entry: entry, xl: xl, xu: xu)
            let found = try #require(MIRCuts.partner(for: 0, in: base, used: [0], x: x, lp: lp))
            #expect(found.row == 1)
            return found.multiplier
        }
        #expect(try multiplier(plus, entry: -10, xl: 0, xu: 10) == (0.1).nextDown)
        #expect(try multiplier(plus, entry: -10, xl: 0, xu: inf) == (0.1).nextDown)
        #expect(try multiplier(plus, entry: -10, xl: -inf, xu: 10) == 0.1)
        #expect(try multiplier(plus, entry: -10, xl: -inf, xu: inf) == 0.1)
        #expect(try multiplier(plus, entry: -3, xl: 0, xu: 10) == 1.0 / 3)
        #expect(try multiplier(plus, entry: -3, xl: -inf, xu: 10) == (1.0 / 3).nextUp)
        #expect(try multiplier(plus, entry: -3, xl: -inf, xu: inf) == 1.0 / 3)
        #expect(try multiplier(minus, entry: 10, xl: 0, xu: 10) == 0.1)
        #expect(try multiplier(minus, entry: 10, xl: -inf, xu: 10) == (0.1).nextDown)
        // The residues, by their signs: a + multiplier·r in one fused operation.
        #expect((1.0).addingProduct((0.1).nextDown, -10) > 0 && (1.0).addingProduct(0.1, -10) < 0)
        #expect((1.0).addingProduct(1.0 / 3, -3) > 0 && (1.0).addingProduct((1.0 / 3).nextUp, -3) < 0)
        #expect((-1.0).addingProduct(0.1, 10) > 0 && (-1.0).addingProduct((0.1).nextDown, 10) < 0)
        // A quotient that is a double is the multiplier whatever the bounds: 1/4.
        #expect(try multiplier(plus, entry: -4, xl: 0, xu: 10) == 0.25)
        #expect(try multiplier(plus, entry: -4, xl: -inf, xu: 10) == 0.25)
        #expect(try multiplier(plus, entry: -4, xl: -inf, xu: inf) == 0.25)
    }

    /// A multiplier that is not finite gives no partner: the base's coefficient 1e300 over the
    /// row's 1e-10 overflows.
    @Test func aMultiplierThatOverflowsGivesNoPartner() {
        let lp = Self.roundingModel(entry: -1e-10, xl: 0, xu: 10)
        let base = MIRBase(columns: [0, 1], coefficients: [1e300, -4], rhs: 0)
        #expect(MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5], lp: lp) == nil)
        #expect(MIRCuts.partner(for: 0, in: MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0), used: [0], x: [2, 0.5], lp: lp) != nil)
    }
