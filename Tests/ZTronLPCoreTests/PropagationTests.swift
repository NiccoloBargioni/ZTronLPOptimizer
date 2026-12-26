// `LinearPropagator` (specification v0.2 §8.2, group PRP-01): working column bounds, row
// activities and a queue of rows. The propagator answers to the incumbent rule of §4.1: it never
// excludes a point that rule admits, and every implied bound and every verdict carries the
// allowance of its row. The expected values of these tests are worked out by hand in the
// comments beside them; a value that carries an allowance is given to the digits the hand
// computation fixes, with the tolerance it leaves, and was checked against the prototype of the
// rule (verification/implementation/handoff/precheck-prp01/amended.py).
//
// Notation: τ = 1e-7 (the default feasibility tolerance), r = 1e4·2⁻⁵² = 2.22e-12
// (`LinearPropagator.roundoff`), u_i = min(1, largest abs(a_ij)) or 1 for a row without a
// nonzero, γ_n = (n + 3)·2⁻⁵³/(1 − (n + 3)·2⁻⁵³) for a row of n stored entries (γ₁ = 4.4e-16,
// γ₂ = 5.6e-16), E the allowance of a row (§8.2), E′ that of an implied bound.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite("LinearPropagator")
struct PropagationTests {
    /// τ: `Tolerances.default.primalFeasibility`.
    private static let tau = 1e-7
    /// r: the incumbent rule's allowance for rounding.
    private static let roundoff = 1e4 * Double.ulpOfOne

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

    /// A copy of `IncumbentRule.admits` (Sources/ZTronLPBranchAndBound/IncumbentRule.swift,
    /// §4.1), operation for operation but for one line: since 2026-12-17 the rule refuses a row
    /// with a bound whose magnitude overflows, and this copy admits it. The rule lives in a
    /// module this test target does not import, and the propagator answers to it.
    private static func admits(_ point: [Double], on lp: CompiledLP, feasibility: Double = tau) -> Bool {
        guard point.count == lp.n else { return false }
        for column in lp.integerColumns {
            let v = point[Int(column)]
            if v != v.rounded() { return false }
        }
        for j in 0..<lp.n {
            let v = point[j]
            guard v.isFinite else { return false }
            if v < lp.xl[j] - (feasibility + roundoff * Swift.abs(lp.xl[j])) { return false }
            if v > lp.xu[j] + (feasibility + roundoff * Swift.abs(lp.xu[j])) { return false }
        }
        var activity = [Double](repeating: 0, count: lp.m)
        var magnitude = [Double](repeating: 0, count: lp.m)
        var largest = [Double](repeating: 0, count: lp.m)
        let a = lp.a
        for j in 0..<lp.n {
            let v = point[j]
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * v
                activity[i] += term
                magnitude[i] += Swift.abs(term)
                largest[i] = Swift.max(largest[i], Swift.abs(a.values[p]))
            }
        }
        for i in 0..<lp.m {
            let unit = largest[i] > 0 ? Swift.min(1, largest[i]) : 1
            let slack = feasibility * unit + roundoff * magnitude[i]
            if !(activity[i] >= lp.rl[i] - slack && activity[i] <= lp.ru[i] + slack) { return false }
        }
        return true
    }

    /// Whether `value` is within `tolerance` of `expected`.
    private static func near(_ value: Double, _ expected: Double, within tolerance: Double) -> Bool {
        Swift.abs(value - expected) <= tolerance
    }

    /// Whether two arrays hold the same doubles bit for bit, NaN included. `==` on arrays
    /// compares the elements with `==`, under which NaN equals nothing; it is true for arrays
    /// that hold NaN only through the shortcut for arrays that share their storage (review of
    /// PRP-01.6, finding 7).
    private static func sameBits(_ a: [Double], _ b: [Double]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern }
    }

    @Test func aNewPropagatorHoldsTheProblemBounds() {
        let lp = Self.example()
        let propagator = LinearPropagator(lp)
        #expect(LinearPropagator.roundoff == 1e4 * Double.ulpOfOne)
        #expect(LinearPropagator.roundoff == 0x1.388p-39)

        // The problem, and the working bounds as copies of its bounds. The integer column x1
        // in [−1, 2] is read as the rule reads it: ceil(min(−1 − (τ + r), −1 − 1e-6)) = −1 and
        // floor(max(2 + (τ + 2r), 2 + 1e-6)) = 2.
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

        // A finite bound of an integer column is read as the rule reads it: a lower bound l
        // becomes ceil(min(l − (τ + r·abs(l)), l − t)), an upper bound u becomes
        // floor(max(u + (τ + r·abs(u)), u + t)), t the integrality tolerance (1e-6 by default).
        // Below 4·10⁵ the term with t is the wider. A continuous column keeps its bounds bit for
        // bit.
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

        // From 4.05·10⁵ on the rule's τ + r·abs(b) is the wider term: an integer column in
        // [0, 1e6 − 2e-6] starts at [0, 1000000], since τ + r·1e6 = 2.32e-6 reaches past the
        // 2e-6 to 1e6, where 1e-6 would not. The lower bound 0 is ceil(−1e-6) = −0, read as +0.
        let large = Self.oneRow([1], rl: -.infinity, ru: 1e7, xl: [0], xu: [1e6 - 2e-6], integerColumns: [0])
        let reachingUp = LinearPropagator(large)
        #expect(reachingUp.lower == [0] && reachingUp.lower[0].sign == .plus)
        #expect(reachingUp.upper == [1_000_000])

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
        // A tolerance that is negative, not finite, or 0.5 or more is left out, and the rule's
        // own term reads the bound: ceil(1.0005 − (τ + r·1.0005)) = 2 and
        // floor(2.9995 + (τ + r·2.9995)) = 2. (The first rule kept such bounds as given; the
        // amended PRP-01.1 reads them with the rule's term alone.)
        for tolerance in [-1e-9, Double.nan, Double.infinity, 0.5, 1.5] {
            var unusable = Tolerances()
            unusable.integrality = tolerance
            let read = LinearPropagator(near, tolerances: unusable)
            #expect(read.lower == [2], "integrality \(tolerance)")
            #expect(read.upper == [2], "integrality \(tolerance)")
        }
        // With an integrality tolerance of 1.5 an integer column in [0.2, 3.2] starts at
        // [1, 3]: ceil(0.2 − (τ + 0.2r)) and floor(3.2 + (τ + 3.2r)). Rounded with the
        // tolerance it would be [ceil(−1.3), floor(4.7)] = [−1, 4], wider than given.
        var huge = Tolerances()
        huge.integrality = 1.5
        let wide = LinearPropagator(
            Self.oneRow([1], rl: -.infinity, ru: 100, xl: [0.2], xu: [3.2], integerColumns: [0]), tolerances: huge)
        #expect(wide.lower == [1] && wide.upper == [3])
        // A NaN bound of an integer column stays NaN, and an infinite one stays infinite.
        let odd = Self.oneRow([1, 1], rl: 0, ru: 10, xl: [.nan, -.infinity], xu: [2.5, 7.5], integerColumns: [0, 1])
        let oddBounds = LinearPropagator(odd)
        #expect(oddBounds.lower[0].isNaN && oddBounds.lower[1] == -.infinity)
        #expect(oddBounds.upper == [2, 7])
        // A feasibility tolerance that is NaN makes the rule's term NaN, and a NaN result keeps
        // the bound as given (a NaN τ is outside the promise).
        var undefined = Tolerances()
        undefined.primalFeasibility = .nan
        let kept = LinearPropagator(near, tolerances: undefined)
        #expect(kept.lower == [1.0005] && kept.upper == [2.9995])
        // At a feasibility tolerance of +∞ the rule admits every value, and a lower result of
        // −∞ and an upper result of +∞ are taken: an integer column given as [5, 3] starts at
        // [−∞, +∞] (x = 4 is admitted; kept as given, [5, 3] would be reported crossed).
        var infinite = Tolerances()
        infinite.primalFeasibility = .infinity
        let given = Self.oneRow([1], rl: -.infinity, ru: 10, xl: [5], xu: [3], integerColumns: [0])
        #expect(Self.admits([4], on: given, feasibility: .infinity))
        let unbounded = LinearPropagator(given, tolerances: infinite)
        #expect(unbounded.lower == [-.infinity] && unbounded.upper == [.infinity])
        #expect(unbounded.activity == RowActivity(lp: given, lower: [-.infinity], upper: [.infinity]))
        // At −∞ with the integrality tolerance left out (1.5) the readings are infinite the
        // other way, +∞ for the lower bound and −∞ for the upper, and each bound is kept as
        // given: [3.2, 3.8] (the rule admits nothing there).
        var none = Tolerances()
        none.primalFeasibility = -.infinity
        none.integrality = 1.5
        let between = LinearPropagator(
            Self.oneRow([1], rl: -.infinity, ru: 10, xl: [3.2], xu: [3.8], integerColumns: [0]), tolerances: none)
        #expect(between.lower == [3.2] && between.upper == [3.8])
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
    /// in the row-major form by its column. The propagator's bounds are compared with the
    /// problem's bit for bit (`sameBits`): some of these problems hold a NaN bound.
    private static func implied(_ lp: CompiledLP, column: Int) throws -> (lower: Double, upper: Double) {
        let entry = try #require(lp.aT.range(ofColumn: 0).first { Int(lp.aT.rowIndex[$0]) == column })
        let propagator = LinearPropagator(lp)
        let bounds = propagator.impliedBounds(row: 0, entry: entry)
        #expect(propagator.work == 0)
        #expect(Self.sameBits(propagator.lower, lp.xl))
        #expect(Self.sameBits(propagator.upper, lp.xu))
        #expect(propagator.queue.count == lp.m)
        return bounds
    }

    @Test func impliedBoundsMatchHandComputation() throws {
        let inf = Double.infinity
        let tau = Self.tau
        let r = Self.roundoff

        // x + y ≤ 4 with x, y ≥ 0. Without x the row is at least 1·0 = 0. The allowance of
        // that minimum without x: y is continuous, so E′ = (1 + 3r + γ₂)·τ·(u + 1) +
        // (3r + γ₂)·abs(1·0) = 2τ(1 + 6.7e-12); the numerator 4 + E′ is widened by
        // (2r + γ₂)·4.0000002 = 1.78e-11: x ≤ 4 + 2e-7 + 1.78e-11 = 4.000000200017767. The
        // row has no lower side, so nothing from below. The same for y.
        let sum = Self.oneRow([1, 1], rl: -inf, ru: 4, xl: [0, 0], xu: [inf, inf])
        var bounds = try Self.implied(sum, column: 0)
        #expect(bounds.lower == -inf)
        #expect(Self.near(bounds.upper, 4.000000200017767, within: 1e-14))
        #expect(bounds.upper >= 4 + 2 * tau)
        bounds = try Self.implied(sum, column: 1)
        #expect(bounds.lower == -inf)
        #expect(Self.near(bounds.upper, 4.000000200017767, within: 1e-14))
        // The allowance itself: of the minimum without x, and of the whole row (the minimum
        // 0 + 0 adds nothing to the magnitude, so both are (1 + 3r + γ₂)·τ·(u + Σ abs(a_ij))
        // over the continuous entries summed, 2τ and 3τ, and the absolute term
        // (2 + 3)·2⁻¹⁰⁷⁴ added last, which the upward rounding turns into one ulp:
        // 2.0000000000133243e-07 and 3.0000000000199867e-07, each one double above the formula
        // in doubles).
        let gamma2 = 5 * 0x1p-53 / (1 - 5 * 0x1p-53)
        let sumPropagator = LinearPropagator(sum)
        let first = sum.aT.range(ofColumn: 0).lowerBound
        let withoutX = sumPropagator.rowAllowance(row: 0, atMinimum: true, without: first)
        #expect(Self.near(withoutX, 2.0000000000133243e-07, within: 1e-22))
        #expect(withoutX > (1 + 3 * r + gamma2) * tau * 2)
        let whole = sumPropagator.rowAllowance(row: 0, atMinimum: true, without: nil)
        #expect(Self.near(whole, 3.0000000000199867e-07, within: 1e-22))
        #expect(whole > (1 + 3 * r + gamma2) * tau * 3)
        // The maximum is infinite, and so is its allowance (b_j = ∞).
        #expect(sumPropagator.rowAllowance(row: 0, atMinimum: false, without: nil) == inf)

        // x − y ≤ 4 with x, y ≥ 0 and y unbounded above. Without x the row is at least
        // −1·(+∞): unknown, so no bound on x.
        let difference = Self.oneRow([1, -1], rl: -inf, ru: 4, xl: [0, 0], xu: [inf, inf])
        bounds = try Self.implied(difference, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        // For y the infinite contribution is its own and the row's only one: without y the
        // row is at least 1·0 = 0, so −y ≤ 4 + E′ − 0 and, the coefficient being negative,
        // y ≥ −4.000000200017767 (the same E′ and widening as above). Nothing from the row's
        // missing lower side.
        bounds = try Self.implied(difference, column: 1)
        #expect(Self.near(bounds.lower, -4.000000200017767, within: 1e-14))
        #expect(bounds.upper == inf)

        // 1 ≤ 2x − 4y ≤ 10 with 0 ≤ x ≤ 3 and −1 ≤ y ≤ 2. Exactly:
        //   without x: −4y is in [−4·2, −4·(−1)] = [−8, 4]
        //     x ≤ (10 − (−8))/2 = 9,       x ≥ (1 − 4)/2 = −1.5
        //   without y: 2x is in [0, 6]
        //     y ≥ (10 − 0)/(−4) = −2.5,    y ≤ (1 − 6)/(−4) = 1.25
        // With the allowance: without x, E′ = (1 + 3r + γ₂)·τ·(u + 4) + (3r + γ₂)·abs(−4·b),
        // u = 1, b = 2 at the minimum and −1 at the maximum: 5τ + 5.3e-11 and 5τ + 2.7e-11.
        // So x ≤ (18 + 5.000000053e-7)(1 + 4.4e-12)/2 = 9.000000250066622 and
        // x ≥ (−3 − 5.000000027e-7)(1 + 4.4e-12)/2 = −1.500000250019986.
        // Without y, E′ = (1 + 3r + γ₂)·τ·(1 + 2) + (3r + γ₂)·abs(2·b), b = 0 and 3:
        // y ≥ −(10 + 3e-7)(1 + 4.4e-12)/4 = −2.5000000750111044 and
        // y ≤ (5 + 3.0000004e-7)(1 + 4.4e-12)/4 = 1.2500000750155449.
        let ranged = Self.oneRow([2, -4], rl: 1, ru: 10, xl: [0, -1], xu: [3, 2])
        bounds = try Self.implied(ranged, column: 0)
        #expect(Self.near(bounds.lower, -1.500000250019986, within: 1e-14))
        #expect(Self.near(bounds.upper, 9.000000250066622, within: 1e-14))
        bounds = try Self.implied(ranged, column: 1)
        #expect(Self.near(bounds.lower, -2.5000000750111044, within: 1e-14))
        #expect(Self.near(bounds.upper, 1.2500000750155449, within: 1e-14))

        // Rounding goes outward. 1 ≤ x + y ≤ 1 with −1e-17 ≤ y ≤ 1e-17 gives exactly
        // 1 − 1e-17 ≤ x ≤ 1 + 1e-17, and with the allowance (2τ and the widening)
        // 0.9999997999955584 ≤ x ≤ 1.000000200004442; each end lies on the far side of the
        // exact value. (The first rule tested the one-ulp rounding of exact bounds here; the
        // allowance now hides it.)
        let tight = Self.oneRow([1, 1], rl: 1, ru: 1, xl: [0, -1e-17], xu: [5, 1e-17])
        bounds = try Self.implied(tight, column: 0)
        #expect(Self.near(bounds.lower, 0.9999997999955584, within: 1e-15))
        #expect(Self.near(bounds.upper, 1.000000200004442, within: 1e-15))
        #expect(bounds.lower < 1 - 2 * tau && bounds.upper > 1 + 2 * tau)
        // The same with a negative coefficient: 1 ≤ −x + y ≤ 1 gives the sides swapped, each
        // still moved away from the exact value.
        let tightNegative = Self.oneRow([-1, 1], rl: 1, ru: 1, xl: [-5, -1e-17], xu: [0, 1e-17])
        bounds = try Self.implied(tightNegative, column: 0)
        #expect(Self.near(bounds.lower, -1.000000200004442, within: 1e-15))
        #expect(Self.near(bounds.upper, -0.9999997999955584, within: 1e-15))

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
        // counted, so nothing for x; for y itself it is its own, and y ≤ 4.000000200017767.
        let nanBound = Self.oneRow([1, 1], rl: -inf, ru: 4, xl: [0, .nan], xu: [1, 1])
        bounds = try Self.implied(nanBound, column: 0)
        #expect(bounds.lower == -inf)
        #expect(bounds.upper == inf)
        bounds = try Self.implied(nanBound, column: 1)
        #expect(bounds.lower == -inf)
        #expect(Self.near(bounds.upper, 4.000000200017767, within: 1e-14))
        // A coefficient that is 0, NaN or infinite, 0 ≤ a·x + y ≤ 4 with 0 ≤ x, y ≤ 1: no bound
        // for x (from an infinite one the quotient would be ±5e-324).
        for coefficient in [0.0, Double.nan, inf, -inf] {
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
    /// points which satisfy the row. The residual has to be rounded outward. (The allowance
    /// now widens these bounds by far more; what is asserted first is the point each keeps.)
    @Test func anImpliedBoundKeepsEveryFeasiblePointOfALargeRow() throws {
        let inf = Double.infinity

        // 0.05x + y + z ≤ 1e15 + 0.125, y fixed at 1e15, z in [0.0749999, 1], x in [0, 1].
        // The doubles near 1e15 are 0.125 apart, and the right-hand side is one of them.
        // Without x the row is at least 1e15 + 0.0749999, which is not a double; the nearest
        // one is 1e15 + 0.125, and from it x ≤ (0.125 − 0.125)/0.05 = 0. But x = 1 satisfies
        // the row at z = 0.0749999: 0.05 + 1e15 + 0.0749999 = 1e15 + 0.1249999. Rounded down
        // the residual is 1e15, and the bound is never inside the exact one, 1.000002. The
        // allowance adds about (3r + γ₃)·1e15 = 6662 to the numerator: x ≤ 133245.0000006.
        let large = Self.oneRow(
            [0.05, 1, 1], rl: -inf, ru: 1e15 + 0.125, xl: [0, 1e15, 0.0749999], xu: [1, 1e15, 1])
        var bounds = try Self.implied(large, column: 0)
        #expect(bounds.upper >= 1)
        #expect(Self.near(bounds.upper, 133245.00000059183, within: 1e-8))
        #expect(bounds.lower == -inf)

        // The mirror image for a lower bound, every sign turned:
        // 0.05x + y + z ≥ −(1e15 + 0.125), y fixed at −1e15, z in [−1, −0.0749999], x in
        // [−1, 0]. Without x the row is at most −1e15 − 0.0749999; rounded up that is −1e15,
        // where the nearest double gives x ≥ 0 and cuts off x = −1.
        let mirrored = Self.oneRow(
            [0.05, 1, 1], rl: -(1e15 + 0.125), ru: inf, xl: [-1, -1e15, -1], xu: [0, -1e15, -0.0749999])
        bounds = try Self.implied(mirrored, column: 0)
        #expect(bounds.lower <= -1)
        #expect(Self.near(bounds.lower, -133245.00000059183, within: 1e-8))
        #expect(bounds.upper == inf)

        // 0.01x + y + z ≤ 1000000000.0200001, y fixed at 1e9, z in [1.0003580322223992e-07, 1],
        // x integer in [0, 10]. The doubles near 1e9 are 2⁻²³ = 1.1920928955078125e-07 apart;
        // the right-hand side is the double 1e9 + 167773·2⁻²³ = 1e9 + 0.020000100135803223.
        // Without x the row is at least 1e9 + 1.0003580322223992e-07, whose nearest double is
        // 1e9 + 2⁻²³: from it x ≤ 167772·2⁻²³/0.01 = 1.9999980926513672, and rounding that
        // down to an integer cuts off x = 2, which satisfies the row at the smallest z with
        // 1e-10 to spare. The exact bound is 2.00000001. With the residual rounded down and
        // the allowance (6.7e-3 of it from 3r·1e9): x ≤ 2.6662468910335715.
        let integer = Self.oneRow(
            [0.01, 1, 1], rl: -inf, ru: 1000000000.0200001, xl: [0, 1e9, 1.0003580322223992e-07],
            xu: [10, 1e9, 1], integerColumns: [0])
        bounds = try Self.implied(integer, column: 0)
        #expect(bounds.upper >= 2)
        #expect(Self.near(bounds.upper, 2.6662468910335715, within: 1e-12))
        #expect(bounds.lower == -inf)

        // What the sums themselves have lost must not land inside either (the review of
        // PRP-01.3). 2⁻³⁸·x + c·y + z − c·w ≤ z₀ + 2⁻³⁸ with c = 0.6063151133477824, y and w
        // fixed at 1644299513976797, z fixed at z₀ = −0.05942802945410417, x integer in
        // [0, 10]. The contributions of y and w cancel exactly, so without x the row is
        // exactly z₀, and x = 1 satisfies it with nothing to spare (z₀ + 2⁻³⁸ is a double).
        // The double-double sum comes out one double above z₀ with a low part of 0, so the
        // low part gives no warning; the sum's error allowance takes the residual back below
        // z₀. The row's allowance is far larger: 3r·2·c·1644299513976797 = 1.3e4, over
        // 2⁻³⁸: x ≤ 3651415864191205 (the absolute term moves E′ one ulp, the bound by 0.5).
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
        #expect(Self.near(bounds.upper, 3651415864191205.0, within: 1))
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
        // A range below 1 counts as 1, and so does a negative one (bounds that have passed each
        // other already): the threshold stays 1e-3. 0.0005 is refused, 0.005 is taken.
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
        // A negative range, bounds that have passed each other already: there is no other
        // bound left to reach, the rule is off and only the thresholds decide (integer: 2 at an
        // old bound of 2e6, so a step of 2 is refused though it is far more than the range).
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
        // A negative tolerance would round past the bound (floor(3 − 0.5) = 2 cuts off 3), one
        // of 0.5 or more can round past the next integer outward (floor(2.4 + 1.5) = 3 loosens
        // the bound 2.4 of a column in [0, 10]), and an infinite one has no meaning: no integer
        // bound is taken with any of them. 0.49 still rounds: floor(2.4 + 0.49) = 2.
        for tolerance in [-0.5, -1e-9, inf, -inf, 0.5, 1.5] {
            var wrong = Tolerances()
            wrong.integrality = tolerance
            let refusing = LinearPropagator(Self.example(), tolerances: wrong)
            #expect(refusing.accepted(new: 3, old: 10, range: 10, integer: true, lowerSide: false) == nil)
            #expect(refusing.accepted(new: 3, old: 0, range: 10, integer: true, lowerSide: true) == nil)
            #expect(refusing.accepted(new: 3, old: inf, range: inf, integer: true, lowerSide: false) == nil)
            #expect(refusing.accepted(new: 2.4, old: 10, range: 10, integer: true, lowerSide: false) == nil)
            #expect(refusing.accepted(new: 3, old: 10, range: 10, integer: false, lowerSide: false) == 3)
        }
        var almostHalf = Tolerances()
        almostHalf.integrality = 0.49
        let stillRounding = LinearPropagator(Self.example(), tolerances: almostHalf)
        #expect(stillRounding.accepted(new: 2.4, old: 10, range: 10, integer: true, lowerSide: false) == 2)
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
    private static func drained(_ lp: CompiledLP, tolerances: Tolerances = .default) -> LinearPropagator {
        var propagator = LinearPropagator(lp, tolerances: tolerances)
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
    /// that use this are made of (small integers, binary fractions, and bounds whose sums the
    /// double-double holds exactly). `update` takes a contribution out and puts one in where
    /// `init` adds them column by column, so for data that rounds the two orders give
    /// double-double sums that differ in their last digits while both are right.
    private static func activityIsCurrent(_ propagator: LinearPropagator) -> Bool {
        propagator.activity == RowActivity(lp: propagator.lp, lower: propagator.lower, upper: propagator.upper)
    }

    @Test func tighteningARowQueuesItsNeighbours() {
        let inf = Double.infinity

        // Integers x, y, z in [0, 10].
        //   row 0: 2x + 3y     ≤ 6
        //   row 1:  x      + z ≤ 20
        //   row 2:           z ≤ 15
        // Row 0, entry x: without x the row is at least 3·0, so x ≤ (6 + E′)(1 + 2r + γ₂)/2 =
        // 3.00000005, E′ = (1 + 3r + γ₂)·τ·u + (3r + γ₂)·0 = τ (y is an integer column, u = 1):
        // rounded down, 3. Entry y: y ≤ (6 + τ)(1 + 2r + γ₂)/3, rounded down, 2. No lower side,
        // so nothing from below. Row 1 holds x and is queued; row 2 holds neither; row 0 is
        // queued for itself, behind row 1: 3 and 2 lie strictly inside their implied values,
        // which carry the allowance (the first rule left it off the queue).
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
        #expect(propagator.queue.rows == [1, 0])
        #expect(propagator.work == 5)
        #expect(Self.activityIsCurrent(propagator))
        // min 0, max 2·3 + 3·2 = 12 in row 0; max 3 + 10 = 13 in row 1.
        #expect(propagator.activity.maxActivity(0) == 12)
        #expect(propagator.activity.maxActivity(1) == 13)
        // Again: nothing more to find, nothing new queued (both rows keep their places), and
        // only the row's length counted: 5 + 2 = 7. No column changed, so no column is counted.
        propagator.tighten(row: 0)
        #expect(propagator.upper == [3, 2, 10])
        #expect(propagator.queue.rows == [1, 0])
        #expect(propagator.work == 7)
        // Rows that change nothing queue nothing and count their own lengths, 2 and 1:
        // x + z ≤ 20 gives x ≤ 20 and z ≤ 20, z ≤ 15 gives nothing below 10.
        propagator.tighten(row: 1)
        propagator.tighten(row: 2)
        #expect(propagator.upper == [3, 2, 10])
        #expect(propagator.queue.rows == [1, 0])
        #expect(propagator.work == 7 + 2 + 1)

        // With every row still queued the neighbour keeps its place: nothing is queued twice.
        var fresh = LinearPropagator(lp)
        fresh.tighten(row: 0)
        #expect(fresh.upper == [3, 2, 10])
        #expect(fresh.queue.rows == [0, 1, 2])

        // A later entry sees what an earlier one changed. 3u + 2v = 10 over integers in
        // [0, 10], and a second row holding v.
        //   entry u: u ≤ floor(10/3 + …) = 3; from below (10 − 2·10)/3 < 0, nothing.
        //   entry v: v ≤ 10/2 + … rounds to 5; v ≥ ceil((10 − 3·3)/2 − …) = ceil(0.4999…) = 1,
        //            with u ≤ 3 as just set (with the old u ≤ 10 it would be (10 − 30)/2 < 0).
        // Row 1 is queued for v. Then row 0 is queued for itself, behind it: 3 was rounded
        // down from 10/3 and 1 was rounded up from about 0.5. Work: 2 for the row, 1 for column
        // u and 2 for column v (rows 0 and 1), counted once though both its sides moved: 5.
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
        //   row 0: x − y ≤ 2 with x in [0, 10], y in [0, 3]: x ≤ 2 + 3 plus the allowance,
        //          E′ = (1 + 3r + γ₂)·τ·(1 + 1) + (3r + γ₂)·abs(−1·3), widened:
        //          5.000000200042194 (an improvement of 5 on a range of 10); y ≥ 0 − 2 − … is
        //          no better than 0.
        //   row 1: 2 ≤ 4w ≤ 10 with w in [0, 10]: (2 − E′)/4 ≤ w ≤ (10 + E′)/4, E′ = τ·u,
        //          widened: 0.4999999749977793 ≤ w ≤ 2.500000025011104.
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
        #expect(several.lower[0] == 0 && several.lower[1] == 0)
        #expect(Self.near(several.lower[2], 0.4999999749977793, within: 1e-15))
        #expect(several.upper[0] == 10 && several.upper[1] == 3)
        #expect(Self.near(several.upper[2], 2.500000025011104, within: 1e-15))
        #expect(several.queue.rows == [3])
        #expect(several.work == 3)
        several.tighten(row: 0)
        #expect(Self.near(several.upper[0], 5.000000200042194, within: 1e-14))
        #expect(several.upper[1] == 3 && several.lower[0] == 0 && several.lower[1] == 0)
        #expect(several.queue.rows == [3])
        #expect(several.work == 7)

        // A bound that passes the other bound is set as it is: x ≥ 7 on x in [0, 5] gives
        // x ≥ (7 − τ)(1 − 2r − γ₁) = 6.99999989996891, above the upper bound 5 (crossed: the
        // gap is far more than 2τ), and the activity measures exactly that.
        let crossing = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1)]), c: [0], xl: [0],
            xu: [5], rl: [7], ru: [inf])
        var crossed = Self.drained(crossing)
        crossed.tighten(row: 0)
        #expect(Self.near(crossed.lower[0], 6.99999989996891, within: 1e-14))
        #expect(crossed.upper == [5])
        #expect(Self.activityIsCurrent(crossed))
        #expect(crossed.activity.minActivity(0) == crossed.lower[0] && crossed.activity.maxActivity(0) == 5)

        // A column that the row holds twice, x + x ≤ 6 with x in [0, 10] (the summed row would
        // give x ≤ 3). Each entry sees the other one at its lower bound 0, in the residual and
        // in the allowance: x ≤ (6 + 2τ(1 + 3r + γ₂))(1 + 2r + γ₂) = 6.0000002000266495, valid
        // and weaker. Both entries are the column's, so no other row is queued, and the
        // activity has both moved: max 2·6.0000002000266495. The row is queued for itself: a
        // changed column that it holds twice has moved what its other entry is measured
        // against. Work: the row's 2 entries and the column's 2, for the first entry's
        // change; the second changes nothing (its bound is the same, no improvement).
        let twice = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 1]), c: [0],
            xl: [0], xu: [10], rl: [-inf], ru: [6])
        var doubled = Self.drained(twice)
        #expect(doubled.activity.maxActivity(0) == 20)
        doubled.tighten(row: 0)
        #expect(doubled.lower == [0])
        #expect(Self.near(doubled.upper[0], 6.0000002000266495, within: 1e-14))
        #expect(doubled.queue.rows == [0])
        #expect(doubled.work == 4)
        #expect(doubled.activity.maxActivity(0) == 2 * doubled.upper[0])
        // Taken off and tightened again, it changes nothing and is not queued again.
        #expect(doubled.nextRow() == 0)
        let settled = doubled.upper
        doubled.tighten(row: 0)
        #expect(doubled.upper == settled)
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

    /// Whether a column with these bounds is crossed by the rule of PRP-01.5 (§8.2), written
    /// again here: for a continuous column `lower − ρ(lower) > upper + ρ(upper)` in doubles in
    /// that order, with the room ρ(b) = τ + r·abs(b) taken as 0 when it is below 0 (a NaN
    /// kept); for an integer one `lower > upper`; for either a bound infinite the wrong way.
    private static func crossedByTheRule(_ lower: Double, _ upper: Double, integer: Bool, tau: Double = tau) -> Bool {
        if lower == .infinity || upper == -.infinity { return true }
        if integer { return lower > upper }
        let below = tau + roundoff * Swift.abs(lower)
        let above = tau + roundoff * Swift.abs(upper)
        return lower - (below < 0 ? 0 : below) > upper + (above < 0 ? 0 : above)
    }

    /// Renamed from `aBoundThatCrossesByRoundingFixesTheColumn` (PRP-01.4 amended): no bound is
    /// clamped and no column is fixed for a crossing any more. A bound carries the allowance of
    /// its row and is set as it is; `propagate` judges the column by the rule of PRP-01.5.
    @Test func anImpliedBoundCarriesTheAllowanceOfItsRow() {
        let inf = Double.infinity
        #expect(Tolerances.default.primalFeasibility == 1e-7)

        // x + y = 0.3 with x fixed at 0.1 and y at 0.2, and a second row over both to show
        // what is queued. In doubles 0.1 + 0.2 is 0.30000000000000004; the incumbent rule
        // admits the point. Entry x: without x the row is exactly 0.2, E′ = (1 + 3r + γ₂)·τ·
        // (1 + 1) + (3r + γ₂)·0.2, and 0.09999979999822345 ≤ x ≤ 0.10000020000177652: no
        // better than the fixed 0.1 on either side (the first rule implied the double
        // 0.09999999999999998 and clamped it back to 0.1). Entry y alike. Nothing changes,
        // nothing is queued, and only the row's 2 entries are counted.
        let sum = Self.problem([[1, 1], [1, 1]], rl: [0.3, -inf], ru: [0.3, 100], xl: [0.1, 0.2], xu: [0.1, 0.2])
        #expect(Self.admits([0.1, 0.2], on: sum))
        var fixed = Self.drained(sum)
        let forX = fixed.impliedBounds(row: 0, entry: sum.aT.range(ofColumn: 0).lowerBound)
        #expect(Self.near(forX.lower, 0.09999979999822345, within: 1e-15))
        #expect(Self.near(forX.upper, 0.10000020000177652, within: 1e-15))
        fixed.tighten(row: 0)
        #expect(fixed.lower == [0.1, 0.2])
        #expect(fixed.upper == [0.1, 0.2])
        #expect(fixed.queue.isEmpty)
        #expect(fixed.work == 2)

        // x ≤ −1e-12 with x continuous in [0, 1], and a second row holding x. With the row's
        // allowance τ·u = 1e-7 the upper bound is 1e-7 − 1e-12 (and the widening):
        // 9.999900000111036e-08. Not crossed (the column keeps room), not fixed (the first
        // rule fixed it at 0). Row 1 is queued; the row's 1 entry and the column's 2.
        let barely = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [-1e-12, 100], xl: [0], xu: [1])
        var pinned = Self.drained(barely)
        pinned.tighten(row: 0)
        #expect(pinned.lower == [0])
        #expect(Self.near(pinned.upper[0], 1e-7 - 1e-12, within: 1e-15))
        #expect(pinned.upper[0] > 0)
        #expect(!Self.crossedByTheRule(pinned.lower[0], pinned.upper[0], integer: false))
        #expect(pinned.queue.rows == [1])
        #expect(pinned.work == 3)
        #expect(Self.activityIsCurrent(pinned))
        #expect(Self.admits([0], on: barely))
        // Again: the same bound, no improvement, no change.
        #expect(pinned.nextRow() == 1)
        let first = pinned.upper
        pinned.tighten(row: 0)
        #expect(pinned.upper == first)
        #expect(pinned.queue.isEmpty)
        #expect(pinned.work == 4)
        var barelyPropagated = LinearPropagator(barely)
        #expect(barelyPropagated.propagate(workLimit: .max) == .consistent)

        // With x ≤ −1e-3 the bound is −1e-3 + 1e-7 (to 1e-12): −0.0009998999999955584, below
        // the lower bound 0 by far more than the rule's 2τ, and the column is crossed. A new
        // propagator says so at the row's own test, before it tightens anything.
        let clearly = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [-1e-3, 100], xl: [0], xu: [1])
        var emptied = Self.drained(clearly)
        emptied.tighten(row: 0)
        #expect(emptied.lower == [0])
        #expect(Self.near(emptied.upper[0], -1e-3 + 1e-7, within: 1e-12))
        #expect(Self.crossedByTheRule(emptied.lower[0], emptied.upper[0], integer: false))
        #expect(emptied.queue.rows == [1])
        #expect(emptied.work == 3)
        #expect(Self.activityIsCurrent(emptied))
        var clearlyPropagated = LinearPropagator(clearly)
        #expect(clearlyPropagated.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(clearlyPropagated.work == 0)

        // The mirror image on the lower side: x ≥ 1 + 1e-12 on x in [0, 1] gives
        // x ≥ 0.9999998999965587, not crossed; x ≥ 1.001 gives x ≥ 1.000999899995554, crossed.
        let barelyAbove = Self.problem([[1]], rl: [1 + 1e-12], ru: [inf], xl: [0], xu: [1])
        var pinnedAbove = Self.drained(barelyAbove)
        pinnedAbove.tighten(row: 0)
        #expect(Self.near(pinnedAbove.lower[0], 0.9999998999965587, within: 1e-15))
        #expect(pinnedAbove.upper == [1])
        #expect(!Self.crossedByTheRule(pinnedAbove.lower[0], pinnedAbove.upper[0], integer: false))
        let clearlyAbove = Self.problem([[1]], rl: [1.001], ru: [inf], xl: [0], xu: [1])
        var emptiedAbove = Self.drained(clearlyAbove)
        emptiedAbove.tighten(row: 0)
        #expect(Self.near(emptiedAbove.lower[0], 1.000999899995554, within: 1e-15))
        #expect(emptiedAbove.upper == [1])
        #expect(Self.crossedByTheRule(emptiedAbove.lower[0], emptiedAbove.upper[0], integer: false))

        // A row whose own sides cross by 1e-12, 5 ≤ x ≤ 5 − 1e-12 with x in [0, 10]. The lower
        // side gives 4.999999899977793 (an improvement of 5 on a range of 10, taken), the upper
        // side 5.000000100021207 (taken); x keeps the room the rule gives it. One change of
        // the column: its 2 entries once, with the row's 1.
        let narrow = Self.problem([[1], [1]], rl: [5, -inf], ru: [5 - 1e-12, 100], xl: [0], xu: [10])
        #expect(narrow.ru[0] == 4.999999999999)
        var both = Self.drained(narrow)
        both.tighten(row: 0)
        #expect(Self.near(both.lower[0], 4.999999899977793, within: 1e-14))
        #expect(Self.near(both.upper[0], 5.000000100021207, within: 1e-14))
        #expect(both.queue.rows == [1])
        #expect(both.work == 3)
        #expect(Self.activityIsCurrent(both))

        // A small coefficient. 2⁻¹⁷·x + y = 1000000.3000022889 and 1e-5·x + y =
        // 1000000.3000030001 with x fixed at 0.3 and y at 1000000.3: the allowance
        // (3r + γ₂)·1e6 = 6.7e-6 over a coefficient of 7.6e-6 or 1e-5 leaves x free to about
        // ±0.9: nothing changes, nothing is queued, the row's 2 entries are counted.
        let scaled = Self.problem(
            [[0x1p-17, 1], [1, 1]], rl: [1000000.3000022889, -inf], ru: [1000000.3000022889, 1e9],
            xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        var small = Self.drained(scaled)
        let impliedForX = small.impliedBounds(row: 0, entry: scaled.aT.range(ofColumn: 0).lowerBound)
        #expect(Self.near(impliedForX.lower, -0.5994110107448498, within: 1e-9))
        #expect(Self.near(impliedForX.upper, 1.1994171142631398, within: 1e-9))
        small.tighten(row: 0)
        #expect(small.lower == [0.3, 1000000.3])
        #expect(small.upper == [0.3, 1000000.3])
        #expect(small.queue.isEmpty)
        #expect(small.work == 2)
        let decimal = Self.problem(
            [[1e-5, 1], [1, 1]], rl: [1000000.3000030001, -inf], ru: [1000000.3000030001, 1e9],
            xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        var lossy = Self.drained(decimal)
        let outward = lossy.impliedBounds(row: 0, entry: decimal.aT.range(ofColumn: 0).lowerBound)
        #expect(Self.near(outward.lower, -0.3862078301625716, within: 1e-9))
        #expect(Self.near(outward.upper, 0.9862123988612586, within: 1e-9))
        lossy.tighten(row: 0)
        #expect(lossy.lower == [0.3, 1000000.3])
        #expect(lossy.upper == [0.3, 1000000.3])
        #expect(lossy.queue.isEmpty)
        #expect(lossy.work == 2)
        // With a coefficient of 1: x + y = 1000000.6000023 (0.3 + 1000000.3 + 2.3e-6) with the
        // same fixed columns. The rule admits the point (its slack τ + r·1000000.6 = 2.32e-6
        // covers the 2.3e-6), so nothing may change. (The first rule left the column empty
        // at x ≥ 0.3000023; that test is rewritten here.)
        let unscaled = Self.problem(
            [[1, 1]], rl: [1000000.6000023], ru: [1000000.6000023], xl: [0.3, 1000000.3], xu: [0.3, 1000000.3])
        #expect(Self.admits([0.3, 1000000.3], on: unscaled))
        var large = Self.drained(unscaled)
        large.tighten(row: 0)
        #expect(large.lower == [0.3, 1000000.3])
        #expect(large.upper == [0.3, 1000000.3])
        #expect(large.queue.isEmpty)
        #expect(large.work == 2)

        // A column that is crossed already: a bound that is tighter is set, and none is
        // loosened. (The first rule clamped these to the other bound or kept them.)
        //   continuous, given [1e9, 1e9 − 1] (no clamp: it starts crossed, the rule's 2τ +
        //   r·2e9 = 0.0044 is far below 1), row x ≤ 1e9 − 2: x ≤ 999999998.0044415.
        let crossedAlready = Self.problem([[1], [1]], rl: [-inf, -inf], ru: [1e9 - 2, 1e12], xl: [1e9], xu: [1e9 - 1])
        var kept = Self.drained(crossedAlready)
        #expect(kept.lower == [1e9] && kept.upper == [1e9 - 1])
        kept.tighten(row: 0)
        #expect(kept.lower == [1e9])
        #expect(Self.near(kept.upper[0], 999999998.0044415, within: 1e-6))
        #expect(kept.queue.rows == [1])
        #expect(kept.work == 3)
        //   the mirror, given [1e9 + 1, 1e9], row x ≥ 1e9 + 2: x ≥ 1000000001.9955585.
        let crossedBelow = Self.problem([[1], [1]], rl: [1e9 + 2, -inf], ru: [inf, 1e12], xl: [1e9 + 1], xu: [1e9])
        var keptBelow = Self.drained(crossedBelow)
        keptBelow.tighten(row: 0)
        #expect(Self.near(keptBelow.lower[0], 1000000001.9955585, within: 1e-6))
        #expect(keptBelow.upper == [1e9])
        #expect(keptBelow.queue.rows == [1])
        //   continuous in [2³⁰ + 256, 2³⁰] with x ≤ 2³⁰ − 512, and with the same row scaled by
        //   2⁻⁴⁰: x ≤ 2³⁰ − 512 + 0.004769 (the widening (2r + γ₁)·2³⁰), the lower bound kept.
        let big = 0x1p30
        let slight = 0x1p-40
        for coefficient in [1, slight] {
            let wide = Self.problem(
                [[coefficient], [1]], rl: [-inf, -inf], ru: [coefficient * (big - 512), 1e12], xl: [big + 256],
                xu: [big])
            var keptWide = Self.drained(wide)
            #expect(keptWide.lower == [big + 256] && keptWide.upper == [big])
            keptWide.tighten(row: 0)
            #expect(keptWide.lower == [big + 256])
            #expect(Self.near(keptWide.upper[0], 1073741312.004769, within: 1e-6))
            #expect(keptWide.queue.rows == [1])
            #expect(keptWide.work == 3)
        }
        //   the mirror, [2³⁰ + 256, 2³⁰] with 2⁻⁴⁰·x ≥ 2⁻⁴⁰·(2³⁰ + 768): x ≥ 1073742591.9952307.
        let crossedWideBelow = Self.problem(
            [[slight], [1]], rl: [slight * (big + 768), -inf], ru: [inf, 1e12], xl: [big + 256], xu: [big])
        var keptWideBelow = Self.drained(crossedWideBelow)
        keptWideBelow.tighten(row: 0)
        #expect(Self.near(keptWideBelow.lower[0], 1073742591.9952307, within: 1e-6))
        #expect(keptWideBelow.upper == [big])
        #expect(keptWideBelow.queue.rows == [1])
        #expect(keptWideBelow.work == 3)
        //   an integer column in [5, 3] (the initializer leaves crossed integer bounds as they
        //   are) with x ≤ 2, or 2⁻⁴⁰·x ≤ 2⁻³⁹: [5, 2]. The row is queued for itself too: 2 lies
        //   strictly inside the implied 2 plus the allowance.
        for coefficient in [1, slight] {
            var keptWhole = Self.drained(
                Self.problem(
                    [[coefficient], [1]], rl: [-inf, -inf], ru: [2 * coefficient, 1e12], xl: [5], xu: [3],
                    integerColumns: [0]))
            #expect(keptWhole.lower == [5] && keptWhole.upper == [3])
            keptWhole.tighten(row: 0)
            #expect(keptWhole.lower == [5])
            #expect(keptWhole.upper == [2])
            #expect(keptWhole.queue.rows == [1, 0])
            #expect(keptWhole.work == 3)
        }

        // An integer x fixed at 2e7 with x ≤ 2e7 − 1: the implied bound is 19999999.00008893,
        // floor(· + 1e-6) = 2e7 − 1, an improvement of 1 that reaches past the lower bound:
        // [2e7, 2e7 − 1] (the first rule clamped it to [2e7, 2e7]). The row is queued for
        // itself. `propagate` says the row fails before it tightens it: the activity 2e7 is
        // above 2e7 − 1 + E.
        let whole = Self.problem([[1]], rl: [-inf], ru: [2e7 - 1], xl: [2e7], xu: [2e7], integerColumns: [0])
        var wholeKept = Self.drained(whole)
        wholeKept.tighten(row: 0)
        #expect(wholeKept.lower == [2e7])
        #expect(wholeKept.upper == [2e7 - 1])
        #expect(wholeKept.queue.rows == [0])
        #expect(wholeKept.work == 2)
        var wholeReported = LinearPropagator(whole)
        #expect(wholeReported.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(wholeReported.work == 0)
        // x fixed at 100 with x ≤ 99 leaves [100, 99].
        var hundred = Self.drained(
            Self.problem([[1]], rl: [-inf], ru: [99], xl: [100], xu: [100], integerColumns: [0]))
        hundred.tighten(row: 0)
        #expect(hundred.lower == [100])
        #expect(hundred.upper == [99])
        #expect(hundred.queue.rows == [0])
        #expect(hundred.work == 2)

        // 0.01·x ≤ 0.029999985 with x an integer in [3, 10], and a second row holding x. x = 3
        // misses the row by 1.5e-8 and the row's allowance is τ·0.01 = 1e-9: the incumbent rule
        // does not admit it. The implied bound is 2.9999986000133245, floor(· + 1e-6) = 2:
        // [3, 2] (the first rule fixed x at 3). Row 1 is queued, then the row itself.
        let nearly = Self.problem(
            [[0.01], [1]], rl: [-inf, -inf], ru: [0.029999985, 100], xl: [3], xu: [10], integerColumns: [0])
        #expect(!Self.admits([3], on: nearly))
        var roundedAway = Self.drained(nearly)
        let impliedUpper = roundedAway.impliedBounds(row: 0, entry: nearly.aT.range(ofColumn: 0).lowerBound).upper
        #expect(Self.near(impliedUpper, 2.9999986000133245, within: 1e-12))
        roundedAway.tighten(row: 0)
        #expect(roundedAway.lower == [3])
        #expect(roundedAway.upper == [2])
        #expect(roundedAway.queue.rows == [1, 0])
        #expect(roundedAway.work == 3)
        #expect(Self.activityIsCurrent(roundedAway))
        // A continuous x in [3, 10] gets the implied bound as it is, and is crossed by the rule
        // (3 − (τ + 3r) is above 2.9999986 + τ + r·3).
        var continuousTwin = Self.drained(
            Self.problem([[0.01], [1]], rl: [-inf, -inf], ru: [0.029999985, 100], xl: [3], xu: [10]))
        continuousTwin.tighten(row: 0)
        #expect(continuousTwin.lower == [3])
        #expect(Self.near(continuousTwin.upper[0], 2.9999986000133245, within: 1e-12))
        #expect(Self.crossedByTheRule(continuousTwin.lower[0], continuousTwin.upper[0], integer: false))
        // Fixed already, the same row leaves [3, 2]: nothing is clamped back.
        var fixedAlready = Self.drained(
            Self.problem([[0.01]], rl: [-inf], ru: [0.029999985], xl: [3], xu: [3], integerColumns: [0]))
        fixedAlready.tighten(row: 0)
        #expect(fixedAlready.lower == [3] && fixedAlready.upper == [2])
        #expect(fixedAlready.queue.rows == [0])
        #expect(fixedAlready.work == 2)
        // 0.01·x ≤ 0.0299999995: x = 3 is admitted, the implied bound is 3.0000000500133246
        // and rounds to 3: [3, 3].
        let admitted = Self.problem(
            [[0.01], [1]], rl: [-inf, -inf], ru: [0.0299999995, 100], xl: [3], xu: [10], integerColumns: [0])
        #expect(Self.admits([3], on: admitted))
        var keptAt3 = Self.drained(admitted)
        #expect(
            Self.near(
                keptAt3.impliedBounds(row: 0, entry: admitted.aT.range(ofColumn: 0).lowerBound).upper,
                3.0000000500133246, within: 1e-12))
        keptAt3.tighten(row: 0)
        #expect(keptAt3.lower == [3] && keptAt3.upper == [3])
        #expect(keptAt3.queue.rows == [1, 0])
        #expect(keptAt3.work == 3)
        // 0.01·x ≤ 0.025 implies x ≤ 2.5000001000111043: [3, 2].
        var clearlyBelow = Self.drained(
            Self.problem([[0.01], [1]], rl: [-inf, -inf], ru: [0.025, 100], xl: [3], xu: [10], integerColumns: [0]))
        clearlyBelow.tighten(row: 0)
        #expect(clearlyBelow.lower == [3])
        #expect(clearlyBelow.upper == [2])
        #expect(clearlyBelow.queue.rows == [1, 0])
        // The mirror image on the lower side: 0.01·x ≥ 0.070000015 and 0.01·x ≥ 0.075 with x
        // an integer in [0, 7] give [8, 7].
        for side in [0.070000015, 0.075] {
            var roundedUp = Self.drained(
                Self.problem([[0.01]], rl: [side], ru: [inf], xl: [0], xu: [7], integerColumns: [0]))
            roundedUp.tighten(row: 0)
            #expect(roundedUp.lower == [8] && roundedUp.upper == [7])
            #expect(roundedUp.queue.rows == [0])
            #expect(roundedUp.work == 2)
        }
        // An integer x in [3, 10] with the row x ≤ 2.9999999: with its allowance the bound is
        // 3.000000000013325, 3 to within rounding, and rounds to 3: x stays at 3. 3 lies
        // strictly inside the implied value, so the row is queued for itself.
        let at3 = Self.problem([[1]], rl: [-inf], ru: [2.9999999], xl: [3], xu: [10], integerColumns: [0])
        #expect(Self.admits([3], on: at3))
        var stays = Self.drained(at3)
        stays.tighten(row: 0)
        #expect(stays.lower == [3] && stays.upper == [3])
        #expect(stays.queue.rows == [0])
        #expect(stays.work == 2)

        // An integer bound of zero is +0, never −0 (ceil(0 − 1e-6) is −0 in doubles): given,
        // x in [0, 5], and implied, x ≥ 0 on x in [−5, 5] (implied −1.0000000000111034e-07,
        // ceil(· − 1e-6) = −0).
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
        // twice. 0.5 ≤ x − x ≤ 1 with x in [0, 10], stored as the two entries +1 and −1:
        // entry +1 gives x ≥ 0.49999979999777927, entry −1 (against x as just set) gives
        // x ≤ 9.500000200108813. With the row's own 2 entries that is 6. The row is queued for
        // itself.
        let cancelling = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, -1]), c: [0],
            xl: [0], xu: [10], rl: [0.5], ru: [1])
        var twice = Self.drained(cancelling)
        twice.tighten(row: 0)
        #expect(Self.near(twice.lower[0], 0.49999979999777927, within: 1e-15))
        #expect(Self.near(twice.upper[0], 9.500000200108813, within: 1e-14))
        #expect(twice.work == 6)
        #expect(twice.queue.rows == [0])
        // x + x ≤ 6 with x in [0, 10] changes the column through its first entry only: 2 + 2,
        // and the row is queued once.
        let summed = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 1]), c: [0],
            xl: [0], xu: [10], rl: [-inf], ru: [6])
        var once = Self.drained(summed)
        once.tighten(row: 0)
        #expect(Self.near(once.upper[0], 6.0000002000266495, within: 1e-14))
        #expect(once.work == 4)
        #expect(once.queue.rows == [0])
        #expect(once.queue.count == 1)

        // 1·x + 5·x ≤ 5.9999993, stored as two entries of one continuous x in [1, 10]. The
        // rule admits x = 0.9999999 (6·0.9999999 = 5.9999994 is within τ + r·6 of the side,
        // and 0.9999999 within τ + r of the lower bound). Each entry's E′ keeps the other
        // entry. Entry 1 sees 5·x at the lower bound 1, in L′ and in E′ = (1 + 3r + γ₂)·τ·
        // (1 + 5) + (3r + γ₂)·5: x ≤ 0.9999999000377514, past the lower bound 1, taken.
        // Entry 5 sees 1·x at 1 and implies about 0.9999999000000003, better by 3.7e-11: not
        // more than the threshold 1e-3, and the range is negative, so it is refused. The
        // bounds end at [1, 0.9999999000377514], and the point lies within τ + r·abs(bound)
        // of both. Work: the row's 2 entries and the column's 2; the row is queued for itself.
        let fiveTimes = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 5]), c: [0],
            xl: [1], xu: [10], rl: [-inf], ru: [5.9999993])
        #expect(Self.admits([0.9999999], on: fiveTimes))
        var shared = Self.drained(fiveTimes)
        shared.tighten(row: 0)
        #expect(shared.lower == [1])
        #expect(Self.near(shared.upper[0], 0.9999999000377514, within: 1e-15))
        let point = 0.9999999
        #expect(point >= shared.lower[0] - (Self.tau + Self.roundoff * Swift.abs(shared.lower[0])))
        #expect(point <= shared.upper[0] + (Self.tau + Self.roundoff * Swift.abs(shared.upper[0])))
        #expect(!Self.crossedByTheRule(shared.lower[0], shared.upper[0], integer: false))
        #expect(shared.queue.rows == [0])
        #expect(shared.work == 4)
        var sharedPropagated = LinearPropagator(fiveTimes)
        #expect(sharedPropagated.propagate(workLimit: .max) == .consistent)
        #expect(sharedPropagated.lower == [1])
        #expect(Self.near(sharedPropagated.upper[0], 0.9999999000377514, within: 1e-15))
        #expect(sharedPropagated.work == 6)

        // A negative feasibility tolerance, τ = −0.5. E's τ part is (1 − 3r − γ_i)·τ·S, never
        // below τ·S (the factor 1 + 3r + γ_i would make the negative τ more negative still),
        // and S = u_i: at τ < 0 a continuous column has no room in E.
        //   x ≤ 1 with x continuous in [0, 10]: the rule admits x in [0.5, 0.5000000000011102]
        //   (the column asks x ≥ 0 + 0.5, the row x ≤ 1 − 0.5 + r·x). E′ = (1 − 3r − γ₁)·(−0.5)
        //   + 4·2⁻¹⁰⁷⁴ = −0.499999999996669, and the widening gives x ≤ 0.5000000000055518
        //   (with the factor 1 + 3r + γ₁, 0.49999999999888967, which excludes x = 0.5).
        var negative = Tolerances()
        negative.primalFeasibility = -0.5
        let single = Self.oneRow([1], rl: -inf, ru: 1, xl: [0], xu: [10])
        #expect(Self.admits([0.5000000000011102], on: single, feasibility: -0.5))
        #expect(!Self.admits([Double(0.5000000000011102).nextUp], on: single, feasibility: -0.5))
        let negativeBound = LinearPropagator(single, tolerances: negative).impliedBounds(row: 0, entry: 0).upper
        #expect(negativeBound >= 0.5000000000011102)
        #expect(Self.near(negativeBound, 0.5000000000055518, within: 1e-15))
        //   One `tighten` of x + y ≤ 2.5 with x and y continuous in [0, 10]: the point
        //   (1.5000000000044411, 0.5) is admitted, with the largest x (and its mirror). Each
        //   entry's E′ gives the other column no room, its lower bound 0 one that `tighten`
        //   could have set, and the bound is 2.5 − 0.5 widened: 2.0000000000122142 for both
        //   (with τ·abs(a_ij) for the other column, 1.5000000000133245; with the factor
        //   1 + 3r + γ₂ as well, 1.5000000000000002). Each column changes: 2 + 1 + 1.
        let pairRow = Self.oneRow([1, 1], rl: -inf, ru: 2.5, xl: [0, 0], xu: [10, 10])
        #expect(Self.admits([1.5000000000044411, 0.5], on: pairRow, feasibility: -0.5))
        #expect(!Self.admits([Double(1.5000000000044411).nextUp, 0.5], on: pairRow, feasibility: -0.5))
        var negativePair = Self.drained(pairRow, tolerances: negative)
        negativePair.tighten(row: 0)
        #expect(negativePair.lower == [0, 0])
        #expect(negativePair.upper.allSatisfy { $0 >= 1.5000000000044411 })
        #expect(negativePair.upper.allSatisfy { Self.near($0, 2.0000000000122142, within: 1e-15) })
        #expect(negativePair.queue.isEmpty)
        #expect(negativePair.work == 4)

        // An infinite coefficient offers no bound: ∞·x0 + x1 ≤ 1 with x0 in [0, 5] and x1 in
        // [0, 1], x0 an integer or continuous, and the same with −∞. The rule admits (1, 0) and
        // (5, 1) (the row's slack is ∞) and rejects (0, 0) (∞·0 = NaN). The quotient from the
        // entry would be 5e-324, giving x0 the bounds [0, 0] or [0, 5e-324]; now x0 keeps 5,
        // and x1 gets nothing either (its E′ is +∞, the other entry's term counted). Nothing
        // changes: the row's 2 entries.
        for coefficient in [inf, -inf] {
            for integerColumns in [[Int32(0)], []] {
                let infinite = Self.oneRow(
                    [coefficient, 1], rl: -inf, ru: 1, xl: [0, 0], xu: [5, 1], integerColumns: integerColumns)
                #expect(Self.admits([5, 1], on: infinite))
                #expect(!Self.admits([0, 0], on: infinite))
                var untouched = Self.drained(infinite)
                untouched.tighten(row: 0)
                #expect(untouched.lower == [0, 0], "\(coefficient) \(integerColumns)")
                #expect(untouched.upper == [5, 1], "\(coefficient) \(integerColumns)")
                #expect(untouched.queue.isEmpty)
                #expect(untouched.work == 2)
            }
        }
    }

    /// The allowance has a term for the rule's own sums in doubles, γ_i (§8.2, H-A of the
    /// review of the first fix): rows long enough for the rule's rounding to matter; an
    /// absolute term (n_i + 3)·2⁻¹⁰⁷⁴ for the rule's products that underflow; and at τ = 0 a τ
    /// part of 0 whatever S′, where the double S′ overflows (D-U).
    @Test func theAllowanceCoversTheRulesOwnSums() {
        let inf = Double.infinity

        // x0 + 0.0625·(x1 + … + x24000) ≤ 2⁴⁹ − 1250, x0 an integer in [0, 2⁵⁰] (the first
        // column), x1 … x24000 integers in [1, 2]. The rule sums the point (2⁴⁹, 1, …, 1) in
        // doubles from x0 on: each + 0.0625 is a tie at 2⁴⁹ and rounds back, the activity is
        // 2⁴⁹, and 2⁴⁹ is within r·2⁴⁹ = 1250.9 of the side: admitted. Without x0 the row is
        // at least 1500, and E′ = τ + (3r + γ)·1500 = 1.14e-7: the numerator is N = 2⁴⁹ − 2750.
        // Widened by 2r·abs(N) = 2.5e3 alone it gives 2⁴⁹ − 250, which cuts the point off;
        // with γ = 24004·2⁻⁵³ the widening is 4.0e3 and keeps it: x0 ≤ 562949953422562.4,
        // rounded to 2⁴⁹ + 1250.
        let m = 24000
        let tall = Self.oneRow(
            [1] + [Double](repeating: 0.0625, count: m), rl: -inf, ru: 0x1p49 - 1250,
            xl: [0] + [Double](repeating: 1, count: m), xu: [0x1p50] + [Double](repeating: 2, count: m),
            integerColumns: (0...Int32(m)).map { $0 })
        #expect(Self.admits([0x1p49] + [Double](repeating: 1, count: m), on: tall))
        var bounded = LinearPropagator(tall)
        let firstEntry = tall.aT.range(ofColumn: 0).first { tall.aT.rowIndex[$0] == 0 }!
        #expect(Self.near(bounded.rowAllowance(row: 0, atMinimum: true, without: firstEntry), 1.1398947624503507e-07, within: 1e-15))
        #expect(Self.near(bounded.impliedBounds(row: 0, entry: firstEntry).upper, 562949953422562.4, within: 0.5))
        #expect(bounded.propagate(workLimit: .max) == .consistent)
        #expect(bounded.upper[0] >= 0x1p49)
        #expect(bounded.upper[0] == 0x1p49 + 1250)
        #expect(bounded.lower[0] == 0)
        #expect(bounded.lower[1...].allSatisfy { $0 == 1 } && bounded.upper[1...].allSatisfy { $0 == 2 })
        // The row twice (x0 queues it again: 2⁴⁹ + 1250 lies strictly inside the implied
        // value) and the column x0 once: 24001 + 1 + 24001.
        #expect(bounded.work == 48003)

        // 2⁴⁰·x0 + 2⁻¹³·(x1 + … + x41000) ≤ 0x1.fffffffffb1e0p+39 = 2⁴⁰ − 2.44140625, every
        // column an integer in [1, 2]. The point of ones is admitted: the rule's sum from 2⁴⁰
        // on loses each 2⁻¹³ to a tie and comes to 2⁴⁰, within τ + r·(2⁴⁰ + 5.0049) of the
        // side (r·2⁴⁰ = 2.44140625 exactly). The
        // outward minimum is 2⁴⁰ + 5.0049 (the exact sum), above the side by 7.4: without γ,
        // E = 7.3 and the row test reports the row; with γ = 41004·2⁻⁵³, E = 12.3 and it does
        // not. x0 is held at 1, the rest keep [1, 2]; the row twice and the column once.
        let n = 41000
        let wide = Self.oneRow(
            [0x1p40] + [Double](repeating: 0x1p-13, count: n), rl: -inf, ru: 0x1.fffffffffb1e0p+39,
            xl: [Double](repeating: 1, count: n + 1), xu: [Double](repeating: 2, count: n + 1),
            integerColumns: (0...Int32(n)).map { $0 })
        #expect(wide.ru[0] == 0x1p40 - 2.44140625)
        #expect(Self.admits([Double](repeating: 1, count: n + 1), on: wide))
        var tested = LinearPropagator(wide)
        #expect(Self.near(tested.rowAllowance(row: 0, atMinimum: true, without: nil), 12.329589943885038, within: 1e-6))
        #expect(tested.propagate(workLimit: .max) == .consistent)
        #expect(tested.lower.allSatisfy { $0 == 1 })
        #expect(tested.upper[0] == 1 && tested.upper[1...].allSatisfy { $0 == 2 })
        #expect(tested.work == 82003)

        // At a feasibility tolerance of 0 the rule's products can fall below 2⁻¹⁰²² and round
        // by up to 2⁻¹⁰⁷⁵, which no relative term covers; the absolute term does.
        //   0.2·x ≤ 0 with x continuous in [0, ∞): the rule rounds 0.2·1e-323 to 0 and admits
        //   x = 1e-323 (not 1.5e-323). E′ = 4·2⁻¹⁰⁷⁴, the widening and the quotient by 0.2,
        //   each stepped up, give x ≤ 26·2⁻¹⁰⁷⁴ (without the absolute term x ≤ 0).
        var zero = Tolerances()
        zero.primalFeasibility = 0
        let tiny = Double.leastNonzeroMagnitude
        let fifth = Self.oneRow([0.2], rl: -inf, ru: 0, xl: [0], xu: [inf])
        #expect(Self.admits([1e-323], on: fifth, feasibility: 0))
        #expect(!Self.admits([1.5e-323], on: fifth, feasibility: 0))
        var underflow = Self.drained(fifth, tolerances: zero)
        underflow.tighten(row: 0)
        #expect(underflow.upper[0] >= 1e-323)
        #expect(underflow.upper[0] == 26 * tiny)
        #expect(underflow.lower == [0])
        #expect(underflow.work == 2)
        //   d·x ≤ 0 with d = 2⁻¹⁰⁷⁴ and x in [0, 1]: d·0.5 rounds to 0 (a tie to even), so
        //   x = 0.5 is admitted. The implied bound, 4·2⁻¹⁰⁷⁴/d widened, is above 1: the upper
        //   bound stays 1, and nothing changes.
        let subnormal = Self.oneRow([tiny], rl: -inf, ru: 0, xl: [0], xu: [1])
        #expect(Self.admits([0.5], on: subnormal, feasibility: 0))
        var untouched = Self.drained(subnormal, tolerances: zero)
        untouched.tighten(row: 0)
        #expect(untouched.upper[0] >= 0.5)
        #expect(untouched.upper == [1])
        #expect(untouched.work == 1)
        //   0.5·x ≤ 0 with x in [0, 1]: 0.5·2⁻¹⁰⁷⁴ rounds to 0, so x = 5e-324 is admitted (not
        //   1e-323); the upper bound is 11·2⁻¹⁰⁷⁴.
        let halfRow = Self.oneRow([0.5], rl: -inf, ru: 0, xl: [0], xu: [1])
        #expect(Self.admits([tiny], on: halfRow, feasibility: 0))
        #expect(!Self.admits([2 * tiny], on: halfRow, feasibility: 0))
        var halved = Self.drained(halfRow, tolerances: zero)
        halved.tighten(row: 0)
        #expect(halved.upper[0] >= tiny)
        #expect(halved.upper[0] == 11 * tiny)

        // At τ = 0 the τ part is 0 whatever S′ (D-U), in `tighten`'s running sums too.
        //   1e308·x0 + 1e308·x1 ≤ 1 with x0 continuous in [0, ∞) and x1 continuous in
        //   [0, 1e-300]: the running S = 1 + 2·10³⁰⁸ overflows, and less the entry's own 1e308
        //   it stays +∞, where 0·∞ would make E′ NaN (x0 kept +∞ at a work of 2). With the τ part
        //   0, E′ is 5·2⁻¹⁰⁷⁴ and x0 gets 1.000000000004442e-308, the value of `impliedBounds`;
        //   the largest admitted x0 is 1.00000000000222e-308 (x1 = 0: 1e308·x0 within r·1e308·x0
        //   of 1). x1's implied bound, about 1e-308, improves on 1e-300 by less than the
        //   continuous threshold: it stays [0, 1e-300]. Work: the row's 2 and x0's 1.
        let huge = Self.oneRow([1e308, 1e308], rl: -inf, ru: 1, xl: [0, 0], xu: [inf, 1e-300])
        #expect((1 + 1e308 + 1e308) == inf && (1 + 1e308).isFinite)
        #expect(Self.admits([1.00000000000222e-308, 0], on: huge, feasibility: 0))
        #expect(!Self.admits([(1.00000000000222e-308).nextUp, 0], on: huge, feasibility: 0))
        var overflowing = Self.drained(huge, tolerances: zero)
        #expect(overflowing.impliedBounds(row: 0, entry: 0).upper == 1.000000000004442e-308)
        overflowing.tighten(row: 0)
        #expect(overflowing.upper[0] >= 1.00000000000222e-308)
        #expect(overflowing.upper[0] == 1.000000000004442e-308)
        #expect(overflowing.lower == [0, 0] && overflowing.upper[1] == 1e-300)
        #expect(overflowing.work == 3)
    }

    @Test func aRefusedSideIsOfferedAgainAfterTheOtherMoves() {
        let inf = Double.infinity

        // 0.05 ≤ x ≤ 1 with x continuous in [0, 100]. The lower side is offered first:
        // 0.0499999 improves by 0.05, not more than 1e-3·max(1, 100) = 0.1, refused. The upper
        // side: 1.0000001 improves by 99, taken, and the range is now 1. The lower side once
        // more: taken. One call gives [0.05 − 1e-7, 1 + 1e-7] to 1e-11:
        // [0.04999989999977793, 1.0000001000044416]. The column changed once: the row's 1
        // entry and the column's 2.
        let ranged = Self.problem([[1], [1]], rl: [0.05, -inf], ru: [1, 1000], xl: [0], xu: [100])
        var once = Self.drained(ranged)
        once.tighten(row: 0)
        #expect(Self.near(once.lower[0], 0.05 - 1e-7, within: 1e-11))
        #expect(Self.near(once.upper[0], 1 + 1e-7, within: 1e-11))
        #expect(Self.near(once.lower[0], 0.04999989999977793, within: 1e-15))
        #expect(Self.near(once.upper[0], 1.0000001000044416, within: 1e-15))
        #expect(once.queue.rows == [1])
        #expect(once.work == 3)
        #expect(Self.activityIsCurrent(once))
        // A second call has nothing left to do.
        #expect(once.nextRow() == 1)
        let settled = (once.lower, once.upper)
        once.tighten(row: 0)
        #expect(once.lower == settled.0 && once.upper == settled.1)
        #expect(once.queue.isEmpty)
        #expect(once.work == 4)

        // x = 5000003 with x integer in [5000000, 5000010]. The implied bounds are
        // 5000002.999977692 and 5000003.000022308. Lower side: rounded, 5000003 improves by 3,
        // not more than 1e-6·5000000 = 5 and less than the range 10: refused. Upper side:
        // 5000003 improves by 7, more than 5.00001: taken, and the range is 3. The lower side
        // once more: it reaches the other bound, taken. The column is fixed by one call. Both
        // integers lie strictly inside the implied values with the allowance, so the row is
        // queued for itself (the first rule, without the allowance, did not queue it).
        let equation = Self.problem(
            [[1]], rl: [5_000_003], ru: [5_000_003], xl: [5_000_000], xu: [5_000_010], integerColumns: [0])
        var fixed = Self.drained(equation)
        fixed.tighten(row: 0)
        #expect(fixed.lower == [5_000_003])
        #expect(fixed.upper == [5_000_003])
        #expect(fixed.queue.rows == [0])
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
        //   call 1: u ≤ 10/3 + …, rounded down to 3, and v ≥ 0.5 − …, rounded up to 1:
        //           strictly inside, the row is queued again.
        //   call 2: u ≤ 8/3 + …, rounded down to 2, and v ≥ 2 − …, rounded up to 2 (inside
        //           the implied value with the allowance): queued again.
        //   call 3: nothing changes, and the row is not queued.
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

        // 2x + 3y ≤ 6 over integers in [0, 10] gives x ≤ 3 and y ≤ 2, and both lie strictly
        // inside their implied values with the allowance (3.0000000500133246 for x): the row
        // is queued. (The first rule had no allowance: 3 was the implied value itself and the
        // row was not queued; this assertion is rewritten.)
        let exact = Self.problem([[2, 3]], rl: [-inf], ru: [6], xl: [0, 0], xu: [10, 10], integerColumns: [0, 1])
        var unrounded = Self.drained(exact)
        #expect(
            Self.near(
                unrounded.impliedBounds(row: 0, entry: exact.aT.range(ofColumn: 0).lowerBound).upper,
                3.0000000500133246, within: 1e-12))
        unrounded.tighten(row: 0)
        #expect(unrounded.upper == [3, 2])
        #expect(unrounded.queue.rows == [0])
        #expect(unrounded.work == 4)

        // A bound rounded outward, to the integer it is within the tolerance of, does not
        // queue the row; one rounded inward does. On an integer x in [0, 10]:
        //   x ≤ 2.9999995: implied 2.999999600013324, floor(· + 1e-6) = 3, outside: not queued
        //   x ≥ 3.0000005: implied 3.0000003999866753, ceil(· − 1e-6) = 3, outside: not queued
        //   x ≥ 3.0000001: implied 2.999999999986675, ceil(· − 1e-6) = 3, inside: queued
        //   x ≤ 2.9999999: implied 3.000000000013325, floor(· + 1e-6) = 3, inside: queued
        // (The first rule queued none of the four; x ≤ 2.9999999 is rewritten. The second
        // and the third are the lower side the review asked for.)
        let cases: [(rl: Double, ru: Double, implied: Double, lowerSide: Bool, queued: Bool)] = [
            (-inf, 2.9999995, 2.999999600013324, false, false),
            (3.0000005, inf, 3.0000003999866753, true, false),
            (3.0000001, inf, 2.999999999986675, true, true),
            (-inf, 2.9999999, 3.000000000013325, false, true),
        ]
        for item in cases {
            let lp = Self.problem([[1]], rl: [item.rl], ru: [item.ru], xl: [0], xu: [10], integerColumns: [0])
            var one = Self.drained(lp)
            let bounds = one.impliedBounds(row: 0, entry: 0)
            #expect(Self.near(item.lowerSide ? bounds.lower : bounds.upper, item.implied, within: 1e-12))
            one.tighten(row: 0)
            #expect(item.lowerSide ? one.lower == [3] && one.upper == [10] : one.lower == [0] && one.upper == [3])
            #expect(one.queue.rows == (item.queued ? [0] : []), "rl \(item.rl), ru \(item.ru)")
            #expect(one.work == 2)
        }

        // A continuous column is not rounded and never queues the row for itself:
        // 3u + 2v = 10 over reals in [0, 5] gives u ≤ 3.3333334333481393 and nothing else.
        let real = Self.problem([[3, 2]], rl: [10], ru: [10], xl: [0, 0], xu: [5, 5])
        var continuous = Self.drained(real)
        continuous.tighten(row: 0)
        #expect(Self.near(continuous.upper[0], 3.3333334333481393, within: 1e-14))
        #expect(continuous.upper[1] == 5)
        #expect(continuous.lower == [0, 0])
        #expect(continuous.queue.isEmpty)
        #expect(continuous.work == 3)
    }

    /// Whether tightening any row once more changes no bound and queues nothing: what
    /// `.consistent` promises.
    private static func isAtAFixedPoint(_ propagator: LinearPropagator) -> Bool {
        var again = propagator
        for row in 0..<propagator.lp.m {
            again.tighten(row: row)
            if !sameBits(again.lower, propagator.lower) || !sameBits(again.upper, propagator.upper)
                || !again.queue.isEmpty
            {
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
        //   row 2: a ≤ 5 + τ…, taken; row 0 queued.                    work 4 + 1 + 2 = 7
        //   row 0: b ≤ a + 2τ…, taken; row 1 queued.                   work 7 + 2 + 2 = 11
        //   row 1: c ≤ b + 2τ…, taken; c is in no other row.           work 11 + 2 + 1 = 14
        // Each bound carries the allowance of its row on top of the one before:
        // 5.000000100022207, 5.000000300077725, 5.000000500133243.
        let chain = Self.problem(
            [[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl: [0, 0, -inf], ru: [inf, inf, 5], xl: [0, 0, 0],
            xu: [100, 100, 100])
        let ends = [5.000000100022207, 5.000000300077725, 5.000000500133243]
        var propagator = LinearPropagator(chain)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == [0, 0, 0])
        for j in 0..<3 {
            #expect(Self.near(propagator.upper[j], ends[j], within: 1e-14))
        }
        #expect(propagator.queue.isEmpty)
        #expect(propagator.work == 14)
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
        #expect(stepped.upper == propagator.upper)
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

        // 0.05 ≤ x ≤ 1 with x continuous in [0, 100]: one call of `tighten` gives
        // [0.04999989999977793, 1.0000001000044416] (the lower side is offered again after
        // the upper one moved), so the queue is empty after the one row. Work: 1 + 1.
        let ranged = Self.problem([[1]], rl: [0.05], ru: [1], xl: [0], xu: [100])
        var narrowed = LinearPropagator(ranged)
        #expect(narrowed.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(narrowed.lower[0], 0.04999989999977793, within: 1e-15))
        #expect(Self.near(narrowed.upper[0], 1.0000001000044416, within: 1e-15))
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

        // The row test's boundary is E itself. An integer x fixed at 3 and x ≤ 3 − f·E, with
        // E = τ·(1 + 3r + γ₁) + (3r + γ₁)·3 + 4·2⁻¹⁰⁷⁴ = 1.0001998534737711e-7 (x is integer:
        // no continuous entry adds to τ·u; the absolute term moves E one ulp up). At f = 0.99 the rule admits x = 3 and the row
        // passes (then is tightened: nothing new, 1); at f = 1.01 it does not, and the row
        // is reported before anything is done.
        let atE = Self.problem([[1]], rl: [-inf], ru: [2.9999999009802143], xl: [3], xu: [3], integerColumns: [0])
        let allowance = LinearPropagator(atE).rowAllowance(row: 0, atMinimum: true, without: nil)
        #expect(Self.near(allowance, 1.0001998534737711e-7, within: 1e-21))
        #expect(Self.near(3 - 0.99 * allowance, 2.9999999009802143, within: 1e-15))
        #expect(Self.admits([3], on: atE))
        var inside = LinearPropagator(atE)
        #expect(inside.propagate(workLimit: .max) == .consistent)
        #expect(inside.lower == [3] && inside.upper == [3])
        #expect(inside.work == 1)
        let pastE = Self.problem([[1]], rl: [-inf], ru: [2.999999898979815], xl: [3], xu: [3], integerColumns: [0])
        #expect(Self.near(3 - 1.01 * allowance, 2.999999898979815, within: 1e-15))
        #expect(!Self.admits([3], on: pastE))
        var outside = LinearPropagator(pastE)
        #expect(outside.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(outside.work == 0)

        // x ≤ 1 with x continuous in [lo, 2]. The row's E is (1 + 3r + γ₁)·τ·(1 + 1) +
        // (3r + γ₁)·lo, about 2τ: the minimum lo is compared with 1 + 2τ, not 1 + τ, since
        // x itself may lie τ below lo. At lo = 1 + 5e-8 and at lo = 1 + 2e-7 the row passes
        // and is tightened to x ≤ 1.0000001000044416 (the column keeps room: x = 1.0000001 is
        // admitted at lo = 1 + 2e-7; the first rule reported that problem infeasible, and
        // fixed the first at 1 + 5e-8: both rewritten); at lo = 1 + 3e-7 it fails.
        for lo in [1 + 5e-8, 1 + 2e-7] {
            let barely = Self.problem([[1]], rl: [-inf], ru: [1], xl: [lo], xu: [2])
            var tolerated = LinearPropagator(barely)
            #expect(tolerated.propagate(workLimit: .max) == .consistent)
            #expect(tolerated.lower == [lo])
            #expect(Self.near(tolerated.upper[0], 1.0000001000044416, within: 1e-15))
            #expect(tolerated.work == 2)
        }
        #expect(Self.admits([1.0000001], on: Self.problem([[1]], rl: [-inf], ru: [1], xl: [1 + 2e-7], xu: [2])))
        var refused = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [1], xl: [1 + 3e-7], xu: [2]))
        #expect(refused.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(refused.work == 0)
        // The same from below: x ≥ 1 with x in [0, up], up = 1 − 5e-8 and 1 − 2e-7 pass, with
        // x ≥ 0.9999998999955586; 1 − 3e-7 fails.
        for up in [1 - 5e-8, 1 - 2e-7] {
            var toleratedBelow = LinearPropagator(Self.problem([[1]], rl: [1], ru: [inf], xl: [0], xu: [up]))
            #expect(toleratedBelow.propagate(workLimit: .max) == .consistent)
            #expect(Self.near(toleratedBelow.lower[0], 0.9999998999955586, within: 1e-15))
            #expect(toleratedBelow.upper == [up])
        }
        #expect(Self.admits([0.9999999], on: Self.problem([[1]], rl: [1], ru: [inf], xl: [0], xu: [1 - 2e-7])))
        var refusedBelow = LinearPropagator(Self.problem([[1]], rl: [1], ru: [inf], xl: [0], xu: [1 - 3e-7]))
        #expect(refusedBelow.propagate(workLimit: .max) == .infeasible(row: 0))
        // The tolerance is the propagator's: with 1e-3, x in [1.0005, 2] passes x ≤ 1 and is
        // tightened to x ≤ 1.0010000000044528; with the default it fails.
        var loose = Tolerances()
        loose.primalFeasibility = 1e-3
        let half = Self.problem([[1]], rl: [-inf], ru: [1], xl: [1.0005], xu: [2])
        var lenient = LinearPropagator(half, tolerances: loose)
        #expect(lenient.propagate(workLimit: .max) == .consistent)
        #expect(lenient.lower == [1.0005])
        #expect(Self.near(lenient.upper[0], 1.0010000000044528, within: 1e-15))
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
        // Finite bounds that cross by more than the rule's allowance, on a continuous column:
        // x in [2, 1].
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
        // x ≥ ceil(0.5 − …) = 1 and then x ≤ floor(0.5 + …) = 0: no integer is left, and the
        // row that crossed the bounds is reported. Work: its 1 entry and the column's 1.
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
        //   row 1: activity [0, 2] holds 1, so it passes its test. Tightened: x ≥ ceil(0.5 −
        //          …) = 1, then x ≤ floor(0.5 + …) = 0: set, and x is in [1, 0].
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

        // Rows whose own sides leave nothing between them, by more than 2τ·u_i + 2r·(abs(rl)
        // + abs(ru)) + 2·ulp(max(abs(rl), abs(ru))). The activity test cannot see it while
        // the columns have room. Each is reported before the queue, with no bound changed and
        // no work done.
        //   1e7 + 0.5 ≤ x ≤ 1e7 + 0.4, x in [1e7, 1e7 + 1]: 0.1 apart, against 2e-7 + 8.9e-5.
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

        // Sides less than 2τ apart are no contradiction: the rule moves each by τ·u_i.
        // 0.50000005 ≤ x ≤ 0.5 and 0.50000015 ≤ x ≤ 0.5 with x in [0, 1] are `.consistent`,
        // with x in [0.49999995, 0.5000001] and in [0.50000005, 0.5000001] to 1e-11; in the
        // second x = 0.500000075 is admitted (the first rule reported it infeasible, and fixed
        // x at 0.50000005 in the first: both rewritten). 0.5000003 ≤ x ≤ 0.5 is infeasible.
        let close = Self.problem([[1]], rl: [0.50000005], ru: [0.5], xl: [0], xu: [1])
        var near = LinearPropagator(close)
        #expect(near.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(near.lower[0], 0.49999995, within: 1e-11))
        #expect(Self.near(near.upper[0], 0.5000001, within: 1e-11))
        #expect(Self.near(near.lower[0], 0.49999994999777936, within: 1e-15))
        #expect(Self.near(near.upper[0], 0.5000001000022208, within: 1e-15))
        #expect(Self.isAtAFixedPoint(near))
        let apart = Self.problem([[1]], rl: [0.50000015], ru: [0.5], xl: [0], xu: [1])
        #expect(Self.admits([0.500000075], on: apart))
        var stillNear = LinearPropagator(apart)
        #expect(stillNear.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(stillNear.lower[0], 0.50000005, within: 1e-11))
        #expect(Self.near(stillNear.upper[0], 0.5000001, within: 1e-11))
        #expect(stillNear.work == 2)
        var tooFar = LinearPropagator(Self.problem([[1]], rl: [0.5000003], ru: [0.5], xl: [0], xu: [1]))
        #expect(tooFar.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(tooFar.work == 0)

        // The boundary is 2τ·u_i (plus 2r·(abs(rl) + abs(ru)) = 4.4e-12 and two ulps).
        // ru = 0.5, x in [0, 1], u = 1: rl = 0.5 + 2e-7 and rl = 0.500000200001 (2.00001e-7
        // apart) are consistent, x = 0.5000001 admitted in both; rl = 0.50000020001 (2.0001e-7
        // apart) contradicts.
        for rl in [0.5 + 2e-7, 0.500000200001] {
            let edge = Self.problem([[1]], rl: [rl], ru: [0.5], xl: [0], xu: [1])
            #expect(Self.admits([0.5000001], on: edge))
            var atTheEdge = LinearPropagator(edge)
            #expect(atTheEdge.propagate(workLimit: .max) == .consistent, "rl \(rl)")
            #expect(Self.near(atTheEdge.upper[0], 0.5000001000022208, within: 1e-15))
        }
        var pastTheEdge = LinearPropagator(Self.problem([[1]], rl: [0.50000020001], ru: [0.5], xl: [0], xu: [1]))
        #expect(pastTheEdge.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(pastTheEdge.work == 0)
        // With u = 0.5 (the row 0.5·x, ru = 0.25) the boundary is τ: 1.00001e-7 apart is
        // consistent (x = 0.5000001000008898 is admitted), 1.0001e-7 apart contradicts.
        let halfEdge = Self.problem([[0.5]], rl: [0.250000100001], ru: [0.25], xl: [0], xu: [1])
        #expect(Self.admits([0.5000001000008898], on: halfEdge))
        var atTheHalfEdge = LinearPropagator(halfEdge)
        #expect(atTheHalfEdge.propagate(workLimit: .max) == .consistent)
        var pastTheHalfEdge = LinearPropagator(
            Self.problem([[0.5]], rl: [0.25000010001], ru: [0.25], xl: [0], xu: [1]))
        #expect(pastTheHalfEdge.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(pastTheHalfEdge.work == 0)
        // The term 2r·(abs(rl) + abs(ru)) is the rule's own r·abs(a·x) on each side:
        // 10000000.00003 ≤ x ≤ 1e7 and 10000000.00005 ≤ x ≤ 1e7 with x in [1e7 − 1, 1e7 + 1]
        // are 3e-5 and 5e-5 apart, against 2τ + 2r·2e7 = 8.9e-5: both consistent
        // (x = 10000000.000015 is admitted in the first).
        let wideSides = Self.problem([[1]], rl: [10000000.00003], ru: [1e7], xl: [1e7 - 1], xu: [1e7 + 1])
        #expect(Self.admits([10000000.000015], on: wideSides))
        var atTenMillion = LinearPropagator(wideSides)
        #expect(atTenMillion.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(atTenMillion.lower[0], 9999999.999985484, within: 1e-8))
        #expect(Self.near(atTenMillion.upper[0], 10000000.000044515, within: 1e-8))
        var fartherApart = LinearPropagator(
            Self.problem([[1]], rl: [10000000.00005], ru: [1e7], xl: [1e7 - 1], xu: [1e7 + 1]))
        #expect(fartherApart.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(fartherApart.lower[0], 10000000.000005485, within: 1e-8))

        // The term 2·ulp is the rule's own rounding of rl − slack and ru + slack (H-F of the
        // review): 0.5000000505022205 ≤ 0.5·x1 − 0.25·x2 ≤ 0.4999999504977796 with x1
        // continuous in [−1.499999999, ∞) and x2 an integer in [−3, −2]. The point
        // (−0.499999999, −3) is admitted; without the term the sides test reports the row.
        let ulps = Self.problem(
            [[0.5, -0.25]], rl: [0.5000000505022205], ru: [0.4999999504977796], xl: [-1.499999999, -3],
            xu: [inf, -2], integerColumns: [1])
        #expect(Self.admits([-0.499999999, -3], on: ulps))
        let gap = ulps.rl[0] - ulps.ru[0]
        let withoutUlps = 2 * Self.tau * 0.5 + 2 * Self.roundoff * (ulps.rl[0] + ulps.ru[0])
        #expect(gap > withoutUlps)
        var keptByTheUlps = LinearPropagator(ulps)
        let verdict = keptByTheUlps.propagate(workLimit: .max)
        #expect(verdict != .infeasible(row: 0) && verdict == .consistent)
        #expect(Self.near(keptByTheUlps.lower[0], -0.49999999900777264, within: 1e-15))
        #expect(Self.near(keptByTheUlps.upper[0], 1.0022211949278876e-09, within: 1e-15))
        #expect(keptByTheUlps.lower[1] == -3 && keptByTheUlps.upper[1] == -2)
        #expect(keptByTheUlps.work == 3)

        // The tolerance is the propagator's: with 1e-9 the first close row contradicts itself.
        var tight = Tolerances()
        tight.primalFeasibility = 1e-9
        var refused = LinearPropagator(close, tolerances: tight)
        #expect(refused.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(refused.work == 0)

        // A NaN side is no side and contradicts nothing: NaN ≤ x ≤ 0.4 and 0.6 ≤ x ≤ NaN on
        // x in [0, 1] are x ≤ 0.4 and x ≥ 0.6, each alone, with the allowance:
        // x ≤ 0.4000001000017766 and x ≥ 0.599999899997335.
        var upperOnly = LinearPropagator(Self.problem([[1]], rl: [.nan], ru: [0.4], xl: [0], xu: [1]))
        #expect(upperOnly.propagate(workLimit: .max) == .consistent)
        #expect(upperOnly.lower == [0])
        #expect(Self.near(upperOnly.upper[0], 0.4000001000017766, within: 1e-15))
        var lowerOnly = LinearPropagator(Self.problem([[1]], rl: [0.6], ru: [.nan], xl: [0], xu: [1]))
        #expect(lowerOnly.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(lowerOnly.lower[0], 0.599999899997335, within: 1e-15))
        #expect(lowerOnly.upper == [1])
        // An equality row contradicts nothing: 0.5 ≤ x ≤ 0.5 gives
        // [0.49999989999777933, 0.5000001000022208].
        var equal = LinearPropagator(Self.problem([[1]], rl: [0.5], ru: [0.5], xl: [0], xu: [1]))
        #expect(equal.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(equal.lower[0], 0.49999989999777933, within: 1e-15))
        #expect(Self.near(equal.upper[0], 0.5000001000022208, within: 1e-15))
    }

    /// `lp` with its rows in the given order: row i of the result is row `order[i]` of `lp`.
    private static func reordered(_ lp: CompiledLP, _ order: [Int]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in order.enumerated() {
            for p in lp.aT.range(ofColumn: row) {
                entries.append((i, Int(lp.aT.rowIndex[p]), lp.aT.values[p]))
            }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: lp.n, entries), c: lp.c, xl: lp.xl, xu: lp.xu,
            rl: order.map { lp.rl[$0] }, ru: order.map { lp.ru[$0] }, integerColumns: lp.integerColumns)
    }

    /// The first rule called these problems infeasible in one order of their rows and
    /// consistent in the other (R1 of the review): a threshold or a clamp, not the rule,
    /// decided.
    @Test func theVerdictDoesNotDependOnTheOrderOfTheRows() {
        let inf = Double.infinity

        // A: 1e-3·x ≤ 3e-3 − 5e-8, B: x ≥ 3 (a row), x continuous in [0, 10]. x = 3 misses A
        // by 5e-8 against its allowance τ·1e-3: no point is admitted.
        //   A, B: A gives x ≤ 2.999950100013324; B then fails its test.
        //   B, A: B gives x ≥ 2.9999998999866757; A then fails its test (the first rule fixed
        //         x at 3 by a clamp and called it consistent).
        let continuous = Self.problem([[1e-3], [1]], rl: [-inf, 3], ru: [3e-3 - 5e-8, inf], xl: [0], xu: [10])
        #expect(!Self.admits([3], on: continuous) && !Self.admits([2.99995], on: continuous))
        var ab = LinearPropagator(continuous)
        #expect(ab.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(Self.near(ab.upper[0], 2.999950100013324, within: 1e-14))
        #expect(ab.work == 3)
        var ba = LinearPropagator(Self.reordered(continuous, [1, 0]))
        #expect(ba.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(Self.near(ba.lower[0], 2.9999998999866757, within: 1e-14))
        #expect(ba.upper == [10])
        #expect(ba.work == 3)

        // A: 0.01·x ≤ 0.029999985, B: x ≥ 3, x an integer in [0, 10]. x = 3 is not admitted.
        //   A, B: A gives x ≤ 2; B fails.        B, A: B gives x ≥ 3; A fails.
        let integer = Self.problem(
            [[0.01], [1]], rl: [-inf, 3], ru: [0.029999985, inf], xl: [0], xu: [10], integerColumns: [0])
        #expect(!Self.admits([3], on: integer))
        var abInteger = LinearPropagator(integer)
        #expect(abInteger.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(abInteger.lower == [0] && abInteger.upper == [2])
        #expect(abInteger.queue.rows == [1, 0])
        #expect(abInteger.work == 3)
        var baInteger = LinearPropagator(Self.reordered(integer, [1, 0]))
        #expect(baInteger.propagate(workLimit: .max) == .infeasible(row: 1))
        #expect(baInteger.lower == [3] && baInteger.upper == [10])
        #expect(baInteger.queue.rows == [1, 0])
        #expect(baInteger.work == 3)

        // 1000·x ≤ 300 with x continuous given as [0.3 + 5e-8, 0.3]: x = 0.3 is admitted
        // (within τ + r·0.3 of the lower bound), the bounds are kept, and it is `.consistent`.
        let given = Self.problem([[1000]], rl: [-inf], ru: [300], xl: [0.3 + 5e-8], xu: [0.3])
        #expect(Self.admits([0.3], on: given))
        var kept = LinearPropagator(given)
        #expect(kept.propagate(workLimit: .max) == .consistent)
        #expect(kept.lower == [0.3 + 5e-8] && kept.upper == [0.3])
        #expect(kept.work == 1)
    }

    @Test func theRowTestReadsOutwardActivities() {
        let inf = Double.infinity

        // The lossy row of `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow`:
        // 2⁻³⁸·x + c·y + z − c·w with y and w fixed at the same value, z fixed at z₀ and x an
        // integer in [0, 10], at a feasibility tolerance of 0. Its true minimum is exactly z₀
        // (at x = 0); the stored sum is one double above z₀ with a low part of 0, and the
        // outward one is not above z₀. The row's allowance at a tolerance of 0 is still
        // 3r·Σ abs(a_ij·b_j) = 13283.77 (the rule's r·abs(a·x) terms of y and w), so the
        // one-double gaps decide nothing and x keeps [0, 10] (2⁻³⁸·10 is far inside E):
        //   ru at the stored sum: consistent, x in [0, 10];
        //   ru at the true minimum: the same;
        //   ru two doubles below the true minimum: the same. (The first rule fixed x at 0 in
        //   the first two and called the third infeasible, "too coarse to say so": rewritten.)
        let c = 0.6063151133477824
        let fixed = 1644299513976797.0
        let z0 = -0.05942802945410417
        let step = 0x1p-38
        var exact = Tolerances()
        exact.primalFeasibility = 0
        for side in [z0.nextUp, z0, z0.nextDown.nextDown] {
            let lossy = Self.oneRow(
                [step, c, 1, -c], rl: -inf, ru: side, xl: [0, fixed, z0, fixed], xu: [10, fixed, z0, fixed],
                integerColumns: [0])
            var rigorous = LinearPropagator(lossy, tolerances: exact)
            #expect(rigorous.activity.minActivity(0) == z0.nextUp)
            #expect(rigorous.activity.minActivityBelow(0) <= z0)
            #expect(
                Self.near(
                    rigorous.rowAllowance(row: 0, atMinimum: true, without: nil), 13283.773529425804, within: 1e-8))
            #expect(Self.admits([0, fixed, z0, fixed], on: lossy, feasibility: 0))
            #expect(rigorous.propagate(workLimit: .max) == .consistent)
            #expect(rigorous.lower == [0, fixed, z0, fixed])
            #expect(rigorous.upper == [10, fixed, z0, fixed])
            #expect(rigorous.work == 4)
        }

        // 1e-12·x + 1e-12·y ≤ 8e-12 with x an integer in [−9e26, 0] and y an integer in
        // [8, 8], after `fix(x, 0)`. The point (0, 8) is admitted. Read at the nearest
        // activities the row test fails, through the double-double's history: it took out the
        // term −9e14 and the nearest minimum is above ru + E by 33 times E; the outward one
        // is not. Work: the fix's 1 and the row's 2.
        let history = Self.problem(
            [[1e-12, 1e-12]], rl: [-inf], ru: [8e-12], xl: [-9e26, 8], xu: [0, 8], integerColumns: [0, 1])
        #expect(Self.admits([0, 8], on: history))
        var afterFix = LinearPropagator(history)
        afterFix.fix(column: 0, value: 0)
        #expect(afterFix.lower == [0, 8] && afterFix.upper == [0, 8])
        #expect(afterFix.propagate(workLimit: .max) == .consistent)
        #expect(afterFix.lower == [0, 8] && afterFix.upper == [0, 8])
        #expect(afterFix.work == 3)

        // At a feasibility tolerance of 0, 0.6063151133477824·y + z ≤ 4e-9 with y continuous
        // in [−1644299513976797, 0] and z fixed at 4e-9, after `fix(y, 0)`: the point
        // (0, 4e-9) is admitted, and the outward activity says so (the nearest says
        // `.infeasible(row: 0)`).
        let removed = Self.problem(
            [[c, 1]], rl: [-inf], ru: [4e-9], xl: [-fixed, 4e-9], xu: [0, 4e-9])
        #expect(Self.admits([0, 4e-9], on: removed, feasibility: 0))
        var afterRemoval = LinearPropagator(removed, tolerances: exact)
        afterRemoval.fix(column: 0, value: 0)
        #expect(afterRemoval.propagate(workLimit: .max) == .consistent)
        #expect(afterRemoval.lower == [0, 4e-9] && afterRemoval.upper == [0, 4e-9])
        #expect(afterRemoval.work == 3)
    }

    /// The verdicts follow the rule as it is computed in doubles (§8.2, H-G and the unit u_i):
    /// a column is crossed by the rule's own two bound tests, not by the bounds' difference,
    /// and a row's unit is 1 when its largest coefficient is 0; at a negative, a zero and an
    /// infinite feasibility tolerance no admitted point is lost (D-N, D-S, D-T, D-O, D-P), and at
    /// a zero one a row whose S overflows is still tested (D-U).
    @Test func theVerdictsFollowTheRuleAsComputed() {
        let inf = Double.infinity
        let tau = Self.tau
        let r = Self.roundoff

        // x continuous given as [0.3, 0.2999997999986677] with the row 0 ≤ x ≤ 1e12. The two
        // rounded bound tests of the rule meet at x = 0.29999989999933385, which is admitted;
        // a test of the bounds' difference, lower − upper > 2τ + r·(abs(lower) + abs(upper)),
        // calls the column crossed by 6e-18.
        let lower = 0.3
        let upper = 0.2999997999986677
        let met = Self.problem([[1]], rl: [0], ru: [1e12], xl: [lower], xu: [upper])
        #expect(Self.admits([0.29999989999933385], on: met))
        #expect(lower - upper > 2 * tau + r * (lower + upper))
        #expect(!Self.crossedByTheRule(lower, upper, integer: false))
        var atTheMeeting = LinearPropagator(met)
        #expect(atTheMeeting.propagate(workLimit: .max) == .consistent)
        #expect(atTheMeeting.lower == [lower] && atTheMeeting.upper == [upper])
        #expect(atTheMeeting.work == 1)

        // 0·x ≤ −5e-8 with one stored entry of value 0 and x continuous in [0, 1]: the rule's
        // unit is 1 there (its largest coefficient is 0), so every x is admitted (0 ≤ −5e-8 +
        // τ); with a unit of 0 the row test would fail.
        let zero = Self.oneRow([0], rl: -inf, ru: -5e-8, xl: [0], xu: [1])
        #expect(Self.admits([0.5], on: zero))
        var unit = LinearPropagator(zero)
        #expect(unit.propagate(workLimit: .max) == .consistent)
        #expect(unit.lower == [0] && unit.upper == [1])
        #expect(unit.work == 1)

        // The crossing of a continuous column at 1e7: the rule allows τ + r·1e7 = 2.23e-5 on
        // each side. [1e7 + 4e-5, 1e7] is not crossed (x = 1e7 + 2e-5 is admitted);
        // [1e7 + 5e-5, 1e7] is, and is reported with the column's row before the queue.
        let within = Self.problem([[1]], rl: [0], ru: [1e12], xl: [1e7 + 4e-5], xu: [1e7])
        #expect(Self.admits([1e7 + 2e-5], on: within))
        #expect(!Self.crossedByTheRule(1e7 + 4e-5, 1e7, integer: false))
        var notCrossed = LinearPropagator(within)
        #expect(notCrossed.propagate(workLimit: .max) == .consistent)
        #expect(notCrossed.lower == [1e7 + 4e-5] && notCrossed.upper == [1e7])
        #expect(notCrossed.work == 1)
        #expect(Self.crossedByTheRule(1e7 + 5e-5, 1e7, integer: false))
        var reported = LinearPropagator(Self.problem([[1]], rl: [0], ru: [1e12], xl: [1e7 + 5e-5], xu: [1e7]))
        #expect(reported.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(reported.work == 0)

        // A negative feasibility tolerance. x ≤ 1 with x continuous in [0, 10] at τ = −0.5:
        // x = 0.5 is admitted. The row test passes (E = −0.499999999996669: the τ part
        // (1 − 3r − γ₁)·τ·u_i, the continuous column no part in it), `tighten` sets
        // x ≤ 0.5000000000055518, and the crossing test gives each bound the room
        // max(0, τ + r·abs(b)) = 0, so [0, 0.5000000000055518] is not crossed. (With the factor
        // 1 + 3r + γ₁ on the negative τ the row test reports the row; with the rule's room of
        // −0.5 the crossing test reports the bound `tighten` set.) At τ = −1e-7, x ≤ 2e-7 with
        // x in [0, 1] alike: x = 1e-7 is admitted, x ≤ 1.0000000000111034e-07.
        for (tolerance, side, top, upper, within) in [
            (-0.5, 1.0, 10.0, 0.5000000000055518, 1e-15), (-1e-7, 2e-7, 1.0, 1.0000000000111034e-07, 1e-22),
        ] {
            var negative = Tolerances()
            negative.primalFeasibility = tolerance
            let lp = Self.problem([[1]], rl: [-inf], ru: [side], xl: [0], xu: [top])
            #expect(Self.admits([-tolerance], on: lp, feasibility: tolerance), "τ = \(tolerance)")
            var narrowed = LinearPropagator(lp, tolerances: negative)
            #expect(narrowed.propagate(workLimit: .max) == .consistent, "τ = \(tolerance)")
            #expect(narrowed.lower == [0], "τ = \(tolerance)")
            #expect(narrowed.upper[0] >= -tolerance, "τ = \(tolerance)")
            #expect(Self.near(narrowed.upper[0], upper, within: within), "τ = \(tolerance)")
            #expect(narrowed.work == 2, "τ = \(tolerance)")
        }
        // Two rows that each read the bound the other set, at τ = −1e-7: x ≤ 3 and
        // x ≥ 3 − 2e-7 with x continuous in [0, 10], in both orders. x = 2.9999999 is
        // admitted. With τ·abs(a_ij) for the continuous entry in E, each row's test narrowed by
        // 1e-7 once more the bound the other's `tighten` set (`.infeasible(row: 1)` at a work of
        // 3); with no room for it: `.consistent`, x in [2.9999998999866757, 2.999999900013324],
        // work 7 (three `tighten`s of one entry, and the column's 2 for each of the two that
        // change it).
        var slightly = Tolerances()
        slightly.primalFeasibility = -1e-7
        for (name, lp) in [
            ("x ≤ 3 first", Self.problem([[1], [1]], rl: [-inf, 3 - 2e-7], ru: [3, inf], xl: [0], xu: [10])),
            ("x ≥ 3 − 2e-7 first", Self.problem([[1], [1]], rl: [3 - 2e-7, -inf], ru: [inf, 3], xl: [0], xu: [10])),
        ] {
            #expect(Self.admits([2.9999999], on: lp, feasibility: -1e-7), "\(name)")
            var both = LinearPropagator(lp, tolerances: slightly)
            #expect(both.propagate(workLimit: .max) == .consistent, "\(name)")
            #expect(Self.near(both.lower[0], 2.9999998999866757, within: 1e-15), "\(name)")
            #expect(Self.near(both.upper[0], 2.999999900013324, within: 1e-15), "\(name)")
            #expect(both.lower[0] <= 2.9999999 && both.upper[0] >= 2.9999999, "\(name)")
            #expect(both.work == 7, "\(name)")
        }
        // At τ = −0.5: x ≤ 3 and −x + y ≤ 0 with x and y continuous in [0, 10], in both orders.
        // The point (2.5, 2) is admitted (and y up to 2.000000000015543 at x = 2.500000000005551).
        // y ≤ 2.000000000043304: x ≤ 2.5000000000144347 from the first row, read by the second
        // with no room (with τ·abs(a_ij) for x, y ≤ 1.5000000000444138; the first build gave
        // 1.500000000024428). Work 9 in one order, 11 in the other.
        var half = Tolerances()
        half.primalFeasibility = -0.5
        for (name, lp, work) in [
            ("x ≤ 3 first", Self.problem([[1, 0], [-1, 1]], rl: [-inf, -inf], ru: [3, 0], xl: [0, 0], xu: [10, 10]), 9),
            ("−x + y ≤ 0 first", Self.problem([[-1, 1], [1, 0]], rl: [-inf, -inf], ru: [0, 3], xl: [0, 0], xu: [10, 10]), 11),
        ] {
            #expect(Self.admits([2.5, 2], on: lp, feasibility: -0.5), "\(name)")
            #expect(Self.admits([2.500000000005551, 2.000000000015543], on: lp, feasibility: -0.5), "\(name)")
            var chained = LinearPropagator(lp, tolerances: half)
            #expect(chained.propagate(workLimit: .max) == .consistent, "\(name)")
            #expect(Self.near(chained.upper[1], 2.000000000043304, within: 1e-15), "\(name)")
            #expect(chained.upper[1] >= 2.000000000015543, "\(name)")
            #expect(Self.near(chained.upper[0], 2.5000000000144347, within: 1e-15), "\(name)")
            #expect(chained.lower[0] <= 2.5 && chained.lower[1] <= 2, "\(name)")
            #expect(chained.work == work, "\(name)")
        }

        // A feasibility tolerance of 0, where the rule's products underflow. 0.2·x ≤ 0 and
        // x ≥ 1e-323 with x continuous in [0, ∞), in both orders: x = 1e-323 is admitted (the
        // rule rounds 0.2·1e-323 to 0), and neither order is `.infeasible` (x in
        // [0, 26·2⁻¹⁰⁷⁴]; without the absolute term both orders were, at x in [0, 0]).
        var atZero = Tolerances()
        atZero.primalFeasibility = 0
        let tiny = Double.leastNonzeroMagnitude
        for (name, lp) in [
            ("0.2·x ≤ 0 first", Self.problem([[0.2], [1]], rl: [-inf, 1e-323], ru: [0, inf], xl: [0], xu: [inf])),
            ("x ≥ 1e-323 first", Self.problem([[1], [0.2]], rl: [1e-323, -inf], ru: [inf, 0], xl: [0], xu: [inf])),
        ] {
            #expect(Self.admits([1e-323], on: lp, feasibility: 0), "\(name)")
            var underflowing = LinearPropagator(lp, tolerances: atZero)
            let verdict = underflowing.propagate(workLimit: .max)
            var infeasible = false
            if case .infeasible = verdict { infeasible = true }
            #expect(!infeasible, "\(name): \(verdict)")
            #expect(underflowing.lower[0] <= 1e-323 && underflowing.upper[0] >= 1e-323, "\(name)")
        }
        // d·x ≤ 0 with d = 2⁻¹⁰⁷⁴ and x ≥ 0.25, x in [0, 1]: x = 0.25 is admitted (d·0.25
        // rounds to 0), and the result is `.consistent`.
        let subnormal = Self.problem([[tiny], [1]], rl: [-inf, 0.25], ru: [0, inf], xl: [0], xu: [1])
        #expect(Self.admits([0.25], on: subnormal, feasibility: 0))
        var withSubnormal = LinearPropagator(subnormal, tolerances: atZero)
        #expect(withSubnormal.propagate(workLimit: .max) == .consistent)
        #expect(withSubnormal.lower[0] <= 0.25 && withSubnormal.upper == [1])
        // 1e308·x + 1e308·y ≤ 1e8 with x and y continuous in [1e-300, 2e-300], at τ = 0: the
        // rule admits no point. Its column test lets x and y down to 1e-300 − r·1e-300 =
        // 9.999999999977796e-301, and every term is positive, so the activity it computes is
        // nondecreasing in x and y and at least 199999999.99955592 there, while the row asks at
        // most 1e8 + r·activity. The row test's E is 0.001332378651852651 (the τ part 0 whatever
        // S, D-U; with 0·∞ from S = 1 + 2·10³⁰⁸, which overflows, E was NaN, the row test
        // decided nothing, and the result was `.consistent` at a work of 2): the minimum
        // activity 2e8 is far above ru + E = 100000000.00133239, `.infeasible(row: 0)` at a
        // work of 0 with no bound changed.
        let overflowing = Self.problem(
            [[1e308, 1e308]], rl: [-inf], ru: [1e8], xl: [1e-300, 1e-300], xu: [2e-300, 2e-300])
        #expect((1 + 1e308 + 1e308) == inf)
        let lowest = 1e-300 - (0 + r * 1e-300)
        #expect(lowest == 9.999999999977796e-301)
        #expect(1e308 * lowest + 1e308 * lowest == 199999999.99955592)
        #expect(!Self.admits([lowest, lowest], on: overflowing, feasibility: 0))
        #expect(!Self.admits([1e-300, 1e-300], on: overflowing, feasibility: 0))
        var crowded = LinearPropagator(overflowing, tolerances: atZero)
        #expect(crowded.rowAllowance(row: 0, atMinimum: true, without: nil) == 0.001332378651852651)
        #expect(Self.near(crowded.activity.minActivityBelow(0), 2e8, within: 1e-6))
        #expect(crowded.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(crowded.work == 0)
        #expect(crowded.lower == [1e-300, 1e-300] && crowded.upper == [2e-300, 2e-300])

        // A feasibility tolerance of +∞: the rule admits every value, and an integer column
        // given as [5, 3] starts at [−∞, +∞] (x = 4 is admitted) and is `.consistent`.
        var infinite = Tolerances()
        infinite.primalFeasibility = inf
        let given = Self.problem([[1]], rl: [-inf], ru: [10], xl: [5], xu: [3], integerColumns: [0])
        #expect(Self.admits([4], on: given, feasibility: inf))
        var everything = LinearPropagator(given, tolerances: infinite)
        #expect(everything.lower == [-inf] && everything.upper == [inf])
        #expect(everything.propagate(workLimit: .max) == .consistent)
        #expect(everything.lower == [-inf] && everything.upper == [inf])
    }

    @Test func aCreepingRowEndsAtTheLimit() {
        let inf = Double.infinity

        // 2x + 2y = −9 with x ≤ 4 and y ≥ −2 integers: no integer point (the left side is
        // even), and no finite fixed point. Each pass gives x ≤ floor(−4.5 − y + …) and then
        // y ≥ ceil(−4.5 − x − …): x goes down by one and y up by one, both rounded, so the
        // row queues itself. A pass costs 4: the row's 2 entries and each column's 1. The
        // allowance (τ + 6.7e-12·abs(2·bound), 1.4e-5 at the end) never reaches the next
        // integer.
        //   pass 1: x ≤ −3, y ≥ −1;   pass k: x ≤ −2 − k, y ≥ −2 + k.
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
        // and y at −2 + 999,998 = 999996. That is 999,998 passes of 4 and a last one that
        // changes nothing, of 2: 3,999,994. `.consistent` is not a statement about the row,
        // which has no integer point.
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
        // nothing new for x, and y ≤ 1 − 1 + τ…, rounded to 0: taken, and strictly inside
        // the implied value, so the row is queued for itself and looked at once more (2,
        // nothing new). Work: 1 for the fixing, 2 + 1 for the row and y, 2 for the second
        // look: 6 (the first rule, without the allowance, did not look again: 4).
        #expect(fixed.propagate(workLimit: .max) == .consistent)
        #expect(fixed.lower == [1, 0])
        #expect(fixed.upper == [1, 0])
        #expect(fixed.work == 6)
        #expect(fixed.queue.isEmpty)
        #expect(Self.activityIsCurrent(fixed))
        // Fixing it there once more changes nothing: nothing queued, no work.
        fixed.fix(column: 0, value: 1)
        #expect(fixed.lower == [1, 0] && fixed.upper == [1, 0])
        #expect(fixed.work == 6)
        #expect(fixed.queue.isEmpty)
        // A value the column no longer has: y is in [0, 0], and `fix(y, 1)` is an
        // intersection, so the lower bound 1 is set above the upper bound 0. The column's row
        // is queued and its 1 entry counted; `propagate` reports the crossed column before
        // the queue, with the column's first row.
        fixed.fix(column: 1, value: 1)
        #expect(fixed.lower == [1, 1] && fixed.upper == [1, 0])
        #expect(fixed.work == 7)
        #expect(fixed.queue.rows == [0])
        #expect(Self.activityIsCurrent(fixed))
        #expect(fixed.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(fixed.work == 7)

        // The other way: `fix(x, 0)` gives y ≥ 1, with the same second look.
        var other = LinearPropagator(pair)
        other.fix(column: 0, value: 0)
        #expect(other.lower == [0, 0] && other.upper == [0, 1])
        #expect(other.propagate(workLimit: .max) == .consistent)
        #expect(other.lower == [0, 1])
        #expect(other.upper == [0, 1])
        #expect(other.work == 6)

        // The value given to an integer column is rounded inward on each side by rule 6 of
        // v0.1 §5.3 (the caller's bounds are a region, not data the rule measures): 0.9999999
        // is within 1e-6 of 1 and fixes x at 1; 0.5 is ceil(0.5 − 1e-6) = 1 below and
        // floor(0.5 + 1e-6) = 0 above, no integer, [1, 0].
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
        // The propagation goes on from the bounds that were set. Row 1, y + z ≤ 10: nothing
        // new (2 entries). Row 2, x + z ≤ 10: x ≤ 10 − 1 + 2τ… = 9.000000200046635 is taken,
        // an improvement of about 1 on a range of 8 (2 entries and x's 2; x's other row 0 is
        // queued already). Row 0, x + y ≤ 10: nothing new (2 entries). 6 + 2 + 4 + 2 = 14.
        #expect(set.propagate(workLimit: .max) == .consistent)
        #expect(set.lower == [2, 0, 1])
        #expect(Self.near(set.upper[0], 9.000000200046635, within: 1e-14))
        #expect(set.upper[1] == 3 && set.upper[2] == 4)
        #expect(set.work == 14)
        #expect(set.queue.isEmpty)
        // A bound that is infinite the wrong way is set, and leaves the column no value: y's
        // lower bound +∞. Reported with y's first row, row 0.
        set.setBounds(column: 1, lower: inf, upper: inf)
        #expect(set.lower == [2, inf, 1] && set.upper[1] == 3)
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

    /// Renamed from `boundsThatCrossByRoundingAreAFixedColumn` (PRP-01.6 amended): nothing is
    /// clamped. Continuous bounds that pass each other are kept as given, by the initializer
    /// and by `setBounds`, and `propagate` judges them by the rule of PRP-01.5: crossed only
    /// when the rule's two bound tests cannot both hold.
    @Test func boundsWithinTheAllowanceAreNotACrossing() {
        let inf = Double.infinity
        // 0.1 + 0.2 in doubles: the double next above 0.3.
        let above = 0.30000000000000004
        #expect(above == 0.1 + 0.2 && above == (0.3).nextUp)

        // A continuous column given as [0.30000000000000004, 0.3] in the problem, with the
        // row x ≤ 10: kept as given (the first rule fixed it at the lower bound), and
        // `propagate` is `.consistent` (the row's 1 entry counted).
        let crossedByAnUlp = Self.problem([[1]], rl: [-inf], ru: [10], xl: [above], xu: [0.3])
        var fromTheProblem = LinearPropagator(crossedByAnUlp)
        #expect(fromTheProblem.lower == [above])
        #expect(fromTheProblem.upper == [0.3])
        #expect(fromTheProblem.work == 0)
        #expect(Self.activityIsCurrent(fromTheProblem))
        #expect(fromTheProblem.activity.minActivity(0) == above && fromTheProblem.activity.maxActivity(0) == 0.3)
        #expect(fromTheProblem.propagate(workLimit: .max) == .consistent)
        #expect(fromTheProblem.lower == [above] && fromTheProblem.upper == [0.3])
        #expect(fromTheProblem.work == 1)
        // The same bounds through `setBounds` on a column in [0, 1], in one call and in two
        // calls in either order: kept as given, and `.consistent`. One call counts the
        // column's 1 entry once; two calls count it twice.
        let unit = Self.problem([[1]], rl: [-inf], ru: [10], xl: [0], xu: [1])
        // 1000·x ≤ 300 with [0.3 + 5e-8, 0.3]: x = 0.3 is admitted; the same four ways.
        let scaled = Self.problem([[1000]], rl: [-inf], ru: [300], xl: [0], xu: [1])
        let scaledGiven = Self.problem([[1000]], rl: [-inf], ru: [300], xl: [0.3 + 5e-8], xu: [0.3])
        #expect(Self.admits([0.3], on: scaledGiven))
        var scaledFromTheProblem = LinearPropagator(scaledGiven)
        #expect(scaledFromTheProblem.lower == [0.3 + 5e-8] && scaledFromTheProblem.upper == [0.3])
        #expect(scaledFromTheProblem.propagate(workLimit: .max) == .consistent)
        #expect(scaledFromTheProblem.lower == [0.3 + 5e-8] && scaledFromTheProblem.upper == [0.3])
        #expect(scaledFromTheProblem.work == 1)
        for (lp, low) in [(unit, above), (scaled, 0.3 + 5e-8)] {
            var oneCall = LinearPropagator(lp)
            oneCall.setBounds(column: 0, lower: low, upper: 0.3)
            #expect(oneCall.lower == [low] && oneCall.upper == [0.3])
            #expect(oneCall.work == 1)
            #expect(oneCall.queue.rows == [0])
            #expect(oneCall.activity.minActivity(0) == lp.a.values[0] * low)
            #expect(oneCall.propagate(workLimit: .max) == .consistent)
            #expect(oneCall.lower == [low] && oneCall.upper == [0.3])
            #expect(oneCall.work == 2)
            var lowerFirst = LinearPropagator(lp)
            lowerFirst.setBounds(column: 0, lower: low, upper: inf)
            lowerFirst.setBounds(column: 0, lower: -inf, upper: 0.3)
            var upperFirst = LinearPropagator(lp)
            upperFirst.setBounds(column: 0, lower: -inf, upper: 0.3)
            upperFirst.setBounds(column: 0, lower: low, upper: inf)
            for var twoCalls in [lowerFirst, upperFirst] {
                #expect(twoCalls.lower == [low] && twoCalls.upper == [0.3])
                #expect(twoCalls.work == 2)
                #expect(twoCalls.propagate(workLimit: .max) == .consistent)
                #expect(twoCalls.lower == [low] && twoCalls.upper == [0.3])
                #expect(twoCalls.work == 3)
            }
        }

        // [0.4, 0.3] passes by 0.1, more than the rule's 2τ: left crossed either way, and
        // reported before the queue with the column's first row.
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
        var crossedInTwoCalls = LinearPropagator(unit)
        crossedInTwoCalls.setBounds(column: 0, lower: -inf, upper: 0.3)
        crossedInTwoCalls.setBounds(column: 0, lower: 0.4, upper: inf)
        #expect(crossedInTwoCalls.lower == [0.4] && crossedInTwoCalls.upper == [0.3])
        #expect(crossedInTwoCalls.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(crossedInTwoCalls.work == 2)

        // Where the rule's crossing begins, with a feasibility tolerance of 2⁻¹⁰ so that the
        // terms are exact but for r. A continuous column [l, u] is crossed when
        // l − (2⁻¹⁰ + r·abs(l)) > u + (2⁻¹⁰ + r·abs(u)): 2τ = 2⁻⁹ apart, plus r·(abs(l) +
        // abs(u)) = 2.2e-12 at 1 and 4.5e-9 at 1024.
        //   [1, 1 − 2⁻⁹]                   2⁻⁹ apart: not crossed
        //   [1, 1 − 2⁻⁹ − 2⁻³⁰]            crossed (2⁻³⁰ = 9.3e-10 > 2.2e-12)
        //   [1024, 1024 − 2⁻⁹]             not crossed
        //   [1024, 1024 − 2⁻⁹ − 2⁻²⁰]      crossed (9.5e-7 > 4.5e-9)
        //   [1024, 1024 − 2⁻⁹ − 2⁻³⁰]      not crossed: the r term (4.5e-9) covers 9.3e-10
        //   [3, 3], [2, 5]                 not crossed
        //   [−1024, −1024 − 2⁻⁹]           not crossed
        //   [−1024, −1024 − 2⁻⁹ − 2⁻²⁰]    crossed
        // Kept as given by the initializer and by `setBounds`; a column in no row that is
        // crossed is reported with no row, one that is not leaves the problem `.consistent`.
        var coarse = Tolerances()
        coarse.primalFeasibility = 0x1p-10
        let edges: [(lower: Double, upper: Double, crossed: Bool)] = [
            (1, 1 - 0x1p-9, false),
            (1, 1 - 0x1p-9 - 0x1p-30, true),
            (1024, 1024 - 0x1p-9, false),
            (1024, 1024 - 0x1p-9 - 0x1p-20, true),
            (1024, 1024 - 0x1p-9 - 0x1p-30, false),
            (3, 3, false),
            (2, 5, false),
            (-1024, -1024 - 0x1p-9, false),
            (-1024, -1024 - 0x1p-9 - 0x1p-20, true),
        ]
        for edge in edges {
            #expect(Self.crossedByTheRule(edge.lower, edge.upper, integer: false, tau: 0x1p-10) == edge.crossed)
            let given = Self.problem([[0]], rl: [-inf], ru: [inf], xl: [edge.lower], xu: [edge.upper])
            var fromTheProblem = LinearPropagator(given, tolerances: coarse)
            #expect(fromTheProblem.lower == [edge.lower] && fromTheProblem.upper == [edge.upper])
            #expect(
                fromTheProblem.propagate(workLimit: .max) == (edge.crossed ? .infeasible(row: nil) : .consistent),
                "[\(edge.lower), \(edge.upper)]")
            var bySetBounds = LinearPropagator(
                Self.problem([[0]], rl: [-inf], ru: [inf], xl: [-inf], xu: [inf]), tolerances: coarse)
            bySetBounds.setBounds(column: 0, lower: edge.lower, upper: edge.upper)
            #expect(bySetBounds.lower == [edge.lower] && bySetBounds.upper == [edge.upper])
            #expect(
                bySetBounds.propagate(workLimit: .max) == (edge.crossed ? .infeasible(row: nil) : .consistent),
                "[\(edge.lower), \(edge.upper)] by setBounds")
        }

        // A bound given against the column's other bound is set as it is (the first rule set
        // it to that bound): a column in [0, 0.3] given the lower bound 0.30000000000000004,
        // and one in [0.30000000000000004, 1] given the upper bound 0.3.
        var atTheUpper = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [0], xu: [0.3]))
        atTheUpper.setBounds(column: 0, lower: above, upper: inf)
        #expect(atTheUpper.lower == [above] && atTheUpper.upper == [0.3])
        #expect(atTheUpper.work == 1)
        var atTheLower = LinearPropagator(Self.problem([[1]], rl: [-inf], ru: [10], xl: [above], xu: [1]))
        atTheLower.setBounds(column: 0, lower: -inf, upper: 0.3)
        #expect(atTheLower.lower == [above] && atTheLower.upper == [0.3])
        // A column given as [above, 0.3] and then bounds that pass each other by 2e-9, both
        // tighter: both are set, [0.30000000100000007, 0.299999999], one change. `fix(0.3)`
        // is then no tighter on either side and changes nothing. Not crossed by the rule.
        var alreadyFixed = Self.drained(crossedByAnUlp)
        alreadyFixed.setBounds(column: 0, lower: above + 1e-9, upper: above - 1e-9)
        #expect(alreadyFixed.lower == [0.30000000100000007] && alreadyFixed.upper == [0.299999999])
        #expect(alreadyFixed.work == 1)
        #expect(alreadyFixed.queue.rows == [0])
        alreadyFixed.fix(column: 0, value: 0.3)
        #expect(alreadyFixed.lower == [0.30000000100000007] && alreadyFixed.upper == [0.299999999])
        #expect(alreadyFixed.work == 1)
        #expect(alreadyFixed.propagate(workLimit: .max) == .consistent)
        // `fix` at a value just outside the bounds: 1.00000005 on a column in [0, 1] gives
        // [1.00000005, 1], not crossed (the first rule fixed it at 1).
        var justOutside = LinearPropagator(unit)
        justOutside.fix(column: 0, value: 1.00000005)
        #expect(justOutside.lower == [1.00000005] && justOutside.upper == [1])
        #expect(justOutside.propagate(workLimit: .max) == .consistent)
        // … and further outside it leaves the column crossed: 5 gives [5, 1].
        var outside = LinearPropagator(unit)
        outside.fix(column: 0, value: 5)
        #expect(outside.lower == [5] && outside.upper == [1])
        #expect(outside.propagate(workLimit: .max) == .infeasible(row: 0))

        // An integer column is crossed when its bounds cross at all, whatever their size.
        // [2e7 + 1, 2e7] given (read by the rule: ceil(min(2e7 + 1 − 4.45e-5, 2e7 + 1 − 1e-6))
        // = 2e7 + 1 and floor(max(2e7 + 4.45e-5, 2e7 + 1e-6)) = 2e7) and through `setBounds`
        // (rounded by rule 6): left as it is, and reported.
        var wholeInTheProblem = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [2e7 + 1], xu: [2e7], integerColumns: [0]))
        #expect(wholeInTheProblem.lower == [2e7 + 1] && wholeInTheProblem.upper == [2e7])
        #expect(wholeInTheProblem.propagate(workLimit: .max) == .infeasible(row: 0))
        var wholeByTheCaller = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [0], xu: [4e7], integerColumns: [0]))
        wholeByTheCaller.setBounds(column: 0, lower: 2e7 + 1, upper: 2e7)
        #expect(wholeByTheCaller.lower == [2e7 + 1] && wholeByTheCaller.upper == [2e7])
        #expect(wholeByTheCaller.propagate(workLimit: .max) == .infeasible(row: 0))
        var wholeBelow = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [1e9], xl: [0], xu: [2e7], integerColumns: [0]))
        wholeBelow.setBounds(column: 0, lower: 2e7 + 1, upper: inf)
        #expect(wholeBelow.lower == [2e7 + 1] && wholeBelow.upper == [2e7])
        // With an integrality tolerance of 1.5, `setBounds` of [0.2, 3.2] on an integer
        // column in [0, 10] leaves [0.2, 3.2]: bounds given to an integer column are kept as
        // given when the tolerance is unusable (PRP-01.6).
        var huge = Tolerances()
        huge.integrality = 1.5
        var unrounded = LinearPropagator(
            Self.problem([[1]], rl: [-inf], ru: [100], xl: [0], xu: [10], integerColumns: [0]), tolerances: huge)
        unrounded.setBounds(column: 0, lower: 0.2, upper: 3.2)
        #expect(unrounded.lower == [0.2] && unrounded.upper == [3.2])
        #expect(unrounded.work == 1)

        // Bounds that are infinite or NaN are kept as given.
        let odd = LinearPropagator(
            Self.problem(
                [[0, 0, 0, 0]], rl: [-inf], ru: [inf], xl: [.nan, 0.3, inf, 5], xu: [0.3, .nan, inf, -inf]))
        #expect(odd.lower[0].isNaN && odd.upper[0] == 0.3)
        #expect(odd.lower[1] == 0.3 && odd.upper[1].isNaN)
        #expect(odd.lower[2] == inf && odd.upper[2] == inf)
        #expect(odd.lower[3] == 5 && odd.upper[3] == -inf)
        // The bounds are kept whatever the feasibility tolerance. At 0 [above, 0.3] is still
        // within the rule's r·abs(bound) (5.6e-17 against 1.3e-12): `.consistent`. At NaN no
        // test of the rule can fail (every comparison with NaN is false): `.consistent`. At −1
        // each bound's room max(0, τ + r·abs(b)) is 0 and the bounds pass each other:
        // `.infeasible` (the rule's own bound tests cannot both hold there either).
        let verdicts: [(tolerance: Double, result: LinearPropagator.Result)] = [
            (0, .consistent), (.nan, .consistent), (-1, .infeasible(row: 0)),
        ]
        for item in verdicts {
            var strict = Tolerances()
            strict.primalFeasibility = item.tolerance
            var kept = LinearPropagator(crossedByAnUlp, tolerances: strict)
            #expect(kept.lower == [above] && kept.upper == [0.3])
            #expect(kept.propagate(workLimit: .max) == item.result, "tolerance \(item.tolerance)")
            var keptSet = LinearPropagator(unit, tolerances: strict)
            keptSet.setBounds(column: 0, lower: above, upper: 0.3)
            #expect(keptSet.lower == [above] && keptSet.upper == [0.3])
        }
    }

    /// The review of PRP-01.7 (L2): a finite τ can read a bound of an integer column as infinite
    /// too, near the top of the range, where b ± (τ + r·abs(b)) overflows. The rule's own test of
    /// the column overflows in the same way, so the reading loses nothing.
    @Test func aFiniteToleranceReadsTheTopOfTheRangeAsInfinite() {
        let top = Double.greatestFiniteMagnitude
        let lp = CompiledLP(
            a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [-top], xu: [top], rl: [], ru: [], integerColumns: [0])
        let propagator = LinearPropagator(lp)
        #expect(propagator.lower == [-.infinity])
        #expect(propagator.upper == [.infinity])
        // r·1e290 is 2.2e278: far from the top the same reading is finite, and outside the bound.
        let below = LinearPropagator(
            CompiledLP(
                a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [-1e290], xu: [1e290], rl: [], ru: [], integerColumns: [0]))
        #expect(below.lower[0] < -1e290 && below.lower[0].isFinite)
        #expect(below.upper[0] > 1e290 && below.upper[0].isFinite)
    }

    /// CR3-m1: a NaN bound makes every comparison false, but a column whose other bound is
    /// infinite the wrong way is crossed all the same. On the row x ≤ 1, whose only column it is.
    @Test func aNaNBoundDoesNotHideABoundInfiniteTheWrongWay() {
        for integerColumns in [[], [Int32(0)]] {
            func verdict(_ lower: Double, _ upper: Double) -> LinearPropagator.Result {
                var propagator = LinearPropagator(
                    CompiledLP(
                        a: SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [1]), c: [0],
                        xl: [lower], xu: [upper], rl: [-.infinity], ru: [1], integerColumns: integerColumns))
                return propagator.propagate(workLimit: 100)
            }
            #expect(verdict(.nan, -.infinity) == .infeasible(row: 0))
            #expect(verdict(.infinity, .nan) == .infeasible(row: 0))
            #expect(verdict(.nan, 0) == .consistent)
            #expect(verdict(0, .nan) == .consistent)
        }
    }

    /// CR3-m2: at a finite τ > 0 the allowance is +∞, no bound and no failure, where a product of
    /// its τ part overflows, and where the τ part and the magnitude part do so only together.
    @Test func anAllowanceThatOverflowsAtAFiniteToleranceGivesNoBound() {
        // x0 + x1 ≤ 1 over [0, 1]², τ = 1e308: S = 3 and, without one entry, 2; τ·2 overflows.
        let pair = Self.problem([[1, 1]], rl: [-.infinity], ru: [1], xl: [0, 0], xu: [1, 1])
        var huge = Tolerances.default
        huge.primalFeasibility = 1e308
        var propagator = LinearPropagator(pair, tolerances: huge)
        #expect(propagator.rowAllowance(row: 0, atMinimum: true, without: nil) == .infinity)
        #expect(propagator.rowAllowance(row: 0, atMinimum: true, without: 0) == .infinity)
        let implied = propagator.impliedBounds(row: 0, entry: 0)
        #expect(implied.lower == -.infinity && implied.upper == .infinity)
        #expect(propagator.propagate(workLimit: 100) == .consistent)
        #expect(propagator.lower == [0, 0] && propagator.upper == [1, 1])

        // 1.2·x ≤ 1 with x fixed: S = 1 + 1.2 = 2.2, and τ = M/2.2·(1 − 1e-11), M the largest double,
        // gives a τ part of about M·(1 − 3.3e-12). The magnitude part, 6.7e-12·1.2·x, is 8e-12 at
        // x = 1, which changes nothing, and 8e296 = 4.4e-12·M at x = 1e308, which passes M.
        var near = Tolerances.default
        near.primalFeasibility = Double.greatestFiniteMagnitude / 2.2 * (1 - 1e-11)
        for (x, finite) in [(1.0, true), (1e308, false)] {
            let lp = Self.problem([[1.2]], rl: [-.infinity], ru: [1], xl: [x], xu: [x])
            let allowance = LinearPropagator(lp, tolerances: near).rowAllowance(row: 0, atMinimum: true, without: nil)
            #expect(allowance.isFinite == finite, "x = \(x): \(allowance)")
            #expect(allowance > 0)
        }
    }

    /// The review of group PRP-01 (G3): a continuous column crossed at the very edge of its room
    /// is not crossed any more once its lower bound is raised by one place. ρ(lower) is rounded to a
    /// multiple of ulp(τ), far coarser than a lower bound near 0, so `lower − ρ(lower)` loses a place.
    /// The count of crossed columns follows, and neither verdict is wrong: the rule's own two tests
    /// of the column meet there.
    @Test func aCrossingAtTheEdgeOfTheRoomFollowsTheBounds() {
        let lower = 2.9802322387695314e-12
        let upper = -1.999970197682053e-07
        // A free row holds the column, so the row named is row 0.
        let lp = Self.problem([[1]], rl: [-.infinity], ru: [.infinity], xl: [lower], xu: [upper])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.setBounds(column: 0, lower: lower.nextUp, upper: .infinity)
        #expect(propagator.lower == [lower.nextUp] && propagator.upper == [upper])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        // The two bounds pass each other by 2τ and twice r·2e-7, to one part in 1e8: the edge.
        #expect(Swift.abs((lower - upper) / (2 * Self.tau) - 1) < 1e-8)
    }

    /// PRP-01.7: `CompiledLP.lockCounts()`. An entry a of column j in the row rl ≤ … ≤ ru gives
    /// an up-lock when a > 0 and ru is finite or a < 0 and rl is finite, a down-lock when a > 0
    /// and rl is finite or a < 0 and ru is finite.
    @Test func lockCountsMatchHandComputation() {
        let inf = Double.infinity
        func expect(
            _ lp: CompiledLP, down: [Int32], up: [Int32], _ what: Comment,
            sourceLocation: SourceLocation = #_sourceLocation
        ) {
            let locks = lp.lockCounts()
            #expect(locks.down == down, what, sourceLocation: sourceLocation)
            #expect(locks.up == up, what, sourceLocation: sourceLocation)
        }
        /// One row over as many columns as it has coefficients; a 0 is not stored.
        func oneRow(_ row: [Double], rl: Double, ru: Double) -> CompiledLP {
            Self.problem(
                [row], rl: [rl], ru: [ru], xl: row.map { _ in 0 }, xu: row.map { _ in 1 })
        }

        // x + y ≤ 1: raising x or y raises the activity toward 1; lowering breaks nothing.
        expect(oneRow([1, 1], rl: -inf, ru: 1), down: [0, 0], up: [1, 1], "x + y ≤ 1")
        // x + y = 1: both sides are finite, so each entry gives one lock of each kind.
        expect(oneRow([1, 1], rl: 1, ru: 1), down: [1, 1], up: [1, 1], "x + y = 1")
        // −∞ ≤ x + y ≤ +∞: no side to violate.
        expect(oneRow([1, 1], rl: -inf, ru: inf), down: [0, 0], up: [0, 0], "a free row")
        // A ranged row, 0 ≤ 3x − 4y ≤ 5: one of each for both signs. x (3 > 0): up by ru, down
        // by rl; y (−4 < 0): up by rl, down by ru.
        expect(oneRow([3, -4], rl: 0, ru: 5), down: [1, 1], up: [1, 1], "a ranged row")

        // Negative coefficients, and the counts of several rows added up:
        //     row 0:  −x + 2y      ≤ 3     x: −1 < 0, ru finite: down;  y: 2 > 0: up
        //     row 1:   x −  y      ≥ −1    x: 1 > 0, rl finite: down;   y: −1 < 0: up
        //     row 2:       −y +  z ≤ 0     y: −1 < 0, ru finite: down;  z: 1 > 0: up
        // x: 2 down, 0 up. y: 1 down (row 2), 2 up (rows 0 and 1). z: 0 down, 1 up.
        expect(
            Self.problem(
                [[-1, 2, 0], [1, -1, 0], [0, -1, 1]], rl: [-inf, -1, -inf], ru: [3, inf, 0],
                xl: [0, 0, 0], xu: [1, 1, 1]),
            down: [2, 1, 0], up: [0, 2, 1], "three rows with negative coefficients")

        // Stored zeros and a column in no row. One row, 0·x + (−0)·y + 1·z = 1, the zeros
        // stored, over the columns x, y, z, w: a zero is neither > 0 nor < 0, and w has no
        // entry, so only z has locks, one of each.
        expect(
            CompiledLP(
                a: SparseCSC(
                    rows: 1, cols: 4, colStart: [0, 1, 2, 3, 3], rowIndex: [0, 0, 0], values: [0, -0.0, 1]),
                c: [0, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 1], rl: [1], ru: [1]),
            down: [0, 0, 1, 0], up: [0, 0, 1, 0], "stored zeros and an empty column")

        // Without rows every column has none of either; without columns there is nothing to count.
        expect(
            CompiledLP(a: SparseCSC(rows: 0, cols: 2), c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [], ru: []),
            down: [0, 0], up: [0, 0], "no rows")
        expect(
            CompiledLP(a: SparseCSC(rows: 1, cols: 0), c: [], xl: [], xu: [], rl: [0], ru: [0]),
            down: [], up: [], "no columns")

        // A side that is NaN or infinite the wrong way is not finite and gives no lock; the
        // other side counts as usual. On x − y, a finite ru gives x an up-lock and y a
        // down-lock, a finite rl gives x a down-lock and y an up-lock.
        let sides: [(rl: Double, ru: Double, finiteLower: Int32, finiteUpper: Int32)] = [
            (.nan, 4, 0, 1), (-2, .nan, 1, 0), (.nan, .nan, 0, 0),
            (inf, 3, 0, 1), (1, -inf, 1, 0), (inf, -inf, 0, 0),
        ]
        for side in sides {
            expect(
                oneRow([1, -1], rl: side.rl, ru: side.ru), down: [side.finiteLower, side.finiteUpper],
                up: [side.finiteUpper, side.finiteLower], "\(side.rl) ≤ x − y ≤ \(side.ru)")
        }

        // Coefficients that are not finite, in a row ≤ 1: NaN is neither > 0 nor < 0 and gives
        // no lock; +∞ > 0 gives an up-lock and −∞ < 0 a down-lock, as their signs say. With both
        // sides finite NaN still gives none.
        expect(
            oneRow([.nan, inf, -inf], rl: -inf, ru: 1), down: [0, 0, 1], up: [0, 1, 0],
            "NaN and infinite coefficients")
        expect(oneRow([.nan, 1], rl: 0, ru: 1), down: [0, 1], up: [0, 1], "NaN in a ranged row")

        // Entries are counted, not rows: x stored twice in the one row x + 5x ≤ 6 has 2
        // up-locks, although one row limits it; stored as 2x − x ≤ 6 it has one of each,
        // although lowering x (the sum is x) breaks nothing.
        for (values, down, up) in [([1.0, 5.0], Int32(0), Int32(2)), ([2.0, -1.0], 1, 1)] {
            expect(
                CompiledLP(
                    a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: values),
                    c: [0], xl: [0], xu: [10], rl: [-inf], ru: [6]),
                down: [down], up: [up], "x stored twice as \(values)")
        }
    }
}

// MARK: - PRP-02: the trail and undo

extension PropagationTests {
    /// The number of sides (the lower or the upper bound of a column) on which two sets of
    /// bounds differ, bit for bit.
    private static func sidesChanged(
        from before: (lower: [Double], upper: [Double]), to after: (lower: [Double], upper: [Double])
    ) -> Int {
        zip(before.lower, after.lower).filter { $0.bitPattern != $1.bitPattern }.count
            + zip(before.upper, after.upper).filter { $0.bitPattern != $1.bitPattern }.count
    }

    /// The trail of `propagator` walked back from its working bounds to the height `mark`:
    /// the bounds that gives, and whether every entry on the way was a change (the bounds of
    /// its column after it differ from the ones it holds).
    private static func walkedBack(
        _ propagator: LinearPropagator, to mark: Int
    ) -> (lower: [Double], upper: [Double], everyEntryIsAChange: Bool) {
        var lower = propagator.lower
        var upper = propagator.upper
        var changes = true
        for entry in propagator.trail[mark...].reversed() {
            let j = Int(entry.column)
            if lower[j].bitPattern == entry.lower.bitPattern && upper[j].bitPattern == entry.upper.bitPattern {
                changes = false
            }
            lower[j] = entry.lower
            upper[j] = entry.upper
        }
        return (lower, upper, changes)
    }

    /// The chain of `propagationReachesAFixedPoint`: a − b ≥ 0, b − c ≥ 0, a ≤ 5 over
    /// continuous a, b, c in [0, 100]. One propagation lowers the three upper bounds once
    /// each, a first, then b, then c.
    private static func chain() -> CompiledLP {
        let inf = Double.infinity
        return problem(
            [[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl: [0, 0, -inf], ru: [inf, inf, 5], xl: [0, 0, 0],
            xu: [100, 100, 100])
    }

    /// Row PRP-02.1: every change of bounds is on the trail, and `mark()` is its height. In
    /// the propagation of the chain three bounds change, one a change, and the height grows
    /// by exactly three; each entry holds its column's bounds as they were, so walking the
    /// trail back gives the bounds from before the propagation.
    @Test func everyBoundChangeIsTrailed() {
        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.trail.isEmpty)
        #expect(propagator.mark() == 0)
        let before = (lower: propagator.lower, upper: propagator.upper)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sidesChanged(from: before, to: (propagator.lower, propagator.upper)) == 3)
        #expect(propagator.trail.count == 3)
        #expect(propagator.mark() == 3)
        #expect(propagator.trail.map(\.column) == [0, 1, 2])
        #expect(propagator.trail.allSatisfy { $0.lower == 0 && $0.upper == 100 })
        let back = Self.walkedBack(propagator, to: 0)
        #expect(back.everyEntryIsAChange)
        #expect(back.lower == before.lower && back.upper == before.upper)
        // A second propagation finds nothing and leaves the trail as it is.
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count == 3)
    }

    /// The row says "in `tighten`, `setBounds` and `fix`": one entry from each, with the
    /// bounds as they were before it, a column that changes twice having two.
    @Test func tightenSetBoundsAndFixEachPushTheOldBounds() throws {
        // 2x + 3y ≤ 6 over integers in [0, 10]: `tighten` gives x ≤ 3 and y ≤ 2.
        let lp = Self.problem([[2, 3]], rl: [-.infinity], ru: [6], xl: [0, 0], xu: [10, 10], integerColumns: [0, 1])
        var propagator = LinearPropagator(lp)
        propagator.tighten(row: 0)
        #expect(propagator.upper == [3, 2])
        #expect(propagator.trail.count == 2)
        #expect(propagator.trail.map(\.column) == [0, 1])
        #expect(propagator.trail.allSatisfy { $0.lower == 0 && $0.upper == 10 })
        propagator.setBounds(column: 0, lower: 1, upper: 10)
        try #require(propagator.trail.count == 3)
        #expect(propagator.trail[2].column == 0 && propagator.trail[2].lower == 0 && propagator.trail[2].upper == 3)
        propagator.fix(column: 1, value: 2)
        try #require(propagator.trail.count == 4)
        #expect(propagator.trail[3].column == 1 && propagator.trail[3].lower == 0 && propagator.trail[3].upper == 2)
        #expect(propagator.mark() == 4)
        let back = Self.walkedBack(propagator, to: 0)
        #expect(back.everyEntryIsAChange && back.lower == [0, 0] && back.upper == [10, 10])
        // To the height 2: the bounds after the tightening.
        let partly = Self.walkedBack(propagator, to: 2)
        #expect(partly.lower == [0, 0] && partly.upper == [3, 2])
    }

    /// A point of the review of PRP-01 that the row leaves open, as it is built: an entry
    /// holds both bounds of its column, and a change that moves both sides is one entry. So
    /// the height counts changes; it is the number of changed bounds only where each change
    /// moves one side, as in the chain. One tightening of 0.05 ≤ x ≤ 1 moves both sides of
    /// x, and so does a `fix` strictly inside the bounds.
    @Test func aChangeOfBothSidesIsOneEntry() throws {
        let ranged = Self.problem([[1]], rl: [0.05], ru: [1], xl: [0], xu: [100])
        var narrowed = LinearPropagator(ranged)
        let before = (lower: narrowed.lower, upper: narrowed.upper)
        #expect(narrowed.propagate(workLimit: .max) == .consistent)
        #expect(Self.sidesChanged(from: before, to: (narrowed.lower, narrowed.upper)) == 2)
        try #require(narrowed.trail.count == 1)
        #expect(narrowed.trail[0].column == 0 && narrowed.trail[0].lower == 0 && narrowed.trail[0].upper == 100)

        var fixed = LinearPropagator(Self.chain())
        fixed.fix(column: 1, value: 40)
        #expect(fixed.lower[1] == 40 && fixed.upper[1] == 40)
        try #require(fixed.trail.count == 1)
        #expect(fixed.trail[0].column == 1 && fixed.trail[0].lower == 0 && fixed.trail[0].upper == 100)
        // One side alone is one entry too.
        fixed.setBounds(column: 2, lower: 0, upper: 60)
        #expect(fixed.trail.count == 2)
    }

    /// A call that changes no bound leaves no entry: bounds no tighter than the working
    /// ones, a NaN, a column fixed again at its value, a row with nothing to find.
    @Test func aCallThatChangesNothingLeavesNoEntry() {
        var propagator = LinearPropagator(Self.chain())
        propagator.setBounds(column: 0, lower: -5, upper: 200)
        propagator.setBounds(column: 0, lower: 0, upper: 100)
        propagator.setBounds(column: 1, lower: .nan, upper: .nan)
        propagator.tighten(row: 0)
        #expect(propagator.trail.isEmpty && propagator.mark() == 0)
        propagator.fix(column: 2, value: 7)
        #expect(propagator.trail.count == 1)
        propagator.fix(column: 2, value: 7)
        propagator.setBounds(column: 2, lower: 7, upper: 7)
        #expect(propagator.trail.count == 1)
    }

    /// The trail belongs to the value: a copy goes its own way.
    @Test func aCopyHasItsOwnTrail() {
        var first = LinearPropagator(Self.chain())
        first.fix(column: 0, value: 3)
        var second = first
        second.fix(column: 1, value: 2)
        #expect(first.trail.count == 1 && second.trail.count == 2)
        #expect(first.mark() == 1 && second.mark() == 2)
    }

    /// Row PRP-02.2: after `fix`, `propagate` and `undo` the bounds equal their saved copies
    /// with `==`. On the example the first propagation gives x2 a finite upper bound; the
    /// fix of x0 then moves bounds of two columns. After the undo the trail has the height
    /// of the mark, the queue is empty as it was at the mark, a propagation finds nothing,
    /// and the work has grown by the stored entries of the columns put back.
    @Test func undoRestoresTheBounds() {
        var propagator = LinearPropagator(Self.example())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count >= mark + 2)
        #expect(propagator.lower != lower || propagator.upper != upper)
        let entriesPutBack = propagator.trail[mark...].reduce(0) {
            $0 + propagator.lp.a.range(ofColumn: Int($1.column)).count
        }
        let workBefore = propagator.work
        propagator.undo(to: mark)
        #expect(propagator.lower == lower)
        #expect(propagator.upper == upper)
        #expect(propagator.trail.count == mark && propagator.mark() == mark)
        #expect(propagator.queue.isEmpty)
        #expect(propagator.work == workBefore + entriesPutBack)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(Self.isAtAFixedPoint(propagator))
    }

    /// `2x − y = 0` with x an integer in [0, 1] and y an integer in [0, 2], and beside it
    /// `z ≤ 5` with z continuous in [0, 10], which the row's example does not need and the
    /// last lines of the test do.
    private static func crossingModel() -> CompiledLP {
        problem(
            [[2, -1, 0], [0, 0, 1]], rl: [0, -.infinity], ru: [0, 5], xl: [0, 0, 0], xu: [1, 2, 10],
            integerColumns: [0, 1])
    }

    /// Row PRP-02.2: `fix(y, 1)` and `propagate` give `.infeasible(row: 0)` with x in [1, 0];
    /// after `undo` a `propagate` is `.consistent` at the saved bounds. And the crossing row
    /// is forgotten: a column that is then crossed from outside is reported on its own row,
    /// row 1, where a propagator that still remembered would name row 0.
    @Test func anUndoneCrossingIsForgotten() {
        var propagator = LinearPropagator(Self.crossingModel())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(propagator.lower[0] == 1 && propagator.upper[0] == 0)
        // It is reported again while the crossing stands.
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == lower && propagator.upper == upper)
        // z crossed by the caller: the first row of the crossed column is named.
        propagator.setBounds(column: 2, lower: 8, upper: 3)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 1))
    }

    /// The same when the mark is taken on the new propagator, with its rows still queued:
    /// the undo leaves them queued, and the propagation that follows is the first one.
    @Test func anUndoneCrossingIsForgottenWithRowsQueuedAtTheMark() {
        var propagator = LinearPropagator(Self.crossingModel())
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        #expect(mark == 0 && propagator.queue.rows == [0, 1])
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.queue.rows == [0, 1])
        var fresh = LinearPropagator(Self.crossingModel())
        #expect(fresh.propagate(workLimit: .max) == .consistent)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.lower, fresh.lower) && Self.sameBits(propagator.upper, fresh.upper))
    }

    /// x + y ≤ 4 and z − x ≤ 0 over continuous columns in [0, 10]: a first propagation
    /// brings the three upper bounds to 4 and a little.
    private static func queuedModel() -> CompiledLP {
        problem([[1, 1, 0], [-1, 0, 1]], rl: [-.infinity, -.infinity], ru: [4, 0], xl: [0, 0, 0], xu: [10, 10, 10])
    }

    /// The first point of the review of PRP-01 that the row leaves open, as it is built: a
    /// mark taken while rows are queued keeps them. On a new propagator every row is queued.
    /// After mark, fix, propagate and undo the rows are queued again in their order, and a
    /// propagation gives the bounds of a new propagator, bit for bit. An undo that only
    /// emptied the queue would answer `.consistent` at the problem's own bounds, about rows
    /// nobody has looked at.
    @Test func aMarkWithRowsQueuedKeepsThem() {
        let lp = Self.queuedModel()
        var fresh = LinearPropagator(lp)
        #expect(fresh.propagate(workLimit: .max) == .consistent)
        #expect(fresh.upper.allSatisfy { $0 > 4 && $0 < 4.001 })

        var propagator = LinearPropagator(lp)
        let mark = propagator.mark()
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.upper[0] < 3.001 && propagator.upper[2] < 3.001)
        propagator.undo(to: mark)
        #expect(propagator.lower == lp.xl && propagator.upper == lp.xu)
        #expect(propagator.queue.rows == [0, 1])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.lower, fresh.lower) && Self.sameBits(propagator.upper, fresh.upper))
    }

    /// The same after a propagation that ended `.limit`: the rows it left are queued again
    /// after the undo, and the propagation ends where one without a limit ends.
    @Test func aMarkAfterALimitKeepsTheRowsLeft() {
        var full = LinearPropagator(Self.chain())
        #expect(full.propagate(workLimit: .max) == .consistent)

        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: 1) == .limit)
        #expect(propagator.queue.rows == [1, 2])
        let mark = propagator.mark()
        propagator.fix(column: 2, value: 2)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count > mark + 1)
        propagator.undo(to: mark)
        #expect(propagator.upper == [100, 100, 100] && propagator.lower == [0, 0, 0])
        #expect(propagator.queue.rows == [1, 2])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.upper, full.upper) && Self.sameBits(propagator.lower, full.lower))
    }

    /// The row's "empty the queue": what was queued since the mark is gone after the undo,
    /// and a queue saved by a mark is dropped once a propagation has looked at its rows. On
    /// x + y ≤ 100 over [0, 10] nothing is to be found: the first mark saves row 0, the
    /// propagation ends `.consistent` at the same height, and from then on an undo to that
    /// height leaves the queue empty and does not make every later undo look at row 0 again.
    @Test func undoEmptiesTheQueue() {
        let lp = Self.problem([[1, 1]], rl: [-.infinity], ru: [100], xl: [0, 0], xu: [10, 10])
        var propagator = LinearPropagator(lp)
        #expect(propagator.mark() == 0)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let mark = propagator.mark()
        #expect(mark == 0)
        propagator.fix(column: 0, value: 2)
        #expect(propagator.queue.rows == [0])
        propagator.undo(to: mark)
        #expect(propagator.queue.isEmpty && !propagator.queue.contains(0))
        #expect(propagator.lower == [0, 0] && propagator.upper == [10, 10])
        // An undo to the height the trail has: no bound moves, the queue is emptied.
        propagator.fix(column: 1, value: 3)
        let higher = propagator.mark()
        #expect(higher == 1 && propagator.queue.rows == [0])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        propagator.undo(to: higher)
        #expect(propagator.lower == [0, 3] && propagator.upper == [10, 3] && propagator.queue.isEmpty)
    }

    /// A probe at both values of a binary: two undos to one mark. `y − 5x ≤ 2` with x binary
    /// and y continuous in [0, 10]: at x = 0, y ≤ 2; at x = 1, y ≤ 7, which the first
    /// propagation has found already.
    @Test func aMarkCanBeUndoneToTwice() {
        let lp = Self.problem([[-5, 1]], rl: [-.infinity], ru: [2], xl: [0, 0], xu: [1, 10], integerColumns: [0])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(propagator.upper[1], 7, within: 1e-5))
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.upper[1] == upper[1])
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        propagator.fix(column: 0, value: 0)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(propagator.upper[1], 2, within: 1e-5))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.trail.count == mark && propagator.queue.isEmpty)
    }

    /// Two marks with rows queued at each, one above the other: each undo brings back the
    /// queue of its own mark, and the saved queue of the upper mark goes with it.
    @Test func eachMarkHasItsOwnQueue() {
        var propagator = LinearPropagator(Self.chain())
        let outer = propagator.mark()
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.propagate(workLimit: 1) == .limit)
        propagator.fix(column: 2, value: 2)
        #expect(propagator.queue.rows == [1, 2])
        let inner = propagator.mark()
        #expect(inner == 1)
        propagator.fix(column: 0, value: 4)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count > inner + 1)
        propagator.undo(to: inner)
        #expect(propagator.queue.rows == [1, 2])
        #expect(propagator.lower == [0, 0, 2] && propagator.upper == [100, 100, 2])
        propagator.undo(to: outer)
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.lower == [0, 0, 0] && propagator.upper == [100, 100, 100])
        // The inner mark is spent; a new one at its height starts afresh.
        propagator.fix(column: 1, value: 10)
        #expect(propagator.mark() == 1)
        propagator.fix(column: 0, value: 20)
        propagator.undo(to: 1)
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.lower == [0, 10, 0] && propagator.upper == [100, 10, 100])
    }

    /// A whole number in `range`, from the generator.
    private static func pick(_ rng: inout SeededGenerator, _ range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(rng.next() % UInt64(range.count))
    }

    /// A small model whose numbers do not sum exactly: 2 to 5 rows over 3 to 6 columns,
    /// coefficients in tenths, bounds in sevenths with one in eight of them infinite, a
    /// column in three an integer, and row sides around the activity of a point of the box.
    private static func undoModel(_ rng: inout SeededGenerator) -> CompiledLP {
        let inf = Double.infinity
        let n = pick(&rng, 3...6)
        let m = pick(&rng, 2...5)
        var xl: [Double] = []
        var xu: [Double] = []
        var point: [Double] = []
        var integers: [Int32] = []
        for j in 0..<n {
            let low = Double(pick(&rng, -35...35)) / 7
            let width = Double(pick(&rng, 1...70)) / 7
            point.append(low + width * Double(pick(&rng, 0...8)) / 8)
            xl.append(pick(&rng, 0...7) == 0 ? -inf : low)
            xu.append(pick(&rng, 0...7) == 0 ? inf : low + width)
            if pick(&rng, 0...2) == 0 { integers.append(Int32(j)) }
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            var activity = 0.0
            for j in 0..<n where pick(&rng, 0...2) > 0 {
                row[j] = Double(pick(&rng, 1...99)) / 10 * (pick(&rng, 0...1) == 0 ? 1 : -1)
                activity += row[j] * point[j]
            }
            rows.append(row)
            rl.append(pick(&rng, 0...2) == 0 ? -inf : activity - Double(pick(&rng, 0...30)) / 10)
            ru.append(pick(&rng, 0...2) == 0 ? inf : activity + Double(pick(&rng, 0...30)) / 10)
        }
        return problem(rows, rl: rl, ru: ru, xl: xl, xu: xu, integerColumns: integers)
    }

    /// Whether two activities are the same bit for bit: the eight arrays of each row, the
    /// error allowances among them, which `==` of `RowActivity` leaves out.
    private static func sameActivity(_ a: RowActivity, _ b: RowActivity) -> Bool {
        a == b && sameBits(a.minFinite, b.minFinite) && sameBits(a.maxFinite, b.maxFinite)
            && sameBits(a.minFiniteLow, b.minFiniteLow) && sameBits(a.maxFiniteLow, b.maxFiniteLow)
            && sameErrors(a, b)
    }

    /// The comparison of the error allowances alone.
    private static func sameErrors(_ a: RowActivity, _ b: RowActivity) -> Bool {
        sameBits(a.minFiniteError, b.minFiniteError) && sameBits(a.maxFiniteError, b.maxFiniteError)
    }

    /// Row PRP-02.3: after 1,000 random sequences of `fix`, `propagate` and `undo` the
    /// activity arrays equal their saved copies with `==`, and the error allowances, which
    /// `==` leaves out, equal theirs bit for bit in a comparison of their own. The bounds and
    /// the queue are those of the mark as well. The mark is taken after a propagation with a
    /// random limit, so that some marks have rows queued; one to three columns are fixed,
    /// each followed by a propagation with a random limit. The counts at the end keep the
    /// test from passing on sequences that change nothing.
    @Test func undoRestoresActivitiesBitForBit() {
        var rng = SeededGenerator(seed: 0x5052_5002)
        var (changed, withRowsQueued, endedInfeasible, deepest) = (0, 0, 0, 0)
        for sequence in 0..<1_000 {
            let lp = Self.undoModel(&rng)
            var propagator = LinearPropagator(lp)
            _ = propagator.propagate(workLimit: Self.pick(&rng, 0...3) == 0 ? Self.pick(&rng, 0...6) : .max)
            let activity = propagator.activity
            let lower = propagator.lower
            let upper = propagator.upper
            let queued = propagator.queue.rows
            if !queued.isEmpty { withRowsQueued += 1 }
            let mark = propagator.mark()
            var lookedAt = false
            for _ in 0..<Self.pick(&rng, 1...3) {
                let j = Self.pick(&rng, 0...(lp.n - 1))
                let low = propagator.lower[j].isFinite ? propagator.lower[j] : -5
                let high = propagator.upper[j].isFinite ? propagator.upper[j] : low + 10
                propagator.fix(column: j, value: low + (high - low) * Double(Self.pick(&rng, 0...4)) / 4)
                let result = propagator.propagate(workLimit: Self.pick(&rng, 0...3) == 0 ? Self.pick(&rng, 0...6) : .max)
                if case .infeasible = result { endedInfeasible += 1 }
                // A propagation that ends `.consistent` at the height of the mark has looked
                // at the rows that were queued there: they are not queued again.
                if result == .consistent && propagator.trail.count == mark { lookedAt = true }
            }
            let height = propagator.trail.count - mark
            if height > 0 { changed += 1 }
            deepest = max(deepest, height)
            propagator.undo(to: mark)
            #expect(propagator.activity == activity, "sequence \(sequence): the activity arrays")
            #expect(Self.sameErrors(propagator.activity, activity), "sequence \(sequence): the error allowances")
            #expect(Self.sameActivity(propagator.activity, activity), "sequence \(sequence): the arrays bit for bit")
            #expect(
                Self.sameBits(propagator.lower, lower) && Self.sameBits(propagator.upper, upper),
                "sequence \(sequence): the bounds")
            #expect(propagator.queue.rows == (lookedAt ? [] : queued), "sequence \(sequence): the queue")
            #expect(propagator.trail.count == mark, "sequence \(sequence): the height")
        }
        print(
            "undoRestoresActivitiesBitForBit: 1000 sequences, \(changed) with a change above the mark (the deepest \(deepest)), \(withRowsQueued) marks with rows queued, \(endedInfeasible) propagations ended infeasible"
        )
        #expect(changed >= 900 && withRowsQueued >= 100 && endedInfeasible >= 50 && deepest >= 5)
    }

    /// What the saved rows are for, on one column: `0.1·x + 0.7·y ≤ 5` with x fixed at 0.3
    /// and undone. Written back, the row is what it was; derived again by an update there
    /// and back it would carry an error allowance that it did not have, or other low parts.
    @Test func anUndoneFixLeavesTheActivityAsItWas() {
        let lp = Self.problem([[0.1, 0.7]], rl: [-.infinity], ru: [5], xl: [0.2, 0.1], xu: [3.3, 2.9])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let activity = propagator.activity
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 0.3)
        #expect(propagator.trail.count == mark + 1)
        #expect(!Self.sameActivity(propagator.activity, activity))
        propagator.undo(to: mark)
        #expect(Self.sameActivity(propagator.activity, activity))
        // The same from a new propagator: what `init` measured is what is there again.
        var fresh = LinearPropagator(lp)
        let measured = fresh.activity
        let start = fresh.mark()
        fresh.fix(column: 1, value: 1.7)
        _ = fresh.propagate(workLimit: .max)
        fresh.undo(to: start)
        #expect(Self.sameActivity(fresh.activity, measured))
        #expect(fresh.activity == RowActivity(lp: lp, lower: fresh.lower, upper: fresh.upper))
    }


    /// Row PRP-02.4: five marks nested one inside the other, undone in reverse order, the
    /// last level ended `.infeasible`. Columns x0 to x3 are integer, x4 is continuous, all in
    /// [0, 10]; the rows are r0: x0 + x1 ≤ 8, r1: x1 + x2 = 6, r2: x2 + x3 ≤ 5,
    /// r3: x3 + x4 ≥ 3, r4: x0 + x4 ≤ 9. By hand the first propagation gives x0 ∈ [0, 7],
    /// x1 ∈ [1, 6], x2 ∈ [0, 5], x3 ∈ [0, 5], x4 ∈ [0, 9]. The five decisions, each with a mark
    /// before it: 1 fix x1 = 4 (r0: x0 ≤ 4; r1: x2 = 2; r2: x3 ≤ 3); 2 set x3 to [0, 1] (r3:
    /// x4 ≥ 2); 3 fix x0 = 3 (r4: x4 ≤ 6); 4 set x4 to [4, 6]; 5 set x4 to [7, 10], which
    /// leaves x4 ∈ [7, 6] (the lower bound 7 is above the upper 6; also r4 at its least is
    /// 3 + 7 = 10 > 9), so level 5 ends `.infeasible`. After each `undo(to:)` the bounds are
    /// those recorded at the mark, the trail has the height of the mark, and a propagation
    /// of a copy gives what a fresh propagator gives when it is handed those bounds.
    @Test func nestedMarksUnwindInOrder() {
        let inf = Double.infinity
        let lp = Self.problem(
            [[1, 1, 0, 0, 0], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 0, 0, 1, 1], [1, 0, 0, 0, 1]],
            rl: [-inf, 6, -inf, 3, -inf], ru: [8, 6, 5, inf, 9],
            xl: [0, 0, 0, 0, 0], xu: [10, 10, 10, 10, 10], integerColumns: [0, 1, 2, 3])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let initialActivity = propagator.activity

        // The bounds that the hand arithmetic gives before each of the five decisions; x4 is
        // continuous and carries the allowance of its row, so it is compared within 1e-5.
        let expectedLower: [[Double]] = [
            [0, 1, 0, 0, 0], [0, 4, 2, 0, 0], [0, 4, 2, 0, 2], [3, 4, 2, 0, 2], [3, 4, 2, 0, 4],
        ]
        let expectedUpper: [[Double]] = [
            [7, 6, 5, 5, 9], [4, 4, 2, 3, 9], [4, 4, 2, 1, 9], [3, 4, 2, 1, 6], [3, 4, 2, 1, 6],
        ]
        let decisions: [(column: Int, lower: Double, upper: Double)] = [
            (1, 4, 4), (3, 0, 1), (0, 3, 3), (4, 4, 6), (4, 7, 10),
        ]

        var marks: [Int] = []
        var recordedLower: [[Double]] = []
        var recordedUpper: [[Double]] = []
        for (level, decision) in decisions.enumerated() {
            marks.append(propagator.mark())
            recordedLower.append(propagator.lower)
            recordedUpper.append(propagator.upper)
            for j in 0..<5 {
                #expect(
                    Self.near(propagator.lower[j], expectedLower[level][j], within: 1e-5)
                        && Self.near(propagator.upper[j], expectedUpper[level][j], within: 1e-5),
                    "level \(level + 1), column \(j): the bounds before the decision")
            }
            if decision.lower == decision.upper {
                propagator.fix(column: decision.column, value: decision.lower)
            } else {
                propagator.setBounds(column: decision.column, lower: decision.lower, upper: decision.upper)
            }
            let result = propagator.propagate(workLimit: .max)
            if level < 4 {
                #expect(result == .consistent, "level \(level + 1)")
            } else {
                // Level 5: x4 ∈ [7, 6].
                if case .infeasible = result {} else { #expect(Bool(false), "level 5 ended \(result), not infeasible") }
            }
            #expect(propagator.trail.count > marks[level], "level \(level + 1) changed nothing")
        }
        for level in 1..<5 {
            #expect(marks[level - 1] < marks[level], "the marks \(level) and \(level + 1) are not increasing")
        }

        for level in stride(from: 4, through: 0, by: -1) {
            propagator.undo(to: marks[level])
            #expect(propagator.lower == recordedLower[level], "undo to mark \(level + 1): the lower bounds")
            #expect(propagator.upper == recordedUpper[level], "undo to mark \(level + 1): the upper bounds")
            #expect(
                Self.sameBits(propagator.lower, recordedLower[level])
                    && Self.sameBits(propagator.upper, recordedUpper[level]),
                "undo to mark \(level + 1): the bounds bit for bit")
            #expect(propagator.trail.count == marks[level], "undo to mark \(level + 1): the height")

            var copy = propagator
            var fresh = LinearPropagator(lp)
            for j in 0..<5 {
                fresh.setBounds(column: j, lower: recordedLower[level][j], upper: recordedUpper[level][j])
            }
            let fromCopy = copy.propagate(workLimit: .max)
            let fromFresh = fresh.propagate(workLimit: .max)
            #expect(fromCopy == fromFresh, "undo to mark \(level + 1): \(fromCopy) against \(fromFresh)")
            #expect(copy.lower == fresh.lower && copy.upper == fresh.upper, "undo to mark \(level + 1): the bounds after a propagation")
            #expect(
                Self.sameBits(copy.lower, fresh.lower) && Self.sameBits(copy.upper, fresh.upper),
                "undo to mark \(level + 1): the bounds after a propagation, bit for bit")
        }
        // The last undo is at the first mark: the propagator is where it was after its first
        // propagation.
        #expect(propagator.trail.count == marks[0])
        #expect(propagator.activity == initialActivity)
    }

}

// MARK: - PRP-02: the closing review of the group
//
// Report: verification/implementation/handoff/review-prp02/report.md. These pass: they close
// the gaps the review found in the group's tests (finding 6) and show, as measured, two things
// it found in the design (findings 3 and 5). The findings that are open fail on purpose in
// `PropagationReviewFindingTests`.

extension PropagationTests {
    /// Whether everything a later call can read is the same in two propagators, bit for bit:
    /// the bounds, the eight arrays of the activities, the height of the trail. The queue
    /// and the work are the caller's to compare.
    private static func sameState(_ a: LinearPropagator, _ b: LinearPropagator) -> Bool {
        sameBits(a.lower, b.lower) && sameBits(a.upper, b.upper) && a.activity == b.activity
            && sameBits(a.activity.minFinite, b.activity.minFinite)
            && sameBits(a.activity.maxFinite, b.activity.maxFinite)
            && sameBits(a.activity.minFiniteLow, b.activity.minFiniteLow)
            && sameBits(a.activity.maxFiniteLow, b.activity.maxFiniteLow)
            && sameBits(a.activity.minFiniteError, b.activity.minFiniteError)
            && sameBits(a.activity.maxFiniteError, b.activity.maxFiniteError) && a.trail.count == b.trail.count
    }

    /// Finding 6 of the review: no test undid twice to a mark that had rows queued, so an
    /// undo that used its saved queue up passed them all. The chain after a propagation that
    /// the limit ended: rows 1 and 2 are queued at the mark. Two probes, each undone: after
    /// each the two rows are queued again, and the propagation that follows ends where one
    /// without the probes ends.
    @Test func aMarkWithRowsQueuedCanBeUndoneToTwice() {
        var full = LinearPropagator(Self.chain())
        #expect(full.propagate(workLimit: .max) == .consistent)

        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: 1) == .limit)
        let mark = propagator.mark()
        #expect(propagator.queue.rows == [1, 2])
        for value in [2.0, 3.0, 4.0] {
            propagator.fix(column: 2, value: value)
            #expect(propagator.propagate(workLimit: .max) == .consistent)
            #expect(propagator.trail.count > mark + 1)
            propagator.undo(to: mark)
            #expect(propagator.queue.rows == [1, 2], "after the probe at \(value)")
            #expect(propagator.lower == [0, 0, 0] && propagator.upper == [100, 100, 100])
        }
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.upper, full.upper) && Self.sameBits(propagator.lower, full.lower))
    }

    /// Finding 6 of the review: in `nestedMarksUnwindInOrder` every mark is taken with an
    /// empty queue, so its "new `propagate`" has nothing to do. Here 300 random models, marks
    /// five deep, propagations with random limits (so marks with rows queued), levels that
    /// end `.infeasible` at any depth, and at each mark a copy of the whole propagator: the
    /// propagator that never made what comes after. Undone in reverse order, with a probe
    /// that is undone again at every level (a second undo to the same mark): after each undo
    /// the bounds, the activities with their allowances and the height are those of the
    /// copy, bit for bit, and a propagation gives the same result and the same state on
    /// both. The queue is the copy's, with two exceptions that the test names: where an
    /// outer mark has the same height the outer mark's longer queue comes back, and the
    /// copy's is its end; and once a propagation has ended `.consistent` at the height of the
    /// mark, the rows that were queued there have been looked at and the queue is empty.
    @Test func nestedMarksWithRowsQueuedUnwindInOrder() {
        var rng = SeededGenerator(seed: 0x5052_5004)
        var (withRowsQueued, infeasibleLevels, sameHeight, changedLevels, emptiedQueues) = (0, 0, 0, 0, 0)
        for sequence in 0..<300 {
            let lp = Self.undoModel(&rng)
            var propagator = LinearPropagator(lp)
            // The heights at which a propagation has ended `.consistent`.
            var lookedAt: Set<Int> = []
            func limit(_ rng: inout SeededGenerator) -> Int {
                Self.pick(&rng, 0...2) == 0 ? Self.pick(&rng, 0...8) : .max
            }
            func decide(_ propagator: inout LinearPropagator, _ rng: inout SeededGenerator) -> LinearPropagator.Result {
                let j = Self.pick(&rng, 0...(lp.n - 1))
                let low = propagator.lower[j].isFinite ? propagator.lower[j] : -5
                let high = propagator.upper[j].isFinite ? propagator.upper[j] : low + 10
                let at = low + (high - low) * Double(Self.pick(&rng, 0...4)) / 4
                if Self.pick(&rng, 0...1) == 0 {
                    propagator.fix(column: j, value: at)
                } else {
                    propagator.setBounds(column: j, lower: at, upper: high)
                }
                let result = propagator.propagate(workLimit: limit(&rng))
                if result == .consistent { lookedAt.insert(propagator.trail.count) }
                return result
            }
            _ = propagator.propagate(workLimit: limit(&rng))
            var marks: [Int] = []
            var copies: [LinearPropagator] = []
            for _ in 0..<5 {
                marks.append(propagator.mark())
                copies.append(propagator)
                if !propagator.queue.isEmpty { withRowsQueued += 1 }
                if case .infeasible = decide(&propagator, &rng) { infeasibleLevels += 1 }
                if propagator.trail.count > marks[marks.count - 1] { changedLevels += 1 }
            }
            for level in stride(from: 4, through: 0, by: -1) {
                let copy = copies[level]
                for visit in 0..<2 {
                    propagator.undo(to: marks[level])
                    let label = "sequence \(sequence), mark \(level + 1), undo \(visit + 1)"
                    #expect(Self.sameState(propagator, copy), "\(label): the state")
                    let queued = propagator.queue.rows
                    let expected = copy.queue.rows
                    let outerAtThisHeight = level > 0 && marks[level - 1] == marks[level]
                    if lookedAt.contains(marks[level]) {
                        #expect(queued.isEmpty, "\(label): the queue after a `.consistent` at this height")
                        if !expected.isEmpty { emptiedQueues += 1 }
                    } else if outerAtThisHeight {
                        #expect(Array(queued.suffix(expected.count)) == expected, "\(label): the end of the queue")
                    } else {
                        #expect(queued == expected, "\(label): the queue")
                    }
                    var here = propagator
                    var there = copy
                    let hereResult = here.propagate(workLimit: .max)
                    #expect(hereResult == there.propagate(workLimit: .max), "\(label): the result of a propagation")
                    #expect(Self.sameState(here, there), "\(label): the state after a propagation")
                    // A probe, undone by the second visit.
                    if visit == 0 { _ = decide(&propagator, &rng) }
                }
                if level > 0 && marks[level - 1] == marks[level] { sameHeight += 1 }
            }
            #expect(propagator.trail.count == marks[0])
        }
        print(
            "nestedMarksWithRowsQueuedUnwindInOrder: 300 sequences of 5 marks, \(withRowsQueued) marks with rows queued, \(changedLevels) levels with a change, \(infeasibleLevels) levels ended infeasible, \(sameHeight) marks at the height of the mark outside them, \(emptiedQueues) undos to a mark whose queued rows a propagation had looked at since"
        )
        #expect(withRowsQueued >= 200 && changedLevels >= 800 && infeasibleLevels >= 100 && sameHeight >= 20)
        #expect(emptiedQueues >= 20)
    }

    /// Finding 3 of the review, as it is: a mark taken with rows queued puts those rows
    /// ahead of every probe. Six rows x_i + y_i ≤ 1 over binaries; on a new propagator all
    /// six are queued. A probe of x_5 with room for two rows looks at rows 0 and 1 and ends
    /// `.limit` without having come to row 5, and so does every probe after it, because the
    /// undo queues the six again. A base propagated to `.consistent` before its mark has an
    /// empty queue, and the same probe finds y_5 = 0. What a caller should do (PRB-01.2,
    /// HEU-02.1): propagate the base to `.consistent`, then mark.
    @Test func aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe() {
        var rows: [[Double]] = []
        for i in 0..<6 {
            var row = [Double](repeating: 0, count: 12)
            row[2 * i] = 1
            row[2 * i + 1] = 1
            rows.append(row)
        }
        let lp = Self.problem(
            rows, rl: [Double](repeating: -.infinity, count: 6), ru: [Double](repeating: 1, count: 6),
            xl: [Double](repeating: 0, count: 12), xu: [Double](repeating: 1, count: 12),
            integerColumns: (0..<12).map { Int32($0) })

        var unpropagated = LinearPropagator(lp)
        let early = unpropagated.mark()
        #expect(unpropagated.queue.rows == [0, 1, 2, 3, 4, 5])
        for _ in 0..<3 {
            unpropagated.fix(column: 10, value: 1)
            #expect(unpropagated.propagate(workLimit: 3) == .limit)
            #expect(unpropagated.upper[11] == 1)
            unpropagated.undo(to: early)
            #expect(unpropagated.queue.rows == [0, 1, 2, 3, 4, 5])
        }

        var propagated = LinearPropagator(lp)
        #expect(propagated.propagate(workLimit: .max) == .consistent)
        let late = propagated.mark()
        propagated.fix(column: 10, value: 1)
        #expect(propagated.propagate(workLimit: 3) == .consistent)
        #expect(propagated.upper[11] == 0)
        propagated.undo(to: late)
        #expect(propagated.queue.isEmpty && propagated.upper[11] == 1)
    }

    /// Finding 5 of the review, as it is: of two marks at one height the queue of the first
    /// comes back, also at an undo to the second. The chain: a mark with the three rows
    /// queued, a propagation that looks at row 0 and finds nothing (the height stays 0), a
    /// second mark with rows 1 and 2 queued. After the undo to the second mark row 0 is
    /// queued again, though it has been looked at with these bounds. Nothing is lost by it:
    /// the propagation that follows ends in the state of a copy taken at the second mark,
    /// and costs the work of looking at row 0 once more.
    @Test func ofTwoMarksAtOneHeightTheQueueOfTheFirstComesBack() {
        var propagator = LinearPropagator(Self.chain())
        let outer = propagator.mark()
        #expect(propagator.propagate(workLimit: 0) == .limit)
        let inner = propagator.mark()
        #expect(outer == 0 && inner == 0 && propagator.queue.rows == [1, 2])
        var copy = propagator
        propagator.fix(column: 2, value: 1)
        _ = propagator.propagate(workLimit: .max)
        propagator.undo(to: inner)
        #expect(propagator.queue.rows == [0, 1, 2])
        let (workHere, workThere) = (propagator.work, copy.work)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(copy.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameState(propagator, copy))
        #expect(propagator.work - workHere == copy.work - workThere + 2)
    }
}

// MARK: - PRP-02: the repair of the review's finding 1 (live marks, 2026-12-22)
//
// `undo(to:)` takes only a live mark (§13.17 item 53 (a)). The first three tests are the ones
// that failed on purpose in `PropagationReviewFindingTests` from 2026-12-19 until the repair;
// their assertions are unchanged.

extension PropagationTests {
    /// Finding 1 (high), a sentence of `undo(to:)` that the code does not keep: its parameter
    /// is "a value that `mark()` returned … Anything else stops the process". The
    /// precondition only asks for 0 ≤ mark ≤ the height. Here no mark was ever taken and the
    /// trail is undone to 1, in the middle of what one propagation did.
    /// Before the repair the call returned: a keeps its bound of 5 and a little, b and c are back at 100,
    /// the queue is empty, and the next `propagate` says `.consistent` there (a new
    /// propagator gives 5.0000001, 5.0000003, 5.0000005).
    @Test func anUndoToANumberThatIsNoMarkStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: 1)
        }
    }

    /// Finding 1 again, at the height the trail has: a bound set by the caller has queued two
    /// rows, no mark was taken there, and the undo empties the queue.
    /// Before the repair the call returned, and the next `propagate` says `.consistent` with the upper
    /// bounds 2, 5.0000003, 5.0000005 where a ≤ 2 implies 2, 2.0000002, 2.0000004.
    @Test func anUndoToAHeightWhereNoMarkWasTakenStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.propagate(workLimit: .max)
            propagator.setBounds(column: 0, lower: 0, upper: 2)
            propagator.undo(to: propagator.trail.count)
        }
    }

    /// Finding 1 again, a spent mark: the mark 4 is taken, the trail is undone to 3 and grows
    /// to another 4 and beyond. The 4 of then is not a mark of this trail.
    /// Before the repair the call returned, with bounds of another history and an empty queue.
    @Test func anUndoToASpentMarkStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.propagate(workLimit: .max)
            let outer = propagator.mark()
            propagator.fix(column: 2, value: 1)
            let spent = propagator.mark()
            propagator.undo(to: outer)
            propagator.fix(column: 1, value: 3)
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: spent)
        }
    }

    /// The check is on the marks, not on the range alone: a number below zero and one above
    /// the height stop the process as before.
    @Test func anUndoBelowZeroOrAboveTheHeightStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.mark()
            propagator.undo(to: -1)
        }
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.mark()
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: propagator.trail.count + 1)
        }
    }

    /// What stays allowed. A mark is live until the trail is undone below it: it can be
    /// undone to twice, the marks below it stay live through an undo to it, a second mark of
    /// the same height is the same mark, and a height that was spent is live again once a
    /// mark is taken at it anew. The bounds after each undo are those recorded at the mark.
    @Test func aLiveMarkCanBeUndoneToAndASpentHeightMarkedAgain() {
        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let outer = propagator.mark()
        let atOuter = (propagator.lower, propagator.upper)
        propagator.fix(column: 2, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let inner = propagator.mark()
        #expect(propagator.mark() == inner)
        let atInner = (propagator.lower, propagator.upper)
        #expect(inner > outer)
        for value in [3.0, 4.0] {
            propagator.fix(column: 1, value: value)
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: inner)
            #expect(propagator.lower == atInner.0 && propagator.upper == atInner.1)
        }
        // The outer mark is live through all of that; the inner one is spent by this undo.
        propagator.undo(to: outer)
        #expect(propagator.lower == atOuter.0 && propagator.upper == atOuter.1)
        // The trail grows to the inner mark's height again, by other changes, and a mark
        // taken there is a mark of this history.
        propagator.fix(column: 1, value: 2)
        while propagator.trail.count < inner { propagator.setBounds(column: 0, lower: 0, upper: propagator.upper[0] - 1) }
        #expect(propagator.trail.count == inner)
        let again = propagator.mark()
        let atAgain = (propagator.lower, propagator.upper)
        #expect(again == inner)
        propagator.fix(column: 2, value: 0)
        _ = propagator.propagate(workLimit: .max)
        propagator.undo(to: again)
        #expect(propagator.lower == atAgain.0 && propagator.upper == atAgain.1)
        propagator.undo(to: outer)
        #expect(propagator.lower == atOuter.0 && propagator.upper == atOuter.1 && propagator.trail.count == outer)
    }

    // MARK: - TRE-02.5: a row that is not in the matrix

    /// Two columns x and y, whole numbers unless said otherwise, and one row of the matrix,
    /// x − y ≤ 2, which says nothing on [0, 2]².
    private static func box(xl: [Double] = [0, 0], xu: [Double] = [2, 2], integer: Bool = true) -> CompiledLP {
        problem([[1, -1]], rl: [-.infinity], ru: [2], xl: xl, xu: xu, integerColumns: integer ? [0, 1] : [])
    }

    /// Row TRE-02.5. x + y ≥ 3, a row the matrix has not, over x and y in [0, 2]: the lower
    /// bounds become 1 and 1, the upper bounds stay, the row of the two columns is queued and
    /// work is counted. With x ≤ 0 the row has no point in the box and the answer is false.
    /// Continuous columns come within two feasibility tolerances of 1. At the edge, x + y ≥ 4,
    /// both columns are fixed; beyond it by more than the tolerance there is no point.
    @Test func anExtraRowTightensAndDetectsInfeasibility() {
        var propagator = LinearPropagator(Self.box())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == [0, 0] && propagator.upper == [2, 2])
        let workBefore = propagator.work
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holds)
        #expect(propagator.lower == [1, 1] && propagator.upper == [2, 2], "\(propagator.lower) \(propagator.upper)")
        #expect(propagator.work > workBefore)
        #expect(propagator.queue.rows == [0])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        // A second pass finds nothing more.
        let again = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(again && propagator.lower == [1, 1] && propagator.queue.isEmpty)

        var closed = LinearPropagator(Self.box())
        closed.setBounds(column: 0, lower: -.infinity, upper: 0)
        let holdsClosed = closed.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holdsClosed == false)

        var continuous = LinearPropagator(Self.box(integer: false))
        let holdsContinuous = continuous.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holdsContinuous)
        for j in 0...1 {
            // Two tolerances, the row's and the other column's room, and the rounding of the
            // terms, 3r·2 + (2r + γ)·1 = 1.8e-11. (`>= 1 - 2 * Self.tau` until §13.17 item 79 (a),
            // when the row had one tolerance and nothing for the column or the terms.)
            #expect(continuous.lower[j] <= 1 && continuous.lower[j] >= 1 - 2 * Self.tau - 2e-11, "\(continuous.lower)")
        }

        var edge = LinearPropagator(Self.box())
        let holdsEdge = edge.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 4)
        #expect(holdsEdge && edge.lower == [2, 2], "\(edge.lower)")
        var beyond = LinearPropagator(Self.box())
        let holdsBeyond = beyond.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 4 + 1e-6)
        #expect(holdsBeyond == false)
        var within = LinearPropagator(Self.box())
        let holdsWithin = within.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 4 + 1e-8)
        #expect(holdsWithin && within.lower == [2, 2], "\(within.lower)")
    }

    /// Row TRE-02.5, the signs. 2x − 3y ≥ 1 over [0, 2]²: the largest activity is 4, at x = 2
    /// and y = 0. For x: 2x ≥ 1 − 0, x ≥ 0.5, the whole number 1. For y: −3y ≥ 1 − 4, y ≤ 1.
    /// Every whole point of the box that satisfies the row lies within the new bounds, and
    /// the same holds for 200 seeded rows over a box of three columns.
    @Test func anExtraRowReadsEachTermAtTheBoundOfItsSign() {
        var propagator = LinearPropagator(Self.box())
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [2, -3], atLeast: 1)
        #expect(holds)
        #expect(propagator.lower == [1, 0] && propagator.upper == [2, 1], "\(propagator.lower) \(propagator.upper)")

        let lp = Self.problem(
            [[1, 1, 1]], rl: [-.infinity], ru: [100], xl: [-2, 0, -1], xu: [3, 4, 2], integerColumns: [0, 1, 2])
        var rng = SeededGenerator(seed: 25)
        var tightened = 0
        var closed = 0
        for _ in 0..<200 {
            let a = (0..<3).map { _ in Double(rng.integer(in: -3...3)) }
            let constant = Double(rng.integer(in: -6...14)) + (rng.chance(0.5) ? 0.5 : 0)
            var fresh = LinearPropagator(lp)
            let answer = fresh.tightenExtra(columns: [0, 1, 2], coefficients: a, atLeast: constant)
            if fresh.lower != lp.xl || fresh.upper != lp.xu { tightened += 1 }
            if !answer { closed += 1 }
            var lost = 0
            var points = 0
            for x in -2...3 {
                for y in 0...4 {
                    for z in -1...2 where a[0] * Double(x) + a[1] * Double(y) + a[2] * Double(z) >= constant {
                        points += 1
                        let point = [Double(x), Double(y), Double(z)]
                        if !answer || (0..<3).contains(where: { point[$0] < fresh.lower[$0] || point[$0] > fresh.upper[$0] }) {
                            lost += 1
                        }
                    }
                }
            }
            #expect(lost == 0, "\(a) ≥ \(constant): \(lost) of \(points) points lost")
            // No point of the row in the box: the answer says so.
            #expect(answer == (points > 0) || answer, "\(a) ≥ \(constant)")
            if points == 0 {
                let largest = (0..<3).reduce(0.0) { $0 + a[$1] * (a[$1] > 0 ? lp.xu[$1] : lp.xl[$1]) }
                #expect(answer == !(largest < constant), "\(a) ≥ \(constant): largest \(largest)")
            }
        }
        #expect(tightened >= 50 && closed >= 10, "tightened \(tightened), closed \(closed)")
    }

    /// `DualProofs.lean`, `R5_tighten` and `R5c_one_missing_bound` (the proofs' report, point
    /// 7): a term without a bound at the end it reads leaves the other columns without a
    /// bound from this row, and still gets its own, from the others' largest values. Two such
    /// terms give nothing. A row that cannot be read gives nothing and is no contradiction.
    @Test func anExtraRowWithOneMissingBoundStillBoundsThatColumn() {
        let inf = Double.infinity
        // x + y ≥ 3, x without an upper bound: x ≥ 3 − 2, and nothing for y.
        var open = LinearPropagator(Self.box(xu: [inf, 2]))
        let holds = open.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holds && open.lower == [1, 0] && open.upper == [inf, 2], "\(open.lower) \(open.upper)")
        // −x + y ≥ 1, x without a lower bound: −x ≥ 1 − 2, x ≤ 1.
        var below = LinearPropagator(Self.box(xl: [-inf, 0]))
        let holdsBelow = below.tightenExtra(columns: [0, 1], coefficients: [-1, 1], atLeast: 1)
        #expect(holdsBelow && below.lower == [-inf, 0] && below.upper == [1, 2], "\(below.lower) \(below.upper)")
        // Two terms without a bound: nothing, whatever the constant.
        var free = LinearPropagator(Self.box(xu: [inf, inf]))
        let holdsFree = free.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 1e9)
        #expect(holdsFree && free.lower == [0, 0] && free.upper == [inf, inf])
        // A bound the row does not read may be missing: x + y ≥ 3 reads the upper bounds.
        var unread = LinearPropagator(Self.box(xl: [-inf, -inf]))
        let holdsUnread = unread.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holdsUnread && unread.lower == [1, 1], "\(unread.lower)")

        // What is no row: uneven arrays, a column the problem has not, numbers that are not finite.
        var plain = LinearPropagator(Self.box())
        for (columns, coefficients, constant) in [
            ([Int32(0), 1], [1.0], 3.0), ([0, 2], [1, 1], 3), ([0, -1], [1, 1], 3), ([0, 1], [1, .nan], 3),
            ([0, 1], [inf, 1], 3), ([0, 1], [1, 1], .nan), ([0, 1], [1, 1], -inf), ([0, 1], [1, 1], inf),
        ] {
            let answer = plain.tightenExtra(columns: columns, coefficients: coefficients, atLeast: constant)
            #expect(answer, "\(columns) \(coefficients) \(constant)")
        }
        #expect(plain.lower == [0, 0] && plain.upper == [2, 2] && plain.trail.isEmpty)
        // A row without a term: 0 ≥ −1 holds, 0 ≥ 1 does not; a stored zero is no term.
        let holdsEmpty = plain.tightenExtra(columns: [], coefficients: [], atLeast: -1)
        let failsEmpty = plain.tightenExtra(columns: [0], coefficients: [0], atLeast: 1)
        #expect(holdsEmpty && failsEmpty == false)
    }

    /// The bounds an extra row sets are on the trail like any other: after `undo(to:)` the
    /// bounds, the activities, the queue and the trail are those of the mark, bit for bit,
    /// after a row that tightened and after a row that closed.
    @Test func undoTakesBackWhatAnExtraRowSet() {
        var propagator = LinearPropagator(Self.box())
        _ = propagator.propagate(workLimit: .max)
        let mark = propagator.mark()
        let before = (propagator.lower, propagator.upper, propagator.activity, propagator.queue.rows, propagator.trail.count)
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [2, -3], atLeast: 1)
        #expect(holds && propagator.trail.count == mark + 2)
        _ = propagator.propagate(workLimit: .max)
        propagator.undo(to: mark)
        #expect(propagator.lower == before.0 && propagator.upper == before.1 && propagator.activity == before.2)
        #expect(propagator.queue.rows == before.3 && propagator.trail.count == before.4)

        let again = propagator.mark()
        propagator.setBounds(column: 0, lower: -.infinity, upper: 0)
        let fails = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(fails == false)
        propagator.undo(to: again)
        #expect(propagator.lower == before.0 && propagator.upper == before.1 && propagator.activity == before.2)
        #expect(propagator.queue.rows == before.3 && propagator.trail.count == before.4)
        let holdsAfter = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3)
        #expect(holdsAfter && propagator.lower == [1, 1])
    }
}
