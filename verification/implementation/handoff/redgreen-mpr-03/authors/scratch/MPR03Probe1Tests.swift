// Scratch probe of group MPR-03, before step 1: what the code as it stands answers on the
// models of step 1's tests, built with the matrix the overlay will hold (no overlay exists
// yet), and what a presolve of the 13 netlib instances costs. Copied into the package for
// one run and removed.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("MPR-03 scratch probe 1")
struct MPR03Probe1Tests {
    typealias Rules = Presolve.Options.Rules

    static func workspace(_ lp: CompiledLP, mode: Presolve.Mode = .full, rules: Rules = []) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    @Test func models() {
        // A', the edited matrix of model A: column 1 is (row 0: 7, row 2: 9).
        func modelA(_ lower1: Double, _ upper1: Double, row0: Double = 7) -> CompiledLP {
            denseLP(
                rows: [[1, row0, 0], [0, 0, 4], [5, 9, 6]], rl: [-inf, -inf, -inf], ru: [10, 20, 30],
                c: [1, 1, 0], xl: [0, lower1, 0], xu: [4, upper1, 6])
        }
        var ws = Self.workspace(modelA(0, 5))
        print("PROBE activity max", (0..<3).map { ws.activity.maxActivity($0) }, "min", (0..<3).map { ws.activity.minActivity($0) })
        print("PROBE counts", ws.rowCount, ws.columnCount)
        ws.setBounds(column: 1, lower: 1, upper: 2)
        print("PROBE activity after setBounds max", (0..<3).map { ws.activity.maxActivity($0) }, "min", (0..<3).map { ws.activity.minActivity($0) })
        ws.deactivate(column: 1)
        print("PROBE activity after deactivate max", (0..<3).map { ws.activity.maxActivity($0) }, "min", (0..<3).map { ws.activity.minActivity($0) })

        ws = Self.workspace(modelA(2, 2), rules: [.fixedColumns])
        let fixedReason = ws.fixedColumns()
        print("PROBE fixed", String(describing: fixedReason), ws.ru, ws.rowCount, ws.c0, ws.columnActive)

        ws = Self.workspace(modelA(1, 5), rules: [.dominatedColumns])
        let dominatedReason = ws.dominatedColumns()
        print("PROBE dominated", String(describing: dominatedReason), ws.ru, ws.columnActive, ws.removedValue)

        ws = Self.workspace(modelA(0, 5), mode: .boundsOnly, rules: [.boundTightening])
        print("PROBE implied", ws.impliedBounds(column: 1, row: 0), ws.impliedBounds(column: 1, row: 1), ws.impliedBounds(column: 1, row: 2))
        print("PROBE implied exact", ws.impliedBounds(column: 1, row: 0).upper == 10.0 / 7.0, ws.impliedBounds(column: 1, row: 2).upper == 30.0 / 9.0)
        let t1 = ws.tighten(row: 1, column: 1)
        let t2 = ws.tighten(row: 2, column: 1)
        let xuAfter2 = ws.xu[1]
        let t0 = ws.tighten(row: 0, column: 1)
        print("PROBE tighten", t1, t2, xuAfter2 == 30.0 / 9.0, t0, ws.xu[1] == 10.0 / 7.0, ws.xu[1])

        ws = Self.workspace(modelA(0, 5, row0: -7))
        print("PROBE locks", ws.upLocks(column: 1), ws.downLocks(column: 1))
        ws = Self.workspace(denseLP(
            rows: [[1, 2, 0], [0, 3, 4], [5, 0, 6]], rl: [-inf, -inf, -inf], ru: [10, 20, 30],
            c: [1, 1, 0], xl: [0, 0, 0], xu: [4, 5, 6]))
        print("PROBE locks before", ws.upLocks(column: 1), ws.downLocks(column: 1))

        // B: implied free.
        for coefficient in [1.0, 0.5] {
            let b = Self.workspace(denseLP(rows: [[1, coefficient]], rl: [4], ru: [4], c: [0, 0], xl: [0, 0], xu: [4, 4]))
            print("PROBE impliedFree", coefficient, b.isImpliedFree(column: 1, row: 0))
        }
        let noEntry = Self.workspace(denseLP(rows: [[1, 0]], rl: [4], ru: [4], c: [0, 0], xl: [0, 0], xu: [4, 4]))
        print("PROBE impliedFree no entry", noEntry.isImpliedFree(column: 1, row: 0))

        // C': a forcing row whose column 1 has the entry 6 in the other row.
        ws = Self.workspace(
            denseLP(rows: [[1, 1, 0], [0, 6, 4]], rl: [9, -inf], ru: [inf, 40], c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6]),
            rules: [.forcingRows])
        ws.forcingRows()
        print("PROBE forcing", ws.rowActive, ws.columnActive, ws.ru, ws.rl, ws.statistics.fired(.forcingRows))

        // D': duplicate columns, column 1 = 2 × column 0.
        for costs in [[1.0, 2.0], [1.0, 3.0]] {
            ws = Self.workspace(
                denseLP(rows: [[1, 2], [2, 4]], rl: [-inf, -inf], ru: [10, 10], c: costs, xl: [1, 1], xu: [inf, inf]),
                rules: [.duplicateColumns])
            let reason = ws.duplicateColumns()
            print("PROBE duplicate", costs, String(describing: reason), ws.statistics.fired(.duplicateColumns), ws.columnActive, ws.ru, ws.rowCount, ws.xl, ws.xu)
            print("PROBE normalized", ws.normalizedColumn(column: 1), ws.activeEntries(column: 1))
        }

        // Slack: column 2 with the one entry −8 in row 1.
        ws = Self.workspace(
            denseLP(rows: [[1, 2, 0], [0, 3, -8], [5, 0, 0]], rl: [-inf, -inf, -inf], ru: [10, 20, 30], c: [1, 1, 0], xl: [0, 0, 0], xu: [4, 5, 6]),
            rules: [.slackColumns])
        print("PROBE slackEntry", String(describing: ws.slackEntry(column: 2)))
        let slackReason = ws.slackColumns()
        print("PROBE slack", String(describing: slackReason), ws.ru, ws.rl, ws.columnActive, ws.rowCount, ws.statistics.fired(.slackColumns))

        // Free singleton: column 1 free, in the equation row 0 with the entry 3; a stored zero in row 1.
        let stored = SparseCSC(rows: 2, cols: 2, colStart: [0, 1, 3], rowIndex: [0, 0, 1], values: [1, 3, 0])
        ws = Self.workspace(
            CompiledLP(a: stored, c: [1, 1], xl: [0, -inf], xu: [4, inf], rl: [4, -inf], ru: [4, 10]),
            rules: [.freeColumnSingletons])
        print("PROBE freeEntry", String(describing: ws.freeSingletonEntry(column: 1)), ws.rowCount)
        ws.freeColumnSingletons()
        print("PROBE free", ws.columnActive, ws.rowActive, ws.c, ws.c0, ws.rowCount, ws.statistics.fired(.freeColumnSingletons), ws.c[0] == 1 - (1.0 / 3.0) * 1)

        // Probing order: three binary columns, column 1 with three entries.
        ws = Self.workspace(
            denseLP(rows: [[1, 2, 0], [0, 3, 4], [5, 9, 6]], rl: [-inf, -inf, -inf], ru: [10, 20, 30], c: [1, 1, 0], xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2]),
            mode: .reduceMILP, rules: .milp)
        print("PROBE probingOrder", ws.probingOrder())
    }

    /// What a presolve of the 13 netlib instances costs in this build: the least of several
    /// repetitions, per mode.
    @Test func netlibPresolveTime() throws {
        let lps = try NetlibFixtures.names.map { try NetlibFixtures.load($0) }
        for mode in [Presolve.Mode.full, .boundsOnly] {
            var least = Double.infinity
            var removed = 0
            for _ in 0..<15 {
                let start = Date()
                removed = 0
                for lp in lps {
                    let pre = Presolve.run(lp, mode: mode)
                    removed += pre.removedRows + pre.removedColumns
                }
                least = Swift.min(least, Date().timeIntervalSince(start))
            }
            print("PROBE netlib presolve, mode \(mode): least of 15 repetitions \(least) s, \(removed) rows and columns removed")
        }
    }
}
