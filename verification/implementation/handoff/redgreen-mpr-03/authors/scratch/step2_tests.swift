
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
