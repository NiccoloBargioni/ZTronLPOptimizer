// The selection of a round's cuts (CUT-10): `CutPool.add`, `ordered` and `select`. The
// mathematics is in `verification/lean/CutSelection.lean` (S1 to S8).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    // MARK: Helpers (named `selection…`: the helpers of the other files are private to them)

    /// A cut with its efficacy written in, as `Cut.clean` would have left it.
    func selectionCut(
        _ columns: [Int32], _ coefficients: [Double], atLeast lower: Double, efficacy: Double,
        family: CutFamily = .gomory
    ) -> Cut {
        var cut = Cut(columns: columns, coefficients: coefficients, atLeast: lower, family: family)
        cut.efficacy = efficacy
        return cut
    }

    func selectionPool(_ cuts: [Cut]) -> CutPool {
        var pool = CutPool()
        for cut in cuts { pool.add(cut) }
        return pool
    }

    /// Every field of every cut, to compare two arrays of cuts exactly.
    func selectionFields(_ cuts: [Cut]) -> [String] {
        cuts.map { "\($0.efficacy) \($0.family) \($0.columns) \($0.lower) \($0.coefficients)" }
    }

    // MARK: CUT-10.1: identical cuts are one

    /// Row CUT-10.1. A cut, the same again, and the same scaled by 1 + 1e-12: one cut, the first.
    @Test func identicalCutsAreOneCut() {
        let cut = selectionCut([1, 4], [2, -3], atLeast: 5, efficacy: 0.5)
        let s = 1 + 1e-12
        let scaled = selectionCut([1, 4], [2 * s, -3 * s], atLeast: 5 * s, efficacy: 0.25, family: .knapsackCover)
        let pool = selectionPool([cut, cut, scaled])
        #expect(pool.count == 1)
        #expect(selectionFields(pool.cuts) == selectionFields([cut]), "the first stays, with its family and efficacy")
    }

    /// What is not identical is stored: another column, a coefficient or a right-hand side
    /// 1e-8 away (ten times the tolerance), the opposite cut, twice the cut.
    @Test func cutsThatDifferAreAllStored() {
        let cuts = [
            selectionCut([1, 4], [2, -3], atLeast: 5, efficacy: 0.5),
            selectionCut([1, 5], [2, -3], atLeast: 5, efficacy: 0.5),
            selectionCut([1, 4, 5], [2, -3, 1], atLeast: 5, efficacy: 0.5),
            selectionCut([1, 4], [2 * (1 + 1e-8), -3], atLeast: 5, efficacy: 0.5),
            selectionCut([1, 4], [2, -3 * (1 + 1e-8)], atLeast: 5, efficacy: 0.5),
            selectionCut([1, 4], [2, -3], atLeast: 5 * (1 + 1e-8), efficacy: 0.5),
            selectionCut([1, 4], [-2, 3], atLeast: -5, efficacy: 0.5),
            selectionCut([1, 4], [4, -6], atLeast: 10, efficacy: 0.5),
        ]
        #expect(selectionFields(selectionPool(cuts).cuts) == selectionFields(cuts))
    }

    /// The tolerance is relative to the larger of the two numbers and is met at either side:
    /// 8e-10 apart is one cut and 1.2e-9 apart is two, at a size of 1e-6 as at 1e6.
    @Test func theToleranceOfIdenticalCutsIsRelative() {
        for size in [1e-6, 1, 1e6] {
            let cut = selectionCut([0, 3], [size, size], atLeast: size, efficacy: 1)
            for (distance, count) in [(8e-10, 1), (-8e-10, 1), (1.2e-9, 2), (-1.2e-9, 2)] {
                let other = size * (1 + distance)
                let coefficient = selectionCut([0, 3], [size, other], atLeast: size, efficacy: 1)
                let side = selectionCut([0, 3], [size, size], atLeast: other, efficacy: 1)
                #expect(selectionPool([cut, coefficient]).count == count, "coefficient \(other) beside \(size)")
                #expect(selectionPool([cut, side]).count == count, "right-hand side \(other) beside \(size)")
            }
        }
        // A right-hand side of 0 is near no other number, and −0.0 is 0.
        let zero = selectionCut([0], [1], atLeast: 0, efficacy: 1)
        #expect(selectionPool([zero, selectionCut([0], [1], atLeast: 1e-300, efficacy: 1)]).count == 2)
        #expect(selectionPool([zero, selectionCut([0], [1], atLeast: -0.0, efficacy: 1)]).count == 1)
    }

    /// A cut with a number that is not finite is not stored, and does not disturb the others.
    @Test func aCutThatIsNotFiniteIsNotStored() {
        let cut = selectionCut([0, 1], [1, 1], atLeast: 1, efficacy: 0.5)
        for bad in [Double.nan, .infinity, -.infinity] {
            let pool = selectionPool([
                selectionCut([0, 1], [1, bad], atLeast: 1, efficacy: 0.5),
                selectionCut([0, 1], [1, 1], atLeast: bad, efficacy: 0.5),
                selectionCut([0, 1], [1, 1], atLeast: 1, efficacy: bad), cut,
            ])
            #expect(selectionFields(pool.cuts) == selectionFields([cut]), "\(bad)")
        }
    }

    // MARK: CUT-10.2: the order

    /// Twelve cuts of efficacy 0.5, in the order they must come out: each two neighbours are
    /// equal in every field before the one that decides (family, columns, right-hand side,
    /// coefficients).
    func selectionTies() -> [Cut] {
        [
            selectionCut([0, 1], [1, 2], atLeast: 1, efficacy: 0.5),
            selectionCut([0, 1], [1, 3], atLeast: 1, efficacy: 0.5),           // the second coefficient
            selectionCut([0, 1], [2, 1], atLeast: 1, efficacy: 0.5),           // the first coefficient
            selectionCut([0, 1], [1, 1], atLeast: 2, efficacy: 0.5),           // the right-hand side
            selectionCut([0, 1, 2], [1, 1, 1], atLeast: 0, efficacy: 0.5),     // a longer list of columns
            selectionCut([0, 2], [5, 5], atLeast: -1, efficacy: 0.5),          // a later column
            selectionCut([1], [1], atLeast: 3, efficacy: 0.5),                 // a shorter list, later
            selectionCut([0, 1], [1, 2], atLeast: 0, efficacy: 0.5, family: .knapsackCover),    // the family
            selectionCut([0, 1], [1, 1], atLeast: 0.5, efficacy: 0.5, family: .knapsackCover),
            selectionCut([0, 3], [1, 1], atLeast: -2, efficacy: 0.5, family: .knapsackCover),
            selectionCut([2], [1], atLeast: 1, efficacy: 0.5, family: .knapsackCover),
            selectionCut([2], [4], atLeast: 1, efficacy: 0.5, family: .knapsackCover),
        ]
    }

    /// 60 cuts from a fixed seed, no two of them identical: the twelve of `selectionTies` and
    /// 48 on 1 to 6 of 12 columns with whole coefficients and an efficacy of their own.
    func selectionRandomCuts() -> [Cut] {
        var generator = SeededGenerator(seed: 0x0C10_0002)
        return selectionTies() + (0..<48).map { _ in
            let columns = (0..<12).map(Int32.init).shuffled(using: &generator).prefix(generator.integer(in: 1...6))
            let coefficients = columns.map { _ in
                Double(generator.integer(in: 1...9)) * (generator.chance(0.5) ? 1 : -1)
            }
            return selectionCut(
                Array(columns), coefficients, atLeast: Double(generator.integer(in: -20...20)),
                efficacy: generator.uniform(), family: generator.chance(0.5) ? .gomory : .knapsackCover)
        }
    }

    /// Row CUT-10.2. 60 cuts, 12 of them of one efficacy, in 20 shuffled insertions: all are
    /// stored and the order that comes out is the same.
    @Test func thePoolOrderIsTotal() {
        let cuts = selectionRandomCuts()
        let expected = selectionFields(selectionPool(cuts).ordered())
        #expect(expected.count == 60)
        #expect(Set(cuts.map(\.efficacy)).count == 49, "twelve cuts of one efficacy, and 48 others")
        var generator = SeededGenerator(seed: 0x0C10_0012)
        for shuffle in 0..<20 {
            let pool = selectionPool(cuts.shuffled(using: &generator))
            #expect(selectionFields(pool.ordered()) == expected, "shuffle \(shuffle)")
        }
    }

    /// The order is the one the row names, and not only a total one: efficacy, the higher
    /// first, and the ties in the order in which `selectionTies` lists them.
    @Test func theOrderIsEfficacyThenTheTiesOfTheRow() {
        let ties = selectionTies()
        #expect(selectionFields(selectionPool(ties.reversed()).ordered()) == selectionFields(ties))
        let last = selectionCut([0], [1], atLeast: 0, efficacy: 0.25)
        let first = selectionCut([9], [9], atLeast: 9, efficacy: 0.75, family: .knapsackCover)
        let pool = selectionPool([last] + ties.reversed() + [first])
        #expect(selectionFields(pool.ordered()) == selectionFields([first] + ties + [last]))
    }

    // MARK: CUT-10.3: the parallelism filter

    /// The cut `x0·cosine + x1·√(1 − cosine²) ≥ 1`, whose cosine with `x0 ≥ 1` is `cosine`.
    private func selectionCut(cosine: Double, efficacy: Double) -> Cut {
        selectionCut([0, 1], [cosine, (1 - cosine * cosine).squareRoot()], atLeast: 1, efficacy: efficacy)
    }

    /// Row CUT-10.3. Of two cuts with cosine 0.95 the more efficacious is chosen alone, whichever
    /// is added first; with cosine 0.85 both are, the more efficacious first.
    @Test func nearlyParallelCutsAreSkipped() {
        let axis = selectionCut([0], [1], atLeast: 1, efficacy: 0.5)
        for efficacy in [0.4, 0.6] {
            let near = selectionCut(cosine: 0.95, efficacy: efficacy)
            let far = selectionCut(cosine: 0.85, efficacy: efficacy)
            for pair in [[axis, near], [near, axis]] {
                let best = efficacy > 0.5 ? near : axis
                #expect(selectionFields(selectionPool(pair).select(.default)) == selectionFields([best]))
            }
            for pair in [[axis, far], [far, axis]] {
                let both = efficacy > 0.5 ? [far, axis] : [axis, far]
                #expect(selectionFields(selectionPool(pair).select(.default)) == selectionFields(both))
            }
        }
    }

    /// A cut is compared with every cut chosen, and with no cut that was skipped: at the angles
    /// 0°, 20°, 40° and 10° (cosine 0.94 at 20°, 0.77 at 40°; the limit 0.9 is 25.8°) the
    /// second is skipped for the first, the third is chosen, for all that it is 20° from the
    /// second, and the fourth is skipped for the first, which is not the last chosen (30° away).
    @Test func aCutIsComparedWithEveryCutChosenAndNoOther() {
        let angles = [(0.0, 0.9), (20, 0.8), (40, 0.7), (10, 0.6)]
        let cuts = angles.map { (degrees, efficacy) -> Cut in
            // cos 0°, 20°, 40°, 10° to 15 digits: no libm in a test of an order.
            let cosine = [0: 1, 20: 0.939692620785908, 40: 0.766044443118978, 10: 0.984807753012208][degrees]!
            return selectionCut(cosine: cosine, efficacy: efficacy)
        }
        #expect(selectionFields(selectionPool(cuts).select(.default)) == selectionFields([cuts[0], cuts[2]]))
    }

    /// The two sides of a row point opposite ways (cosine −1): both are chosen, at the default
    /// and at the strictest limit.
    @Test func oppositeCutsAreBothChosen() {
        let cuts = [
            selectionCut([0, 1], [1, 2], atLeast: 1, efficacy: 0.5),
            selectionCut([0, 1], [-1, -2], atLeast: -1.5, efficacy: 0.25),
        ]
        for limit in [0.9, 0] {
            #expect(selectionFields(selectionPool(cuts).select(Cuts(maxParallelism: limit))) == selectionFields(cuts))
        }
    }

    /// At 1 and above the filter is off, for a pair whose cosine is computed above 1 too; a NaN
    /// is read as 0 (`Cuts.normalized`): no two cuts at less than a right angle.
    @Test func theParallelismFilterIsOffAtOne() throws {
        // `c` and 2·`c` are parallel. The search is for coefficients whose computed cosine is above 1.
        let above = try #require(
            (1...200).lazy.map { self.selectionCut([0, 1], [1, Double($0) / 7], atLeast: 1, efficacy: 0.5) }
                .first { $0.cosine(with: $0) > 1 }, "no cosine of a cut with itself is computed above 1")
        let twice = selectionCut([0, 1], above.coefficients.map { 2 * $0 }, atLeast: 3, efficacy: 0.25)
        #expect(above.cosine(with: twice) > 1)
        let pool = selectionPool([above, twice])
        #expect(pool.select(Cuts(maxParallelism: 1)).count == 2)
        #expect(pool.select(Cuts(maxParallelism: 2)).count == 2)
        #expect(pool.select(.default).count == 1)
        let apart = selectionPool([
            selectionCut([0], [1], atLeast: 1, efficacy: 0.5), selectionCut(cosine: 0.01, efficacy: 0.25),
            selectionCut([1], [1], atLeast: 1, efficacy: 0.125),
        ])
        #expect(apart.select(Cuts(maxParallelism: .nan)).map(\.efficacy) == [0.5, 0.125])
    }

    // MARK: CUT-10.4: the cap

    /// Row CUT-10.4. 150 cuts on disjoint supports, added in a shuffled order: exactly 100 are
    /// chosen, the 100 most efficacious, the highest first.
    @Test func selectionIsCapped() {
        let cuts = (0..<150).map { k -> Cut in
            let column = Int32(2 * k)
            let efficacy = Double(1000 - k) / 1000
            return selectionCut([column, column + 1], [1, 1], atLeast: 1, efficacy: efficacy)
        }
        var generator = SeededGenerator(seed: 0x0C10_0004)
        let pool = selectionPool(cuts.shuffled(using: &generator))
        let chosen = pool.select(.default)
        #expect(chosen.count == 100)
        #expect(selectionFields(chosen) == selectionFields(Array(cuts.prefix(100))))
        #expect(pool.select(Cuts(maxCutsPerRound: 150)).count == 150)
        #expect(pool.select(Cuts(maxCutsPerRound: 1)).map(\.efficacy) == [1])
        #expect(pool.select(Cuts(maxCutsPerRound: 0)).isEmpty)
        #expect(pool.select(Cuts(maxCutsPerRound: -3)).isEmpty, "read as 0 (`Cuts.normalized`)")
    }

    /// The cap counts the cuts chosen, not the cuts looked at: skipped cuts take no place.
    @Test func skippedCutsDoNotCountTowardsTheCap() {
        let parallel = (0..<5).map { k -> Cut in
            let (coefficient, efficacy) = (Double(100 + k) / 100, Double(90 - k) / 100)
            return selectionCut([0, 1], [1, coefficient], atLeast: 1, efficacy: efficacy)
        }
        let apart = (1..<4).map { k -> Cut in
            let (column, efficacy) = (Int32(2 * k), Double(50 - k) / 100)
            return selectionCut([column], [1], atLeast: 1, efficacy: efficacy)
        }
        let chosen = selectionPool(parallel + apart).select(Cuts(maxCutsPerRound: 3))
        #expect(selectionFields(chosen) == selectionFields([parallel[0], apart[0], apart[1]]))
    }

    // MARK: CUT-10.5: the order of insertion

    /// Row CUT-10.5. The 60 cuts of `selectionRandomCuts` are added in 20 shuffled orders, and
    /// `select` chooses the same cuts, in the same order, every time, with every field equal.
    /// This is checked at the default options, where the parallelism filter skips 10 of the 60
    /// cuts and 50 are chosen, and at a limit of 0.5 with a cap of 10, where the filter skips 4
    /// of the 14 cuts it looks at and the cap stops the selection at 10. Both facts are asserted,
    /// so a `select` that only returned `ordered()` would fail. The claim holds because no two
    /// of the 60 cuts are identical (theorem `S7` of `verification/lean/CutSelection.lean`); with
    /// nearly identical cuts it is false (`S4_order_dependent`). An empty pool chooses nothing.
    @Test func selectionDoesNotDependOnInsertionOrder() {
        let cuts = selectionRandomCuts()
        let ordered = selectionPool(cuts).ordered()
        let capped = Cuts(maxCutsPerRound: 10, maxParallelism: 0.5)
        var generator = SeededGenerator(seed: 0x0C10_0015)
        for (name, options, chosenCount, skipped) in [("default", Cuts.default, 50, 10), ("limit 0.5, cap 10", capped, 10, 4)] {
            let expected = selectionPool(cuts).select(options)
            #expect(expected.count == chosenCount, "\(name): the cuts chosen")
            // The cuts looked at are those of `ordered()` up to the last one chosen; of these
            // the chosen ones are `expected`, the others were skipped by the filter.
            let looked = expected.last.flatMap { last in
                ordered.firstIndex { selectionFields([$0]) == selectionFields([last]) }.map { $0 + 1 }
            } ?? 0
            #expect(looked - expected.count == skipped, "\(name): the filter skips cuts")
            #expect(selectionFields(expected) != selectionFields(Array(ordered.prefix(expected.count))), "\(name): not the first of `ordered()`")
            if options.maxCutsPerRound < ordered.count {
                let uncapped = selectionPool(cuts).select(Cuts(maxCutsPerRound: 1000, maxParallelism: options.maxParallelism))
                #expect(uncapped.count > expected.count, "\(name): the cap stops the selection")
                #expect(expected.count == options.maxCutsPerRound, "\(name): the cap is reached")
            }
            let expectedFields = selectionFields(expected)
            for shuffle in 0..<20 {
                let pool = selectionPool(cuts.shuffled(using: &generator))
                #expect(selectionFields(pool.select(options)) == expectedFields, "\(name), shuffle \(shuffle)")
            }
        }
        #expect(CutPool().select(.default).isEmpty)
    }

    // MARK: The review of the group (2026-12-17, Opus 5.5 · high; handoff/review-cut10/report.md)

    /// Finding 1 (medium, a test gap). Mutant: `add` compares with the last stored cut on the
    /// same columns only, and the third cut, which is the first again, is stored twice.
    @Test func aCutIsComparedWithEveryStoredCutOnItsColumns() {
        let cuts = [
            selectionCut([0, 1], [1, 2], atLeast: 1, efficacy: 0.5),
            selectionCut([0, 1], [1, 3], atLeast: 1, efficacy: 0.5),
            selectionCut([0, 1], [1, 2], atLeast: 1, efficacy: 0.4),
        ]
        #expect(selectionFields(selectionPool(cuts).cuts) == selectionFields(Array(cuts.prefix(2))))
    }

    /// Finding 2 (medium by the rubric, a test gap at the last bits). The tolerance is taken of
    /// the larger of the two numbers. Mutant: of the smaller, which tells 86 and 86.000000086
    /// apart.
    @Test func theToleranceIsTakenOfTheLargerNumber() {
        let (a, b) = (86.0, 86.000000086)
        #expect(b - a > CutPool.identityTolerance * a && b - a <= CutPool.identityTolerance * b)
        for pair in [(a, b), (b, a)] {
            let coefficients = [pair.0, pair.1].map { selectionCut([0], [$0], atLeast: 1, efficacy: 0.5) }
            let sides = [pair.0, pair.1].map { selectionCut([0], [1], atLeast: $0, efficacy: 0.5) }
            #expect(selectionPool(coefficients).count == 1 && selectionPool(sides).count == 1, "\(pair)")
        }
    }

    /// The reviewer's third test: at a limit below 0, read as 0, two cuts at an obtuse angle
    /// (cosine −0.5) are both chosen. Mutants: the magnitude of the cosine; the options read
    /// as given.
    @Test func cutsAtAnObtuseAngleAreBothChosen() {
        let cuts = [
            selectionCut([0], [1], atLeast: 1, efficacy: 0.5),
            selectionCut([0, 1], [-1, 3.0.squareRoot()], atLeast: 1, efficacy: 0.4),
        ]
        #expect(selectionFields(selectionPool(cuts).select(Cuts(maxParallelism: -1))) == selectionFields(cuts))
    }

    /// Finding 4 (low). `Cut.clean` can return a cut whose efficacy is +∞, where the violation
    /// over the norm overflows: `1e-300·x0 ≥ 1e10`. The pool does not store it, and says so
    /// by its count only. Leaving a cut out is valid.
    @Test func aCutOfInfiniteEfficacyIsNotStored() throws {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [1], xl: [0], xu: [1], integer: [0])
        for family in CutFamily.allCases {
            let cut = Cut(columns: [0], coefficients: [1e-300], atLeast: 1e10, family: family)
            let cleaned = try #require(cut.clean(against: lp, minEfficacy: 1e-5, at: [0]))
            #expect(cleaned.efficacy == .infinity && cleaned.isFinite)
            #expect(selectionPool([cleaned]).count == 0)
        }
    }

    /// Finding 5 (low). The computed cosine depends on which cut is asked, in the last bits
    /// (by no more than 4 units of 2⁻⁵² over these 400 pairs), so "above the limit" is decided
    /// for a pair in one direction: the cut chosen earlier is asked about the later.
    @Test func theCosineOfAPairDependsOnTheDirectionInTheLastBitsOnly() {
        var generator = SeededGenerator(seed: 0x0C10_0005)
        var (different, largest) = (0, 0.0)
        for _ in 0..<400 {
            let pair = (0..<2).map { _ in
                selectionCut([0, 1, 2], (0..<3).map { _ in generator.uniform(in: -9...9) }, atLeast: 1, efficacy: 1)
            }
            let distance = abs(pair[0].cosine(with: pair[1]) - pair[1].cosine(with: pair[0]))
            if distance > 0 { different += 1 }
            largest = max(largest, distance)
        }
        #expect(different > 0, "no pair is computed differently in the two directions")
        #expect(largest <= 4 * Double.ulpOfOne, "\(largest)")
    }

    /// Finding 7 (low). Right-hand sides 0 and −0 are one, and the first stays: it prints as
    /// it came and compares as 0.
    @Test func aRightHandSideOfZeroHasOneSignThatOfTheFirst() {
        let (plus, minus) = (
            selectionCut([0], [1], atLeast: 0, efficacy: 1), selectionCut([0], [1], atLeast: -0.0, efficacy: 1))
        #expect(selectionPool([plus, minus]).cuts.map(\.lower.sign) == [.plus])
        #expect(selectionPool([minus, plus]).cuts.map(\.lower.sign) == [.minus])
    }

    /// Findings 4, 6 and 8 (low, wording): sentences of the pool's comments that claimed more
    /// than holds. `Cut.clean` does let an infinite efficacy through; S7 is about the
    /// selection, and what the pool stores is S5a's; a multiple of a cut is skipped only
    /// where the filter is on; the parallelism filter, not the identity test, is what keeps
    /// near copies out of the LP.
    @Test func theCommentsOfTheCutPoolClaimWhatHolds() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func text(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
                .replacingOccurrences(of: "\n    /// ", with: " ")
        }
        let pool = try text("Sources/ZTronLPBranchAndBound/Cuts/CutPool.swift")
        #expect(!pool.contains("`Cut.clean` lets none through"))
        #expect(!pool.contains("the order has no effect (`S7`)"))
        #expect(!pool.contains("and the selection skips the second for that."))
        #expect(!pool.contains("A round adds its cuts in a fixed order."))
        #expect(pool.contains("`S5a`"))
        let constants = try text("Sources/ZTronLPBranchAndBound/Constants.swift")
        #expect(!constants.contains("Protects: the LP of a round from two rows that differ by rounding alone"))
    }
}
