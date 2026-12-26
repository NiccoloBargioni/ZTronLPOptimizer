// Cover cuts from a knapsack row (CUT-09, §6.6 steps 1 to 3): `KnapsackCoverCuts.greedyCover`,
// `minimalCover`, `extended`, `coverCut`, `coverCuts`. Every expected number is worked in the
// comment of its test, in exact arithmetic; none is taken from the functions.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: Helpers (named `cover…`: the helpers of the other files are private to them)

    /// A knapsack row built directly: item p has `weights[p]` on column `columns[p]` (p itself
    /// when none are given) and is complemented when p is listed.
    private func coverRow(
        _ weights: [Double], capacity: Double, complemented: [Int] = [], columns: [Int32]? = nil
    ) -> KnapsackRow {
        KnapsackRow(
            items: weights.indices.map {
                (column: columns?[$0] ?? Int32($0), weight: weights[$0], complemented: complemented.contains($0))
            },
            capacity: capacity)
    }

    /// One unit in the last place of 1: 2⁻⁵², the spacing of the doubles in [1, 2).
    private var coverUlp: Double { 0x1p-52 }

    // MARK: CUT-09.1: the cover grown towards the point

    @Test func theDownwardSumIsNeverAboveTheExactSum() {
        // 1 + 3·2⁻⁵³ is 1 + 1.5 units in the last place: no double. To nearest it is a tie
        // that goes to the even neighbour, 1 + 2 units; downward it is 1 + 1 unit.
        #expect(1 + 3 * 0x1p-53 == 1 + 2 * coverUlp, "to nearest: above the exact sum")
        #expect(KnapsackCoverCuts.sumDownward(1, 3 * 0x1p-53) == 1 + coverUlp)
        // Below −1 the doubles are 2⁻⁵² apart, so −1 − 2⁻⁵³ is no double: to nearest it is the
        // even −1, above the exact sum; downward it is −1 − 2⁻⁵².
        #expect(KnapsackCoverCuts.sumDownward(-1, -0x1p-53) == -1 - coverUlp)
        // An exact sum is itself, and the first weight added to 0 is the weight.
        #expect(KnapsackCoverCuts.sumDownward(3, 4) == 7)
        #expect(KnapsackCoverCuts.sumDownward(0, 0x1p-1074) == 0x1p-1074)
    }

    @Test func theGreedyCoverExceedsTheCapacity() {
        // The row's example (`V9a_example`): 3x + 4y + 5z ≤ 8 at (1, 1, 0.2). The keys
        // (1 − x̂)/w are 0/3 = 0, 0/4 = 0, 0.8/5 = 0.16: x and y tie and x is the lower column,
        // then y, then z. Weights taken: 3, 3 + 4 = 7 (not above 8), 7 + 5 = 12 > 8.
        let k = coverRow([3, 4, 5], capacity: 8)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, 1, 0.2]) == [0, 1, 2])
        // At (0, 1, 1) the keys are 1/3, 0, 0: y, z, and 4 + 5 = 9 > 8 before x is reached.
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0, 1, 1]) == [1, 2])
    }

    @Test func aTieInTheKeyIsTakenByTheLowerColumn() {
        // Three items of weight 2 on columns 5, 3, 4 (positions 0, 1, 2), capacity 3, at a
        // point with x = 1 on each: every key is 0. By the lower column: column 3 (position
        // 1), then column 4 (position 2): 2, then 4 > 3. Position 0 is not reached.
        let k = coverRow([2, 2, 2], capacity: 3, columns: [5, 3, 4])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0, 0, 0, 1, 1, 1]) == [1, 2])
        // A tie between keys that are not 0: weight 4 at x = 0 on column 2 (position 0), key
        // 1/4; weight 2 at x = 0.5 on column 0 (position 1), key 0.5/2 = 1/4; weight 1 at
        // x = 1 on column 1 (position 2), key 0. Order: position 2, then the tie by the lower
        // column: position 1 (column 0), then position 0. Capacity 2: 1, then 1 + 2 = 3 > 2.
        let tie = coverRow([4, 2, 1], capacity: 2, columns: [2, 0, 1])
        #expect(KnapsackCoverCuts.greedyCover(tie, x: [0.5, 1, 0]) == [2, 1])
        // The same column twice (a row built by hand): by the lower position. Weights 2, 2 on
        // column 7 and 2 on column 1 at x = 1 everywhere, capacity 5: column 1 (position 2),
        // then column 7 at positions 0 and 1: 2, 4, 6 > 5.
        let twice = coverRow([2, 2, 2], capacity: 5, columns: [7, 7, 1])
        #expect(KnapsackCoverCuts.greedyCover(twice, x: [1, 1, 1, 1, 1, 1, 1, 1]) == [2, 0, 1])
    }

    @Test func aComplementedItemChangesTheOrder() {
        // Weights 2, 2, 2, capacity 3, at x = (1, 0.5, 0.25). Not complemented: x̂ = x, keys
        // 0, 0.5/2 = 0.25, 0.75/2 = 0.375: positions 0, 1 (2, then 4 > 3).
        #expect(KnapsackCoverCuts.greedyCover(coverRow([2, 2, 2], capacity: 3), x: [1, 0.5, 0.25]) == [0, 1])
        // With item 2 complemented x̂₂ = 1 − 0.25 = 0.75 and its key is 0.25/2 = 0.125, below
        // that of item 1: positions 0, 2. (Every number here is a dyadic fraction: exact.)
        let k = coverRow([2, 2, 2], capacity: 3, complemented: [2])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, 0.5, 0.25]) == [0, 2])
    }

    @Test func noCoverWhenTheItemsRunOut() {
        // 3 + 4 = 7 is not above 7: `nil`. (Cannot be red against a function that answers
        // `nil`; the line after it can.) With capacity 6 it is a cover.
        #expect(KnapsackCoverCuts.greedyCover(coverRow([3, 4], capacity: 7), x: [1, 1]) == nil)
        #expect(KnapsackCoverCuts.greedyCover(coverRow([3, 4], capacity: 6), x: [1, 1]) == [0, 1])
        // A row without items has no cover.
        #expect(KnapsackCoverCuts.greedyCover(coverRow([], capacity: 0), x: []) == nil)
        // Capacity 0: one item is a cover. Weights 2, 3 at (0, 1): keys 1/2 and 0, so
        // position 1 first, and 3 > 0 at once.
        #expect(KnapsackCoverCuts.greedyCover(coverRow([2, 3], capacity: 0), x: [0, 1]) == [1])
    }

    @Test func aSumToNearestIsNotACover() {
        // `V4_nearest_is_not_enough`: weights 1 + 2⁻⁵², 2⁻⁵³, 3·2⁻⁵³ and capacity 1 + 3·2⁻⁵².
        // With u = 2⁻⁵²: (1 + u) + u/2 + 3u/2 = 1 + 3u exactly, the capacity: no cover.
        // To nearest, in the order of the columns: 1 + 1.5u is a tie, to the even 1 + 2u;
        // 1 + 2u + 1.5u = 1 + 3.5u is a tie, to the even 1 + 4u, above the capacity.
        // Downward: 1 + 1.5u gives 1 + u; 1 + u + 1.5u = 1 + 2.5u gives 1 + 2u, not above.
        let u = coverUlp
        let weights = [1 + u, u / 2, 3 * u / 2]
        #expect((weights[0] + weights[1]) + weights[2] > 1 + 3 * u, "to nearest the sum passes the capacity")
        let k = coverRow(weights, capacity: 1 + 3 * u)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, 1, 1]) == nil)
        // One unit in the last place easier, capacity 1 + 2u: the exact weights, 1 + 3u, exceed
        // it. In the order of the columns the downward sum is 1 + 2u (above) and does not say
        // so: `nil`, a cover lost to the rounding (a wrong "no" loses a cut, no more).
        let easier = coverRow(weights, capacity: 1 + 2 * u)
        #expect(KnapsackCoverCuts.greedyCover(easier, x: [1, 1, 1]) == nil)
        // Two units easier, capacity 1 + u, the same order certifies it: 1 + u is not above,
        // 1 + u again (down from 1 + 1.5u) is not, 1 + 2u is.
        #expect(KnapsackCoverCuts.greedyCover(coverRow(weights, capacity: 1 + u), x: [1, 1, 1]) == [0, 1, 2])
        // At (0.5, 1, 1) the keys are 0.5/(1 + u) > 0, 0, 0: the order is columns 1, 2, 0 and
        // every sum is exact: u/2 + 3u/2 = 2u, 2u + 1 + u = 1 + 3u. Above 1 + 2u: the cover,
        // found on the last item. Against the capacity 1 + 3u itself: still `nil`.
        #expect(KnapsackCoverCuts.greedyCover(easier, x: [0.5, 1, 1]) == [1, 2, 0])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0.5, 1, 1]) == nil)
    }

    @Test func aSumUpwardIsNotACover() {
        // `V4_upward_is_not_enough`: weights 1, 2⁻⁵³, 2⁻⁵³ and capacity 1 + 2⁻⁵². With
        // u = 2⁻⁵²: 1 + u/2 + u/2 = 1 + u exactly, the capacity: no cover. Upward:
        // 1 + u/2 gives 1 + u, and 1 + u + u/2 gives 1 + 2u, above the capacity. Downward:
        // 1 + u/2 gives 1, twice: not above.
        let u = coverUlp
        let weights = [1, u / 2, u / 2]
        #expect(
            Tableau.sumUpward(Tableau.sumUpward(weights[0], weights[1]), weights[2]) > 1 + u,
            "upward the sum passes the capacity")
        let k = coverRow(weights, capacity: 1 + u)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, 1, 1]) == nil)
        // One unit in the last place easier, capacity 1: the exact weights, 1 + u, exceed it.
        // In the order of the columns the downward sum stays at 1: `nil`, a cover lost. At
        // (0.5, 1, 1) the order is columns 1, 2, 0 and the sums are exact: u/2 + u/2 = u,
        // u + 1 = 1 + u > 1: the cover.
        let easier = coverRow(weights, capacity: 1)
        #expect(KnapsackCoverCuts.greedyCover(easier, x: [1, 1, 1]) == nil)
        #expect(KnapsackCoverCuts.greedyCover(easier, x: [0.5, 1, 1]) == [1, 2, 0])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0.5, 1, 1]) == nil)
    }

    @Test func aPointALittleOutsideTheBoxStillGivesACoverAndANaNGivesNone() {
        // 3x + 4y + 5z ≤ 8 at (1 + 2⁻²⁰, 1, −2⁻²⁰), as an LP solver can return it: the keys
        // are −2⁻²⁰/3 < 0, 0, (1 + 2⁻²⁰)/5: x, y, z, and 12 > 8 on z.
        let k = coverRow([3, 4, 5], capacity: 8)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1 + 0x1p-20, 1, -0x1p-20]) == [0, 1, 2])
        // A NaN at an item of the row: no order, no cover. (Not red against `nil`.)
        #expect(KnapsackCoverCuts.greedyCover(k, x: [1, .nan, 0.2]) == nil)
        // A NaN at a column the row does not hold is not read: weights on columns 0 and 2.
        let sparse = coverRow([3, 4], capacity: 6, columns: [0, 2])
        #expect(KnapsackCoverCuts.greedyCover(sparse, x: [1, .nan, 1]) == [0, 1])
    }

    @Test func aSubnormalWeightKeepsTheOrderTotal() {
        // Two items of the smallest weight there is, s = 2⁻¹⁰⁷⁴, at x = 0 on columns 1 and 0
        // (positions 0 and 1): both keys are 1/s = +∞. By the lower column: position 1, then
        // position 0. Capacity s: s is not above it, s + s = 2s is (the sum is exact).
        let s = 0x1p-1074
        let k = coverRow([s, s], capacity: s, columns: [1, 0])
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0, 0]) == [1, 0])
        // With x = 2 on column 1 its key is (1 − 2)/s = −∞ and it comes first.
        #expect(KnapsackCoverCuts.greedyCover(k, x: [0, 2]) == [0, 1])
    }

    // MARK: CUT-09.2: the drop to a minimal cover

    /// The whole weights of the items at `positions`, summed in integers.
    private func coverWeight(_ k: KnapsackRow, _ positions: [Int]) -> Int {
        positions.reduce(0) { $0 + Int(k.items[$1].weight) }
    }

    @Test func theCoverIsMinimal() throws {
        // The row's example (`V9a_example`): 3x + 4y + 5z ≤ 8 at (1, 1, 0.2), cover {x, y, z}.
        // 1 − x̂ is 0, 0, 0.8: the visit is z, then x and y by the column. z: without it
        // 3 + 4 = 7, not above 8: kept. x: without it 5 (kept) + 4 (to come) = 9 > 8:
        // dropped. y: without it 5: kept. {y, z}, in the order of the cover given: 1, 2.
        let k = coverRow([3, 4, 5], capacity: 8)
        let example = try #require(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2], x: [1, 1, 0.2]))
        #expect(example == [1, 2])
        // Minimal: 4 + 5 = 9 > 8, and without y 5 ≤ 8, without z 4 ≤ 8.
        #expect(coverWeight(k, example) == 9)
        // The result keeps the order of the cover given: from [2, 0, 1] it is [2, 1].
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [2, 0, 1], x: [1, 1, 0.2]) == [2, 1])

        // 100 knapsacks from a fixed seed: 3 to 10 items, whole weights 1 to 20, a whole
        // capacity from 0 to (the sum of the weights − 1), so that a cover exists and every
        // sum is exact; each item complemented one time in three; the point in eighths. The
        // properties are checked in integers, apart from the code.
        var generator = SeededGenerator(seed: 0x0902)
        var (shorter, checked) = (0, 0)
        for index in 0..<100 {
            let count = generator.integer(in: 3...10)
            let weights = (0..<count).map { _ in Double(generator.integer(in: 1...20)) }
            let total = weights.reduce(0) { $0 + Int($1) }
            let capacity = generator.integer(in: 0...(total - 1))
            let complemented = (0..<count).filter { _ in generator.chance(1.0 / 3) }
            let x = (0..<count).map { _ in Double(generator.integer(in: 0...8)) / 8 }
            let row = coverRow(weights, capacity: Double(capacity), complemented: complemented)
            let name = "knapsack \(index): weights \(weights), capacity \(capacity), x \(x)"
            let grown = try #require(KnapsackCoverCuts.greedyCover(row, x: x), "\(name)")
            let minimal = try #require(KnapsackCoverCuts.minimalCover(row, cover: grown, x: x), "\(name)")
            // Inside the cover given, in its order, nothing twice.
            var at = grown.startIndex
            for position in minimal {
                while at < grown.endIndex, grown[at] != position { at += 1 }
                #expect(at < grown.endIndex, "\(position) is not of the cover, or out of order: \(name)")
                at += 1
            }
            // A cover: the weights exceed the capacity.
            let weight = coverWeight(row, minimal)
            #expect(weight > capacity, "\(name)")
            // Minimal: without any one item the weights are at most the capacity.
            for position in minimal {
                #expect(weight - Int(row.items[position].weight) <= capacity, "without \(position): \(name)")
                checked += 1
            }
            if minimal.count < grown.count { shorter += 1 }
        }
        // That the test is not empty: at least one item per knapsack was checked, and the
        // pass dropped something somewhere.
        #expect(checked >= 100 && shorter > 0)
    }

    @Test func thePassGoesOnPastAnItemItCannotDrop() {
        // `V5_stopping_is_not_minimal`: weights 5, 1, 1 and capacity 5, at (0, 0.5, 0.75):
        // 1 − x̂ is 1, 0.5, 0.25, so the 5 is visited first. Without it 1 + 1 = 2, not above
        // 5: kept. The pass goes on: without the second 5 (kept) + 1 (to come) = 6 > 5:
        // dropped. Without the third 5: kept. Two items, not three: {0, 2}, weight 6, and
        // without either 1 or 5, at most 5.
        let k = coverRow([5, 1, 1], capacity: 5)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2], x: [0, 0.5, 0.75]) == [0, 2])
    }

    @Test func theDropOrderTiesByTheLowerColumn() {
        // Weights 2, 2, 2, capacity 3, at x = 1 everywhere: every 1 − x̂ is 0. On columns
        // 0, 1, 2 the visit is positions 0, 1, 2: without the first 2 + 2 = 4 > 3: dropped;
        // without the second 0 + 2 = 2: kept; without the third 2: kept. {1, 2}.
        let x: [Double] = [1, 1, 1]
        #expect(KnapsackCoverCuts.minimalCover(coverRow([2, 2, 2], capacity: 3), cover: [0, 1, 2], x: x) == [1, 2])
        // On columns 2, 1, 0 the visit is positions 2, 1, 0 and position 2 is dropped: {0, 1}.
        let reversed = coverRow([2, 2, 2], capacity: 3, columns: [2, 1, 0])
        #expect(KnapsackCoverCuts.minimalCover(reversed, cover: [0, 1, 2], x: x) == [0, 1])
        // The largest 1 − x̂ comes before the lower column: at (1, 1, 0) position 2 is visited
        // first and dropped (2 + 2 = 4 > 3), then 0 kept (0 + 2), 1 kept: {0, 1}.
        #expect(
            KnapsackCoverCuts.minimalCover(coverRow([2, 2, 2], capacity: 3), cover: [0, 1, 2], x: [1, 1, 0]) == [0, 1])
        // A complemented item: x̂₀ = 1 − 1 = 0, so 1 − x̂ is 1, 0, 0 at (1, 1, 1) and position 0
        // is visited first and dropped: {1, 2}; at (0, 1, 0), 1 − x̂ is 0, 0, 1: position 2
        // first and dropped: {0, 1}.
        let complemented = coverRow([2, 2, 2], capacity: 3, complemented: [0], columns: [2, 1, 0])
        #expect(KnapsackCoverCuts.minimalCover(complemented, cover: [0, 1, 2], x: [1, 1, 1]) == [1, 2])
        #expect(KnapsackCoverCuts.minimalCover(complemented, cover: [0, 1, 2], x: [0, 1, 0]) == [0, 1])
    }

    @Test func theDropIsDecidedOnDownwardSums() {
        // Weights 1, 1, u/2, u/2 with u = 2⁻⁵², capacity 1, at (0, 0.5, 0.75, 1): the visit is
        // positions 0, 1, 2, 3. The weights to come, summed downward from the last:
        // u/2, u/2 + u/2 = u, u + 1 = 1 + u (all exact). Position 0: without it 1 + u > 1:
        // dropped. Position 1: without it u: kept (kept weight 1). Position 2: without it
        // 1 + u/2, which is no double and goes down to 1, not above 1: kept, though the exact
        // weights without it, 1 + u/2, exceed the capacity. Position 3: without it 1: kept.
        // {1, 2, 3}: a cover (1 + u > 1), minimal for the downward sums and not exactly.
        let u = coverUlp
        let k = coverRow([1, 1, u / 2, u / 2], capacity: 1)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2, 3], x: [0, 0.5, 0.75, 1]) == [1, 2, 3])
    }

    @Test func aNaNInThePointGivesNoMinimalCover() {
        // A NaN at an item of the cover: no order of the visit, `nil`. A NaN at an item of
        // the row that is not of the cover is not read: {y, z} of 3, 4, 5 against 8 stays.
        let k = coverRow([3, 4, 5], capacity: 8)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [0, 1, 2], x: [1, .nan, 0.2]) == nil)
        #expect(KnapsackCoverCuts.minimalCover(k, cover: [1, 2], x: [.nan, 1, 0.2]) == [1, 2])
    }

    // MARK: CUT-09.3: the extension

    @Test func theExtensionAddsHeavyItems() {
        // The row's example (`V9b_example`): 5a + 5b + 6c + 9d ≤ 10 with the cover {a, c}
        // (5 + 6 = 11 > 10). The largest weight of the cover is 6: d (9 ≥ 6) is added, b
        // (5 < 6) is not. The items added only: position 3.
        let k = coverRow([5, 5, 6, 9], capacity: 10)
        #expect(KnapsackCoverCuts.extended(k, cover: [0, 2]) == [3])
        // The order of the cover does not matter, and the added items come in ascending
        // position: with the cover {b, a} (10 is no cover of this row, which is not looked
        // at) the largest weight is 5 and c (6) and d (9) are added: 2, 3.
        #expect(KnapsackCoverCuts.extended(k, cover: [1, 0]) == [2, 3])
    }

    @Test func anItemAsHeavyAsTheHeaviestOfTheCoverIsAdded() {
        // Weights 6, 5, 6, 7, 5.5, capacity 10, cover {0, 1} (11 > 10): the largest weight is
        // 6. Position 2 weighs exactly 6: added. Position 3 (7): added. Position 4 (5.5): not.
        let k = coverRow([6, 5, 6, 7, 5.5], capacity: 10)
        #expect(KnapsackCoverCuts.extended(k, cover: [0, 1]) == [2, 3])
        // One unit in the last place lighter than the heaviest is not added: 6 − 2⁻⁵⁰ (the
        // doubles in [4, 8) are 2⁻⁵⁰ apart) against 6.
        let lighter = coverRow([6, 5, 6 - 0x1p-50], capacity: 10)
        #expect(KnapsackCoverCuts.extended(lighter, cover: [0, 1]) == [])
    }

    @Test func aComplementedItemIsAddedLikeAnyOther() {
        // Weights 5, 6, 9 with the 9 complemented, capacity 10, cover {0, 1}: 9 ≥ 6, added.
        #expect(KnapsackCoverCuts.extended(coverRow([5, 6, 9], capacity: 10, complemented: [2]), cover: [0, 1]) == [2])
        // And with the heaviest of the cover complemented: weights 5, 6, 9, 4 with the 6
        // complemented: 9 is added, 4 is not.
        let k = coverRow([5, 6, 9, 4], capacity: 10, complemented: [1])
        #expect(KnapsackCoverCuts.extended(k, cover: [0, 1]) == [2])
    }

    @Test func nothingIsAddedTwice() {
        // Weights 6, 6, 6, capacity 11, cover {0, 1} (12 > 11): both items of the cover weigh
        // the largest weight, 6, and are not added again; position 2 is, once.
        #expect(KnapsackCoverCuts.extended(coverRow([6, 6, 6], capacity: 11), cover: [0, 1]) == [2])
        // A position given twice in the cover adds nothing twice either.
        #expect(KnapsackCoverCuts.extended(coverRow([6, 6, 6], capacity: 11), cover: [0, 1, 0]) == [2])
        // Items go by position, not by column: column 4 is there twice (positions 0 and 1,
        // the second complemented), column 5 once. With the cover {0, 2} position 1 is
        // another item, as heavy as the heaviest: added.
        let twice = coverRow([6, 6, 6], capacity: 11, complemented: [1], columns: [4, 4, 5])
        #expect(KnapsackCoverCuts.extended(twice, cover: [0, 2]) == [1])
        // An empty cover has no heaviest item: nothing is added. (Not red against `[]`.)
        #expect(KnapsackCoverCuts.extended(coverRow([6, 6, 6], capacity: 11), cover: []) == [])
    }

    // MARK: CUT-09.4: the cut, mapped back

    /// Expects a cover cut stored with these columns, coefficients and `lower`, bit for bit
    /// but for the sign of a zero.
    private func coverExpect(
        _ cut: Cut?, columns: [Int32], coefficients: [Double], lower: Double,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let cut else {
            Issue.record("no cut", sourceLocation: sourceLocation)
            return
        }
        #expect(cut.columns == columns, sourceLocation: sourceLocation)
        #expect(cut.coefficients == coefficients, sourceLocation: sourceLocation)
        #expect(cut.lower == lower, sourceLocation: sourceLocation)
        #expect(cut.family == .knapsackCover, sourceLocation: sourceLocation)
    }

    @Test func theCoverCutMapsBackThroughComplementation() throws {
        // The row's example (`V9c_example`): 3x − 2y ≤ 2 over binaries is 3x + 2ȳ ≤ 4 with
        // ȳ = 1 − y (weights 3, 2, the second complemented, capacity 2 + 2 = 4). The cover
        // {x, ȳ} (3 + 2 = 5 > 4) gives x + ȳ ≤ 1, that is x + (1 − y) ≤ 1: x − y ≤ 0. `atMost`
        // stores the negation: −x + y ≥ 0.
        let lp = denseMIP(
            c: [0, 0], rows: [[3, -2]], rl: [-.infinity], ru: [2], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        let k = try #require(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lp))
        let cut = KnapsackCoverCuts.coverCut(k, cover: [0, 1], extension: [])
        coverExpect(cut, columns: [0, 1], coefficients: [-1, 1], lower: 0)
        // It cuts off (1, 0) (3 > 2: not of the row) by 1 and holds at the three points of
        // the row: (0, 0): 0 ≤ 0; (0, 1): −1 ≤ 0; (1, 1): 0 ≤ 0.
        #expect(cut?.violation(at: [1, 0]) == 1)
        for point in [[0.0, 0.0], [0, 1], [1, 1]] { #expect((cut?.violation(at: point) ?? 1) <= 0) }
        // The order of the cover does not change the cut.
        coverExpect(
            KnapsackCoverCuts.coverCut(k, cover: [1, 0], extension: []), columns: [0, 1], coefficients: [-1, 1],
            lower: 0)
    }

    @Test func theCoverCutOfAnExtendedCoverCountsTheCoverAlone() {
        // `V9b_example`: 5a + 5b + 6c + 9d ≤ 10, cover {a, c}, extension {d}:
        // a + c + d ≤ size(C) − 1 = 1, stored as −a − c − d ≥ −1.
        let k = coverRow([5, 5, 6, 9], capacity: 10)
        coverExpect(
            KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3]), columns: [0, 2, 3],
            coefficients: [-1, -1, -1], lower: -1)
    }

    @Test func twoComplementedItemsAndAnExtensionMoveTheirOnesToTheRight() {
        // Weights 4, 3, 5, 6 on columns 0 to 3, the first and the third complemented,
        // capacity 6. Cover {x̄₀, x̄₂} (4 + 5 = 9 > 6), heaviest 5; the extension is x₃
        // (6 ≥ 5), not x₁ (3). The cut: x̄₀ + x̄₂ + x₃ ≤ 2 − 1 = 1, that is
        // (1 − x₀) + (1 − x₂) + x₃ ≤ 1: −x₀ − x₂ + x₃ ≤ 1 − 2 = −1. Stored: x₀ + x₂ − x₃ ≥ 1.
        let k = coverRow([4, 3, 5, 6], capacity: 6, complemented: [0, 2])
        #expect(KnapsackCoverCuts.extended(k, cover: [0, 2]) == [3])
        coverExpect(
            KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3]), columns: [0, 2, 3],
            coefficients: [1, 1, -1], lower: 1)
        // With the extension complemented too (the 6 on x̄₃): three ones go to the right:
        // −x₀ − x₂ − x₃ ≤ 1 − 3 = −2. Stored: x₀ + x₂ + x₃ ≥ 2.
        let all = coverRow([4, 3, 5, 6], capacity: 6, complemented: [0, 2, 3])
        coverExpect(
            KnapsackCoverCuts.coverCut(all, cover: [0, 2], extension: [3]), columns: [0, 2, 3],
            coefficients: [1, 1, 1], lower: 2)
    }

    @Test func aCoverOfOneItemAndAColumnHeldTwice() {
        // Capacity 0: one item is a cover and its cut is x̂ ≤ 0. Weights 2, 3: the cover {1}
        // gives x₁ ≤ 0, stored −x₁ ≥ 0. With item 0 complemented, the cover {0} gives
        // 1 − x₀ ≤ 0: −x₀ ≤ −1, stored x₀ ≥ 1.
        coverExpect(
            KnapsackCoverCuts.coverCut(coverRow([2, 3], capacity: 0), cover: [1], extension: []), columns: [1],
            coefficients: [-1], lower: 0)
        coverExpect(
            KnapsackCoverCuts.coverCut(coverRow([2, 3], capacity: 0, complemented: [0]), cover: [0], extension: []),
            columns: [0], coefficients: [1], lower: 1)
        // Column 4 twice, plain (position 0) and complemented (position 1), and column 5,
        // every weight 3, capacity 5: 3x₄ + 3(1 − x₄) + 3x₅ ≤ 5. The cover {0, 1} (6 > 5)
        // gives x₄ + (1 − x₄) ≤ 1: the two coefficients of column 4 sum to 0 and are not
        // stored, the right-hand side is 2 − 1 − 1 = 0: no term, `0 ≥ 0`.
        let twice = coverRow([3, 3, 3], capacity: 5, complemented: [1], columns: [4, 4, 5])
        coverExpect(
            KnapsackCoverCuts.coverCut(twice, cover: [0, 1], extension: []), columns: [], coefficients: [], lower: 0)
        // With its extension (position 2, 3 ≥ 3): x₄ + (1 − x₄) + x₅ ≤ 1 is x₅ ≤ 0, which the
        // row forces (3 + 3x₅ ≤ 5). Stored −x₅ ≥ 0.
        coverExpect(
            KnapsackCoverCuts.coverCut(twice, cover: [0, 1], extension: [2]), columns: [5], coefficients: [-1],
            lower: 0)
    }

    @Test func aSetThatIsNotCertifiedACoverGivesNoCut() {
        // 3x + 4y + 5z ≤ 8: {x, y} weighs 7, not above 8: its "cut" x + y ≤ 1 would cut off
        // (1, 1, 0), a point of the row. `nil`. {y, z} weighs 9: a cut, −y − z ≥ −1.
        let k = coverRow([3, 4, 5], capacity: 8)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 1], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 1], extension: [2]) == nil)
        coverExpect(
            KnapsackCoverCuts.coverCut(k, cover: [1, 2], extension: []), columns: [1, 2], coefficients: [-1, -1],
            lower: -1)
        // An empty set is no cover of a row with a capacity of 0 or more.
        #expect(KnapsackCoverCuts.coverCut(k, cover: [], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(coverRow([3], capacity: 0), cover: [], extension: [0]) == nil)
        // The doubles of `V4_nearest_is_not_enough` (see `aSumToNearestIsNotACover`): the
        // weights 1 + u, u/2, 3u/2 equal the capacity 1 + 3u exactly, and to nearest they sum
        // to 1 + 4u. Downward, in the order given, 1 + 2u: no cut. Its cut would cut off
        // (1, 1, 1), a point of the row.
        let u = coverUlp
        let exact = coverRow([1 + u, u / 2, 3 * u / 2], capacity: 1 + 3 * u)
        #expect(KnapsackCoverCuts.coverCut(exact, cover: [0, 1, 2], extension: []) == nil)
        // Against the capacity 1 + 2u the order 1, 2, 0 sums exactly to 1 + 3u: certified.
        let easier = coverRow([1 + u, u / 2, 3 * u / 2], capacity: 1 + 2 * u)
        coverExpect(
            KnapsackCoverCuts.coverCut(easier, cover: [1, 2, 0], extension: []), columns: [0, 1, 2],
            coefficients: [-1, -1, -1], lower: -2)
        // What is, and is reported as a cut lost: weights 1, 1, u/2, u/2 and capacity 1 (see
        // `theDropIsDecidedOnDownwardSums`). The pass certified {1, 2, 3} on the sum
        // u/2 + u/2 + 1 = 1 + u, exact in that grouping. In the order given the downward sum
        // is 1, 1 (down from 1 + u/2), 1: not above 1, and the cover, which is one, is
        // refused. In the order 3, 2, 1 the sums are exact and it is certified.
        let pass = coverRow([1, 1, u / 2, u / 2], capacity: 1)
        #expect(KnapsackCoverCuts.coverCut(pass, cover: [1, 2, 3], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(pass, cover: [3, 2, 1], extension: []) != nil)
        // A capacity that is a NaN certifies nothing.
        #expect(KnapsackCoverCuts.coverCut(coverRow([3, 4], capacity: .nan), cover: [0, 1], extension: []) == nil)
    }

    @Test func anExtensionItemLighterThanTheCoversHeaviestGivesNoCut() {
        // 5a + 5b + 6c + 9d ≤ 10 with the cover {a, c}: b (5 < 6) is no item of the
        // extension: a + b + c ≤ 1 would cut off (1, 1, 0, 0), a point of the row
        // (`V9b_example`). `nil`, also beside an item that is heavy enough. With d alone: a cut.
        let k = coverRow([5, 5, 6, 9], capacity: 10)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [1]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3, 1]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3]) != nil)
    }

    @Test func aPositionOutOfRangeGivesNoCut() {
        // Four items, positions 0 to 3: 4 and −1 are none, in the cover or in the extension.
        let k = coverRow([5, 5, 6, 9], capacity: 10)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2, 4], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [-1, 0, 2], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [4]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3, -1]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3]) != nil)
    }

    @Test func aPositionGivenTwiceGivesNoCut() {
        // 5a + 5b + 6c + 9d ≤ 10. {b, b, a}: with b weighed twice, 5 + 5 + 5 = 15 > 10 passes
        // for a cover, and its "cut" 2b + a ≤ 2 cuts off (1, 1, 0, 0), a point of the row
        // (5 + 5 = 10): refused. {a, a, c} likewise: its cut 2a + c ≤ 2 is not the cover's,
        // a + c ≤ 1. d twice in the extension, and c in the cover and in the extension:
        // refused.
        let k = coverRow([5, 5, 6, 9], capacity: 10)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 0, 2], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [1, 1, 0], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3, 3]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [2]) == nil)
        #expect(KnapsackCoverCuts.coverCut(k, cover: [0, 2], extension: [3]) != nil)
    }

    @Test func aWeightBelowZeroGivesNoCut() {
        // A row built by hand: 3x + 4y − 2z ≤ 6. {x, y} weighs 7 > 6, but (1, 1, 1) is a
        // point of the row (3 + 4 − 2 = 5 ≤ 6) and x + y ≤ 1 would cut it off: the weights
        // outside the cover must be 0 or more (`V1_cover`). `nil`; so for a NaN weight.
        #expect(KnapsackCoverCuts.coverCut(coverRow([3, 4, -2], capacity: 6), cover: [0, 1], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(coverRow([3, 4, .nan], capacity: 6), cover: [0, 1], extension: []) == nil)
        #expect(KnapsackCoverCuts.coverCut(coverRow([3, 4, 2], capacity: 6), cover: [0, 1], extension: []) != nil)
    }

    @Test func theCoverCutHoldsAtEveryPointOfTheKnapsackRow() throws {
        // 200 knapsacks from a fixed seed: 2 to 8 items on shuffled columns, whole weights 1
        // to 12, a whole capacity from 0 to (the sum of the weights − 1), each item
        // complemented two times in five, the point in eighths. The cover of steps 1 to 3 is
        // certified (every sum is exact), so a cut must come. At each of the 2^k points of
        // the columns, in integers and apart from the code: Σ_{E(C)} x̂ − (size(C) − 1) is
        // what the stored cut reports as its violation, exactly; and at a point of the
        // knapsack row (Σ w·x̂ ≤ capacity) it is 0 or less.
        var generator = SeededGenerator(seed: 0x0904)
        var (rowPoints, cutOff, withComplement, withExtension) = (0, 0, 0, 0)
        for index in 0..<200 {
            let count = generator.integer(in: 2...8)
            let weights = (0..<count).map { _ in generator.integer(in: 1...12) }
            let capacity = generator.integer(in: 0...(weights.reduce(0, +) - 1))
            let complemented = (0..<count).filter { _ in generator.chance(0.4) }
            let columns = Array(0..<count).shuffled(using: &generator).map { Int32($0) }
            let x = (0..<count).map { _ in Double(generator.integer(in: 0...8)) / 8 }
            let k = coverRow(
                weights.map { Double($0) }, capacity: Double(capacity), complemented: complemented, columns: columns)
            let name = "knapsack \(index): weights \(weights), capacity \(capacity), complemented \(complemented)"
            let grown = try #require(KnapsackCoverCuts.greedyCover(k, x: x), "\(name)")
            let cover = try #require(KnapsackCoverCuts.minimalCover(k, cover: grown, x: x), "\(name)")
            let added = KnapsackCoverCuts.extended(k, cover: cover)
            let cut = try #require(KnapsackCoverCuts.coverCut(k, cover: cover, extension: added), "\(name)")
            let inCut = cover + added
            if inCut.contains(where: { complemented.contains($0) }) { withComplement += 1 }
            if !added.isEmpty { withExtension += 1 }
            for bits in 0..<(1 << count) {
                let point = (0..<count).map { (bits >> $0) & 1 }           // by column
                let hat = (0..<count).map { p -> Int in
                    let value = point[Int(columns[p])]
                    return complemented.contains(p) ? 1 - value : value
                }
                let excess = inCut.reduce(0) { $0 + hat[$1] } - (cover.count - 1)
                #expect(cut.violation(at: point.map { Double($0) }) == Double(excess), "\(name), point \(point)")
                if (0..<count).reduce(0, { $0 + weights[$1] * hat[$1] }) <= capacity {
                    #expect(excess <= 0, "the cut cuts off a point of the row: \(name), point \(point)")
                    rowPoints += 1
                } else if excess > 0 {
                    cutOff += 1
                }
            }
        }
        // That the test is not empty: points of the rows were checked, the cuts cut off
        // points outside them, and complemented items and extensions were among the cuts.
        #expect(rowPoints > 200 && cutOff > 0 && withComplement > 0 && withExtension > 0)
    }

    // MARK: CUT-09.5: the round

    /// A problem over binaries (but where the bounds or the integer columns are given) with
    /// one row a line of `rows`.
    private func coverLP(
        _ rows: [[Double]], rl: [Double]? = nil, ru: [Double]? = nil, c: [Double]? = nil, xl: [Double]? = nil,
        xu: [Double]? = nil, integer: [Int]? = nil, sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        let (n, m) = (rows[0].count, rows.count)
        return denseMIP(
            c: c ?? [Double](repeating: 0, count: n), rows: rows,
            rl: rl ?? [Double](repeating: -.infinity, count: m), ru: ru ?? [Double](repeating: .infinity, count: m),
            xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: 1, count: n),
            integer: integer ?? Array(0..<n), sense: sense)
    }

    /// The fields of the cuts, for comparing two arrays of them bit for bit.
    private func coverFields(_ cuts: [Cut]) -> [[Double]] {
        cuts.map { $0.columns.map { Double($0) } + $0.coefficients + [$0.lower, $0.efficacy] }
    }

    @Test func aFractionalKnapsackOptimumIsCutOff() async throws {
        // Maximize 6x + 7y + 5z over 3x + 4y + 5z ≤ 8, 0 ≤ x, y, z ≤ 1. The LP optimum of
        // one knapsack row fills by value per weight: 6/3 = 2, 7/4 = 1.75, 5/5 = 1, all
        // different, so it is unique: x = 1 (3 of 8), y = 1 (7 of 8), z = (8 − 7)/5 = 0.2.
        let lp = coverLP([[3, 4, 5]], ru: [8], c: [6, 7, 5], sense: .maximize)
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        try #require(analysis.status == .optimal)
        let x = try #require(analysis.primal)
        try #require(abs(x[0] - 1) < 1e-9 && abs(x[1] - 1) < 1e-9 && abs(x[2] - 0.2) < 1e-9, "the optimum: \(x)")
        // The point is the one of `V9a_example`: the cover {x, y, z}, minimal {y, z}, no
        // extension (x weighs 3 < 5): y + z ≤ 1, stored −y − z ≥ −1. At the optimum
        // y + z = 1.2: violated by 0.2 > 1e-6, efficacy 0.2/√2.
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(cuts.count == 1)
        coverExpect(cuts[0], columns: [1, 2], coefficients: [-1, -1], lower: -1)
        #expect(cuts[0].violation(at: x) > 1e-6)
        #expect(abs(cuts[0].violation(at: x) - 0.2) < 1e-9)
        #expect(abs(cuts[0].efficacy - 0.2 / 2.0.squareRoot()) < 1e-9)
        // And it holds at the binary points of the row: all but (0, 1, 1) and (1, 1, 1),
        // whose weights are 9 and 12.
        for bits in 0..<8 {
            let point = (0..<3).map { Double((bits >> $0) & 1) }
            if 3 * point[0] + 4 * point[1] + 5 * point[2] <= 8 { #expect(cuts[0].violation(at: point) <= 0) }
        }
    }

    @Test func aCoverCutThePointDoesNotViolateIsNotReturned() {
        // 3x + 4y + 5z ≤ 8 at (1, 1, 0): the keys are 0, 0, 1/5, the cover {x, y, z}; the
        // drop visits z (1 − x̂ = 1) and keeps it (7 ≤ 8), drops x (5 + 4 > 8), keeps y:
        // y + z ≤ 1, and at the point y + z = 1: not violated, no cut.
        let lp = coverLP([[3, 4, 5]], ru: [8])
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        // At (0.5, 0.5, 0.5) the keys are 1/6, 1/8, 1/10: z, y (5, 9 > 8); nothing is dropped
        // (without y 5, without z 4); y + z ≤ 1 and y + z = 1 at the point: no cut.
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [0.5, 0.5, 0.5], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        // The constant, 1e-6, apart from the efficacy (`minEfficacy` 0 here). At
        // (1, 1, 2⁻¹⁹) the cut is y + z ≤ 1 again and the violation is 2⁻¹⁹ = 1.9e-6 exactly
        // (1 + 2⁻¹⁹ is a double): above 1e-6, kept. At (1, 1, 2⁻²⁰) it is 9.5e-7: not kept.
        #expect(KnapsackCoverCuts.minViolation == 1e-6)
        let above = KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0x1p-19], feasibility: 1e-7, minEfficacy: 0)
        #expect(above.count == 1 && above.first?.violation(at: [1, 1, 0x1p-19]) == 0x1p-19)
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0x1p-20], feasibility: 1e-7, minEfficacy: 0).isEmpty)
        // §6.7 after it: the cut kept above has efficacy 2⁻¹⁹/√2 = 1.3e-6, below 1e-5, and
        // `clean` rejects it.
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0x1p-19], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        // A NaN in the point at an item of the row: no cover, no cut, no trap.
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [1, .nan, 0.2], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        // A row without a knapsack (3 + 4 = 7 fits in 8): no cut at any point.
        let fits = coverLP([[3, 4, 0]], ru: [8])
        #expect(KnapsackCoverCuts.coverCuts(lp: fits, x: [1, 1, 1], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
    }

    @Test func aLowerSideGivesItsCut() throws {
        // 3x + 4y + 5z ≥ 4 over binaries: negated and complemented it is 3x̄ + 4ȳ + 5z̄ ≤ 8
        // (−4 + 3 + 4 + 5 = 8). At (0, 0, 0.8), x̂ = (1, 1, 0.2): the example again, in the
        // complements: the cover {x̄, ȳ, z̄}, minimal {ȳ, z̄}: ȳ + z̄ ≤ 1, that is
        // (1 − y) + (1 − z) ≤ 1: −y − z ≤ −1. Stored y + z ≥ 1 (x alone, 3, is not 4).
        // At the point y + z = 0.8: violated by 0.2.
        let lp = coverLP([[3, 4, 5]], rl: [4])
        let x: [Double] = [0, 0, 0.8]
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(cuts.count == 1)
        coverExpect(cuts[0], columns: [1, 2], coefficients: [1, 1], lower: 1)
        #expect(abs(cuts[0].violation(at: x) - 0.2) < 1e-9)
    }

    @Test func theCutsComeInTheOrderOfTheRowsUpperSideFirst() throws {
        // Seven binaries. Row 0: 3x₄ + 4x₅ + 5x₆ ≤ 8. Row 1: 9 ≤ 5x₀ + 5x₁ + 4x₂ + 4x₃ ≤ 9.
        // The point: (0.6, 0.6, 0, 0, 1, 1, 0.2).
        // Row 0, upper side: the example on columns 4 to 6: x₅ + x₆ ≤ 1, violated by 0.2.
        // Row 1, upper side: keys 0.4/5, 0.4/5, 1/4, 1/4: x₀, x₁ (5, 10 > 9); neither can be
        // dropped (5 ≤ 9); nothing else weighs 5: x₀ + x₁ ≤ 1, violated by 1.2 − 1 = 0.2.
        // Row 1, lower side: 5x̄₀ + 5x̄₁ + 4x̄₂ + 4x̄₃ ≤ −9 + 18 = 9 with x̂ = (0.4, 0.4, 1, 1):
        // keys 0.6/5, 0.6/5, 0, 0: x̄₂, x̄₃, x̄₀ (4, 8, 13 > 9). The drop visits x̄₀ (without
        // it 8), x̄₂ (without it 5 + 4 = 9), x̄₃ (without it 9): none above 9, all kept. The
        // heaviest is 5 and x̄₁ weighs 5: added. Σ x̄ ≤ 3 − 1 = 2 over the four, that is
        // 4 − Σ x ≤ 2: −Σ x ≤ −2, stored x₀ + x₁ + x₂ + x₃ ≥ 2. At the point Σ x = 1.2:
        // violated by 0.8, efficacy 0.8/√4 = 0.4.
        // (Row 1 holds at binary points with one 5 and one 4: both cuts hold there.)
        let lp = coverLP([[0, 0, 0, 0, 3, 4, 5], [5, 5, 4, 4, 0, 0, 0]], rl: [-.infinity, 9], ru: [8, 9])
        let x: [Double] = [0.6, 0.6, 0, 0, 1, 1, 0.2]
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(cuts.count == 3)
        coverExpect(cuts[0], columns: [5, 6], coefficients: [-1, -1], lower: -1)
        coverExpect(cuts[1], columns: [0, 1], coefficients: [-1, -1], lower: -1)
        coverExpect(cuts[2], columns: [0, 1, 2, 3], coefficients: [1, 1, 1, 1], lower: 2)
        #expect(abs(cuts[0].efficacy - 0.2 / 2.0.squareRoot()) < 1e-9)
        #expect(abs(cuts[1].efficacy - 0.2 / 2.0.squareRoot()) < 1e-9)
        #expect(abs(cuts[2].efficacy - 0.4) < 1e-9)
        // Two calls give the same array, bit for bit.
        let again = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        #expect(coverFields(again) == coverFields(cuts) && again.map(\.family) == cuts.map(\.family))
    }

    @Test func aRowWithAContinuousColumnGivesTheCutOfWhatIsLeft() throws {
        // 3x + 4y + 5z + w ≤ 9 with w continuous in [1, 5]: w is replaced by its lower
        // bound, 3x + 4y + 5z ≤ 9 − 1 = 8. At (1, 1, 0.2, 1) the example: y + z ≤ 1, on the
        // binaries alone: w has no term.
        let lp = coverLP([[3, 4, 5, 1]], ru: [9], xl: [0, 0, 0, 1], xu: [1, 1, 1, 5], integer: [0, 1, 2])
        let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 1, 0.2, 1], feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(cuts.count == 1)
        coverExpect(cuts[0], columns: [1, 2], coefficients: [-1, -1], lower: -1)
        // Without a lower bound on w the row has no knapsack: no cut.
        let free = coverLP(
            [[3, 4, 5, 1]], ru: [9], xl: [0, 0, 0, -.infinity], xu: [1, 1, 1, 5], integer: [0, 1, 2])
        #expect(KnapsackCoverCuts.coverCuts(lp: free, x: [1, 1, 0.2, 1], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
    }

    @Test func theBoundsOfANodeGiveTheCutsOfThatNode() throws {
        // 3x + 4y + 5z ≤ 8 at (1, 1, 1). With the problem's bounds: every key is 0, the cover
        // {x, y, z}; the drop visits x (4 + 5 = 9 > 8: dropped), y (0 + 5: kept), z (4: kept):
        // y + z ≤ 1, violated by 1.
        let lp = coverLP([[3, 4, 5]], ru: [8])
        let x: [Double] = [1, 1, 1]
        let root = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(root.count == 1)
        coverExpect(root[0], columns: [1, 2], coefficients: [-1, -1], lower: -1)
        // At a node that has fixed z at 1 (bounds of the 3 + 1 columns of [A −I]) z is no
        // item: 3x + 4y ≤ 8 − 5 = 3. The cover {x, y} (3 is not above 3, 7 is); the drop
        // visits x (without it 4 > 3: dropped) and keeps y: the cover {y}, y ≤ 0, stored
        // −y ≥ 0, violated by 1 at the point. A cut of the node: (0, 1, 0) is of the row.
        let node = GomoryCuts.Bounds(lower: [0, 0, 1, -.infinity], upper: [1, 1, 1, 8])
        let fixed = KnapsackCoverCuts.coverCuts(lp: lp, x: x, bounds: node, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(fixed.count == 1)
        coverExpect(fixed[0], columns: [1], coefficients: [-1], lower: 0)
        #expect(fixed[0].violation(at: x) == 1 && fixed[0].efficacy == 1)
    }

    // MARK: CUT-09, fix 1: the knapsack row of the admitted points; the limit on the terms

    @Test func theToleranceOfTheOracleIsAConstantOfThePackage() {
        #expect(KnapsackCoverCuts.oracleFeasibility == IntegerEnumeration.feasibilityTolerance)
        #expect(BranchAndBoundConstants.coverOracleFeasibility == IntegerEnumeration.feasibilityTolerance)
    }

    /// `K` of `admittedKnapsackRow` against the exact one, worked in fractions: at or above
    /// it (every step rounds upward), and at most 8 units in the last place above. `exact`
    /// is the double at or below the exact K.
    private func coverExpectAdmitted(
        _ k: KnapsackRow?, capacity exact: Double, weights: [Double], complemented: [Bool],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let k else {
            Issue.record("no row", sourceLocation: sourceLocation)
            return
        }
        #expect(
            k.items.map(\.weight) == weights && k.items.map(\.complemented) == complemented,
            sourceLocation: sourceLocation)
        #expect(
            k.capacity >= exact && k.capacity <= exact + 8 * exact.ulp, "\(k.capacity)", sourceLocation: sourceLocation)
    }

    @Test func theAdmittedCapacityOnExamplesWorkedByHand() {
        // f = 1e-7, r = 1e4·2⁻⁵² = 2.22e-12, f₀ = 1e-9, ulp = 2⁻⁵²; the constants of the rules
        // as they are computed (T10): r′ = 2r·(1 + ulp) + ulp = 4.44e-12, f₀′ = f₀·(1 + 2ulp)
        // = 1e-9·(1 + 4.4e-16). A row of n entries: γ = n·2⁻⁵², η = n·2⁻¹⁰⁷⁴ (3η of the order
        // of 1e-320: nothing at these sizes), ρ = γ + max(r′, f₀′)·(1 + γ) = γ + f₀′·(1 + γ),
        // α = max(f·unit, f₀′·max(1, |b|)) + 3η, unit = min(1, the largest |a|) = 1 in every
        // row here, and K = capAdm / (1 − ρ). The f₀′ of T10 moves no K below by as much as
        // a unit in its last place: every double here is the one of cycle 1
        // (`exact-of-cycle2.py` of the CUT-09 kit, fix cycle 2, worked in fractions).
        let f = 1e-7
        // The upper side, 3x + 4y + 5z ≤ 8 (n = 3): ρ = 1.0000006661e-9, α = max(1e-7, 8e-9)
        // = 1e-7, capAdm = 8 + 1e-7, K = 8.0000001 / (1 − ρ) = 8.00000010800000538. The row
        // on the stored numbers keeps 8.
        let upper = coverLP([[3, 4, 5]], ru: [8])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: upper, feasibility: f),
            capacity: 8.000000108000005, weights: [3, 4, 5], complemented: [false, false, false])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: upper)?.capacity == 8)
        // The lower side, 3x + 4y + 5z ≥ 4: negated, b = −4, all three complemented, each
        // adding (1 + ρ)·w: capAdm = −4 + 1e-7 + (1 + ρ)·12 = 8 + 1e-7 + 12ρ (α: |b| = 4,
        // max(1e-7, 4e-9)); K = 8.00000011200000799 / (1 − ρ) = 8.00000012000001348.
        let lower = coverLP([[3, 4, 5]], rl: [4])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: false, lp: lower, feasibility: f),
            capacity: 8.000000120000012, weights: [3, 4, 5], complemented: [true, true, true])
        // A complemented item, 3x − 2y ≤ 2 (n = 2, ρ = 1.000000444e-9): 3x + 2ȳ ≤
        // 2 + 1e-7 + (1 + ρ)·2 = 4.000000102000000888, K = 4.00000010600000255.
        let complemented = coverLP([[3, -2]], ru: [2])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: complemented, feasibility: f),
            capacity: 4.0000001060000026, weights: [3, 2], complemented: [false, true])
        // A column substituted at its lower bound: 3x + 4y + 5z + w ≤ 9, w continuous in
        // [1, 5] (n = 4). β = 1 − max(1e-7 + r·1, f₀′) = 0.99999989999778, and the term adds
        // −β + ρ·|β|: capAdm = 9 − β + 1e-7 + ρ·β = 8.000000201002229, K = 8.00000020900222886.
        // (The bound itself would give 8.000000109: the tolerant bound is in K.)
        let atLower = coverLP([[3, 4, 5, 1]], ru: [9], xl: [0, 0, 0, 1], xu: [1, 1, 1, 5], integer: [0, 1, 2])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: atLower, feasibility: f),
            capacity: 8.000000209002227, weights: [3, 4, 5], complemented: [false, false, false])
        // A column substituted at its upper bound: 3x + 4y + 5z − w ≤ 6, w continuous in
        // [0, 2]. β = 2 + max(1e-7 + r·2, f₀′) = 2.00000010000444, the term adds β + ρ·β:
        // capAdm = 8.00000020200444, K = 8.00000021000444939.
        let atUpper = coverLP([[3, 4, 5, -1]], ru: [6], xl: [0, 0, 0, 0], xu: [1, 1, 1, 2], integer: [0, 1, 2])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: atUpper, feasibility: f),
            capacity: 8.00000021000445, weights: [3, 4, 5], complemented: [false, false, false])
        // A row of many entries: Σ x_j ≤ 500.5 over 1,000 binaries. γ = 1000·2⁻⁵² = 2.22e-13,
        // ρ = 1.000222e-9; α = max(1e-7, f₀′·500.5) = 5.005e-7; capAdm = 500.5000005005,
        // K = 500.50000100111112 (with γ left out it would be 500.500001001: 1.1e-10 less).
        let many = coverLP([[Double](repeating: 1, count: 1_000)], ru: [500.5])
        coverExpectAdmitted(
            KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: many, feasibility: f),
            capacity: 500.5000010011111, weights: [Double](repeating: 1, count: 1_000),
            complemented: [Bool](repeating: false, count: 1_000))
    }

    @Test func theConstantsOfTheRulesAsTheyAreComputed() throws {
        // T10 of `verification/lean/KnapsackTolerance.lean`, worked in fractions (u = 2⁻⁵³,
        // ulp = 2u). r = 1e4·2⁻⁵² = 0x1.388p-39 and f₀ = 0x1.12e0be826d695p-30 (the double of
        // 1e-9) are the rules' own; the capacity takes r′ and f₀′ in their place.
        // r′ = 2r·(1 + ulp) + ulp = 20001·2⁻⁵² + 20000·2⁻¹⁰⁴, above 2(1 + u)r + u/(1 − u) =
        // 4.44100312e-12 (`T10d_constants`). 2r·(1 + ulp) rounded upward is 20000·2⁻⁵² + 2⁻⁸⁹
        // (20000·2⁻¹⁰⁴ is 1.22 units of 2⁻⁹⁰, the last place there), and adding ulp is exact:
        // 0x1.3884000000002p-38, the double just above the exact r′ (0.78 of a unit below it).
        #expect(KnapsackCoverCuts.Margin.roundoff == 0x1.3884000000002p-38)
        // f₀′ = f₀·(1 + 2ulp) = f₀ + f₀·2⁻⁵¹ = f₀ + 2.147·2⁻⁸² (2⁻⁸² the last place of f₀),
        // above f₀·(1 + u)/(1 − u) = f₀ + 1.074·2⁻⁸² (`T10d_constants`), rounded upward to
        // f₀ + 3·2⁻⁸²: 0x1.12e0be826d698p-30. f₀ itself is below what the oracle's row test as
        // computed can admit (`T10f_examples`).
        #expect(KnapsackCoverCuts.Margin.oracle == 0x1.12e0be826d698p-30)
        // 3·η = 3n·2⁻¹⁰⁷⁴, exact: 9·2⁻¹⁰⁷⁴ for a row of three entries, 3·2⁻¹⁰⁷⁴ for one (at
        // least 2·eps + 2·η = 2⁻¹⁰⁷⁴ + 2n·2⁻¹⁰⁷⁴).
        let three = try #require(KnapsackCoverCuts.Margin(feasibility: 1e-7, entries: 3))
        #expect(three.underflow == 9 * Double.leastNonzeroMagnitude)
        let one = try #require(KnapsackCoverCuts.Margin(feasibility: 1e-7, entries: 1))
        #expect(one.underflow == 3 * Double.leastNonzeroMagnitude)
        // ρ′ = γ + max(r′, f₀′)·(1 + γ) takes f₀′, the larger (`T10f_examples`): for n = 3,
        // 3·2⁻⁵² + f₀′·(1 + 3·2⁻⁵²) = 1.00000066613381587e-9, exactly worked, is not a double;
        // the double below it is 0x1.12e0ca826d69ap-30, and ρ′, rounded upward, is above it.
        // (With f₀ for f₀′, ρ′ is 0x1.12e0ca826d699p-30.)
        #expect(three.rho > 0x1.12e0ca826d69ap-30, "\(three.rho)")
    }

    @Test func theCapacityCoversTheOraclesTestsAsTheyAreComputed() throws {
        // The oracle's row test as computed admits `act′ − b` up to f₀·(1 + u)/(1 − u), and its
        // column test a value up to f₀/(1 − u) outside its bound (`T10b_oracle_row`,
        // `T10c_oracle_upper`), not f₀. At the feasibility 0 the search adds nothing to α.
        // x ≤ −1e-9, x binary (n = 1): b = −f₀, α = f₀′ + 3η, capAdm = f₀′ − f₀ + 3η, and
        // K = capAdm / (1 − ρ) ≥ f₀·2⁻⁵¹ = 2.147·2⁻⁸². T10 with its least constants asks
        // K ≥ f₀·2u/(1 − u) = 1.0737·2⁻⁸², whose double at or below is 0x1.12e0be870a00dp-82;
        // with f₀ in place of f₀′ K would be 2⁻⁸² and a little more, below it.
        let below = coverLP([[1]], ru: [-1e-9])
        let row = try #require(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: below, feasibility: 0))
        #expect(row.capacity >= 0x1.12e0be870a00dp-82, "\(row.capacity)")
        #expect(row.capacity >= 0x1.12e0be870a00dp-81, "below the exact K of the formula: \(row.capacity)")
        // x − y ≤ −2e-9, y continuous in [−5, 0] (n = 2): y is taken at its upper bound moved
        // out by f₀′, β = f₀′, and adds β + ρ·β; α = f₀′ + 3η: capAdm = −2f₀ + 2f₀′ + ρ·f₀′ + 3η,
        // K = 0x1.2725f6e729be8p-60 and a little (the double at or below the exact K). T10 with
        // its least constants (f₀/(1 − u) for the column, f₀·(1 + u)/(1 − u) for the row and ρ)
        // asks K ≥ 0x1.2725ec2a624d1p-60 (rounded downward); with f₀ for both the capacity is
        // below that.
        let lp = coverLP([[1, -1]], ru: [-2e-9], xl: [0, -5], xu: [1, 0], integer: [0])
        let upper = try #require(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: lp, feasibility: 0))
        #expect(upper.items.map(\.weight) == [1] && upper.items.map(\.complemented) == [false])
        #expect(upper.capacity >= 0x1.2725ec2a624d1p-60, "\(upper.capacity)")
        #expect(upper.capacity >= 0x1.2725f6e729be8p-60, "below the exact K of the formula: \(upper.capacity)")
    }

    @Test func theExamplesOfTheMarginOfTheAdmittedRow() throws {
        // `T9c_examples`. 0.8x + 1.1y ≤ 1.9: the doubles of 0.8 and 1.1 sum to the double of
        // 1.9 and 2⁻⁵² (`T6_examples`); K = (1.9 + 1e-7)/(1 − ρ) = 1.9000001019: no cover, no
        // row, no cut, at (1, 1) (which both rules admit) or beside it.
        let tenths = coverLP([[0.8, 1.1]], ru: [1.9])
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: tenths) != nil, "the stored row is a cover")
        #expect(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: tenths, feasibility: 1e-7) == nil)
        #expect(KnapsackCoverCuts.coverCuts(lp: tenths, x: [1, 0.9], feasibility: 1e-7, minEfficacy: 1e-5).isEmpty)
        #expect(IncumbentRule.admits([1, 1], on: tenths, feasibility: 1e-7))
        // 3x + 4y + 5z ≤ 8: K = 8.000000108 < 9 = 4 + 5, so {y, z} stays a cover, and the cut
        // y + z ≤ 1 at (1, 1, 0.2) is the one of the row on the stored numbers.
        let example = coverLP([[3, 4, 5]], ru: [8])
        let cuts = KnapsackCoverCuts.coverCuts(lp: example, x: [1, 1, 0.2], feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(cuts.count == 1)
        coverExpect(cuts[0], columns: [1, 2], coefficients: [-1, -1], lower: -1)
        // What the margin costs on whole data (`T7_when_lost`): about ρ·W + f₀·|b|, 2e-9 of
        // the weights W. Two items whose weights exceed b by one unit (n = 2, ρ = 1.0000000004e-9,
        // α = 1e-9·b): at b = 490,000,000 K = b + 0.98000022, below W, and the row stays; at
        // b = 500,000,000 K = b + 1.00000022, above W: no cover, no row. The stored row keeps b.
        let kept = coverLP([[245_000_000, 245_000_001]], ru: [490_000_000])
        let keptRow = KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: kept, feasibility: 1e-7)
        #expect(keptRow.map { $0.capacity < 490_000_001 } == true)
        let lost = coverLP([[250_000_000, 250_000_001]], ru: [500_000_000])
        #expect(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: lost, feasibility: 1e-7) == nil)
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: lost)?.capacity == 500_000_000)
    }

    @Test func aPointOneRuleAdmitsAndTheOtherNotIsNotRemoved() {
        // Admitted by the search, not by the oracle: x + y ≤ 2 − 5e-8 at (1, 1) misses the row
        // by 5e-8, within f·unit = 1e-7 and above f₀·max(1, 2, 2) = 2e-9. The stored weights,
        // 2, exceed the capacity: today's cut x + y ≤ 1 removes (1, 1). Now K = (2 − 5e-8 +
        // 1e-7)/(1 − ρ) = 2.000000052 ≥ 2: no cover.
        let bySearch = coverLP([[1, 1]], ru: [2 - 5e-8])
        #expect(IncumbentRule.admits([1, 1], on: bySearch, feasibility: 1e-7))
        #expect(IntegerEnumeration.feasiblePoints(of: bySearch)?.contains([1, 1]) == false)
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: bySearch).map { $0.capacity < 2 } == true)
        for cut in KnapsackCoverCuts.coverCuts(lp: bySearch, x: [1, 0.9], feasibility: 1e-7, minEfficacy: 1e-5) {
            #expect(cut.violation(at: [1, 1]) <= 0, "the search's point is removed")
        }
        // Admitted by the oracle, not by the search: 1000x + 1000y ≤ 2000 − 1e-6 at (1, 1)
        // misses by 1e-6, above the search's 1e-7·1 + r·2000 = 1.04e-7 and within the
        // oracle's 1e-9·max(1, 2000, 2000) = 2e-6. Now α = max(1e-7, 2e-6) = 2e-6 and
        // K = 2000.000003 ≥ 2000: no cover.
        let byOracle = coverLP([[1000, 1000]], ru: [2000 - 1e-6])
        #expect(!IncumbentRule.admits([1, 1], on: byOracle, feasibility: 1e-7))
        #expect(IntegerEnumeration.feasiblePoints(of: byOracle)?.contains([1, 1]) == true)
        #expect(KnapsackCoverCuts.knapsackRow(row: 0, upperSide: true, lp: byOracle).map { $0.capacity < 2000 } == true)
        for cut in KnapsackCoverCuts.coverCuts(lp: byOracle, x: [1, 0.9], feasibility: 1e-7, minEfficacy: 1e-5) {
            #expect(cut.violation(at: [1, 1]) <= 0, "the oracle's point is removed")
        }
    }

    @Test func theMarginFollowsTheFeasibilityOfTheRun() throws {
        // x + y ≤ 2 − 5e-6 at (1, 0.9). Under f = 1e-7, (1, 1) misses by 5e-6 and is admitted
        // by neither rule: K = 1.9999951 < 2, the cover {x, y}, the cut x + y ≤ 1. Under
        // f = 1e-5 the search admits (1, 1) and K = (2 − 5e-6 + 1e-5)/(1 − ρ) = 2.000005: no
        // cover, no cut.
        let lp = coverLP([[1, 1]], ru: [2 - 5e-6])
        #expect(!IncumbentRule.admits([1, 1], on: lp, feasibility: 1e-7))
        let tight = KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 0.9], feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(tight.count == 1)
        coverExpect(tight[0], columns: [0, 1], coefficients: [-1, -1], lower: -1)
        #expect(IncumbentRule.admits([1, 1], on: lp, feasibility: 1e-5))
        #expect(KnapsackCoverCuts.coverCuts(lp: lp, x: [1, 0.9], feasibility: 1e-5, minEfficacy: 1e-5).isEmpty)
        // A tolerance at which a binary could be admitted at −1 or 2 (a column within 1 of
        // its bounds): the theorems take a binary at 0 or 1, and no row is given. Neither for
        // a tolerance that is not a number.
        let example = coverLP([[3, 4, 5]], ru: [8])
        #expect(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: example, feasibility: 0.5) != nil)
        #expect(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: example, feasibility: 1) == nil)
        #expect(KnapsackCoverCuts.admittedKnapsackRow(row: 0, upperSide: true, lp: example, feasibility: .nan) == nil)
        #expect(
            KnapsackCoverCuts.coverCuts(lp: example, x: [1, 1, 0.2], feasibility: .infinity, minEfficacy: 1e-5).isEmpty)
    }

    @Test func aCoverWhoseExtensionPassesTheLimitGivesTheCutOfTheCoverAlone() throws {
        // 200 binaries: the limit is max(100, 200 / 2) = 100 terms. 6x₀ + 5x₁ + 7·(s items)
        // + 1·(the rest) ≤ 10 at (1, 0.8, 0, …): keys 0, 0.04, 1/7, 1: the cover {x₀, x₁}
        // (6, then 11 > K = 10.00000011), which the drop keeps whole (without x₁ 6, without
        // x₀ 5); the heaviest is 6 and the s sevens are added, the ones are not.
        func wide(sevens: Int) -> CompiledLP {
            coverLP(
                [[6, 5] + [Double](repeating: 7, count: sevens) + [Double](repeating: 1, count: 198 - sevens)],
                ru: [10])
        }
        var x = [Double](repeating: 0, count: 200)
        (x[0], x[1]) = (1, 0.8)
        // 98 sevens: 2 + 98 = 100 terms, the limit exactly: Σ_{j<100} x_j ≤ 1 is kept,
        // violated by 0.8, efficacy 0.8/√100 = 0.08.
        let reached = KnapsackCoverCuts.coverCuts(lp: wide(sevens: 98), x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(reached.count == 1)
        coverExpect(
            reached[0], columns: (0..<100).map { Int32($0) }, coefficients: [Double](repeating: -1, count: 100),
            lower: -1)
        #expect(abs(reached[0].efficacy - 0.08) < 1e-12)
        // 99 sevens: 101 terms, one past: the cut of the cover alone, x₀ + x₁ ≤ 1, efficacy
        // 0.8/√2.
        let passed = KnapsackCoverCuts.coverCuts(lp: wide(sevens: 99), x: x, feasibility: 1e-7, minEfficacy: 1e-5)
        try #require(passed.count == 1)
        coverExpect(passed[0], columns: [0, 1], coefficients: [-1, -1], lower: -1)
        #expect(abs(passed[0].efficacy - 0.8 / 2.0.squareRoot()) < 1e-12)
        // A cover alone past the limit: Σ x ≤ 100.5 over 200 binaries at 1 on the first 101.
        // The cover is those 101 (101 > K = 100.5000002), and no item can go (100 ≤ K); its
        // cut alone has 101 terms: no cut (§6.7).
        var full = [Double](repeating: 0, count: 200)
        for j in 0..<101 { full[j] = 1 }
        let cardinality = coverLP([[Double](repeating: 1, count: 200)], ru: [100.5])
        #expect(KnapsackCoverCuts.coverCuts(lp: cardinality, x: full, feasibility: 1e-7, minEfficacy: 0).isEmpty)
    }

    @Test func theTermsOfACutAreCountedByColumn() {
        // Items on columns 0, 0, 1: plain, plain, plain is 2 terms (x₀ twice: coefficient 2);
        // plain, complemented, plain is 1 (x₀ − x₀ leaves the cut). One per item otherwise.
        let twice = coverRow([3, 4, 5], capacity: 6, columns: [0, 0, 1])
        #expect(KnapsackCoverCuts.termCount(twice, of: [0, 1, 2]) == 2)
        let cancelled = coverRow([3, 4, 5], capacity: 6, complemented: [1], columns: [0, 0, 1])
        #expect(KnapsackCoverCuts.termCount(cancelled, of: [0, 1, 2]) == 1)
        #expect(KnapsackCoverCuts.coverCut(cancelled, cover: [0, 1, 2], extension: [])?.columns == [1])
        #expect(KnapsackCoverCuts.termCount(coverRow([3, 4, 5], capacity: 6), of: [2, 0]) == 2)
    }

    // MARK: CUT-09.6: the cuts of generated instances, checked at every integer point

    /// Generated binary problems with one to three knapsack rows; the cover cuts of
    /// `coverCuts` at the LP optimum of the relaxation; every cut at every point of
    /// `IntegerEnumeration.feasiblePoints(of:)`: `violation(at:) <= 1e-7`.
    ///
    /// An instance (seed 0x0C07_0906, 4 to 8 binaries) is built in thousandths, in integers,
    /// and each number divided by 1000 once, so that it is the double nearest its decimal. A
    /// row has whole weights (1 to 9), weights with one decimal (0.1 to 4.0) or with two
    /// (0.01 to 3.00); an entry is absent with chance 0.2 and negative (a complemented item)
    /// with chance 0.3. Its capacity, over the complemented items, is with chance 0.5 the sum
    /// of a subset of the weights and otherwise a multiple of the row's unit plus half a
    /// unit, which no subset sums to. The row is stored as a `≤` row (chance 0.5), negated as
    /// a `≥` row (0.25) or with both sides finite (0.25). The objective is maximized and
    /// pushes column j the way the first row weighs it with chance 0.85.
    ///
    /// **The rows above by a rounding.** With chance 0.3 the first row has one decimal and is
    /// drawn again (1000 times at most) until a subset's weights, which sum to the capacity
    /// exactly, sum above it as they are stored, as `0.8 + 1.1` does above 1.9; the objective
    /// then fills that subset and empties the rest. A cover certified on the stored numbers
    /// alone removes that point, which the oracle admits (the defect repaired in
    /// `admittedKnapsackRow`). With `knapsackRow` in its place this test fails, at 40
    /// instances as at 200.
    ///
    /// Measured, debug (40 instances): 38 relaxations solved, 35 instances with an oracle
    /// point, 22 with a fractional optimum, 11 with a row above by a rounding, 31 cuts, 152
    /// checks of a cut at a point. Release (200 instances): 186, 166, 113, 60, 168 and 2085.
    /// The floors are four fifths of those counts, so that the test cannot pass empty.
    @Test func coverCutsAreValidByEnumeration() async throws {
        // Whether the weights of `subset`, as stored, sum above the capacity of the knapsack row
        // of `a·x ≤ b` (thousandths), as stored: the sum rounded down, the capacity (b less the
        // negative entries) rounded up.
        func storedWeightsExceed(_ a: [Int], _ subset: [Int], _ b: Int) -> Bool {
            var capacity = Double(b) / 1000
            for weight in a where weight < 0 { capacity = Tableau.sumUpward(capacity, Double(-weight) / 1000) }
            var sum = 0.0
            for j in subset { sum = KnapsackCoverCuts.sumDownward(sum, Double(abs(a[j])) / 1000) }
            return sum > capacity
        }
        #if DEBUG
            let (instances, floors) = (40, (point: 28, fractional: 17, above: 8, cuts: 24, checks: 121))
        #else
            let (instances, floors) = (200, (point: 132, fractional: 90, above: 48, cuts: 134, checks: 1668))
        #endif
        var generator = SeededGenerator(seed: 0x0C07_0906)
        var (solved, withPoint, fractional, cutCount, checks, above) = (0, 0, 0, 0, 0, 0)
        for index in 0..<instances {
            let n = generator.integer(in: 4...8)
            let m = generator.integer(in: 1...3)
            var (rows, rl, ru) = ([[Double]](), [Double](), [Double]())
            var c = [Double](repeating: 0, count: n)
            for i in 0..<m {
                // The row in thousandths, as `Σ a·x ≤ b`.
                let aboveByRounding = i == 0 && generator.chance(0.3)
                let (unit, most) = aboveByRounding ? (100, 40) : [(1000, 9), (100, 40), (10, 300)][generator.integer(in: 0...2)]
                var (a, subset, capacity, b) = ([Int](), [Int](), 0, 0)
                var draws = 0
                repeat {
                    draws += 1
                    a = [Int](repeating: 0, count: n)
                    subset = []
                    for j in 0..<n where !generator.chance(0.2) {
                        let weight = unit * generator.integer(in: 1...most)
                        a[j] = generator.chance(0.3) ? -weight : weight
                    }
                    if a.allSatisfy({ $0 == 0 }) { a[0] = unit * most }
                    let total = a.reduce(0) { $0 + abs($1) }
                    if aboveByRounding || generator.chance(0.5) {
                        for j in 0..<n where a[j] != 0 && generator.chance(0.6) { subset.append(j) }
                        capacity = subset.reduce(0) { $0 + abs(a[$1]) }
                        if capacity == 0 { capacity = total }
                    } else {
                        capacity = unit * generator.integer(in: 0...max(0, total / unit - 1)) + unit / 2
                    }
                    b = capacity + a.reduce(0) { $0 + min($1, 0) }
                } while aboveByRounding && draws < 1000 && !storedWeightsExceed(a, subset, b)
                if aboveByRounding && storedWeightsExceed(a, subset, b) { above += 1 }
                let side = generator.integer(in: 0...3)
                if side == 2 {
                    rows.append(a.map { Double(-$0) / 1000 })
                    rl.append(Double(-b) / 1000)
                    ru.append(.infinity)
                } else {
                    rows.append(a.map { Double($0) / 1000 })
                    ru.append(Double(b) / 1000)
                    rl.append(side == 3 ? Double(b - unit * generator.integer(in: 0...capacity / unit)) / 1000 : -.infinity)
                }
                if i == 0, !subset.isEmpty, aboveByRounding || generator.chance(0.7) {
                    // The objective fills the subset and empties the rest: the LP optimum is
                    // the point whose weight is the capacity, where no other row is in the way.
                    for j in 0..<n {
                        let towards: Double = (a[j] < 0) == subset.contains(j) ? -1 : 1
                        c[j] = towards * Double(generator.integer(in: 1...9))
                    }
                } else if i == 0 {
                    for j in 0..<n {
                        let towards: Double = (a[j] < 0) == generator.chance(0.85) ? -1 : 1
                        c[j] = towards * Double(generator.integer(in: 1...9))
                    }
                }
            }
            let data = "instance \(index): rows \(rows), rl \(rl), ru \(ru), maximize \(c)"
            let lp = coverLP(rows, rl: rl, ru: ru, c: c, sense: .maximize)
            let points = try #require(IntegerEnumeration.feasiblePoints(of: lp), "no enumeration; \(data)")
            if !points.isEmpty { withPoint += 1 }
            let analysis = try await Simplex(.dual, presolve: false).solve(lp)
            guard analysis.status == .optimal, let x = analysis.primal else { continue }
            solved += 1
            if x.contains(where: { abs($0 - $0.rounded()) > 1e-6 }) { fractional += 1 }
            let cuts = KnapsackCoverCuts.coverCuts(lp: lp, x: x, feasibility: 1e-7, minEfficacy: 1e-5)
            cutCount += cuts.count
            for cut in cuts {
                for point in points {
                    checks += 1
                    #expect(
                        cut.violation(at: point) <= 1e-7,
                        """
                        \(data); LP optimum \(x); cut columns \(cut.columns), coefficients \(cut.coefficients), \
                        lower \(cut.lower); violated by \(cut.violation(at: point)) at the point \(point)
                        """)
                }
            }
        }
        #expect(withPoint >= floors.point, "instances with an oracle point: \(withPoint) of \(instances)")
        #expect(fractional >= floors.fractional, "instances with a fractional optimum: \(fractional) of \(instances)")
        #expect(above >= floors.above, "instances with a row above by a rounding: \(above) of \(instances)")
        #expect(cutCount >= floors.cuts, "cuts: \(cutCount)")
        #expect(checks >= floors.checks, "points checked: \(checks)")
    }
}
