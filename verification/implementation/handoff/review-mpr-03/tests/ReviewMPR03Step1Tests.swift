// Review of step MPR-03.1 (the column overlay of the presolve workspace): findings kept as
// bare failing tests (`ReviewMPR03Step1FindingTests`), and what the reviewer checked and
// found sound where the group's tests do not pin it, with a test for each mutant of the
// step's code that they let pass (`ReviewMPR03Step1ConfirmationTests`).

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// The reviewer's models and checks, shared by the two suites.
enum ReviewMPR03Step1Support {
    typealias Rules = Presolve.Options.Rules

    static func workspace(_ lp: CompiledLP, mode: Presolve.Mode = .full, rules: Rules = []) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
    }

    static func bits(_ v: [Double]) -> [UInt64] { v.map(\.bitPattern) }

    /// The text of a source file of the core's presolve.
    static func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("Sources/ZTronLPCore/Model/\(name)"), encoding: .utf8)
    }

    /// The text with its line breaks and comment marks taken out, so that a sentence can be
    /// looked for wherever its lines break.
    static func prose(_ name: String) throws -> String {
        try source(name).split(separator: "\n").map {
            var line = $0.drop { $0 == " " }
            while line.first == "/" { line = line.dropFirst() }
            return String(line.drop { $0 == " " })
        }.joined(separator: " ")
    }

    /// A matrix from the entries of its columns, stored exactly as given: no sorting, no
    /// merging, stored zeros kept (`SparseCSC.fromTriplets` does all three).
    static func matrix(rows: Int, _ columns: [[(row: Int32, value: Double)]]) -> SparseCSC {
        var colStart = [0]
        for column in columns { colStart.append(colStart.last! + column.count) }
        return SparseCSC(
            rows: Int32(rows), cols: Int32(columns.count), colStart: colStart,
            rowIndex: columns.flatMap { $0.map(\.row) }, values: columns.flatMap { $0.map(\.value) })
    }

    static func list(_ entries: PresolveWorkspace.ColumnEntries) -> [[UInt64]] {
        entries.map { [UInt64($0.row), $0.value.bitPattern] }
    }

    /// Every number a run leaves in its workspace that the reduced problem, the steps or a
    /// later pass can depend on, as text of bits: the working arrays of removed rows and
    /// columns too, and the error allowances of the activity, which `RowActivity.==` leaves
    /// out on purpose.
    static func state(_ ws: PresolveWorkspace) -> [String: String] {
        func text(_ v: [Double]) -> String { "\(bits(v))" }
        let a = ws.activity
        return [
            "xl": text(ws.xl), "xu": text(ws.xu), "rl": text(ws.rl), "ru": text(ws.ru), "c": text(ws.c),
            "c0": text([ws.c0]), "rlRounding": text(ws.rlRounding), "ruRounding": text(ws.ruRounding),
            "rowShift": text(ws.rowShift), "rlWidening": text(ws.rlWidening), "ruWidening": text(ws.ruWidening),
            "removedValue": text(ws.removedValue), "active": "\(ws.columnActive) \(ws.rowActive)",
            "counts": "\(ws.rowCount) \(ws.columnCount) \(ws.hashingPasses)", "edges": "\(ws.probingEdges)",
            "steps": "\(ws.steps)", "statistics": "\(ws.statistics)",
            "minFinite": text(a.minFinite), "maxFinite": text(a.maxFinite),
            "minLow": text(a.minFiniteLow), "maxLow": text(a.maxFiniteLow),
            "minError": text(a.minFiniteError), "maxError": text(a.maxFiniteError),
            "infinite": "\(a.minInfinite) \(a.maxInfinite)",
        ]
    }

    /// A small mixed model with coefficients in tenths (whose sums round), packing rows over
    /// its binaries (what probing and the clique table read), inequalities and equations
    /// around a reference point.
    static func mixedModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 0x2545_F491_4F6C_DD1D &+ 0x0301)
        let binaries = rng.integer(in: 3...5)
        let n = binaries + rng.integer(in: 2...4)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        var x = [Double](repeating: 0, count: n)
        for j in 0..<n {
            if j < binaries { x[j] = rng.chance(0.3) ? 1 : 0; continue }
            xl[j] = Double(rng.integer(in: -30...0)) / 10
            xu[j] = rng.chance(0.2) ? .infinity : xl[j] + Double(rng.integer(in: 0...70)) / 10
            x[j] = xl[j] + (xu[j].isFinite ? (xu[j] - xl[j]) / 2 : 1.7)
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        var packing = [Double](repeating: 0, count: n)
        for j in 0..<binaries where rng.chance(0.7) { packing[j] = 1 }
        rows.append(packing); rl.append(-.infinity); ru.append(Swift.max(1, zip(packing, x).map(*).reduce(0, +)))
        for _ in 0..<rng.integer(in: 3...6) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where rng.chance(0.45) {
                row[j] = Double(rng.integer(in: 1...39)) / 10 * (rng.chance(0.3) ? -1 : 1)
            }
            let r = zip(row, x).map(*).reduce(0, +)
            rows.append(row)
            switch rng.integer(in: 0...3) {
            case 0: rl.append(r); ru.append(r)
            case 1: rl.append(r - 0.3); ru.append(.infinity)
            default: rl.append(-.infinity); ru.append(r + (rng.chance(0.3) ? 40.1 : 0.7))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) / 10 }
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: (0..<binaries).map { Int32($0) })
    }

    /// `lp` with another matrix of the same shape.
    static func replacing(_ lp: CompiledLP, matrix: SparseCSC) -> CompiledLP {
        CompiledLP(
            a: matrix, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns, names: lp.names)
    }
}

// MARK: - Findings: each test fails on the step as built

@Suite struct ReviewMPR03Step1FindingTests {
    typealias S = ReviewMPR03Step1Support

    /// F1 (medium by the scale of the brief: a false sentence; no run is wrong). The comment
    /// of `entries(ofColumn:)` says in bold that every reader of a column reads it there,
    /// the rules among them. Rule M1 in the reading `.row` (`boundTighteningByTheRowsAllowance()`)
    /// does not: its `LinearPropagator` walks `lp.a` and `lp.aT`. Here `2·x0 + x1 ≤ 10` is
    /// edited to `5·x0 + x1 ≤ 10`, which says x0 ≤ 2; the rule reads the 2 and says x0 ≤ 5.
    /// (Mode `.boundsOnly` alone, where nothing writes the overlay today.)
    ///
    /// Green once the sentence names the exception, or once the rule reads the overlay.
    @Test func everyReaderOfAColumnIsSaidToReadTheOverlayAndOneDoesNot() throws {
        let lp = denseLP(rows: [[2, 1]], rl: [-inf], ru: [10], c: [1, 1], xl: [0, 0], xu: [100, 100], integer: [0, 1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .boundsOnly,
            options: .init(rules: [.boundTightening], boundTighteningTolerance: .row))
        ws.setEntry(row: 0, column: 0, to: 5)
        #expect(ws.boundTightening() == nil)
        let readsTheOverlay = ws.xu[0] == 2
        let claimed = try S.prose("PresolveWorkspace.swift").contains(
            "**Every reader of a column reads it here** (the rules, `assemble()`, and the activity through")
        #expect(readsTheOverlay || !claimed, "x0 ≤ \(ws.xu[0]) from the compiled 2, where the working 5 gives 2")
    }

    /// F2 (medium by the same scale). Since the step, a `RowActivity` can hold the sums of a
    /// matrix that is not its `matrix`, and two comments of `RowActivity.swift` still say
    /// otherwise: `matrix` is "the matrix whose rows are measured", and `==` says "whether
    /// two values measure the same matrix". Two workspaces whose working matrices differ
    /// (row 0, column 1: 2 against 7, the column fixed at 0) have equal activities.
    @Test func equalActivitiesAreSaidToMeasureTheSameMatrixAndDoNot() throws {
        let lp = denseLP(rows: [[1, 2]], rl: [-inf], ru: [10], c: [1, 1], xl: [0, 0], xu: [4, 0])
        let compiled = S.workspace(lp)
        var edited = compiled
        edited.setEntry(row: 0, column: 1, to: 7)
        #expect(edited.assemble().reduced.a.values == [1, 7] && compiled.assemble().reduced.a.values == [1, 2])
        let text = try S.prose("RowActivity.swift")
        let claimed = text.contains("The matrix whose rows are measured, column-major (`CompiledLP.a`).")
            && text.contains("Whether two values measure the same matrix and hold the same sums and counts")
        #expect(edited.activity != compiled.activity || !claimed)
    }

    /// F3 (low). The comment of `setEntry(row:column:to:)` lists the caches an edit tells
    /// and says that nothing else in the workspace is computed from coefficients and kept.
    /// `probingEdges` is: the edge that probing took from `x0 + x1 ≤ 1` is still there after
    /// the entry it came from has left. (Harmless for an edit that keeps the feasible set,
    /// as the substitution of a doubleton does: the edge is then still true. The comment
    /// gives no such reason, and `setEntry` does not ask for it.)
    @Test func nothingElseIsSaidToBeKeptAndProbingsEdgesAre() throws {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 1]], rl: [-inf, -inf], ru: [1, 1], c: [-1, -1, -1], xl: [0, 0, 0], xu: [1, 1, 1],
            integer: [0, 1, 2])
        var ws = S.workspace(lp, mode: .reduceMILP, rules: [.probing])
        #expect(ws.probeAll() == nil)
        let edges = ws.probingEdges.count
        #expect(edges > 0, "probing finds the edge of the row")
        for row in 0..<2 { for column in 0..<3 { ws.setEntry(row: row, column: column, to: nil) } }
        let claimed = try S.prose("PresolveWorkspace.swift").contains(
            "Nothing else in the workspace is computed from coefficients and kept")
        #expect(ws.probingEdges.isEmpty || !claimed, "\(edges) edges of a matrix that has no entry left")
    }
}

// MARK: - Confirmations: what holds and was not pinned

@Suite struct ReviewMPR03Step1ConfirmationTests {
    typealias S = ReviewMPR03Step1Support

    /// `anIdentityOverlayChangesNothing` runs linear programs and compares the activity with
    /// `==`, which leaves the error allowances out. Here: mixed models under every rule of
    /// `.milp` (probing, the integer rows and the clique table run), and all the numbers of
    /// the workspace, the allowances included, bit for bit, in the three modes and in both
    /// readings of M1.
    @Test func anIdentityOverlayChangesNoNumberOfAMixedRun() {
        var rounded = 0
        var edges = 0
        var reduced = 0
        for seed in 1...60 as ClosedRange<UInt64> {
            let lp = S.mixedModel(seed)
            for (mode, reading) in [
                (Presolve.Mode.full, Presolve.Options.BoundTighteningTolerance.column), (.reduceMILP, .column),
                (.boundsOnly, .column), (.boundsOnly, .row),
            ] {
                let rules: S.Rules = mode == .reduceMILP ? S.Rules.milp.union(.probing) : .all
                var plain = PresolveWorkspace(
                    lp, tolerances: .default, mode: mode,
                    options: .init(rules: rules, boundTighteningTolerance: reading))
                var overlaid = plain
                for j in 0..<lp.n { overlaid.overlay(column: j) }
                let halts = (plain.runPasses(stop: { false }), overlaid.runPasses(stop: { false }))
                #expect(String(describing: halts.0) == String(describing: halts.1), "seed \(seed), \(mode)")
                let (a, b) = (S.state(plain), S.state(overlaid))
                for key in a.keys.sorted() where a[key] != b[key] { Issue.record("seed \(seed), \(mode), \(reading): \(key)") }
                let (p, q) = (plain.assemble(withCliqueTable: true), overlaid.assemble(withCliqueTable: true))
                #expect(p.reduced.a == q.reduced.a && p.reduced.aT == q.reduced.aT, "seed \(seed), \(mode)")
                #expect("\(String(describing: p.cliqueTable))" == "\(String(describing: q.cliqueTable))", "seed \(seed)")
                if (plain.activity.minFiniteError + plain.activity.maxFiniteError).contains(where: { $0 != 0 }) { rounded += 1 }
                edges += plain.probingEdges.count
                reduced += plain.steps.count
            }
        }
        print("review MPR-03.1: \(rounded) runs with an allowance, \(edges) probing edges, \(reduced) steps")
        #expect(rounded > 0 && edges > 0 && reduced > 0)
    }

    /// The view hands back the compiled column as it is stored: out of order, a row twice,
    /// stored zeros of both signs; also through an identity overlay, and `assemble()` writes
    /// it so in every mode, as it did before the step. Kills "stored zeros are not written".
    @Test func theViewKeepsOrderDuplicatesAndStoredZeros() {
        let columns: [[(row: Int32, value: Double)]] = [
            [(2, 5), (0, 1)], [(1, 0), (1, 3), (1, -4)], [], [(0, -0.0), (2, 6)],
        ]
        let matrix = S.matrix(rows: 3, columns)
        let lp = CompiledLP(
            a: matrix, c: [1, 1, 1, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1, 1], rl: [-inf, -inf, -inf], ru: [9, 9, 9])
        for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
            for identity in [false, true] {
                var ws = S.workspace(lp, mode: mode)
                if identity { for j in 0..<4 { ws.overlay(column: j) } }
                for j in 0..<4 {
                    #expect(S.list(ws.entries(ofColumn: j)) == columns[j].map { [UInt64($0.row), $0.value.bitPattern] })
                    #expect(ws.entries(ofColumn: j).count == columns[j].count)
                }
                let a = ws.assemble().reduced.a
                #expect(a.colStart == matrix.colStart && a.rowIndex == matrix.rowIndex, "\(mode), \(identity)")
                #expect(S.bits(a.values) == S.bits(matrix.values), "\(mode), \(identity)")
            }
        }
    }

    /// `assemble()` at the edges: a column every entry of which was dropped is written empty
    /// and stays a column; an overlay entry in a row that left is not written; a new entry
    /// stands in row order; a stored zero and −0.0 are written as they are.
    @Test func assembleAtTheEdgesOfAnOverlaidColumn() {
        let lp = denseLP(
            rows: [[1, 2, 0], [0, 3, 4], [5, 0, 6]], rl: [-inf, -inf, -inf], ru: [10, 20, 30], c: [1, 1, 0],
            xl: [0, 0, 0], xu: [4, 5, 6])
        var ws = S.workspace(lp)
        ws.setEntry(row: 0, column: 1, to: nil)
        ws.setEntry(row: 1, column: 1, to: nil)
        ws.setEntry(row: 1, column: 0, to: 8)
        ws.setEntry(row: 0, column: 2, to: -0.0)
        #expect(ws.entries(ofColumn: 1).count == 0 && ws.columnCount[1] == 0 && ws.columnOverlay[1] != nil)
        var a = ws.assemble().reduced.a
        #expect(a.colStart == [0, 3, 3, 6] && a.rowIndex == [0, 1, 2, 0, 1, 2])
        #expect(S.bits(a.values) == S.bits([1, 8, 5, -0.0, 4, 6]))
        ws.rowActive[1] = false
        a = ws.assemble().reduced.a
        #expect(a.rows == 2 && a.colStart == [0, 2, 2, 4] && a.rowIndex == [0, 1, 0, 1])
        #expect(S.bits(a.values) == S.bits([1, 5, -0.0, 6]))
    }

    /// An edit of a column that has left reaches neither the activity nor the row's count;
    /// one in a row that has left does not reach the column's count. Kills the mutants
    /// "columnCount without asking the row", "rowCount without asking the column" and
    /// "the activity without asking the column".
    @Test func anEditOfWhatHasLeftReachesNoLiveNumber() {
        let lp = denseLP(
            rows: [[1, 2], [3, 4]], rl: [-inf, -inf], ru: [10, 20], c: [1, 1], xl: [1, 1], xu: [4, 5])
        var gone = S.workspace(lp)
        gone.deactivate(column: 1)
        let before = gone
        gone.setEntry(row: 0, column: 1, to: 7)
        gone.setEntry(row: 1, column: 1, to: nil)
        #expect(gone.activity == before.activity)
        #expect((0..<2).map { gone.activity.maxActivity($0) } == [4, 12])
        #expect(gone.rowCount == before.rowCount)

        var row = S.workspace(lp)
        row.rowActive[1] = false
        let counts = row.columnCount
        row.setEntry(row: 1, column: 0, to: nil)
        #expect(row.columnCount == counts)
        row.setEntry(row: 0, column: 0, to: nil)
        #expect(row.columnCount == [counts[0] - 1, counts[1]])
    }

    /// A row stored twice in a column: the first of the two entries is the one an edit
    /// means, as the comment says; the activity and the counts follow the entries.
    @Test func anEditOfARowStoredTwiceTakesTheFirstEntry() {
        let lp = CompiledLP(
            a: S.matrix(rows: 2, [[(0, 2), (0, 3), (1, 1)]]), c: [1], xl: [1], xu: [2], rl: [-inf, -inf], ru: [99, 99])
        var ws = S.workspace(lp)
        ws.setEntry(row: 0, column: 0, to: 10)
        #expect(ws.entries(ofColumn: 0).map(\.value) == [10, 3, 1])
        #expect(ws.activity.maxActivity(0) == 26 && ws.activity.minActivity(0) == 13)
        ws.setEntry(row: 0, column: 0, to: nil)
        #expect(ws.entries(ofColumn: 0).map(\.value) == [3, 1])
        #expect(ws.activity.maxActivity(0) == 6 && ws.rowCount == [1, 1] && ws.columnCount == [2])
    }

    /// An overlay that is NOT the identity, which is what shows a reader that was missed:
    /// changed, dropped and new entries and stored zeros in most columns of 150 integer-data
    /// models, then the passes of the rules that read columns alone (fixed columns, empty
    /// rows and columns, dominated columns, slack columns), against the same model compiled
    /// with the edited matrix: the reduced problem, the steps and the working numbers are
    /// the same. (The rules that read a row are step 2's, and not in this test.)
    @Test func anOverlayThatIsNotTheIdentityIsTheModelCompiledSo() {
        let rules: S.Rules = [.fixedColumns, .emptyRows, .emptyColumns, .dominatedColumns, .slackColumns]
        var fired = [0, 0, 0]
        for seed in 1...150 as ClosedRange<UInt64> {
            var rng = SeededGenerator(seed: seed &* 0x9E37_79B9 &+ 0x31)
            let (m, n) = (rng.integer(in: 3...6), rng.integer(in: 4...8))
            var columns: [[(row: Int32, value: Double)]] = (0..<n).map { _ in
                (0..<m).compactMap { i in rng.chance(0.35) ? (Int32(i), Double(rng.integer(in: 1...9)) * (rng.chance(0.4) ? -1 : 1)) : nil }
            }
            let xl = (0..<n).map { _ in Double(rng.integer(in: -3...1)) }
            let xu = xl.map { rng.chance(0.2) ? $0 : rng.chance(0.2) ? inf : $0 + Double(rng.integer(in: 1...6)) }
            let given = CompiledLP(
                a: S.matrix(rows: m, columns), c: (0..<n).map { _ in Double(rng.integer(in: -1...2)) }, xl: xl, xu: xu,
                rl: (0..<m).map { _ in rng.chance(0.5) ? -inf : Double(rng.integer(in: -300...(-200))) },
                ru: (0..<m).map { _ in Double(rng.integer(in: 200...300)) })
            var edits: [(row: Int, column: Int, value: Double?)] = []
            for _ in 0..<(2 * n) {
                let value: Double? = rng.chance(0.4) ? nil : Double(rng.integer(in: -9...9))
                edits.append((rng.integer(in: 0...(m - 1)), rng.integer(in: 0...(n - 1)), value))
            }
            // The edits on the test's own columns.
            for edit in edits {
                columns[edit.column].removeAll { $0.row == Int32(edit.row) }
                if let value = edit.value { columns[edit.column].append((Int32(edit.row), value)) }
                columns[edit.column].sort { $0.row < $1.row }
            }
            let compiled = S.replacing(given, matrix: S.matrix(rows: m, columns))
            for mode in [Presolve.Mode.full, .reduceMILP, .boundsOnly] {
                var overlaid = S.workspace(given, mode: mode, rules: rules)
                for edit in edits { overlaid.setEntry(row: edit.row, column: edit.column, to: edit.value) }
                var plain = S.workspace(compiled, mode: mode, rules: rules)
                let halts = (plain.runPasses(stop: { false }), overlaid.runPasses(stop: { false }))
                #expect(String(describing: halts.0) == String(describing: halts.1), "seed \(seed), \(mode)")
                let (a, b) = (S.state(plain), S.state(overlaid))
                for key in a.keys.sorted() where a[key] != b[key] { Issue.record("seed \(seed), \(mode): \(key): \(a[key]!) against \(b[key]!)") }
                let (p, q) = (plain.assemble().reduced, overlaid.assemble().reduced)
                #expect(p.a == q.a && p.aT == q.aT, "seed \(seed), \(mode)")
                if mode == .full {
                    fired[0] += plain.statistics.fired(.fixedColumns)
                    fired[1] += plain.statistics.fired(.dominatedColumns)
                    fired[2] += plain.statistics.fired(.slackColumns)
                }
            }
        }
        print("review MPR-03.1: fixed, dominated and slack columns taken through an edited overlay: \(fired)")
        #expect(fired.allSatisfy { $0 > 0 })
    }

    /// No rule file reads the compiled matrix by columns: `lp.a` occurs in the code of the
    /// rules only as a number of stored entries (a work limit), and the workspace reads it
    /// in `init`, in the views and in `assemble()` alone. A new reader has to come here.
    @Test func noRuleReadsTheCompiledColumns() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ZTronLPCore/Model")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasPrefix("PresolveRules+") && $0.hasSuffix(".swift") }.sorted()
        #expect(names.count >= 10)
        var readers: [String] = []
        for name in names {
            for line in try S.source(name).split(separator: "\n") {
                let code = line.drop { $0 == " " }
                if code.hasPrefix("//") { continue }
                let rest = code.replacing("lp.a.values.count", with: "").replacing("lp.a.nnz", with: "")
                if rest.contains(/\blp\.a\b/) { readers.append("\(name): \(code)") }
            }
        }
        #expect(readers.isEmpty, "\(readers)")
    }
}
