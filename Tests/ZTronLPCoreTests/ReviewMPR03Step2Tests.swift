// Review of step MPR-03.2 (the row view of the presolve workspace over the column overlay,
// `PresolveWorkspace.entries(ofRow:)`, specification v0.2 §7.8): findings kept as bare
// failing tests (`ReviewMPR03Step2FindingTests`), and what the reviewer checked and found
// sound where the step's own tests do not pin it, with a test for each mutant of the step's
// code that those tests let pass (`ReviewMPR03Step2ConfirmationTests`).

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// The reviewer's models and checks, shared by the two suites.
private enum ReviewMPR03Step2Support {
    typealias Rules = Presolve.Options.Rules
    typealias Edit = (row: Int, column: Int, value: Double?)

    static func workspace(_ lp: CompiledLP, mode: Presolve.Mode = .full, rules: Rules = []) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    /// `rows` compiled and then edited through `setEntry`, and the edited rows compiled.
    static func pair(
        rows: [[Double]], edits: [Edit], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double],
        integer: [Int32] = [], mode: Presolve.Mode = .full, rules: Rules = []
    ) -> (overlaid: PresolveWorkspace, compiled: PresolveWorkspace) {
        var target = rows
        for edit in edits { target[edit.row][edit.column] = edit.value ?? 0 }
        var overlaid = workspace(
            denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer), mode: mode, rules: rules)
        for edit in edits { overlaid.setEntry(row: edit.row, column: edit.column, to: edit.value) }
        let compiled = workspace(
            denseLP(rows: target, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer), mode: mode, rules: rules)
        return (overlaid, compiled)
    }

    /// A row view as text, the values by their bits (so −0 is not 0).
    static func text(_ entries: PresolveWorkspace.RowEntries) -> [String] {
        entries.map { "\($0.column):\($0.value.bitPattern)" }
    }

    static func bits(_ values: [Double]) -> [UInt64] { values.map(\.bitPattern) }

    /// Whether two presolves hand on the same reduced problem, bit for bit.
    static func sameProblem(_ a: Presolve, _ b: Presolve) -> Bool {
        let p = a.reduced
        let q = b.reduced
        return a.outcome == b.outcome && a.columnOrigin == b.columnOrigin && a.rowOrigin == b.rowOrigin
            && p.a.colStart == q.a.colStart && p.a.rowIndex == q.a.rowIndex && bits(p.a.values) == bits(q.a.values)
            && bits(p.xl) == bits(q.xl) && bits(p.xu) == bits(q.xu) && bits(p.rl) == bits(q.rl)
            && bits(p.ru) == bits(q.ru) && bits(p.c) == bits(q.c) && p.c0.bitPattern == q.c0.bitPattern
    }

    /// A small random model with whole data: dense rows as lists, everything else beside.
    struct Model {
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        var xl: [Double]
        var xu: [Double]
        var integer: [Int32]
        var lp: CompiledLP { denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer) }
    }

    static func model(_ rng: inout SeededGenerator) -> Model {
        let m = Int.random(in: 3...6, using: &rng)
        let n = Int.random(in: 3...7, using: &rng)
        var rows = (0..<m).map { _ in
            (0..<n).map { _ in
                Int.random(in: 0..<5, using: &rng) < 2 ? Double([-3, -2, -1, 1, 2, 3, 4].randomElement(using: &rng)!) : 0
            }
        }
        // Now and then a row is a multiple of another one (P7).
        if Bool.random(using: &rng) { rows[m - 1] = rows[0].map { $0 * 2 } }
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            let b = Double(Int.random(in: 0...12, using: &rng))
            switch Int.random(in: 0..<4, using: &rng) {
            case 0: rl.append(b); ru.append(b)
            case 1: rl.append(-b); ru.append(.infinity)
            case 2: rl.append(-b); ru.append(b)
            default: rl.append(-.infinity); ru.append(b)
            }
        }
        return Model(
            rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in Double(Int.random(in: -3...5, using: &rng)) },
            xl: (0..<n).map { _ in Int.random(in: 0..<6, using: &rng) == 0 ? -.infinity : 0 },
            xu: (0..<n).map { _ in
                Int.random(in: 0..<4, using: &rng) == 0 ? .infinity : Double(Int.random(in: 1...5, using: &rng))
            },
            integer: (0..<n).filter { _ in Int.random(in: 0..<3, using: &rng) == 0 }.map { Int32($0) })
    }

    /// The text of a source file of the core target.
    static func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPCore/Model/\(name)"), encoding: .utf8)
    }

    /// The documentation comment that stands directly above the line that starts with
    /// `declaration` (indentation aside), joined to one line.
    static func documentation(of declaration: String, in file: String) throws -> String {
        let lines = try source(file).components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let at = try #require(lines.firstIndex { $0.hasPrefix(declaration) }, "\(declaration) is not in \(file)")
        var first = at
        while first > 0, lines[first - 1].hasPrefix("///") { first -= 1 }
        return lines[first..<at].map { $0.dropFirst(3).trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
    }

    /// `n` full columns of `m` rows, every one of them in the overlay and every row edited
    /// once: row r has a changed entry in column r mod n.
    static func block(rows m: Int, columns n: Int) -> PresolveWorkspace {
        var starts = [0]
        var rowIndex: [Int32] = []
        var values: [Double] = []
        for _ in 0..<n {
            for i in 0..<m {
                rowIndex.append(Int32(i))
                values.append(1)
            }
            starts.append(values.count)
        }
        let lp = CompiledLP(
            a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: starts, rowIndex: rowIndex, values: values),
            c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [Double](repeating: -.infinity, count: m),
            ru: [Double](repeating: Double(4 * n), count: m))
        var ws = workspace(lp)
        for i in 0..<m { ws.setEntry(row: i, column: i % n, to: 2) }
        return ws
    }

    /// The least time of `repetitions` runs in which 40 rows, spread over the matrix, are
    /// read once each.
    static func secondsToRead40Rows(_ ws: PresolveWorkspace, repetitions: Int = 7) -> Double {
        var best = Double.infinity
        let m = ws.rowActive.count
        for _ in 0..<repetitions {
            var sum = 0.0
            let start = DispatchTime.now().uptimeNanoseconds
            for k in 0..<40 {
                for entry in ws.entries(ofRow: k * (m - 1) / 39) { sum += entry.value }
            }
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            precondition(sum > 0)
            best = Swift.min(best, elapsed)
        }
        return best
    }
}

// MARK: - Findings

@Suite struct ReviewMPR03Step2FindingTests {
    private typealias Support = ReviewMPR03Step2Support

    /// Reading an edited row costs a walk of every overlaid column the row has an entry in
    /// (`entries(ofRow:)` searches the overlay's list from its start), so the read grows
    /// with the length of the COLUMNS and not with the row's. Here the row has 30 entries in
    /// both matrices, and the columns have 100 rows in one and 3,200 in the other: the same
    /// 40 reads take many times longer in the second (32 times the walk). Every rule reads
    /// its rows this way, several times in each pass. Fails while the ratio is above 4; a
    /// search by halves in an ascending column, or the values kept by row, should bring it
    /// near 1 (not built).
    @Test func readingAnEditedRowDoesNotCostTheLengthOfItsColumns() {
        let short = Support.secondsToRead40Rows(Support.block(rows: 100, columns: 30))
        let long = Support.secondsToRead40Rows(Support.block(rows: 3_200, columns: 30))
        print("MPR-03.2 review: 40 edited rows of 30 entries: \(short) s with columns of 100 rows, \(long) s with columns of 3,200, ratio \(long / short)")
        #expect(long < 4 * short, "ratio \(long / short)")
    }

    /// `Presolve.Step.forcingRow` promises its columns "in ascending order" (and
    /// `forcingDual` repeats it: "the rule records them in ascending order").
    /// `forcedColumns(row:atUpper:)` lists them in the order of the row view, which puts
    /// fill last: the row x1 + x2 ≥ 15 that gained x0 is recorded as [1, 2, 0].
    @Test func aForcingRowWithFillRecordsItsColumnsInAscendingOrder() {
        var (overlaid, _) = Support.pair(
            rows: [[0, 1, 1], [1, 1, 1]], edits: [(0, 0, 1)], rl: [15, -.infinity], ru: [.infinity, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.forcingRows])
        overlaid.forcingRows()
        var recorded: [Int] = []
        for case .forcingRow(_, _, let columns) in overlaid.steps { recorded = columns.map { $0.column } }
        #expect(recorded.count == 3)
        #expect(recorded == recorded.sorted(), "recorded as \(recorded)")
    }

    /// Four functions that this step moved onto `entries(ofRow:)` still say "no allocation"
    /// without a condition. For an edited row each read allocates the list and the table of
    /// the columns met (`integerScale`'s sentence was corrected, these were not); and
    /// `entries(ofRow:)` itself names the list and not the table.
    @Test func whatTheRowReadersSayOfAllocationHoldsForAnEditedRow() throws {
        let claims: [(file: String, declaration: String)] = [
            ("PresolveRules+ForcingRows.swift", "func forcingAllowances("),
            ("PresolveRules+ForcingRows.swift", "func forcingSide("),
            ("PresolveRules+MILP.swift", "func rowDivisor("),
            ("PresolveRules+MILP.swift", "mutating func integerRows("),
        ]
        for claim in claims {
            let text = try Support.documentation(of: claim.declaration, in: claim.file)
            #expect(
                !text.lowercased().contains("no allocation") || text.contains("overlay") || text.contains("edited"),
                "\(claim.declaration) in \(claim.file) says \"no allocation\" with no word on an edited row")
        }
    }
}

// MARK: - Confirmations

@Suite struct ReviewMPR03Step2ConfirmationTests {
    private typealias Support = ReviewMPR03Step2Support

    /// Both views against a table of the test's own after every one of 80 edits, on 40
    /// matrices, with what the step's random test leaves out: a row stored twice in a
    /// column, columns not stored ascending, a new entry that is a stored 0 or a −0, an
    /// entry dropped and at once added again, rows and columns that leave between the edits
    /// (edits in them go on), and columns nobody edits. Checked: each view's entries by
    /// bits, the row view's order (the compiled places, then the fill ascending), `rowFill`,
    /// the counts, and the activity against one computed afresh.
    @Test func theTwoViewsAreOneMatrixUnderAdversarialEdits() {
        var kinds = (twice: 0, returned: 0, newZero: 0, inRemovedRow: 0, inRemovedColumn: 0, fill: 0)
        for seed in 0..<40 {
            var rng = SeededGenerator(seed: UInt64(seed) &+ 0x0302_5EED)
            let m = 6
            let n = 8
            // cells[i][j]: the entries stored for the pair, in order.
            var cells = [[[Double]]](repeating: [[Double]](repeating: [], count: n), count: m)
            var starts = [0]
            var rowIndex: [Int32] = []
            var values: [Double] = []
            for j in 0..<n {
                var order = (0..<m).filter { _ in Int.random(in: 0..<5, using: &rng) < 2 }
                if let again = order.first, Int.random(in: 0..<3, using: &rng) == 0 { order.append(again) }
                if Int.random(in: 0..<3, using: &rng) == 0 { order.shuffle(using: &rng) }
                for i in order {
                    let value = Double(Int.random(in: -4...4, using: &rng))
                    rowIndex.append(Int32(i))
                    values.append(value)
                    cells[i][j].append(value)
                }
                starts.append(values.count)
            }
            let compiledCells = cells
            let lower = (0..<n).map { _ in Int.random(in: 0..<5, using: &rng) == 0 ? -Double.infinity : -2 }
            let upper = (0..<n).map { _ in Int.random(in: 0..<5, using: &rng) == 0 ? Double.infinity : 3 }
            var ws = Support.workspace(
                CompiledLP(
                    a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: starts, rowIndex: rowIndex, values: values),
                    c: [Double](repeating: 0, count: n), xl: lower, xu: upper,
                    rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 90, count: m)))
            var wrong: [String] = []
            for edit in 0..<80 {
                let i = Int.random(in: 0..<m, using: &rng)
                let j = Int.random(in: 0..<(n - 1), using: &rng)      // column n − 1 is never edited
                func set(_ value: Double?) {
                    ws.setEntry(row: i, column: j, to: value)
                    if let value {
                        if cells[i][j].isEmpty {
                            cells[i][j] = [value]
                            if value == 0 { kinds.newZero += 1 }
                            if compiledCells[i][j].isEmpty { kinds.fill += 1 }
                        } else {
                            cells[i][j][0] = value
                        }
                    } else if !cells[i][j].isEmpty {
                        cells[i][j].removeFirst()
                    }
                    if !ws.rowActive[i] { kinds.inRemovedRow += 1 }
                    if !ws.columnActive[j] { kinds.inRemovedColumn += 1 }
                }
                if cells[i][j].count > 1 { kinds.twice += 1 }
                switch Int.random(in: 0..<8, using: &rng) {
                case 0, 1: set(nil)
                case 2: set(0)
                case 3: set(-0.0)
                case 4:
                    set(nil)
                    set(Double(Int.random(in: 1...5, using: &rng)))
                    kinds.returned += 1
                default: set(Double(Int.random(in: -5...5, using: &rng)))
                }
                if edit == 25 || edit == 50 {
                    // A row leaves: its columns lose it from their counts, as in the rules.
                    let row = edit == 25 ? 1 : 4
                    ws.rowActive[row] = false
                    for entry in ws.entries(ofRow: row) { ws.columnCount[Int(entry.column)] -= 1 }
                }
                if edit == 35 || edit == 60 {
                    // A column leaves.
                    let column = edit == 35 ? 2 : 5
                    for entry in ws.entries(ofColumn: column) { ws.rowCount[Int(entry.row)] -= 1 }
                    ws.deactivate(column: column)
                }
                if edit == 40 { ws.setBounds(column: 0, lower: -1, upper: 2) }

                for row in 0..<m {
                    var expected: [String] = []
                    // The compiled places in ascending columns, two entries of one column
                    // side by side, then the fill.
                    for fill in [false, true] {
                        for column in 0..<n where compiledCells[row][column].isEmpty == fill {
                            for value in cells[row][column] { expected.append("\(column):\(value.bitPattern)") }
                        }
                    }
                    if Support.text(ws.entries(ofRow: row)) != expected { wrong.append("edit \(edit), row \(row)") }
                    if ws.entries(ofRow: row).count != expected.count { wrong.append("edit \(edit), count of row \(row)") }
                    let fill = (0..<n).filter { compiledCells[row][$0].isEmpty && !cells[row][$0].isEmpty }
                    if (ws.rowFill[row] ?? []).map({ Int($0) }) != fill { wrong.append("edit \(edit), fill of row \(row)") }
                    let count = (0..<n).filter { ws.columnActive[$0] }.map { cells[row][$0].count }.reduce(0, +)
                    if ws.rowCount[row] != count { wrong.append("edit \(edit), rowCount \(row)") }
                }
                for column in 0..<n {
                    let held = (0..<m).flatMap { row in cells[row][column].map { "\(row):\($0.bitPattern)" } }.sorted()
                    let read = ws.entries(ofColumn: column).map { "\($0.row):\($0.value.bitPattern)" }.sorted()
                    if held != read { wrong.append("edit \(edit), column \(column)") }
                    let count = (0..<m).filter { ws.rowActive[$0] }.map { cells[$0][column].count }.reduce(0, +)
                    if ws.columnCount[column] != count { wrong.append("edit \(edit), columnCount \(column)") }
                }
            }
            #expect(wrong.isEmpty, "seed \(seed): \(wrong.prefix(3)) of \(wrong.count)")

            // The activity: the table as a matrix of its own, a removed column in [0, 0].
            var freshStarts = [0]
            var freshRows: [Int32] = []
            var freshValues: [Double] = []
            for column in 0..<n {
                for row in 0..<m {
                    for value in cells[row][column] {
                        freshRows.append(Int32(row))
                        freshValues.append(value)
                    }
                }
                freshStarts.append(freshValues.count)
            }
            let boxLower = (0..<n).map { ws.columnActive[$0] ? ws.xl[$0] : 0 }
            let boxUpper = (0..<n).map { ws.columnActive[$0] ? ws.xu[$0] : 0 }
            let table = CompiledLP(
                a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: freshStarts, rowIndex: freshRows, values: freshValues),
                c: [Double](repeating: 0, count: n), xl: boxLower, xu: boxUpper,
                rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 90, count: m))
            let fresh = RowActivity(lp: table, lower: boxLower, upper: boxUpper)
            #expect(ws.activity.minFinite == fresh.minFinite && ws.activity.maxFinite == fresh.maxFinite, "seed \(seed)")
            #expect(ws.activity.minInfinite == fresh.minInfinite && ws.activity.maxInfinite == fresh.maxInfinite, "seed \(seed)")
        }
        print("MPR-03.2 review: 40 matrices, 80 rounds each: \(kinds)")
        #expect(kinds.twice > 0 && kinds.returned > 0 && kinds.newZero > 0 && kinds.fill > 0)
        #expect(kinds.inRemovedRow > 0 && kinds.inRemovedColumn > 0)
    }

    /// With no edit the row view is the compiled row, bit for bit and in its order, on the
    /// 13 netlib instances; also where every column is in the overlay unchanged, and then
    /// too without a list of its own (`editedRows` stays empty).
    @Test func withoutAnEditTheRowViewIsTheCompiledRow() throws {
        var entries = 0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            let plain = Support.workspace(lp)
            var identity = plain
            for j in 0..<lp.n { identity.overlay(column: j) }
            #expect(plain.editedRows.isEmpty && identity.editedRows.isEmpty && identity.rowFill.isEmpty)
            var wrong = 0
            for i in 0..<lp.m {
                let compiled = lp.aT.range(ofColumn: i).map { "\(lp.aT.rowIndex[$0]):\(lp.aT.values[$0].bitPattern)" }
                entries += compiled.count
                if Support.text(plain.entries(ofRow: i)) != compiled { wrong += 1 }
                if Support.text(identity.entries(ofRow: i)) != compiled { wrong += 1 }
                if plain.entries(ofRow: i).count != compiled.count { wrong += 1 }
            }
            #expect(wrong == 0, "\(name)")
        }
        #expect(entries > 0)
    }

    /// Every row edited and put back: all rows are then read through the overlay, and the
    /// matrix is the problem's. A whole run of the passes ends with the same steps and the
    /// same reduced problem as without the edits, bit for bit, in the three modes (whole
    /// data, so the activity goes back exactly).
    @Test func aMatrixEditedAndPutBackPresolvesTheSame() {
        var removed = 0
        for seed in 0..<60 {
            var rng = SeededGenerator(seed: UInt64(seed) &+ 0xBAC_0302)
            let model = Support.model(&rng)
            let lp = model.lp
            for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
                var plain = Support.workspace(lp, mode: mode, rules: mode == .full ? .all : .milp)
                var edited = plain
                for i in 0..<lp.m {
                    for j in 0..<lp.n {
                        let value = model.rows[i][j]
                        edited.setEntry(row: i, column: j, to: value == 0 ? 7 : (i + j) % 2 == 0 ? nil : value + 9)
                    }
                }
                for i in 0..<lp.m {
                    for j in 0..<lp.n {
                        let value = model.rows[i][j]
                        edited.setEntry(row: i, column: j, to: value == 0 ? nil : value)
                    }
                }
                #expect(edited.editedRows.count == lp.m && edited.rowFill.isEmpty)
                let plainEnd = plain.runPasses(stop: { false })
                let editedEnd = edited.runPasses(stop: { false })
                #expect("\(String(describing: plainEnd))" == "\(String(describing: editedEnd))", "seed \(seed), \(mode)")
                #expect("\(plain.steps)" == "\(edited.steps)", "seed \(seed), \(mode)")
                let a = plain.assemble()
                #expect(Support.sameProblem(a, edited.assemble()), "seed \(seed), \(mode)")
                removed += a.removedRows + a.removedColumns
            }
        }
        #expect(removed > 0)
    }

    /// A matrix reached through edits, fill among them, and the same matrix compiled: the
    /// passes of mode `.full` end with the same reduced problem, bit for bit. (The order of
    /// the fill does not reach the result there; bound tightening, which takes a row's
    /// columns in the row's order, does not run in that mode.)
    @Test func anEditedMatrixPresolvesAsTheSameMatrixCompiled() {
        var withFill = 0
        var removed = 0
        for seed in 0..<150 {
            var rng = SeededGenerator(seed: UInt64(seed) &+ 0xF111_0302)
            let model = Support.model(&rng)
            var edits: [Support.Edit] = []
            var rows = model.rows
            for _ in 0..<6 {
                let i = Int.random(in: 0..<rows.count, using: &rng)
                let j = Int.random(in: 0..<rows[0].count, using: &rng)
                let value: Double? = Int.random(in: 0..<4, using: &rng) == 0 ? nil : Double(Int.random(in: 1...4, using: &rng))
                edits.append((i, j, value))
                rows[i][j] = value ?? 0
            }
            var (overlaid, compiled) = Support.pair(
                rows: model.rows, edits: edits, rl: model.rl, ru: model.ru, c: model.c, xl: model.xl, xu: model.xu,
                integer: model.integer, rules: .all)
            if !overlaid.rowFill.isEmpty { withFill += 1 }
            let overlaidEnd = overlaid.runPasses(stop: { false })
            let compiledEnd = compiled.runPasses(stop: { false })
            #expect(String(describing: overlaidEnd) == String(describing: compiledEnd), "seed \(seed)")
            let a = overlaid.assemble()
            #expect(Support.sameProblem(a, compiled.assemble()), "seed \(seed)")
            #expect(overlaid.statistics == compiled.statistics, "seed \(seed)")
            removed += a.removedRows + a.removedColumns
        }
        #expect(withFill > 50 && removed > 100, "\(withFill) with fill, \(removed) removed")
    }

    /// Rows that are equal as sets and stored in different orders are still found: the
    /// fill of row 0 is in its lowest column and that of row 1 in its middle one, so the
    /// views read [1, 2, 0] and [0, 2, 1]. (In the step's own test the fill is the last
    /// column, and the row is ascending as it is.)
    @Test func duplicateRowsAreFoundWhateverTheOrderOfTheFill() {
        var (overlaid, compiled) = Support.pair(
            rows: [[0, 2, 3], [2, 0, 6]], edits: [(0, 0, 1), (1, 1, 4)], rl: [-.infinity, -.infinity], ru: [10, 30],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], rules: [.duplicateRows])
        #expect(overlaid.entries(ofRow: 0).map { $0.column } == [1, 2, 0])
        #expect(overlaid.entries(ofRow: 1).map { $0.column } == [0, 2, 1])
        #expect(overlaid.rowKey(row: 0) == compiled.rowKey(row: 0))
        #expect(overlaid.duplicateRowPairs().count == 1)
        #expect(overlaid.mergeResiduals(kept: 0, removed: 1, ratio: 2)?.deviation == 0)
        #expect(overlaid.duplicateRows() == nil)
        #expect(compiled.duplicateRows() == nil)
        #expect(overlaid.rowActive == compiled.rowActive && overlaid.rowActive.filter { $0 }.count == 1)
        #expect("\(overlaid.steps)" == "\(compiled.steps)")
    }

    /// P6 declines a column whose cost move is not a finite number, and it must look for it
    /// in the row view: x1 is a free singleton of cost 1e10, and the edit makes x0's entry
    /// 1e300, so x0's cost would be 1 − 1e310. (Kills the mutant that tests the compiled
    /// values.)
    @Test func theFiniteTestOfAFreeSingletonReadsTheRowView() {
        var (overlaid, compiled) = Support.pair(
            rows: [[1, 1, 0], [0, 0, 1]], edits: [(0, 0, 1e300)], rl: [4, -.infinity], ru: [4, 6], c: [1, 1e10, 1],
            xl: [0, -.infinity, 0], xu: [4, .infinity, 6], rules: [.freeColumnSingletons])
        overlaid.freeColumnSingletons()
        compiled.freeColumnSingletons()
        #expect(compiled.statistics.fired(.freeColumnSingletons) == 0)
        #expect(overlaid.statistics.fired(.freeColumnSingletons) == 0)
        #expect(overlaid.c == [1, 1e10, 1] && overlaid.c0 == 0)
    }

    /// The bounds-only form of P3 leaves a row alone when a column of it has crossed
    /// bounds, and it must look for the column in the row view: here it is fill. (Kills the
    /// mutant that walks the compiled row, which fixes the other two columns.)
    @Test func theCrossedBoundsTestOfP3ReadsTheRowView() {
        var (overlaid, compiled) = Support.pair(
            rows: [[1, 1, 0], [0, 0, 1]], edits: [(0, 2, 1)], rl: [15, -.infinity], ru: [.infinity, 40],
            c: [1, 1, 1], xl: [0, 0, 0], xu: [4, 5, 6], mode: .boundsOnly, rules: [.forcingRows])
        overlaid.setBounds(column: 2, lower: 6.5, upper: 6)
        compiled.setBounds(column: 2, lower: 6.5, upper: 6)
        #expect(overlaid.forcingSide(row: 0) != nil)
        overlaid.forcingRowsAsBounds()
        compiled.forcingRowsAsBounds()
        #expect(overlaid.xl == [0, 0, 6.5] && overlaid.xu == [4, 5, 6])
        #expect(overlaid.xl == compiled.xl && overlaid.xu == compiled.xu)
    }

    /// A loop over a row view goes on reading the row as it was when the loop began, while
    /// the loop edits it: every entry once, for a row nobody had edited and for an edited
    /// one.
    @Test func aLoopOverARowMayEditTheRow() {
        var (ws, _) = Support.pair(
            rows: [[1, 2, 3, 0], [1, 1, 1, 1]], edits: [], rl: [-.infinity, -.infinity], ru: [9, 9], c: [0, 0, 0, 0],
            xl: [0, 0, 0, 0], xu: [1, 1, 1, 1])
        for expected in [[1.0, 2, 3], [2, 3, 4, 5]] {
            var read: [Double] = []
            for entry in ws.entries(ofRow: 0) {
                read.append(entry.value)
                ws.setEntry(row: 0, column: Int(entry.column), to: entry.value + 1)
                ws.setEntry(row: 0, column: 3, to: 5)
            }
            #expect(read == expected)
        }
    }
}
