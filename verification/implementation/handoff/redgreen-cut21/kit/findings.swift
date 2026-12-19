
    // MARK: Review of CUT-21.1 (the rows to start from)

    /// Finding M1 (medium; §13.17, item 51 (a)). Tightness is read against the side alone,
    /// `1e-6·max(1, |rhs|)`, so a row with large terms and a small side is not tight at the
    /// best point there is. `a₀z₀ + a₁z₁ + a₂z₂ + a₃z₃ − t ≤ 0` with terms of 1e10 to 1e11,
    /// z at fractional values and t the double nearest to their sum: the slack is half a
    /// unit in the last place of t (1e-5 in exact arithmetic, 3e-5 as it is summed), ten
    /// times the tolerance, and the row is not started from. The solver's own test of a row
    /// is relative to the size of its terms, and HiGHS takes a slack within its feasibility
    /// tolerance.
    @Test func aTightRowWithLargeTermsIsAStartRow() {
        let a = [42182615595.78746, 51133214255.66065, 81884987531.17117, 34204824444.48873]
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0], rows: [a + [-1]], rl: [-inf], ru: [0], xu: [1, 1, 1, 1, 1e12], integer: [0, 1, 2, 3])
        let x = [0.5263037448063002, 0.47755954205652185, 0.9546968469613308, 0.8043499769193377, 152308012099.53043]
        let base = MIRBase(columns: [0, 1, 2, 3, 4], coefficients: a + [-1], rhs: 0)
        // The slack is a rounding of t: two units in its last place at most.
        #expect(abs(MIRCuts.slack(of: base, at: x)) <= 2 * x[4].ulp)
        #expect(MIRCuts.startRows(lp: lp, x: x).map(\.row) == [0])
    }

    /// Finding L7 (low; item 51 (b)). "Fractional" is read against a fixed 1e-6, whatever
    /// integrality tolerance the search was given: `startRows` takes none. With a tolerance
    /// of 1e-9 the search branches on a column at 2 + 5e-7 and no row starts from it.
    @Test func aColumnTheSearchBranchesOnIsFractional() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2], xu: [3], integer: [0])
        let (integrality, value) = (1e-9, 2 + 5e-7)
        // The search's own test of a column (`TreeSearch`), at that tolerance.
        #expect(abs(value - value.rounded()) > integrality)
        #expect(MIRCuts.startRows(lp: lp, x: [value]).map(\.row) == [0])
    }

    // MARK: Review of CUT-21.2 (the column to cancel)

    /// Finding M1 (medium; item 51 (c)). The distance of a continuous column is measured
    /// from its simple bounds alone, so a column that sits on its variable upper bound is
    /// "strictly between" and, being far from 0, is named before the columns that are
    /// inside. x ≥ 0 with `x ≤ 3y`, y binary, and c in [0, 4], at x = 1.5, y = 0.5, c = 0.5:
    /// x is on its variable bound, where the substitution of `mirCut` measures it from, and
    /// c is 0.5 inside. HiGHS measures from the variable bound it chose
    /// (`HighsTransformedLp`: `ubDist` after `getBestVub`) and skips a distance of 0.
    @Test func aColumnOnItsVariableBoundIsNotTheOneToCancel() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 0, 2, 1], [1, -3, 0, 0]], rl: [-inf, -inf], ru: [5, 0], xu: [inf, 1, 3, 4],
            integer: [1, 2])
        #expect(MIRCuts.variableUpperBounds(of: lp)[0]?.bound == 3)
        let base = MIRBase(columns: [0, 2, 3], coefficients: [1, 2, 1], rhs: 5)
        #expect(MIRCuts.columnToCancel(base, x: [1.5, 0.5, 1.5, 0.5], lp: lp) == 3)
    }

    // MARK: Review of CUT-21.3 (the row that cancels it)

    /// Finding M1 (medium; item 51 (d)). §6.10 adds a row "which is an equality or tight at
    /// x*"; the row of the step asks for a tight side, and that is what is built, so an
    /// equality that the point misses by more than the tolerance on its cancelling side is
    /// passed over, though an equality gives a valid aggregate whatever its slack. Base
    /// `c − 4z ≤ 0`, row 1 the equality `−c + t = 0`, at c = 2, z = 0.5, t = 2 − 2e-6: the
    /// side `−c + t ≤ 0` has the slack 2e-6. HiGHS takes an equality without asking.
    @Test func anEqualityIsAPartnerWhateverItsSlack() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -4, 0], [-1, 0, 1]], rl: [-inf, 0], ru: [0, 0], xu: [10, 3, 10], integer: [1])
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let found = MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2 - 2e-6], lp: lp)
        #expect(found?.row == 1 && found?.multiplier == 1)
    }

    /// Finding M2 (medium; item 51 (e)). On a column without a bound the row with the fewest
    /// entries is chosen though its quotient is no double, `aggregate` then refuses it (no
    /// bound can pay for the residue), and the aggregation ends; a row that cancels exactly
    /// is never tried. c free, z an integer in [0, 3], t and u in [0, 10], w in [0, 20]
    /// (columns 0 to 4), with `c − 4z ≤ 0` (row 0), `−3c + w ≤ 0` (row 1) and
    /// `−c + t − u ≤ 4` (row 2), all tight at (6, 1.5, 10, 0, 18). Through row 2 the
    /// aggregate is `−4z + t − u ≤ 4`, and its cut `z + (10 − t)/2 + u/2 ≥ 2` is violated by
    /// 0.5; through row 1, with the multiplier 1/3 to nearest, nothing.
    @Test func onAFreeColumnARowThatCancelsExactlyIsUsed() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0], rows: [[1, -4, 0, 0, 0], [-3, 0, 0, 0, 1], [-1, 0, 1, -1, 0]], rl: [-inf, -inf, -inf],
            ru: [0, 0, 4], xl: [-inf, 0, 0, 0, 0], xu: [inf, 3, 10, 10, 20], integer: [1])
        let x = [6, 1.5, 10, 0, 18]
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        // The cut that is there to be found, by the row that cancels exactly.
        let exact = try #require(MIRCuts.aggregate(base, row: 2, multiplier: 1, cancelling: 0, lp: lp))
        #expect(exact == MIRBase(columns: [1, 2, 3], coefficients: [-4, 1, -1], rhs: 4))
        let cut = try #require(MIRCuts.mirCut(base: exact, x: x, lp: lp, vubs: [:]))
        #expect(cut.violation(at: x) == 0.5)
        // What the aggregation finds.
        #expect(!MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:]).isEmpty)
    }

    /// Finding M3 (medium; item 51 (f)). Nothing limits the multiplier: a row that holds the
    /// column with a tiny entry is the partner for its two entries, and puts 1e9 times its
    /// other entries into the aggregate. c in [0, 10], z an integer in [0, 3], t and u in
    /// [0, 10], with `c − 4z ≤ 0` (row 0), `−1e-9·c + t ≤ 0` (row 1) and `−c + t + u ≤ 0`
    /// (row 2), both tight at (2, 0.5, 2e-9, 2 − 2e-9). HiGHS passes over a row whose weight
    /// is outside [feastol, 1/feastol], 1e-6 to 1e6.
    @Test func aRowWithATinyEntryIsNotThePartner() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -4, 0, 0], [-1e-9, 0, 1, 0], [-1, 0, 1, 1]], rl: [-inf, -inf, -inf], ru: [0, 0, 0],
            xu: [10, 3, 10, 10], integer: [1])
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let found = MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2e-9, 2 - 2e-9], lp: lp)
        #expect(found?.row == 2 && found?.multiplier == 1, "row \(String(describing: found?.row)), multiplier \(String(describing: found?.multiplier))")
    }

    // MARK: Review of CUT-21.5 (the cuts of an aggregation)

    /// Finding M1 (medium; item 51 (g)). A column that cancels on paper together with the
    /// one that was named keeps a coefficient of the size of a rounding where the multiplier
    /// is no double, and, being far from its bounds, it is named next: its rows are used,
    /// and the aggregation ends. z an integer in [0, 3], x₁, x₂ and w in [0, 10] (columns 0
    /// to 3), with `z − x₁ − x₂ ≤ −9.25` (row 0) and `3x₁ + 3x₂ − 3w = 0` (row 1), at
    /// (0.5, 5, 4.75, 9.75). x₁ is cancelled with the multiplier above 1/3, x₂ keeps 2⁻⁵³,
    /// and the next column to cancel is w, 0.25 from its bound: in exact arithmetic x₂ is
    /// gone. HiGHS drops a coefficient below 1e-9 from the aggregate.
    @Test func aRoundingResidueIsNotTheNextColumnToCancel() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -1, -1, 0], [0, 3, 3, -3]], rl: [-inf, 0], ru: [-9.25, 0], xu: [3, 10, 10, 10],
            integer: [0])
        let x = [0.5, 5, 4.75, 9.75]
        let base = MIRBase(columns: [0, 1, 2], coefficients: [1, -1, -1], rhs: -9.25)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp) == 1)
        let found = try #require(MIRCuts.partner(for: 1, in: base, used: [0], x: x, lp: lp))
        #expect(found.row == 1 && found.multiplier == (1.0 / 3).nextUp)
        let next = try #require(MIRCuts.aggregate(base, row: 1, multiplier: found.multiplier, cancelling: 1, lp: lp))
        #expect(next.columns == [0, 2, 3] && next.coefficients[1] == 0x1p-53)
        #expect(MIRCuts.columnToCancel(next, x: x, lp: lp) == 3)
    }
