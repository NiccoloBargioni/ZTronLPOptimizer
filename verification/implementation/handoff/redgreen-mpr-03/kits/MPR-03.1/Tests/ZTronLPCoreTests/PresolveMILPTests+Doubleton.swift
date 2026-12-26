// Group MPR-03 (specification v0.2 §7.8): doubleton equations. First the column overlay of
// the presolve workspace and the row view over it (steps 1 and 2), then the rule (3 to 5),
// its primal postsolve (6) and the generator's plant (7).
//
// This file continues `PresolveMILPTests.swift` (3,180 lines), the file the rows of the
// specification name, as an extension of the same suite.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

// MARK: - MPR-03.1: the column overlay

extension PresolveMILPTests {
    /// Three rows over three columns, every row a `≤` row:
    ///
    ///     x0 + 2·x1        ≤ 10
    ///          3·x1 + 4·x2 ≤ 20
    ///     5·x0        + 6·x2 ≤ 30        x0 in [0, 4], x1 in [lower1, upper1], x2 in [0, 6]
    ///
    /// with the costs (1, 1, 0).
    static func overlayModel(lower1: Double = 0, upper1: Double = 5, integer: Bool = false) -> CompiledLP {
        denseLP(
            rows: [[1, 2, 0], [0, 3, 4], [5, 0, 6]], rl: [-inf, -inf, -inf], ru: [10, 20, 30],
            c: [1, 1, 0], xl: [0, lower1, 0], xu: [integer ? 1 : 4, upper1, integer ? 1 : 6],
            integer: integer ? [0, 1, 2] : [])
    }

    /// A workspace over `lp` that has done nothing yet.
    static func overlayWorkspace(_ lp: CompiledLP, mode: Presolve.Mode = .full, rules: Rules = []) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    /// The three kinds of edit, on column 1 of `overlayModel`: a changed value (row 0: 2
    /// becomes `row0`), a dropped entry (row 1) and a new entry (row 2: 9). Column 1 is then
    /// (row 0: `row0`, row 2: 9).
    static func editColumnOne(_ ws: inout PresolveWorkspace, row0: Double = 7) {
        ws.setEntry(row: 0, column: 1, to: row0)
        ws.setEntry(row: 1, column: 1, to: nil)
        ws.setEntry(row: 2, column: 1, to: 9)
    }

    /// The entries of a column view as a list of [row, value].
    static func list(_ entries: PresolveWorkspace.ColumnEntries) -> [[Double]] {
        entries.map { [Double($0.row), $0.value] }
    }

    /// The row of the specification: with each column's own entries in the overlay the
    /// reduced problem of the 13 netlib instances is identical. Here: the steps, the removed
    /// values, the activity and the assembled presolve, bit for bit, in the three modes.
    /// By its nature a confirmation against a stub that ignores the overlay.
    @Test func anIdentityOverlayChangesNothing() throws {
        var removed = 0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
                var plain = Self.overlayWorkspace(lp, mode: mode, rules: mode == .full ? .all : .milp)
                var overlaid = plain
                for j in 0..<lp.n { overlaid.overlay(column: j) }
                #expect(overlaid.columnOverlay.count == lp.n, "\(name)")
                #expect(plain.columnOverlay.isEmpty, "\(name)")
                let plainHalt = plain.runPasses(stop: { false })
                let overlaidHalt = overlaid.runPasses(stop: { false })
                #expect(String(describing: plainHalt) == String(describing: overlaidHalt), "\(name), \(mode)")
                #expect("\(plain.steps)" == "\(overlaid.steps)", "\(name), \(mode): the steps")
                #expect(Self.bits(plain.removedValue) == Self.bits(overlaid.removedValue), "\(name), \(mode)")
                #expect(plain.activity == overlaid.activity, "\(name), \(mode): the activity")
                #expect(plain.rowCount == overlaid.rowCount && plain.columnCount == overlaid.columnCount, "\(name), \(mode)")
                let a = plain.assemble()
                let b = overlaid.assemble()
                #expect(Self.sameBits(a, b), "\(name), \(mode): the reduced problem")
                #expect(a.reduced.aT == b.reduced.aT, "\(name), \(mode): the transpose")
                if mode == .full { removed += a.removedRows + a.removedColumns }
            }
        }
        print("MPR-03.1 anIdentityOverlayChangesNothing: 13 netlib instances, 3 modes, \(removed) rows and columns removed in mode .full")
        #expect(removed > 0)
    }

    /// The column view reads the overlay: a changed value, a dropped entry, a new entry in
    /// its place by row; a column nobody edited is not in the overlay and reads as compiled.
    @Test func theColumnViewReadsTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel())
        #expect(Self.list(ws.entries(ofColumn: 1)) == [[0, 2], [1, 3]])
        Self.editColumnOne(&ws)
        #expect(Self.list(ws.entries(ofColumn: 1)) == [[0, 7], [2, 9]])
        #expect(ws.entries(ofColumn: 1).count == 2)
        #expect(Self.list(ws.entries(ofColumn: 0)) == [[0, 1], [2, 5]])
        #expect(Self.list(ws.entries(ofColumn: 2)) == [[1, 4], [2, 6]])
        #expect(ws.columnOverlay.keys.sorted() == [1])
        // A new entry between two rows stands between them.
        ws.setEntry(row: 1, column: 0, to: 8)
        #expect(Self.list(ws.entries(ofColumn: 0)) == [[0, 1], [1, 8], [2, 5]])
        // A stored zero is an entry.
        ws.setEntry(row: 1, column: 0, to: 0)
        #expect(Self.list(ws.entries(ofColumn: 0)) == [[0, 1], [1, 0], [2, 5]])
        #expect(ws.rowCount == [2, 2, 3] && ws.columnCount == [3, 2, 2])
    }

    /// What changes nothing leaves the column out of the overlay: an entry set to the bits
    /// it has, an entry dropped that is not there; and `overlay(column:)` twice is once.
    @Test func anEditThatChangesNothingIsNothing() {
        var ws = Self.overlayWorkspace(Self.overlayModel())
        let before = ws
        ws.setEntry(row: 0, column: 1, to: 2)
        ws.setEntry(row: 2, column: 1, to: nil)
        #expect(ws.columnOverlay.isEmpty)
        #expect(ws.activity == before.activity && ws.rowCount == before.rowCount && ws.columnCount == before.columnCount)
        ws.overlay(column: 1)
        ws.overlay(column: 1)
        #expect(ws.columnOverlay.keys.sorted() == [1])
        #expect(Self.list(ws.entries(ofColumn: 1)) == [[0, 2], [1, 3]])
        #expect(Self.sameBits(ws.assemble(), before.assemble()))
    }

    /// `assemble()` writes an overlaid column from the overlay, in every mode.
    @Test func assembleWritesAnOverlaidColumnFromTheOverlay() {
        for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
            var ws = Self.overlayWorkspace(Self.overlayModel(), mode: mode)
            Self.editColumnOne(&ws)
            let reduced = ws.assemble().reduced
            #expect(reduced.a.colStart == [0, 2, 4, 6], "\(mode)")
            #expect(reduced.a.rowIndex == [0, 2, 0, 2, 1, 2], "\(mode)")
            #expect(reduced.a.values == [1, 5, 7, 9, 4, 6], "\(mode)")
            #expect(reduced.aT == reduced.a.transposed(), "\(mode): the transpose is the matrix's")
        }
    }

    /// The overlay is told to the activity and to the counts when it is edited, and the
    /// column then moves through its overlaid entries (`setBounds`, `deactivate`).
    @Test func anOverlayEditTellsTheActivityAndTheCounts() {
        var ws = Self.overlayWorkspace(Self.overlayModel())
        Self.editColumnOne(&ws)
        #expect((0..<3).map { ws.activity.maxActivity($0) } == [39, 24, 101])
        #expect((0..<3).map { ws.activity.minActivity($0) } == [0, 0, 0])
        #expect(ws.rowCount == [2, 1, 3])
        #expect(ws.columnCount == [2, 2, 2])
        ws.setBounds(column: 1, lower: 1, upper: 2)
        #expect((0..<3).map { ws.activity.maxActivity($0) } == [18, 24, 74])
        #expect((0..<3).map { ws.activity.minActivity($0) } == [7, 0, 9])
        ws.deactivate(column: 1)
        #expect((0..<3).map { ws.activity.maxActivity($0) } == [4, 24, 56])
        #expect((0..<3).map { ws.activity.minActivity($0) } == [0, 0, 0])
        // The activity is the one a workspace computes from the assembled matrix.
        var edited = Self.overlayWorkspace(Self.overlayModel())
        Self.editColumnOne(&edited)
        let fresh = RowActivity(lp: edited.assemble().reduced, lower: edited.xl, upper: edited.xu)
        #expect(edited.activity.minFinite == fresh.minFinite && edited.activity.maxFinite == fresh.maxFinite)
        #expect(edited.activity.minInfinite == fresh.minInfinite && edited.activity.maxInfinite == fresh.maxInfinite)
    }

    /// An entry of a column with an infinite bound is counted, not summed: an edit moves
    /// the count with the entry.
    @Test func anOverlayEditMovesACountedContribution() {
        let lp = denseLP(rows: [[1, 2], [3, 0]], rl: [-inf, -inf], ru: [10, 10], c: [0, 0], xl: [0, 0], xu: [4, inf])
        var ws = Self.overlayWorkspace(lp)
        #expect(ws.activity.maxInfinite == [1, 0])
        ws.setEntry(row: 0, column: 1, to: nil)
        ws.setEntry(row: 1, column: 1, to: -5)
        #expect(ws.activity.maxInfinite == [0, 0])
        #expect(ws.activity.minInfinite == [0, 1])
        #expect(ws.activity.maxActivity(0) == 4 && ws.activity.maxActivity(1) == 12)
        ws.setBounds(column: 1, lower: 0, upper: 2)
        #expect(ws.activity.minInfinite == [0, 0])
        #expect(ws.activity.minActivity(1) == -10)
    }

    /// Rule 1 substitutes a fixed column through its overlaid entries.
    @Test func aFixedColumnIsSubstitutedThroughTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel(lower1: 2, upper1: 2), rules: [.fixedColumns])
        Self.editColumnOne(&ws)
        #expect(ws.fixedColumns() == nil)
        #expect(ws.ru == [-4, 20, 12])
        #expect(ws.rowCount == [1, 1, 2])
        #expect(ws.c0 == 2)
        #expect(ws.columnActive == [true, false, true])
    }

    /// The lookups of a coefficient in a column (`impliedBounds(column:row:)`,
    /// `tighten(row:column:)`, `isImpliedFree(column:row:)`) find the overlaid one.
    @Test func theCoefficientLookupsReadTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel(), mode: .boundsOnly, rules: [.boundTightening])
        Self.editColumnOne(&ws)
        #expect(ws.impliedBounds(column: 1, row: 0).upper == 10.0 / 7.0)
        #expect(ws.impliedBounds(column: 1, row: 1).upper == nil)
        #expect(ws.impliedBounds(column: 1, row: 2).upper == 30.0 / 9.0)
        #expect(ws.tighten(row: 1, column: 1) == 0)
        #expect(ws.tighten(row: 2, column: 1) == 1)
        #expect(ws.xu[1] == 30.0 / 9.0)
        #expect(ws.tighten(row: 0, column: 1) == 1)
        #expect(ws.xu[1] == 10.0 / 7.0)

        // x0 + a·x1 = 4 over [0, 4]²: x1 is implied free for a = 1, not for a = 1/2 (the
        // row then lets it reach 8), and a column without an entry is not.
        let equation = denseLP(rows: [[1, 1]], rl: [4], ru: [4], c: [0, 0], xl: [0, 0], xu: [4, 4])
        var free = Self.overlayWorkspace(equation)
        #expect(free.isImpliedFree(column: 1, row: 0))
        free.setEntry(row: 0, column: 1, to: 0.5)
        #expect(!free.isImpliedFree(column: 1, row: 0))
        free.setEntry(row: 0, column: 1, to: 1)
        #expect(free.isImpliedFree(column: 1, row: 0))
        free.setEntry(row: 0, column: 1, to: nil)
        #expect(!free.isImpliedFree(column: 1, row: 0))
    }

    /// P4 counts its locks on the overlaid entries and substitutes the column through them.
    @Test func dominatedColumnsReadTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel())
        #expect(ws.upLocks(column: 1) == 2 && ws.downLocks(column: 1) == 0)
        Self.editColumnOne(&ws, row0: -7)
        #expect(ws.upLocks(column: 1) == 1)
        #expect(ws.downLocks(column: 1) == 1)

        var removing = Self.overlayWorkspace(Self.overlayModel(lower1: 1), rules: [.dominatedColumns])
        Self.editColumnOne(&removing)
        #expect(removing.dominatedColumns() == nil)
        #expect(removing.columnActive == [false, false, false])
        #expect(removing.removedValue == [0, 1, 0])
        #expect(removing.ru == [3, 20, 21])
    }

    /// P3 substitutes the columns a forcing row fixes through their overlaid entries:
    /// `x0 + x1 ≥ 9` over x0 ≤ 4, x1 ≤ 5 fixes both, and the other row loses 6·5, not 3·5.
    @Test func forcingRowsSubstituteThroughTheOverlay() {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 3, 4]], rl: [9, -inf], ru: [inf, 40], c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6])
        var ws = Self.overlayWorkspace(lp, rules: [.forcingRows])
        ws.setEntry(row: 1, column: 1, to: 6)
        ws.forcingRows()
        #expect(ws.statistics.fired(.forcingRows) == 1)
        #expect(ws.columnActive == [false, false, true])
        #expect(ws.ru[1] == 10)
    }

    /// P8 reads its columns through the overlay: column 1 becomes twice column 0 by an edit,
    /// and is then merged (costs in the ratio) or fixed at its bound (a dearer column), with
    /// its overlaid entries leaving the rows' counts or going into their bounds.
    @Test func duplicateColumnsReadTheOverlay() {
        for costs in [[1.0, 2.0], [1.0, 3.0]] {
            let lp = denseLP(rows: [[1, 2], [2, 5]], rl: [-inf, -inf], ru: [10, 10], c: costs, xl: [1, 1], xu: [inf, inf])
            var ws = Self.overlayWorkspace(lp, rules: [.duplicateColumns])
            #expect(ws.duplicateColumnPairs().isEmpty)
            ws.setEntry(row: 1, column: 1, to: 4)
            #expect(ws.normalizedColumn(column: 1).values == [1, 2])
            #expect(ws.activeEntries(column: 1).map { $0.value } == [2, 4])
            #expect(ws.duplicateColumns() == nil)
            #expect(ws.statistics.fired(.duplicateColumns) == 1, "costs \(costs)")
            #expect(ws.columnActive == [true, false], "costs \(costs)")
            #expect(ws.rowCount == [1, 1], "costs \(costs)")
            // The merge moves nothing into a row; the fixing at 1 moves 2 and the overlaid 4.
            #expect(ws.ru == (costs[1] == 2 ? [10, 10] : [8, 6]), "costs \(costs)")
        }
    }

    /// P5 finds a slack by its overlaid entries and widens its row by the overlaid one.
    @Test func slackColumnsReadTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel(), rules: [.slackColumns])
        #expect(ws.slackEntry(column: 2) == nil)
        ws.setEntry(row: 2, column: 2, to: nil)
        #expect(ws.slackEntry(column: 2)?.row == 1)
        #expect(ws.slackEntry(column: 2)?.coefficient == 4)
        ws.setEntry(row: 1, column: 2, to: -8)
        #expect(ws.slackEntry(column: 2)?.coefficient == -8)
        #expect(ws.slackColumns() == nil)
        #expect(ws.statistics.fired(.slackColumns) == 1)
        #expect(ws.columnActive == [true, true, false])
        #expect(ws.ru == [10, 68, 30])
        #expect(ws.rowCount == [2, 1, 1])
    }

    /// P6 finds a free column singleton by its overlaid entries, takes the overlaid
    /// coefficient, and takes a stored zero of the overlay out of its row's count.
    @Test func freeColumnSingletonsReadTheOverlay() {
        let lp = denseLP(rows: [[1, 1], [0, 2]], rl: [4, -inf], ru: [4, 10], c: [1, 1], xl: [0, -inf], xu: [4, inf])
        var ws = Self.overlayWorkspace(lp, rules: [.freeColumnSingletons])
        #expect(ws.freeSingletonEntry(column: 1) == nil)
        ws.setEntry(row: 1, column: 1, to: 0)
        ws.setEntry(row: 0, column: 1, to: 3)
        #expect(ws.freeSingletonEntry(column: 1)?.row == 0)
        #expect(ws.freeSingletonEntry(column: 1)?.coefficient == 3)
        ws.freeColumnSingletons()
        #expect(ws.statistics.fired(.freeColumnSingletons) == 1)
        #expect(ws.columnActive == [true, false])
        #expect(ws.rowActive == [false, true])
        #expect(ws.c[0] == 1 - (1.0 / 3.0) * 1)
        #expect(ws.rowCount[1] == 0)
    }

    /// Probing orders its columns by their overlaid length.
    @Test func theProbingOrderReadsTheOverlay() {
        var ws = Self.overlayWorkspace(Self.overlayModel(upper1: 1, integer: true), mode: .reduceMILP, rules: .milp)
        #expect(ws.probingOrder() == [0, 1, 2])
        ws.setEntry(row: 2, column: 1, to: 9)
        #expect(ws.probingOrder() == [1, 0, 2])
    }

    /// The same edits made in another order of the columns give the same workspace and the
    /// same reduced problem: the overlay is read by column, never walked.
    @Test func theOrderOfEditsAcrossColumnsReachesNoResult() {
        var forward = Self.overlayWorkspace(Self.overlayModel())
        var backward = forward
        let edits: [(row: Int, column: Int, value: Double?)] = [(1, 0, 8), (0, 1, 7), (2, 1, 9), (1, 1, nil), (0, 2, 3), (2, 2, nil)]
        for edit in edits { forward.setEntry(row: edit.row, column: edit.column, to: edit.value) }
        for edit in edits.reversed() { backward.setEntry(row: edit.row, column: edit.column, to: edit.value) }
        let expected: [[[Double]]] = [[[0, 1], [1, 8], [2, 5]], [[0, 7], [2, 9]], [[0, 3], [1, 4]]]
        for j in 0..<3 {
            #expect(Self.list(forward.entries(ofColumn: j)) == expected[j], "column \(j)")
            #expect(Self.list(backward.entries(ofColumn: j)) == expected[j], "column \(j), the edits reversed")
        }
        #expect(forward.activity == backward.activity)
        #expect(forward.rowCount == backward.rowCount && forward.columnCount == backward.columnCount)
        #expect(Self.sameBits(forward.assemble(), backward.assemble()))
    }
}
