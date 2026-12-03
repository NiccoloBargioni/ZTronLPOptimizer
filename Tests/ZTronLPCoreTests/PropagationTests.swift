// `LinearPropagator` (specification v0.2 §8.2, group PRP-01): working column bounds, row
// activities and a queue of rows. The expected values of these tests are worked out by hand
// in the comments beside them.

import Testing
@testable import ZTronLPCore

@Suite("LinearPropagator")
struct PropagationTests {
    /// Three rows over three columns, with an infinite bound, an integer column and a row
    /// that has no entries:
    ///
    ///     row 0:        2·x0 + 3·x1        ≤ 12
    ///     row 1:  −1 ≤    x0        −  x2
    ///     row 2:   0 ≤          0          ≤ 0
    ///
    ///     0 ≤ x0 ≤ 4,   −1 ≤ x1 ≤ 2 (integer),   0 ≤ x2 (no upper bound)
    private static func example() -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3,
                [(row: 0, col: 0, value: 2), (row: 0, col: 1, value: 3), (row: 1, col: 0, value: 1),
                 (row: 1, col: 2, value: -1)]),
            c: [1, 1, 1], xl: [0, -1, 0], xu: [4, 2, .infinity], rl: [-.infinity, -1, 0],
            ru: [12, .infinity, 0], integerColumns: [1])
    }

    @Test func aNewPropagatorHoldsTheProblemBounds() {
        let lp = Self.example()
        let propagator = LinearPropagator(lp)

        // The problem, and the working bounds as copies of its bounds.
        #expect(propagator.lp == lp)
        #expect(propagator.lower == [0, -1, 0])
        #expect(propagator.upper == [4, 2, .infinity])
        #expect(propagator.lower == lp.xl)
        #expect(propagator.upper == lp.xu)

        // Every row is queued once, row 0 first; the empty row 2 as well.
        #expect(propagator.queue.count == 3)
        #expect(propagator.queue.count == lp.m)
        #expect(!propagator.queue.isEmpty)
        #expect(propagator.queue.rows == [0, 1, 2])
        for row in 0..<lp.m {
            #expect(propagator.queue.contains(row))
        }

        // No work yet, and the tolerances are the defaults.
        #expect(propagator.work == 0)
        #expect(propagator.tolerances == Tolerances.default)

        // The activities are those of the problem's bounds.
        //   row 0: min 2·0 + 3·(−1) = −3,          max 2·4 + 3·2 = 14
        //   row 1: min 1·0 − 1·(+∞) = −∞ (one counted contribution), max 1·4 − 1·0 = 4
        //   row 2: no entries, min = max = 0
        #expect(propagator.activity == RowActivity(lp: lp, lower: lp.xl, upper: lp.xu))
        #expect(propagator.activity.minActivity(0) == -3)
        #expect(propagator.activity.maxActivity(0) == 14)
        #expect(propagator.activity.minActivity(1) == -.infinity)
        #expect(propagator.activity.minInfinite[1] == 1)
        #expect(propagator.activity.maxActivity(1) == 4)
        #expect(propagator.activity.minActivity(2) == 0)
        #expect(propagator.activity.maxActivity(2) == 0)

        // Tolerances that are given are kept.
        var loose = Tolerances()
        loose.primalFeasibility = 1e-5
        loose.integrality = 1e-4
        let custom = LinearPropagator(lp, tolerances: loose)
        #expect(custom.tolerances == loose)
        #expect(custom.tolerances != Tolerances.default)
        #expect(custom.lower == lp.xl)
        #expect(custom.upper == lp.xu)

        // A problem without rows: the bounds are held and the queue is empty.
        let rowless = CompiledLP(
            a: SparseCSC(rows: 0, cols: 2), c: [0, 0], xl: [-.infinity, 1], xu: [3, 1], rl: [], ru: [])
        let empty = LinearPropagator(rowless)
        #expect(empty.lower == [-.infinity, 1])
        #expect(empty.upper == [3, 1])
        #expect(empty.queue.count == 0)
        #expect(empty.queue.isEmpty)
        #expect(empty.queue.rows == [])
        #expect(empty.work == 0)

        // The bounds of an integer column are rounded inward, with the integrality tolerance
        // (1e-6 by default); a continuous column keeps its bounds bit for bit.
        //   x0 integer in [0.5, 3.0000000001]: ceil(0.5 − 1e-6) = 1 and
        //      floor(3.0000000001 + 1e-6) = 3, so [1, 3];
        //   x1 integer in [3.2, 3.8]: ceil(3.2 − 1e-6) = 4 and floor(3.8 + 1e-6) = 3, so
        //      [4, 3]: no integer lies between, and the column starts crossed;
        //   x2 continuous in [0.5, 3.0000000001]: as it is;
        //   x3 integer in [−2.9999999, ∞): ceil(−2.9999999 − 1e-6) = −3, within the
        //      tolerance of the integer; no upper bound, and none after.
        //   row 0: 2·x0 + 3·x1      min 2·1 + 3·4 = 14, max 2·3 + 3·3 = 15 (over the
        //                           bounds as given: 1 + 9.6 = 10.6 and 6.0000000002 + 11.4)
        //   row 1: x2 + x3          min 0.5 − 3 = −2.5, max +∞
        let fractional = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 4,
                [(row: 0, col: 0, value: 2), (row: 0, col: 1, value: 3), (row: 1, col: 2, value: 1),
                 (row: 1, col: 3, value: 1)]),
            c: [0, 0, 0, 0], xl: [0.5, 3.2, 0.5, -2.9999999], xu: [3.0000000001, 3.8, 3.0000000001, .infinity],
            rl: [-.infinity, -.infinity], ru: [100, 100], integerColumns: [0, 1, 3])
        let rounded = LinearPropagator(fractional)
        #expect(rounded.lower == [1, 4, 0.5, -3])
        #expect(rounded.upper == [3, 3, 3.0000000001, .infinity])
        #expect(rounded.lower[2].bitPattern == fractional.xl[2].bitPattern)
        #expect(rounded.upper[2].bitPattern == fractional.xu[2].bitPattern)
        #expect(rounded.lp == fractional)
        #expect(rounded.activity.minActivity(0) == 14)
        #expect(rounded.activity.maxActivity(0) == 15)
        #expect(rounded.activity.minActivity(1) == -2.5)
        #expect(rounded.activity.maxActivity(1) == .infinity)
        #expect(
            rounded.activity
                == RowActivity(lp: fractional, lower: [1, 4, 0.5, -3], upper: [3, 3, 3.0000000001, .infinity]))
        #expect(rounded.activity != RowActivity(lp: fractional, lower: fractional.xl, upper: fractional.xu))
        #expect(rounded.queue.rows == [0, 1])
        #expect(rounded.work == 0)

        // The tolerance is the one given: with 1e-3 an upper bound of 2.9995 is 3 and a lower
        // bound of 1.0005 is 1; with the default they are floor(2.9995 + 1e-6) = 2 and
        // ceil(1.0005 − 1e-6) = 2.
        let near = Self.oneRow([1], rl: 0, ru: 10, xl: [1.0005], xu: [2.9995], integerColumns: [0])
        var lenient = Tolerances()
        lenient.integrality = 1e-3
        #expect(LinearPropagator(near, tolerances: lenient).lower == [1])
        #expect(LinearPropagator(near, tolerances: lenient).upper == [3])
        #expect(LinearPropagator(near).lower == [2])
        #expect(LinearPropagator(near).upper == [2])
        // A tolerance that is negative, NaN or infinite rounds nothing (`accepted` takes no
        // integer bound with it either): the bounds stay as they were given.
        for tolerance in [-1e-9, Double.nan, Double.infinity] {
            var unusable = Tolerances()
            unusable.integrality = tolerance
            let kept = LinearPropagator(near, tolerances: unusable)
            #expect(kept.lower == [1.0005])
            #expect(kept.upper == [2.9995])
        }
        // A NaN bound of an integer column stays NaN, and an infinite one stays infinite.
        let odd = Self.oneRow([1, 1], rl: 0, ru: 10, xl: [.nan, -.infinity], xu: [2.5, 7.5], integerColumns: [0, 1])
        let oddBounds = LinearPropagator(odd)
        #expect(oddBounds.lower[0].isNaN && oddBounds.lower[1] == -.infinity)
        #expect(oddBounds.upper == [2, 7])
    }

    /// A problem with the one row `rl ≤ Σ coefficients[j]·x_j ≤ ru` over the column bounds
    /// `xl`, `xu`. The coefficients are stored as they are given, a zero or a NaN included.
    private static func oneRow(
        _ coefficients: [Double], rl: Double, ru: Double, xl: [Double], xu: [Double],
        integerColumns: [Int32] = []
    ) -> CompiledLP {
        let n = coefficients.count
        return CompiledLP(
            a: SparseCSC(
                rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n),
                values: coefficients),
            c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [rl], ru: [ru],
            integerColumns: integerColumns)
    }

    /// What row 0 of `lp` implies for `column`, by a new propagator. The entry is looked up
    /// in the row-major form by its column.
    private static func implied(_ lp: CompiledLP, column: Int) throws -> (lower: Double, upper: Double) {
        let entry = try #require(lp.aT.range(ofColumn: 0).first { Int(lp.aT.rowIndex[$0]) == column })
        let propagator = LinearPropagator(lp)
        let bounds = propagator.impliedBounds(row: 0, entry: entry)
        #expect(propagator.work == 0)
        #expect(propagator.lower == lp.xl)
        #expect(propagator.upper == lp.xu)
        #expect(propagator.queue.count == lp.m)
        return bounds
    }

    @Test func impliedBoundsMatchHandComputation() throws {
        let inf = Double.infinity

        // x + y ≤ 4 with x, y ≥ 0. Without x the row is at least 1·0 = 0, so x ≤ (4 − 0)/1 = 4;
        // the row has no lower side, so nothing from below. The same for y.
        let sum = Self.oneRow([1, 1], rl: -inf, ru: 4, xl: [0, 0], xu: [inf, inf])
        var bounds = try Self.implied(sum, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == 4)
        bounds = try Self.implied(sum, column: 1)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == 4)

        // x − y ≤ 4 with x, y ≥ 0 and y unbounded above. Without x the row is at least
        // −1·(+∞): unknown, so no bound on x.
        let difference = Self.oneRow([1, -1], rl: -inf, ru: 4, xl: [0, 0], xu: [inf, inf])
        bounds = try Self.implied(difference, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        // For y the infinite contribution is its own and the row's only one: without y the
        // row is at least 1·0 = 0, so −y ≤ 4 − 0 and, the coefficient being negative,
        // y ≥ 4/(−1) = −4. Nothing from the row's missing lower side.
        bounds = try Self.implied(difference, column: 1)
        #expect(bounds.lower == -4)
        #expect(bounds.upper == inf)

        // 1 ≤ 2x − 4y ≤ 10 with 0 ≤ x ≤ 3 and −1 ≤ y ≤ 2.
        //   without x: −4y is in [−4·2, −4·(−1)] = [−8, 4]
        //     x ≤ (10 − (−8))/2 = 9,       x ≥ (1 − 4)/2 = −1.5
        //   without y: 2x is in [0, 6]
        //     y ≥ (10 − 0)/(−4) = −2.5,    y ≤ (1 − 6)/(−4) = 1.25
        let ranged = Self.oneRow([2, -4], rl: 1, ru: 10, xl: [0, -1], xu: [3, 2])
        bounds = try Self.implied(ranged, column: 0)
        #expect(bounds.lower == -1.5)
        #expect(bounds.upper == 9)
        bounds = try Self.implied(ranged, column: 1)
        #expect(bounds.lower == -2.5)
        #expect(bounds.upper == 1.25)

        // Rounding goes outward. 1 ≤ x + y ≤ 1 with −1e-17 ≤ y ≤ 1e-17 gives
        // 1 − 1e-17 ≤ x ≤ 1 + 1e-17. Both ends round to 1.0 (the spacing of the doubles is
        // 1.1e-16 below 1 and 2.2e-16 above), and each is moved to the neighbour of 1.0 that
        // is on the far side of the exact value.
        let tight = Self.oneRow([1, 1], rl: 1, ru: 1, xl: [0, -1e-17], xu: [5, 1e-17])
        bounds = try Self.implied(tight, column: 0)
        #expect(bounds.lower == (1.0).nextDown)
        #expect(bounds.upper == (1.0).nextUp)
        // The same with a negative coefficient: 1 ≤ −x + y ≤ 1 gives
        // 1 − 1e-17 ≤ −x ≤ 1 + 1e-17, that is −(1 + 1e-17) ≤ x ≤ −(1 − 1e-17). The sides
        // swap and each still moves away from the exact value.
        let tightNegative = Self.oneRow([-1, 1], rl: 1, ru: 1, xl: [-5, -1e-17], xu: [0, 1e-17])
        bounds = try Self.implied(tightNegative, column: 0)
        #expect(bounds.lower == -(1.0).nextUp)
        #expect(bounds.upper == -(1.0).nextDown)

        // No bound, never NaN.
        // A NaN row side: x + y ≤ NaN says nothing.
        let nanSide = Self.oneRow([1, 1], rl: -inf, ru: .nan, xl: [0, 0], xu: [1, 1])
        bounds = try Self.implied(nanSide, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        // Row sides that are infinite the wrong way, +∞ ≤ x + y ≤ −∞: no bound either.
        let wrongWay = Self.oneRow([1, 1], rl: inf, ru: -inf, xl: [0, 0], xu: [1, 1])
        bounds = try Self.implied(wrongWay, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        // A NaN bound on y, x + y ≤ 4 with y ≥ NaN: y's contribution to the minimum is
        // counted, so nothing for x; for y itself it is its own, and y ≤ (4 − 1·0)/1 = 4.
        let nanBound = Self.oneRow([1, 1], rl: -inf, ru: 4, xl: [0, .nan], xu: [1, 1])
        bounds = try Self.implied(nanBound, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        bounds = try Self.implied(nanBound, column: 1)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == 4)
        // A stored zero and a NaN coefficient, 0 ≤ a·x + y ≤ 4 with 0 ≤ x, y ≤ 1: nothing for x.
        for coefficient in [0.0, Double.nan] {
            let useless = Self.oneRow([coefficient, 1], rl: 0, ru: 4, xl: [0, 0], xu: [1, 1])
            bounds = try Self.implied(useless, column: 0)
            #expect(bounds.lower == -inf)
            #expect(bounds.upper == inf)
        }
        // A quotient too large for a double must not land on the infinity of the wrong sign,
        // which would say "no point at all". Each of these four quotients overflows there:
        //    1e-300·x ≥  1e300   asks x ≥  1e600: the lower bound overflows to +∞
        //   −1e-300·x ≥  1e300   asks x ≤ −1e600: the upper bound overflows to −∞
        //    1e-300·x ≤ −1e300   asks x ≤ −1e600: the upper bound overflows to −∞
        //   −1e-300·x ≤ −1e300   asks x ≥  1e600: the lower bound overflows to +∞
        // and each gives no bound instead.
        for coefficient in [1e-300, -1e-300] {
            let atLeast = Self.oneRow([coefficient], rl: 1e300, ru: inf, xl: [0], xu: [1])
            bounds = try Self.implied(atLeast, column: 0)
            #expect(bounds.lower == -inf)
            #expect(bounds.upper == inf)
            let atMost = Self.oneRow([coefficient], rl: -inf, ru: -1e300, xl: [0], xu: [1])
            bounds = try Self.implied(atMost, column: 0)
            #expect(bounds.lower == -inf)
            #expect(bounds.upper == inf)
        }
    }

    /// The review's finding on `impliedBounds`: a residual activity rounded to nearest moves
    /// the bound inward by up to half an ulp of the residual over abs(a), and that cuts off
    /// points which satisfy the row. The residual has to be rounded outward.
    @Test func anImpliedBoundKeepsEveryFeasiblePointOfALargeRow() throws {
        let inf = Double.infinity

        // 0.05x + y + z ≤ 1e15 + 0.125, y fixed at 1e15, z in [0.0749999, 1], x in [0, 1].
        // The doubles near 1e15 are 0.125 apart, and the right-hand side is one of them.
        // Without x the row is at least 1e15 + 0.0749999, which is not a double; the nearest
        // one is 1e15 + 0.125, and from it x ≤ (0.125 − 0.125)/0.05 = 0. But x = 1 satisfies
        // the row at z = 0.0749999: 0.05 + 1e15 + 0.0749999 = 1e15 + 0.1249999. The exact
        // bound is (0.125 − 0.0749999)/0.05 = 1.000002. Rounded down the residual is 1e15
        // and the bound is 0.125/0.05 = 2.5: weaker than the exact one and never inside it.
        let large = Self.oneRow(
            [0.05, 1, 1], rl: -inf, ru: 1e15 + 0.125, xl: [0, 1e15, 0.0749999], xu: [1, 1e15, 1])
        var bounds = try Self.implied(large, column: 0)
        #expect(bounds.upper >= 1)
        #expect(bounds.upper == 2.5)
        #expect(bounds.lower == -inf)

        // The mirror image for a lower bound, every sign turned:
        // 0.05x + y + z ≥ −(1e15 + 0.125), y fixed at −1e15, z in [−1, −0.0749999], x in
        // [−1, 0]. Without x the row is at most −1e15 − 0.0749999; rounded up that is −1e15
        // and x ≥ −0.125/0.05 = −2.5, where the nearest double gives x ≥ 0 and cuts off x = −1.
        let mirrored = Self.oneRow(
            [0.05, 1, 1], rl: -(1e15 + 0.125), ru: inf, xl: [-1, -1e15, -1], xu: [0, -1e15, -0.0749999])
        bounds = try Self.implied(mirrored, column: 0)
        #expect(bounds.lower <= -1)
        #expect(bounds.lower == -2.5)
        #expect(bounds.upper == inf)

        // 0.01x + y + z ≤ 1000000000.0200001, y fixed at 1e9, z in [1.0003580322223992e-07, 1],
        // x integer in [0, 10]. The doubles near 1e9 are 2⁻²³ = 1.1920928955078125e-07 apart;
        // the right-hand side is the double 1e9 + 167773·2⁻²³ = 1e9 + 0.020000100135803223.
        // Without x the row is at least 1e9 + 1.0003580322223992e-07, whose nearest double is
        // 1e9 + 2⁻²³: from it x ≤ 167772·2⁻²³/0.01 = 1.9999980926513672, and rounding that
        // down to an integer cuts off x = 2, which satisfies the row at the smallest z with
        // 1e-10 to spare. The exact bound is 2.00000001. Rounded down the residual is 1e9 and
        // the bound is 0.020000100135803223/0.01 = 2.0000100135803223.
        let integer = Self.oneRow(
            [0.01, 1, 1], rl: -inf, ru: 1000000000.0200001, xl: [0, 1e9, 1.0003580322223992e-07],
            xu: [10, 1e9, 1], integerColumns: [0])
        bounds = try Self.implied(integer, column: 0)
        #expect(bounds.upper >= 2)
        #expect(bounds.upper == 2.0000100135803223)
        #expect(bounds.lower == -inf)

        // What the sums themselves have lost must not land inside either (the review of
        // PRP-01.3). 2⁻³⁸·x + c·y + z − c·w ≤ z₀ + 2⁻³⁸ with c = 0.6063151133477824, y and w
        // fixed at 1644299513976797, z fixed at z₀ = −0.05942802945410417, x integer in
        // [0, 10]. The contributions of y and w cancel exactly, so without x the row is
        // exactly z₀, and x = 1 satisfies it with nothing to spare (z₀ + 2⁻³⁸ is a double).
        // The double-double sum comes out one double above z₀ with a low part of 0, so the
        // low part gives no warning: from it x ≤ 1 − 2⁻¹⁹ = 0.9999980926513672, and rounding
        // that down to an integer cuts off x = 1. The sum's error allowance, about one ulp of
        // z₀, takes the residual back to z₀ and rounding down takes it one double further:
        // x ≤ (2⁻³⁸ + 2⁻⁵⁷)/2⁻³⁸ = 1 + 2⁻¹⁹.
        let c = 0.6063151133477824
        let fixed = 1644299513976797.0
        let z0 = -0.05942802945410417
        let step = 0x1p-38
        let lossy = Self.oneRow(
            [step, c, 1, -c], rl: -inf, ru: z0 + step, xl: [0, fixed, z0, fixed], xu: [10, fixed, z0, fixed],
            integerColumns: [0])
        #expect(z0.ulp == 0x1p-57)
        bounds = try Self.implied(lossy, column: 0)
        #expect(bounds.upper >= 1)
        #expect(bounds.upper == 1 + 0x1p-19)
        #expect(bounds.lower == -inf)
    }

    @Test func boundsAreRoundedInwardAndThresholded() {
        let inf = Double.infinity
        // The default tolerances: integrality 1e-6.
        let propagator = LinearPropagator(Self.example())
        #expect(LinearPropagator.integerImprovement == 1e-6)
        #expect(LinearPropagator.continuousImprovement == 1e-3)
        #expect(LinearPropagator.oneSidedImprovement == 1e-3)

        // Integer bounds round inward, with the tolerance.
        // Upper: floor(2.9999999 + 1e-6) = floor(3.0000009) = 3 and floor(2.4 + 1e-6) = 2;
        // both improve on 10 by far more than 1e-6·10.
        #expect(propagator.accepted(new: 2.9999999, old: 10, range: 10, integer: true, lowerSide: false) == 3)
        #expect(propagator.accepted(new: 2.4, old: 10, range: 10, integer: true, lowerSide: false) == 2)
        // Lower: ceil(2.0000001 − 1e-6) = ceil(1.9999991) = 2 and ceil(2.4 − 1e-6) = 3.
        #expect(propagator.accepted(new: 2.0000001, old: 0, range: 10, integer: true, lowerSide: true) == 2)
        #expect(propagator.accepted(new: 2.4, old: 0, range: 10, integer: true, lowerSide: true) == 3)
        // Further from the integer than the tolerance: floor(2.99999 + 1e-6) = 2 and
        // ceil(2.00001 − 1e-6) = 3.
        #expect(propagator.accepted(new: 2.99999, old: 10, range: 10, integer: true, lowerSide: false) == 2)
        #expect(propagator.accepted(new: 2.00001, old: 0, range: 10, integer: true, lowerSide: true) == 3)
        // The rounded bound is the one compared with the old one: 3.2 as an upper bound is 3
        // and 2.5 as a lower bound is 3, neither better than an old 3; 5.5 as an upper bound
        // is 5, worse than 3.
        #expect(propagator.accepted(new: 3.2, old: 3, range: 3, integer: true, lowerSide: false) == nil)
        #expect(propagator.accepted(new: 2.5, old: 3, range: 3, integer: true, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 5.5, old: 3, range: 3, integer: true, lowerSide: false) == nil)
        // The integer threshold is 1e-6·max(1, |old|): 2 at an old bound of 2e6.
        // floor(1999999.3 + 1e-6) = 1999999 improves by 1 and is refused;
        // floor(1999996.5 + 1e-6) = 1999996 improves by 4 and is taken.
        #expect(propagator.accepted(new: 1_999_999.3, old: 2e6, range: 2e6, integer: true, lowerSide: false) == nil)
        #expect(
            propagator.accepted(new: 1_999_996.5, old: 2e6, range: 2e6, integer: true, lowerSide: false)
                == 1_999_996)
        // 2⁵³ + 2 is an integer already and comes back as it is.
        #expect(
            propagator.accepted(new: 9_007_199_254_740_994, old: -inf, range: inf, integer: true, lowerSide: true)
                == 9_007_199_254_740_994)

        // A continuous bound is not rounded, and is taken when it improves by more than
        // 1e-3·max(1, range). On a range of 1 the threshold is 1e-3: an improvement of 1e-5 is
        // refused on either side, one of 0.01 is taken.
        #expect(propagator.accepted(new: 1 - 1e-5, old: 1, range: 1, integer: false, lowerSide: false) == nil)
        #expect(propagator.accepted(new: 1e-5, old: 0, range: 1, integer: false, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 0.99, old: 1, range: 1, integer: false, lowerSide: false) == 0.99)
        #expect(propagator.accepted(new: 0.01, old: 0, range: 1, integer: false, lowerSide: true) == 0.01)
        #expect(propagator.accepted(new: 2.4, old: 10, range: 10, integer: false, lowerSide: false) == 2.4)
        // On a range of 100 the threshold is 0.1: 0.05 is refused, 0.5 is taken.
        #expect(propagator.accepted(new: 99.95, old: 100, range: 100, integer: false, lowerSide: false) == nil)
        #expect(propagator.accepted(new: 99.5, old: 100, range: 100, integer: false, lowerSide: false) == 99.5)
        // "More than": on a range of 1000 the threshold is exactly 1 (0.001·1000 rounds to 1.0);
        // an improvement of exactly 1 is refused, one of 1.5 is taken.
        #expect(propagator.accepted(new: 9, old: 10, range: 1000, integer: false, lowerSide: false) == nil)
        #expect(propagator.accepted(new: 8.5, old: 10, range: 1000, integer: false, lowerSide: false) == 8.5)
        // A range below 1 counts as 1, and so does a negative one (bounds that have crossed
        // already): the threshold stays 1e-3. 0.0005 is refused, 0.005 is taken.
        for range in [0.01, -2.0] {
            #expect(propagator.accepted(new: 0.0005, old: 0, range: range, integer: false, lowerSide: true) == nil)
            #expect(
                propagator.accepted(new: 0.005, old: 0, range: range, integer: false, lowerSide: true) == 0.005)
        }

        // A bound that reaches or crosses the column's other bound is taken whatever the
        // threshold: the improvement is at least the range.
        // Integer in [1999999, 2000000], upper bound 1999998.2: floor(· + 1e-6) = 1999998
        // improves by 2, which is not more than the threshold 1e-6·2e6 = 2, but it is past
        // the lower bound (the range is 1): taken, and the column is empty.
        #expect(
            propagator.accepted(new: 1_999_998.2, old: 2e6, range: 1, integer: true, lowerSide: false)
                == 1_999_998)
        // Integer in [5000000, 5000005], upper bound 5000000: improves by 5, not more than the
        // threshold 5.000005, and it reaches the lower bound (the range is 5): taken, and
        // the column is fixed. One short of the lower bound, 5000001, is still refused.
        #expect(
            propagator.accepted(new: 5_000_000, old: 5_000_005, range: 5, integer: true, lowerSide: false)
                == 5_000_000)
        #expect(propagator.accepted(new: 5_000_001, old: 5_000_005, range: 5, integer: true, lowerSide: false) == nil)
        // The lower side: integer in [5000000, 5000005], lower bound 5000005 fixes it.
        #expect(
            propagator.accepted(new: 5_000_005, old: 5_000_000, range: 5, integer: true, lowerSide: true)
                == 5_000_005)
        // Continuous in [0, 1e-5]: an upper bound of 0 improves by 1e-5, far below the
        // threshold 1e-3, and fixes the column: taken. An upper bound of 1e-6 does not reach
        // the lower bound and is refused.
        #expect(propagator.accepted(new: 0, old: 1e-5, range: 1e-5, integer: false, lowerSide: false) == 0)
        #expect(propagator.accepted(new: 1e-6, old: 1e-5, range: 1e-5, integer: false, lowerSide: false) == nil)
        // A range of 0, a fixed column: every bound that improves at all crosses, and is
        // taken; one that does not improve is refused as ever (it is never "taken" unchanged).
        #expect(propagator.accepted(new: 0.0005, old: 0, range: 0, integer: false, lowerSide: true) == 0.0005)
        #expect(propagator.accepted(new: 6.5, old: 7, range: 0, integer: true, lowerSide: false) == 6)
        #expect(propagator.accepted(new: 0, old: 0, range: 0, integer: false, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 7.3, old: 7, range: 0, integer: true, lowerSide: false) == nil)
        #expect(propagator.accepted(new: -1, old: 0, range: 0, integer: false, lowerSide: true) == nil)
        // A negative range, bounds that have crossed already: there is no other bound left to
        // reach, the rule is off and only the thresholds decide (integer: 2 at an old bound
        // of 2e6, so a step of 2 is refused though it is far more than the range).
        #expect(propagator.accepted(new: 1_999_998.2, old: 2e6, range: -3, integer: true, lowerSide: false) == nil)

        // A continuous column in [0, ∞): the range is infinite, the threshold is
        // 1e-3·max(1, |old|) = 1e-3. A lower bound of 5 is taken, one of 1e-5 is refused.
        #expect(propagator.accepted(new: 5, old: 0, range: inf, integer: false, lowerSide: true) == 5)
        #expect(propagator.accepted(new: 1e-5, old: 0, range: inf, integer: false, lowerSide: true) == nil)
        // In [1e6, ∞) the threshold is 1e-3·1e6 = 1000: 500 more is refused, 2000 more is taken.
        #expect(propagator.accepted(new: 1e6 + 500, old: 1e6, range: inf, integer: false, lowerSide: true) == nil)
        #expect(
            propagator.accepted(new: 1e6 + 2000, old: 1e6, range: inf, integer: false, lowerSide: true)
                == 1e6 + 2000)
        // A range that is NaN (the other bound is NaN) is no range either.
        #expect(propagator.accepted(new: 5, old: 0, range: .nan, integer: false, lowerSide: true) == 5)
        #expect(propagator.accepted(new: 1e-5, old: 0, range: .nan, integer: false, lowerSide: true) == nil)

        // A bound that becomes finite is taken whatever the thresholds say, rounded for an
        // integer column: floor(2.5 + 1e-6) = 2, ceil(2.5 − 1e-6) = 3.
        #expect(propagator.accepted(new: 1e-9, old: -inf, range: inf, integer: false, lowerSide: true) == 1e-9)
        #expect(propagator.accepted(new: 1e30, old: inf, range: inf, integer: false, lowerSide: false) == 1e30)
        #expect(propagator.accepted(new: 2.5, old: inf, range: inf, integer: true, lowerSide: false) == 2)
        #expect(propagator.accepted(new: 2.5, old: -inf, range: inf, integer: true, lowerSide: true) == 3)

        // "Improves" has a direction: the same numbers are taken on one side and refused on
        // the other, and an equal bound is refused on both.
        #expect(propagator.accepted(new: 2, old: 3, range: 10, integer: false, lowerSide: false) == 2)
        #expect(propagator.accepted(new: 2, old: 3, range: 10, integer: false, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 4, old: 3, range: 10, integer: false, lowerSide: true) == 4)
        #expect(propagator.accepted(new: 4, old: 3, range: 10, integer: false, lowerSide: false) == nil)
        #expect(propagator.accepted(new: 3, old: 3, range: 10, integer: false, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 3, old: 3, range: 10, integer: false, lowerSide: false) == nil)

        // Never taken: a new bound that is NaN or infinite, and an old bound that is NaN.
        for lowerSide in [true, false] {
            for integer in [true, false] {
                for new in [Double.nan, inf, -inf] {
                    #expect(propagator.accepted(new: new, old: 0, range: 1, integer: integer, lowerSide: lowerSide) == nil)
                    #expect(
                        propagator.accepted(
                            new: new, old: lowerSide ? -inf : inf, range: inf, integer: integer, lowerSide: lowerSide)
                            == nil)
                }
                #expect(
                    propagator.accepted(new: 5, old: .nan, range: .nan, integer: integer, lowerSide: lowerSide) == nil)
                #expect(
                    propagator.accepted(new: -5, old: .nan, range: .nan, integer: integer, lowerSide: lowerSide) == nil)
            }
        }
        // Nor against an old bound that is infinite the wrong way.
        #expect(propagator.accepted(new: 5, old: inf, range: -inf, integer: false, lowerSide: true) == nil)
        #expect(propagator.accepted(new: 5, old: -inf, range: -inf, integer: false, lowerSide: false) == nil)

        // The tolerance is the propagator's: with 1e-3, floor(2.9995 + 1e-3) = 3 where the
        // default gives floor(2.9995 + 1e-6) = 2. A NaN tolerance takes no integer bound and
        // does not touch a continuous one.
        var loose = Tolerances()
        loose.integrality = 1e-3
        let lenient = LinearPropagator(Self.example(), tolerances: loose)
        #expect(lenient.accepted(new: 2.9995, old: 10, range: 10, integer: true, lowerSide: false) == 3)
        #expect(propagator.accepted(new: 2.9995, old: 10, range: 10, integer: true, lowerSide: false) == 2)
        var broken = Tolerances()
        broken.integrality = .nan
        let unusable = LinearPropagator(Self.example(), tolerances: broken)
        #expect(unusable.accepted(new: 2.4, old: 10, range: 10, integer: true, lowerSide: false) == nil)
        #expect(unusable.accepted(new: 2.4, old: 10, range: 10, integer: false, lowerSide: false) == 2.4)
        // A negative tolerance would round past the bound (floor(3 − 0.5) = 2 cuts off 3), and
        // an infinite one has no meaning: no integer bound is taken with either.
        for tolerance in [-0.5, -1e-9, inf, -inf] {
            var wrong = Tolerances()
            wrong.integrality = tolerance
            let refusing = LinearPropagator(Self.example(), tolerances: wrong)
            #expect(refusing.accepted(new: 3, old: 10, range: 10, integer: true, lowerSide: false) == nil)
            #expect(refusing.accepted(new: 3, old: 0, range: 10, integer: true, lowerSide: true) == nil)
            #expect(refusing.accepted(new: 3, old: inf, range: inf, integer: true, lowerSide: false) == nil)
            #expect(refusing.accepted(new: 3, old: 10, range: 10, integer: false, lowerSide: false) == 3)
        }
    }

    /// The queue's own operations, on a copy of a new propagator's queue of three rows: a row
    /// is on the queue at most once, rows leave in the order they came, and the ring wraps.
    @Test func theRowQueueWrapsAround() {
        var queue = LinearPropagator(Self.example()).queue
        #expect(queue.rows == [0, 1, 2])
        #expect(queue.first == 0)
        // A row that is on the queue is not put on again.
        #expect(queue.enqueue(1) == false)
        #expect(queue.rows == [0, 1, 2])
        // Row 0 leaves; put on again it goes to the end, into the slot it left: the ring
        // wraps, in `enqueue` and in `rows`.
        #expect(queue.dequeue() == 0)
        #expect(!queue.contains(0) && queue.count == 2)
        #expect(queue.enqueue(0) == true)
        #expect(queue.rows == [1, 2, 0])
        #expect(queue.first == 1)
        #expect(queue.contains(0) && queue.count == 3)
        // Rows leave in the order they came, and the head wraps too.
        #expect(queue.dequeue() == 1)
        #expect(queue.dequeue() == 2)
        #expect(queue.rows == [0])
        #expect(queue.enqueue(2) == true)
        #expect(queue.enqueue(2) == false)
        #expect(queue.rows == [0, 2])
        #expect(queue.dequeue() == 0)
        #expect(queue.dequeue() == 2)
        // Empty: nothing leaves, no flag is left standing, and the queue can be used again.
        #expect(queue.dequeue() == nil)
        #expect(queue.first == nil)
        #expect(queue.isEmpty && queue.count == 0 && queue.rows == [])
        #expect(!queue.contains(0) && !queue.contains(1) && !queue.contains(2))
        #expect(queue.enqueue(1) == true)
        #expect(queue.rows == [1])
        #expect(queue.dequeue() == 1)
        #expect(queue.dequeue() == nil)

        // A problem without rows: the queue has no slot and nothing leaves it.
        var none = LinearPropagator(
            CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [0], xu: [1], rl: [], ru: [])
        ).queue
        #expect(none.dequeue() == nil)
        #expect(none.isEmpty)
    }

    /// A propagator over `lp` whose queue has been emptied, so that what `tighten` queues can
    /// be seen.
    private static func drained(_ lp: CompiledLP) -> LinearPropagator {
        var propagator = LinearPropagator(lp)
        for row in 0..<lp.m {
            #expect(propagator.nextRow() == row)
        }
        #expect(propagator.nextRow() == nil)
        #expect(propagator.queue.isEmpty)
        return propagator
    }

    /// Whether the activity of a propagator is the one a new `RowActivity` measures over its
    /// working bounds.
    ///
    /// The two are equal bit for bit only for data that sums exactly, which is what the tests
    /// that use this are made of (small integers and binary fractions). `update` takes a
    /// contribution out and puts one in where `init` adds them column by column, so for data
    /// that rounds the two orders give double-double sums that differ in their last digits
    /// while both are right. A test over such data compares within a tolerance instead.
    private static func activityIsCurrent(_ propagator: LinearPropagator) -> Bool {
        propagator.activity == RowActivity(lp: propagator.lp, lower: propagator.lower, upper: propagator.upper)
    }

    @Test func tighteningARowQueuesItsNeighbours() {
        let inf = Double.infinity

        // Integers x, y, z in [0, 10].
        //   row 0: 2x + 3y     ≤ 6
        //   row 1:  x      + z ≤ 20
        //   row 2:           z ≤ 15
        // Row 0, entry x: without x the row is at least 3·0, so x ≤ 6/2 = 3. Entry y: without
        // y it is at least 2·0, so y ≤ 6/3 = 2. No lower side, so nothing from below. Row 1
        // holds x and is queued; row 2 holds neither; row 0 itself is not queued: 3 and 2 are
        // the implied values themselves, nothing was rounded.
        // Work: the 2 entries of row 0, the 2 entries of column x (rows 0 and 1) and the 1
        // entry of column y, each column once because its bounds changed: 5.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3,
                [(row: 0, col: 0, value: 2), (row: 0, col: 1, value: 3), (row: 1, col: 0, value: 1),
                 (row: 1, col: 2, value: 1), (row: 2, col: 2, value: 1)]),
            c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 10, 10], rl: [-inf, -inf, -inf], ru: [6, 20, 15],
            integerColumns: [0, 1, 2])
        var propagator = Self.drained(lp)
        propagator.tighten(row: 0)
        #expect(propagator.lower == [0, 0, 0])
        #expect(propagator.upper == [3, 2, 10])
        #expect(propagator.queue.rows == [1])
        #expect(propagator.work == 5)
        #expect(Self.activityIsCurrent(propagator))
        // min 0, max 2·3 + 3·2 = 12 in row 0; max 3 + 10 = 13 in row 1.
        #expect(propagator.activity.maxActivity(0) == 12)
        #expect(propagator.activity.maxActivity(1) == 13)
        // Again: nothing more to find, nothing queued, and only the row's length counted:
        // 5 + 2 = 7. No column changed, so no column is counted.
        propagator.tighten(row: 0)
        #expect(propagator.upper == [3, 2, 10])
        #expect(propagator.queue.rows == [1])
        #expect(propagator.work == 7)
        // Rows that change nothing queue nothing and count their own lengths, 2 and 1:
        // x + z ≤ 20 gives x ≤ 20 and z ≤ 20, z ≤ 15 gives nothing below 10.
        propagator.tighten(row: 1)
        propagator.tighten(row: 2)
        #expect(propagator.upper == [3, 2, 10])
        #expect(propagator.queue.rows == [1])
        #expect(propagator.work == 7 + 2 + 1)

        // With every row still queued the neighbour keeps its place: nothing is queued twice.
        var fresh = LinearPropagator(lp)
        fresh.tighten(row: 0)
        #expect(fresh.upper == [3, 2, 10])
        #expect(fresh.queue.rows == [0, 1, 2])

        // A later entry sees what an earlier one changed. 3u + 2v = 10 over integers in
        // [0, 10], and a second row holding v.
        //   entry u: u ≤ floor(10/3) = 3; from below (10 − 2·10)/3 < 0, nothing.
        //   entry v: v ≤ 10/2 = 5; v ≥ ceil((10 − 3·3)/2) = ceil(0.5) = 1, with u ≤ 3 as just
        //            set (with the old u ≤ 10 it would be (10 − 30)/2 < 0, nothing).
        // Row 1 is queued for v. Then row 0 is queued for itself, behind it: 3 was rounded
        // down from 10/3 and 1 was rounded up from 0.5. Work: 2 for the row, 1 for column u
        // and 2 for column v (rows 0 and 1), counted once though both its sides moved: 5.
        // A second call finds more, because the bounds were rounded: u ≤ floor((10 − 2·1)/3)
        // = 2, then v ≥ ceil((10 − 3·2)/2) = 2: again 2 + 1 + 2, which makes 10. A third
        // finds nothing and counts the row alone, 12: u in [0, 2], v in [2, 5] (the integer
        // points of the row are (0, 5) and (2, 2)). The queue is not emptied in between, so
        // both rows keep their places.
        let equation = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 2,
                [(row: 0, col: 0, value: 3), (row: 0, col: 1, value: 2), (row: 1, col: 1, value: 1)]),
            c: [0, 0], xl: [0, 0], xu: [10, 10], rl: [10, -inf], ru: [10, 100], integerColumns: [0, 1])
        var chained = Self.drained(equation)
        chained.tighten(row: 0)
        #expect(chained.lower == [0, 1])
        #expect(chained.upper == [3, 5])
        #expect(chained.queue.rows == [1, 0])
        #expect(chained.work == 5)
        #expect(Self.activityIsCurrent(chained))
        chained.tighten(row: 0)
        #expect(chained.lower == [0, 2])
        #expect(chained.upper == [2, 5])
        #expect(chained.work == 10)
        chained.tighten(row: 0)
        #expect(chained.lower == [0, 2])
        #expect(chained.upper == [2, 5])
        #expect(chained.queue.rows == [1, 0])
        #expect(chained.work == 12)
        #expect(Self.activityIsCurrent(chained))

        // Continuous columns, a negative coefficient, a row of one entry and an empty row.
        //   row 0: x − y ≤ 2 with x in [0, 10], y in [0, 3]: x ≤ 2 + 3 = 5 (an improvement of 5
        //          on a range of 10); y ≥ 0 − 2 is no better than 0.
        //   row 1: 2 ≤ 4w ≤ 10 with w in [0, 10]: 0.5 ≤ w ≤ 2.5.
        //   row 2: no entries.
        //   row 3: x + w ≤ 100, to be queued by both.
        // Work: row 2 nothing; row 1 its 1 entry and the 2 of column w (rows 1 and 3), once
        // for both sides: 3; row 0 its 2 entries and the 2 of column x (rows 0 and 3): 7.
        let mixed = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 4, cols: 3,
                [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: -1), (row: 1, col: 2, value: 4),
                 (row: 3, col: 0, value: 1), (row: 3, col: 2, value: 1)]),
            c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 3, 10], rl: [-inf, 2, -inf, -inf], ru: [2, 10, 0, 100])
        var several = Self.drained(mixed)
        several.tighten(row: 2)
        #expect(several.work == 0)
        #expect(several.queue.isEmpty)
        several.tighten(row: 1)
        #expect(several.lower == [0, 0, 0.5])
        #expect(several.upper == [10, 3, 2.5])
        #expect(several.queue.rows == [3])
        #expect(several.work == 3)
        several.tighten(row: 0)
        #expect(several.lower == [0, 0, 0.5])
        #expect(several.upper == [5, 3, 2.5])
        #expect(several.queue.rows == [3])
        #expect(several.work == 7)
        #expect(Self.activityIsCurrent(several))

        // A bound that crosses by more than rounding is set all the same: x ≥ 7 on x in [0, 5]
        // leaves lower 7 above upper 5, and the activity measures exactly that.
        let crossing = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1)]), c: [0], xl: [0],
            xu: [5], rl: [7], ru: [inf])
        var crossed = Self.drained(crossing)
        crossed.tighten(row: 0)
        #expect(crossed.lower == [7])
        #expect(crossed.upper == [5])
        #expect(Self.activityIsCurrent(crossed))
        #expect(crossed.activity.minActivity(0) == 7 && crossed.activity.maxActivity(0) == 5)

        // A column that the row holds twice, x + x ≤ 6 with x in [0, 10] (the summed row would
        // give x ≤ 3). Each entry sees the other one at its lower bound 0: x ≤ 6, valid and
        // weaker. Both entries are the column's, so no other row is queued, and the activity
        // has both moved: max 6 + 6. The row is queued for itself: a changed column that it
        // holds twice has moved what its other entry is measured against. Work: the row's 2
        // entries and the column's 2, for the first entry's change; the second changes nothing.
        let twice = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 1]), c: [0],
            xl: [0], xu: [10], rl: [-inf], ru: [6])
        var doubled = Self.drained(twice)
        #expect(doubled.activity.maxActivity(0) == 20)
        doubled.tighten(row: 0)
        #expect(doubled.lower == [0])
        #expect(doubled.upper == [6])
        #expect(doubled.queue.rows == [0])
        #expect(doubled.work == 4)
        #expect(doubled.activity.maxActivity(0) == 12)
        #expect(Self.activityIsCurrent(doubled))
        // Taken off and tightened again, it changes nothing and is not queued again.
        #expect(doubled.nextRow() == 0)
        doubled.tighten(row: 0)
        #expect(doubled.upper == [6])
        #expect(doubled.queue.isEmpty)
        #expect(doubled.work == 6)
    }

    /// A problem with the rows `rl[i] ≤ Σ rows[i][j]·x_j ≤ ru[i]`; a coefficient of 0 is not
    /// stored.
    private static func problem(
        _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
        integerColumns: [Int32] = []
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
            c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integerColumns)
    }

    @Test func aBoundThatCrossesByRoundingFixesTheColumn() {
        let inf = Double.infinity
        #expect(Tolerances.default.primalFeasibility == 1e-7)

        // x + y = 0.3 with x fixed at 0.1 and y at 0.2, and a second row over both to show
        // what is queued. In doubles 0.1 + 0.2 is 0.30000000000000004, not 0.3: the row
        // holds within 5.6e-17 and its implied bounds cross by rounding.
        //   entry x: without x the row is exactly 0.2, and 0.3 − 0.2 is exactly the double
        //            0.09999999999999998: x ≤ that, 1.4e-17 below the lower bound 0.1. It
        //            reaches past the other bound, so `accepted` takes it; the crossing is
        //            far below 1e-7·max(1, 0.1), so it is set to the lower bound 0.1, where
        //            the upper bound was already: no change. From below the same value is
        //            no better than 0.1.
        //   entry y: 0.3 − 0.1 is exactly 0.19999999999999998, 2.8e-17 below 0.2: the same.
        // Nothing changes, nothing is queued, and only the row's 2 entries are counted.
        let sum = Self.problem([[1, 1], [1, 1]], rl: [0.3, -inf], ru: [0.3, 100], xl: [0.1, 0.2], xu: [0.1, 0.2])
        #expect(0.3 - 0.2 == 0.09999999999999998 && 0.3 - 0.1 == 0.19999999999999998)
        var fixed = Self.drained(sum)
        #expect(fixed.impliedBounds(row: 0, entry: sum.aT.range(ofColumn: 0).lowerBound).upper == 0.09999999999999998)
        fixed.tighten(row: 0)
        #expect(fixed.lower == [0.1, 0.2])
        #expect(fixed.upper == [0.1, 0.2])
        #expect(fixed.queue.isEmpty)
        #expect(fixed.work == 2)

        // x ≤ −1e-12 with x continuous in [0, 1], and a second row holding x. The implied
        // upper bound −1e-12 passes the lower bound 0 by 1e-12, which is no more than
        // 1e-7·max(1, 0): x is fixed at 0. That is a change: row 1 is queued, and the work is
        // the row's 1 entry and the column's 2.
        let barely = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [-1e-12, 100], xl: [0], xu: [1])
        var pinned = Self.drained(barely)
        pinned.tighten(row: 0)
        #expect(pinned.lower == [0])
        #expect(pinned.upper == [0])
        #expect(pinned.queue.rows == [1])
        #expect(pinned.work == 3)
        #expect(Self.activityIsCurrent(pinned))
        // Again: the implied −1e-12 improves on 0 and passes it, is set to the other bound 0,
        // and that is where the upper bound is. No change.
        #expect(pinned.nextRow() == 1)
        pinned.tighten(row: 0)
        #expect(pinned.lower == [0] && pinned.upper == [0])
        #expect(pinned.queue.isEmpty)
        #expect(pinned.work == 4)

        // With x ≤ −1e-3 the crossing is 1e-3: more than 1e-7 in the column's units, and in
        // the row's (the coefficient is 1). It is set as it is, and the column is empty.
        let clearly = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [-1e-3, 100], xl: [0], xu: [1])
        var emptied = Self.drained(clearly)
        emptied.tighten(row: 0)
        #expect(emptied.lower == [0])
        #expect(emptied.upper == [-1e-3])
        #expect(emptied.queue.rows == [1])
        #expect(Self.activityIsCurrent(emptied))

        // The mirror image on the lower side: x ≥ 1 + 1e-12 on x in [0, 1] fixes x at 1, and
        // x ≥ 1.001 empties the column.
        let barelyAbove = Self.problem([[1]], rl: [1 + 1e-12], ru: [inf], xl: [0], xu: [1])
        var pinnedAbove = Self.drained(barelyAbove)
        pinnedAbove.tighten(row: 0)
        #expect(pinnedAbove.lower == [1] && pinnedAbove.upper == [1])
        let clearlyAbove = Self.problem([[1]], rl: [1.001], ru: [inf], xl: [0], xu: [1])
        var emptiedAbove = Self.drained(clearlyAbove)
        emptiedAbove.tighten(row: 0)
        #expect(emptiedAbove.lower == [1.001] && emptiedAbove.upper == [1])

        // The other bound is the one that stands at that moment. 5 ≤ x ≤ 5 − 1e-12 (a row
        // whose own sides cross by 1e-12) with x in [0, 10]. The lower side is offered first:
        // x ≥ 5, an improvement of 5 on a range of 10, taken; it does not pass the upper
        // bound 10. Then x ≤ 4.999999999999, which reaches past the lower bound as it now is,
        // by 1e-12: set to 5. Against the lower bound the entry started with, 0, it would
        // not be a crossing at all and the column would be left empty at [5, 4.999999999999].
        // One change of the column: its 2 entries are counted once, with the row's 1.
        let narrow = Self.problem([[1], [1]], rl: [5, -inf], ru: [5 - 1e-12, 100], xl: [0], xu: [10])
        #expect(narrow.ru[0] == 4.999999999999)
        var both = Self.drained(narrow)
        both.tighten(row: 0)
        #expect(both.lower == [5])
        #expect(both.upper == [5])
        #expect(both.queue.rows == [1])
        #expect(both.work == 3)
        #expect(Self.activityIsCurrent(both))

        // A small coefficient: the column's units are not the row's.
        // 2⁻¹⁷·x + y = 1000000.3000022889 with x fixed at 0.3 and y at 1000000.3. The
        // right-hand side is the double nearest to 2⁻¹⁷·0.3 + 1000000.3; the doubles there
        // are 1.2e-10 apart and it lies 2.3e-11 above the exact sum, so the row holds within
        // 2.3e-11. The sums of this row are exact (2⁻¹⁷·0.3 is a double), so without x the
        // row is exactly 1000000.3, and x ≥ (1000000.3000022889 − 1000000.3)/2⁻¹⁷ =
        // 0.3000030517578125: a crossing of 3.1e-6 in the units of x, more than
        // 1e-7·max(1, 0.3), but only 2⁻¹⁷·3.1e-6 = 2.3e-11 in the units of the row, far below
        // 1e-7. It is set to the upper bound 0.3, where the lower bound was: no change. From
        // above, x ≤ the same value, no better than 0.3. Entry y: without y the row is
        // exactly 2⁻¹⁷·0.3, and y is bound to [1000000.3, one double above it]: nothing to
        // take. Nothing changes, nothing is queued, and the work is the row's 2 entries.
        let scaled = Self.problem(
            [[0x1p-17, 1], [1, 1]], rl: [1000000.3000022889, -inf], ru: [1000000.3000022889, 1e9],
            xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        var small = Self.drained(scaled)
        let impliedForX = small.impliedBounds(row: 0, entry: scaled.aT.range(ofColumn: 0).lowerBound)
        #expect(impliedForX.lower == 0.3000030517578125)
        #expect(impliedForX.lower - 0.3 > 1e-7 && 0x1p-17 * (impliedForX.lower - 0.3) < 1e-7)
        small.tighten(row: 0)
        #expect(small.lower == [0.3, 1000000.3])
        #expect(small.upper == [0.3, 1000000.3])
        #expect(small.queue.isEmpty)
        #expect(small.work == 2)
        // The specification's example, 1e-5·x + y = 1000000.3000030001 with the same fixed
        // columns (the right-hand side is the double nearest to 1e-5·0.3 + 1000000.3). In
        // exact arithmetic it implies x ≥ 0.300002284348011, a crossing of 2.3e-6 in the
        // units of x and of 2.3e-11 in the row's. Here the sums are not exact: 1e-5·0.3 has
        // a remainder that the sum with 1000000.3 cannot hold, the residual is taken one
        // double outward, 1.2e-10, and that is 1.2e-5 in the units of x. The bounds found,
        // 0.2999906… ≤ x ≤ 0.3000139…, do not cross at all. Nothing changes either way.
        let decimal = Self.problem(
            [[1e-5, 1], [1, 1]], rl: [1000000.3000030001, -inf], ru: [1000000.3000030001, 1e9],
            xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        var lossy = Self.drained(decimal)
        let outward = lossy.impliedBounds(row: 0, entry: decimal.aT.range(ofColumn: 0).lowerBound)
        #expect(outward.lower > 0.29999 && outward.lower < 0.3)
        #expect(outward.upper > 0.3 && outward.upper < 0.30002)
        lossy.tighten(row: 0)
        #expect(lossy.lower == [0.3, 1000000.3])
        #expect(lossy.upper == [0.3, 1000000.3])
        #expect(lossy.queue.isEmpty)
        #expect(lossy.work == 2)
        // With a coefficient of 1 the same crossing counts in full: x + y = 1000000.6000023
        // (0.3 + 1000000.3 + 2.3e-6) with the same fixed columns gives x ≥ 0.3000023, and the
        // column is left empty for the propagation to report.
        let unscaled = Self.problem(
            [[1, 1]], rl: [1000000.6000023], ru: [1000000.6000023], xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        var large = Self.drained(unscaled)
        large.tighten(row: 0)
        #expect(large.lower[0] > 0.3000022 && large.lower[0] < 0.3000024)
        #expect(large.upper[0] == 0.3)

        // The clamp never passes the bound it replaces: a column that is crossed already
        // keeps its bound when a new one passes the other bound by rounding.
        //
        // Lower 1e9 and upper 1e9 − 1 with the row x ≤ 1e9 − 2. Those bounds pass each other
        // by 1, no more than 1e-7·1e9 = 100, so the initializer (PRP-01.6) makes the column
        // fixed at 1e9: it does not start crossed. The implied upper bound 1e9 − 2 passes the
        // lower bound by 2, no more than 100, and is set to it, which is where the upper
        // bound is: no change, nothing queued, the row's 1 entry counted.
        let crossedAlready = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [1e9 - 2, 1e12], xl: [1e9], xu: [1e9 - 1])
        var kept = Self.drained(crossedAlready)
        #expect(kept.lower == [1e9] && kept.upper == [1e9])
        kept.tighten(row: 0)
        #expect(kept.lower == [1e9])
        #expect(kept.upper == [1e9])
        #expect(kept.queue.isEmpty)
        #expect(kept.work == 1)
        // The mirror image: lower 1e9 + 1 above upper 1e9 starts fixed at 1e9 + 1, and
        // x ≥ 1e9 + 2 changes nothing.
        let crossedBelow = Self.problem([[1], [1]], rl: [1e9 + 2, -inf], ru: [inf, 1e12], xl: [1e9 + 1], xu: [1e9])
        var keptBelow = Self.drained(crossedBelow)
        keptBelow.tighten(row: 0)
        #expect(keptBelow.lower == [1e9 + 1])
        #expect(keptBelow.upper == [1e9 + 1])
        #expect(keptBelow.queue.isEmpty)
        // A column that does start crossed: lower 2³⁰ and upper 2³⁰ − 256 pass each other by
        // 256, more than 1e-7·2³⁰ = 107.4, and are kept. The row 2⁻⁴⁰·x ≤ 2⁻⁴⁰·(2³⁰ − 512)
        // implies x ≤ 2³⁰ − 512 exactly (powers of two), an improvement of 256 on the old
        // upper bound (more than 1e-3·max(1, range), the range being negative), so it is
        // taken. It passes the lower bound by 512: more than 107.4 in the column's units, but
        // 2⁻⁴⁰·512 = 4.7e-10 in the row's, no more than 1e-7. A crossing by rounding, so it
        // would be set to the lower bound 2³⁰, above the upper bound it replaces. It stays at
        // 2³⁰ − 256: no change, nothing queued, the row's 1 entry counted.
        let big = 0x1p30
        let slight = 0x1p-40
        let crossedWide = Self.problem(
            [[slight], [1]], rl: [-inf, -inf], ru: [slight * (big - 512), 1e12], xl: [big], xu: [big - 256])
        var keptWide = Self.drained(crossedWide)
        #expect(keptWide.lower == [big] && keptWide.upper == [big - 256])
        keptWide.tighten(row: 0)
        #expect(keptWide.lower == [big])
        #expect(keptWide.upper == [big - 256])
        #expect(keptWide.queue.isEmpty)
        #expect(keptWide.work == 1)
        // The mirror image: lower 2³⁰ + 256 above upper 2³⁰, and 2⁻⁴⁰·x ≥ 2⁻⁴⁰·(2³⁰ + 768).
        let crossedWideBelow = Self.problem(
            [[slight], [1]], rl: [slight * (big + 768), -inf], ru: [inf, 1e12], xl: [big + 256], xu: [big])
        var keptWideBelow = Self.drained(crossedWideBelow)
        keptWideBelow.tighten(row: 0)
        #expect(keptWideBelow.lower == [big + 256])
        #expect(keptWideBelow.upper == [big])
        #expect(keptWideBelow.queue.isEmpty)
        #expect(keptWideBelow.work == 1)
        // An integer column that starts crossed, [5, 3] (the initializer leaves integer
        // bounds that cross as they are), and 2⁻⁴⁰·x ≤ 2⁻³⁹: x ≤ 2 improves on 3 by a unit and
        // passes the lower bound 5 by 3, which is 2.7e-12 in the row's units. Judged before
        // rounding it is a crossing by rounding, and the upper bound stays 3, not 5.
        var keptWhole = Self.drained(
            Self.problem(
                [[slight], [1]], rl: [-inf, -inf], ru: [2 * slight, 1e12], xl: [5], xu: [3], integerColumns: [0]))
        keptWhole.tighten(row: 0)
        #expect(keptWhole.lower == [5])
        #expect(keptWhole.upper == [3])
        #expect(keptWhole.queue.isEmpty)
        #expect(keptWhole.work == 1)

        // An integer column whose rounded bound crosses is judged as it was before rounding,
        // by the same two measures as a continuous one (the cases below), and the column's
        // measure grows with the bound. x integer fixed at 2e7 and x ≤ 2e7 − 1: the bound
        // passes the lower bound by one unit, which is no more than 1e-7·2e7 = 2 in the
        // column's units, so `tighten` leaves the column fixed: no change, the row's 1
        // entry counted. It is `propagate` that says the row fails: it tests the row before
        // it tightens it, and the activity 2e7 is above 2e7 − 1 + 1e-7.
        let whole = Self.problem([[1]], rl: [-inf], ru: [2e7 - 1], xl: [2e7], xu: [2e7], integerColumns: [0])
        var wholeKept = Self.drained(whole)
        wholeKept.tighten(row: 0)
        #expect(wholeKept.lower == [2e7])
        #expect(wholeKept.upper == [2e7])
        #expect(wholeKept.work == 1)
        var wholeReported = LinearPropagator(whole)
        #expect(wholeReported.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(wholeReported.work == 0)
        // Below 1e7 one unit is more than either measure: x integer fixed at 100 and x ≤ 99
        // leaves [100, 99].
        var hundred = Self.drained(
            Self.problem([[1]], rl: [-inf], ru: [99], xl: [100], xu: [100], integerColumns: [0]))
        hundred.tighten(row: 0)
        #expect(hundred.lower == [100])
        #expect(hundred.upper == [99])

        // A rounded bound of an integer column that crosses is judged as it was before it
        // was rounded. 0.01·x ≤ 0.029999985 with x an integer in [3, 10], and a second row
        // holding x: the row implies x ≤ 2.9999985, which rounds to floor(2.9999995) = 2 and
        // would leave [3, 2]. Before rounding it passes the lower bound 3 by 1.5e-6: more
        // than 1e-7·max(1, 3) in the units of x, but 0.01·1.5e-6 = 1.5e-8 in the units of the
        // row, less than 1e-7 (x = 3 misses the row by that much, which the row's own test
        // allows). So x is fixed at 3. Work: the row's 1 entry and the column's 2. Fixed at
        // its other bound, the column was not rounded inside what the row implies, and the
        // row is not queued for itself.
        let nearly = Self.problem(
            [[0.01], [1]], rl: [-inf, -inf], ru: [0.029999985, 100], xl: [3], xu: [10], integerColumns: [0])
        var roundedAway = Self.drained(nearly)
        let impliedUpper = roundedAway.impliedBounds(row: 0, entry: nearly.aT.range(ofColumn: 0).lowerBound).upper
        #expect(impliedUpper > 2.99999849 && impliedUpper < 2.99999851)
        roundedAway.tighten(row: 0)
        #expect(roundedAway.lower == [3])
        #expect(roundedAway.upper == [3])
        #expect(roundedAway.queue.rows == [1])
        #expect(roundedAway.work == 3)
        #expect(Self.activityIsCurrent(roundedAway))
        // A continuous x is fixed at 3 by the same row, by the same measure.
        var continuousTwin = Self.drained(
            Self.problem([[0.01], [1]], rl: [-inf, -inf], ru: [0.029999985, 100], xl: [3], xu: [10]))
        continuousTwin.tighten(row: 0)
        #expect(continuousTwin.lower == [3] && continuousTwin.upper == [3])
        // Fixed already, nothing changes: the clamp lands on the bound that is there.
        var fixedAlready = Self.drained(
            Self.problem([[0.01]], rl: [-inf], ru: [0.029999985], xl: [3], xu: [3], integerColumns: [0]))
        fixedAlready.tighten(row: 0)
        #expect(fixedAlready.lower == [3] && fixedAlready.upper == [3])
        #expect(fixedAlready.work == 1)
        // 0.01·x ≤ 0.025 implies x ≤ 2.5, which passes 3 by 0.5 (0.005 in the row's units):
        // beyond both measures, and the rounded bound 2 is set. The bounds are left [3, 2].
        var clearlyBelow = Self.drained(
            Self.problem([[0.01]], rl: [-inf], ru: [0.025], xl: [3], xu: [10], integerColumns: [0]))
        clearlyBelow.tighten(row: 0)
        #expect(clearlyBelow.lower == [3])
        #expect(clearlyBelow.upper == [2])
        // The mirror image on the lower side: 0.01·x ≥ 0.070000015 with x an integer in
        // [0, 7] implies x ≥ 7.0000015, which rounds up to 8; before rounding it passes 7 by
        // 1.5e-8 in the row's units: fixed at 7. With 0.01·x ≥ 0.075 the bounds are [8, 7].
        var roundedUp = Self.drained(
            Self.problem([[0.01]], rl: [0.070000015], ru: [inf], xl: [0], xu: [7], integerColumns: [0]))
        roundedUp.tighten(row: 0)
        #expect(roundedUp.lower == [7] && roundedUp.upper == [7])
        var clearlyAbove7 = Self.drained(
            Self.problem([[0.01]], rl: [0.075], ru: [inf], xl: [0], xu: [7], integerColumns: [0]))
        clearlyAbove7.tighten(row: 0)
        #expect(clearlyAbove7.lower == [8] && clearlyAbove7.upper == [7])

        // An integer bound of zero is +0, never −0 (ceil(0 − 1e-6) is −0 in doubles): given,
        // x in [0, 5], and implied, x ≥ 0 on x in [−5, 5].
        let givenZero = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [10], xl: [0], xu: [5], integerColumns: [0]))
        #expect(givenZero.lower == [0] && givenZero.lower[0].sign == .plus)
        var impliedZero = Self.drained(
            Self.problem([[1]], rl: [0], ru: [inf], xl: [-5], xu: [5], integerColumns: [0]))
        impliedZero.tighten(row: 0)
        #expect(impliedZero.lower == [0] && impliedZero.lower[0].sign == .plus)
        #expect(impliedZero.upper == [5])
        // The upper side: x in [−5, −0.0000001] is x ≤ floor(−1e-7 + 1e-6) = 0, and +0.
        let upperZero = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [10], xl: [-5], xu: [-1e-7], integerColumns: [0]))
        #expect(upperZero.upper == [0] && upperZero.upper[0].sign == .plus)

        // A column that the row holds twice and changes through both entries is counted
        // twice. 0.5 ≤ x − x ≤ 1 with x in [0, 10], stored as the two entries +1 and −1.
        //   entry +1: without it the row is −x, in [−10, 0]: x ≥ 0.5 − 0 = 0.5, taken
        //             (x ≤ 1 + 10 is no better than 10). The column's 2 entries.
        //   entry −1: without it the row is x, in [0.5, 10]: −x ≥ 0.5 − 10, so x ≤ 9.5, taken
        //             (−x ≤ 1 − 0.5 gives x ≥ −0.5, no better). The column's 2 entries again.
        // With the row's own 2 entries that is 6. The row is queued for itself.
        let cancelling = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, -1]), c: [0],
            xl: [0], xu: [10], rl: [0.5], ru: [1])
        var twice = Self.drained(cancelling)
        twice.tighten(row: 0)
        #expect(twice.lower == [0.5])
        #expect(twice.upper == [9.5])
        #expect(twice.work == 6)
        #expect(twice.queue.rows == [0])
        // x + x ≤ 6 with x in [0, 10] changes the column through its first entry only (x ≤ 6
        // from each): 2 + 2, and the row is queued once.
        let summed = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 1]), c: [0],
            xl: [0], xu: [10], rl: [-inf], ru: [6])
        var once = Self.drained(summed)
        once.tighten(row: 0)
        #expect(once.upper == [6])
        #expect(once.work == 4)
        #expect(once.queue.rows == [0])
        #expect(once.queue.count == 1)
    }

    @Test func aRefusedSideIsOfferedAgainAfterTheOtherMoves() {
        let inf = Double.infinity

        // 0.05 ≤ x ≤ 1 with x continuous in [0, 100]. The lower side is offered first: 0.05
        // improves by 0.05, not more than 1e-3·max(1, 100) = 0.1, refused. The upper side: 1
        // improves by 99, taken, and the range is now 1. The lower side once more: 0.05 is
        // more than 1e-3·max(1, 1) = 0.001, taken. One call gives [0.05, 1]; the column
        // changed once, so the work is the row's 1 entry and the column's 2.
        let ranged = Self.problem([[1], [1]], rl: [0.05, -inf], ru: [1, 1000], xl: [0], xu: [100])
        var once = Self.drained(ranged)
        once.tighten(row: 0)
        #expect(once.lower == [0.05])
        #expect(once.upper == [1])
        #expect(once.queue.rows == [1])
        #expect(once.work == 3)
        #expect(Self.activityIsCurrent(once))
        // A second call has nothing left to do.
        #expect(once.nextRow() == 1)
        once.tighten(row: 0)
        #expect(once.lower == [0.05] && once.upper == [1])
        #expect(once.queue.isEmpty)
        #expect(once.work == 4)

        // x = 5000003 with x integer in [5000000, 5000010]. Lower side: 5000003 improves by
        // 3, not more than 1e-6·5000000 = 5 and less than the range 10: refused. Upper side:
        // 5000003 improves by 7, more than 1e-6·5000010 = 5.00001: taken, and the range is 3.
        // The lower side once more: an improvement of 3 reaches the other bound: taken. The
        // column is fixed by one call. Nothing was rounded, so the row is not queued again.
        let equation = Self.problem(
            [[1]], rl: [5_000_003], ru: [5_000_003], xl: [5_000_000], xu: [5_000_010], integerColumns: [0])
        var fixed = Self.drained(equation)
        fixed.tighten(row: 0)
        #expect(fixed.lower == [5_000_003])
        #expect(fixed.upper == [5_000_003])
        #expect(fixed.queue.isEmpty)
        #expect(fixed.work == 2)

        // Only a side that the other one's move could help is offered again, and only with
        // what the row implies: 0.05 ≤ x with no upper side leaves [0, 100] as it is.
        let oneSided = Self.problem([[1]], rl: [0.05], ru: [inf], xl: [0], xu: [100])
        var untouched = Self.drained(oneSided)
        untouched.tighten(row: 0)
        #expect(untouched.lower == [0] && untouched.upper == [100])
        #expect(untouched.work == 1)
    }

    @Test func anIntegerRoundingQueuesTheRowAgain() {
        let inf = Double.infinity

        // 3u + 2v = 10 with u and v integers in [0, 5]; the integer points of the row are
        // (0, 5) and (2, 2).
        //   call 1, entry u: without u the row is in [0, 10]: u ≤ 10/3, rounded down to 3
        //                    (strictly inside 3.33: the row is to be queued again); u ≥ 0.
        //           entry v: without v the row is in [0, 9]: v ≥ (10 − 9)/2 = 0.5, rounded
        //                    up to 1 (strictly inside again); v ≤ 10/2 = 5, no change.
        //   call 2, entry u: without u the row is in [2, 10]: u ≤ 8/3, rounded down to 2
        //                    (strictly inside 2.67: queued again).
        //           entry v: without v the row is in [0, 6]: v ≥ (10 − 6)/2 = 2, the implied
        //                    value itself.
        //   call 3, entry u: without u the row is in [4, 10]: u ≤ 6/3 = 2, no change.
        //           entry v: v ≥ 2 and v ≤ 5, no change. Nothing rounded: not queued.
        let equation = Self.problem([[3, 2]], rl: [10], ru: [10], xl: [0, 0], xu: [5, 5], integerColumns: [0, 1])
        var propagator = Self.drained(equation)
        propagator.tighten(row: 0)
        #expect(propagator.lower == [0, 1])
        #expect(propagator.upper == [3, 5])
        #expect(propagator.queue.rows == [0])
        #expect(propagator.nextRow() == 0)
        propagator.tighten(row: 0)
        #expect(propagator.lower == [0, 2])
        #expect(propagator.upper == [2, 5])
        #expect(propagator.queue.rows == [0])
        #expect(propagator.nextRow() == 0)
        propagator.tighten(row: 0)
        #expect(propagator.lower == [0, 2])
        #expect(propagator.upper == [2, 5])
        #expect(propagator.queue.isEmpty)
        // Work: 2 + 1 + 1 for each of the first two calls (the row, and each column once),
        // 2 for the third.
        #expect(propagator.work == 4 + 4 + 2)
        #expect(Self.activityIsCurrent(propagator))

        // A row that is on the queue keeps its place when it queues itself.
        var fresh = LinearPropagator(equation)
        fresh.tighten(row: 0)
        #expect(fresh.queue.rows == [0])

        // An integer bound that is the implied value itself does not queue the row:
        // 2x + 3y ≤ 6 over integers in [0, 10] gives x ≤ 6/2 = 3 and y ≤ 6/3 = 2.
        let exact = Self.problem([[2, 3]], rl: [-inf], ru: [6], xl: [0, 0], xu: [10, 10], integerColumns: [0, 1])
        var unrounded = Self.drained(exact)
        unrounded.tighten(row: 0)
        #expect(unrounded.upper == [3, 2])
        #expect(unrounded.queue.isEmpty)
        // Nor does a bound rounded outward, to the integer it is within the tolerance of:
        // x ≤ 2.9999999 is x ≤ 3, which is not inside the implied value.
        let outward = Self.problem([[1]], rl: [-inf], ru: [2.9999999], xl: [0], xu: [10], integerColumns: [0])
        var lenient = Self.drained(outward)
        lenient.tighten(row: 0)
        #expect(lenient.upper == [3])
        #expect(lenient.queue.isEmpty)
        // A continuous column is not rounded and never queues the row for itself:
        // 3u + 2v = 10 over reals in [0, 5] gives u ≤ 10/3 and nothing else (v ≥ 0 from
        // 10 − 3·(10/3) rounded outward is no better than 0).
        let real = Self.problem([[3, 2]], rl: [10], ru: [10], xl: [0, 0], xu: [5, 5])
        var continuous = Self.drained(real)
        continuous.tighten(row: 0)
        #expect(continuous.upper[0] > 3.33 && continuous.upper[0] < 3.34)
        #expect(continuous.lower == [0, 0])
        #expect(continuous.queue.isEmpty)
    }

    /// Whether tightening any row once more changes no bound and queues nothing: what
    /// `.consistent` promises.
    private static func isAtAFixedPoint(_ propagator: LinearPropagator) -> Bool {
        var again = propagator
        for row in 0..<propagator.lp.m {
            again.tighten(row: row)
            if again.lower != propagator.lower || again.upper != propagator.upper || !again.queue.isEmpty {
                return false
            }
        }
        return true
    }

    @Test func propagationReachesAFixedPoint() {
        let inf = Double.infinity

        // A chain of three rows over continuous a, b, c in [0, 100], written so that what is
        // found travels against the order of the queue:
        //   row 0: a − b ≥ 0   (b ≤ a)
        //   row 1: b − c ≥ 0   (c ≤ b)
        //   row 2: a ≤ 5
        // Column a is in rows 0 and 2, column b in rows 0 and 1, column c in row 1.
        //   row 0: b ≤ 100, nothing.                                   work 2
        //   row 1: c ≤ 100, nothing.                                   work 4
        //   row 2: a ≤ 5, taken; row 0 queued.                         work 4 + 1 + 2 = 7
        //   row 0: b ≤ 5 (0 ≤ a − b with a ≤ 5), taken; row 1 queued.  work 7 + 2 + 2 = 11
        //   row 1: c ≤ 5, taken; c is in no other row.                 work 11 + 2 + 1 = 14
        let chain = Self.problem(
            [[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl: [0, 0, -inf], ru: [inf, inf, 5], xl: [0, 0, 0],
            xu: [100, 100, 100])
        var propagator = LinearPropagator(chain)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == [0, 0, 0])
        #expect(propagator.upper == [5, 5, 5])
        #expect(propagator.queue.isEmpty)
        #expect(propagator.work == 14)
        #expect(Self.activityIsCurrent(propagator))
        #expect(Self.isAtAFixedPoint(propagator))
        // Nothing queued: another call has nothing to do.
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.work == 14)

        // With a work limit of 1 the first row (2 entries) passes it, and two rows are still
        // queued: `.limit`, with nothing found yet.
        var limited = LinearPropagator(chain)
        #expect(limited.propagate(workLimit: 1) == .limit)
        #expect(limited.upper == [100, 100, 100])
        #expect(limited.queue.rows == [1, 2])
        #expect(limited.work == 2)
        // A second call ends where one unlimited call ends: the same bounds, the same work.
        #expect(limited.propagate(workLimit: .max) == .consistent)
        #expect(limited.lower == propagator.lower)
        #expect(limited.upper == propagator.upper)
        #expect(limited.queue.isEmpty)
        #expect(limited.work == 14)
        // Called with the limit again and again, every call examines one row: rows 0, 1, 2
        // and 0 again end with a row still queued, and row 1 empties the queue.
        var stepped = LinearPropagator(chain)
        var limits = 0
        while stepped.propagate(workLimit: 1) == .limit { limits += 1 }
        #expect(limits == 4)
        #expect(stepped.upper == [5, 5, 5])
        #expect(stepped.work == 14)
        // A limit of 0 lets one row through as well; a negative one lets none.
        var none = LinearPropagator(chain)
        #expect(none.propagate(workLimit: -1) == .limit)
        #expect(none.work == 0 && none.queue.rows == [0, 1, 2])
        #expect(none.propagate(workLimit: 0) == .limit)
        #expect(none.work == 2 && none.queue.rows == [1, 2])
        // With an empty queue there is nothing to limit.
        var drained = Self.drained(chain)
        #expect(drained.propagate(workLimit: -1) == .consistent)

        // 0.05 ≤ x ≤ 1 with x continuous in [0, 100]: one call of `tighten` gives [0.05, 1]
        // (the lower side is offered again after the upper one moved), so the queue is empty
        // after the one row and nothing is left for a second look. Work: 1 + 1.
        let ranged = Self.problem([[1]], rl: [0.05], ru: [1], xl: [0], xu: [100])
        var narrowed = LinearPropagator(ranged)
        #expect(narrowed.propagate(workLimit: .max) == .consistent)
        #expect(narrowed.lower == [0.05])
        #expect(narrowed.upper == [1])
        #expect(narrowed.work == 2)
        #expect(Self.isAtAFixedPoint(narrowed))

        // 3u + 2v = 10 and u + v ≤ 100 with u and v integers in [0, 5]; each column is in
        // both rows.
        //   row 0: u ≤ 3 and v ≥ 1, both rounded: row 0 queued again, behind row 1.  2 + 2 + 2
        //   row 1: nothing.                                                          2
        //   row 0: u ≤ 2 (rounded) and v ≥ 2: queued again behind row 1.             2 + 2 + 2
        //   row 1: nothing.                                                          2
        //   row 0: nothing, and not queued again.                                    2
        let equation = Self.problem(
            [[3, 2], [1, 1]], rl: [10, -inf], ru: [10, 100], xl: [0, 0], xu: [5, 5], integerColumns: [0, 1])
        var rounded = LinearPropagator(equation)
        #expect(rounded.propagate(workLimit: .max) == .consistent)
        #expect(rounded.lower == [0, 2])
        #expect(rounded.upper == [2, 5])
        #expect(rounded.queue.isEmpty)
        #expect(rounded.work == 18)
        #expect(Self.activityIsCurrent(rounded))
        #expect(Self.isAtAFixedPoint(rounded))

        // A problem without rows is consistent at once.
        var rowless = LinearPropagator(
            CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [0], xu: [1], rl: [], ru: []))
        #expect(rowless.propagate(workLimit: 0) == .consistent)
    }

    @Test func anInfeasibleRowIsReported() {
        let inf = Double.infinity
        #expect(Tolerances.default.primalFeasibility == 1e-7)

        // By its minimum: x + y ≤ 1 with x and y in [1, 2] is at least 2. The row is tested
        // before it is tightened: nothing is changed, no work is done, and the row stays at
        // the front of the queue, so a second call says the same.
        let high = Self.problem([[1, 1]], rl: [-inf], ru: [1], xl: [1, 1], xu: [2, 2])
        var above = LinearPropagator(high)
        #expect(above.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(above.lower == [1, 1] && above.upper == [2, 2])
        #expect(above.work == 0)
        #expect(above.queue.rows == [0])
        #expect(above.propagate(workLimit: .max) == .infeasible(row: 0))

        // By its maximum, and in the second row: x ≤ 3 is fine, x + y ≥ 5 with x and y in
        // [0, 2] is at most 4. Row 0 was tightened (1 entry, nothing found) before row 1
        // was tested.
        let low = Self.problem([[1, 0], [1, 1]], rl: [-inf, 5], ru: [3, inf], xl: [0, 0], xu: [2, 2])
        var below = LinearPropagator(low)
        #expect(below.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(below.work == 1)
        #expect(below.queue.rows == [1])

        // Within the tolerance a row is not infeasible. x ≤ 1 with x in [1 + 5e-8, 2]: the
        // minimum is 5e-8 above the side, less than 1e-7. The row is then tightened: x ≤ 1
        // passes the lower bound by 5e-8, a crossing by rounding, and x is fixed at its
        // lower bound.
        let barely = Self.problem([[1]], rl: [-inf], ru: [1], xl: [1 + 5e-8], xu: [2])
        var tolerated = LinearPropagator(barely)
        #expect(tolerated.propagate(workLimit: .max) == .consistent)
        #expect(tolerated.lower == [1 + 5e-8] && tolerated.upper == [1 + 5e-8])
        // 2e-7 above the side is more than the tolerance.
        let clearly = Self.problem([[1]], rl: [-inf], ru: [1], xl: [1 + 2e-7], xu: [2])
        var refused = LinearPropagator(clearly)
        #expect(refused.propagate(workLimit: .max) == .infeasible(row: 0))
        // The same from below: x ≥ 1 with x in [0, 1 − 5e-8], and with x in [0, 1 − 2e-7].
        var toleratedBelow = LinearPropagator(Self.problem([[1]], rl: [1], ru: [inf], xl: [0], xu: [1 - 5e-8]))
        #expect(toleratedBelow.propagate(workLimit: .max) == .consistent)
        #expect(toleratedBelow.lower == [1 - 5e-8] && toleratedBelow.upper == [1 - 5e-8])
        var refusedBelow = LinearPropagator(Self.problem([[1]], rl: [1], ru: [inf], xl: [0], xu: [1 - 2e-7]))
        #expect(refusedBelow.propagate(workLimit: .max) == .infeasible(row: 0))
        // The tolerance is the propagator's: with 1e-3, x in [1.0005, 2] passes x ≤ 1 and is
        // fixed; with the default it does not.
        var loose = Tolerances()
        loose.primalFeasibility = 1e-3
        let half = Self.problem([[1]], rl: [-inf], ru: [1], xl: [1.0005], xu: [2])
        var lenient = LinearPropagator(half, tolerances: loose)
        #expect(lenient.propagate(workLimit: .max) == .consistent)
        #expect(lenient.upper == [1.0005])
        var strict = LinearPropagator(half)
        #expect(strict.propagate(workLimit: .max) == .infeasible(row: 0))

        // A side that is infinite the wrong way. x ≤ −∞ with x in (−∞, 5]: the minimum
        // activity is −∞ too ("unknown"), and the activity test cannot see the row. It is
        // asked before the queue: row 1 is reported though row 0 is first in the queue, and
        // nothing was examined.
        let never = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [10, -inf], xl: [-inf], xu: [5])
        var wrongWay = LinearPropagator(never)
        #expect(wrongWay.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(wrongWay.work == 0 && wrongWay.queue.rows == [0, 1])
        // The lower side: +∞ ≤ x with x in [0, +∞).
        var wrongWayBelow = LinearPropagator(Self.problem([[1]], rl: [inf], ru: [inf], xl: [0], xu: [inf]))
        #expect(wrongWayBelow.propagate(workLimit: .max) == .infeasible(row: 0))
        // Asked even when no row is queued, and before the work limit.
        var wrongWayDrained = Self.drained(never)
        #expect(wrongWayDrained.propagate(workLimit: -1) == .infeasible(row: 1))

        // A NaN row side is no side, and a side that is infinite the right way is none:
        // NaN ≤ x ≤ NaN and −∞ ≤ x ≤ +∞ with x in [0, 1] change nothing.
        let sideless = Self.problem([[1], [1]], rl: [.nan, -inf], ru: [.nan, inf], xl: [0], xu: [1])
        var free = LinearPropagator(sideless)
        #expect(free.propagate(workLimit: .max) == .consistent)
        #expect(free.lower == [0] && free.upper == [1])
        // A NaN side on one side leaves the other one standing: NaN ≤ x ≤ −1 with x in [0, 1]
        // is at least 0.
        var oneSided = LinearPropagator(Self.problem([[1]], rl: [.nan], ru: [-1], xl: [0], xu: [1]))
        #expect(oneSided.propagate(workLimit: .max) == .infeasible(row: 0))

        // Bounds that cross before the propagation starts. x integer in [3.2, 3.8] starts as
        // [4, 3]; the row x ≤ 10 is satisfied by its activity (4 ≤ 10), so only the column
        // shows it. Reported before the queue, with the first row of the column.
        let between = Self.problem([[0, 1], [1, 1]], rl: [-inf, -inf], ru: [10, 10], xl: [0, 0], xu: [1, 1])
        var noInteger = LinearPropagator(
            CompiledLP(
                a: between.a, c: [0, 0], xl: [3.2, 0], xu: [3.8, 1], rl: between.rl, ru: between.ru,
                integerColumns: [0]))
        #expect(noInteger.lower[0] == 4 && noInteger.upper[0] == 3)
        #expect(noInteger.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(noInteger.work == 0)
        // A column that enters no row has no row to name.
        var rowlessColumn = LinearPropagator(
            Self.problem([[0, 1]], rl: [-inf], ru: [10], xl: [3.2, 0], xu: [3.8, 1], integerColumns: [0]))
        #expect(rowlessColumn.propagate(workLimit: .max) == .infeasible(row: nil))
        // Finite bounds that cross, on a continuous column: x in [2, 1].
        var crossed = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [2], xu: [1]))
        #expect(crossed.propagate(workLimit: .max) == .infeasible(row: 0))
        // A bound that is infinite the wrong way counts as crossed, though `lower > upper`
        // is false for [+∞, +∞] and for [−∞, −∞].
        var allAbove = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [inf], xl: [inf], xu: [inf]))
        #expect(allAbove.propagate(workLimit: .max) == .infeasible(row: 0))
        var allBelow = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [inf], xl: [-inf], xu: [-inf]))
        #expect(allBelow.propagate(workLimit: .max) == .infeasible(row: 0))
        // A NaN bound is not a crossing.
        var unknown = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [inf], xl: [.nan], xu: [1]))
        #expect(unknown.propagate(workLimit: .max) == .consistent)

        // Bounds that the tightening of a row crosses. 2x = 1 with x integer in [0, 1]: the
        // activity range [0, 2] holds 1, so the row passes its test. Tightened, it gives
        // x ≥ ceil(0.5) = 1 and then x ≤ floor(0.5) = 0: no integer is left, and the row
        // that crossed the bounds is reported. Work: its 1 entry and the column's 1.
        let odd = Self.problem([[0, 0], [2, 0]], rl: [-inf, 1], ru: [inf, 1], xl: [0, 0], xu: [1, 1], integerColumns: [0])
        var parity = LinearPropagator(odd)
        #expect(parity.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(parity.lower[0] == 1 && parity.upper[0] == 0)
        #expect(parity.work == 2)
        // The column stays crossed, so a later call says so again, before the queue.
        #expect(parity.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(parity.work == 2)
    }

    @Test func aCrossingMadeByTighteningIsReported() {
        let inf = Double.infinity

        // x + y ≤ 10 and 2x = 1 with x and y integers in [0, 1]. Column x is in both rows.
        //   row 0: passes its test, tightens nothing.                       work 2
        //   row 1: activity [0, 2] holds 1, so it passes its test. Tightened: x ≥ ceil(0.5)
        //          = 1, then x ≤ floor(0.5) = 0, which passes the lower bound by 0.5 before
        //          rounding (1 in the row's units): set, and x is in [1, 0].
        //          Work: the row's 1 entry and the column's 2.             work 5
        //          Row 0 is queued for x, row 1 for itself (the bounds were rounded).
        // The check after the tightening reports row 1, the row that crossed the column.
        let odd = Self.problem(
            [[1, 1], [2, 0]], rl: [-inf, 1], ru: [10, 1], xl: [0, 0], xu: [1, 1], integerColumns: [0, 1])
        var parity = LinearPropagator(odd)
        #expect(parity.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(parity.lower == [1, 0])
        #expect(parity.upper == [0, 1])
        #expect(parity.work == 5)
        #expect(parity.queue.rows == [0, 1])
        // A second call names the same row, not the first row of the crossed column (row 0,
        // which every point satisfies), and does nothing.
        #expect(parity.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(parity.work == 5)
        #expect(parity.queue.rows == [0, 1])
        // Without the check after the tightening, or with a count of crossed columns that
        // the tightening does not keep, row 0 would be tightened next (work 7) and row 1
        // would fail its own test, staying alone on the queue.
    }

    @Test func aRowWhoseSidesContradictIsReported() {
        let inf = Double.infinity
        #expect(Tolerances.default.primalFeasibility == 1e-7)

        // Rows whose own sides leave nothing between them, by more than the tolerance. The
        // activity test cannot see it while the columns have room: the range of the row
        // holds values above the lower side and values below the upper side. Each is
        // reported before the queue, with no bound changed and no work done.
        //   1e7 + 0.5 ≤ x ≤ 1e7 + 0.4, x in [1e7, 1e7 + 1]: tightened, x ≥ 1e7 + 0.5 would be
        //       taken and x ≤ 1e7 + 0.4 would pass it by 0.1, no more than 1e-7·1e7 = 1: a
        //       fixed column, and a row missed by 0.1.
        //   1 ≤ x + y ≤ 0.5, x and y in [0, 10].
        //   1 ≤ x + y ≤ 0, x and y free: both activities are infinite.
        //   0.6 ≤ x ≤ 0.4, x in [0, 1].
        let contradictions = [
            Self.problem([[1]], rl: [1e7 + 0.5], ru: [1e7 + 0.4], xl: [1e7], xu: [1e7 + 1]),
            Self.problem([[1, 1]], rl: [1], ru: [0.5], xl: [0, 0], xu: [10, 10]),
            Self.problem([[1, 1]], rl: [1], ru: [0], xl: [-inf, -inf], xu: [inf, inf]),
            Self.problem([[1]], rl: [0.6], ru: [0.4], xl: [0], xu: [1]),
        ]
        for lp in contradictions {
            var propagator = LinearPropagator(lp)
            #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
            #expect(propagator.lower == lp.xl)
            #expect(propagator.upper == lp.xu)
            #expect(propagator.work == 0)
            #expect(propagator.queue.rows == [0])
            #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
            #expect(propagator.work == 0)
        }
        // Asked of every row and reported before the queue: the lowest such row, though rows
        // 0 and 1 stand before it and row 0 would tighten x.
        let later = Self.problem(
            [[1], [1], [1], [1]], rl: [-inf, 0, 0.6, 3], ru: [0.5, 1, 0.4, 2], xl: [0], xu: [1])
        var third = LinearPropagator(later)
        #expect(third.propagate(workLimit: .max) == .infeasible(row: 2))
        #expect(third.upper == [1] && third.work == 0)
        // And with no row queued, before the work limit.
        var thirdDrained = Self.drained(later)
        #expect(thirdDrained.propagate(workLimit: -1) == .infeasible(row: 2))
        // A contradicting row is reported before a column whose bounds cross: x in [2, 1] is
        // crossed in the problem, which alone would be reported with the column's first row,
        // row 0; row 1 is 0.6 ≤ x ≤ 0.4.
        var both = LinearPropagator(Self.problem([[1], [1]], rl: [-inf, 0.6], ru: [10, 0.4], xl: [2], xu: [1]))
        #expect(both.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(both.work == 0)

        // Sides that differ by the tolerance or less are left to the rule that fixes a
        // column. 0.50000005 ≤ x ≤ 0.5 with x in [0, 1] (5e-8 apart): x ≥ 0.50000005 is taken;
        // x ≤ 0.5 passes it by 5e-8 and is set to it. x is fixed at the lower side.
        let close = Self.problem([[1]], rl: [0.50000005], ru: [0.5], xl: [0], xu: [1])
        var fixed = LinearPropagator(close)
        #expect(fixed.propagate(workLimit: .max) == .consistent)
        #expect(fixed.lower == [0.50000005])
        #expect(fixed.upper == [0.50000005])
        #expect(Self.isAtAFixedPoint(fixed))
        // The tolerance is the propagator's: with 1e-9 the same row contradicts itself.
        var tight = Tolerances()
        tight.primalFeasibility = 1e-9
        var refused = LinearPropagator(close, tolerances: tight)
        #expect(refused.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(refused.work == 0)

        // A NaN side is no side and contradicts nothing: NaN ≤ x ≤ 0.4 and 0.6 ≤ x ≤ NaN on
        // x in [0, 1] are x ≤ 0.4 and x ≥ 0.6, each alone.
        var upperOnly = LinearPropagator(Self.problem([[1]], rl: [.nan], ru: [0.4], xl: [0], xu: [1]))
        #expect(upperOnly.propagate(workLimit: .max) == .consistent)
        #expect(upperOnly.lower == [0] && upperOnly.upper == [0.4])
        var lowerOnly = LinearPropagator(Self.problem([[1]], rl: [0.6], ru: [.nan], xl: [0], xu: [1]))
        #expect(lowerOnly.propagate(workLimit: .max) == .consistent)
        #expect(lowerOnly.lower == [0.6] && lowerOnly.upper == [1])
        // An equality row and a row with the usual sides contradict nothing.
        var equal = LinearPropagator(Self.problem([[1]], rl: [0.5], ru: [0.5], xl: [0], xu: [1]))
        #expect(equal.propagate(workLimit: .max) == .consistent)
        #expect(equal.lower == [0.5] && equal.upper == [0.5])
    }

    @Test func theRowTestReadsOutwardActivities() {
        let inf = Double.infinity

        // The lossy row of `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow`:
        // 2⁻³⁸·x + c·y + z − c·w with y and w fixed at the same value, z fixed at z₀ and x an
        // integer in [0, 10]. Its true minimum is exactly z₀ (at x = 0); the stored sum is
        // one double above z₀ with a low part of 0. With the upper side at the true minimum
        // and a feasibility tolerance of 0 the row holds exactly at x = 0. The nearest
        // activity, z₀ one double up, is above the side and would call the row infeasible;
        // the outward one is not above it. The row is then tightened: without x it is at
        // least one double below z₀, x ≤ 2⁻⁵⁷/2⁻³⁸ = 2⁻¹⁹, and x is fixed at floor(2⁻¹⁹ +
        // 1e-6) = 0.
        let c = 0.6063151133477824
        let fixed = 1644299513976797.0
        let z0 = -0.05942802945410417
        let step = 0x1p-38
        var exact = Tolerances()
        exact.primalFeasibility = 0
        let lossy = Self.oneRow(
            [step, c, 1, -c], rl: -inf, ru: z0, xl: [0, fixed, z0, fixed], xu: [10, fixed, z0, fixed],
            integerColumns: [0])
        var rigorous = LinearPropagator(lossy, tolerances: exact)
        #expect(rigorous.activity.minActivity(0) == z0.nextUp)
        #expect(rigorous.activity.minActivity(0) > lossy.ru[0])
        #expect(rigorous.activity.minActivityBelow(0) <= lossy.ru[0])
        #expect(rigorous.propagate(workLimit: .max) == .consistent)
        #expect(rigorous.lower == [0, fixed, z0, fixed])
        #expect(rigorous.upper == [0, fixed, z0, fixed])
        // With the upper side at the stored sum, one double above the true minimum, the
        // same: consistent, x fixed at 0 (x ≤ 2·2⁻⁵⁷/2⁻³⁸ = 2⁻¹⁸).
        let stored = Self.oneRow(
            [step, c, 1, -c], rl: -inf, ru: z0.nextUp, xl: [0, fixed, z0, fixed], xu: [10, fixed, z0, fixed],
            integerColumns: [0])
        var atStored = LinearPropagator(stored, tolerances: exact)
        #expect(atStored.propagate(workLimit: .max) == .consistent)
        #expect(atStored.upper == [0, fixed, z0, fixed])
        // One double below the true minimum the row cannot hold, and at a tolerance of 0
        // the test is too coarse to say so: the outward minimum is one double below the
        // true one. What is given up is less than two doubles of the activity.
        let short = Self.oneRow(
            [step, c, 1, -c], rl: -inf, ru: z0.nextDown.nextDown, xl: [0, fixed, z0, fixed],
            xu: [10, fixed, z0, fixed], integerColumns: [0])
        var missed = LinearPropagator(short, tolerances: exact)
        #expect(missed.propagate(workLimit: .max) == .infeasible(row: 0))
    }

    @Test func aCreepingRowEndsAtTheLimit() {
        let inf = Double.infinity

        // 2x + 2y = −9 with x ≤ 4 and y ≥ −2 integers: no integer point (the left side is
        // even), and no finite fixed point. Each pass gives x ≤ floor(−4.5 − y) and then
        // y ≥ ceil(−4.5 − x): x goes down by one and y up by one, both rounded, so the row
        // queues itself. A pass costs 4: the row's 2 entries and each column's 1.
        //   pass 1: x ≤ floor(−2.5) = −3, y ≥ ceil(−1.5) = −1;   pass k: x ≤ −2 − k, y ≥ −2 + k.
        let creeping = Self.problem(
            [[2, 2]], rl: [-9], ru: [-9], xl: [-inf, -2], xu: [4, inf], integerColumns: [0, 1])
        // With a limit of 10,000: after 2,500 passes the work is 10,000, which does not pass
        // the limit; one more pass does. 10,004, and the row is still queued.
        var limited = LinearPropagator(creeping)
        #expect(limited.propagate(workLimit: 10_000) == .limit)
        #expect(limited.work == 10_004)
        #expect(limited.upper[0] == -2 - 2501)
        #expect(limited.lower[1] == -2 + 2501)
        #expect(limited.queue.rows == [0])
        // Without a limit the threshold of an integer column ends it: a step of one unit is
        // taken while it is more than 1e-6·abs(bound), so x stops at −1000000 (pass 999,998),
        // where 1 is no longer more than 1e-6·1000000, and y at −2 + 999,998 = 999996. That
        // is 999,998 passes of 4 and a last one that changes nothing, of 2: 3,999,994.
        // `.consistent` is not a statement about the row, which has no integer point.
        var unlimited = LinearPropagator(creeping)
        #expect(unlimited.propagate(workLimit: .max) == .consistent)
        #expect(unlimited.upper[0] == -1_000_000)
        #expect(unlimited.lower[1] == 999_996)
        #expect(unlimited.lower[0] == -inf && unlimited.upper[1] == inf)
        #expect(unlimited.work == 3_999_994)
        #expect(unlimited.queue.isEmpty)
    }

    @Test func fixingAColumnImpliesItsPartner() {
        let inf = Double.infinity

        // x + y = 1 over binaries. `fix(x, 1)`: the lower bound 1 is above 0 and is taken, the
        // upper bound 1 is the one the column has. x's one row is on the queue of a new
        // propagator already and keeps its place; the column's 1 entry is counted.
        let pair = Self.problem([[1, 1]], rl: [1], ru: [1], xl: [0, 0], xu: [1, 1], integerColumns: [0, 1])
        var fixed = LinearPropagator(pair)
        fixed.fix(column: 0, value: 1)
        #expect(fixed.lower == [1, 0])
        #expect(fixed.upper == [1, 1])
        #expect(fixed.work == 1)
        #expect(fixed.queue.rows == [0])
        #expect(Self.activityIsCurrent(fixed))
        // The row: its activity is between 1 + 0 and 1 + 1, so it passes the test. It implies
        // 1 − 1 ≤ x ≤ 1 − 0, nothing new, and 1 − 1 ≤ y ≤ 1 − 1: y ≤ 0 is taken. Work: the
        // row's 2 entries and y's 1, on top of the 1 of the fixing.
        #expect(fixed.propagate(workLimit: .max) == .consistent)
        #expect(fixed.lower == [1, 0])
        #expect(fixed.upper == [1, 0])
        #expect(fixed.work == 4)
        #expect(fixed.queue.isEmpty)
        #expect(Self.activityIsCurrent(fixed))
        // Fixing it there once more changes nothing: nothing queued, no work.
        fixed.fix(column: 0, value: 1)
        #expect(fixed.lower == [1, 0] && fixed.upper == [1, 0])
        #expect(fixed.work == 4)
        #expect(fixed.queue.isEmpty)
        // A value the column no longer has: y is in [0, 0], and `fix(y, 1)` is an
        // intersection, so the lower bound 1 is set above the upper bound 0. The column's row
        // is queued and its 1 entry counted; `propagate` reports the crossed column before
        // the queue, with the column's first row.
        fixed.fix(column: 1, value: 1)
        #expect(fixed.lower == [1, 1] && fixed.upper == [1, 0])
        #expect(fixed.work == 5)
        #expect(fixed.queue.rows == [0])
        #expect(Self.activityIsCurrent(fixed))
        #expect(fixed.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(fixed.work == 5)

        // The other way: `fix(x, 0)` gives y ≥ 1 − 0 = 1.
        var other = LinearPropagator(pair)
        other.fix(column: 0, value: 0)
        #expect(other.lower == [0, 0] && other.upper == [0, 1])
        #expect(other.propagate(workLimit: .max) == .consistent)
        #expect(other.lower == [0, 1])
        #expect(other.upper == [0, 1])
        #expect(other.work == 4)

        // The value given to an integer column is rounded inward on each side, as the
        // initializer rounds: 0.9999999 is within 1e-6 of 1 and fixes x at 1; 0.5 is
        // ceil(0.5 − 1e-6) = 1 below and floor(0.5 + 1e-6) = 0 above, no integer, [1, 0].
        var near = LinearPropagator(pair)
        near.fix(column: 0, value: 0.9999999)
        #expect(near.lower == [1, 0] && near.upper == [1, 1])
        var half = LinearPropagator(pair)
        half.fix(column: 0, value: 0.5)
        #expect(half.lower == [1, 0] && half.upper == [0, 1])
        #expect(half.propagate(workLimit: .max) == .infeasible(row: 0))
        // Bounds of an integer column are rounded the same way: [0.2, 3.7] on x in [0, 10]
        // is [1, 3], and −0.0000001 as a lower bound of a column at 0 is 0, no change at all.
        let wide = Self.problem([[1, 1]], rl: [-inf], ru: [100], xl: [0, 0], xu: [10, 10], integerColumns: [0, 1])
        var rounded = Self.drained(wide)
        rounded.setBounds(column: 0, lower: 0.2, upper: 3.7)
        #expect(rounded.lower == [1, 0] && rounded.upper == [3, 10])
        #expect(rounded.work == 1)
        #expect(rounded.queue.rows == [0])
        rounded.setBounds(column: 1, lower: -0.0000001, upper: 10.9)
        #expect(rounded.lower == [1, 0] && rounded.upper == [3, 10])
        #expect(rounded.lower[1].sign == .plus)
        #expect(rounded.work == 1)

        // Queueing and work, on an emptied queue: x + y ≤ 10, y + z ≤ 10, x + z ≤ 10 with x,
        // y, z continuous in [0, 10]. Every column is in 2 rows.
        let ring = Self.problem(
            [[1, 1, 0], [0, 1, 1], [1, 0, 1]], rl: [-inf, -inf, -inf], ru: [10, 10, 10], xl: [0, 0, 0],
            xu: [10, 10, 10])
        var set = Self.drained(ring)
        // z in [1, 4]: both bounds change, the column's 2 entries are counted once, and its
        // rows 1 and 2 are queued in the order the column stores them.
        set.setBounds(column: 2, lower: 1, upper: 4)
        #expect(set.lower == [0, 0, 1] && set.upper == [10, 10, 4])
        #expect(set.work == 2)
        #expect(set.queue.rows == [1, 2])
        // Bounds that are no tighter than the working ones change nothing: no work, nothing
        // queued. Equal bounds too.
        set.setBounds(column: 0, lower: -5, upper: 20)
        set.setBounds(column: 0, lower: 0, upper: 10)
        set.setBounds(column: 2, lower: 1, upper: 4)
        set.setBounds(column: 2, lower: 0.5, upper: 4.5)
        #expect(set.lower == [0, 0, 1] && set.upper == [10, 10, 4])
        #expect(set.work == 2)
        #expect(set.queue.rows == [1, 2])
        // One side only: x ≥ 2, with an upper bound that restricts nothing. Rows 0 and 2 hold
        // x; row 2 is on the queue and keeps its place, row 0 goes to the end.
        set.setBounds(column: 0, lower: 2, upper: 20)
        #expect(set.lower == [2, 0, 1] && set.upper == [10, 10, 4])
        #expect(set.work == 4)
        #expect(set.queue.rows == [1, 2, 0])
        // An infinite bound restricts nothing on its side: y ≤ 3.
        set.setBounds(column: 1, lower: -inf, upper: 3)
        #expect(set.lower == [2, 0, 1] && set.upper == [10, 3, 4])
        #expect(set.work == 6)
        #expect(set.queue.rows == [1, 2, 0])
        // A NaN bound is no bound: nothing changes, on either side or through `fix`.
        set.setBounds(column: 1, lower: .nan, upper: .nan)
        set.fix(column: 1, value: .nan)
        #expect(set.lower == [2, 0, 1] && set.upper == [10, 3, 4])
        #expect(set.work == 6)
        // … and the other side of the same call still counts: y ≥ 1 with a NaN upper bound.
        var oneSided = set
        oneSided.setBounds(column: 1, lower: 1, upper: .nan)
        #expect(oneSided.lower == [2, 1, 1] && oneSided.upper == [10, 3, 4])
        #expect(oneSided.work == 8)
        #expect(Self.activityIsCurrent(set))
        #expect(Self.activityIsCurrent(oneSided))
        // The propagation goes on from the bounds that were set. Row 1, y + z ≤ 10: y ≤ 9 and
        // z ≤ 10 are nothing new (2 entries). Row 2, x + z ≤ 10: x ≤ 10 − 1 = 9 is taken, an
        // improvement of 1 on a range of 8 (2 entries and x's 2; x's other row 0 is queued
        // already); z ≤ 8 is nothing new. Row 0, x + y ≤ 10: x ≤ 10 and y ≤ 8, nothing new
        // (2 entries). 6 + 2 + 4 + 2 = 14.
        #expect(set.propagate(workLimit: .max) == .consistent)
        #expect(set.lower == [2, 0, 1])
        #expect(set.upper == [9, 3, 4])
        #expect(set.work == 14)
        #expect(set.queue.isEmpty)
        #expect(Self.activityIsCurrent(set))
        // A bound that is infinite the wrong way is set, and leaves the column no value: y's
        // lower bound +∞. Reported with y's first row, row 0.
        set.setBounds(column: 1, lower: inf, upper: inf)
        #expect(set.lower == [2, inf, 1] && set.upper == [9, 3, 4])
        #expect(set.work == 16)
        #expect(set.queue.rows == [0, 1])
        #expect(set.propagate(workLimit: .max) == .infeasible(row: 0))
        // A column that is in no row: its bounds are set, nothing is queued, no work.
        var alone = LinearPropagator(Self.problem([[0, 1]], rl: [-inf], ru: [5], xl: [0, 0], xu: [1, 1]))
        alone.setBounds(column: 0, lower: 0.25, upper: 0.5)
        #expect(alone.lower == [0.25, 0] && alone.upper == [0.5, 1])
        #expect(alone.work == 0)
        alone.fix(column: 0, value: 0.75)
        #expect(alone.lower == [0.75, 0] && alone.upper == [0.5, 1])
        #expect(alone.propagate(workLimit: .max) == .infeasible(row: nil))
    }

    @Test func boundsThatCrossByRoundingAreAFixedColumn() {
        let inf = Double.infinity
        // 0.1 + 0.2 in doubles: the double next above 0.3.
        let above = 0.30000000000000004
        #expect(above == 0.1 + 0.2 && above == (0.3).nextUp)

        // A continuous column given as [0.30000000000000004, 0.3] in the problem. The bounds
        // pass each other by 5.6e-17, no more than 1e-7·max(1, 0.3): the initializer sets the
        // upper bound to the lower. The row x ≤ 10 has nothing to say (its 1 entry counted).
        let crossedByAnUlp = Self.problem([[1]], rl: [-inf], ru: [10], xl: [above], xu: [0.3])
        var fromTheProblem = LinearPropagator(crossedByAnUlp)
        #expect(fromTheProblem.lower == [above])
        #expect(fromTheProblem.upper == [above])
        #expect(fromTheProblem.work == 0)
        #expect(Self.activityIsCurrent(fromTheProblem))
        #expect(fromTheProblem.activity.minActivity(0) == above && fromTheProblem.activity.maxActivity(0) == above)
        #expect(fromTheProblem.propagate(workLimit: .max) == .consistent)
        #expect(fromTheProblem.lower == [above] && fromTheProblem.upper == [above])
        #expect(fromTheProblem.work == 1)
        // The same bounds through `setBounds` on a column in [0, 1]: the lower bound is taken
        // first (it is far from the upper bound 1), then the upper bound 0.3 passes it by
        // 5.6e-17 and is set to it. The column's 1 entry is counted, once for both bounds.
        let unit = Self.problem([[1]], rl: [-inf], ru: [10], xl: [0], xu: [1])
        var fromTheCaller = LinearPropagator(unit)
        fromTheCaller.setBounds(column: 0, lower: above, upper: 0.3)
        #expect(fromTheCaller.lower == [above])
        #expect(fromTheCaller.upper == [above])
        #expect(fromTheCaller.work == 1)
        #expect(fromTheCaller.queue.rows == [0])
        #expect(fromTheCaller.activity.minActivity(0) == above && fromTheCaller.activity.maxActivity(0) == above)
        #expect(fromTheCaller.propagate(workLimit: .max) == .consistent)
        #expect(fromTheCaller.lower == fromTheProblem.lower && fromTheCaller.upper == fromTheProblem.upper)
        #expect(fromTheCaller.work == 2)

        // [0.4, 0.3] passes by 0.1, more than 1e-7: left crossed either way, and reported
        // before the queue with the column's first row.
        var crossedInTheProblem = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [0.4], xu: [0.3]))
        #expect(crossedInTheProblem.lower == [0.4] && crossedInTheProblem.upper == [0.3])
        #expect(crossedInTheProblem.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(crossedInTheProblem.work == 0)
        var crossedByTheCaller = LinearPropagator(unit)
        crossedByTheCaller.setBounds(column: 0, lower: 0.4, upper: 0.3)
        #expect(crossedByTheCaller.lower == [0.4] && crossedByTheCaller.upper == [0.3])
        #expect(crossedByTheCaller.work == 1)
        #expect(crossedByTheCaller.activity.minActivity(0) == 0.4)
        #expect(crossedByTheCaller.activity.maxActivity(0) == 0.3)
        #expect(crossedByTheCaller.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(crossedByTheCaller.work == 1)

        // Where the measure ends, with a feasibility tolerance of 2⁻¹⁰ so that the sums are
        // exact. τ·max(1, abs(lower)) is 2⁻¹⁰ for a lower bound of 1 or of 0.25, and 1 for a
        // lower bound of 1024. Per column: bounds as given, and whether they end fixed.
        //   [1, 1 − 2⁻¹⁰]            passes by 2⁻¹⁰, no more than 2⁻¹⁰: fixed at 1
        //   [1, 1 − 2⁻¹⁰ − 2⁻⁴⁰]     passes by more: kept
        //   [0.25, 0.25 − 2⁻¹⁰]      the measure is τ·1, not τ·0.25: fixed at 0.25
        //   [1024, 1023]             passes by 1, no more than 2⁻¹⁰·1024: fixed at 1024
        //   [1024, 1023 − 2⁻²⁰]      passes by more: kept
        //   [−1024, −1025]           the measure is in abs(lower): fixed at −1024
        //   [3, 3]                   does not cross: as given
        //   [2, 5]                   does not cross: as given
        var coarse = Tolerances()
        coarse.primalFeasibility = 0x1p-10
        let givenLower: [Double] = [1, 1, 0.25, 1024, 1024, -1024, 3, 2]
        let givenUpper: [Double] = [1 - 0x1p-10, 1 - 0x1p-10 - 0x1p-40, 0.25 - 0x1p-10, 1023, 1023 - 0x1p-20, -1025, 3, 5]
        let endUpper: [Double] = [1, 1 - 0x1p-10 - 0x1p-40, 0.25, 1024, 1023 - 0x1p-20, -1024, 3, 5]
        let rowless = [[Double]](repeating: [Double](repeating: 0, count: 8), count: 1)
        let edge = LinearPropagator(
            Self.problem(rowless, rl: [-inf], ru: [inf], xl: givenLower, xu: givenUpper), tolerances: coarse)
        #expect(edge.lower == givenLower)
        #expect(edge.upper == endUpper)
        // The same bounds through `setBounds`, on columns without bounds: the same.
        let free = [Double](repeating: inf, count: 8)
        var edgeSet = LinearPropagator(
            Self.problem(rowless, rl: [-inf], ru: [inf], xl: free.map { -$0 }, xu: free), tolerances: coarse)
        for j in 0..<8 {
            edgeSet.setBounds(column: j, lower: givenLower[j], upper: givenUpper[j])
        }
        #expect(edgeSet.lower == edge.lower)
        #expect(edgeSet.upper == edge.upper)
        // Columns 1 and 4 are crossed, and none of the columns is in a row.
        var edgeReported = edgeSet
        #expect(edgeReported.propagate(workLimit: .max) == .infeasible(row: nil))

        // The other bound is the one the column has when the given one meets it. A column in
        // [0, 0.3] given the lower bound 0.30000000000000004 is fixed at its upper bound 0.3,
        // and one in [0.30000000000000004, 1] given the upper bound 0.3 at its lower bound.
        var atTheUpper = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [0], xu: [0.3]))
        atTheUpper.setBounds(column: 0, lower: above, upper: inf)
        #expect(atTheUpper.lower == [0.3] && atTheUpper.upper == [0.3])
        #expect(atTheUpper.work == 1)
        var atTheLower = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [above], xu: [1]))
        atTheLower.setBounds(column: 0, lower: -inf, upper: 0.3)
        #expect(atTheLower.lower == [above] && atTheLower.upper == [above])
        // A fixed column given a bound that passes it by rounding stays as it is: no change,
        // no work, nothing queued. Through `fix` too: 0.3 on a column fixed one double above.
        var alreadyFixed = Self.drained(crossedByAnUlp)
        alreadyFixed.setBounds(column: 0, lower: above + 1e-9, upper: above - 1e-9)
        alreadyFixed.fix(column: 0, value: 0.3)
        #expect(alreadyFixed.lower == [above] && alreadyFixed.upper == [above])
        #expect(alreadyFixed.work == 0)
        #expect(alreadyFixed.queue.isEmpty)
        // `fix` at a value just outside the bounds fixes the column at the bound it passed:
        // 1.00000005 on a column in [0, 1] passes the upper bound by 5e-8.
        var justOutside = LinearPropagator(unit)
        justOutside.fix(column: 0, value: 1.00000005)
        #expect(justOutside.lower == [1] && justOutside.upper == [1])
        // … and further outside it leaves the column crossed: 5 gives [5, 1].
        var outside = LinearPropagator(unit)
        outside.fix(column: 0, value: 5)
        #expect(outside.lower == [5] && outside.upper == [1])
        #expect(outside.propagate(workLimit: .max) == .infeasible(row: 0))

        // An integer column is not treated this way, by either way of giving bounds: its
        // bounds are integers, and when they cross they stay crossed whatever their size.
        // [2e7 + 1, 2e7] passes by 1, no more than 1e-7·2e7 = 2, and is left as it is.
        var wholeInTheProblem = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [2e7 + 1], xu: [2e7], integerColumns: [0]))
        #expect(wholeInTheProblem.lower == [2e7 + 1] && wholeInTheProblem.upper == [2e7])
        #expect(wholeInTheProblem.propagate(workLimit: .max) == .infeasible(row: 0))
        var wholeByTheCaller = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [0], xu: [4e7], integerColumns: [0]))
        wholeByTheCaller.setBounds(column: 0, lower: 2e7 + 1, upper: 2e7)
        #expect(wholeByTheCaller.lower == [2e7 + 1] && wholeByTheCaller.upper == [2e7])
        #expect(wholeByTheCaller.propagate(workLimit: .max) == .infeasible(row: 0))
        // On the lower side too: 2e7 + 1 as a lower bound of an integer column in [0, 2e7]
        // passes the upper bound by 1 and is set as it is.
        var wholeBelow = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [0], xu: [2e7], integerColumns: [0]))
        wholeBelow.setBounds(column: 0, lower: 2e7 + 1, upper: inf)
        #expect(wholeBelow.lower == [2e7 + 1] && wholeBelow.upper == [2e7])

        // Bounds that are infinite or NaN are no crossing by rounding: kept as given.
        let odd = LinearPropagator(
            Self.problem(
                [[0, 0, 0, 0]], rl: [-inf], ru: [inf], xl: [.nan, 0.3, inf, 5], xu: [0.3, .nan, inf, -inf]))
        #expect(odd.lower[0].isNaN && odd.upper[0] == 0.3)
        #expect(odd.lower[1] == 0.3 && odd.upper[1].isNaN)
        #expect(odd.lower[2] == inf && odd.upper[2] == inf)
        #expect(odd.lower[3] == 5 && odd.upper[3] == -inf)
        // With a feasibility tolerance of 0 nothing crosses by rounding, and with one that
        // is NaN or negative neither: the bounds are kept, and the column is reported.
        for tolerance in [0, -1, Double.nan] {
            var strict = Tolerances()
            strict.primalFeasibility = tolerance
            var kept = LinearPropagator(crossedByAnUlp, tolerances: strict)
            #expect(kept.lower == [above] && kept.upper == [0.3])
            #expect(kept.propagate(workLimit: .max) == .infeasible(row: 0))
            var keptSet = LinearPropagator(unit, tolerances: strict)
            keptSet.setBounds(column: 0, lower: above, upper: 0.3)
            #expect(keptSet.lower == [above] && keptSet.upper == [0.3])
        }
    }
}
