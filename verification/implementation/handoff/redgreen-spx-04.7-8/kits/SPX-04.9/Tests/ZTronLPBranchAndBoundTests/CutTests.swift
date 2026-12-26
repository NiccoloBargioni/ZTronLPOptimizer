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
        let small = 0x1p-50                             // below the floor, 2e-6 of the largest coefficient, 1

        // a > 0: the term is largest at the upper bound. With x₁ at that bound dropping costs
        // nothing of the violation and raising would cost (floor − a)·12: the term is dropped.
        // x₀ + 2⁻⁵⁰·x₁ ≥ 10 with x₁ ≤ 8 gives x₀ ≥ 10 − 2⁻⁴⁷, which is a double: `lower` falls
        // by exactly a·xu.
        let positive = Cut(columns: [0, 1], coefficients: [1, small], atLeast: 10, family: .knapsackCover)
        let fromUpper = try #require(positive.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2]))
        #expect(fromUpper.columns == [0])
        #expect(fromUpper.coefficients == [1])
        #expect(fromUpper.lower == 10 - 0x1p-47)
        #expect(positive.lower - fromUpper.lower == small * 8)
        // Away from the bound too, as long as dropping is the cheaper: at x₁ = 0 it costs
        // 2⁻⁵⁰·8 and raising (floor − a)·4.
        #expect(positive.clean(against: lp, minEfficacy: noLimit, at: [0, 0, 2])?.lower == 10 - 0x1p-47)

        // a < 0: the term is largest at the lower bound. −2⁻⁵⁰·x₁ ≤ 2⁻⁵⁰·4: with x₁ at −4 the
        // term is dropped and `lower` falls by a·xl.
        let negative = Cut(columns: [0, 1], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
        let fromLower = try #require(negative.clean(against: lp, minEfficacy: noLimit, at: [0, -4, 2]))
        #expect(fromLower.columns == [0])
        #expect(fromLower.lower == 10 - 0x1p-48)
        #expect(negative.lower - fromLower.lower == -small * -4)

        // A fall by a negative amount: with x₂ ≥ 2 the term −2⁻⁵⁰·x₂ is at most −2⁻⁴⁹, and the
        // cut without it has the larger right-hand side 10 + 2⁻⁴⁹, still implied.
        let rising = Cut(columns: [0, 2], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
        let risen = try #require(rising.clean(against: lp, minEfficacy: noLimit, at: [0, 0, 2]))
        #expect(risen.lower == 10 + 0x1p-49)
        #expect(rising.lower - risen.lower == -small * 2)

        // Several small terms, the largest coefficient negative and not the first: each term
        // goes to its own bound, the others stay as they are. The floor is 8e-6 here.
        let several = Cut(columns: [2, 1, 0], coefficients: [small, small, -4], atLeast: 10, family: .knapsackCover)
        let cleaned = try #require(several.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 4]))
        #expect(cleaned.columns == [0])
        #expect(cleaned.coefficients == [-4])
        #expect(cleaned.family == .knapsackCover)
        #expect(cleaned.lower == 10 - 0x1.8p-47)        // 2⁻⁵⁰·8 for x₁ and 2⁻⁵⁰·4 for x₂

        // The limit is strict and relative to the largest magnitude: a coefficient at the
        // floor stays as it is, and is asked for no bound; the double below the floor goes.
        let floor = Cut.floorRatio
        let free = box(xl: [0, -.infinity], xu: [1, .infinity])
        let atLimit = Cut(columns: [0, 1], coefficients: [-1, floor], atLeast: 10, family: .knapsackCover)
        #expect(atLimit.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2])?.coefficients == [-1, floor])
        #expect(atLimit.clean(against: free, minEfficacy: noLimit, at: [0, 0])?.coefficients == [-1, floor])
        let below = Cut(columns: [0, 1], coefficients: [-1, floor.nextDown], atLeast: 10, family: .knapsackCover)
        #expect(below.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2])?.columns == [0])
        #expect(below.clean(against: free, minEfficacy: noLimit, at: [0, 0]) == nil)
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

    @Test func aSmallTermOnAFreeColumnRejectsTheCut() throws {
        let inf = Double.infinity
        let lp = box(xl: [0, 0, -inf, -inf], xu: [1, inf, 4, inf])
        let point: [Double] = [0, 3, 1, 0]
        let small = 0x1p-50
        let floor = Cut.floorRatio                      // the largest coefficient is 1
        func cleaned(_ column: Int32, _ coefficient: Double) -> Cut? {
            Cut(columns: [0, column], coefficients: [1, coefficient], atLeast: 10, family: .knapsackCover)
                .clean(against: lp, minEfficacy: noLimit, at: point)
        }
        // Only a column without any bound rejects the cut.
        #expect(cleaned(3, small) == nil)               // x₃ is free
        #expect(cleaned(3, -small) == nil)
        // A column with one bound takes the way that bound allows: a > 0 is dropped at the
        // upper bound or raised about the lower, a < 0 the other way round.
        let raised = try #require(cleaned(1, small))    // x₁ in [0, ∞): no upper bound to drop at
        #expect(raised.columns == [0, 1] && raised.coefficients == [1, floor] && raised.lower == 10)
        #expect(cleaned(1, -small)?.columns == [0])     // dropped at its lower bound, 0
        #expect(cleaned(1, -small)?.lower == 10)
        #expect(cleaned(2, small)?.columns == [0])      // x₂ in (−∞, 4]: dropped at its upper bound
        #expect(cleaned(2, small)?.lower == 10 - 0x1p-48)
        let lowered = try #require(cleaned(2, -small))  // no lower bound to drop at: raised about 4
        #expect(lowered.columns == [0, 2] && lowered.coefficients == [1, -floor])
        let moved = 10 - (floor - small) * 4
        #expect(lowered.lower <= moved && lowered.lower >= moved - 4 * moved.ulp)
        // A term that stays is not asked for a bound.
        let kept = Cut(columns: [1, 3], coefficients: [1, -2], atLeast: 10, family: .knapsackCover)
        #expect(kept.clean(against: lp, minEfficacy: noLimit, at: point)?.columns == [1, 3])
    }

    // MARK: Cleaning, part 1 since CUT-05.14: a small coefficient is dropped or raised

    @Test func aSmallCoefficientIsDroppedOrRaised() throws {
        let inf = Double.infinity
        // The floor of a cut whose largest coefficient is 1.
        let floor = Cut.floorRatio
        #expect(Cut.floorRatio == 2 / Cut.maxDynamism && Cut.floorRatio == GomoryCuts.termFloor)
        #expect(abs(floor - 2e-6) <= 1e-20)
        /// `x₀ + a·x₁ ≥ 1` with x₀ in [0, 10] and x₁ in [l, u].
        func cut(_ a: Double) -> Cut { Cut(columns: [0, 1], coefficients: [1, a], atLeast: 1, family: .knapsackCover) }
        /// That cut cleaned at (0, x₁).
        func cleaned(_ a: Double, in l: Double, _ u: Double, at x1: Double) -> Cut? {
            cut(a).clean(against: box(xl: [0, l], xu: [10, u]), minEfficacy: noLimit, at: [0, x1])
        }
        let small = 1e-9

        // Both bounds finite: the way that takes less of the violation at the point.
        // At x₁ = 0 a raise costs (floor − a)·0 and a drop a·10: the coefficient becomes the
        // floor, and `lower` stays, the bound it is raised about being 0.
        let raised = try #require(cleaned(small, in: 0, 10, at: 0))
        #expect(raised.columns == [0, 1] && raised.coefficients == [1, floor] && raised.lower == 1)
        // At x₁ = 10 a drop costs nothing: the term is dropped and `lower` falls by a·10. 1 −
        // 1e-8 is not a double: `lower` is that difference rounded once, or the double below.
        let dropped = try #require(cleaned(small, in: 0, 10, at: 10))
        #expect(dropped.columns == [0] && dropped.coefficients == [1])
        #expect(dropped.lower == Cut.loweredBound(1, dropping: small, at: 10))
        let rounded = (1.0).addingProduct(-small, 10)
        #expect(rounded == 1 - small * 10 && dropped.lower <= rounded && dropped.lower >= rounded.nextDown)
        // In between the cheaper decides: a drop costs a·(10 − x₁) and a raise (floor − a)·x₁,
        // which are equal at x₁ = 0.005.
        #expect(cleaned(small, in: 0, 10, at: 0.004)?.coefficients == [1, floor])
        #expect(cleaned(small, in: 0, 10, at: 0.006)?.coefficients == [1])
        // On a tie the term is dropped: with a at half the floor and x₁ in the middle, both
        // cost a·5.
        #expect(floor - floor / 2 == floor / 2)
        #expect(cleaned(floor / 2, in: 0, 10, at: 5)?.coefficients == [1])

        // One bound infinite: the way that is left, wherever the point is.
        // x₁ in [0, +∞) has no upper bound to drop at: raised, also where a drop would cost
        // less.
        for x1 in [0.0, 10, 1e6] {
            let onlyRaised = try #require(cleaned(small, in: 0, inf, at: x1))
            #expect(onlyRaised.coefficients == [1, floor] && onlyRaised.lower == 1, "at \(x1)")
        }
        // x₁ in (−∞, 10] has no lower bound to raise about: dropped.
        for x1 in [10.0, 0, -1e6] {
            let onlyDropped = try #require(cleaned(small, in: -inf, 10, at: x1))
            #expect(onlyDropped.coefficients == [1] && onlyDropped.lower == dropped.lower, "at \(x1)")
        }
        // x₁ in [−5, +∞): raised about −5, and `lower` moves by (floor − a)·(−5): it falls by
        // 5 × (2e-6 − 1e-9), to 1e-12 of the right-hand side.
        let about = try #require(cleaned(small, in: -5, inf, at: 0))
        #expect(about.coefficients == [1, floor])
        let fallen = 1 - 5 * (2e-6 - 1e-9)
        #expect(abs(about.lower - fallen) <= 1e-12 * fallen && about.lower < 1)
        // Neither bound: no cut.
        #expect(cleaned(small, in: -inf, inf, at: 0) == nil)

        // The mirror, x₀ − 1e-9·x₁ ≥ 1 with the bounds of x₁ mirrored: a negative coefficient
        // is dropped at the lower bound and raised to −floor about the upper.
        let mirroredRaised = try #require(cleaned(-small, in: -10, 0, at: 0))
        #expect(mirroredRaised.coefficients == [1, -floor] && mirroredRaised.lower == 1)
        let mirroredDropped = try #require(cleaned(-small, in: -10, 0, at: -10))
        #expect(mirroredDropped.coefficients == [1] && mirroredDropped.lower == dropped.lower)
        #expect(cleaned(-small, in: -10, 0, at: -0.004)?.coefficients == [1, -floor])
        #expect(cleaned(-small, in: -10, 0, at: -0.006)?.coefficients == [1])
        #expect(cleaned(-floor / 2, in: -10, 0, at: -5)?.coefficients == [1])
        for x1 in [0.0, -10, -1e6] {
            let onlyRaised = try #require(cleaned(-small, in: -inf, 0, at: x1))
            #expect(onlyRaised.coefficients == [1, -floor] && onlyRaised.lower == 1, "at \(x1)")
        }
        for x1 in [-10.0, 0, 1e6] {
            let onlyDropped = try #require(cleaned(-small, in: -10, inf, at: x1))
            #expect(onlyDropped.coefficients == [1] && onlyDropped.lower == dropped.lower, "at \(x1)")
        }
        let mirroredAbout = try #require(cleaned(-small, in: -inf, 5, at: 0))
        #expect(mirroredAbout.coefficients == [1, -floor] && mirroredAbout.lower == about.lower)
        #expect(cleaned(-small, in: -inf, inf, at: 0) == nil)

        // A cut with a coefficient of 1e-8 of the largest, which the first rule kept and then
        // rejected for its dynamism, is returned, by the whole of `clean` at the limit of the
        // options.
        let onceRejected = try #require(
            cut(1e-8).clean(against: box(xl: [0, 0], xu: [10, 10]), minEfficacy: minEfficacy, at: [0, 0]))
        #expect(onceRejected.coefficients == [1, floor] && onceRejected.lower == 1)
        #expect(cut(1e-8).clean(against: box(xl: [0, 0], xu: [10, 10]), minEfficacy: minEfficacy, at: [0, 10])?.columns == [0])

        // Each cleaned cut holds wherever the cut before cleaning holds: at the corners of
        // the box (±1e6 for a side without a bound), at the point, and on a grid between.
        let pairs: [(Double, Double)] = [(0, 10), (0, inf), (-inf, 10), (-5, inf), (-inf, 5), (-10, 0), (-10, inf), (-inf, 0)]
        var compared = 0
        for a in [small, -small, 1e-8, -1e-8, floor / 2, -floor / 2, floor.nextDown] {
            for (l, u) in pairs {
                let (low, high) = (l.isFinite ? l : -1e6, u.isFinite ? u : 1e6)
                for x1 in [low, high, low + 0.004 * (high - low), (low + high) / 2] {
                    let before = cut(a)
                    let after = try #require(cleaned(a, in: l, u, at: x1), "\(a) in [\(l), \(u)] at \(x1)")
                    let grid = (0...8).map { low + Double($0) / 8 * (high - low) } + [x1]
                    for x0 in [0.0, 0.5, 1, 2, 10] {
                        for other in grid where before.violation(at: [x0, other]) <= 0 {
                            compared += 1
                            #expect(after.violation(at: [x0, other]) <= 0, "\(a) in [\(l), \(u)] at \(x1): (\(x0), \(other))")
                        }
                    }
                }
            }
        }
        #expect(compared > 2000)
    }

    @Test func aRaisedCoefficientNeverRoundsTheRightHandSideUp() throws {
        // Where every number of it is a double, the right-hand side moves by exactly
        // (floor − a)·bound. With the largest coefficient 2²⁰ the floor is `floorRatio`·2²⁰,
        // about 2.1, and 16 + (floor − 2⁻⁸)·(−4) = 16 − 4·floor + 2⁻⁶ in three exact steps.
        let floor = Cut.floorRatio * 0x1p20
        let lp = box(xl: [0, -4], xu: [1, .infinity])
        let cut = Cut(columns: [0, 1], coefficients: [0x1p20, 0x1p-8], atLeast: 16, family: .knapsackCover)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0]))
        #expect(cleaned.coefficients == [0x1p20, floor])
        #expect(cleaned.lower == 16 - 4 * floor + 0x1p-6)
        // The mirror: −2⁻⁸ raised to −floor about the upper bound 4.
        let mirrored = Cut(columns: [0, 1], coefficients: [0x1p20, -0x1p-8], atLeast: 16, family: .knapsackCover)
        let above = box(xl: [0, -.infinity], xu: [1, 4])
        let cleanedMirror = try #require(mirrored.clean(against: above, minEfficacy: noLimit, at: [0, 0]))
        #expect(cleanedMirror.coefficients == [0x1p20, -floor] && cleanedMirror.lower == cleaned.lower)

        // 400 raises from a fixed sequence, the coefficient at half the floor, so that
        // floor − a is the double a: the result is never above lower + (floor − a)·bound, and
        // within a few steps of it. `result − lower` is exact here (the two are within a
        // factor of two), and the fused sum, rounded once, has the sign of the exact
        // difference.
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) * 0x1p-53            // in [0, 1)
        }
        let half = Cut.floorRatio / 2
        #expect(Cut.floorRatio - half == half)
        for _ in 0..<400 {
            let lower = (next() - 0.5) * 20
            let bound = (next() - 0.5) * 200
            let isPositive = next() < 0.5
            // The one bound a raise needs: the lower for a > 0, the upper for a < 0.
            let lp = isPositive ? box(xl: [0, bound], xu: [1, .infinity]) : box(xl: [0, -.infinity], xu: [1, bound])
            let a = isPositive ? half : -half
            let cut = Cut(columns: [0, 1], coefficients: [1, a], atLeast: lower, family: .knapsackCover)
            let cleaned = try #require(cut.clean(against: lp, minEfficacy: noLimit, at: [0, bound]))
            #expect(cleaned.coefficients == [1, 2 * a])
            // The coefficient moves by a, about `bound`: the right-hand side by a·bound.
            #expect((cleaned.lower - lower).addingProduct(-a, bound) <= 0, "\(lower) \(a) \(bound)")
            let nearest = lower.addingProduct(a, bound)
            #expect(cleaned.lower >= nearest - 4 * nearest.ulp, "\(lower) \(a) \(bound)")
        }
    }

    @Test func theCleaningWorksAgainstTheBoundsGiven() throws {
        let inf = Double.infinity
        let floor = Cut.floorRatio
        // x₀ + 1e-9·x₁ ≥ 1 in a problem with x₁ in [0, +∞).
        let lp = box(xl: [0, 0], xu: [10, inf])
        let cut = Cut(columns: [0, 1], coefficients: [1, 1e-9], atLeast: 1, family: .knapsackCover)
        // Without bounds given, the problem's: no upper bound, so the term is raised.
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 10])?.coefficients == [1, floor])
        // With an upper bound given, the term is dropped at it.
        let dropped = try #require(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 10], upper: [10, 10]))
        #expect(dropped.coefficients == [1] && dropped.lower == Cut.loweredBound(1, dropping: 1e-9, at: 10))
        // With a lower bound given, the term is raised about that one.
        let about = try #require(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, -5]))
        #expect(about.coefficients == [1, floor] && about.lower < 1 && abs(about.lower - (1 - 5 * (2e-6 - 1e-9))) <= 1e-12)
        // With the pair of a free column given, there is no cut, whatever the problem says.
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, -inf], upper: [10, inf]) == nil)
        // A bound that is a NaN is no bound.
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, .nan]) == nil)
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, .nan], upper: [10, 10])?.coefficients == [1])
        #expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], upper: [10, .nan])?.coefficients == [1, floor])
        // A column whose coefficient stays is asked for no bound, given or not.
        let kept = Cut(columns: [0, 1], coefficients: [1, 1], atLeast: 1, family: .knapsackCover)
        #expect(kept.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [.nan, -inf], upper: [.nan, inf])?.columns == [0, 1])
    }

    // MARK: Cleaning, part 2: rejections (CUT-03.5)

    /// `count` columns in [0, 1].
    private func unitBox(_ count: Int) -> CompiledLP {
        box(xl: [Double](repeating: 0, count: count), xu: [Double](repeating: 1, count: count))
    }

    /// The limit of the options, 1e-5.
    private let minEfficacy = Cuts.default.minEfficacy

    @Test func dynamismRejects() throws {
        // §6.7 has no cut whose largest coefficient is more than 1e6 times its smallest. Since
        // CUT-05.14 the small coefficients are cleaned first: on a column with a bound such a
        // cut is repaired and returned, and on a free column it is rejected.
        let inf = Double.infinity
        let lp = unitBox(3)
        let free = box(xl: [0, -inf, 0], xu: [1, inf, 1])
        let origin: [Double] = [0, 0, 0]
        // 1e6·x₀ + x₁ ≥ 1e6 at the origin: the ratio is 1e6 and the floor 2. x₁ free: rejected.
        let wide = Cut(columns: [0, 1], coefficients: [1e6, 1], atLeast: 1e6, family: .knapsackCover)
        #expect(wide.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
        let wider = Cut(columns: [0, 1], coefficients: [(1e6).nextUp, 1], atLeast: 1e6, family: .knapsackCover)
        #expect(wider.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
        // Magnitudes decide, and the position of the small one does not.
        let signed = Cut(columns: [0, 1, 2], coefficients: [-3, 2, 3.1e6], atLeast: 1e6, family: .gomory)
        #expect(signed.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
        // The same cuts with x₁ in [0, 1]: returned, the small coefficient raised to the floor
        // (at the origin a raise costs nothing).
        let repaired = try #require(wide.clean(against: lp, minEfficacy: minEfficacy, at: origin))
        #expect(repaired.columns == [0, 1] && repaired.coefficients == [1e6, Cut.floorRatio * 1e6])
        #expect(repaired.lower == 1e6)
        // −3·x₀ is dropped at its lower bound, where the point is, and 2·x₁ raised.
        let both = try #require(signed.clean(against: lp, minEfficacy: minEfficacy, at: origin))
        #expect(both.columns == [1, 2] && both.coefficients == [Cut.floorRatio * 3.1e6, 3.1e6])
        // A coefficient at the floor or above is no small one: 4e5 times the smallest is
        // returned as it is, on a free column too.
        let inside = Cut(columns: [0, 1], coefficients: [4e5, 1], atLeast: 4e5, family: .knapsackCover)
        let kept = try #require(inside.clean(against: free, minEfficacy: minEfficacy, at: origin))
        #expect(kept.columns == [0, 1] && kept.coefficients == [4e5, 1] && kept.lower == 4e5)

        // What comes back never spans more than 1 / floorRatio, a little more than 5e5: no
        // coefficient is left below the floor. (The test of the dynamism stays in `clean`
        // behind the cleaning, as a guard; no cut reaches it, down to the subnormal
        // magnitudes, where the floor rounds to a whole number of the smallest double.)
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) * 0x1p-53            // in [0, 1)
        }
        var returned = 0
        for scale in [1.0, 1e-300, 0x1p-1040, 0x1p-1060, 5e-324] {
            for _ in 0..<200 {
                // Three coefficients over fourteen orders of magnitude (2⁴⁷), each sign.
                let coefficients = (0..<3).map { _ in (next() < 0.5 ? -1.0 : 1.0) * scale * Double(sign: .plus, exponent: Int(47 * next()), significand: 1 + next()) }
                let cut = Cut(columns: [0, 1, 2], coefficients: coefficients, atLeast: 0, family: .knapsackCover)
                guard let cleaned = cut.clean(against: lp, minEfficacy: noLimit, at: [next(), next(), next()]) else { continue }
                returned += 1
                let magnitudes = cleaned.coefficients.map(abs)
                let (largest, smallest) = (try #require(magnitudes.max()), try #require(magnitudes.min()))
                #expect(largest / smallest <= Cut.maxDynamism, "\(coefficients)")
                #expect(smallest >= Cut.floorRatio * largest, "\(coefficients)")
            }
        }
        #expect(returned > 900)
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

        // The efficacy tested is the cleaned cut's. x₀ + 1e-13·x₁ ≥ 1 at (0.5, 1e6) has
        // efficacy 0.5, to 1e-6. With x₁ in [0, 1e13] the cheaper way is the drop, for
        // 1e-13·(1e13 − 1e6) of the violation (a raise costs 2e-6·1e6): it leaves x₀ ≥ (about)
        // 0, which the point satisfies.
        let wide = box(xl: [0, 0], xu: [1, 1e13])
        var weak = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .knapsackCover)
        weak.setEfficacy(at: [0.5, 1e6])
        #expect(abs(weak.efficacy - 0.5) <= 1e-6)
        #expect(weak.clean(against: wide, minEfficacy: minEfficacy, at: [0.5, 1e6]) == nil)
        // With x₁ at its upper bound in [0, 1] the drop costs nothing and the cut stays.
        #expect(weak.clean(against: lp, minEfficacy: minEfficacy, at: [0.5, 1])?.columns == [0])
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

        // After part 1: the relaxation applies to the right-hand side that the dropped term
        // left (with x₂ at its upper bound the drop costs nothing, and is taken).
        let dropped = try cleaned([3, 4, 0x1p-50], atLeast: 10, at: [1, 1, 8])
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
/// by the simplex with the presolve off: the basis is then a basis of the LP as given. The
/// simplex concludes as `conclusion` says: the default's way unless a test names the other.
func solvedLPs(
    _ count: Int, seed: UInt64, conclusion: Simplex.Conclusion = Simplex().conclusion
) async throws -> [SolvedLP] {
    var solved: [SolvedLP] = []
    for instance in InstanceGenerator.constructedSuite(count: count, seed: seed, minSize: (3, 4), maxSize: (8, 12)) {
        let analysis = try await Simplex(presolve: false, conclusion: conclusion).solve(instance.lp)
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
/// where integer columns are basic at fractional values (the Gomory tests need those). The
/// simplex concludes as `conclusion` says: the default's way unless a test names the other.
func solvedRelaxations(
    _ count: Int, seed: UInt64, conclusion: Simplex.Conclusion = Simplex().conclusion
) async throws -> [SolvedLP] {
    var solved: [SolvedLP] = []
    for k in 0..<count {
        let lp = InstanceGenerator.randomMILP(rows: 3 + k % 4, columns: 6 + k % 5, seed: seed &+ UInt64(k), upper: 3)
        let analysis = try await Simplex(presolve: false, conclusion: conclusion).solve(lp)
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
        // Its rows. That of the basic logical has the two nonbasic structural columns (and on
        // the basic ones what the sums give), the two nonbasic logicals and its own column.
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0]), tolerance: 1e-8, relative: true)
        let row = scaled.row(ofBasicColumn: 6)
        #expect(row.structural.map(\.column).filter { $0 >= 2 } == [2, 3] && row.logical.map(\.row) == [0, 1, 2])
        #expect(row.basicColumn == 6)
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

    /// Every row of the tableau against the dense reference, on every column of `[A −I]`: a
    /// nonbasic column has the reference's entry, the row's own column 1 and every other
    /// basic column 0, to the absolute `tolerance`, or relative to the entry (`matchesEntry`).
    /// ρ is the row of B⁻¹ with the multiplier of every other row whose logical is basic set
    /// to 0, as `row(ofBasicColumn:)` has it. Every structural entry is within its low part
    /// and its `error` of the dot product of that ρ with the column computed twice as
    /// precisely by other code (`compensatedDot`), to what that reference can be off by
    /// itself; and that product is 0 for a column that is left out. A logical entry is
    /// `−ρ_i` itself, and no basic logical has one but the row's own column.
    private func expectRowsMatchDense(
        _ solved: SolvedLP, tolerance: Double, relative: Bool = false, strategy: Simplex = Simplex()
    ) throws {
        let (m, n, a) = (solved.lp.m, solved.lp.n, solved.lp.a)
        let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x, strategy: strategy)
        let dense = denseTableau(lp: solved.lp, basis: solved.basis)
        for (r, basicColumn) in tableau.basic.enumerated() {
            let row = tableau.row(ofBasicColumn: Int(basicColumn))
            #expect(row.basicColumn == basicColumn)
            var rho = tableau.rho(position: r)
            for i in 0..<m where tableau.position[n + i] >= 0 && n + i != Int(basicColumn) { rho[i] = 0 }
            /// The products of ρ with column k, one pair per stored entry.
            func products(_ k: Int) -> [(Double, Double)] {
                a.range(ofColumn: k).map { (rho[Int(a.rowIndex[$0])], a.values[$0]) }
            }
            // The sparse result as a dense row over [A −I]; a column left out has the entry 0.
            var entries = [Double](repeating: 0, count: n + m)
            for (k, entry, low, error) in row.structural {
                #expect(k >= 0 && Int(k) < n)
                // Only an exact zero is left out: an entry of 0 that is handed out has a low
                // part or an error.
                #expect(error >= 0 && (entry != 0 || low != 0 || error > 0), "column \(k): \(entry), \(low), \(error)")
                // The reference is the Dot2 of Ogita, Rump and Oishi: within half an ulp of the
                // exact sum and (T·ulp)²·Σ |product| of it, T the number of products.
                let pairs = products(Int(k))
                let precise = compensatedDot(pairs)
                let count = Double(pairs.count) * Double.ulpOfOne
                let ofTheReference = precise.ulp + 2 * count * count * pairs.reduce(0) { $0 + abs($1.0 * $1.1) }
                #expect(
                    abs(entry - precise) <= abs(low) + error + ofTheReference,
                    "column \(k): \(entry) + \(low) ± \(error) and \(precise)")
                entries[Int(k)] = entry
            }
            // A structural column without an entry is an exact zero, by the same reference.
            for k in 0..<n where !row.structural.contains(where: { Int($0.column) == k }) {
                #expect(compensatedDot(products(k)) == 0, "column \(k)")
            }
            for (i, entry, low, error) in row.logical {
                #expect(i >= 0 && Int(i) < m && entry == -rho[Int(i)] && entry != 0 && low == 0 && error == 0, "row \(i)")
                #expect(tableau.position[n + Int(i)] < 0 || n + Int(i) == Int(basicColumn), "row \(i)")
                entries[n + Int(i)] = entry
            }
            let largest = (0..<(n + m)).filter { tableau.position[$0] == -1 }.map { abs(dense[r][$0]) }.max() ?? 0
            for c in 0..<(n + m) {
                let reference = tableau.position[c] == -1 ? dense[r][c] : (c == Int(basicColumn) ? 1 : 0)
                let close =
                    relative
                    ? matchesEntry(
                        entries[c], reference, rowScale: tableau.position[c] == -1 ? largest : max(largest, 1),
                        tolerance: tolerance)
                    : abs(entries[c] - reference) <= tolerance
                #expect(close, "row of column \(basicColumn), column \(c): \(entries[c]) and \(reference)")
            }
            // Ascending, each column at most once.
            #expect(zip(row.structural, row.structural.dropFirst()).allSatisfy { $0.column < $1.column })
            #expect(zip(row.logical, row.logical.dropFirst()).allSatisfy { $0.row < $1.row })
        }
    }

    @Test func tableauRowsMatchTheDenseComputation() async throws {
        var nonbasicLogicals = 0
        var nonbasicAtUpper = 0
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
            let value = tableau.row(ofBasicColumn: Int(basicColumn)).value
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
                let value = tableau.row(ofBasicColumn: Int(j)).value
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
        // The row of x₀ has every structural column, its own with the entry 1.
        let ofX0 = tableau.row(ofBasicColumn: 0)
        try #require(ofX0.structural.map(\.column) == [0, 1])
        #expect(abs(ofX0.structural[0].entry - 1) <= 1e-12 && abs(ofX0.structural[1].entry - 1.0 / 3) <= 1e-12)
        // The logical entry carries the row index 1, not the column index n + 1 = 3. The
        // logical of row 0 is basic and is not the row's column: it has no entry.
        #expect(ofX0.logical.map(\.row) == [1] && abs(ofX0.logical[0].entry + 1.0 / 3) <= 1e-12)
        // The row of the logical of row 0: its own column is a logical, with the row's 1. On
        // the basic x₀ the sum −1 + 3·fl(1/3) is 0 or rounding.
        let ofS0 = tableau.row(ofBasicColumn: 2)
        let onX1 = ofS0.structural.filter { $0.column == 1 }
        #expect(onX1.count == 1 && abs((onX1.first?.entry ?? 0) + 5.0 / 3) <= 1e-12)
        #expect(ofS0.structural.allSatisfy { $0.column == 1 || ($0.column == 0 && abs($0.entry) <= 1e-12) })
        try #require(ofS0.logical.map(\.row) == [0, 1])
        #expect(abs(ofS0.logical[0].entry - 1) <= 1e-12 && abs(ofS0.logical[1].entry + 1.0 / 3) <= 1e-12)

        // An entry that is exactly zero is left out: with the all-logical basis the row of
        // s₀ is −(row 0 of A), and x₁ has no entry in the row x₀ + 0·x₁. Of the logicals the
        // row's own is there, and the other, basic, is not.
        let sparse = denseMIP(c: [1, 1], rows: [[1, 0], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let slack = try Tableau(lp: sparse, basis: Basis.allLogical(for: sparse), x: [0, 0])
        let first = slack.row(ofBasicColumn: 2)
        #expect(first.structural.map(\.column) == [0] && first.structural[0].entry == -1)
        #expect(first.logical.map(\.row) == [0] && first.logical[0].entry == 1)

        // Values at a point: x = (0.5, 0.25) has the activities 1 and 1.75. The basic x₀ has
        // its coordinate, the basic logical of row 0 its row's activity.
        let at = try Tableau(lp: lp, basis: basis, x: [0.5, 0.25])
        #expect(at.row(ofBasicColumn: 0).value == 0.5)
        #expect(at.row(ofBasicColumn: 2).value == 1)
    }

    // MARK: Entries and their rounding bounds (§6.5 step 1)

    @Test func aStructuralEntryCarriesItsRoundingBound() throws {
        // B = [[1, 1], [0, 1]] (x₀ and x₁ basic), B⁻¹ = [[1, −1], [0, 1]]: every number is
        // dyadic and the solve is exact, so the three numbers of an entry can be written out.
        let ulp = Double.ulpOfOne
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1, 1, 1, 1, 1],
            rows: [[1, 1, 3, 1 + 5 * ulp, 1 + 4 * ulp, 2, 7, 3, 10], [0, 1, 4, 1, 1, 2, 0, 0x1p-54, 0.1]],
            rl: [0, 0], ru: [9, 9], integer: [])
        let status: [BasisStatus] = [.basic, .basic] + [BasisStatus](repeating: .atLower, count: 9)
        let tableau = try Tableau(lp: lp, basis: Basis(status: status, basic: [0, 1]), x: [Double](repeating: 0, count: 9))
        #expect(tableau.rho(position: 0) == [1, -1] && tableau.rho(position: 1) == [0, 1])
        // The row of x₀, ρ = (1, −1). A product with ±1 is exact, so what an entry carries
        // beside itself comes from a sum that rounds: its low part is what the sum rounded
        // away, exactly, and nothing is lost, so every error is 0.
        //   x₀ = (1, 0): the row's own column, 1;
        //   x₁ = (1, 1), the other basic column: 1 − 1 = 0, exact: left out;
        //   x₂ = (3, 4): the entry 3 − 4 = −1, exact;
        //   x₃ = (1 + 5·ulp, 1) and x₄ = (1 + 4·ulp, 1): the entries 5·ulp and 4·ulp, exact
        //     differences of neighbouring numbers, however small the entry;
        //   x₅ = (2, 2), twice the column of x₁: 2 − 2 = 0, exact: left out;
        //   x₆ = (7, 0): one product, the entry 7, exact;
        //   x₇ = (3, 2⁻⁵⁴): 3 − 2⁻⁵⁴ is not a double and rounds to 3: the entry 3 with the
        //     low part −2⁻⁵⁴;
        //   x₈ = (10, 0.1): 10 − 0.1 rounds to 9.9, and the low part is what that is off by.
        let ofX0 = tableau.row(ofBasicColumn: 0)
        try #require(ofX0.structural.map(\.column) == [0, 2, 3, 4, 6, 7, 8])
        #expect(ofX0.structural.map(\.entry) == [1, -1, 5 * ulp, 4 * ulp, 7, 3, 9.9])
        let ofTheLast = Tableau.sumRemainder(10, -0.1, sum: 9.9)
        #expect(ofTheLast != 0 && abs(ofTheLast) <= (9.9).ulp / 2)
        #expect(ofX0.structural.map(\.low) == [0, 0, 0, 0, 0, -0x1p-54, ofTheLast])
        #expect(ofX0.structural.map(\.error) == [0, 0, 0, 0, 0, 0, 0])
        // The row of x₁, ρ = (0, 1): a product with the zero is exact and is not a term, so
        // each entry is one product with 1, exact; and x₀ and x₆, which have no product that
        // is not zero, are the exact zeros that are left out.
        let ofX1 = tableau.row(ofBasicColumn: 1)
        try #require(ofX1.structural.map(\.column) == [1, 2, 3, 4, 5, 7, 8])
        #expect(ofX1.structural.map(\.entry) == [1, 4, 1, 1, 2, 0x1p-54, 0.1])
        #expect(ofX1.structural.allSatisfy { $0.low == 0 && $0.error == 0 })
        // A logical entry is −ρ_i as computed, with no low part and no error; a zero ρ_i has
        // none.
        #expect(ofX0.logical.map(\.row) == [0, 1] && ofX0.logical.map(\.entry) == [-1, 1])
        #expect(ofX1.logical.map(\.row) == [1] && ofX1.logical.map(\.entry) == [-1])
        #expect((ofX0.logical + ofX1.logical).allSatisfy { $0.low == 0 && $0.error == 0 })
    }

    @Test func anEntryThatIsRoundingNoiseIsHandedOut() throws {
        // x₃ is twice the column of x₀ and x₄ four times that of x₂, exactly: B⁻¹·a₃ = 2·e₀ and
        // B⁻¹·a₄ = 4·e₂. In the other rows the true entry is 0, and the dot product with the
        // computed ρ is rounding noise (up to 9e-16 here, the dense LU giving ρ to that
        // accuracy) or a 0 where the products cancel. Either is handed out: the tableau does
        // not judge it. The noise is that of ρ, not of the sum: the entry is the coefficient
        // of the column for the ρ that was computed, to its low part and its error, and what
        // x₃ has is twice what the basic x₀ has, in each of the three numbers, to the last
        // digit (a product with 2 or 4 is exact).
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
            let row = tableau.row(ofBasicColumn: r)
            /// Entry, low and error of column k, three zeros for a column that is left out.
            func numbers(_ k: Int32) -> [Double] {
                row.structural.first { $0.column == k }.map { [$0.entry, $0.low, $0.error] } ?? [0, 0, 0]
            }
            #expect(numbers(3) == numbers(0).map { 2 * $0 }, "row \(r)")
            #expect(numbers(4) == numbers(2).map { 4 * $0 }, "row \(r)")
            for (k, hand) in zip([3, 4] as [Int32], truth[r]) {
                let found = numbers(k)
                #expect(abs(found[0] - hand) <= 1e-12, "row \(r), column \(k): \(found)")
                if hand == 0 && found != [0, 0, 0] { noise += 1 }
            }
            #expect(row.logical.count == 3)
        }
        #expect(noise > 0)
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0, 0]), tolerance: 1e-12)
    }

    @Test func anEntryThatOverflowedIsHandedOut() throws {
        // B = [[1, 1], [0, 1]] again, ρ = (1, −1) for x₀ and (0, 1) for x₁. In the row of x₀
        // the two products of x₂ = (1e308, −1e308) add up to infinity: the entry is not known
        // and is not left out, a row without it would look complete. It comes with an error
        // of +∞. Those of x₃ = (1e308, 1e308) are exact and cancel exactly: that entry is
        // known, it is 0, and the column is left out. (A 0 through products that rounded is
        // in `anExactSumCarriesNoBound`.)
        let inf = Double.infinity
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 1e308, 1e308], [0, 1, -1e308, 1e308]], rl: [0, 0], ru: [9, 9], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .atLower, .atLower], basic: [0, 1])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 0])
        #expect(tableau.rho(position: 0) == [1, -1] && tableau.rho(position: 1) == [0, 1])
        let ofX0 = tableau.row(ofBasicColumn: 0)
        try #require(ofX0.structural.map(\.column) == [0, 2])
        #expect(ofX0.structural[0].entry == 1 && ofX0.structural[1].error == inf)
        // The row is handed out, and it is the shift that refuses it, with the reason.
        #expect(refusal(GomoryCuts.shifted(ofX0, lp: lp, basis: basis, x: [0, 0, 0, 0])) == .notFinite)
        // The row of x₁ is one product with 1 per column: finite entries, exact. Nothing in
        // it is refused for a number: its right-hand side is 0, every bound being 0, and a
        // row without a fraction gives no cut.
        let ofX1 = tableau.row(ofBasicColumn: 1)
        #expect(ofX1.structural.map(\.column) == [1, 2, 3])
        #expect(ofX1.structural.map(\.entry) == [1, -1e308, 1e308])
        #expect(ofX1.structural.allSatisfy { $0.low == 0 && $0.error == 0 })
        #expect(refusal(GomoryCuts.shifted(ofX1, lp: lp, basis: basis, x: [0, 0, 0, 0])) == .fraction)
    }

    /// B = [[1, −2], [1, −3]] (x₀ and x₁ basic) with the nonbasic columns given, all at lower
    /// in [0, ∞) unless `free` names one; the rows in [`rl`, 9], at lower.
    /// B⁻¹ = [[3, −2], [1, −1]]: integers, and the solve is exact, so ρ = (3, −2) for x₀ and
    /// (1, −1) for x₁. A product with ±1 or ±2 is exact; one with 3 need not be.
    private func integerInverseModel(
        _ columns: [(Double, Double)], free: Int? = nil, rl: [Double] = [0, 0]
    ) -> (lp: CompiledLP, basis: Basis) {
        let n = 2 + columns.count
        var (xl, status) = ([Double](repeating: 0, count: n), [BasisStatus](repeating: .atLower, count: n + 2))
        (status[0], status[1]) = (.basic, .basic)
        if let free {
            (xl[free], status[free]) = (-.infinity, .free)
        }
        let lp = denseMIP(
            c: [Double](repeating: 1, count: n), rows: [[1, -2] + columns.map(\.0), [1, -3] + columns.map(\.1)],
            rl: rl, ru: [9, 9], xl: xl, integer: [])
        return (lp, Basis(status: status, basic: [0, 1]))
    }

    @Test func anExactSumCarriesNoBound() throws {
        let third = 3 * 0.1     // 0.30000000000000004: the product 3·0.1 rounds
        let (lp, basis) = integerInverseModel([
            (1, 1), (2, 3), (0.1, third / 2), (0.5, 0.25), (0.1, 0), (1, 0x1p-54), (4e307, 3 * 4e307 / 2),
        ])
        let tableau = try Tableau(lp: lp, basis: basis, x: [Double](repeating: 0, count: 9))
        try #require(tableau.rho(position: 0) == [3, -2] && tableau.rho(position: 1) == [1, -1])
        // The row of x₀, ρ = (3, −2). Every sum is the exact one: what a product or an
        // addition rounds away is in the low part, and no error is left.
        //   x₀ = (1, 1): 3 − 2 = 1, the row's own column; x₁ = (−2, −3): −6 + 6 = 0, left out;
        //   x₂ = (1, 1): 3 − 2 = 1, products and sum exact;
        //   x₃ = (2, 3): 6 − 6 = 0, exact: the entry is 0 for this ρ and the column is left out;
        //   x₄ = (0.1, 0.15000000000000002): 3·0.1 rounds to 0.30000000000000004 and 2·x₄'s
        //     second entry is that number exactly, so the doubles add up to 0. The sum is not
        //     0: it is what the product rounded away, −2⁻⁵⁵, and that is the entry;
        //   x₅ = (0.5, 0.25): 1.5 − 0.5 = 1, exact though not integers;
        //   x₆ = (0.1, 0): the one product rounds: 0.30000000000000004 with the low part −2⁻⁵⁵;
        //   x₇ = (1, 2⁻⁵⁴): the products 3 and −2⁻⁵³ are exact and their sum rounds to 3: the
        //     low part is −2⁻⁵³;
        //   x₈ = (4e307, 6e307): 1.2e308 rounds, the two products cancel, and the entry is
        //     what the first rounded away.
        let ofX0 = tableau.row(ofBasicColumn: 0)
        let ofTheLast = (-(3 * 4e307)).addingProduct(3, 4e307)
        try #require(ofTheLast != 0)
        try #require(ofX0.structural.map(\.column) == [0, 2, 4, 5, 6, 7, 8])
        #expect(ofX0.structural.map(\.entry) == [1, 1, -0x1p-55, 1, third, 3, ofTheLast])
        #expect(ofX0.structural.map(\.low) == [0, 0, 0, 0, -0x1p-55, -0x1p-53, 0])
        #expect(ofX0.structural.allSatisfy { $0.error == 0 })
        // The row of x₁, ρ = (1, −1): every product is exact. x₀ and x₂ = (1, 1) cancel to an
        // exact 0 and are left out (the 0/±1 case); x₇ has the one sum that rounds, 1 − 2⁻⁵⁴
        // to 1.
        let ofX1 = tableau.row(ofBasicColumn: 1)
        try #require(ofX1.structural.map(\.column) == [1, 3, 4, 5, 6, 7, 8])
        #expect(ofX1.structural.map(\.entry) == [1, -1, 0.1 - third / 2, 0.25, 0.1, 1, 4e307 - 3 * 4e307 / 2])
        #expect(ofX1.structural.map(\.low) == [0, 0, 0, 0, 0, -0x1p-54, 0])
        #expect(ofX1.structural.allSatisfy { $0.error == 0 })

        // What it is for. A free column whose sum is an exact 0 is absent, and the row is
        // shifted as it is; one whose doubles cancel while the sum is not 0 is in the row,
        // and the row is shifted without it only after it is eliminated. (Row 0 is in
        // [0.25, 9] here: the right-hand side is 3·0.25, with the fraction 0.75.)
        let exact = integerInverseModel([(2, 3), (1, 1)], free: 2, rl: [0.25, 0])
        let exactRow = try Tableau(lp: exact.lp, basis: exact.basis, x: [0, 0, 0, 0]).row(ofBasicColumn: 0)
        #expect(exactRow.structural.map(\.column) == [0, 3])
        let ofTheExact = try GomoryCuts.shifted(exactRow, lp: exact.lp, basis: exact.basis, x: [0, 0, 0, 0]).get()
        #expect(ofTheExact.terms.map(\.column) == [0, 3, 4, 5] && ofTheExact.terms.map(\.coefficient) == [1, 1, -3, 2])
        #expect(ofTheExact.terms.allSatisfy { $0.error == 0 } && ofTheExact.fraction == 0.75 && ofTheExact.valueError == 0)
        let rounded = integerInverseModel([(0.1, third / 2), (1, 1)], free: 2, rl: [0.25, 0])
        let roundedRow = try Tableau(lp: rounded.lp, basis: rounded.basis, x: [0, 0, 0, 0]).row(ofBasicColumn: 0)
        #expect(roundedRow.structural.map(\.column) == [0, 2, 3])
        #expect(roundedRow.structural[1].entry == -0x1p-55 && roundedRow.structural[1].low == 0 && roundedRow.structural[1].error == 0)
        // Through row 1, where the column has its larger coefficient: x₁, which had no entry,
        // gets one of the size of the quotient, 2⁻⁵⁵ / 0.15 times its 3 in that row.
        let ofTheRounded = try GomoryCuts.shifted(roundedRow, lp: rounded.lp, basis: rounded.basis, x: [0, 0, 0, 0]).get()
        #expect(ofTheRounded.terms.map(\.column) == [0, 1, 3, 4, 5] && ofTheRounded.fraction == 0.75)
        let onX1 = ofTheRounded.terms[1].coefficient
        #expect(onX1 != 0 && abs(onX1) <= 1e-15)
    }

    /// The dot product of ρ with one column to first order, as the first design of the rows
    /// computed it (`Tableau.dot`, which left the code with it: CUT-05.15), kept here as a
    /// reference for `Tableau.measuredDot`: the terms added one after the other to nearest,
    /// a term being a product of two factors that are not zero; `exact` when every product
    /// (from 2⁻⁹⁶⁸ on, by its remainder) and every addition is shown exact, with the error 0;
    /// otherwise the error `T·ulp·M + T·2⁻¹⁰⁷⁴`, T the number of terms and M the sum of their
    /// magnitudes as computed.
    private func firstOrderDot(_ rho: [Double], column k: Int, of a: SparseCSC) -> (value: Double, error: Double, exact: Bool) {
        var (value, magnitude, terms, exact) = (0.0, 0.0, 0, true)
        for p in a.range(ofColumn: k) {
            let (x, y) = (rho[Int(a.rowIndex[p])], a.values[p])
            let product = x * y
            if product == 0 && (x == 0 || y == 0) { continue }
            let sum = value + product
            if exact {
                exact =
                    abs(product) >= Tableau.smallestCertifiedProduct && (-product).addingProduct(x, y) == 0
                    && Tableau.sumRemainder(value, product, sum: sum) == 0
            }
            value = sum
            magnitude += abs(product)
            terms += 1
        }
        if exact { return (value, 0, true) }
        let count = Double(terms)
        return (value, count * Double.ulpOfOne * magnitude + count * Double.leastNonzeroMagnitude, false)
    }

    /// `firstOrderDot` of ρ with one column, every entry of which is stored, a zero too.
    private func firstOrderDot(_ rho: [Double], _ column: [Double]) -> (value: Double, error: Double, exact: Bool) {
        let a = SparseCSC(
            rows: Int32(column.count), cols: 1, colStart: [0, column.count],
            rowIndex: column.indices.map { Int32($0) }, values: column)
        return firstOrderDot(rho, column: 0, of: a)
    }

    @Test func theExactnessOfASumIsAProof() {
        let (ulp, inf, tiny) = (Double.ulpOfOne, Double.infinity, Double.leastNonzeroMagnitude)
        // A sum with no low part and no error is the exact sum: that is a proof and not a
        // threshold. Every addition counts, not the last one alone: 1 + 2⁻⁵³ rounds to 1, and
        // 1 − 1 is then exact. To nearest the sum is 0, and no more is known of it than a
        // bound of 3·ulp·2; measured, it is the exact 2⁻⁵³, in either order of the terms.
        #expect(firstOrderDot([1, 1, 1], [1, 0x1p-53, -1]) == (0, 3 * ulp * 2, false))
        #expect(measuredDot([1, 1, 1], [1, 0x1p-53, -1]) == (0x1p-53, 0, 0))
        #expect(firstOrderDot([1, 1, 1], [1, -1, 0x1p-53]) == (0x1p-53, 0, true))
        #expect(measuredDot([1, 1, 1], [1, -1, 0x1p-53]) == (0x1p-53, 0, 0))
        // Products that are zero are exact and are not terms: none at all is the exact 0.
        #expect(measuredDot([0, 2], [5, 0.5]) == (1, 0, 0))
        #expect(measuredDot([0, 0], [5, 7]) == (0, 0, 0) && measuredDot([3, 2], [0, 0]) == (0, 0, 0))
        // A product is taken for exact only from 2⁻⁹⁶⁸ on. Below that its remainder can round
        // to 0: (1 + ulp)² · 2⁻¹⁰⁰⁰ rounds, by 2⁻¹¹⁰⁴, which no double holds. It is kept, and
        // 2⁻¹⁰⁷⁴ is charged for it (`aProductThatUnderflowsIsNotAnExactZero`).
        #expect(Tableau.smallestCertifiedProduct == 0x1p-968)
        let small = (1 + ulp) * 0x1p-1000
        #expect((-((1 + ulp) * small)).addingProduct(1 + ulp, small) == 0)
        #expect(measuredDot([1 + ulp], [small]) == ((1 + ulp) * small, 0, tiny))
        #expect(measuredDot([1], [0x1p-968]) == (0x1p-968, 0, 0))
        #expect(measuredDot([1], [0x1p-969]) == (0x1p-969, 0, tiny))
        #expect(measuredDot([3], [0x1p-960]) == (3 * 0x1p-960, 0, 0) && measuredDot([-3], [0x1p-970]).error == tiny)
        // Nothing that is not finite is exact: a product or a sum that overflowed, an
        // infinite ρ, a NaN, two products that overflowed with opposite signs. The error is
        // then infinite, and never a NaN.
        let broken: [([Double], [Double])] = [
            ([1e308], [10]), ([1, 1], [1e308, 1e308]), ([inf], [1]), ([.nan], [1]), ([1, .nan], [1, 1]),
            ([1e308, 1e308], [10, -10]),
        ]
        for (rho, column) in broken { #expect(measuredDot(rho, column).error == inf, "\(rho)·\(column)") }
    }

    @Test func aProductThatUnderflowsIsNotAnExactZero() throws {
        let tiny = Double.leastNonzeroMagnitude
        // 2⁻⁶⁰⁰·2⁻⁶⁰⁰ is 2⁻¹²⁰⁰, and 0 in doubles: a product of two factors that are not zero.
        // It is a term, and one that rounded: 1 − 1 + 2⁻¹²⁰⁰ is not the exact 0 it looks like,
        // and the smallest double is charged for it.
        #expect(0x1p-600 * 0x1p-600 == 0)
        #expect(measuredDot([1, 1, 0x1p-600], [1, -1, 0x1p-600]) == (0, 0, tiny))
        // By itself it has the bound of what underflow loses: at most half a step of the
        // subnormal range for a product, counted as a whole step, 2⁻¹⁰⁷⁴. One for each.
        #expect(measuredDot([0x1p-600], [0x1p-600]) == (0, 0, tiny))
        #expect(measuredDot([0x1p-600, -0x1p-600], [0x1p-600, 0x1p-600]) == (0, 0, 2 * tiny))
        // A zero factor is another matter: that product is exactly zero, and no term.
        #expect(measuredDot([0, 0x1p-600], [0x1p-600, 0]) == (0, 0, 0))
        // Two products of 2⁻¹⁰⁴⁰ that cancel: below 2⁻⁹⁶⁸ they are not certified, and the sum
        // is not shown to be 0.
        #expect(measuredDot([0x1p-520, 0x1p-520], [0x1p-520, -0x1p-520]) == (0, 0, 2 * tiny))
        // One subnormal product, right to the last digit and not known to be.
        #expect(measuredDot([1], [tiny]) == (tiny, 0, tiny))

        // In a row. B = diag(2⁶⁰⁰, 2⁶⁰⁰) (x₀ and x₁ basic), so ρ = (2⁻⁶⁰⁰, 0) for x₀, and the
        // nonbasic x₂ = (2⁻⁶⁰⁰, 0) has the entry 2⁻¹²⁰⁰, which is not zero. It is handed out, as
        // a 0 with an error. (Taken for an exact 0, the column would be left out.) x₀ is in
        // [0.5, ∞), so that the right-hand side of its row has the fraction 0.5.
        func model(free: Bool) throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau) {
            let lp = denseMIP(
                c: [1, 1, 1], rows: [[0x1p600, 0, 0x1p-600], [0, 0x1p600, 0]], rl: [0, 0], ru: [9, 9],
                xl: [0.5, 0, free ? -.infinity : 0], integer: [])
            let basis = Basis(status: [.basic, .basic, free ? .free : .atLower, .atLower, .atLower], basic: [0, 1])
            var factorization = Simplex().makeFactorization(rows: 2)
            try factorization.refactor(basic: [0, 1], lp: lp)
            let tableau = try Tableau(
                lp: lp, basis: basis, x: [0.5, 0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
            return (lp, basis, tableau)
        }
        for free in [false, true] {
            let (lp, basis, tableau) = try model(free: free)
            try #require(tableau.rho(position: 0) == [0x1p-600, 0])
            let row = tableau.row(ofBasicColumn: 0)
            try #require(row.structural.map(\.column) == [0, 2])
            #expect(onColumn(0, of: row) == [1, 0, 0] && onColumn(2, of: row) == [0, 0, tiny])
            let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [0.5, 0, 0]).get()
            #expect(shifted.fraction == 0.5)
            if free {
                // A column without a bound is not left in the row and not taken for absent:
                // it is eliminated through row 0, and what its entry may be is in the errors
                // of that row's other columns. The quotient is 0, off by at most 2·2⁻¹⁰⁷⁴ over
                // 2⁻⁶⁰⁰ (the entry's error, and as much for a remainder that proves nothing),
                // and x₀, with 2⁶⁰⁰ in that row, takes 2⁻¹⁰⁷³·2¹²⁰⁰ = 2¹²⁷ of it, and a step for
                // a quotient that is itself not certified: a true bound, of a column whose
                // coefficient is not known. No cut comes of the row.
                #expect(shifted.terms.map(\.column) == [0, 3])
                #expect(shifted.terms[0].coefficient == 1 && shifted.terms[0].error == (0x1p127).nextUp)
                #expect(refusal(GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [0.5, 0, 0])) == .trivial)
            } else {
                // At a finite bound it is a term: a coefficient of 0 with its error.
                try #require(shifted.terms.map(\.column) == [0, 2, 3])
                #expect(shifted.terms[1].coefficient == 0 && shifted.terms[1].error == tiny)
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
            let row = try Tableau(lp: lp, basis: basis, x: [coordinate]).row(ofBasicColumn: 0)
            #expect(row.value == coordinate)
            #expect(row.structural.map(\.column) == [0] && row.logical.map(\.row) == [0])
            #expect(abs(row.logical[0].entry + 100) <= 1e-9)
            #expect(abs(-row.logical[0].entry * lp.rl[0] - 0.5) <= 1e-12)
        }

        // The point is the caller's, and a tableau is built at one that is not finite: there
        // is no error of the row for it to enter. `value` is the coordinate, whatever it is.
        // x₀ and x₁ basic with the identity, row 0 in [0.25, 1e7] and row 1 in [0, 1e7], both
        // logicals at lower: the rows are x₀ − s₀ = 0 and x₁ − s₁ = 0.
        let plain = denseMIP(c: [1, 1], rows: [[1, 0], [0, 1]], rl: [0.25, 0], ru: [1e7, 1e7], integer: [])
        let both = Basis(status: [.basic, .basic, .atLower, .atLower], basic: [0, 1])
        for x: [Double] in [[0.5, .nan], [.nan, 1], [0.5, .infinity]] {
            let tableau = try Tableau(lp: plain, basis: both, x: x)
            for j in 0..<2 {
                let row = tableau.row(ofBasicColumn: j)
                #expect(row.value == x[j] || (row.value.isNaN && x[j].isNaN), "\(x), the row of x\(j): \(row.value)")
                #expect(row.structural.map(\.column) == [Int32(j)] && row.logical.map(\.row) == [Int32(j)], "\(x)")
                #expect(row.structural[0].entry == 1 && row.logical[0].entry == -1, "\(x)")
            }
            // The shift reads the point for the side a basic column is measured from and for
            // its distance, and for nothing else: the row of x₀ has β = 0.25 at each of them,
            // with x₀ measured from its one bound, 0; a coordinate that is not a number gives
            // the distance 0. The row of x₁ has β = 0 and is refused for its fraction.
            let shifted = try GomoryCuts.shifted(tableau.row(ofBasicColumn: 0), lp: plain, basis: both, x: x).get()
            #expect(shifted.fraction == 0.25 && shifted.valueError == 0 && shifted.terms.map(\.column) == [0, 2], "\(x)")
            #expect(shifted.terms[0].bound == 0 && !shifted.terms[0].atUpper, "\(x)")
            #expect(shifted.terms[0].distance == (x[0].isNaN ? 0 : x[0]), "\(x): \(shifted.terms[0].distance)")
            #expect(refusal(GomoryCuts.shifted(tableau.row(ofBasicColumn: 1), lp: plain, basis: both, x: x)) == .fraction, "\(x)")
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
            let row = tableau.row(ofBasicColumn: j)
            let nonbasic = row.structural.filter { $0.column >= 2 }
            try #require(nonbasic.map(\.column) == [2, 3])
            #expect(row.logical.map(\.row) == [0, 1])
            for t in 0..<2 {
                #expect(abs(nonbasic[t].entry - expected[j].structural[t]) <= 1e-12)
                #expect(abs(row.logical[t].entry - expected[j].logical[t]) <= 1e-12)
            }
        }
        try expectRowsMatchDense(SolvedLP(lp: lp, basis: basis, x: [0, 0, 1, 0]), tolerance: 1e-12)
    }

    @Test func sumsAndProductsAreRoundedUpward() {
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
        // A zero times what is infinite is not a number, and comes back as one.
        #expect(Tableau.productUpward(0, inf).isNaN && Tableau.productUpward(.nan, 1).isNaN)
    }

    @Test func theSparseQRTableauMatchesTheDenseComputation() async throws {
        // The factorization a problem of more than 1,500 rows gets, forced on small ones.
        let sparse = Simplex(factorization: .sparseQR)
        #expect(sparse.makeFactorization(rows: 3) is SparseQRBasis)
        for solved in try await solvedLPs(10, seed: 0x7AB6) {
            try expectRowsMatchDense(solved, tolerance: 1e-8, strategy: sparse)
        }
        let (lp, basis) = badlyScaledBasis()
        try expectRowsMatchDense(
            SolvedLP(lp: lp, basis: basis, x: [0, 0, 0, 0]), tolerance: 1e-8, relative: true, strategy: sparse)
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

    // MARK: The shifted row (CUT-05.2; on the row of every column since CUT-05.15)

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

    /// A hand-built row for `shiftModel`: 0.5 on x₁, −0.25 on x₂, 1.5 on x₃, 2 on x₄, −0.75 on
    /// the logical of row 0 and 0.125 on that of row 1, no low parts. The entries are made
    /// up, and so are their errors: 2⁻⁵⁰ on x₁, 2⁻⁵¹ on x₂, 0 on x₃ (an entry that is exact)
    /// and 2⁻⁵² on x₄, the fixed column. It has no entry on a basic column, so the shift reads
    /// no point. Its `value`, 99, is a decoy: the coordinate of the point, which the shift
    /// must not read.
    private var shiftRow: Tableau.Row {
        Tableau.Row(
            structural: [(1, 0.5, 0, 0x1p-50), (2, -0.25, 0, 0x1p-51), (3, 1.5, 0, 0), (4, 2, 0, 0x1p-52)],
            logical: [(0, -0.75, 0, 0), (1, 0.125, 0, 0)], basicColumn: 0, value: 99)
    }

    /// The point of `shiftModel` on its nonbasic columns, the basic ones at 0.
    private var shiftPoint: [Double] { [0, 1, 4, 3, 2.5, 0] }

    /// What a term of the shift says of its column beside the bound, the range and the
    /// distance: the column, the coefficient, the side, the flag and the error.
    private func parts(_ terms: [GomoryCuts.Shifted.Term]) -> [[Double]] {
        terms.map { [Double($0.column), $0.coefficient, $0.atUpper ? 1 : 0, $0.isInteger ? 1 : 0, $0.error] }
    }

    @Test func theShiftFlipsColumnsAtUpper() throws {
        let (lp, basis) = shiftModel()
        let shifted = try GomoryCuts.shifted(shiftRow, lp: lp, basis: basis, x: shiftPoint).get()
        // a′ = ᾱ at lower and −ᾱ at upper, for structural columns and logicals alike. The logical
        // of row i is column n + i = 6 + i. x₄, fixed, has no term. x₁ and x₃ are integer
        // columns at integral bounds; every row has a continuous column (x₂, x₄ or x₅), so no
        // logical is integer (`aLogicalOfAnIntegerRowIsShiftedAsAnInteger` has rows that are). Each
        // term carries the error its entry came with, which a flip does not change. The
        // range of a logical is that of its row's activity where the row has no side:
        // 1 + 6 + 4 + 3 + 2.5 + 10 − 2 for row 0 and 7 − (0 + 2·1 + 0 + 0) for row 1.
        #expect(shifted.terms == [
            term(1, 0.5, error: 0x1p-50, from: 1, isInteger: true, range: 5),
            term(2, 0.25, error: 0x1p-51, from: 4, atUpper: true, range: 6),
            term(3, -1.5, from: 3, atUpper: true, isInteger: true, range: 3),
            term(6, -0.75, from: 2, range: 23.5),
            term(7, -0.125, from: 7, atUpper: true, range: 5),
        ])
        // β = −Σ ᾱ·bound with the entries as they are, not flipped, and the fixed column in it:
        // −(0.5·1 − 0.25·4 + 1.5·3 + 2·2.5 − 0.75·2 + 0.125·7) = −8.375 (flipped: 0.375), and
        // its fraction is 0.625. Every number is dyadic: exact.
        #expect(shifted.fraction == 0.625)
        // Its error: nothing from the sum or from the fraction, which are exact, and the
        // entries' own, each error times the magnitude of its column's bound, the fixed
        // column included: 2⁻⁵⁰·1 + 2⁻⁵¹·4 + 0·3 + 2⁻⁵²·2.5 = 14.5·ulp.
        let ulp = Double.ulpOfOne
        #expect(shifted.valueError == 14.5 * ulp)

        // The identity behind the shift, at 108 points within the bounds (x₁, x₂, x₃, s₀, s₁):
        // `Σ a′_j·t_j`, each t_j measured from the bound its term names, is the row's own sum
        // `Σ ᾱ_k·point_k` less `Σ ᾱ_k·bound_k`, which is β.
        let choices: [[Double]] = [[1, 3, 6], [-2, 0.5, 4], [0, 2, 3], [2, 5.5], [-1, 7]]
        for code in 0..<108 {
            var (rest, picks) = (code, [Double]())
            for options in choices {
                picks.append(options[rest % options.count])
                rest /= options.count
            }
            let point = [0, picks[0], picks[1], picks[2], 2.5, 0, picks[3], picks[4], 0]
            var ofTheRow = 0.0
            for (k, entry, _, _) in shiftRow.structural { ofTheRow += entry * point[Int(k)] }
            for (i, entry, _, _) in shiftRow.logical { ofTheRow += entry * point[lp.n + Int(i)] }
            var ofTheShift = 0.0
            for term in shifted.terms {
                let value = point[Int(term.column)]
                ofTheShift += term.coefficient * (term.atUpper ? term.bound - value : value - term.bound)
            }
            #expect(ofTheShift == ofTheRow - 8.375, "\(point)")
        }

        // An integer column at a bound that is not an integer has a t that is not one: x₃ ≤ 3.5.
        let fractional = shiftModel(xu: [10, 6, 4, 3.5, 2.5, 10])
        let atFraction = try GomoryCuts.shifted(shiftRow, lp: fractional.lp, basis: fractional.basis, x: shiftPoint).get()
        #expect(atFraction.terms.map(\.isInteger) == [true, false, false, false, false])
        // A column at the bound 0 (x₁ ≥ 0) adds nothing to β, and its entry's error adds
        // nothing either: −7.875, and 14.5·ulp less 2⁻⁵⁰·1.
        let zero = shiftModel(xl: [0, 0, -2, 0, 2.5, 0])
        let atZero = try GomoryCuts.shifted(shiftRow, lp: zero.lp, basis: zero.basis, x: shiftPoint).get()
        #expect(atZero.fraction == 0.125 && atZero.valueError == 10.5 * ulp)
        #expect(parts(atZero.terms) == parts(shifted.terms))
        // The flags default to those of the problem; handed in, they are what is used.
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, false, true, false, false, false, false, false])
        let noFlags = [Bool](repeating: false, count: 9)
        let continuous = try GomoryCuts.shifted(shiftRow, lp: lp, basis: basis, x: shiftPoint, integer: noFlags).get()
        #expect(continuous.terms.allSatisfy { !$0.isInteger } && continuous.fraction == shifted.fraction)
        // The bound must be an integer for a logical as for a column: with every flag set, the
        // logical of row 0 at its bound 2 is integer, and that of row 1 is at 7 and not at 7.5.
        let allFlags = [Bool](repeating: true, count: 9)
        let allInteger = try GomoryCuts.shifted(shiftRow, lp: lp, basis: basis, x: shiftPoint, integer: allFlags).get()
        #expect(allInteger.terms.map(\.isInteger) == [true, true, true, true, true])
        let half = shiftModel(ru: [.infinity, 7.5, .infinity])
        let atHalf = try GomoryCuts.shifted(shiftRow, lp: half.lp, basis: half.basis, x: shiftPoint, integer: allFlags).get()
        #expect(atHalf.terms.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atHalf.terms.map(\.isInteger) == [true, true, true, true, false])
    }

    @Test func aFreeNonbasicColumnIsEliminatedOrRefused() throws {
        let (inf, ulp) = (Double.infinity, Double.ulpOfOne)
        // x₂ free and nonbasic, with the entry −0.25. It has no bound to be measured from, and
        // it is not left in the row: it is eliminated through row 0, the one row it is in
        // whose logical and other columns have bounds (row 2 has no side). The quotient is
        // the entry itself, the row's coefficient being 1, and every column of row 0 moves
        // by it: x₀, which had no entry, gets 0.25, x₁ 0.75, x₃ 1.75, the fixed x₄ 2.25 and the
        // logical −1; each takes the error of the entry, 2⁻⁵¹, on top of its own.
        let (lp, basis) = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic])
        func shift(_ row: Tableau.Row) -> Result<GomoryCuts.Shifted, GomoryCuts.Refusal> {
            GomoryCuts.shifted(row, lp: lp, basis: basis, x: shiftPoint)
        }
        let eliminated = try shift(shiftRow).get()
        #expect(parts(eliminated.terms) == [
            [0, 0.25, 0, 1, 0x1p-51], [1, 0.75, 0, 1, 6 * ulp], [3, -1.75, 1, 1, 2 * ulp], [6, -1, 0, 0, 2 * ulp],
            [7, -0.125, 1, 0, 0],
        ])
        // −(0.25·0 + 0.75·1 + 1.75·3 + 2.25·2.5 − 1·2 + 0.125·7) = −10.5.
        #expect(eliminated.fraction == 0.5)
        // The elimination has no threshold, and nothing is too small to count: an entry above
        // its error (2⁻⁵¹ for x₂ here), one equal to it, one far within it, and a sum that
        // cancelled to 0 with that error are all eliminated, and the columns of row 0 carry
        // the error. Nothing shows that the coefficient is zero.
        var row = shiftRow
        for entry in [1e-14, -0x1p-51, 0x1p-60, 0] {
            row.structural[1].entry = entry
            let small = try shift(row).get()
            #expect(small.terms.map(\.column) == [0, 1, 3, 6, 7], "\(entry)")
            // (To the low part of a sum that is not a double, and to 2⁻¹⁰⁷⁴ for the remainder
            // of a quotient of 0, which proves nothing.)
            #expect(small.terms[0].error >= 0x1p-51 && small.terms[0].error <= (0x1p-51).nextUp, "\(entry)")
            #expect(small.terms[1].error >= 6 * ulp && small.terms[1].error <= 7 * ulp, "\(entry)")
        }
        // A column that is absent is an exact zero, and only then is nothing done: the row
        // is shifted as it is, −(0.5·1 + 1.5·3 + 2·2.5 − 0.75·2 + 0.125·7) = −9.375.
        row.structural.remove(at: 1)
        let absent = try shift(row).get()
        #expect(absent.terms.map(\.column) == [1, 3, 6, 7] && absent.fraction == 0.625)
        #expect(absent.valueError == 6.5 * ulp)
        // An entry whose three numbers are all 0 is not absent (no row of the tableau has
        // one: `row(ofBasicColumn:)` leaves it out): it is eliminated like any other. The
        // quotient is 0 and its remainder proves nothing, so the smallest double is charged,
        // and every column of row 0 carries it, rounded upward at each step: x₀ becomes a term
        // with the coefficient 0 and an error of 3·2⁻¹⁰⁷⁴, x₃ takes as much, the logical
        // 2·2⁻¹⁰⁷⁴, and x₁ one step on its 4·ulp. β is that of the row without the column.
        let tiny = Double.leastNonzeroMagnitude
        var zero = shiftRow
        zero.structural[1] = (column: 2, entry: 0, low: 0, error: 0)
        let charged = try shift(zero).get()
        #expect(parts(charged.terms) == [
            [0, 0, 0, 1, 3 * tiny], [1, 0.5, 0, 1, (4 * ulp).nextUp], [3, -1.5, 1, 1, 3 * tiny], [6, -0.75, 0, 0, 2 * tiny],
            [7, -0.125, 1, 0, 0],
        ])
        #expect(charged.fraction == 0.625)
        #expect(charged.valueError > absent.valueError && charged.valueError <= absent.valueError * (1 + 8 * ulp))

        // A logical without a bound cannot be eliminated: the row is refused, with its
        // column, 6 + 2. Row 2 has no side, and with x₂ free its activity has no bound.
        var withLogical = shiftRow
        withLogical.logical.append((row: 2, entry: 0.5, low: 0, error: 0))
        #expect(refusal(shift(withLogical)) == .unbounded(column: 8))
        // With every column of the row bounded the activity of row 2 is, and its logical is
        // measured from an end of it, whatever its status: 1 − 2 + 2.5 + 0 = 1.5 here.
        let bounded = shiftModel(status: [.basic, .atLower, .atUpper, .atUpper, .fixed, .basic, .atLower, .atUpper, .free])
        let measured = try GomoryCuts.shifted(withLogical, lp: bounded.lp, basis: bounded.basis, x: shiftPoint).get()
        #expect(measured.terms.map(\.column) == [1, 2, 3, 6, 7, 8])
        #expect(measured.terms[5].bound == 1.5 && !measured.terms[5].atUpper && measured.terms[5].coefficient == 0.5)

        // A structural column that no row eliminates is refused with its column: x₂ free
        // where neither row it is in has a side, so that the logicals of rows 0 and 2 have
        // no bound either.
        let stuck = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10], rl: [-inf, -inf, -inf], ru: [inf, 7, inf],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .free, .atUpper, .basic])
        var onStuck = shiftRow
        onStuck.logical.remove(at: 0)
        #expect(refusal(GomoryCuts.shifted(onStuck, lp: stuck.lp, basis: stuck.basis, x: shiftPoint)) == .unbounded(column: 2))

        // From a real tableau: x₃ free with an entry in both rows (B = [[1, 2], [3, 1]]), −0.2
        // in that of x₀ and 1.6 in that of x₁. It is eliminated through row 0, where its
        // coefficient, 3, is the larger: no row is refused for it and no term is on it, and
        // x₀, with 1 in row 0, has 1 + 0.2 / 3 and −1.6 / 3. (Row 0 is in [0.25, ∞) here, for
        // a right-hand side with a fraction.)
        let real = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 2, 1, 3], [3, 1, 2, 1]], rl: [0.25, -inf], ru: [inf, 9],
            xl: [0, 0, 1, -inf], xu: [5, 5, 1, inf], integer: [])
        let realBasis = Basis(status: [.basic, .basic, .fixed, .free, .atLower, .atUpper], basic: [0, 1])
        let tableau = try Tableau(lp: real, basis: realBasis, x: [0, 0, 1, 0])
        for (j, onX0) in [1 + 0.2 / 3, -1.6 / 3].enumerated() {
            let tableauRow = tableau.row(ofBasicColumn: j)
            #expect(tableauRow.structural.contains { $0.column == 3 })
            let shifted = try GomoryCuts.shifted(tableauRow, lp: real, basis: realBasis, x: [0, 0, 1, 0]).get()
            #expect(shifted.terms.map(\.column) == [0, 1, 4, 5], "the row of x\(j)")
            #expect(abs(shifted.terms[0].coefficient - onX0) <= 1e-12, "the row of x\(j)")
        }
    }

    /// The fraction of a shifted row's right-hand side and its error, by a measured sum of the
    /// test's own: β = −Σ x·bound over `products`, each an entry or a low part with the bound
    /// of its column, in the order of the row; the fraction of the pair, and
    /// `valueError` as what the sum lost, `entryError` and what the three operations that
    /// take the fraction round away, summed upward.
    private func measuredRightHandSide(
        _ products: [(Double, Double)], entryError: Double = 0
    ) -> (fraction: Double, valueError: Double) {
        var (high, low, lost) = (0.0, 0.0, 0.0)
        for (x, bound) in products { Tableau.addProduct(x, -bound, high: &high, low: &low, error: &lost) }
        let beta = Tableau.renormalized(high: high, low: low, error: lost)
        let floor = beta.value.rounded(.down)
        let aboveFloor = beta.value - floor
        let withLow = aboveFloor + beta.low
        let whole = withLow.rounded(.down)
        let fraction = withLow - whole
        var valueError = Tableau.sumUpward(beta.error, entryError)
        for remainder in [
            Tableau.sumRemainder(beta.value, -floor, sum: aboveFloor), Tableau.sumRemainder(aboveFloor, beta.low, sum: withLow),
            Tableau.sumRemainder(withLow, -whole, sum: fraction),
        ] {
            valueError = Tableau.sumUpward(valueError, abs(remainder))
        }
        return (fraction, valueError)
    }

    /// Every row of `solved`, shifted, against references that do not use the shift.
    /// - A row is refused for its fraction, or for a column without a bound that nothing
    ///   eliminates, named in the refusal: never for anything else on a solved LP. Where
    ///   every column of a row refused for its fraction has a bound, the dense reference
    ///   says the same: its fraction is outside [0.01, 0.99], to 1e-8 of the products' size.
    /// - Every term is measured from a finite bound of its column, with a finite coefficient
    ///   that is 0 only with an error.
    /// - Where every column of the row has a bound (nothing is eliminated and no column takes
    ///   no part) the terms are the row's entries, one to one, less the fixed columns: the
    ///   same columns, each `error` the entry's low part and error summed upward, each
    ///   coefficient the entry, or its negative at upper.
    /// - There, the identity off the bounds: between two points with every column of the row
    ///   0.25 to 1 off the bound it is measured from, toward the inside (a fixed column at
    ///   its value in both), `Σ a′·(t(p₁) − t(p₂))` is `Σ α·(p₁ − p₂)` over the row's entries,
    ///   to 1e-9 of the products' size. No β is in it.
    /// - There, the right-hand side comes from the bounds: β is the dense
    ///   `B⁻¹·(−N·bounds)` less the bound of the row's own column, each column at the bound
    ///   its term names and a fixed one at its value: the fraction is that of the reference,
    ///   to 1e-8 of the products' size.
    /// - At the point of the LP, `Σ a′_j·t_j` is an integer plus the fraction, to the engine's
    ///   tolerance: the identity holds at every point, and this is one.
    /// Returns how many rows were shifted, how many of those were compared with the dense
    /// reference, how many were refused for their fraction and how many of those the
    /// reference was asked about, and how many were refused for a column without a bound.
    private func expectShiftMatchesDense(
        _ solved: SolvedLP
    ) throws -> (shifted: Int, compared: Int, noFraction: Int, noFractionCompared: Int, unbounded: Int) {
        let (lp, basis, n) = (solved.lp, solved.basis, solved.lp.n)
        let tableau = try Tableau(lp: lp, basis: basis, x: solved.x)
        let dense = denseTableau(lp: lp, basis: basis)
        let bounds = GomoryCuts.bounds(of: lp)
        let point = extendedPoint(solved)
        /// How far `value` is from the nearest integer.
        func fromAnInteger(_ value: Double) -> Double { abs(value - value.rounded()) }
        /// Whether column `c` is fixed for the shift: the status, and one finite bound.
        func isFixed(_ c: Int) -> Bool {
            basis.status[c] == .fixed && bounds.lower[c] == bounds.upper[c] && bounds.lower[c].isFinite
        }
        /// The bound §6.5 step 2 measures column `c` from, for a column that has one: the one
        /// its status names, or the other where that is not finite; for a basic or a free
        /// column the finite one nearer to its value at the point, the lower on a tie.
        func measuredFrom(_ c: Int) -> (bound: Double, atUpper: Bool) {
            let (lower, upper) = (bounds.lower[c], bounds.upper[c])
            if isFixed(c) { return (lower, false) }
            let atUpper: Bool
            switch basis.status[c] {
            case .atLower: atUpper = !lower.isFinite
            case .atUpper: atUpper = upper.isFinite
            default: atUpper = !lower.isFinite || (upper.isFinite && abs(upper - point[c]) < abs(point[c] - lower))
            }
            return (atUpper ? upper : lower, atUpper)
        }
        /// The dense reference of β for row `r` of the basic column `j`: every nonbasic column
        /// that has a bound at `boundOf` of it, and the row's own column at its own.
        func reference(_ r: Int, _ j: Int, boundOf: (Int) -> Double) -> (value: Double, magnitude: Double) {
            var (value, magnitude) = (-boundOf(j), abs(boundOf(j)) + 1)
            for k in 0..<(n + lp.m) where basis.status[k] != .basic && dense[r][k] != 0 {
                let bound = boundOf(k)
                // A column of the reference that the row leaves out: an entry that is noise in
                // the reference and an exact zero in the row.
                guard bound.isFinite else { continue }
                value -= dense[r][k] * bound
                magnitude += abs(dense[r][k] * bound)
            }
            return (value, magnitude)
        }
        var seen = (shifted: 0, compared: 0, noFraction: 0, noFractionCompared: 0, unbounded: 0)
        for (r, j) in tableau.basic.enumerated() {
            let row = tableau.row(ofBasicColumn: Int(j))
            let entries: [(column: Int, entry: Double, low: Double, error: Double)] =
                row.structural.map { (Int($0.column), $0.entry, $0.low, $0.error) }
                + row.logical.map { (n + Int($0.row), $0.entry, $0.low, $0.error) }
            let everyColumnHasABound = entries.allSatisfy { bounds.lower[$0.column].isFinite || bounds.upper[$0.column].isFinite }
            let result = GomoryCuts.shifted(row, lp: lp, basis: basis, x: solved.x, bounds: bounds)
            guard case .success(let shifted) = result else {
                if case .failure(.unbounded(let column)) = result {
                    seen.unbounded += 1
                    #expect(!bounds.lower[Int(column)].isFinite && !bounds.upper[Int(column)].isFinite, "row \(r)")
                    #expect(!everyColumnHasABound, "row \(r)")
                } else {
                    #expect(refusal(result) == .fraction, "row \(r)")
                    seen.noFraction += 1
                    guard everyColumnHasABound else { continue }
                    seen.noFractionCompared += 1
                    // The reference has no fraction in the range either.
                    let (value, magnitude) = reference(r, Int(j)) { measuredFrom($0).bound }
                    let fraction = value - value.rounded(.down)
                    #expect(
                        fraction <= GomoryCuts.minFraction + 1e-8 * magnitude
                            || fraction >= GomoryCuts.maxFraction - 1e-8 * magnitude,
                        "row \(r): the reference \(value) has the fraction \(fraction)")
                }
                continue
            }
            seen.shifted += 1
            #expect(shifted.terms.allSatisfy { $0.bound.isFinite && $0.coefficient.isFinite && $0.error >= 0 }, "row \(r)")
            #expect(shifted.terms.allSatisfy { $0.coefficient != 0 || $0.error > 0 }, "row \(r)")
            #expect(shifted.terms.allSatisfy { $0.isBasic == (basis.status[Int($0.column)] == .basic) }, "row \(r)")
            // The identity at the point of the LP.
            var (atThePoint, size) = (0.0, 1.0)
            for term in shifted.terms {
                let value = point[Int(term.column)]
                let product = term.coefficient * (term.atUpper ? term.bound - value : value - term.bound)
                atThePoint += product
                size += abs(product)
            }
            #expect(fromAnInteger(atThePoint - shifted.fraction) <= 1e-6 * size, "row \(r): \(atThePoint), f₀ = \(shifted.fraction)")
            guard everyColumnHasABound else { continue }
            seen.compared += 1
            // The entries reach the shift, one to one: the row's columns less the fixed ones.
            let kept = entries.filter { !isFixed($0.column) }
            #expect(shifted.terms.map { Int($0.column) } == kept.map(\.column), "row \(r)")
            for (term, e) in zip(shifted.terms, kept) where Int(term.column) == e.column {
                #expect(term.error == Tableau.sumUpward(abs(e.low), e.error), "row \(r), column \(e.column)")
                #expect(term.coefficient == (term.atUpper ? -e.entry : e.entry), "row \(r), column \(e.column)")
                #expect(term.bound == measuredFrom(e.column).bound && term.atUpper == measuredFrom(e.column).atUpper, "row \(r), column \(e.column)")
            }
            // The identity off the bounds, between two points inside them.
            var first = [Int: Double]()
            var second = [Int: Double]()
            var (ofTheRow, ofTheShift, moved) = (0.0, 0.0, 1.0)
            for e in entries {
                let (bound, atUpper) = measuredFrom(e.column)
                let steps = isFixed(e.column) ? (0, 0) : (0.25 * Double(1 + e.column % 4), 0.25 * Double(1 + (e.column + 2) % 4))
                first[e.column] = atUpper ? bound - steps.0 : bound + steps.0
                second[e.column] = atUpper ? bound - steps.1 : bound + steps.1
                let product = (e.entry + e.low) * (first[e.column]! - second[e.column]!)
                ofTheRow += product
                moved += abs(product)
            }
            for term in shifted.terms {
                guard let p1 = first[Int(term.column)], let p2 = second[Int(term.column)] else {
                    Issue.record("row \(r): a term on column \(term.column), which the row does not have")
                    continue
                }
                let (t1, t2) = term.atUpper ? (term.bound - p1, term.bound - p2) : (p1 - term.bound, p2 - term.bound)
                ofTheShift += term.coefficient * (t1 - t2)
            }
            #expect(abs(ofTheShift - ofTheRow) <= 1e-9 * moved, "row \(r): \(ofTheShift) and \(ofTheRow)")
            // The reference: every nonbasic column of the reference row at the bound its term
            // names, a fixed one at its value, and the row's own column at its bound.
            var boundOf = [Int: Double]()
            for term in shifted.terms { boundOf[Int(term.column)] = term.bound }
            let (value, magnitude) = reference(r, Int(j)) { $0 == Int(j) ? boundOf[$0] ?? 0 : boundOf[$0] ?? bounds.lower[$0] }
            #expect(
                fromAnInteger(value - shifted.fraction) <= 1e-8 * magnitude,
                "row \(r): the reference \(value), f₀ = \(shifted.fraction)")
            #expect(shifted.valueError >= 0 && shifted.valueError <= 1e-12 * magnitude, "row \(r): \(shifted.valueError)")
        }
        return seen
    }

    @Test func theRightHandSideComesFromTheBounds() async throws {
        // x₀ integer in [0, 10] basic, the row 0.01·x₀ ≥ 0.005 nonbasic at lower: the row reads
        // x₀ − 100·s₀ = 0 and β = 100·0.005 = 0.5, whatever coordinate the engine's point has.
        let lp = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .atLower], basic: [0])
        var fractions: [Double] = []
        for coordinate in [0.5, 0.49999] {
            let row = try Tableau(lp: lp, basis: basis, x: [coordinate]).row(ofBasicColumn: 0)
            #expect(row.value == coordinate)
            let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [coordinate]).get()
            #expect(abs(shifted.fraction - 0.5) <= 1e-12 && shifted.valueError <= 1e-15)
            // The basic x₀, from its lower bound 0, and the logical, from the row's 0.005.
            try #require(shifted.terms.map(\.column) == [0, 1])
            #expect(shifted.terms[0].isBasic && shifted.terms[0].bound == 0 && shifted.terms[0].distance == coordinate)
            #expect(!shifted.terms[1].atUpper && shifted.terms[1].bound == 0.005 && shifted.terms[1].distance == 0)
            #expect(abs(shifted.terms[1].coefficient + 100) <= 1e-9 && shifted.terms[1].error == 0)
            fractions.append(shifted.fraction)
        }
        #expect(fractions[0].bitPattern == fractions[1].bitPattern)
        // By hand, the entries 1 and −100 exact, with any coordinate, even one that is not a
        // number: 100·0.005 is 0.5 in doubles, and what the product rounds away to get there,
        // 1e-17, is the error. At 7 the basic column is nearer to its upper bound and is
        // measured from it: β is 0.5 − 10, with the same fraction and the same error.
        let ofTheProduct = abs((-0.5).addingProduct(100, 0.005))
        #expect(100 * 0.005 == 0.5 && ofTheProduct > 0 && ofTheProduct < 0x1p-54)
        for coordinate in [0.5, 0.49999, 7, Double.nan] {
            let row = Tableau.Row(structural: [(0, 1, 0, 0)], logical: [(0, -100, 0, 0)], basicColumn: 0, value: coordinate)
            let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [coordinate]).get()
            #expect(shifted.fraction == 0.5 && shifted.valueError == ofTheProduct, "\(coordinate)")
            #expect(parts(shifted.terms) == [[0, coordinate == 7 ? -1 : 1, coordinate == 7 ? 1 : 0, 1, 0], [1, -100, 0, 0, 0]])
        }

        // A column at upper and a fixed one, from a real tableau: B = [[1, 2], [3, 1]], x₂ at
        // its upper bound 3, x₃ fixed at 1.5, row 0 at its lower bound 4, row 1 at its upper
        // bound 9. The entries are (0.6, −0.2 | 0.2, −0.4) for x₀ and (0.2, 1.6 | −0.6, 0.2) for
        // x₁, and by hand −(0.6·3 − 0.2·1.5 + 0.2·4 − 0.4·9) = 1.3 and
        // −(0.2·3 + 1.6·1.5 − 0.6·4 + 0.2·9) = −2.4. The row's own column, in [−10, 10], is in
        // β too, from its nearer bound: 1.3 − 10 for x₀ and −2.4 + 10 for x₁.
        let inf = Double.infinity
        let two = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 2, 1, 3], [3, 1, 2, 1]], rl: [4, -inf], ru: [inf, 9],
            xl: [-10, -10, 0, 1.5], xu: [10, 10, 3, 1.5], integer: [0, 1, 2])
        let twoBasis = Basis(status: [.basic, .basic, .atUpper, .fixed, .atLower, .atUpper], basic: [0, 1])
        let point = [1.3, -2.4, 3, 1.5]
        let tableau = try Tableau(lp: two, basis: twoBasis, x: point)
        // Column, a′, at upper, integer: x₂ is an integer column at an integral bound; the
        // logicals are not integer (x₃ is continuous).
        // The last number of each is the term's error: the low part of its entry, 2⁻⁵⁵ where
        // the sum of the entry is not a double (the row's own 1, and x₂'s 0.6 in the row of x₀).
        let expected: [(fraction: Double, own: [Double], nonbasic: [[Double]])] = [
            (0.3, [0, -1, 1, 1, 0x1p-55], [[2, -0.6, 1, 1, 0x1p-55], [4, 0.2, 0, 0, 0], [5, 0.4, 1, 0, 0]]),
            (0.6, [1, 1, 0, 1, 0x1p-55], [[2, -0.2, 1, 1, 0], [4, -0.6, 0, 0, 0], [5, -0.2, 1, 0, 0]]),
        ]
        // The bound each column is measured from: x₀ and x₁ from the nearer one, x₃ at its value.
        let measuredFrom: [Double] = [10, -10, 3, 1.5, 4, 9]
        for j in 0..<2 {
            let row = tableau.row(ofBasicColumn: j)
            let shifted = try GomoryCuts.shifted(row, lp: two, basis: twoBasis, x: point).get()
            // β and its error to the last digit, by a measured sum of the test's own over the
            // entries and their low parts (no entry has an error): what taking the fraction
            // rounds away is 2⁻⁵⁶ in both rows.
            var products: [(Double, Double)] = []
            for e in row.structural { products += [(e.entry, measuredFrom[Int(e.column)]), (e.low, measuredFrom[Int(e.column)])] }
            for e in row.logical { products += [(e.entry, measuredFrom[2 + 2 + Int(e.row)]), (e.low, measuredFrom[2 + 2 + Int(e.row)])] }
            let byHand = measuredRightHandSide(products)
            #expect(abs(shifted.fraction - expected[j].fraction) <= 1e-12 && shifted.fraction == byHand.fraction)
            #expect(shifted.valueError == byHand.valueError && shifted.valueError == 0x1p-56, "\(shifted.valueError)")
            let own = try #require(shifted.terms.first { Int($0.column) == j })
            #expect(own.error == expected[j].own[4], "the row of x\(j): \(own.error)")
            #expect(own.isBasic && own.bound == (j == 0 ? 10 : -10) && abs(own.coefficient - expected[j].own[1]) <= 1e-12)
            #expect((own.atUpper ? 1 : 0) == expected[j].own[2] && own.isInteger)
            let nonbasic = shifted.terms.filter { !$0.isBasic }
            try #require(nonbasic.count == 3)
            for (found, hand) in zip(parts(nonbasic), expected[j].nonbasic) {
                #expect(found[0] == hand[0] && found[2] == hand[2] && found[3] == hand[3], "the row of x\(j): \(found)")
                #expect(abs(found[1] - hand[1]) <= 1e-12 && found[4] == hand[4], "the row of x\(j): \(found)")
            }
        }
        var seen = try expectShiftMatchesDense(SolvedLP(lp: two, basis: twoBasis, x: point))
        #expect(seen.shifted == 2 && seen.compared == 2 && seen.noFraction == 0 && seen.unbounded == 0)
        for solved in try await solvedLPs(30, seed: 0x7AB4) + solvedRelaxations(10, seed: 0x7AB5) {
            let more = try expectShiftMatchesDense(solved)
            seen.shifted += more.shifted
            seen.compared += more.compared
            seen.noFraction += more.noFraction
            seen.noFractionCompared += more.noFractionCompared
            seen.unbounded += more.unbounded
        }
        // Not vacuous: rows that were shifted, rows compared with the reference, and rows
        // refused for their fraction that the reference was asked about.
        // Measured: 141 rows shifted, 131 of them compared; 44 refused for their fraction,
        // every one with a bound on each column and so put to the reference; none refused
        // for a column without a bound.
        #expect(seen.shifted >= 135 && seen.compared >= 125, "\(seen)")
        #expect(seen.noFraction >= 40 && seen.noFractionCompared >= 40 && seen.unbounded == 0, "\(seen)")
    }

    @Test func anEntryWithinItsRoundingBoundIsKeptWithItsBound() throws {
        let (ulp, inf) = (Double.ulpOfOne, Double.infinity)
        func shift(_ model: (lp: CompiledLP, basis: Basis), _ row: Tableau.Row) -> Result<GomoryCuts.Shifted, GomoryCuts.Refusal> {
            GomoryCuts.shifted(row, lp: model.lp, basis: model.basis, x: shiftPoint)
        }
        // The entry of x₂ shrunk to its error, 2⁻⁵¹ = 2·ulp (equal to it is within it), and
        // the sum that cancelled to 0 with that error.
        var (within, cancelled) = (shiftRow, shiftRow)
        within.structural[1].entry = -0x1p-51
        cancelled.structural[1].entry = 0

        // At a finite bound (x₂ at its upper bound 4) the entry is a term, flipped, with its
        // error. Its product is in β like any other, 2·ulp·4 on top of
        // −(0.5·1 + 1.5·3 + 2·2.5 − 0.75·2 + 0.125·7) = −9.375, and the errors of the entries
        // as ever, 2⁻⁵⁰·1 + 2⁻⁵¹·4 + 0·3 + 2⁻⁵²·2.5 = 14.5·ulp. Every sum here is exact in doubles.
        let atBound = try shift(shiftModel(), within).get()
        try #require(atBound.terms.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atBound.terms[1] == term(2, 0x1p-51, error: 0x1p-51, from: 4, atUpper: true, range: 6))
        #expect(atBound.fraction == 0.625 + 8 * ulp && atBound.valueError == 14.5 * ulp)
        // The sum that cancelled is a term too: its coefficient is 0 (and not −0, at upper),
        // its error is not, and the error still counts in that of β.
        let atZero = try shift(shiftModel(), cancelled).get()
        try #require(atZero.terms.map(\.column) == [1, 2, 3, 6, 7])
        #expect(atZero.terms[1] == term(2, 0, error: 0x1p-51, from: 4, atUpper: true, range: 6))
        #expect(atZero.terms[1].coefficient.sign == .plus)
        #expect(atZero.fraction == 0.625 && atZero.valueError == 14.5 * ulp)
        // A fixed column is folded into β whatever its entry: x₄ at 2.5 with the entry and
        // the error 2⁻⁴⁸ = 16·ulp adds 40·ulp to −(0.5·1 − 0.25·4 + 1.5·3 − 0.75·2 + 0.125·7)
        // = −3.375, and 16·ulp·2.5 to the 12·ulp of x₁ and x₂.
        var fixed = shiftRow
        fixed.structural[3] = (column: 4, entry: 0x1p-48, low: 0, error: 0x1p-48)
        let atFixed = try shift(shiftModel(), fixed).get()
        #expect(atFixed.terms.map(\.column) == [1, 2, 3, 6, 7] && atFixed.fraction == 0.625 - 40 * ulp)
        #expect(atFixed.valueError == 52 * ulp)

        // Where the status names an infinite bound the column is measured from its other
        // one: x₂ at upper without an upper bound, from its lower bound −2, not flipped. On a
        // free column there is no bound, and within its error is not zero: the column is
        // eliminated through row 0 (`aFreeNonbasicColumnIsEliminatedOrRefused`), and x₀, which
        // had no entry, carries the error of the entry.
        let free = shiftModel(
            xl: [0, 1, -inf, 0, 2.5, 0], xu: [10, 6, inf, 3, 2.5, 10],
            status: [.basic, .atLower, .free, .atUpper, .fixed, .basic, .atLower, .atUpper, .basic])
        let unbounded = shiftModel(xu: [10, 6, inf, 3, 2.5, 10])
        for row in [within, cancelled] {
            let entry = row.structural[1].entry
            let fromLower = try shift(unbounded, row).get()
            #expect(fromLower.terms[1] == term(2, entry, error: 0x1p-51, from: -2, range: inf), "\(entry)")
            // The error of an entry counts by the magnitude of its bound, −2 here: the sum of
            // β loses nothing, and the entries charge 2⁻⁵⁰·1 + 2⁻⁵¹·2 + 0·3 + 2⁻⁵²·2.5 = 10.5·ulp.
            #expect(fromLower.valueError == 10.5 * ulp, "\(entry): \(fromLower.valueError / ulp)")
            let eliminated = try shift(free, row).get()
            #expect(eliminated.terms.map(\.column) == [0, 1, 3, 6, 7], "\(entry)")
            #expect(eliminated.terms[0].coefficient == -entry && eliminated.terms[0].error >= 0x1p-51, "\(entry)")
        }

        // From a real tableau, the case that shows why. The basis of the columns (1, 1) and
        // (1, 1 + 1e-4): ρ = (10001, −10000) for x₀. On x₂ = (1e6, 1000100.0000000006) the two
        // products are 1e10 each and cancel to about −6e-6. Summed to nearest, the entry is
        // within its bound, 2·ulp·2e10 = 8.9e-6, and cannot be told from zero; the exact
        // entry for that ρ is −5.9e-6, and at x₂ = 1000 that is six thousandths of x₀.
        // Measured, it is known to its last digit. Row 0 is in [0.3, 9] here, so that the
        // right-hand side has a fraction: 10001·0.3.
        let ill: [[Double]] = [[1, 1, 1e6], [1, 1 + 1e-4, 1000100.0000000006]]
        func illModel(lower: Double, upper: Double, _ status: BasisStatus) -> (lp: CompiledLP, basis: Basis) {
            let lp = denseMIP(
                c: [1, 1, 1], rows: ill, rl: [0.3, 0], ru: [9, 9], xl: [0, 0, lower], xu: [9, 9, upper], integer: [0])
            return (lp, Basis(status: [.basic, .basic, status, .atLower, .atLower], basic: [0, 1]))
        }
        // x₂ in [−1000, 1] and at upper: the entry is a term, flipped, with an error far below
        // it. (With x₂ ≥ 1 its 1e6 in row 0 would cross the bounds of that row's logical, and
        // a row with crossed bounds is refused.)
        let illBounded = illModel(lower: -1000, upper: 1, .atUpper)
        let boundedTableau = try Tableau(lp: illBounded.lp, basis: illBounded.basis, x: [0, 0, 1])
        let boundedRow = boundedTableau.row(ofBasicColumn: 0)
        let onBounded = try #require(boundedRow.structural.first { $0.column == 2 })
        let toNearest = firstOrderDot(boundedTableau.rho(position: 0), [1e6, 1000100.0000000006])
        #expect(abs(toNearest.value) <= toNearest.error && toNearest.error > 8e-6 && toNearest.error < 1e-5)
        #expect(abs(onBounded.entry) > 1e-6 && abs(onBounded.entry) < 1e-5)
        let ofTheEntry = Tableau.sumUpward(abs(onBounded.low), onBounded.error)
        #expect(ofTheEntry <= abs(onBounded.entry) * 1e-12)
        let kept = try GomoryCuts.shifted(boundedRow, lp: illBounded.lp, basis: illBounded.basis, x: [0, 0, 1]).get()
        let onX2 = try #require(kept.terms.first { $0.column == 2 })
        #expect(onX2 == term(2, -onBounded.entry, error: ofTheEntry, from: 1, atUpper: true, range: 1001))
        // x₂ free: the same entry, and no bound. It is eliminated, through row 1, and no term
        // is on it.
        let illFree = illModel(lower: -inf, upper: inf, .free)
        let freeRow = try Tableau(lp: illFree.lp, basis: illFree.basis, x: [0, 0, 0]).row(ofBasicColumn: 0)
        #expect(freeRow.structural.first { $0.column == 2 }?.entry == onBounded.entry)
        let withoutX2 = try GomoryCuts.shifted(freeRow, lp: illFree.lp, basis: illFree.basis, x: [0, 0, 0]).get()
        #expect(withoutX2.terms.map(\.column) == [0, 1, 3, 4])

        // And the true zeros of `anEntryThatIsRoundingNoiseIsHandedOut`: x₃ (twice the column
        // of x₀) at its upper bound 1e6, x₄ (four times that of x₂) at its lower bound 0. In
        // the row of x₁ both are noise, and both are terms; what the noise on x₃ does through
        // the bound 1e6 is in β. Row 0 is in [0.3, 9] here, and its logical at 0.3, for a
        // right-hand side with a fraction: the multiplier of row 0 in the row of x₁ is
        // −0.41 / 0.446 (a cofactor of B over its determinant), so that without the noise β is
        // −0.3·0.41 / 0.446.
        let b: [[Double]] = [[0.8, 0.2, 0.8], [0.5, 0.8, 0.4], [0.1, 0.2, 0.9]]
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: b.map { $0 + [2 * $0[0], 4 * $0[2]] }, rl: [0.3, 0, 0], ru: [9, 9, 9],
            xl: [0, 0, 0, 0, 0], xu: [9, 9, 9, 1e6, 9], integer: [])
        let status: [BasisStatus] = [.basic, .basic, .basic, .atUpper, .atLower, .atLower, .atLower, .atLower]
        let basis = Basis(status: status, basic: [0, 1, 2])
        let rowOfX1 = try Tableau(lp: lp, basis: basis, x: [0, 0, 0, 1e6, 0]).row(ofBasicColumn: 1)
        let onX3 = try #require(rowOfX1.structural.first { $0.column == 3 })
        let onX4 = try #require(rowOfX1.structural.first { $0.column == 4 })
        let onS0 = try #require(rowOfX1.logical.first { $0.row == 0 })
        try #require(onX3.entry != 0 && abs(onX3.entry) <= 1e-14 && abs(onX4.entry) <= 1e-14)
        #expect(abs(onS0.entry - 0.41 / 0.446) <= 1e-12)
        let ofX1 = try GomoryCuts.shifted(rowOfX1, lp: lp, basis: basis, x: [0, 0, 0, 1e6, 0]).get()
        let terms = ofX1.terms.filter { $0.column == 3 || $0.column == 4 }
        #expect(terms.map(\.coefficient) == [-onX3.entry, onX4.entry])
        #expect(terms.map(\.error) == [onX3, onX4].map { Tableau.sumUpward(abs($0.low), $0.error) })
        // 1e6 times the noise is 1e-10 and more of the right-hand side: it is there.
        #expect(abs(onX3.entry) * 1e6 > 1e-11)
        #expect(abs(ofX1.fraction - (1 - 0.3 * 0.41 / 0.446 - onX3.entry * 1e6)) <= 1e-13)
        // To the last digit, by a measured sum of the test's own: the two products that are
        // not 0, x₃'s at 1e6 and the logical's at 0.3, and the error of x₃'s entry at 1e6.
        let byHand = measuredRightHandSide(
            [(onX3.entry, 1e6), (onX3.low, 1e6), (onS0.entry, 0.3), (onS0.low, 0.3)],
            entryError: Tableau.productUpward(onX3.error, 1e6))
        #expect(ofX1.fraction == byHand.fraction && ofX1.valueError == byHand.valueError, "\(ofX1.valueError), \(byHand)")
        #expect(onX3.error > 0 && ofX1.valueError >= Tableau.productUpward(onX3.error, 1e6))
    }

    @Test func theErrorOfTheRightHandSideCoversAnUnderflowAndIsSummedUpward() throws {
        let tiny = Double.leastNonzeroMagnitude
        /// The shift of a row with entries (entry, error) on x₁ and x₂ alone (x₁ at lower, x₂
        /// at upper), with the bounds given for the two, and −1.125 on the logical of row 0,
        /// at its bound 2: β is 2.25 and what the two columns add, and nothing but they adds
        /// to its error.
        func shift(
            _ onX1: (entry: Double, error: Double), at lower: Double, _ onX2: (entry: Double, error: Double)? = nil,
            at upper: Double = 4
        ) throws -> GomoryCuts.Shifted {
            let (lp, basis) = shiftModel(xl: [0, lower, -2, 0, 2.5, 0], xu: [10, max(lower, 6), upper, 3, 2.5, 10])
            var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = [(1, onX1.entry, 0, onX1.error)]
            if let onX2 { structural.append((2, onX2.entry, 0, onX2.error)) }
            let row = Tableau.Row(structural: structural, logical: [(0, -1.125, 0, 0)], basicColumn: 0, value: 99)
            return try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [0, lower, upper, 3, 2.5, 0]).get()
        }
        // An exact entry of 2⁻⁶⁰⁰ at the bound 2⁻⁶⁰⁰: the product, 2⁻¹²⁰⁰, is 0 in doubles and
        // that part of the right-hand side is not. It is a term that rounded, with the bound
        // of what a product below the normal range loses, 2⁻¹⁰⁷⁴ (counted for a whole step).
        let underflowed = try shift((0x1p-600, 0), at: 0x1p-600)
        #expect(underflowed.fraction == 0.25 && underflowed.valueError == tiny)
        #expect(underflowed.terms.first == term(1, 0x1p-600, from: 0x1p-600, range: 6))
        // A product that is subnormal has it too, though it is exact: below 2⁻⁹⁶⁸ its
        // remainder proves nothing. And the product itself, 2⁻¹⁰⁷⁰, is in the low part of β,
        // which the fraction cannot hold beside 0.25: what it rounds away there is measured,
        // and is in the error as well.
        let subnormal = try shift((0x1p-540, 0), at: 0x1p-530)
        #expect(subnormal.fraction == 0.25 && subnormal.valueError == 0x1p-1070 + tiny)
        // A zero factor is another matter: no term of the sum, and no error.
        let atZero = try shift((0x1p-600, 0), at: 0)
        #expect(atZero.fraction == 0.25 && atZero.valueError == 0)
        // An entry of 0 with the error 2⁻¹⁰⁷⁴ at 0.5: its part of the error is 2⁻¹⁰⁷⁵, which is
        // 0 to nearest. Upward it is 2⁻¹⁰⁷⁴.
        #expect(tiny * 0.5 == 0)
        let cancelled = try shift((0, tiny), at: 0.5)
        #expect(cancelled.fraction == 0.25 && cancelled.valueError == tiny)

        // Upward in the normal range as well, each sum and each product of the error. The
        // entries are 0 here, so that the error is that of the entries alone.
        // A product: 0.1·0.3 is 0.03 to nearest, below the product of the two doubles.
        let product = try shift((0, 0.1), at: 0.3)
        #expect(0.1 * 0.3 == 0.03)
        #expect(product.valueError == (0.03).nextUp)
        // The sum over the entries, 0.7·1 + 0.1·1: 0.7999999999999999 to nearest, 0.8 upward.
        let sum = try shift((0, 0.7), at: 1, (0, 0.1), at: 1)
        #expect(0.7 + 0.1 == 0.7999999999999999)
        #expect(sum.valueError == 0.8)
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
        // bound the term is measured from that decides. x, from its lower bound 0, and y, at
        // its lower bound 0, are integer in both.
        let lp = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [0.5], ru: [7], integer: [0, 1])
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, true])
        let row = Tableau.Row(structural: [(0, 1, 0, 0), (1, 1.5, 0, 0)], logical: [(0, -0.5, 0, 0)], basicColumn: 0, value: 99)
        let atUpper = try GomoryCuts.shifted(
            row, lp: lp, basis: Basis(status: [.basic, .atLower, .atUpper], basic: [0]), x: [0, 0]).get()
        #expect(atUpper.terms.map(\.column) == [0, 1, 2] && atUpper.terms.map(\.isInteger) == [true, true, true])
        #expect(atUpper.terms.map(\.coefficient) == [1, 1.5, 0.5] && atUpper.fraction == 0.5)
        let atLower = try GomoryCuts.shifted(
            row, lp: lp, basis: Basis(status: [.basic, .atLower, .atLower], basic: [0]), x: [0, 0]).get()
        #expect(atLower.terms.map(\.column) == [0, 1, 2] && atLower.terms.map(\.isInteger) == [true, true, false])
        #expect(atLower.terms.map(\.coefficient) == [1, 1.5, -0.5] && atLower.fraction == 0.25)
        // A flag handed in as `false` is what is used: the term at upper is then continuous.
        let unflagged = try GomoryCuts.shifted(
            row, lp: lp, basis: Basis(status: [.basic, .atLower, .atUpper], basic: [0]), x: [0, 0],
            integer: [true, true, false]).get()
        #expect(unflagged.terms.map(\.isInteger) == [true, true, false])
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
        let row = Tableau.Row(
            structural: [(1, 0.5, 0, 0)], logical: [(0, -0.75, 0, 0), (1, 0.125, 0, 0), (2, 0.25, 0, 0)], basicColumn: 0,
            value: 99)
        let x: [Double] = [0, 0, 0, 0]
        // With the flags of the problem: rows 0 and 1 are integer rows, at the integral bounds
        // 7 and −3; row 2 has the coefficient 0.5.
        let (lp, basis) = integerRowModel()
        #expect(GomoryCuts.integerFlags(of: lp) == [true, true, true, true, true, true, false])
        let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: x).get()
        // Column, a′, at upper, integer, error.
        #expect(parts(shifted.terms) == [[1, 0.5, 0, 1, 0], [4, 0.75, 1, 1, 0], [5, 0.125, 0, 1, 0], [6, -0.25, 1, 0, 0]])
        #expect(shifted.terms.map(\.bound) == [0, 7, -3, 4])
        // β = 0.75·7 + 0.125·3 − 0.25·4 = 4.625.
        #expect(shifted.fraction == 0.625 && shifted.valueError == 0)
        // Handing in the flags of the problem is the same thing.
        let handed = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: x, integer: GomoryCuts.integerFlags(of: lp)).get()
        #expect(handed.terms == shifted.terms)
        // Row 0 at the bound 6.5: the flag of its logical is what it was, the term is
        // continuous (the bound it is measured from is not an integer), the rest is as before.
        let half = integerRowModel(ru: [6.5, .infinity, 4])
        #expect(GomoryCuts.integerFlags(of: half.lp) == GomoryCuts.integerFlags(of: lp))
        let atHalf = try GomoryCuts.shifted(row, lp: half.lp, basis: half.basis, x: x).get()
        #expect(atHalf.terms.map(\.column) == [1, 4, 5, 6])
        #expect(atHalf.terms.map(\.isInteger) == [true, false, true, false])
        // Row 0 at its integral upper bound with a lower bound that is not one: integer, the
        // other bound has no part in t = 7 − s. And row 1 at −3 with an upper bound of 2.5.
        let other = integerRowModel(rl: [0.5, -3, -.infinity], ru: [7, 2.5, 4])
        let atOther = try GomoryCuts.shifted(row, lp: other.lp, basis: other.basis, x: x).get()
        #expect(atOther.terms.map(\.isInteger) == [true, true, true, false])
        // x₂ continuous: row 0, which has it, is continuous; row 1, which does not, is not.
        let mixed = integerRowModel(integer: [0, 1, 3])
        #expect(GomoryCuts.integerFlags(of: mixed.lp) == [true, true, false, true, false, true, false])
        let atMixed = try GomoryCuts.shifted(row, lp: mixed.lp, basis: mixed.basis, x: x).get()
        #expect(atMixed.terms.map(\.isInteger) == [true, false, true, false])
    }

    // MARK: The formula (CUT-05.4; upward since CUT-05.15)

    @Test func gammaForIntegerColumnsMatchesTheFormula() throws {
        // f ≤ f₀: f / f₀. a′ = 1.25 has f = 0.25.
        #expect(GomoryCuts.gammaUpward(integer: 1.25, f0: 0.5) == 0.5)
        // f > f₀: (1 − f) / (1 − f₀). a′ = 0.75 has 1 − f = 0.25.
        #expect(GomoryCuts.gammaUpward(integer: 0.75, f0: 0.5) == 0.5)
        let seventh = try #require(GomoryCuts.gammaUpward(integer: 0.9, f0: 0.3))
        #expect(abs(seventh - 1.0 / 7) <= 1e-12)
        // The two denominators are not the same number: 0.25 / 0.75 and 0.125 / 0.75, where
        // the other denominator would give 1 and 0.5.
        let third = try #require(GomoryCuts.gammaUpward(integer: 1.25, f0: 0.75))
        let sixth = try #require(GomoryCuts.gammaUpward(integer: 1.875, f0: 0.25))
        #expect(abs(third - 1.0 / 3) <= 1e-15 && abs(sixth - 1.0 / 6) <= 1e-15)
        // At f = f₀ the two branches meet in 1.
        #expect(GomoryCuts.gammaUpward(integer: 0.25, f0: 0.25) == 1 && GomoryCuts.gammaUpward(integer: 2.5, f0: 0.5) == 1)
        // The fraction is measured from the floor, for a negative coefficient too: −2.25 has
        // f = 0.75 and −0.75 has f = 0.25, not −0.25 and −0.75.
        #expect(GomoryCuts.gammaUpward(integer: -2.25, f0: 0.5) == 0.5)
        #expect(GomoryCuts.gammaUpward(integer: -0.75, f0: 0.5) == 0.5)
        // 0.75 / 0.875 is not a double: the quotient to nearest, or the next one.
        let sixSevenths = try #require(GomoryCuts.gammaUpward(integer: -1.75, f0: 0.125))
        #expect(sixSevenths >= 0.75 / 0.875 && sixSevenths <= (0.75 / 0.875).nextUp)
        // A coefficient in (0, 0.5) above f₀: the complement 1 − a′ is the one that rounds.
        let fourFifths = try #require(GomoryCuts.gammaUpward(integer: 0.4, f0: 0.25))
        #expect(abs(fourFifths - 0.8) <= 1e-15)

        // Just below an integer the fraction rounds to 1.0 and `1 − f` would be 0: the
        // complement comes from the integer above, and γ is 1e-17 / 0.5, not 0.
        let tiny = Double.leastNonzeroMagnitude
        #expect(-1e-17 - (-1e-17).rounded(.down) == 1)
        #expect(GomoryCuts.gammaUpward(integer: -1e-17, f0: 0.5) == 2e-17)
        // (A quotient whose product with its divisor is below 2⁻⁹⁶⁸ is stepped up without
        // asking: its remainder proves nothing.)
        #expect(GomoryCuts.gammaUpward(integer: -1e-300, f0: 0.5) == (2e-300).nextUp)
        #expect(GomoryCuts.gammaUpward(integer: 3 - 0x1p-51, f0: 0.5) == 0x1p-50)
        // Nor from `1 − f` where f is not yet 1.0: −5·2⁻⁵⁵ has the fraction 1 − 2⁻⁵³ in doubles
        // (1 − 1.25·2⁻⁵³, rounded), so `1 − f` is 2⁻⁵³ where the complement is 1.25·2⁻⁵³: a γ of
        // 2⁻⁵² in place of 5·2⁻⁵⁴, low by a fifth.
        let justBelow: Double = -5 * 0x1p-55
        #expect(justBelow - justBelow.rounded(.down) == (1.0).nextDown)
        #expect(GomoryCuts.gammaUpward(integer: justBelow, f0: 0.5) == 5 * 0x1p-54)
        // Where the fraction would round onto f₀ from above, it is rounded upward, past it:
        // the double after −0.25 has the fraction 0.75 + 2⁻⁵⁵, which is 0.75 to nearest and
        // the double above 0.75 upward. The branch above f₀ is taken, and it gives the exact
        // γ, (0.25 − 2⁻⁵⁵) / 0.25 = 1 − 2⁻⁵³. (To nearest the formula gave 1 here.)
        #expect(GomoryCuts.gammaUpward(integer: -(0.25).nextDown, f0: 0.75) == (1.0).nextDown)
        // Below the normal range a quotient is a multiple of 2⁻¹⁰⁷⁴, and is stepped up without
        // asking: 2⁻¹⁰⁷⁴ / 0.67 is 1.49·2⁻¹⁰⁷⁴ and comes back as 2·2⁻¹⁰⁷⁴ (to nearest it was
        // 2⁻¹⁰⁷⁴, low by a third); one that is exact there is stepped up as well.
        #expect(GomoryCuts.gammaUpward(integer: tiny, f0: 0.67) == 2 * tiny)
        #expect(GomoryCuts.gammaUpward(integer: tiny, f0: 0.5) == 3 * tiny)
        #expect(GomoryCuts.gammaUpward(integer: -tiny, f0: 0.75) == 5 * tiny)
        // Just above one, f is the distance and γ = f / f₀.
        #expect(GomoryCuts.gammaUpward(integer: 0x1p-60, f0: 0.5) == 0x1p-59)
        #expect(GomoryCuts.gammaUpward(integer: 3 + 0x1p-50, f0: 0.25) == 0x1p-48)

        // An integer coefficient has γ = 0, and not −0: every double from 2⁵² on is one.
        for a: Double in [0, -0.0, 1, -1, 7, -7, 0x1p52, 0x1p53 + 2, -0x1p60, .greatestFiniteMagnitude] {
            let gamma = try #require(GomoryCuts.gammaUpward(integer: a, f0: 0.3), "\(a)")
            #expect(gamma == 0 && gamma.sign == .plus, "\(a)")
        }

        // γ depends on the fraction alone, and it is the smaller of the two quotients (f ≤ f₀
        // says which one that is). Dyadic numbers: f and 1 − f are exact on both sides, and a
        // quotient that is not a double is the one to nearest or the next.
        for f0 in [0.125, 0.25, 0.5, 0.75, 0.875] {
            for f in [0.0625, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 0.9375] {
                let smaller = min(f / f0, (1 - f) / (1 - f0))
                for k in -3...3 {
                    let gamma = try #require(GomoryCuts.gammaUpward(integer: Double(k) + f, f0: f0))
                    #expect(gamma >= smaller && gamma <= smaller.nextUp, "\(k) + \(f), f₀ = \(f0)")
                }
            }
        }
        // The same on numbers that are not dyadic, over the range of f₀: the smaller quotient,
        // each from its own numerator (the complement from the integer above, not from f).
        // Within 4 roundings of its size on these 1,302 inputs. That is what they give, not a
        // bound of the function: every operation is upward and allows more in general
        // (a = 0.4868336249948721 at f₀ = 0.3938463740786398 is 2.17 units in the last place
        // above the exact γ where the reference to nearest is 1.83 below). That γ is never
        // below the exact one is measured without a quotient in
        // `everyOperationOfGammaIsRoundedTowardTheWeakerCut`. Never 0, never above 1.
        let u = Double.ulpOfOne / 2
        for f0 in stride(from: 0.01, through: 0.99, by: 0.07) {
            for a in stride(from: -2.95, through: 2.95, by: 0.0625 + 0.001) {
                let gamma = try #require(GomoryCuts.gammaUpward(integer: a, f0: f0))
                let (f, complement) = (a - a.rounded(.down), a.rounded(.up) - a)
                let smaller = min(f / f0, complement / (1 - f0))
                #expect(gamma >= smaller * (1 - 4 * u) && gamma <= smaller * (1 + 4 * u), "\(a), f₀ = \(f0)")
                #expect(gamma > 0 && gamma <= 1, "\(a), f₀ = \(f0)")
            }
        }

        // No γ from a fraction that is not strictly between 0 and 1, or from a coefficient
        // that is not finite.
        for f0: Double in [0, -0.0, 1, -0.25, 1.5, .nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gammaUpward(integer: 1.25, f0: f0) == nil, "f₀ = \(f0)")
        }
        for a in [Double.nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gammaUpward(integer: a, f0: 0.5) == nil, "\(a)")
        }
        // The ends of the range `gomoryFraction` hands out are inside.
        #expect(
            GomoryCuts.gammaUpward(integer: 0.5, f0: 0.01 - 1e-9) != nil
                && GomoryCuts.gammaUpward(integer: 0.5, f0: 0.99 + 1e-9) != nil)
    }

    // MARK: The formula for a continuous column (CUT-05.5; upward since CUT-05.15)

    @Test func gammaForContinuousColumnsMatchesTheFormula() throws {
        // a′ ≥ 0: a′ / f₀. a′ < 0: −a′ / (1 − f₀). 0.6 / 0.25 and 0.6 / 0.75: each divisor on
        // the other side gives the other number, and the sign kept gives a negative one.
        let positive = try #require(GomoryCuts.gammaUpward(continuous: 0.6, f0: 0.25))
        let negative = try #require(GomoryCuts.gammaUpward(continuous: -0.6, f0: 0.25))
        #expect(abs(positive - 2.4) <= 1e-12 && abs(negative - 0.8) <= 1e-12)
        // Exactly, on dyadic numbers.
        #expect(GomoryCuts.gammaUpward(continuous: 0.75, f0: 0.25) == 3 && GomoryCuts.gammaUpward(continuous: -0.75, f0: 0.25) == 1)
        #expect(GomoryCuts.gammaUpward(continuous: 0.375, f0: 0.75) == 0.5 && GomoryCuts.gammaUpward(continuous: -0.375, f0: 0.75) == 1.5)
        #expect(GomoryCuts.gammaUpward(continuous: 3, f0: 0.5) == 6 && GomoryCuts.gammaUpward(continuous: -3, f0: 0.5) == 6)
        // No fraction is taken. An integer coefficient is a coefficient like any other, where
        // the integer formula has 0; and γ goes above 1, where the integer formula stops.
        #expect(GomoryCuts.gammaUpward(continuous: 2, f0: 0.25) == 8 && GomoryCuts.gammaUpward(integer: 2, f0: 0.25) == 0)
        #expect(GomoryCuts.gammaUpward(continuous: -2, f0: 0.75) == 8 && GomoryCuts.gammaUpward(integer: -2, f0: 0.75) == 0)
        #expect(GomoryCuts.gammaUpward(continuous: 1.25, f0: 0.5) == 2.5 && GomoryCuts.gammaUpward(integer: 1.25, f0: 0.5) == 0.5)

        // A zero of either sign gives +0, whatever f₀: −0.0 is on the side of `a′ ≥ 0`, and
        // −0.0 / f₀ is −0.0.
        for f0 in [0.01, 0.25, 0.5, 0.75, 0.99] {
            for zero: Double in [0, -0.0] {
                let gamma = try #require(GomoryCuts.gammaUpward(continuous: zero, f0: f0), "f₀ = \(f0)")
                #expect(gamma == 0 && gamma.sign == .plus, "a zero with the sign \(zero.sign), f₀ = \(f0)")
            }
        }
        // Nothing else comes out as zero: the divisor is at most 1, so γ is at least the
        // magnitude. Below the normal range the quotient is a multiple of 2⁻¹⁰⁷⁴ and is stepped
        // up without asking, where it is exact too: 2⁻¹⁰⁷⁴ / 0.67 is 1.49·2⁻¹⁰⁷⁴ and comes back
        // as 2·2⁻¹⁰⁷⁴ (to nearest it was 2⁻¹⁰⁷⁴, below the quotient).
        let tiny = Double.leastNonzeroMagnitude
        #expect(GomoryCuts.gammaUpward(continuous: tiny, f0: 0.5) == 3 * tiny && GomoryCuts.gammaUpward(continuous: -tiny, f0: 0.75) == 5 * tiny)
        #expect(GomoryCuts.gammaUpward(continuous: tiny, f0: 0.99) == 2 * tiny && GomoryCuts.gammaUpward(continuous: -tiny, f0: 0.01) == 2 * tiny)
        #expect(GomoryCuts.gammaUpward(continuous: tiny, f0: 0.67) == 2 * tiny)
        #expect(GomoryCuts.gammaUpward(continuous: -1e-17, f0: 0.5) == 2e-17)
        // The same for a quotient whose product with its divisor is below 2⁻⁹⁶⁸.
        #expect(GomoryCuts.gammaUpward(continuous: 1e-300, f0: 0.5) == (2e-300).nextUp)

        // Over the range of f₀, on numbers that are not dyadic: γ times the divisor of its
        // side gives the coefficient back, within 4 roundings of its size on these inputs
        // (upward operations allow more in general); and γ is at least the magnitude.
        let u = Double.ulpOfOne / 2
        for f0 in stride(from: 0.01, through: 0.99, by: 0.07) {
            for a in stride(from: -2.95, through: 2.95, by: 0.0625 + 0.001) {
                let gamma = try #require(GomoryCuts.gammaUpward(continuous: a, f0: f0))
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
                    let continuous = try #require(GomoryCuts.gammaUpward(continuous: a, f0: f0))
                    let integer = try #require(GomoryCuts.gammaUpward(integer: a, f0: f0))
                    #expect(integer <= continuous, "\(a), f₀ = \(f0)")
                }
            }
        }
        // Where the two formulas to nearest came out in the wrong order they agree: the
        // double after −0.25 has the fraction 0.75 + 2⁻⁵⁵, which is rounded upward, past
        // f₀ = 0.75, and both give (0.25 − 2⁻⁵⁵) / 0.25 = 1 − 2⁻⁵³.
        let flip = -(0.25).nextDown
        #expect(GomoryCuts.gammaUpward(integer: flip, f0: 0.75) == (1.0).nextDown)
        #expect(GomoryCuts.gammaUpward(continuous: flip, f0: 0.75) == (1.0).nextDown)

        // A quotient that overflows is no coefficient: `nil`, not ∞. One that fits is given.
        let greatest = Double.greatestFiniteMagnitude
        #expect(1e308 / 0.01 == .infinity)
        #expect(GomoryCuts.gammaUpward(continuous: 1e308, f0: 0.01) == nil && GomoryCuts.gammaUpward(continuous: -1e308, f0: 0.99) == nil)
        #expect(GomoryCuts.gammaUpward(continuous: greatest, f0: 0.5) == nil && GomoryCuts.gammaUpward(continuous: -greatest, f0: 0.5) == nil)
        #expect(GomoryCuts.gammaUpward(continuous: greatest / 2, f0: 0.5) == greatest)
        #expect(GomoryCuts.gammaUpward(continuous: 1e308, f0: 0.99) != nil && GomoryCuts.gammaUpward(continuous: -1e308, f0: 0.01) != nil)
        // No γ from a fraction that is not strictly between 0 and 1, on either side and at
        // zero, or from a coefficient that is not finite.
        for f0: Double in [0, -0.0, 1, -0.25, 1.5, .nan, .infinity, -.infinity] {
            for a in [0.6, -0.6, 0] { #expect(GomoryCuts.gammaUpward(continuous: a, f0: f0) == nil, "\(a), f₀ = \(f0)") }
        }
        for a in [Double.nan, .infinity, -.infinity] {
            #expect(GomoryCuts.gammaUpward(continuous: a, f0: 0.5) == nil, "\(a)")
        }
        // The ends of the range `gomoryFraction` hands out are inside.
        #expect(
            GomoryCuts.gammaUpward(continuous: 0.5, f0: 0.01 - 1e-9) != nil
                && GomoryCuts.gammaUpward(continuous: -0.5, f0: 0.99 + 1e-9) != nil)
    }

    // MARK: The cut of a row (CUT-05.6; on the row of every column since CUT-05.15)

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

    /// Whether the coefficients of a row's terms are these, to the last digit: column, γ and
    /// the side its t is measured from.
    private func sameTerms(
        _ terms: [(term: GomoryCuts.Shifted.Term, gamma: Double)], _ expected: [(column: Int32, gamma: Double, atUpper: Bool)]
    ) -> Bool {
        terms.count == expected.count
            && zip(terms, expected).allSatisfy {
                $0.term.column == $1.column && $0.gamma == $1.gamma && $0.term.atUpper == $1.atUpper
            }
    }

    /// The reason a row has no coefficients; `nil` when it has them.
    private func refusal(
        _ result: Result<[(term: GomoryCuts.Shifted.Term, gamma: Double)], GomoryCuts.Refusal>
    ) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }

    /// The coefficient of every term of a hand-built row of `shiftModel` with x₁ (integer) at
    /// a lower bound of 0 and x₂ (continuous) at an upper bound of 0, before the small terms
    /// are settled: `structural`, each entry with its error and no low part, and `onLogical`
    /// on the logical of row 0, which is continuous and at its bound 2.
    private func coefficients(
        _ structural: [(column: Int32, entry: Double, error: Double)], onLogical: Double? = -1.125
    ) -> Result<[(term: GomoryCuts.Shifted.Term, gamma: Double)], GomoryCuts.Refusal> {
        let (lp, basis) = shiftModel(xl: [0, 0, -2, 0, 2.5, 0], xu: [10, 6, 0, 3, 2.5, 10])
        let row = Tableau.Row(
            structural: structural.map { ($0.column, $0.entry, 0, $0.error) },
            logical: onLogical.map { [(0, $0, 0, 0)] } ?? [], basicColumn: 0, value: 99)
        return GomoryCuts.shifted(row, lp: lp, basis: basis, x: [0, 0, 0, 3, 2.5, 0]).flatMap { GomoryCuts.coefficients(of: $0) }
    }

    @Test func theTextbookExampleGivesItsCut() throws {
        let (lp, basis, x) = textbookExample()
        #expect(abs(x[0] - 1.3) <= 1e-12 && abs(x[1] - 3.3) <= 1e-12)
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        // Both rows have the fraction 0.3. The slacks are integers (integer rows of integer
        // columns, at integer bounds), so both take the formula for an integer t, and both
        // rows give the same cut. On t₀ the coefficients −0.2 and 0.8 have the fraction 0.8,
        // above f₀: (1 − 0.8) / (1 − 0.3) = 2/7. On t₁ the fraction 0.1 is below f₀:
        // 0.1 / 0.3 = 1/3. The published cut is (2/7)·t₀ + (1/3)·t₁ ≥ 1; with t₀ = 2 + x₀ − x₁
        // and t₁ = 17 − 8x₀ − 2x₁ that is 5x₀ + 2x₁ ≤ 11. The cut of the row is that one to the
        // rounding of its numbers: the two basic columns are columns of the row, each with
        // what its sum gives beside 1 or 0, and what that leaves in the cut is a term at the
        // floor or a part of the relaxation.
        for j in 0..<2 {
            let row = tableau.row(ofBasicColumn: j)
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x).get()
            #expect(abs(cut.fraction - 0.3) <= 1e-12, "the row of x\(j)")
            #expect(cut.valueError >= 0 && cut.valueError <= 1e-12 && cut.relaxation <= 1e-4, "the row of x\(j)")
            let onT0 = try #require(cut.terms.first { $0.column == 2 }, "the row of x\(j)")
            let onT1 = try #require(cut.terms.first { $0.column == 3 }, "the row of x\(j)")
            #expect(onT0.atUpper && onT0.bound == 2 && abs(onT0.gamma - 2.0 / 7) <= 1e-9, "the row of x\(j)")
            #expect(onT1.atUpper && onT1.bound == 17 && abs(onT1.gamma - 1.0 / 3) <= 1e-9, "the row of x\(j)")
            // Whatever else is in the cut is on a basic column and is small.
            for term in cut.terms where term.column < 2 { #expect(term.gamma <= 1e-6, "the row of x\(j): \(term)") }
            // It holds at every integer point of the example, with next to nothing to spare
            // at (1, 3), and the LP optimum, where both slacks are 0, has a left side that the
            // small terms alone make.
            var points = 0
            for x0 in 0...10 {
                for x1 in 0...10 {
                    let (t0, t1) = (2 - Double(x1 - x0), 17 - Double(8 * x0 + 2 * x1))
                    guard t0 >= 0, t1 >= 0 else { continue }
                    points += 1
                    let left = leftSide(ofTheCut: cut, lp: lp, at: [Double(x0), Double(x1)])
                    #expect(left >= 1 - cut.relaxation - 1e-12, "(\(x0), \(x1)) in the row of x\(j)")
                    if (x0, x1) == (1, 3) { #expect(left <= 1 + 1e-4) }
                }
            }
            #expect(points == 8)
            #expect(leftSide(ofTheCut: cut, lp: lp, at: x) <= 1e-4, "the row of x\(j)")
        }
        // The flags are the caller's to hand in. With every column flagged continuous the
        // slack t₀ takes the other formula: in the row of x₁, 0.8 / 0.3 = 8/3 (a weaker cut;
        // in the row of x₀ its entry is negative and both formulas give 2/7).
        let rowOfX1 = tableau.row(ofBasicColumn: 1)
        let unflagged = try GomoryCuts.gomoryRow(rowOfX1, lp: lp, basis: basis, x: x, integer: [false, false, false, false]).get()
        let weaker = try #require(unflagged.terms.first { $0.column == 2 })
        let same = try #require(unflagged.terms.first { $0.column == 3 })
        #expect(abs(weaker.gamma - 8.0 / 3) <= 1e-9 && abs(same.gamma - 1.0 / 3) <= 1e-9)

        // A free nonbasic column with an entry in the row is eliminated, and the cut is that
        // of the row that is left. The example with a third column, free, in row 0: through
        // row 0 the multiplier of that row goes, and what is left of either tableau row is
        // 0.1 times row 1, `0.8·x₀ + 0.2·x₁ − 0.1·s₁ = 0`, whose right-hand side is 1.7.
        let free = denseMIP(
            c: [5.5, 2.1, 0], rows: [[-1, 1, 1], [8, 2, 0]], rl: [-.infinity, -.infinity], ru: [2, 17],
            xl: [0, 0, -.infinity], xu: [10, 10, .infinity], integer: [0, 1], sense: .maximize)
        let freeBasis = Basis(status: [.basic, .basic, .free, .atUpper, .atUpper], basic: [0, 1])
        let freeTableau = try Tableau(lp: free, basis: freeBasis, x: x + [0])
        for j in 0..<2 {
            let row = freeTableau.row(ofBasicColumn: j)
            #expect(row.structural.contains { $0.column == 2 && $0.entry != 0 })
            let cut = try GomoryCuts.gomoryRow(row, lp: free, basis: freeBasis, x: x + [0]).get()
            #expect(abs(cut.fraction - 0.7) <= 1e-12 && !cut.terms.contains { $0.column == 2 }, "the row of x\(j)")
            // Valid at every integer point of this problem, wherever the free column is.
            for x0 in 0...2 {
                for x1 in 0...10 where 8 * x0 + 2 * x1 <= 17 {
                    for x2 in [-30, 1.5 + Double(x0 - x1), 2 + Double(x0 - x1)] {
                        let left = leftSide(ofTheCut: cut, lp: free, at: [Double(x0), Double(x1), x2])
                        #expect(left >= 1 - cut.relaxation - 1e-12, "(\(x0), \(x1), \(x2)) in the row of x\(j)")
                    }
                }
            }
        }
        // A fraction outside the range: no cut. With the second row ≤ 24 the point is (2, 4),
        // to the rounding of its sums; with ≤ 17.05 the fractions are 0.305, and there is one.
        let (integral, integralBasis, corner) = textbookExample(ru: [2, 24])
        #expect(abs(corner[0] - 2) <= 1e-12 && abs(corner[1] - 4) <= 1e-12)
        let integralTableau = try Tableau(lp: integral, basis: integralBasis, x: corner)
        let (near, nearBasis, nearPoint) = textbookExample(ru: [2, 17.05])
        let nearTableau = try Tableau(lp: near, basis: nearBasis, x: nearPoint)
        for j in 0..<2 {
            let row = integralTableau.row(ofBasicColumn: j)
            #expect(refusal(GomoryCuts.gomoryRow(row, lp: integral, basis: integralBasis, x: corner)) == .fraction, "the row of x\(j)")
            let nearRow = nearTableau.row(ofBasicColumn: j)
            let nearCut = try GomoryCuts.gomoryRow(nearRow, lp: near, basis: nearBasis, x: nearPoint).get()
            #expect(abs(nearCut.fraction - 0.305) <= 1e-12, "the row of x\(j)")
        }

        // The fraction is that of the right-hand side, not of the point. The one-row model of
        // `theRightHandSideComesFromTheBounds`: x₀ integer in [0, 10] basic, the row
        // 0.01·x₀ ≥ 0.005 at lower, so that x₀ − 100·s₀ = 0 and β = 0.5, f₀ = 0.5; the engine's
        // point is at 0.49999. The cut is 200·t ≥ 1 with t = 0.01·x₀ − 0.005, which holds at
        // x₀ = 1, a feasible point, with nothing to spare.
        let one = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let oneBasis = Basis(status: [.basic, .atLower], basic: [0])
        let oneRow = try Tableau(lp: one, basis: oneBasis, x: [0.49999]).row(ofBasicColumn: 0)
        #expect(oneRow.value == 0.49999)
        let oneCut = try GomoryCuts.gomoryRow(oneRow, lp: one, basis: oneBasis, x: [0.49999]).get()
        #expect(abs(oneCut.fraction - 0.5) <= 1e-12 && oneCut.valueError <= 1e-12)
        let onTheLogical = try #require(oneCut.terms.first { $0.column == 1 })
        #expect(!onTheLogical.atUpper && onTheLogical.bound == 0.005 && abs(onTheLogical.gamma - 200) <= 1e-9)
        #expect(leftSide(ofTheCut: oneCut, lp: one, at: [1]) >= 1 - oneCut.relaxation - 1e-12)
        let t = 0.01 * 1 - 0.005
        #expect(onTheLogical.gamma * t >= 1 - 1e-12)
        // With the fraction of the point, 0.49999, the coefficient would be 100 / 0.50001 and
        // the cut violated at x₀ = 1 by 2e-5.
        let fromThePoint = try #require(GomoryCuts.gammaUpward(continuous: -100, f0: 0.49999))
        #expect(fromThePoint * t < 1 - 1e-5)
    }

    @Test func theRaisedCoefficientCoversTheEntrysRounding() throws {
        // `shiftModel` with x₁ (integer) at a lower bound of 0 and x₂ (continuous) at an upper
        // bound of 0: an entry on either moves no right-hand side. That is set by the
        // logical of row 0 alone, at its bound 2: an entry of −1.125 gives β = 2.25.
        // Entries on a grid of 1/64 over [−3, 3], so that every integer and every fraction
        // equal to f₀ is met and crossed, and errors from 2⁻³⁰ to a half. The exact entry may
        // be anywhere within the error of the computed one, and the coefficient must be at
        // least its γ: asked at both ends, of the exact γ of the moved entry, without a
        // quotient (`isAtLeastGamma`).
        var asked = 0
        for (onLogical, f0) in [(-1.125, 0.25), (-1.25, 0.5), (-1.375, 0.75)] {
            for step in -192...192 {
                let a = Double(step) / 64
                for error in [0x1p-30, 0x1p-10, 0x1p-6, 0.5] {
                    let terms = try coefficients([(1, a, error), (2, a, error)], onLogical: onLogical).get()
                    try #require(terms.count == 3 && terms.allSatisfy { $0.gamma > 0 })
                    // x₁ at lower has a′ = a and the integer formula; x₂ at upper has a′ = −a
                    // and the continuous one.
                    let (onInteger, onContinuous) = (terms[0], terms[1])
                    try #require(onInteger.term.column == 1 && !onInteger.term.atUpper && onInteger.term.isInteger)
                    try #require(onContinuous.term.column == 2 && onContinuous.term.atUpper && !onContinuous.term.isInteger)
                    for moved in [a - error, a + error] {
                        // `nil` is a comparison the measured sums could not decide: it fails too.
                        let integer = isAtLeastGamma(onInteger.gamma, of: moved, f0: f0, integer: true)
                        let continuous = isAtLeastGamma(onContinuous.gamma, of: -moved, f0: f0, integer: false)
                        #expect(integer == true && continuous == true, "an entry of \(a) moved to \(moved), f₀ = \(f0)")
                        asked += 1
                    }
                }
            }
        }
        #expect(asked == 3 * 385 * 4 * 2)

        // The raise, to the last digit, at f₀ = 0.25, where min(f₀, 1 − f₀) is f₀. No step to
        // the next double is taken beside: every operation is rounded upward, and these are
        // exact.
        // The logical of row 0 is continuous, at lower: 1.125 / 0.75 = 1.5.
        let onLogical: (column: Int32, gamma: Double, atUpper: Bool) = (6, 1.5, false)
        // No error: the formula alone. x₂ with a′ = 0.5 has γ = 2; x₁ with 0.125 has γ = 0.5.
        #expect(sameTerms(try coefficients([(2, -0.5, 0)]).get(), [(2, 2, true), onLogical]))
        #expect(sameTerms(try coefficients([(1, 0.125, 0)]).get(), [(1, 0.5, false), onLogical]))
        // An error of 2⁻²⁰: 2⁻²⁰ / 0.25 = 2⁻¹⁸ more.
        #expect(sameTerms(try coefficients([(2, -0.5, 0x1p-20)]).get(), [(2, 2 + 0x1p-18, true), onLogical]))
        #expect(sameTerms(try coefficients([(1, 0.125, 0x1p-20)]).get(), [(1, 0.5 + 0x1p-18, false), onLogical]))
        // A raise too small to show: at γ = 1 (x₁ with 0.25, the fraction f₀) a raise of 2⁻⁵⁸
        // rounds away to nearest, and the sum upward is what keeps the coefficient above
        // 1 + 2⁻⁵⁸.
        #expect(1 + 0x1p-58 == 1)
        #expect(sameTerms(try coefficients([(1, 0.25, 0x1p-60)]).get(), [(1, (1.0).nextUp, false), onLogical]))
        // An entry of 0 with an error is a term: its coefficient may be anything within it.
        #expect(sameTerms(try coefficients([(2, 0, 0x1p-20)]).get(), [(2, 0x1p-18, true), onLogical]))
        // At f₀ = 0.75 the raise is by 1 − f₀: 2⁻²⁰ / 0.25 again, not 2⁻²⁰ / 0.75. x₂ at upper
        // has a′ = −0.5: 0.5 / (1 − 0.75) = 2.
        let high = try coefficients([(2, 0.5, 0x1p-20)], onLogical: -1.375).get()
        #expect(high.count == 2 && high.first?.gamma == 2 + 0x1p-18)
    }

    @Test func theCutOfARowCarriesItsFractionAndItsError() throws {
        // The model of `theRaisedCoefficientCoversTheEntrysRounding`: x₁ integer at a lower
        // bound of 0, x₂ continuous at an upper bound of 0, x₃ integer at its upper bound 3,
        // x₄ fixed at 2.5, and the logical of row 0, continuous, at its lower bound 2.
        let (lp, basis) = shiftModel(xl: [0, 0, -2, 0, 2.5, 0], xu: [10, 6, 0, 3, 2.5, 10])
        /// The cut of a hand-built row: `structural` as (column, entry, error), and on the
        /// logical of row 0 the entry `onLogical` with the error `logicalError`, which adds
        /// twice itself, its bound being 2, to the error of the right-hand side.
        func cut(
            _ structural: [(column: Int32, entry: Double, error: Double)] = [], onLogical: Double? = -1.125,
            logicalError: Double = 0
        ) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
            let row = Tableau.Row(
                structural: structural.map { ($0.column, $0.entry, 0, $0.error) },
                logical: onLogical.map { [(0, $0, 0, logicalError)] } ?? [], basicColumn: 0, value: 99)
            return GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [0, 0, 0, 3, 2.5, 0])
        }
        /// Column, γ and side of the terms of a cut.
        func terms(_ cut: GomoryCuts.GomoryRow) -> [[Double]] {
            cut.terms.map { [Double($0.column), $0.gamma, $0.atUpper ? 1 : 0] }
        }
        // β = 2.25: the fraction, and no error, the one product being exact. The cut carries
        // its row's basic column.
        let plain = try cut().get()
        let onLogical: [Double] = [6, 1.5, 0]
        #expect(plain.fraction == 0.25 && terms(plain) == [onLogical] && plain.basicColumn == 0)
        #expect(plain.valueError == 0 && plain.dropped == 0 && plain.relaxation == 0)

        // The fraction of a right-hand side in (−0.5, 0) is `1 + β`, which can round, by up
        // to 2⁻⁵⁴. What it rounds away is measured, not assumed. β = −0.25: nothing.
        let exact = try cut(onLogical: 0.125).get()
        #expect(exact.fraction == 0.75 && exact.valueError == 0)
        // The double above −0.5 has the fraction 0.5 + 2⁻⁵⁴, which is 0.5 in doubles: 2⁻⁵⁴ is
        // rounded away, and is the error.
        let rounded = try cut(onLogical: (0.25).nextDown).get()
        #expect(rounded.fraction == 0.5 && rounded.valueError == 0x1p-54)
        // At −0.5, below it and above 0 the fraction is exact as well.
        for (entry, value, f0) in [(0.25, -0.5, 0.5), (0.375, -0.75, 0.25), (1.125, -2.25, 0.75), (-0.125, 0.25, 0.25)] {
            let other = try cut(onLogical: entry).get()
            #expect(other.fraction == f0 && other.valueError == 0, "β = \(value)")
        }

        // An error relaxes the cut and does not cost the row, up to min(f₀, 1 − f₀), where
        // nothing would be left of the cut. At f₀ = 0.5 an error of 0.4 is carried (0.2 on
        // the logical's entry, at the bound 2); at f₀ = 0.25 it leaves no cut.
        let wide = try cut(onLogical: 0.25, logicalError: 0.2).get()
        #expect(wide.fraction == 0.5 && wide.valueError == 0.4 && wide.relaxation >= 0.8 && wide.relaxation < 0.8 + 1e-12)
        #expect(refusal(cut(logicalError: 0.2)) == .trivial)
        // The end, to the last digit: an error of 0.25 exactly, and the double below it.
        #expect(refusal(cut(logicalError: 0.125)) == .trivial)
        let below = try cut(logicalError: (0.125).nextDown).get()
        #expect(below.valueError == (0.25).nextDown && below.relaxation == (1.0).nextDown)

        // An integer coefficient with no error on an integer t is `0·t`: no term. On x₁ at
        // lower and on x₃ at upper (whose bound, 3, moves β by an integer: −3.75 has the
        // fraction 0.25 too).
        #expect(terms(try cut([(1, 2, 0)]).get()) == [onLogical])
        let onX3 = try cut([(3, 2, 0)]).get()
        #expect(onX3.fraction == 0.25 && terms(onX3) == [onLogical])
        // With an error it is one, of the raise alone: 2⁻³⁰ / 0.25.
        let ofTheLogical: (column: Int32, gamma: Double, atUpper: Bool) = (6, 1.5, false)
        #expect(sameTerms(try coefficients([(1, 2, 0x1p-30)]).get(), [(1, 0x1p-28, false), ofTheLogical]))
        // And on a continuous column an integer is a coefficient like any other: x₂ at
        // upper has a′ = −2 and γ = 2 / 0.75, upward.
        let twoOverD = Tableau.quotientUpward(2, 0.75)
        #expect(twoOverD >= 2 / 0.75 && twoOverD <= (2 / 0.75).nextUp)
        #expect(sameTerms(try coefficients([(2, 2, 0)]).get(), [(2, twoOverD, true), ofTheLogical]))
        // No term at all is no cut, and the refusal says so. x₄, fixed at 2.5, with an entry
        // of −0.5 makes β = 1.25 without being a term of the shifted row.
        #expect(refusal(cut([(4, -0.5, 0)], onLogical: nil)) == .noTerm)
        #expect(refusal(cut([(1, 2, 0), (3, -1, 0), (4, -0.5, 0)], onLogical: nil)) == .noTerm)
        // One term, however small, is a cut: the largest term of a row stays.
        let oneTerm = try cut([(1, 2, 0x1p-30), (4, -0.5, 0)], onLogical: nil).get()
        #expect(oneTerm.fraction == 0.25 && terms(oneTerm) == [[1, 0x1p-28, 0]])

        // A term that cannot be given is never left out: the row gives no cut. At f₀ = 0.75
        // (β = 2.75) a negative a′ is divided by 0.25.
        let greatest = Double.greatestFiniteMagnitude
        #expect(try coefficients([(2, 1e307, 0)], onLogical: -1.375).get().count == 2)
        // The quotient overflows: 1e308 / 0.25.
        #expect(refusal(coefficients([(2, 1e308, 0)], onLogical: -1.375)) == .notFinite)
        #expect(refusal(cut([(2, 1e308, 0)], onLogical: -1.375)) == .notFinite)
        // The quotient is the largest double, and is the coefficient: no step is taken past it.
        #expect(GomoryCuts.gammaUpward(continuous: -greatest / 4, f0: 0.75) == greatest)
        #expect(try coefficients([(2, greatest / 4, 0)], onLogical: -1.375).get().first?.gamma == greatest)
        // The raise overflows: an error of 1e308 over 0.25.
        #expect(refusal(coefficients([(2, 1, 1e308)], onLogical: -1.375)) == .notFinite)
    }
}

// MARK: - Gomory: the whole row (group CUT-05, the redesign: CUT-05.7 to CUT-05.16)

extension CutTests {
    // MARK: The dot product to second order (CUT-05.7)

    /// `Tableau.measuredDot` of ρ with one column, every entry of which is stored, a zero too.
    private func measuredDot(_ rho: [Double], _ column: [Double]) -> (value: Double, low: Double, error: Double) {
        let a = SparseCSC(
            rows: Int32(column.count), cols: 1, colStart: [0, column.count],
            rowIndex: column.indices.map { Int32($0) }, values: column)
        return Tableau.measuredDot(rho, column: 0, of: a)
    }

    @Test func theDotProductIsMeasuredToSecondOrder() async throws {
        let (ulp, tiny) = (Double.ulpOfOne, Double.leastNonzeroMagnitude)
        // Every product and the sum exact: the value, and nothing beside it.
        #expect(measuredDot([1, -1], [1, 1]) == (0, 0, 0))
        // 3·fl(1/3) is 1 − 2⁻⁵⁴ and rounds to 1. The doubles add up to 0, and the sum to first
        // order (`firstOrderDot`) can say no more than that the sum is within 8.9e-16 of it. The product's remainder is 2⁻⁵⁴: the
        // exact sum, with nothing lost.
        let third = 1.0 / 3
        #expect(firstOrderDot([1, -third], [1, 3]) == (0, 4 * ulp, false))
        #expect(measuredDot([1, -third], [1, 3]) == (0x1p-54, 0, 0))
        // 1 + 2⁻⁶⁰ rounds to 1: what the sum of the high parts rounds away is the low part.
        #expect(measuredDot([1, 0x1p-60], [1, 1]) == (1, 0x1p-60, 0))
        // And 2⁻¹²⁰ more: the low part cannot hold it beside 2⁻⁶⁰, and what the low part
        // loses is the error.
        #expect(measuredDot([1, 0x1p-60, 0x1p-120], [1, 1, 1]) == (1, 0x1p-60, 0x1p-120))
        // A product of two factors that are not zero and that is 0 in doubles: its remainder
        // is 0 too and proves nothing, and the smallest double is charged for it.
        #expect(0x1p-600 * 0x1p-500 == 0)
        #expect(measuredDot([0x1p-600], [0x1p-500]) == (0, 0, tiny))
        // A product that overflows: nothing is known of the sum.
        #expect(measuredDot([1e200], [1e200]).error == .infinity)

        // On real rows, the 30 LPs of `rhoIsARowOfTheInverse` (CUT-04.3), every ρ against every
        // structural column, the basic ones too. `firstOrderDot` is the same sum to first order: its
        // value lies within its bound of the exact sum, and so does value + low within `error`.
        var (entries, rounded, withLow, withError) = (0, 0, 0, 0)
        var largestShare = 0.0
        for solved in try await solvedLPs(30, seed: 0x7AB3) {
            let (m, n, a) = (solved.lp.m, solved.lp.n, solved.lp.a)
            let tableau = try Tableau(lp: solved.lp, basis: solved.basis, x: solved.x)
            for r in 0..<m {
                let rho = tableau.rho(position: r)
                for k in 0..<n {
                    let plain = firstOrderDot(rho, column: k, of: a)
                    let (value, low, error) = Tableau.measuredDot(rho, column: k, of: a)
                    #expect(
                        abs((plain.value - value) - low) <= plain.error + error,
                        "position \(r), column \(k): \(plain.value) ± \(plain.error) and \(value) + \(low) ± \(error)")
                    // The pair is normalized: `value` is the double nearest to value + low.
                    #expect(abs(low) <= value.ulp / 2, "position \(r), column \(k): \(value) + \(low)")
                    #expect(error <= plain.error, "position \(r), column \(k): \(error) above \(plain.error)")
                    // A sum that `firstOrderDot` shows exact is that sum: no low part, no error (not in
                    // the row; it follows from every remainder being 0).
                    if plain.exact {
                        #expect(value == plain.value && low == 0 && error == 0, "position \(r), column \(k)")
                    } else {
                        rounded += 1
                        largestShare = max(largestShare, error / plain.error)
                    }
                    entries += 1
                    if low != 0 { withLow += 1 }
                    if error != 0 { withError += 1 }
                }
            }
        }
        // The property is not vacuous: sums that round, low parts and errors that are not 0.
        // Measured: 1,114 sums, 840 of them not shown exact to first order, 562 with a low part and
        // 200 with an error (in the other 640 that round, value + low is the exact sum). And
        // the error is of the second order: at most 3.6e-17 of the first-order bound, measured; held
        // to 2⁻⁴⁰ of it (not in the row).
        #expect(rounded > 0 && withLow > 0 && withError > 0, "\(entries) sums: \(rounded), \(withLow), \(withError)")
        #expect(largestShare <= 0x1p-40, "the largest error is \(largestShare) of the first-order bound")
    }

    // The row's cases leave these parts of the accounting unseen: the product with a zero
    // factor, the first of the two additions into the low part, the upward rounding of each
    // of the three additions into `error`, the two sides of 2⁻⁹⁶⁸, the last addition
    // (value = fl(high + low)) where it moves the value or overflows, and what is not a number.
    @Test func everyLossOfAMeasuredSumReachesItsError() {
        let (ulp, tiny, greatest) = (Double.ulpOfOne, Double.leastNonzeroMagnitude, Double.greatestFiniteMagnitude)
        // A product with a zero factor is exactly zero and no term: it costs nothing, below
        // 2⁻⁹⁶⁸ too (the charge is for a product that may have underflowed, not for a zero).
        #expect(measuredDot([0, 2], [5, 0.5]) == (1, 0, 0))
        #expect(measuredDot([0, 0], [5, 7]) == (0, 0, 0) && measuredDot([3, 2], [0, 0]) == (0, 0, 0))
        #expect(measuredDot([0, 0x1p-600], [0x1p-600, 0]) == (0, 0, 0))

        // The last addition carries the low part into the value: 1 + 2⁻⁵³ + 2⁻⁵³ is 1 + 2⁻⁵²,
        // which the sum to nearest gives as 1. With 2⁻⁵⁴ in place of the second 2⁻⁵³ the value is the same
        // double, the nearest, and the low part is what it is above the sum by.
        #expect(firstOrderDot([1, 0x1p-53, 0x1p-53], [1, 1, 1]).value == 1)
        #expect(measuredDot([1, 0x1p-53, 0x1p-53], [1, 1, 1]) == (1 + ulp, 0, 0))
        #expect(measuredDot([1, 0x1p-53, 0x1p-54], [1, 1, 1]) == (1 + ulp, -0x1p-54, 0))
        // The pair is ordered there, whichever part the loop left the larger: in
        // 2⁶⁰ + 2⁻⁶⁰ − 2⁶⁰ the loop ends with the high part 0 and the low part 2⁻⁶⁰.
        #expect(measuredDot([0x1p60, 1, -0x1p60], [1, 0x1p-60, 1]) == (0x1p-60, 0, 0))

        // The first addition into the low part, e + r: beside 2⁶⁰ the product (1 + ulp)² =
        // 1 + 2·ulp + 2⁻¹⁰⁴ is rounded away whole by the sum (e = 1 + 2·ulp), its own remainder
        // is r = 2⁻¹⁰⁴, and e + r rounds to e.
        #expect(measuredDot([0x1p60, 1 + ulp], [1, 1 + ulp]) == (0x1p60, 1 + 2 * ulp, 0x1p-104))

        // Every addition into `error` rounds upward. The second (what low + (e + r) loses):
        // 2⁻¹²⁰ + 2⁻¹⁸⁰ is 2⁻¹²⁰ to nearest.
        #expect(0x1p-120 + 0x1p-180 == 0x1p-120)
        #expect(measuredDot([1, 0x1p-60, 0x1p-120, 0x1p-180], [1, 1, 1, 1]) == (1, 0x1p-60, (0x1p-120).nextUp))
        // The third (the charge of a product below 2⁻⁹⁶⁸).
        #expect(measuredDot([1, 0x1p-60, 0x1p-120, 0x1p-600], [1, 1, 1, 0x1p-500]) == (1, 0x1p-60, (0x1p-120).nextUp))
        // The first and the second in one step: after the error 2⁻¹⁰⁴ of the case above, the
        // product (1 + ulp)²·2⁻²⁰⁰ loses 2⁻³⁰⁴ in e + r and all of e, 2⁻²⁰⁰·(1 + 2·ulp), in the
        // low part: each is below half a unit of the error, and each moves it one double up.
        let scaled = (1 + ulp) * 0x1p-100
        #expect(measuredDot([0x1p60, 1 + ulp, scaled], [1, 1 + ulp, scaled]) == (0x1p60, 1 + 2 * ulp, (0x1p-104).nextUp.nextUp))

        // The two sides of 2⁻⁹⁶⁸, in magnitude. Below it the product is kept as it is and one
        // step of the subnormal range is charged, whether its remainder is right or not.
        #expect(measuredDot([1], [0x1p-968]) == (0x1p-968, 0, 0))
        #expect(measuredDot([3], [0x1p-960]) == (3 * 0x1p-960, 0, 0))
        #expect(measuredDot([1], [0x1p-969]) == (0x1p-969, 0, tiny))
        #expect(measuredDot([-3], [0x1p-970]) == (-3 * 0x1p-970, 0, tiny))
        #expect(measuredDot([1], [tiny]) == (tiny, 0, tiny))
        // (1 + ulp)²·2⁻¹⁰⁰⁰ rounds, by 2⁻¹¹⁰⁴, which no double holds: the remainder is 0.
        let small = (1 + ulp) * 0x1p-1000
        #expect((-((1 + ulp) * small)).addingProduct(1 + ulp, small) == 0)
        #expect(measuredDot([1 + ulp], [small]) == ((1 + ulp) * small, 0, tiny))
        // One charge per product.
        #expect(measuredDot([0x1p-600, -0x1p-600], [0x1p-600, 0x1p-600]) == (0, 0, 2 * tiny))

        // What is not finite gives an infinite error, never one that is not a number: a
        // product that overflows, a sum of the high parts that does, an infinite ρ, a NaN,
        // two infinite products that cancel, a zero times an infinite ρ.
        #expect(measuredDot([1e308], [10]).error == .infinity)
        #expect(measuredDot([1, 1], [1e308, 1e308]).error == .infinity)
        #expect(measuredDot([.infinity], [1]).error == .infinity)
        #expect(measuredDot([.nan], [1]).error == .infinity && measuredDot([1, .nan], [1, 1]).error == .infinity)
        #expect(measuredDot([1e308, 1e308], [10, -10]).error == .infinity)
        #expect(measuredDot([.infinity], [0]).error == .infinity)
        // The last addition alone overflows: the largest double and twice a quarter of its
        // unit. Each 2⁹⁶⁹ is rounded away by the sum and kept in the low part; with one the
        // pair is exact, with two the low part is half a unit and the value is past the range.
        #expect(measuredDot([greatest, 0x1p969], [1, 1]) == (greatest, 0x1p969, 0))
        #expect(measuredDot([greatest, 0x1p969, 0x1p969], [1, 1, 1]).error == .infinity)
    }

    @Test func aProductIsAddedToAMeasuredSumInAnyState() {
        let (ulp, greatest) = (Double.ulpOfOne, Double.greatestFiniteMagnitude)
        // One step from a state that is not the start, as the elimination and the right-hand
        // side take it (CUT-05.10, CUT-05.11): the pair moves by the product, the error by
        // what the low part loses. The step leaves the pair as its two sums; it does not
        // order it.
        var (high, low, error) = (0x1p60, 0.0, 0x1p-100)
        Tableau.addProduct(1, 1, high: &high, low: &low, error: &error)
        #expect(high == 0x1p60 && low == 1 && error == 0x1p-100)
        Tableau.addProduct(0x1p-60, 1, high: &high, low: &low, error: &error)
        #expect(high == 0x1p60 && low == 1 && error == 0x1p-60 + 0x1p-100)
        // A zero factor: nothing moves.
        Tableau.addProduct(0, 5, high: &high, low: &low, error: &error)
        Tableau.addProduct(0x1p-600, 0, high: &high, low: &low, error: &error)
        #expect(high == 0x1p60 && low == 1 && error == 0x1p-60 + 0x1p-100)
        // What is not a number makes the error infinite, in the step itself, and it stays so.
        Tableau.addProduct(.nan, 1, high: &high, low: &low, error: &error)
        #expect(error == .infinity)
        Tableau.addProduct(1, 1, high: &high, low: &low, error: &error)
        #expect(error == .infinity)

        // The end: value = fl(high + low) and the exact remainder, whatever the order of the
        // parts; the error as it was.
        #expect(Tableau.renormalized(high: 1, low: 0x1p-53, error: 3) == (1, 0x1p-53, 3))
        #expect(Tableau.renormalized(high: 1, low: 0x1p-52, error: 0) == (1 + ulp, 0, 0))
        #expect(Tableau.renormalized(high: 0x1p-60, low: 1, error: 0.5) == (1, 0x1p-60, 0.5))
        // A sum past the range, and an error that is not a number: infinite.
        #expect(Tableau.renormalized(high: greatest, low: 0x1p970, error: 0).error == .infinity)
        #expect(Tableau.renormalized(high: 1, low: 0, error: .nan).error == .infinity)
    }
}

extension CutTests {
    // MARK: The whole row (CUT-05.8)

    /// The left side of a whole row at the point `x`, `Σ (entry + low)·x_k + Σ (entry + low)·s_i`
    /// with `s = A·x`, and what it may be away from 0 by: `value + low` is the left side as it
    /// was summed, `bound` the row's own errors at this point plus what the evaluation lost.
    ///
    /// The evaluation is one measured sum, by `Tableau.addProduct` and `Tableau.renormalized`:
    /// the code of CUT-05.7, which has its own hand cases. This helper leans on it: a fault
    /// in that accounting would be a fault here too. It asks nothing of the digits of `x`.
    ///
    /// How `bound` is put together, every product and sum of it rounded upward:
    /// - `Σ error_k·|x_k|` over the structural entries: the exact coefficient of column k is
    ///   within `error_k` of `entry_k + low_k` (`W1b_computed_entries`);
    /// - each `s_i = a_i·x` is itself a measured sum, a pair `S_i + S_i^low` with an error
    ///   `σ_i`. The products of three factors, `ρ_i·a_ik·x_k`, enter the left side as the
    ///   four products of `(entry_i, low_i)` with `(S_i, S_i^low)`, and what the pair lacks of
    ///   `s_i` costs at most `(|entry_i| + |low_i|)·σ_i`;
    /// - `error_i·(|S_i| + |S_i^low| + σ_i)` for a logical whose coefficient has an error (none
    ///   has in a row of `row(ofBasicColumn:)`; a row after an elimination does, CUT-05.10);
    /// - the error of the outer sum, which holds every product above with its remainder.
    private func leftSide(of row: Tableau.Row, lp: CompiledLP, at x: [Double]) -> (value: Double, low: Double, bound: Double) {
        var (high, low, lost) = (0.0, 0.0, 0.0)
        var allowed = 0.0
        for (k, entry, entryLow, error) in row.structural {
            let coordinate = x[Int(k)]
            Tableau.addProduct(entry, coordinate, high: &high, low: &low, error: &lost)
            Tableau.addProduct(entryLow, coordinate, high: &high, low: &low, error: &lost)
            allowed = Tableau.sumUpward(allowed, Tableau.productUpward(error, abs(coordinate)))
        }
        for (i, entry, entryLow, error) in row.logical {
            var (activity, activityLow, activityLost) = (0.0, 0.0, 0.0)
            for p in lp.aT.range(ofColumn: Int(i)) {
                Tableau.addProduct(
                    lp.aT.values[p], x[Int(lp.aT.rowIndex[p])], high: &activity, low: &activityLow, error: &activityLost)
            }
            let s = Tableau.renormalized(high: activity, low: activityLow, error: activityLost)
            for factor in [entry, entryLow] {
                Tableau.addProduct(factor, s.value, high: &high, low: &low, error: &lost)
                Tableau.addProduct(factor, s.low, high: &high, low: &low, error: &lost)
            }
            let coefficient = Tableau.sumUpward(abs(entry), abs(entryLow))
            allowed = Tableau.sumUpward(allowed, Tableau.productUpward(coefficient, s.error))
            let size = Tableau.sumUpward(Tableau.sumUpward(abs(s.value), abs(s.low)), s.error)
            allowed = Tableau.sumUpward(allowed, Tableau.productUpward(error, size))
        }
        let sum = Tableau.renormalized(high: high, low: low, error: lost)
        return (sum.value, sum.low, Tableau.sumUpward(allowed, sum.error))
    }

    /// What the whole rows of one solved LP must be, for every basic column: the entries of
    /// the dense reference to 1e-8, the basic columns included (1 on the row's own, 0 on the
    /// others); with ρ the row of B⁻¹ whose components on the other rows with a basic logical
    /// are set to 0, every structural column present unless its three numbers for that ρ are
    /// 0, and every logical whose ρ_i is not 0, so no basic logical but the row's own column;
    /// and the identity at `points`, which need not be feasible. Returns what it saw, for the
    /// caller to show the test is not vacuous.
    private func expectWholeRowsAreIdentities(
        _ solved: SolvedLP, at points: [[Double]]
    ) throws -> (
        rowsOfStructurals: Int, rowsOfLogicals: Int, presentOnOtherBasics: Int, zeroed: Int, absent: Int,
        largestBound: Double, largestLeftSide: Double
    ) {
        var seen = (
            rowsOfStructurals: 0, rowsOfLogicals: 0, presentOnOtherBasics: 0, zeroed: 0, absent: 0, largestBound: 0.0,
            largestLeftSide: 0.0
        )
        let (lp, m, n, a) = (solved.lp, solved.lp.m, solved.lp.n, solved.lp.a)
        let tableau = try Tableau(lp: lp, basis: solved.basis, x: solved.x)
        let dense = denseTableau(lp: lp, basis: solved.basis)
        let point = extendedPoint(solved)
        for (r, basicColumn) in tableau.basic.enumerated() {
            let row = tableau.row(ofBasicColumn: Int(basicColumn))
            // The row of B⁻¹ with the multiplier of every other row whose logical is basic at 0;
            // counted where the solve had left it other than 0.
            var rho = tableau.rho(position: r)
            for i in 0..<m where tableau.position[n + i] >= 0 && n + i != Int(basicColumn) {
                if rho[i] != 0 { seen.zeroed += 1 }
                rho[i] = 0
            }
            #expect(row.basicColumn == basicColumn)
            // `value` as in CUT-04.5: the coordinate of the point, a row's activity for a logical.
            #expect(row.value == point[Int(basicColumn)], "column \(basicColumn): \(row.value)")
            if Int(basicColumn) < n { seen.rowsOfStructurals += 1 } else { seen.rowsOfLogicals += 1 }

            // Every structural column, the basic ones included, is `measuredDot` of that ρ with
            // it, bit for bit, and is left out only when its three numbers are 0. Ascending.
            var entries = [Double](repeating: 0, count: n + m)
            var next = 0
            for k in 0..<n {
                let (entry, low, error) = Tableau.measuredDot(rho, column: k, of: a)
                if entry == 0 && low == 0 && error == 0 {
                    #expect(next == row.structural.count || row.structural[next].column != Int32(k), "column \(k) is in the row")
                    seen.absent += 1
                    continue
                }
                guard next < row.structural.count, row.structural[next].column == Int32(k) else {
                    Issue.record("row of column \(basicColumn): column \(k) is not in the row")
                    continue
                }
                #expect(row.structural[next].entry == entry && row.structural[next].low == low)
                #expect(row.structural[next].error == error && error.isFinite)
                entries[k] = entry
                if tableau.position[k] >= 0 && k != Int(basicColumn) { seen.presentOnOtherBasics += 1 }
                next += 1
            }
            #expect(next == row.structural.count, "column \(basicColumn): \(row.structural.count - next) entries too many")
            // Every logical with a ρ_i that is not 0: −ρ_i itself. No basic logical but the
            // row's own column.
            let expected = (0..<m).filter { rho[$0] != 0 }
            #expect(row.logical.map { Int($0.row) } == expected, "column \(basicColumn)")
            for (i, entry, low, error) in row.logical {
                #expect(entry == -rho[Int(i)] && low == 0 && error == 0, "row \(i)")
                entries[n + Int(i)] = entry
                #expect(tableau.position[n + Int(i)] < 0 || n + Int(i) == Int(basicColumn), "row \(i) of column \(basicColumn)")
            }

            // Against the dense reference: a nonbasic column has its entry, the row's own
            // column 1 and every other basic column 0, each to 1e-8.
            for c in 0..<(n + m) {
                let reference = tableau.position[c] == -1 ? dense[r][c] : (c == Int(basicColumn) ? 1 : 0)
                #expect(abs(entries[c] - reference) <= 1e-8, "row of column \(basicColumn), column \(c): \(entries[c]) and \(reference)")
            }

            // The identity, at points that are not feasible.
            for x in points {
                let left = leftSide(of: row, lp: lp, at: x)
                #expect(
                    abs(left.value + left.low) <= left.bound,
                    "row of column \(basicColumn): \(left.value) + \(left.low), bound \(left.bound)")
                seen.largestBound = max(seen.largestBound, left.bound)
                seen.largestLeftSide = max(seen.largestLeftSide, abs(left.value + left.low))
            }
        }
        return seen
    }

    @Test func theWholeRowIsAnIdentity() async throws {
        // 40 problems: the 30 LPs of `tableauRowsMatchTheDenseComputation` (CUT-04.4) and the 10
        // relaxations of integer models that it runs after them. 5 points each, every
        // coordinate drawn in [−1e3, 1e3]: no such point is feasible (counted), and the
        // identity asks nothing of the point.
        var generator = SeededGenerator(seed: 0x0508)
        var (rowsOfStructurals, rowsOfLogicals, presentOnOtherBasics, absent, points, infeasible) = (0, 0, 0, 0, 0, 0)
        var (zeroed, largestBound, largestLeftSide) = (0, 0.0, 0.0)
        for solved in try await solvedLPs(30, seed: 0x7AB4) + solvedRelaxations(10, seed: 0x7AB5) {
            let (lp, n) = (solved.lp, solved.lp.n)
            let drawn = (0..<5).map { _ in (0..<n).map { _ in generator.uniform(in: -1e3...1e3) } }
            for x in drawn {
                let s = lp.rowActivity(x)
                let outside =
                    (0..<n).contains { x[$0] < lp.xl[$0] || x[$0] > lp.xu[$0] }
                    || (0..<lp.m).contains { s[$0] < lp.rl[$0] || s[$0] > lp.ru[$0] }
                points += 1
                if outside { infeasible += 1 }
            }
            let seen = try expectWholeRowsAreIdentities(solved, at: drawn)
            rowsOfStructurals += seen.rowsOfStructurals
            rowsOfLogicals += seen.rowsOfLogicals
            presentOnOtherBasics += seen.presentOnOtherBasics
            zeroed += seen.zeroed
            absent += seen.absent
            largestBound = max(largestBound, seen.largestBound)
            largestLeftSide = max(largestLeftSide, seen.largestLeftSide)
        }
        #expect(points == 200 && infeasible == points)
        // Rows of both kinds of basic column; entries on a basic structural column that is
        // not the row's own (what the first design left out); multipliers of rows with a basic
        // logical that the solve left other than 0 and the row sets to 0; and columns that are
        // left out. Measured: 183 rows, 125 of structural columns and 58 of logicals; 307 such
        // entries; 39 such multipliers; 425 columns left out.
        #expect(rowsOfStructurals > 0 && rowsOfLogicals > 0 && presentOnOtherBasics > 0 && zeroed > 0 && absent > 0)
        // And the identity is held to the second order, not to a tolerance: with coordinates
        // of up to 1e3 the largest bound is 5.5e-27 and the largest left side 3.2e-27,
        // measured; the bound is held to 1e-20 (not in the row).
        #expect(largestBound > 0 && largestBound <= 1e-20, "the largest bound is \(largestBound), the largest left side \(largestLeftSide)")

        // The model of the first design's defect (CUT-04.4; `modelWithASolveThatIsOff`): x₀ integer in
        // [0, 10] and x₁ in [−1e6, 1e6] basic, x₂ and x₃ at lower, the rows x₀ + 0.25·x₂ + x₃ =
        // 2.5 and x₁ + 1e6·x₃ = 0, and the factorization of [[1, 1e-12], [0, 1]] in place of the
        // identity: a solve that is off, with ρ = (1, −1e-12) for x₀. The whole row has what
        // that ρ gives on the basic column x₁, −1e-12, as a term like any other.
        let (lp, _, tableau) = try modelWithASolveThatIsOff()
        let rho = tableau.rho(position: 0)
        try #require(rho == [1, -1e-12])
        let row = tableau.row(ofBasicColumn: 0)
        #expect(row.basicColumn == 0 && row.value == 2.5)
        #expect(row.structural.map(\.column) == [0, 1, 2, 3] && row.logical.map(\.row) == [0, 1])
        /// Whether structural column k is in the row with these three numbers.
        func has(_ k: Int32, _ entry: Double, _ low: Double, _ error: Double) -> Bool {
            row.structural.contains { $0.column == k && $0.entry == entry && $0.low == low && $0.error == error }
        }
        #expect(has(0, 1, 0, 0) && has(1, -1e-12, 0, 0) && has(2, 0.25, 0, 0))
        // x₃ = (1, 1e6): 1 − 1e-12·1e6, a product and a sum that round. To second order the
        // entry is exact: the double 1 − 1e-6, a low part of 2.9e-17, and nothing lost.
        let onX3 = Tableau.measuredDot(rho, column: 3, of: lp.a)
        #expect(onX3 == (1 - 1e-6, 0x1.093970cep-55, 0) && has(3, onX3.value, onX3.low, onX3.error))
        #expect(row.logical.map(\.entry) == [-1, 1e-12] && row.logical.allSatisfy { $0.low == 0 && $0.error == 0 })
        // At the feasible point (2, −500000, 0, 0.5) the row holds, to 1e-18 and to its bound.
        // It holds exactly, in fact: no entry of this row has an error, and the evaluation
        // lost nothing.
        let far: [Double] = [2, -500000, 0, 0.5]
        try #require(lp.rowActivity(far) == [2.5, 0])
        let whole = leftSide(of: row, lp: lp, at: far)
        #expect(abs(whole.value + whole.low) <= 1e-18 && abs(whole.value + whole.low) <= whole.bound, "\(whole)")
        #expect(whole.value == 0 && whole.low == 0 && whole.bound == 0, "\(whole)")
        // Without the term of x₁ (the row of the first design) it is off by 1e-12·500000.
        var withoutX1 = row
        withoutX1.structural.removeAll { $0.column == 1 }
        let lacking = leftSide(of: withoutX1, lp: lp, at: far)
        let off = abs(lacking.value + lacking.low)
        #expect(abs(off - 5e-7) <= 5e-7 * 1e-9 && off > lacking.bound, "\(lacking)")
    }

    /// The model the first design's row error was measured on (CUT-04.4), with its tableau:
    /// x₀ integer in [0, 10] and x₁ in [−1e6, 1e6] basic, x₂ integer in [0, 10] and x₃ in
    /// [0, 10] at lower, the rows x₀ + 0.25·x₂ + x₃ = 2.5 and x₁ + 1e6·x₃ = 0 (their logicals
    /// fixed), at the point (2.5, 0, 0, 0). B is the identity; the tableau is given the
    /// factorization of [[1, 1e-12], [0, 1]], a solve that is off by 1e-12 in one entry.
    private func modelWithASolveThatIsOff() throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau) {
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 0, 0.25, 1], [0, 1, 0, 1e6]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, -1e6, 0, 0], xu: [10, 1e6, 10, 10], integer: [0, 2])
        let other = denseMIP(c: [1, 1], rows: [[1, 1e-12], [0, 1]], rl: [0, 0], ru: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        let tableau = try Tableau(
            lp: lp, basis: basis, x: [2.5, 0, 0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        return (lp, basis, tableau)
    }

    @Test func theWholeRowHasItsBasicColumns() throws {
        // By hand (the model of `aTableauRowOnAHandComputedBasis`, CUT-04.4): rows x₀ + 2x₁ and
        // 3x₀ + x₁, basic x₀ and the logical of row 0. B⁻¹·[A −I] over (x₀, x₁, s₀, s₁) is
        // [[1, 1/3, 0, −1/3], [0, −5/3, 1, −1/3]]: the 1 of each row is an entry of the row.
        let lp = denseMIP(c: [1, 1], rows: [[1, 2], [3, 1]], rl: [1, 1], ru: [4, 4], xu: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .atLower, .basic, .atUpper], basic: [0, 2])
        let tableau = try Tableau(lp: lp, basis: basis, x: [0.5, 0.25])
        /// The row as a dense vector over (x₀, x₁, s₀, s₁); a column that is left out is 0.
        func dense(_ row: Tableau.Row) -> [Double] {
            var entries = [Double](repeating: 0, count: 4)
            for (k, entry, _, _) in row.structural { entries[Int(k)] = entry }
            for (i, entry, _, _) in row.logical { entries[2 + Int(i)] = entry }
            return entries
        }
        let ofX0 = tableau.row(ofBasicColumn: 0)
        #expect(zip(dense(ofX0), [1, 1.0 / 3, 0, -1.0 / 3]).allSatisfy { abs($0 - $1) <= 1e-12 }, "\(ofX0)")
        // The row's own column is a structural entry, and its value the point's coordinate.
        #expect(ofX0.structural.first?.column == 0 && ofX0.basicColumn == 0 && ofX0.value == 0.5)
        let ofS0 = tableau.row(ofBasicColumn: 2)
        #expect(zip(dense(ofS0), [0, -5.0 / 3, 1, -1.0 / 3]).allSatisfy { abs($0 - $1) <= 1e-12 }, "\(ofS0)")
        // The row's own column is the logical of row 0, with the ROW index 0, and its value
        // the activity of that row at the point: 0.5 + 2·0.25.
        #expect(ofS0.logical.first?.row == 0 && ofS0.basicColumn == 2 && ofS0.value == 1)
        // A logical entry is one number: no low part and no error.
        #expect((ofX0.logical + ofS0.logical).allSatisfy { $0.low == 0 && $0.error == 0 })
    }

    @Test func anEntryThatIsNotFiniteStaysInTheWholeRow() throws {
        /// What the consumer of a row does before it reads it (`Tableau.Row`): every `entry`
        /// and every `error` is finite.
        func isFinite(_ row: Tableau.Row) -> Bool {
            (row.structural.map { ($0.entry, $0.error) } + row.logical.map { ($0.entry, $0.error) })
                .allSatisfy { $0.0.isFinite && $0.1.isFinite }
        }
        // Exact numbers. B = [[1, 1], [0, 1]] (x₀ and x₁ basic), ρ = (1, −1) for x₀ and (0, 1)
        // for x₁ (the model of `anEntryThatOverflowedIsHandedOut`). In the row of x₀: its own
        // column is (1, 0, 0); the other basic column x₁ = (1, 1) is 1 − 1, an exact 0, and is
        // left out, as x₃ = (1e308, 1e308) is; x₂ = (1e308, −1e308) adds up to infinity.
        let wide = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 1e308, 1e308], [0, 1, -1e308, 1e308]], rl: [0, 0], ru: [9, 9], integer: [])
        let wideBasis = Basis(status: [.basic, .basic, .atLower, .atLower, .atLower, .atLower], basic: [0, 1])
        let exact = try Tableau(lp: wide, basis: wideBasis, x: [0, 0, 0, 0])
        try #require(exact.rho(position: 0) == [1, -1] && exact.rho(position: 1) == [0, 1])
        let overflowed = exact.row(ofBasicColumn: 0)
        #expect(overflowed.structural.map(\.column) == [0, 2])
        #expect(overflowed.structural.contains { $0.column == 0 && $0.entry == 1 && $0.low == 0 && $0.error == 0 })
        // A sum that was not finite is handed out as it is, with an infinite error: the row
        // has no refusal, and what reads it finds the entry by its error.
        #expect(overflowed.structural.contains { $0.column == 2 && $0.error == .infinity })
        #expect(overflowed.logical.map(\.row) == [0, 1] && overflowed.logical.map(\.entry) == [-1, 1])
        #expect(!isFinite(overflowed))
        // The row of x₁, ρ = (0, 1): x₀ = (1, 0) has no product that is not zero and is left
        // out; a ρ_i of 0 gives no logical entry. Every number of it is finite.
        let finite = exact.row(ofBasicColumn: 1)
        #expect(finite.structural.map(\.column) == [1, 2, 3] && finite.structural.map(\.entry) == [1, -1e308, 1e308])
        #expect(finite.structural.allSatisfy { $0.low == 0 && $0.error == 0 })
        #expect(finite.logical.map(\.row) == [1] && finite.logical.map(\.entry) == [-1])
        #expect(isFinite(finite))

        // A solve that returns no number: the factorization of diag(1e-310, 1e-310), which
        // the dense LU accepts, gives ρ = (NaN, NaN). The row is handed out all the same:
        // every structural column with a stored entry has the error +∞, never a NaN, and a
        // logical has the entry −ρ_i as it is, with no low part and no error of its own:
        // there the entry itself is what the consumer tests.
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 0, 2], [0, 1, 3]], rl: [0, 0], ru: [9, 9], integer: [])
        let other = denseMIP(c: [1, 1], rows: [[1e-310, 0], [0, 1e-310]], rl: [0, 0], ru: [1, 1], integer: [])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        let broken = try Tableau(
            lp: lp, basis: Basis(status: [.basic, .basic, .atLower, .atLower, .atLower], basic: [0, 1]), x: [0, 0, 0],
            scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        let noNumber = broken.rho(position: 0)
        try #require(noNumber[0].isNaN && noNumber[1].isNaN)
        let row = broken.row(ofBasicColumn: 0)
        #expect(row.structural.map(\.column) == [0, 1, 2] && row.structural.allSatisfy { $0.error == .infinity })
        #expect(row.logical.map(\.row) == [0, 1] && row.logical.allSatisfy { $0.entry.isNaN && $0.low == 0 && $0.error == 0 })
        #expect(row.basicColumn == 0 && row.value == 0 && !isFinite(row))
    }
}

extension CutTests {
    // MARK: The bounds of every column of [A −I] (CUT-05.9)

    @Test func theBoundsOfALogicalAreTheTighterOfSidesAndActivity() {
        let inf = Double.infinity
        // x + y ≤ 4 with x and y in [0, 1]: the activity lies in [0, 2]. Above, that is tighter
        // than the side; below, the row has no side and the activity is the bound. The
        // structural pairs are the problem's own.
        let sum = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [4], xl: [0, 0], xu: [1, 1], integer: [])
        let boxed = GomoryCuts.bounds(of: sum)
        #expect(boxed.lower == [0, 0, 0] && boxed.upper == [1, 1, 2])
        // With y in [0, +∞), bounds given beside the problem: the activity has no upper end,
        // and the logical keeps the side of its row.
        let open = GomoryCuts.bounds(of: sum, lower: [0, 0], upper: [1, inf])
        #expect(open.lower == [0, 0, 0] && open.upper == [1, inf, 4])
        // 1 ≤ x − y with both in [0, 3]: the activity lies in [−3, 3] (a negative coefficient
        // meets the other bound of its column). Below, the side is the tighter; above, the
        // activity is all there is.
        let difference = denseMIP(c: [1, 1], rows: [[1, -1]], rl: [1], ru: [inf], xl: [0, 0], xu: [3, 3], integer: [])
        let between = GomoryCuts.bounds(of: difference)
        #expect(between.lower == [0, 0, 1] && between.upper == [3, 3, 3])
        // A row with both sides infinite: over bounded columns it gets both ends from the
        // activity, x + 2y in [−2, 7]; over a free column it gets none.
        let sideless = denseMIP(c: [1, 1], rows: [[1, 2]], rl: [-inf], ru: [inf], xl: [0, -1], xu: [1, 3], integer: [])
        let fromActivity = GomoryCuts.bounds(of: sideless)
        #expect(fromActivity.lower == [0, -1, -2] && fromActivity.upper == [1, 3, 7])
        let unbounded = GomoryCuts.bounds(of: sideless, lower: [0, -inf], upper: [1, inf])
        #expect(unbounded.lower == [0, -inf, -inf] && unbounded.upper == [1, inf, inf])
        // 0.1·x + 0.2·y ≤ 5 with x and y in [0, 1]: the upper end is the double
        // 0.30000000000000004, which is not below the exact sum of the two doubles (the
        // addition's remainder, exact sum less computed sum, is not above 0).
        let tenths = denseMIP(c: [1, 1], rows: [[0.1, 0.2]], rl: [-inf], ru: [5], xl: [0, 0], xu: [1, 1], integer: [])
        let rounded = GomoryCuts.bounds(of: tenths)
        #expect(rounded.lower == [0, 0, 0] && rounded.upper == [1, 1, 0.30000000000000004])
        #expect(Tableau.sumRemainder(0.1, 0.2, sum: 0.30000000000000004) <= 0)

        // The structural pairs come back bit for bit, whatever they are: a NaN (with its
        // payload and its sign), a negative zero, an infinity, the smallest double, a pair
        // that is crossed. By default they are the problem's own.
        let six = denseMIP(c: [1, 1, 1, 1, 1, 1], rows: [[1, 1, 1, 1, 1, 1]], rl: [-inf], ru: [4], integer: [])
        let lower: [Double] = [.nan, -0.0, -inf, 0x1p-1074, Double(nan: 0x123, signaling: false), 7]
        let upper: [Double] = [1, -Double.nan, inf, 0.0, 2.5, -7]
        let given = GomoryCuts.bounds(of: six, lower: lower, upper: upper)
        #expect(given.lower.count == 7 && given.upper.count == 7)
        #expect(zip(given.lower, lower).allSatisfy { $0.bitPattern == $1.bitPattern })
        #expect(zip(given.upper, upper).allSatisfy { $0.bitPattern == $1.bitPattern })
        let own = GomoryCuts.bounds(of: six)
        #expect(zip(own.lower, six.xl).allSatisfy { $0.bitPattern == $1.bitPattern } && own.lower.count == 7)
        #expect(zip(own.upper, six.xu).allSatisfy { $0.bitPattern == $1.bitPattern } && own.upper.count == 7)
        // What a NaN does to a logical: the contribution that reads it is no bound of the
        // activity, on the side that reads it and on no other. In x + y ≤ 4 the lower bound
        // of x is read by the minimum, the upper by the maximum.
        let nanBelow = GomoryCuts.bounds(of: sum, lower: [.nan, 0], upper: [1, 1])
        #expect(nanBelow.lower[2] == -inf && nanBelow.upper[2] == 2)
        let nanAbove = GomoryCuts.bounds(of: sum, lower: [0, 0], upper: [.nan, 1])
        #expect(nanAbove.lower[2] == 0 && nanAbove.upper[2] == 4)
    }

    // The row's cases leave these unseen: more than one row (every model above has one);
    // the outward rounding where the nearest double is on the wrong side (in 0.1 + 0.2 the
    // nearest is already above the exact sum); the two sides of `largestSummedContribution`;
    // a row without an entry; a pair that comes out crossed; a side of a row that is NaN.
    @Test func anActivityBoundIsRoundedOutwardAndIsNoneWhereAContributionIsCounted() {
        let inf = Double.infinity
        // Two rows, each with its own pair at n + i: x + y ≤ 4 and 1 ≤ x − y with x in [0, 1]
        // and y in [0, 2] give [0, 3] and [1, 1].
        let two = denseMIP(c: [1, 1], rows: [[1, 1], [1, -1]], rl: [-inf, 1], ru: [4, inf], xl: [0, 0], xu: [1, 2], integer: [])
        let both = GomoryCuts.bounds(of: two)
        #expect(both.lower == [0, 0, 0, 1] && both.upper == [1, 2, 3, 1])

        // Outward, above: 0.1 + 0.7 is 0.7999999999999999 in doubles, below the exact sum of
        // the two doubles (the remainder is above 0). The bound is the next double up.
        #expect(0.1 + 0.7 == 0.7999999999999999 && Tableau.sumRemainder(0.1, 0.7, sum: 0.1 + 0.7) > 0)
        let above = denseMIP(c: [1, 1], rows: [[0.1, 0.7]], rl: [-inf], ru: [5], xl: [0, 0], xu: [1, 1], integer: [])
        #expect(GomoryCuts.bounds(of: above).upper[2] == 0.8 && (0.1 + 0.7).nextUp == 0.8)
        // Outward, below: 0.1 + 0.2 is 0.30000000000000004, above the exact sum. With x and y
        // in [1, 2] that sum is the minimum, and the bound is the next double down.
        let tenths = denseMIP(c: [1, 1], rows: [[0.1, 0.2]], rl: [-inf], ru: [5], xl: [1, 1], xu: [2, 2], integer: [])
        #expect(GomoryCuts.bounds(of: tenths).lower[2] == 0.3 && (0.1 + 0.2).nextDown == 0.3)
        // A bound moves only where the nearest double is on the wrong side: as a minimum,
        // 0.1 + 0.7 is not above the exact sum, and is the bound.
        let asMinimum = GomoryCuts.bounds(of: above.withColumnBounds(xl: [1, 1], xu: [2, 2]))
        #expect(asMinimum.lower[2] == 0.7999999999999999)

        // A contribution of more than 1e15 in magnitude is counted like an infinite one
        // (`RowActivity.largestSummedContribution`): it gives no bound, and the logical keeps
        // the side of its row. x + 2y ≤ 4 with x in [0, 1]: with y from −5e14 the minimum is
        // −1e15, a bound; with y from the next double below there is none.
        let large = denseMIP(c: [1, 1], rows: [[1, 2]], rl: [-inf], ru: [4], xl: [0, -5e14], xu: [1, 1], integer: [])
        let summed = GomoryCuts.bounds(of: large)
        #expect(summed.lower[2] == -1e15 && summed.upper[2] == 3)
        let counted = GomoryCuts.bounds(of: large, lower: [0, (-5e14).nextDown], upper: [1, 1])
        #expect(counted.lower[2] == -inf && counted.upper[2] == 3)

        // A row without an entry is 0 at every point: its activity is [0, 0].
        let empty = denseMIP(c: [1, 1], rows: [[0, 0]], rl: [-3], ru: [5], integer: [])
        let zero = GomoryCuts.bounds(of: empty)
        #expect(zero.lower[2] == 0 && zero.upper[2] == 0)

        // A pair can come out crossed: x + y ≥ 5 with x and y in [0, 1] has the side 5 below
        // and the activity 2 above. No point within the bounds satisfies the row; the pair
        // is handed out as it is, and nothing here says so.
        let crossed = GomoryCuts.bounds(
            of: denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xl: [0, 0], xu: [1, 1], integer: []))
        #expect(crossed.lower[2] == 5 && crossed.upper[2] == 2)

        // A side of a row that is not a number is no side: the activity's bound stands, and
        // where there is none either, the infinity. The pair of a logical is never NaN.
        let sum = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [.nan], ru: [.nan], xl: [0, 0], xu: [1, 1], integer: [])
        let noSides = GomoryCuts.bounds(of: sum)
        #expect(noSides.lower[2] == 0 && noSides.upper[2] == 2)
        let nothing = GomoryCuts.bounds(of: sum, lower: [-inf, 0], upper: [1, inf])
        #expect(nothing.lower[2] == -inf && nothing.upper[2] == inf)
    }
}

extension CutTests {
    // MARK: The elimination of a column without a bound (CUT-05.10)

    /// The three numbers of structural column `k` in a row: entry, low, error. Empty when the
    /// column has no entry.
    private func onColumn(_ k: Int32, of row: Tableau.Row) -> [Double] {
        row.structural.first { $0.column == k }.map { [$0.entry, $0.low, $0.error] } ?? []
    }

    /// The three numbers of the logical of row `i` in a row; empty when it has no entry.
    private func onLogical(_ i: Int32, of row: Tableau.Row) -> [Double] {
        row.logical.first { $0.row == i }.map { [$0.entry, $0.low, $0.error] } ?? []
    }

    /// Whether two rows are the same, bit for bit: every index and every number.
    private func same(_ a: Tableau.Row, _ b: Tableau.Row) -> Bool {
        func bits(_ row: Tableau.Row) -> [UInt64] {
            let structural = row.structural.flatMap {
                [UInt64(UInt32(bitPattern: $0.column)), $0.entry.bitPattern, $0.low.bitPattern, $0.error.bitPattern]
            }
            let logical = row.logical.flatMap {
                [UInt64(UInt32(bitPattern: $0.row)), $0.entry.bitPattern, $0.low.bitPattern, $0.error.bitPattern]
            }
            return [UInt64(row.structural.count)] + structural + logical
                + [UInt64(UInt32(bitPattern: row.basicColumn)), row.value.bitPattern]
        }
        return bits(a) == bits(b)
    }

    /// A row built by hand, of no tableau: the entries given, for the basic column 0.
    private func handRow(
        _ structural: [(column: Int32, entry: Double, low: Double, error: Double)],
        logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
    ) -> Tableau.Row {
        Tableau.Row(structural: structural, logical: logical, basicColumn: 0, value: 0)
    }

    /// The model of CUT-05.10: x₀ integer in [0, 10], x₁ continuous in `x1` (free when nothing
    /// is given), x₂ integer in [0, 10], x₃ continuous in [0, 1e9], x₄ continuous in [0, 10],
    /// the rows x₀ + x₁ + 0.25·x₂ + x₄ = 2.5 and 3·x₁ − x₃ = 0 (their logicals fixed), x₀ and
    /// x₁ basic, at the point (2.5, 0, 0, 0, 0). The product's own factorization gives
    /// ρ = (1, −fl(1/3)) for x₀: correctly rounded, and x₁ has the entry 1 − 3·fl(1/3) = 2⁻⁵⁴.
    private func modelOfTheElimination(
        x1: (lower: Double, upper: Double) = (-.infinity, .infinity)
    ) throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau) {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, x1.lower, 0, 0, 0], xu: [10, x1.upper, 10, 1e9, 10], integer: [0, 2])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
        return (lp, basis, try Tableau(lp: lp, basis: basis, x: [2.5, 0, 0, 0, 0]))
    }

    @Test func aColumnWithoutABoundIsEliminatedExactly() throws {
        let (third, inf) = (1.0 / 3, Double.infinity)
        let (lp, _, tableau) = try modelOfTheElimination()
        try #require(tableau.rho(position: 0) == [1, -third])
        let before = tableau.row(ofBasicColumn: 0)
        // x₁ is free and has the entry 2⁻⁵⁴, exactly: a coefficient that is not 0 on a column
        // that can go either way without limit.
        #expect(before.structural.map(\.column) == [0, 1, 2, 3, 4] && onColumn(1, of: before) == [0x1p-54, 0, 0])
        #expect(onColumn(3, of: before) == [third, 0, 0] && onLogical(1, of: before) == [third, 0, 0])

        // Both rows of x₁ qualify (every other column has a bound, both logicals are fixed);
        // row 1 has the larger coefficient, 3 against 1. q = fl(2⁻⁵⁴ / 3), and what the
        // quotient misses is 2⁻⁵⁴ − 3·q = 2⁻¹⁰⁸, exactly: ε = 2⁻¹⁰⁸ / 3, upward.
        var row = before
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)))
        let (q, epsilon) = (0x1p-54 / 3, (0x1p-108 / 3).nextUp)
        #expect(0x1p-54.addingProduct(-q, 3) == 0x1p-108 && epsilon > 0 && epsilon <= 1e-32)
        // x₁ has left the row. x₃, the other column of row 1 (coefficient −1), has moved by
        // +q, which the double fl(1/3) cannot hold: it is the low part, and ε is the error.
        // The logical of row 1 has the same three numbers.
        #expect(row.structural.map(\.column) == [0, 2, 3, 4] && row.logical.map(\.row) == [0, 1])
        #expect(onColumn(3, of: row) == [third, q, epsilon])
        #expect(onLogical(1, of: row) == [third, q, epsilon])
        // Row 0 was not chosen: its columns and its logical are as they were, bit for bit.
        for k in [0, 2, 4] as [Int32] { #expect(onColumn(k, of: row) == onColumn(k, of: before), "column \(k)") }
        #expect(onLogical(0, of: row) == onLogical(0, of: before) && row.basicColumn == 0 && row.value == 2.5)

        // The row is still an identity, now without x₁: at 5 points with x₁ = ±1e12 its left
        // side is 0 within its bounds (the largest bound is 1.5e-20, measured: ε on a row
        // activity of 3e12, and what evaluating at that size loses). Before, the row had
        // 2⁻⁵⁴·x₁ = ±5.6e-5 there, on a column it cannot bound; left out and not eliminated,
        // that term is what the row is off by.
        var generator = SeededGenerator(seed: 0x0510)
        var (largestBound, withoutX1) = (0.0, before)
        withoutX1.structural.removeAll { $0.column == 1 }
        for sign in [1.0, -1, 1, -1, 1] {
            var x = (0..<5).map { _ in generator.uniform(in: -1e3...1e3) }
            x[1] = sign * 1e12
            let left = leftSide(of: row, lp: lp, at: x)
            #expect(abs(left.value + left.low) <= left.bound, "\(x): \(left)")
            largestBound = max(largestBound, left.bound)
            let dropped = leftSide(of: withoutX1, lp: lp, at: x)
            #expect(abs(abs(dropped.value + dropped.low) - 5.6e-5) <= 1e-6 && abs(dropped.value) > dropped.bound, "\(x): \(dropped)")
        }
        #expect(largestBound > 0 && largestBound <= 1e-18, "the largest bound is \(largestBound)")

        // A column each of whose rows holds another column without a bound: with x₃ and x₄
        // free as well, neither row qualifies. `false`, and the row is as it was.
        let noBounds = GomoryCuts.bounds(of: lp, lower: [0, -inf, 0, -inf, -inf], upper: [10, inf, 10, inf, inf])
        var refused = before
        #expect(!GomoryCuts.eliminate(column: 1, in: &refused, lp: lp, bounds: noBounds))
        #expect(same(refused, before))

        // A row with both sides infinite: its activity is not bounded either (x₁ is in it), so
        // its logical has no bound and the row does not qualify, although its coefficient is
        // the larger. Row 0 is taken: q = 2⁻⁵⁴ exactly and ε = 0. Its columns move by −q times
        // their coefficients, each into the low part; row 1 is not touched.
        let sideless = lp.withRowBounds(rl: [2.5, -inf], ru: [2.5, inf])
        var throughRow0 = before
        #expect(GomoryCuts.eliminate(column: 1, in: &throughRow0, lp: sideless, bounds: GomoryCuts.bounds(of: sideless)))
        #expect(throughRow0.structural.map(\.column) == [0, 2, 3, 4])
        #expect(onColumn(0, of: throughRow0) == [1, -0x1p-54, 0] && onColumn(2, of: throughRow0) == [0.25, -0x1p-56, 0])
        #expect(onColumn(4, of: throughRow0) == [1, -0x1p-54, 0] && onLogical(0, of: throughRow0) == [-1, 0x1p-54, 0])
        #expect(onColumn(3, of: throughRow0) == [third, 0, 0] && onLogical(1, of: throughRow0) == [third, 0, 0])
        // With x₄ free besides, row 0 does not qualify either.
        let neither = GomoryCuts.bounds(of: sideless, lower: [0, -inf, 0, 0, -inf], upper: [10, inf, 10, 1e9, inf])
        var untouched = before
        #expect(!GomoryCuts.eliminate(column: 1, in: &untouched, lp: sideless, bounds: neither) && same(untouched, before))
    }

    // The row's cases leave these unseen: a column of the eliminating row that had no entry;
    // an entry that the move makes exactly 0; the low part and the error of the eliminated
    // entry in ε; the 2⁻¹⁰⁷⁴ of a remainder that is not exact, for either of its two reasons;
    // an entry that is 0 with an error; the choice among rows (a tie, a negative coefficient,
    // a row that does not qualify); what counts as a bound; a stored zero.
    @Test func theEliminationMovesEveryColumnOfItsRowAndPaysForItsQuotient() {
        let (third, inf, tiny) = (1.0 / 3, Double.infinity, Double.leastNonzeroMagnitude)
        // One row, x₀ + 3·x₁ + 0.5·x₂ ≤ 8: x₀ in [0, 5], x₁ free, x₂ in [0, +∞) (one finite side
        // is a bound), and the logical has its upper side.
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 3, 0.5]], rl: [-inf], ru: [8], xl: [0, -inf, 0], xu: [5, inf, inf], integer: [])
        let bounds = GomoryCuts.bounds(of: lp)

        // The entry 6 on x₁ alone: q = 2, exactly. Columns that had no entry get one, in
        // order, on either side of the column that leaves; the logical too. Nothing is lost.
        var row = handRow([(1, 6, 0, 0)])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: bounds))
        #expect(row.structural.map(\.column) == [0, 2] && row.logical.map(\.row) == [0])
        #expect(onColumn(0, of: row) == [-2, 0, 0] && onColumn(2, of: row) == [-1, 0, 0] && onLogical(0, of: row) == [2, 0, 0])
        // An entry that the move makes exactly 0, with nothing lost, leaves the row: 2 − 2·1 on
        // x₀ and −2 + 2 on the logical.
        row = handRow([(0, 2, 0, 0), (1, 6, 0, 0)], logical: [(0, -2, 0, 0)])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: bounds))
        #expect(row.structural.map(\.column) == [2] && row.logical.isEmpty && onColumn(2, of: row) == [-1, 0, 0])

        // ε. The entry 1: q = fl(1/3) and the remainder of the division is 1 − 3·q = 2⁻⁵⁴:
        // ε = 2⁻⁵⁴ / 3, upward. Each column takes ε times its coefficient in magnitude.
        var epsilon = (0x1p-54 / 3).nextUp
        row = handRow([(1, 1, 0, 0)])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: bounds))
        #expect(onColumn(0, of: row) == [-third, 0, epsilon] && onColumn(2, of: row) == [-third / 2, 0, epsilon / 2])
        #expect(onLogical(0, of: row) == [third, 0, epsilon])
        // The low part and the error of the eliminated entry are part of what q may be off
        // by: (6, 2⁻⁶⁰, 2⁻⁷⁰) has q = 2 with no remainder and ε = (2⁻⁶⁰ + 2⁻⁷⁰) / 3, upward: not
        // below the quotient (ε·3 is at least the numerator), and the double below it is.
        let numerator = 0x1p-60 + 0x1p-70
        epsilon = Tableau.quotientUpward(numerator, 3)
        #expect((-numerator).addingProduct(epsilon, 3) >= 0 && (-numerator).addingProduct(epsilon.nextDown, 3) < 0)
        row = handRow([(1, 6, 0x1p-60, 0x1p-70)])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: bounds))
        #expect(onColumn(0, of: row) == [-2, 0, epsilon] && onColumn(2, of: row) == [-1, 0, epsilon / 2])
        #expect(onLogical(0, of: row) == [2, 0, epsilon])
        // An entry that is 0 with an error: q = 0 and no column moves, but q is known only
        // to within ε = (2⁻¹⁰⁷⁴ + 2⁻⁷⁰) / 2, upward, and every column of the row takes that; the
        // logical gets the entry 0 with it.
        epsilon = (0x1p-70).nextUp / 2
        row = handRow([(0, 5, 0, 0), (1, 0, 0, 0x1p-70)])
        let doubled = denseMIP(c: [1, 1], rows: [[1, 2]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: doubled, bounds: GomoryCuts.bounds(of: doubled)))
        #expect(row.structural.map(\.column) == [0] && onColumn(0, of: row) == [5, 0, epsilon] && onLogical(0, of: row) == [0, 0, epsilon])

        // The 2⁻¹⁰⁷⁴ of a remainder that is not exact (`F2_u_is_needed`): the entry 2⁻¹⁰⁷⁴ over
        // the coefficient fl(1/3) gives q = 3·2⁻¹⁰⁷⁴, and the remainder, 2⁻¹¹²⁸, is 0 in doubles.
        // Without the charge ε would be 0 and q taken for exact. With it ε = 2⁻¹⁰⁷⁴ / fl(1/3),
        // upward: 4·2⁻¹⁰⁷⁴. On x₀ (coefficient 1) the error is 6·2⁻¹⁰⁷⁴: one for the step's own
        // product below 2⁻⁹⁶⁸, and ε·1 stepped up once more for the same reason.
        let small = denseMIP(c: [1, 1], rows: [[1, third]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        row = handRow([(1, tiny, 0, 0)])
        #expect(tiny / third == 3 * tiny && tiny.addingProduct(-3 * tiny, third) == 0)
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: small, bounds: GomoryCuts.bounds(of: small)))
        #expect(onColumn(0, of: row) == [-3 * tiny, 0, 6 * tiny] && onLogical(0, of: row) == [3 * tiny, 0, 5 * tiny])
        // And where q is subnormal, whatever the product: 3·2⁻⁹⁶⁰ over 2⁹⁰ is 3·2⁻¹⁰⁵⁰ with no
        // remainder, and the product q·a is in the certified range. ε = 2⁻¹⁰⁷⁴ / 2⁹⁰, upward:
        // 2⁻¹⁰⁷⁴. On x₀ the error is 3·2⁻¹⁰⁷⁴ (the step's own 1, and ε·1 stepped up).
        let large = denseMIP(c: [1, 1], rows: [[1, 0x1p90]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        row = handRow([(1, 3 * 0x1p-960, 0, 0)])
        #expect((3 * 0x1p-960 / 0x1p90).isSubnormal && 3 * 0x1p-960 >= Tableau.smallestCertifiedProduct)
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: large, bounds: GomoryCuts.bounds(of: large)))
        #expect(onColumn(0, of: row) == [-3 * 0x1p-1050, 0, 3 * tiny] && onLogical(0, of: row) == [3 * 0x1p-1050, 0, 2 * tiny])

        // The choice. Rows x₀ + x₁ ≤ 8, −3·x₁ + x₂ ≤ 8 and 3·x₁ + x₃ ≤ 8: the largest coefficient
        // in magnitude, and of the two rows that have it the lower one. q = 6 / −3 = −2.
        let three = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 0, 0], [0, -3, 1, 0], [0, 3, 0, 1]], rl: [-inf, -inf, -inf], ru: [8, 8, 8],
            xl: [0, -inf, 0, 0], xu: [5, inf, 5, 5], integer: [])
        func chosen(_ lp: CompiledLP, lower: [Double]? = nil, upper: [Double]? = nil) -> Tableau.Row? {
            var row = handRow([(1, 6, 0, 0)])
            return GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp, lower: lower, upper: upper))
                ? row : nil
        }
        let byRow1 = chosen(three)
        #expect(byRow1.map { onColumn(2, of: $0) } == [2, 0, 0] && byRow1.map { onLogical(1, of: $0) } == [-2, 0, 0])
        #expect(byRow1?.structural.count == 1 && byRow1?.logical.count == 1)
        // A row qualifies only when every other column of it has a bound: with x₂ free, row 2
        // is taken (q = 2). A NaN is no bound; one finite side is one.
        for (lower, upper) in [(-inf, inf), (Double.nan, inf), (-inf, Double.nan)] {
            let byRow2 = chosen(three, lower: [0, -inf, lower, 0], upper: [5, inf, upper, 5])
            #expect(byRow2.map { onColumn(3, of: $0) } == [-2, 0, 0], "\(lower), \(upper)")
            #expect(byRow2.map { onLogical(2, of: $0) } == [2, 0, 0], "\(lower), \(upper)")
        }
        #expect(chosen(three, lower: [0, -inf, -inf, 0], upper: [5, inf, 7, 5]).map { onLogical(1, of: $0) } == [-2, 0, 0])
        // And only when its logical has a bound: with row 1 sideless, row 2 again; with rows
        // 1 and 2 sideless, row 0, the smallest coefficient (q = 6); with none, no row.
        #expect(chosen(three.withRowBounds(rl: [-inf, -inf, -inf], ru: [8, inf, 8])).map { onLogical(2, of: $0) } == [2, 0, 0])
        #expect(chosen(three.withRowBounds(rl: [-inf, -inf, -inf], ru: [8, inf, inf])).map { onLogical(0, of: $0) } == [6, 0, 0])
        #expect(chosen(three.withRowBounds(rl: [-inf, -inf, -inf], ru: [inf, inf, inf])) == nil)

        // A stored zero puts no column into a row: x₂, free, with a stored 0 in the row does
        // not disqualify it and gets no entry.
        let stored = CompiledLP(
            a: SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [1, 3, 0]), c: [1, 1, 1],
            sense: .minimize, xl: [0, -inf, -inf], xu: [5, inf, inf], rl: [-inf], ru: [8], integerColumns: [])
        row = handRow([(1, 6, 0, 0)])
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: stored, bounds: GomoryCuts.bounds(of: stored)))
        #expect(row.structural.map(\.column) == [0] && onColumn(0, of: row) == [-2, 0, 0] && onLogical(0, of: row) == [2, 0, 0])
    }

    @Test func anEliminationThatIsNotFiniteLeavesTheRowAsItWas() {
        let inf = Double.infinity
        let lp = denseMIP(c: [1, 1, 1], rows: [[1, 3, 0.5]], rl: [-inf], ru: [8], xl: [0, -inf, 0], xu: [5, inf, inf], integer: [])
        /// Whether the elimination of x₁ from the row is refused and the row left bit for bit.
        func refused(_ row: Tableau.Row, _ lp: CompiledLP) -> Bool {
            var moved = row
            return !GomoryCuts.eliminate(column: 1, in: &moved, lp: lp, bounds: GomoryCuts.bounds(of: lp)) && same(moved, row)
        }
        // The same row with finite numbers is eliminated: the refusals below are for what is
        // not finite and for nothing else.
        var fine = handRow([(0, 1, 0, 0), (1, 6, 0, 0)], logical: [(0, -1, 0, 0)])
        #expect(GomoryCuts.eliminate(column: 1, in: &fine, lp: lp, bounds: GomoryCuts.bounds(of: lp)))
        // The eliminated entry itself: an error that is infinite (a sum that was not finite)
        // or not a number, an entry or a low part that is not finite.
        for broken in [(6, 0, inf), (6, 0, Double.nan), (inf, 0, 0), (Double.nan, 0, 0), (6, inf, 0), (6, Double.nan, 0)] {
            #expect(refused(handRow([(0, 1, 0, 0), (1, broken.0, broken.1, broken.2)]), lp), "\(broken)")
        }
        // An error so large that ε overflows.
        #expect(refused(handRow([(1, 6, 0, 1e308)]), denseMIP(
            c: [1, 1], rows: [[1, 0x1p-20]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])))
        // A quotient that overflows: 1e300 over 1e-300.
        let steep = denseMIP(c: [1, 1], rows: [[1, 1e-300]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        #expect(refused(handRow([(1, 1e300, 0, 0)]), steep))
        // A column of the row whose move overflows: q = 1e300 times the coefficient 1e10.
        let wide = denseMIP(c: [1, 1], rows: [[1e10, 1e-100]], rl: [-inf], ru: [8], xl: [0, -inf], xu: [5, inf], integer: [])
        #expect(refused(handRow([(0, 1, 0, 0), (1, 1e200, 0, 0)]), wide))
        // A column of the row, or its logical, that was not finite before.
        #expect(refused(handRow([(0, 1, 0, inf), (1, 6, 0, 0)]), lp))
        #expect(refused(handRow([(0, Double.nan, 0, 0), (1, 6, 0, 0)]), lp))
        #expect(refused(handRow([(1, 6, 0, 0)], logical: [(0, Double.nan, 0, 0)]), lp))
        #expect(refused(handRow([(1, 6, 0, 0)], logical: [(0, 1, 0, inf)]), lp))
        // With q = 0 no product is taken, and an error that is not a number is still seen: the
        // entry 0 with the error 2⁻⁷⁰ on x₁, beside a column whose error is a NaN.
        #expect(refused(handRow([(0, 1, 0, Double.nan), (1, 0, 0, 0x1p-70)]), lp))
        #expect(refused(handRow([(1, 0, 0, 0x1p-70)], logical: [(0, 1, 0, Double.nan)]), lp))
    }

    @Test func aQuotientIsRoundedUpward() {
        let (third, tiny) = (1.0 / 3, Double.leastNonzeroMagnitude)
        // fl(1/3) is below 1/3: the next double. fl(1/10) is above 1/10: as it is. An exact
        // quotient, and 0, as they are.
        #expect(Tableau.quotientUpward(1, 3) == third.nextUp && (1.0).addingProduct(-third, 3) > 0)
        #expect(Tableau.quotientUpward(1, 10) == 0.1 && (1.0).addingProduct(-0.1, 10) < 0)
        #expect(Tableau.quotientUpward(6, 3) == 2 && Tableau.quotientUpward(0, 3) == 0)
        // Where the remainder is not to be trusted the quotient is stepped up without asking,
        // as a product is: below 2⁻⁹⁶⁸ (2⁻¹⁰⁷⁴ / fl(1/3) is 3.0000000000000004·2⁻¹⁰⁷⁴, and 3·2⁻¹⁰⁷⁴
        // to nearest; an exact 2⁻¹⁰⁰⁰ / 2 is stepped up too), and a quotient that is subnormal
        // or underflowed to 0.
        #expect(Tableau.quotientUpward(tiny, third) == 4 * tiny && tiny / third == 3 * tiny)
        #expect(Tableau.quotientUpward(0x1p-1000, 2) == (0x1p-1001).nextUp)
        #expect(Tableau.quotientUpward(3 * 0x1p-960, 0x1p90) == 3 * 0x1p-1050 + tiny)
        #expect(Tableau.quotientUpward(tiny, 0x1p90) == tiny && tiny / 0x1p90 == 0)
        #expect(Tableau.quotientUpward(0x1p-968, 1) == 0x1p-968)
        // Never below the quotient, and never more than one double above the nearest: a fixed
        // sequence of 1,000 pairs (the sign of x − q·y is exact in this range).
        var generator = SeededGenerator(seed: 0x0510)
        for _ in 0..<1000 {
            let (x, y) = (generator.uniform(in: 0...1e6), generator.uniform(in: 1e-6...1e6))
            let q = Tableau.quotientUpward(x, y)
            #expect(x.addingProduct(-q, y) <= 0 && (q == x / y || q == (x / y).nextUp), "\(x) / \(y)")
        }
        // Not finite as the quotient is.
        #expect(Tableau.quotientUpward(1e300, 1e-300) == .infinity && Tableau.quotientUpward(.nan, 3).isNaN)
        #expect(Tableau.quotientUpward(.infinity, 3) == .infinity)
    }
}

extension CutTests {
    // MARK: The shifted row of a whole row (CUT-05.11)

    /// Six columns and four rows for hand-built rows: the shift reads the bounds, the
    /// statuses, the integer columns and the point, and the rows only for the logicals and
    /// for an elimination.
    /// - x₀ integer in [−4, 10], basic; x₁ integer in [1, 6], at lower; x₂ in [−2, 4], at upper;
    ///   x₃ fixed at 2.5; x₄ integer and free; x₅ in [0, 5], at lower.
    /// - row 0, x₀ + x₁ + x₂ + x₃ ≥ 2, at lower: its logical is in [2, 22.5], the upper end from
    ///   the activity; row 1, 2·x₄ + x₅ ≤ 7, at upper: in (−∞, 7]; row 2, x₁ + x₅ = 3, fixed:
    ///   [3, 3]; row 3, x₀ + x₁ ≤ 9, an integer row, its logical basic: in [−3, 9].
    private func shiftedModel(
        xl: [Double] = [-4, 1, -2, 2.5, -.infinity, 0], xu: [Double] = [10, 6, 4, 2.5, .infinity, 5],
        rl: [Double] = [2, -.infinity, 3, -.infinity], ru: [Double] = [.infinity, 7, 3, 9],
        status: [BasisStatus] = [.basic, .atLower, .atUpper, .fixed, .free, .atLower, .atLower, .atUpper, .fixed, .basic]
    ) -> (lp: CompiledLP, basis: Basis) {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1, 1], rows: [[1, 1, 1, 1, 0, 0], [0, 0, 0, 0, 2, 1], [0, 1, 0, 0, 0, 1], [1, 1, 0, 0, 0, 0]],
            rl: rl, ru: ru, xl: xl, xu: xu, integer: [0, 1, 4])
        return (lp, Basis(status: status, basic: [0, 9]))
    }

    /// The hand-built row of `shiftedModel`: 1 on x₀, 0.5 on x₁, 0.25 on x₂ and −1.25 on the
    /// fixed x₃, every entry exact, and what a case adds. With x₀ measured from the bound b
    /// the right-hand side is −(b + 0.5·1 + 0.25·4 − 1.25·2.5) = 1.625 − b.
    private func shiftedRow(
        _ more: [(column: Int32, entry: Double, low: Double, error: Double)] = [],
        logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
    ) -> Tableau.Row {
        let base: [(column: Int32, entry: Double, low: Double, error: Double)] =
            [(0, 1, 0, 0), (1, 0.5, 0, 0), (2, 0.25, 0, 0), (3, -1.25, 0, 0)]
        return Tableau.Row(structural: base + more, logical: logical, basicColumn: 0, value: 99)
    }

    /// The shift of a row of `shiftedModel` at a point (x₀ = 1 and every other column where
    /// its status says, unless given).
    private func shift(
        _ row: Tableau.Row, _ model: (lp: CompiledLP, basis: Basis), x: [Double] = [1, 1, 4, 2.5, 0, 0],
        bounds: GomoryCuts.Bounds? = nil, integer: [Bool]? = nil
    ) -> Result<GomoryCuts.Shifted, GomoryCuts.Refusal> {
        GomoryCuts.shifted(row, lp: model.lp, basis: model.basis, x: x, bounds: bounds, integer: integer)
    }

    /// The reason a row was refused for; `nil` when it was shifted.
    private func refusal(_ result: Result<GomoryCuts.Shifted, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }

    /// A term by its numbers: no error, at lower, continuous and nonbasic unless said.
    private func term(
        _ column: Int32, _ coefficient: Double, error: Double = 0, from bound: Double, atUpper: Bool = false,
        isInteger: Bool = false, isBasic: Bool = false, range: Double, distance: Double = 0
    ) -> GomoryCuts.Shifted.Term {
        GomoryCuts.Shifted.Term(
            column: column, coefficient: coefficient, error: error, bound: bound, atUpper: atUpper, isInteger: isInteger,
            isBasic: isBasic, range: range, distance: distance)
    }

    @Test func everyColumnOfTheRowIsShifted() throws {
        let inf = Double.infinity
        let model = shiftedModel()
        // One nonbasic column at each bound: a′ is the entry at lower and its negative at
        // upper, the distance 0. x₁ is integer and its bound 1 is: its t is an integer. The
        // fixed x₃ has no term: its −1.25·2.5 is in the right-hand side.
        let onX1 = term(1, 0.5, from: 1, isInteger: true, range: 5)
        let onX2 = term(2, -0.25, from: 4, atUpper: true, range: 6)
        // The basic x₀ in [−4, 10], at the value 1: from its nearer bound, −4, at the distance 5.
        var shifted = try shift(shiftedRow(), model).get()
        #expect(shifted.terms == [term(0, 1, from: -4, isInteger: true, isBasic: true, range: 14, distance: 5), onX1, onX2])
        #expect(shifted.fraction == 0.625 && shifted.valueError == 0)
        // At 3 both bounds are 7 away: the lower one.
        shifted = try shift(shiftedRow(), model, x: [3, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.first == term(0, 1, from: -4, isInteger: true, isBasic: true, range: 14, distance: 7))
        // At 8 the upper bound is nearer: a′ = −1, the distance 2, and the right-hand side is
        // 1.625 − 10 = −8.375, with the same fraction.
        shifted = try shift(shiftedRow(), model, x: [8, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms == [term(0, -1, from: 10, atUpper: true, isInteger: true, isBasic: true, range: 14, distance: 2), onX1, onX2])
        #expect(shifted.fraction == 0.625 && shifted.valueError == 0)
        // The point misses a bound by a tolerance: the distance is 0, never below.
        shifted = try shift(shiftedRow(), model, x: [-4 - 1e-9, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.first == term(0, 1, from: -4, isInteger: true, isBasic: true, range: 14))
        shifted = try shift(shiftedRow(), model, x: [10 + 1e-9, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.first == term(0, -1, from: 10, atUpper: true, isInteger: true, isBasic: true, range: 14))
        // In [0, +∞) at 30: from 0, the only bound, with an infinite range.
        let open = shiftedModel(xl: [0, 1, -2, 2.5, -inf, 0], xu: [inf, 6, 4, 2.5, inf, 5])
        shifted = try shift(shiftedRow(), open, x: [30, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.first == term(0, 1, from: 0, isInteger: true, isBasic: true, range: inf, distance: 30))
        #expect(shifted.fraction == 0.625)

        // A status that names a bound that is not there: `.atLower` with the lower bound −∞,
        // or a NaN, and the upper bound 5 is measured from 5; `.atUpper` with the upper bound
        // +∞ from the lower one. The distance of a nonbasic column is 0 either way.
        for missing in [-inf, Double.nan] {
            let bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, missing], upper: [10, 6, 4, 2.5, inf, 5])
            shifted = try shift(shiftedRow([(5, 0.5, 0, 0)]), model, bounds: bounds).get()
            #expect(shifted.terms.last == term(5, -0.5, from: 5, atUpper: true, range: inf), "\(missing)")
            #expect(shifted.fraction == 0.125, "\(missing)")     // 5.625 − 0.5·5
        }
        for missing in [inf, Double.nan] {
            let bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, 0], upper: [10, 6, missing, 2.5, inf, 5])
            shifted = try shift(shiftedRow(), model, bounds: bounds).get()
            #expect(shifted.terms.last == term(2, 0.25, from: -2, range: inf), "\(missing)")
            #expect(shifted.fraction == 0.125, "\(missing)")     // 4 − 0.5 + 0.5 + 3.125
        }

        // A `.fixed` column whose two bounds differ (the bounds given are wider than those
        // the LP was solved with) is measured like a basic column: x₃ in [2.25, 4] at 2.5,
        // from 2.25 at the distance 0.25. It is not basic.
        var bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.25, -inf, 0], upper: [10, 6, 4, 4, inf, 5])
        shifted = try shift(shiftedRow(), model, bounds: bounds).get()
        #expect(shifted.terms.last == term(3, -1.25, from: 2.25, range: 1.75, distance: 0.25))
        #expect(shifted.terms.count == 4 && shifted.fraction == 0.3125)     // 4 − 0.5 − 1 + 1.25·2.25
        // And a `.free` column to which the bounds given give one: x₄ in [−1, +∞) at 0.
        bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -1, 0], upper: [10, 6, 4, 2.5, inf, 5])
        shifted = try shift(shiftedRow([(4, 0.5, 0, 0)]), model, bounds: bounds).get()
        #expect(shifted.terms.last == term(4, 0.5, from: -1, isInteger: true, range: inf, distance: 1))
        #expect(shifted.fraction == 0.125)     // 5.625 + 0.5

        // When a t is an integer: the column is flagged and the bound it is measured from is
        // an integer. x₁ from 1.5 is not; nor from −0.1, where the range 0.7 + 0.1 is rounded
        // upward (0.7999999999999999 to nearest, below the difference of the two doubles).
        bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, 1.5, -2, 2.5, -inf, 0], upper: [10, 6, 4, 2.5, inf, 5])
        shifted = try shift(shiftedRow(), model, bounds: bounds).get()
        #expect(shifted.terms[1] == term(1, 0.5, from: 1.5, range: 4.5) && shifted.fraction == 0.375)
        bounds = GomoryCuts.bounds(of: model.lp, lower: [-4, -0.1, -2, 2.5, -inf, 0], upper: [10, 0.7, 4, 2.5, inf, 5])
        shifted = try shift(shiftedRow(), model, bounds: bounds).get()
        #expect(shifted.terms[1] == term(1, 0.5, from: -0.1, range: 0.8) && 0.7 + 0.1 == 0.7999999999999999)
        // A flag that is given and says no: x₁ from 1 is continuous then.
        var flags = GomoryCuts.integerFlags(of: model.lp)
        flags[1] = false
        shifted = try shift(shiftedRow(), model, integer: flags).get()
        #expect(shifted.terms[1] == term(1, 0.5, from: 1, range: 5))

        // The logicals, numbered n + i. That of row 0, at lower: from the side 2, with the
        // range that the activity gives it, 22.5 − 2. That of the equality row 2, fixed: no
        // term, its 0.5·3 in the right-hand side. That of row 3, basic, at the activity
        // x₀ + x₁ = 2: from −3, the nearer end of [−3, 9], and an integer t (an integer row and
        // an integral bound). 5.625 + 0.75·2 − 0.5·3 + 0.5·3 = 7.125.
        shifted = try shift(shiftedRow(logical: [(0, -0.75, 0, 0), (2, 0.5, 0, 0), (3, 0.5, 0, 0)]), model).get()
        #expect(shifted.terms.map(\.column) == [0, 1, 2, 6, 9])
        #expect(shifted.terms[3] == term(6, -0.75, from: 2, range: 20.5))
        #expect(shifted.terms[4] == term(9, 0.5, from: -3, isInteger: true, isBasic: true, range: 12, distance: 5))
        #expect(shifted.fraction == 0.125 && shifted.valueError == 0)
        // At x₀ = 6 the activity of row 3 is 7: from 9, at upper, at the distance 2. With the
        // side 8.5 in place of 9 the bound is not an integer, and neither is t.
        shifted = try shift(shiftedRow(logical: [(3, 0.5, 0, 0)]), model, x: [6, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.last == term(9, -0.5, from: 9, atUpper: true, isInteger: true, isBasic: true, range: 12, distance: 2))
        let halves = shiftedModel(ru: [inf, 7, 3, 8.5])
        shifted = try shift(shiftedRow(logical: [(3, 0.5, 0, 0)]), halves, x: [6, 1, 4, 2.5, 0, 0]).get()
        #expect(shifted.terms.last == term(9, -0.5, from: 8.5, atUpper: true, isBasic: true, range: 11.5, distance: 1.5))

        // A column without a bound that is integer, with an entry that is exactly an integer,
        // takes no part: x₄ free with the entry 1, or −3. No term, no refusal, and the
        // right-hand side as without it. So for a logical: with x₀ free and row 3 without a
        // side its logical has no bound; the row is an integer row, and the entry 2 is one.
        for entry in [1.0, -3] {
            shifted = try shift(shiftedRow([(4, entry, 0, 0)]), model).get()
            #expect(shifted.terms.map(\.column) == [0, 1, 2] && shifted.fraction == 0.625, "\(entry)")
        }
        let sideless = shiftedModel(xl: [-inf, 1, -2, 2.5, -inf, 0], xu: [inf, 6, 4, 2.5, inf, 5], ru: [inf, 7, 3, inf])
        shifted = try shift(shiftedRow(logical: [(3, 2, 0, 0)]), sideless).get()
        // (x₀ itself, free and integer with the entry 1, takes no part either: −0.5 − 1 + 3.125.)
        #expect(shifted.terms.map(\.column) == [1, 2] && shifted.fraction == 0.625)
        // With a low part of 2⁻⁶⁰ the entry on x₄ is not known to be an integer, and where no
        // row qualifies to eliminate the column (x₅, the other column of its row, free too)
        // the row is refused with it. A column whose pair is [5, 2] refuses the row as well.
        // (`aRowThatCannotBeShiftedSaysWhy` has the other refusals.)
        let noRow = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, -inf], upper: [10, 6, 4, 2.5, inf, inf])
        #expect(refusal(shift(shiftedRow([(4, 1, 0x1p-60, 0)]), model, bounds: noRow)) == .unbounded(column: 4))
        let crossed = GomoryCuts.bounds(of: model.lp, lower: [-4, 5, -2, 2.5, -inf, 0], upper: [10, 2, 4, 2.5, inf, 5])
        #expect(refusal(shift(shiftedRow(), model, bounds: crossed)) == .crossedBounds(column: 1))
    }

    @Test func aRowThatCannotBeShiftedSaysWhy() {
        let inf = Double.infinity
        let model = shiftedModel()
        // x₄ is free and its only row holds x₅: with x₅ free as well, no row qualifies.
        let noRow = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, -inf], upper: [10, 6, 4, 2.5, inf, inf])
        // The entry exactly 1 on the integer x₄ takes no part. With a low part of 2⁻⁶⁰, or an
        // error, it is not known to be an integer: the column must be eliminated, and cannot.
        #expect(refusal(shift(shiftedRow([(4, 1, 0, 0)]), model, bounds: noRow)) == nil)
        #expect(refusal(shift(shiftedRow([(4, 1, 0x1p-60, 0)]), model, bounds: noRow)) == .unbounded(column: 4))
        #expect(refusal(shift(shiftedRow([(4, 1, 0, 0x1p-70)]), model, bounds: noRow)) == .unbounded(column: 4))
        #expect(refusal(shift(shiftedRow([(4, 0.5, 0, 0)]), model, bounds: noRow)) == .unbounded(column: 4))
        // An exact integer on a column that is not flagged integer is a coefficient like any
        // other: it is not skipped.
        var flags = GomoryCuts.integerFlags(of: model.lp)
        flags[4] = false
        #expect(refusal(shift(shiftedRow([(4, 1, 0, 0)]), model, bounds: noRow, integer: flags)) == .unbounded(column: 4))
        // A logical without a bound cannot be eliminated: row 1 without its side (its activity
        // has none: x₄ is free). The column is n + 1.
        let sideless = shiftedModel(ru: [inf, inf, 3, 9])
        #expect(refusal(shift(shiftedRow(logical: [(1, 0.5, 0, 0)]), sideless)) == .unbounded(column: 7))

        // A column of the row whose pair is crossed: x₁ in [5, 2]; and the logical of row 0
        // with the side 30 above an activity of at most 22.5.
        let crossed = GomoryCuts.bounds(of: model.lp, lower: [-4, 5, -2, 2.5, -inf, 0], upper: [10, 2, 4, 2.5, inf, 5])
        #expect(refusal(shift(shiftedRow(), model, bounds: crossed)) == .crossedBounds(column: 1))
        let far = shiftedModel(rl: [30, -inf, 3, -inf])
        #expect(refusal(shift(shiftedRow(logical: [(0, -0.75, 0, 0)]), far)) == .crossedBounds(column: 6))
        // A crossed pair on a column that is not in the row is not the row's business.
        #expect(refusal(shift(shiftedRow(), far)) == nil)
        // It is seen before an elimination is tried: with x₄ besides, which no row eliminates.
        let both = GomoryCuts.bounds(of: model.lp, lower: [-4, 5, -2, 2.5, -inf, -inf], upper: [10, 2, 4, 2.5, inf, inf])
        #expect(refusal(shift(shiftedRow([(4, 0.5, 0, 0)]), model, bounds: both)) == .crossedBounds(column: 1))
        // And on a column that an elimination brings into the row: x₄ is eliminated through
        // row 1, which puts an entry on x₅, in [5, 2] here.
        let entering = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, 5], upper: [10, 6, 4, 2.5, inf, 2])
        #expect(refusal(shift(shiftedRow([(4, 0.5, 0, 0)]), model, bounds: entering)) == .crossedBounds(column: 5))

        // What is not finite, and an error below 0, which bounds nothing: on a structural
        // column, on a fixed one, on a logical.
        let brokenEntries: [(Double, Double, Double)] = [
            (0.5, 0, -0x1p-60), (0.5, 0, inf), (0.5, 0, .nan), (inf, 0, 0), (.nan, 0, 0), (0.5, inf, 0), (0.5, .nan, 0),
        ]
        for broken in brokenEntries {
            #expect(refusal(shift(shiftedRow([(5, broken.0, broken.1, broken.2)]), model)) == .notFinite, "\(broken)")
            #expect(refusal(shift(shiftedRow(logical: [(2, broken.0, broken.1, broken.2)]), model)) == .notFinite, "\(broken)")
        }
        // The whole row is checked before the first elimination and before the bounds are
        // looked at: with a column that no row eliminates, and with a crossed pair.
        #expect(refusal(shift(shiftedRow([(4, 0.5, 0, 0), (5, 0.5, 0, -1)]), model, bounds: noRow)) == .notFinite)
        #expect(refusal(shift(shiftedRow([(5, 0.5, 0, -1)]), model, bounds: crossed)) == .notFinite)
        // A product with a bound that overflows, and a sum of them that does. (x₅ in
        // [1e10, 1e11], at its lower bound.)
        let distant = shiftedModel(xl: [-4, 1, -2, 2.5, -inf, 1e10], xu: [10, 6, 4, 2.5, inf, 1e11])
        #expect(refusal(shift(shiftedRow([(5, 1, 0, 0)]), distant)) == nil)
        #expect(refusal(shift(shiftedRow([(5, 1e300, 0, 0)]), distant)) == .notFinite)
        let huge = shiftedModel(
            xl: [-4, 1, -2, 2.5, -inf, -1e300], xu: [10, 6, 4, 2.5, inf, 5], rl: [2, -inf, -1e300, -inf], ru: [inf, 7, -1e300, 9])
        #expect(refusal(shift(shiftedRow([(5, 1e8, 0, 0)], logical: [(2, 1e8, 0, 0)]), huge)) == .notFinite)
        // An error times a bound that overflows.
        #expect(refusal(shift(shiftedRow([(5, 1, 0, 1e300)]), distant)) == .notFinite)

        // A right-hand side that is an integer, or within 0.01 of one, has no fraction to cut
        // with: x₃'s entry −1 in place of −1.25 gives 1 − (−4) = 5.
        var whole = shiftedRow()
        whole.structural[3].entry = -1
        #expect(refusal(shift(whole, model)) == .fraction)
    }

    @Test func anEliminationBeforeTheShiftChangesTheRightHandSide() throws {
        let third = 1.0 / 3
        // On the hand model: the entry 0.5 on the free x₄ is not an integer. Row 1,
        // 2·x₄ + x₅ ≤ 7, eliminates it with q = 0.25: x₅ gets −0.25 and the logical of row 1
        // +0.25. x₅ is at its lower bound 0; the logical is at its upper side 7 and takes
        // 0.25·7 out of the right-hand side: 5.625 − 1.75 = 3.875. Without the elimination
        // the fraction is 0.625.
        let model = shiftedModel()
        var shifted = try shift(shiftedRow([(4, 0.5, 0, 0)]), model).get()
        #expect(shifted.terms.map(\.column) == [0, 1, 2, 5, 7])
        #expect(shifted.terms[3] == term(5, -0.25, from: 0, range: 5))
        #expect(shifted.terms[4] == term(7, -0.25, from: 7, atUpper: true, range: .infinity))
        #expect(shifted.fraction == 0.875 && shifted.valueError == 0)

        // On a real row: the model of CUT-05.10 with x₁ free. The row of x₀ has 2⁻⁵⁴ on x₁; row
        // 1 eliminates it, and x₃ and the fixed logical of row 1 carry the quotient in their
        // low parts and ε in their errors. Every bound those two are measured from is 0, so
        // the right-hand side is 2.5 exactly: the fraction 0.5, no error.
        let (lp, basis, tableau) = try modelOfTheElimination()
        let row = tableau.row(ofBasicColumn: 0)
        shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [2.5, 0, 0, 0, 0]).get()
        #expect(shifted.terms.map(\.column) == [0, 2, 3, 4] && shifted.fraction == 0.5 && shifted.valueError == 0)
        // The term of x₃: the coefficient is the entry, fl(1/3), and its error what the entry
        // lacks of the exact coefficient: the low part, 2⁻⁵⁴/3, and ε, added upward.
        let (q, epsilon) = (0x1p-54 / 3, (0x1p-108 / 3).nextUp)
        #expect(shifted.terms[2] == term(3, third, error: Tableau.sumUpward(q, epsilon), from: 0, range: 1e9))
        // The row itself is not changed: the elimination works on a copy.
        #expect(same(row, tableau.row(ofBasicColumn: 0)))
    }

    @Test func theFractionComesFromTheBoundsOfEveryColumn() throws {
        // The model of CUT-05.10 with x₁ in [−1e9, 1e9]: x₁ is basic at 0, measured from −1e9
        // (the tie), and its entry 2⁻⁵⁴ moves the right-hand side by 2⁻⁵⁴·1e9 = 5.6e-8. The
        // fraction is not that of the textbook's x̄ = 2.5. The sum is exact here: no error.
        var (lp, basis, tableau) = try modelOfTheElimination(x1: (-1e9, 1e9))
        var shifted = try GomoryCuts.shifted(tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: [2.5, 0, 0, 0, 0]).get()
        #expect(abs(shifted.fraction - 0.5000000555111512) <= 1e-15 && shifted.fraction == 0.5 + 0x1p-54 * 1e9)
        #expect(shifted.valueError <= 1e-20)
        #expect(shifted.terms.map(\.column) == [0, 1, 2, 3, 4])
        #expect(shifted.terms[0] == term(0, 1, from: 0, isInteger: true, isBasic: true, range: 10, distance: 2.5))
        #expect(shifted.terms[1] == term(1, 0x1p-54, from: -1e9, isBasic: true, range: 2e9, distance: 1e9))
        // With [−1e15, 1e15] it is 0.056 off: the cut on the moved fraction is the valid one.
        (lp, basis, tableau) = try modelOfTheElimination(x1: (-1e15, 1e15))
        shifted = try GomoryCuts.shifted(tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: [2.5, 0, 0, 0, 0]).get()
        #expect(abs(shifted.fraction - 0.5555111512312578) <= 1e-12 && shifted.valueError <= 1e-20)

        // The fraction is not that of the point's coordinate. x₀ integer in [0, 10] basic, the
        // row 0.01·x₀ ≥ 0.005 nonbasic at lower: the right-hand side is 100·0.005 = 0.5 whether
        // the engine's point has x₀ = 0.5 or 0.49999.
        let small = denseMIP(c: [1], rows: [[0.01]], rl: [0.005], ru: [.infinity], xu: [10], integer: [0])
        let smallBasis = Basis(status: [.basic, .atLower], basic: [0])
        var fractions: [Double] = []
        for coordinate in [0.5, 0.49999] {
            let row = try Tableau(lp: small, basis: smallBasis, x: [coordinate]).row(ofBasicColumn: 0)
            #expect(row.value == coordinate)
            let shifted = try GomoryCuts.shifted(row, lp: small, basis: smallBasis, x: [coordinate]).get()
            #expect(abs(shifted.fraction - 0.5) <= 1e-12 && shifted.valueError <= 1e-15, "\(coordinate): \(shifted.fraction)")
            #expect(shifted.terms.first?.distance == coordinate && shifted.terms.last?.column == 1)
            fractions.append(shifted.fraction)
        }
        #expect(fractions.count == 2 && fractions[0].bitPattern == fractions[1].bitPattern)
    }

    @Test func theRoundingOfTheFractionIsMeasured() throws {
        // One column fixed at 1 and one row: an entry (e, l, error) on the column gives the
        // right-hand side −(e + l), as the pair (−e, −l) when e + l rounds to e.
        let lp = denseMIP(c: [1], rows: [[1]], rl: [-.infinity], ru: [.infinity], xl: [1], xu: [1], integer: [])
        let basis = Basis(status: [.fixed, .basic], basic: [1])
        func shift(_ entry: Double, _ low: Double, _ error: Double = 0) -> Result<GomoryCuts.Shifted, GomoryCuts.Refusal> {
            let row = Tableau.Row(structural: [(0, entry, low, error)], logical: [], basicColumn: 1, value: 0)
            return GomoryCuts.shifted(row, lp: lp, basis: basis, x: [1])
        }
        // The pair high = −(0.125 + 2⁻⁵⁴), low = −2⁻⁵⁸. Taking off the floor, −1, gives
        // 0.875 − 2⁻⁵⁴, a tie that rounds to 0.875; adding the low part gives 0.875 − 2⁻⁵⁸, which
        // rounds to 0.875 again. The fraction 0.875 is 2⁻⁵⁴ + 2⁻⁵⁸ above the pair's: more than
        // either operation lost, and more than one 2⁻⁵⁴ (`F1c_one_remainder_not_enough`).
        var shifted = try shift(0.125 + 0x1p-54, 0x1p-58).get()
        #expect(shifted.fraction == 0.875 && shifted.terms.isEmpty)
        #expect(shifted.valueError >= 0x1p-54 + 0x1p-58 && shifted.valueError == 0x1p-54 + 0x1p-58)
        // Where nothing rounds the error is 0: the pair (−0.125, 0).
        shifted = try shift(0.125, 0).get()
        #expect(shifted.fraction == 0.875 && shifted.valueError == 0)
        // The third operation, which brings the result into [0, 1): with a right-hand side of
        // 2⁵³ − 0.3 the high part is an integer and the low part −0.3. 1 − 0.3 is a tie and
        // rounds, by 2⁻⁵⁴, and the fraction it gives is in the range.
        shifted = try shift(-0x1p53, 0.3).get()
        #expect(abs(shifted.fraction - 0.7) <= 1e-15 && shifted.valueError == 0x1p-54)

        // A result of exactly 1: the pair (3, −2⁻⁶⁰) has the fraction 1 − 2⁻⁶⁰, which is 1 in
        // doubles. Not a fraction: `.fraction`. So for the right-hand side −2⁻⁶⁰ itself (the
        // pair (−2⁻⁶⁰, 0): `renormalized` never hands out a high part of 0 beside a low part),
        // where taking off the floor already rounds to 1.
        #expect(refusal(shift(-3, 0x1p-60)) == .fraction)
        #expect(refusal(shift(0x1p-60, 0)) == .fraction)
        // And an integer, 0 and outside the range on either side.
        for entry in [3.0, 0, -3.005, 3.005] { #expect(refusal(shift(entry, 0)) == .fraction, "\(entry)") }

        // What the right-hand side may be off by, beside the rounding of its fraction: the
        // error of each entry times the bound it is taken at, fixed columns and logicals
        // included. The low part of an entry is no part of that: it is in the right-hand side.
        // On the hand model, x₁ = (0.5, 2⁻⁶⁰, 2⁻⁷⁰) at its bound 1: the term carries 2⁻⁶⁰ + 2⁻⁷⁰,
        // the right-hand side is 5.625 − 2⁻⁶⁰ with nothing lost, its error takes 2⁻⁷⁰·1, and the
        // fraction 0.625 has dropped the 2⁻⁶⁰: 2⁻⁶⁰ + 2⁻⁷⁰ in all.
        let model = shiftedModel()
        var row = shiftedRow()
        row.structural[1] = (1, 0.5, 0x1p-60, 0x1p-70)
        shifted = try self.shift(row, model).get()
        #expect(shifted.terms[1] == term(1, 0.5, error: 0x1p-60 + 0x1p-70, from: 1, isInteger: true, range: 5))
        #expect(shifted.fraction == 0.625 && shifted.valueError == 0x1p-60 + 0x1p-70)
        // An error on the fixed x₃ (bound 2.5) and on the fixed logical of row 2 (bound 3).
        row = shiftedRow(logical: [(2, 0.5, 0, 0x1p-70)])
        row.structural[3].error = 0x1p-80
        shifted = try self.shift(row, model).get()
        #expect(shifted.fraction == 0.125 && shifted.valueError == 3 * 0x1p-70 + 2.5 * 0x1p-80)
        // Upward: 2⁻⁷⁰·3 and 2⁻¹³⁰·1 is 3·2⁻⁷⁰ to nearest.
        row = shiftedRow(logical: [(2, 0.5, 0, 0x1p-70)])
        row.structural[1].error = 0x1p-130
        shifted = try self.shift(row, model).get()
        #expect(shifted.valueError == (3 * 0x1p-70).nextUp)
    }
}

extension CutTests {
    // MARK: The rounding of the formula, measured (CUT-05.12, before the cut of a whole row)

    /// The sign of `Σ x·y` over `products`, exactly, or `nil` where the sum as it was measured
    /// cannot say. One measured sum, by `Tableau.addProduct` and `Tableau.renormalized` (the
    /// code of CUT-05.7, which has its own hand cases; a fault in that accounting would be a
    /// fault here too): the exact sum is the pair plus θ with `|θ| ≤ error`, the pair has the
    /// sign of its value and at least half its magnitude, so the sign is the value's wherever
    /// half the value is above the error.
    private func sign(ofTheSum products: [(Double, Double)]) -> Int? {
        var (high, low, lost) = (0.0, 0.0, 0.0)
        for (x, y) in products { Tableau.addProduct(x, y, high: &high, low: &low, error: &lost) }
        let sum = Tableau.renormalized(high: high, low: low, error: lost)
        if sum.value == 0 { return sum.error == 0 ? 0 : nil }
        guard abs(sum.value) / 2 > sum.error else { return nil }
        return sum.value > 0 ? 1 : -1
    }

    /// Whether `g` is at least `share` times the γ of §6.5 step 3 for the doubles `a` and
    /// `f0`: the exact γ, `gammaInt` and `gammaCont` of `verification/lean/GomoryWholeRow.lean`.
    /// `nil` where the measured sums cannot say. Each comparison is multiplied through by its
    /// divisor, which is positive, so that no quotient is taken:
    /// - a continuous t: `g·f₀ ≥ a` for `a ≥ 0`, and `g·(1 − f₀) ≥ −a` otherwise;
    /// - an integer t, with φ = a − ⌊a⌋ (the floor is a double, φ need not be one):
    ///   `g·f₀ ≥ φ` where φ ≤ f₀, and `g·(1 − f₀) ≥ 1 − φ` otherwise. Which of the two is
    ///   asked exactly as well: the sign of `a − ⌊a⌋ − f₀`.
    private func isAtLeastGamma(_ g: Double, of a: Double, f0: Double, integer: Bool, share: Double = 1) -> Bool? {
        let floor = integer ? a.rounded(.down) : 0
        var dividedByFraction = a >= 0
        if integer {
            guard let side = sign(ofTheSum: [(a, 1), (-floor, 1), (-f0, 1)]) else { return nil }
            dividedByFraction = side <= 0
        }
        // What cancels comes first: the sum then loses nothing that the rest would need.
        let difference: [(Double, Double)] = dividedByFraction
            ? [(share, floor), (-share, a), (g, f0)]
            : [(-share, integer ? 1 : 0), (-share, floor), (share, a), (g, 1), (-g, f0)]
        return sign(ofTheSum: difference).map { $0 >= 0 }
    }

    /// γ of §6.5 step 3 for an integer t with every operation rounded to nearest: the
    /// fraction `a − ⌊a⌋`, over `f0` where it is at most `f0`, and otherwise `⌈a⌉ − a` over
    /// `1 − f0`. The formula of the first design (`GomoryCuts.gamma(integer:f0:)`, which left
    /// the code with it: CUT-05.15), kept here as what `GomoryCuts.gammaUpward(integer:f0:)`
    /// is measured against: `G7_int` and `G7_int_near_half` of
    /// `verification/lean/GomoryUpward.lean` are about this formula.
    private func nearestGamma(integer a: Double, f0: Double) -> Double? {
        guard a.isFinite, f0 > 0, f0 < 1 else { return nil }
        let fraction = a - a.rounded(.down)
        if fraction <= f0 { return fraction / f0 }
        return (a.rounded(.up) - a) / (1 - f0)
    }

    /// The same for a continuous t: `a / f0` for `a ≥ 0` and `−a / (1 − f0)` otherwise, to
    /// nearest (`GomoryCuts.gamma(continuous:f0:)` of the first design; `G7_cont`).
    private func nearestGamma(continuous a: Double, f0: Double) -> Double? {
        guard f0 > 0, f0 < 1 else { return nil }
        let gamma = abs(a) / (a >= 0 ? f0 : 1 - f0)
        return gamma.isFinite ? gamma : nil
    }

    /// How many doubles above the γ that `nearestGamma(integer:f0:)` or
    /// `nearestGamma(continuous:f0:)` computes the first one lies that is at least the exact γ
    /// of the same two doubles: 0 where the computed γ is not below it. `nil` where there is
    /// no γ or the measured sums cannot say.
    private func stepsToTheExactGamma(of a: Double, f0: Double, integer: Bool) -> Int? {
        guard var g = integer ? nearestGamma(integer: a, f0: f0) : nearestGamma(continuous: a, f0: f0)
        else { return nil }
        for steps in 0...8 {
            guard let isEnough = isAtLeastGamma(g, of: a, f0: f0, integer: integer) else { return nil }
            if isEnough { return steps }
            g = g.nextUp
        }
        return nil
    }

    /// What the formulas to nearest (`nearestGamma`) round away, measured against the exact
    /// γ of the two doubles they are given. Both are computed to nearest: the fraction
    /// or its complement, `1 − f₀`, the quotient. The cut needs a coefficient that is **at
    /// least** the exact γ of the computed entry (`W6c_computed_cut`), so what counts is how
    /// far below it the computed γ can lie:
    /// - a continuous t with `a ≥ 0`, or with `f₀ ≥ 0.5` (where `1 − f₀` is exact): one
    ///   rounding, the quotient's. The next double is always enough;
    /// - a continuous t with `a < 0` and `f₀ < 0.5`: `1 − f₀` rounds too. Up to two doubles;
    /// - an integer t: up to three, where the fraction's complement rounds as well.
    ///
    /// In parts of γ, on the sequence below (a measurement, not a proof): at most 3·2⁻⁵³ of
    /// it below, and after one step to the next double at most 2·2⁻⁵³. **One step does not
    /// cover it**: that is a finding of CUT-05.12 on the row's "stepped `.nextUp`", with its
    /// failing test in the findings suite.
    @Test func theRoundingOfGammaIsMeasured() {
        // By hand. Nothing rounds: 0.25 / 0.5 and 2 / 0.25.
        #expect(stepsToTheExactGamma(of: 1.25, f0: 0.5, integer: true) == 0)
        #expect(stepsToTheExactGamma(of: 2, f0: 0.25, integer: false) == 0)
        // 1 / (1 − 0.46): the difference rounds up and the quotient down, 1.27 doubles in all.
        #expect(stepsToTheExactGamma(of: -1, f0: 0.46, integer: false) == 2)
        #expect(nearestGamma(continuous: -1, f0: 0.46) == 1.8518518518518516)
        // (1 − 0.3) / (1 − 0.2), an integer t whose fraction is above f₀: 1.23 doubles.
        #expect(stepsToTheExactGamma(of: 0.3, f0: 0.2, integer: true) == 2)
        #expect(nearestGamma(integer: 0.3, f0: 0.2) == 0.8749999999999999)
        // And 2.41 doubles, found by a search in exact fractions: both differences round
        // against the quotient, which rounds down as well.
        #expect(stepsToTheExactGamma(of: 0x1.f68a626c0fd67p-2, f0: 0x1.ee6af41a144b1p-2, integer: true) == 3)

        // A fixed sequence of 60,000 pairs (a, f₀), each as a continuous and as an integer t:
        // f₀ over the whole range and near 0.5, a of every size the formulas tell apart.
        // `steps[kind][k]` counts the cases whose computed γ needs k steps to reach the exact
        // one. Measured: [17897, 18083], [5945, 5985], [6035, 5762, 293], [30005, 29247, 735, 13].
        var generator = SeededGenerator(seed: 0x0512)
        var steps = [[Int]](repeating: [0, 0, 0, 0, 0], count: 4)
        // How many computed γ are more than 3·2⁻⁵³ of the exact γ below it, and more than
        // 2·2⁻⁵³; and after one step, more than 2·2⁻⁵³ and more than 2⁻⁵³. Measured: 0 and 44;
        // after one step 0 and 18.
        var (belowThree, belowTwo, steppedBelowTwo, steppedBelowOne, roomIsOff) = (0, 0, 0, 0, 0)
        let u = Double.ulpOfOne / 2
        for round in 0..<60_000 {
            let f0 = round % 2 == 0 ? generator.uniform(in: 0.01...0.99) : generator.uniform(in: 0.4...0.6)
            let a: Double
            switch round % 5 {
            case 0: a = generator.uniform(in: -0.5...0.5)
            case 1: a = generator.uniform(in: -6...6)
            case 2: a = generator.uniform(in: 0.4...0.5)
            case 3: a = generator.uniform(in: -1...1) * 0x1p-40
            default: a = generator.uniform(in: -3...3) * 0x1p10
            }
            // min(f₀, 1 − f₀) as doubles is the exact one: where f₀ is taken, 1 − 2·f₀ ≥ 0;
            // where the difference is taken, it did not round.
            let room = min(f0, 1 - f0)
            let roomIsExact = room == f0
                ? sign(ofTheSum: [(1, 1), (-f0, 1), (-f0, 1)]).map { $0 >= 0 }
                : sign(ofTheSum: [(1, 1), (-f0, 1), (-room, 1)]).map { $0 == 0 }
            if roomIsExact != true { roomIsOff += 1 }
            for integer in [false, true] {
                let kind = integer ? 3 : (a >= 0 ? 0 : (f0 >= 0.5 ? 1 : 2))
                guard let g = integer ? nearestGamma(integer: a, f0: f0) : nearestGamma(continuous: a, f0: f0),
                      let needed = stepsToTheExactGamma(of: a, f0: f0, integer: integer)
                else {
                    Issue.record("not measured: a = \(a), f0 = \(f0), integer: \(integer)")
                    continue
                }
                steps[kind][min(needed, 4)] += 1
                func isShort(_ g: Double, by parts: Double) -> Bool {
                    isAtLeastGamma(g, of: a, f0: f0, integer: integer, share: 1 - parts * u) != true
                }
                if isShort(g, by: 3) { belowThree += 1 }
                if isShort(g, by: 2) { belowTwo += 1 }
                if isShort(g.nextUp, by: 2) { steppedBelowTwo += 1 }
                if isShort(g.nextUp, by: 1) { steppedBelowOne += 1 }
            }
        }
        // One step is enough for a continuous t that is divided by f₀ or by an exact 1 − f₀.
        #expect(steps[0][2...].allSatisfy { $0 == 0 } && steps[1][2...].allSatisfy { $0 == 0 })
        #expect(steps[0][1] > 0 && steps[1][1] > 0)
        // Two for the other continuous ones, three for an integer t, and both are reached.
        #expect(steps[2][2] > 0 && steps[2][3...].allSatisfy { $0 == 0 })
        #expect(steps[3][2] > 0 && steps[3][3] > 0 && steps[3][4] == 0)
        // In parts of γ.
        #expect(belowThree == 0 && belowTwo > 0)
        #expect(steppedBelowTwo == 0 && steppedBelowOne > 0)
        #expect(roomIsOff == 0)
    }
}

extension CutTests {
    // MARK: The cut of a whole row (CUT-05.12)

    /// The reason a row gave no cut; `nil` when it gave one.
    private func refusal(_ result: Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }

    /// `Σ γ_j·t_j`, the left side of a cut, at the point `x`: each t_j from the bound its term
    /// carries, a logical's value being the activity of its row. Summed to nearest: the tests
    /// that use it have a slack of 1e-6 and more.
    private func leftSide(ofTheCut cut: GomoryCuts.GomoryRow, lp: CompiledLP, at x: [Double]) -> Double {
        let activity = lp.rowActivity(x)
        return cut.terms.reduce(0) { sum, term in
            let value = Int(term.column) < lp.n ? x[Int(term.column)] : activity[Int(term.column) - lp.n]
            return sum + term.gamma * (term.atUpper ? term.bound - value : value - term.bound)
        }
    }

    /// One row over five columns, for cuts whose fraction and entries are given numbers:
    /// x₀ fixed at 1, x₁ and x₂ continuous in [0, 10], x₃ and x₄ integer in [0, 10], the four
    /// at lower. The row has no side and its logical is basic; no hand-built row has an
    /// entry on it.
    private typealias OneRowModel = (lp: CompiledLP, basis: Basis, bounds: GomoryCuts.Bounds, integer: [Bool])
    private func oneRowModel() -> OneRowModel {
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 1, 1, 1]], rl: [-.infinity], ru: [.infinity], xl: [1, 0, 0, 0, 0],
            xu: [1, 10, 10, 10, 10], integer: [3, 4])
        let basis = Basis(status: [.fixed, .atLower, .atLower, .atLower, .atLower, .basic], basic: [5])
        return (lp, basis, GomoryCuts.bounds(of: lp), GomoryCuts.integerFlags(of: lp))
    }

    /// A hand-built row of `oneRowModel`: `−f0` on the fixed x₀, which makes the right-hand
    /// side f₀ exactly (nothing rounds: the fraction of the cut is `f0`), with `valueError` as
    /// its error, which at the bound 1 is the error of the right-hand side; and the entries
    /// given, as (entry, low, error): up to two on continuous t (x₁, then x₂) and up to two
    /// on integer t (x₃, then x₄), each measured from 0.
    private func oneRow(
        fraction f0: Double, valueError: Double = 0, continuous: [(Double, Double, Double)] = [],
        integer: [(Double, Double, Double)] = []
    ) -> Tableau.Row {
        precondition(continuous.count <= 2 && integer.count <= 2)
        var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = [(0, -f0, 0, valueError)]
        for (k, entry) in continuous.enumerated() { structural.append((Int32(1 + k), entry.0, entry.1, entry.2)) }
        for (k, entry) in integer.enumerated() { structural.append((Int32(3 + k), entry.0, entry.1, entry.2)) }
        return Tableau.Row(structural: structural, logical: [], basicColumn: 5, value: 0)
    }

    /// The cut of a row of `oneRowModel`.
    private func cut(_ row: Tableau.Row, in model: OneRowModel) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
        GomoryCuts.gomoryRow(
            row, lp: model.lp, basis: model.basis, x: [1, 0, 0, 0, 0], bounds: model.bounds, integer: model.integer)
    }

    /// The cut of a whole row with every term the row has, as it is before its small terms
    /// are settled (CUT-05.13): the shift, then `GomoryCuts.coefficients(of:)`, each term with
    /// its coefficient, and nothing dropped. What CUT-05.12 claims of a coefficient is
    /// claimed of these: `gomoryRow` drops or raises the ones that are small beside the
    /// largest.
    private func cutWithEveryTerm(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: GomoryCuts.Bounds? = nil,
        integer: [Bool]? = nil
    ) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
        GomoryCuts.shifted(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer).flatMap { shifted in
            GomoryCuts.coefficients(of: shifted).map { coefficients in
                GomoryCuts.GomoryRow(
                    terms: coefficients.map { ($0.term.column, $0.gamma, $0.term.atUpper, $0.term.bound) },
                    fraction: shifted.fraction, valueError: shifted.valueError, dropped: 0, basicColumn: row.basicColumn)
            }
        }
    }

    @Test func theCutOfAWholeRowCarriesItsBasicTerms() throws {
        // The textbook example (CUT-05.6): ρ = (−0.2, 0.1) and (0.8, 0.1), both logicals at
        // their upper sides 2 and 17, both basic columns measured from 0. The right-hand side
        // is 1.3 and 3.3: f₀ = 0.3. The logicals are integer (integer rows, integral sides):
        // on t₀ the coefficients −0.2 and 0.8 have the fraction 0.8, above f₀, which gives
        // (1 − 0.8) / (1 − 0.3) = 2/7; on t₁ the fraction 0.1 gives 0.1 / 0.3 = 1/3. The basic
        // columns are terms too: 1 and 0 as the sums give them, whose γ is their rounding.
        // (The terms are read before the small ones are settled, CUT-05.13: `cutWithEveryTerm`.)
        let (lp, basis, x) = textbookExample()
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        for j in 0..<2 {
            let cut = try cutWithEveryTerm(tableau.row(ofBasicColumn: j), lp: lp, basis: basis, x: x).get()
            #expect(abs(cut.fraction - 0.3) <= 1e-12 && cut.basicColumn == Int32(j) && cut.dropped == 0, "the row of x\(j)")
            #expect(cut.valueError >= 0 && cut.valueError <= 1e-12, "the row of x\(j): \(cut.valueError)")
            let onLogicals = cut.terms.filter { $0.column >= 2 }
            guard onLogicals.count == 2 else {
                Issue.record("the row of x\(j): \(cut.terms)")
                continue
            }
            let (onT0, onT1) = (onLogicals[0], onLogicals[1])
            #expect(onT0.column == 2 && onT0.atUpper && onT0.bound == 2 && abs(onT0.gamma - 2.0 / 7) <= 1e-9, "\(onT0)")
            #expect(onT1.column == 3 && onT1.atUpper && onT1.bound == 17 && abs(onT1.gamma - 1.0 / 3) <= 1e-9, "\(onT1)")
            // Every other term is that of a basic column, measured from 0, and noise. Measured:
            // one in each row, on x₁, of 1.85e-16 (the raise of an entry whose sum rounded).
            let others = cut.terms.filter { $0.column < 2 }
            #expect(others.allSatisfy { $0.gamma > 0 && $0.gamma < 1e-13 && !$0.atUpper && $0.bound == 0 }, "\(others)")
            #expect(cut.terms.map(\.column) == cut.terms.map(\.column).sorted())
            // The cut holds at the 8 integer points of the example, with nothing to spare at
            // (1, 3), and the LP optimum has a left side of the size of the basic terms.
            let relaxed = 1 - Tableau.quotientUpward(cut.valueError, GomoryCuts.divisors(of: cut.fraction).room)
            var points = 0
            for x0 in 0...10 {
                for x1 in 0...10 where 2 - Double(x1 - x0) >= 0 && 17 - Double(8 * x0 + 2 * x1) >= 0 {
                    points += 1
                    let left = leftSide(ofTheCut: cut, lp: lp, at: [Double(x0), Double(x1)])
                    #expect(left >= relaxed, "(\(x0), \(x1)) in the row of x\(j): \(left)")
                    if (x0, x1) == (1, 3) { #expect(left <= 1 + 1e-12) }
                }
            }
            #expect(points == 8 && relaxed >= 1 - 1e-11)
            #expect(leftSide(ofTheCut: cut, lp: lp, at: x) <= 1e-12)
        }
        // Nothing is assumed of the row's own basic column. With no column flagged but x₁,
        // x₀ is a continuous column and so are both logicals. The row of x₀ then carries x₀
        // itself, 1 / 0.3 from its bound 0, beside 0.2 / 0.7 and 0.1 / 0.3 on the logicals, and
        // the cut holds at every point of the example where x₁ is an integer (x₀ in tenths).
        // The LP point satisfies it, by x₀'s own term 1.3 / 0.3: it cuts nothing off there.
        let onlyX1 = [false, true, false, false]
        let rowOfAContinuousColumn = tableau.row(ofBasicColumn: 0)
        let mixed = try cutWithEveryTerm(rowOfAContinuousColumn, lp: lp, basis: basis, x: x, integer: onlyX1).get()
        #expect(mixed.terms.map(\.column) == [0, 1, 2, 3] && mixed.basicColumn == 0 && abs(mixed.fraction - 0.3) <= 1e-12)
        #expect(mixed.terms.first?.bound == 0 && mixed.terms.first?.atUpper == false)
        #expect(abs((mixed.terms.first?.gamma ?? 0) - 1 / 0.3) <= 1e-9 && abs(mixed.terms[2].gamma - 2.0 / 7) <= 1e-9)
        #expect(abs(mixed.terms[3].gamma - 1.0 / 3) <= 1e-9 && mixed.terms[1].gamma < 1e-13)
        var (mixedPoints, leastOfMixed) = (0, Double.infinity)
        for tenths in 0...100 {
            for x1 in 0...10 {
                let x0 = 0.1 * Double(tenths)
                guard 2 - (Double(x1) - x0) >= 0, 17 - (8 * x0 + 2 * Double(x1)) >= 0 else { continue }
                mixedPoints += 1
                leastOfMixed = min(leastOfMixed, leftSide(ofTheCut: mixed, lp: lp, at: [x0, Double(x1)]))
            }
        }
        // Measured: 62 points, and the least left side is 4.33, that of the LP point.
        #expect(mixedPoints == 62 && leastOfMixed >= 1, "\(mixedPoints) points, the least \(leastOfMixed)")
        #expect(abs(leftSide(ofTheCut: mixed, lp: lp, at: x) - 1.3 / 0.3) <= 1e-9)

        // A fraction outside the range: with the second row ≤ 24 the point is (2, 4).
        let (integral, integralBasis, corner) = textbookExample(ru: [2, 24])
        let integralTableau = try Tableau(lp: integral, basis: integralBasis, x: corner)
        for j in 0..<2 {
            let row = integralTableau.row(ofBasicColumn: j)
            #expect(refusal(GomoryCuts.gomoryRow(row, lp: integral, basis: integralBasis, x: corner)) == .fraction, "x\(j)")
        }

        // The model of CUT-05.8 with its factorization that is off: ρ = (1, −1e-12) for x₀, so
        // the row has −1e-12 on the basic x₁, which lies in [−1e6, 1e6] at 0: measured from
        // −1e6 (the tie goes to the lower bound), it moves the right-hand side from 2.5 to
        // 2.5 − 1e-6. f₀ = 0.499999; x₁ is continuous with a negative coefficient,
        // 1e-12 / 0.500001; x₂ is integer with 0.25 / 0.499999 and x₃ continuous with
        // (1 − 1e-6) / 0.499999. x₀ itself has the coefficient 1 on an integer t: no term.
        let (off, offBasis, offTableau) = try modelWithASolveThatIsOff()
        let point: [Double] = [2.5, 0, 0, 0]
        let rowOfX0 = offTableau.row(ofBasicColumn: 0)
        let cut = try cutWithEveryTerm(rowOfX0, lp: off, basis: offBasis, x: point).get()
        #expect(abs(cut.fraction - 0.499999) <= 1e-12 && cut.basicColumn == 0 && cut.dropped == 0)
        #expect(cut.valueError <= 1e-15, "\(cut.valueError)")
        try #require(cut.terms.map(\.column) == [1, 2, 3])
        func isNear(_ value: Double, _ expected: Double) -> Bool { abs(value - expected) <= 1e-6 * expected }
        #expect(cut.terms.allSatisfy { !$0.atUpper } && cut.terms.map(\.bound) == [-1e6, 0, 0])
        // The row of the step says 2e-12 on x₁ to 1e-6 relative. What comes out is
        // 1e-12 / 0.500001 = 1.999996e-12, which is 2e-6 of it below 2e-12: the divisor is
        // 1 − f₀, not 0.5.
        #expect(isNear(cut.terms[0].gamma, 1.999996e-12), "\(cut.terms[0].gamma)")
        #expect(abs(cut.terms[0].gamma - 2e-12) <= 2.1e-6 * 2e-12 && abs(cut.terms[0].gamma - 2e-12) > 1e-6 * 2e-12)
        #expect(isNear(cut.terms[1].gamma, 0.500001) && isNear(cut.terms[2].gamma, 2.000002), "\(cut.terms)")
        // The distance of x₁ from the bound it is measured from is the shift's: 1e6.
        let shifted = try GomoryCuts.shifted(rowOfX0, lp: off, basis: offBasis, x: point).get()
        let onX1 = shifted.terms.first { $0.column == 1 }
        #expect(onX1?.bound == -1e6 && onX1?.distance == 1e6 && onX1?.isBasic == true && onX1?.coefficient == -1e-12)

        // Σ γ_j·t_j ≥ 1 at each of the 13 feasible integer points of the grid x₂ ∈ 0…10,
        // x₃ ∈ {0, 0.25, …, 10} with x₀ and x₁ from the rows. The least left side, measured:
        // 1.000002 (at x₂ = 0, x₃ = 0.5).
        var (points, least) = (0, Double.infinity)
        for x2 in 0...10 {
            for quarters in 0...40 {
                let x3 = 0.25 * Double(quarters)
                let (x0, x1) = (2.5 - 0.25 * Double(x2) - x3, -1e6 * x3)
                guard x0 >= 0, x0 == x0.rounded(), x1 >= -1e6 else { continue }
                let feasible = [x0, x1, Double(x2), x3]
                try #require(off.rowActivity(feasible) == [2.5, 0], "\(feasible)")
                points += 1
                let left = leftSide(ofTheCut: cut, lp: off, at: feasible)
                #expect(left >= 1, "\(feasible): \(left)")
                least = min(least, left)
            }
        }
        #expect(points == 13 && abs(least - 1.000002) <= 1e-9, "\(least)")
        // The cut of the plain formula on the row without x₁'s term: the right-hand side is
        // 2.5 and f₀ = 0.5, so 0.25 / 0.5 on x₂ and (1 − 1e-6) / 0.5 on x₃, that is
        // 0.5·x₂ + 1.999998·x₃ ≥ 1. At the feasible integer point (2, −500000, 0, 0.5) its
        // left side is 0.999999: violated by 1e-6. The cut of the whole row holds there.
        let far: [Double] = [2, -500000, 0, 0.5]
        try #require(off.rowActivity(far) == [2.5, 0])
        let plain = (0.25 / 0.5) * far[2] + ((1 - 1e-6) / 0.5) * far[3]
        #expect(abs((1 - plain) - 1e-6) <= 1e-12)
        #expect(leftSide(ofTheCut: cut, lp: off, at: far) >= 1)
        // And it cuts the LP point off, where only x₁ is away from its bound: 2e-12·1e6.
        #expect(abs(leftSide(ofTheCut: cut, lp: off, at: point) - 2e-6) <= 1e-11)
    }

    /// The numbers of `sum`, each times `y`, as numbers that have the same sum exactly: every
    /// product with its remainder (one fused multiply-add, exact for the magnitudes of these
    /// tests, which are far above 2⁻⁹⁶⁸).
    private func times(_ sum: [Double], _ y: Double) -> [Double] {
        var products: [Double] = []
        products.reserveCapacity(2 * sum.count)
        for x in sum {
            let product = x * y
            products.append(product)
            products.append((-product).addingProduct(x, y))
        }
        return products
    }

    /// The sign of the sum of `numbers`, exactly, or `nil` where the measured sum cannot say:
    /// the measured sum of `sign(ofTheSum:)`, on the numbers from the largest magnitude down,
    /// so that what cancels does so before anything smaller is added.
    private func sign(of numbers: [Double]) -> Int? {
        var ordered = numbers
        ordered.sort { abs($0) > abs($1) }
        var (high, low, lost) = (0.0, 0.0, 0.0)
        for x in ordered { Tableau.addProduct(x, 1, high: &high, low: &low, error: &lost) }
        let sum = Tableau.renormalized(high: high, low: low, error: lost)
        if sum.value == 0 { return sum.error == 0 ? 0 : nil }
        guard abs(sum.value) / 2 > sum.error else { return nil }
        return sum.value > 0 ? 1 : -1
    }

    /// Whether `g` is at least the exact γ of §6.5 step 3 for the doubles `a` and `f0` plus the
    /// exact raise `e / min(f₀, 1 − f₀)`: what `G4_coefficient` of
    /// `verification/lean/GomoryUpward.lean` says of a coefficient computed upward. `nil`
    /// where the measured sum cannot say. Compared without a quotient: with d the divisor of
    /// γ (f₀ or 1 − f₀), N its numerator and μ the smaller of f₀ and 1 − f₀, the claim is
    /// `g·d·μ ≥ N·μ + e·d`, every product taken with its remainders. 1 − f₀ is never formed:
    /// a number times it is the number less its product with f₀. Without an error the claim
    /// is that of `isAtLeastGamma`, and is asked there.
    private func isAtLeastTheRaisedGamma(_ g: Double, of a: Double, f0: Double, integer: Bool, error e: Double) -> Bool? {
        if e == 0 { return isAtLeastGamma(g, of: a, f0: f0, integer: integer) }
        func scaled(_ numbers: [Double], byTheFraction: Bool) -> [Double] {
            byTheFraction ? times(numbers, f0) : numbers + times(numbers.map { -$0 }, f0)
        }
        let floor = integer ? a.rounded(.down) : 0
        var dividedByFraction = a >= 0
        if integer {
            guard let side = sign(of: [a, -floor, -f0]) else { return nil }
            dividedByFraction = side <= 0
        }
        // −N: −a or a for a continuous t; −(a − ⌊a⌋) or −(1 − a + ⌊a⌋) for an integer one.
        let minusNumerator: [Double] = dividedByFraction ? [-a, floor] : (integer ? [-1, a, -floor] : [a])
        let roomIsTheFraction = f0 <= 0.5
        let difference =
            scaled(scaled([g], byTheFraction: dividedByFraction), byTheFraction: roomIsTheFraction)
            + scaled(minusNumerator, byTheFraction: roomIsTheFraction) + scaled([-e], byTheFraction: dividedByFraction)
        return sign(of: difference).map { $0 >= 0 }
    }

    /// How many doubles below `g` are still at least the exact γ plus the exact raise: 0 where
    /// `g` is the smallest double that is. `nil` where `g` itself is below, or the measured
    /// sums cannot say.
    private func doublesAboveTheRaisedGamma(_ g: Double, of a: Double, f0: Double, integer: Bool, error e: Double) -> Int? {
        guard isAtLeastTheRaisedGamma(g, of: a, f0: f0, integer: integer, error: e) == true else { return nil }
        // No double below 0 is a coefficient, and the products of the smallest one underflow.
        if g == 0 { return 0 }
        var (below, count) = (g.nextDown, 0)
        while count < 16 {
            guard let isEnough = isAtLeastTheRaisedGamma(below, of: a, f0: f0, integer: integer, error: e) else { return nil }
            if !isEnough { return count }
            (below, count) = (below.nextDown, count + 1)
        }
        return count
    }

    @Test func everyOperationOfGammaIsRoundedTowardTheWeakerCut() throws {
        let model = oneRowModel()
        /// The coefficients the function gives for the entry `a` in a row of fraction `f0`,
        /// on a continuous t (columns 1 and 2) and on an integer t (columns 3 and 4), the
        /// first of each without an error and the second with the error `e`: by column, 0
        /// where the column has no term.
        func coefficients(of a: Double, f0: Double, error e: Double) -> [Double]? {
            let row = oneRow(fraction: f0, continuous: [(a, 0, 0), (a, 0, e)], integer: [(a, 0, 0), (a, 0, e)])
            // Every term of the row, before the small ones are settled: the four coefficients
            // of one entry can be far apart.
            let everyTerm = cutWithEveryTerm(
                row, lp: model.lp, basis: model.basis, x: [1, 0, 0, 0, 0], bounds: model.bounds, integer: model.integer)
            guard case .success(let cut) = everyTerm, cut.fraction == f0 else { return nil }
            var byColumn = [Double](repeating: 0, count: 5)
            for term in cut.terms { byColumn[Int(term.column)] = term.gamma }
            return byColumn
        }

        // The divisors. D is 1 − f₀ rounded downward and M the smaller of f₀ and D. Where the
        // difference is exact D is the difference: 0.75, 0.25, 0.5.
        #expect(GomoryCuts.divisors(of: 0.25) == (0.75, 0.25) && GomoryCuts.divisors(of: 0.75) == (0.25, 0.25))
        #expect(GomoryCuts.divisors(of: 0.5) == (0.5, 0.5))
        // 1 − 0.46 rounds up (`G7_cont`): D is the double below. 1 − 2⁻⁶⁰ rounds to 1.
        #expect(Tableau.sumRemainder(1, -0.46, sum: 1 - 0.46) < 0)
        #expect(GomoryCuts.divisors(of: 0.46) == ((1 - 0.46).nextDown, 0.46))
        #expect(GomoryCuts.divisors(of: 0x1p-60) == ((1.0).nextDown, 0x1p-60))
        // 1 − 0.3 rounds down: D is the difference as computed.
        #expect(Tableau.sumRemainder(1, -0.3, sum: 1 - 0.3) > 0 && GomoryCuts.divisors(of: 0.3) == (1 - 0.3, 0.3))

        // The formulas where nothing rounds: 0.25 / 0.5, (1 − 0.75) / (1 − 0.5), 0.25 / 0.25;
        // 2 / 0.25, 1 / (1 − 0.75), 3 / (1 − 0.5).
        #expect(GomoryCuts.gammaUpward(integer: 1.25, f0: 0.5) == 0.5 && GomoryCuts.gammaUpward(integer: 0.75, f0: 0.5) == 0.5)
        #expect(GomoryCuts.gammaUpward(integer: 0.25, f0: 0.25) == 1 && GomoryCuts.gammaUpward(integer: -2.25, f0: 0.5) == 0.5)
        #expect(GomoryCuts.gammaUpward(continuous: 2, f0: 0.25) == 8 && GomoryCuts.gammaUpward(continuous: -1, f0: 0.75) == 4)
        #expect(GomoryCuts.gammaUpward(continuous: -3, f0: 0.5) == 6)
        // Where the quotient rounds: 1 / 0.75 and 0.25 / 0.75 to nearest are below the quotient
        // (the remainder says so), and the result is the next double; 1 / 0.3 to nearest is
        // above the quotient of the two doubles, and is the result.
        #expect((1.0).addingProduct(-(1.0 / 0.75), 0.75) > 0 && (0.25).addingProduct(-(0.25 / 0.75), 0.75) > 0)
        #expect(GomoryCuts.gammaUpward(continuous: 1, f0: 0.75) == (1.0 / 0.75).nextUp)
        #expect(GomoryCuts.gammaUpward(integer: 0.25, f0: 0.75) == (0.25 / 0.75).nextUp)
        #expect((1.0).addingProduct(-(1.0 / 0.3), 0.3) < 0 && GomoryCuts.gammaUpward(continuous: 1, f0: 0.3) == 1.0 / 0.3)
        // The branch of an integer t goes by the fraction as it is computed, upward. −0.25 less
        // a little has the fraction 0.75 − 2⁻⁵⁴, which is 0.75 upward: at f₀ = 0.75 that is the
        // quotient 1, above (0.75 − 2⁻⁵⁴) / 0.75. −0.25 plus a little has 0.75 + 2⁻⁵⁵, upward the
        // next double above 0.75: the other branch, (0.25 − 2⁻⁵⁵) / 0.25 = 1 − 2⁻⁵³, exactly.
        #expect(GomoryCuts.gammaUpward(integer: -(0.25).nextUp, f0: 0.75) == 1)
        #expect(GomoryCuts.gammaUpward(integer: -(0.25).nextDown, f0: 0.75) == (1.0).nextDown)

        // A coefficient of 0, of either sign, and for an integer t an exact integer: exactly
        // 0, and +0. Nothing else is: the smallest double, of either sign, has a γ above 0.
        let tiny = Double.leastNonzeroMagnitude
        for f0 in [0.01, 0.3, 0.5, 0.75, 0.99] {
            for zero in [0.0, -0.0] {
                let onContinuous = GomoryCuts.gammaUpward(continuous: zero, f0: f0)
                #expect(onContinuous == 0 && onContinuous?.sign == .plus, "\(zero) at \(f0)")
            }
            for whole in [0.0, -0.0, 1, 3, -7, 0x1p60, -0x1p60, 0x1p1023, .greatestFiniteMagnitude, -.greatestFiniteMagnitude] {
                let onInteger = GomoryCuts.gammaUpward(integer: whole, f0: f0)
                #expect(onInteger == 0 && onInteger?.sign == .plus, "\(whole) at \(f0)")
            }
            for least in [tiny, -tiny] {
                #expect((GomoryCuts.gammaUpward(continuous: least, f0: f0) ?? 0) > 0, "\(least) at \(f0)")
                #expect((GomoryCuts.gammaUpward(integer: least, f0: f0) ?? 0) > 0, "\(least) at \(f0)")
            }
        }
        // No γ: a fraction that is not strictly between 0 and 1, an entry that is not finite,
        // a quotient that overflows.
        for f0 in [0, 1, -0.25, 1.5, Double.nan, .infinity] {
            #expect(GomoryCuts.gammaUpward(continuous: 0.5, f0: f0) == nil && GomoryCuts.gammaUpward(integer: 0.5, f0: f0) == nil)
        }
        for entry in [Double.infinity, -.infinity, .nan] {
            #expect(GomoryCuts.gammaUpward(continuous: entry, f0: 0.5) == nil && GomoryCuts.gammaUpward(integer: entry, f0: 0.5) == nil)
        }
        #expect(GomoryCuts.gammaUpward(continuous: 1e308, f0: 0.01) == nil && GomoryCuts.gammaUpward(continuous: -1e308, f0: 0.99) == nil)
        #expect(GomoryCuts.gammaUpward(continuous: 1e306, f0: 0.01) != nil)

        // The three pairs on which the formula to nearest, stepped once, is below the γ of its
        // entry (`G7_cont`, `G7_int`, `G7_int_near_half`; measured in
        // `theRoundingOfGammaIsMeasured`). Computed upward, and by the function, it is not.
        #expect(0.46 == 0x1.d70a3d70a3d71p-2 && 0.3 == 0x1.3333333333333p-2 && 0.2 == 0x1.999999999999ap-3)
        let pairs: [(a: Double, f0: Double, integer: Bool)] = [
            (-1, 0.46, false), (0.3, 0.2, true), (0x1.f68a626c0fd67p-2, 0x1.ee6af41a144b1p-2, true),
        ]
        for (a, f0, integer) in pairs {
            let formula = integer ? GomoryCuts.gammaUpward(integer: a, f0: f0) : GomoryCuts.gammaUpward(continuous: a, f0: f0)
            let nearest = integer ? nearestGamma(integer: a, f0: f0) : nearestGamma(continuous: a, f0: f0)
            guard let formula, let nearest, let both = coefficients(of: a, f0: f0, error: 0) else {
                Issue.record("no coefficient for \(a) at \(f0)")
                continue
            }
            #expect(isAtLeastGamma(formula, of: a, f0: f0, integer: integer) == true, "\(a) at \(f0)")
            #expect(isAtLeastGamma(nearest.nextUp, of: a, f0: f0, integer: integer) == false, "\(a) at \(f0)")
            // The function's coefficient is the formula's, with nothing added.
            #expect(both[integer ? 3 : 1] == formula, "\(a) at \(f0)")
        }

        // The pairs (a, f₀) of `theRoundingOfGammaIsMeasured`, the same sequence: each as a
        // continuous and as an integer t, without an error and with one. The coefficient is
        // the function's, from a row built by hand. It is never below the exact γ of its
        // entry plus the exact raise, and `excess[k]` counts those that lie k doubles above
        // the smallest double that is not.
        // Measured, of the 240,000 coefficients: 137,366 are that double, 95,674 lie one double
        // above it, 6,721 two and 239 three. None lies further: at most 3 doubles above.
        var generator = SeededGenerator(seed: 0x0512)
        var errors = SeededGenerator(seed: 0x1205)
        var excess = [Int](repeating: 0, count: 17)
        var (below, unmeasured, offDivisors, offOperations) = (0, 0, 0, 0)
        for round in 0..<60_000 {
            let f0 = round % 2 == 0 ? generator.uniform(in: 0.01...0.99) : generator.uniform(in: 0.4...0.6)
            let a: Double
            switch round % 5 {
            case 0: a = generator.uniform(in: -0.5...0.5)
            case 1: a = generator.uniform(in: -6...6)
            case 2: a = generator.uniform(in: 0.4...0.5)
            case 3: a = generator.uniform(in: -1...1) * 0x1p-40
            default: a = generator.uniform(in: -3...3) * 0x1p10
            }
            // D is never above the exact 1 − f₀, and at most one double below the difference
            // to nearest; M is never above the exact minimum of f₀ and 1 − f₀.
            let (complement, room) = GomoryCuts.divisors(of: f0)
            let complementIsBelow = sign(of: [1, -f0, -complement]).map { $0 >= 0 } == true
            let roomIsBelow = room <= f0 && sign(of: [1, -f0, -room]).map { $0 >= 0 } == true
            let isClose = (complement == 1 - f0 || complement == (1 - f0).nextDown) && room == min(f0, complement)
            if !(complementIsBelow && roomIsBelow && isClose && complement > 0) { offDivisors += 1 }

            // An error of the size of an entry's rounding, or far above it.
            let e = errors.uniform(in: 0.5...1) * (round % 3 == 0 ? 0x1p-20 : 0x1p-60)
            guard let byColumn = coefficients(of: a, f0: f0, error: e) else {
                unmeasured += 4
                continue
            }
            // Each operation on its side. Without an error the coefficient is the formula's,
            // with nothing added. The raise R is at least `e / M`: R·M ≥ e, exactly. With the
            // error the coefficient is at least the formula's plus R, exactly.
            let raise = Tableau.quotientUpward(e, room)
            let isTheFormula =
                byColumn[1] == GomoryCuts.gammaUpward(continuous: a, f0: f0)
                && byColumn[3] == GomoryCuts.gammaUpward(integer: a, f0: f0)
            let raiseIsAbove = sign(of: times([raise], room) + [-e]).map { $0 >= 0 } == true
            let sumsAreAbove = [2, 4].allSatisfy { sign(of: [byColumn[$0], -byColumn[$0 - 1], -raise]).map { $0 >= 0 } == true }
            if !(isTheFormula && raiseIsAbove && sumsAreAbove) { offOperations += 1 }
            for column in 1...4 {
                let (g, integer, error) = (byColumn[column], column >= 3, column % 2 == 0 ? e : 0)
                guard let above = doublesAboveTheRaisedGamma(g, of: a, f0: f0, integer: integer, error: error) else {
                    if isAtLeastTheRaisedGamma(g, of: a, f0: f0, integer: integer, error: error) == false {
                        below += 1
                    } else {
                        unmeasured += 1
                    }
                    continue
                }
                excess[above] += 1
            }
        }
        #expect(below == 0 && unmeasured == 0, "\(below) below, \(unmeasured) not measured")
        #expect(offDivisors == 0 && offOperations == 0, "\(offDivisors) divisors, \(offOperations) operations")
        #expect(excess.reduce(0, +) == 240_000, "\(excess)")
        #expect(excess[4...].allSatisfy { $0 == 0 }, "\(excess)")
    }

    @Test func theCutOfARowKeepsWhatTheShiftGave() throws {
        // The hand model of CUT-05.11. The row: 1 on x₀ (basic, from −4), 0.5 on x₁ (integer,
        // from 1), 0.25 on x₂ (from its upper bound 4), −1.25 on the fixed x₃ with an error,
        // −0.5 with an error on x₅ (from 0) and 0.25 on the logical of row 1 (from its side 7).
        // The right-hand side is 5.625 − 0.25·7 = 3.875: f₀ = 0.875, D = M = 0.125.
        let model = shiftedModel()
        var row = shiftedRow([(5, -0.5, 0, 0x1p-60)], logical: [(1, 0.25, 0, 0)])
        row.structural[3].error = 0x1p-70
        row.basicColumn = 9
        let point: [Double] = [1, 1, 4, 2.5, 0, 0]
        let shifted = try shift(row, model).get()
        let cut = try GomoryCuts.gomoryRow(row, lp: model.lp, basis: model.basis, x: point).get()
        // The fraction and the error of the right-hand side are the shift's, the basic column
        // is the row's, and nothing is dropped: no term of this row is small beside the largest.
        #expect(cut.fraction == shifted.fraction && cut.fraction == 0.875)
        #expect(cut.valueError == shifted.valueError && cut.valueError == 2.5 * 0x1p-70)
        #expect(cut.basicColumn == 9 && cut.dropped == 0)
        // The terms in the order of the shift, structural columns ascending and then the
        // logicals, each with the bound and the side of its term. x₀ has the coefficient 1 on
        // an integer t: γ is 0 and it has no error, so it is no term.
        #expect(shifted.terms.map(\.column) == [0, 1, 2, 5, 7])
        let kept = shifted.terms.filter { $0.column != 0 }
        #expect(cut.terms.map(\.column) == [1, 2, 5, 7])
        #expect(cut.terms.map(\.atUpper) == kept.map(\.atUpper) && cut.terms.map(\.atUpper) == [false, true, false, true])
        #expect(cut.terms.map(\.bound) == kept.map(\.bound) && cut.terms.map(\.bound) == [1, 4, 0, 7])
        // 0.5 / 0.875 upward on the integer x₁; 0.25 / 0.125 on x₂ and on the logical;
        // 0.5 / 0.125 on x₅, raised by 2⁻⁶⁰ / 0.125 = 2⁻⁵⁷, which upward is the next double.
        try #require(cut.terms.count == 4)
        #expect(cut.terms[0].gamma == Tableau.quotientUpward(0.5, 0.875) && cut.terms[1].gamma == 2)
        #expect(cut.terms[2].gamma == (4.0).nextUp && cut.terms[3].gamma == 2)

        // The flags and the bounds are the caller's to hand in, and reach the shift. With no
        // column flagged x₀ is a continuous t: 1 / 0.875, the first term.
        let unflagged = [Bool](repeating: false, count: 10)
        let continuous = try GomoryCuts.gomoryRow(row, lp: model.lp, basis: model.basis, x: point, integer: unflagged).get()
        #expect(continuous.terms.map(\.column) == [0, 1, 2, 5, 7])
        #expect(continuous.terms.first?.gamma == Tableau.quotientUpward(1, 0.875) && continuous.terms.first?.bound == -4)
        // With x₀ in [−3.5, 10] it is measured from −3.5 (its t is no integer) and the
        // right-hand side is 3.375.
        let inf = Double.infinity
        let other = GomoryCuts.bounds(of: model.lp, lower: [-3.5, 1, -2, 2.5, -inf, 0], upper: [10, 6, 4, 2.5, inf, 5])
        let moved = try GomoryCuts.gomoryRow(row, lp: model.lp, basis: model.basis, x: point, bounds: other).get()
        #expect(moved.fraction == 0.375 && moved.terms.first?.column == 0 && moved.terms.first?.bound == -3.5)
        #expect(moved.terms.first?.gamma == Tableau.quotientUpward(1, 0.375))

        // What the shift refuses the cut refuses, for the same reason.
        func bothRefuse(_ row: Tableau.Row, bounds: GomoryCuts.Bounds? = nil, for reason: GomoryCuts.Refusal) -> Bool {
            let ofTheCut = refusal(GomoryCuts.gomoryRow(row, lp: model.lp, basis: model.basis, x: point, bounds: bounds))
            return ofTheCut == reason && refusal(shift(row, model, bounds: bounds)) == reason
        }
        let noRow = GomoryCuts.bounds(of: model.lp, lower: [-4, 1, -2, 2.5, -inf, -inf], upper: [10, 6, 4, 2.5, inf, inf])
        #expect(bothRefuse(shiftedRow([(4, 0.5, 0, 0)]), bounds: noRow, for: .unbounded(column: 4)))
        let crossed = GomoryCuts.bounds(of: model.lp, lower: [-4, 5, -2, 2.5, -inf, 0], upper: [10, 2, 4, 2.5, inf, 5])
        #expect(bothRefuse(shiftedRow(), bounds: crossed, for: .crossedBounds(column: 1)))
        #expect(bothRefuse(shiftedRow([(5, .nan, 0, 0)]), for: .notFinite))
        var whole = shiftedRow()
        whole.structural[3].entry = -1
        #expect(bothRefuse(whole, for: .fraction))
    }

    @Test func aRowWhoseCutWouldSayNothingIsRefused() throws {
        let model = oneRowModel()
        // The error of the right-hand side against M, the smaller of f₀ and 1 − f₀ downward:
        // at M and above the relaxed cut has a right-hand side of 0 or less. The double below
        // M passes, and its right-hand side is above 0 however the quotient rounds.
        for f0 in [0.25, 0.75, 0.3, 0.7, 0.46, 0.5] {
            let room = GomoryCuts.divisors(of: f0).room
            for error in [room, room.nextUp, 5, 1e300] {
                let row = oneRow(fraction: f0, valueError: error, continuous: [(1, 0, 0)])
                #expect(refusal(cut(row, in: model)) == .trivial, "\(error) at \(f0)")
            }
            let passing = cut(oneRow(fraction: f0, valueError: room.nextDown, continuous: [(1, 0, 0)]), in: model)
            guard case .success(let passed) = passing else {
                Issue.record("\(room.nextDown) at \(f0): \(passing)")
                continue
            }
            #expect(passed.fraction == f0 && passed.valueError == room.nextDown && passed.terms.count == 1)
            #expect(Tableau.quotientUpward(passed.valueError, room) < 1, "at \(f0)")
        }
        // A row that would be refused for that is refused for it first: with no term, and
        // with a coefficient that is not finite.
        #expect(refusal(cut(oneRow(fraction: 0.25, valueError: 0.25), in: model)) == .trivial)
        #expect(refusal(cut(oneRow(fraction: 0.25, valueError: 0.25, continuous: [(1e308, 0, 0)]), in: model)) == .trivial)

        // No term: the shift gives none (only the fixed column), or the only one is an exact
        // integer on an integer t, or an exact 0.
        #expect(refusal(cut(oneRow(fraction: 0.25), in: model)) == .noTerm)
        #expect(refusal(cut(oneRow(fraction: 0.25, integer: [(3, 0, 0)]), in: model)) == .noTerm)
        #expect(refusal(cut(oneRow(fraction: 0.25, continuous: [(0, 0, 0)], integer: [(-7, 0, 0)]), in: model)) == .noTerm)
        // A γ of 0 with an error is a term: its raise, error / M upward. The error is that of
        // the entry, or its low part: the coefficient is the entry alone.
        for entry in [(3.0, 0.0, 0x1p-60), (3.0, 0x1p-60, 0.0), (3.0, -0x1p-61, 0x1p-61)] {
            let raised = try cut(oneRow(fraction: 0.25, integer: [entry]), in: model).get()
            #expect(raised.terms.count == 1 && raised.terms.first?.column == 3 && raised.terms.first?.gamma == 0x1p-58, "\(entry)")
        }
        let onZero = try cut(oneRow(fraction: 0.75, continuous: [(0, 0, 0x1p-60)]), in: model).get()
        #expect(onZero.terms.count == 1 && onZero.terms.first?.column == 1 && onZero.terms.first?.gamma == 0x1p-58)
        // An exact integer on the continuous t is a coefficient like any other: 3 / 0.25.
        let onContinuous = try cut(oneRow(fraction: 0.25, continuous: [(3, 0, 0)], integer: [(3, 0, 0)]), in: model).get()
        #expect(onContinuous.terms.count == 1 && onContinuous.terms.first?.column == 1 && onContinuous.terms.first?.gamma == 12)

        // A coefficient that is not finite. The error of a term can be +∞ where the shift's
        // `|low| + error` overflowed: 2⁹⁶⁹ and the largest double (the review of CUT-05.11).
        // At the bound 0 the shift itself succeeds; the raise is then +∞.
        let greatest = Double.greatestFiniteMagnitude
        #expect(greatest == 0x1.fffffffffffffp1023)
        for onInteger in [false, true] {
            let entry = (0x1p1023, 0x1p969, greatest)
            let row = onInteger ? oneRow(fraction: 0.25, integer: [entry]) : oneRow(fraction: 0.25, continuous: [entry])
            let shifted = try GomoryCuts.shifted(
                row, lp: model.lp, basis: model.basis, x: [1, 0, 0, 0, 0], bounds: model.bounds, integer: model.integer
            ).get()
            #expect(shifted.terms.count == 1 && shifted.terms.first?.error == .infinity && shifted.valueError == 0)
            #expect(refusal(cut(row, in: model)) == .notFinite, "integer: \(onInteger)")
        }
        // An error that is finite and a raise that is not; a quotient that overflows.
        #expect(refusal(cut(oneRow(fraction: 0.25, integer: [(3, 0, 1e308)]), in: model)) == .notFinite)
        #expect(refusal(cut(oneRow(fraction: 0.25, continuous: [(1e308, 0, 0)]), in: model)) == .notFinite)
        #expect(refusal(cut(oneRow(fraction: 0.25, continuous: [(-1e308, 0, 0)]), in: model)) == nil)
        // A sum of the quotient and the raise that overflows: 2¹⁰²³ and 2¹⁰²³.
        #expect(refusal(cut(oneRow(fraction: 0.5, continuous: [(0x1p1022, 0, 0x1p1022)]), in: model)) == .notFinite)
        // Without the error nothing overflows: the coefficient is 2¹⁰²³.
        let large = try cut(oneRow(fraction: 0.5, continuous: [(0x1p1022, 0, 0)]), in: model).get()
        #expect(large.terms.first?.gamma == 0x1p1023)
    }
}

extension CutTests {
    // MARK: The small terms (CUT-05.13)

    /// What a cut's right-hand side is lowered by: `valueError / M + dropped`, the quotient
    /// and the sum upward, M the smaller divisor of the cut's fraction.
    private func relaxation(of cut: GomoryCuts.GomoryRow) -> Double {
        Tableau.sumUpward(Tableau.quotientUpward(cut.valueError, GomoryCuts.divisors(of: cut.fraction).room), cut.dropped)
    }

    /// The 13 feasible integer points of the grid of `modelWithASolveThatIsOff`: x₂ ∈ 0…10 and
    /// x₃ ∈ {0, 0.25, …, 10}, with x₀ and x₁ from the two rows, x₀ an integer in [0, 10] and x₁
    /// in [−1e6, 1e6].
    private func pointsOfTheModelWithASolveThatIsOff() -> [[Double]] {
        var points: [[Double]] = []
        for x2 in 0...10 {
            for quarters in 0...40 {
                let x3 = 0.25 * Double(quarters)
                let (x0, x1) = (2.5 - 0.25 * Double(x2) - x3, -1e6 * x3)
                guard x0 >= 0, x0 == x0.rounded(), x1 >= -1e6 else { continue }
                points.append([x0, x1, Double(x2), x3])
            }
        }
        return points
    }

    /// The model of CUT-05.13: a noise term on a basic column that has no bound far away to be
    /// measured against. x₀ integer in [0, 10] and x₁ in [0, `upper`] basic, x₂ integer in
    /// [0, 10] and x₃ in [0, 10] at lower; the rows x₀ + x₁ + 0.25·x₂ + c·x₃ = 2.5 and
    /// 3·x₁ − K·x₃ = 0 with K = 2³² and c = 1 − fl(1/3)·K (their logicals fixed), at the point
    /// (2.5, 0, 0, 0). The product's own factorization gives ρ = (1, −fl(1/3)) for x₀, and the
    /// row of x₀ is x₀ + 2⁻⁵⁴·x₁ + 0.25·x₂ + x₃ = 2.5: at a feasible point x₁ is K·x₃ / 3, as
    /// large as 3.6e9, and its term is what the row without it is off by.
    /// With `x1` the sides are 2.5 + x₁ and 3·x₁: the same basis, with x₁ basic at that value.
    /// With `oneMoreColumn`, a fifth column in [0, +∞) at lower with the entries (1, 3), whose
    /// entry in the row is 2⁻⁵⁴ as well. With `K`, another power of two in place of 2³².
    private func modelWithANoiseTermOnX1(
        x1: Double = 0, upper: Double = .infinity, oneMoreColumn: Bool = false, K: Double = 0x1p32
    ) throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau, x: [Double]) {
        let third = 1.0 / 3
        var rows: [[Double]] = [[1, 1, 0.25, 1 - third * K], [0, 3, 0, -K]]
        var (xl, xu): ([Double], [Double]) = ([0, 0, 0, 0], [10, upper, 10, 10])
        var status: [BasisStatus] = [.basic, .basic, .atLower, .atLower]
        var x: [Double] = [2.5, x1, 0, 0]
        if oneMoreColumn {
            rows[0].append(1)
            rows[1].append(3)
            xl.append(0)
            xu.append(.infinity)
            status.append(.atLower)
            x.append(0)
        }
        let sides = [2.5 + x1, 3 * x1]
        let lp = denseMIP(
            c: [Double](repeating: 1, count: x.count), rows: rows, rl: sides, ru: sides, xl: xl, xu: xu, integer: [0, 2])
        let basis = Basis(status: status + [.fixed, .fixed], basic: [0, 1])
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        try #require(tableau.rho(position: 0) == [1, -third])
        return (lp, basis, tableau, x)
    }

    @Test func aSmallTermIsDroppedOrRaisedByItsCost() throws {
        // The model of CUT-05.8 with its factorization that is off. The largest γ of the row
        // of x₀ is x₃'s, 2.000002, and the floor is 2e-6 of it: 4.000004e-6. x₁'s 1.999996e-12
        // is below. x₁ is basic at 0 in [−1e6, 1e6] and measured from −1e6: its range is 2e6
        // and its distance 1e6. Dropping its term costs γ·(2e6 − 1e6) = 2e-6 of the violation
        // at the LP point and raising it (floor − γ)·1e6 = 4.0: it is dropped, and
        // γ·2e6 = 3.999992e-6 comes off the right-hand side.
        let (off, offBasis, offTableau) = try modelWithASolveThatIsOff()
        let lpPoint: [Double] = [2.5, 0, 0, 0]
        let rowOfX0 = offTableau.row(ofBasicColumn: 0)
        let every = try cutWithEveryTerm(rowOfX0, lp: off, basis: offBasis, x: lpPoint).get()
        let cut = try GomoryCuts.gomoryRow(rowOfX0, lp: off, basis: offBasis, x: lpPoint).get()
        try #require(every.terms.map(\.column) == [1, 2, 3])
        #expect(cut.terms.map(\.column) == [2, 3])
        #expect(abs(cut.dropped - 3.999992e-6) <= 1e-6 * 3.999992e-6, "\(cut.dropped)")
        #expect(cut.dropped == Tableau.productUpward(every.terms[0].gamma, 2e6))
        // The terms that stay are as they were, and so are the fraction and its error.
        #expect(cut.terms.map(\.gamma) == every.terms.dropFirst().map(\.gamma))
        #expect(cut.terms.map(\.bound) == [0, 0] && cut.terms.allSatisfy { !$0.atUpper })
        #expect(cut.fraction == every.fraction && cut.valueError == every.valueError && cut.basicColumn == 0)
        // The cut with its right-hand side, 1 less `valueError / M + dropped`, holds at the
        // 13 feasible integer points; the least slack is 5.0e-6, at x₂ = 0 and x₃ = 0.5
        // (`S1_least_slack` of `verification/lean/CutAccounting.lean`); and the LP point,
        // where both terms are 0, violates it by the whole right-hand side, 0.999996.
        let rightSide = 1 - relaxation(of: cut)
        let points = pointsOfTheModelWithASolveThatIsOff()
        try #require(points.count == 13)
        var leastSlack = Double.infinity
        for feasible in points {
            let left = leftSide(ofTheCut: cut, lp: off, at: feasible)
            #expect(left >= rightSide, "\(feasible): \(left)")
            leastSlack = min(leastSlack, left - rightSide)
        }
        #expect(abs(leastSlack - 5.0e-6) <= 1e-2 * 5.0e-6, "\(leastSlack)")
        #expect(leftSide(ofTheCut: cut, lp: off, at: lpPoint) == 0 && abs(rightSide - 0.999996) <= 1e-6)

        // The model of CUT-05.10, a basis that is correctly factored: the row of x₀ has 2⁻⁵⁴ on
        // x₁, the rounding of 1 − 3·fl(1/3). x₁ is basic at 0 in [−W, W] and measured from −W,
        // which moves the right-hand side by 2⁻⁵⁴·W: f₀ = 0.5 + 2⁻⁵⁴·W, γ = 2⁻⁵⁴ / f₀, and the
        // term is dropped for γ·2W: 2.2204e-7 at W = 1e9, and 0.199856 at W = 1e15, where
        // f₀ = 0.5555 (`S2_W1e9`, `S2_W1e15`).
        for (width, expected, tolerance) in [(1e9, 2.2204e-7, 1e-4), (1e15, 0.199856, 1e-5)] {
            let (lp, basis, tableau) = try modelOfTheElimination(x1: (-width, width))
            let row = tableau.row(ofBasicColumn: 0)
            let x: [Double] = [2.5, 0, 0, 0, 0]
            let every = try cutWithEveryTerm(row, lp: lp, basis: basis, x: x).get()
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x).get()
            try #require(every.terms.map(\.column) == [1, 2, 3, 4], "W = \(width)")
            #expect(every.terms[0].bound == -width && abs(every.fraction - (0.5 + 0x1p-54 * width)) <= 1e-12, "W = \(width)")
            #expect(cut.terms.map(\.column) == [2, 3, 4], "W = \(width)")
            #expect(cut.terms.map(\.gamma) == every.terms.dropFirst().map(\.gamma), "W = \(width)")
            #expect(abs(cut.dropped - expected) <= tolerance * expected, "W = \(width): \(cut.dropped)")
            #expect(cut.dropped == Tableau.productUpward(every.terms[0].gamma, 2 * width), "W = \(width)")
        }

        // The model of this step: x₁ in [0, +∞), basic at 0, with 2⁻⁵⁴ in the row of x₀. f₀ is
        // 0.5: γ is 2⁻⁵³ = 1.1e-16 on x₁, 0.5 on x₂ and 2 on x₃, and the floor is 2e-6 × 2 = 4e-6.
        // x₁ is a structural column without an upper bound: below the floor, its term keeps
        // its γ, and nothing comes off the right-hand side.
        let floor = GomoryCuts.termFloor * 2
        #expect(abs(floor - 4e-6) <= 1e-18)
        let (noise, noiseBasis, noiseTableau, origin) = try modelWithANoiseTermOnX1()
        let noiseRow = noiseTableau.row(ofBasicColumn: 0)
        #expect(onColumn(1, of: noiseRow) == [0x1p-54, 0, 0] && onColumn(3, of: noiseRow) == [1, 0, 0])
        let everyNoise = try cutWithEveryTerm(noiseRow, lp: noise, basis: noiseBasis, x: origin).get()
        let kept = try GomoryCuts.gomoryRow(noiseRow, lp: noise, basis: noiseBasis, x: origin).get()
        #expect(everyNoise.fraction == 0.5 && everyNoise.terms.map(\.column) == [1, 2, 3])
        #expect(everyNoise.terms.map(\.gamma) == [0x1p-53, 0.5, 2] && abs(0x1p-53 - 1.1e-16) <= 1e-17)
        #expect(kept.terms.map(\.column) == [1, 2, 3] && kept.terms.map(\.gamma) == [0x1p-53, 0.5, 2])
        #expect(kept.terms.map(\.bound) == [0, 0, 0] && kept.dropped == 0)
        #expect(leftSide(ofTheCut: kept, lp: noise, at: origin) == 0)
        // With x₁ basic at 30 its term keeps its γ as well, which costs that γ times x₁'s
        // distance from its bound: the left side at the LP point is 30·γ = 3.3e-15, where the
        // floor would have made it 4e-6 × 30 = 1.2e-4.
        let (at30, basis30, tableau30, point30) = try modelWithANoiseTermOnX1(x1: 30)
        try #require(point30 == [2.5, 30, 0, 0] && at30.rowActivity(point30) == [32.5, 90])
        let row30 = tableau30.row(ofBasicColumn: 0)
        let every30 = try cutWithEveryTerm(row30, lp: at30, basis: basis30, x: point30).get()
        let cut30 = try GomoryCuts.gomoryRow(row30, lp: at30, basis: basis30, x: point30).get()
        try #require(cut30.terms.map(\.column) == [1, 2, 3])
        #expect(cut30.terms.map(\.gamma) == every30.terms.map(\.gamma) && cut30.dropped == 0)
        #expect(cut30.terms[0].gamma < GomoryCuts.termFloor * cut30.terms[2].gamma && abs(cut30.fraction - 0.5) <= 1e-12)
        let leftAt30 = leftSide(ofTheCut: cut30, lp: at30, at: point30)
        #expect(leftAt30 == 30 * cut30.terms[0].gamma && abs(leftAt30 - 3.33e-15) <= 1e-3 * 3.33e-15, "\(leftAt30)")

        // A nonbasic column in [0, +∞) with γ = 1.1e-16: one more column with the entries
        // (1, 3), at lower, whose entry in the row is 2⁻⁵⁴ too. It keeps its γ as well.
        let (wider, widerBasis, widerTableau, widerPoint) = try modelWithANoiseTermOnX1(oneMoreColumn: true)
        let widerRow = widerTableau.row(ofBasicColumn: 0)
        #expect(onColumn(4, of: widerRow) == [0x1p-54, 0, 0])
        let everyWider = try cutWithEveryTerm(widerRow, lp: wider, basis: widerBasis, x: widerPoint).get()
        let widerCut = try GomoryCuts.gomoryRow(widerRow, lp: wider, basis: widerBasis, x: widerPoint).get()
        #expect(everyWider.terms.map(\.column) == [1, 2, 3, 4] && everyWider.terms.last?.gamma == 0x1p-53)
        #expect(widerCut.terms.map(\.column) == [1, 2, 3, 4] && widerCut.terms.map(\.gamma) == [0x1p-53, 0.5, 2, 0x1p-53])
        #expect(widerCut.dropped == 0 && leftSide(ofTheCut: widerCut, lp: wider, at: widerPoint) == 0)

        // By hand, on terms that are given, beside a term of 2 whose floor is 4e-6. The problem
        // has 2 structural columns, 0 and 1; column 2 is the logical of row 0.
        let large = (term: term(0, 1, from: 0, range: 10), gamma: 2.0)
        // A term exactly at the floor is not touched. It stays where its range is 0, where a
        // term one double below the floor leaves.
        var settled = GomoryCuts.settleSmallTerms([large, (term(1, 1, from: 0, range: 0), floor)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0, 1] && settled.terms.map(\.gamma) == [2, floor] && settled.dropped == 0)
        settled = GomoryCuts.settleSmallTerms([large, (term(1, 1, from: 0, range: 0), floor.nextDown)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0] && settled.dropped == 0)
        // Equal costs: γ = floor / 2 on a column in the middle of its range of 8, where
        // γ·(8 − 4) = (floor − γ)·4, nothing rounded. The term is raised.
        let inTheMiddle = term(1, 1, from: 0, isBasic: true, range: 8, distance: 4)
        settled = GomoryCuts.settleSmallTerms([large, (inTheMiddle, floor / 2)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0, 1] && settled.terms.map(\.gamma) == [2, floor] && settled.dropped == 0)
        // One double less and dropping is the cheaper; one more and raising is.
        let less = (floor / 2).nextDown
        settled = GomoryCuts.settleSmallTerms([large, (inTheMiddle, less)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0] && settled.dropped == Tableau.productUpward(less, 8))
        settled = GomoryCuts.settleSmallTerms([large, (inTheMiddle, (floor / 2).nextUp)], structuralColumns: 2)
        #expect(settled.terms.map(\.gamma) == [2, floor] && settled.dropped == 0)

        // A term below the floor whose range is 0: the basic logical of an equality row. The
        // row x₁ + x₂ = 0 has its logical basic, in [0, 0] and at 0; the hand-built row has 2⁻³⁰
        // on it, γ = 2⁻²⁹. Both costs are 0, and by the rule of the costs the tie would raise
        // it to the floor: 4e-6 times a whole row in the cut. It is dropped, for nothing.
        // The row's own column is x₁, with 1 exactly: the scaling to the own column leaves it
        // as it is. (Its own column was the logical, whose 2⁻³⁰ the scaling would make 1.)
        let equality = denseMIP(c: [1, 1, 1], rows: [[0, 1, 1]], rl: [0], ru: [0], xl: [1, 0, 0], xu: [1, 10, 10], integer: [])
        let equalityBasis = Basis(status: [.fixed, .atLower, .atLower, .basic], basic: [3])
        let equalityRow = Tableau.Row(
            structural: [(0, -0.5, 0, 0), (1, 1, 0, 0)], logical: [(0, 0x1p-30, 0, 0)], basicColumn: 1, value: 0)
        let onTheLogical = try GomoryCuts.shifted(equalityRow, lp: equality, basis: equalityBasis, x: [1, 0, 0]).get().terms.last
        #expect(onTheLogical?.column == 3 && onTheLogical?.range == 0 && onTheLogical?.distance == 0)
        #expect(onTheLogical?.isBasic == true && onTheLogical?.coefficient == 0x1p-30)
        let withoutIt = try GomoryCuts.gomoryRow(equalityRow, lp: equality, basis: equalityBasis, x: [1, 0, 0]).get()
        #expect(withoutIt.terms.map(\.column) == [1] && withoutIt.terms.map(\.gamma) == [2] && withoutIt.dropped == 0)
        // `dropped` stays as it was: beside a term that is dropped for γ·8, it is that product.
        let ofNoRange = term(2, 1, from: 3, isBasic: true, range: 0)
        settled = GomoryCuts.settleSmallTerms([large, (inTheMiddle, less), (ofNoRange, 0x1p-29)], structuralColumns: 2)
        #expect(settled.terms.map(\.column) == [0] && settled.dropped == Tableau.productUpward(less, 8))
    }

    @Test func theCostsOfASmallTermDecideStrengthNotValidity() throws {
        /// The two cuts a small term allows, from the cut with every term: the term left out,
        /// with γ·range off the right-hand side, and the term at the floor.
        func bothWays(
            _ every: GomoryCuts.GomoryRow, small k: Int, range: Double
        ) -> (dropped: GomoryCuts.GomoryRow, raised: GomoryCuts.GomoryRow) {
            var (dropped, raised) = (every, every)
            dropped.terms.remove(at: k)
            dropped.dropped = Tableau.productUpward(every.terms[k].gamma, range)
            raised.terms[k].gamma = GomoryCuts.termFloor * every.terms.reduce(0) { max($0, $1.gamma) }
            return (dropped, raised)
        }
        /// Whether two cuts are the same, number for number.
        func same(_ a: GomoryCuts.GomoryRow, _ b: GomoryCuts.GomoryRow) -> Bool {
            a.terms.map(\.column) == b.terms.map(\.column) && a.terms.map(\.gamma) == b.terms.map(\.gamma)
                && a.terms.map(\.bound) == b.terms.map(\.bound) && a.terms.map(\.atUpper) == b.terms.map(\.atUpper)
                && a.dropped == b.dropped && a.fraction == b.fraction && a.valueError == b.valueError
        }

        // Dropping is the cheaper: the model of CUT-05.8, x₁ in [−1e6, 1e6] at a distance of 1e6.
        // Both cuts hold at the 13 feasible integer points. At the LP point the cut with every
        // term is violated by v = 1 − 2e-6; without x₁'s term by v − γ·(2e6 − 1e6), which is
        // 0.999996; with the term at the floor by v − (floor − γ)·1e6, which is below 0: that
        // cut is valid and cuts nothing off. The function takes the first.
        let (off, offBasis, offTableau) = try modelWithASolveThatIsOff()
        let lpPoint: [Double] = [2.5, 0, 0, 0]
        let rowOfX0 = offTableau.row(ofBasicColumn: 0)
        let every = try cutWithEveryTerm(rowOfX0, lp: off, basis: offBasis, x: lpPoint).get()
        try #require(every.terms.map(\.column) == [1, 2, 3])
        let (gamma, floor) = (every.terms[0].gamma, GomoryCuts.termFloor * every.terms[2].gamma)
        let (dropped, raised) = bothWays(every, small: 0, range: 2e6)
        for feasible in pointsOfTheModelWithASolveThatIsOff() {
            #expect(leftSide(ofTheCut: dropped, lp: off, at: feasible) >= 1 - relaxation(of: dropped), "\(feasible)")
            #expect(leftSide(ofTheCut: raised, lp: off, at: feasible) >= 1 - relaxation(of: raised), "\(feasible)")
        }
        func violation(_ cut: GomoryCuts.GomoryRow, lp: CompiledLP, at x: [Double]) -> Double {
            1 - relaxation(of: cut) - leftSide(ofTheCut: cut, lp: lp, at: x)
        }
        let before = violation(every, lp: off, at: lpPoint)
        #expect(abs(before - (1 - 2e-6)) <= 1e-9)
        #expect(abs((before - violation(dropped, lp: off, at: lpPoint)) - gamma * (2e6 - 1e6)) <= 1e-12)
        #expect(abs((before - violation(raised, lp: off, at: lpPoint)) - (floor - gamma) * 1e6) <= 1e-9)
        #expect(abs(violation(dropped, lp: off, at: lpPoint) - 0.999996) <= 1e-6 && violation(raised, lp: off, at: lpPoint) < -3)
        #expect(same(try GomoryCuts.gomoryRow(rowOfX0, lp: off, basis: offBasis, x: lpPoint).get(), dropped))

        // Raising is the cheaper: the model of this step with x₁ in [0, 1e10], basic at 0. The
        // raise costs nothing at the LP point and the drop γ·1e10 = 1.1e-6. Both cuts hold at
        // the 21 feasible points of the grid x₀ and x₂ ∈ 0…10 with x₃ and x₁ from the rows
        // (x₃ = (2.5 − x₀ − 0.25·x₂) / (1 + 2⁻²²/3), x₁ = K·x₃ / 3, up to 3.6e9), the cut without
        // the term with 1.0e-6 to spare where the cut with every term has nothing. The
        // function takes the cut with the term at the floor.
        let (noise, noiseBasis, noiseTableau, origin) = try modelWithANoiseTermOnX1(upper: 1e10)
        let noiseRow = noiseTableau.row(ofBasicColumn: 0)
        let everyNoise = try cutWithEveryTerm(noiseRow, lp: noise, basis: noiseBasis, x: origin).get()
        try #require(everyNoise.terms.map(\.column) == [1, 2, 3] && everyNoise.terms[0].gamma == 0x1p-53)
        let (without, atTheFloor) = bothWays(everyNoise, small: 0, range: 1e10)
        var (points, leastWithout, leastOfEvery) = (0, Double.infinity, Double.infinity)
        for x0 in 0...10 {
            for x2 in 0...10 {
                let x3 = (2.5 - Double(x0) - 0.25 * Double(x2)) / (1 + 0x1p-22 / 3)
                guard x3 >= 0 else { continue }
                let feasible = [Double(x0), 0x1p32 * x3 / 3, Double(x2), x3]
                // Feasible within the rounding of evaluating the rows at 3.6e9.
                let activity = noise.rowActivity(feasible)
                try #require(abs(activity[0] - 2.5) <= 1e-5 && abs(activity[1]) <= 1e-5 && feasible[1] <= 1e10, "\(feasible)")
                points += 1
                let slackWithout = leftSide(ofTheCut: without, lp: noise, at: feasible) - (1 - relaxation(of: without))
                #expect(slackWithout >= 0, "\(feasible)")
                #expect(leftSide(ofTheCut: atTheFloor, lp: noise, at: feasible) >= 1 - relaxation(of: atTheFloor), "\(feasible)")
                leastWithout = min(leastWithout, slackWithout)
                leastOfEvery = min(leastOfEvery, leftSide(ofTheCut: everyNoise, lp: noise, at: feasible) - 1)
            }
        }
        #expect(points == 21 && abs(leastWithout - 1.0e-6) <= 1e-7 && abs(leastOfEvery) <= 1e-12, "\(leastWithout), \(leastOfEvery)")
        let beforeNoise = violation(everyNoise, lp: noise, at: origin)
        #expect(beforeNoise == 1 && violation(atTheFloor, lp: noise, at: origin) == 1)
        #expect(abs((beforeNoise - violation(without, lp: noise, at: origin)) - 0x1p-53 * 1e10) <= 1e-15)
        #expect(same(try GomoryCuts.gomoryRow(noiseRow, lp: noise, basis: noiseBasis, x: origin).get(), atTheFloor))
    }

    @Test func theSmallTermsAreSettledAgainstTheLargestCoefficient() {
        // One term alone is its own largest and is never below its floor, whatever its
        // coefficient and its column.
        for gamma in [2, 1e-300, Double.leastNonzeroMagnitude, 1e300] {
            let alone = GomoryCuts.settleSmallTerms([(term(3, 1, from: 0, isBasic: true, range: 0), gamma)], structuralColumns: 4)
            #expect(alone.terms.count == 1 && alone.terms.first?.gamma == gamma && alone.dropped == 0, "\(gamma)")
        }
        let none = GomoryCuts.settleSmallTerms([], structuralColumns: 0)
        #expect(none.terms.isEmpty && none.dropped == 0)

        // The largest is looked for among all the terms, wherever it stands. The terms at the
        // floor or above stay as they are, in their order, each with its column, its side
        // and its bound; a term that keeps its γ below the floor (column 0, structural and
        // without a range) and one that is raised (column 10, a logical without a range) keep
        // their places. The problem has 10 structural columns.
        let floor = GomoryCuts.termFloor * 8
        let terms: [(term: GomoryCuts.Shifted.Term, gamma: Double)] = [
            (term(0, 1, from: 1, range: .infinity), 0x1p-40),
            (term(2, 1, from: -3, atUpper: true, range: 5), 0.5),
            (term(5, 1, from: 0, isBasic: true, range: 8, distance: 4), 0x1p-40),
            (term(7, 1, from: 2, range: 1), 8),
            (term(9, 1, from: 4, atUpper: true, isInteger: true, range: 6), floor),
            (term(10, 1, from: 6, atUpper: true, range: .infinity), 0x1p-40),
            (term(12, 1, from: 0, range: 3), 0.25),
        ]
        let settled = GomoryCuts.settleSmallTerms(terms, structuralColumns: 10)
        #expect(settled.terms.map(\.column) == [0, 2, 7, 9, 10, 12])
        #expect(settled.terms.map(\.gamma) == [0x1p-40, 0.5, 8, floor, floor, 0.25])
        #expect(settled.terms.map(\.bound) == [1, -3, 2, 4, 6, 0])
        #expect(settled.terms.map(\.atUpper) == [false, true, false, true, true, false])
        #expect(settled.dropped == 0x1p-37)

        let large = (term: term(0, 1, from: 0, range: 10), gamma: 8.0)
        /// What becomes of one small term on column 1 beside a term of 8: its coefficient, `nil`
        /// when it was dropped, and what was taken off. Column 1 is structural, or with one
        /// structural column the logical of row 0.
        func fate(
            _ small: GomoryCuts.Shifted.Term, _ gamma: Double, structural: Bool = true
        ) -> (gamma: Double?, dropped: Double) {
            let settled = GomoryCuts.settleSmallTerms([large, (small, gamma)], structuralColumns: structural ? 2 : 1)
            return (settled.terms.count == 2 ? settled.terms[1].gamma : nil, settled.dropped)
        }
        // An infinite range: the term is never dropped, whatever the raise would cost at the
        // point and although a product with the range would not be a number to take off. On
        // a structural column it keeps its γ; on a logical it is raised.
        for distance in [0, 4, 1e300, Double.infinity] {
            let open = term(1, 1, from: 0, isBasic: true, range: .infinity, distance: distance)
            #expect(fate(open, 0x1p-40) == (0x1p-40, 0) && fate(open, 0x1p-40, structural: false) == (floor, 0), "\(distance)")
        }
        // A finite range, and the point at the bound: the raise costs nothing. At the other
        // bound the drop costs nothing.
        #expect(fate(term(1, 1, from: 0, range: 8, distance: 0), 0x1p-40) == (floor, 0))
        #expect(fate(term(1, 1, from: 0, isBasic: true, range: 8, distance: 8), 0x1p-40) == (nil, 0x1p-37))
        // A range of 0: dropped, and nothing is taken off. The shift gives such a term the
        // distance 0 or, for a basic column that the point has outside its bounds, what it is
        // off by: the term is dropped whatever the distance says.
        for distance in [0, 0x1p-50, 5, Double.infinity] {
            #expect(fate(term(1, 1, from: 3, isBasic: true, range: 0, distance: distance), 0x1p-40) == (nil, 0), "\(distance)")
        }
        // A cost that is not a number decides nothing: the term is raised, which needs no
        // bound and takes nothing off.
        #expect(fate(term(1, 1, from: 0, isBasic: true, range: 8, distance: .nan), 0x1p-40) == (floor, 0))

        // What is taken off is rounded upward, the products and their sum. 1.3e-6 × 6 and
        // 1.9e-6 × 6 both round down to nearest, and the sum of the two to nearest is below
        // the exact one (by 1.3e-21); what is taken off is above it (by 2.1e-21).
        let (first, second) = (1.3e-6, 1.9e-6)
        let inTheMiddle = term(1, 1, from: 0, isBasic: true, range: 6, distance: 3)
        let two = GomoryCuts.settleSmallTerms([large, (inTheMiddle, first), (inTheMiddle, second)], structuralColumns: 2)
        #expect(two.terms.count == 1)
        #expect((-(first * 6)).addingProduct(first, 6) > 0 && (-(second * 6)).addingProduct(second, 6) > 0)
        #expect(two.dropped == Tableau.sumUpward(Tableau.productUpward(first, 6), Tableau.productUpward(second, 6)))
        let exact = times([-first], 6) + times([-second], 6)
        #expect(sign(of: [two.dropped] + exact) == 1 && sign(of: [first * 6 + second * 6] + exact) == -1)
    }

    /// The cut of a hand-built row with a small term on a basic column in the middle of its
    /// range: x₀ fixed at 1 with the entry −0.5 (the fraction is 0.5, and `valueError` its
    /// error), x₁ in [0, 10] at lower with the entry `large`, and x₂ in [0, `upper`], basic at
    /// `upper / 2`, with the entry `small`. At f₀ = 0.5 a coefficient is twice its entry. The
    /// row's own column is the basic logical, which has no entry: the scaling to the own
    /// column leaves the row as it is, and x₂ is another basic column of the row.
    private func cutWithATermInTheMiddle(
        of upper: Double, large: Double, small: Double, valueError: Double = 0
    ) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 1]], rl: [-.infinity], ru: [.infinity], xl: [1, 0, 0], xu: [1, 10, upper], integer: [])
        let basis = Basis(status: [.fixed, .atLower, .basic, .basic], basic: [2])
        let row = Tableau.Row(
            structural: [(0, -0.5, 0, valueError), (1, large, 0, 0), (2, small, 0, 0)], logical: [], basicColumn: 3, value: 0)
        return GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [1, 0, upper / 2])
    }

    @Test func aRowMadeTrivialByWhatItDroppedIsRefused() throws {
        // A coefficient of 2 and one of 2⁻²⁰ on a column in the middle of its range: below
        // the floor 4e-6, and the drop is the cheaper (γ·R/2 against (floor − γ)·R/2).
        // On a range of 2¹⁹ the drop takes 0.5 off, and the cut is 2·t₁ ≥ 0.5.
        let half = try cutWithATermInTheMiddle(of: 0x1p19, large: 1, small: 0x1p-21).get()
        #expect(half.terms.map(\.column) == [1] && half.terms.map(\.gamma) == [2] && half.dropped == 0.5)
        #expect(half.fraction == 0.5 && half.valueError == 0 && half.relaxation == 0.5)
        // On a range of 2²⁰ it takes 1 off: the right-hand side is 0, and the row is refused.
        // Its error is 0: before the small terms it has its cut.
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p20, large: 1, small: 0x1p-21)) == .trivial)
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p30, large: 1, small: 0x1p-21)) == .trivial)
        // One double below 2²⁰ the right-hand side is 2⁻⁵³, and the row has its cut.
        let nearly = try cutWithATermInTheMiddle(of: (0x1p20).nextDown, large: 1, small: 0x1p-21).get()
        #expect(nearly.dropped == (1.0).nextDown && nearly.terms.map(\.column) == [1])

        // The error of the right-hand side and what was dropped are taken together,
        // `valueError / M + dropped`, the quotient and the sum upward. At f₀ = 0.5 an error of
        // 0.25 takes 0.5 off, and with the 0.5 that was dropped nothing is left. Alone it is
        // below M = 0.5, and with a column that is not dropped the row has its cut: x₂ in
        // [0, +∞) is a structural column without a range, and its term keeps its γ, 2⁻²⁰.
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p19, large: 1, small: 0x1p-21, valueError: 0.25)) == .trivial)
        let withoutARange = try cutWithATermInTheMiddle(of: .infinity, large: 1, small: 0x1p-21, valueError: 0.25).get()
        #expect(withoutARange.terms.map(\.gamma) == [2, 0x1p-20] && withoutARange.dropped == 0 && withoutARange.valueError == 0.25)
        // One double below 0.25 the quotient is 0.5 − 2⁻⁵⁴ and the sum 1 − 2⁻⁵⁴, which is no
        // double: upward it is 1, and the row is refused, as the right-hand side that is
        // handed out would be 0. Two doubles below, the sum is 1 − 2⁻⁵³ and the row has its cut.
        #expect(Tableau.sumUpward(Tableau.quotientUpward((0.25).nextDown, 0.5), 0.5) == 1)
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p19, large: 1, small: 0x1p-21, valueError: (0.25).nextDown)) == .trivial)
        let twoBelow = (0.25).nextDown.nextDown
        let kept = try cutWithATermInTheMiddle(of: 0x1p19, large: 1, small: 0x1p-21, valueError: twoBelow).get()
        #expect(kept.dropped == 0.5 && kept.valueError == twoBelow && relaxation(of: kept) == (1.0).nextDown)
        // The number the row is refused by is the cut's own `relaxation`, which is what is
        // taken off its right-hand side.
        #expect(kept.relaxation == (1.0).nextDown && nearly.relaxation == (1.0).nextDown && withoutARange.relaxation == 0.5)

        // What was dropped is not finite: a coefficient of 2, below the floor 80 of a
        // coefficient of 4e7, on a range of 1.7e308. The drop is the cheaper (1.7e308 against
        // a raise whose cost overflows), and 2 × 1.7e308 is no double. The row is refused for
        // a number that is not finite, not for a right-hand side of 0 or less, and is no cut.
        #expect(refusal(cutWithATermInTheMiddle(of: 1.7e308, large: 2e7, small: 1)) == .notFinite)
        // Half that range, and what is dropped is a number, far above 1.
        #expect(refusal(cutWithATermInTheMiddle(of: 8.5e307, large: 2e7, small: 1)) == .trivial)

        // The order of the refusals: what the shift refuses; then an error of the right-hand
        // side of M or more, before any coefficient is looked at; then a coefficient that is
        // not finite; then a row without a term; and with the small terms settled, a sum of
        // what was dropped that is not finite, then a right-hand side of 0 or less.
        // An error of M with terms that would be dropped for more than 1, or for +∞:
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p30, large: 1, small: 0x1p-21, valueError: 0.5)) == .trivial)
        #expect(refusal(cutWithATermInTheMiddle(of: 1.7e308, large: 2e7, small: 1, valueError: 0.5)) == .trivial)
        // A coefficient that is not finite beside a term that would be dropped for more than 1:
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p30, large: 1e308, small: 0x1p-21)) == .notFinite)
        // No term at all, and nothing to drop:
        #expect(refusal(cutWithATermInTheMiddle(of: 0x1p30, large: 0, small: 0)) == .noTerm)
    }
}

extension CutTests {
    // MARK: The multipliers of basic logicals, and the small terms without a range (CUT-05.13, fix 1)

    /// A model with a basic logical, and its tableau: x₀ integer in [0, 10] basic, x₁ and x₃ in
    /// [0, 10] and x₂ integer in [0, 10] at lower; row 0, x₀ + 0.25·x₂ + x₃ = 2.5, its logical
    /// fixed; row 1, x₁ + x₃ ≤ 10, its logical basic at the activity 0. B is [[1, 0], [0, −1]],
    /// and the tableau is given the factorization of [[1, 1e-12], [0, −1]], a solve that is off
    /// by 1e-12 in one entry (the seam of `modelWithASolveThatIsOff`): ρ = (1, 1e-12) for x₀,
    /// where the exact row of B⁻¹ is (1, 0), and (0, −1) for the logical of row 1.
    private func modelWithABasicLogical() throws -> (lp: CompiledLP, basis: Basis, tableau: Tableau) {
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 0, 0.25, 1], [0, 1, 0, 1]], rl: [2.5, -.infinity], ru: [2.5, 10],
            xl: [0, 0, 0, 0], xu: [10, 10, 10, 10], integer: [0, 2])
        let other = denseMIP(c: [1, 1], rows: [[1, 1e-12], [0, -1]], rl: [0, 0], ru: [1, 1], integer: [])
        let basis = Basis(status: [.basic, .atLower, .atLower, .atLower, .fixed, .basic], basic: [0, 5])
        var factorization = Simplex().makeFactorization(rows: 2)
        try factorization.refactor(basic: [0, 1], lp: other)
        let tableau = try Tableau(
            lp: lp, basis: basis, x: [2.5, 0, 0, 0], scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
        try #require(tableau.rho(position: 0) == [1, 1e-12] && tableau.rho(position: 1) == [0, -1])
        return (lp, basis, tableau)
    }

    @Test func aBasicLogicalHasNoEntryInTheRowOfAnotherBasicColumn() throws {
        let (lp, _, tableau) = try modelWithABasicLogical()
        // The row of x₀. The multiplier of row 1, whose logical is basic, is set to 0, and the
        // row is that of (1, 0), row 0 itself: x₀ + 0.25·x₂ + x₃ − s₀ = 0 (`B2_logical_in`,
        // `B2_entries`). With ρ = (1, 1e-12) the logical of row 1 and x₁ had 1e-12, what the
        // solve left of an exact 0, and x₃ had 1 + 1e-12 with a low part.
        let ofX0 = tableau.row(ofBasicColumn: 0)
        #expect(ofX0.structural.map(\.column) == [0, 2, 3], "\(ofX0.structural)")
        #expect(onColumn(0, of: ofX0) == [1, 0, 0] && onColumn(2, of: ofX0) == [0.25, 0, 0] && onColumn(3, of: ofX0) == [1, 0, 0])
        #expect(ofX0.logical.map(\.row) == [0] && onLogical(0, of: ofX0) == [-1, 0, 0], "\(ofX0.logical)")
        #expect(ofX0.basicColumn == 0 && ofX0.value == 2.5)
        // Every structural entry is `measuredDot` of the multiplier with that component at 0.
        for (k, entry, low, error) in ofX0.structural {
            #expect(Tableau.measuredDot([1, 0], column: Int(k), of: lp.a) == (entry, low, error), "column \(k)")
        }
        // The row is an identity (`B3_row_identity`) at points that are not feasible.
        for x: [Double] in [[2, 3, 1, 0.25], [-7, 1e6, 3, 0.5], [0.1, 0.2, 0.3, 0.4]] {
            let left = leftSide(of: ofX0, lp: lp, at: x)
            #expect(abs(left.value + left.low) <= left.bound, "\(x): \(left)")
        }
        // The row of the basic logical keeps its own entry, −ρ₁ = 1 (`B4_own_logical_is_not_zero`:
        // the exact multiplier is −1 there); no other logical of that row is basic.
        let ofS1 = tableau.row(ofBasicColumn: 5)
        #expect(ofS1.logical.map(\.row) == [1] && onLogical(1, of: ofS1) == [1, 0, 0], "\(ofS1.logical)")
        #expect(ofS1.structural.map(\.column) == [1, 3] && onColumn(1, of: ofS1) == [-1, 0, 0] && onColumn(3, of: ofS1) == [-1, 0, 0])
        #expect(ofS1.basicColumn == 5 && ofS1.value == 0)
    }

    @Test func noRowOfTheNetlibProblemsHasAnEntryOnTheBasicLogicalOfAnotherRow() async throws {
        // The row of every basic column of the 13 netlib LPs bundled with the test support
        // (`solvedNetlibProblems`), with the product's own factorization at each optimum. In
        // the row of basic column j the multipliers of the rows whose logical is basic and is
        // not j are 0: in the exact tableau row they are (`B4_basic_logical_multiplier`), and
        // what the solve leaves there is rounding. Of each row:
        // - no logical of those rows has an entry (`B2_logical_in`);
        // - every structural entry is `Tableau.measuredDot` of that multiplier, its entry, low
        //   part and error bit for bit, and a column is absent exactly when the three are 0
        //   (`B2_entries`);
        // - every other logical whose multiplier is not 0 has (−ρ_i, 0, 0): the nonbasic ones,
        //   and the row's own where the row is of a logical, which is 1 to rounding
        //   (`B4_own_logical_is_not_zero`: ρ_i is −1 in the exact row);
        // - the row is an identity at the point of the LP, to its bound (`B3_row_identity`).
        var (rowsOfStructurals, rowsOfLogicals, zeroed, moved) = (0, 0, 0, 0)
        var (onOtherBasicLogicals, offStructural, offLogical, ownMissing, notAnIdentity) = (0, 0, 0, 0, 0)
        var ownFarthestFromOne = 0.0
        for solved in try await solvedNetlibProblems() {
            let (lp, n, m) = (solved.lp, solved.lp.n, solved.lp.m)
            let tableau = try Tableau(lp: lp, basis: solved.basis, x: solved.x)
            for (r, basicColumn) in tableau.basic.enumerated() {
                let j = Int(basicColumn)
                if j < n { rowsOfStructurals += 1 } else { rowsOfLogicals += 1 }
                let rho = tableau.rho(position: r)
                var multiplier = rho
                for i in 0..<m where tableau.position[n + i] >= 0 && n + i != j {
                    if rho[i] != 0 { zeroed += 1 }
                    multiplier[i] = 0
                }
                let row = tableau.row(ofBasicColumn: j)
                onOtherBasicLogicals += row.logical.count { tableau.position[n + Int($0.row)] >= 0 && n + Int($0.row) != j }
                // The structural entries, column by column against the ascending list of the row.
                var next = 0
                for k in 0..<n {
                    let expected = Tableau.measuredDot(multiplier, column: k, of: lp.a)
                    if multiplier != rho && Tableau.measuredDot(rho, column: k, of: lp.a) != expected { moved += 1 }
                    let isInRow = next < row.structural.count && row.structural[next].column == Int32(k)
                    let entry = isInRow ? row.structural[next] : (column: Int32(k), entry: 0.0, low: 0.0, error: 0.0)
                    if isInRow { next += 1 }
                    let isZero = expected.value == 0 && expected.low == 0 && expected.error == 0
                    if isInRow == isZero || (entry.entry, entry.low, entry.error) != expected { offStructural += 1 }
                }
                offStructural += row.structural.count - next
                // The logicals: those whose multiplier is not 0, each with −ρ_i itself.
                if row.logical.map({ Int($0.row) }) != (0..<m).filter({ multiplier[$0] != 0 }) { offLogical += 1 }
                offLogical += row.logical.count { !($0.entry == -rho[Int($0.row)] && $0.low == 0 && $0.error == 0) }
                if j >= n {
                    if let own = row.logical.first(where: { n + Int($0.row) == j }) {
                        ownFarthestFromOne = max(ownFarthestFromOne, abs(own.entry - 1))
                    } else {
                        ownMissing += 1
                    }
                }
                let left = leftSide(of: row, lp: lp, at: solved.x)
                if !(abs(left.value + left.low) <= left.bound) { notAnIdentity += 1 }
            }
        }
        // Measured: 1,538 rows, 1,045 of structural columns and 493 of logicals; 40,017
        // multipliers that the solve left other than 0 are set to 0, which moves 179,600
        // structural entries; the own entry of a logical's row is within 1.2e-14 of 1, held to
        // 1e-12.
        #expect(
            rowsOfStructurals > 0 && rowsOfLogicals > 0 && zeroed > 0 && moved > 0,
            "\(rowsOfStructurals) rows of structural columns, \(rowsOfLogicals) of logicals, \(zeroed) multipliers set to 0, \(moved) entries moved")
        #expect(onOtherBasicLogicals == 0, "\(onOtherBasicLogicals) entries on the basic logical of another row")
        #expect(offStructural == 0, "\(offStructural) structural entries are not those of the multiplier")
        #expect(offLogical == 0, "\(offLogical) logical entries or lists are not those of the multiplier")
        #expect(ownMissing == 0 && ownFarthestFromOne <= 1e-12, "\(ownMissing) own logicals missing, the farthest from 1 by \(ownFarthestFromOne)")
        #expect(notAnIdentity == 0, "\(notAnIdentity) rows are not an identity at the point of the LP")
    }

    @Test func aSmallTermWithoutARangeKeepsItsCoefficientOnAStructuralColumnAndIsRaisedOnALogical() throws {
        // Terms made by hand beside a term of 8 on column 0, in [0, 10], whose floor is
        // `termFloor` × 8, 1.6e-5. The problem has 3 structural columns, 0 to 2; column 3 is the
        // logical of row 0 and column 4 that of row 1.
        let (floor, n) = (GomoryCuts.termFloor * 8, 3)
        let large = (term: term(0, 1, from: 0, range: 10), gamma: 8.0)
        // A structural column without a range keeps its own γ, whatever its distance, its side
        // and its status, with its bound and its side: nothing is raised, nothing is taken off.
        for distance in [0, 4, 1e300, Double.infinity] {
            for atUpper in [false, true] {
                let onX1 = term(1, 1, from: 3, atUpper: atUpper, isBasic: distance != 0, range: .infinity, distance: distance)
                let settled = GomoryCuts.settleSmallTerms([large, (onX1, 0x1p-40)], structuralColumns: n)
                #expect(settled.terms.map(\.column) == [0, 1] && settled.terms.map(\.gamma) == [8, 0x1p-40], "\(distance), \(atUpper)")
                #expect(settled.terms.map(\.bound) == [0, 3] && settled.terms.map(\.atUpper) == [false, atUpper])
                #expect(settled.dropped == 0, "\(distance), \(atUpper)")
            }
        }
        // A logical without a range is raised to the floor, whatever the raise costs at the
        // point: it cannot be dropped, and it has no column of its own in the final cut.
        for distance in [0, 4, 1e300, Double.infinity] {
            let onLogical = term(3, 1, from: 3, isBasic: distance != 0, range: .infinity, distance: distance)
            let settled = GomoryCuts.settleSmallTerms([large, (onLogical, 0x1p-40)], structuralColumns: n)
            #expect(settled.terms.map(\.column) == [0, 3] && settled.terms.map(\.gamma) == [8, floor], "\(distance)")
            #expect(settled.dropped == 0, "\(distance)")
        }
        // A term that keeps its γ leaves `dropped` as it was: beside a term in the middle of a
        // range of 8 that is dropped for γ·8 it is that product, and a logical beside them is
        // raised.
        let less = (floor / 2).nextDown
        let mixed = GomoryCuts.settleSmallTerms([
            large, (term(1, 1, from: 0, isBasic: true, range: .infinity, distance: 1e6), 0x1p-40),
            (term(2, 1, from: 0, isBasic: true, range: 8, distance: 4), less), (term(4, 1, from: 0, atUpper: true, range: .infinity), 0x1p-41),
        ], structuralColumns: n)
        #expect(mixed.terms.map(\.column) == [0, 1, 4] && mixed.terms.map(\.gamma) == [8, 0x1p-40, floor])
        #expect(mixed.dropped == Tableau.productUpward(less, 8))
        // Finite ranges and a range of 0 do as before, on either kind of column: at its bound the
        // term is raised for nothing, at the other bound it is dropped for γ·R, and a range of 0
        // is dropped with nothing taken off, whatever the distance.
        func fate(_ small: GomoryCuts.Shifted.Term) -> (gamma: Double?, dropped: Double) {
            let settled = GomoryCuts.settleSmallTerms([large, (small, 0x1p-40)], structuralColumns: n)
            return (settled.terms.count == 2 ? settled.terms[1].gamma : nil, settled.dropped)
        }
        for column: Int32 in [1, 3] {
            #expect(fate(term(column, 1, from: 0, range: 8, distance: 0)) == (floor, 0), "column \(column)")
            #expect(fate(term(column, 1, from: 0, isBasic: true, range: 8, distance: 8)) == (nil, 0x1p-37), "column \(column)")
            #expect(fate(term(column, 1, from: 3, isBasic: true, range: 0, distance: 5)) == (nil, 0), "column \(column)")
        }
        // The largest is never touched, whatever its kind and its range: a structural column or
        // a logical without a range, or a column whose range is 0.
        for first in [term(1, 1, from: 0, range: .infinity), term(3, 1, from: 0, range: .infinity), term(2, 1, from: 0, range: 0)] {
            let settled = GomoryCuts.settleSmallTerms(
                [(first, 8), (term(4, 1, from: 0, range: .infinity), 0x1p-40)], structuralColumns: n)
            #expect(settled.terms.map(\.column) == [first.column, 4] && settled.terms.map(\.gamma) == [8, floor], "\(first.column)")
        }

        // Through `gomoryRow`, which gives `lp.n`. x₀ fixed at 1 with the entry −0.5 (f₀ = 0.5),
        // x₁ in [0, 10] at lower with the entry 1 (γ = 2), x₂ in [0, +∞) basic at 5 with 2⁻²¹,
        // and the logical of row 1, x₂ ≥ 0, at lower with 2⁻²¹: γ = 2⁻²⁰ on both, below the
        // floor 4e-6. x₂ keeps it; the logical, in [0, +∞) (its row has no upper side, and x₂ no
        // upper bound), is raised. The row's own column is the basic logical of row 0, which
        // has no entry: the scaling to the own column leaves the row as it is.
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 0], [0, 0, 1]], rl: [-.infinity, 0], ru: [.infinity, .infinity],
            xl: [1, 0, 0], xu: [1, 10, .infinity], integer: [])
        let basis = Basis(status: [.fixed, .atLower, .basic, .basic, .atLower], basic: [2, 3])
        let row = Tableau.Row(
            structural: [(0, -0.5, 0, 0), (1, 1, 0, 0), (2, 0x1p-21, 0, 0)], logical: [(1, 0x1p-21, 0, 0)], basicColumn: 3,
            value: 1)
        let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [1, 0, 5]).get()
        #expect(cut.fraction == 0.5 && cut.valueError == 0 && cut.dropped == 0)
        #expect(cut.terms.map(\.column) == [1, 2, 4] && cut.terms.map(\.gamma) == [2, 0x1p-20, GomoryCuts.termFloor * 2], "\(cut.terms)")
    }

    @Test func aSmallTermOnAStructuralColumnWithoutARangeKeepsItsCoefficientWhateverItsDistance() throws {
        // The model of this step (`modelWithANoiseTermOnX1`): x₁ in [0, +∞) basic, with the
        // rounding 2⁻⁵⁴ in the row of x₀. Its term is below the floor and its column has no
        // range: it keeps the γ the formula gives it, and the cut is the cut with every term,
        // nothing taken off. At the LP point the left side is that γ times x₁, as small as the
        // rounding, where the raise to the floor made it 4e-6·x₁: 1.2e-4 at x₁ = 30, and 4.0
        // at 1e6, above the right-hand side (`aNoiseTermOnABasicColumnFarFromItsBoundDoesNotCostTheCut`).
        for x1 in [0, 30, 1e6] {
            let (lp, basis, tableau, point) = try modelWithANoiseTermOnX1(x1: x1)
            let row = tableau.row(ofBasicColumn: 0)
            let every = try cutWithEveryTerm(row, lp: lp, basis: basis, x: point).get()
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point).get()
            try #require(every.terms.map(\.column) == [1, 2, 3], "x₁ = \(x1)")
            let gamma = every.terms[0].gamma
            #expect(gamma < GomoryCuts.termFloor * every.terms[2].gamma && gamma <= 1.2e-16, "x₁ = \(x1): \(gamma)")
            #expect(cut.terms.map(\.column) == [1, 2, 3] && cut.terms.map(\.gamma) == every.terms.map(\.gamma), "x₁ = \(x1)")
            #expect(cut.terms.map(\.bound) == [0, 0, 0] && cut.dropped == 0 && cut.relaxation == every.relaxation, "x₁ = \(x1)")
            let left = leftSide(ofTheCut: cut, lp: lp, at: point)
            #expect(left == gamma * x1 && left <= 1.2e-10, "x₁ = \(x1): \(left)")
            #expect(1 - cut.relaxation - left > 0.99, "x₁ = \(x1): \(1 - cut.relaxation) against \(left)")
        }
        // A nonbasic column in [0, +∞) with γ = 2⁻⁵³ keeps it too (one more column with the
        // entries (1, 3), at lower).
        let (wider, widerBasis, widerTableau, widerPoint) = try modelWithANoiseTermOnX1(oneMoreColumn: true)
        let widerCut = try GomoryCuts.gomoryRow(
            widerTableau.row(ofBasicColumn: 0), lp: wider, basis: widerBasis, x: widerPoint).get()
        #expect(widerCut.terms.map(\.column) == [1, 2, 3, 4] && widerCut.terms.map(\.gamma) == [0x1p-53, 0.5, 2, 0x1p-53])
        #expect(widerCut.dropped == 0)
    }
}

extension CutTests {
    // MARK: What the small terms cost on the solved problems (a measurement beside CUT-05.13)

    /// The row of a basic structural column of a solved problem that `GomoryCuts.gomoryRow`
    /// accepts: what its small terms take of the violation at the point of the LP, the terms
    /// that are kept below the floor, and what the rule of §6.7 would do with the cut in the
    /// space of the structural columns (the preview).
    private struct SettledRow {
        /// The problem, in the order given, and the basic column the row is of.
        var problem: Int
        var column: Int32
        /// Whether the cut is that of the row as it came: the row scaled to its own column was
        /// refused as `.unbounded` (`GomoryCuts.gomoryRow`).
        var asItCame = false
        /// Whether the row's own column has a term that is not an integer's: it is measured
        /// from a bound that is not an integer, and its coefficient 1 / f₀ or 1 / (1 − f₀)
        /// satisfies the cut at the point by itself.
        var ownIsContinuous = false
        /// The terms before the small ones are settled.
        var terms = 0
        /// The violation at the point with every term as the formula gives it,
        /// `(1 − valueError / M) − Σ γ·t`, and after the small terms, `(1 − relaxation) − Σ γ·t`.
        var before = 0.0
        var after = 0.0
        /// The terms raised to the floor and those left out, with what each kind takes of the
        /// violation: `Σ (floor − γ)·t` and `Σ γ·(range − t)`.
        var raised = 0
        var dropped = 0
        var toRaises = 0.0
        var toDrops = 0.0
        /// Of the raised: the logicals, those of them that take more than 1e-9 each, what the
        /// logicals take together, and the most that one raise takes.
        var raisedLogicals = 0
        var costlyLogicals = 0
        var toLogicals = 0.0
        var largestRaise = 0.0
        /// The terms below the floor that keep their own γ (a structural column without a
        /// range), and the smallest and the largest of them beside the largest γ of the row
        /// (`+∞` and 0 without one).
        var kept = 0
        var smallestKept = Double.infinity
        var largestKept = 0.0

        // The preview of §6.7 (`smallTerms(of:)` says how it is computed).

        /// The coefficients of the cut in structural space that are not 0, and of those the
        /// ones below the floor of that space: dropped, raised, and on a column without a
        /// bound (which rejects the cut).
        var coefficients = 0
        var smallDropped = 0
        var smallRaised = 0
        var smallOnAFreeColumn = 0
        /// Of those, the ones that had one way only, the bound of the other being infinite.
        var forcedDrops = 0
        var forcedRaises = 0
        /// What the drops and the raises take of the violation at the point, and of that
        /// what those with one way only take.
        var toSmallDrops = 0.0
        var toSmallRaises = 0.0
        var toForcedDrops = 0.0
        var toForcedRaises = 0.0
        /// The columns of the kept terms by what becomes of their coefficient in structural
        /// space: at the floor of that space or above, dropped, raised, and exactly 0.
        var keptAtTheFloor = 0
        var keptDropped = 0
        var keptRaised = 0
        var keptCancelled = 0
        /// Whether more coefficients are left after the rule than §6.7 allows a cut:
        /// `max(Cut.supportFloor, n / 2)`. Counted beside the preview; no cut is taken out for it.
        var isTooDense = false

        /// What the small terms take of the violation.
        var lost: Double { before - after }
        /// The violation after the rule of §6.7 as row CUT-05.14 states it; after the same rule
        /// with a coefficient that can only be raised left as it is; and with one that can
        /// only be dropped left as it is too.
        var afterTheRule: Double { after - toSmallDrops - toSmallRaises }
        var afterLeavingRaises: Double { afterTheRule + toForcedRaises }
        var afterLeavingBoth: Double { afterTheRule + toForcedRaises + toForcedDrops }
    }

    /// What the rule of §6.7 does with a coefficient below the floor (`smallTerms(of:)`): a
    /// drop or a raise with what it takes of the violation at the point, `isForced` where the
    /// bound of the other way is infinite; or neither, on a column without a bound.
    private enum SmallCoefficient {
        case dropped(cost: Double, isForced: Bool)
        case raised(cost: Double, isForced: Bool)
        case onAFreeColumn
    }

    /// What `smallTerms(of:)` measures: the rows that `gomoryRow` accepts and the rows it
    /// refuses, each with its problem and its reason.
    private typealias SmallTerms = (rows: [SettledRow], refused: [(problem: Int, reason: GomoryCuts.Refusal)])

    /// The 70 solved problems of the suite's helpers, in this order:
    /// `solvedLPs(30, seed: 0x7AB4)` (0 to 29), `solvedLPs(30, seed: 0x7AB3)` (30 to 59) and
    /// `solvedRelaxations(10, seed: 0x7AB5)` (60 to 69), generated in the process: no file is
    /// read. Each solved by a simplex that concludes after a factorization built afresh
    /// (`.afterRefactoring`): the measurement recorded of them was read from such solves.
    private func theSeventySolvedProblems() async throws -> [SolvedLP] {
        try await solvedLPs(30, seed: 0x7AB4, conclusion: .afterRefactoring)
            + solvedLPs(30, seed: 0x7AB3, conclusion: .afterRefactoring)
            + solvedRelaxations(10, seed: 0x7AB5, conclusion: .afterRefactoring)
    }

    /// What the small terms cost on solved problems: the row of every basic structural
    /// column of `problems`, as a `SettledRow` where `gomoryRow` accepts it and with its
    /// reason where not.
    ///
    /// Each problem with the product's own factorization at its optimum,
    /// `GomoryCuts.bounds(of:)` and every structural column flagged integer (the logicals
    /// keep the flags of the problem). t is taken from the point, `x` and the activities of
    /// the rows, for every term: for a basic column it is `Shifted.Term.distance` to rounding.
    ///
    /// **The preview of §6.7.** The terms of the cut are put into the space of the
    /// structural columns: a term `γ·(x_k − bound)` adds γ to the coefficient of k and
    /// `γ·(bound − x_k)` takes it off; the term of the logical of row i does so, times
    /// `a_ik`, on every column k of its row. The sums are computed to nearest, in the order
    /// of the terms: this is a measurement, not the substitution of CUT-06, which carries
    /// its rounding. Then the rule of row CUT-05.14 on every coefficient c_k below
    /// `termFloor` times the largest in magnitude: dropped at the bound that weakens (the
    /// upper bound of k for c_k > 0, the lower for c_k < 0) for `abs(c_k)` times the distance
    /// of x_k from that bound, or raised to the floor about the other for
    /// `(floor − abs(c_k))` times its distance from that one; the cheaper, dropping on a tie;
    /// the one that is left where one of the two bounds is infinite; with neither the cut
    /// is rejected. The violation at the point is the same in both spaces to rounding, so
    /// what the rule leaves is `after` less those costs. Nothing else of §6.7 is applied: not
    /// its relaxation, and not its tests of the efficacy and of the support, which is only
    /// counted (`SettledRow.isTooDense`).
    private func smallTerms(of problems: [SolvedLP]) throws -> SmallTerms {
        var (rows, refused): SmallTerms = ([], [])
        for (index, solved) in problems.enumerated() {
            let (lp, basis, n) = (solved.lp, solved.basis, solved.lp.n)
            let tableau = try Tableau(lp: lp, basis: basis, x: solved.x)
            let bounds = GomoryCuts.bounds(of: lp)
            var flags = GomoryCuts.integerFlags(of: lp)
            for j in 0..<n { flags[j] = true }
            let point = extendedPoint(solved)
            for column in tableau.basic where Int(column) < n {
                let row = tableau.row(ofBasicColumn: Int(column))
                let cut: GomoryCuts.GomoryRow
                switch GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: solved.x, bounds: bounds, integer: flags) {
                case .success(let result): cut = result
                case .failure(let reason):
                    refused.append((index, reason))
                    continue
                }
                // The steps of `gomoryRow` one by one, for the terms before the small ones are
                // settled: they give the cut that `gomoryRow` gives. The row is scaled to its
                // own column first, as there, and taken as it came where the scaled row is
                // refused as `.unbounded` (`.unbounded` comes only from the shift).
                let scaled = GomoryCuts.scaledToOwnColumn(row, structuralColumns: n)
                var shiftedRow = GomoryCuts.shifted(
                    scaled ?? row, lp: lp, basis: basis, x: solved.x, bounds: bounds, integer: flags)
                var asItCame = false
                if scaled != nil, case .failure(.unbounded) = shiftedRow {
                    shiftedRow = GomoryCuts.shifted(
                        row, lp: lp, basis: basis, x: solved.x, bounds: bounds, integer: flags)
                    asItCame = true
                }
                let shifted = try shiftedRow.get()
                let every = try GomoryCuts.coefficients(of: shifted).get()
                let (terms, dropped) = GomoryCuts.settleSmallTerms(every, structuralColumns: n)
                let quotient = Tableau.quotientUpward(shifted.valueError, GomoryCuts.divisors(of: shifted.fraction).room)
                #expect(cut.relaxation == Tableau.sumUpward(quotient, dropped))
                #expect(cut.terms.count == terms.count)
                #expect(zip(cut.terms, terms).allSatisfy { $0.column == $1.column && $0.gamma == $1.gamma })

                let largest = every.reduce(0) { max($0, $1.gamma) }
                let floor = GomoryCuts.termFloor * largest
                let settled = Dictionary(uniqueKeysWithValues: terms.map { ($0.column, $0.gamma) })
                var record = SettledRow(problem: index, column: column)
                record.asItCame = asItCame
                record.ownIsContinuous = every.contains { $0.term.column == column && !$0.term.isInteger }
                record.terms = every.count
                var (left, leftAfter) = (0.0, 0.0)
                var keptColumns: [Int] = []
                for (term, gamma) in every {
                    let c = Int(term.column)
                    let distance = term.atUpper ? term.bound - point[c] : point[c] - term.bound
                    left += gamma * distance
                    guard let now = settled[term.column] else {
                        record.dropped += 1
                        record.toDrops += gamma * (term.range - distance)
                        continue
                    }
                    leftAfter += now * distance
                    if now != gamma {
                        #expect(now == floor && gamma < floor)
                        let cost = (now - gamma) * distance
                        (record.raised, record.toRaises) = (record.raised + 1, record.toRaises + cost)
                        record.largestRaise = max(record.largestRaise, cost)
                        if c >= n {
                            (record.raisedLogicals, record.toLogicals) = (record.raisedLogicals + 1, record.toLogicals + cost)
                            if cost > 1e-9 { record.costlyLogicals += 1 }
                        }
                    } else if gamma < floor {
                        #expect(c < n && term.range == .infinity)
                        record.kept += 1
                        record.smallestKept = min(record.smallestKept, gamma / largest)
                        record.largestKept = max(record.largestKept, gamma / largest)
                        keptColumns.append(c)
                    }
                }
                (record.before, record.after) = ((1 - quotient) - left, (1 - cut.relaxation) - leftAfter)

                // The preview: the cut in structural space, and the rule of §6.7 on it.
                var c = [Double](repeating: 0, count: n)
                for term in terms {
                    let signed = term.atUpper ? -term.gamma : term.gamma
                    if Int(term.column) < n {
                        c[Int(term.column)] += signed
                    } else {
                        for q in lp.aT.range(ofColumn: Int(term.column) - n) {
                            c[Int(lp.aT.rowIndex[q])] += signed * lp.aT.values[q]
                        }
                    }
                }
                let floorOfTheCut = GomoryCuts.termFloor * c.reduce(0) { max($0, abs($1)) }
                /// What the rule does with the coefficient of column k: `nil` at the floor or
                /// above.
                func fate(_ k: Int) -> SmallCoefficient? {
                    guard abs(c[k]) < floorOfTheCut else { return nil }
                    let (dropAt, raiseAt) = c[k] > 0 ? (bounds.upper[k], bounds.lower[k]) : (bounds.lower[k], bounds.upper[k])
                    guard dropAt.isFinite || raiseAt.isFinite else { return .onAFreeColumn }
                    let dropCost = dropAt.isFinite ? abs(c[k]) * abs(dropAt - point[k]) : .infinity
                    let raiseCost = raiseAt.isFinite ? (floorOfTheCut - abs(c[k])) * abs(point[k] - raiseAt) : .infinity
                    return dropCost <= raiseCost
                        ? .dropped(cost: dropCost, isForced: !raiseAt.isFinite)
                        : .raised(cost: raiseCost, isForced: !dropAt.isFinite)
                }
                for k in 0..<n where c[k] != 0 {
                    record.coefficients += 1
                    switch fate(k) {
                    case nil: break
                    case .dropped(let cost, let isForced):
                        (record.smallDropped, record.toSmallDrops) = (record.smallDropped + 1, record.toSmallDrops + cost)
                        if isForced {
                            (record.forcedDrops, record.toForcedDrops) = (record.forcedDrops + 1, record.toForcedDrops + cost)
                        }
                    case .raised(let cost, let isForced):
                        (record.smallRaised, record.toSmallRaises) = (record.smallRaised + 1, record.toSmallRaises + cost)
                        if isForced {
                            (record.forcedRaises, record.toForcedRaises) = (record.forcedRaises + 1, record.toForcedRaises + cost)
                        }
                    case .onAFreeColumn: record.smallOnAFreeColumn += 1
                    }
                }
                for k in keptColumns {
                    switch c[k] == 0 ? nil : fate(k) {
                    case nil where c[k] == 0: record.keptCancelled += 1
                    case nil: record.keptAtTheFloor += 1
                    case .dropped: record.keptDropped += 1
                    case .raised: record.keptRaised += 1
                    // A kept column has a bound: its term is measured from one.
                    case .onAFreeColumn: Issue.record("problem \(index), row of column \(column): column \(k) has no bound")
                    }
                }
                record.isTooDense = record.coefficients - record.smallDropped > max(Cut.supportFloor, n / 2)
                rows.append(record)
            }
        }
        return (rows, refused)
    }

    /// The sum of a number of the rows.
    private func total<T: AdditiveArithmetic>(_ rows: [SettledRow], _ of: (SettledRow) -> T) -> T {
        rows.reduce(.zero) { $0 + of($1) }
    }

    /// Of `rows`, how many keep more than 99% of the violation they had before the small
    /// terms, how many more than 50%, and how many none of it, the violation left being
    /// `after`.
    private func kept(_ rows: [SettledRow], _ after: (SettledRow) -> Double) -> [Int] {
        [rows.count { after($0) > 0.99 * $0.before }, rows.count { after($0) > 0.5 * $0.before }, rows.count { after($0) <= 0 }]
    }

    /// The 13 netlib LPs bundled with the test support (`NetlibFixtures`), in the order of
    /// `ReferenceValues.netlib`, each solved to its published optimum by the simplex with the
    /// presolve off: the basis is then a basis of the LP as given. The simplex concludes
    /// after a factorization built afresh (`.afterRefactoring`): the counts that the tests
    /// record of these problems were read from the bases and the points of such solves.
    private func solvedNetlibProblems() async throws -> [SolvedLP] {
        var solved: [SolvedLP] = []
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let analysis = try await Simplex(presolve: false, conclusion: .afterRefactoring).solve(lp)
            try #require(analysis.status == .optimal, "\(instance.name)")
            let error = ReferenceValues.relativeError(
                try #require(analysis.objectiveValue), reference: instance.optimalObjective)
            try #require(error <= ReferenceValues.relativeTolerance, "\(instance.name)")
            solved.append(SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal)))
        }
        return solved
    }

    @Test func theCostOfRaisingSmallTermsIsMeasured() async throws {
        // A record of what the small terms take of a cut's violation at the point of the LP
        // on the 70 solved problems of the suite's helpers (`theSeventySolvedProblems`), with
        // the rule as repaired in fix cycle 1 of CUT-05.13: the basic logical of another row
        // has no entry (`Tableau.row(ofBasicColumn:)`), and a term below the floor on a structural column
        // without a range keeps its own γ (`GomoryCuts.settleSmallTerms`); and with the row
        // scaled to its own column first (`GomoryCuts.scaledToOwnColumn`, fix cycle 1 of the
        // closing review of CUT-05). With it, a preview
        // of what the rule of §6.7 does with those cuts in structural space
        // (`smallTerms(of:)` says how it is computed). It claims nothing of the product: the
        // counts are asserted exactly and the sums to 1e-3 relative, but the sums that are
        // rounding, which get a bound. The numbers of the rule before the repair (every such
        // term raised) are in
        // `verification/implementation/handoff/redgreen-cut05/cut05.13-measure-70.tsv` and in
        // the notes of the step, "The small terms on real problems".
        //
        // What it can and cannot say. The problems are generated: LPs of 3 to 8 rows and 4 to
        // 12 columns, and 10 knapsack relaxations, and no column is farther than 10.4 from a
        // bound. The magnitudes of real problems are in
        // `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`.
        let (rows, refused) = try smallTerms(of: try await theSeventySolvedProblems())
        func close(_ a: Double, _ b: Double) -> Bool { relativelyClose(a, b, 1e-3) }

        // 1. The rows. Of the 220 rows of basic structural columns 34 are refused, each for
        // its fraction, and 186 have a cut, in 69 of the problems. With every term as the
        // formula gives it, 123 of the cuts are violated at the point, each by 1 to rounding.
        // 63 are not: in each the row's own column is measured from a bound that is not an
        // integer, and its term satisfies the cut by itself. (Before the row was scaled to its
        // own column 36 were refused and 118 of 184 cuts violated: the rows of columns 0 and 6
        // of problem 45 were refused for their fraction, and four rows whose own column is
        // free, eliminated against itself, had a cut violated by 0.56 or not at all.)
        #expect(refused.count == 34 && refused.allSatisfy { $0.reason == .fraction })
        #expect(rows.count == 186 && Set(rows.map(\.problem)).count == 69)
        // No scaled row is refused as `.unbounded`: no cut is that of the row as it came.
        #expect(rows.allSatisfy { !$0.asItCame })
        let violated = rows.filter { $0.before > 1e-9 }
        #expect(violated.count == 123 && violated.count { $0.before < 0.99 } == 0)
        #expect(violated.allSatisfy { !$0.ownIsContinuous })
        #expect(rows.count { $0.before <= 1e-9 && $0.ownIsContinuous } == 63 && rows.count { $0.before <= 1e-9 } == 63)
        #expect(close(total(violated, \.before), 123))

        // 2. After the small terms. The 186 rows have 1371 terms. 112 are dropped and 45
        // raised to the floor: 25 logicals without a range, one in each of 25 cuts, and 20
        // structural columns with one. No cut is lost and none loses 1% of its violation.
        // Two rows lose more than 1e-13: the rows of columns 0 and 6 of problem 45, refused
        // for their fraction before the row was scaled, lose 4.1e-5 and 2.1e-5 each to a
        // logical without a range raised to the floor, the two raised logicals that cost more
        // than 1e-9. The raises take 6.25e-5 in all, and the drops 1.1e-13.
        #expect(total(rows, \.terms) == 1371 && total(rows, \.dropped) == 112 && total(rows, \.raised) == 45)
        #expect(total(rows, \.raisedLogicals) == 25 && rows.count { $0.raisedLogicals > 0 } == 25)
        #expect(total(rows, \.costlyLogicals) == 2)
        #expect(violated.count { $0.after <= 0 } == 0 && violated.count { $0.lost > 0.01 * $0.before } == 0)
        #expect(rows.allSatisfy { abs($0.lost - ($0.toRaises + $0.toDrops)) <= 1e-13 })
        #expect(rows.filter { $0.lost >= 1e-13 }.map { [$0.problem, Int($0.column)] } == [[45, 0], [45, 6]])
        #expect(close(try #require(rows.map(\.lost).max()), 4.10378e-5) && close(total(rows, \.toRaises), 6.25029e-5))
        #expect(close(try #require(rows.map(\.largestRaise).max()), 4.10378e-5))
        #expect(total(rows, \.toDrops) < 1e-12 && close(total(rows, \.toLogicals), 6.25029e-5))
        // The terms kept below the floor with their own γ, on structural columns without a
        // range: 205, in 107 of the cuts, between 8.7e-20 and 1.4e-14 of the largest γ of
        // their row.
        #expect(total(rows, \.kept) == 205 && rows.count { $0.kept > 0 } == 107)
        #expect(rows.allSatisfy { $0.kept == 0 || ($0.smallestKept > 8e-20 && $0.largestKept < 2e-14) })

        // 3. The preview of §6.7. In structural space the 186 cuts have 1069 coefficients,
        // 142 of them below the floor of their cut: 47 are dropped, 95 raised, and none is on
        // a column without a bound. Of the 95 raises 74 are of a coefficient that cannot be
        // dropped, and they take 0.003851 of the 0.003863 that the raises take; of the 47
        // drops 20 are of one that cannot be raised, and take all of the 5.3e-5 that the
        // drops take.
        #expect(total(rows, \.coefficients) == 1069)
        #expect(total(rows, \.smallDropped) == 47 && total(rows, \.smallRaised) == 95)
        #expect(rows.allSatisfy { $0.smallOnAFreeColumn == 0 })
        #expect(total(rows, \.forcedRaises) == 74 && total(rows, \.forcedDrops) == 20)
        #expect(close(total(rows, \.toSmallRaises), 0.00386289) && close(total(rows, \.toForcedRaises), 0.00385068))
        #expect(close(total(rows, \.toSmallDrops), 5.31972e-5) && close(total(rows, \.toForcedDrops), 5.31972e-5))
        // The columns of the 205 kept terms: 128 end with a coefficient at the floor or above
        // (the logicals of the cut add theirs), 5 are dropped, 66 raised, and 6 cancel to 0.
        #expect(total(rows, \.keptAtTheFloor) == 128 && total(rows, \.keptDropped) == 5)
        #expect(total(rows, \.keptRaised) == 66 && total(rows, \.keptCancelled) == 6)
        // The 123 violated cuts that keep more than 99% of their violation, more than 50%,
        // and none, with what is lost in all and the largest share of a cut (what the two
        // cuts of problem 45 lose before §6.7 is in each line):
        //   the rule of row CUT-05.14                          123   123   0   0.001955   0.045%
        //   a coefficient that can only be raised left         123   123   0   1.23e-4    0.0053%
        //   and one that can only be dropped left as well      123   123   0   6.9e-5     0.0041%
        // No cut has more coefficients than §6.7 allows.
        func lost(_ after: (SettledRow) -> Double) -> Double { violated.reduce(0) { $0 + ($1.before - after($1)) } }
        func worst(_ after: (SettledRow) -> Double) -> Double { violated.map { ($0.before - after($0)) / $0.before }.max() ?? 0 }
        #expect(kept(violated) { $0.after } == [123, 123, 0])
        #expect(kept(violated) { $0.afterTheRule } == [123, 123, 0])
        #expect(kept(violated) { $0.afterLeavingRaises } == [123, 123, 0])
        #expect(kept(violated) { $0.afterLeavingBoth } == [123, 123, 0])
        #expect(close(lost { $0.afterTheRule }, 0.00195464) && close(worst { $0.afterTheRule }, 0.000450280))
        #expect(close(lost { $0.afterLeavingRaises }, 1.22522e-4) && close(worst { $0.afterLeavingRaises }, 5.31972e-5))
        #expect(close(lost { $0.afterLeavingBoth }, 6.93249e-5) && close(worst { $0.afterLeavingBoth }, 4.10378e-5))
        #expect(rows.count(where: \.isTooDense) == 0)
    }

    @Test func theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured() async throws {
        // The record of `theCostOfRaisingSmallTermsIsMeasured` at the magnitudes of real
        // problems: the 13 netlib LPs bundled with the test support, each solved to its
        // optimum, the row of every basic structural column looked at. With the rule as
        // repaired in fix cycle 1 of CUT-05.13, the row scaled to its own column (fix cycle 1
        // of the closing review of CUT-05), and the preview of §6.7 as there
        // (`smallTerms(of:)`). The counts are asserted exactly and the sums to 1e-3 relative,
        // but the sums that are rounding, which get a bound. The numbers of the rule before
        // the repair (63 of the 620 cuts lost to raises) are in
        // `verification/implementation/handoff/redgreen-cut05/cut05.13-measure-netlib-rows.tsv`
        // (the terms in `cut05.13-measure-netlib.tsv.gz` beside it) and in the notes of the
        // step, "The small terms on real problems".
        let (rows, refused) = try smallTerms(of: try await solvedNetlibProblems())
        func close(_ a: Double, _ b: Double) -> Bool { relativelyClose(a, b, 1e-3) }
        let names = ReferenceValues.netlib.map(\.name)
        func ofProblem(_ k: Int) -> [SettledRow] { rows.filter { $0.problem == k } }
        func perProblem<T: AdditiveArithmetic>(_ of: (SettledRow) -> T) -> [T] { names.indices.map { total(ofProblem($0), of) } }
        func perProblem(_ counted: (SettledRow) -> Bool) -> [Int] { names.indices.map { ofProblem($0).count(where: counted) } }
        func refusedFor(_ reason: GomoryCuts.Refusal) -> [Int] {
            names.indices.map { k in refused.count { $0.problem == k && $0.reason == reason } }
        }

        // 1. The rows and the small terms, in the order of `ReferenceValues.netlib`: the rows
        // of basic structural columns; those refused (each for its fraction, but 7 of stocfor1
        // and 2 of beaconfd that have no term); the cuts; their terms; of those the raised,
        // every one a logical without a range but 12 of kb2; the terms kept with their own γ,
        // the cuts that have one, and the smallest of them beside the largest γ of its row.
        // No term is dropped.
        //
        //              rows  refused  cuts   terms  raised    kept  in cuts  smallest
        //   afiro        19        6    13     234       3      70       10   2.9e-21
        //   sc50a        44        3    41    2135       0    1069       41   1.1e-19
        //   sc50b        48       17    31    1624       0     756       31   1.3e-19
        //   sc105        91        6    85    9174       0    4754       85   2.4e-20
        //   kb2          27        4    23    1125     122     614       23   3.1e-35
        //   adlittle     46        7    39    3991     434    2268       34   2.6e-51
        //   blend        59        6    53    4370     377    3260       53   1.8e-35
        //   share2b      52       13    39    3996     795    2191       35   2.3e-47
        //   stocfor1     74       14    60    5308     247    3399       56   9.7e-51
        //   scagr7       97       16    81   10068     751    8251       72   1.1e-120
        //   beaconfd     89       37    52    6981       0    5181       48   2.4e-38
        //   israel       68        9    59   11918     697    5035       59   4.2e-22
        //   degen2      331      287    44   28079    1586   16954       44   6.2e-33
        //   all        1045      425   620   89003    5012   53802      591
        //
        // Every cut is violated by 1 with every term as the formula gives it. After the small
        // terms none is lost and none loses 1%: no row loses 1e-12. The raises take less than
        // 1e-12 in all (5,000 logicals in 365 cuts, none of which costs 1e-9, and the 12
        // structural columns), and the drops nothing. The largest kept term is 1.97e-6 of the
        // largest γ of its row, just below the floor.
        #expect(perProblem { _ in true } == [13, 41, 31, 85, 23, 39, 53, 39, 60, 81, 52, 59, 44] && rows.count == 620)
        #expect(refusedFor(.fraction) == [6, 3, 17, 6, 4, 7, 6, 13, 7, 16, 35, 9, 287])
        #expect(refusedFor(.noTerm) == [0, 0, 0, 0, 0, 0, 0, 0, 7, 0, 2, 0, 0] && refused.count == 425)
        // No scaled row is refused as `.unbounded`: no cut is that of the row as it came.
        #expect(rows.allSatisfy { !$0.asItCame })
        #expect(rows.allSatisfy { abs($0.before - 1) <= 1e-8 && !$0.ownIsContinuous })
        #expect(perProblem(\.terms) == [234, 2135, 1624, 9174, 1125, 3991, 4370, 3996, 5308, 10068, 6981, 11918, 28079])
        #expect(perProblem(\.raised) == [3, 0, 0, 0, 122, 434, 377, 795, 247, 751, 0, 697, 1586])
        #expect(perProblem(\.raisedLogicals) == [3, 0, 0, 0, 110, 434, 377, 795, 247, 751, 0, 697, 1586])
        #expect(total(rows, \.terms) == 89003 && total(rows, \.raised) == 5012 && total(rows, \.dropped) == 0)
        #expect(total(rows, \.raisedLogicals) == 5000 && rows.count { $0.raisedLogicals > 0 } == 365)
        #expect(total(rows, \.costlyLogicals) == 0)
        #expect(rows.count { $0.after <= 0 } == 0 && rows.count { $0.lost > 0.01 * $0.before } == 0)
        #expect(rows.allSatisfy { abs($0.lost) < 1e-12 && abs($0.lost - ($0.toRaises + $0.toDrops)) <= 1e-12 })
        #expect(abs(total(rows, \.toRaises)) < 1e-12 && abs(total(rows, \.toLogicals)) < 1e-12)
        #expect(total(rows, \.toDrops) == 0 && rows.allSatisfy { $0.largestRaise < 1e-12 })
        #expect(perProblem(\.kept) == [70, 1069, 756, 4754, 614, 2268, 3260, 2191, 3399, 8251, 5181, 5035, 16954])
        #expect(perProblem { $0.kept > 0 } == [10, 41, 31, 85, 23, 34, 53, 35, 56, 72, 48, 59, 44])
        #expect(total(rows, \.kept) == 53802 && rows.count { $0.kept > 0 } == 591)
        let smallest: [Double] = [
            2.85719e-21, 1.07553e-19, 1.31809e-19, 2.40891e-20, 3.12044e-35, 2.59683e-51, 1.76399e-35, 2.30927e-47,
            9.7122e-51, 1.08846e-120, 2.44503e-38, 4.21047e-22, 6.16298e-33,
        ]
        for k in names.indices {
            #expect(close(try #require(ofProblem(k).map(\.smallestKept).min()), smallest[k]), "\(names[k])")
        }
        #expect(close(try #require(rows.map(\.largestKept).max()), 1.97391e-6))

        // 2. The preview of §6.7. In structural space the 620 cuts have 72,005 coefficients,
        // 28,573 of them below the floor of their cut. Every one of those is on a column with
        // one bound that is infinite: none has the choice of the cheaper, and none is on a
        // column without a bound. 5,337 can only be dropped and 23,236 only raised.
        //
        // The columns of the kept terms, by what becomes of their coefficient (at the floor
        // of the cut or above, dropped, raised, cancelled to 0), and all the coefficients
        // below the floor (dropped, raised):
        //
        //              kept: floor  dropped  raised     0   below: dropped  raised
        //   afiro              50        0      19      1                0      37
        //   sc50a             622       26     305    116               26     305
        //   sc50b             492        9     198     57                9     198
        //   sc105            2891       81    1377    405               81    1377
        //   kb2               480       62      68      4               62      68
        //   adlittle         1153      580     532      3              627     534
        //   blend            1892      100    1268      0              100    1269
        //   share2b          1825       83     256     27               84     257
        //   stocfor1          990       96    2313      0               96    2336
        //   scagr7            530      367    7354      0              372    7356
        //   beaconfd            0        0    5181      0                0    5181
        //   israel           2413     1264    1179    179             1383    1263
        //   degen2          12001     2192    2735     26             2497    3055
        //   all             25339     4860   22785    818             5337   23236
        #expect(total(rows, \.coefficients) == 72005)
        #expect(perProblem(\.keptAtTheFloor) == [50, 622, 492, 2891, 480, 1153, 1892, 1825, 990, 530, 0, 2413, 12001])
        #expect(perProblem(\.keptDropped) == [0, 26, 9, 81, 62, 580, 100, 83, 96, 367, 0, 1264, 2192])
        #expect(perProblem(\.keptRaised) == [19, 305, 198, 1377, 68, 532, 1268, 256, 2313, 7354, 5181, 1179, 2735])
        #expect(perProblem(\.keptCancelled) == [1, 116, 57, 405, 4, 3, 0, 27, 0, 0, 0, 179, 26])
        #expect(total(rows, \.keptAtTheFloor) == 25339 && total(rows, \.keptDropped) == 4860)
        #expect(total(rows, \.keptRaised) == 22785 && total(rows, \.keptCancelled) == 818)
        #expect(perProblem(\.smallDropped) == [0, 26, 9, 81, 62, 627, 100, 84, 96, 372, 0, 1383, 2497])
        #expect(perProblem(\.smallRaised) == [37, 305, 198, 1377, 68, 534, 1269, 257, 2336, 7356, 5181, 1263, 3055])
        #expect(total(rows, \.smallDropped) == 5337 && total(rows, \.smallRaised) == 23236)
        #expect(total(rows, \.forcedDrops) == 5337 && total(rows, \.forcedRaises) == 23236)
        #expect(total(rows, \.smallOnAFreeColumn) == 0)

        // The cuts that keep more than 99% of their violation, more than 50%, and none, with
        // what is lost in all and the largest share of a cut, which is above 1 where more
        // than the violation is taken. First for the rule of row CUT-05.14, where a
        // coefficient with one infinite bound takes the way that is left; then with a
        // coefficient that can only be raised left as it is:
        //
        //              cuts   rule: >99%  >50%  none     lost  largest   left: >99%  >50%  none     lost
        //   afiro        13          13    13     0   0.0160    0.0073          13    13     0   0
        //   sc50a        41          39    41     0   0.1780    0.027           41    41     0   0
        //   sc50b        31          25    31     0   0.2506    0.033           31    31     0   0
        //   sc105        85          24    85     0   3.781     0.44            85    85     0   0
        //   kb2          23           3    19     4  21.18     10.7             13    23     0   0.3319
        //   adlittle     39          28    37     0   1.767     0.71            33    37     0   1.199
        //   blend        53          46    53     0   0.3171    0.065           53    53     0   0.005247
        //   share2b      39          16    38     0   1.866     0.61            39    39     0   0.005503
        //   stocfor1     60          37    53     6  54.14     25.2             60    60     0   0.009502
        //   scagr7       81          17    74     4  25.89      5.31            22    79     1   4.395
        //   beaconfd     52          28    52     0   0.6240    0.032           52    52     0   0
        //   israel       59           1    20    32 409.5      64.8             54    59     0   0.1713
        //   degen2       44          44    44     0   0.0401    0.0016          44    44     0   0.01144
        //   all         620         321   560    46 519.5                      540   616     1   6.129
        //
        // By the rule 46 cuts are lost and 299 lose more than 1%: the raises take 513.40 and
        // the drops 6.129. With the raises left, what is lost is what the drops take: 80
        // cuts lose more than 1% to them and one all of it (scagr7, the row of column 69,
        // 1.238). With a coefficient that can only be dropped left as well, nothing is taken
        // of any cut.
        func three(_ after: (SettledRow) -> Double) -> [[Int]] { names.indices.map { kept(ofProblem($0), after) } }
        func lost(_ after: (SettledRow) -> Double) -> [Double] {
            names.indices.map { k in ofProblem(k).reduce(0) { $0 + ($1.before - after($1)) } }
        }
        /// Equal to 1e-3 relative; where the number recorded is 0, below 1e-9.
        func matches(_ measured: [Double], _ recorded: [Double]) -> Bool {
            zip(measured, recorded).allSatisfy { $1 == 0 ? abs($0) < 1e-9 : close($0, $1) } && measured.count == recorded.count
        }
        #expect(kept(rows) { $0.after } == [620, 620, 0])
        #expect(
            three { $0.afterTheRule } == [
                [13, 13, 0], [39, 41, 0], [25, 31, 0], [24, 85, 0], [3, 19, 4], [28, 37, 0], [46, 53, 0], [16, 38, 0],
                [37, 53, 6], [17, 74, 4], [28, 52, 0], [1, 20, 32], [44, 44, 0],
            ])
        #expect(
            three { $0.afterLeavingRaises } == [
                [13, 13, 0], [41, 41, 0], [31, 31, 0], [85, 85, 0], [13, 23, 0], [33, 37, 0], [53, 53, 0], [39, 39, 0],
                [60, 60, 0], [22, 79, 1], [52, 52, 0], [54, 59, 0], [44, 44, 0],
            ])
        #expect(kept(rows) { $0.afterTheRule } == [321, 560, 46])
        #expect(kept(rows) { $0.afterLeavingRaises } == [540, 616, 1])
        #expect(kept(rows) { $0.afterLeavingBoth } == [620, 620, 0])
        #expect(
            matches(
                lost { $0.afterTheRule },
                [
                    0.0159826, 0.177957, 0.250564, 3.78056, 21.184, 1.76711, 0.317101, 1.86646, 54.1418, 25.89, 0.623951,
                    409.476, 0.040095,
                ]))
        #expect(
            matches(
                lost { $0.afterLeavingRaises },
                [0, 0, 0, 0, 0.331936, 1.19917, 0.00524661, 0.00550256, 0.00950226, 4.39525, 0, 0.171313, 0.011442]))
        #expect(matches(lost { $0.afterLeavingBoth }, [Double](repeating: 0, count: names.count)))
        let largestShare: [Double] = [
            0.00728514, 0.027382, 0.0326628, 0.44092, 10.6927, 0.709511, 0.0650476, 0.605175, 25.2017, 5.31138, 0.0322172,
            64.7975, 0.0015788,
        ]
        for k in names.indices {
            let shares = ofProblem(k).map { ($0.before - $0.afterTheRule) / $0.before }
            #expect(close(try #require(shares.max()), largestShare[k]), "\(names[k])")
        }
        #expect(close(total(rows, \.toSmallRaises), 513.402) && close(total(rows, \.toSmallDrops), 6.12936))
        #expect(rows.count { $0.before - $0.afterTheRule > 0.01 * $0.before } == 299)
        #expect(rows.count { $0.toSmallDrops > 0.01 * $0.before } == 80)
        let dearestDrop = try #require(rows.max { $0.toSmallDrops < $1.toSmallDrops })
        #expect(names[dearestDrop.problem] == "scagr7" && dearestDrop.column == 69 && close(dearestDrop.toSmallDrops, 1.23811))
        #expect(dearestDrop.afterLeavingRaises <= 0)

        // Beside the preview: 215 of the 620 cuts have more coefficients left after the rule
        // than §6.7 allows a cut, max(100, n / 2), and would be rejected for that whatever
        // becomes of their small coefficients: 2 of stocfor1, 72 of scagr7, 43 of beaconfd,
        // 54 of israel and the 44 of degen2.
        #expect(perProblem(\.isTooDense) == [0, 0, 0, 0, 0, 0, 0, 0, 2, 72, 43, 54, 44])
    }
}

// MARK: - Gomory: the two claims at the level of the cut's row (CUT-05.16)

extension CutTests {
    /// Whether `x` is a point of `lp`: every column within its bounds, and every row within
    /// its sides to the rounding of evaluating it (the activity from a sum twice as precise,
    /// allowed 4 units in the last place of the sum of its products' magnitudes).
    private func isAPoint(of lp: CompiledLP, _ x: [Double]) -> Bool {
        var pairs = [[(Double, Double)]](repeating: [], count: lp.m)
        var magnitude = [Double](repeating: 0, count: lp.m)
        for k in 0..<lp.n {
            guard x[k] >= lp.xl[k], x[k] <= lp.xu[k] else { return false }
            for p in lp.a.range(ofColumn: k) {
                let i = Int(lp.a.rowIndex[p])
                pairs[i].append((lp.a.values[p], x[k]))
                magnitude[i] += abs(lp.a.values[p] * x[k])
            }
        }
        return (0..<lp.m).allSatisfy { i in
            let allowance = 0x1p-50 * magnitude[i]
            return compensatedDot(pairs[i] + [(-1, lp.rl[i])]) >= -allowance
                && compensatedDot(pairs[i] + [(-1, lp.ru[i])]) <= allowance
        }
    }

    /// What a cut has to spare at `x`: `Σ γ_j·t_j − (1 − relaxation)`, every product and the
    /// right-hand side in one sum twice as precise. Negative where the cut is violated. For
    /// a cut whose terms are all on structural columns; `nil` otherwise.
    private func spare(of cut: GomoryCuts.GomoryRow, lp: CompiledLP, at x: [Double]) -> Double? {
        guard cut.terms.allSatisfy({ Int($0.column) < lp.n }) else { return nil }
        var pairs: [(Double, Double)] = [(-1, 1), (1, cut.relaxation)]
        for term in cut.terms {
            let sign: Double = term.atUpper ? -1 : 1
            pairs.append((sign * term.gamma, x[Int(term.column)]))
            pairs.append((-sign * term.gamma, term.bound))
        }
        return compensatedDot(pairs)
    }

    @Test func aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds() async throws {
        // Healthy input is not refused. The 30 solved LPs of
        // `tableauRowsMatchTheDenseComputation`, every structural column flagged integer,
        // each with the bounds of its basic structural columns widened to [−1e9, 1e9]: the
        // point and the statuses stay valid, the matrix and so the product's own
        // factorization are the same, and the rounding of a good solve, some 1e-16 on a basic
        // column, now weighs 1e-7 in the right-hand side of a row. Every basic structural
        // column gives a cut unless its fraction is outside [0.01, 0.99], and what the cut is
        // relaxed by, `valueError / min(f₀, 1 − f₀) + dropped`, stays below 1e-3.
        var (cuts, noFraction, largest) = (0, 0, 0.0)
        for solved in try await solvedLPs(30, seed: 0x7AB4) {
            let (n, m) = (solved.lp.n, solved.lp.m)
            var (xl, xu) = (solved.lp.xl, solved.lp.xu)
            for j in 0..<n where solved.basis.status[j] == .basic {
                try #require(abs(solved.x[j]) <= 1e9, "column \(j) at \(solved.x[j])")
                (xl[j], xu[j]) = (-1e9, 1e9)
            }
            let lp = solved.lp.withColumnBounds(xl: xl, xu: xu)
            let tableau = try Tableau(lp: lp, basis: solved.basis, x: solved.x)
            let integer = [Bool](repeating: true, count: n) + [Bool](repeating: false, count: m)
            for column in tableau.basic where Int(column) < n {
                let row = tableau.row(ofBasicColumn: Int(column))
                switch GomoryCuts.gomoryRow(row, lp: lp, basis: solved.basis, x: solved.x, integer: integer) {
                case .success(let cut):
                    cuts += 1
                    let relaxed = relaxation(of: cut)
                    #expect(relaxed < 1e-3 && cut.relaxation == relaxed, "column \(column): \(relaxed)")
                    largest = max(largest, relaxed)
                case .failure(let reason):
                    noFraction += 1
                    #expect(reason == .fraction, "column \(column): \(reason)")
                }
            }
        }
        // Measured: 80 cuts, 10 rows refused for their fraction and none for anything else;
        // the largest relaxation is 1.2e-4 (1.5e-4 before the row was scaled to its own
        // column: none of the 90 rows has an own entry of exactly 1).
        #expect(cuts >= 50 && largest > 0, "\(cuts) cuts, \(noFraction) without a fraction, at most \(largest)")

        // The model of CUT-05.10 with x₁, basic at 0, in [−1e9, 1e9], [−1e12, 1e12] and
        // [−1e15, 1e15]: its entry in the row of x₀ is 2⁻⁵⁴, the rounding of a correct solve.
        // (The first design refused the row at 1e9 by its first filter and at 1e15 by its
        // second.) The row gives a cut each time: the term of x₁ is dropped, and the
        // right-hand side is lowered by what that costs.
        let lpPoint: [Double] = [2.5, 0, 0, 0, 0]
        for (bound, least) in [(1e9, 1 - 3e-7), (1e12, 1 - 3e-4), (1e15, 0.80)] {
            let (lp, basis, tableau) = try modelOfTheElimination(x1: (-bound, bound))
            let cut = try GomoryCuts.gomoryRow(tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: lpPoint).get()
            let rightHandSide = 1 - cut.relaxation
            // Measured: 0.99999978, 0.99978 and 0.80014.
            #expect(rightHandSide > least && rightHandSide < 1, "±\(bound): \(rightHandSide)")
            // The LP point violates it by the whole right-hand side.
            let atTheLPPoint = try #require(spare(of: cut, lp: lp, at: lpPoint))
            #expect(-atTheLPPoint == rightHandSide, "±\(bound): \(atTheLPPoint)")
            // It holds at every feasible integer point of the grid x₀ and x₂ ∈ 0…10,
            // x₄ ∈ {0, 0.25, …, 10}, with x₁ and x₃ from the rows.
            var points = 0
            for x0 in 0...10 {
                for x2 in 0...10 {
                    for quarters in 0...40 {
                        let x4 = 0.25 * Double(quarters)
                        let x1 = 2.5 - Double(x0) - 0.25 * Double(x2) - x4
                        let point = [Double(x0), x1, Double(x2), 3 * x1, x4]
                        guard isAPoint(of: lp, point) else { continue }
                        points += 1
                        let spare = try #require(spare(of: cut, lp: lp, at: point))
                        #expect(spare >= 0, "±\(bound), \(point): \(spare)")
                    }
                }
            }
            #expect(points == 100, "±\(bound)")
        }
    }

    @Test func theRowOfASolveThatIsOffStillGivesAValidCut() throws {
        // The defect of the first design, repaired. The model of CUT-05.8: the solve is off
        // by 1e-12 in one entry, and the row of x₀ has what that gives on the basic column x₁
        // as a term. A cut comes of it.
        let (lp, basis, tableau) = try modelWithASolveThatIsOff()
        let lpPoint: [Double] = [2.5, 0, 0, 0]
        let cut = try GomoryCuts.gomoryRow(tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: lpPoint).get()
        #expect(cut.relaxation == relaxation(of: cut) && cut.relaxation < 1e-5)
        // It holds at each of the 13 feasible integer points of the grid, with 5.0e-6 to
        // spare at the least, and the LP point violates it by 0.999996.
        let points = pointsOfTheModelWithASolveThatIsOff()
        try #require(points.count == 13)
        var least = Double.infinity
        for point in points {
            try #require(isAPoint(of: lp, point), "\(point)")
            let spare = try #require(spare(of: cut, lp: lp, at: point))
            #expect(spare >= 0, "\(point): \(spare)")
            least = min(least, spare)
        }
        #expect(abs(least - 5.0e-6) <= 5.0e-6 * 1e-2, "\(least)")
        let atTheLPPoint = try #require(spare(of: cut, lp: lp, at: lpPoint))
        #expect(abs(-atTheLPPoint - 0.999996) <= 1e-6, "\(atTheLPPoint)")
    }

    @Test func theGapOfTheFirstDesignIsClosed() throws {
        // The model of CUT-05.13, with the product's own factorization: the row of x₀ is
        // x₀ + 2⁻⁵⁴·x₁ + 0.25·x₂ + x₃ = 2.5, and at a feasible point x₁ is K·x₃ / 3. The first
        // design had no term for the basic column x₁: its cut is that of the same row without
        // the entry, 0.5·x₂ + 2·x₃ ≥ 1. At the feasible integer point with x₀ = 2 and x₂ = 0,
        // x₃ is 0.5 / (1 + δ) with δ = 2⁻⁵⁴·K / 3, and that cut is violated by δ / (1 + δ):
        // 1/12582913 = 7.9e-8 at K = 2³² and 1/49153 = 2.03e-5 at K = 2⁴⁰
        // (`verification/lean/CutAccounting.lean`, S3).
        let gaps: [(K: Double, gap: Double)] = [(0x1p32, 1.0 / 12_582_913), (0x1p40, 1.0 / 49_153)]
        for (K, gap) in gaps {
            let (lp, basis, tableau, origin) = try modelWithANoiseTermOnX1(K: K)
            let row = tableau.row(ofBasicColumn: 0)
            #expect(onColumn(1, of: row) == [0x1p-54, 0, 0] && onColumn(3, of: row) == [1, 0, 0], "K = \(K)")
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: origin).get()
            var rowOfTheFirstDesign = row
            rowOfTheFirstDesign.structural.removeAll { $0.column == 1 }
            let first = try GomoryCuts.gomoryRow(rowOfTheFirstDesign, lp: lp, basis: basis, x: origin).get()
            #expect(first.terms.map(\.column) == [2, 3] && first.terms.map(\.gamma) == [0.5, 2], "K = \(K)")
            #expect(first.fraction == 0.5 && first.relaxation == 0, "K = \(K)")
            // Every feasible integer point of the grid x₀ and x₂ ∈ 0…10, x₃ and x₁ from the rows.
            let delta = 0x1p-54 * K / 3
            var (points, largestOfTheFirst) = (0, -Double.infinity)
            for x0 in 0...10 {
                for x2 in 0...10 {
                    let x3 = (2.5 - Double(x0) - 0.25 * Double(x2)) / (1 + delta)
                    guard x3 >= 0 else { continue }
                    let point = [Double(x0), K * x3 / 3, Double(x2), x3]
                    try #require(isAPoint(of: lp, point), "K = \(K): \(point)")
                    points += 1
                    let spare = try #require(spare(of: cut, lp: lp, at: point))
                    #expect(spare >= -1e-12, "K = \(K), \(point): \(spare)")
                    largestOfTheFirst = max(largestOfTheFirst, -(try #require(self.spare(of: first, lp: lp, at: point))))
                }
            }
            #expect(points == 21, "K = \(K)")
            #expect(abs(largestOfTheFirst - gap) <= gap * 1e-2, "K = \(K): \(largestOfTheFirst)")
        }
    }

    @Test func aNoiseTermOnAColumnWithoutAFarBoundKeepsItsCut() throws {
        // The model of CUT-05.10 with x₁ in [−1e9, 1e9] and one more nonbasic column, x₅ in
        // [0, +∞) at lower: continuous with the entries (1, 3), whose entry in the row of x₀
        // is 1 − 3·fl(1/3) = 2⁻⁵⁴, or integer with (0, 3), whose entry is −3·fl(1/3), an integer
        // to 2⁻⁵⁴. Its γ is some 1e-16, far below the floor, and the column has no range to
        // pay for dropping it. The row gives a cut all the same, and the term keeps its own
        // γ: a small term on a structural column without a range is left to §6.7.
        let third = 1.0 / 3
        for (isInteger, inRow0) in [(false, 1.0), (true, 0.0)] {
            let lp = denseMIP(
                c: [1, 1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 1, inRow0], [0, 3, 0, -1, 0, 3]], rl: [2.5, 0], ru: [2.5, 0],
                xl: [0, -1e9, 0, 0, 0, 0], xu: [10, 1e9, 10, 1e9, 10, .infinity], integer: isInteger ? [0, 2, 5] : [0, 2])
            let basis = Basis(
                status: [.basic, .basic, .atLower, .atLower, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
            let x: [Double] = [2.5, 0, 0, 0, 0, 0]
            let tableau = try Tableau(lp: lp, basis: basis, x: x)
            try #require(tableau.rho(position: 0) == [1, -third])
            let row = tableau.row(ofBasicColumn: 0)
            #expect(onColumn(5, of: row) == (isInteger ? [-1, 0x1p-54, 0] : [0x1p-54, 0, 0]), "integer: \(isInteger)")
            let every = try cutWithEveryTerm(row, lp: lp, basis: basis, x: x).get()
            let own = try #require(every.terms.first { $0.column == 5 }, "integer: \(isInteger)")
            let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x).get()
            let kept = try #require(cut.terms.first { $0.column == 5 }, "integer: \(isInteger)")
            let floor = GomoryCuts.termFloor * cut.terms.reduce(0) { max($0, $1.gamma) }
            #expect(kept.gamma == own.gamma && !kept.atUpper && kept.bound == 0, "integer: \(isInteger)")
            #expect(kept.gamma >= 0x1p-54 && kept.gamma <= 0x1p-52 && kept.gamma < floor, "integer: \(isInteger): \(kept.gamma)")
        }
    }
}

// MARK: - Gomory: the row scaled to its own column (closing review of CUT-05, finding 1)

extension CutTests {
    /// A row built by hand for the scaling, of a problem with three structural columns and two
    /// rows: `own` on column 0 (none when `nil`), x₁ with (0.375, 2⁻⁶⁰, 2⁻⁷⁰), x₂ with `onX2`,
    /// and the logicals of rows 0 and 1 with (−0.75, 0, 0) and (0.25, 2⁻⁵⁶, 2⁻⁸⁰). The row's
    /// basic column is column 0 unless `basicColumn` says another (3 + i is the logical of
    /// row i).
    private func rowToScale(
        own: (Double, Double, Double)?, onX2: (Double, Double, Double) = (-2.5, 0, 0), basicColumn: Int32 = 0
    ) -> Tableau.Row {
        var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = []
        if let own { structural.append((0, own.0, own.1, own.2)) }
        structural += [(1, 0.375, 0x1p-60, 0x1p-70), (2, onX2.0, onX2.1, onX2.2)]
        return Tableau.Row(
            structural: structural, logical: [(0, -0.75, 0, 0), (1, 0.25, 0x1p-56, 0x1p-80)], basicColumn: basicColumn,
            value: 2.5)
    }

    /// `GomoryCuts.scaledToOwnColumn` of a row of a problem with `n` structural columns: the
    /// scaled row, or `nil` where the row is to be used as it came.
    private func scaled(_ row: Tableau.Row, n: Int = 3) -> Tableau.Row? {
        GomoryCuts.scaledToOwnColumn(row, structuralColumns: n)
    }

    /// The model of closing finding 1, `3·x₀ + x₁ = 7.5` with x₁ in [0, 10] at 0 and x₀ an
    /// integer basic at 2.5, in [`lower`, +∞): free when nothing is given. Its logical is fixed.
    private func oneRowOfAnIntegerColumn(lower: Double = -.infinity) -> (lp: CompiledLP, basis: Basis, x: [Double]) {
        let lp = denseMIP(
            c: [1, 1], rows: [[3, 1]], rl: [7.5], ru: [7.5], xl: [lower, 0], xu: [.infinity, 10], integer: [0])
        return (lp, Basis(status: [.basic, .atLower, .fixed], basic: [0]), [2.5, 0])
    }

    @Test func aRowIsScaledOnlyWhereItsOwnEntryIsKnownAndIsNotOne() throws {
        let (inf, nan) = (Double.infinity, Double.nan)
        /// Whether the scaling answers `nil`: the row is to be used as it came.
        func isUnchanged(_ row: Tableau.Row) -> Bool { scaled(row) == nil }
        // The row has no entry on its own column; its own entry is exactly (1, 0, 0).
        #expect(isUnchanged(rowToScale(own: nil)))
        #expect(isUnchanged(rowToScale(own: (1, 0, 0))))
        // The own column is the logical of row 2 (column 5), which has no entry: the entry on
        // column 0 is not the own one, whatever it is.
        #expect(isUnchanged(rowToScale(own: (1, -0x1p-54, 0), basicColumn: 5)))
        // An own entry that cannot be told from 0: L = |v| − |l| − e, downward, is not above
        // 0 (N3_own_entry_nonzero asks 0 < L ≤ |A| − e). Below 0, at 0 exactly, and an entry
        // of 0 with an error.
        for own in [(0x1p-60, 0, 0x1p-59), (0x1p-60, 0, 0x1p-60), (0x1p-60, -0x1p-61, 0x1p-61), (0, 0, 0x1p-60)] {
            #expect(isUnchanged(rowToScale(own: own)), "\(own)")
        }
        // A number of the own entry that is not finite.
        for own in [(nan, 0, 0), (inf, 0, 0), (-inf, 0, 0), (1, nan, 0), (1, -inf, 0), (1, 0, nan), (1, 0, inf)] {
            #expect(isUnchanged(rowToScale(own: own)), "\(own)")
        }
        // A result that would not be finite: x₂ = 2¹⁰⁰ over an own entry of 2⁻¹⁰⁰⁰ is 2¹¹⁰⁰,
        // and an error of 1e308 over L = 0.5 (the own entry (1, 0, 0.5)) is 2e308.
        #expect(isUnchanged(rowToScale(own: (0x1p-1000, 0, 0), onX2: (0x1p100, 0, 0))))
        #expect(isUnchanged(rowToScale(own: (1, 0, 0.5), onX2: (1, 0, 1e308))))
        // An error below 0, which bounds nothing, on the own entry or on another: the row is
        // one that `shifted` refuses as `.notFinite`, and it must see it as it came.
        #expect(isUnchanged(rowToScale(own: (1, -0x1p-54, -0x1p-60))))
        #expect(isUnchanged(rowToScale(own: (1, -0x1p-54, 0), onX2: (-2.5, 0, -0x1p-60))))
        // An error of −0 is not below 0: that row is scaled.
        #expect(isUnchanged(rowToScale(own: (1, -0x1p-54, 0), onX2: (-2.5, 0, -0.0))) == false)

        // The same rows with an own entry that is known and is not 1 are scaled: the cases
        // above are left as they are for what they are, and the function does something.
        for own in [(1, -0x1p-54, 0), (0x1p-60, 0, 0x1p-61), (0x1p-1000, 0, 0), (1, 0, 0.5)] {
            let result = try #require(scaled(rowToScale(own: own)), "\(own)")
            #expect(onColumn(0, of: result) == [1, 0, 0] && !same(result, rowToScale(own: own)), "\(own)")
        }
    }

    @Test func theRowOfTheOneRowModelIsScaledByHand() throws {
        // The model of closing finding 1 (N5 of `verification/lean/GomoryOwnColumn.lean`). ρ is
        // t = fl(1/3) = 6004799503160661·2⁻⁵⁴, and 3t = 1 − 2⁻⁵⁴ exactly (`N5_own_entry`): the
        // own entry is (1, −2⁻⁵⁴, 0), x₁ has (t, 0, 0) and the logical (−t, 0, 0).
        let t = 1.0 / 3
        let (lp, basis, x) = oneRowOfAnIntegerColumn()
        let row = try Tableau(lp: lp, basis: basis, x: x).row(ofBasicColumn: 0)
        #expect((-1).addingProduct(t, 3) == -0x1p-54)
        try #require(onColumn(0, of: row) == [1, -0x1p-54, 0] && onColumn(1, of: row) == [t, 0, 0])
        try #require(onLogical(0, of: row) == [-t, 0, 0])
        let result = try #require(scaled(row, n: 2))
        // The own column: (1, 0, 0), the exact entry of the row of ρ / α₀ (`N2_own_entry_is_one`).
        #expect(onColumn(0, of: result) == [1, 0, 0])
        // x₁, by hand. A = v + l = 1 − 2⁻⁵⁴ and e = 0. L = |v| − |l| − e downward: 1 − 2⁻⁵⁴
        // lies halfway between two doubles, and L is the lower, 1 − 2⁻⁵³.
        // C: c₁ = fl(t / 1) = t. The residual t + 0 − t·1 − t·(−2⁻⁵⁴) = t·2⁻⁵⁴ is measured
        // exactly (t·1 is t, and t·2⁻⁵⁴ a power of two times t), and c₂ = fl(t·2⁻⁵⁴ / 1) =
        // t·2⁻⁵⁴. The pair (t, t·2⁻⁵⁴) is in order: t·2⁻⁵⁴ is a third of a unit in the last
        // place of t, and t + t·2⁻⁵⁴ rounds to t. C = t·(1 + 2⁻⁵⁴) = (1 − 2⁻⁵⁴)(1 + 2⁻⁵⁴)/3
        // = (1 − 2⁻¹⁰⁸)/3.
        // E: R̂ = t − C·(1 − 2⁻⁵⁴) = t − t·(1 − 2⁻¹⁰⁸) = t·2⁻¹⁰⁸, measured exactly again
        // (the four products are t, −t·2⁻⁵⁴, t·2⁻⁵⁴ and t·2⁻¹⁰⁸): |R̂| = t·2⁻¹⁰⁸, r = 0, and
        // |C|·e = 0. E = t·2⁻¹⁰⁸ / (1 − 2⁻⁵³), upward: the quotient rounds to
        // (t + 2⁻⁵⁴)·2⁻¹⁰⁸ = 0x1.5555555555556p-110, which is above the exact one (the
        // remainder is below 0), so it stays. 3·(t + 2⁻⁵⁴) = 1 + 2⁻⁵³: E = (1 + 2⁻⁵³)·2⁻¹⁰⁸/3.
        // The check: the exact quotient α₁/α₀ is t/(3t) = 1/3, and
        // |1/3 − C| = 2⁻¹⁰⁸/3 = 1.0271626370065257e-33 ≤ E = (1 + 2⁻⁵³)·2⁻¹⁰⁸/3, by 2⁻¹⁶¹/3:
        // E is the smallest double that holds the bound of `N3_measured` here.
        let E = 0x1.5555555555556p-110
        #expect(t + t * 0x1p-54 == t && (-1).addingProduct(3, E * 0x1p108) == 0x1p-53)
        #expect(onColumn(1, of: result) == [t, t * 0x1p-54, E])
        // The logical, −t: the same numbers with the sign turned (`N1_scaled_logical`).
        #expect(onLogical(0, of: result) == [-t, -t * 0x1p-54, E])
        // The columns and the rows, their order, the basic column and the value are kept.
        #expect(result.structural.map(\.column) == [0, 1] && result.logical.map(\.row) == [0])
        #expect(result.basicColumn == 0 && result.value == 2.5)
    }

    @Test func anExactScalingMovesEveryEntryExactly() throws {
        // With the own entry −1, 2 or 0.5 (and no low part, no error) every quotient and every
        // residual is exact, R̂ = 0 and L = |v|: each entry and each low part is multiplied by
        // 1/v and each error divided by |v|, bit for bit. −1 turns every sign and keeps every
        // error.
        for (v, inverse) in [(-1.0, -1.0), (2, 0.5), (0.5, 2)] {
            let result = try #require(scaled(rowToScale(own: (v, 0, 0))), "\(v)")
            #expect(onColumn(0, of: result) == [1, 0, 0], "\(v)")
            #expect(onColumn(1, of: result) == [0.375 * inverse, 0x1p-60 * inverse, 0x1p-70 * abs(inverse)], "\(v)")
            #expect(onColumn(2, of: result) == [-2.5 * inverse, 0, 0], "\(v)")
            #expect(onLogical(0, of: result) == [-0.75 * inverse, 0, 0], "\(v)")
            #expect(onLogical(1, of: result) == [0.25 * inverse, 0x1p-56 * inverse, 0x1p-80 * abs(inverse)], "\(v)")
            #expect(result.structural.map(\.column) == [0, 1, 2] && result.logical.map(\.row) == [0, 1], "\(v)")
        }
    }

    @Test func anOwnEntryWithAnErrorWidensEveryOtherEntry() throws {
        // The own entry (1, 0, 0.25): the exact one is anywhere in [0.75, 1.25], and
        // L = 1 − 0 − 0.25 = 0.75. x₁ = (3, 0, 0): C = 3 with no residual, and the error is
        // |C|·e / L = 3·0.25 / 0.75 = 1, exactly. It is tight: at α₀ = 0.75 the exact
        // quotient is 4. x₂ = (3, 0, 0.375) adds its own error over L: (0.375 + 0.75) / 0.75 =
        // 1.5. The logical (−3, 0, 0) is scaled like x₁.
        let row = Tableau.Row(
            structural: [(0, 1, 0, 0.25), (1, 3, 0, 0), (2, 3, 0, 0.375)], logical: [(0, -3, 0, 0)], basicColumn: 0,
            value: 2.5)
        let result = try #require(scaled(row))
        #expect(onColumn(0, of: result) == [1, 0, 0])
        #expect(onColumn(1, of: result) == [3, 0, 1] && onColumn(2, of: result) == [3, 0, 1.5])
        #expect(onLogical(0, of: result) == [-3, 0, 1])
        // At the size of a rounding: the own entry (1, 0, 2⁻⁶⁰) and x₁ = (0.5, 0, 0). L is
        // 1 − 2⁻⁶⁰ downward, 1 − 2⁻⁵³; |C|·e = 2⁻⁶¹; 2⁻⁶¹ / (1 − 2⁻⁵³) = 2⁻⁶¹·(1 + 2⁻⁵³ + 2⁻¹⁰⁶ + …)
        // lies above the midpoint of 2⁻⁶¹ and the next double, and rounds to the next double,
        // (1 + 2⁻⁵²)·2⁻⁶¹, which is above the quotient and stays. The exact 0.5 / α₀ − 0.5 is at
        // most 2⁻⁶¹ / (1 − 2⁻⁶⁰), below it.
        let small = try #require(scaled(
            Tableau.Row(structural: [(0, 1, 0, 0x1p-60), (1, 0.5, 0, 0)], logical: [], basicColumn: 0, value: 0)))
        #expect(onColumn(1, of: small) == [0.5, 0, 0x1.0000000000001p-61])
    }

    @Test func aZeroWithAnErrorAndTheRowOfALogicalAreScaledLikeAnyOther() throws {
        // An entry (0, 0, 2⁻⁶⁰) beside the own entry (1, −2⁻⁵⁴, 0): its exact coefficient is within
        // 2⁻⁶⁰ of 0, and after the scaling within 2⁻⁶⁰ / L of 0 (a column whose entry is 0 keeps
        // it, `N2_zero_stays_zero`; its error grows by 1 / L). C = 0, R̂ = 0, and E is
        // 2⁻⁶⁰ / (1 − 2⁻⁵³) upward, (1 + 2⁻⁵²)·2⁻⁶⁰.
        let zero = try #require(scaled(
            Tableau.Row(structural: [(0, 1, -0x1p-54, 0), (2, 0, 0, 0x1p-60)], logical: [], basicColumn: 0, value: 0)))
        #expect(onColumn(0, of: zero) == [1, 0, 0] && onColumn(2, of: zero) == [0, 0, 0x1.0000000000001p-60])
        // The row of a basic logical: column 4 of a problem with 3 structural columns is the
        // logical of row 1, found by its row, and its entry 0.5 becomes 1. Every other entry,
        // structural or logical, is doubled with its error.
        let ofALogical = Tableau.Row(
            structural: [(0, 0.375, 0, 0), (2, -2.5, 0, 0x1p-70)], logical: [(0, -0.75, 0, 0), (1, 0.5, 0, 0)],
            basicColumn: 4, value: 1)
        let result = try #require(scaled(ofALogical))
        #expect(onLogical(1, of: result) == [1, 0, 0] && onLogical(0, of: result) == [-1.5, 0, 0])
        #expect(onColumn(0, of: result) == [0.75, 0, 0] && onColumn(2, of: result) == [-5, 0, 0x1p-69])
        // In a problem with 5 structural columns, column 4 is structural and has no entry: the
        // row is to be used as it came.
        #expect(scaled(ofALogical, n: 5) == nil)
    }

    // The bound E of a scaled entry, operation by operation: each of the three tests below
    // fails where one operation of E is taken out (the mutants F6, F7 and F8 of the review of
    // fix cycle 1), on an input where that operation decides E.

    @Test func theErrorOfTheMeasuredResidualIsInTheBound() throws {
        // The own entry (0.75, 3·2⁻⁵⁶, 0), A = 0.75 + 3·2⁻⁵⁶, and x₁ = (1, 0, 0): the exact
        // coefficient after the scaling is 1 / A. q = fl(1 / 0.75) = fl(4/3) = (4 − 2⁻⁵²) / 3.
        // The residual 1 − q·A = 1 − (1 − 2⁻⁵⁴) − (2⁻⁵⁴ − 2⁻¹⁰⁸) = 2⁻¹⁰⁸, exactly. Measured: the
        // product q·0.75 is 1 − 2⁻⁵⁴ (to nearest 1, the remainder 2⁻⁵⁴ into the low part) and
        // q·3·2⁻⁵⁶ is 2⁻⁵⁴ − 2⁻¹⁰⁸ (to nearest 2⁻⁵⁴, the remainder 2⁻¹⁰⁸); the low part
        // 2⁻⁵⁴ + 2⁻¹⁰⁸ rounds to 2⁻⁵⁴ and loses 2⁻¹⁰⁸, and the pair cancels to (0, 0) with the
        // error r = 2⁻¹⁰⁸. So c₂ = 0 and C = (q, 0); the residual of that C is the same pair
        // with the same r. L = 0.75 − 3·2⁻⁵⁶ downward = 0.75 − 2⁻⁵³. E = r / L upward =
        // 0x1.5555555555557p-108, and the exact |1/A − q| = 2⁻¹⁰⁸ / A = 4.1e-33 is below it.
        // Without r the error would be 0: the entry would claim that 1 / A is q.
        let row = Tableau.Row(
            structural: [(0, 0.75, 3 * 0x1p-56, 0), (1, 1, 0, 0)], logical: [], basicColumn: 0, value: 0)
        let result = try #require(scaled(row, n: 2))
        let q = 1 / 0.75
        #expect((-4).addingProduct(3, q) == -0x1p-52, "3q = 4 − 2⁻⁵²")
        #expect(onColumn(1, of: result) == [q, 0, 0x1.5555555555557p-108])
    }

    @Test func theLowPartOfTheMeasuredResidualIsInTheBound() throws {
        // The own entry (7, −2⁻⁵³, 0), A = 7 − 2⁻⁵³, and x₁ = (7, 0, 0): the exact coefficient
        // after the scaling is 7 / A. s = fl(1/7) = 0x1.2492492492492p-3 and 7s = 1 − 2⁻⁵⁴.
        // c₁ = 1; the residual 7 − 7 + 2⁻⁵³ = 2⁻⁵³, exactly; c₂ = fl(2⁻⁵³ / 7) = s·2⁻⁵³; C =
        // (1, s·2⁻⁵³). R̂ = 7 − C·A = 2⁻⁵³·(1 − 7s) + s·2⁻¹⁰⁶ = 2⁻¹⁰⁷·(1 + 2s), and 1 + 2s needs
        // 54 bits: the pair (0x1.4924924924924p-107, 2⁻¹⁶⁰), measured exactly (r = 0). L =
        // 7 − 2⁻⁵³ downward = 7 − 2⁻⁵⁰. |R̂| upward is the double above the value,
        // 0x1.4924924924925p-107, and E = that / L upward = 0x1.7829cbc14e5e2p-110. Without
        // the low part, R̂.value / L upward is 0x1.7829cbc14e5e1p-110, below (|R̂| + r) / L, the
        // bound of `N3_measured`.
        let row = Tableau.Row(
            structural: [(0, 7, -0x1p-53, 0), (1, 7, 0, 0)], logical: [], basicColumn: 0, value: 0)
        let result = try #require(scaled(row, n: 2))
        let s = 1.0 / 7
        #expect((-1).addingProduct(7, s) == -0x1p-54, "7s = 1 − 2⁻⁵⁴")
        #expect(onColumn(1, of: result) == [1, s * 0x1p-53, 0x1.7829cbc14e5e2p-110])
    }

    @Test func theBoundIsDividedByLUpward() throws {
        // The own entry (3, 0, 0) and x₁ = (0, 0, 1): the exact coefficient of x₁ is anywhere
        // in [−1, 1], and after the scaling in [−1/3, 1/3]. C = 0, R̂ = 0, r = 0 and |C|·e = 0:
        // the numerator is 1 and L = 3. fl(1/3) = 0x1.5555555555555p-2 is below 1/3; upward
        // the quotient is the next double, 0x1.5555555555556p-2. To nearest the stored error
        // would be below 1/3, which the exact coefficient reaches.
        let row = Tableau.Row(structural: [(0, 3, 0, 0), (1, 0, 0, 1)], logical: [], basicColumn: 0, value: 0)
        let result = try #require(scaled(row, n: 2))
        #expect((1.0).addingProduct(-3, 1.0 / 3) > 0, "fl(1/3) is below 1/3")
        #expect(onColumn(1, of: result) == [0, 0, 0x1.5555555555556p-2])
    }

    /// What the scaling does to the row of every basic column of `problems`, per problem:
    /// the rows, those whose own entry is not exactly (1, 0, 0) (of structural and of logical
    /// columns), those left as they are for their own entry (no entry, a number not finite, or
    /// L not above 0) and those left as they are for a result that is not finite. Checks the
    /// rows on the way: a row that is scaled has (1, 0, 0) on its own column, the columns and
    /// the rows it had in their order, and each entry within 1e-9 of `entry / own entry` in
    /// plain doubles.
    private func scaledRows(
        of problems: [SolvedLP]
    ) throws -> [(rows: Int, notOne: Int, ofLogicals: Int, ownEntryLeft: Int, resultLeft: Int)] {
        var counts: [(rows: Int, notOne: Int, ofLogicals: Int, ownEntryLeft: Int, resultLeft: Int)] = []
        for solved in problems {
            let (lp, n) = (solved.lp, solved.lp.n)
            let tableau = try Tableau(lp: lp, basis: solved.basis, x: solved.x)
            var count = (rows: 0, notOne: 0, ofLogicals: 0, ownEntryLeft: 0, resultLeft: 0)
            for column in tableau.basic {
                let row = tableau.row(ofBasicColumn: Int(column))
                count.rows += 1
                let own = Int(column) < n
                    ? row.structural.first { $0.column == column }.map { ($0.entry, $0.low, $0.error) }
                    : row.logical.first { Int($0.row) == Int(column) - n }.map { ($0.entry, $0.low, $0.error) }
                guard case let (v, l, e)? = own, !(v == 1 && l == 0 && e == 0) else { continue }
                count.notOne += 1
                if Int(column) >= n { count.ofLogicals += 1 }
                guard let result = scaled(row, n: n) else {
                    let size = -Tableau.sumUpward(Tableau.sumUpward(-abs(v), abs(l)), e)
                    let ownIsLeft = !(v.isFinite && l.isFinite && e.isFinite) || !(size > 0)
                    if ownIsLeft { count.ownEntryLeft += 1 } else { count.resultLeft += 1 }
                    continue
                }
                let ownAfter = Int(column) < n ? onColumn(column, of: result) : onLogical(column - Int32(n), of: result)
                #expect(ownAfter == [1, 0, 0], "row of \(column): \(ownAfter)")
                #expect(result.structural.map(\.column) == row.structural.map(\.column), "row of \(column)")
                #expect(result.logical.map(\.row) == row.logical.map(\.row), "row of \(column)")
                #expect(result.basicColumn == row.basicColumn && result.value.bitPattern == row.value.bitPattern)
                let before = row.structural.map(\.entry) + row.logical.map(\.entry)
                let after = result.structural.map(\.entry) + result.logical.map(\.entry)
                for (old, new) in zip(before, after) {
                    #expect(relativelyClose(new, old / v, 1e-9), "row of \(column): \(new) against \(old) / \(v)")
                }
            }
            counts.append(count)
        }
        return counts
    }

    @Test func theRowsOfSolvedProblemsAreScaledToTheirOwnColumn() async throws {
        // The 30 LPs of `tableauRowsMatchTheDenseComputation` and the 13 netlib LPs, the row of
        // every basic column, structural and logical, with the product's own factorization.
        // `scaledRows(of:)` checks every row that is scaled. Every row whose own entry is not
        // exactly (1, 0, 0) is scaled: none is left as it came, for its own entry or for a
        // result that is not finite.
        let thirty = try scaledRows(of: try await solvedLPs(30, seed: 0x7AB4))
        let netlib = try scaledRows(of: try await solvedNetlibProblems())
        #expect((thirty + netlib).allSatisfy { $0.ownEntryLeft == 0 && $0.resultLeft == 0 })
        // Measured, the rows whose own entry is not exactly (1, 0, 0): of the 140 rows of the
        // 30 LPs, 96 (6 of them rows of logicals). Of the 1,538 rows of netlib, 890 (140 of
        // logicals), in the order of `ReferenceValues.netlib`:
        //            afiro sc50a sc50b sc105 kb2 adlittle blend share2b stocfor1 scagr7 beaconfd israel degen2
        //   rows        27    50    50   105  43       56    74      96      117    129      173    174    444
        //   not 1        8    35    40    64  31       34    55      60       42     83       24     79    335
        //   logicals     1     1     0     1   8        3     3      17        5     15        2     19     65
        #expect(thirty.reduce(0) { $0 + $1.rows } == 140 && thirty.reduce(0) { $0 + $1.notOne } == 96)
        #expect(thirty.reduce(0) { $0 + $1.ofLogicals } == 6)
        #expect(netlib.map(\.rows) == [27, 50, 50, 105, 43, 56, 74, 96, 117, 129, 173, 174, 444])
        #expect(netlib.map(\.notOne) == [8, 35, 40, 64, 31, 34, 55, 60, 42, 83, 24, 79, 335])
        #expect(netlib.map(\.ofLogicals) == [1, 1, 0, 1, 8, 3, 3, 17, 5, 15, 2, 19, 65])
    }

    /// Every point of `lp` on the grid of integer x₀ in −10…10 and of quarters of x₂ in
    /// [0, 10], x₁ from row 0 and x₃ = x₂ (`two` columns: x₀ and x₁ alone, x₁ from the row).
    private func integerPoints(of lp: CompiledLP, columns: Int) -> [[Double]] {
        var points: [[Double]] = []
        for x0 in -10...10 {
            for quarters in 0...(columns == 2 ? 0 : 40) {
                let x2 = 0.25 * Double(quarters)
                let x1 = 7.5 - 3 * Double(x0) - (columns == 2 ? 0 : x2)
                let point = columns == 2 ? [Double(x0), x1] : [Double(x0), x1, x2, x2]
                if isAPoint(of: lp, point) { points.append(point) }
            }
        }
        return points
    }

    @Test func theRowOfAnIntegerColumnWithoutABoundHasItsCutAtEveryIntegerPoint() throws {
        // The two models of closing finding 1 and the one of its part in finding 6: x₀ free, x₀
        // free with a second row (3·x₀ + x₁ + x₂ = 7.5, x₂ − x₃ = 0, x₂ basic), and x₀ in
        // [−4e15, +∞). With the row scaled the own entry is (1, 0, 0): a free x₀ takes no part
        // and a bounded one has the coefficient 1 with no error, γ = 0 and no term. The cut is
        // (2/3)·x₁ ≥ 1, and (2/3)·(x₁ + x₃) ≥ 1 with the second row, to rounding.
        let two = denseMIP(
            c: [1, 1, 1, 1], rows: [[3, 1, 1, 0], [0, 0, 1, -1]], rl: [7.5, 0], ru: [7.5, 0],
            xl: [-.infinity, 0, 0, 0], xu: [.infinity, 10, 10, 10], integer: [0])
        let twoBasis = Basis(status: [.basic, .atLower, .basic, .atLower, .fixed, .fixed], basic: [0, 2])
        // The feasible integer points: x₀ in {0, 1, 2} with one row; with two, 141 of the grid.
        let models: [(name: String, lp: CompiledLP, basis: Basis, x: [Double], points: Int)] = [
            ("free", oneRowOfAnIntegerColumn().lp, oneRowOfAnIntegerColumn().basis, [2.5, 0], 3),
            ("two rows", two, twoBasis, [2.5, 0, 0, 0], 141),
            ("from −4e15", oneRowOfAnIntegerColumn(lower: -4e15).lp, oneRowOfAnIntegerColumn().basis, [2.5, 0], 3),
        ]
        for model in models {
            let tableau = try Tableau(lp: model.lp, basis: model.basis, x: model.x)
            let row = tableau.row(ofBasicColumn: 0)
            try #require(onColumn(0, of: row) == [1, -0x1p-54, 0], "\(model.name): \(row.structural)")
            let cut = try GomoryCuts.gomoryRow(row, lp: model.lp, basis: model.basis, x: model.x).get()
            #expect(!cut.terms.contains { $0.column == 0 } && abs(cut.fraction - 0.5) <= 1e-12, "\(model.name): \(cut)")
            for term in cut.terms { #expect(abs(term.gamma - 2.0 / 3) <= 1e-9 && !term.atUpper && term.bound == 0) }
            // It holds at every feasible integer point, and the LP point violates it by 0.99 or more.
            let points = integerPoints(of: model.lp, columns: model.lp.n)
            #expect(points.count == model.points, "\(model.name): \(points.count) points")
            for point in points {
                let spare = try #require(spare(of: cut, lp: model.lp, at: point))
                #expect(spare >= 0, "\(model.name), \(point): \(spare)")
            }
            let atTheLPPoint = try #require(spare(of: cut, lp: model.lp, at: model.x))
            #expect(-atTheLPPoint >= 0.99, "\(model.name): \(atTheLPPoint)")
        }
    }

    @Test func aFreeColumnBesideTheFreeOwnColumnIsTheOneNamedOrEliminated() throws {
        // 3·x₀ + x₁ + x₂ = 7.5 with x₀ a free integer basic at 2.5, x₁ in [0, 10] and x₂ free
        // and continuous, nonbasic at 0. The row of x₀ has t = fl(1/3) on x₂, and the only row
        // of x₂ holds x₀, which has no bound: nothing eliminates x₂, and the row is refused
        // with x₂. The own column, (1, 0, 0) after the scaling, takes no part and is never the
        // one named (before the scaling the row was refused with column 0).
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[3, 1, 1]], rl: [7.5], ru: [7.5], xl: [-.infinity, 0, -.infinity],
            xu: [.infinity, 10, .infinity], integer: [0])
        let basis = Basis(status: [.basic, .atLower, .free, .fixed], basic: [0])
        let x: [Double] = [2.5, 0, 0]
        let row = try Tableau(lp: lp, basis: basis, x: x).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: row) == [1, -0x1p-54, 0] && onColumn(2, of: row) == [1.0 / 3, 0, 0])
        #expect(refusal(GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x)) == .unbounded(column: 2))

        // With a second row, x₂ − x₃ = 0 and x₃ in [0, 10] basic, x₂ is eliminated through it:
        // that row does not hold x₀, and no row that holds x₀ qualifies while x₀ has no bound
        // (`eliminate`). The own entry stays (1, 0, 0) through the elimination.
        let second = denseMIP(
            c: [1, 1, 1, 1], rows: [[3, 1, 1, 0], [0, 0, 1, -1]], rl: [7.5, 0], ru: [7.5, 0],
            xl: [-.infinity, 0, -.infinity, 0], xu: [.infinity, 10, .infinity, 10], integer: [0])
        let secondBasis = Basis(status: [.basic, .atLower, .free, .basic, .fixed, .fixed], basic: [0, 3])
        let point: [Double] = [2.5, 0, 0, 0]
        let rowOfX0 = try Tableau(lp: second, basis: secondBasis, x: point).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: rowOfX0) == [1, -0x1p-54, 0] && onColumn(2, of: rowOfX0).first == 1.0 / 3)
        var eliminated = try #require(scaled(rowOfX0, n: 4))
        #expect(GomoryCuts.eliminate(column: 2, in: &eliminated, lp: second, bounds: GomoryCuts.bounds(of: second)))
        #expect(onColumn(0, of: eliminated) == [1, 0, 0] && onColumn(2, of: eliminated).isEmpty)
        let cut = try GomoryCuts.gomoryRow(rowOfX0, lp: second, basis: secondBasis, x: point).get()
        #expect(!cut.terms.contains { $0.column == 0 || $0.column == 2 }, "\(cut)")
        // It holds at every feasible integer point (x₃ = x₂) and cuts the LP point off.
        for x0 in -10...10 {
            for quarters in 0...40 {
                let x2 = 0.25 * Double(quarters)
                let candidate = [Double(x0), 7.5 - 3 * Double(x0) - x2, x2, x2]
                guard isAPoint(of: second, candidate) else { continue }
                #expect(try #require(spare(of: cut, lp: second, at: candidate)) >= 0, "\(candidate)")
            }
        }
        #expect(-(try #require(spare(of: cut, lp: second, at: point))) >= 0.99)
    }

    @Test func aRowWhoseOnlyTermWasTheRoundingOfItsOwnEntryHasNoTerm() throws {
        // 3·x₀ = 7.5 with x₀ an integer in [0, 10]: no integer point. The row of x₀ is
        // (1, −2⁻⁵⁴, 0) on x₀ alone. Before the scaling the rounding 2⁻⁵⁴ was a term, and the
        // row gave the cut γ·x₀ ≥ 1 − relaxation with γ about 2⁻⁵³: x₀ ≥ 9e15, which no point
        // within the bounds meets. With the row scaled the coefficient is 1 with no error, γ is
        // 0, and no term is left: `.noTerm`, as for 2·x₀ = 5, whose ρ = 0.5 is exact
        // (`aRowWithItsFractionInRangeAndNoTermHasNoIntegerPoint`), and as §6.5 step 3 has it
        // (a row that says an integer equals a fraction is not for a separator to conclude
        // from doubles).
        let lp = denseMIP(c: [1], rows: [[3]], rl: [7.5], ru: [7.5], xl: [0], xu: [10], integer: [0])
        let basis = Basis(status: [.basic, .fixed], basic: [0])
        let row = try Tableau(lp: lp, basis: basis, x: [2.5]).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: row) == [1, -0x1p-54, 0] && row.structural.count == 1)
        #expect(refusal(GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: [2.5])) == .noTerm)
        #expect((0...10).allSatisfy { 3 * Double($0) != 7.5 }, "no integer point")
    }

    // MARK: The row as it came, where the scaled row is refused as `.unbounded` (fix cycle 2)

    /// The cut of `row` by the steps of `gomoryRow` without the scaling: `shifted`,
    /// `coefficients(of:)`, `settleSmallTerms` with `lp.n`, and the refusals of a sum that is
    /// not finite and of a relaxation of 1 or more.
    private func cutOfTheRowAsItCame(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double]
    ) -> Result<GomoryCuts.GomoryRow, GomoryCuts.Refusal> {
        GomoryCuts.shifted(row, lp: lp, basis: basis, x: x).flatMap { shifted in
            GomoryCuts.coefficients(of: shifted).flatMap { every in
                let (terms, dropped) = GomoryCuts.settleSmallTerms(every, structuralColumns: lp.n)
                guard dropped.isFinite else { return .failure(.notFinite) }
                let cut = GomoryCuts.GomoryRow(
                    terms: terms, fraction: shifted.fraction, valueError: shifted.valueError, dropped: dropped,
                    basicColumn: row.basicColumn)
                return cut.relaxation < 1 ? .success(cut) : .failure(.trivial)
            }
        }
    }

    /// Whether two cuts are the same, bit for bit: every term, the fraction, `valueError`,
    /// `dropped` and the basic column.
    private func isTheSameCut(_ a: GomoryCuts.GomoryRow, _ b: GomoryCuts.GomoryRow) -> Bool {
        a.terms.count == b.terms.count
            && zip(a.terms, b.terms).allSatisfy {
                $0.column == $1.column && $0.gamma.bitPattern == $1.gamma.bitPattern && $0.atUpper == $1.atUpper
                    && $0.bound.bitPattern == $1.bound.bitPattern
            }
            && a.fraction.bitPattern == b.fraction.bitPattern && a.valueError.bitPattern == b.valueError.bitPattern
            && a.dropped.bitPattern == b.dropped.bitPattern && a.basicColumn == b.basicColumn
    }

    /// The model of the finding of fix cycle 1: rows 3·x₀ + x₁ − 3·x₂ = 7.5 and
    /// x₂ + 2·x₃ + 2·x₄ = 4, both fixed; x₀ an integer in [0, 10] (free with `freeX0`) and x₂ in
    /// [0, 10] basic, x₁ in [0, 10] at lower, x₃ and x₄ free integers, nonbasic at 0; at
    /// (6.5, 0, 4, 0, 0). The product's own factorization gives ρ = (fl(1/3), 1) for x₀: its own
    /// entry is (1, −2⁻⁵⁴, 0), and x₃ and x₄ have exactly 2.
    private func modelWithTwoFreeIntegerColumns(
        freeX0: Bool = false
    ) throws -> (lp: CompiledLP, basis: Basis, x: [Double], row: Tableau.Row) {
        let (lower, upper) = freeX0 ? (-Double.infinity, Double.infinity) : (0, 10)
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[3, 1, -3, 0, 0], [0, 0, 1, 2, 2]], rl: [7.5, 4], ru: [7.5, 4],
            xl: [lower, 0, 0, -.infinity, -.infinity], xu: [upper, 10, 10, .infinity, .infinity], integer: [0, 3, 4])
        let basis = Basis(status: [.basic, .atLower, .basic, .free, .free, .fixed, .fixed], basic: [0, 2])
        let x: [Double] = [6.5, 0, 4, 0, 0]
        let row = try Tableau(lp: lp, basis: basis, x: x).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: row) == [1, -0x1p-54, 0])
        try #require(onColumn(3, of: row) == [2, 0, 0] && onColumn(4, of: row) == [2, 0, 0])
        return (lp, basis, x, row)
    }

    @Test func aRowThatTheScalingMakesUnboundedHasTheCutOfTheRowAsItCame() throws {
        // Scaled, x₃ has 2 / (1 − 2⁻⁵⁴), no integer, and its only row holds the free x₄: the
        // scaled row is refused as `.unbounded` with x₃. The row as it came, where x₃ and x₄ take
        // no part, has its cut, and that is what `gomoryRow` returns: the chain without the
        // scaling, bit for bit (the cut (2/3)·x₁ ≥ 1 − 2.3e-15, f₀ = 0.5 + 4.4e-16, with x₀'s
        // rounding dropped over its range).
        let (lp, basis, x, row) = try modelWithTwoFreeIntegerColumns()
        let asItCame = try cutOfTheRowAsItCame(row, lp: lp, basis: basis, x: x).get()
        let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x).get()
        #expect(isTheSameCut(cut, asItCame), "\(cut) against \(asItCame)")
        #expect(cut.terms.map(\.column) == [1] && abs(cut.fraction - 0.5) <= 1e-12)
        // It holds at every feasible integer point of the grid x₀ ∈ 0…10, x₃ and x₄ ∈ −3…3, with
        // x₂ from row 1 and x₁ from row 0: 91 points, x₁ ≥ 1.5 at each. The LP point violates it
        // by the whole right-hand side.
        var points = 0
        for x0 in 0...10 {
            for x3 in -3...3 {
                for x4 in -3...3 {
                    let x2 = 4 - 2 * Double(x3) - 2 * Double(x4)
                    let point = [Double(x0), 7.5 - 3 * Double(x0) + 3 * x2, x2, Double(x3), Double(x4)]
                    guard isAPoint(of: lp, point) else { continue }
                    points += 1
                    #expect(try #require(spare(of: cut, lp: lp, at: point)) >= 0, "\(point)")
                }
            }
        }
        #expect(points == 91)
        #expect(-(try #require(spare(of: cut, lp: lp, at: x))) >= 0.99)
    }

    @Test func aRowRefusedScaledAndAsItCameHasTheRefusalOfTheScaledRow() throws {
        // The same model with x₀ free as well. Scaled, x₀ takes no part and x₃ stands in the
        // way: `.unbounded` with x₃. As it came, x₀'s own entry 1 − 2⁻⁵⁴ is no integer, x₀ is
        // eliminated through its own row and the fraction is lost: `.fraction`. The result is the
        // refusal of the scaled row, with the column that stands in the way of the better row.
        let (lp, basis, x, row) = try modelWithTwoFreeIntegerColumns(freeX0: true)
        #expect(refusal(cutOfTheRowAsItCame(row, lp: lp, basis: basis, x: x)) == .fraction)
        #expect(refusal(GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x)) == .unbounded(column: 3))
    }

    @Test func aScaledRowRefusedForAnotherReasonIsNotTriedAsItCame() throws {
        // 3·x₀ = 7.5 with x₀ an integer in [0, 10]: scaled, no term is left (`.noTerm`); the row
        // as it came has a cut on the rounding of its own entry, γ = 2⁻⁵³ on x₀. `.noTerm` is
        // returned.
        let noTerm = denseMIP(c: [1], rows: [[3]], rl: [7.5], ru: [7.5], xl: [0], xu: [10], integer: [0])
        let noTermBasis = Basis(status: [.basic, .fixed], basic: [0])
        let noTermRow = try Tableau(lp: noTerm, basis: noTermBasis, x: [2.5]).row(ofBasicColumn: 0)
        #expect(refusal(cutOfTheRowAsItCame(noTermRow, lp: noTerm, basis: noTermBasis, x: [2.5])) == nil)
        #expect(refusal(GomoryCuts.gomoryRow(noTermRow, lp: noTerm, basis: noTermBasis, x: [2.5])) == .noTerm)
        // 3·x₀ + x₁ = 6 with x₀ an integer in [−4e15, +∞), basic at 2, and x₁ in [0, 10] at 0:
        // scaled, the right-hand side is 4e15 + 2, an integer: `.fraction`. As it came, x₀'s own
        // entry 1 − 2⁻⁵⁴ times its bound −4e15 moves it by 4e15·2⁻⁵⁴ = 0.222, and the row has a
        // cut with f₀ = 0.778 (and x₀'s rounding as a term). `.fraction` is returned.
        let far = denseMIP(
            c: [1, 1], rows: [[3, 1]], rl: [6], ru: [6], xl: [-4e15, 0], xu: [.infinity, 10], integer: [0])
        let farBasis = Basis(status: [.basic, .atLower, .fixed], basic: [0])
        let farRow = try Tableau(lp: far, basis: farBasis, x: [2, 0]).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: farRow) == [1, -0x1p-54, 0])
        let farAsItCame = try cutOfTheRowAsItCame(farRow, lp: far, basis: farBasis, x: [2, 0]).get()
        #expect(abs(farAsItCame.fraction - 0.778) <= 1e-3 && farAsItCame.terms.map(\.column) == [0, 1])
        #expect(refusal(GomoryCuts.gomoryRow(farRow, lp: far, basis: farBasis, x: [2, 0])) == .fraction)
    }

    @Test func aRowThatTheScalingLeavesAsItIsIsRefusedOnce() throws {
        // x₀ + x₁ + x₂ = 2.5 with x₀ an integer in [0, 10] basic at 2.5 and x₁, x₂ free and
        // nonbasic: ρ = 1, and the own entry is exactly (1, 0, 0), which the scaling leaves as
        // it is. x₁ has 1, and its only row holds x₂: `.unbounded` with x₁, as before and as the
        // chain on the row gives it.
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 1]], rl: [2.5], ru: [2.5], xl: [0, -.infinity, -.infinity],
            xu: [10, .infinity, .infinity], integer: [0])
        let basis = Basis(status: [.basic, .free, .free, .fixed], basic: [0])
        let x: [Double] = [2.5, 0, 0]
        let row = try Tableau(lp: lp, basis: basis, x: x).row(ofBasicColumn: 0)
        try #require(onColumn(0, of: row) == [1, 0, 0])
        #expect(refusal(cutOfTheRowAsItCame(row, lp: lp, basis: basis, x: x)) == .unbounded(column: 1))
        #expect(refusal(GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x)) == .unbounded(column: 1))
    }
}

// MARK: - Gomory: back to structural space (group CUT-06)

extension CutTests {
    // MARK: The structural terms (CUT-06.1)

    /// A cut in shifted variables with these terms: (column, γ, at upper, bound).
    private func shiftedCut(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]
    ) -> GomoryCuts.GomoryRow {
        GomoryCuts.GomoryRow(terms: terms, fraction: 0.5, valueError: 0, dropped: 0, basicColumn: 0)
    }

    /// The structural terms of `terms` substituted into a cut over `n` structural columns.
    private func substituted(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], structuralColumns n: Int
    ) -> GomoryCuts.Substitution {
        var cut = GomoryCuts.Substitution(structuralColumns: n)
        cut.substituteStructurals(of: shiftedCut(terms))
        return cut
    }

    @Test func structuralShiftsAreSubstituted() {
        // 2·t₁ + 3·t₂ ≥ 1 with x₁ at its lower bound 1 and x₂ at its upper bound 4:
        // 2·(x₁ − 1) + 3·(4 − x₂) = 2x₁ − 3x₂ − C with C = 2·1 − 3·4 = −10, so that the cut is
        // 2x₁ − 3x₂ ≥ 1 + C = −9 (`F3_test_CUT_06_1`). Nothing rounds, and nothing is recorded.
        let plain = substituted([(1, 2, false, 1), (2, 3, true, 4)], structuralColumns: 4)
        #expect(plain.coefficient == [0, 2, -3, 0] && plain.coefficientError == [0, 0, 0, 0])
        #expect(plain.constant == -10 && plain.constantError == 0 && 1 + plain.constant == -9)

        // γ = 0.1 at a lower bound of 3. The coefficient is γ itself, exact. The constant is
        // the product, which is not a double: the double nearest to 1/10 is
        // 3602879701896397 / 2⁵⁵, three times it lies exactly between two doubles and goes to
        // the even one, 0x1.3333333333334p-2, which leaves −2⁻⁵⁵
        // (`F3_tenth_is_the_nearest_double`, `F3_test_CUT_06_1_remainder`).
        #expect(0.1 == 3_602_879_701_896_397 * 0x1p-55 && 0.1 * 3 == 0x1.3333333333334p-2)
        let tenth = substituted([(0, 0.1, false, 3)], structuralColumns: 1)
        #expect(tenth.coefficient == [0.1] && tenth.coefficientError == [0])
        #expect(tenth.constant == 0x1.3333333333334p-2 && tenth.constantError == 0x1p-55)
        // At an upper bound of 3 the signs turn, and the error is a magnitude.
        let atUpper = substituted([(0, 0.1, true, 3)], structuralColumns: 1)
        #expect(atUpper.coefficient == [-0.1] && atUpper.coefficientError == [0])
        #expect(atUpper.constant == -0x1.3333333333334p-2 && atUpper.constantError == 0x1p-55)

        // The bound is the one the term carries, and the terms on logicals are not this
        // step's: a term on column n + i changes nothing, whatever it carries.
        let withLogical = substituted(
            [(1, 2, false, 1), (2, 3, true, 4), (4, 7, true, 0.1), (5, 0.1, false, 3)], structuralColumns: 4)
        #expect(withLogical.coefficient == plain.coefficient && withLogical.coefficientError == plain.coefficientError)
        #expect(withLogical.constant == plain.constant && withLogical.constantError == plain.constantError)

        // Every addition is recorded as well, in a coefficient and in the constant: a second
        // term on a column (the logicals bring them) with 2⁻⁵³ beside 1, a tie that goes to
        // 1 and leaves 2⁻⁵³; and the constants 1·1 and 1·2⁻⁵³ of the two.
        let twice = substituted([(0, 1, false, 1), (0, 0x1p-53, false, 1)], structuralColumns: 1)
        #expect(twice.coefficient == [1] && twice.coefficientError == [0x1p-53])
        #expect(twice.constant == 1 && twice.constantError == 0x1p-53)
        // The remainders add up in magnitude, whatever their signs: 0.1·3 at lower and at
        // upper cancel in the constant, and the two 2⁻⁵⁵ do not.
        let cancelled = substituted([(0, 0.1, false, 3), (1, 0.1, true, 3)], structuralColumns: 2)
        #expect(cancelled.coefficient == [0.1, -0.1] && cancelled.constant == 0 && cancelled.constantError == 0x1p-54)

        // A product below the normal range has a remainder that proves nothing: the smallest
        // double is charged for it.
        let tiny = Double.leastNonzeroMagnitude
        let underflowed = substituted([(0, 0x1p-600, false, 0x1p-600)], structuralColumns: 1)
        #expect(underflowed.coefficient == [0x1p-600] && underflowed.constant == 0 && underflowed.constantError == tiny)
        // A number that is not finite is carried, in what it enters and in its error:
        // nothing is refused here, and nothing is hidden.
        let inf = Double.infinity
        let infinite = substituted([(0, inf, false, 3), (1, 2, false, 1)], structuralColumns: 2)
        #expect(infinite.coefficient == [inf, 2] && !infinite.coefficientError[0].isFinite && infinite.coefficientError[1] == 0)
        #expect(infinite.constant == inf && !infinite.constantError.isFinite)
        let unbounded = substituted([(0, 2, false, -inf)], structuralColumns: 1)
        #expect(unbounded.coefficient == [2] && unbounded.coefficientError == [0])
        #expect(unbounded.constant == -inf && !unbounded.constantError.isFinite)
    }

    // MARK: The terms on logicals (CUT-06.2)

    /// Both steps on one cut of `lp`, in the order the cut is put together in: the structural
    /// terms, then the terms on logicals.
    private func substituted(
        _ terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], lp: CompiledLP
    ) -> GomoryCuts.Substitution {
        var cut = GomoryCuts.Substitution(structuralColumns: lp.n)
        cut.substituteStructurals(of: shiftedCut(terms))
        cut.substituteLogicals(of: shiftedCut(terms), lp: lp)
        return cut
    }

    /// A problem with these rows over continuous columns in [0, 10], every row without sides:
    /// only the matrix is read.
    private func rowsOnly(_ rows: [[Double]]) -> CompiledLP {
        let none = [Double](repeating: .infinity, count: rows.count)
        return denseMIP(
            c: [Double](repeating: 1, count: rows[0].count), rows: rows, rl: none.map { -$0 }, ru: none, integer: [])
    }

    @Test func logicalShiftsAreSubstituted() {
        // A cut 2·t ≥ 1 on the logical of x + y ≤ 4, at upper: t = 4 − (x + y), and the cut is
        // −2x − 2y ≥ 1 + C with C = −2·4 (`F3_test_CUT_06_2`). Nothing rounds.
        let sum = rowsOnly([[1, 1]])
        let plain = substituted([(2, 2, true, 4)], lp: sum)
        #expect(plain.coefficient == [-2, -2] && plain.coefficientError == [0, 0])
        #expect(plain.constant == -8 && plain.constantError == 0 && 1 + plain.constant == -7)
        // At lower, on x + y ≥ 1: t = (x + y) − 1, and 2x + 2y ≥ 1 + 2.
        let atLower = substituted([(2, 2, false, 1)], lp: sum)
        #expect(atLower.coefficient == [2, 2] && atLower.coefficientError == [0, 0])
        #expect(atLower.constant == 2 && atLower.constantError == 0)

        // γ = 0.1 on the logical of 3x + y ≤ 4. The coefficient of x is the product 0.1 × 3,
        // which goes to the even one of two doubles and leaves 2⁻⁵⁵
        // (`F3_test_CUT_06_2_remainder`); that of y is γ itself, and the constant 0.1 × 4 is
        // exact, a power of two times a double.
        let three = rowsOnly([[3, 1]])
        let tenth = substituted([(2, 0.1, true, 4)], lp: three)
        #expect(tenth.coefficient == [-0x1.3333333333334p-2, -0.1] && tenth.coefficientError == [0x1p-55, 0])
        #expect(tenth.constant == -0.4 && tenth.constantError == 0)
        // The bound is the term's and not the row's: the same term with another bound.
        let otherBound = substituted([(2, 0.1, true, 3)], lp: three)
        #expect(otherBound.coefficient == tenth.coefficient && otherBound.coefficientError == tenth.coefficientError)
        #expect(otherBound.constant == -0x1.3333333333334p-2 && otherBound.constantError == 0x1p-55)
        // The structural terms are not this step's.
        var alone = GomoryCuts.Substitution(structuralColumns: 2)
        alone.substituteLogicals(of: shiftedCut([(0, 5, false, 1), (2, 0.1, true, 4)]), lp: three)
        #expect(alone.coefficient == tenth.coefficient && alone.constant == tenth.constant)

        // Both steps on one cut, a structural and a logical term on the same column: with
        // s = 2x + y, 0.5·(x − 1) + 0.75·(8 − s) = −x − 0.75·y − C with C = 0.5·1 − 0.75·8. In
        // dyadic numbers nothing rounds, and the identity Σ γ·t = Σ c·x − C holds to the last
        // digit at any point (`F3a_substitution_identity`).
        let two = rowsOnly([[2, 1]])
        let both = substituted([(0, 0.5, false, 1), (2, 0.75, true, 8)], lp: two)
        #expect(both.coefficient == [-1, -0.75] && both.coefficientError == [0, 0])
        #expect(both.constant == -5.5 && both.constantError == 0)
        for (x, y) in [(3.0, 2.0), (-1.5, 0.25)] {
            let ofTheTerms = 0.5 * (x - 1) + 0.75 * (8 - (2 * x + y))
            #expect(both.coefficient[0] * x + both.coefficient[1] * y - both.constant == ofTheTerms, "(\(x), \(y))")
        }

        // A product and an addition that both round, on one column: x at lower with γ = 4,
        // then 0.1 on the logical of 3x + y at lower. The product leaves 2⁻⁵⁵, and 4 plus it
        // loses the last digit of the product that 4 has no place for, 2⁻⁵²: the error is the
        // two magnitudes together.
        #expect(Tableau.sumRemainder(4, 0x1.3333333333334p-2, sum: 4 + 0x1.3333333333334p-2) == 0x1p-52)
        let twice = substituted([(0, 4, false, 0), (2, 0.1, false, 0)], lp: three)
        #expect(twice.coefficient == [4 + 0x1.3333333333334p-2, 0.1] && twice.coefficientError == [0x1p-55 + 0x1p-52, 0])
        #expect(twice.constant == 0 && twice.constantError == 0)

        // A coefficient that cancels is still a coefficient: x at lower with γ = fl(0.1 × 3)
        // and 0.1 on the logical of 3x + y at upper. The stored coefficient is exactly 0; the
        // exact one is 2⁻⁵⁵, and the error says so. A column with a coefficient of 0 and an
        // error is a column of the cut.
        let cancelled = substituted([(0, 0x1.3333333333334p-2, false, 0), (2, 0.1, true, 0)], lp: three)
        #expect(cancelled.coefficient == [0, -0.1] && cancelled.coefficientError == [0x1p-55, 0])

        // The order of the additions is that of the two steps, and it shows: 1 on x, then
        // 2⁻⁵³ twice from two logicals, loses 2⁻⁵³ twice; the two logicals first give 2⁻⁵², and
        // 1 more is exact. Either way the error covers what the coefficient is off by.
        let small = rowsOnly([[0x1p-53], [0x1p-53]])
        let terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = [
            (0, 1, false, 0), (1, 1, false, 0), (2, 1, false, 0),
        ]
        let structuralsFirst = substituted(terms, lp: small)
        #expect(structuralsFirst.coefficient == [1] && structuralsFirst.coefficientError == [0x1p-52])
        var logicalsFirst = GomoryCuts.Substitution(structuralColumns: 1)
        logicalsFirst.substituteLogicals(of: shiftedCut(terms), lp: small)
        logicalsFirst.substituteStructurals(of: shiftedCut(terms))
        #expect(logicalsFirst.coefficient == [1 + 0x1p-52] && logicalsFirst.coefficientError == [0])

        // A row without a coefficient: its logical is 0 at every point, and its term is a
        // constant, γ·(bound − 0) here. No coefficient is touched.
        let empty = substituted([(2, 2, true, 4)], lp: rowsOnly([[0, 0]]))
        #expect(empty.coefficient == [0, 0] && empty.coefficientError == [0, 0] && empty.constant == -8 && empty.constantError == 0)

        // A product below the normal range is charged the smallest double, and a number that
        // is not finite is carried into the coefficient and its error.
        let tiny = Double.leastNonzeroMagnitude
        let underflowed = substituted([(1, 0x1p-600, false, 0)], lp: rowsOnly([[0x1p-600]]))
        #expect(underflowed.coefficient == [0] && underflowed.coefficientError == [tiny])
        let infinite = substituted([(2, .infinity, false, 0)], lp: sum)
        #expect(infinite.coefficient == [.infinity, .infinity] && infinite.coefficientError.allSatisfy { !$0.isFinite })
    }

    // MARK: The cut of a row in structural space (CUT-06.3)

    @Test func theTextbookCutInStructuralSpace() throws {
        // The example of CUT-05.6: both rows give (2/7)·t₀ + (1/3)·t₁ ≥ 1 on the two slacks,
        // t₀ = 2 − (−x₀ + x₁) and t₁ = 17 − (8x₀ + 2x₁). Substituted,
        // (2/7 − 8/3)·x₀ + (−2/7 − 2/3)·x₁ ≥ 1 − 4/7 − 17/3: −(50/21)·x₀ − (20/21)·x₁ ≥ −110/21,
        // which is 5x₀ + 2x₁ ≤ 11 (`F5_cut_coefficients`, `F5_cut_scaled`).
        let (lp, basis, x) = textbookExample()
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        for j in 0..<2 {
            let row = tableau.row(ofBasicColumn: j)
            let cut = try GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: x, minEfficacy: 0).get()
            try #require(cut.columns == [0, 1] && cut.family == .gomory, "the row of x\(j): \(cut)")
            #expect(abs(cut.coefficients[0] + 50.0 / 21) <= 1e-9 && abs(cut.coefficients[1] + 20.0 / 21) <= 1e-9, "\(cut)")
            // Since CUT-06.4 the right-hand side is that of the cleaned cut: lower by the
            // relaxation of §6.7, 1e-9·(1 + 110/21), and by what the derivation measured,
            // which is far below the tolerance here.
            let ofTheCleaning = Cut.gomoryRelaxation * (1 + 110.0 / 21)
            #expect(abs(cut.lower - (-110.0 / 21 - ofTheCleaning)) <= 1e-9, "the row of x\(j): \(cut.lower)")
            #expect(cut.lower < -110.0 / 21 - 6e-9)
            // The point of the LP, where both slacks are 0, violates it by the whole
            // right-hand side of the cut on the slacks, 1, less that relaxation: the efficacy
            // is that over the length of the coefficients, √(50² + 20²) / 21, and it is set.
            let length = (50.0 * 50 + 20 * 20).squareRoot() / 21
            let violation = 1 - ofTheCleaning
            #expect(abs(cut.violation(at: x) - violation) <= 1e-9 && abs(cut.efficacy - violation / length) <= 1e-9 && cut.efficacy > 0)
            // And it is the cut 5x₀ + 2x₁ ≤ 11: it holds at the 8 integer points of the example.
            var points = 0
            for x0 in 0...10 {
                for x1 in 0...10 where -x0 + x1 <= 2 && 8 * x0 + 2 * x1 <= 17 {
                    points += 1
                    #expect(cut.violation(at: [Double(x0), Double(x1)]) <= 1e-9, "(\(x0), \(x1))")
                }
            }
            #expect(points == 8)
            // A row whose basic column is not flagged integer gives no cut, whatever the row.
            var flags = GomoryCuts.integerFlags(of: lp)
            flags[j] = false
            let continuous = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: x, integer: flags, minEfficacy: 0)
            #expect(refusalOfTheCut(continuous) == .continuousBasicColumn, "the row of x\(j)")
        }
        // The flags are the problem's own when none are handed in: the same example with
        // x₀ continuous.
        let mixed = denseMIP(
            c: [5.5, 2.1], rows: [[-1, 1], [8, 2]], rl: [-.infinity, -.infinity], ru: [2, 17], xu: [10, 10],
            integer: [1], sense: .maximize)
        let mixedTableau = try Tableau(lp: mixed, basis: basis, x: x)
        let ofX0 = GomoryCuts.gomoryCut(fromRow: mixedTableau.row(ofBasicColumn: 0), lp: mixed, basis: basis, x: x, minEfficacy: 0)
        #expect(refusalOfTheCut(ofX0) == .continuousBasicColumn)

        // A refusal of the row comes back as it is: the integral corner has no fraction.
        let (integral, integralBasis, corner) = textbookExample(ru: [2, 24])
        let integralTableau = try Tableau(lp: integral, basis: integralBasis, x: corner)
        let refused = GomoryCuts.gomoryCut(
            fromRow: integralTableau.row(ofBasicColumn: 0), lp: integral, basis: integralBasis, x: corner, minEfficacy: 0)
        #expect(refusalOfTheCut(refused) == .fraction)

        // A term on a structural column and one on a logical that share a column, by hand in
        // dyadic numbers. x₀ and x₁ integer in [0, 10], the row 2x₀ + 3x₁ ≤ 5 at its upper
        // bound, x₁ at 0, x₀ basic at 2.5: the row reads x₀ + 1.5·x₁ − 0.5·s = 0, shifted
        // x₀ + 1.5·t₁ + 0.5·t_s = 2.5 with t₁ = x₁ and t_s = 5 − s. f₀ = 0.5, both terms are
        // integer with the fraction 0.5: t₁ + t_s ≥ 1, and x₁ + 5 − 2x₀ − 3x₁ ≥ 1 is
        // −2x₀ − 2x₁ ≥ −4, x₀ + x₁ ≤ 2. Nothing rounds.
        let one = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [5], xu: [10, 10], integer: [0, 1], sense: .maximize)
        let oneBasis = Basis(status: [.basic, .atLower, .atUpper], basic: [0])
        let onePoint: [Double] = [2.5, 0]
        let oneRow = try Tableau(lp: one, basis: oneBasis, x: onePoint).row(ofBasicColumn: 0)
        let shared = try GomoryCuts.gomoryCut(fromRow: oneRow, lp: one, basis: oneBasis, x: onePoint, minEfficacy: 0).get()
        // The cleaning of §6.7 then takes 1e-9·(1 + 4) off (CUT-06.4).
        #expect(shared.columns == [0, 1] && shared.coefficients == [-2, -2] && shared.lower == -4 - 5 * Cut.gomoryRelaxation)
        #expect(shared.violation(at: onePoint) == shared.lower + 5 && shared.efficacy == (shared.lower + 5) / (8.0).squareRoot())
        // With x₁ continuous both of its terms have γ = a′ / f₀, 3 on x₁ and 1 on the slack,
        // and the two cancel on x₁ exactly, with no error: the column is not in the cut,
        // which is −2x₀ ≥ −4.
        let oneMixed = denseMIP(c: [1, 1], rows: [[2, 3]], rl: [-.infinity], ru: [5], xu: [10, 10], integer: [0], sense: .maximize)
        let mixedRow = try Tableau(lp: oneMixed, basis: oneBasis, x: onePoint).row(ofBasicColumn: 0)
        let without = try GomoryCuts.gomoryCut(fromRow: mixedRow, lp: oneMixed, basis: oneBasis, x: onePoint, minEfficacy: 0).get()
        #expect(without.columns == [0] && without.coefficients == [-2] && without.lower == -4 - 5 * Cut.gomoryRelaxation)
        #expect(without.efficacy == (without.lower + 5) / 2)

        // The columns of a substituted cut are those with a coefficient or an error that is
        // not 0, ascending. A coefficient that cancelled to 0 with an error is one (the case
        // of `logicalShiftsAreSubstituted`), and so is an error that is not a number.
        let cancelled = substituted([(0, 0x1.3333333333334p-2, false, 0), (2, 0.1, true, 0)], lp: rowsOnly([[3, 1]]))
        #expect(cancelled.coefficient[0] == 0 && cancelled.coefficientError[0] == 0x1p-55 && cancelled.columns == [0, 1])
        var byHand = GomoryCuts.Substitution(structuralColumns: 5)
        byHand.coefficient[3] = -2
        byHand.coefficientError[1] = .nan
        byHand.coefficientError[4] = .infinity
        #expect(byHand.columns == [1, 3, 4])
        byHand.coefficient[0] = .nan
        #expect(byHand.columns == [0, 1, 3, 4] && GomoryCuts.Substitution(structuralColumns: 3).columns == [])
    }

    // MARK: The cut on its weak side, relaxed and cleaned (CUT-06.4)

    @Test func theCutIsViolatedByTheLPOptimum() throws {
        // On the shifted variables the cut is Σ γ·t ≥ 1 and the point of the LP has every t
        // at 0: it is violated by 1 (`F5_violation_at_lp_point`). The substitution is an
        // identity (`F3a_substitution_identity`), so the cut over the structural columns is
        // violated by the same, less what this step and the cleaning of §6.7 take off its
        // right-hand side.
        let (lp, basis, x) = textbookExample()
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        for j in 0..<2 {
            let row = tableau.row(ofBasicColumn: j)
            let gomory = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x).get()
            let cut = try GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: x, minEfficacy: 0).get()
            let onTheShifts = 1 - leftSide(ofTheCut: gomory, lp: lp, at: x)
            let ofTheCleaning = Cut.gomoryRelaxation * (1 + abs(cut.lower))
            let violation = cut.violation(at: x)
            #expect(abs(violation - (onTheShifts - gomory.relaxation - ofTheCleaning)) <= 1e-9, "the row of x\(j): \(violation)")
            // The relaxation of §6.7 is 1e-9·(1 + 110/21), six times the tolerance: it is seen.
            #expect(ofTheCleaning > 6e-9 && abs(violation - onTheShifts) > 5e-9 && violation < onTheShifts)
            #expect(violation > 0.99 && cut.efficacy > 0 && cut.efficacy == violation / cut.norm)
        }
    }

    @Test func theTextbookCutHoldsAtEveryIntegerPoint() throws {
        // CUT-06.5. The example in its bounds, x₀ and x₁ integer in [0, 10]: 11 × 11 points, of
        // which 8 satisfy both rows (`F5_points`, `F5_count`). The cut of either row is, in
        // exact numbers, −(50/21)·x₀ − (20/21)·x₁ ≥ −110/21 (`F5_cut_coefficients`): it holds
        // at each of the 8 and is tight at (1, 3) only (`F5_cut_holds_enumerated`), and that
        // is every integer point of the bounds with both rows (`F5_cut_holds_everywhere`).
        let (lp, basis, x) = textbookExample()
        // A point is feasible when both rows hold. The coordinates are integers up to 10 and
        // the entries of the rows integers up to 8: every product and every sum of an
        // activity is a small integer, exact in doubles, and so are the sides 2 and 17. The
        // comparison has no tolerance.
        var feasible: [[Double]] = []
        var infeasible: [[Double]] = []
        for x0 in Int(lp.xl[0])...Int(lp.xu[0]) {
            for x1 in Int(lp.xl[1])...Int(lp.xu[1]) {
                let point = [Double(x0), Double(x1)]
                let activity = lp.rowActivity(point)
                let bothRows = (0..<lp.m).allSatisfy { lp.rl[$0] <= activity[$0] && activity[$0] <= lp.ru[$0] }
                if bothRows { feasible.append(point) } else { infeasible.append(point) }
            }
        }
        // In the order of the loops, which is that of `F5_points`.
        #expect(feasible == [[0, 0], [0, 1], [0, 2], [1, 0], [1, 1], [1, 2], [1, 3], [2, 0]])
        #expect(feasible.count + infeasible.count == 121 && infeasible.count == 113)

        // Every cut the example gives: the row of each basic structural column at the point of
        // the LP, with the problem's own bounds. Both columns are basic.
        let tableau = try Tableau(lp: lp, basis: basis, x: x)
        let basicColumns = (0..<lp.n).filter { basis.status[$0] == .basic }
        #expect(basicColumns == [0, 1])
        // What the cleaning of §6.7 takes off the right-hand side, 1e-9·(1 + 110/21), some
        // 6.2e-9; what the derivation measured is far below it.
        let ofTheCleaning = Cut.gomoryRelaxation * (1 + 110.0 / 21)
        for j in basicColumns {
            let row = tableau.row(ofBasicColumn: j)
            let cut = try GomoryCuts.gomoryCut(
                fromRow: row, lp: lp, basis: basis, x: x, bounds: GomoryCuts.bounds(of: lp), minEfficacy: 0
            ).get()
            try #require(cut.columns == [0, 1], "the row of x\(j): \(cut)")
            for point in feasible {
                let violation = cut.violation(at: point)
                #expect(violation <= 1e-9, "the row of x\(j) at \(point): \(violation)")
                // The slack is the textbook's, (110 − 50·x₀ − 20·x₁) / 21, and what the
                // relaxations took off: a cut that is weaker or stronger than that by more
                // than 1e-8 is not this cut.
                let slack = -violation
                let exact = (110 - 50 * point[0] - 20 * point[1]) / 21
                #expect(abs(slack - (exact + ofTheCleaning)) <= 1e-8, "the row of x\(j) at \(point): \(slack)")
                // Tight at (1, 3) only: the next smallest slack is 10/21, at (1, 2) and (2, 0).
                if point == [1, 3] {
                    #expect(slack <= 1e-8, "the row of x\(j): \(slack)")
                } else {
                    #expect(slack >= 10.0 / 21 - 1e-8, "the row of x\(j) at \(point): \(slack)")
                }
            }
            // The point it is there to cut off, that of the LP, violates it.
            #expect(cut.violation(at: x) > 0.99, "the row of x\(j): \(cut.violation(at: x))")
            // A record, not a claim of the cut: of the 113 integer points of the bounds that
            // miss a row, the cut cuts off 110. The three it leaves are (0, 3), (0, 4) and
            // (0, 5), where 5x₀ + 2x₁ ≤ 11 holds and −x₀ + x₁ ≤ 2 does not.
            let cutOff = infeasible.filter { cut.violation(at: $0) > 1e-9 }
            #expect(cutOff.count == 110, "the row of x\(j): \(cutOff.count)")
        }
    }

    /// The cut of a substitution over one column, `c·x ≥ 1` with the error given on c, the
    /// column in [lower, upper], from a row that measured nothing.
    private func weakened(
        _ c: Double, error: Double, in range: (lower: Double, upper: Double), constant: Double = 0, constantError: Double = 0
    ) -> Result<Cut, GomoryCuts.Refusal> {
        var substitution = GomoryCuts.Substitution(structuralColumns: 1)
        (substitution.coefficient[0], substitution.coefficientError[0]) = (c, error)
        (substitution.constant, substitution.constantError) = (constant, constantError)
        return GomoryCuts.weakenedCut(
            of: substitution, row: shiftedCut([]), bounds: GomoryCuts.Bounds(lower: [range.lower], upper: [range.upper]))
    }

    @Test func theSubstitutionsRoundingWeakensTheCut() throws {
        let (e, none) = (0x1p-30, Double.infinity)
        // No error: the column as it is, whatever its bounds (`F4e_no_error`).
        let exact = try weakened(0.5, error: 0, in: (-none, none)).get()
        #expect(exact.columns == [0] && exact.coefficients == [0.5] && exact.lower == 1 && exact.family == .gomory)
        // A column in [0, 1e9]: the coefficient rises by E and nothing comes off
        // (`F4a_lower_rounded`: the cost is (c′ − c + E)·max(0, −lower)).
        let positive = try weakened(0.5, error: e, in: (0, 1e9)).get()
        #expect(positive.coefficients == [0.5 + e] && positive.lower == 1)
        // A column in [−5, ∞): the same coefficient, and 2·E·5 comes off. Nothing rounds.
        let fromMinusFive = try weakened(0.5, error: e, in: (-5, none)).get()
        #expect(fromMinusFive.coefficients == [0.5 + e] && fromMinusFive.lower == 1 - 10 * e)
        // A column with an upper bound only: the coefficient falls by E, and 2·E·max(0, upper)
        // comes off (`F4b_upper_rounded`).
        let toThree = try weakened(0.5, error: e, in: (-none, 3)).get()
        #expect(toThree.coefficients == [0.5 - e] && toThree.lower == 1 - 6 * e)
        let toMinusThree = try weakened(0.5, error: e, in: (-none, -3)).get()
        #expect(toMinusThree.coefficients == [0.5 - e] && toMinusThree.lower == 1)
        // A free column: no cut, and the refusal names the column (`F4e_free_column`).
        #expect(refusalOfTheCut(weakened(0.5, error: e, in: (-none, none))) == .unbounded(column: 0))
        var three = GomoryCuts.Substitution(structuralColumns: 3)
        (three.coefficient, three.coefficientError) = ([1, 0, 0.5], [0, 0, e])
        let free = GomoryCuts.Bounds(lower: [0, 0, -none], upper: [1, 1, none])
        #expect(refusalOfTheCut(GomoryCuts.weakenedCut(of: three, row: shiftedCut([]), bounds: free)) == .unbounded(column: 2))
        // Both bounds finite: the lower one is taken, as the row has it. On [−1e9, 0] that
        // costs 2·E·1e9, about 1.86, where the upper bound would cost nothing.
        let wide = try weakened(0.5, error: e, in: (-1e9, 0)).get()
        #expect(wide.coefficients == [0.5 + e] && wide.lower == 1 - 2e9 * e && wide.lower < -0.86)
        // A coefficient 0 with an error is a column of the cut: E upward, −E downward.
        let fromZero = try weakened(0, error: e, in: (-5, none)).get()
        #expect(fromZero.columns == [0] && fromZero.coefficients == [e] && fromZero.lower == 1 - 10 * e)
        let belowZero = try weakened(0, error: e, in: (-none, 3)).get()
        #expect(belowZero.columns == [0] && belowZero.coefficients == [-e] && belowZero.lower == 1 - 6 * e)
        // Where c + E rounds, the stored coefficient's own step is paid for
        // (`F4a_rounded_coefficient_needs_its_own_cost`): 1 + 2⁻⁶⁰ is stored as 1 + 2⁻⁵², and
        // (2⁻⁵² + 2⁻⁶⁰)·5 comes off, downward: 1 − 11·2⁻⁵³. Twice the error, 10·2⁻⁶⁰, would
        // have left 1 − 2⁻⁵³.
        let rounded = try weakened(1, error: 0x1p-60, in: (-5, none)).get()
        #expect(rounded.coefficients == [(1.0).nextUp] && rounded.lower == 1 - 11 * 0x1p-53)
        // The constant: its error comes off, and 1 + C never rounds upward.
        #expect(try weakened(0.5, error: 0, in: (0, 1), constantError: e).get().lower == 1 - e)
        #expect(try weakened(0.5, error: 0, in: (0, 1), constant: 0x1p-60).get().lower == 1)
        #expect(try weakened(0.5, error: 0, in: (0, 1), constant: -0x1p-60).get().lower == (1.0).nextDown)
        #expect(try weakened(0.5, error: 0, in: (0, 1), constant: -6.25).get().lower == -5.25)
        // A number that is not finite, or an error below 0, gives no cut and says so, on a
        // free column too.
        for bad in [Double.nan, .infinity, -e] {
            #expect(refusalOfTheCut(weakened(0.5, error: bad, in: (0, 1))) == .notFinite, "\(bad)")
            #expect(refusalOfTheCut(weakened(0.5, error: bad, in: (-none, none))) == .notFinite, "\(bad)")
            #expect(refusalOfTheCut(weakened(0.5, error: 0, in: (0, 1), constantError: bad)) == .notFinite, "\(bad)")
        }
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(refusalOfTheCut(weakened(bad, error: 0, in: (0, 1))) == .notFinite, "\(bad)")
            #expect(refusalOfTheCut(weakened(0.5, error: 0, in: (0, 1), constant: bad)) == .notFinite, "\(bad)")
        }
        // A cost that overflows: (c′ − c + E)·1e300 with E = 1e10.
        #expect(refusalOfTheCut(weakened(0.5, error: 1e10, in: (-1e300, none))) == .notFinite)
    }

    @Test func aRowsErrorRelaxesTheCutAndDoesNotRefuseIt() throws {
        // 0.5·t₀ ≥ 1 with x₀ at its lower bound 0: the cut 0.5·x₀ ≥ 1, from a row with the
        // fraction, the error of the value and the dropped terms given.
        let terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = [(0, 0.5, false, 0)]
        let bounds = GomoryCuts.Bounds(lower: [0], upper: [10])
        func cut(fraction: Double = 0.25, valueError: Double, dropped: Double) -> Result<Cut, GomoryCuts.Refusal> {
            var row = shiftedCut(terms)
            (row.fraction, row.valueError, row.dropped) = (fraction, valueError, dropped)
            return GomoryCuts.weakenedCut(of: substituted(terms, structuralColumns: 1), row: row, bounds: bounds)
        }
        // Both 0: nothing comes off for the derivation.
        let plain = try cut(valueError: 0, dropped: 0).get()
        #expect(plain.columns == [0] && plain.coefficients == [0.5] && plain.lower == 1)
        // valueError 9e-9 at f₀ = 0.25: M is 0.25 and 9e-9 / 0.25 = 3.6e-8 comes off, the
        // difference rounded downward (`G4_relaxed_rhs`). The cut is returned.
        let relaxed = try cut(valueError: 9e-9, dropped: 0).get()
        #expect(relaxed.coefficients == [0.5] && relaxed.lower <= 1 - 4 * 9e-9 && relaxed.lower >= (1 - 4 * 9e-9).nextDown)
        #expect(abs((1 - relaxed.lower) - 3.6e-8) <= 0x1p-52)
        // The same at f₀ = 0.75: M is the smaller of f₀ and 1 − f₀.
        #expect(try cut(fraction: 0.75, valueError: 9e-9, dropped: 0).get().lower == relaxed.lower)
        // dropped 1e-4 beside it: that much more.
        let both = try cut(valueError: 9e-9, dropped: 1e-4).get()
        #expect(abs((relaxed.lower - both.lower) - 1e-4) <= 0x1p-52 && both.lower <= 1 - (4 * 9e-9 + 1e-4))
        let onlyDropped = try cut(valueError: 0, dropped: 1e-4).get()
        #expect(onlyDropped.lower <= 1 - 1e-4 && onlyDropped.lower >= (1 - 1e-4).nextDown)
        // Nothing is refused here for the size of it: an error of 0.5 takes 2 off.
        #expect(try cut(valueError: 0.5, dropped: 0).get().lower == -1)
        // An error that is not a number, or below 0, is not a size.
        for bad in [Double.nan, .infinity, -1e-9] {
            #expect(refusalOfTheCut(cut(valueError: bad, dropped: 0)) == .notFinite, "\(bad)")
            #expect(refusalOfTheCut(cut(valueError: 0, dropped: bad)) == .notFinite, "\(bad)")
        }
    }

    @Test func aCorrectlyFactoredBasisWithLargeBoundsYieldsItsCut() throws {
        // Healthy input is not refused. The model of CUT-05.10: x₀ integer in [0, 10] and x₁
        // continuous basic, x₂ integer in [0, 10], x₃ in [0, 1e9] and x₄ in [0, 10] at
        // lower, the rows x₀ + x₁ + 0.25·x₂ + x₄ = 2.5 and 3·x₁ − x₃ = 0, the product's own
        // factorization. The row of x₀ is x₀ + 2⁻⁵⁴·x₁ + 0.25·x₂ + x₃/3 + x₄ = 2.5 with
        // f₀ = 0.5: the cut is 0.5·x₂ + (2/3)·x₃ + 2·x₄ ≥ 1, less what the term of x₁ costs.
        // With x₁ in [−b, b] its term is measured from −b, which moves the value of the row
        // by 2⁻⁵⁴·b: f₀ is 0.5 + 2⁻⁵⁴·b, the three coefficients are 0.25, 1/3 and 1 over it,
        // and dropping the term over its range 2b takes 2·2⁻⁵⁴·b / f₀ off the right-hand side:
        // 2.2e-7 at b = 1e9 and 0.19986 at b = 1e15, where the coefficients are 0.45004,
        // 0.60005 and 1.80014 (the row of the specification names the coefficients at 1e9
        // only). Measured: `lower` 0.99999977596 and 0.80014388, the violation at the point
        // of the LP the same, and 64 feasible integer points on the grid.
        let lpPoint: [Double] = [2.5, 0, 0, 0, 0]
        for (bound, lowers, least) in [(1e9, (1 - 1e-5)...1.0, 0.99), (1e15, 0.79...0.81, 0.79)] {
            let (lp, basis, tableau) = try modelOfTheElimination(x1: (-bound, bound))
            let cut = try GomoryCuts.gomoryCut(
                fromRow: tableau.row(ofBasicColumn: 0), lp: lp, basis: basis, x: lpPoint, minEfficacy: 0).get()
            // No term on x₁, and the three coefficients of the formula.
            try #require(cut.columns == [2, 3, 4], "±\(bound): \(cut)")
            let f0 = 0.5 + 0x1p-54 * bound
            let formula = [0.25 / f0, 1.0 / 3 / f0, 1 / f0]
            #expect(zip(cut.coefficients, formula).allSatisfy { abs($0 - $1) <= 1e-9 }, "±\(bound): \(cut)")
            if bound == 1e9 {
                #expect(zip(cut.coefficients, [0.5, 2.0 / 3, 2]).allSatisfy { abs($0 - $1) <= 1e-6 }, "\(cut)")
                #expect(abs(cut.lower - 0.99999977596) <= 1e-10, "\(cut.lower)")
            } else {
                #expect(abs(cut.lower - 0.80014388) <= 1e-8, "\(cut.lower)")
            }
            #expect(lowers.contains(cut.lower), "±\(bound): \(cut.lower)")
            #expect(cut.violation(at: lpPoint) > least, "±\(bound): \(cut.violation(at: lpPoint))")
            // It holds at every feasible integer point of the grid x₂ ∈ 0…10,
            // x₃ ∈ {0, 0.75, 1.5, 3}, x₄ ∈ {0, 0.25, …, 10}, with x₁ = x₃ / 3 and x₀ from the
            // first row, an integer in [0, 10].
            var points = 0
            for x2 in 0...10 {
                for x3 in [0, 0.75, 1.5, 3] {
                    for quarters in 0...40 {
                        let (x1, x4) = (x3 / 3, 0.25 * Double(quarters))
                        let x0 = 2.5 - x1 - 0.25 * Double(x2) - x4
                        let point = [x0, x1, Double(x2), x3, x4]
                        guard x0 == x0.rounded(), isAPoint(of: lp, point) else { continue }
                        points += 1
                        #expect(cut.violation(at: point) <= 0, "±\(bound), \(point): \(cut.violation(at: point))")
                    }
                }
            }
            #expect(points == 64, "±\(bound): \(points)")
        }
    }

    @Test func theCutOfARowWithAMissHoldsAtEveryFeasiblePoint() throws {
        // The defect is repaired. The model and the off factorization of
        // `theRowErrorCoversAMissAtEveryFeasiblePoint` (CUT-04.4): the row of x₀ is
        // x₀ − 1e-12·x₁ + 0.25·x₂ + (1 − 1e-6)·x₃ = 2.5, where the true row has 1 on x₃.
        let (lp, basis, tableau) = try modelWithASolveThatIsOff()
        let lpPoint: [Double] = [2.5, 0, 0, 0]
        let row = tableau.row(ofBasicColumn: 0)
        // The plain formula on the row without its basic terms, f₀ = 0.5: γ = a / f₀ on the
        // integer x₂, whose fraction 0.25 is below f₀, and on the continuous x₃:
        // 0.5·x₂ + 1.999998·x₃ ≥ 1.
        let a2 = try #require(onColumn(2, of: row).first)
        let a3 = try #require(onColumn(3, of: row).first)
        let (gamma2, gamma3) = (a2 / 0.5, a3 / 0.5)
        #expect(gamma2 == 0.5 && abs(gamma3 - 1.999998) <= 1e-12, "\(gamma2), \(gamma3)")
        // At the feasible integer point (2, −500000, 0, 0.5) its left side is 0.999999: it
        // is violated by 1e-6, far more than the 2e-9 that the fixed relaxation of §6.7 covers.
        let far: [Double] = [2, -500_000, 0, 0.5]
        try #require(isAPoint(of: lp, far))
        let plain = gamma2 * far[2] + gamma3 * far[3]
        #expect(plain < 1 - 9e-7 && 1 - plain > 2e-9, "\(plain)")
        // The cut of the product holds there, and at each of the 13 feasible integer points
        // of the grid; the point of the LP violates it.
        let cut = try GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: lpPoint, minEfficacy: 0).get()
        #expect(cut.violation(at: far) <= 0, "\(cut.violation(at: far))")
        let points = pointsOfTheModelWithASolveThatIsOff()
        try #require(points.count == 13 && points.contains(far))
        var least = Double.infinity
        for point in points {
            try #require(isAPoint(of: lp, point), "\(point)")
            #expect(cut.violation(at: point) <= 0, "\(point): \(cut.violation(at: point))")
            least = min(least, -cut.violation(at: point))
        }
        #expect(cut.violation(at: lpPoint) > 0.99, "\(cut.violation(at: lpPoint))")
        // Measured: 0.500001·x₂ + 2.000002·x₃ ≥ 0.999995998 (the term of x₁, measured from
        // −1e6, moves f₀ to 0.5 − 1e-6 and is dropped), with 5.0e-6 to spare at the least,
        // at (2, −500000, 0, 0.5) among others, and violated by 0.999996 at the point of the LP.
        #expect(cut.columns == [2, 3] && abs(least - 5.0e-6) <= 5.0e-6 * 1e-2, "\(cut), \(least)")
        #expect(abs(cut.violation(at: lpPoint) - 0.999996) <= 1e-6)
    }

    @Test func theCutsOfTheNetlibProblemsEndToEnd() async throws {
        // A record, beside the preview of `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`:
        // what `gomoryCut` does with the row of every basic structural column of the 13
        // netlib LPs, each at its optimum, every structural column flagged integer, the
        // problem's own bounds, `minEfficacy` 0. It claims nothing of the product beyond
        // the counts, which are asserted as measured.
        //
        // Of the 1,045 rows `gomoryRow` refuses 425 (416 for the fraction, 9 with no term)
        // and accepts 620. Of those `gomoryCut` returns 388 and refuses 232, every one as
        // `.cleaned`: none as `.unbounded` (no column without a bound carries a rounding
        // error of the substitution), none as `.notFinite`, none otherwise.
        //
        //   problem   accepted returned violated cleaned (dense before) | a drop  a raise
        //   afiro           13       13       13       0              0 |      0        9
        //   sc50a           41       41       41       0              0 |     15       41
        //   sc50b           31       31       31       0              0 |      7       31
        //   sc105           85       85       85       0              0 |     45       85
        //   kb2             23       17       17       6              0 |     17       17
        //   adlittle        39       39       39       0              0 |     30       34
        //   blend           53       53       53       0              0 |     36       53
        //   share2b         39       38       38       1              0 |     26       34
        //   stocfor1        60       52       52       8              2 |     28       48
        //   scagr7          81        9        9      72             72 |      0        0
        //   beaconfd        52        9        9      43             43 |      0        5
        //   israel          59        1        1      58             58 |      0        0
        //   degen2          44        0        0      44             44 |      0        0
        //   all            620      388      388     232            219 |    204      357
        //
        // "dense before": the cut had more columns than `max(Cut.supportFloor, n / 2)`
        // before the cleaning; what the other 13 were rejected for is not seen from outside
        // (`clean` gives `nil`). "a drop", "a raise": of the cuts returned, those with fewer
        // columns than before the cleaning, and those with a coefficient that is not the
        // one before it. Every cut returned is violated at the point of the LP: by 0.1384
        // at the least, 0.99285 at the median, 225 by more than 0.99 and 382 by more than
        // 0.5; none has an efficacy below the 1e-5 that the options default to.
        //
        // Beside the preview (of the same 620 rows: 321 kept above 99%, 560 above 50%, 46
        // lost, 215 too dense): the product hands out 388, 225 of them above 99% and 382
        // above 50%, and loses 232, 219 of them dense. The two are comparable in the rows
        // and in the rule for the small coefficients only: the preview counted the dense
        // cuts and kept them, its sums were to nearest and carried no error, and it applied
        // neither the relaxation of §6.7 nor the tests of the dynamism and of the efficacy;
        // its 46 lost and its 215 dense overlap, which the product's counts do not show.
        let names = ReferenceValues.netlib.map(\.name)
        let zeros = [Int](repeating: 0, count: names.count)
        var (accepted, returned, violated, cleaned, tooDense) = (zeros, zeros, zeros, zeros, zeros)
        var (unbounded, notFinite, other, withADrop, withARaise, belowTheDefault) = (zeros, zeros, zeros, zeros, zeros, zeros)
        var refusedRows: [String: Int] = [:]
        var violations: [Double] = []
        for (k, solved) in try await solvedNetlibProblems().enumerated() {
            let (lp, basis, n) = (solved.lp, solved.basis, solved.lp.n)
            let tableau = try Tableau(lp: lp, basis: basis, x: solved.x)
            let bounds = GomoryCuts.bounds(of: lp)
            var flags = GomoryCuts.integerFlags(of: lp)
            for j in 0..<n { flags[j] = true }
            for column in tableau.basic where Int(column) < n {
                let row = tableau.row(ofBasicColumn: Int(column))
                let gomory: GomoryCuts.GomoryRow
                switch GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: solved.x, bounds: bounds, integer: flags) {
                case .success(let result): gomory = result
                case .failure(let reason):
                    refusedRows[String("\(reason)".prefix { $0 != "(" }), default: 0] += 1
                    continue
                }
                accepted[k] += 1
                // The cut before the cleaning, by the product's own steps.
                var substitution = GomoryCuts.Substitution(structuralColumns: n)
                substitution.substituteStructurals(of: gomory)
                substitution.substituteLogicals(of: gomory, lp: lp)
                let before = try? GomoryCuts.weakenedCut(of: substitution, row: gomory, bounds: bounds).get()
                let result = GomoryCuts.gomoryCut(
                    fromRow: row, lp: lp, basis: basis, x: solved.x, bounds: bounds, integer: flags, minEfficacy: 0)
                switch result {
                case .success(let cut):
                    returned[k] += 1
                    let violation = cut.violation(at: solved.x)
                    violations.append(violation)
                    if violation > 0 { violated[k] += 1 }
                    if cut.efficacy < 1e-5 { belowTheDefault[k] += 1 }
                    if let before {
                        if before.columns.count > cut.columns.count { withADrop[k] += 1 }
                        let was = Dictionary(uniqueKeysWithValues: zip(before.columns, before.coefficients))
                        if zip(cut.columns, cut.coefficients).contains(where: { was[$0] != $1 }) { withARaise[k] += 1 }
                    }
                case .failure(.cleaned):
                    cleaned[k] += 1
                    if let before, before.columns.count > max(Cut.supportFloor, n / 2) { tooDense[k] += 1 }
                case .failure(.unbounded): unbounded[k] += 1
                case .failure(.notFinite): notFinite[k] += 1
                case .failure: other[k] += 1
                }
            }
        }
        violations.sort()
        let table = """
            accepted \(accepted) returned \(returned) violated \(violated) cleaned \(cleaned) dense before \(tooDense) \
            unbounded \(unbounded) notFinite \(notFinite) other \(other) a drop \(withADrop) a raise \(withARaise) \
            below 1e-5 \(belowTheDefault) refused rows \(refusedRows.sorted { $0.key < $1.key }) \
            violations \(violations.first ?? .nan) … \(violations.isEmpty ? .nan : violations[violations.count / 2]) … \
            \(violations.last ?? .nan), \(violations.count { $0 > 0.99 }) above 0.99, \(violations.count { $0 > 0.5 }) above 0.5
            """
        #expect(names.count == 13 && refusedRows == ["fraction": 416, "noTerm": 9], "\(table)")
        #expect(accepted == [13, 41, 31, 85, 23, 39, 53, 39, 60, 81, 52, 59, 44], "\(table)")
        #expect(returned == [13, 41, 31, 85, 17, 39, 53, 38, 52, 9, 9, 1, 0] && violated == returned, "\(table)")
        #expect(cleaned == [0, 0, 0, 0, 6, 0, 0, 1, 8, 72, 43, 58, 44], "\(table)")
        #expect(tooDense == [0, 0, 0, 0, 0, 0, 0, 0, 2, 72, 43, 58, 44], "\(table)")
        #expect(unbounded == zeros && notFinite == zeros && other == zeros && belowTheDefault == zeros, "\(table)")
        #expect(withADrop == [0, 15, 7, 45, 17, 30, 36, 26, 28, 0, 0, 0, 0], "\(table)")
        #expect(withARaise == [9, 41, 31, 85, 17, 34, 53, 34, 48, 0, 5, 0, 0], "\(table)")
        try #require(violations.count == 388, "\(table)")
        #expect(relativelyClose(violations[0], 0.138373267, 1e-3) && relativelyClose(violations[194], 0.99284743, 1e-3), "\(table)")
        #expect(violations.count { $0 > 0.99 } == 225 && violations.count { $0 > 0.5 } == 382, "\(table)")
    }

    /// The reason a row has no cut in structural space; `nil` when it has one.
    private func refusalOfTheCut(_ result: Result<Cut, GomoryCuts.Refusal>) -> GomoryCuts.Refusal? {
        if case .failure(let reason) = result { return reason }
        return nil
    }
}
