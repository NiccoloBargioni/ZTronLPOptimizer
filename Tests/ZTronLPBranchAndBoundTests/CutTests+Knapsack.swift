// The knapsack row of a problem row (CUT-08, §6.6):
// `KnapsackCoverCuts.knapsackRow(row:upperSide:lp:bounds:integer:)`. Every expected number is
// worked in the comment of its test, in exact arithmetic; none is taken from the function.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: Helpers (named `knapsack…`: the helpers of the other files are private to them)

    /// A problem from dense rows. Unless said otherwise every column is binary (an integer
    /// column in [0, 1]) and a row has no side.
    private func knapsackLP(
        _ rows: [[Double]], rl: [Double]? = nil, ru: [Double]? = nil, xl: [Double]? = nil, xu: [Double]? = nil,
        integer: [Int]? = nil
    ) -> CompiledLP {
        let (n, m) = (rows[0].count, rows.count)
        return denseMIP(
            c: [Double](repeating: 0, count: n), rows: rows,
            rl: rl ?? [Double](repeating: -.infinity, count: m), ru: ru ?? [Double](repeating: .infinity, count: m),
            xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: 1, count: n),
            integer: integer ?? Array(0..<n))
    }

    /// Expects a knapsack row with these items, in this order, and this capacity, bit for bit.
    private func knapsackExpect(
        _ k: KnapsackRow?, columns: [Int32], weights: [Double], complemented: [Bool], capacity: Double,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let k else {
            Issue.record("no knapsack row", sourceLocation: sourceLocation)
            return
        }
        #expect(k.items.map { $0.column } == columns, sourceLocation: sourceLocation)
        #expect(k.items.map { $0.weight } == weights, sourceLocation: sourceLocation)
        #expect(k.items.map { $0.complemented } == complemented, sourceLocation: sourceLocation)
        #expect(k.capacity == capacity, sourceLocation: sourceLocation)
    }

    // MARK: CUT-08.1: the upper side of a row over binaries

    @Test func aPureKnapsackIsExtracted() {
        // 3x + 4y + 5z ≤ 8 over binaries: the row is its own knapsack row. Weights 3, 4, 5 on
        // columns 0, 1, 2, none complemented, capacity 8 (3 + 4 + 5 = 12 > 8: a cover exists).
        let lp = knapsackLP([[3, 4, 5]], ru: [8])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 5], complemented: [false, false, false], capacity: 8)
    }

    @Test func theItemsAreTheRowsColumnsInTheirOrder() {
        // Row 0: 3·x₀ + 5·x₂ + 4·x₃ ≤ 8; row 1: 6·x₁ + 2·x₃ ≤ 7. Column 1 has no entry in
        // row 0 and is no item of it; columns 0 and 2 none in row 1. The items come in the
        // order of the columns (0, 2, 3), not of the weights (3, 5, 4). 12 > 8 and 8 > 7.
        let lp = knapsackLP([[3, 0, 5, 4], [0, 6, 0, 2]], ru: [8, 7])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 2, 3], weights: [3, 5, 4], complemented: [false, false, false], capacity: 8)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 1, upperSide: true, lp: lp),
            columns: [1, 3], weights: [6, 2], complemented: [false, false], capacity: 7)
    }

    @Test func aStoredZeroIsNoItemAndNeedsNoBound() {
        // 3·x₀ + 0·w + 4·x₂ + 5·x₃ ≤ 8 with the 0 stored (the matrix is built entry by entry:
        // `fromTriplets` would leave it out), on a continuous column w without a bound on
        // either side. The 0 is no item and its column is not looked at: columns 0, 2, 3,
        // weights 3, 4, 5, capacity 8.
        let a = SparseCSC(rows: 1, cols: 4, colStart: [0, 1, 2, 3, 4], rowIndex: [0, 0, 0, 0], values: [3, 0, 4, 5])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0, 0], sense: .minimize, xl: [0, -.infinity, 0, 0], xu: [1, .infinity, 1, 1],
            rl: [-.infinity], ru: [8], integerColumns: [0, 2, 3])
        #expect(lp.aT.values == [3, 0, 4, 5], "the zero is stored")
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 2, 3], weights: [3, 4, 5], complemented: [false, false, false], capacity: 8)
    }

    @Test func anUpperSideWithoutABoundGivesNoRow() {
        // 3x + 4y + 5z with ru = +∞: there is no upper side, `nil`. With ru = 8 the same row
        // gives one (capacity 8).
        let none = knapsackLP([[3, 4, 5]], rl: [1])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: none) == nil)
        let some = knapsackLP([[3, 4, 5]], rl: [1], ru: [8])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: some)?.capacity == 8)
    }

    // MARK: CUT-08.2: the lower side

    @Test func bothSidesOfARangedRowAreExtracted() {
        // 2 ≤ x + y + z ≤ 2.5 over binaries. The upper side as it is: weights 1, 1, 1,
        // capacity 2.5 (3 > 2.5). The lower side negated (K2): −x − y − z ≤ −2, every
        // coefficient below 0. (Until CUT-08.3 this test expected that row as it stands,
        // weights −1, −1, −1 and capacity −2. Since CUT-08.3 the same row comes back
        // complemented:) (1 − x) + (1 − y) + (1 − z) ≤ −2 + 3 = 1: weights 1, 1, 1, all three
        // complemented, capacity 1 (`K7c_lower_knapsack`; 3 > 1).
        let lp = knapsackLP([[1, 1, 1]], rl: [2], ru: [2.5])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [1, 1, 1], complemented: [false, false, false], capacity: 2.5)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: lp),
            columns: [0, 1, 2], weights: [1, 1, 1], complemented: [true, true, true], capacity: 1)
    }

    @Test func aRowWithOnlyALowerSideGivesOnlyThatRow() {
        // −6 ≤ −2x − 3y − 4z, no upper side. Negated: 2x + 3y + 4z ≤ 6: weights 2, 3, 4, none
        // complemented, capacity −(−6) = 6 (9 > 6). The upper side gives nothing.
        let lp = knapsackLP([[-2, -3, -4]], rl: [-6])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: lp),
            columns: [0, 1, 2], weights: [2, 3, 4], complemented: [false, false, false], capacity: 6)
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp) == nil)
    }

    @Test func anEqualityRowGivesTwoRows() {
        // 3x + 4y + 5z = 7. The upper side: weights 3, 4, 5, capacity 7 (12 > 7). The lower
        // side negated: −3x − 4y − 5z ≤ −7. (Until CUT-08.3 this test expected that row as it
        // stands, weights −3, −4, −5 and capacity −7. Since CUT-08.3, complemented:)
        // 3(1 − x) + 4(1 − y) + 5(1 − z) ≤ −7 + 3 + 4 + 5 = 5: weights 3, 4, 5, all three
        // complemented, capacity 5 (12 > 5).
        let lp = knapsackLP([[3, 4, 5]], rl: [7], ru: [7])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 5], complemented: [false, false, false], capacity: 7)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 5], complemented: [true, true, true], capacity: 5)
    }

    @Test func aLowerSideWithoutABoundGivesNoRow() {
        // −2x − 3y − 4z ≤ 3 with rl = −∞: there is no lower side, `nil`. With rl = −6 the
        // same row gives one (capacity 6, as above).
        let none = knapsackLP([[-2, -3, -4]], ru: [3])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: none) == nil)
        let some = knapsackLP([[-2, -3, -4]], rl: [-6], ru: [3])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: some)?.capacity == 6)
    }

    // MARK: CUT-08.3: binaries with a negative coefficient are complemented

    @Test func negativeCoefficientsAreComplemented() {
        // 3x − 2y ≤ 2 over binaries. With y = 1 − ȳ: 3x − 2(1 − ȳ) ≤ 2, 3x + 2ȳ ≤ 4
        // (`K7a_complement`): weights 3 and 2, y complemented, capacity 2 − (−2) = 4 (5 > 4).
        let lp = knapsackLP([[3, -2]], ru: [2])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1], weights: [3, 2], complemented: [false, true], capacity: 4)
    }

    @Test func theCapacityTakesEveryComplementedCoefficient() {
        // −6 ≤ 5x − 3y − 4z + 2t ≤ 1 over binaries.
        // Upper side: y and z complemented, capacity 1 − (−3) − (−4) = 8; weights 5, 3, 4, 2
        // (14 > 8).
        // Lower side, negated: −5x + 3y + 4z − 2t ≤ 6: x and t complemented, capacity
        // 6 − (−5) − (−2) = 13; the same weights (14 > 13).
        let lp = knapsackLP([[5, -3, -4, 2]], rl: [-6], ru: [1])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2, 3], weights: [5, 3, 4, 2], complemented: [false, true, true, false], capacity: 8)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: lp),
            columns: [0, 1, 2, 3], weights: [5, 3, 4, 2], complemented: [true, false, false, true], capacity: 13)
    }

    @Test func theCapacityIsRoundedUpward() {
        // x − 0.1·y − 0.7·z ≤ 0 over binaries: capacity 0 + 0.1 + 0.7 over the doubles 0.1 and
        // 0.7. 0 + 0.1 is exact. The exact sum of the two doubles is
        // 28823037615171173 / 2⁵⁵ (`Fraction(0.1) + Fraction(0.7)`), which is no double: the
        // nearest one, what `0.1 + 0.7` computes, is 0.7999999999999999 and lies below it,
        // the next one up is the double 0.8 and lies above. A capacity of 0.7999999999999999
        // would be a row that the point x = 0, y = z = 0 (ȳ = z̄ = 1, weight exactly that
        // sum) does not satisfy, though it satisfies the problem row (0 ≤ 0). Upward (K3): 0.8.
        let lp = knapsackLP([[1, -0.1, -0.7]], ru: [0])
        #expect(0.1 + 0.7 == 0.7999999999999999 && (0.1 + 0.7).nextUp == 0.8, "the sum rounds downward to nearest")
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [1, 0.1, 0.7], complemented: [false, true, true], capacity: 0.8)
    }

    // MARK: CUT-08.4: every other column is replaced by the bound that weakens the row

    @Test func aBoundedContinuousColumnIsSubstituted() {
        // 3x + 4y + w ≤ 9, w continuous in [1, 5]. The coefficient of w is 1 > 0: its lower
        // bound 1 weakens the row, 3x + 4y ≤ 9 − 1·1 = 8 (`K7b_bound`): weights 3 and 4,
        // capacity 8, and w is no item. (Until CUT-08.5 this test expected that row. Its
        // weights fit, 3 + 4 = 7 ≤ 8: since CUT-08.5 it has no cover and gives no row. The
        // capacity 8 of the row's example is shown on the row below, which has one.)
        let lp = knapsackLP([[3, 4, 1]], ru: [9], xl: [0, 0, 1], xu: [1, 1, 5], integer: [0, 1])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp) == nil)
        // The same with a third binary, 3x + 4y + 2z + w ≤ 9: weights 3, 4, 2, capacity
        // 9 − 1·1 = 8 (9 > 8: a cover exists).
        let lp2 = knapsackLP([[3, 4, 2, 1]], ru: [9], xl: [0, 0, 0, 1], xu: [1, 1, 1, 5], integer: [0, 1, 2])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp2),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false], capacity: 8)
    }

    @Test func anUnboundedColumnSkipsTheRow() {
        // 3x + 4y + 2z + w ≤ 9, w continuous. Its coefficient 1 > 0 asks for the lower bound.
        // w in (−∞, 5]: there is none, `nil`. w in [1, +∞): the lower bound is 1 and the upper
        // one is not read, capacity 9 − 1 = 8.
        let below = knapsackLP([[3, 4, 2, 1]], ru: [9], xl: [0, 0, 0, -.infinity], xu: [1, 1, 1, 5], integer: [0, 1, 2])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: below) == nil)
        let above = knapsackLP([[3, 4, 2, 1]], ru: [9], xl: [0, 0, 0, 1], xu: [1, 1, 1, .infinity], integer: [0, 1, 2])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: above),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false], capacity: 8)
        // 3x + 4y + 2z − w ≤ 9: the coefficient −1 < 0 asks for the upper bound. w in
        // [−5, +∞): none, `nil`. w in (−∞, −1]: capacity 9 − (−1)·(−1) = 8.
        let noUpper = knapsackLP([[3, 4, 2, -1]], ru: [9], xl: [0, 0, 0, -5], xu: [1, 1, 1, .infinity], integer: [0, 1, 2])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: noUpper) == nil)
        let noLower = knapsackLP([[3, 4, 2, -1]], ru: [9], xl: [0, 0, 0, -.infinity], xu: [1, 1, 1, -1], integer: [0, 1, 2])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: noLower),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false], capacity: 8)
    }

    @Test func eachSignOfTheCoefficientTakesItsOwnBound() {
        // Row 0: 3x + 4y + 2z + 2w − 3v ≤ 15. Row 1: 35 ≤ the same. x, y, z binary, w
        // continuous in [2, 7], v continuous in [−6, −1].
        // Upper side: w has 2 > 0, lower bound 2: 2·2 = 4 off; v has −3 < 0, upper bound −1:
        // (−3)·(−1) = 3 off. Capacity 15 − 4 − 3 = 8, weights 3, 4, 2 (9 > 8). (The other
        // bounds would give 15 − 14 − 18 = −17.)
        // Lower side, negated: −3x − 4y − 2z − 2w + 3v ≤ −35. x, y, z complemented: 3 + 4 + 2
        // on. w has −2 < 0, upper bound 7: (−2)·7 = −14 off. v has 3 > 0, lower bound −6:
        // 3·(−6) = −18 off. Capacity −35 + 9 + 14 + 18 = 6, weights 3, 4, 2 (9 > 6).
        let lp = knapsackLP(
            [[3, 4, 2, 2, -3], [3, 4, 2, 2, -3]], rl: [-.infinity, 35], ru: [15, .infinity],
            xl: [0, 0, 0, 2, -6], xu: [1, 1, 1, 7, -1], integer: [0, 1, 2])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false], capacity: 8)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 1, upperSide: false, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [true, true, true], capacity: 6)
    }

    @Test func anIntegerColumnWithOtherBoundsIsSubstituted() {
        // 3x + 4y + 2z − 2g ≤ 2, g an integer column in [0, 3]: integer, not binary, and no
        // item. Its coefficient −2 < 0 takes the upper bound 3: capacity 2 − (−2)·3 = 8
        // (9 > 8).
        let lp = knapsackLP([[3, 4, 2, -2]], ru: [2], xu: [1, 1, 1, 3])
        #expect(lp.integerColumns == [0, 1, 2, 3])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false], capacity: 8)
    }

    @Test func aBinaryFixedByTheBoundsHandedInIsSubstituted() {
        // 3x + 4y + 5z + 2t ≤ 10 over binaries. With the problem's bounds: four items,
        // capacity 10 (14 > 10). With t fixed at 1 by the bounds handed in ([1, 1]): t is no
        // binary there, its coefficient 2 > 0 takes the lower bound 1, capacity 10 − 2 = 8,
        // three items (12 > 8). With t fixed at 0 ([0, 0]): capacity 10 − 0 = 10, three
        // items (12 > 10).
        let lp = knapsackLP([[3, 4, 5, 2]], ru: [10])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2, 3], weights: [3, 4, 5, 2], complemented: [false, false, false, false], capacity: 10)
        let atOne = GomoryCuts.Bounds(lower: [0, 0, 0, 1], upper: [1, 1, 1, 1])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: atOne),
            columns: [0, 1, 2], weights: [3, 4, 5], complemented: [false, false, false], capacity: 8)
        let atZero = GomoryCuts.Bounds(lower: [0, 0, 0, 0], upper: [1, 1, 1, 0])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: atZero),
            columns: [0, 1, 2], weights: [3, 4, 5], complemented: [false, false, false], capacity: 10)
        // A bound that is a NaN, on a column of the row: no row.
        let broken = GomoryCuts.Bounds(lower: [0, 0, 0, .nan], upper: [1, 1, 1, 1])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: broken) == nil)
    }

    @Test func aSubstitutedProductIsRoundedUpward() {
        // 3x + 4y + 2z − 0.1·w ≤ 0, w continuous in [0, 0.3]: the coefficient is below 0, the
        // upper bound is used, capacity 0 + 0.1·0.3 over the doubles 0.1 and 0.3. Their exact
        // product (`Fraction(0.1) * Fraction(0.3)`) is no double: the nearest one, what
        // `0.1 * 0.3` computes, is 0.03 and lies below it; the next one up is
        // 0.030000000000000002. The sum with 0 is exact.
        let lp = knapsackLP([[3, 4, 2, -0.1]], ru: [0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 0.3], integer: [0, 1, 2])
        #expect(0.1 * 0.3 == 0.03 && (0.03).nextUp == 0.030000000000000002)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false],
            capacity: 0.030000000000000002)
        // 3x + 4y + 2z + 0.3·w ≤ 2, w continuous in [0.3, 1]: the lower bound, capacity
        // 2 − 0.3·0.3. The exact product of the doubles is below the double 0.09 that
        // `0.3 * 0.3` computes: −0.09 would take too much off, and the product rounded upward
        // is −0.08999999999999998. 2 plus that is no double: to nearest 1.91, below the
        // exact capacity (`Fraction(1.91) < 2 - Fraction(0.3) ** 2`); upward
        // 1.9100000000000001. `2 - 0.3 * 0.3`, to nearest throughout, is 1.91 as well.
        let lp2 = knapsackLP([[3, 4, 2, 0.3]], ru: [2], xl: [0, 0, 0, 0.3], xu: [1, 1, 1, 1], integer: [0, 1, 2])
        #expect(2 - 0.3 * 0.3 == 1.91 && (1.91).nextUp == 1.9100000000000001)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp2),
            columns: [0, 1, 2], weights: [3, 4, 2], complemented: [false, false, false],
            capacity: 1.9100000000000001)
    }

    @Test func theOtherBoundWouldCutOffAFeasiblePoint() {
        // `K8_other_bound_fails`: 3x + w ≤ 4, x binary, w continuous in [1, 5]. The lower
        // bound gives 3x ≤ 4 − 1 = 3; the upper one would give 3x ≤ 4 − 5 = −1, which the
        // point x = 1, w = 1 of the row (4 ≤ 4) does not satisfy (3 > −1). (Until CUT-08.5
        // this test expected the row 3x ≤ 3 and checked the point against it. Its one
        // weight fits, 3 ≤ 3: since CUT-08.5 it has no cover and gives no row. The point is
        // checked against the row below, which has one.)
        let lp = knapsackLP([[3, 1]], ru: [4], xl: [0, 1], xu: [1, 5], integer: [0])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp) == nil)
        // 3x + 2y + w ≤ 4, y a second binary: weights 3 and 2, capacity 4 − 1·1 = 3 (5 > 3).
        // The point x = 1, y = 0, w = 1 is within the bounds and satisfies the row
        // (3 + 0 + 1 = 4 ≤ 4), and the row returned: 3·1 + 2·0 = 3 ≤ 3. With the upper bound
        // 5 the capacity would be 4 − 5 = −1, and 3 > −1: that row would cut the point off.
        let lp2 = knapsackLP([[3, 2, 1]], ru: [4], xl: [0, 0, 1], xu: [1, 1, 5], integer: [0, 1])
        let k2 = KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp2)
        knapsackExpect(k2, columns: [0, 1], weights: [3, 2], complemented: [false, false], capacity: 3)
        let point2: [Double] = [1, 0, 1]
        #expect(3 * point2[0] + 2 * point2[1] + point2[2] <= 4, "the point satisfies the problem row")
        if let k2 {
            let weight = k2.items.reduce(0.0) { $0 + $1.weight * point2[Int($1.column)] }   // 3·1 + 2·0, exact
            #expect(weight <= k2.capacity, "the point satisfies the knapsack row")
            #expect(weight > 4 - 1 * 5, "and would not with the other bound")
        }
    }

    // MARK: CUT-08.5: rows without a cover

    @Test func rowsWithoutACoverAreSkipped() {
        // A row with no binaries: 2w + 3v ≤ 4, both continuous in [0, 1]. Capacity
        // 4 − 2·0 − 3·0 = 4 and no item.
        let noBinary = knapsackLP([[2, 3]], ru: [4], integer: [])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: noBinary) == nil)
        // x + y ≤ 5 over binaries: 1 + 1 = 2 ≤ 5, no cover (`K7d_no_cover`).
        let fits = knapsackLP([[1, 1]], ru: [5])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: fits) == nil)
        // 3x + 4y + w ≤ 2, w continuous in [3, 5]: the capacity ends at 2 − 1·3 = −1.
        let negative = knapsackLP([[3, 4, 1]], ru: [2], xl: [0, 0, 3], xu: [1, 1, 5], integer: [0, 1])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: negative) == nil)
    }

    @Test func aRowWithoutABinaryLeftGivesNoRow() {
        // 3x + 4y ≤ 5 over binaries gives weights 3 and 4, capacity 5 (7 > 5). With both
        // fixed at 0 by the bounds handed in neither is binary: capacity 5 − 0 − 0 = 5 ≥ 0
        // and no item, `nil` for that reason alone.
        let lp = knapsackLP([[3, 4]], ru: [5])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp),
            columns: [0, 1], weights: [3, 4], complemented: [false, false], capacity: 5)
        let fixed = GomoryCuts.Bounds(lower: [0, 0], upper: [0, 0])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp, bounds: fixed) == nil)
        // 2g + w ≤ 4, g an integer column in [0, 3], w continuous in [0, 1]: capacity 4,
        // no item.
        let others = knapsackLP([[2, 1]], ru: [4], xu: [3, 1], integer: [0])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: others) == nil)
    }

    @Test func aNegativeCapacityGivesNoRow() {
        // 3x + 4y + w ≤ 2, w continuous. w in [3, 5]: capacity 2 − 3 = −1 < 0, `nil` (K6:
        // 3 + 4 = 7 > −1, so it is not the weights that fit). w in [2, 5]: capacity
        // 2 − 2 = 0, which is not below 0: weights 3 and 4, capacity 0.
        let below = knapsackLP([[3, 4, 1]], ru: [2], xl: [0, 0, 3], xu: [1, 1, 5], integer: [0, 1])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: below) == nil)
        let zero = knapsackLP([[3, 4, 1]], ru: [2], xl: [0, 0, 2], xu: [1, 1, 5], integer: [0, 1])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: zero),
            columns: [0, 1], weights: [3, 4], complemented: [false, false], capacity: 0)
        // The lower side of 9 ≤ 3x + 4y: −3x − 4y ≤ −9, complemented 3x̄ + 4ȳ ≤ −9 + 7 = −2.
        let lower = knapsackLP([[3, 4]], rl: [9])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: false, lp: lower) == nil)
    }

    @Test func weightsThatSumToAtMostTheCapacityGiveNoRow() {
        // 3x + 4y ≤ ru over binaries; 3 + 4 = 7 exactly.
        // ru = 7: the weights sum to the capacity, `nil`. ru = the double above 7
        // (7.000000000000001): `nil`. ru = the double below 7 (6.999999999999999): the sum
        // is one unit in the last place above the capacity, a row.
        let equal = knapsackLP([[3, 4]], ru: [7])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: equal) == nil)
        let above = knapsackLP([[3, 4]], ru: [(7.0).nextUp])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: above) == nil)
        let below = knapsackLP([[3, 4]], ru: [(7.0).nextDown])
        #expect((7.0).nextDown == 6.999999999999999)
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: below),
            columns: [0, 1], weights: [3, 4], complemented: [false, false], capacity: 6.999999999999999)
        // The sum of the weights is rounded upward. 0.1·x + 0.7·y ≤ 0.7999999999999999: the
        // exact sum of the doubles 0.1 and 0.7 is 28823037615171173 / 2⁵⁵, above that
        // capacity (the double `0.1 + 0.7`, see `theCapacityIsRoundedUpward`): {x, y} is a
        // cover, and the row is returned. A sum to nearest would equal the capacity and
        // lose it. With ru = 0.8, the double above the exact sum, the weights fit: `nil`.
        let cover = knapsackLP([[0.1, 0.7]], ru: [0.7999999999999999])
        knapsackExpect(
            KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: cover),
            columns: [0, 1], weights: [0.1, 0.7], complemented: [false, false], capacity: 0.7999999999999999)
        let fit = knapsackLP([[0.1, 0.7]], ru: [0.8])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: fit) == nil)
    }

    // MARK: Generated rows

    @Test func theKnapsackRowHoldsWhereTheProblemRowDoes() {
        // 300 rows from a fixed seed, 2 to 6 columns, every number an integer or a half, both
        // sides. Everything is checked in integers: `a2`, `l2`, `u2`, `rl2`, `ru2` are twice
        // the coefficients, bounds and sides (`nil`: no bound), so a product of two of them
        // is four times the product, and every double involved is exact.
        // 1. The row returned is the one worked here in integers, or `nil` where that has a
        //    reason for none (no side, no bound to substitute, no binary, a capacity below
        //    0, weights that fit).
        // 2. At every 0/1 point of the binaries and every corner of the other columns'
        //    bounds (a side without a bound: a point 5 beyond the other) that satisfies the
        //    side of the problem row, the row returned holds: Σ w·x̂ ≤ capacity.
        var generator = SeededGenerator(seed: 0x0805)
        var (returned, checked, wrong, violated) = (0, 0, [String](), [String]())
        for instance in 0..<300 {
            let n = generator.integer(in: 2...6)
            var (a2, l2, u2, integer) = ([Int](), [Int?](), [Int?](), [Int]())
            for j in 0..<n {
                a2.append(generator.chance(0.15) ? 0 : generator.integer(in: -8...8))
                switch generator.integer(in: 0...9) {
                case 0...5:                                     // binary
                    l2.append(0)
                    u2.append(2)
                    integer.append(j)
                case 6:                                         // integer, a whole range
                    let low = 2 * generator.integer(in: -2...2)
                    l2.append(low)
                    u2.append(low + 2 * generator.integer(in: 0...3))
                    integer.append(j)
                case 7, 8:                                      // continuous, bounds in halves
                    let low = generator.integer(in: -6...6)
                    l2.append(low)
                    u2.append(low + generator.integer(in: 0...6))
                default:                                        // continuous, one side without a bound
                    let finite: Int? = generator.integer(in: -6...6)
                    let lowerOnly = generator.chance(0.5)
                    l2.append(lowerOnly ? finite : nil)
                    u2.append(lowerOnly ? nil : finite)
                }
            }
            let low2 = generator.integer(in: -16...16)
            let rl2: Int? = generator.chance(0.8) ? low2 : nil
            let ru2: Int? = generator.chance(0.8) ? low2 + generator.integer(in: 0...12) : nil
            let binary = (0..<n).map { integer.contains($0) && l2[$0] == 0 && u2[$0] == 2 }
            let half = { (v: Int?, none: Double) in v.map { Double($0) / 2 } ?? none }
            let lp = knapsackLP(
                [a2.map { Double($0) / 2 }], rl: [half(rl2, -.infinity)], ru: [half(ru2, .infinity)],
                xl: l2.map { half($0, -.infinity) }, xu: u2.map { half($0, .infinity) }, integer: integer)
            for upperSide in [true, false] {
                let k = KnapsackCoverCuts.knapsackRow(row: 0, upperSide: upperSide, lp: lp)
                let name = "row \(instance), \(upperSide ? "upper" : "lower") side"
                // 1. In integers: s2 is twice the side's coefficient, capacity4 four times
                // the capacity, weights2 twice the weights.
                let s2 = a2.map { upperSide ? $0 : -$0 }
                var expected: (columns: [Int32], weights2: [Int], complemented: [Bool], capacity4: Int)? = nil
                if let side2 = upperSide ? ru2 : rl2.map({ -$0 }) {
                    var (capacity4, columns, weights2, complemented, bounded) = (2 * side2, [Int32](), [Int](), [Bool](), true)
                    for j in 0..<n where s2[j] != 0 {
                        if binary[j] {
                            columns.append(Int32(j))
                            weights2.append(abs(s2[j]))
                            complemented.append(s2[j] < 0)
                            if s2[j] < 0 { capacity4 -= 2 * s2[j] }
                        } else if let bound2 = s2[j] > 0 ? l2[j] : u2[j] {
                            capacity4 -= s2[j] * bound2
                        } else {
                            bounded = false
                        }
                    }
                    if bounded && !columns.isEmpty && capacity4 >= 0 && 2 * weights2.reduce(0, +) > capacity4 {
                        expected = (columns, weights2, complemented, capacity4)
                    }
                }
                guard let k, let expected else {
                    if (k == nil) != (expected == nil) { wrong.append(name) }
                    continue
                }
                returned += 1
                let same =
                    k.items.map { $0.column } == expected.columns
                    && k.items.map { $0.weight } == expected.weights2.map { Double($0) / 2 }
                    && k.items.map { $0.complemented } == expected.complemented
                    && k.capacity == Double(expected.capacity4) / 4
                if !same { wrong.append(name) }
                // 2. Every point: x2 is twice the point.
                let values2: [[Int]] = (0..<n).map { j in
                    if a2[j] == 0 { return [l2[j] ?? u2[j] ?? 0] }
                    return [l2[j] ?? u2[j]! - 10, u2[j] ?? l2[j]! + 10]
                }
                var x2 = values2.map { $0[0] }
                var digit = [Int](repeating: 0, count: n)
                while true {
                    let activity4 = (0..<n).reduce(0) { $0 + a2[$1] * x2[$1] }
                    let holds = upperSide ? activity4 <= 2 * ru2! : activity4 >= 2 * rl2!
                    if holds {
                        checked += 1
                        // 4·Σ w·x̂ = Σ (2w)·(2x̂), 2x̂ being 2 − x2 where complemented.
                        let weight4 = k.items.reduce(0) { sum, item in
                            let j = Int(item.column)
                            return sum + Int(2 * item.weight) * (item.complemented ? 2 - x2[j] : x2[j])
                        }
                        if weight4 > Int(4 * k.capacity) { violated.append("\(name) at \(x2)") }
                    }
                    var j = 0
                    while j < n && digit[j] == values2[j].count - 1 {
                        digit[j] = 0
                        x2[j] = values2[j][0]
                        j += 1
                    }
                    if j == n { break }
                    digit[j] += 1
                    x2[j] = values2[j][digit[j]]
                }
            }
        }
        #expect(wrong.isEmpty, "not the row worked in integers: \(wrong.prefix(5))")
        #expect(violated.isEmpty, "a point of the problem row outside the knapsack row: \(violated.prefix(5))")
        // That the test is not empty. The seed gives 98 rows returned out of 600 sides and 446
        // points on them that satisfy their side (counted on the first run, not derived): the
        // floors are below both.
        #expect(returned >= 80 && checked >= 400, "\(returned) rows returned, \(checked) points checked")
    }
}
