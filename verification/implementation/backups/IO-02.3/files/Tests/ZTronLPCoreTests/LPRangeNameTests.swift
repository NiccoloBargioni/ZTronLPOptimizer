// The LP writer spells a range row as an equality against a generated column `Rg<row>` that
// carries the range as its bounds (LPFormat.swift). In these problems the names of rows and
// columns collide with the generated ones. Whatever names the writer picks, the file has to
// describe the same problem.

import Testing
import ZTronLPCore

private func isRange(_ lp: CompiledLP, _ i: Int) -> Bool {
    lp.rl[i] > -inf && lp.ru[i] < inf && lp.rl[i] != lp.ru[i]
}

/// Reads back what the writer made of `lp` and lists every way in which the file is not `lp`.
/// No generated name is assumed: a range column is recognized as the one column of its row
/// that `lp` does not have. `lp` must use names that the LP format takes as they are, and
/// every column must have a cost (the objective then names the original columns first, in order).
private func writtenFileDefects(_ lp: CompiledLP) throws -> [String] {
    let read = try LPFormat.read(LPFormat.write(lp))
    var defects: [String] = []
    if read.names.rows != lp.names.rows { defects.append("the rows are \(read.names.rows)") }
    let ranges = (0..<lp.m).filter { isRange(lp, $0) }.count
    if read.n != lp.n + ranges { defects.append("\(read.n) columns for \(lp.n) columns and \(ranges) range rows") }
    guard read.n >= lp.n, Array(read.names.columns.prefix(lp.n)) == lp.names.columns, read.m == lp.m else {
        return defects + ["the original columns or rows are not all there"]
    }
    if Array(read.c.prefix(lp.n)) != lp.c || Array(read.xl.prefix(lp.n)) != lp.xl || Array(read.xu.prefix(lp.n)) != lp.xu {
        defects.append("costs or bounds of the original columns differ")
    }
    var claimed = Set<Int>()
    for i in 0..<lp.m {
        for j in 0..<lp.n where read.a[i, j] != lp.a[i, j] { defects.append("coefficient (\(i), \(j))") }
        let generated = (lp.n..<read.n).filter { read.a[i, $0] != 0 }
        if isRange(lp, i) {
            guard generated.count == 1, let k = generated.first else {
                defects.append("row \(i) has \(generated.count) range columns")
                continue
            }
            if read.a[i, k] != -1 || read.rl[i] != 0 || read.ru[i] != 0 { defects.append("row \(i) is not `… - range = 0`") }
            if read.xl[k] != lp.rl[i] || read.xu[k] != lp.ru[i] {
                defects.append("the range of row \(i) is [\(read.xl[k]), \(read.xu[k])]")
            }
            if read.c[k] != 0 { defects.append("the range column of row \(i) has a cost") }
            if !claimed.insert(k).inserted { defects.append("row \(i) shares its range column") }
        } else {
            if !generated.isEmpty { defects.append("row \(i) has a generated column") }
            if read.rl[i] != lp.rl[i] || read.ru[i] != lp.ru[i] { defects.append("the bounds of row \(i) differ") }
        }
    }
    return defects
}

@Suite("LP range names")
struct LPRangeNameTests {
    /// B1-05: min x + y + Rga with 1 ≤ x ≤ 2 (row `a`) and 3 ≤ y ≤ 4 (row `a_`), columns in
    /// [0, 10]. By hand: the optimum is 4, at x = 1, y = 3, Rga = 0.
    @Test func twoRangeRowsWhoseGeneratedNamesCollide() throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 1), (1, 1, 1)]), c: [1, 1, 1],
            xl: [0, 0, 0], xu: [10, 10, 10], rl: [1, 3], ru: [2, 4],
            names: LPNames(columns: ["x", "y", "Rga"], rows: ["a", "a_"]))
        var defects = try writtenFileDefects(lp)

        // The optimum, with every generated column at the activity of its row, has to be
        // feasible in the file and worth 4 there.
        let read = try LPFormat.read(LPFormat.write(lp))
        let optimum: [String: Double] = ["x": 1, "y": 3, "Rga": 0]
        var point = [Double](repeating: 0, count: read.n)
        for k in 0..<read.n {
            if let value = optimum[read.names.column(k)] {
                point[k] = value
            } else if let i = (0..<read.m).first(where: { read.a[$0, k] != 0 }) {
                for j in 0..<read.n { point[k] += read.a[i, j] * (optimum[read.names.column(j)] ?? 0) }
            }
        }
        let violation = read.maxViolation(at: point)
        if violation.bounds != 0 || violation.rows != 0 || read.objective(at: point) != 4 {
            defects.append("the optimum is not a point of the file: violation \(violation), objective \(read.objective(at: point))")
        }
        // The scheme: underscores are appended to `Rg<row>` while the name is taken.
        if read.names.columns != ["x", "y", "Rga", "Rga_", "Rga__"] { defects.append("the columns are \(read.names.columns)") }
        withKnownIssue("B1-05: both rows are written as a_ and share the range column Rga_") {
            #expect(defects.isEmpty, "\(defects.joined(separator: "; "))")
        }
    }

    /// A1-10: the range row `a` next to a plain row `a_` and a column `Rga`.
    @Test func aRangeRowIsNotRenamedOntoAnotherRow() throws {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [1, -inf], ru: [2, 3], c: [1, 1, 1], xl: [0, 0, 0],
            xu: [inf, inf, inf], names: LPNames(columns: ["x", "Rga", "z"], rows: ["a", "a_"]))
        let defects = try writtenFileDefects(lp)
        withKnownIssue("A1-10: the range row a is renamed a_, the name of the next row") {
            #expect(defects.isEmpty, "\(defects.joined(separator: "; "))")
        }
    }

    /// Every problem with rows out of a, a_, a__ (each a range row or not) and columns x plus
    /// any of Rga, Rga_, Rga__: 208 problems.
    @Test func noChoiceOfNamesChangesTheProblem() throws {
        let rowPool = ["a", "a_", "a__"]
        let columnPool = ["Rga", "Rga_", "Rga__"]
        var problems = 0
        var collisions = 0
        var failures: [String] = []
        for rowMask in 1..<8 {
            let rows = (0..<3).filter { rowMask & (1 << $0) != 0 }.map { rowPool[$0] }
            for columnMask in 0..<8 {
                let columns = ["x"] + (0..<3).filter { columnMask & (1 << $0) != 0 }.map { columnPool[$0] }
                for rangeMask in 0..<(1 << rows.count) {
                    let ranged = rows.indices.map { rangeMask & (1 << $0) != 0 }
                    var entries: [(row: Int, col: Int, value: Double)] = []
                    for i in rows.indices {
                        for j in columns.indices { entries.append((i, j, Double(i + j + 1))) }
                    }
                    let lp = CompiledLP(
                        a: SparseCSC.fromTriplets(rows: rows.count, cols: columns.count, entries),
                        c: columns.indices.map { Double($0 + 1) },
                        xl: [Double](repeating: 0, count: columns.count), xu: [Double](repeating: inf, count: columns.count),
                        rl: rows.indices.map { ranged[$0] ? Double($0) : -inf }, ru: rows.indices.map { Double($0 + 5) },
                        names: LPNames(columns: columns, rows: rows))
                    problems += 1
                    if rows.indices.contains(where: { ranged[$0] && columns.contains("Rg" + rows[$0]) }) { collisions += 1 }
                    let defects = try writtenFileDefects(lp)
                    if !defects.isEmpty { failures.append("rows \(rows), ranges \(ranged), columns \(columns): \(defects)") }
                }
            }
        }
        // The family really contains the collisions this test is about.
        #expect(problems == 208 && collisions >= 50, "\(problems) problems, \(collisions) with a collision")
        withKnownIssue("A1-10, B1-05: a row is renamed when Rg<row> is a column, without a look at the other names") {
            #expect(failures.isEmpty, "\(failures.count) of \(problems) problems, e.g. \(failures.prefix(3))")
        }
    }

    /// Control: without a collision the text is what the writer has always produced.
    @Test func withoutACollisionTheTextIsUnchanged() throws {
        let lp = denseLP(
            rows: [[1, 2], [1, -1]], rl: [1, -inf], ru: [5, 3], c: [1, 1], xl: [0, 0], xu: [inf, inf],
            names: LPNames(columns: ["x", "y"], rows: ["box", "cap"]))
        let text = try LPFormat.write(lp)
        #expect(text == """
            \\ Written by ZTronLPOptimizer
            Minimize
             obj: x + y
            Subject To
             box: x + 2.0 y - Rgbox = 0
             cap: x - y <= 3.0
            Bounds
             1.0 <= Rgbox <= 5.0
            End

            """)
        let defects = try writtenFileDefects(lp)
        #expect(defects.isEmpty, "\(defects)")
    }
}

// MARK: - Reading

extension LPRangeNameTests {
    /// As `compile()` (`.duplicateConstraintName`) and the MPS reader ("duplicate row"): a name
    /// stands for one row.
    @Test func theReaderRefusesTwoRowsWithOneName() {
        func refusal(_ text: String) -> ModelDiagnostic.Kind? {
            do {
                _ = try LPFormat.read(text)
                return nil
            } catch SolverError.invalidModel(let diagnostic) {
                return diagnostic.kind
            } catch {
                return nil
            }
        }
        // The text, the repeated label, and the line of its second use.
        let files: [(text: String, name: String, line: Int)] = [
            ("Minimize\n obj: x\nSubject To\n c1: x >= 1\n c1: x <= 3\nEnd\n", "c1", 5),
            ("Minimize\n obj: x + y\nSubject To\n r: x >= 1\n s: y >= 1\n x + y <= 9\n r: x + y >= 2\nEnd\n", "r", 7),
            ("Minimize\n obj: x\nSubject To\n r: x >= 1\nBounds\n x <= 4\nSubject To\n r: x <= 3\nEnd\n", "r", 8),
        ]
        var accepted: [String] = []
        for file in files {
            let kind = refusal(file.text)
            if kind != .syntax(line: file.line, message: "duplicate row '\(file.name)'") {
                accepted.append("\(file.name), line \(file.line): \(String(describing: kind))")
            }
        }
        withKnownIssue("A1-10: the LP reader accepts two rows with the same name") {
            #expect(accepted.isEmpty, "\(accepted)")
        }
    }

    /// Controls: distinct names, and an unnamed row whose default name is taken by a label.
    @Test func rowNamesThatDoNotClashAreRead() throws {
        let distinct = try LPFormat.read("Minimize\n obj: x\nSubject To\n c1: x >= 1\n c2: x <= 3\nEnd\n")
        #expect(distinct.names.rows == ["c1", "c2"])
        let defaulted = try LPFormat.read("Minimize\n obj: x\nSubject To\n x + y >= 1\n c1: x <= 3\nEnd\n")
        #expect(defaulted.names.rows == ["c1_", "c1"])
        // A problem built by hand with two rows of one name: the writer tells them apart.
        let twins = denseLP(
            rows: [[1, 1], [1, -1]], rl: [1, 0], ru: [inf, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf],
            names: LPNames(columns: ["x", "y"], rows: ["r", "r"]))
        #expect(try LPFormat.read(LPFormat.write(twins)).names.rows == ["r", "r_2"])
    }
}
