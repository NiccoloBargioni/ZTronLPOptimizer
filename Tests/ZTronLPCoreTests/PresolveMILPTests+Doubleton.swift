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

// MARK: - MPR-03.2: the row view

extension PresolveMILPTests {
    /// The entries of a row view as a list of [column, value].
    static func list(_ entries: PresolveWorkspace.RowEntries) -> [[Double]] {
        entries.map { [Double($0.column), $0.value] }
    }

    /// One edit of the overlay.
    typealias OverlayEdit = (row: Int, column: Int, value: Double?)

    /// One working matrix reached in two ways: `rows` compiled and then edited through
    /// `setEntry` (`overlaid`), and the edited rows compiled as they are (`compiled`);
    /// `before` is the workspace without the edits. Everything else is the same.
    static func overlaidAndCompiled(
        rows: [[Double]], edits: [OverlayEdit], rl: [Double], ru: [Double], c: [Double], xl: [Double],
        xu: [Double], integer: [Int32] = [], mode: Presolve.Mode = .full, rules: Rules = []
    ) -> (overlaid: PresolveWorkspace, compiled: PresolveWorkspace, before: PresolveWorkspace) {
        var edited = rows
        for edit in edits { edited[edit.row][edit.column] = edit.value ?? 0 }
        let before = overlayWorkspace(
            denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer), mode: mode, rules: rules)
        var overlaid = before
        for edit in edits { overlaid.setEntry(row: edit.row, column: edit.column, to: edit.value) }
        let compiled = overlayWorkspace(
            denseLP(rows: edited, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer), mode: mode, rules: rules)
        return (overlaid, compiled, before)
    }

    /// What a rule leaves behind in a workspace, as text: bounds, row bounds, costs, what is
    /// still in the problem, the counts, the removed values and the statistics.
    static func state(_ ws: PresolveWorkspace) -> String {
        "xl \(ws.xl) xu \(ws.xu) rl \(ws.rl) ru \(ws.ru) c \(ws.c) c0 \(ws.c0) rows \(ws.rowActive) "
            + "columns \(ws.columnActive) counts \(ws.rowCount) \(ws.columnCount) removed \(ws.removedValue) "
            + "statistics \(ws.statistics)"
    }

    /// The row view reads the overlay: a changed value at its place, a dropped entry gone,
    /// fill after the compiled row's entries in ascending columns; a dropped entry that
    /// comes back returns at its place and is not fill; fill that is dropped leaves the
    /// list; a row nobody edited is not looked up.
    @Test func theRowViewReadsTheOverlay() {
        // One row over five columns: 3·x1 + 4·x3 ≤ 20, and a second row that stays as it is.
        let lp = denseLP(
            rows: [[0, 3, 0, 4, 0], [1, 1, 1, 1, 1]], rl: [-inf, -inf], ru: [20, 30], c: [1, 1, 1, 1, 1],
            xl: [0, 0, 0, 0, 0], xu: [4, 4, 4, 4, 4])
        var ws = Self.overlayWorkspace(lp)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 3], [3, 4]])
        ws.setEntry(row: 0, column: 3, to: 7)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 3], [3, 7]])
        #expect(ws.rowFill.isEmpty)
        ws.setEntry(row: 0, column: 4, to: 9)
        ws.setEntry(row: 0, column: 0, to: 8)
        ws.setEntry(row: 0, column: 2, to: 6)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 3], [3, 7], [0, 8], [2, 6], [4, 9]])
        #expect(ws.rowFill[0] == [0, 2, 4])
        #expect(ws.entries(ofRow: 0).count == 5)
        ws.setEntry(row: 0, column: 1, to: nil)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[3, 7], [0, 8], [2, 6], [4, 9]])
        ws.setEntry(row: 0, column: 1, to: 5)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 5], [3, 7], [0, 8], [2, 6], [4, 9]])
        #expect(ws.rowFill[0] == [0, 2, 4])
        ws.setEntry(row: 0, column: 2, to: nil)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 5], [3, 7], [0, 8], [4, 9]])
        #expect(ws.rowFill[0] == [0, 4])
        ws.setEntry(row: 0, column: 0, to: nil)
        ws.setEntry(row: 0, column: 4, to: nil)
        #expect(ws.rowFill.isEmpty)
        #expect(Self.list(ws.entries(ofRow: 0)) == [[1, 5], [3, 7]])
        // The other row was never edited: it reads as compiled and is not in the set.
        #expect(Self.list(ws.entries(ofRow: 1)) == [[0, 1], [1, 1], [2, 1], [3, 1], [4, 1]])
        #expect(ws.editedRows == [0])
        // A column put into the overlay unchanged edits no row.
        var identity = Self.overlayWorkspace(lp)
        identity.overlay(column: 1)
        #expect(identity.editedRows.isEmpty && identity.rowFill.isEmpty)
        #expect(Self.list(identity.entries(ofRow: 0)) == [[1, 3], [3, 4]])
    }

    /// A matrix that stores a row twice in one column (`SparseCSC.init` does not refuse it):
    /// both entries stay two entries in both views, the first is the one an edit means, and
    /// when it is dropped the other is what the row has there.
    @Test func aRowStoredTwiceInAColumnStaysTwoEntriesInBothViews() {
        let stored = SparseCSC(rows: 2, cols: 2, colStart: [0, 3, 4], rowIndex: [0, 0, 1, 0], values: [1, 2, 3, 4])
        var ws = Self.overlayWorkspace(
            CompiledLP(a: stored, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [-inf, -inf], ru: [10, 10]))
        #expect(Self.list(ws.entries(ofRow: 0)) == [[0, 1], [0, 2], [1, 4]])
        ws.setEntry(row: 0, column: 0, to: 7)
        #expect(Self.list(ws.entries(ofColumn: 0)) == [[0, 7], [0, 2], [1, 3]])
        #expect(Self.list(ws.entries(ofRow: 0)) == [[0, 7], [0, 2], [1, 4]])
        #expect(ws.activity.maxActivity(0) == 13)
        ws.setEntry(row: 0, column: 0, to: nil)
        #expect(Self.list(ws.entries(ofColumn: 0)) == [[0, 2], [1, 3]])
        #expect(Self.list(ws.entries(ofRow: 0)) == [[0, 2], [1, 4]])
        #expect(ws.rowCount == [2, 1] && ws.columnCount == [2, 1])
        #expect(ws.activity.maxActivity(0) == 6)
    }

    /// The row of the specification: after 50 random overlay edits (changed, dropped and
    /// new entries, stored zeros among them) both views describe the same matrix, entry for
    /// entry. Here after every one of the 50, on 20 matrices, against the test's own table
    /// of what the matrix holds; and the caches with them: `rowCount`, `columnCount`, and
    /// at the end the activity against one computed from the assembled matrix.
    @Test func rowAndColumnViewsAgree() {
        var kinds = (changed: 0, dropped: 0, new: 0, nothing: 0)
        for seed in 0..<20 {
            var rng = SeededGenerator(seed: UInt64(seed) &+ 0x5EED_0302)
            let m = 6
            let n = 7
            func nonzero(_ rng: inout SeededGenerator) -> Double {
                Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            }
            let rows: [[Double]] = (0..<m).map { _ in
                (0..<n).map { _ in Int.random(in: 0..<5, using: &rng) < 2 ? nonzero(&rng) : 0 }
            }
            let lower: [Double] = (0..<n).map { _ in
                Int.random(in: 0..<6, using: &rng) == 0 ? -inf : Double(Int.random(in: -3...0, using: &rng))
            }
            let upper: [Double] = (0..<n).map { _ in
                Int.random(in: 0..<6, using: &rng) == 0 ? inf : Double(Int.random(in: 1...4, using: &rng))
            }
            let lp = denseLP(
                rows: rows, rl: [Double](repeating: -inf, count: m), ru: [Double](repeating: 50, count: m),
                c: [Double](repeating: 1, count: n), xl: lower, xu: upper)
            var ws = Self.overlayWorkspace(lp)
            // The test's own table: the value of each entry the matrix holds.
            var table: [[Double?]] = rows.map { row in row.map { $0 == 0 ? nil : $0 } }
            var columnViewWrong = 0
            var rowViewWrong = 0
            var countsWrong = 0
            for edit in 0..<50 {
                let i = Int.random(in: 0..<m, using: &rng)
                let j = Int.random(in: 0..<n, using: &rng)
                let value: Double?
                if let old = table[i][j] {
                    switch Int.random(in: 0..<6, using: &rng) {
                    case 0, 1:
                        value = nil
                        kinds.dropped += 1
                    case 2:
                        value = old
                        kinds.nothing += 1
                    case 3:
                        value = old == 0 ? nonzero(&rng) : 0
                        kinds.changed += 1
                    default:
                        value = old + 1 == 0 ? 2 : old + 1
                        kinds.changed += 1
                    }
                } else if Int.random(in: 0..<8, using: &rng) == 0 {
                    value = nil
                    kinds.nothing += 1
                } else {
                    value = nonzero(&rng)
                    kinds.new += 1
                }
                ws.setEntry(row: i, column: j, to: value)
                table[i][j] = value
                if edit == 20 { ws.setBounds(column: 2, lower: -1, upper: 2) }

                var expected: [[Double]] = []
                for row in 0..<m {
                    for column in 0..<n {
                        if let held = table[row][column] { expected.append([Double(row), Double(column), held]) }
                    }
                }
                var byColumn: [[Double]] = []
                for column in 0..<n {
                    for entry in ws.entries(ofColumn: column) {
                        byColumn.append([Double(entry.row), Double(column), entry.value])
                    }
                }
                var byRow: [[Double]] = []
                for row in 0..<m {
                    for entry in ws.entries(ofRow: row) { byRow.append([Double(row), Double(entry.column), entry.value]) }
                }
                let inOrder: ([Double], [Double]) -> Bool = { $0[0] != $1[0] ? $0[0] < $1[0] : $0[1] < $1[1] }
                if byColumn.sorted(by: inOrder) != expected { columnViewWrong += 1 }
                if byRow.sorted(by: inOrder) != expected { rowViewWrong += 1 }
                let rowCount = table.map { row in row.filter { $0 != nil }.count }
                let columnCount = (0..<n).map { column in (0..<m).filter { table[$0][column] != nil }.count }
                if ws.rowCount != rowCount || ws.columnCount != columnCount { countsWrong += 1 }
            }
            #expect(columnViewWrong == 0, "seed \(seed): the column view, wrong after \(columnViewWrong) of 50 edits")
            #expect(rowViewWrong == 0, "seed \(seed): the row view, wrong after \(rowViewWrong) of 50 edits")
            #expect(countsWrong == 0, "seed \(seed): the counts, wrong after \(countsWrong) of 50 edits")
            let fresh = RowActivity(lp: ws.assemble().reduced, lower: ws.xl, upper: ws.xu)
            #expect(ws.activity.minFinite == fresh.minFinite && ws.activity.maxFinite == fresh.maxFinite, "seed \(seed)")
            #expect(ws.activity.minInfinite == fresh.minInfinite && ws.activity.maxInfinite == fresh.maxInfinite, "seed \(seed)")
        }
        print("MPR-03.2 rowAndColumnViewsAgree: 20 matrices, 1,000 edits: \(kinds.changed) changed, \(kinds.dropped) dropped, \(kinds.new) new, \(kinds.nothing) that change nothing")
        #expect(kinds.changed > 100 && kinds.dropped > 100 && kinds.new > 100)
    }

    /// Rule 2 finds the one column of a singleton row in the row view: a row whose compiled
    /// entries were dropped and whose one entry is fill.
    @Test func singletonRowsReadTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[3, 0, 1], [1, 1, 1]], edits: [(0, 0, nil), (0, 2, nil), (0, 1, 4)], rl: [-inf, -inf],
            ru: [12, 100], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10], rules: [.singletonRows])
        #expect(overlaid.singletonRows() == nil)
        #expect(compiled.singletonRows() == nil)
        #expect(overlaid.statistics.fired(.singletonRows) == 1)
        #expect(overlaid.xu == [10, 3, 10])
        #expect(Self.state(overlaid) == Self.state(compiled))
    }

    /// The functions of a row (the tolerances of the activity tests and of the forcing
    /// rule, the forced columns, M3's scale and divisor, the duplicate rows' normalized row
    /// and key) answer for an edited row what they answer for the same row compiled.
    @Test func theFunctionsOfARowReadTheRowView() {
        // Row 0 becomes 2·x0 + 4·x1 + 6·x2 ≤ 7 (changed, and fill); row 1 loses its x1.
        let (overlaid, compiled, before) = Self.overlaidAndCompiled(
            rows: [[2, 3, 0], [0, 1, 1]], edits: [(0, 1, 4), (0, 2, 6), (1, 1, nil)], rl: [-inf, -inf],
            ru: [7, 20], c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3], integer: [0, 1, 2], mode: .reduceMILP,
            rules: .milp)
        for row in 0..<2 {
            #expect(overlaid.removalTolerance(row: row) == compiled.removalTolerance(row: row), "row \(row)")
            for atMinimum in [true, false] {
                #expect(
                    overlaid.activityVerdictTolerance(row: row, atMinimum: atMinimum)
                        == compiled.activityVerdictTolerance(row: row, atMinimum: atMinimum), "row \(row)")
                let allowed = overlaid.forcingAllowances(row: row, atMinimum: atMinimum)
                let allowedCompiled = compiled.forcingAllowances(row: row, atMinimum: atMinimum)
                #expect(allowed.rounding == allowedCompiled.rounding && allowed.range == allowedCompiled.range, "row \(row)")
                #expect(
                    "\(String(describing: overlaid.forcedColumns(row: row, atUpper: atMinimum)))"
                        == "\(String(describing: compiled.forcedColumns(row: row, atUpper: atMinimum)))", "row \(row)")
            }
            #expect(overlaid.integerScale(row: row) == compiled.integerScale(row: row), "row \(row)")
            #expect(overlaid.rowDivisor(row: row, scale: 1) == compiled.rowDivisor(row: row, scale: 1), "row \(row)")
            #expect(overlaid.normalizedRow(row: row).columns == compiled.normalizedRow(row: row).columns, "row \(row)")
            #expect(overlaid.normalizedRow(row: row).values == compiled.normalizedRow(row: row).values, "row \(row)")
            #expect(overlaid.rowKey(row: row) == compiled.rowKey(row: row), "row \(row)")
            #expect(overlaid.activeEntries(row: row).map { $0.column } == compiled.activeEntries(row: row).map { $0.column })
            #expect(overlaid.activeEntries(row: row).map { $0.value } == compiled.activeEntries(row: row).map { $0.value })
        }
        // And the answers are those of the edited row, not of the row as compiled.
        #expect(overlaid.rowDivisor(row: 0, scale: 1) == 2)
        #expect(before.rowDivisor(row: 0, scale: 1) == 1)
        #expect(overlaid.normalizedRow(row: 0).values == [1, 2, 3])
        #expect(overlaid.forcedColumns(row: 0, atUpper: true)?.map { $0.column } == [0, 1, 2])
        #expect(overlaid.activeEntries(row: 1).map { $0.column } == [2])
        #expect(overlaid.removalTolerance(row: 1) == compiled.removalTolerance(row: 1))
    }

    /// The tolerance of a removal reads the largest entry of the row in the row view.
    @Test func theRemovalToleranceReadsTheRowView() {
        let (overlaid, compiled, before) = Self.overlaidAndCompiled(
            rows: [[0.5, 0.25, 0]], edits: [(0, 0, 0.125), (0, 2, 0.0625), (0, 1, nil)], rl: [-inf], ru: [7],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3])
        #expect(overlaid.removalTolerance(row: 0) == compiled.removalTolerance(row: 0))
        #expect(overlaid.removalTolerance(row: 0) == before.removalTolerance(row: 0) / 4)
    }

    /// P3 takes its columns from the row view (a changed coefficient, a column that is
    /// fill) and takes the row out of the count of each: x0 + x1 + x2 ≥ 15 over [0, 4],
    /// [0, 5], [0, 6] fixes all three.
    @Test func forcingRowsReadTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[1, 2, 0], [0, 3, 4]], edits: [(0, 1, 1), (0, 2, 1)], rl: [15, -inf], ru: [inf, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.forcingRows])
        overlaid.forcingRows()
        compiled.forcingRows()
        #expect(overlaid.statistics.fired(.forcingRows) == 1)
        #expect(overlaid.columnActive == [false, false, false])
        #expect(overlaid.ru[1] == 1)
        #expect(Self.state(overlaid) == Self.state(compiled))
        #expect("\(overlaid.steps)" == "\(compiled.steps)")
    }

    /// The same row in mode `.boundsOnly` (M2): the three columns are fixed through their
    /// bounds.
    @Test func forcingRowsAsBoundsReadTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[1, 2, 0], [0, 3, 4]], edits: [(0, 1, 1), (0, 2, 1)], rl: [15, -inf], ru: [inf, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], mode: .boundsOnly, rules: [.forcingRows])
        overlaid.forcingRowsAsBounds()
        compiled.forcingRowsAsBounds()
        #expect(overlaid.xl == [4, 5, 6])
        #expect(Self.state(overlaid) == Self.state(compiled))
    }

    /// P2 takes a removed row out of the count of each of its columns in the row view: of
    /// the column that is fill, and not of the column whose entry was dropped.
    @Test func redundantRowsReadTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[1, 1, 0], [1, 0, 1]], edits: [(0, 2, 1), (0, 1, nil)], rl: [-inf, -inf], ru: [100, 5],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.redundantRows])
        overlaid.redundantRows()
        compiled.redundantRows()
        #expect(overlaid.statistics.fired(.redundantRows) == 1)
        #expect(overlaid.rowActive == [false, true])
        #expect(overlaid.columnCount == [1, 0, 1])
        #expect(Self.state(overlaid) == Self.state(compiled))
    }

    /// P7 hashes and compares rows in the row view: (1, 5, ·) becomes (1, 2, 3) by a
    /// changed entry and one of fill, and is then half of (2, 4, 6).
    @Test func duplicateRowsReadTheRowView() {
        let made = Self.overlaidAndCompiled(
            rows: [[1, 5, 0], [2, 4, 6]], edits: [(0, 1, 2), (0, 2, 3)], rl: [-inf, -inf], ru: [10, 30],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.duplicateRows])
        var overlaid = made.overlaid
        var compiled = made.compiled
        #expect(made.before.duplicateRowPairs().isEmpty)
        #expect(overlaid.duplicateRowPairs().count == 1)
        #expect(overlaid.duplicateRows() == nil)
        #expect(compiled.duplicateRows() == nil)
        #expect(overlaid.statistics.fired(.duplicateRows) == 1)
        #expect(overlaid.rowActive.filter { $0 }.count == 1)
        #expect(Self.state(overlaid) == Self.state(compiled))
        #expect("\(overlaid.steps)" == "\(compiled.steps)")
    }

    /// P6 moves the cost of the freed column onto the other columns of its row in the row
    /// view: with q = 3, c0 = 1 − 3·2 for the changed entry and c2 = 1 − 3·2 for the fill.
    @Test func freeColumnSingletonsMoveTheCostThroughTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[1, 1, 0], [0, 0, 1]], edits: [(0, 0, 2), (0, 2, 2)], rl: [4, -inf], ru: [4, 6], c: [1, 3, 1],
            xl: [0, -inf, 0], xu: [4, inf, 6], rules: [.freeColumnSingletons])
        overlaid.freeColumnSingletons()
        compiled.freeColumnSingletons()
        #expect(overlaid.statistics.fired(.freeColumnSingletons) == 1)
        #expect(overlaid.c[0] == -5 && overlaid.c[2] == -5)
        #expect(overlaid.c0 == 12)
        #expect(overlaid.columnCount[2] == 1)
        #expect(Self.state(overlaid) == Self.state(compiled))
    }

    /// M1 walks a row in the row view: x0 + 5·x1 + 2·x2 ≤ 10 gives x1 ≤ 2 (the changed
    /// entry) and x2 ≤ 5 (the fill), and the second row no longer bounds x1.
    @Test func boundTighteningReadsTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[1, 2, 0], [0, 1, 1]], edits: [(0, 1, 5), (0, 2, 2), (1, 1, nil)], rl: [-inf, -inf],
            ru: [10, 20], c: [1, 1, 1], xl: [0, 0, 0], xu: [100, 100, 100], integer: [0, 1, 2],
            mode: .reduceMILP, rules: [.boundTightening])
        #expect(overlaid.boundTightening() == nil)
        #expect(compiled.boundTightening() == nil)
        #expect(overlaid.xu == [10, 2, 5])
        #expect(Self.state(overlaid) == Self.state(compiled))
    }

    /// M3 reads its row in the row view: 2·x0 + 4·x1 + 6·x2 ≤ 7 over integers is ≤ 6.
    @Test func integerRowsReadTheRowView() {
        var (overlaid, compiled, _) = Self.overlaidAndCompiled(
            rows: [[2, 3, 0], [0, 1, 1]], edits: [(0, 1, 4), (0, 2, 6)], rl: [-inf, -inf], ru: [7, 20],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [3, 3, 3], integer: [0, 1, 2], mode: .reduceMILP,
            rules: [.integerRows])
        #expect(overlaid.integerRows() == nil)
        #expect(compiled.integerRows() == nil)
        #expect(overlaid.statistics.fired(.integerRows) == 1)
        #expect(overlaid.ru[0] == 6)
        #expect(Self.state(overlaid) == Self.state(compiled))
    }
}

// MARK: - MPR-03.3: a doubleton equation and the column that leaves

extension PresolveMILPTests {
    /// A workspace of mode `.reduceMILP` under the rules of that mode, as the rule meets it.
    static func doubletonWorkspace(_ lp: CompiledLP) -> PresolveWorkspace {
        overlayWorkspace(lp, mode: .reduceMILP, rules: .milp)
    }

    /// One equation `a0·x0 + a1·x1 = b` over two columns with the boxes given, and `others`
    /// further rows `x0 ≤ 100` and `others1` rows `x1 ≤ 100`, so that the two columns have
    /// that many entries in other rows.
    static func pairModel(
        _ a0: Double, _ a1: Double, _ b: Double, integer: [Int32] = [], others0: Int = 0, others1: Int = 0,
        box0: (Double, Double) = (0, 10), box1: (Double, Double) = (0, 10)
    ) -> CompiledLP {
        var rows: [[Double]] = [[a0, a1]]
        for _ in 0..<others0 { rows.append([1, 0]) }
        for _ in 0..<others1 { rows.append([0, 1]) }
        let m = rows.count
        return denseLP(
            rows: rows, rl: [b] + [Double](repeating: -inf, count: m - 1),
            ru: [b] + [Double](repeating: 100, count: m - 1), c: [1, 1], xl: [box0.0, box1.0],
            xu: [box0.1, box1.1], integer: integer)
    }

    /// The row of the specification, on six hand-built rows of one model: a continuous
    /// pair, a mixed pair, an integral integer pair, an integer pair that is not integral
    /// (`nil`), three columns (`nil`), a column with 5 other entries (`nil`).
    ///
    ///     row 0:  x0 + 2·x1 = 4            x0 in 1 other row, x1 in 3
    ///     row 1:  3·y2 + 2·x3 = 6          y2 integer in no other row, x3 in 2
    ///     row 2:  y4 + 2·y5 = 4            y4 in 2 other rows, y5 in none
    ///     row 3:  2·y6 + 3·y7 = 5
    ///     row 4:  x0 + x1 + x8 = 3
    ///     row 5:  x8 + y9 = 2              x8 in 5 other rows
    ///     rows 6 to 9: inequalities that give the columns their other entries
    @Test func doubletonsAreRecognised() {
        let lp = denseLP(
            rows: [
                [1, 2, 0, 0, 0, 0, 0, 0, 0, 0],
                [0, 0, 3, 2, 0, 0, 0, 0, 0, 0],
                [0, 0, 0, 0, 1, 2, 0, 0, 0, 0],
                [0, 0, 0, 0, 0, 0, 2, 3, 0, 0],
                [1, 1, 0, 0, 0, 0, 0, 0, 1, 0],
                [0, 0, 0, 0, 0, 0, 0, 0, 1, 1],
                [0, 1, 0, 1, 0, 0, 0, 0, 1, 0],
                [0, 2, 0, 1, 0, 0, 0, 0, 3, 0],
                [0, 0, 0, 0, 1, 0, 0, 0, 1, 0],
                [0, 0, 0, 0, 1, 0, 0, 0, 2, 0],
            ],
            rl: [4, 6, 4, 5, 3, 2, -inf, -inf, -inf, -inf], ru: [4, 6, 4, 5, 3, 2, 50, 60, 70, 80],
            c: [Double](repeating: 1, count: 10), xl: [Double](repeating: 0, count: 10),
            xu: [Double](repeating: 10, count: 10), integer: [2, 4, 5, 6, 7, 9])
        let ws = Self.doubletonWorkspace(lp)
        #expect(ws.columnCount == [2, 4, 1, 3, 3, 1, 1, 1, 6, 1])

        // A continuous pair: the column with fewer other entries leaves.
        let continuous = ws.doubleton(row: 0)
        #expect(continuous?.removed == 0 && continuous?.kept == 1)
        #expect(continuous?.removedCoefficient == 1 && continuous?.keptCoefficient == 2 && continuous?.rhs == 4)
        #expect(continuous?.constant == 4 && continuous?.ratio == 2)
        #expect(continuous?.integral == false)
        // A mixed pair: the continuous column leaves, though the integer one has fewer
        // other entries and the lower index.
        let mixed = ws.doubleton(row: 1)
        #expect(mixed?.removed == 3 && mixed?.kept == 2)
        #expect(mixed?.constant == 3 && mixed?.ratio == 1.5)
        #expect(mixed?.integral == false)
        // An integral integer pair: y4 = 4 − 2·y5; y5 = 2 − y4/2 is not whole, so y4 leaves
        // though it has more other entries.
        let integral = ws.doubleton(row: 2)
        #expect(integral?.removed == 4 && integral?.kept == 5)
        #expect(integral?.constant == 4 && integral?.ratio == 2)
        #expect(integral?.integral == true)
        // An integer pair without a whole ratio in either role, three columns, and a
        // continuous column with 5 other entries beside an integer column.
        #expect(ws.doubleton(row: 3) == nil)
        #expect(ws.doubleton(row: 4) == nil)
        #expect(ws.doubleton(row: 5) == nil)
        // A row that is no equation.
        #expect(ws.doubleton(row: 6) == nil)
    }

    /// What a doubleton equation is: an active equation with exactly two stored entries in
    /// two columns that are in the problem and not fixed. Each row that is none stands
    /// beside the same row as one.
    @Test func aDoubletonIsAnEquationOfTwoColumnsThatCanMove() {
        let found = Self.doubletonWorkspace(Self.pairModel(1, 2, 4)).doubleton(row: 0)
        #expect(found?.removed == 0 && found?.kept == 1)

        // An inequality and a range (D9 (f)).
        for (lower, upper) in [(-inf, 4.0), (4.0, inf), (3.0, 4.0)] {
            let lp = denseLP(rows: [[1, 2]], rl: [lower], ru: [upper], c: [1, 1], xl: [0, 0], xu: [10, 10])
            #expect(Self.doubletonWorkspace(lp).doubleton(row: 0) == nil, "\(lower) to \(upper)")
        }
        // A fixed column: the row is a singleton row for rules 1 and 2.
        #expect(Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (3, 3))).doubleton(row: 0) == nil)
        #expect(Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box1: (3, 3))).doubleton(row: 0) == nil)
        // A row that has left.
        var gone = Self.doubletonWorkspace(Self.pairModel(1, 2, 4))
        gone.rowActive[0] = false
        #expect(gone.doubleton(row: 0) == nil)
        // A column with an infinite box is none of this: it can move.
        let free = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (-inf, inf), box1: (-inf, inf)))
        #expect(free.doubleton(row: 0)?.removed == 0)

        // Three columns, of which one leaves the row through the overlay: a doubleton
        // then, with the entries the overlay holds.
        let three = denseLP(rows: [[1, 2, 3], [0, 0, 1]], rl: [4, -inf], ru: [4, 9], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10])
        var ws = Self.doubletonWorkspace(three)
        #expect(ws.doubleton(row: 0) == nil)
        ws.setEntry(row: 0, column: 2, to: nil)
        ws.setEntry(row: 0, column: 1, to: 8)
        let overlaid = ws.doubleton(row: 0)
        #expect(overlaid?.removed == 0 && overlaid?.kept == 1 && overlaid?.keptCoefficient == 8)
        #expect(overlaid?.ratio == 8 && overlaid?.constant == 4)
        // Two columns and a stored zero: not taken.
        ws.setEntry(row: 0, column: 2, to: 0)
        #expect(ws.doubleton(row: 0) == nil)

        // The same column stored twice is one column: no doubleton.
        let stored = SparseCSC(rows: 1, cols: 2, colStart: [0, 2, 2], rowIndex: [0, 0], values: [1, 2])
        let twice = Self.doubletonWorkspace(
            CompiledLP(a: stored, c: [0, 0], xl: [0, 0], xu: [10, 10], rl: [4], ru: [4]))
        #expect(twice.rowCount == [2])
        #expect(twice.doubleton(row: 0) == nil)
    }

    /// Of two continuous columns the one with fewer other entries leaves, then the one
    /// with the lower index; and a column leaves only with at most 4 other entries.
    @Test func theColumnThatLeavesHasTheFewerOtherEntriesAndAtMostFour() {
        func removed(_ others0: Int, _ others1: Int, integer: [Int32] = []) -> Int? {
            Self.doubletonWorkspace(Self.pairModel(1, 2, 4, integer: integer, others0: others0, others1: others1))
                .doubleton(row: 0)?.removed
        }
        #expect(removed(2, 1) == 1)
        #expect(removed(1, 2) == 0)
        #expect(removed(2, 2) == 0)
        #expect(removed(0, 0) == 0)
        // 4 other entries are allowed, 5 are not: the other column leaves, or none.
        #expect(removed(4, 5) == 0)
        #expect(removed(5, 4) == 1)
        #expect(removed(5, 5) == nil)
        #expect(PresolveWorkspace.doubletonMaxColumn == 4)
        // A mixed pair: the continuous column or none, whatever the counts.
        #expect(removed(3, 0, integer: [1]) == 0)
        #expect(removed(4, 0, integer: [1]) == 0)
        #expect(removed(5, 0, integer: [1]) == nil)
        #expect(removed(0, 5, integer: [0]) == nil)
        #expect(removed(0, 3, integer: [0]) == 1)
    }

    /// Two integer columns: the column that leaves is one whose role keeps integrality
    /// (D6 (b), (d)); without such a role there is no doubleton and no verdict; a row
    /// without an integer point is left to M3, which finds it.
    @Test func twoIntegerColumnsNeedWholeRatiosInTheRoleTaken() {
        func found(_ a0: Double, _ a1: Double, _ b: Double, others0: Int = 0, others1: Int = 0) -> PresolveWorkspace.Doubleton? {
            Self.doubletonWorkspace(Self.pairModel(a0, a1, b, integer: [0, 1], others0: others0, others1: others1))
                .doubleton(row: 0)
        }
        // x0 + 2·x1 = 3: x0 = 3 − 2·x1 may leave, x1 may not.
        #expect(found(1, 2, 3)?.removed == 0)
        #expect(found(1, 2, 3, others0: 3)?.removed == 0)
        // 2·x0 + x1 = 3: x0 must not leave (x0 = 3/2 − x1/2), x1 may.
        let second = found(2, 1, 3)
        #expect(second?.removed == 1 && second?.kept == 0)
        #expect(second?.ratio == 2 && second?.constant == 3 && second?.integral == true)
        // 3·x0 + 3·x1 = 6: both roles keep integrality; fewer other entries, then the index.
        #expect(found(3, 3, 6)?.removed == 0)
        #expect(found(3, 3, 6, others0: 2, others1: 1)?.removed == 1)
        #expect(found(3, 3, 6)?.ratio == 1 && found(3, 3, 6)?.constant == 2)
        // A negative ratio: x0 − 2·x1 = −2.
        #expect(found(1, -2, -2)?.ratio == -2 && found(1, -2, -2)?.constant == -2)
        // 2·x0 + 3·x1 = 5: no role, and the row holds at (1, 1): no doubleton, no verdict.
        var neither = Self.doubletonWorkspace(Self.pairModel(2, 3, 5, integer: [0, 1]))
        #expect(neither.doubleton(row: 0) == nil)
        #expect(neither.integerRows() == nil)
        // 2·x0 + 4·x1 = 7 and 3·x0 + 3·x1 = 7: q whole and p not, no integer point (D6
        // (c)). No doubleton; M3 says that the row cannot hold.
        for (a0, a1, b) in [(2.0, 4.0, 7.0), (3.0, 3.0, 7.0)] {
            var none = Self.doubletonWorkspace(Self.pairModel(a0, a1, b, integer: [0, 1]))
            #expect(none.doubleton(row: 0) == nil, "\(a0), \(a1), \(b)")
            #expect(none.integerRows() != nil, "\(a0), \(a1), \(b): M3 finds the row")
        }
        // The control: the same rows over continuous columns are doubletons.
        #expect(Self.doubletonWorkspace(Self.pairModel(2, 3, 5)).doubleton(row: 0)?.removed == 0)
    }

    /// A ratio that is whole only within 1e-9 passes the row's test and is taken only
    /// where what it misses the row by, over the box of the column that stays, is within
    /// the feasibility tolerance (D8): `x0 + 2.0000000004·x1 = 4`.
    @Test func aRatioWholeWithinTheToleranceIsTakenOnlyWhereItsMissIsTolerated() {
        let near = 2.0000000004
        func test(_ upper: Double) -> PresolveWorkspace.DoubletonIntegrality {
            Self.doubletonWorkspace(Self.pairModel(1, near, 4, integer: [0, 1], box1: (0, upper)))
                .doubletonIntegrality(removedCoefficient: 1, keptCoefficient: near, rhs: 4, kept: 1)
        }
        func found(_ a1: Double, _ upper: Double) -> PresolveWorkspace.Doubleton? {
            Self.doubletonWorkspace(Self.pairModel(1, a1, 4, integer: [0, 1], box1: (0, upper))).doubleton(row: 0)
        }
        // The row's test passes whatever the box: |q − 2| = 4e-10.
        #expect(test(100).ratiosAreWhole && test(1000).ratiosAreWhole && test(inf).ratiosAreWhole)
        #expect(test(100).ratio == 2 && test(100).constant == 4)
        #expect(abs(test(100).ratioMiss - 4e-10) < 1e-15)
        #expect(test(100).constantMiss == 0)
        // Over [0, 100] the miss is 4e-8, within 1e-7: taken, with the whole ratio.
        #expect(test(100).missIsTolerated)
        #expect(found(near, 100)?.removed == 0 && found(near, 100)?.ratio == 2)
        // Over [0, 1000] it is 4e-7, and over an unbounded box it has no bound: refused.
        #expect(!test(1000).missIsTolerated)
        #expect(found(near, 1000) == nil)
        #expect(!test(inf).missIsTolerated)
        #expect(found(near, inf) == nil)
        // An exact ratio is taken over any box.
        #expect(found(2, 1000)?.removed == 0 && found(2, inf)?.removed == 0)
        // A ratio beyond 1e-9 fails the row's test.
        #expect(found(2.000000002, 1) == nil)
        // A ratio that rounds to 0 is none.
        #expect(found(0.0000000001, 1)?.removed != 0)
    }

    /// The cost of the second test in numbers (the owner's rule: a defense must not refuse
    /// a healthy case). Over 3,000 integer pairs: no pair of whole data is refused by
    /// either test; of the pairs of decimal data (tenths, whole ratios in exact
    /// arithmetic) the second test refuses only pairs with an unbounded box; and of the
    /// pairs whose ratio is off a whole number by a relative 1e-13 to 2e-10, it refuses
    /// some that the first test accepts.
    @Test func theMissTestRefusesNoPairOfWholeData() {
        var rng = SeededGenerator(seed: 0x5EED_0303)
        var whole = (pairs: 0, refusedByRatios: 0, refusedByMiss: 0)
        var decimal = (pairs: 0, refusedByRatios: 0, refusedByMiss: 0, refusedInABoundedBox: 0)
        var near = (pairs: 0, acceptedByRatios: 0, refusedByMiss: 0)
        for index in 0..<3000 {
            let t = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let q = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let p = Double(Int.random(in: -20...20, using: &rng))
            let bounded = Int.random(in: 0..<4, using: &rng) > 0
            let reach = bounded ? Double(Int.random(in: 1...1_000_000, using: &rng)) : inf
            let box = (-reach, reach)
            func test(_ a: Double, _ w: Double, _ b: Double) -> PresolveWorkspace.DoubletonIntegrality {
                Self.doubletonWorkspace(Self.pairModel(a, w, b, integer: [0, 1], box1: box))
                    .doubletonIntegrality(removedCoefficient: a, keptCoefficient: w, rhs: b, kept: 1)
            }
            switch index % 3 {
            case 0:
                let result = test(t, t * q, t * p)
                whole.pairs += 1
                if !result.ratiosAreWhole { whole.refusedByRatios += 1 }
                if !result.missIsTolerated { whole.refusedByMiss += 1 }
            case 1:
                let result = test(t / 10, (t * q) / 10, (t * p) / 10)
                decimal.pairs += 1
                if !result.ratiosAreWhole { decimal.refusedByRatios += 1 }
                if !result.missIsTolerated {
                    decimal.refusedByMiss += 1
                    if bounded { decimal.refusedInABoundedBox += 1 }
                }
            default:
                let off = [1e-13, 1e-11, 2e-10][Int.random(in: 0..<3, using: &rng)]
                let result = test(t, t * q * (1 + off), t * p)
                near.pairs += 1
                if result.ratiosAreWhole {
                    near.acceptedByRatios += 1
                    if !result.missIsTolerated { near.refusedByMiss += 1 }
                }
            }
        }
        print("MPR-03.3 theMissTestRefusesNoPairOfWholeData: whole data \(whole), tenths \(decimal), near-whole ratios \(near)")
        #expect(whole.pairs == 1000 && whole.refusedByRatios == 0 && whole.refusedByMiss == 0)
        #expect(decimal.refusedByRatios == 0)
        #expect(decimal.refusedInABoundedBox == 0)
        #expect(near.acceptedByRatios > 0 && near.refusedByMiss > 0)
    }
}

// MARK: - MPR-03.4: the bounds of the column that leaves

extension PresolveMILPTests {
    /// The doubleton of row 0 of `lp` and the bounds its kept column gets.
    static func transferred(_ lp: CompiledLP) -> (doubleton: PresolveWorkspace.Doubleton, bounds: PresolveWorkspace.DoubletonBounds)? {
        let ws = doubletonWorkspace(lp)
        guard let found = ws.doubleton(row: 0), let bounds = ws.doubletonBounds(found) else { return nil }
        return (found, bounds)
    }

    /// The row of the specification, worded by which bound of the removed column supplies
    /// which end (D4): with `a_k/a_j > 0` the UPPER bound of x gives the lower end of y
    /// and its lower bound the upper end; with `a_k/a_j < 0` lower gives lower and upper
    /// gives upper.
    @Test func theRemovedColumnsBoundsMoveToItsPartner() {
        // x + 2·y = 4, x in [0, 2], y in [0, 5]: y in [1, 2], both ends supplied by x.
        let positive = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (0, 5)))
        #expect(positive?.doubleton.removed == 0)
        #expect(positive?.bounds.lower == 1 && positive?.bounds.upper == 2)
        #expect(positive?.bounds.lowerFromRemoved == true && positive?.bounds.upperFromRemoved == true)
        // The lower end follows x's upper bound, and only it; the upper end x's lower bound.
        let upperMoved = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 3), box1: (0, 5)))
        #expect(upperMoved?.bounds.lower == 0.5 && upperMoved?.bounds.upper == 2)
        let lowerMoved = Self.transferred(Self.pairModel(1, 2, 4, box0: (1, 2), box1: (0, 5)))
        #expect(lowerMoved?.bounds.lower == 1 && lowerMoved?.bounds.upper == 1.5)

        // x − 2·y = −2, x in [0, 2]: y in [1, 2], the lower end from x's lower bound, the
        // upper end from its upper bound.
        let negative = Self.transferred(Self.pairModel(1, -2, -2, box0: (0, 2), box1: (0, 5)))
        #expect(negative?.bounds.lower == 1 && negative?.bounds.upper == 2)
        #expect(negative?.bounds.lowerFromRemoved == true && negative?.bounds.upperFromRemoved == true)
        let upperMovedNegative = Self.transferred(Self.pairModel(1, -2, -2, box0: (0, 3), box1: (0, 5)))
        #expect(upperMovedNegative?.bounds.lower == 1 && upperMovedNegative?.bounds.upper == 2.5)
        let lowerMovedNegative = Self.transferred(Self.pairModel(1, -2, -2, box0: (1, 2), box1: (0, 5)))
        #expect(lowerMovedNegative?.bounds.lower == 1.5 && lowerMovedNegative?.bounds.upper == 2)

        // A negative a_j with a positive a_k is a negative ratio too: −x + 2·y = 2.
        let negated = Self.transferred(Self.pairModel(-1, 2, 2, box0: (0, 3), box1: (0, 5)))
        #expect(negated?.bounds.lower == 1 && negated?.bounds.upper == 2.5)
    }

    /// An infinite bound of the removed column gives no end, and an end is taken only
    /// where it is strictly tighter than the kept column's own bound: the step is told
    /// which column supplied each end.
    @Test func anEndIsTheRemovedColumnsOnlyWhereItIsTighter() {
        // x in [0, ∞): no lower end for y; the upper end 2 from x's lower bound.
        let halfOpen = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, inf), box1: (0, 5)))
        #expect(halfOpen?.bounds.lower == 0 && halfOpen?.bounds.upper == 2)
        #expect(halfOpen?.bounds.lowerFromRemoved == false && halfOpen?.bounds.upperFromRemoved == true)
        // x free: y keeps its box.
        let free = Self.transferred(Self.pairModel(1, 2, 4, box0: (-inf, inf), box1: (0, 5)))
        #expect(free?.bounds.lower == 0 && free?.bounds.upper == 5)
        #expect(free?.bounds.lowerFromRemoved == false && free?.bounds.upperFromRemoved == false)
        // y's own box inside [1, 2], and equal to it: its own bounds, not x's.
        let inside = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1.5, 1.75)))
        #expect(inside?.bounds.lower == 1.5 && inside?.bounds.upper == 1.75)
        #expect(inside?.bounds.lowerFromRemoved == false && inside?.bounds.upperFromRemoved == false)
        let equal = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1, 2)))
        #expect(equal?.bounds.lower == 1 && equal?.bounds.upper == 2)
        #expect(equal?.bounds.lowerFromRemoved == false && equal?.bounds.upperFromRemoved == false)
        // One end each.
        let mixed = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1.5, 5)))
        #expect(mixed?.bounds.lower == 1.5 && mixed?.bounds.upper == 2)
        #expect(mixed?.bounds.lowerFromRemoved == false && mixed?.bounds.upperFromRemoved == true)
        // An unbounded y takes both ends.
        let open = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (-inf, inf)))
        #expect(open?.bounds.lower == 1 && open?.bounds.upper == 2)
    }

    /// An integer column that stays has its ends rounded inward, after the workspace's
    /// snap: an end an ulp above a whole number is that number (D9 (e): rounded up to the
    /// next one it loses the row's only point).
    @Test func theEndsOfAnIntegerPartnerAreRoundedInwardAfterTheSnap() {
        // x + 2·y = 4, x in [0, 3] continuous, y integer: y ≥ 1/2 is y ≥ 1.
        let rounded = Self.transferred(Self.pairModel(1, 2, 4, integer: [1], box0: (0, 3), box1: (0, 5)))
        #expect(rounded?.doubleton.removed == 0)
        #expect(rounded?.bounds.lower == 1 && rounded?.bounds.upper == 2)
        // x in [0.5, 3.5]: y in [1/4, 7/4] is y = 1.
        let both = Self.transferred(Self.pairModel(1, 2, 4, integer: [1], box0: (0.5, 3.5), box1: (0, 5)))
        #expect(both?.bounds.lower == 1 && both?.bounds.upper == 1)
        // 0.1·x + 0.7·y = 2.5, x in [0, 4]: the lower end (2.5 − 0.4)/0.7 is 3 and comes out
        // as 3.0000000000000004; the upper end is 25/7. y = 3, not the crossed [4, 3].
        let lp = Self.pairModel(0.1, 0.7, 2.5, integer: [1], box0: (0, 4), box1: (0, 10))
        #expect((2.5 - 0.1 * 4) / 0.7 > 3)
        let snapped = Self.transferred(lp)
        #expect(snapped?.bounds.lower == 3 && snapped?.bounds.upper == 3)
        #expect(snapped?.bounds.lowerFromRemoved == true && snapped?.bounds.upperFromRemoved == true)
        // Two integer columns: y0 + 2·y1 = 4, y0 in [0, 3]: y1 in [1, 2] (the ends of
        // y0 = 4 − 2·y1).
        let integral = Self.transferred(Self.pairModel(1, 2, 4, integer: [0, 1], box0: (0, 3), box1: (0, 5)))
        #expect(integral?.doubleton.integral == true)
        #expect(integral?.bounds.lower == 1 && integral?.bounds.upper == 2)
    }

    /// `moveBounds` writes the box through `setBounds` (the activity follows), and bounds
    /// that cross end the run by the workspace's own rule.
    @Test func theMovedBoundsAreWrittenAndCrossedBoundsEndTheRun() {
        // x + 2·y = 4 with a second row y ≤ 100 that sees y's bounds in its activity.
        var ws = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, others1: 1, box0: (0, 2), box1: (0, 5)))
        let found = ws.doubleton(row: 0)
        let bounds = found.flatMap { ws.doubletonBounds($0) }
        #expect(found != nil && bounds != nil)
        if let found, let bounds {
            #expect(ws.moveBounds(found, to: bounds) == nil)
            #expect(ws.xl[1] == 1 && ws.xu[1] == 2)
            #expect(ws.activity.minActivity(1) == 1 && ws.activity.maxActivity(1) == 2)
            #expect(ws.xl[0] == 0 && ws.xu[0] == 2)
        }

        // y in [3, 5] and x in [0, 2]: y would be in [3, 2].
        var crossed = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (3, 5)))
        let crossing = crossed.doubleton(row: 0)
        let crossedBounds = crossing.flatMap { crossed.doubletonBounds($0) }
        #expect(crossedBounds?.lower == 3 && crossedBounds?.upper == 2)
        if let crossing, let crossedBounds {
            let reason = crossed.moveBounds(crossing, to: crossedBounds)
            #expect(reason?.contains("lower bound 3.0 above upper bound 2.0") == true)
        }

        // An end that overflows is none to write: no bounds, the row is not taken.
        let huge = Self.doubletonWorkspace(Self.pairModel(1e200, 1, 4, box0: (0, 1e200), box1: (0, 5)))
        let overflowing = huge.doubleton(row: 0)
        #expect(overflowing != nil)
        #expect(overflowing.flatMap { huge.doubletonBounds($0) } == nil)
    }
}

// MARK: - MPR-03.5: the substitution

extension PresolveMILPTests {
    /// The entries of a row in the columns that are still in the problem, as [column, value].
    static func activeEntries(_ ws: PresolveWorkspace, row: Int) -> [[Double]] {
        list(ws.entries(ofRow: row)).filter { ws.columnActive[Int($0[0])] }
    }

    /// The hand model of `D5_example` in `DoubletonEquations.lean`, with the entry of x1
    /// in the equation and the equation's bound open to the caller:
    ///
    ///     min 3·x0 + x1 + 2·x2 + 5
    ///     row 0:  x0 + 2·x1        = 4
    ///     row 1:  x0 +   x1 + x2  ≤ 10
    ///     row 2:         x1 − x2  ≥ −3
    ///     x0 in [0, 2], x1 in [0, 5], x2 ≥ 0
    ///
    /// x0 has the fewer other entries and leaves: x0 = 4 − 2·x1 (p = 4, q = 2).
    static func substitutionModel(
        _ a01: Double = 2, _ b: Double = 4, row1: [Double] = [1, 1, 1], c: [Double] = [3, 1, 2]
    ) -> CompiledLP {
        denseLP(
            rows: [[1, a01, 0], row1, [0, 1, -1]], rl: [b, -inf, -3], ru: [b, 10, inf], c: c, xl: [0, 0, 0],
            xu: [2, 5, inf], c0: 5)
    }

    /// The row of the specification: on the 3-row hand model the reduced rows, bounds and
    /// costs are the hand result (`D5_example`):
    ///
    ///     min −5·x1 + 2·x2 + 17
    ///     row 1:  −x1 + x2 ≤ 6
    ///     row 2:   x1 − x2 ≥ −3
    ///     x1 in [1, 2], x2 ≥ 0
    ///
    /// and a substitution that would break the 1e8 limit is not made.
    @Test func aDoubletonIsSubstituted() {
        var ws = Self.doubletonWorkspace(Self.substitutionModel())
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, true, true] && ws.columnActive == [false, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[1, -1], [2, 1]])
        #expect(Self.activeEntries(ws, row: 2) == [[1, 1], [2, -1]])
        #expect(ws.rl[1] == -inf && ws.ru[1] == 6 && ws.rl[2] == -3 && ws.ru[2] == inf)
        #expect(ws.c[1] == -5 && ws.c[2] == 2 && ws.c0 == 17)
        #expect(ws.xl[1] == 1 && ws.xu[1] == 2 && ws.xl[2] == 0 && ws.xu[2] == inf)
        #expect(ws.rowCount[1] == 2 && ws.rowCount[2] == 2 && ws.columnCount[1] == 2 && ws.columnCount[2] == 2)
        #expect(ws.changed)

        // The step: everything the rule read and decided.
        #expect(ws.steps.count == 1)
        if ws.steps.count == 1, case .doubleton(let row, let removed, let kept, let record) = ws.steps[0] {
            #expect(row == 0 && removed == 0 && kept == 1)
            #expect(
                record == Presolve.DoubletonRecord(
                    removedCoefficient: 1, keptCoefficient: 2, rhs: 4, constant: 4, ratio: 2, integral: false,
                    cost: 3, column: [Presolve.DoubletonEntry(row: 1, coefficient: 1)], removedLower: 0,
                    removedUpper: 2, keptLower: 0, keptUpper: 5, keptLowerAfter: 1, keptUpperAfter: 2,
                    lowerFromRemoved: true, upperFromRemoved: true),
                "\(record)")
        } else {
            Issue.record("no doubleton step: \(ws.steps)")
        }
        #expect(ws.statistics.fired(.doubletonEquations) == 1)
        #expect(ws.statistics.rowsRemoved == 1 && ws.statistics.columnsRemoved == 1)
        #expect(ws.statistics.boundsTightened == 2)

        // The reduced problem, against the hand result compiled as it is.
        let reduced = ws.assemble().reduced
        let hand = denseLP(
            rows: [[-1, 1], [1, -1]], rl: [-inf, -3], ru: [6, inf], c: [-5, 2], xl: [1, 0], xu: [2, inf], c0: 17)
        #expect(reduced.n == 2 && reduced.m == 2)
        #expect(reduced.a.colStart == hand.a.colStart && reduced.a.rowIndex == hand.a.rowIndex)
        #expect(Self.bits(reduced.a.values) == Self.bits(hand.a.values))
        #expect(Self.bits(reduced.rl) == Self.bits(hand.rl) && Self.bits(reduced.ru) == Self.bits(hand.ru))
        #expect(Self.bits(reduced.xl) == Self.bits(hand.xl) && Self.bits(reduced.xu) == Self.bits(hand.xu))
        #expect(Self.bits(reduced.c) == Self.bits(hand.c) && reduced.c0 == 17)

        // The 1e8 limit: x0 + 3e8·x1 = 4e8 would write 1 − 3e8 into row 1, whose entries
        // are 1, 1 and 1. Not made, and nothing has changed.
        var refused = Self.doubletonWorkspace(Self.substitutionModel(3e8, 4e8))
        let before = Self.state(refused)
        let found = refused.doubleton(row: 0)
        #expect(found?.removed == 0 && found?.kept == 1 && found?.ratio == 3e8)
        if let found {
            var work = 0
            #expect(refused.substitute(doubleton: found, work: &work) == .refused(.coefficientRatio(row: 1)))
        }
        #expect(Self.state(refused) == before)
        #expect(refused.columnOverlay.isEmpty && refused.editedRows.isEmpty && refused.steps.isEmpty)
        // The pass leaves such a row to the engine and goes on.
        #expect(refused.doubletonEquations() == nil)
        #expect(Self.state(refused) == before && refused.rowActive[0])
        #expect(refused.statistics.fired(.doubletonEquations) == 0)
    }

    /// One substitution with every kind of other row (x0 = 4 − 2·x1 leaves; p = 4, q = 2):
    ///
    ///     row 0:   x0 + 2·x1            = 4
    ///     row 1:   x0        + x2       in [1, 10]   →  −2·x1 + x2 in [−3, 6]     (fill)
    ///     row 2:   x0 + 2·x1      + x3  ≤ 10         →  x3 ≤ 6                    (cancellation)
    ///     row 3:  −x0 +   x1 + x2 + x3  ≤ 8          →  3·x1 + x2 + x3 ≤ 12       (a changed entry)
    ///     row 4:          x1      + x3  ≤ 12         →  as it is
    ///
    /// with the counts, the two views and the step; and the activity is told: M1 run
    /// afterwards tightens what it tightens on the hand result compiled as it is.
    @Test func aSubstitutionWritesFillDropsACancellationAndShiftsBothSides() {
        let lp = denseLP(
            rows: [[1, 2, 0, 0], [1, 0, 1, 0], [1, 2, 0, 1], [-1, 1, 1, 1], [0, 1, 0, 1]],
            rl: [4, 1, -inf, -inf, -inf], ru: [4, 10, 10, 8, 12], c: [3, 1, 2, 0], xl: [0, 0, 0, 0],
            xu: [2, 5, 10, 10])
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.columnCount == [4, 4, 2, 3])
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, true, true, true, true] && ws.columnActive == [false, true, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[2, 1], [1, -2]])
        #expect(Self.activeEntries(ws, row: 2) == [[3, 1]])
        #expect(Self.activeEntries(ws, row: 3) == [[1, 3], [2, 1], [3, 1]])
        #expect(Self.activeEntries(ws, row: 4) == [[1, 1], [3, 1]])
        #expect(Self.list(ws.entries(ofColumn: 1)) == [[0, 2], [1, -2], [3, 3], [4, 1]])
        #expect(Array(ws.rl[1...]) == [-3, -inf, -inf, -inf] && Array(ws.ru[1...]) == [6, 6, 12, 12])
        #expect(Array(ws.rowCount[1...]) == [2, 1, 3, 2])
        #expect(Array(ws.columnCount[1...]) == [3, 2, 3])
        #expect(ws.xl[1] == 1 && ws.xu[1] == 2 && ws.c[1] == -5 && ws.c0 == 12)
        if case .doubleton(_, _, _, let record)? = ws.steps.first {
            #expect(
                record.column == [
                    Presolve.DoubletonEntry(row: 1, coefficient: 1), Presolve.DoubletonEntry(row: 2, coefficient: 1),
                    Presolve.DoubletonEntry(row: 3, coefficient: -1),
                ], "\(record.column)")
        } else {
            Issue.record("no doubleton step: \(ws.steps)")
        }

        // The hand result, with the removed column as an empty one and row 0 empty.
        var hand = Self.doubletonWorkspace(
            denseLP(
                rows: [[0, 0, 0, 0], [0, -2, 1, 0], [0, 0, 0, 1], [0, 3, 1, 1], [0, 1, 0, 1]],
                rl: [-inf, -3, -inf, -inf, -inf], ru: [inf, 6, 6, 12, 12], c: [0, -5, 2, 0], xl: [0, 1, 0, 0],
                xu: [0, 2, 10, 10]))
        #expect(ws.boundTightening() == nil && hand.boundTightening() == nil)
        #expect(Self.bits(Array(ws.xl[1...])) == Self.bits(Array(hand.xl[1...])), "\(ws.xl) \(hand.xl)")
        #expect(Self.bits(Array(ws.xu[1...])) == Self.bits(Array(hand.xu[1...])), "\(ws.xu) \(hand.xu)")
        // M1 has something to say here, and says it through the new entry 3 and the new
        // lower bound 1 of x1: x2 ≤ 12 − 3·1 − 0.
        #expect(ws.xu[2] == 9, "\(ws.xu)")
    }

    /// What is left of an exact 0 by the rounding of the quotient is a cancellation, and a
    /// small entry that is real is an entry: with x0 + 0.1·x1 = 1 (q = fl(0.1)),
    ///
    ///     row 1:  3·x0 + 0.3·x1  + x2 ≤ 10   →  x2 ≤ 7             (0.3 − 3·0.1 is −2.8e-17)
    ///     row 2:  3·x0 + 0.31·x1 + x2 ≤ 10   →  0.01·x1 + x2 ≤ 7
    @Test func aCancellationOfRoundingSizeIsDroppedAndASmallEntryIsKept() {
        let lp = denseLP(
            rows: [[1, 0.1, 0], [3, 0.3, 1], [3, 0.31, 1]], rl: [1, -inf, -inf], ru: [1, 10, 10], c: [0, 0, 1],
            xl: [0, 0, 0], xu: [1, 10, 10])
        // What plain arithmetic leaves: not 0.
        #expect((0.3).addingProduct(-3, 0.1) != 0)
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.columnActive == [false, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[2, 1]], "\(Self.activeEntries(ws, row: 1))")
        let kept = Self.activeEntries(ws, row: 2)
        #expect(kept.count == 2 && kept.first?[0] == 1 && kept.last == [2, 1], "\(kept)")
        if let value = kept.first?[1] {
            #expect(value == (0.31).addingProduct(-3, 0.1) && abs(value - 0.01) < 1e-15, "\(value)")
        }
        #expect(ws.ru[1] == 7 && ws.ru[2] == 7)
        #expect(ws.rowCount[1] == 1 && ws.rowCount[2] == 2 && ws.columnCount[1] == 1)
        // The ends x0's bounds give x1 are its own: nothing moved.
        #expect(ws.xl[1] == 0 && ws.xu[1] == 10 && ws.statistics.boundsTightened == 0)
    }

    /// What the 1e8 limit compares: a coefficient the substitution writes, with the smallest
    /// and the largest entry of its row before. At the limit it is made, one above it is
    /// not, and a coefficient that is too small is refused as one that is too large; a
    /// number that is not finite refuses too. A refusal changes nothing.
    @Test func theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow() {
        func outcome(_ lp: CompiledLP) -> (PresolveWorkspace.DoubletonOutcome?, unchanged: Bool) {
            var ws = Self.doubletonWorkspace(lp)
            let before = Self.state(ws)
            guard let found = ws.doubleton(row: 0) else { return (nil, true) }
            var work = 0
            let result = ws.substitute(doubleton: found, work: &work)
            return (result, Self.state(ws) == before && ws.columnOverlay.isEmpty && ws.steps.isEmpty)
        }
        // 1 − (1e8 + 1) = −1e8 against entries of 1: at the limit.
        let atTheLimit = outcome(Self.substitutionModel(1e8 + 1, 1e8))
        #expect(atTheLimit.0 == .substituted && !atTheLimit.unchanged)
        // 1 − (1e8 + 2): one above.
        let above = outcome(Self.substitutionModel(1e8 + 2, 1e8))
        #expect(above.0 == .refused(.coefficientRatio(row: 1)) && above.unchanged)
        // (2e9 + 1) − 1e9·2 = 1 against entries of 1e9: too small, by the same ratio.
        let small = outcome(Self.substitutionModel(row1: [1e9, 2e9 + 1, 1e9]))
        #expect(small.0 == .refused(.coefficientRatio(row: 1)) && small.unchanged)
        // The same row with entries the leftover is not small against: made.
        let fine = outcome(Self.substitutionModel(row1: [1e9, 2e9 + 1e3, 1e9]))
        #expect(fine.0 == .substituted)
        // A cost whose constant overflows: x0 = 1e200 − 2·x1 with c0 = 1e200.
        let overflow = outcome(Self.substitutionModel(2, 1e200, c: [1e200, 1, 2]))
        #expect(overflow.0 == .refused(.notFinite) && overflow.unchanged)
    }

    /// The order of a pass. A chain is followed in one pass through the overlay:
    ///
    ///     row 0:  x0 + x1           = 4        x0 leaves (a tie: the lower index): x0 = 4 − x1
    ///     row 1:       x1 + x2      = 6        then x1 leaves: x1 = 6 − x2
    ///     row 2:  x0      + x2 + x3 ≤ 10   →   −x1 + x2 + x3 ≤ 6   →   2·x2 + x3 ≤ 12
    ///
    /// the second substitution reads the entry −1 that the first wrote for x1 in row 2,
    /// which the compiled column of x1 does not have. And a column that is in two
    /// doubleton equations leaves with one of them, after which the other is judged again.
    @Test func aPassTakesTheRowsInOrderAndFollowsAChainThroughTheOverlay() {
        let chain = denseLP(
            rows: [[1, 1, 0, 0], [0, 1, 1, 0], [1, 0, 1, 1]], rl: [4, 6, -inf], ru: [4, 6, 10], c: [1, 2, 3, 0],
            xl: [0, 0, 0, 0], xu: [10, 10, 10, 10])
        var ws = Self.doubletonWorkspace(chain)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, false, true] && ws.columnActive == [false, false, true, true])
        #expect(Self.activeEntries(ws, row: 2) == [[2, 2], [3, 1]] && ws.ru[2] == 12)
        #expect(ws.xl[2] == 2 && ws.xu[2] == 6 && ws.c[2] == 2 && ws.c0 == 10)
        #expect(ws.steps.count == 2)
        if ws.steps.count == 2, case .doubleton(let row0, let removed0, let kept0, let first) = ws.steps[0],
            case .doubleton(let row1, let removed1, let kept1, let second) = ws.steps[1]
        {
            #expect(row0 == 0 && removed0 == 0 && kept0 == 1 && row1 == 1 && removed1 == 1 && kept1 == 2)
            #expect(first.column == [Presolve.DoubletonEntry(row: 2, coefficient: 1)])
            #expect(!first.lowerFromRemoved && first.upperFromRemoved)
            // The entry as the working matrix had it, and the bounds x1 left with.
            #expect(second.column == [Presolve.DoubletonEntry(row: 2, coefficient: -1)], "\(second.column)")
            #expect(second.removedLower == 0 && second.removedUpper == 4 && second.cost == 1)
            #expect(second.lowerFromRemoved && second.upperFromRemoved)
        }
        let reduced = ws.assemble().reduced
        let hand = denseLP(rows: [[2, 1]], rl: [-inf], ru: [12], c: [2, 0], xl: [2, 0], xu: [6, 10], c0: 10)
        #expect(reduced.a.colStart == hand.a.colStart && reduced.a.rowIndex == hand.a.rowIndex)
        #expect(Self.bits(reduced.a.values) == Self.bits(hand.a.values))
        #expect(Self.bits(reduced.xl) == Self.bits(hand.xl) && Self.bits(reduced.xu) == Self.bits(hand.xu))
        #expect(Self.bits(reduced.c) == Self.bits(hand.c) && reduced.c0 == 10 && reduced.ru == [12])

        // x0 is in two doubleton equations: min 3·x0 + x1 + x2 with x0 + x1 = 4, x0 + x2 = 5.
        // Row 0 removes x1 (no other entry), then row 1 removes x0: 14 − x2 is left.
        let shared = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [4, 5], ru: [4, 5], c: [3, 1, 1], xl: [0, 0, 0], xu: [10, 3, 10])
        var two = Self.doubletonWorkspace(shared)
        #expect(two.doubletonEquations() == nil)
        #expect(two.rowActive == [false, false] && two.columnActive == [false, false, true])
        #expect(two.xl[2] == 1 && two.xu[2] == 4 && two.c[2] == -1 && two.c0 == 14)
        if two.steps.count == 2, case .doubleton(_, let removed0, let kept0, _) = two.steps[0],
            case .doubleton(_, let removed1, let kept1, let second) = two.steps[1]
        {
            #expect(removed0 == 1 && kept0 == 0 && removed1 == 0 && kept1 == 2)
            #expect(second.removedLower == 1 && second.removedUpper == 4 && second.cost == 2)
        } else {
            Issue.record("not two doubleton steps: \(two.steps)")
        }
    }

    /// The gate: the rule runs in the two modes that remove rows and columns, `.reduceMILP`
    /// and, since MPR-04.4 (when its duals and its basis were there), `.full`, and only
    /// when `rules` names it. Mode `.boundsOnly` removes nothing. (Until MPR-04.4 this was
    /// `theDoubletonRuleRunsInModeReduceMILPAloneAndOnlyWhenNamed`, and pinned that mode
    /// `.full` does not run the rule whatever the rules.)
    @Test func theDoubletonRuleRunsInTheRemovingModesAndOnlyWhenNamed() {
        let lp = Self.substitutionModel()
        // The control: here it fires, in both modes.
        for mode in [Presolve.Mode.reduceMILP, .full] {
            var named = Self.overlayWorkspace(lp, mode: mode, rules: .milp)
            #expect(named.doubletonEquations() == nil)
            #expect(named.statistics.fired(.doubletonEquations) == 1, "\(mode)")
        }
        for (mode, rules) in [
            (Presolve.Mode.full, Rules.milp.subtracting(.doubletonEquations)), (.boundsOnly, .milp),
            (.reduceMILP, Rules.milp.subtracting(.doubletonEquations)), (.reduceMILP, .all),
        ] {
            var ws = Self.overlayWorkspace(lp, mode: mode, rules: rules)
            let before = Self.state(ws)
            #expect(ws.doubletonEquations() == nil)
            #expect(Self.state(ws) == before && ws.steps.isEmpty && ws.columnOverlay.isEmpty && !ws.changed, "\(mode)")
        }
    }

    /// The substitution against exact arithmetic, on 300 random models whose numbers are
    /// exact in doubles (entries of the equation ±1, ±2 or ±4, everything else whole): for
    /// every point with x_j = p − q·x_k, every other row has the activity it had, less the
    /// shift of its bounds, and the objective is the same number (D2, D3). Healthy data:
    /// the 1e8 limit refuses none of them.
    @Test func aSubstitutionKeepsEveryRowAndTheObjectiveOnRandomModels() {
        var generator = SeededGenerator(seed: 0x0D0B_1E70_0005)
        var substituted = 0
        var refused = 0
        var fill = 0
        var cancelled = 0
        var changedEntries = 0
        for trial in 0..<300 {
            let n = Int.random(in: 3...6, using: &generator)
            let m = Int.random(in: 2...5, using: &generator)
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            let powers: [Double] = [1, 2, 4, -1, -2, -4]
            rows[0][0] = powers[Int.random(in: 0..<6, using: &generator)]
            rows[0][1] = powers[Int.random(in: 0..<6, using: &generator)]
            for r in 1..<m {
                for j in 0..<n where Int.random(in: 0..<3, using: &generator) != 0 {
                    rows[r][j] = Double(Int.random(in: -9...9, using: &generator))
                }
            }
            let b = Double(Int.random(in: -8...8, using: &generator))
            var rl = [b]
            var ru = [b]
            for _ in 1..<m {
                let upper = Double(Int.random(in: 0...40, using: &generator))
                ru.append(upper)
                rl.append(Bool.random(using: &generator) ? -inf : upper - Double(Int.random(in: 1...40, using: &generator)))
            }
            let c = (0..<n).map { _ in Double(Int.random(in: -5...5, using: &generator)) }
            let lp = denseLP(
                rows: rows, rl: rl, ru: ru, c: c, xl: [Double](repeating: -20, count: n),
                xu: [Double](repeating: 20, count: n), c0: Double(Int.random(in: -5...5, using: &generator)))
            let before = Self.doubletonWorkspace(lp)
            var ws = before
            guard let found = ws.doubleton(row: 0) else {
                Issue.record("trial \(trial): no doubleton in \(rows)")
                continue
            }
            var work = 0
            switch ws.substitute(doubleton: found, work: &work) {
            case .substituted: substituted += 1
            case .refused(let why):
                refused += 1
                Issue.record("trial \(trial): refused, \(why), \(rows)")
                continue
            case .infeasible(let reason):
                Issue.record("trial \(trial): \(reason)")
                continue
            }
            let j = found.removed
            let k = found.kept
            for r in 1..<m where rows[r][j] != 0 {
                let after = Self.activeEntries(ws, row: r).first { Int($0[0]) == k }?[1]
                if rows[r][k] == 0 && after != nil { fill += 1 }
                if rows[r][k] != 0 && after == nil { cancelled += 1 }
                if rows[r][k] != 0, let after, after != rows[r][k] { changedEntries += 1 }
            }
            for _ in 0..<4 {
                // A point of the reduced problem's columns, and x_j from the equation.
                var x = (0..<n).map { _ in Double(Int.random(in: -8...8, using: &generator)) }
                x[j] = found.constant - found.ratio * x[k]
                #expect(rows[0][0] * x[0] + rows[0][1] * x[1] == b, "trial \(trial)")
                for r in 1..<m {
                    let was = zip(rows[r], x).reduce(0) { $0 + $1.0 * $1.1 }
                    let isNow = Self.activeEntries(ws, row: r).reduce(0) { $0 + $1[1] * x[Int($1[0])] }
                    #expect(was - before.ru[r] == isNow - ws.ru[r], "trial \(trial), row \(r): \(rows), x \(x)")
                    if before.rl[r] > -inf {
                        #expect(was - before.rl[r] == isNow - ws.rl[r], "trial \(trial), row \(r), the lower side")
                    } else {
                        #expect(ws.rl[r] == -inf)
                    }
                }
                let valueWas = zip(c, x).reduce(lp.c0) { $0 + $1.0 * $1.1 }
                var valueIsNow = ws.c0
                for column in 0..<n where ws.columnActive[column] { valueIsNow += ws.c[column] * x[column] }
                #expect(valueWas == valueIsNow, "trial \(trial): \(rows), c \(c), x \(x)")
            }
        }
        print(
            "MPR-03.5 random models: \(substituted) substituted, \(refused) refused; other rows: \(fill) with fill,"
                + " \(cancelled) with a cancellation, \(changedEntries) with a changed entry")
        #expect(substituted == 300 && refused == 0)
        #expect(fill > 20 && cancelled > 0 && changedEntries > 20, "\(fill) \(cancelled) \(changedEntries)")
    }

    /// The work limit of a pass: 300 equations x0 + t_i = 4 whose substitutions each write
    /// fill into the long column of x0 (a row t_i + x1 ≤ 10 each). One pass stops taking
    /// rows once it has read 20 entries per stored entry and 10,000; the rows it took are
    /// the first ones, and the passes that follow take the rest.
    @Test func aPassOfDoubletonsStopsAtItsWorkLimit() {
        let count = 300
        var rows: [[Double]] = []
        for i in 0..<count {
            var row = [Double](repeating: 0, count: count + 2)
            row[0] = 1
            row[2 + i] = 1
            rows.append(row)
        }
        for i in 0..<count {
            var row = [Double](repeating: 0, count: count + 2)
            row[1] = 1
            row[2 + i] = 1
            rows.append(row)
        }
        let lp = denseLP(
            rows: rows, rl: [Double](repeating: 4, count: count) + [Double](repeating: -inf, count: count),
            ru: [Double](repeating: 4, count: count) + [Double](repeating: 10, count: count),
            c: [Double](repeating: 1, count: count + 2), xl: [Double](repeating: 0, count: count + 2),
            xu: [Double](repeating: 10, count: count + 2))
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.doubletonEquations() == nil)
        let first = ws.statistics.fired(.doubletonEquations)
        #expect(first > 0 && first < count, "\(first)")
        #expect(ws.rowActive[..<count].firstIndex(of: true) == first, "the rows taken are the first \(first)")
        #expect(!ws.rowActive[..<first].contains(true) && !ws.rowActive[first..<count].contains(false))
        var passes = 1
        while ws.statistics.fired(.doubletonEquations) < count && passes < 20 {
            let had = ws.statistics.fired(.doubletonEquations)
            #expect(ws.doubletonEquations() == nil)
            passes += 1
            if ws.statistics.fired(.doubletonEquations) == had { break }
        }
        print("MPR-03.5 work limit: \(first) of \(count) rows in the first pass, all in \(passes) passes")
        #expect(ws.statistics.fired(.doubletonEquations) == count && passes > 1)
        // Every row t_i + x1 ≤ 10 is now −x0 + x1 ≤ 6 (the row view: the compiled entry of
        // x1 first, then the fill).
        #expect(Self.activeEntries(ws, row: count) == [[1, 1], [0, -1]] && ws.ru[count] == 6)
        #expect(Self.activeEntries(ws, row: 2 * count - 1) == [[1, 1], [0, -1]] && ws.ru[2 * count - 1] == 6)
    }

    /// The duals and the basis of this step are MPR-04's (built since: rows MPR-04.1 to
    /// MPR-04.3, tested in `PresolveTests+Doubleton.swift`). What stays pinned here is that
    /// the functions keep the model's shape and do not stop on the step in mode
    /// `.reduceMILP`: m duals; n + m statuses with m of them basic and the logical of the
    /// removed equation `.fixed`; a result of that mode owes neither (`hasDualPostsolve`).
    @Test func theDualSideOfADoubletonKeepsTheModelsShape() {
        var ws = Self.doubletonWorkspace(Self.substitutionModel())
        #expect(ws.doubletonEquations() == nil)
        let pre = ws.assemble()
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.hasDualPostsolve == false)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 2)
        let duals = pre.expandDual([1, 2])
        // MPR-04.1: the removed equation has its dual since then, and no longer the 0 that
        // was pinned here (`duals.first == 0`); the tests of the value are in
        // `PresolveTests+Doubleton.swift`. The shape stays pinned.
        #expect(duals.count == 3, "\(duals)")
        let basis = pre.expandBasis(.allLogical(for: pre.reduced))
        #expect(basis.status.count == 6 && basis.status.filter { $0 == .basic }.count == 3, "\(basis.status)")
        // MPR-04.3: which of the two columns is basic is decided since then. The all-logical
        // basis has x1 on its lower end 1, which the upper bound of x0 made: x1 comes back
        // basic and x0 on its upper bound (the placeholder pinned here had x0 basic).
        #expect(
            basis.status.count == 6 && basis.status[0] == .atUpper && basis.status[1] == .basic
                && basis.status[3] == .fixed,
            "\(basis.status)")
        #expect(pre.reduceBasis(basis).status.count == 4)
    }
}

// MARK: - MPR-03.6: the primal postsolve

extension PresolveMILPTests {
    /// The presolve of mode `.reduceMILP` under `rules`.
    static func reduceMILP(_ lp: CompiledLP, rules: Rules) -> Presolve {
        Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
    }

    /// Whether `x` violates no bound and no row of `lp`, by nothing at all.
    static func holdsExactly(_ lp: CompiledLP, at x: [Double]) -> Bool {
        let violation = lp.maxViolation(at: x)
        return violation.bounds == 0 && violation.rows == 0
    }

    /// A model with a point it holds at, for `doubletonsExpandToSatisfyTheirRow`: 4 to 7
    /// columns, 3 to 5 rows, whole coefficients. Row 0 is an equation over columns 0 and 1
    /// (two continuous columns, a continuous and an integer one, or two integer columns
    /// with the entry ±1 for column 0); row 1 is, in half of the models, a second equation
    /// over columns 1 and 2 (a chain); the other rows have 2 to 4 entries and bounds the
    /// point is inside or on. The point has whole values on the integer columns and
    /// quarters on the others; every box holds it, some sides are infinite.
    static func doubletonRoundTripModel(seed: UInt64) -> (lp: CompiledLP, point: [Double]) {
        var generator = SeededGenerator(seed: seed)
        let n = Int.random(in: 4...7, using: &generator)
        let m = Int.random(in: 3...5, using: &generator)
        let kind = Int.random(in: 0..<4, using: &generator)
        var integer: [Int32] = kind == 2 ? [1] : (kind == 3 ? [0, 1] : [])
        for j in 2..<n where Int.random(in: 0..<3, using: &generator) == 0 { integer.append(Int32(j)) }
        func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &generator)) }
        func signed(_ range: ClosedRange<Int>) -> Double { whole(range) * (Bool.random(using: &generator) ? 1 : -1) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        rows[0][0] = kind == 3 ? signed(1...1) : signed(1...9)
        rows[0][1] = signed(1...9)
        var equations: Set<Int> = [0]
        let chain = Bool.random(using: &generator)
        if chain {
            rows[1][1] = signed(1...9)
            rows[1][2] = integer.contains(2) ? signed(1...1) : signed(1...9)
            equations.insert(1)
        }
        for r in (chain ? 2 : 1)..<m {
            for _ in 0..<Int.random(in: 2...4, using: &generator) {
                rows[r][Int.random(in: 0..<n, using: &generator)] = signed(1...9)
            }
            if Int.random(in: 0..<6, using: &generator) == 0 { equations.insert(r) }
        }
        var point: [Double] = []
        for j in 0..<n {
            point.append(integer.contains(Int32(j)) ? whole(-8...8) : whole(-32...32) / 4)
        }
        var rl: [Double] = []
        var ru: [Double] = []
        for r in 0..<m {
            let activity = zip(rows[r], point).reduce(0) { $0 + $1.0 * $1.1 }
            if equations.contains(r) {
                rl.append(activity)
                ru.append(activity)
            } else {
                ru.append(activity + whole(0...5))
                rl.append(Bool.random(using: &generator) ? -inf : activity - whole(0...5))
            }
        }
        var xl: [Double] = []
        var xu: [Double] = []
        for j in 0..<n {
            let free = !integer.contains(Int32(j)) && Int.random(in: 0..<4, using: &generator) == 0
            xl.append(free && Bool.random(using: &generator) ? -inf : (point[j] - whole(1...20)).rounded(.down))
            xu.append(free && xl[j] > -inf ? inf : (point[j] + whole(1...20)).rounded(.up))
        }
        let c = (0..<n).map { _ in signed(0...5) }
        let lp = denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, c0: signed(0...5),
            sense: Bool.random(using: &generator) ? .minimize : .maximize, integer: integer.sorted())
        return (lp, point)
    }

    /// The row of the specification, on 100 hand-seeded models (seeds 1 to 100) under the
    /// doubleton rule alone: the rule fires on each; the model's point, reduced
    /// (`reducePrimal` drops the removed columns), is a point of the reduced problem; and
    /// expanded again it is the point, the model's rows and bounds hold to an absolute
    /// 1e-9 (`maxViolation`), and the objective of the reduced point in the reduced
    /// problem is the objective of the expanded point in the model to an absolute 1e-9.
    @Test func doubletonsExpandToSatisfyTheirRow() {
        var fired = 0
        var worstViolation = 0.0
        var worstObjective = 0.0
        var worstPoint = 0.0
        var worstReduced = 0.0
        for seed in 1...100 {
            let (lp, point) = Self.doubletonRoundTripModel(seed: UInt64(seed))
            #expect(Self.holdsExactly(lp, at: point), "seed \(seed): the model's own point")
            let pre = Self.reduceMILP(lp, rules: [.doubletonEquations])
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let count = pre.statistics.fired(.doubletonEquations)
            #expect(count >= 1, "seed \(seed): the rule did not fire")
            #expect(pre.reduced.n == lp.n - count && pre.reduced.m == lp.m - count, "seed \(seed)")
            fired += count
            let reduced = pre.reducePrimal(point)
            #expect(reduced == pre.columnOrigin.map { point[Int($0)] }, "seed \(seed)")
            let inReduced = pre.reduced.maxViolation(at: reduced)
            worstReduced = max(worstReduced, inReduced.bounds, inReduced.rows)
            #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "seed \(seed): \(inReduced)")
            let back = pre.expandPrimal(reduced)
            let violation = lp.maxViolation(at: back)
            worstViolation = max(worstViolation, violation.bounds, violation.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation), \(back)")
            let objective = abs(lp.objective(at: back) - pre.reduced.objective(at: reduced))
            worstObjective = max(worstObjective, objective)
            #expect(objective <= 1e-9, "seed \(seed): \(lp.objective(at: back)) and \(pre.reduced.objective(at: reduced))")
            for j in 0..<lp.n {
                worstPoint = max(worstPoint, abs(back[j] - point[j]))
                #expect(abs(back[j] - point[j]) <= 1e-9, "seed \(seed), column \(j): \(back[j]), \(point[j])")
            }
        }
        print(
            "MPR-03.6 doubletonsExpandToSatisfyTheirRow: \(fired) doubletons on 100 models; largest violation "
                + "\(worstViolation) (reduced point in the reduced problem \(worstReduced)), objective difference "
                + "\(worstObjective), distance from the point \(worstPoint)")
        #expect(fired >= 100)
    }

    /// The value by hand. A continuous column takes `(b − a_k·x_k) / a_j` with the row's own
    /// numbers, not `p − q·x_k` with the rounded ones; two integer columns take the whole
    /// `p̂ − q̂·x_k`; a chain is undone last step first; a ray moves the removed column by
    /// `−q` times its partner's direction; `reducePrimal` drops the removed column.
    @Test func aDoubletonIsUndoneByItsEquation() {
        func presolved(_ lp: CompiledLP) -> Presolve {
            var ws = Self.doubletonWorkspace(lp)
            #expect(ws.doubletonEquations() == nil)
            return ws.assemble()
        }
        // `D5_example`: x0 = 4 − 2·x1.
        let hand = presolved(Self.substitutionModel())
        #expect(hand.expandPrimal([1.5, 0]) == [1, 1.5, 0])
        #expect(hand.expandPrimal([2, 3]) == [0, 2, 3])
        #expect(hand.reducePrimal([1, 1.5, 0]) == [1.5, 0])
        #expect(hand.expandPrimalRay([1, 0]) == [-2, 1, 0])
        #expect(hand.expandPrimalRay([0, 1]) == [0, 0, 1])

        // 3·x0 + 5·x1 = 2 at x1 = 1/4: (2 − 5/4) / 3 is 0.25 exactly; with p = fl(2/3) and
        // q = fl(5/3) the same point comes out as 0.24999999999999994.
        let thirds = presolved(Self.pairModel(3, 5, 2))
        #expect((2.0 / 3).addingProduct(-(5.0 / 3), 0.25) != 0.25)
        #expect(thirds.expandPrimal([0.25]) == [0.25, 0.25])

        // Two integer columns with a ratio that is whole within the tolerance:
        // x0 + 2.0000000004·x1 = 4 was substituted as x0 = 4 − 2·x1, and is undone so.
        let integral = presolved(Self.pairModel(1, 2.0000000004, 4, integer: [0, 1]))
        let whole = integral.expandPrimal([1])
        #expect(whole == [2, 1], "\(whole)")
        let miss = Self.pairModel(1, 2.0000000004, 4, integer: [0, 1]).maxViolation(at: whole).rows
        #expect(miss > 0 && miss <= 1e-7, "\(miss)")

        // The chain x0 = 4 − x1, x1 = 6 − x2: x1 first, then x0 from it.
        let chain = presolved(
            denseLP(
                rows: [[1, 1, 0, 0], [0, 1, 1, 0], [1, 0, 1, 1]], rl: [4, 6, -inf], ru: [4, 6, 10], c: [1, 2, 3, 0],
                xl: [0, 0, 0, 0], xu: [10, 10, 10, 10]))
        #expect(chain.expandPrimal([3, 1]) == [1, 3, 3, 1])
        #expect(chain.expandPrimalRay([1, 0]) == [1, -1, 1, 0])
        #expect(chain.reducePrimal([1, 3, 3, 1]) == [3, 1])
    }

    /// A column that P6 or P5 takes from a row a doubleton equation has rewritten is undone
    /// from the row as it was then, not from the compiled row.
    ///
    ///     row 0:  x0 + 2·x1           = 4      x0 = 4 − 2·x1 leaves
    ///     row 1:  x0        + x2 + f  = 10     →  −2·x1 + x2 + f = 6
    ///     row 2:        x1  + x2      ≤ 8
    ///
    /// Then f leaves with row 1, as a free column singleton (f = 6 + 2·x1 − x2) or as a
    /// slack (the row becomes a range). The compiled row 1 has no entry of x1.
    @Test func aColumnTakenFromARewrittenRowIsUndoneFromTheRowAsItWas() {
        func model(_ lower: Double, _ upper: Double, cost: Double, x2Upper: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 2, 0, 0], [1, 0, 1, 1], [0, 1, 1, 0]], rl: [4, 10, -inf], ru: [4, 10, 8], c: [0, 0, 0, cost],
                xl: [0, 0, 0, lower], xu: [2, 5, x2Upper, upper])
        }
        // P6, a free column, and one whose bounds its row implies: f in [4.5, 100], and
        // over x1 in [1, 2], x2 in [0, 3] the rewritten row gives f in [5, 10]. (The
        // compiled row without x0 would give 6 − x2 in [3, 6], which 4.5 is not below.)
        for (lower, upper) in [(-inf, inf), (4.5, 100.0)] {
            let lp = model(lower, upper, cost: 1, x2Upper: 3)
            var ws = Self.doubletonWorkspace(lp)
            #expect(ws.doubletonEquations() == nil)
            ws.freeColumnSingletons()
            #expect(ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.freeColumnSingletons) == 1)
            #expect(ws.impliedFreePromisesHold(), "f in [\(lower), \(upper)]")
            let pre = ws.assemble()
            #expect(pre.columnOrigin == [1, 2])
            let back = pre.expandPrimal([1.5, 2])
            #expect(back == [1, 1.5, 2, 7], "\(back)")
            #expect(Self.holdsExactly(lp, at: back))
        }
        // P5: the slack s in [0, 5] of the equation, taken after the doubleton and before.
        for slackFirst in [false, true] {
            let lp = model(0, 5, cost: 0, x2Upper: 10)
            var ws = Self.doubletonWorkspace(lp)
            if slackFirst { #expect(ws.slackColumns() == nil) }
            #expect(ws.doubletonEquations() == nil)
            if !slackFirst { #expect(ws.slackColumns() == nil) }
            #expect(ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.slackColumns) == 1)
            // The row as a range of what is left: 1 ≤ −2·x1 + x2 ≤ 6.
            #expect(Self.activeEntries(ws, row: 1) == [[2, 1], [1, -2]] && ws.rl[1] == 1 && ws.ru[1] == 6)
            let pre = ws.assemble()
            let back = pre.expandPrimal([1.5, 5])
            #expect(back == [1, 1.5, 5, 4], "slack first \(slackFirst): \(back)")
            #expect(Self.holdsExactly(lp, at: back), "slack first \(slackFirst)")
        }
    }

    /// The reduced problem has the model's optimum (D5), by enumeration on 100 small
    /// pure-integer models (3 to 5 columns in [0, 3], an equation ±x0 + a·x1 = b and 1 to
    /// 3 other rows, feasible by a planted point; half of them maximize): under the
    /// doubleton rule alone and beside the rules of v0.1, the optimum of the reduced
    /// problem is the model's, and its optimal point, expanded, is a whole point of the
    /// model with that objective.
    @Test func theReducedProblemHasTheModelsOptimumOnSmallIntegerModels() {
        var firedAlone = 0
        var firedBeside = 0
        var solved = 0
        for seed in 1...100 {
            var generator = SeededGenerator(seed: 0x0D0B_0006 &+ UInt64(seed))
            let n = Int.random(in: 3...5, using: &generator)
            let m = Int.random(in: 2...4, using: &generator)
            func whole(_ range: ClosedRange<Int>) -> Double { Double(Int.random(in: range, using: &generator)) }
            func signed(_ range: ClosedRange<Int>) -> Double { whole(range) * (Bool.random(using: &generator) ? 1 : -1) }
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            rows[0][0] = signed(1...1)
            rows[0][1] = signed(1...3)
            for r in 1..<m {
                for _ in 0..<Int.random(in: 2...3, using: &generator) {
                    rows[r][Int.random(in: 0..<n, using: &generator)] = signed(1...3)
                }
            }
            let point = (0..<n).map { _ in whole(0...3) }
            var rl: [Double] = []
            var ru: [Double] = []
            for r in 0..<m {
                let activity = zip(rows[r], point).reduce(0) { $0 + $1.0 * $1.1 }
                ru.append(r == 0 ? activity : activity + whole(0...2))
                rl.append(r == 0 ? activity : (Bool.random(using: &generator) ? -inf : activity - whole(0...2)))
            }
            let lp = denseLP(
                rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in signed(0...4) },
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n), c0: signed(0...3),
                sense: seed % 2 == 0 ? .minimize : .maximize, integer: (0..<n).map { Int32($0) })
            guard let before = IntegerEnumeration.optimum(of: lp) else {
                Issue.record("seed \(seed): the model has its planted point and no optimum")
                continue
            }
            for (index, rules) in [Rules.doubletonEquations, Rules.v01.union(.doubletonEquations)].enumerated() {
                let pre = Self.reduceMILP(lp, rules: rules)
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("seed \(seed), rules \(index): infeasible, \(reason)")
                    continue
                }
                let count = pre.statistics.fired(.doubletonEquations)
                if index == 0 {
                    firedAlone += count
                    #expect(count >= 1, "seed \(seed): the rule did not fire")
                } else {
                    firedBeside += count
                }
                var after: (objective: Double, point: [Double])?
                if pre.reduced.n == 0 {
                    solved += 1
                    after = (pre.reduced.objective(at: []), [])
                } else {
                    after = IntegerEnumeration.optimum(of: pre.reduced)
                }
                guard let after else {
                    Issue.record("seed \(seed), rules \(index): the reduced problem has no point")
                    continue
                }
                #expect(abs(after.objective - before.objective) <= 1e-9, "seed \(seed), rules \(index): \(after.objective), \(before.objective)")
                let back = pre.expandPrimal(after.point)
                #expect(Self.holdsExactly(lp, at: back), "seed \(seed), rules \(index): \(back)")
                #expect(back == back.map { $0.rounded() }, "seed \(seed), rules \(index): \(back)")
                #expect(abs(lp.objective(at: back) - before.objective) <= 1e-9, "seed \(seed), rules \(index): \(back)")
            }
        }
        print(
            "MPR-03.6 optimum by enumeration: \(firedAlone) doubletons under the rule alone, \(firedBeside) beside"
                + " the rules of v0.1; \(solved) runs left no column")
        #expect(firedAlone >= 100 && firedBeside > 0)
    }

    /// The rule in the pass. A whole run of mode `.reduceMILP` under `Rules.milp` takes the
    /// doubleton of `D5_example` with its second row at 3 in place of 10 (at 10 that row
    /// cannot bind, P2 removes it, and x0 is then a column singleton that P6 takes with the
    /// equation), and gives the model's optimum back, (0, 2, 0) with the objective 7. Its
    /// place is after P6: an equation of a free column singleton and one
    /// other column is P6's (the doubleton rule would have taken the same column had it
    /// come first). And the modes that are not `.reduceMILP` do under `Rules.milp` what
    /// they do under `Rules.all`, bit for bit.
    @Test func theDoubletonRuleRunsInThePassAfterP6() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [0, 1, -1]], rl: [4, -inf, -3], ru: [4, 3, inf], c: [3, 1, 2],
            xl: [0, 0, 0], xu: [2, 5, inf], c0: 5)
        let pre = Self.reduceMILP(lp, rules: .milp)
        #expect(pre.statistics.fired(.doubletonEquations) == 1, "\(pre.statistics)")
        #expect(!pre.columnOrigin.contains(0) && !pre.rowOrigin.contains(0))
        // What is left has x1 at 2 and x2 at 0 as its best point, whatever the other rules
        // removed of it.
        var best: [Double] = []
        for origin in pre.columnOrigin { best.append(origin == 1 ? 2 : 0) }
        let back = pre.expandPrimal(best)
        #expect(back == [0, 2, 0], "\(back)")
        #expect(lp.objective(at: back) == 7 && pre.reduced.objective(at: best) == 7)
        #expect(pre.hasDualPostsolve == false)

        // f + 2·x1 = 4 with f free and in no other row: P6 takes f and the row.
        let free = denseLP(
            rows: [[1, 2, 0], [0, 1, 1]], rl: [4, -inf], ru: [4, 8], c: [1, 1, 1], xl: [-inf, 0, 0], xu: [inf, 5, 5])
        let order = Self.reduceMILP(free, rules: [.freeColumnSingletons, .doubletonEquations])
        #expect(order.statistics.fired(.freeColumnSingletons) == 1 && order.statistics.fired(.doubletonEquations) == 0)
        // The control: without P6 the doubleton rule takes the same column.
        let alone = Self.reduceMILP(free, rules: [.doubletonEquations])
        #expect(alone.statistics.fired(.doubletonEquations) == 1 && !alone.columnOrigin.contains(0))

        // The search's default root presolve: as before. A linear program too where the
        // rules do not name the member; where they do, mode `.full` runs the rule since
        // MPR-04.4 (until then this loop pinned that `.full` under `Rules.milp` gives the
        // bits of `.full` under `Rules.all`, and that the rule fires 0 times there).
        for model in [lp, free, Self.pairModel(3, 5, 2, others0: 2, others1: 3)] {
            let named = Presolve.run(model, mode: .boundsOnly, options: .init(rules: .milp))
            let plain = Presolve.run(model, mode: .boundsOnly, options: .init(rules: .all))
            #expect(Self.sameBits(named, plain), "boundsOnly")
            #expect(named.statistics.fired(.doubletonEquations) == 0)
            let unnamed = Presolve.run(
                model, mode: .full, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
            #expect(unnamed.statistics.fired(.doubletonEquations) == 0)
        }
        #expect(Presolve.run(lp, mode: .full, options: .init(rules: .milp)).statistics.fired(.doubletonEquations) == 1)
    }
}

// MARK: - MPR-03.6, as the session decided: the twins with the rule on
//
// With the rule in the pass of mode `.reduceMILP`, six tests of before pinned what
// `Rules.milp` leaves without it. By the session's decision each of them names the rule set
// without the member `.doubletonEquations` (a comment at each edit says so) and keeps its
// number and its assertions. The tests here are their twins with the rule on, measured on
// the code of step MPR-03.6.

extension PresolveMILPTests {
    /// The twin of `aLinearProgramIsNotAskedForWholeValues`: its fingerprint of the 50
    /// planted linear programs (mode `.full` under `.all` and mode `.reduceMILP` under
    /// `Rules.milp`: the steps and removed values of the passes and the reduced problem)
    /// with the rule on. The rule fires 15 times, on 12 of the 50. Mode `.full` gives the
    /// same bits and the same steps with the member named and without.
    @Test func theFingerprintOfTheLinearProgramsWithTheDoubletonRule() {
        #expect(Rules.milp.subtracting(.doubletonEquations) == Rules.all)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        // The same fingerprint behind the reading of rule P8 that was the default until
        // 2026-12-25, `.acceptedInsideRange`, and on how many of the 100 runs the two differ.
        var hashInsideRange: UInt64 = 0xcbf2_9ce4_8422_2325
        var runsThatDiffer = 0
        var firedOn = 0
        var fired = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp)] {
                let steps = Self.stepsAfterThePasses(lp, mode: mode, rules: rules)
                Self.fingerprint(steps, into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                Self.fingerprint(
                    "\(pre.outcome) \(pre.columnOrigin) \(pre.rowOrigin) \(Self.bits(pre.reduced.xl)) \(Self.bits(pre.reduced.xu)) \(Self.bits(pre.reduced.rl)) \(Self.bits(pre.reduced.ru)) \(Self.bits(pre.reduced.c)) \(pre.reduced.c0.bitPattern)",
                    into: &hash)
                let stepsInside = Self.stepsAfterThePasses(lp, mode: mode, rules: rules, near: .acceptedInsideRange)
                Self.fingerprint(stepsInside, into: &hashInsideRange)
                let inside = Presolve.run(lp, mode: mode, options: .init(rules: rules, nearDuplicateColumns: .acceptedInsideRange))
                Self.fingerprint(
                    "\(inside.outcome) \(inside.columnOrigin) \(inside.rowOrigin) \(Self.bits(inside.reduced.xl)) \(Self.bits(inside.reduced.xu)) \(Self.bits(inside.reduced.rl)) \(Self.bits(inside.reduced.ru)) \(Self.bits(inside.reduced.c)) \(inside.reduced.c0.bitPattern)",
                    into: &hashInsideRange)
                if steps != stepsInside || !Self.sameBits(pre, inside) { runsThatDiffer += 1 }
            }
            // MPR-04.4: mode `.full` runs the rule since then where the rules name it (until
            // then these two expectations pinned the bits and the steps of the default for
            // mode `.full` under `Rules.milp`). What stays: without the member, the default.
            let withoutTheMember = Rules.milp.subtracting(.doubletonEquations)
            let fullWithoutTheMember = Presolve.run(lp, mode: .full, options: .init(rules: withoutTheMember))
            #expect(Self.sameBits(fullWithoutTheMember, Presolve.run(lp, mode: .full)), "seed \(seed): mode .full")
            #expect(
                Self.stepsAfterThePasses(lp, mode: .full, rules: withoutTheMember)
                    == Self.stepsAfterThePasses(lp, mode: .full, rules: .all),
                "seed \(seed): the steps of mode .full")
            let count = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp)).statistics.fired(.doubletonEquations)
            fired += count
            if count > 0 { firedOn += 1 }
        }
        print(
            "MPR-03.6 the fingerprint of the 50 planted LPs with the rule is \(hash); the rule fires \(fired) times, on"
                + " \(firedOn) of the 50")
        // MPR-04.3: the fingerprint holds the steps, and the record of a doubleton step has four
        // more fields since that step (the box of the kept column before and after the step);
        // before it was 7_231_215_727_735_192_011.
        // Repair of items 76 (a) to (c) and 78 (b): which of two continuous columns leaves, and
        // where a rounded end lies, are decided by what the removed column misses; the rule
        // fires as often as before. Before it the fingerprint was
        // 6_939_562_983_181_824_492.
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // The sixteenth is on model 15: the upper end of x_18, 1.1e-16 before, is 0 now, as
        // its row gives it; the column is fixed there and leaves, and a row of two is left.
        // Before it the fingerprint was 13_004_120_078_540_106_801, and the rule fired 15 times.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 7_645_831_423_273_865_893.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): rule
        // M1 reads the end of a column from the other columns of its row at the ends they were
        // moved out from, not at their working bounds, and in mode `.reduceMILP` that end is
        // where a rule puts a column that it fixes. On two of the 50 planted LPs three numbers of
        // the reduced problem and the values of ten expanded columns move, the rule firing as often,
        // by no more than 1e-14 of the larger of 1 and their size; no outcome and no structure
        // changes, and the runs of mode `.full` give the bits they gave. With the old reading
        // the number is the old one.
        // Before it the fingerprint was 6_375_635_528_147_486_939.
        // Repair of 2026-12-24 (finding C of the closing review of PRE-15): no column is recorded as
        // improving forever for a cost that is no more than what was rounded in its numbers.
        // The planted problems 15, 22, 37 and 46 had such a record; every other line is what it was.
        // Before it the fingerprint was 1_625_257_213_215_306_357.
        // §13.17 item 106 (2026-12-25): rule P8 leaves a near multiple of a column, and near costs
        // with it, to the engine by default. Behind the reading of before, `.acceptedInsideRange`,
        // the number is the old one, which the second line holds; the third says on how many of
        // the 100 runs the two readings give something else.
        // Before it the fingerprint was 16_050_820_296_474_285_822.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward. The rule fires as often as before, and the two readings
        // of rule P8 differ on as many runs.
        // Before it the fingerprints were 9_855_838_984_288_743_104 and 16_050_820_296_474_285_822.
        #expect(hash == 12_041_487_053_824_390_094, "the fingerprint with the rule is \(hash)")
        #expect(hashInsideRange == 5_725_806_287_567_443_230, "behind the reading of before it is \(hashInsideRange)")
        #expect(runsThatDiffer == 8, "\(runsThatDiffer) of 100 runs differ between the readings")
        #expect(fired == 16 && firedOn == 12, "the rule fires \(fired) times on \(firedOn)")
    }

    /// The twin of `theImpliedFreePromiseIsAskedInModeReduceMILP` and of
    /// `reduceMILPHasNoDualPostsolve`, which read `withdrawnAndFeasible(eps: 5e-8)` (a
    /// linear program) under `Rules.milp` without the member: the run keeps x0 and one row.
    /// What is left there is an equation of two columns: with the member the rule takes it,
    /// the last column has no row, and the run ends `.solved`, still without a dual
    /// postsolve. Its answer is the optimum: the two-column problem of the run without the
    /// member is solved here by its vertices, and the two expanded points have the same
    /// objective and violate nothing beyond the 1e-7 the model is feasible within.
    @Test func theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum() {
        let lp = Self.withdrawnAndFeasible(eps: 5e-8)
        let kept = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
        let solved = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(solved.outcome == .solved && solved.columnOrigin.isEmpty, "\(solved.outcome), columns \(solved.columnOrigin)")
        #expect(solved.statistics.fired(.doubletonEquations) == 1 && solved.statistics.fired(.freeColumnSingletons) == 0)
        #expect(!solved.hasDualPostsolve)
        let r = kept.reduced
        guard kept.outcome == .reduced, r.n == 2, r.m == 1, solved.outcome == .solved else {
            Issue.record("the run without the member (\(kept.outcome)) leaves \(r.m) rows and \(r.n) columns, not the equation of two")
            return
        }
        var a = [0.0, 0.0]
        for p in r.aT.range(ofColumn: 0) { a[Int(r.aT.rowIndex[p])] = r.aT.values[p] }
        #expect(a[0] != 0 && a[1] != 0 && r.rl[0] == r.ru[0], "\(a), [\(r.rl[0]), \(r.ru[0])]")
        // The vertices of `min c·x, a0·x0 + a1·x1 = b` over the box: a column at a bound.
        var best: (value: Double, point: [Double])?
        for j in 0..<2 {
            let other = 1 - j
            for bound in [r.xl[j], r.xu[j]] where bound.isFinite {
                let rest = (r.rl[0] - a[j] * bound) / a[other]
                guard rest >= r.xl[other] - 1e-9 && rest <= r.xu[other] + 1e-9 else { continue }
                var point = [0.0, 0.0]
                point[j] = bound
                point[other] = rest
                let value = r.c[0] * point[0] + r.c[1] * point[1]
                if let current = best, current.value <= value { continue }
                best = (value, point)
            }
        }
        guard let best else {
            Issue.record("the two-column problem has no vertex")
            return
        }
        let reference = kept.expandPrimal(best.point)
        let answer = solved.expandPrimal([])
        let violation = lp.maxViolation(at: answer)
        let referenceViolation = lp.maxViolation(at: reference)
        #expect(violation.bounds <= 1e-7 && violation.rows <= 1e-7, "with the rule: \(violation)")
        #expect(referenceViolation.bounds <= 1e-7 && referenceViolation.rows <= 1e-7, "without: \(referenceViolation)")
        let value = lp.internalObjective(at: answer)
        let referenceValue = lp.internalObjective(at: reference)
        #expect(abs(value - referenceValue) <= 1e-9 * max(1, abs(referenceValue)), "\(value) against \(referenceValue)")
        print(
            "MPR-03.6 the model of the withdrawn promise: \(answer) with the rule (violation \(violation)), \(reference)"
                + " without it and solved by hand (violation \(referenceViolation)); objectives \(value) and \(referenceValue)")
    }

    /// The twin of `ProbingTests.aRunWithoutProbingIsWhatItWasBeforeTheGroup`: its
    /// fingerprint of everything a result shows (420 models, four runs, one of them mode
    /// `.reduceMILP` under `Rules.milp`), computed as it computes it, with the rule on. The
    /// rule fires on 35 of the 420 models.
    @Test func theFingerprintOfProbingsFamiliesWithTheDoubletonRule() {
        let runs: [(String, Presolve.Mode, Rules)] = [
            ("reduceMILP/milp", .reduceMILP, .milp), ("reduceMILP/all", .reduceMILP, .all),
            ("full/milp", .full, .milp), ("boundsOnly/milp", .boundsOnly, .milp),
        ]
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var hashInsideRange: UInt64 = 0xcbf2_9ce4_8422_2325
        var linesThatDiffer = 0
        var lines = 0
        var models = 0
        var firedOn = 0
        for (name, lp) in ReviewMPR01Support.fingerprintFamilies(lps: 40, mixed: 300) {
            for (label, mode, rules) in runs {
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(pre))\n", into: &hash)
                // The same line behind the reading of rule P8 that was the default until
                // 2026-12-25, `.acceptedInsideRange` (§13.17 item 106).
                let inside = Presolve.run(
                    lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows), nearDuplicateColumns: .acceptedInsideRange))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(inside))\n", into: &hashInsideRange)
                if ProbingTests.whole(pre) != ProbingTests.whole(inside) { linesThatDiffer += 1 }
                lines += 1
                if label == "reduceMILP/milp" && pre.statistics.fired(.doubletonEquations) > 0 { firedOn += 1 }
            }
            models += 1
        }
        print("MPR-03.6 the fingerprint of probing's families with the rule is \(hash); the rule fires on \(firedOn) of \(models)")
        #expect(lines == 1680 && models == 420)
        // MPR-04.4: one of the four runs is mode `.full` under `Rules.milp`, which takes doubleton
        // equations since this step; after MPR-04.3 the fingerprint was 4_615_897_507_325_415_909 (before
        // MPR-04.1: 8_011_931_385_887_005_692).
        // Repair of items 76 (a) to (c) and 78 (b): which of two continuous columns leaves, and
        // where a rounded end lies, are decided by what the removed column misses; the rule
        // fires as often as before. Before it the fingerprint was
        // 2_587_854_365_497_848_971.
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // Before it the fingerprint was 15_627_304_013_500_684_856.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 2_091_182_572_832_140_879.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in
        // mode `.boundsOnly` the engine gets the end of a continuous column as it was computed and
        // no longer that end moved outward, and rule M1 reads the end of a column from the other
        // columns of its row at the ends they were moved out from, which in mode `.reduceMILP` is
        // where a rule puts a column that it fixes. Model by model over the planted, mixed and
        // leaving families (`fingerprintFamilies(lps: 50, mixed: 300)`): the runs of mode `.full`
        // give the bits they gave; in mode `.boundsOnly` bounds of continuous columns move, each
        // by no more than 1.5e-14 of the larger of 1 and its size, and nothing else; in mode
        // `.reduceMILP` a side, a cost or the constant of the objective and a few expanded values
        // move on up to three of the planted models, by no more than 1e-14. No outcome and no
        // structure changes, and with both changes taken out the number is the old one.
        // Before it the fingerprint was 34_643_526_315_257_197.
        // Repair of 2026-12-24 (finding C of the closing review of PRE-15): no column is recorded as
        // improving forever for a cost that is no more than what was rounded in its numbers.
        // The planted problems 15, 22 and 37 (LP and MILP) had such a record; every other line is what it was.
        // Before it the fingerprint was 1_407_704_316_383_716_915.
        // §13.17 item 106 (2026-12-25): rule P8 leaves a near multiple of a column, and near costs
        // with it, to the engine by default. Behind the reading of before, `.acceptedInsideRange`,
        // the number is the old one, which the second line holds; the third says how many of the
        // 1680 lines are another line under the two readings.
        // Before it the fingerprint was 7_017_165_282_659_490_155.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward. The rule fires as often as before, and the two readings
        // of rule P8 differ on as many lines.
        // Before it the fingerprints were 10_438_927_013_596_968_295 and 7_017_165_282_659_490_155.
        #expect(hash == 4_296_720_008_025_087_306, "the fingerprint with the rule is \(hash)")
        #expect(hashInsideRange == 17_782_591_771_409_109_908, "behind the reading of before it is \(hashInsideRange)")
        #expect(linesThatDiffer == 21, "\(linesThatDiffer) of \(lines) lines differ between the readings")
        #expect(firedOn == 35, "the rule fires on \(firedOn) of the \(models)")
    }

    /// The twin of `CliqueTableTests.theRestOfAResultIsWhatItWasBeforeTheGroup`: its
    /// fingerprint of everything but the clique table (320 models, the five runs of
    /// `CliqueTableTests.runs`, two of them mode `.reduceMILP` with the whole of
    /// `Rules.milp`), computed as it computes it, with the rule on.
    @Test func theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule() {
        var models: [(String, CompiledLP)] = []
        for seed in 0..<UInt64(200) { models.append(("binary \(seed)", CliqueTableTests.binaryModel(seed))) }
        models += ReviewMPR01Support.fingerprintFamilies(lps: 10, mixed: 60)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        for (name, lp) in models {
            for (label, mode, rules) in CliqueTableTests.runs {
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(pre))\n", into: &hash)
                lines += 1
                #expect((pre.cliqueTable != nil) == (mode == .reduceMILP), "\(name), \(label)")
            }
        }
        print("MPR-03.6 the fingerprint of the clique table's families with the rule is \(hash)")
        #expect(lines == 1600)
        // MPR-04.4: one of the four runs is mode `.full` under `Rules.milp`, which takes doubleton
        // equations since this step; after MPR-04.3 the fingerprint was 15_633_766_152_334_128_073 (before
        // MPR-04.1: 13_392_836_802_720_092_125).
        // Repair of items 76 (a) to (c) and 78 (b): which of two continuous columns leaves, and
        // where a rounded end lies, are decided by what the removed column misses.
        // Before it the fingerprint was 537_309_761_245_288_596.
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // Binary model 141 is one of them for another reason: its run said "infeasible" and
        // hands the problem on now (`Presolve.verdict`: the contradiction, an integer column
        // between 1/3 and 1/2, stands behind a substitution of a continuous one, and
        // propagation over the rows as given does not show it); the search answers it. With
        // that verdict the fingerprint is 8_064_128_574_607_954_619.
        // Before it the fingerprint was 10_429_966_604_173_156_257.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 9_327_021_447_965_780_502.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in
        // mode `.boundsOnly` the engine gets the end of a continuous column as it was computed and
        // no longer that end moved outward, and rule M1 reads the end of a column from the other
        // columns of its row at the ends they were moved out from, which in mode `.reduceMILP` is
        // where a rule puts a column that it fixes. Model by model over the planted, mixed and
        // leaving families (`fingerprintFamilies(lps: 50, mixed: 300)`): the runs of mode `.full`
        // give the bits they gave; in mode `.boundsOnly` bounds of continuous columns move, each
        // by no more than 1.5e-14 of the larger of 1 and its size, and nothing else; in mode
        // `.reduceMILP` a side, a cost or the constant of the objective and a few expanded values
        // move on up to three of the planted models, by no more than 1e-14. No outcome and no
        // structure changes, and with both changes taken out the number is the old one.
        // Before it the fingerprint was 8_792_732_142_747_816_160.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward.
        // Before it the fingerprint was 1_941_551_225_119_268_422.
        #expect(hash == 3_632_339_522_255_764_268, "the fingerprint with the rule is \(hash)")
    }
}

// MARK: - MPR-03.6: probing beside the rule

extension PresolveMILPTests {
    /// What probing concludes at the fixed point of the passes, and where a conclusion of a
    /// run without the doubleton rule is in the state of a run with it.
    enum MixedProbing {
        typealias Substitutions = [Int: (kept: Int, constant: Double, ratio: Double)]

        struct Found {
            var fixings = 0
            var hullSides = 0
            var edges: [(Literal, Literal)] = []
            /// The columns whose bounds the conclusions and their propagation moved, with
            /// the bounds they end with.
            var tightened: [(column: Int, lower: Double, upper: Double)] = []
            var conclusions: Int { fixings + hullSides + edges.count }
        }

        enum Place { case substitution, bounds, open }

        /// What `probeAll()` concludes on the working problem of `ws`, by its own steps
        /// (`probingOrder()`, `assemble()`, a propagator, `Probing.probe` at 1 and at 0,
        /// `Probing.conclude`), with the edges in the columns of the model.
        static func found(_ ws: PresolveWorkspace) -> Found {
            var result = Found()
            let order = ws.probingOrder()
            guard !order.isEmpty else { return result }
            let working = ws.assemble()
            let problem = working.reduced
            let (product, overflow) = ws.probingWorkFactor.multipliedReportingOverflow(by: problem.nnz)
            let budget = overflow ? Int.max : product
            var propagator = LinearPropagator(problem, tolerances: .default)
            guard propagator.work < budget else { return result }
            guard case .consistent = propagator.propagate(workLimit: budget) else { return result }
            let base = propagator.trail.count
            let mask = problem.integerMask()
            var reducedIndex = [Int32](repeating: -1, count: ws.lp.n)
            for (k, origin) in working.columnOrigin.enumerated() { reducedIndex[Int(origin)] = Int32(k) }
            for j in order {
                guard propagator.work < budget else { break }
                let k = Int(reducedIndex[Int(j)])
                guard propagator.lower[k] == 0, propagator.upper[k] == 1 else { continue }
                let atOne = Probing.probe(column: k, value: 1, on: &propagator, workLimit: budget - propagator.work)
                let atZero = Probing.probe(column: k, value: 0, on: &propagator, workLimit: budget - propagator.work)
                let conclusion = Probing.conclude(
                    column: k, atZero: atZero, atOne: atOne, on: &propagator, isInteger: mask,
                    workLimit: budget - propagator.work)
                if conclusion.state == .infeasible { return result }
                if conclusion.fixedAt != nil { result.fixings += 1 }
                result.hullSides += conclusion.hullSides
                for (first, second) in conclusion.edges {
                    result.edges.append(
                        (
                            Literal(column: working.columnOrigin[Int(first.column)], complemented: first.complemented),
                            Literal(column: working.columnOrigin[Int(second.column)], complemented: second.complemented)
                        ))
                }
                if conclusion.state == .limit { break }
            }
            var columns: [Int] = []
            for entry in propagator.trail[base...] { columns.append(Int(entry.column)) }
            columns.sort()
            var last = -1
            for k in columns where k != last {
                last = k
                let j = Int(working.columnOrigin[k])
                if propagator.lower[k] > ws.xl[j] || propagator.upper[k] < ws.xu[j] {
                    result.tightened.append((j, propagator.lower[k], propagator.upper[k]))
                }
            }
            return result
        }

        /// `x_removed = constant − ratio·x_kept` for every column a doubleton took.
        static func substitutions(_ ws: PresolveWorkspace) -> Substitutions {
            var map: Substitutions = [:]
            for step in ws.steps {
                if case .doubleton(_, let removed, let kept, let record) = step {
                    map[removed] = (kept, record.constant, record.ratio)
                }
            }
            return map
        }

        /// Column j as `constant + factor·x_root` through the substitutions.
        static func rooted(_ j: Int, _ map: Substitutions) -> (root: Int, constant: Double, factor: Double) {
            var root = j
            var constant = 0.0
            var factor = 1.0
            while let s = map[root] {
                constant += factor * s.constant
                factor *= -s.ratio
                root = s.kept
            }
            return (root, constant, factor)
        }

        /// The whole values the state of `ws` leaves a root column: those inside its
        /// working bounds when it is in the problem, the value it left with otherwise.
        /// Empty when that is not a short list.
        static func values(_ root: Int, _ ws: PresolveWorkspace) -> [Double] {
            guard ws.columnActive[root] else { return [ws.removedValue[root]] }
            guard ws.xl[root].isFinite, ws.xu[root].isFinite, ws.xu[root] - ws.xl[root] <= 16 else { return [] }
            var list: [Double] = []
            var v = ws.xl[root].rounded(.up)
            while v <= ws.xu[root] {
                list.append(v)
                v += 1
            }
            return list
        }

        /// Where an edge (two literals that are not both 1) is in the state of `ws`:
        /// `.substitution` when doubletons tie the two columns to one column and no value of
        /// it makes both 1; `.bounds` when the working bounds and the values of the removed
        /// columns exclude both at 1; `.open` otherwise.
        static func place(of edge: (Literal, Literal), in ws: PresolveWorkspace, _ map: Substitutions) -> Place {
            let a = rooted(Int(edge.0.column), map)
            let b = rooted(Int(edge.1.column), map)
            let av = values(a.root, ws)
            let bv = values(b.root, ws)
            guard !av.isEmpty, !bv.isEmpty else { return .open }
            func isOne(_ literal: Literal, _ x: Double) -> Bool { (literal.complemented ? 1 - x : x) > 0.5 }
            if a.root == b.root {
                for v in av where isOne(edge.0, a.constant + a.factor * v) && isOne(edge.1, b.constant + b.factor * v) {
                    return .open
                }
                return .substitution
            }
            for v in av {
                for w in bv where isOne(edge.0, a.constant + a.factor * v) && isOne(edge.1, b.constant + b.factor * w) {
                    return .open
                }
            }
            return .bounds
        }

        /// Whether the state of `ws` holds column j inside `[lower, upper]`; `nil` for a
        /// continuous column that has left by another rule (its value is its row's).
        static func holds(
            _ bound: (column: Int, lower: Double, upper: Double), in ws: PresolveWorkspace, _ map: Substitutions,
            integer: Bool
        ) -> Bool? {
            let r = rooted(bound.column, map)
            if !ws.columnActive[r.root] && !integer { return nil }
            let low = ws.columnActive[r.root] ? ws.xl[r.root] : ws.removedValue[r.root]
            let high = ws.columnActive[r.root] ? ws.xu[r.root] : ws.removedValue[r.root]
            let p = r.constant + r.factor * low
            let q = r.constant + r.factor * high
            return Swift.min(p, q) >= bound.lower - 1e-9 && Swift.max(p, q) <= bound.upper + 1e-9
        }
    }

    /// What probing still does with the rule on, on the 150 mixed models of
    /// `ReviewPRB01ConfirmationTests.probingKeepsThePointsTheEdgesAndTheOptimumOfMixedModels`
    /// (which keeps its floor under the rule set without the member: 80 of 150). The
    /// counts are pinned exactly, as measured on the code of step MPR-03.6:
    /// - under `Rules.milp` with `.probing`, probing fires on 43 of the 150 (186
    ///   conclusions; 80 and 403 without the member); the rule fires on 50, and on 49
    ///   when `.probing` is not named;
    /// - no model gains a firing, 37 lose theirs, and on those 37 nothing is lost with it.
    ///   The replication of `probeAll()` at the fixed point of the passes
    ///   (`MixedProbing.found`) gives what the run counts: 11 fixings, 3 hull sides and
    ///   147 edges without the rule, nothing with it. Of the 147 edges, 132 join two
    ///   columns that doubleton substitutions tie to one column (the equation says what
    ///   the edge said) and 15 are excluded by the bounds and values the passes now reach;
    ///   none is open. Of the 29 columns whose bounds probing and its propagation moved,
    ///   28 are inside those bounds in the state the passes now reach; the other is a
    ///   continuous column that has left by another rule and is not compared;
    /// - on each of the 37 the reduced problem is no larger in columns or in rows with the
    ///   rule: 8 columns and 7 rows in all, against 75 and 57;
    /// - the optimum check of that test, unchanged, on all 150: the reduced optimum,
    ///   expanded, is the model's at 1e-9, with `.probing` and without it, and an unbounded
    ///   model is not called infeasible.
    @Test func probingWithTheDoubletonRuleOnTheMixedModels() {
        let on = Rules.milp.union(.probing)
        let off = on.subtracting(.doubletonEquations)
        var firedOn = 0, firedOff = 0, conclusionsOn = 0, conclusionsOff = 0, gained = 0, lost = 0
        var ruleFired = 0, ruleFiredWithoutProbing = 0, wrong = 0, wrongWithoutProbing = 0
        var fixings = 0, hullSides = 0, edges = 0, bySubstitution = 0, byBounds = 0, open = 0
        var held = 0, notHeld = 0, notCompared = 0, larger = 0
        var columns = [0, 0], rows = [0, 0]
        for seed in 0..<UInt64(150) {
            let lp = ReviewPRB01Support.model(seed)
            let withRule = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: on))
            let withoutRule = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: off))
            let withoutProbing = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            let now = withRule.statistics.fired(.probing)
            let before = withoutRule.statistics.fired(.probing)
            conclusionsOn += now
            conclusionsOff += before
            if now > 0 { firedOn += 1 }
            if before > 0 { firedOff += 1 }
            if now > 0 && before == 0 { gained += 1 }
            if withRule.statistics.fired(.doubletonEquations) > 0 { ruleFired += 1 }
            if withoutProbing.statistics.fired(.doubletonEquations) > 0 { ruleFiredWithoutProbing += 1 }

            // The optimum check of the test of before, with the rule on.
            if ReviewMPR01Support.optimum(of: lp) == .unbounded, case .infeasible(let reason) = withRule.outcome {
                Issue.record("seed \(seed): unbounded, called infeasible: \(reason)")
            }
            if let what = ReviewMPR01Support.disagreement(lp, withRule, tolerance: 1e-9) {
                wrong += 1
                Issue.record("seed \(seed): Rules.milp with .probing: \(what)")
            }
            if let what = ReviewMPR01Support.disagreement(lp, withoutProbing, tolerance: 1e-9) {
                wrongWithoutProbing += 1
                Issue.record("seed \(seed): Rules.milp: \(what)")
            }

            // Where probing fired without the rule and does not with it.
            guard before > 0 && now == 0 else { continue }
            lost += 1
            var passesWithout = PresolveWorkspace(
                lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
            _ = passesWithout.runPasses(stop: { false })
            var passesWith = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
            _ = passesWith.runPasses(stop: { false })
            let foundBefore = MixedProbing.found(passesWithout)
            let foundNow = MixedProbing.found(passesWith)
            #expect(foundBefore.conclusions == before && foundNow.conclusions == 0, "seed \(seed): the replication of probing")
            fixings += foundBefore.fixings
            hullSides += foundBefore.hullSides
            edges += foundBefore.edges.count
            let map = MixedProbing.substitutions(passesWith)
            for edge in foundBefore.edges {
                switch MixedProbing.place(of: edge, in: passesWith, map) {
                case .substitution: bySubstitution += 1
                case .bounds: byBounds += 1
                case .open:
                    open += 1
                    Issue.record("seed \(seed): the edge \(edge) of before is open with the rule")
                }
            }
            let mask = lp.integerMask()
            for bound in foundBefore.tightened {
                switch MixedProbing.holds(bound, in: passesWith, map, integer: mask[bound.column]) {
                case .some(true): held += 1
                case .some(false):
                    notHeld += 1
                    Issue.record("seed \(seed): the bound \(bound) of before does not hold with the rule")
                case .none: notCompared += 1
                }
            }
            columns[0] += withoutRule.reduced.n
            columns[1] += withRule.reduced.n
            rows[0] += withoutRule.reduced.m
            rows[1] += withRule.reduced.m
            if withRule.reduced.n > withoutRule.reduced.n || withRule.reduced.m > withoutRule.reduced.m {
                larger += 1
                Issue.record("seed \(seed): the reduced problem is larger with the rule")
            }
        }
        print(
            "MPR-03.6 probing beside the rule, 150 mixed models: probing fires on \(firedOn) (\(conclusionsOn) conclusions), without"
                + " the rule on \(firedOff) (\(conclusionsOff)); gained \(gained), lost \(lost); the rule fires on \(ruleFired), without"
                + " .probing on \(ruleFiredWithoutProbing). On the lost: \(fixings) fixings, \(hullSides) hull sides, \(edges) edges of before;"
                + " edges by substitution \(bySubstitution), by bounds \(byBounds), open \(open); bounds held \(held), not held \(notHeld),"
                + " not compared \(notCompared); reduced columns \(columns), rows \(rows), larger on \(larger). Optimum wrong \(wrong) with"
                + " .probing, \(wrongWithoutProbing) without")
        #expect(firedOn == 43 && conclusionsOn == 186, "probing fires on \(firedOn) with \(conclusionsOn) conclusions")
        #expect(firedOff == 80 && conclusionsOff == 403, "without the rule: \(firedOff) with \(conclusionsOff) conclusions")
        #expect(gained == 0 && lost == 37, "gained \(gained), lost \(lost)")
        #expect(ruleFired == 50 && ruleFiredWithoutProbing == 49, "the rule fires on \(ruleFired) and \(ruleFiredWithoutProbing)")
        #expect(fixings == 11 && hullSides == 3 && edges == 147, "\(fixings) fixings, \(hullSides) hull sides, \(edges) edges")
        #expect(bySubstitution == 132 && byBounds == 15 && open == 0, "\(bySubstitution), \(byBounds), \(open)")
        #expect(held == 28 && notHeld == 0 && notCompared == 1, "\(held), \(notHeld), \(notCompared)")
        #expect(larger == 0 && columns == [75, 8] && rows == [57, 7], "larger on \(larger); columns \(columns), rows \(rows)")
        #expect(wrong == 0 && wrongWithoutProbing == 0)
    }
}

// MARK: - MPR-03.7: the planted doubletons and the rule

extension PresolveMILPTests {
    /// The base of `seed` with four planted doubletons and nothing else (the bases of
    /// `plantedInstance(_:)`).
    static func plantedDoubletons(_ seed: UInt64) -> (base: ConstructedInstance, planted: PlantedInstance) {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return (base, InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton]))
    }

    /// The row of the specification: on 100 planted instances under the doubleton rule
    /// alone (explicit `rules`), the planted equations are removed. Counted: the plants,
    /// those whose equation left (and with which of its two columns), those the rule
    /// refused and why; it fails if none is removed. The whole run removes what the count
    /// says, and the known point comes back from the reduced problem.
    @Test func plantedDoubletonsAreRemoved() {
        var plants = 0
        var removed = 0
        var withThePlantedColumn = 0
        var withTheOther = 0
        var refusals: [String: Int] = [:]
        var firedInTheRuns = 0
        var goneInTheRuns = 0
        var worstViolation = 0.0
        var worstPoint = 0.0
        for seed in UInt64(0)..<100 {
            let (base, planted) = Self.plantedDoubletons(seed)
            let lp = planted.lp
            // Plant by plant, on one workspace: recognised, then substituted or refused.
            var ws = Self.overlayWorkspace(lp, mode: .reduceMILP, rules: [.doubletonEquations])
            for column in planted.plantedColumns {
                guard column.kind == .doubleton, let row = column.row, let partner = column.source else {
                    Issue.record("seed \(seed): not a doubleton plant, \(column)")
                    continue
                }
                plants += 1
                guard let found = ws.doubleton(row: row) else {
                    refusals["not recognised", default: 0] += 1
                    continue
                }
                // The planted column and its partner, or, where the partner left by an
                // earlier plant's equation, the column that stands for it.
                #expect([found.removed, found.kept].contains(column.index), "seed \(seed), row \(row)")
                if ws.columnActive[partner] {
                    #expect(Set([found.removed, found.kept]) == Set([column.index, partner]), "seed \(seed), row \(row)")
                }
                var work = 0
                switch ws.substitute(doubleton: found, work: &work) {
                case .substituted:
                    removed += 1
                    if found.removed == column.index { withThePlantedColumn += 1 } else { withTheOther += 1 }
                case .refused(.coefficientRatio):
                    refusals["the 1e8 limit", default: 0] += 1
                case .refused(.notFinite):
                    refusals["a number that is not finite", default: 0] += 1
                case .refused(.precision):
                    refusals["the precision of the removed column or of a row", default: 0] += 1
                case .infeasible(let reason):
                    Issue.record("seed \(seed), row \(row): \(reason)")
                }
            }
            // The whole run under the rule alone.
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let fired = pre.statistics.fired(.doubletonEquations)
            firedInTheRuns += fired
            let keptRows = Set(pre.rowOrigin)
            let gone = planted.plantedColumns.filter { !keptRows.contains(Int32($0.row ?? -1)) }.count
            goneInTheRuns += gone
            #expect(fired >= gone && pre.reduced.n == lp.n - fired && pre.reduced.m == lp.m - fired, "seed \(seed)")
            // The known point: reduced, a point of the reduced problem with the known
            // objective; expanded, itself.
            let reduced = pre.reducePrimal(planted.primal)
            let inReduced = pre.reduced.maxViolation(at: reduced)
            #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "seed \(seed): \(inReduced)")
            let scale = max(1, abs(base.objective))
            #expect(abs(pre.reduced.objective(at: reduced) - planted.objective) <= 1e-9 * scale, "seed \(seed)")
            let back = pre.expandPrimal(reduced)
            let violation = lp.maxViolation(at: back)
            worstViolation = max(worstViolation, violation.bounds, violation.rows, inReduced.bounds, inReduced.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation)")
            for j in 0..<lp.n {
                worstPoint = max(worstPoint, abs(back[j] - planted.primal[j]))
                #expect(abs(back[j] - planted.primal[j]) <= 1e-9 * max(1, abs(planted.primal[j])), "seed \(seed), column \(j)")
            }
        }
        print(
            "MPR-03.7 plantedDoubletonsAreRemoved: \(plants) plants on 100 instances, \(removed) removed"
                + " (\(withThePlantedColumn) with the planted column, \(withTheOther) with the other column of the row), refused"
                + " \(refusals.sorted { $0.key < $1.key }); the whole runs fired \(firedInTheRuns) times and removed"
                + " \(goneInTheRuns) planted equations; largest"
                + " violation \(worstViolation), distance from the known point \(worstPoint)")
        #expect(plants == 400 && removed > 0 && goneInTheRuns > 0)
        #expect(removed + refusals.values.reduce(0, +) == plants)
    }
}
