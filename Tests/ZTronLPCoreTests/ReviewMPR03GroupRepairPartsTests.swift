// The parts of the repair of MPR-03's group findings (2026-12-24, specification §13.17 item 89),
// each on its own: what a side is handed on as, and where a rule puts a column that it fixes.
// These tests name declarations that came with the repair; what a solve answers is in
// `ReviewMPR03GroupRepairTests.swift` of `ZTronLPOptimizerTests`.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: sides and ends that a substitution hands on")
struct ReviewMPR03GroupRepairPartsTests {
    static func workspace(_ lp: CompiledLP, _ mode: Presolve.Mode = .reduceMILP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: .milp))
    }

    /// `x + y + z` between two sides, with x in [0, 1e10], y and z in [0, 10].
    static let row = denseLP(rows: [[3, 1, 1]], rl: [7.5e9], ru: [7.5e9 + 20], c: [0, 1, 1], xl: [0, 0, 0], xu: [1e10, 10, 10])

    /// A side is handed on moved outward by what the substitutions rounded in it, where that is
    /// more than `coarseEnd`: 2.5e9 less a third moves 7.5e9 by a number that a double rounds by
    /// up to 4.8e-7. A value that the double product holds leaves the side as it is, bit for bit,
    /// and so does a mode that owes more than a point.
    @Test func aSideIsHandedOnWithItsRounding() {
        var ws = Self.workspace(Self.row)
        ws.substitute(row: 0, coefficient: 3, value: 2.5e9 - 1.0 / 3)
        let (lower, upper) = (ws.handedOnSide(row: 0, side: .lower), ws.handedOnSide(row: 0, side: .upper))
        #expect(ws.rlRounding[0] > ws.coarseEnd && ws.rlRounding[0] < 1e-6)
        #expect(lower < ws.rl[0] && lower >= ws.rl[0] - 1.001 * ws.rlRounding[0])
        #expect(upper > ws.ru[0] && upper <= ws.ru[0] + 1.001 * ws.ruRounding[0])

        var exact = Self.workspace(Self.row)
        exact.substitute(row: 0, coefficient: 3, value: 2.5e9 - 0.25)
        #expect(exact.rlRounding[0] == 0)
        #expect(exact.handedOnSide(row: 0, side: .lower) == 0.75 && exact.handedOnSide(row: 0, side: .upper) == 20.75)

        var full = Self.workspace(Self.row, .full)
        full.substitute(row: 0, coefficient: 3, value: 2.5e9 - 1.0 / 3)
        #expect(full.rlRounding[0] > full.coarseEnd && full.handedOnSide(row: 0, side: .lower) == full.rl[0])
    }

    /// A column whose bound was moved out goes to the end as it was computed, inside its bounds, as
    /// long as that bound stands; the inner of two ends behind one bound counts; and nothing is
    /// noted in mode `.full` (until the repair of 2026-12-24, §13.17 item 100: "in the other
    /// modes"; mode `.boundsOnly` notes the end since then).
    @Test func aColumnIsPutOnTheEndAsItWasComputed() {
        var ws = Self.workspace(Self.row)
        #expect(ws.placed(column: 1, atUpper: false) == 0)
        ws.setBounds(column: 1, lower: 1 - 1e-8, upper: 3 + 1e-8)
        ws.notePlainEnd(1, column: 1, isLower: true)
        ws.notePlainEnd(3, column: 1, isLower: false)
        #expect(ws.placed(column: 1, atUpper: false) == 1 && ws.placed(column: 1, atUpper: true) == 3)
        ws.notePlainEnd(1 - 1e-9, column: 1, isLower: true)
        #expect(ws.placed(column: 1, atUpper: false) == 1, "the inner of the two")
        ws.setBounds(column: 1, lower: 0.5, upper: 0.75)
        #expect(ws.placed(column: 1, atUpper: false) == 0.5 && ws.placed(column: 1, atUpper: true) == 0.75)
        ws.setBounds(column: 1, lower: 1 - 1e-8, upper: 1 - 0.5e-8)
        #expect(ws.placed(column: 1, atUpper: false) == 1 - 0.5e-8, "never outside the bounds")
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): mode
        // `.boundsOnly` notes the end too, since it is the bound that the engine gets there
        // (`handOnPlainEnds()`). Before it the loop ran over `.full` and `.boundsOnly` and asked
        // both for the bound as written:
        // `#expect(other.placed(column: 1, atUpper: false) == 1 - 1e-8, "\(mode)")`.
        for (mode, end) in [(Presolve.Mode.full, 1 - 1e-8), (.boundsOnly, 1.0)] {
            var other = Self.workspace(Self.row, mode)
            other.setBounds(column: 1, lower: 1 - 1e-8, upper: 3)
            other.notePlainEnd(1, column: 1, isLower: true)
            #expect(other.placed(column: 1, atUpper: false) == end, "\(mode)")
        }
    }

    /// A row that is left with one column asks for a value beyond an end of it: by no more than its
    /// rounding, that end is what it asks for. An exact row reaches nothing.
    @Test func aRowReachesTheEndThatItsRoundingExplains() {
        var ws = Self.workspace(Self.row)
        ws.substitute(row: 0, coefficient: 3, value: 2.5e9 - 1.0 / 3)
        let rounding = ws.rlRounding[0] + ws.cancellationRounding(row: 0, side: .lower)
        #expect(rounding > 0)
        // The row asks for a·x ≥ rl: x above an upper end just below that value.
        #expect(ws.roundingReaches(ws.rl[0] - 0.9 * rounding, row: 0, coefficient: 1, above: true))
        #expect(!ws.roundingReaches(ws.rl[0] - 1.1 * rounding, row: 0, coefficient: 1, above: true))
        #expect(ws.roundingReaches(-(ws.rl[0] - 0.9 * rounding), row: 0, coefficient: -1, above: false))
        var exact = Self.workspace(Self.row)
        exact.substitute(row: 0, coefficient: 3, value: 2.5e9 - 0.25)
        #expect(exact.roundingReaches(0.75, row: 0, coefficient: 1, above: true))
        #expect(!exact.roundingReaches(0.75.nextDown, row: 0, coefficient: 1, above: true))
        #expect(!exact.roundingReaches(.infinity, row: 0, coefficient: 1, above: true))
    }

    /// A column that leaves at the end as it was computed, and not at the working bound that rows
    /// may have been judged by, tells its rows how far apart the two are: a side that it moves is
    /// known to that. One model for each of the three rules that put a column on a bound.
    @Test func theRowsOfAColumnKnowHowFarItsBoundWas() {
        let moved = 1e-6
        // `x + y ≤ 10`: x costs, and only the upper side holds it.
        var dominated = Self.workspace(denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [1, -1], xl: [0, 0], xu: [5, 5]))
        dominated.setBounds(column: 0, lower: 1 - moved, upper: 5)
        dominated.notePlainEnd(1, column: 0, isLower: true)
        #expect(dominated.dominatedColumns() == nil)
        #expect(dominated.removedValue[0] == 1 && dominated.ru[0] == 9)
        #expect(dominated.ruRounding[0] >= 0.999 * moved)
        #expect(dominated.handedOnSide(row: 0, side: .upper) >= 9 + 0.999 * moved)

        // The second column is twice the first and dearer, and the first has no upper bound.
        var duplicate = Self.workspace(
            denseLP(rows: [[1, 2], [2, 4]], rl: [-inf, -inf], ru: [10, 10], c: [1, 3], xl: [1, 0], xu: [inf, inf]))
        duplicate.setBounds(column: 1, lower: 1 - moved, upper: inf)
        duplicate.notePlainEnd(1, column: 1, isLower: true)
        #expect(duplicate.duplicateColumns() == nil)
        #expect(duplicate.removedValue[1] == 1 && duplicate.ru == [8, 6])
        #expect(duplicate.ruRounding[0] >= 1.999 * moved && duplicate.ruRounding[1] >= 3.999 * moved)

        // `x + y ≥ 9` over x ≤ 4 and y ≤ 5 forces both, and the other row loses 3·5.
        let little = 0x1p-42
        var forced = Self.workspace(
            denseLP(rows: [[1, 1, 0], [0, 3, 4]], rl: [9, -inf], ru: [inf, 40], c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6]))
        forced.setBounds(column: 1, lower: 0, upper: 5 + little)
        forced.notePlainEnd(5, column: 1, isLower: false)
        forced.forcingRows()
        #expect(forced.removedValue[1] == 5 && forced.ru[1] == 25)
        #expect(forced.ruRounding[1] >= 3 * little)
    }

    /// The columns of a forcing row go to the ends as computed where the row, which leaves with
    /// them, holds there to `coarseEnd`, and all of them to their bounds where it does not.
    @Test func aForcingRowPutsItsColumnsOnTheEndsItHoldsAt() throws {
        let lp = denseLP(rows: [[1, 1000, 1]], rl: [-inf], ru: [2], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10])
        func forced(_ moved: Double) throws -> [Double] {
            var ws = Self.workspace(lp)
            ws.setBounds(column: 0, lower: 1 - moved, upper: 10)
            ws.notePlainEnd(1, column: 0, isLower: true)
            ws.setBounds(column: 1, lower: 0.001 - moved / 1000, upper: 10)
            ws.notePlainEnd(0.001, column: 1, isLower: true)
            return try #require(ws.forcedColumns(row: 0, atUpper: true)).map(\.value)
        }
        #expect(try forced(1e-10) == [1, 0.001, 0])
        #expect(try forced(1e-8) == [1 - 1e-8, 0.001 - 1e-11, 0])
    }
}
