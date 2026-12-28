// The parts of the repair of `aReducedSearchHasNoValueThatNoPointHas` (2026-12-25, specification
// §13.17 item 100 (g)), each on its own: what an end that a rule computed is known to in mode
// `.reduceMILP`, and which of two numbers the engine gets for it. What a solve answers is in
// `ReducedEndsTests.swift` of `ZTronLPOptimizerTests`.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: what an end is known to, and the end that the engine gets")
struct ReducedEndsPartsTests {
    static let inf = Double.infinity

    static func workspace(_ lp: CompiledLP, _ mode: Presolve.Mode = .reduceMILP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: .milp))
    }

    /// `x + 8·y + z ≤ 20` and `x − y ≥ −5` over [0, 10]³: the largest entry of x is 1, that of y 8.
    static let two = denseLP(
        rows: [[1, 8, 1], [1, -1, 0]], rl: [-inf, -5], ru: [20, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10])

    /// An end that is known to a hundredth of the tolerance over the largest entry of its column is
    /// handed on as it was computed, bit for bit; one that is known less well moved out by what it
    /// is known to; and none outside the bound that the run worked with. The inner of two ends
    /// behind one bound counts, with what it is known to itself.
    @Test func anEndIsHandedOnAsFarInAsItIsKnown() {
        var ws = Self.workspace(Self.two)
        #expect(ws.coarseEnd == 1e-9 && ws.reach(ofColumn: 0) == 1 && ws.reach(ofColumn: 1) == 8)
        ws.setBounds(column: 0, lower: 1 - 1e-6, upper: 3 + 1e-6)
        ws.notePlainEnd(1, column: 0, isLower: true, known: 1e-9)
        ws.notePlainEnd(3, column: 0, isLower: false, known: 1.01e-9)
        #expect(ws.handedOnEnd(column: 0, atUpper: false) == 1)
        let upper = ws.handedOnEnd(column: 0, atUpper: true)
        #expect(upper > 3 + 1e-9 && upper < 3 + 1.02e-9)
        // The same two numbers behind an entry of 8.
        ws.setBounds(column: 1, lower: 1 - 1e-6, upper: 3 + 1e-6)
        ws.notePlainEnd(1, column: 1, isLower: true, known: 1e-9)
        ws.notePlainEnd(3, column: 1, isLower: false, known: 1e-9 / 8)
        let lower = ws.handedOnEnd(column: 1, atUpper: false)
        #expect(lower < 1 && lower > 1 - 1.01e-9 && ws.handedOnEnd(column: 1, atUpper: true) == 3)
        // Known to more than the run moved it out by: the working bound.
        ws.notePlainEnd(1, column: 1, isLower: true, known: 1e-9)
        ws.setBounds(column: 2, lower: 1 - 1e-6, upper: 10)
        ws.notePlainEnd(1, column: 2, isLower: true, known: 1e-5)
        #expect(ws.handedOnEnd(column: 2, atUpper: false) == 1 - 1e-6)
        // Two ends behind one bound: the inner one, and what that one is known to.
        ws.notePlainEnd(1 - 1e-7, column: 0, isLower: true, known: 1e-5)
        #expect(ws.handedOnEnd(column: 0, atUpper: false) == 1)
        ws.notePlainEnd(1 + 1e-7, column: 0, isLower: true, known: 1e-5)
        #expect(ws.handedOnEnd(column: 0, atUpper: false) == 1 - 1e-6)
        // A column on which others stand through a doubleton equation: the limit is theirs.
        ws.setBounds(column: 2, lower: 2 - 1e-6, upper: 10)
        ws.notePlainEnd(2, column: 2, isLower: true, known: 1e-10)
        #expect(ws.handedOnEnd(column: 2, atUpper: false) == 2)
        ws.doubletonLoads[2] = PresolveWorkspace.DoubletonLoad(growth: 100)
        #expect(ws.handedOnEnd(column: 2, atUpper: false) < 2)
        // Handed on: the bounds that the reduced problem gets, and nothing noted any more.
        ws.handOnPlainEnds()
        #expect(ws.xl[0] == 1 - 1e-6 && ws.xu[0] == upper && ws.xl[1] == lower && ws.xu[1] == 3)
        #expect(ws.plainLowerEnds.isEmpty && ws.plainUpperEnds.isEmpty)
    }

    /// An end that the run did not take is there for the rules that put a column on a bound and for the
    /// ends that are computed from it, and the engine gets the bound that the column had. Behind a bound
    /// that was moved out from another end the inner of the two counts, as before.
    @Test func anEndThatWasNotTakenStaysWithTheRun() {
        var ws = Self.workspace(Self.two)
        ws.setBounds(column: 0, lower: 1, upper: 3)
        ws.notePlainEnd(1 + 1e-13, column: 0, isLower: true, known: 1e-12, isKept: true)
        #expect(ws.placed(column: 0, atUpper: false) == 1 + 1e-13)
        #expect(ws.handedOnEnd(column: 0, atUpper: false) == 1)
        ws.notePlainEnd(1 + 2e-13, column: 0, isLower: true, known: 1e-12)
        #expect(ws.handedOnEnd(column: 0, atUpper: false) == 1 + 2e-13)
        ws.handOnPlainEnds()
        #expect(ws.xl[0] == 1 + 2e-13 && ws.xu[0] == 3)
    }

    /// In mode `.boundsOnly` nothing is noted that is known to more, and the engine gets every
    /// noted end as it was computed, as before.
    @Test func theOtherModeHandsOnWhatItNoted() {
        var ws = Self.workspace(Self.two, .boundsOnly)
        ws.setBounds(column: 1, lower: 1 - 1e-6, upper: 3)
        ws.notePlainEnd(1, column: 1, isLower: true)
        #expect(ws.handedOnEnd(column: 1, atUpper: false) == 1 && ws.handedOnEnd(column: 1, atUpper: true) == 3)
        ws.handOnPlainEnds()
        #expect(ws.xl[1] == 1 && ws.xu[1] == 3)
    }

    /// What an end is known to goes on to the end that is computed from it, times the ratio of the
    /// two entries: down a chain of rows an end is as coarse as the one it came from. Rule M1 reads
    /// `x + 0.01·y = 5` with x ≤ 3 + 1e-6, an end that was computed as 3 and is known to 1e-7: the
    /// lower end of y is 200, known to 1e-5, and the engine gets the working one. With x known to
    /// 1e-13 it gets 200. (`the_next_end_is_known_to_the_sum` in `verification/lean/KnownEnds.lean`.)
    @Test(arguments: [(1e-7, false), (1e-13, true)]) func whatAnEndIsKnownToGoesOnToTheNextOne(_ known: Double, _ exact: Bool) {
        let lp = denseLP(
            rows: [[1, 0.01, 0], [0, 1, 1]], rl: [5, -Self.inf], ru: [5, 900], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 1000, 1000])
        var ws = Self.workspace(lp)
        ws.setBounds(column: 0, lower: 0, upper: 3 + 1e-6)
        ws.notePlainEnd(3, column: 0, isLower: false, known: known)
        #expect(ws.tighten(row: 0, column: 1, coefficient: 0.01) == 2)
        let end = ws.plainLowerEnds[1]
        #expect(ws.xl[1] < 200 - 0.9e-4 && end?.plain == 200, "\(ws.xl[1]) \(String(describing: end))")
        #expect((end?.known ?? 0) >= 100 * known && (end?.known ?? 1) <= 101 * known + 1e-12, "\(String(describing: end))")
        #expect((ws.handedOnEnd(column: 1, atUpper: false) == 200) == exact)
    }

    /// What the numbers of a row leave open: nothing where every one of them is stored as it was
    /// typed, and `CompiledLP.roundingFloorUnits` units in the last place of the terms otherwise.
    /// The row of the finding (seed 69954), `0.001·y − 1000·z = −4000` at z = 4, gives the end 0
    /// with nothing open; the first row of seed 94423, behind a side of 2.3e10, one known to some 5e-5.
    @Test func whatTheNumbersOfARowLeaveOpenIsKept() {
        let good = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, -1000), (0, 1, 0.001), (1, 1, 7), (1, 2, 1)]), c: [0, 1e10, 1],
            sense: .minimize, xl: [1, -500_000, 0], xu: [4, 500_000, 9], rl: [-4000, -Self.inf], ru: [-4000, 5],
            integerColumns: [0])
        var ws = Self.workspace(good)
        #expect(ws.tighten(row: 0, column: 1, coefficient: 0.001) == 1)
        #expect(ws.handedOnEnd(column: 1, atUpper: true) == 0, "\(ws.xu[1]) \(String(describing: ws.plainUpperEnds[1]))")

        let coarse = denseLP(
            rows: [[0.3, 3], [15, 2]], rl: [-Self.inf, 15_540_000_005.625], ru: [23_310_000_000.1125, 15_540_000_005.625],
            c: [-1.5, -3], xl: [0, 7_770_000_000], xu: [5, 7_780_000_000])
        var large = Self.workspace(coarse)
        #expect(large.tighten(row: 0, column: 0, coefficient: 0.3) == 1)
        let end = large.plainUpperEnds[0]
        #expect(end.map { $0.known > 2e-5 && $0.known < 2e-4 } == true, "\(String(describing: end))")
        // Re-read on 2026-12-28. It was `== large.xu[0]`, the bound that the run worked with, which was
        // 0.3749974568684896 and inside the 0.375 of the numbers as typed (`OpenEndsPartsTests`). The run now
        // has room for all that is open, and the engine for the half unit of each number: a nearer end.
        let engine = large.handedOnEnd(column: 0, atUpper: true)
        #expect(engine >= 0.375 && engine < 0.375 + 1e-5 && engine < large.xu[0], "\(engine) \(large.xu[0])")
    }

    /// The two other rules that note an end say what it is known to as well. A row that is left with
    /// one column: `7·x + 0.3·y ≤ 750000013.75` after y left at 2.5e9 gives x the upper end 13.75 / 7,
    /// and 0.3·2.5e9 has left 2.8e-8 of rounding in the side: the end is known to 7.9e-9, more than the
    /// limit, and stays as the run worked with it. A doubleton equation:
    /// `0.3·x + 3·y = 23310000000.1125` hands the box of the column that leaves to the one that stays.
    @Test func theOtherRulesSayWhatTheirEndsAreKnownTo() throws {
        let row = denseLP(
            rows: [[7, 0.3], [1, 0]], rl: [-Self.inf, 0], ru: [750_000_013.75, 9], c: [-1, 1], xl: [0, 2.5e9], xu: [5, 5e9])
        var ws = Self.workspace(row)
        ws.substitute(row: 0, coefficient: 0.3, value: 2.5e9)
        ws.deactivate(column: 1)
        ws.handsOnComputedEnds = true
        ws.rowActive[1] = false
        #expect(ws.singletonRows() == nil)
        let end = try #require(ws.plainUpperEnds[0])
        #expect(abs(end.plain - 13.75 / 7) < 1e-7 && end.known > 1e-9 && end.known < 1e-6, "\(end)")
        #expect(ws.handedOnEnd(column: 0, atUpper: true) == ws.xu[0])

        let pair = denseLP(
            rows: [[0.3, 3]], rl: [23_310_000_000.1125], ru: [23_310_000_000.1125], c: [1, 1], xl: [0, 7_769_999_999.5],
            xu: [5, 7_770_000_000])
        let two = Self.workspace(pair)
        let doubleton = PresolveWorkspace.Doubleton(
            row: 0, removed: 1, kept: 0, removedCoefficient: 3, keptCoefficient: 0.3, rhs: 23_310_000_000.1125,
            constant: 23_310_000_000.1125 / 3, ratio: 0.3 / 3, integral: false)
        let bounds = try #require(two.doubletonBounds(doubleton))
        let lower = try #require(bounds.plainLower)
        #expect(abs(lower - 0.375) < 1e-4 && bounds.knownLower > 1e-5 && bounds.knownLower < 1e-3, "\(bounds)")
    }
}
