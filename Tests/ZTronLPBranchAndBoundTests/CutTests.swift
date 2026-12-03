import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// `Cut`: its form, its measures and its cleaning (specification v0.2 §6.2, §6.7; group CUT-03).
@Suite struct CutTests {
    // MARK: Form (CUT-03.1)

    @Test func aCutIsStoredInGreaterEqualForm() {
        // x + 2y ≤ 3 is −x − 2y ≥ −3.
        let atMost = Cut(columns: [0, 1], coefficients: [1, 2], atMost: 3, family: .knapsackCover)
        #expect(atMost.columns == [0, 1])
        #expect(atMost.coefficients == [-1, -2])
        #expect(atMost.lower == -3)
        #expect(atMost.family == .knapsackCover)
        #expect(atMost.efficacy == 0)

        // Unsorted input comes out ascending, each coefficient with its column.
        let unsorted = Cut(columns: [7, 2, 5], coefficients: [70, 20, 50], atLeast: 1, family: .gomory)
        #expect(unsorted.columns == [2, 5, 7])
        #expect(unsorted.coefficients == [20, 50, 70])
        #expect(unsorted.lower == 1)
        #expect(unsorted.family == .gomory)

        // A repeated column is summed, in the order given: (1e16 + 1) − 1e16 is 0 in doubles
        // and (1e16 − 1e16) + 1 is 1.
        let repeated = Cut(columns: [4, 1, 4, 1, 4], coefficients: [1e16, 3, 1, 4, -1e16], atLeast: 2, family: .gomory)
        #expect(repeated.columns == [1])
        #expect(repeated.coefficients == [7])
        let reordered = Cut(columns: [4, 4, 4], coefficients: [1e16, -1e16, 1], atLeast: 2, family: .gomory)
        #expect(reordered.columns == [4])
        #expect(reordered.coefficients == [1])

        // The ≤ form sums and sorts the same way.
        let both = Cut(columns: [3, 0, 3], coefficients: [1, 5, 2], atMost: -4, family: .gomory)
        #expect(both.columns == [0, 3])
        #expect(both.coefficients == [-5, -3])
        #expect(both.lower == 4)
    }

    @Test func aCoefficientThatIsOrSumsToZeroIsNotStored() {
        let cut = Cut(columns: [0, 1, 2, 1], coefficients: [0, 2.5, 4, -2.5], atLeast: 1, family: .gomory)
        #expect(cut.columns == [2])
        #expect(cut.coefficients == [4])
        let empty = Cut(columns: [3, 3], coefficients: [1, -1], atMost: 0, family: .knapsackCover)
        #expect(empty.columns.isEmpty)
        #expect(empty.coefficients.isEmpty)
        // A coefficient that is not finite is stored, for `clean` to reject.
        let nan = Cut(columns: [0, 0], coefficients: [.infinity, -.infinity], atLeast: 0, family: .gomory)
        #expect(nan.columns == [0])
        #expect(nan.coefficients[0].isNaN)
    }

    // MARK: Measures (CUT-03.2, CUT-03.3)

    @Test func violationAndEfficacyMatchHandComputation() {
        // 3x + 4y ≥ 10 at (1, 1): 10 − 7 = 3 short, at distance 3 / 5 from the hyperplane.
        var cut = Cut(columns: [0, 1], coefficients: [3, 4], atLeast: 10, family: .gomory)
        #expect(abs(cut.violation(at: [1, 1]) - 3) <= 1e-12)
        #expect(abs(cut.norm - 5) <= 1e-12)
        cut.setEfficacy(at: [1, 1])
        #expect(abs(cut.efficacy - 0.6) <= 1e-12)

        // A satisfied cut has a negative violation and a negative efficacy: (2, 2) gives 14 ≥ 10.
        cut.setEfficacy(at: [2, 2])
        #expect(abs(cut.violation(at: [2, 2]) + 4) <= 1e-12)
        #expect(abs(cut.efficacy + 0.8) <= 1e-12)

        // The point is a full point of the problem: the cut reads its own columns from it.
        // −x₁ − 2x₃ ≥ −3 at (9, 1, 9, 0.5): −3 − (−1 − 1) = −1, over √5.
        var sparse = Cut(columns: [3, 1], coefficients: [2, 1], atMost: 3, family: .knapsackCover)
        let point: [Double] = [9, 1, 9, 0.5]
        #expect(abs(sparse.violation(at: point) + 1) <= 1e-12)
        sparse.setEfficacy(at: point)
        #expect(abs(sparse.efficacy + 1 / 5.0.squareRoot()) <= 1e-12)
    }

    @Test func aCutWithoutTermsHasEfficacyZero() {
        // 0 ≥ 2: the norm is 0, and the efficacy is 0 rather than 2 / 0.
        var empty = Cut(columns: [], coefficients: [], atLeast: 2, family: .gomory)
        #expect(empty.norm == 0)
        #expect(empty.violation(at: [1, 1]) == 2)
        empty.efficacy = 7
        empty.setEfficacy(at: [1, 1])
        #expect(empty.efficacy == 0)
    }

    @Test func cosineMatchesHandComputation() {
        // Parallel: the same direction at another length and another right-hand side.
        let a = Cut(columns: [1, 4, 6], coefficients: [1, 2, 3], atLeast: 1, family: .gomory)
        let scaled = Cut(columns: [6, 4, 1], coefficients: [7.5, 5, 2.5], atLeast: -8, family: .knapsackCover)
        #expect(abs(a.cosine(with: scaled) - 1) <= 1e-12)
        #expect(abs(a.cosine(with: a) - 1) <= 1e-12)
        // Opposite: the ≤ form of the same coefficients.
        let opposite = Cut(columns: [1, 4, 6], coefficients: [1, 2, 3], atMost: 1, family: .gomory)
        #expect(abs(a.cosine(with: opposite) + 1) <= 1e-12)

        // Disjoint supports, interleaved: 0.
        let disjoint = Cut(columns: [0, 2, 5, 7], coefficients: [1, -1, 4, 2], atLeast: 0, family: .gomory)
        #expect(a.cosine(with: disjoint) == 0)
        #expect(disjoint.cosine(with: a) == 0)

        // Three terms each, two columns shared: a = (1, 2, 3) on columns 1, 4, 6 and
        // b = (2, −1, 2) on columns 1, 3, 6. a·b = 1·2 + 3·2 = 8, ‖a‖ = √14, ‖b‖ = 3.
        let b = Cut(columns: [1, 3, 6], coefficients: [2, -1, 2], atLeast: 0, family: .gomory)
        let expected = 8 / (14.0.squareRoot() * 3)
        #expect(abs(a.cosine(with: b) - expected) <= 1e-12)
        #expect(abs(b.cosine(with: a) - expected) <= 1e-12)
    }

    @Test func theCosineWithACutWithoutTermsIsZero() {
        let empty = Cut(columns: [], coefficients: [], atLeast: 1, family: .gomory)
        let a = Cut(columns: [0, 1], coefficients: [3, 4], atLeast: 1, family: .gomory)
        #expect(empty.cosine(with: a) == 0)
        #expect(a.cosine(with: empty) == 0)
        #expect(empty.cosine(with: empty) == 0)
        // So is the cosine with a cut whose stored coefficients are all zero (written to the
        // fields: the initializers store no zero).
        var zeros = a
        zeros.coefficients = [0, 0]
        #expect(zeros.norm == 0)
        #expect(zeros.cosine(with: a) == 0 && a.cosine(with: zeros) == 0 && zeros.cosine(with: zeros) == 0)
    }

    @Test func theNormAndTheCosineHoldAtExtremeMagnitudes() {
        let a = Cut(columns: [0, 1], coefficients: [3, 4], atLeast: 1, family: .gomory)
        // Squares that underflow: (3e-200, 4e-200) has the norm 5e-200, not 0.
        var tiny = Cut(columns: [0, 1], coefficients: [3e-200, 4e-200], atLeast: 1, family: .gomory)
        #expect(abs(tiny.norm - 5e-200) <= 1e-12 * 5e-200)
        #expect(abs(tiny.cosine(with: tiny) - 1) <= 1e-12)
        #expect(abs(tiny.cosine(with: a) - 1) <= 1e-12)
        #expect(abs(a.cosine(with: tiny) - 1) <= 1e-12)
        // 1 − 7e-200 is 1 in doubles, at the distance 1 / 5e-200 from the hyperplane.
        tiny.setEfficacy(at: [1, 1])
        #expect(abs(tiny.efficacy - 2e199) <= 1e-12 * 2e199)

        // Squares that overflow: (3e155, 4e155) has the norm 5e155, not ∞, and parallel cuts
        // of that size have the cosine 1, not ∞ / ∞.
        var huge = Cut(columns: [0, 1], coefficients: [3e155, 4e155], atLeast: 1e155, family: .gomory)
        let parallel = Cut(columns: [0, 1], coefficients: [6e155, 8e155], atLeast: 0, family: .gomory)
        #expect(abs(huge.norm - 5e155) <= 1e-12 * 5e155)
        #expect(abs(huge.cosine(with: parallel) - 1) <= 1e-12)
        #expect(abs(parallel.cosine(with: huge) - 1) <= 1e-12)
        #expect(abs(huge.cosine(with: tiny) - 1) <= 1e-12)
        #expect(abs(huge.cosine(with: a) - 1) <= 1e-12)
        huge.setEfficacy(at: [0, 0])
        #expect(abs(huge.efficacy - 0.2) <= 1e-12)
        // A hand-computed pair at that size: (3, 4)·1e155 and (4, 3)·1e155 give 24 / 25.
        let crossed = Cut(columns: [0, 1], coefficients: [4e155, 3e155], atLeast: 0, family: .gomory)
        #expect(abs(huge.cosine(with: crossed) - 0.96) <= 1e-12)
        #expect(abs(tiny.cosine(with: crossed) - 0.96) <= 1e-12)
    }

    // MARK: Cleaning, part 1: small coefficients (CUT-03.4)

    /// A problem that is its column bounds: one free row over all columns.
    private func box(xl: [Double], xu: [Double]) -> CompiledLP {
        denseMIP(
            c: [Double](repeating: 0, count: xl.count), rows: [[Double](repeating: 1, count: xl.count)],
            rl: [-.infinity], ru: [.infinity], xl: xl, xu: xu, integer: [])
    }

    /// No efficacy limit: the tests of part 1 are about the terms and the right-hand side.
    private let noLimit = -Double.infinity

    @Test func aDroppedTermWeakensTheCutByItsBound() throws {
        let lp = box(xl: [0, -4, 2], xu: [1, 8, 4])
        let origin: [Double] = [0, 0, 0]
        let small = 0x1p-50                             // below 1e-12 of the largest coefficient, 1

        // a > 0: the term is largest at the upper bound. x₀ + 2⁻⁵⁰·x₁ ≥ 10 with x₁ ≤ 8 gives
        // x₀ ≥ 10 − 2⁻⁴⁷, which is a double: `lower` falls by exactly a·xu.
        let positive = Cut(columns: [0, 1], coefficients: [1, small], atLeast: 10, family: .knapsackCover)
        let fromUpper = try #require(positive.clean(against: lp, minEfficacy: noLimit, at: origin))
        #expect(fromUpper.columns == [0])
        #expect(fromUpper.coefficients == [1])
        #expect(fromUpper.lower == 10 - 0x1p-47)
        #expect(positive.lower - fromUpper.lower == small * 8)

        // a < 0: the term is largest at the lower bound. −2⁻⁵⁰·x₁ ≤ 2⁻⁵⁰·4: `lower` falls by a·xl.
        let negative = Cut(columns: [0, 1], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
        let fromLower = try #require(negative.clean(against: lp, minEfficacy: noLimit, at: origin))
        #expect(fromLower.columns == [0])
        #expect(fromLower.lower == 10 - 0x1p-48)
        #expect(negative.lower - fromLower.lower == -small * -4)

        // A fall by a negative amount: with x₂ ≥ 2 the term −2⁻⁵⁰·x₂ is at most −2⁻⁴⁹, and the
        // cut without it has the larger right-hand side 10 + 2⁻⁴⁹, still implied.
        let rising = Cut(columns: [0, 2], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
        let risen = try #require(rising.clean(against: lp, minEfficacy: noLimit, at: origin))
        #expect(risen.lower == 10 + 0x1p-49)
        #expect(rising.lower - risen.lower == -small * 2)

        // Several small terms, the largest coefficient negative and not the first: each term
        // goes to its own bound, the others stay as they are.
        let several = Cut(columns: [2, 1, 0], coefficients: [small, small, -4], atLeast: 10, family: .knapsackCover)
        let cleaned = try #require(several.clean(against: lp, minEfficacy: noLimit, at: origin))
        #expect(cleaned.columns == [0])
        #expect(cleaned.coefficients == [-4])
        #expect(cleaned.family == .knapsackCover)
        #expect(cleaned.lower == 10 - 0x1.8p-47)        // 2⁻⁵⁰·8 for x₁ and 2⁻⁵⁰·4 for x₂

        // The limit is strict and relative to the largest magnitude: the double below 1e-12 of
        // it goes. 1e-12 of it stays, and a cut with such a term is then rejected for its
        // dynamism (part 2, CUT-03.5), whatever the bounds of x₁: bounded as here, or free.
        let atLimit = Cut(columns: [0, 1], coefficients: [-1, 1e-12], atLeast: 10, family: .knapsackCover)
        #expect(atLimit.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        let free = box(xl: [0, -.infinity], xu: [1, .infinity])
        #expect(atLimit.clean(against: free, minEfficacy: noLimit, at: [0, 0]) == nil)
        let below = Cut(columns: [0, 1], coefficients: [-1, (1e-12).nextDown], atLeast: 10, family: .knapsackCover)
        #expect(below.clean(against: lp, minEfficacy: noLimit, at: origin)?.columns == [0])
        // The receiver is not changed.
        #expect(below.columns == [0, 1] && below.lower == 10)
    }

    @Test func aDroppedTermNeverRoundsTheRightHandSideUp() throws {
        let lp = box(xl: [0, -1], xu: [1, 1])
        let origin: [Double] = [0, 0]
        // x₀ + 2⁻⁶⁰·x₁ ≥ 1 with x₁ ≤ 1 implies x₀ ≥ 1 − 2⁻⁶⁰. The nearest double to that is 1:
        // plain subtraction would return the cut x₀ ≥ 1, which the input does not imply.
        #expect(1 - 0x1p-60 * 1 == 1)
        let cut = Cut(columns: [0, 1], coefficients: [1, 0x1p-60], atLeast: 1, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: noLimit, at: origin))
        #expect(cleaned.columns == [0])
        #expect(cleaned.lower < 1)
        #expect(cleaned.lower == (1.0).nextDown)
        // The same with a negative coefficient at its lower bound −1.
        let mirrored = Cut(columns: [0, 1], coefficients: [1, -0x1p-60], atLeast: 1, family: .knapsackCover)
        #expect(mirrored.clean(against: lp, minEfficacy: noLimit, at: origin)?.lower == (1.0).nextDown)

        // Where rounding to nearest goes down by itself nothing more is taken: 1 + 2⁻⁶⁰ → 1.
        #expect(Cut.loweredBound(1, dropping: 0x1p-60, at: -1) == 1)
        // A term at the bound 0 changes nothing, and neither does a zero coefficient.
        #expect(Cut.loweredBound(1, dropping: 0x1p-60, at: 0) == 1)
        #expect(Cut.loweredBound(1, dropping: 0, at: 5) == 1)

        // A product that is not a double, with cancellation: a = 1e-13 at the bound 1e13 is 1
        // up to rounding, so 1 − a·bound is a few 1e-17, which a double holds exactly (it is
        // the fused remainder below). The result is that value or the double below it.
        let a = 1e-13
        let exact = (1.0).addingProduct(-a, 1e13)
        #expect(exact != 0 && abs(exact) < 1e-15)
        let lowered = Cut.loweredBound(1, dropping: a, at: 1e13)
        #expect(lowered <= exact)
        #expect(lowered >= exact.nextDown)

        // A product too small for its rounding error to be a double: 1e-200·1e-200 is 0 in
        // doubles and positive in fact, so the right-hand side goes below 5e-324, not to it.
        #expect(Cut.loweredBound(5e-324, dropping: 1e-200, at: 1e-200) == 0)
        #expect(Cut.loweredBound(1, dropping: 1e-200, at: 1e-200) == (1.0).nextDown)

        // 400 terms and bounds from a fixed sequence: the result is never above the exact
        // value. `lowered − lower` is exact here (the two are within a factor of two), and the
        // fused sum with a·bound, rounded once, has the sign of the exact `lowered − (lower − a·bound)`.
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) * 0x1p-53            // in [0, 1)
        }
        for _ in 0..<400 {
            let lower = (next() - 0.5) * 20
            let coefficient = (next() - 0.5) * 1e-12
            let bound = (next() - 0.5) * 200
            let result = Cut.loweredBound(lower, dropping: coefficient, at: bound)
            #expect((result - lower).addingProduct(coefficient, bound) <= 0, "\(lower) \(coefficient) \(bound)")
            #expect(result >= lower.addingProduct(-coefficient, bound).nextDown)
        }
    }

    @Test func anInfiniteRightHandSideNeverBecomesFinite() {
        let lp = box(xl: [0, -4], xu: [1, 8])
        let origin: [Double] = [0, 0]
        let small = 0x1p-50
        // x₀ + 2⁻⁵⁰·x₁ ≥ +∞ holds nowhere; with the small term dropped it must not come back
        // as x₀ ≥ 1.797e308, a finite row that makes the LP infeasible.
        let infinite = Cut(columns: [0, 1], coefficients: [1, small], atLeast: .infinity, family: .knapsackCover)
        #expect(infinite.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        // The same from the ≤ form: −x₀ − 2⁻⁵⁰·x₁ ≤ −∞.
        let atMost = Cut(columns: [0, 1], coefficients: [-1, -small], atMost: -.infinity, family: .gomory)
        #expect(atMost.lower == .infinity)
        #expect(atMost.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        // −∞ and NaN with a term to drop.
        for lower in [-Double.infinity, .nan] {
            let cut = Cut(columns: [0, 1], coefficients: [1, -small], atLeast: lower, family: .knapsackCover)
            #expect(cut.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        }
        // Moving a term never turns a right-hand side that is not finite into a finite one.
        #expect(Cut.loweredBound(.infinity, dropping: small, at: 8) == .infinity)
        #expect(Cut.loweredBound(.infinity, dropping: -small, at: -4) == .infinity)
        #expect(Cut.loweredBound(-.infinity, dropping: small, at: 8) == -.infinity)
        #expect(Cut.loweredBound(.nan, dropping: small, at: 8).isNaN)
        // A finite one that overflows stays valid: the largest double is below the exact value.
        let top = Double.greatestFiniteMagnitude
        #expect(Cut.loweredBound(top, dropping: 1, at: -top) == top)
        #expect(Cut.loweredBound(-top, dropping: 1, at: top) == -.infinity)
    }

    @Test func aDroppedTermOnAnUnboundedColumnRejectsTheCut() {
        let inf = Double.infinity
        let lp = box(xl: [0, 0, -inf, -inf], xu: [1, inf, 4, inf])
        let origin: [Double] = [0, 0, 0, 0]
        let small = 0x1p-50
        func cleaned(_ column: Int32, _ coefficient: Double) -> Cut? {
            Cut(columns: [0, column], coefficients: [1, coefficient], atLeast: 10, family: .knapsackCover)
                .clean(against: lp, minEfficacy: noLimit, at: origin)
        }
        // a > 0 needs the upper bound, a < 0 the lower one; the other bound does not matter.
        #expect(cleaned(1, small) == nil)               // x₁ in [0, ∞): no upper bound
        #expect(cleaned(1, -small)?.lower == 10)        // its lower bound is 0
        #expect(cleaned(2, -small) == nil)              // x₂ in (−∞, 4]: no lower bound
        #expect(cleaned(2, small)?.lower == 10 - 0x1p-48)
        #expect(cleaned(3, small) == nil)               // x₃ is free
        #expect(cleaned(3, -small) == nil)
        // A term that stays is not asked for a bound.
        let kept = Cut(columns: [1, 3], coefficients: [1, -2], atLeast: 10, family: .knapsackCover)
        #expect(kept.clean(against: lp, minEfficacy: noLimit, at: origin)?.columns == [1, 3])
    }

    // MARK: Cleaning, part 2: rejections (CUT-03.5)

    /// `count` columns in [0, 1].
    private func unitBox(_ count: Int) -> CompiledLP {
        box(xl: [Double](repeating: 0, count: count), xu: [Double](repeating: 1, count: count))
    }

    /// The limit of the options, 1e-5.
    private let minEfficacy = Cuts.default.minEfficacy

    @Test func dynamismRejects() throws {
        let lp = unitBox(3)
        let origin: [Double] = [0, 0, 0]
        // 1e6·x₀ + x₁ ≥ 1e6 at the origin: efficacy about 1, ratio exactly 1e6, which is allowed.
        let inside = Cut(columns: [0, 1], coefficients: [1e6, 1], atLeast: 1e6, family: .knapsackCover)
        let kept = try #require(inside.clean(against: lp, minEfficacy: minEfficacy, at: origin))
        #expect(kept.columns == [0, 1])
        #expect(kept.coefficients == [1e6, 1])
        #expect(kept.lower == 1e6)
        // The same cut with the next double above 1e6: rejected.
        let outside = Cut(columns: [0, 1], coefficients: [(1e6).nextUp, 1], atLeast: 1e6, family: .knapsackCover)
        #expect(outside.clean(against: lp, minEfficacy: minEfficacy, at: origin) == nil)
        // Magnitudes decide, and the position of the small one does not.
        let signed = Cut(columns: [0, 1, 2], coefficients: [-3, 2, 3.1e6], atLeast: 1e6, family: .gomory)
        #expect(signed.clean(against: lp, minEfficacy: minEfficacy, at: origin) == nil)
        let signedInside = Cut(columns: [0, 1, 2], coefficients: [-3, 2, 2e6], atLeast: 1e6, family: .knapsackCover)
        #expect(signedInside.clean(against: lp, minEfficacy: minEfficacy, at: origin)?.columns == [0, 1, 2])
        // The ratio is taken after part 1: a term that was dropped does not count as the smallest.
        let dropped = Cut(columns: [0, 1, 2], coefficients: [1e6, 1, 0x1p-50], atLeast: 1e6, family: .knapsackCover)
        #expect(dropped.clean(against: lp, minEfficacy: minEfficacy, at: origin)?.columns == [0, 1])
    }

    @Test func supportRejects() {
        /// Σ x_j ≥ count over the first `count` of `n` columns, at the origin: efficacy √count.
        func kept(terms count: Int, of n: Int) -> Bool {
            let cut = Cut(
                columns: (0..<Int32(count)).map { $0 }, coefficients: [Double](repeating: 1, count: count),
                atLeast: Double(count), family: .knapsackCover)
            let cleaned = cut.clean(against: unitBox(n), minEfficacy: minEfficacy, at: [Double](repeating: 0, count: n))
            return cleaned?.columns.count == count
        }
        // n / 2 above 100: 300 columns allow 150 terms, 301 too (the half is rounded down).
        #expect(kept(terms: 150, of: 300))
        #expect(!kept(terms: 151, of: 300))
        #expect(kept(terms: 150, of: 301))
        #expect(!kept(terms: 151, of: 301))
        // n / 2 below 100: the limit is 100 terms.
        #expect(kept(terms: 100, of: 120))
        #expect(!kept(terms: 101, of: 120))
        #expect(kept(terms: 100, of: 200))
        #expect(!kept(terms: 101, of: 200))
    }

    @Test func lowEfficacyRejects() throws {
        let lp = unitBox(2)
        // 3x + 4y ≥ 10 at (1, 1) has efficacy 0.6 (CUT-03.2).
        let cut = Cut(columns: [0, 1], coefficients: [3, 4], atLeast: 10, family: .knapsackCover)
        #expect(cut.clean(against: lp, minEfficacy: 0.61, at: [1, 1]) == nil)
        let kept = try #require(cut.clean(against: lp, minEfficacy: 0.59, at: [1, 1]))
        #expect(abs(kept.efficacy - 0.6) <= 1e-12)
        #expect(kept.columns == [0, 1] && kept.coefficients == [3, 4] && kept.lower == 10)

        // The limit itself is inside: x ≥ 1 at x = 0.5 has efficacy exactly 0.5.
        let half = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .knapsackCover)
        #expect(half.clean(against: lp, minEfficacy: 0.5, at: [0.5, 0])?.efficacy == 0.5)
        #expect(half.clean(against: lp, minEfficacy: (0.5).nextUp, at: [0.5, 0]) == nil)

        // At the limit of the options: a cut the point satisfies, or misses by too little, goes.
        #expect(half.clean(against: lp, minEfficacy: minEfficacy, at: [1, 0]) == nil)
        #expect(half.clean(against: lp, minEfficacy: minEfficacy, at: [1.5, 0]) == nil)
        #expect(half.clean(against: lp, minEfficacy: minEfficacy, at: [1 - 0.5e-5, 0]) == nil)
        #expect(half.clean(against: lp, minEfficacy: minEfficacy, at: [1 - 2e-5, 0]) != nil)

        // The efficacy tested is the cleaned cut's. x₀ + 1e-13·x₁ ≥ 1 at (0.5, 0) has efficacy
        // 0.5; with x₁ ≤ 1e13 the dropped term leaves x₀ ≥ (about) 0, which (0.5, 0) satisfies.
        let wide = box(xl: [0, 0], xu: [1, 1e13])
        var weak = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .knapsackCover)
        weak.setEfficacy(at: [0.5, 0])
        #expect(abs(weak.efficacy - 0.5) <= 1e-12)
        #expect(weak.clean(against: wide, minEfficacy: minEfficacy, at: [0.5, 0]) == nil)
        #expect(weak.clean(against: lp, minEfficacy: minEfficacy, at: [0.5, 0])?.columns == [0])
    }

    @Test func aCutThatIsNotFiniteOrHasNoTermsIsRejected() {
        let lp = unitBox(2)
        let origin: [Double] = [0, 0]
        func cleaned(_ coefficients: [Double], atLeast lower: Double) -> Cut? {
            Cut(columns: [0, 1], coefficients: coefficients, atLeast: lower, family: .knapsackCover)
                .clean(against: lp, minEfficacy: noLimit, at: origin)
        }
        #expect(cleaned([1, 2], atLeast: 1) != nil)
        // What `CompiledLP.appendingRows` stops the process on never comes out of `clean`: a
        // cut that is not finite is rejected as such, before any term is looked at.
        #expect(Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .gomory).isFinite)
        #expect(!Cut(columns: [0, 1], coefficients: [.infinity, 1], atLeast: 1, family: .gomory).isFinite)
        #expect(!Cut(columns: [0, 1], coefficients: [1, .nan], atLeast: 1, family: .gomory).isFinite)
        #expect(!Cut(columns: [0, 1], coefficients: [1, 2], atLeast: .infinity, family: .gomory).isFinite)
        #expect(!Cut(columns: [0, 1], coefficients: [1, 2], atMost: .infinity, family: .gomory).isFinite)
        #expect(!Cut(columns: [0, 1], coefficients: [1, 2], atLeast: .nan, family: .gomory).isFinite)
        #expect(cleaned([1, .nan], atLeast: 1) == nil)
        #expect(cleaned([.nan, 1], atLeast: 1) == nil)
        #expect(cleaned([.infinity, 1], atLeast: 1) == nil)
        #expect(cleaned([1, -.infinity], atLeast: 1) == nil)
        #expect(cleaned([1, 2], atLeast: .nan) == nil)
        #expect(cleaned([1, 2], atLeast: .infinity) == nil)
        #expect(cleaned([1, 2], atLeast: -.infinity) == nil)
        // A point that is not finite gives no efficacy to compare.
        let cut = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [.nan, 0]) == nil)
        // No terms: `0 ≥ 1` is not a row to append, whatever the efficacy limit; neither is a
        // cut whose terms cancelled, nor one whose stored coefficients are all zero.
        #expect(Cut(columns: [], coefficients: [], atLeast: 1, family: .gomory)
            .clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        #expect(cleaned([0, 0], atLeast: 1) == nil)
        var zeros = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
        zeros.coefficients = [0, 0]
        #expect(zeros.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
        // A stored zero next to a term is dropped without asking for a bound.
        let free = box(xl: [-.infinity, 0], xu: [.infinity, 1])
        var zero = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
        zero.coefficients[0] = 0
        #expect(zero.clean(against: free, minEfficacy: noLimit, at: origin)?.columns == [1])
    }

    // MARK: Cleaning, part 3: relaxation by family (CUT-03.6)

    @Test func aGomoryCutIsRelaxed() throws {
        let lp = box(xl: [0, 0, 0], xu: [5, 5, 8])
        /// The same inequality for both families, cleaned at `x`.
        func cleaned(_ coefficients: [Double], atLeast lower: Double, at x: [Double]) throws -> (gomory: Cut, cover: Cut) {
            let columns = (0..<Int32(coefficients.count)).map { $0 }
            let gomory = Cut(columns: columns, coefficients: coefficients, atLeast: lower, family: .gomory)
            let cover = Cut(columns: columns, coefficients: coefficients, atLeast: lower, family: .knapsackCover)
            return (
                try #require(gomory.clean(against: lp, minEfficacy: minEfficacy, at: x)),
                try #require(cover.clean(against: lp, minEfficacy: minEfficacy, at: x))
            )
        }

        // 3x + 4y ≥ 10 at (1, 1): the Gomory cut falls by exactly 1e-9·(1 + 10), the cover cut by 0.
        let positive = try cleaned([3, 4], atLeast: 10, at: [1, 1, 0])
        #expect(positive.gomory.lower == 10 - 1e-9 * (1 + 10))
        #expect(positive.gomory.lower < 10)
        #expect(positive.cover.lower == 10)
        #expect(positive.gomory.columns == [0, 1] && positive.gomory.coefficients == [3, 4])
        #expect(positive.gomory.family == .gomory && positive.cover.family == .knapsackCover)
        // The efficacy stored is that of the cut returned.
        #expect(abs(positive.cover.efficacy - 0.6) <= 1e-12)
        #expect(positive.gomory.efficacy == positive.gomory.violation(at: [1, 1, 0]) / positive.gomory.norm)
        #expect(positive.gomory.efficacy < positive.cover.efficacy)

        // The amount grows with |lower|, also for a negative one: −x − 2y ≥ −3 at (2, 2).
        let negative = try cleaned([-1, -2], atLeast: -3, at: [2, 2, 0])
        #expect(negative.gomory.lower == -3 - 1e-9 * (1 + 3))
        #expect(negative.cover.lower == -3)
        // And it is 1e-9 at lower 0: x − y ≥ 0 at (0, 1).
        let zero = try cleaned([1, -1], atLeast: 0, at: [0, 1, 0])
        #expect(zero.gomory.lower == -1e-9)
        #expect(zero.cover.lower == 0)

        // After part 1: the relaxation applies to the right-hand side that the dropped term left.
        let dropped = try cleaned([3, 4, 0x1p-50], atLeast: 10, at: [1, 1, 0])
        let moved = 10 - 0x1p-47                        // 2⁻⁵⁰·x₂ at its upper bound 8
        #expect(dropped.cover.lower == moved)
        #expect(dropped.gomory.lower == moved - 1e-9 * (1 + moved))
        #expect(dropped.gomory.columns == [0, 1])

        // The efficacy returned is the relaxed cut's, and the limit applies to it: x ≥ 1 at
        // x = 0.5 has efficacy 0.5 before the relaxation by 2e-9 and 0.5 − 2e-9 after it.
        let atLimit = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .gomory)
        let kept = try #require(atLimit.clean(against: lp, minEfficacy: 0.5 - 3e-9, at: [0.5, 0, 0]))
        #expect(kept.lower == 1 - 1e-9 * 2)
        #expect(kept.efficacy == kept.lower - 0.5)
        #expect(atLimit.clean(against: lp, minEfficacy: 0.5, at: [0.5, 0, 0]) == nil)
        let cover = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .knapsackCover)
        #expect(cover.clean(against: lp, minEfficacy: 0.5, at: [0.5, 0, 0])?.efficacy == 0.5)
    }

    @Test func aGomoryCutThatTheRelaxationSatisfiesIsRejected() throws {
        let lp = box(xl: [0], xu: [2e6])
        // x₀ ≥ 1e6 at x₀ = 1e6 − 2e-5: efficacy 2e-5, above the limit 1e-5. The relaxation is
        // 1e-9·(1 + 1e6), about 1e-3: the relaxed cut x₀ ≥ 1e6 − 1e-3 is satisfied by the
        // point, and a cut that cuts nothing off is not returned.
        let point = [1e6 - 2e-5]
        let gomory = Cut(columns: [0], coefficients: [1], atLeast: 1e6, family: .gomory)
        #expect(gomory.clean(against: lp, minEfficacy: minEfficacy, at: point) == nil)
        // The cover cut is not relaxed and stays.
        let cover = Cut(columns: [0], coefficients: [1], atLeast: 1e6, family: .knapsackCover)
        let kept = try #require(cover.clean(against: lp, minEfficacy: minEfficacy, at: point))
        #expect(abs(kept.efficacy - 2e-5) <= 1e-9)
        // A Gomory cut violated by more than the relaxation stays, with the efficacy left.
        let far = try #require(gomory.clean(against: lp, minEfficacy: minEfficacy, at: [1e6 - 1]))
        #expect(far.lower == 1e6 - 1e-9 * (1 + 1e6))
        #expect(far.efficacy >= minEfficacy && abs(far.efficacy - (1 - 1e-9 * (1 + 1e6))) <= 1e-9)
    }
}

// MARK: - Tableau rows from a basis (group CUT-04)

/// A small LP with the basis and the point of its optimum.
struct SolvedLP {
    let lp: CompiledLP
    let basis: Basis
    let x: [Double]
}

/// `count` LPs of 3 to 8 rows and 4 to 12 columns from the constructed suite (one in ten
/// degenerate, with free columns, with range rows, a maximization), each solved to optimality
/// by the simplex with the presolve off: the basis is then a basis of the LP as given.
func solvedLPs(_ count: Int, seed: UInt64) async throws -> [SolvedLP] {
    var solved: [SolvedLP] = []
    for instance in InstanceGenerator.constructedSuite(count: count, seed: seed, minSize: (3, 4), maxSize: (8, 12)) {
        let analysis = try await Simplex(presolve: false).solve(instance.lp)
        try #require(analysis.status == .optimal, "seed \(instance.seed)")
        solved.append(SolvedLP(lp: instance.lp, basis: analysis.basis, x: try #require(analysis.primal)))
    }
    return solved
}

/// The whole tableau `B⁻¹·[A −I]` by dense Gauss–Jordan elimination with partial pivoting:
/// `m` rows of `n + m` entries, row `r` belonging to the r-th basic column in ascending
/// column order. Built from the problem's matrix and `basis.status` alone, with no
/// factorization of the package, so that it can be the reference for one. The logical block
/// of the result is `−B⁻¹`.
func denseTableau(lp: CompiledLP, basis: Basis) -> [[Double]] {
    let (m, n) = (lp.m, lp.n)
    /// Column `j` of `[A −I]`, dense.
    func column(_ j: Int) -> [Double] {
        var v = [Double](repeating: 0, count: m)
        if j < n {
            for p in lp.a.range(ofColumn: j) { v[Int(lp.a.rowIndex[p])] = lp.a.values[p] }
        } else {
            v[j - n] = -1
        }
        return v
    }
    let basic = (0..<(n + m)).filter { basis.status[$0] == .basic }
    precondition(basic.count == m, "denseTableau: the basis must have m basic columns")
    // The augmented matrix [B | A −I], row-major: eliminating B to the identity leaves B⁻¹·[A −I].
    var work = [[Double]](repeating: [Double](repeating: 0, count: m + n + m), count: m)
    for (k, j) in basic.enumerated() {
        let v = column(j)
        for i in 0..<m { work[i][k] = v[i] }
    }
    for j in 0..<(n + m) {
        let v = column(j)
        for i in 0..<m { work[i][m + j] = v[i] }
    }
    for k in 0..<m {
        let pivotRow = (k..<m).max { abs(work[$0][k]) < abs(work[$1][k]) }!
        precondition(work[pivotRow][k] != 0, "denseTableau: the basis is singular")
        work.swapAt(k, pivotRow)
        let pivot = work[k][k]
        for q in 0..<(m + n + m) { work[k][q] /= pivot }
        for i in 0..<m where i != k && work[i][k] != 0 {
            let factor = work[i][k]
            for q in 0..<(m + n + m) { work[i][q] -= factor * work[k][q] }
        }
    }
    return work.map { Array($0[m...]) }
}

/// `count` relaxations of random MILPs of 3 to 6 knapsack rows over 6 to 10 integer columns
/// in [0, 3] (maximizations), each solved to optimality by the simplex with the presolve off.
/// `lp` keeps its integer columns: the basis and the point are those of its LP relaxation,
/// where integer columns are basic at fractional values (the Gomory tests need those).
func solvedRelaxations(_ count: Int, seed: UInt64) async throws -> [SolvedLP] {
    var solved: [SolvedLP] = []
    for k in 0..<count {
        let lp = InstanceGenerator.randomMILP(rows: 3 + k % 4, columns: 6 + k % 5, seed: seed &+ UInt64(k), upper: 3)
        let analysis = try await Simplex(presolve: false).solve(lp)
        try #require(analysis.status == .optimal, "instance \(k)")
        solved.append(SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal)))
    }
    return solved
}

/// The point over all columns of `[A −I]`: `x`, then the row activities `A·x`.
func extendedPoint(_ solved: SolvedLP) -> [Double] {
    solved.x + solved.lp.rowActivity(solved.x)
}

/// Equal to the relative `tolerance` of the larger magnitude; two zeros are equal.
func relativelyClose(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool {
    abs(a - b) <= tolerance * max(abs(a), abs(b))
}

/// `value` against an entry `reference` of a reference row whose largest magnitude is
/// `rowScale`: relative to the entry when the reference is not zero; and when the reference
/// is exactly zero (a structural zero of the inverse, which a solve may return as rounding
/// noise), absolute, within `tolerance` of the row's largest entry.
func matchesEntry(_ value: Double, _ reference: Double, rowScale: Double, tolerance: Double) -> Bool {
    reference == 0 ? abs(value) <= tolerance * rowScale : relativelyClose(value, reference, tolerance)
}

/// A well-conditioned 3 × 4 matrix with its rows scaled by (1e6, 1e-6, 1) and its columns by
/// (1, 1e3, 1e-3, 1), and a basis of x₀, x₁ and the logical of row 2: x₂ is nonbasic at lower,
/// x₃ at upper, the logical of row 0 at lower and that of row 1 at upper. Unscaled, the pivots
/// of B lie fourteen orders of magnitude below its largest entry.
func badlyScaledBasis() -> (lp: CompiledLP, basis: Basis) {
    let base: [[Double]] = [[2, 1, 3, 1], [1, 3, 1, 2], [1, 1, 2, 3]]
    let rowScale: [Double] = [1e6, 1e-6, 1]
    let columnScale: [Double] = [1, 1e3, 1e-3, 1]
    let rows = (0..<3).map { i in (0..<4).map { j in base[i][j] * rowScale[i] * columnScale[j] } }
    let lp = denseMIP(
        c: [1, 1, 1, 1], rows: rows, rl: [0, 0, 0], ru: [1e9, 1, 1e4], xu: [10, 10, 10, 10], integer: [])
    let status: [BasisStatus] = [.basic, .basic, .atLower, .atUpper, .atLower, .atUpper, .basic]
    return (lp, Basis(status: status, basic: [0, 1, 6]))
}

extension CutTests {
    // MARK: The basic columns (CUT-04.1)

    @Test func theTableauFindsTheBasicColumns() async throws {
        for solved in try await solvedLPs(5, seed: 0x7AB1) {
            let (m, n) = (solved.lp.m, solved.lp.n)
            let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
            #expect(tableau.basic.count == m)
            #expect(tableau.position.count == n + m)
            for k in 0..<tableau.basic.count { #expect(tableau.position[Int(tableau.basic[k])] == Int32(k)) }
            // Exactly the columns the basis marks basic, ascending; every other column has −1.
            #expect(tableau.basic == (0..<Int32(n + m)).filter { solved.basis.status[Int($0)] == .basic })
            #expect(tableau.basic.sorted() == solved.basis.basic.sorted())
            for j in 0..<(n + m) where solved.basis.status[j] != .basic { #expect(tableau.position[j] == -1) }
            // What was handed in is kept.
            #expect(tableau.lp == solved.lp && tableau.basis == solved.basis && tableau.x == solved.x)
        }
    }

    @Test func aBasisWithTheWrongNumberOfBasicColumnsIsRefused() throws {
        // Two rows, two columns in [0, 1]. Statuses over (x₀, x₁, s₀, s₁).
        let lp = denseMIP(c: [1, 1], rows: [[1, 2], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        func tableau(_ status: [BasisStatus]) throws(NumericalError) -> Tableau {
            try Tableau(lp: lp, basis: Basis(status: status, basic: []), x: [0, 0])
        }
        #expect(try tableau([.atLower, .basic, .basic, .atUpper]).basic == [1, 2])
        #expect(try tableau([.fixed, .free, .basic, .basic]).position == [-1, -1, 0, 1])
        for status: [BasisStatus] in [
            [.basic, .basic, .basic, .atLower], [.basic, .atLower, .atLower, .atUpper], [.atLower, .atLower, .free, .fixed],
        ] {
            #expect { _ = try tableau(status) } throws: { error in
                if case NumericalError.factorizationFailed = error { return true }
                return false
            }
        }
        // A status array of another length than n + m is refused the same way, not trapped on.
        for status: [BasisStatus] in [[.basic, .basic, .atLower], [.basic, .basic, .atLower, .atLower, .atUpper], []] {
            #expect { _ = try tableau(status) } throws: { error in
                if case NumericalError.factorizationFailed = error { return true }
                return false
            }
        }
    }

    // MARK: The factored basis (CUT-04.2)

    @Test func theTableauFactorsTheBasis() async throws {
        for solved in try await solvedLPs(5, seed: 0x7AB2) {
            let (m, n, a) = (solved.lp.m, solved.lp.n, solved.lp.a)
            let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
            for (k, column) in tableau.basic.enumerated() {
                // The basic column as [A −I] has it: a_j, or −e_i for the logical of row i.
                var v = [Double](repeating: 0, count: m)
                let j = Int(column)
                if j < n {
                    for p in a.range(ofColumn: j) { v[Int(a.rowIndex[p])] = a.values[p] }
                } else {
                    v[j - n] = -1
                }
                // B⁻¹ times column k of B is the unit vector of position k.
                tableau.ftran(&v)
                for i in 0..<m { #expect(abs(v[i] - (i == k ? 1 : 0)) <= 1e-9, "position \(k), entry \(i)") }
            }
        }
    }

    @Test func aSingularBasisIsRethrown() throws {
        // The two structural columns are parallel: with both basic, B is singular.
        let lp = denseMIP(c: [1, 1], rows: [[1, 2], [2, 4]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let singular = Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1])
        #expect { _ = try Tableau(lp: lp, basis: singular, x: [0, 0]) } throws: { error in
            if case NumericalError.singular = error { return true }
            return false
        }
        // One of them with a logical is a basis.
        let regular = Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3])
        #expect(try Tableau(lp: lp, basis: regular, x: [0, 0]).basic == [0, 3])
        // No rows: an empty basis, nothing to factor.
        let none = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 2, []), c: [1, 1], xl: [0, 0], xu: [1, 1], rl: [], ru: [])
        let empty = try Tableau(lp: none, basis: Basis(status: [.atLower, .atUpper], basic: []), x: [0, 1])
        #expect(empty.basic.isEmpty && empty.position == [-1, -1])
    }

    // MARK: Badly scaled bases (CUT-04's review, finding 2)

    @Test func aBadlyScaledBasisIsFactored() throws {
        // Rows 1e6·x₀ and 1e-6·x₁, both columns basic: B = diag(1e6, 1e-6) is as well
        // conditioned as a basis gets once its rows are scaled, and B⁻¹ = diag(1e-6, 1e6).
        let diagonal = denseMIP(c: [1, 1], rows: [[1e6, 0], [0, 1e-6]], rl: [0, 0], ru: [1, 1], xu: [1, 1], integer: [])
        let both = Basis(status: [.basic, .basic, .atLower, .atUpper], basic: [0, 1])
        let tableau = try Tableau(lp: diagonal, basis: both, x: [0, 0])
        #expect(tableau.rho(position: 0) == [1e-6, 0])
        #expect(tableau.rho(position: 1) == [0, 1e6])
        try expectRowsMatchDense(SolvedLP(lp: diagonal, basis: both, x: [0, 0]), tolerance: 1e-8, relative: true)
        // `ftran` is unscaled too: B⁻¹·(1e6, 1e-6) = (1, 1).
        var v: [Double] = [1e6, 1e-6]
        tableau.ftran(&v)
        #expect(v == [1, 1])

        // Row and column scales together, a basic logical and nonbasic ones.
        let (lp, basis) = badlyScaledBasis()
        let scaled = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 0])
        let dense = denseTableau(lp: lp, basis: basis)
        var trueZeros = 0
        for r in 0..<3 {
            let rho = scaled.rho(position: r)
            // B has (0, 0, −1) as its third column, so rows 0 and 1 of B⁻¹ end in a true zero:
            // those two entries are held to an absolute bound, 1e-8 of the row's largest.
            let largest = (0..<3).map { abs(dense[r][4 + $0]) }.max()!
            for i in 0..<3 {
                #expect(matchesEntry(rho[i], -dense[r][4 + i], rowScale: largest, tolerance: 1e-8), "position \(r), row \(i)")
                if dense[r][4 + i] == 0 { trueZeros += 1 }
            }
        }
        #expect(trueZeros == 2)
        // `ftran` of each basic column of [A −I], unscaled, is the unit vector of its position:
        // a row factor taken for a column factor, or a logical's factor left out, fails here.
        for (k, column) in scaled.basic.enumerated() {
            var v = [Double](repeating: 0, count: 3)
            if Int(column) < 4 {
                for i in 0..<3 { v[i] = lp.a[i, Int(column)] }
            } else {
                v[Int(column) - 4] = -1
            }
            scaled.ftran(&v)
            for i in 0..<3 { #expect(abs(v[i] - (i == k ? 1 : 0)) <= 1e-9, "position \(k), entry \(i): \(v[i])") }
        }
        // Its rows, on the two nonbasic structural columns and the two nonbasic logicals.
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0]), tolerance: 1e-8, relative: true)
        let row = try #require(scaled.row(ofBasicColumn: 6))
        #expect(row.structural.map(\.column) == [2, 3] && row.logical.map(\.row) == [0, 1])
        // Without scaling the same basis is refused: this is what the scaled copy is for.
        #expect { _ = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 0], strategy: Simplex(scaling: .none)) } throws: { error in
            if case NumericalError.singular = error { return true }
            return false
        }
    }

    // MARK: Rows of the inverse (CUT-04.3)

    @Test func rhoIsARowOfTheInverse() async throws {
        var structuralBasics = 0
        var logicalBasics = 0
        for solved in try await solvedLPs(30, seed: 0x7AB3) {
            let (m, n) = (solved.lp.m, solved.lp.n)
            let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
            let dense = denseTableau(lp: solved.lp, basis: solved.basis)
            // The reference is a tableau: the identity on the basic columns, in position order.
            for r in 0..<m {
                for (k, column) in tableau.basic.enumerated() {
                    #expect(abs(dense[r][Int(column)] - (r == k ? 1 : 0)) <= 1e-9)
                }
            }
            for r in 0..<m {
                let rho = tableau.rho(position: r)
                #expect(rho.count == m)
                // The logical block of B⁻¹·[A −I] is −B⁻¹: entry i of row r of B⁻¹ is −dense[r][n + i].
                for i in 0..<m {
                    #expect(abs(rho[i] - -dense[r][n + i]) <= 1e-8, "position \(r), row \(i): \(rho[i]) and \(-dense[r][n + i])")
                }
            }
            structuralBasics += tableau.basic.count { Int($0) < n }
            logicalBasics += tableau.basic.count { Int($0) >= n }
        }
        // The instances exercise both kinds of basic column.
        #expect(structuralBasics > 0 && logicalBasics > 0)
    }

    @Test func rhoOnAHandComputedBasis() throws {
        // Rows x₀ + 2x₁ and 3x₀ + x₁; basic: x₀ and the logical of row 0, so B = [[1, −1], [3, 0]]
        // and B⁻¹ = [[0, 1/3], [−1, 1/3]].
        let lp = denseMIP(c: [1, 1], rows: [[1, 2], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .atLower, .basic, .atUpper], basic: [0, 2])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0])
        let first = tableau.rho(position: 0)
        let second = tableau.rho(position: 1)
        #expect(abs(first[0]) <= 1e-12 && abs(first[1] - 1.0 / 3) <= 1e-12)
        #expect(abs(second[0] + 1) <= 1e-12 && abs(second[1] - 1.0 / 3) <= 1e-12)
        // The dense reference gives the same two rows, as minus its logical block.
        let dense = denseTableau(lp: lp, basis: basis)
        for r in 0..<2 {
            for i in 0..<2 { #expect(abs([first, second][r][i] + dense[r][2 + i]) <= 1e-12) }
        }
    }

    // MARK: Tableau rows (CUT-04.4, CUT-04.5)

    /// The dot product `Σ x·y` as if computed in twice the working precision and rounded once
    /// (the Dot2 of Ogita, Rump and Oishi: each product with its exact error, by a fused
    /// multiply-add, and each sum with its exact error). The reference for a rounding bound.
    private func compensatedDot(_ pairs: [(Double, Double)]) -> Double {
        var (sum, correction) = (0.0, 0.0)
        for (x, y) in pairs {
            let product = x * y
            let productError = (-product).addingProduct(x, y)   // x·y − product, exactly
            let next = sum + product
            let shadow = next - sum
            let sumError = (sum - (next - shadow)) + (product - shadow)     // sum + product − next, exactly
            sum = next
            correction += productError + sumError
        }
        return sum + correction
    }

    /// Every row of the tableau against the dense reference, on all nonbasic columns: to the
    /// absolute `tolerance`, or relative to the entry (`matchesEntry`). No row is refused, and
    /// the error of every row is at most `maxError` times the largest weight of its basic
    /// columns (the largest of 1, the value and the finite bounds of each); the row carries
    /// that error. Every structural entry is within its rounding bound of the same dot
    /// product computed twice as precisely, which for a bound of 0 means equal to it, and
    /// that product is 0 for a column that is left out. Returns the largest ratio of a row's
    /// error to its scale that it saw.
    @discardableResult
    private func expectRowsMatchDense(
        _ solved: SolvedLP, tolerance: Double, relative: Bool = false, strategy: Simplex = Simplex(),
        maxError: Double = 1e-12
    ) throws -> Double {
        var worst = 0.0
        let (m, n) = (solved.lp.m, solved.lp.n)
        let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x, strategy: strategy)
        let dense = denseTableau(lp: solved.lp, basis: solved.basis)
        let (lower, upper) = (solved.lp.xl + solved.lp.rl, solved.lp.xu + solved.lp.ru)
        let weights = zip(tableau.basic, tableau.basicValue).map { column, value in
            [1, abs(value), abs(lower[Int(column)]), abs(upper[Int(column)])].filter(\.isFinite).max() ?? 1
        }
        let scale = weights.max() ?? 1
        for (r, basicColumn) in tableau.basic.enumerated() {
            let error = tableau.rowError(ofBasicColumn: Int(basicColumn))
            #expect(error <= maxError * scale, "column \(basicColumn): error \(error), weights up to \(scale)")
            worst = max(worst, error / scale)
            let row = try #require(tableau.row(ofBasicColumn: Int(basicColumn)), "column \(basicColumn)")
            #expect(row.rowError == error)
            // The sparse result as a dense row over [A −I]; a column left out has the entry 0.
            var entries = [Double](repeating: 0, count: n + m)
            let (rho, a) = (tableau.rho(position: r), solved.lp.a)
            for (k, entry, bound) in row.structural {
                #expect(k >= 0 && Int(k) < n && tableau.position[Int(k)] == -1)
                // Only an exact zero is left out: an entry of 0 that is handed out has a bound.
                #expect(bound >= 0 && (entry != 0 || bound > 0), "column \(k): \(entry) with the bound \(bound)")
                // The bound holds against the dot product of the same ρ and column, twice as precise.
                let precise = compensatedDot(a.range(ofColumn: Int(k)).map { (rho[Int(a.rowIndex[$0])], a.values[$0]) })
                #expect(abs(entry - precise) <= bound, "column \(k): \(entry) and \(precise), the bound \(bound)")
                entries[Int(k)] = entry
            }
            // A nonbasic column without an entry is an exact zero, by the same reference.
            for k in 0..<n where tableau.position[k] == -1 && !row.structural.contains(where: { Int($0.column) == k }) {
                #expect(compensatedDot(a.range(ofColumn: k).map { (rho[Int(a.rowIndex[$0])], a.values[$0]) }) == 0, "column \(k)")
            }
            for (i, entry) in row.logical {
                #expect(i >= 0 && Int(i) < m && tableau.position[n + Int(i)] == -1 && entry != 0)
                entries[n + Int(i)] = entry
            }
            let largest = (0..<(n + m)).filter { tableau.position[$0] == -1 }.map { abs(dense[r][$0]) }.max() ?? 0
            for c in 0..<(n + m) where tableau.position[c] == -1 {
                let close =
                    relative
                    ? matchesEntry(entries[c], dense[r][c], rowScale: largest, tolerance: tolerance)
                    : abs(entries[c] - dense[r][c]) <= tolerance
                #expect(close, "row of column \(basicColumn), column \(c): \(entries[c]) and \(dense[r][c])")
            }
            // Ascending, each nonbasic column at most once.
            #expect(zip(row.structural, row.structural.dropFirst()).allSatisfy { $0.column < $1.column })
            #expect(zip(row.logical, row.logical.dropFirst()).allSatisfy { $0.row < $1.row })
        }
        return worst
    }

    @Test func tableauRowsMatchTheDenseComputation() async throws {
        var nonbasicLogicals = 0
        var nonbasicAtUpper = 0
        // The helper also holds every row's error to 1e-12 of the largest weight of a basic
        // column; measured on these 40 instances with the dense LU: at most 1.9e-14 (the
        // misses and the rounding bounds of their dot products together).
        for solved in try await solvedLPs(30, seed: 0x7AB4) {
            try expectRowsMatchDense(solved, tolerance: 1e-8)
            nonbasicLogicals += solved.basis.status[solved.lp.n...].count { $0 != .basic }
            nonbasicAtUpper += solved.basis.status.count { $0 == .atUpper }
        }
        // The instances have nonbasic logicals (the −ρ_i entries) and columns at upper bounds.
        #expect(nonbasicLogicals > 0 && nonbasicAtUpper > 0)
        // The same on relaxations of integer models.
        for solved in try await solvedRelaxations(10, seed: 0x7AB5) {
            try expectRowsMatchDense(solved, tolerance: 1e-8)
        }
    }

    /// `value` of every row against the dense `x_B = B⁻¹·(−N·x_N)`, the nonbasic logicals
    /// taking their row activity. Returns how many basic structural and logical columns it saw.
    ///
    /// What this shows: `value` is the coordinate of the point, and the row's equation holds
    /// at the point. What it does not show: that `value` is the right-hand side of the row
    /// with the nonbasic columns at their bounds. The reference is evaluated at the same
    /// point, nonbasic coordinates as the engine left them, so it agrees with the coordinate
    /// wherever those sit; `theValueIsThePointsCoordinateNotTheRowsRightHandSide` has a point
    /// where the two differ.
    private func expectValuesMatchDense(_ solved: SolvedLP, tolerance: Double) throws -> (structural: Int, logical: Int) {
        let (m, n) = (solved.lp.m, solved.lp.n)
        let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
        let dense = denseTableau(lp: solved.lp, basis: solved.basis)
        let point = extendedPoint(solved)
        var seen = (structural: 0, logical: 0)
        for (r, basicColumn) in tableau.basic.enumerated() {
            var expected = 0.0
            for c in 0..<(n + m) where tableau.position[c] == -1 { expected -= dense[r][c] * point[c] }
            let value = try #require(tableau.row(ofBasicColumn: Int(basicColumn))).value
            #expect(abs(value - expected) <= tolerance, "column \(basicColumn): \(value) and \(expected)")
            // It is the coordinate of the point itself.
            #expect(value == point[Int(basicColumn)] || abs(value - point[Int(basicColumn)]) <= 1e-12 * max(1, abs(value)))
            if Int(basicColumn) < n { seen.structural += 1 } else { seen.logical += 1 }
        }
        return seen
    }

    @Test func theTableauRowCarriesTheBasicValue() async throws {
        var seen = (structural: 0, logical: 0)
        for solved in try await solvedLPs(30, seed: 0x7AB4) {
            let counts = try expectValuesMatchDense(solved, tolerance: 1e-8)
            seen.structural += counts.structural
            seen.logical += counts.logical
        }
        #expect(seen.structural > 0 && seen.logical > 0)
        // The same on relaxations of integer models, where the Gomory rows come from: among
        // them are integer columns basic at a fractional value.
        var fractional = 0
        for solved in try await solvedRelaxations(10, seed: 0x7AB5) {
            _ = try expectValuesMatchDense(solved, tolerance: 1e-8)
            let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
            for j in solved.lp.integerColumns where tableau.position[Int(j)] >= 0 {
                let value = try #require(tableau.row(ofBasicColumn: Int(j))).value
                let fraction = value - value.rounded(.down)
                if fraction >= 0.01 && fraction <= 0.99 { fractional += 1 }
            }
        }
        #expect(fractional > 0)
    }

    @Test func aTableauRowOnAHandComputedBasis() throws {
        // Rows x₀ + 2x₁ and 3x₀ + x₁; basic: x₀ and the logical of row 0 (CUT-04.3):
        // B⁻¹ = [[0, 1/3], [−1, 1/3]], and B⁻¹·[A −I] over (x₀, x₁, s₀, s₁) is
        // [[1, 1/3, 0, −1/3], [0, −5/3, 1, −1/3]].
        let lp = denseMIP(c: [1, 1], rows: [[1, 2], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .atLower, .basic, .atUpper], basic: [0, 2])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0])
        let ofX0 = try #require(tableau.row(ofBasicColumn: 0))
        #expect(ofX0.structural.map(\.column) == [1] && abs(ofX0.structural[0].entry - 1.0 / 3) <= 1e-12)
        // The logical entry carries the row index 1, not the column index n + 1 = 3.
        #expect(ofX0.logical.map(\.row) == [1] && abs(ofX0.logical[0].entry + 1.0 / 3) <= 1e-12)
        let ofS0 = try #require(tableau.row(ofBasicColumn: 2))
        #expect(ofS0.structural.map(\.column) == [1] && abs(ofS0.structural[0].entry + 5.0 / 3) <= 1e-12)
        #expect(ofS0.logical.map(\.row) == [1] && abs(ofS0.logical[0].entry + 1.0 / 3) <= 1e-12)

        // An entry that is exactly zero is left out: with the all-logical basis the row of
        // s₀ is −(row 0 of A), and x₁ has no entry in the row x₀ + 0·x₁.
        let sparse = denseMIP(c: [1, 1], rows: [[1, 0], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let slack = try Tableau(lp: sparse, basis: Basis.allLogical(for: sparse), x: [0, 0])
        let first = try #require(slack.row(ofBasicColumn: 2))
        #expect(first.structural.map(\.column) == [0] && first.structural[0].entry == -1)
        #expect(first.logical.isEmpty)

        // Values at a point: x = (0.5, 0.25) has the activities 1 and 1.75. The basic x₀ has
        // its coordinate, the basic logical of row 0 its row's activity.
        let at = try Tableau(lp: lp, basis: basis, x: [0.5, 0.25])
        #expect(at.row(ofBasicColumn: 0)?.value == 0.5)
        #expect(at.row(ofBasicColumn: 2)?.value == 1)
    }

    // MARK: Entries and their rounding bounds (§6.5 step 1)

    @Test func aStructuralEntryCarriesItsRoundingBound() throws {
        // B = [[1, 1], [0, 1]] (x₀ and x₁ basic), B⁻¹ = [[1, −1], [0, 1]]: every number is
        // dyadic and the solve is exact, so entries and bounds can be written out.
        let ulp = Double.ulpOfOne
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1, 1, 1, 1, 1],
            rows: [[1, 1, 3, 1 + 5 * ulp, 1 + 4 * ulp, 2, 7, 3, 10], [0, 1, 4, 1, 1, 2, 0, 0x1p-54, 0.1]],
            rl: [0, 0], ru: [9, 9], integer: [])
        let status: [BasisStatus] = [.basic, .basic] + [BasisStatus](repeating: .atLower, count: 9)
        let tableau = try Tableau(lp: lp, basis: Basis(status: status, basic: [0, 1]), x: [Double](repeating: 0, count: 9))
        #expect(tableau.rho(position: 0) == [1, -1] && tableau.rho(position: 1) == [0, 1])
        // The row of x₀, ρ = (1, −1). A product with ±1 is exact, so a bound comes from a sum
        // that rounds: it is then (products that are not zero)·ulp·Σ |product|, and 0 where
        // the sum is exact.
        //   x₂ = (3, 4): the entry 3 − 4 = −1, exact: the bound 0;
        //   x₃ = (1 + 5·ulp, 1) and x₄ = (1 + 4·ulp, 1): the entries 5·ulp and 4·ulp, exact
        //     differences of neighbouring numbers: the bound 0, however small the entry;
        //   x₅ = (2, 2), twice the column of x₁: 2 − 2 = 0, exact: left out;
        //   x₆ = (7, 0): one product, the entry 7, exact;
        //   x₇ = (3, 2⁻⁵⁴): 3 − 2⁻⁵⁴ is not a double and rounds to 3, and the magnitudes
        //     3 + 2⁻⁵⁴ round to 3 as well: the entry 3 with the bound 2·ulp·3;
        //   x₈ = (10, 0.1): 10 − 0.1 rounds to 9.9 and 10 + 0.1 to 10.1: the bound 2·ulp·10.1.
        let ofX0 = try #require(tableau.row(ofBasicColumn: 0))
        try #require(ofX0.structural.map(\.column) == [2, 3, 4, 6, 7, 8])
        #expect(ofX0.structural.map(\.entry) == [-1, 5 * ulp, 4 * ulp, 7, 3, 9.9])
        #expect(ofX0.structural.map(\.error) == [0, 0, 0, 0, 2 * ulp * 3, 2 * ulp * 10.1])
        // The solve is exact, and so is the row's equation: the row carries the error 0.
        #expect(ofX0.rowError == 0 && ofX0.rowError == tableau.rowError(ofBasicColumn: 0))
        // The row of x₁, ρ = (0, 1): a product with the zero is exact and is not a term, so
        // each entry is one product with 1, exact; and x₆, which has no product that is not
        // zero, is the exact zero that is left out.
        let ofX1 = try #require(tableau.row(ofBasicColumn: 1))
        #expect(ofX1.structural.map(\.column) == [2, 3, 4, 5, 7, 8])
        #expect(ofX1.structural.map(\.entry) == [4, 1, 1, 2, 0x1p-54, 0.1])
        #expect(ofX1.structural.map(\.error) == [0, 0, 0, 0, 0, 0])
        // A logical entry is −ρ_i as computed, with no bound of its own; a zero ρ_i has none.
        #expect(ofX0.logical.map(\.row) == [0, 1] && ofX0.logical.map(\.entry) == [-1, 1])
        #expect(ofX1.logical.map(\.row) == [1] && ofX1.logical.map(\.entry) == [-1])
    }

    @Test func anEntryThatIsRoundingNoiseIsHandedOutWithinItsBound() throws {
        // x₃ is twice the column of x₀ and x₄ four times that of x₂, exactly: B⁻¹·a₃ = 2·e₀ and
        // B⁻¹·a₄ = 4·e₂. In the other rows the true entry is 0, and the dot product with the
        // computed ρ is rounding noise (up to 9e-16 here, the dense LU giving ρ to that
        // accuracy) or a 0 where the products cancel. Either is handed out, within its bound
        // of some 1e-15: the tableau does not judge it.
        let b: [[Double]] = [[0.8, 0.2, 0.8], [0.5, 0.8, 0.4], [0.1, 0.2, 0.9]]
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: b.map { $0 + [2 * $0[0], 4 * $0[2]] }, rl: [0, 0, 0], ru: [9, 9, 9],
            xu: [9, 9, 9, 9, 9], integer: [])
        let status: [BasisStatus] = [.basic, .basic, .basic, .atLower, .atLower, .atLower, .atLower, .atLower]
        let basis = Basis(status: status, basic: [0, 1, 2])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 0, 0])
        // The true entries of x₃ and x₄, row by row.
        let truth: [[Double]] = [[2, 0], [0, 0], [0, 4]]
        var noise = 0
        for r in 0..<3 {
            let row = try #require(tableau.row(ofBasicColumn: r))
            try #require(row.structural.map(\.column) == [3, 4], "row \(r)")
            for (found, hand) in zip(row.structural, truth[r]) {
                #expect(found.error > 0 && found.error <= 1e-13)
                if hand == 0 {
                    #expect(abs(found.entry) <= found.error, "row \(r): \(found)")
                    if found.entry != 0 { noise += 1 }
                } else {
                    #expect(abs(found.entry - hand) <= 1e-12 && abs(found.entry) > found.error)
                }
            }
            #expect(row.logical.count == 3)
        }
        #expect(noise > 0)
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0, 0]), tolerance: 1e-12)
    }

    @Test func anEntryThatOverflowedIsHandedOut() throws {
        // B = [[1, 1], [0, 1]] again, ρ = (1, −1) for x₀ and (0, 1) for x₁. In the row of x₀
        // the two products of x₂ = (1e308, −1e308) add up to infinity: the entry is not known
        // and is not left out, a row without it would look complete. Those of
        // x₃ = (1e308, 1e308) are exact and cancel exactly: that entry is known, it is 0, and
        // the column is left out, although the magnitudes add up to infinity. (A 0 through
        // products that rounded, with a bound that is not finite, is in
        // `anExactSumCarriesNoBound`.)
        let inf = Double.infinity
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 1e308, 1e308], [0, 1, -1e308, 1e308]], rl: [0, 0], ru: [9, 9], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .atLower, .atLower], basic: [0, 1])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 0])
        #expect(tableau.rho(position: 0) == [1, -1] && tableau.rho(position: 1) == [0, 1])
        let ofX0 = try #require(tableau.row(ofBasicColumn: 0))
        #expect(ofX0.structural.map(\.column) == [2])
        #expect(ofX0.structural.map(\.entry) == [inf] && ofX0.structural.map(\.error) == [inf])
        #expect(GomoryCuts.shifted(row: ofX0, lp: lp, basis: basis) == nil)
        // The row of x₁ is one product with 1 per column: finite entries, exact.
        let ofX1 = try #require(tableau.row(ofBasicColumn: 1))
        #expect(ofX1.structural.map(\.column) == [2, 3])
        #expect(ofX1.structural.map(\.entry) == [-1e308, 1e308] && ofX1.structural.map(\.error) == [0, 0])
        #expect(GomoryCuts.shifted(row: ofX1, lp: lp, basis: basis) != nil)
    }

    /// B = [[1, −2], [1, −3]] (x₀ and x₁ basic) with the nonbasic columns given, all at lower
    /// in [0, ∞) unless `free` names one. B⁻¹ = [[3, −2], [1, −1]]: integers, and the solve is
    /// exact, so ρ = (3, −2) for x₀ and (1, −1) for x₁. A product with ±1 or ±2 is exact; one
    /// with 3 need not be.
    private func integerInverseModel(_ columns: [(Double, Double)], free: Int? = nil) -> (lp: CompiledLP, basis: Basis) {
        let n = 2 + columns.count
        var (xl, status) = ([Double](repeating: 0, count: n), [BasisStatus](repeating: .atLower, count: n + 2))
        (status[0], status[1]) = (.basic, .basic)
        if let free {
            (xl[free], status[free]) = (-.infinity, .free)
        }
        let lp = denseMIP(
            c: [Double](repeating: 1, count: n), rows: [[1, -2] + columns.map(\.0), [1, -3] + columns.map(\.1)],
            rl: [0, 0], ru: [9, 9], xl: xl, integer: [])
        return (lp, Basis(status: status, basic: [0, 1]))
    }

    @Test func anExactSumCarriesNoBound() throws {
        let (ulp, inf) = (Double.ulpOfOne, Double.infinity)
        let third = 3 * 0.1     // 0.30000000000000004: the product 3·0.1 rounds
        let (lp, basis) = integerInverseModel([
            (1, 1), (2, 3), (0.1, third / 2), (0.5, 0.25), (0.1, 0), (1, 0x1p-54), (4e307, 3 * 4e307 / 2),
        ])
        let tableau = try Tableau(lp: lp, basis: basis, x: [Double](repeating: 0, count: 9))
        try #require(tableau.rho(position: 0) == [3, -2] && tableau.rho(position: 1) == [1, -1])
        // The row of x₀, ρ = (3, −2):
        //   x₂ = (1, 1): 3 − 2 = 1, products and sum exact: the entry 1 with the bound 0;
        //   x₃ = (2, 3): 6 − 6 = 0, exact: the entry is 0 for this ρ and the column is left out;
        //   x₄ = (0.1, 0.15000000000000002): 3·0.1 rounds to 0.30000000000000004 and 2·x₄'s
        //     second entry is that number exactly, so the sum is 0, but not shown to be: it is
        //     handed out with the bound 2·ulp·(two products of 0.30000000000000004);
        //   x₅ = (0.5, 0.25): 1.5 − 0.5 = 1, exact though not integers: the bound 0;
        //   x₆ = (0.1, 0): the one product rounds: 0.30000000000000004 with the bound ulp·that;
        //   x₇ = (1, 2⁻⁵⁴): the products 3 and −2⁻⁵³ are exact and their sum rounds to 3: an
        //     addition that is not exact gives the bound too, 2·ulp·3;
        //   x₈ = (4e307, 6e307): 1.2e308 rounds, the two products cancel and their magnitudes
        //     overflow: 0 with a bound that is not finite.
        let ofX0 = try #require(tableau.row(ofBasicColumn: 0))
        try #require(ofX0.structural.map(\.column) == [2, 4, 5, 6, 7, 8])
        #expect(ofX0.structural.map(\.entry) == [1, 0, 1, third, 3, 0])
        #expect(ofX0.structural.map(\.error) == [0, 2 * ulp * (2 * third), 0, ulp * third, 2 * ulp * 3, inf])
        // The row of x₁, ρ = (1, −1): every product is exact. x₂ = (1, 1) cancels to an exact 0
        // and is left out (the 0/±1 case); x₇ has the one sum that rounds, 1 − 2⁻⁵⁴ to 1.
        let ofX1 = try #require(tableau.row(ofBasicColumn: 1))
        try #require(ofX1.structural.map(\.column) == [3, 4, 5, 6, 7, 8])
        #expect(ofX1.structural.map(\.entry) == [-1, 0.1 - third / 2, 0.25, 0.1, 1, 4e307 - 3 * 4e307 / 2])
        #expect(ofX1.structural.map(\.error) == [0, 0, 0, 0, 2 * ulp, 0])
        // The solve is exact, and shown to be: both rows carry the error 0.
        #expect(ofX0.rowError == 0 && ofX1.rowError == 0)

        // What it is for. A free column whose sum is an exact 0 is absent, and the row is
        // shifted; one whose sum cancelled through a product that rounded still refuses it.
        let exact = integerInverseModel([(2, 3), (1, 1)], free: 2)
        let exactRow = try #require(Tableau(lp: exact.lp, basis: exact.basis, x: [0, 0, 0, 0]).row(ofBasicColumn: 0))
        #expect(exactRow.structural.map(\.column) == [3])
        #expect(GomoryCuts.shifted(row: exactRow, lp: exact.lp, basis: exact.basis)?.entries.map(\.column) == [3, 4, 5])
        let rounded = integerInverseModel([(0.1, third / 2), (1, 1)], free: 2)
        let roundedRow = try #require(Tableau(lp: rounded.lp, basis: rounded.basis, x: [0, 0, 0, 0]).row(ofBasicColumn: 0))
        #expect(roundedRow.structural.map(\.column) == [2, 3] && roundedRow.structural[0].entry == 0)
        #expect(roundedRow.structural[0].error == 2 * ulp * (2 * third))
        #expect(GomoryCuts.shifted(row: roundedRow, lp: rounded.lp, basis: rounded.basis) == nil)
    }

    /// `Tableau.dot` of ρ with one column, every entry of which is stored, a zero too.
    private func dot(_ rho: [Double], _ column: [Double]) -> (value: Double, error: Double, exact: Bool) {
        let a = SparseCSC(
            rows: Int32(column.count), cols: 1, colStart: [0, column.count],
            rowIndex: column.indices.map { Int32($0) }, values: column)
        return Tableau.dot(rho, column: 0, of: a)
    }

    @Test func theExactnessOfASumIsAProof() {
        let (ulp, inf) = (Double.ulpOfOne, Double.infinity)
        // Products that are zero are exact and are not terms: none at all is the exact 0.
        #expect(dot([0, 2], [5, 0.5]) == (1, 0, true))
        #expect(dot([0, 0], [5, 7]) == (0, 0, true) && dot([3, 2], [0, 0]) == (0, 0, true))
        // Every addition counts, not the last one alone: 1 + 2⁻⁵³ rounds to 1, and 1 − 1 is then
        // exact. The computed sum is 0, the exact one 2⁻⁵³, within the bound 3·ulp·2.
        #expect(dot([1, 1, 1], [1, 0x1p-53, -1]) == (0, 3 * ulp * 2, false))
        #expect(dot([1, 1, 1], [1, -1, 0x1p-53]) == (0x1p-53, 0, true))
        // A product is taken for exact only from 2⁻⁹⁶⁸ on. Below that its remainder can round
        // to 0: (1 + ulp)² · 2⁻¹⁰⁰⁰ rounds, by 2⁻¹¹⁰⁴, which no double holds. It is kept, with
        // the bound of a product that rounded: ulp·M, and 2⁻¹⁰⁷⁴ for a product that may be
        // below the normal range (`aProductThatUnderflowsIsNotAnExactZero`).
        #expect(Tableau.smallestCertifiedProduct == 0x1p-968)
        let (small, tiny) = ((1 + ulp) * 0x1p-1000, Double.leastNonzeroMagnitude)
        #expect((-((1 + ulp) * small)).addingProduct(1 + ulp, small) == 0)
        #expect(dot([1 + ulp], [small]) == ((1 + ulp) * small, ulp * ((1 + ulp) * small) + tiny, false))
        #expect(ulp * ((1 + ulp) * small) + tiny > ulp * ((1 + ulp) * small))
        #expect(dot([1], [0x1p-968]) == (0x1p-968, 0, true))
        #expect(dot([1], [0x1p-969]) == (0x1p-969, ulp * 0x1p-969 + tiny, false))
        #expect(dot([3], [0x1p-960]) == (3 * 0x1p-960, 0, true) && dot([-3], [0x1p-970]).exact == false)
        // Nothing that is not finite is exact: a product or a sum that overflowed, an
        // infinite ρ, a NaN.
        #expect(dot([1e308], [10]) == (inf, inf, false))
        #expect(dot([1, 1], [1e308, 1e308]) == (inf, inf, false))
        #expect(dot([inf], [1]) == (inf, inf, false))
        for broken in [dot([.nan], [1]), dot([1, .nan], [1, 1])] {
            #expect(broken.value.isNaN && broken.error.isNaN && !broken.exact)
        }
        // Two products that overflowed with opposite signs: no value, and an infinite bound.
        let opposite = dot([1e308, 1e308], [10, -10])
        #expect(opposite.value.isNaN && opposite.error == inf && !opposite.exact)
    }

    @Test func aProductThatUnderflowsIsNotAnExactZero() throws {
        let (ulp, tiny) = (Double.ulpOfOne, Double.leastNonzeroMagnitude)
        // 2⁻⁶⁰⁰·2⁻⁶⁰⁰ is 2⁻¹²⁰⁰, and 0 in doubles: a product of two factors that are not zero.
        // It is a term, and one that rounded: 1 − 1 + 2⁻¹²⁰⁰ is not the exact 0 it looks like.
        #expect(0x1p-600 * 0x1p-600 == 0)
        #expect(dot([1, 1, 0x1p-600], [1, -1, 0x1p-600]) == (0, 3 * ulp * 2 + 3 * tiny, false))
        // By itself it has the bound of what underflow loses: at most half a step of the
        // subnormal range for a product, counted as a whole step, 2⁻¹⁰⁷⁴.
        #expect(dot([0x1p-600], [0x1p-600]) == (0, tiny, false))
        #expect(dot([0x1p-600, -0x1p-600], [0x1p-600, 0x1p-600]) == (0, 2 * tiny, false))
        // A zero factor is another matter: that product is exactly zero, and no term.
        #expect(dot([0, 0x1p-600], [0x1p-600, 0]) == (0, 0, true))
        // So the bound of a sum that is not shown exact is never 0. Two products of 2⁻¹⁰⁴⁰
        // that cancel: below 2⁻⁹⁶⁸ they are not certified, and T·ulp·M, 2⁻¹⁰⁹⁰, is 0 in doubles.
        #expect(2 * ulp * 0x1p-1039 == 0)
        #expect(dot([0x1p-520, 0x1p-520], [0x1p-520, -0x1p-520]) == (0, 2 * tiny, false))
        // One subnormal product, right to the last digit and not known to be.
        #expect(dot([1], [tiny]) == (tiny, tiny, false))

        // In a row. B = diag(2⁶⁰⁰, 2⁶⁰⁰) (x₀ and x₁ basic), so ρ = (2⁻⁶⁰⁰, 0) for x₀, and the
        // nonbasic x₂ = (2⁻⁶⁰⁰, 0) has the entry 2⁻¹²⁰⁰, which is not zero. It is handed out, as
        // a 0 with a bound: kept by the shift at a finite bound, and on a free column the row
        // has no shifted form. (Taken for an exact 0, the column was left out of both.)
        func model(free: Bool) throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau) {
            let lp = denseMIP(
                c: [1, 1, 1], rows: [[0x1p600, 0, 0x1p-600], [0, 0x1p600, 0]], rl: [0, 0], ru: [9, 9],
                xl: [0, 0, free ? -.infinity : 0], integer: [])
            let basis = Basis(status: [.basic, .basic, free ? .free : .atLower, .atLower, .atLower], basic: [0, 1])
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: lp)
            let tableau = try Tableau(
                lp: lp, basis: basis, x: [0, 0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
            return (lp, basis, tableau)
        }
        for free in [false, true] {
            let (lp, basis, tableau) = try model(free: free)
            try #require(tableau.rho(position: 0) == [0x1p-600, 0])
            let row = try #require(tableau.row(ofBasicColumn: 0))
            #expect(row.rowError == 0)
            try #require(row.structural.map(\.column) == [2])
            #expect(row.structural[0].entry == 0 && row.structural[0].error == tiny)
            let shifted = GomoryCuts.shifted(row: row, lp: lp, basis: basis)
            if free {
                #expect(shifted == nil)
            } else {
                let entry = try #require(shifted?.entries.first)
                #expect(entry.column == 2 && entry.coefficient == 0 && entry.error == tiny)
            }
        }
    }

    // MARK: After CUT-04's review

    @Test func theValueIsThePointsCoordinateNotTheRowsRightHandSide() throws {
        // x₀ integer in [0, 10], one row 0.01·x₀ ≥ 0.005; x₀ basic, the row's logical at lower.
        // The row of x₀ is x₀ − 100·s₀ = 0, and with s₀ at its bound 0.005 its right-hand side
        // is 0.5. An engine accepts x₀ = 0.49999 (the row is missed by 1e-7): `value` is that
        // coordinate, and the right-hand side is still 0.5, from the entry and the bound.
        let lp = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .atLower], basic: [0])
        for coordinate in [0.5, 0.49999] {
            let row = try #require(Tableau(lp: lp, basis: basis, x: [coordinate]).row(ofBasicColumn: 0))
            #expect(row.value == coordinate)
            #expect(row.structural.isEmpty && row.logical.map(\.row) == [0])
            #expect(abs(row.logical[0].entry + 100) <= 1e-9)
            #expect(abs(-row.logical[0].entry * lp.rl[0] - 0.5) <= 1e-12)
        }
    }

    @Test func fixedAndFreeColumnsAndBothLogicalSidesAreNonbasic() throws {
        // x₀, x₁ basic; x₂ fixed at 1, x₃ free, the logical of row 0 at lower and that of row 1
        // at upper: all four are nonbasic and have an entry in both rows.
        // B = [[1, 2], [3, 1]], B⁻¹ = [[−0.2, 0.4], [0.6, −0.2]].
        let inf = Double.infinity
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 2, 1, 3], [3, 1, 2, 1]], rl: [0, -inf], ru: [inf, 9],
            xl: [0, 0, 1, -inf], xu: [5, 5, 1, inf], integer: [])
        let basis = Basis(status: [.basic, .basic, .fixed, .free, .atLower, .atUpper], basic: [0, 1])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0, 1, 0])
        #expect(tableau.basic == [0, 1] && tableau.position == [0, 1, -1, -1, -1, -1])
        // By hand: ρ = (−0.2, 0.4) for x₀ and (0.6, −0.2) for x₁; ᾱ = ρ·a_k, and −ρ_i for a logical.
        let expected: [(structural: [Double], logical: [Double])] = [([0.6, -0.2], [0.2, -0.4]), ([0.2, 1.6], [-0.6, 0.2])]
        for j in 0..<2 {
            let row = try #require(tableau.row(ofBasicColumn: j))
            #expect(row.structural.map(\.column) == [2, 3])
            #expect(row.logical.map(\.row) == [0, 1])
            for t in 0..<2 {
                #expect(abs(row.structural[t].entry - expected[j].structural[t]) <= 1e-12)
                #expect(abs(row.logical[t].entry - expected[j].logical[t]) <= 1e-12)
            }
        }
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 1, 0]), tolerance: 1e-12)
    }

    @Test func aRowWhoseSolveIsOffCarriesItsError() throws {
        // The tableau of [[1, 2], [3, 1]] around the factorization of a matrix that differs in
        // one entry: ρᵀ·B is not a unit vector. The row is handed out with the error that
        // measures this, whatever its size below 0.5: the cut is relaxed by it, not refused.
        func matrix(_ corner: Double) -> CompiledLP {
            denseMIP(c: [1, 1], rows: [[1, 2], [3, corner]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        }
        let lp = matrix(1)
        let basis = Basis(status: [.basic, .basic, .atLower, .atUpper], basic: [0, 1])
        func tableau(factoring other: CompiledLP) throws -> Tableau {
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: Scaler.scale(other, mode: .none))
            return try Tableau(
                lp: lp, basis: basis, x: [0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        }
        let right = try tableau(factoring: lp)
        let wrong = try tableau(factoring: matrix(1.001))
        let barely = try tableau(factoring: matrix(1 + 1e-12))
        // [[1, 2], [3, 3]] has the inverse [[−1, 2/3], [1, −1/3]]. Against B its row 0 hits x₁'s
        // column with −2 + 2/3 where a row of B⁻¹ has 0, and its row 1 hits its own column
        // with 2 − 1/3 where one has 1: errors of 4/3 and 2/3, both columns weighing 1.
        let hopeless = try tableau(factoring: matrix(3))
        for j in 0..<2 {
            #expect(right.rowError(ofBasicColumn: j) <= 1e-12)
            #expect(right.row(ofBasicColumn: j) != nil)
            // Off by 1e-3 in one entry: an error of that order (4e-4 and 2e-4 by hand). The
            // row is given, and carries it.
            let error = wrong.rowError(ofBasicColumn: j)
            #expect(abs(error - [4e-4, 2e-4][j]) <= 1e-6)
            #expect(wrong.row(ofBasicColumn: j)?.rowError == error)
            // Off by 1e-12: given as well, with an error of that order.
            #expect(barely.rowError(ofBasicColumn: j) > 1e-13 && barely.rowError(ofBasicColumn: j) <= 1e-9)
            #expect(barely.row(ofBasicColumn: j)?.rowError == barely.rowError(ofBasicColumn: j))
            // An error of 0.5 or more: whatever f₀ is, the cut relaxed by it says nothing. The
            // row is not handed out.
            #expect(abs(hopeless.rowError(ofBasicColumn: j) - [4.0 / 3, 2.0 / 3][j]) <= 1e-12)
            #expect(hopeless.row(ofBasicColumn: j) == nil)
        }
        // min(f₀, 1 − f₀) is at most this: `theRowErrorWeighsABasicColumnByItsBounds` has the
        // two sides of it.
        #expect(Tableau.hopelessRowError == 0.5)
    }

    @Test func theRowErrorWeighsAMissByTheBasicValue() throws {
        // B is the identity (x₀ and x₁ basic); the factorization is that of [[1, 1e-13], [0, 1]],
        // so the computed row of x₀ is ρ = (1, −1e-13): ρᵀ·B misses e₀ by 1e-13 on x₁'s column.
        // The columns are in [0, ∞): the weight of a basic column is then its value, or 1
        // (`theRowErrorWeighsABasicColumnByItsBounds` has the bounds).
        let lp = denseMIP(c: [1, 1], rows: [[1, 0], [0, 1]], rl: [0, 0], ru: [1e7, 1e7], integer: [])
        let other = denseMIP(c: [1, 1], rows: [[1, 1e-13], [0, 1]], rl: [0, 0], ru: [1, 1], xu: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1])
        func tableau(at x: [Double]) throws -> Tableau {
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: other)
            return try Tableau(lp: lp, basis: basis, x: x, scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        }
        // With x₁ = 1 the row leaves out 1e-13·1: it is given.
        let small = try tableau(at: [0.5, 1])
        #expect(abs(small.rowError(ofBasicColumn: 0) - 1e-13) <= 1e-20)
        #expect(small.row(ofBasicColumn: 0) != nil)
        // With x₁ = 1e6 the same miss leaves out 1e-13·1e6 = 1e-7 of x₀: given too, and the row
        // carries that error, for the cut to be relaxed by.
        let large = try tableau(at: [0.5, 1e6])
        #expect(abs(large.rowError(ofBasicColumn: 0) - 1e-7) <= 1e-14)
        #expect(large.row(ofBasicColumn: 0)?.rowError == large.rowError(ofBasicColumn: 0))
        // With x₁ = 1e13 it leaves out 1, and from 0.5 on no cut is left of the row: not given.
        let huge = try tableau(at: [0.5, 1e13])
        #expect(abs(huge.rowError(ofBasicColumn: 0) - 1) <= 1e-7 && huge.row(ofBasicColumn: 0) == nil)
        // With x₁ infinite the miss of 1e-13 weighs infinitely much: the error is +∞, a number
        // that is not finite and not a NaN either, and the row is not given.
        let unbounded = try tableau(at: [0.5, .infinity])
        #expect(unbounded.rowError(ofBasicColumn: 0) == .infinity && unbounded.row(ofBasicColumn: 0) == nil)
        // A basic value below 1 counts as 1, not as less: x₁ = 1e-6 gives 1e-13 again.
        #expect(abs(try tableau(at: [0.5, 1e-6]).rowError(ofBasicColumn: 0) - 1e-13) <= 1e-20)
        // The row of x₁ is solved exactly, (0, 1), and is given at any size of the values.
        #expect(large.rowError(ofBasicColumn: 1) == 0 && large.row(ofBasicColumn: 1) != nil)

        // Not a number: a point with a NaN, or an infinite value, on a basic column refuses
        // every row, also with the right factorization; so does a solve that returns NaN.
        for x: [Double] in [[0.5, .nan], [.nan, 1], [0.5, .infinity]] {
            let broken = try Tableau(lp: lp, basis: basis, x: x)
            #expect(broken.rowError(ofBasicColumn: 0).isNaN && broken.rowError(ofBasicColumn: 1).isNaN)
            #expect(broken.row(ofBasicColumn: 0) == nil && broken.row(ofBasicColumn: 1) == nil)
        }
        // A NaN on a nonbasic column does not enter a row's error (it is the caller's point).
        let slack = Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3])
        #expect(try Tableau(lp: lp, basis: slack, x: [0.5, 0]).row(ofBasicColumn: 0) != nil)
    }

    @Test func theRowErrorWeighsABasicColumnByItsBounds() throws {
        let (ulp, inf) = (Double.ulpOfOne, Double.infinity)
        // B = [[1, 0.7], [0, 3]] (x₀ and x₁ basic); the factorization is that of [[1, q], [0, 3]],
        // so the computed row of x₀ is ρ = (1, −q / 3), and ρᵀ·B misses e₀ on x₁'s column by
        // d = 0.7 + ρ₁·3. The product ρ₁·3 rounds, so d has the rounding bound
        // e = 2·ulp·(0.7 + |ρ₁·3|), about 6.2e-16. x₀ is in [0, 1] and its own column is hit
        // exactly (one product, 1·1): it adds nothing.
        func tableau(q: Double, x1: Double = 0, xl: Double = 0, xu: Double) throws -> Tableau {
            let lp = denseMIP(
                c: [1, 1], rows: [[1, 0.7], [0, 3]], rl: [0, 0], ru: [9, 9], xl: [0, xl], xu: [1, xu], integer: [])
            let other = denseMIP(c: [1, 1], rows: [[1, q], [0, 3]], rl: [0, 0], ru: [1, 1], integer: [])
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: other)
            return try Tableau(
                lp: lp, basis: Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1]), x: [0.5, x1],
                scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        }
        /// d and e by hand, from the ρ the tableau computed.
        func missAndBound(_ tableau: Tableau) throws -> (d: Double, e: Double) {
            let rho = tableau.rho(position: 0)
            try #require(rho[0] == 1)
            let product = rho[1] * 3
            return (0.7 + product, 2 * ulp * (0.7 + abs(product)))
        }
        /// The row error of x₀ is (|d| + e)·weight, rounded upward: not below the value in
        /// doubles, and within a few ulp of it. Returns whether the case tells upward from
        /// to nearest: the sum by hand is exact or rounded up, and the product rounded down.
        @discardableResult
        func expectError(_ tableau: Tableau, d: Double, e: Double, weight: Double, _ what: Comment) -> Bool {
            let (error, sum) = (tableau.rowError(ofBasicColumn: 0), abs(d) + e)
            let hand = sum * weight
            #expect(error >= hand && error <= hand * (1 + 4 * ulp), what)
            // Upward, not to nearest: where the product by hand rounded down (its remainder,
            // by a fused multiply-add, is above 0), the error is above it and not equal to it.
            let roundedDown = (-hand).addingProduct(sum, weight) > 0
            #expect(error > hand || !roundedDown, what)
            // And the sum before it: the two steps as the tableau takes them, to the last digit.
            #expect(error == Tableau.productUpward(Tableau.sumUpward(abs(d), e), weight), what)
            return roundedDown && Tableau.sumRemainder(abs(d), e, sum: sum) <= 0
        }

        // q = 0.7 + 1e-14: a miss of 1e-14, and a rounding bound of 6 % of it.
        let q = 0.7 + 1e-14
        let bounded = try tableau(q: q, xu: 1e6)
        let (d, e) = try missAndBound(bounded)
        #expect(abs(d + 1e-14) <= 1e-15 && e > 6e-16 && e < 7e-16)
        // x₁ at 0 in [0, 1e6]: (|d| + e)·1e6, about 1.06e-8. At the point the row drops nothing;
        // at x₁ = 1e6, a feasible point, it drops 1e-8. The row is given, with that error.
        expectError(bounded, d: d, e: e, weight: 1e6, "[0, 1e6]")
        #expect(bounded.rowError(ofBasicColumn: 0) > abs(d) * 1e6 * 1.05)
        #expect(bounded.row(ofBasicColumn: 0)?.rowError == bounded.rowError(ofBasicColumn: 0))
        // Without an upper bound the column is weighed by what is finite: (|d| + e)·1. Given,
        // and the row carries that error.
        let open = try tableau(q: q, xu: inf)
        expectError(open, d: d, e: e, weight: 1, "[0, ∞)")
        #expect(open.row(ofBasicColumn: 0)?.rowError == open.rowError(ofBasicColumn: 0))
        // The larger of the two bounds in magnitude, which can be the lower one; a bound that
        // is infinite on one side leaves the other; and the value where it is the largest.
        expectError(try tableau(q: q, xl: -1e6, xu: 5), d: d, e: e, weight: 1e6, "[−1e6, 5]")
        expectError(try tableau(q: q, xl: -5, xu: 1e6), d: d, e: e, weight: 1e6, "[−5, 1e6]")
        expectError(try tableau(q: q, xl: -inf, xu: 1e6), d: d, e: e, weight: 1e6, "(−∞, 1e6]")
        expectError(try tableau(q: q, xl: -1e6, xu: inf), d: d, e: e, weight: 1e6, "[−1e6, ∞)")
        expectError(try tableau(q: q, xl: -inf, xu: inf), d: d, e: e, weight: 1, "free")
        expectError(try tableau(q: q, x1: -2e6, xu: 1e6), d: d, e: e, weight: 2e6, "at −2e6 in [0, 1e6]")
        expectError(try tableau(q: q, x1: 0.5, xu: 0.75), d: d, e: e, weight: 1, "at 0.5 in [0, 0.75]")
        // Upward, on cases that tell: with a product by hand that rounded up, or a sum before
        // it that rounded down, the error is above the value to nearest either way and the
        // comparison shows nothing. Over these misses and bounds some products round down
        // after a sum that did not (2 of the 24 when this was written; one is enough).
        var telling = 0
        for miss in [1e-14, 3e-14, -2e-14, 5e-14] {
            for bound in [3e5, 7e5, 9e5, 1.1e6, 1.3e6, 1.7e6] {
                let weighed = try tableau(q: 0.7 + miss, xu: bound)
                let (d, e) = try missAndBound(weighed)
                if expectError(weighed, d: d, e: e, weight: bound, "a miss of \(miss) in [0, \(bound)]") { telling += 1 }
            }
        }
        #expect(telling >= 1, "\(telling) of 24")

        // The rounding bound counts by itself. With the right factorization ρ₁ = −0.7 / 3 and
        // the product ρ₁·3 rounds to −0.7: the computed miss is 0 while the exact one, for
        // that ρ, is not. The row error is e·1e6, about 6.2e-10, and not 0.
        let right = try tableau(q: 0.7, xu: 1e6)
        let (d0, e0) = try missAndBound(right)
        #expect(d0 == 0 && e0 > 6e-16)
        expectError(right, d: d0, e: e0, weight: 1e6, "the right factorization")
        #expect(right.rowError(ofBasicColumn: 0) > 6e-10 && right.row(ofBasicColumn: 0) != nil)

        // A basic logical is weighed by its row's bounds. B = [[1, 0], [0, −1]] (x₀ and the
        // logical of row 1 basic), factored as [[1, δ], [0, −1]] with δ = 2⁻⁴⁰: ρ = (1, δ), and
        // the miss on the logical's column is −ρ₁ = −δ, one number without rounding. With
        // the row in [−1e6, 5] the error is δ·1e6, which is exact in doubles (15625·2⁻³⁴);
        // with the row in [0, ∞) it is δ·1.
        func slack(rl: Double, ru: Double, x1: Double = 0) throws -> Tableau {
            let lp = denseMIP(c: [1, 1], rows: [[1, 0.7], [0, 3]], rl: [0, rl], ru: [9, ru], integer: [])
            let other = denseMIP(c: [1, 1], rows: [[1, 0x1p-40], [0, -1]], rl: [0, 0], ru: [1, 1], integer: [])
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: other)
            return try Tableau(
                lp: lp, basis: Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3]), x: [0.5, x1],
                scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        }
        let wide = try slack(rl: -1e6, ru: 5)
        #expect(wide.rho(position: 0) == [1, 0x1p-40])
        #expect(wide.rowError(ofBasicColumn: 0) == 0x1p-40 * 1e6 && wide.row(ofBasicColumn: 0)?.rowError == 0x1p-40 * 1e6)
        let half = try slack(rl: 0, ru: inf)
        #expect(half.rowError(ofBasicColumn: 0) == 0x1p-40 && half.row(ofBasicColumn: 0)?.rowError == 0x1p-40)
        // Its value is the row's activity: 3·x₁ = 3e6 at x₁ = 1e6.
        #expect(try slack(rl: 0, ru: inf, x1: 1e6).rowError(ofBasicColumn: 0) == 0x1p-40 * 3e6)
        // Where a row is not handed out: from an error of 0.5 on. δ·2³⁹ is 0.5 exactly; with
        // the bound one double below 2³⁹ the error is one double below 0.5, and the row given.
        let hopeless = try slack(rl: -0x1p39, ru: 5)
        #expect(hopeless.rowError(ofBasicColumn: 0) == 0.5 && hopeless.row(ofBasicColumn: 0) == nil)
        let last = try slack(rl: -(0x1p39).nextDown, ru: 5)
        #expect(last.rowError(ofBasicColumn: 0) == (0.5).nextDown && last.row(ofBasicColumn: 0)?.rowError == (0.5).nextDown)

        // A bound that is not a number refuses the row, as a value that is not one does.
        #expect(try tableau(q: q, xu: .nan).rowError(ofBasicColumn: 0).isNaN)
        #expect(try tableau(q: q, xl: .nan, xu: 1e6).row(ofBasicColumn: 0) == nil)
    }

    @Test func theRowErrorIsSummedUpward() throws {
        let inf = Double.infinity
        // A sum that is exact or rounded up stays; one that rounded down is the next double.
        #expect(Tableau.sumUpward(1, 1) == 2 && Tableau.sumUpward(0, 0) == 0 && Tableau.sumUpward(0, 0.1) == 0.1)
        #expect(0.1 + 0.2 == 0.30000000000000004 && Tableau.sumUpward(0.1, 0.2) == 0.30000000000000004)
        #expect(0.7 + 0.1 == 0.7999999999999999 && Tableau.sumUpward(0.7, 0.1) == 0.8)
        #expect(1 + 0x1p-53 == 1 && Tableau.sumUpward(1, 0x1p-53) == (1.0).nextUp)
        #expect(Tableau.sumUpward(1e-13, 1e6) == (1e6).nextUp && Tableau.sumUpward(1e6, 1e-13) == (1e6).nextUp)
        #expect(Tableau.sumUpward(1, inf) == inf && Tableau.sumUpward(.greatestFiniteMagnitude, 1e300) == inf)
        #expect(Tableau.sumUpward(1, .nan).isNaN && Tableau.sumUpward(.nan, 0).isNaN)
        // The same for a product: 0.1·3 rounds up, 0.1·0.3 and 0.1·1e6 round down.
        #expect(Tableau.productUpward(0.5, 3) == 1.5 && Tableau.productUpward(0, 5) == 0 && Tableau.productUpward(5, 0) == 0)
        #expect(0.1 * 3 == 0.30000000000000004 && Tableau.productUpward(0.1, 3) == 0.30000000000000004)
        #expect(0.1 * 0.3 == 0.03 && Tableau.productUpward(0.1, 0.3) == (0.03).nextUp)
        #expect(0.1 * 1e6 == 1e5 && Tableau.productUpward(0.1, 1e6) == (1e5).nextUp)
        // Below 2⁻⁹⁶⁸ a product is stepped up without asking, one that rounded to 0 included.
        #expect(Tableau.productUpward(0x1p-500, 0x1p-500) == (0x1p-1000).nextUp)
        #expect(Tableau.productUpward(0x1p-600, 0x1p-600) == .leastNonzeroMagnitude)
        #expect(Tableau.productUpward(0x1p-484, 0x1p-484) == 0x1p-968)
        #expect(Tableau.productUpward(1e200, 1e200) == inf && Tableau.productUpward(1, inf) == inf)
        // No error at all times a weight that is infinite is not a number: the row is refused.
        #expect(Tableau.productUpward(0, inf).isNaN && Tableau.productUpward(.nan, 1).isNaN)
        // The weight: the largest of 1, the value and the finite bounds, in magnitude.
        #expect(Tableau.weight(value: 0, lower: 0, upper: 1e6) == 1e6 && Tableau.weight(value: 0, lower: -3, upper: 2) == 3)
        #expect(Tableau.weight(value: 0.5, lower: 0, upper: 0.75) == 1 && Tableau.weight(value: -7, lower: 0, upper: 2) == 7)
        #expect(Tableau.weight(value: 0, lower: -inf, upper: inf) == 1 && Tableau.weight(value: 0, lower: -inf, upper: 4) == 4)
        #expect(Tableau.weight(value: inf, lower: 0, upper: 1) == inf)
        #expect(Tableau.weight(value: .nan, lower: 0, upper: 1).isNaN && Tableau.weight(value: 0, lower: .nan, upper: 1).isNaN)
        #expect(Tableau.weight(value: 0, lower: 0, upper: .nan).isNaN)

        // The miss on the row's own column is a subtraction too. B = [[1, 0], [0, −1]] (x₀ and
        // the logical of row 1 basic) factored as [[3, 0], [0, −1]]: ρ = (1/3, 0) where it should
        // be (1, 0), and 1/3 − 1 is not a double (it rounds to −0.6666666666666667): the miss
        // is stepped up. x₀ weighs 1 and the logical's column is hit exactly. Only a hit
        // outside [0.5, 2] has a difference from 1 that rounds, and such a row has an error of
        // 0.5 or more and is not handed out, whatever its last digit: the step keeps the sum
        // an upper bound, no more.
        let lp = denseMIP(c: [1, 1], rows: [[1, 0.7], [0, 3]], rl: [0, 0], ru: [9, 9], integer: [])
        let other = denseMIP(c: [1, 1], rows: [[3, 0], [0, -1]], rl: [0, 0], ru: [1, 1], integer: [])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        let off = try Tableau(
            lp: lp, basis: Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3]), x: [0.5, 0],
            scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        #expect(off.rho(position: 0) == [1.0 / 3, 0])
        #expect(1.0 / 3 - 1 == -0.6666666666666667 && off.rowError(ofBasicColumn: 0) == (0.6666666666666667).nextUp)
        #expect(off.row(ofBasicColumn: 0) == nil)

        // The sum over the basic columns is upward too. The same B factored as
        // [[0.5, 2⁻⁵⁴], [0, −1]]: ρ = (2, 2⁻⁵³), which misses x₀'s own column by 1 and the logical's
        // by 2⁻⁵³, each of weight 1 (row 1 is in [0, ∞) here). 1 + 2⁻⁵³ is 1 to nearest.
        let open = denseMIP(c: [1, 1], rows: [[1, 0.7], [0, 3]], rl: [0, 0], ru: [9, inf], integer: [])
        let doubled = denseMIP(c: [1, 1], rows: [[0.5, 0x1p-54], [0, -1]], rl: [0, 0], ru: [1, 1], integer: [])
        var second = Simplex().makeFactorization(rows: 2)
        try second.refactor(basic: [0, 1], lp: doubled)
        let twoMisses = try Tableau(
            lp: open, basis: Basis(status: [.basic, .atLower, .atLower, .basic], basic: [0, 3]), x: [0.5, 0],
            scaled: Scaler.scale(open, mode: .none), factorization: second)
        try #require(twoMisses.rho(position: 0) == [2, 0x1p-53])
        #expect(1 + 0x1p-53 == 1 && twoMisses.rowError(ofBasicColumn: 0) == (1.0).nextUp)
    }

    @Test func theRowErrorIsInTheUnitsOfTheProblem() throws {
        // Rows 3x₀ + 1e3·x₁ and 2e-4·x₀ + 5e-2·x₁ + 7x₂; basic: x₀ and the logical of row 1,
        // whose row is in [0, 10]. The scaling gives the two basic positions factors 4096 apart.
        func model(rowBound: Double) -> CompiledLP {
            denseMIP(
                c: [1, 1, 1], rows: [[3, 1e3, 0], [2e-4, 5e-2, 7]], rl: [0, 0], ru: [1e4, rowBound], xu: [10, 10, 10],
                integer: [])
        }
        let lp = model(rowBound: 10)
        let basis = Basis(status: [.basic, .atLower, .atLower, .atLower, .basic], basic: [0, 4])
        let scaled = Scaler.scale(lp.relaxed(), mode: Simplex().scaling)
        let scaling = try #require(scaled.scaling)
        let d = [scaling.columns[0], 1 / scaling.rows[1]]
        #expect(d[0] / d[1] >= 1024)
        // The scaled basis is [[a, 0], [b, −1]]. Factor [[a, δ], [b, −1]] in its place, with δ
        // such that row 0 of the inverse has 9e-10 where it should have 0: in the scaled
        // system ρᵀ·B misses the unit vector by 9e-10, on the logical's column.
        let (a, b) = (scaled.a[0, 0], scaled.a[1, 0])
        let other = denseMIP(c: [1, 1], rows: [[a, 9e-10 * a], [b, -1]], rl: [0, 0], ru: [1, 1], xu: [1, 1], integer: [])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        var scaledRho: [Double] = [1, 0]
        factorization.btran(&scaledRho)
        #expect(abs(scaledRho[0] * a + scaledRho[1] * b - 1) <= 1e-12)
        #expect(abs(scaledRho[1]) > 8e-10 && abs(scaledRho[1]) < 1e-9)
        // Unscaled, the miss on the logical's column is 4096 times that, 3.7e-6: a cut from
        // this row drops that much times the row's activity.
        let off = try Tableau(lp: lp, basis: basis, x: [1, 0, 0], scaled: scaled, factorization: factorization)
        #expect(abs(off.rho(position: 0)[1]) > 3e-6)
        // The error is that miss times the weight of the logical, its row's bound 10: about
        // 3.7e-5, and not the 9e-10 of the scaled system. The row is given, and carries it.
        #expect(off.rowError(ofBasicColumn: 0) > 3e-5 && off.rowError(ofBasicColumn: 0) < 4e-5)
        #expect(off.row(ofBasicColumn: 0)?.rowError == off.rowError(ofBasicColumn: 0))
        // With its own factorization the same row has a miss of 2⁻⁴⁰ on the logical's column,
        // one ulp of the scaled solve times 4096, where the exact row has 0: an error of
        // 2⁻⁴⁰·10 = 9.1e-12, and a few ulp for x₀'s own column. Given.
        let right = try Tableau(lp: lp, basis: basis, x: [1, 0, 0])
        #expect(right.rho(position: 0)[1] == -0x1p-40)
        #expect(right.rowError(ofBasicColumn: 0) >= 0x1p-40 * 10 && right.rowError(ofBasicColumn: 0) <= 1e-11)
        #expect(right.row(ofBasicColumn: 0) != nil && right.row(ofBasicColumn: 4) != nil)
        // The same solve with the row in [0, 1e4]: what the row drops can reach 2⁻⁴⁰·1e4 =
        // 9.1e-9 at a feasible point. Given all the same: the factorization is as good as it
        // gets, and the error relaxes the cut, it does not cost the row.
        let wide = try Tableau(lp: model(rowBound: 1e4), basis: basis, x: [1, 0, 0])
        #expect(wide.rho(position: 0)[1] == -0x1p-40)
        #expect(wide.rowError(ofBasicColumn: 0) >= 0x1p-40 * 1e4 && wide.rowError(ofBasicColumn: 0) <= 1e-8)
        #expect(wide.row(ofBasicColumn: 0)?.rowError == wide.rowError(ofBasicColumn: 0) && wide.row(ofBasicColumn: 4) != nil)
    }

    @Test func aCorrectlyFactoredBasisKeepsItsRowsWhateverTheBounds() async throws {
        // Healthy input is not refused. The 30 solved LPs of
        // `tableauRowsMatchTheDenseComputation`, each with the bounds of its basic structural
        // columns widened to [−1e9, 1e9]: the point and the statuses stay valid, the matrix
        // and so the factorization are the same, and the rounding of a good solve, some 1e-16
        // on a basic column, now weighs 1e-7 in the error of a row.
        var aboveTheFormerLimit = 0
        for solved in try await solvedLPs(30, seed: 0x7AB4) {
            let (n, a) = (solved.lp.n, solved.lp.a)
            var (xl, xu) = (solved.lp.xl, solved.lp.xu)
            for j in 0..<n where solved.basis.status[j] == .basic {
                try #require(abs(solved.x[j]) <= 1e9, "column \(j) at \(solved.x[j])")
                (xl[j], xu[j]) = (-1e9, 1e9)
            }
            let wide = SolvedLP(lp: solved.lp.withColumnBounds(xl: xl, xu: xu), basis: solved.basis, x: solved.x)
            // The product's own factorization. No row is `nil`, and every row agrees with
            // `denseTableau` to 1e-8 on all nonbasic columns and carries its error.
            try expectRowsMatchDense(wide, tolerance: 1e-8)
            let tableau = try Tableau(lp: wide.lp, basis: wide.basis, x: wide.x)
            for (r, column) in tableau.basic.enumerated() {
                let row = try #require(tableau.row(ofBasicColumn: Int(column)), "column \(column)")
                if row.rowError > 1e-9 { aboveTheFormerLimit += 1 }
                // The error is not below what one widened column alone puts into it: the miss
                // of ρ on that column of B, from a dot product twice as precise, times 1e9.
                let rho = tableau.rho(position: r)
                for (k, basic) in tableau.basic.enumerated() where Int(basic) < n {
                    var pairs = a.range(ofColumn: Int(basic)).map { (rho[Int(a.rowIndex[$0])], a.values[$0]) }
                    if k == r { pairs.append((1, -1)) }
                    #expect(row.rowError >= abs(compensatedDot(pairs)) * 1e9, "row of column \(column), column \(basic)")
                }
            }
        }
        // 1e-9 is where the former filter refused a row: with it the rows counted here are
        // `nil`, and this test fails. 127 of the 140 rows, measured.
        #expect(aboveTheFormerLimit >= 100)
    }

    @Test func theRowErrorCoversAMissAtEveryFeasiblePoint() throws {
        // The defect that weighing a basic column by its bounds repairs. x₀ integer in [0, 10]
        // and x₁ in [−1e6, 1e6] are basic, x₂ integer in [0, 10] and x₃ in [0, 10] at lower;
        // the rows are x₀ + 0.25·x₂ + x₃ = 2.5 and x₁ + 1e6·x₃ = 0, their logicals fixed. B is
        // the identity, and the factorization is that of [[1, 1e-12], [0, 1]]: a solve that is
        // off by 1e-12 in one entry. The computed row of x₀ is ρ = (1, −1e-12).
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 0, 0.25, 1], [0, 1, 0, 1e6]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, -1e6, 0, 0], xu: [10, 1e6, 10, 10], integer: [0, 2])
        let other = denseMIP(c: [1, 1], rows: [[1, 1e-12], [0, 1]], rl: [0, 0], ru: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        // The point of the basis: x₂ = x₃ = 0, so x₀ = 2.5 and x₁ = 0.
        let tableau = try Tableau(
            lp: lp, basis: basis, x: [2.5, 0, 0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        let rho = tableau.rho(position: 0)
        try #require(rho == [1, -1e-12])
        // The row of x₀ is handed out. The equation that is checked below is the row's own,
        // `x₀ + Σ ᾱ_j·x_j + Σ ᾱ_{n+i}·s_i = 0` over the nonbasic columns and logicals, with
        // s = A·x the row activities at the point: here x₀ + 0.25·x₂ + (1 − 1e-6)·x₃ − s₀ +
        // 1e-12·s₁ = 0. The identity that holds for this ρ at every point has −1e-12·x₁ on the
        // left besides. (`value` is no right-hand side of it: it is the coordinate of the
        // tableau's point, 2.5, and agrees with s₀ only because row 0 is fixed at 2.5.)
        let row = try #require(tableau.row(ofBasicColumn: 0))
        #expect(row.structural.map(\.column) == [2, 3] && row.logical.map(\.row) == [0, 1] && row.value == 2.5)
        /// The left side of that equation at a point: 0 for a true row.
        func leftSide(at x: [Double]) -> Double {
            let s = lp.rowActivity(x)
            var sum = x[0]
            for (k, entry, _) in row.structural { sum += entry * x[Int(k)] }
            for (i, entry) in row.logical { sum += entry * s[Int(i)] }
            return sum
        }
        // At the feasible point (2, −500000, 0, 0.5) the equation is missed by 1e-12·500000.
        let far: [Double] = [2, -500000, 0, 0.5]
        try #require(lp.rowActivity(far) == [2.5, 0])
        let missAtFar = abs(leftSide(at: far))
        #expect(abs(missAtFar - 5e-7) <= 5e-7 * 1e-9)
        // The error of the row is the miss on x₁ times the bound of x₁, 1e-12·1e6, rounded
        // upward: the product of the two doubles is above the double 1e-6 (to nearest it
        // rounds down to it), and the error is the next one. It covers that point.
        let hand = abs(rho[1]) * 1e6
        #expect(hand == 1e-6 && (-hand).addingProduct(abs(rho[1]), 1e6) > 0)
        #expect(row.rowError == (1e-6).nextUp)
        #expect(row.rowError >= missAtFar)
        // The former measure weighed the miss by the value of x₁ at the point of the basis
        // alone, 1e-12·max(1, 0): it kept the row, and covered nothing of this.
        let atThePointAlone = abs(rho[1]) * max(1, abs(tableau.basicValue[1]))
        #expect(atThePointAlone == 1e-12 && atThePointAlone < missAtFar && atThePointAlone < 1e-9)

        // Every feasible point of the grid x₂ ∈ 0…10, x₃ ∈ {0, 0.25, …, 10}, with x₀ and x₁ from
        // the rows: x₀ an integer in [0, 10] and x₁ within [−1e6, 1e6] leaves 13 of them.
        var (points, largest) = (0, 0.0)
        for x2 in 0...10 {
            for quarters in 0...40 {
                let x3 = 0.25 * Double(quarters)
                let (x0, x1) = (2.5 - 0.25 * Double(x2) - x3, -1e6 * x3)
                guard x0 >= 0, x0 == x0.rounded(), x1 >= -1e6 else { continue }
                let x = [x0, x1, Double(x2), x3]
                let s = lp.rowActivity(x)
                try #require(s == [2.5, 0], "\(x)")
                points += 1
                // What the equation lacks at this point, for the ρ of the row: the term of x₁.
                // The error of the row is at least that, with x₁ on its bound as well, where
                // the two are the same product, one rounded to nearest and one upward: where
                // the product to nearest rounded down, the error is above it.
                let miss = abs(rho[1] * x1)
                #expect(row.rowError >= miss, "\(x)")
                #expect(row.rowError > miss || (-miss).addingProduct(abs(rho[1]), abs(x1)) <= 0, "\(x)")
                largest = max(largest, miss)
                // And the row as handed out misses by that term, to the rounding bounds its
                // entries carry (the entry of x₃, 1 − 1e-6, is a rounded number, and its
                // `error` says by how much at most): the left side, summed twice as precisely.
                var terms: [(Double, Double)] = [(1, x0)]
                terms += row.structural.map { ($0.entry, x[Int($0.column)]) }
                terms += row.logical.map { ($0.entry, s[Int($0.row)]) }
                let entries = row.structural.reduce(0) { $0 + $1.error * abs(x[Int($1.column)]) }
                #expect(abs(abs(compensatedDot(terms)) - miss) <= entries, "\(x)")
                // The guarantee itself: the row's error and the bounds of its entries cover
                // what the equation as handed out misses by.
                #expect(abs(compensatedDot(terms)) <= row.rowError + entries, "\(x)")
            }
        }
        #expect(points == 13 && largest == 1e-6)
    }

    @Test func theSparseQRTableauMatchesTheDenseComputation() async throws {
        // The factorization a problem of more than 1,500 rows gets, forced on small ones.
        let sparse = Simplex(factorization: .sparseQR)
        #expect(sparse.makeFactorization(rows: 3) is SparseQRBasis)
        // Measured on these instances: a row error of at most 6.7e-15 of the largest weight
        // of a basic column. The bound asserted is 1e-11.
        for solved in try await solvedLPs(10, seed: 0x7AB6) {
            try expectRowsMatchDense(solved, tolerance: 1e-8, strategy: sparse, maxError: 1e-11)
        }
        let (lp, basis) = badlyScaledBasis()
        try expectRowsMatchDense(
            SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0]), tolerance: 1e-8, relative: true, strategy: sparse,
            maxError: 1e-11)
    }
}

// MARK: - Gomory: the shifted row and the formula (group CUT-05)

extension CutTests {
    // MARK: The fraction of the right-hand side (CUT-05.1)

    @Test func fractionsOutsideTheRangeAreSkipped() throws {
        #expect(GomoryCuts.minFraction == 0.01 && GomoryCuts.maxFraction == 0.99)
        // Outside the range on either side, for both signs (−2.005 has the fraction 0.995), and
        // the integers, whose fraction is 0.
        for value in [2.005, 2.995, -2.005, -2.995, 2.009, 2.991, 2, 0, -0.0, -3] {
            #expect(GomoryCuts.gomoryFraction(value) == nil, "\(value)")
        }
        #expect(GomoryCuts.gomoryFraction(2.5) == 0.5)

        // The ends are kept. As doubles, 2.01 − 2 is below 0.01 and 2.99 − 2 above 0.99 (by
        // 2.1e-16, half a unit in the last place of 2.01): a comparison without the slack
        // rejects both. What comes back is the fraction the value has, not the end of the range.
        let low = try #require(GomoryCuts.gomoryFraction(2.01))
        let high = try #require(GomoryCuts.gomoryFraction(2.99))
        #expect(low == 2.01 - 2 && high == 2.99 - 2)
        #expect(low < GomoryCuts.minFraction && high > GomoryCuts.maxFraction)
        // The same ends at other integer parts and for negative values, each with its fraction
        // written out as the distance to the integer below it (an exact subtraction), not as
        // the code computes it: −2.01 has the fraction 3 − 2.01, which is 0.99 + 2.1e-16.
        let ends: [(value: Double, fraction: Double)] = [
            (0.01, 0.01), (0.99, 0.99), (-0.01, 0.99), (-0.99, 1 - 0.99), (-2.01, 3 - 2.01), (-2.99, 3 - 2.99),
            (1000.01, 1000.01 - 1000), (1000.99, 1000.99 - 1000), (-1000.01, 1001 - 1000.01),
            (-1000.99, 1001 - 1000.99),
        ]
        for (value, fraction) in ends { #expect(GomoryCuts.gomoryFraction(value) == fraction, "\(value)") }
        // Negative values whose fraction is a double: up from the floor, never the digits
        // behind the point (−2.25 is 0.75 above −3).
        let negatives: [(value: Double, fraction: Double)] = [
            (-2.25, 0.75), (-2.75, 0.25), (-0.5, 0.5), (-7.125, 0.875), (-0.0625, 0.9375), (-1000.5, 0.5),
        ]
        for (value, fraction) in negatives { #expect(GomoryCuts.gomoryFraction(value) == fraction, "\(value)") }
        // Up to the magnitude the slack is documented for.
        for value in [16_000_000.01, 16_000_000.99, -16_000_000.01, -16_000_000.99] {
            #expect(GomoryCuts.gomoryFraction(value) != nil, "\(value)")
        }

        // The slack is an allowance at the ends and no more: half of it inside is kept, twice
        // it outside is not; and the widened range stays inside (0, 1), so that neither f₀ nor
        // 1 − f₀ can be zero.
        let slack = GomoryCuts.fractionSlack
        #expect(slack > 0 && GomoryCuts.minFraction - slack > 0 && GomoryCuts.maxFraction + slack < 1)
        #expect(GomoryCuts.gomoryFraction(0.01 - slack / 2) == 0.01 - slack / 2)
        #expect(GomoryCuts.gomoryFraction(0.99 + slack / 2) == 0.99 + slack / 2)
        #expect(GomoryCuts.gomoryFraction(0.01 - 2 * slack) == nil)
        #expect(GomoryCuts.gomoryFraction(0.99 + 2 * slack) == nil)
    }

    @Test func theFractionIsMeasuredFromTheFloor() {
        // Every multiple of 1/256 in [−4, 4], against integer arithmetic: the fraction of k/256
        // is r/256 with r the remainder of k taken non-negative. Truncation toward zero, the
        // distance to the ceiling or an absolute value all differ from it at negative values
        // or at r ≠ 128. No r/256 is near an end of the range: 2/256 < 0.01 < 3/256 and
        // 253/256 < 0.99 < 254/256.
        var kept = 0
        for k in -1024...1024 {
            let remainder = ((k % 256) + 256) % 256
            let fraction = GomoryCuts.gomoryFraction(Double(k) / 256)
            if remainder >= 3 && remainder <= 253 {
                #expect(fraction == Double(remainder) / 256, "k = \(k)")
                kept += 1
            } else {
                #expect(fraction == nil, "k = \(k)")
            }
        }
        #expect(kept == 8 * 251)
        #expect(GomoryCuts.gomoryFraction(-2.25) == 0.75 && GomoryCuts.gomoryFraction(2.25) == 0.25)
    }

    @Test func aValueWithoutAUsableFractionIsSkipped() {
        // Not finite: rejected, not propagated (∞ − ∞ is NaN).
        for value in [Double.nan, .signalingNaN, .infinity, -.infinity] {
            #expect(GomoryCuts.gomoryFraction(value) == nil, "\(value)")
        }
        // Next to an integer on either side, down to the smallest doubles. For a tiny negative
        // value the computed fraction, 1 + value rounded, is exactly 1.0: it must not come back.
        let tiny = Double.leastNonzeroMagnitude
        #expect(-1e-17 - (-1e-17).rounded(.down) == 1)
        let (three, minusThree) = (3.0, -3.0)
        for value in [three.nextDown, three.nextUp, minusThree.nextDown, minusThree.nextUp, 1e-17, -1e-17, tiny, -tiny] {
            #expect(GomoryCuts.gomoryFraction(value) == nil, "\(value)")
        }
        // Large values: up to 2⁵² a double can have a fraction, and it is exact; from there on
        // every double is an integer.
        #expect(GomoryCuts.gomoryFraction(0x1p51 + 0.5) == 0.5)
        #expect(GomoryCuts.gomoryFraction(-0x1p51 - 0.5) == 0.5)
        for value in [0x1p52, 0x1p53 + 2, -0x1p60, Double.greatestFiniteMagnitude, -Double.greatestFiniteMagnitude] {
            #expect(GomoryCuts.gomoryFraction(value) == nil, "\(value)")
        }
    }

    // MARK: The shifted row (CUT-05.2)

    /// Six columns and three rows for hand-built tableau rows: the shift reads the bounds, the
    /// integer columns and the statuses only. x₀ and x₅ are basic with the logical of row 2;
    /// x₁ is integer at its lower bound 1, x₂ continuous at its upper bound 4, x₃ integer at
    /// its upper bound 3, x₄ fixed at 2.5; row 0 (`≥ 2`) is at lower and row 1 (`≤ 7`) at upper.
    private func shiftModel(
        xl: [Double] = [0, 1, -2, 0, 2.5, 0], xu: [Double] = [10, 6, 4, 3, 2.5, 10],
        rl: [Double] = [2, -.infinity, -.infinity], ru: [Double] = [.infinity, 7, .infinity],
        status: [BasisStatus] = [.basic, .atLower, .atUpper, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic]
    ) -> (lp: CompiledLP, basis: Basis) {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1, 1], rows: [[1, 1, 1, 1, 1, 0], [1, 2, 0, 1, 0, 1], [0, 1, 1, 0, 1, 1]], rl: rl, ru: ru,
            xl: xl, xu: xu, integer: [0, 1, 3])
        return (lp, Basis(status: status, basic: [0, 5, 8]))
    }

    /// A hand-built row for `shiftModel`: ᾱ = 0.5 on x₁, −0.25 on x₂, 1.5 on x₃, 2 on x₄,
    /// −0.75 on the logical of row 0 and 0.125 on that of row 1. The entries are made up, and
    /// so are their rounding bounds: 2⁻⁵⁰ on x₁, 2⁻⁵¹ on x₂, 0 on x₃ (an entry that is exact)
    /// and 2⁻⁵² on x₄, the fixed column. Its `value`, 99, is a decoy: the coordinate of the
    /// point, which the shift must not read. Its equation is exact: the row error is 0.
    private var shiftRow: GomoryCuts.TableauRow {
        (
            structural: [(1, 0.5, 0x1p-50), (2, -0.25, 0x1p-51), (3, 1.5, 0), (4, 2, 0x1p-52)],
            logical: [(0, -0.75), (1, 0.125)], value: 99, rowError: 0
        )
    }

    /// `valueError` from its parts by hand, as §6.5 step 2 has it, every operation rounded
    /// upward: `terms·ulp·magnitude + terms·2⁻¹⁰⁷⁴ + entries + rowError`, for `terms` products
    /// of two factors that are not zero whose magnitudes sum to `magnitude`, with `entries`
    /// the sum of the entries' bounds times their columns' bounds.
    private func valueError(terms: Double, magnitude: Double, entries: Double, rowError: Double = 0) -> Double {
        let sum = Tableau.sumUpward(
            Tableau.productUpward(terms * Double.ulpOfOne, magnitude), terms * Double.leastNonzeroMagnitude)
        return Tableau.sumUpward(Tableau.sumUpward(sum, entries), rowError)
    }

    /// What a tableau row says the basic variable is at `point`, one value per column of
    /// `[A −I]`: `−Σ ᾱ_k·point_k`.
    private func rowValue(of row: GomoryCuts.TableauRow, at point: [Double], n: Int) -> Double {
        var value = 0.0
        for (k, entry, _) in row.structural { value -= entry * point[Int(k)] }
        for (i, entry) in row.logical { value -= entry * point[n + Int(i)] }
        return value
    }

    /// The same from the shifted row: `value − Σ a′_j·t_j`, each t_j measured from the bound
    /// its entry names (the bounds of the columns, then of the rows).
    private func shiftedValue(of shifted: GomoryCuts.ShiftedRow, at point: [Double], lp: CompiledLP) -> Double {
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)
        var value = shifted.value
        for entry in shifted.entries {
            let j = Int(entry.column)
            value -= entry.coefficient * (entry.atUpper ? upper[j] - point[j] : point[j] - lower[j])
        }
        return value
    }

    @Test func theShiftFlipsColumnsAtUpper() throws {
        typealias Entry = GomoryCuts.ShiftedRow.Entry
        let (lp, basis) = shiftModel()
        let shifted = try #require(GomoryCuts.shifted(row: shiftRow, lp: lp, basis: basis))
        // a′ = ᾱ at lower and −ᾱ at upper, for structural columns and logicals alike. The logical
        // of row i is column n + i = 6 + i. x₄, fixed, has no entry. x₁ and x₃ are integer
        // columns at integral bounds; every row has a continuous column (x₂, x₄ or x₅), so no
        // logical is integer (`aLogicalOfAnIntegerRowIsShiftedAsAnInteger` has rows that are). Each
        // entry carries the rounding bound it came with, which a flip does not change; a
        // logical has none.
        #expect(shifted.entries == [
            Entry(column: 1, coefficient: 0.5, atUpper: false, isInteger: true, error: 0x1p-50),
            Entry(column: 2, coefficient: 0.25, atUpper: true, isInteger: false, error: 0x1p-51),
            Entry(column: 3, coefficient: -1.5, atUpper: true, isInteger: true, error: 0),
            Entry(column: 6, coefficient: -0.75, atUpper: false, isInteger: false, error: 0),
            Entry(column: 7, coefficient: -0.125, atUpper: true, isInteger: false, error: 0),
        ])
        // x̄ = −Σ ᾱ·bound with the entries as they are, not flipped, and the fixed column in it:
        // −(0.5·1 − 0.25·4 + 1.5·3 + 2·2.5 − 0.75·2 + 0.125·7) = −8.375 (flipped: 0.375). Six
        // products, their magnitudes summing to 13.375. Every number is dyadic: exact.
        #expect(shifted.value == -8.375)
        // Its error: the sum's, 6·ulp·13.375 and 2⁻¹⁰⁷⁴ for each of the six products (what one
        // below the normal range could have lost), and the entries' own, each bound times the
        // magnitude of its column's bound, the fixed column included:
        // 2⁻⁵⁰·1 + 2⁻⁵¹·4 + 0·3 + 2⁻⁵²·2.5 = 14.5·ulp. Summed upward: 94.75·ulp is a double, and
        // what is added to it, however little, takes the sum to the next one.
        let ulp = Double.ulpOfOne
        #expect(shifted.valueError == valueError(terms: 6, magnitude: 13.375, entries: 14.5 * ulp))
        #expect(shifted.valueError == (6 * ulp * 13.375 + 14.5 * ulp).nextUp)
        // And the error of the row's equation, which this row has none of: with one of 2⁻⁴⁰
        // the error is larger by that, and nothing else changes.
        var inexact = shiftRow
        inexact.rowError = 0x1p-40
        let withRowError = try #require(GomoryCuts.shifted(row: inexact, lp: lp, basis: basis))
        #expect(withRowError.valueError == valueError(terms: 6, magnitude: 13.375, entries: 14.5 * ulp, rowError: 0x1p-40))
        #expect(withRowError.valueError == (6 * ulp * 13.375 + 14.5 * ulp + 0x1p-40).nextUp)
        #expect(withRowError.entries == shifted.entries && withRowError.value == shifted.value)

        // The identity behind the shift, at 108 points within the bounds (x₁, x₂, x₃, s₀, s₁):
        // the shifted row gives the basic variable the value the row itself gives it.
        let choices: [[Double]] = [[1, 3, 6], [-2, 0.5, 4], [0, 2, 3], [2, 5.5], [-1, 7]]
        for code in 0..<108 {
            var (rest, picks) = (code, [Double]())
            for options in choices {
                picks.append(options[rest % options.count])
                rest /= options.count
            }
            let point = [0, picks[0], picks[1], picks[2], 2.5, 0, picks[3], picks[4], 0]
            #expect(shiftedValue(of: shifted, at: point, lp: lp) == rowValue(of: shiftRow, at: point, n: lp.n))
        }

        // An integer column at a bound that is not an integer has a t that is not one: x₃ ≤ 3.5.
        let fractional = shiftModel(xu: [10, 6, 4, 3.5, 2.5, 10])
        let atFraction = try #require(GomoryCuts.shifted(row: shiftRow, lp: fractional.lp, basis: fractional.basis))
        #expect(atFraction.entries.map(\.isInteger) == [true, false, false, false, false])
        // A column at the bound 0 (x₁ ≥ 0) adds nothing to the sum, is not one of its terms,
        // and its entry's bound adds nothing either: 5 products, and 14.5·ulp less 2⁻⁵⁰·1.
        let zero = shiftModel(xl: [0, 0, -2, 0, 2.5, 0])
        let atZero = try #require(GomoryCuts.shifted(row: shiftRow, lp: zero.lp, basis: zero.basis))
        #expect(atZero.value == -7.875)
        #expect(atZero.valueError == valueError(terms: 5, magnitude: 12.875, entries: 10.5 * ulp))
        #expect(atZero.valueError == (5 * ulp * 12.875 + 10.5 * ulp).nextUp)
        #expect(atZero.entries == shifted.entries)
        // The flags default to those of the problem; handed in, they are what is used.
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, false, true, false, false, false, false, false])
        let noFlags = [Bool](repeating: false, count: 9)
        let continuous = try #require(GomoryCuts.shifted(row: shiftRow, lp: lp, basis: basis, integer: noFlags))
        #expect(continuous.entries.allSatisfy { !$0.isInteger } && continuous.value == shifted.value)
        // The bound must be an integer for a logical as for a column: with every flag set, the
        // logical of row 0 at its bound 2 is integer, and that of row 1 is at 7 and not at 7.5.
        let allFlags = [Bool](repeating: true, count: 9)
        let allInteger = try #require(GomoryCuts.shifted(row: shiftRow, lp: lp, basis: basis, integer: allFlags))
        #expect(allInteger.entries.map(\.isInteger) == [true, true, true, true, true])
        let half = shiftModel(ru: [.infinity, 7.5, .infinity])
        let atHalf = try #require(GomoryCuts.shifted(row: shiftRow, lp: half.lp, basis: half.basis, integer: allFlags))
        #expect(atHalf.entries.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atHalf.entries.map(\.isInteger) == [true, true, true, true, false])
    }

    @Test func aFreeNonbasicColumnDisqualifiesTheRow() throws {
        let inf = Double.infinity
        // x₂ free and nonbasic, with the entry −0.25.
        let (lp, basis) = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic])
        #expect(GomoryCuts.shifted(row: shiftRow, lp: lp, basis: basis) == nil)
        // The shift has no threshold, and nothing is too small to count: an entry above its
        // rounding bound (2⁻⁵¹ for x₂ here), one equal to it, one far within it, and a sum that
        // cancelled to 0 with that bound all disqualify. Nothing shows that the coefficient
        // is zero, and a free column has no bound to shift it from.
        var row = shiftRow
        for entry in [1e-14, -0x1p-51, 0x1p-60, 0] {
            row.structural[1].entry = entry
            #expect(GomoryCuts.shifted(row: row, lp: lp, basis: basis) == nil, "\(entry)")
        }
        // Only an entry of exactly zero with the bound zero, which the tableau does not hand
        // out, lets the row through: it is then as if the column were absent.
        row.structural[1] = (column: 2, entry: 0, error: 0)
        let without = try #require(GomoryCuts.shifted(row: row, lp: lp, basis: basis))
        #expect(without.entries.map(\.column) == [1, 3, 6, 7])
        row.structural.remove(at: 1)
        let absent = try #require(GomoryCuts.shifted(row: row, lp: lp, basis: basis))
        #expect(absent.entries == without.entries && absent.value == without.value)
        #expect(absent.valueError == without.valueError)

        // A free logical (a row without bounds) likewise.
        let freeRow = shiftModel(status: [.basic, .atLower, .atUpper, .atUpper, .fixed, .basic, .atLower, .atUpper, .free])
        var withLogical = shiftRow
        withLogical.logical.append((row: 2, entry: 0.5))
        #expect(GomoryCuts.shifted(row: withLogical, lp: freeRow.lp, basis: freeRow.basis) == nil)
        #expect(GomoryCuts.shifted(row: shiftRow, lp: freeRow.lp, basis: freeRow.basis) != nil)

        // From a real tableau: x₃ free with an entry in both rows (B = [[1, 2], [3, 1]]).
        let real = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 2, 1, 3], [3, 1, 2, 1]], rl: [0, -inf], ru: [inf, 9],
            xl: [0, 0, 1, -inf], xu: [5, 5, 1, inf], integer: [])
        let realBasis = Basis(status: [.basic, .basic, .fixed, .free, .atLower, .atUpper], basic: [0, 1])
        let tableau = try Tableau(lp: real, basis: realBasis, x: [0, 0, 1, 0])
        for j in 0..<2 {
            let tableauRow = try #require(tableau.row(ofBasicColumn: j))
            #expect(tableauRow.structural.contains { $0.column == 3 })
            #expect(GomoryCuts.shifted(row: tableauRow, lp: real, basis: realBasis) == nil)
        }
    }

    @Test func aStatusWithoutAFiniteBoundDisqualifiesTheRow() {
        let inf = Double.infinity
        func shift(_ model: (lp: CompiledLP, basis: Basis), _ row: GomoryCuts.TableauRow? = nil) -> GomoryCuts.ShiftedRow? {
            GomoryCuts.shifted(row: row ?? shiftRow, lp: model.lp, basis: model.basis)
        }
        #expect(shift(shiftModel()) != nil)
        // At lower without a lower bound, at upper without an upper one: a column, then a row.
        #expect(shift(shiftModel(xl: [0, -inf, -2, 0, 2.5, 0])) == nil)
        #expect(shift(shiftModel(xu: [10, 6, inf, 3, 2.5, 10])) == nil)
        #expect(shift(shiftModel(rl: [-inf, -inf, -inf])) == nil)
        #expect(shift(shiftModel(ru: [inf, inf, inf])) == nil)
        // The bound the status does not name may be infinite.
        #expect(shift(shiftModel(xl: [0, 1, -inf, -inf, 2.5, 0], xu: [10, inf, 4, 3, 2.5, 10])) != nil)
        // A bound that is not a number, and a fixed status on a column with two bounds.
        #expect(shift(shiftModel(xl: [0, .nan, -2, 0, 2.5, 0])) == nil)
        #expect(shift(shiftModel(xu: [10, 6, 4, 3, 3.5, 10])) == nil)
        // Neither an infinite bound nor one that is not a number is excused by an entry that
        // is within its rounding bound (2⁻⁵¹ for x₂), or that cancelled to 0 with that bound:
        // at its upper bound 4 each of them is an entry of the row.
        for entry in [-0x1p-51, 0x1p-60, 0] {
            var small = shiftRow
            small.structural[1].entry = entry
            #expect(shift(shiftModel(xu: [10, 6, inf, 3, 2.5, 10]), small) == nil, "\(entry)")
            #expect(shift(shiftModel(xu: [10, 6, .nan, 3, 2.5, 10]), small) == nil, "\(entry)")
            #expect(shift(shiftModel(), small)?.entries.map(\.column) == [1, 2, 3, 6, 7], "\(entry)")
        }
        // An entry that is not finite, an entry on a basic column, a product that overflows.
        for bad in [Double.nan, inf, -inf] {
            var row = shiftRow
            row.logical[1].entry = bad
            #expect(shift(shiftModel(), row) == nil, "\(bad)")
        }
        var onBasic = shiftRow
        onBasic.structural.append((column: 5, entry: 1, error: 0))
        #expect(shift(shiftModel(), onBasic) == nil)
        var huge = shiftRow
        huge.structural[0].entry = 1e200
        #expect(shift(shiftModel(xl: [0, 1e200, -2, 0, 2.5, 0], xu: [10, 2e200, 4, 3, 2.5, 10]), huge) == nil)
        // A rounding bound that is not one: not a number, infinite, negative.
        for bad in [Double.nan, inf, -1e-16] {
            var row = shiftRow
            row.structural[2].error = bad
            #expect(shift(shiftModel(), row) == nil, "\(bad)")
        }
        // An entry whose rounding bound is infinite is not known, whatever it reads: 0 (the
        // tableau hands that out when two products cancel and their magnitudes overflow),
        // 1e-300, or infinite itself. No row, at a finite bound, on a free column and at an
        // infinite bound alike. (At a finite bound the first guard of `shifted` and its last
        // both refuse these, ∞·bound being ∞ or NaN: no case tells the two apart there. The
        // first is the only one that refuses a negative bound, above.)
        let free = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic])
        let unbounded = shiftModel(xu: [10, 6, inf, 3, 2.5, 10])
        for entry in [0, 1e-300, inf] {
            var unknown = shiftRow
            unknown.structural[1] = (column: 2, entry: entry, error: inf)
            for model in [shiftModel(), free, unbounded] { #expect(shift(model, unknown) == nil, "\(entry)") }
        }
        // A row error that is not one: not a number, infinite, negative.
        for bad in [Double.nan, inf, -1e-16] {
            var row = shiftRow
            row.rowError = bad
            #expect(shift(shiftModel(), row) == nil, "\(bad)")
        }
        // The sum is finite and its error bound is not: x₁ at its lower bound 1e308 with the
        // entry 1 and x₂ at its upper bound 1e308 with the entry −1 cancel in the value, and
        // their magnitudes add up to infinity. The same at 1e300 is a row.
        var cancelling = shiftRow
        cancelling.structural[0].entry = 1
        cancelling.structural[1].entry = -1
        #expect(shift(shiftModel(xl: [0, 1e308, -2, 0, 2.5, 0], xu: [10, inf, 1e308, 3, 2.5, 10]), cancelling) == nil)
        let finite = shift(shiftModel(xl: [0, 1e300, -2, 0, 2.5, 0], xu: [10, inf, 1e300, 3, 2.5, 10]), cancelling)
        #expect(finite?.value == -8.875 && finite?.valueError.isFinite == true)
    }

    /// Every tableau row of `solved`, shifted, against references that do not use the shift:
    /// `value` is the dense `B⁻¹·(−N·bounds)` with each nonbasic column at the bound its status
    /// names, and is within the engine's tolerance of the point's coordinate; and at a point
    /// off the bounds the shifted row gives the basic variable the value the row gives it.
    /// A row is `nil` exactly when the tableau hands out an entry for a nonbasic free column:
    /// any entry, one within its rounding bound and a sum that cancelled to 0 included (the
    /// statuses of a solved LP name finite bounds everywhere else). Every other entry of the
    /// tableau row is in the shifted row, with its rounding bound, or on a fixed column.
    private func expectShiftMatchesDense(_ solved: SolvedLP) throws {
        let (lp, basis, n) = (solved.lp, solved.basis, solved.lp.n)
        let tableau = try Tableau(lp: lp, basis: basis, x: solved.x)
        let dense = denseTableau(lp: lp, basis: basis)
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)
        for (r, j) in tableau.basic.enumerated() {
            let row = try #require(tableau.row(ofBasicColumn: Int(j)))
            // The entries the tableau hands out, by column of [A −I], each with its bound.
            let handedOut: [(column: Int, error: Double)] =
                row.structural.map { (Int($0.column), $0.error) } + row.logical.map { (n + Int($0.row), 0) }
            let entryOnFree = handedOut.contains { basis.status[$0.column] == .free }
            guard let shifted = GomoryCuts.shifted(row: row, lp: lp, basis: basis) else {
                #expect(entryOnFree, "row \(r)")
                continue
            }
            #expect(!entryOnFree, "row \(r)")
            let kept = handedOut.filter { basis.status[$0.column] != .fixed }
            #expect(shifted.entries.map { Int($0.column) } == kept.map(\.column), "row \(r)")
            #expect(shifted.entries.map(\.error) == kept.map(\.error), "row \(r)")
            // The reference, and a point with every nonbasic column 0.25 to 1 off its bound,
            // toward the inside (a fixed column stays at its value).
            var (reference, size) = (0.0, 1.0)
            var point = [Double](repeating: 0, count: n + lp.m)
            for k in 0..<(n + lp.m) where basis.status[k] != .basic && basis.status[k] != .free {
                let atUpper = basis.status[k] == .atUpper
                let bound = atUpper ? upper[k] : lower[k]
                reference -= dense[r][k] * bound
                size += abs(dense[r][k] * bound)
                let step = basis.status[k] == .fixed ? 0 : 0.25 * Double(1 + k % 4)
                point[k] = atUpper ? bound - step : bound + step
            }
            #expect(abs(shifted.value - reference) <= 1e-8 * size, "row \(r)")
            #expect(abs(shifted.value - row.value) <= 1e-6 * size, "row \(r)")
            #expect(shifted.valueError >= row.rowError && shifted.valueError <= 1e-12 * size + row.rowError, "row \(r)")
            let direct = rowValue(of: row, at: point, n: n)
            #expect(abs(shiftedValue(of: shifted, at: point, lp: lp) - direct) <= 1e-9 * (size + abs(direct)), "row \(r)")
            // A coefficient is finite, and zero only for a sum that cancelled, with its bound.
            #expect(shifted.entries.allSatisfy { $0.coefficient.isFinite && ($0.coefficient != 0 || $0.error > 0) })
        }
    }

    @Test func theRightHandSideComesFromTheBounds() async throws {
        typealias Entry = GomoryCuts.ShiftedRow.Entry
        // x₀ integer in [0, 10] basic, the row 0.01·x₀ ≥ 0.005 nonbasic at lower: the row reads
        // x₀ − 100·s₀ = 0 and x̄ = 100·0.005 = 0.5, whatever coordinate the engine's point has.
        let lp = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .atLower], basic: [0])
        var values: [Double] = []
        for coordinate in [0.5, 0.49999] {
            let row = try #require(Tableau(lp: lp, basis: basis, x: [coordinate]).row(ofBasicColumn: 0))
            #expect(row.value == coordinate)
            let shifted = try #require(GomoryCuts.shifted(row: row, lp: lp, basis: basis))
            #expect(abs(shifted.value - 0.5) <= 1e-12)
            // One product, no structural entry, and the error of the row's own equation.
            #expect(shifted.valueError == valueError(terms: 1, magnitude: abs(shifted.value), entries: 0, rowError: row.rowError))
            try #require(shifted.entries.count == 1 && shifted.entries[0].column == 1 && !shifted.entries[0].atUpper)
            #expect(abs(shifted.entries[0].coefficient + 100) <= 1e-9 && shifted.entries[0].error == 0)
            values.append(shifted.value)
        }
        #expect(values[0].bitPattern == values[1].bitPattern)
        // By hand, the entry −100 exact, with any coordinate, even one that is not a number:
        // 100·0.005 is 0.5 in doubles.
        for coordinate in [0.5, 0.49999, 7, Double.nan] {
            let row: GomoryCuts.TableauRow = (structural: [], logical: [(0, -100)], value: coordinate, rowError: 0)
            let shifted = try #require(GomoryCuts.shifted(row: row, lp: lp, basis: basis))
            #expect(shifted.value == 0.5)
            #expect(shifted.entries == [Entry(column: 1, coefficient: -100, atUpper: false, isInteger: false, error: 0)])
        }

        // A column at upper and a fixed one, from a real tableau: B = [[1, 2], [3, 1]], x₂ at
        // its upper bound 3, x₃ fixed at 1.5, row 0 at its lower bound 4, row 1 at its upper
        // bound 9. The entries are (0.6, −0.2 | 0.2, −0.4) for x₀ and (0.2, 1.6 | −0.6, 0.2) for
        // x₁, and by hand x̄ = −(0.6·3 − 0.2·1.5 + 0.2·4 − 0.4·9) = 1.3 and
        // −(0.2·3 + 1.6·1.5 − 0.6·4 + 0.2·9) = −2.4.
        let inf = Double.infinity
        let two = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 2, 1, 3], [3, 1, 2, 1]], rl: [4, -inf], ru: [inf, 9],
            xl: [-10, -10, 0, 1.5], xu: [10, 10, 3, 1.5], integer: [0, 1, 2])
        let twoBasis = Basis(status: [.basic, .basic, .atUpper, .fixed, .atLower, .atUpper], basic: [0, 1])
        let tableau = try Tableau(lp: two, basis: twoBasis, x: [1.3, -2.4, 3, 1.5])
        /// An entry to compare column, coefficient and flags with; the bounds are compared apart.
        func entry(_ column: Int32, _ coefficient: Double, upper: Bool, integer: Bool) -> Entry {
            Entry(column: column, coefficient: coefficient, atUpper: upper, isInteger: integer, error: 0)
        }
        // The error of x̄, in units of ulp: four products of magnitudes 1.8, 0.3, 0.8, 3.6 (sum
        // 6.5) and 0.6, 2.4, 2.4, 1.8 (sum 7.2), and the bounds of the two structural entries
        // times their columns' bounds: for x₀, ρ = (−0.2, 0.4), x₂ = (1, 2) has 2·ulp·(0.2 + 0.8)
        // at the bound 3 and x₃ = (3, 1) has 2·ulp·(0.6 + 0.4) at 1.5, together 9·ulp; for x₁,
        // ρ = (0.6, −0.2), x₃ has 2·ulp·(1.8 + 0.2)·1.5 = 6·ulp and x₂ nothing: its products
        // with 1 and 2 are exact, and so is 0.6 − 0.4, a difference of two numbers within a
        // factor of two of each other. Its sum is shown exact and its bound is 0.
        let expected: [(value: Double, error: Double, boundOfX2: Double, entries: [Entry])] = [
            (1.3, 4 * 6.5 + 9, 2, [entry(2, -0.6, upper: true, integer: true), entry(4, 0.2, upper: false, integer: false),
                                   entry(5, 0.4, upper: true, integer: false)]),
            (-2.4, 4 * 7.2 + 6, 0, [entry(2, -0.2, upper: true, integer: true), entry(4, -0.6, upper: false, integer: false),
                                    entry(5, -0.2, upper: true, integer: false)]),
        ]
        for j in 0..<2 {
            let row = try #require(tableau.row(ofBasicColumn: j))
            let shifted = try #require(GomoryCuts.shifted(row: row, lp: two, basis: twoBasis))
            #expect(abs(shifted.value - expected[j].value) <= 1e-12)
            #expect(abs(shifted.valueError - (expected[j].error * Double.ulpOfOne + row.rowError)) <= 1e-26)
            #expect(row.rowError == tableau.rowError(ofBasicColumn: j))
            // x₂ carries its rounding bound, 2·ulp·1 in the row of x₀ and 0 in that of x₁; the
            // logicals have none.
            #expect(shifted.entries.map(\.error) == [row.structural[0].error, 0, 0])
            #expect(abs(row.structural[0].error - expected[j].boundOfX2 * Double.ulpOfOne) <= 1e-26)
            #expect(shifted.entries.count == 3)
            for (found, hand) in zip(shifted.entries, expected[j].entries) {
                #expect(found.column == hand.column && found.atUpper == hand.atUpper && found.isInteger == hand.isInteger)
                #expect(abs(found.coefficient - hand.coefficient) <= 1e-12)
            }
        }
        try expectShiftMatchesDense(SolvedLP(lp: two, basis: twoBasis, x: [1.3, -2.4, 3, 1.5]))
        for solved in try await solvedLPs(30, seed: 0x7AB4) { try expectShiftMatchesDense(solved) }
        for solved in try await solvedRelaxations(10, seed: 0x7AB5) { try expectShiftMatchesDense(solved) }
    }

    @Test func anEntryWithinItsRoundingBoundIsKeptWithItsBound() throws {
        typealias Entry = GomoryCuts.ShiftedRow.Entry
        let (ulp, inf) = (Double.ulpOfOne, Double.infinity)
        func shift(_ model: (lp: CompiledLP, basis: Basis), _ row: GomoryCuts.TableauRow) -> GomoryCuts.ShiftedRow? {
            GomoryCuts.shifted(row: row, lp: model.lp, basis: model.basis)
        }
        // The entry of x₂ shrunk to its rounding bound, 2⁻⁵¹ = 2·ulp (equal to it is within
        // it), and the sum that cancelled to 0 with that bound.
        var (within, cancelled) = (shiftRow, shiftRow)
        within.structural[1].entry = -0x1p-51
        cancelled.structural[1].entry = 0

        // At a finite bound (x₂ at its upper bound 4) the entry is in the row, flipped, with
        // its bound. Its product is in the value like any other, 2·ulp·4 on top of
        // −(0.5·1 + 1.5·3 + 2·2.5 − 0.75·2 + 0.125·7) = −9.375: six products, their magnitudes
        // summing to 12.375 + 8·ulp, and the bounds of the entries as ever,
        // 2⁻⁵⁰·1 + 2⁻⁵¹·4 + 0·3 + 2⁻⁵²·2.5 = 14.5·ulp. Every sum here is exact in doubles.
        let atBound = try #require(shift(shiftModel(), within))
        try #require(atBound.entries.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atBound.entries[1] == Entry(column: 2, coefficient: 0x1p-51, atUpper: true, isInteger: false, error: 0x1p-51))
        #expect(atBound.value == -9.375 + 8 * ulp)
        #expect(atBound.valueError == valueError(terms: 6, magnitude: 12.375 + 8 * ulp, entries: 14.5 * ulp))
        // The sum that cancelled is an entry too: its coefficient is 0 (and not −0, at
        // upper), its bound is not, and the bound still counts in the error of the value,
        // which has five products now.
        let atZero = try #require(shift(shiftModel(), cancelled))
        try #require(atZero.entries.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atZero.entries[1] == Entry(column: 2, coefficient: 0, atUpper: true, isInteger: false, error: 0x1p-51))
        #expect(atZero.entries[1].coefficient.sign == .plus)
        #expect(atZero.value == -9.375)
        #expect(atZero.valueError == valueError(terms: 5, magnitude: 12.375, entries: 14.5 * ulp))
        // A fixed column is folded into the value whatever its entry: x₄ at 2.5 with the entry
        // and the bound 2⁻⁴⁸ = 16·ulp adds 40·ulp to −(0.5·1 − 0.25·4 + 1.5·3 − 0.75·2 + 0.125·7)
        // = −3.375 and to the magnitudes, 8.375, and 16·ulp·2.5 to the 12·ulp of x₁ and x₂.
        var fixed = shiftRow
        fixed.structural[3] = (column: 4, entry: 0x1p-48, error: 0x1p-48)
        let atFixed = try #require(shift(shiftModel(), fixed))
        #expect(atFixed.entries.map(\.column) == [1, 2, 3, 6, 7] && atFixed.value == -3.375 - 40 * ulp)
        #expect(atFixed.valueError == valueError(terms: 6, magnitude: 8.375 + 40 * ulp, entries: 52 * ulp))

        // On a free column, and where the status names an infinite bound, there is no row:
        // within its bound is not zero, and the column has no bound to shift it from.
        let free = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic])
        let unbounded = shiftModel(xu: [10, 6, inf, 3, 2.5, 10])
        for row in [within, cancelled] {
            #expect(shift(free, row) == nil && shift(unbounded, row) == nil)
        }

        // From a real tableau, the case that shows why. The basis of the columns (1, 1) and
        // (1, 1 + 1e-4): ρ = (10001, −10000) for x₀. On x₂ = (1e6, 1000100.0000000006) the two
        // products are 1e10 each and cancel to about −6e-6. The entry's rounding bound,
        // 2·ulp·2e10 = 8.9e-6, is above it, and the exact entry for that ρ is −5.9e-6: within
        // its bound, not zero, and at x₂ = 1000 six thousandths of x₀.
        let ill: [[Double]] = [[1, 1, 1e6], [1, 1 + 1e-4, 1000100.0000000006]]
        func illModel(lower: Double, upper: Double, _ status: BasisStatus) -> (lp: CompiledLP, basis: Basis) {
            let lp = denseMIP(
                c: [1, 1, 1], rows: ill, rl: [0, 0], ru: [9, 9], xl: [0, 0, lower], xu: [9, 9, upper], integer: [0])
            return (lp, Basis(status: [.basic, .basic, status, .atLower, .atLower], basic: [0, 1]))
        }
        // x₂ free: no row.
        let illFree = illModel(lower: -inf, upper: inf, .free)
        let freeRow = try #require(Tableau(lp: illFree.lp, basis: illFree.basis, x: [0, 0, 0]).row(ofBasicColumn: 0))
        let onFree = try #require(freeRow.structural.first)
        #expect(onFree.column == 2 && abs(onFree.entry) <= onFree.error && abs(onFree.entry) > 1e-6)
        #expect(shift(illFree, freeRow) == nil)
        // x₂ in [1, 1000] and at lower: the entry is kept, with a bound of its own size. The
        // error of the value is that of its one product, the entry's bound at the bound 1, and
        // the error of the row's equation.
        let illBounded = illModel(lower: 1, upper: 1000, .atLower)
        let boundedTableau = try Tableau(lp: illBounded.lp, basis: illBounded.basis, x: [0, 0, 1])
        let boundedRow = try #require(boundedTableau.row(ofBasicColumn: 0))
        #expect(boundedRow.rowError == boundedTableau.rowError(ofBasicColumn: 0))
        let onBounded = try #require(boundedRow.structural.first)
        let kept = try #require(shift(illBounded, boundedRow))
        #expect(
            kept.entries.first
                == Entry(column: 2, coefficient: onBounded.entry, atUpper: false, isInteger: false, error: onBounded.error))
        #expect(onBounded.error >= abs(onBounded.entry) && onBounded.error > 8e-6 && onBounded.error < 1e-5)
        #expect(kept.value == -onBounded.entry)
        #expect(
            kept.valueError
                == valueError(terms: 1, magnitude: abs(onBounded.entry), entries: onBounded.error, rowError: boundedRow.rowError))

        // And the true zeros of `anEntryThatIsRoundingNoiseIsHandedOutWithinItsBound`: x₃ (twice
        // the column of x₀) at its upper bound 1e6, x₄ (four times that of x₂) at its lower
        // bound 0. In the row of x₁ both are noise within their bounds, and both are entries;
        // what the noise on x₃ does through the bound 1e6 is in the value, and in its error.
        let b: [[Double]] = [[0.8, 0.2, 0.8], [0.5, 0.8, 0.4], [0.1, 0.2, 0.9]]
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: b.map { $0 + [2 * $0[0], 4 * $0[2]] }, rl: [0, 0, 0], ru: [9, 9, 9],
            xl: [0, 0, 0, 0, 0], xu: [9, 9, 9, 1e6, 9], integer: [])
        let status: [BasisStatus] = [.basic, .basic, .basic, .atUpper, .atLower, .atLower, .atLower, .atLower]
        let basis = Basis(status: status, basic: [0, 1, 2])
        let rowOfX1 = try #require(Tableau(lp: lp, basis: basis, x: [0, 0, 0, 1e6, 0]).row(ofBasicColumn: 1))
        try #require(rowOfX1.structural.map(\.column) == [3, 4])
        let (onX3, onX4) = (rowOfX1.structural[0], rowOfX1.structural[1])
        let ofX1 = try #require(GomoryCuts.shifted(row: rowOfX1, lp: lp, basis: basis))
        #expect(ofX1.entries.map(\.column) == [3, 4, 5, 6, 7])
        #expect(ofX1.entries.prefix(2).map(\.error) == [onX3.error, onX4.error])
        #expect(ofX1.entries.prefix(2).allSatisfy { abs($0.coefficient) <= $0.error })
        #expect(ofX1.value == -(onX3.entry * 1e6))
        try #require(onX3.entry != 0)
        #expect(
            ofX1.valueError
                == valueError(
                    terms: 1, magnitude: abs(onX3.entry * 1e6), entries: Tableau.productUpward(onX3.error, 1e6),
                    rowError: rowOfX1.rowError))
        #expect(onX3.error * 1e6 > 1e-10)
    }

    @Test func theErrorOfTheRightHandSideCoversAnUnderflowAndIsSummedUpward() throws {
        typealias Entry = GomoryCuts.ShiftedRow.Entry
        let tiny = Double.leastNonzeroMagnitude
        /// The shift of a row with entries on x₁ and x₂ alone (x₁ at lower, x₂ at upper), with
        /// the bounds given for the two; `rowError` as given.
        func shift(_ onX1: (entry: Double, error: Double), at lower: Double, _ onX2: (entry: Double, error: Double)? = nil,
                   at upper: Double = 4, rowError: Double = 0) -> GomoryCuts.ShiftedRow? {
            let (lp, basis) = shiftModel(xl: [0, lower, -2, 0, 2.5, 0], xu: [10, max(lower, 6), upper, 3, 2.5, 10])
            var structural: [(column: Int32, entry: Double, error: Double)] = [(1, onX1.entry, onX1.error)]
            if let onX2 { structural.append((2, onX2.entry, onX2.error)) }
            return GomoryCuts.shifted(row: (structural, [], 99, rowError), lp: lp, basis: basis)
        }
        // An exact entry of 2⁻⁶⁰⁰ at the bound 2⁻⁶⁰⁰: the product, 2⁻¹²⁰⁰, is 0 in doubles and the
        // right-hand side is not. It is a term that rounded, with the bound of what a
        // product below the normal range loses, 2⁻¹⁰⁷⁴ (counted for a whole step).
        let underflowed = try #require(shift((0x1p-600, 0), at: 0x1p-600))
        #expect(underflowed.value == 0 && underflowed.valueError == tiny)
        #expect(underflowed.entries == [Entry(column: 1, coefficient: 0x1p-600, atUpper: false, isInteger: false, error: 0)])
        // A product that is subnormal has it too, and T·ulp·M, 2⁻¹¹²², is itself taken to the
        // next double: 2·2⁻¹⁰⁷⁴.
        let subnormal = try #require(shift((0x1p-540, 0), at: 0x1p-530))
        #expect(subnormal.value == -0x1p-1070 && subnormal.valueError == 2 * tiny)
        // A zero factor is another matter: no term, and no error.
        let atZero = try #require(shift((0x1p-600, 0), at: 0))
        #expect(atZero.value == 0 && atZero.valueError == 0)
        // An entry of 0 with the bound 2⁻¹⁰⁷⁴ at 0.5: its part of the error is 2⁻¹⁰⁷⁵, which is
        // 0 to nearest. Upward it is 2⁻¹⁰⁷⁴.
        #expect(tiny * 0.5 == 0)
        let cancelled = try #require(shift((0, tiny), at: 0.5))
        #expect(cancelled.value == 0 && cancelled.valueError == tiny)

        // Upward in the normal range as well, each sum and each product of the error. The
        // entries are 0 here, so that the error is that of the entries alone.
        // A product: 0.1·0.3 is 0.03 to nearest, below the product of the two doubles.
        let product = try #require(shift((0, 0.1), at: 0.3))
        #expect(0.1 * 0.3 == 0.03)
        #expect(product.valueError == (0.03).nextUp)
        // The sum over the entries, 0.7·1 + 0.1·1: 0.7999999999999999 to nearest, 0.8 upward.
        let sum = try #require(shift((0, 0.7), at: 1, (0, 0.1), at: 1))
        #expect(0.7 + 0.1 == 0.7999999999999999)
        #expect(sum.valueError == 0.8)
        // The row's error, added last: 1 + 2⁻⁵³ is 1 to nearest.
        let withRow = try #require(shift((0, 1), at: 1, rowError: 0x1p-53))
        #expect(withRow.valueError == (1.0).nextUp)
        // The magnitudes of the products: entries 0.7 and −0.1 at the bounds 1, two products
        // whose magnitudes sum to 0.8 upward, and the error 2·ulp·0.8 and 2·2⁻¹⁰⁷⁴ on top.
        let two = try #require(shift((0.7, 0), at: 1, (-0.1, 0), at: 1))
        #expect(two.value == -(0.7 - 0.1))
        let ulp = Double.ulpOfOne
        #expect(two.valueError == (2 * ulp * 0.8).nextUp)
        // The product T·ulp·M: three products, 0.7, 0.1 and 0.1 at bounds of 1, whose
        // magnitudes sum to 0.9000000000000001 upward. Three times that has no double, and
        // the product to nearest is below it: one step for the product, one for T·2⁻¹⁰⁷⁴.
        let (lp, basis) = shiftModel(xu: [10, 6, 1, 1, 2.5, 10])
        let three = try #require(
            GomoryCuts.shifted(row: ([(1, 0.7, 0), (2, 0.1, 0), (3, 0.1, 0)], [], 99, 0), lp: lp, basis: basis))
        let magnitude = 0.9000000000000001
        #expect(Tableau.sumUpward(Tableau.sumUpward(0.7, 0.1), 0.1) == magnitude)
        #expect((-(3 * ulp * magnitude)).addingProduct(3 * ulp, magnitude) > 0)
        #expect(three.valueError == (3 * ulp * magnitude).nextUp.nextUp)
        // The sum of the first two parts: an entry of 1 at the bound 1 is off by ulp·1 and
        // 2⁻¹⁰⁷⁴, a step above ulp, and with 0.1 from the entry that step is lost to nearest.
        let both = try #require(shift((1, 0.1), at: 1))
        #expect(0.1 + ulp.nextUp == 0.1 + ulp)
        #expect(both.valueError == (0.1 + ulp).nextUp)
    }

    // MARK: Integer logicals (CUT-05.3)

    /// Whether the logical of row `row` is integer, for a problem given by dense rows
    /// (zeros are not stored) with columns in `[0, ∞)`.
    private func logicalFlag(
        _ rows: [[Double]], rl: [Double], ru: [Double], integer: [Int], row: Int = 0
    ) -> Bool {
        let lp = denseMIP(
            c: [Double](repeating: 1, count: rows[0].count), rows: rows, rl: rl, ru: ru, integer: integer)
        return GomoryCuts.logicalIsInteger(row: row, lp: lp)
    }

    /// The same for one row whose coefficients are stored as given, zeros and non-finite
    /// values included: column j holds `coefficients[j]`.
    private func storedRowFlag(_ coefficients: [Double], integer: [Int32], ru: Double = 7) -> Bool {
        let n = coefficients.count
        let a = SparseCSC(
            rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n),
            values: coefficients)
        let lp = CompiledLP(
            a: a, c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: .infinity, count: n), rl: [-.infinity], ru: [ru], integerColumns: integer)
        return GomoryCuts.logicalIsInteger(row: 0, lp: lp)
    }

    @Test func integerLogicalsAreRecognized() throws {
        let inf = Double.infinity
        // 2x + 3y ≤ 7 over integers: s = 2x + 3y is an integer wherever x and y are.
        #expect(logicalFlag([[2, 3]], rl: [-inf], ru: [7], integer: [0, 1]))
        #expect(logicalFlag([[-2, 3]], rl: [-4], ru: [7], integer: [0, 1]))
        // A continuous column, in either place.
        #expect(!logicalFlag([[2, 3]], rl: [-inf], ru: [7], integer: [0]))
        #expect(!logicalFlag([[2, 3]], rl: [-inf], ru: [7], integer: [1]))
        #expect(!logicalFlag([[2, 3]], rl: [-inf], ru: [7], integer: []))
        // A coefficient that is not an integer, in either place: 0.5, and 3 + 1e-10, which a
        // tolerance would let through; the test is exact, down to one ulp.
        #expect(!logicalFlag([[2, 0.5]], rl: [-inf], ru: [7], integer: [0, 1]))
        #expect(!logicalFlag([[0.5, 3]], rl: [-inf], ru: [7], integer: [0, 1]))
        #expect(!logicalFlag([[2, 3 + 1e-10]], rl: [-inf], ru: [7], integer: [0, 1]))
        #expect(!logicalFlag([[2, (3.0).nextUp]], rl: [-inf], ru: [7], integer: [0, 1]))
        #expect(!logicalFlag([[(-2.0).nextUp, 3]], rl: [-inf], ru: [7], integer: [0, 1]))
        // The row bounds are no part of the flag, whatever they are: s is an integer wherever
        // x and y are. Whether t = s − rl or ru − s is one is for `shifted` to say.
        for (rl, ru) in [(-inf, 7.5), (0.5, inf), (0.5, 7), (1, 7 + 1e-10), (-inf, inf), (-inf, .nan), (.nan, 7)] {
            #expect(logicalFlag([[2, 3]], rl: [rl], ru: [ru], integer: [0, 1]), "[\(rl), \(ru)]")
            #expect(!logicalFlag([[2, 3]], rl: [rl], ru: [ru], integer: [0]), "[\(rl), \(ru)]")
        }

        // 0.5 ≤ 2x + 3y ≤ 7 with the problem's own flags: x basic, the row reads
        // x + 1.5·y − 0.5·s = 0. At upper t = 7 − s is an integer wherever s is; at lower
        // t = s − 0.5 never is. The flag of the logical is the same in both, and it is the
        // bound the status names that decides. y, at its lower bound 0, is integer in both.
        let lp = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [0.5], ru: [7], integer: [0, 1])
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, true])
        let row: GomoryCuts.TableauRow = (structural: [(1, 1.5, 0)], logical: [(0, -0.5)], value: 99, rowError: 0)
        let atUpper = try #require(
            GomoryCuts.shifted(row: row, lp: lp, basis: Basis(status: [.basic, .atLower, .atUpper], basic: [0])))
        #expect(atUpper.entries.map(\.column) == [1, 2] && atUpper.entries.map(\.isInteger) == [true, true])
        #expect(atUpper.entries.map(\.coefficient) == [1.5, 0.5] && atUpper.value == 3.5)
        let atLower = try #require(
            GomoryCuts.shifted(row: row, lp: lp, basis: Basis(status: [.basic, .atLower, .atLower], basic: [0])))
        #expect(atLower.entries.map(\.column) == [1, 2] && atLower.entries.map(\.isInteger) == [true, false])
        #expect(atLower.entries.map(\.coefficient) == [1.5, -0.5] && atLower.value == 0.25)
        // A flag handed in as `false` is what is used: the entry at upper is then continuous.
        let unflagged = try #require(
            GomoryCuts.shifted(
                row: row, lp: lp, basis: Basis(status: [.basic, .atLower, .atUpper], basic: [0]),
                integer: [true, true, false]))
        #expect(unflagged.entries.map(\.isInteger) == [true, false])
    }

    @Test func theFlagOfALogicalReadsItsOwnRow() {
        let inf = Double.infinity
        // Row 0 has the coefficient that is not an integer, column 0 has none: the flag is
        // that of the row, read through the transpose, not of the column of the same index.
        let rows: [[Double]] = [[1, 0.5], [2, 3]]
        #expect(!logicalFlag(rows, rl: [-inf, -inf], ru: [7, 7], integer: [0, 1], row: 0))
        #expect(logicalFlag(rows, rl: [-inf, -inf], ru: [7, 7], integer: [0, 1], row: 1))
        // A continuous column counts only in the rows it is in: x₂ is in row 1 alone.
        let wide: [[Double]] = [[2, 3, 0], [1, 0, 4]]
        #expect(logicalFlag(wide, rl: [-inf, -inf], ru: [7, 7], integer: [0, 1], row: 0))
        #expect(!logicalFlag(wide, rl: [-inf, -inf], ru: [7, 7], integer: [0, 1], row: 1))
        // An empty row: s = 0, an integer, also where no column is an integer column.
        #expect(logicalFlag([[0, 0], [2, 3]], rl: [-inf, -inf], ru: [5, 7], integer: [], row: 0))
        #expect(logicalFlag([[0, 0], [2, 3]], rl: [0, -inf], ru: [0.5, 7], integer: [], row: 0))
        #expect(!logicalFlag([[0, 0], [2, 3]], rl: [-inf, -inf], ru: [5, 7], integer: [], row: 1))
    }

    @Test func aStoredZeroDoesNotCountAgainstTheRow() {
        // A stored zero does not move s, whatever its column: 2x + 0·y with y continuous is an
        // integer row, with either sign of the zero, and so is a row of stored zeros alone.
        #expect(storedRowFlag([2, 0], integer: [0]))
        #expect(storedRowFlag([2, -0.0], integer: [0]))
        #expect(storedRowFlag([0, 0], integer: []))
        #expect(storedRowFlag([0, 0], integer: [], ru: 7.5))
        // The helper stores what it is given: the same row with 3 on the continuous column,
        // or with a subnormal there, is not an integer row.
        #expect(!storedRowFlag([2, 3], integer: [0]))
        #expect(!storedRowFlag([2, .leastNonzeroMagnitude], integer: [0]))
        #expect(!storedRowFlag([2, .leastNonzeroMagnitude], integer: [0, 1]))
        // Every double from 2⁵³ on is an integer: the row passes on integer columns (the flag
        // is about the exact s) and still needs them.
        #expect(storedRowFlag([0x1p53, -0x1p60, .greatestFiniteMagnitude], integer: [0, 1, 2]))
        #expect(!storedRowFlag([0x1p53, -0x1p60, .greatestFiniteMagnitude], integer: [0, 1]))
        // Below 2⁵² a double can still have a half: 2⁵¹ + 0.5 is one, and no integer.
        #expect(!storedRowFlag([2, 0x1p51 + 0.5], integer: [0, 1]))
        // A coefficient that is not finite is no integer, though `∞ == ∞.rounded()`.
        #expect(!storedRowFlag([2, .infinity], integer: [0, 1]))
        #expect(!storedRowFlag([2, -.infinity], integer: [0, 1]))
        #expect(!storedRowFlag([2, .nan], integer: [0, 1]))
    }

    /// Three rows over four columns in `[0, ∞)`: `2x₀ + 3x₁ + x₂ ≤ 7`, `x₀ − x₁ + 2x₃ ≥ −3`
    /// and `x₁ + 0.5x₃ ≤ 4`; x₁ at lower, the three logicals nonbasic.
    private func integerRowModel(
        rl: [Double] = [-.infinity, -3, -.infinity], ru: [Double] = [7, .infinity, 4], integer: [Int] = [0, 1, 2, 3]
    ) -> (lp: CompiledLP, basis: Basis) {
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[2, 3, 1, 0], [1, -1, 0, 2], [0, 1, 0, 0.5]], rl: rl, ru: ru, integer: integer)
        return (lp, Basis(status: [.basic, .atLower, .basic, .basic, .atUpper, .atLower, .atUpper], basic: [0, 2, 3]))
    }

    @Test func aLogicalOfAnIntegerRowIsShiftedAsAnInteger() throws {
        let row: GomoryCuts.TableauRow = (
            structural: [(1, 0.5, 0)], logical: [(0, -0.75), (1, 0.125), (2, 0.25)], value: 99, rowError: 0
        )
        // With the flags of the problem: rows 0 and 1 are integer rows, at the integral bounds
        // 7 and −3; row 2 has the coefficient 0.5.
        let (lp, basis) = integerRowModel()
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, true, true, true, true, false])
        let shifted = try #require(GomoryCuts.shifted(row: row, lp: lp, basis: basis))
        typealias Entry = GomoryCuts.ShiftedRow.Entry
        #expect(shifted.entries == [
            Entry(column: 1, coefficient: 0.5, atUpper: false, isInteger: true, error: 0),
            Entry(column: 4, coefficient: 0.75, atUpper: true, isInteger: true, error: 0),
            Entry(column: 5, coefficient: 0.125, atUpper: false, isInteger: true, error: 0),
            Entry(column: 6, coefficient: -0.25, atUpper: true, isInteger: false, error: 0),
        ])
        #expect(shifted.value == 0.75 * 7 + 0.125 * 3 - 0.25 * 4)
        // Handing in the flags of the problem is the same thing.
        let handed = try #require(
            GomoryCuts.shifted(row: row, lp: lp, basis: basis, integer: GomoryCuts.integerFlags(of: lp)))
        #expect(handed.entries == shifted.entries)
        // Row 0 at the bound 7.5: the flag of its logical is what it was, the entry is
        // continuous (the bound the status names is not an integer), the rest is as before.
        let half = integerRowModel(ru: [7.5, .infinity, 4])
        #expect(GomoryCuts.integerFlags(of: half.lp) == GomoryCuts.integerFlags(of: lp))
        let atHalf = try #require(GomoryCuts.shifted(row: row, lp: half.lp, basis: half.basis))
        #expect(atHalf.entries.map(\.column) == [1, 4, 5, 6])
        #expect(atHalf.entries.map(\.isInteger) == [true, false, true, false])
        // Row 0 at its integral upper bound with a lower bound that is not one: integer, the
        // other bound has no part in t = 7 − s. And row 1 at −3 with an upper bound of 2.5.
        let other = integerRowModel(rl: [0.5, -3, -.infinity], ru: [7, 2.5, 4])
        let atOther = try #require(GomoryCuts.shifted(row: row, lp: other.lp, basis: other.basis))
        #expect(atOther.entries.map(\.isInteger) == [true, true, true, false])
        // x₂ continuous: row 0, which has it, is continuous; row 1, which does not, is not.
        let mixed = integerRowModel(integer: [0, 1, 3])
        #expect(GomoryCuts.integerFlags(of: mixed.lp) == [true, true, false, true, false, true, false])
        let atMixed = try #require(GomoryCuts.shifted(row: row, lp: mixed.lp, basis: mixed.basis))
        #expect(atMixed.entries.map(\.isInteger) == [true, false, true, false])
    }

    // MARK: The formula (CUT-05.4)

    @Test func gammaForIntegerColumnsMatchesTheFormula() throws {
        // f ≤ f₀: f / f₀. a′ = 1.25 has f = 0.25.
        #expect(GomoryCuts.gamma(integer: 1.25, f0: 0.5) == 0.5)
        // f > f₀: (1 − f) / (1 − f₀). a′ = 0.75 has 1 − f = 0.25.
        #expect(GomoryCuts.gamma(integer: 0.75, f0: 0.5) == 0.5)
        let seventh = try #require(GomoryCuts.gamma(integer: 0.9, f0: 0.3))
        #expect(abs(seventh - 1.0 / 7) <= 1e-12)
        // The two denominators are not the same number: 0.25 / 0.75 and 0.125 / 0.75, where
        // the other denominator would give 1 and 0.5.
        let third = try #require(GomoryCuts.gamma(integer: 1.25, f0: 0.75))
        let sixth = try #require(GomoryCuts.gamma(integer: 1.875, f0: 0.25))
        #expect(abs(third - 1.0 / 3) <= 1e-15 && abs(sixth - 1.0 / 6) <= 1e-15)
        // At f = f₀ the two branches meet in 1.
        #expect(GomoryCuts.gamma(integer: 0.25, f0: 0.25) == 1 && GomoryCuts.gamma(integer: 2.5, f0: 0.5) == 1)
        // The fraction is measured from the floor, for a negative coefficient too: −2.25 has
        // f = 0.75 and −0.75 has f = 0.25, not −0.25 and −0.75.
        #expect(GomoryCuts.gamma(integer: -2.25, f0: 0.5) == 0.5)
        #expect(GomoryCuts.gamma(integer: -0.75, f0: 0.5) == 0.5)
        #expect(GomoryCuts.gamma(integer: -1.75, f0: 0.125) == 0.75 / 0.875)
        // A coefficient in (0, 0.5) above f₀: the complement 1 − a′ is the one that rounds.
        let fourFifths = try #require(GomoryCuts.gamma(integer: 0.4, f0: 0.25))
        #expect(abs(fourFifths - 0.8) <= 1e-15)

        // Just below an integer the fraction rounds to 1.0 and `1 − f` would be 0: the
        // complement comes from the integer above, and γ is 1e-17 / 0.5, not 0.
        #expect(-1e-17 - (-1e-17).rounded(.down) == 1)
        #expect(GomoryCuts.gamma(integer: -1e-17, f0: 0.5) == 2e-17)
        #expect(GomoryCuts.gamma(integer: -1e-300, f0: 0.5) == 2e-300)
        #expect(GomoryCuts.gamma(integer: -Double.leastNonzeroMagnitude, f0: 0.75) == 4 * Double.leastNonzeroMagnitude)
        #expect(GomoryCuts.gamma(integer: 3 - 0x1p-51, f0: 0.5) == 0x1p-50)
        // Nor from `1 − f` where f is not yet 1.0: −5·2⁻⁵⁵ has the fraction 1 − 2⁻⁵³ in doubles
        // (1 − 1.25·2⁻⁵³, rounded), so `1 − f` is 2⁻⁵³ where the complement is 1.25·2⁻⁵³: a γ of
        // 2⁻⁵² in place of 5·2⁻⁵⁴, low by a fifth.
        let justBelow: Double = -5 * 0x1p-55
        #expect(justBelow - justBelow.rounded(.down) == (1.0).nextDown)
        #expect(GomoryCuts.gamma(integer: justBelow, f0: 0.5) == 5 * 0x1p-54)
        // Where the fraction rounds onto f₀ from above, γ is 1 and not above it: the double
        // after −0.25 has the fraction 0.75 + 2⁻⁵⁵, which is 0.75 in doubles, and the formula
        // gives 1 − 2⁻⁵³ for it. The one case where γ is off by more than its own rounding,
        // and it is off upward.
        #expect(GomoryCuts.gamma(integer: -(0.25).nextDown, f0: 0.75) == 1)
        // Below the normal range γ is a multiple of 2⁻¹⁰⁷⁴, up to half of that off: 2⁻¹⁰⁷⁴ / 0.67
        // is 1.49·2⁻¹⁰⁷⁴ and comes back as 2⁻¹⁰⁷⁴, low by a third.
        #expect(GomoryCuts.gamma(integer: 0x1p-1074, f0: 0.67) == 0x1p-1074)
        // Just above one, f is the distance and γ = f / f₀.
        #expect(GomoryCuts.gamma(integer: 0x1p-60, f0: 0.5) == 0x1p-59)
        #expect(GomoryCuts.gamma(integer: 3 + 0x1p-50, f0: 0.25) == 0x1p-48)
        #expect(GomoryCuts.gamma(integer: Double.leastNonzeroMagnitude, f0: 0.5) == 2 * Double.leastNonzeroMagnitude)

        // An integer coefficient has γ = 0, and not −0: every double from 2⁵² on is one.
        for a: Double in [0, -0.0, 1, -1, 7, -7, 0x1p52, 0x1p53 + 2, -0x1p60, .greatestFiniteMagnitude] {
            let gamma = try #require(GomoryCuts.gamma(integer: a, f0: 0.3), "\(a)")
            #expect(gamma == 0 && gamma.sign == .plus, "\(a)")
        }

        // γ depends on the fraction alone, and it is the smaller of the two quotients (f ≤ f₀
        // says which one that is). Dyadic numbers: f and 1 − f are exact on both sides.
        for f0 in [0.125, 0.25, 0.5, 0.75, 0.875] {
            for f in [0.0625, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 0.9375] {
                let smaller = min(f / f0, (1 - f) / (1 - f0))
                for k in -3...3 {
                    #expect(GomoryCuts.gamma(integer: Double(k) + f, f0: f0) == smaller, "\(k) + \(f), f₀ = \(f0)")
                }
            }
        }
        // The same on numbers that are not dyadic, over the range of f₀: the smaller quotient,
        // each from its own numerator (the complement from the integer above, not from f), to
        // 4 roundings of its own size. Not below it by more is what the cut's validity asks;
        // no a of the sweep has its fraction rounded onto f₀, so not above it either. Never
        // 0, never above 1.
        let u = Double.ulpOfOne / 2
        for f0 in stride(from: 0.01, through: 0.99, by: 0.07) {
            for a in stride(from: -2.95, through: 2.95, by: 0.0625 + 0.001) {
                let gamma = try #require(GomoryCuts.gamma(integer: a, f0: f0))
                let (f, complement) = (a - a.rounded(.down), a.rounded(.up) - a)
                let smaller = min(f / f0, complement / (1 - f0))
                #expect(gamma >= smaller * (1 - 4 * u) && gamma <= smaller * (1 + 4 * u), "\(a), f₀ = \(f0)")
                #expect(gamma > 0 && gamma <= 1, "\(a), f₀ = \(f0)")
            }
        }

        // No γ from a fraction that is not strictly between 0 and 1, or from a coefficient
        // that is not finite.
        for f0: Double in [0, -0.0, 1, -0.25, 1.5, .nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gamma(integer: 1.25, f0: f0) == nil, "f₀ = \(f0)")
        }
        for a in [Double.nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gamma(integer: a, f0: 0.5) == nil, "\(a)")
        }
        // The ends of the range `gomoryFraction` hands out are inside.
        #expect(GomoryCuts.gamma(integer: 0.5, f0: 0.01 - 1e-9) != nil && GomoryCuts.gamma(integer: 0.5, f0: 0.99 + 1e-9) != nil)
    }

    // MARK: The formula for a continuous column (CUT-05.5)

    @Test func gammaForContinuousColumnsMatchesTheFormula() throws {
        // a′ ≥ 0: a′ / f₀. a′ < 0: −a′ / (1 − f₀). 0.6 / 0.25 and 0.6 / 0.75: each divisor on
        // the other side gives the other number, and the sign kept gives a negative one.
        let positive = try #require(GomoryCuts.gamma(continuous: 0.6, f0: 0.25))
        let negative = try #require(GomoryCuts.gamma(continuous: -0.6, f0: 0.25))
        #expect(abs(positive - 2.4) <= 1e-12 && abs(negative - 0.8) <= 1e-12)
        // Exactly, on dyadic numbers.
        #expect(GomoryCuts.gamma(continuous: 0.75, f0: 0.25) == 3 && GomoryCuts.gamma(continuous: -0.75, f0: 0.25) == 1)
        #expect(GomoryCuts.gamma(continuous: 0.375, f0: 0.75) == 0.5 && GomoryCuts.gamma(continuous: -0.375, f0: 0.75) == 1.5)
        #expect(GomoryCuts.gamma(continuous: 3, f0: 0.5) == 6 && GomoryCuts.gamma(continuous: -3, f0: 0.5) == 6)
        // No fraction is taken. An integer coefficient is a coefficient like any other, where
        // the integer formula has 0; and γ goes above 1, where the integer formula stops.
        #expect(GomoryCuts.gamma(continuous: 2, f0: 0.25) == 8 && GomoryCuts.gamma(integer: 2, f0: 0.25) == 0)
        #expect(GomoryCuts.gamma(continuous: -2, f0: 0.75) == 8 && GomoryCuts.gamma(integer: -2, f0: 0.75) == 0)
        #expect(GomoryCuts.gamma(continuous: 1.25, f0: 0.5) == 2.5 && GomoryCuts.gamma(integer: 1.25, f0: 0.5) == 0.5)

        // A zero of either sign gives +0, whatever f₀: −0.0 is on the side of `a′ ≥ 0`, and
        // −0.0 / f₀ is −0.0.
        for f0 in [0.01, 0.25, 0.5, 0.75, 0.99] {
            for zero: Double in [0, -0.0] {
                let gamma = try #require(GomoryCuts.gamma(continuous: zero, f0: f0), "f₀ = \(f0)")
                #expect(gamma == 0 && gamma.sign == .plus, "a zero with the sign \(zero.sign), f₀ = \(f0)")
            }
        }
        // Nothing else comes out as zero: the divisor is at most 1, so γ is at least the
        // magnitude. Below the normal range the quotient is a multiple of 2⁻¹⁰⁷⁴, up to half
        // of that off: 2⁻¹⁰⁷⁴ / 0.67 is 1.49·2⁻¹⁰⁷⁴ and comes back as 2⁻¹⁰⁷⁴.
        let tiny = Double.leastNonzeroMagnitude
        #expect(GomoryCuts.gamma(continuous: tiny, f0: 0.5) == 2 * tiny && GomoryCuts.gamma(continuous: -tiny, f0: 0.75) == 4 * tiny)
        #expect(GomoryCuts.gamma(continuous: tiny, f0: 0.99) == tiny && GomoryCuts.gamma(continuous: -tiny, f0: 0.01) == tiny)
        #expect(GomoryCuts.gamma(continuous: tiny, f0: 0.67) == tiny)
        #expect(GomoryCuts.gamma(continuous: -1e-17, f0: 0.5) == 2e-17 && GomoryCuts.gamma(continuous: 1e-300, f0: 0.5) == 2e-300)

        // Over the range of f₀, on numbers that are not dyadic: γ times the divisor of its
        // side gives the coefficient back, within 4 roundings of its size; and γ is at least
        // the magnitude.
        let u = Double.ulpOfOne / 2
        for f0 in stride(from: 0.01, through: 0.99, by: 0.07) {
            for a in stride(from: -2.95, through: 2.95, by: 0.0625 + 0.001) {
                let gamma = try #require(GomoryCuts.gamma(continuous: a, f0: f0))
                let back = a >= 0 ? gamma * f0 : -(gamma * (1 - f0))
                #expect(abs(back - a) <= 4 * u * abs(a), "\(a), f₀ = \(f0)")
                #expect(gamma >= abs(a), "\(a), f₀ = \(f0)")
            }
        }
        // The formula for an integer t_j is the stronger of the two: in exact arithmetic never
        // above this one, which is why this one is always safe. On dyadic numbers, where
        // both are exact, it is so in doubles too.
        for f0 in [0.125, 0.25, 0.5, 0.75, 0.875] {
            for f in [0.0, 0.0625, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 0.9375] {
                for k in -3...3 {
                    let a = Double(k) + f
                    let continuous = try #require(GomoryCuts.gamma(continuous: a, f0: f0))
                    let integer = try #require(GomoryCuts.gamma(integer: a, f0: f0))
                    #expect(integer <= continuous, "\(a), f₀ = \(f0)")
                }
            }
        }
        // Not in doubles in general, and nothing may rely on it. The double after −0.25 has
        // the fraction 0.75 + 2⁻⁵⁵, which rounds onto f₀ = 0.75: the integer formula gives 1,
        // and this one (0.25 − 2⁻⁵⁵) / 0.25 = 1 − 2⁻⁵³.
        let flip = -(0.25).nextDown
        #expect(GomoryCuts.gamma(integer: flip, f0: 0.75) == 1 && GomoryCuts.gamma(continuous: flip, f0: 0.75) == (1.0).nextDown)

        // A quotient that overflows is no coefficient: `nil`, not ∞. One that fits is given.
        let greatest = Double.greatestFiniteMagnitude
        #expect(1e308 / 0.01 == .infinity)
        #expect(GomoryCuts.gamma(continuous: 1e308, f0: 0.01) == nil && GomoryCuts.gamma(continuous: -1e308, f0: 0.99) == nil)
        #expect(GomoryCuts.gamma(continuous: greatest, f0: 0.5) == nil && GomoryCuts.gamma(continuous: -greatest, f0: 0.5) == nil)
        #expect(GomoryCuts.gamma(continuous: greatest / 2, f0: 0.5) == greatest)
        #expect(GomoryCuts.gamma(continuous: 1e308, f0: 0.99) != nil && GomoryCuts.gamma(continuous: -1e308, f0: 0.01) != nil)
        // No γ from a fraction that is not strictly between 0 and 1, on either side and at
        // zero, or from a coefficient that is not finite.
        for f0: Double in [0, -0.0, 1, -0.25, 1.5, .nan, .infinity, -.infinity] {
            for a in [0.6, -0.6, 0] { #expect(GomoryCuts.gamma(continuous: a, f0: f0) == nil, "\(a), f₀ = \(f0)") }
        }
        for a in [Double.nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gamma(continuous: a, f0: 0.5) == nil, "\(a)")
        }
        // The ends of the range `gomoryFraction` hands out are inside.
        #expect(GomoryCuts.gamma(continuous: 0.5, f0: 0.01 - 1e-9) != nil && GomoryCuts.gamma(continuous: -0.5, f0: 0.99 + 1e-9) != nil)
    }

    // MARK: The cut of a row (CUT-05.6)

    /// The two-row example of Conforti, Cornuéjols and Zambelli, Integer Programming (2014),
    /// §1.2: max 5.5x₀ + 2.1x₁ with −x₀ + x₁ ≤ 2 and 8x₀ + 2x₁ ≤ 17, both columns integer and
    /// ≥ 0 (and ≤ 10 here, a bound no feasible point reaches). At the LP optimum (1.3, 3.3)
    /// both columns are basic and both rows at their upper bounds, and with t₀ and t₁ the
    /// slacks of the rows the tableau is `x₀ − 0.2·t₀ + 0.1·t₁ = 1.3` and
    /// `x₁ + 0.8·t₀ + 0.1·t₁ = 3.3`. Other right-hand sides `ru` move the point with them.
    private func textbookExample(ru: [Double] = [2, 17]) -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let lp = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: ru, xu: [10, 10],
            integer: [0, 1], sense: .maximize)
        let basis = Basis(status: [.basic, .basic, .atUpper, .atUpper], basic: [0, 1])
        return (lp, basis, [-0.2 * ru[0] + 0.1 * ru[1], 0.8 * ru[0] + 0.1 * ru[1]])
    }

    /// Whether the terms of a cut are these, to the last digit.
    private func sameTerms(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool)], _ expected: [(column: Int32, gamma: Double, atUpper: Bool)]
    ) -> Bool {
        terms.count == expected.count
            && zip(terms, expected).allSatisfy { $0.column == $1.column && $0.gamma == $1.gamma && $0.atUpper == $1.atUpper }
    }

    @Test func theTextbookExampleGivesThePublishedCut() throws {
        let (lp, basis, x) = textbookExample()
        #expect(abs(x[0] - 1.3) <= 1e-12 && abs(x[1] - 3.3) <= 1e-12)
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        // Both rows have the fraction 0.3. The slacks are integers (integer rows of integer
        // columns, at integer bounds), so both take the formula for an integer t, and both
        // rows give the same cut. On t₀ the coefficients −0.2 and 0.8 have the fraction 0.8,
        // above f₀: (1 − 0.8) / (1 − 0.3) = 2/7. On t₁ the fraction 0.1 is below f₀:
        // 0.1 / 0.3 = 1/3. The cut is (2/7)·t₀ + (1/3)·t₁ ≥ 1; with t₀ = 2 + x₀ − x₁ and
        // t₁ = 17 − 8x₀ − 2x₁ that is 5x₀ + 2x₁ ≤ 11.
        for j in 0..<2 {
            let row = try #require(tableau.row(ofBasicColumn: j))
            let cut = try #require(GomoryCuts.gomoryRow(row, lp: lp, basis: basis))
            #expect(abs(cut.fraction - 0.3) <= 1e-12, "the row of x\(j)")
            #expect(cut.valueError >= 0 && cut.valueError <= 1e-12, "the row of x\(j)")
            try #require(cut.terms.count == 2)
            let (onT0, onT1) = (cut.terms[0], cut.terms[1])
            #expect(onT0.column == 2 && onT0.atUpper && abs(onT0.gamma - 2.0 / 7) <= 1e-9, "the row of x\(j)")
            #expect(onT1.column == 3 && onT1.atUpper && abs(onT1.gamma - 1.0 / 3) <= 1e-9, "the row of x\(j)")
            // It holds at every integer point of the example, with nothing to spare at (1, 3),
            // and the LP optimum, where both slacks are 0, has the left side 0.
            var points = 0
            for x0 in 0...10 {
                for x1 in 0...10 {
                    let (t0, t1) = (2 - Double(x1 - x0), 17 - Double(8 * x0 + 2 * x1))
                    guard t0 >= 0, t1 >= 0 else { continue }
                    points += 1
                    let left = onT0.gamma * t0 + onT1.gamma * t1
                    #expect(left >= 1 - 1e-12, "(\(x0), \(x1)) in the row of x\(j)")
                    if (x0, x1) == (1, 3) { #expect(left <= 1 + 1e-12) }
                }
            }
            #expect(points == 8)
        }
        // The flags are the caller's to hand in. With every column flagged continuous the
        // slack t₀ takes the other formula: in the row of x₁, 0.8 / 0.3 = 8/3 (a weaker cut;
        // in the row of x₀ its entry is negative and both formulas give 2/7).
        let rowOfX1 = try #require(tableau.row(ofBasicColumn: 1))
        let unflagged = try #require(
            GomoryCuts.gomoryRow(rowOfX1, lp: lp, basis: basis, integer: [false, false, false, false]))
        try #require(unflagged.terms.count == 2)
        #expect(abs(unflagged.terms[0].gamma - 8.0 / 3) <= 1e-9 && abs(unflagged.terms[1].gamma - 1.0 / 3) <= 1e-9)

        // A free nonbasic column with an entry in the row: no cut. The example with a third
        // column, free, in row 0.
        let free = denseMIP(
            c: [5.5, 2.1, 0], rows: [[-1, 1, 1], [8, 2, 0]], rl: [-.infinity, -.infinity], ru: [2, 17],
            xl: [0, 0, -.infinity], xu: [10, 10, .infinity], integer: [0, 1], sense: .maximize)
        let freeBasis = Basis(status: [.basic, .basic, .free, .atUpper, .atUpper], basic: [0, 1])
        let freeTableau = try Tableau(lp: free, basis: freeBasis, x: x + [0])
        for j in 0..<2 {
            let row = try #require(freeTableau.row(ofBasicColumn: j))
            #expect(row.structural.count == 1 && row.structural[0].column == 2 && row.structural[0].entry != 0)
            #expect(GomoryCuts.gomoryRow(row, lp: free, basis: freeBasis) == nil, "the row of x\(j)")
        }
        // A fraction outside the range: no cut. With the second row ≤ 24 the point is (2, 4),
        // to the rounding of its sums; with ≤ 17.05 the fractions are 0.305, and there is one.
        let (integral, integralBasis, corner) = textbookExample(ru: [2, 24])
        #expect(abs(corner[0] - 2) <= 1e-12 && abs(corner[1] - 4) <= 1e-12)
        let integralTableau = try Tableau(lp: integral, basis: integralBasis, x: corner)
        let (near, nearBasis, nearPoint) = textbookExample(ru: [2, 17.05])
        let nearTableau = try Tableau(lp: near, basis: nearBasis, x: nearPoint)
        for j in 0..<2 {
            let row = try #require(integralTableau.row(ofBasicColumn: j))
            #expect(GomoryCuts.gomoryRow(row, lp: integral, basis: integralBasis) == nil, "the row of x\(j)")
            let nearRow = try #require(nearTableau.row(ofBasicColumn: j))
            let nearCut = try #require(GomoryCuts.gomoryRow(nearRow, lp: near, basis: nearBasis))
            #expect(abs(nearCut.fraction - 0.305) <= 1e-12, "the row of x\(j)")
        }

        // The fraction is that of the right-hand side, not of the point. The one-row model of
        // `theRightHandSideComesFromTheBounds`: x₀ integer in [0, 10] basic, the row
        // 0.01·x₀ ≥ 0.005 at lower, so that x₀ − 100·s₀ = 0 and x̄ = 0.5, f₀ = 0.5; the engine's
        // point is at 0.49999. The cut is 200·t ≥ 1 with t = 0.01·x₀ − 0.005, which holds at
        // x₀ = 1, a feasible point, with nothing to spare.
        let one = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let oneBasis = Basis(status: [.basic, .atLower], basic: [0])
        let oneRow = try #require(Tableau(lp: one, basis: oneBasis, x: [0.49999]).row(ofBasicColumn: 0))
        #expect(oneRow.value == 0.49999)
        let oneCut = try #require(GomoryCuts.gomoryRow(oneRow, lp: one, basis: oneBasis))
        #expect(abs(oneCut.fraction - 0.5) <= 1e-12 && oneCut.valueError <= 1e-12)
        try #require(oneCut.terms.count == 1 && oneCut.terms[0].column == 1 && !oneCut.terms[0].atUpper)
        #expect(abs(oneCut.terms[0].gamma - 200) <= 1e-9)
        let t = 0.01 * 1 - 0.005
        #expect(oneCut.terms[0].gamma * t >= 1 - 1e-12)
        // With the fraction of the point, 0.49999, the coefficient would be 100 / 0.50001 and
        // the cut violated at x₀ = 1 by 2e-5.
        let fromThePoint = try #require(GomoryCuts.gamma(continuous: -100, f0: 0.49999))
        #expect(fromThePoint * t < 1 - 1e-5)
    }

    @Test func theRaisedCoefficientCoversTheEntrysRounding() throws {
        // `shiftModel` with x₁ (integer) at a lower bound of 0 and x₂ (continuous) at an upper
        // bound of 0: an entry on either moves no right-hand side. That is set by the
        // logical of row 0 alone, at its bound 2: an entry of −1.125 gives x̄ = 2.25.
        let (lp, basis) = shiftModel(xl: [0, 0, -2, 0, 2.5, 0], xu: [10, 6, 0, 3, 2.5, 10])
        // Entries on a grid of 1/64 over [−3, 3], so that every integer and every fraction
        // equal to f₀ is met and crossed, and errors from 2⁻³⁰ to a half. All of it is exact
        // in doubles where the bound is met with equality (a division by 0.25 or 0.5), so
        // the comparison needs no allowance; where a division by 0.75 rounds, the raise is
        // three times what the formula can move by.
        for (onLogical, f0) in [(-1.125, 0.25), (-1.25, 0.5), (-1.375, 0.75)] {
            for step in -192...192 {
                let a = Double(step) / 64
                for error in [0x1p-30, 0x1p-10, 0x1p-6, 0.5] {
                    let row: GomoryCuts.TableauRow = ([(1, a, error), (2, a, error)], [(0, onLogical)], 99, 0)
                    let cut = try #require(GomoryCuts.gomoryRow(row, lp: lp, basis: basis))
                    try #require(cut.fraction == f0 && cut.terms.count == 3)
                    // x₁ at lower has a′ = a and the integer formula; x₂ at upper has a′ = −a
                    // and the continuous one.
                    let (onInteger, onContinuous) = (cut.terms[0], cut.terms[1])
                    try #require(onInteger.column == 1 && !onInteger.atUpper && onContinuous.column == 2 && onContinuous.atUpper)
                    for moved in [a - error, a + error] {
                        let integer = try #require(GomoryCuts.gamma(integer: moved, f0: f0))
                        let continuous = try #require(GomoryCuts.gamma(continuous: -moved, f0: f0))
                        #expect(integer <= onInteger.gamma, "an entry of \(a) moved to \(moved), f₀ = \(f0)")
                        #expect(continuous <= onContinuous.gamma, "an entry of \(a) moved to \(moved), f₀ = \(f0)")
                    }
                }
            }
        }

        // The raise and the step, to the last digit, at f₀ = 0.25, where min(f₀, 1 − f₀) is f₀.
        func terms(_ structural: [(column: Int32, entry: Double, error: Double)]) throws -> [(column: Int32, gamma: Double, atUpper: Bool)] {
            let row: GomoryCuts.TableauRow = (structural, [(0, -1.125)], 99, 0)
            return try #require(GomoryCuts.gomoryRow(row, lp: lp, basis: basis)).terms
        }
        // The logical of row 0 is continuous, at lower: 1.125 / 0.75 = 1.5, and one step.
        let onLogical: (column: Int32, gamma: Double, atUpper: Bool) = (6, (1.5).nextUp, false)
        // No error: the step alone. x₂ with a′ = 0.5 has γ = 2; x₁ with 0.125 has γ = 0.5.
        #expect(sameTerms(try terms([(2, -0.5, 0)]), [(2, (2.0).nextUp, true), onLogical]))
        #expect(sameTerms(try terms([(1, 0.125, 0)]), [(1, (0.5).nextUp, false), onLogical]))
        // An error of 2⁻²⁰: 2⁻²⁰ / 0.25 = 2⁻¹⁸ more, and the step.
        #expect(sameTerms(try terms([(2, -0.5, 0x1p-20)]), [(2, (2 + 0x1p-18).nextUp, true), onLogical]))
        #expect(sameTerms(try terms([(1, 0.125, 0x1p-20)]), [(1, (0.5 + 0x1p-18).nextUp, false), onLogical]))
        // A raise too small to show: at γ = 1 (x₁ with 0.25, the fraction f₀) a raise of 2⁻⁵⁸
        // rounds away, and the step is what keeps the coefficient above 1 + 2⁻⁵⁸.
        #expect(1 + 0x1p-58 == 1)
        #expect(sameTerms(try terms([(1, 0.25, 0x1p-60)]), [(1, (1.0).nextUp, false), onLogical]))
        // An entry of 0 with an error is a term: its coefficient may be anything within it.
        #expect(sameTerms(try terms([(2, 0, 0x1p-20)]), [(2, (0x1p-18).nextUp, true), onLogical]))
        // At f₀ = 0.75 the raise is by 1 − f₀: 2⁻²⁰ / 0.25 again, not 2⁻²⁰ / 0.75.
        let high: GomoryCuts.TableauRow = ([(2, 0.5, 0x1p-20)], [(0, -1.375)], 99, 0)
        let highCut = try #require(GomoryCuts.gomoryRow(high, lp: lp, basis: basis))
        // x₂ at upper has a′ = −0.5: 0.5 / (1 − 0.75) = 2.
        #expect(highCut.fraction == 0.75 && highCut.terms.count == 2)
        #expect(highCut.terms.first?.gamma == (2 + 0x1p-18).nextUp)
    }

    @Test func theCutOfARowCarriesItsFractionAndItsError() throws {
        // The model of `theRaisedCoefficientCoversTheEntrysRounding`: x₁ integer at a lower
        // bound of 0, x₂ continuous at an upper bound of 0, x₃ integer at its upper bound 3,
        // x₄ fixed at 2.5, and the logical of row 0, continuous, at its lower bound 2.
        let (lp, basis) = shiftModel(xl: [0, 0, -2, 0, 2.5, 0], xu: [10, 6, 0, 3, 2.5, 10])
        func cut(
            _ structural: [(column: Int32, entry: Double, error: Double)] = [], onLogical: Double? = -1.125,
            rowError: Double = 0
        ) -> (terms: [(column: Int32, gamma: Double, atUpper: Bool)], fraction: Double, valueError: Double)? {
            var logical: [(row: Int32, entry: Double)] = []
            if let onLogical { logical.append((0, onLogical)) }
            return GomoryCuts.gomoryRow((structural, logical, 99, rowError), lp: lp, basis: basis)
        }
        // x̄ = 2.25: the fraction, and the error of the shifted row as it is, one product.
        let plain = try #require(cut())
        let onLogical: (column: Int32, gamma: Double, atUpper: Bool) = (6, (1.5).nextUp, false)
        #expect(plain.fraction == 0.25 && sameTerms(plain.terms, [onLogical]))
        #expect(plain.valueError == valueError(terms: 1, magnitude: 2.25, entries: 0))

        // The fraction of a right-hand side in (−0.5, 0) is rounded, by up to 2⁻⁵⁴, and that
        // is added, upward. x̄ = −0.25: the shifted row has ulp·0.25 = 2⁻⁵⁴ and a step, and
        // with 2⁻⁵⁴ more the sum is 2⁻⁵³ and a part that only upward is kept.
        let rounded = try #require(cut(onLogical: 0.125))
        #expect(rounded.fraction == 0.75)
        #expect(valueError(terms: 1, magnitude: 0.25, entries: 0) == (0x1p-54).nextUp)
        #expect((0x1p-54).nextUp + 0x1p-54 == 0x1p-53 && rounded.valueError == (0x1p-53).nextUp)
        // The bound is reached: the double above −0.5 has the fraction 0.5 + 2⁻⁵⁴, which is
        // 0.5 in doubles.
        let reached = try #require(cut(onLogical: (0.25).nextDown))
        #expect(reached.fraction == 0.5)
        #expect(reached.valueError == Tableau.sumUpward(valueError(terms: 1, magnitude: (0.5).nextDown, entries: 0), 0x1p-54))
        // Not at −0.5, nor below, nor above 0: there the fraction is exact.
        for (entry, value, f0) in [(0.25, -0.5, 0.5), (0.375, -0.75, 0.25), (1.125, -2.25, 0.75), (-0.125, 0.25, 0.25)] {
            let exact = try #require(cut(onLogical: entry))
            #expect(exact.fraction == f0, "x̄ = \(value)")
            #expect(exact.valueError == valueError(terms: 1, magnitude: abs(value), entries: 0), "x̄ = \(value)")
        }

        // An error relaxes the cut and does not cost the row, up to min(f₀, 1 − f₀), where
        // nothing would be left of the cut. At f₀ = 0.5 a row error of 0.4 is carried; at
        // f₀ = 0.25 it leaves no cut.
        let wide = try #require(cut(onLogical: 0.25, rowError: 0.4))
        #expect(wide.fraction == 0.5 && wide.valueError >= 0.4 && wide.valueError < 0.4 + 1e-12)
        #expect(cut(rowError: 0.4) == nil)
        // The end, to the last digit: a row error that brings the error to 0.25 exactly,
        // and the double below it.
        let own = plain.valueError
        var last = 0.25 - own
        if Tableau.sumUpward(own, last) > 0.25 { last = last.nextDown }
        try #require(Tableau.sumUpward(own, last) == 0.25 && Tableau.sumUpward(own, last.nextDown) < 0.25)
        #expect(cut(rowError: last) == nil)
        let below = try #require(cut(rowError: last.nextDown))
        #expect(below.valueError == Tableau.sumUpward(own, last.nextDown) && below.valueError < 0.25)
        // With the rounding of the fraction counted: at x̄ = −0.25, f₀ = 0.75 and the end
        // is 0.25 again.
        let ownRounded = valueError(terms: 1, magnitude: 0.25, entries: 0)
        var lastRounded = 0.25 - ownRounded - 0x1p-54
        while Tableau.sumUpward(Tableau.sumUpward(ownRounded, lastRounded), 0x1p-54) > 0.25 { lastRounded = lastRounded.nextDown }
        try #require(Tableau.sumUpward(Tableau.sumUpward(ownRounded, lastRounded), 0x1p-54) == 0.25)
        try #require(Tableau.sumUpward(ownRounded, lastRounded) < 0.25)
        #expect(cut(onLogical: 0.125, rowError: lastRounded) == nil)
        #expect(cut(onLogical: 0.125, rowError: lastRounded.nextDown) != nil)

        // An integer coefficient with no error on an integer t is `0·t`: no term. On x₁ at
        // lower and on x₃ at upper (whose bound, 3, moves x̄ by an integer: −3.75 has the
        // fraction 0.25 too).
        let onX1 = try #require(cut([(1, 2, 0)]))
        #expect(sameTerms(onX1.terms, [onLogical]))
        let onX3 = try #require(cut([(3, 2, 0)]))
        #expect(onX3.fraction == 0.25 && sameTerms(onX3.terms, [onLogical]))
        // With an error it is one, of the raise alone: 2⁻³⁰ / 0.25.
        let withError = try #require(cut([(1, 2, 0x1p-30)]))
        #expect(sameTerms(withError.terms, [(1, (0x1p-28).nextUp, false), onLogical]))
        // And on a continuous column an integer is a coefficient like any other: x₂ at
        // upper has a′ = −2 and γ = 2 / 0.75.
        let onX2 = try #require(cut([(2, 2, 0)]))
        #expect(sameTerms(onX2.terms, [(2, (2 / 0.75).nextUp, true), onLogical]))
        // No term at all is no cut. x₄, fixed at 2.5, with an entry of −0.5 makes x̄ = 1.25
        // without being an entry of the shifted row.
        #expect(cut([(4, -0.5, 0)], onLogical: nil) == nil)
        #expect(cut([(1, 2, 0), (3, -1, 0), (4, -0.5, 0)], onLogical: nil) == nil)
        let oneTerm = try #require(cut([(1, 2, 0x1p-30), (4, -0.5, 0)], onLogical: nil))
        #expect(oneTerm.fraction == 0.25 && sameTerms(oneTerm.terms, [(1, (0x1p-28).nextUp, false)]))

        // A term that cannot be given is never left out: the row gives no cut. At f₀ = 0.75
        // (x̄ = 2.75) a negative a′ is divided by 0.25.
        let greatest = Double.greatestFiniteMagnitude
        #expect(cut([(2, 1e307, 0)], onLogical: -1.375)?.terms.count == 2)
        // The quotient overflows: 1e308 / 0.25.
        #expect(cut([(2, 1e308, 0)], onLogical: -1.375) == nil)
        // The quotient is the largest double, and the step is past it.
        #expect(GomoryCuts.gamma(continuous: -greatest / 4, f0: 0.75) == greatest)
        #expect(cut([(2, greatest / 4, 0)], onLogical: -1.375) == nil)
        // The raise overflows: an error of 1e308 over 0.25.
        #expect(cut([(2, 1, 1e308)], onLogical: -1.375) == nil)
    }
}
