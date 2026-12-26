// Scratch probe of group MPR-03, before step 2: what the rules as they stand answer on the
// models of step 2's tests, compiled with the matrix the overlay will hold. Copied into the
// package for one run and removed.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("MPR-03 scratch probe 2")
struct MPR03Probe2Tests {
    typealias Rules = Presolve.Options.Rules

    static func compiled(
        rows: [[Double]], edits: [(row: Int, column: Int, value: Double?)], rl: [Double], ru: [Double], c: [Double],
        xl: [Double], xu: [Double], integer: [Int32] = [], mode: Presolve.Mode = .full, rules: Rules = []
    ) -> PresolveWorkspace {
        var edited = rows
        for edit in edits { edited[edit.row][edit.column] = edit.value ?? 0 }
        return PresolveWorkspace(
            denseLP(rows: edited, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer), tolerances: .default,
            mode: mode, options: .init(rules: rules))
    }

    @Test func models() {
        var ws = Self.compiled(
            rows: [[3, 0, 1], [1, 1, 1]], edits: [(0, 0, nil), (0, 2, nil), (0, 1, 4)], rl: [-inf, -inf],
            ru: [12, 100], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10], rules: [.singletonRows])
        print("PROBE2 singleton", String(describing: ws.singletonRows()), ws.statistics.fired(.singletonRows), ws.xu, ws.rowActive)

        ws = Self.compiled(
            rows: [[2, 3, 0], [0, 1, 1]], edits: [(0, 1, 4), (0, 2, 6), (1, 1, nil)], rl: [-inf, -inf],
            ru: [7, 20], c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3], integer: [0, 1, 2], mode: .reduceMILP,
            rules: .milp)
        for row in 0..<2 {
            print(
                "PROBE2 functions row", row, ws.removalTolerance(row: row),
                ws.activityVerdictTolerance(row: row, atMinimum: true), ws.activityVerdictTolerance(row: row, atMinimum: false),
                ws.forcingAllowances(row: row, atMinimum: true), ws.forcingAllowances(row: row, atMinimum: false),
                String(describing: ws.forcedColumns(row: row, atUpper: true)?.map { $0.column }),
                String(describing: ws.integerScale(row: row)), String(describing: ws.rowDivisor(row: row, scale: 1)),
                ws.normalizedRow(row: row), ws.activeEntries(row: row))
        }

        ws = Self.compiled(
            rows: [[0.5, 0.25, 0]], edits: [(0, 0, 0.125), (0, 2, 0.0625), (0, 1, nil)], rl: [-inf], ru: [7],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3])
        let plain = Self.compiled(
            rows: [[0.5, 0.25, 0]], edits: [], rl: [-inf], ru: [7], c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3])
        print("PROBE2 removal", ws.removalTolerance(row: 0), plain.removalTolerance(row: 0), ws.removalTolerance(row: 0) == plain.removalTolerance(row: 0) / 4)

        ws = Self.compiled(
            rows: [[1, 2, 0], [0, 3, 4]], edits: [(0, 1, 1), (0, 2, 1)], rl: [15, -inf], ru: [inf, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.forcingRows])
        ws.forcingRows()
        print("PROBE2 forcing", ws.statistics.fired(.forcingRows), ws.columnActive, ws.ru, ws.rowActive, ws.steps)

        ws = Self.compiled(
            rows: [[1, 2, 0], [0, 3, 4]], edits: [(0, 1, 1), (0, 2, 1)], rl: [15, -inf], ru: [inf, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], mode: .boundsOnly, rules: [.forcingRows])
        ws.forcingRowsAsBounds()
        print("PROBE2 forcing as bounds", ws.xl, ws.xu, ws.statistics.fired(.forcingRows))

        ws = Self.compiled(
            rows: [[1, 1, 0], [1, 0, 1]], edits: [(0, 2, 1), (0, 1, nil)], rl: [-inf, -inf], ru: [100, 5],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.redundantRows])
        ws.redundantRows()
        print("PROBE2 redundant", ws.statistics.fired(.redundantRows), ws.rowActive, ws.columnCount, ws.rl, ws.ru)

        ws = Self.compiled(
            rows: [[1, 5, 0], [2, 4, 6]], edits: [(0, 1, 2), (0, 2, 3)], rl: [-inf, -inf], ru: [10, 30],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.duplicateRows])
        print("PROBE2 duplicate pairs", ws.duplicateRowPairs())
        print("PROBE2 duplicate", String(describing: ws.duplicateRows()), ws.statistics.fired(.duplicateRows), ws.rowActive, ws.ru, ws.columnCount)

        ws = Self.compiled(
            rows: [[1, 1, 0], [0, 0, 1]], edits: [(0, 0, 2), (0, 2, 2)], rl: [4, -inf], ru: [4, 6], c: [1, 3, 1],
            xl: [0, -inf, 0], xu: [4, inf, 6], rules: [.freeColumnSingletons])
        ws.freeColumnSingletons()
        print("PROBE2 free", ws.statistics.fired(.freeColumnSingletons), ws.c, ws.c0, ws.columnCount, ws.rowActive)

        ws = Self.compiled(
            rows: [[1, 2, 0], [0, 1, 1]], edits: [(0, 1, 5), (0, 2, 2), (1, 1, nil)], rl: [-inf, -inf],
            ru: [10, 20], c: [1, 1, 1], xl: [0, 0, 0], xu: [100, 100, 100], integer: [0, 1, 2],
            mode: .reduceMILP, rules: [.boundTightening])
        print("PROBE2 tightening", String(describing: ws.boundTightening()), ws.xu, ws.statistics.fired(.boundTightening))

        ws = Self.compiled(
            rows: [[2, 3, 0], [0, 1, 1]], edits: [(0, 1, 4), (0, 2, 6)], rl: [-inf, -inf], ru: [7, 20],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3], integer: [0, 1, 2], mode: .reduceMILP,
            rules: [.integerRows])
        print("PROBE2 integer rows", String(describing: ws.integerRows()), ws.statistics.fired(.integerRows), ws.ru)

        let stored = SparseCSC(rows: 2, cols: 2, colStart: [0, 3, 4], rowIndex: [0, 0, 1, 0], values: [1, 2, 3, 4])
        let twice = PresolveWorkspace(
            CompiledLP(a: stored, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [-inf, -inf], ru: [10, 10]),
            tolerances: .default, mode: .full, options: .init(rules: []))
        print("PROBE2 twice", twice.rowCount, twice.columnCount, twice.lp.aT.rowIndex, twice.lp.aT.values, twice.activity.maxActivity(0))
    }
}
