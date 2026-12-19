
    // MARK: Review of CUT-21.1 (the rows to start from)

    /// Finding L1: the tolerance of a side reads the size of the side, also where the side
    /// is below 0. `z ≥ 1000.5` is the base `−z ≤ −1000.5`: at 1000.5 + 5e-4 its slack is
    /// within 1e-6·1000.5, at 1000.5 + 2e-3 it is not. Mutant: `max(1, base.rhs)`, without
    /// the absolute value, which reads 1 for every side below 0.
    @Test func theToleranceOfASideBelowZeroReadsItsSize() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [1000.5], ru: [inf], xu: [2000], integer: [0])
        #expect(
            MIRCuts.startRows(lp: lp, x: [1000.5 + 5e-4]).map(\.base) == [MIRBase(columns: [0], coefficients: [-1], rhs: -1000.5)])
        #expect(MIRCuts.startRows(lp: lp, x: [1000.5 + 2e-3]).isEmpty)
    }

    /// Finding L2: a slack of exactly the tolerance is tight. `z ≤ 0` at −1e-6 has the slack
    /// 1e-6, and the tolerance 1e-6·max(1, 0) is the same double; one unit in the last place
    /// more slack is not tight. Mutant: `<` for `<=` in `isTight`.
    @Test func aSlackOfExactlyTheToleranceIsTight() {
        let base = MIRBase(columns: [0], coefficients: [1], rhs: 0)
        #expect(MIRCuts.slack(of: base, at: [-1e-6]) == MIRCuts.rowTightness)
        #expect(MIRCuts.isTight(base, at: [-1e-6]) && !MIRCuts.isTight(base, at: [(-1e-6).nextDown]))
    }

    /// Finding L3: a distance of exactly 1e-6 from an integer is not fractional. `z ≤ 0` at
    /// 1e-6 is violated, which is tight, and z is 1e-6 from 0: no start row; one unit in the
    /// last place farther, there is one. Mutant: `>=` for `>` in `most > minFractionality`.
    @Test func aDistanceOfExactlyTheToleranceIsNotFractional() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [0], xu: [3], integer: [0])
        #expect(MIRCuts.fractionality(1e-6) == MIRCuts.minFractionality)
        #expect(MIRCuts.startRows(lp: lp, x: [1e-6]).isEmpty)
        #expect(MIRCuts.startRows(lp: lp, x: [(1e-6).nextUp]).map(\.row) == [0])
    }

    /// Finding L4: the column a row counts by need not be its first. z₀ to z₄ integers in
    /// [0, 3] at (0.25, 0.5, 0.4, 0.45, 0.35):
    /// - row 0, `z₀ + z₁ ≤ 0.75`: its most fractional column is the second, 0.5;
    /// - row 1, `z₂ ≤ 0.4`: 0.4;
    /// - row 2, `z₃ + z₄ ≤ 0.8`: its most fractional column is the first, 0.45.
    /// The order is rows 0, 2, 1. Mutants: a row counted by its first fractional integer
    /// column (rows 2, 1, 0), and by its last (rows 0, 1, 2).
    @Test func theColumnARowCountsByNeedNotBeItsFirst() {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0], rows: [[1, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 1]], rl: [-inf, -inf, -inf],
            ru: [0.75, 0.4, 0.8], xu: [3, 3, 3, 3, 3], integer: [0, 1, 2, 3, 4])
        #expect(MIRCuts.startRows(lp: lp, x: [0.25, 0.5, 0.4, 0.45, 0.35]).map(\.row) == [0, 2, 1])
    }

    /// Finding L5, the sentence corrected: a value that is a NaN makes its rows not tight; an
    /// infinite one is read as the slack it gives. `z₀ + z₁ + t ≤ 1.75` (row 0) and
    /// `z₂ ≤ 0.25` (row 1) with z₁ at 0.5, z₂ and t at 0.25: with z₀ at +∞ row 0 is violated
    /// without end, which is tight, and it starts by z₁ (an infinite value has no distance
    /// from an integer); with z₀ at −∞ its slack is infinite; with a NaN the slack is one.
    /// Nothing traps. No mutant: this shows what the corrected sentence says.
    @Test func anInfiniteValueIsReadAsTheSlackItGives() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 0, 1], [0, 0, 1, 0]], rl: [-inf, -inf], ru: [1.75, 0.25], xu: [3, 3, 3, 4],
            integer: [0, 1, 2])
        #expect(MIRCuts.startRows(lp: lp, x: [inf, 0.5, 0.25, 0.25]).map(\.row) == [0, 1])
        #expect(MIRCuts.startRows(lp: lp, x: [-inf, 0.5, 0.25, 0.25]).map(\.row) == [1])
        #expect(MIRCuts.startRows(lp: lp, x: [.nan, 0.5, 0.25, 0.25]).map(\.row) == [1])
    }

    // MARK: Review of CUT-21.2 (the column to cancel)

    /// Finding L1: a distance of exactly 1e-6 from a bound is not "strictly between". c in
    /// [0, 4] at 1e-6 is 1e-6 above its lower bound; c in [−1, 2e-6] at 1e-6 is 1e-6 below
    /// its upper bound (2e-6 − 1e-6 is 1e-6 as doubles). Neither is cancelled; one unit in
    /// the last place farther inside, each is. Mutants: `>=` for `>` on `below`, and on
    /// `above`.
    @Test func aDistanceOfExactlyTheToleranceIsNotBetweenTheBounds() {
        let base = MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 0)
        let lower = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [0], xu: [4, 3], integer: [1])
        #expect(1e-6 - 0 == MIRCuts.boundDistance)
        #expect(MIRCuts.columnToCancel(base, x: [1e-6, 0.5], lp: lower) == nil)
        #expect(MIRCuts.columnToCancel(base, x: [(1e-6).nextUp, 0.5], lp: lower) == 0)
        let upper = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [0], xl: [-1, 0], xu: [2e-6, 3], integer: [1])
        #expect(2e-6 - 1e-6 == MIRCuts.boundDistance)
        #expect(MIRCuts.columnToCancel(base, x: [1e-6, 0.5], lp: upper) == nil)
        #expect(MIRCuts.columnToCancel(base, x: [(1e-6).nextDown, 0.5], lp: upper) == 0)
    }

    // MARK: Review of CUT-21.3 (the row that cancels it)

    /// Finding L2: a multiplier that underflows gives no partner, and neither does a base
    /// that holds the column with 0 or with an infinite coefficient. c in [0, 10], z an
    /// integer in [0, 3], t in [0, 10], with `−2⁴⁰·c + t ≤ 0` (row 0), tight at (0, 0.5, 0).
    /// - `a_base` = 1: the multiplier is 2⁻⁴⁰.
    /// - `a_base` = 1e-320: the quotient, 9e-333, is below the smallest double, and rounded
    ///   downward it is not above 0. Mutant: the test `multiplier > 0` left out.
    /// - `a_base` = 0 or ∞, or a row whose entry is not finite: nothing. The three tests that
    ///   refuse these first (`own != 0`, `own.isFinite`, `entry.isFinite`) can each be left
    ///   out and nothing changes: the multiplier is then 0 or infinite and is refused as
    ///   such, and a row with an entry that is not finite has no base (three mutants, none
    ///   of which any test can tell from the code).
    @Test func aMultiplierThatUnderflowsGivesNoPartner() {
        let lp = denseMIP(c: [0, 0, 0], rows: [[-0x1p40, 0, 1]], rl: [-inf], ru: [0], xu: [10, 3, 10], integer: [1])
        let x = [0, 0.5, 0]
        func found(_ own: Double) -> (row: Int, multiplier: Double)? {
            MIRCuts.partner(for: 0, in: MIRBase(columns: [0, 1], coefficients: [own, -4], rhs: 0), used: [], x: x, lp: lp)
        }
        #expect(found(1)?.row == 0 && found(1)?.multiplier == 0x1p-40)
        #expect(found(1e-320) == nil)
        #expect(found(0) == nil && found(inf) == nil)
        let broken = denseMIP(c: [0, 0, 0], rows: [[-inf, 0, 1]], rl: [-inf], ru: [0], xu: [10, 3, 10], integer: [1])
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        #expect(MIRCuts.partner(for: 0, in: base, used: [], x: x, lp: broken) == nil)
    }

    // MARK: Review of CUT-21.4 (the aggregate)

    /// Finding M1: a lower bound above 0 is owed nothing, and nothing is taken back for it.
    /// c in [0, 8], t in [1, 8], z in [−10, 10], with `−10c + 3t ≤ 3` (row 0) and the base
    /// `c + z ≤ −0.3`; the multiplier is the double below 1/10, as `partner` gives it. With
    /// u = 2⁻⁵⁶: `3·multiplier` is stored 3u below itself, as 0.29999999999999993, and
    /// dropping `3u·t` from the left-hand side only lowers it; the side is
    /// −0.3 + 3·multiplier = −u, a double. The point (0, 1, −0.3) is on the base, on the row
    /// and on t's bound, and the aggregate keeps it, with the slack 3u. Mutant: the price
    /// `gap·(−xl)` without the `max(0, …)`, which takes 4u from the side and cuts that point
    /// off.
    @Test func aLowerBoundAboveZeroIsOwedNothing() throws {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[-10, 3, 0]], rl: [-inf], ru: [3], xl: [0, 1, -10], xu: [8, 8, 10], integer: [2])
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: -0.3)
        let unit = 0x1p-56
        let found = try #require(MIRCuts.aggregate(base, row: 0, multiplier: (0.1).nextDown, cancelling: 0, lp: lp))
        #expect(found == MIRBase(columns: [1, 2], coefficients: [(0.3).nextDown, 1], rhs: -unit))
        let x = [0, 1, -0.3]
        #expect(MIRCuts.slack(of: base, at: x) == 0 && MIRCuts.slack(of: found, at: x) == 3 * unit)
    }

    /// Finding M2: the side is stored not below a sum that is no double. c and t in [0, 10],
    /// z an integer in [0, 3], with `−c + t ≤ 0.7` (row 0) and the base `c + z ≤ 0.1`: the
    /// multiplier 1 cancels c exactly and the side is 0.1 + 0.7, which as doubles is
    /// 7205759403792794·2⁻⁵⁶ + 6305039478318694·2⁻⁵³ = 7205759403792793.25·2⁻⁵³: no double.
    /// To nearest it is 0.7999999999999999, below the sum; stored upward it is 0.8. Mutant:
    /// the side stored to nearest.
    @Test func theSideIsStoredNotBelowASumThatIsNoDouble() throws {
        let lp = denseMIP(c: [0, 0, 0], rows: [[-1, 1, 0]], rl: [-inf], ru: [0.7], xu: [10, 10, 3], integer: [2])
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0.1)
        let nearest = 0.1 + 0.7
        // What the sum to nearest left out (0.7 is the larger term, so one subtraction
        // recovers it) is above 0.
        #expect(nearest == (0.8).nextDown && 0.1 - (nearest - 0.7) > 0)
        let found = try #require(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: lp))
        #expect(found == MIRBase(columns: [1, 2], coefficients: [1, 1], rhs: 0.8))
    }

    // MARK: Review of CUT-21.5 (the cuts of an aggregation)

    /// Finding L2: a cut violated by exactly 1e-6 is not returned. z an integer in [0, 3]
    /// with the base `z ≤ 0.5`, which is rounded to `z ≤ 0`: at 1e-6 the cut exists and its
    /// violation is 1e-6, the threshold itself; one unit in the last place more, it is
    /// returned. Mutant: `>=` for `>` on the violation.
    @Test func aCutViolatedByExactlyTheThresholdIsNotReturned() throws {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [0.5], xu: [3], integer: [0])
        let start = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: lp).first))
        let cut = try #require(MIRCuts.mirCut(base: start.base, x: [1e-6], lp: lp, vubs: [:]))
        #expect(cut.violation(at: [1e-6]) == MIRCuts.minViolation)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: [1e-6], lp: lp, vubs: [:]).isEmpty)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: [(1e-6).nextUp], lp: lp, vubs: [:]).count == 1)
    }

    /// Finding L3: the row the aggregation starts from is not added to itself. z an integer
    /// in [0, 3], c and w in [0, 10] (columns 0 to 2), with the equality `z − c = 0` (row 0)
    /// and `c + w ≤ 2.5` (row 1), at (2.5, 2.5, 0). From the upper side of row 0,
    /// `z − c ≤ 0`, which alone gives nothing: c is cancelled by row 1, `z + w ≤ 2.5`, w is
    /// dropped and `z ≤ 2` is violated by 0.5. The lower side of row 0, `−z + c ≤ 0`, would
    /// cancel c too, has as few entries and the lower index, and added to the upper side it
    /// leaves `0 ≤ 0`. Mutant: the start row not among the rows used.
    @Test func theStartRowIsNotAddedToItself() throws {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -1, 0], [0, 1, 1]], rl: [0, -inf], ru: [0, 2.5], xu: [3, 10, 10], integer: [0])
        let x = [2.5, 2.5, 0]
        let start = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: lp).first))
        #expect(start.base == MIRBase(columns: [0, 1], coefficients: [1, -1], rhs: 0))
        #expect(MIRCuts.mirCut(base: start.base, x: x, lp: lp, vubs: [:]) == nil)
        // Without the rows used, the start row's other side is the partner.
        #expect(MIRCuts.partner(for: 1, in: start.base, used: [], x: x, lp: lp)?.row == 0)
        #expect(MIRCuts.partner(for: 1, in: start.base, used: [0], x: x, lp: lp)?.row == 1)
        let cuts = MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:])
        #expect(cuts.count == 1 && cuts.first?.columns == [0] && cuts.first?.coefficients == [-1] && cuts.first?.lower == -2)
        #expect(cuts.first?.violation(at: x) == 0.5)
    }
