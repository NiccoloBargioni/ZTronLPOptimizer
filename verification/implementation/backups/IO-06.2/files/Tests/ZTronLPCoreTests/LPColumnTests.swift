// LP format has no list of columns: a column exists because a line names it, and a reader
// numbers columns in order of first appearance. These tests pin what LPFormat.write and
// LPFormat.read keep of the columns of a problem: all of them, matched by name.

import Testing
import ZTronLPCore

/// Every way in which the LP file of `lp`, read back, differs from `lp` with columns matched
/// by name. `lp` has no range row and uses names that the LP format takes as they are.
private func columnDefects(_ lp: CompiledLP) throws -> [String] {
    let read = try LPFormat.read(LPFormat.write(lp))
    var defects: [String] = []
    if read.n != lp.n { defects.append("\(read.n) columns for \(lp.n): \(read.names.columns)") }
    guard read.m == lp.m else { return defects + ["\(read.m) rows for \(lp.m)"] }
    for j in 0..<lp.n {
        let name = lp.names.column(j)
        guard let k = read.names.columns.firstIndex(of: name) else {
            defects.append("column \(name) is missing")
            continue
        }
        if read.c[k] != lp.c[j] || read.xl[k] != lp.xl[j] || read.xu[k] != lp.xu[j] { defects.append("cost or bounds of \(name)") }
        if read.integerColumns.contains(Int32(k)) != lp.integerColumns.contains(Int32(j)) { defects.append("integrality of \(name)") }
        for i in 0..<lp.m where read.a[i, k] != lp.a[i, j] { defects.append("coefficient (\(i), \(name))") }
    }
    return defects
}

@Suite("LP columns")
struct LPColumnTests {
    /// A1-08: a column with no cost, no row and the default bounds.
    @Test func aColumnThatIsInNoRowAndHasNoCostIsKept() throws {
        var wrong: [String] = []
        // `a` is in nothing.
        let first = denseLP(
            rows: [[0, 1, 1]], rl: [1], ru: [inf], c: [0, 1, 2], xl: [0, 0, 0], xu: [inf, inf, inf],
            names: LPNames(columns: ["a", "b", "c"], rows: ["r"]))
        wrong += try columnDefects(first)
        let text = try LPFormat.write(first)
        if !text.contains("\n obj: 0.0 a + b + 2.0 c\n") { wrong.append("the objective line: \(text)") }
        let firstRead = try LPFormat.read(text).names.columns
        if firstRead != ["a", "b", "c"] { wrong.append("[a, b, c] reads back as \(firstRead)") }
        // `c` is in nothing, `a` only in the row: objective first, then the row.
        let second = denseLP(
            rows: [[1, 1, 0]], rl: [1], ru: [inf], c: [0, 1, 0], xl: [0, 0, 0], xu: [inf, inf, inf],
            names: LPNames(columns: ["a", "b", "c"], rows: ["r"]))
        wrong += try columnDefects(second)
        let secondRead = try LPFormat.read(LPFormat.write(second)).names.columns
        if secondRead != ["b", "c", "a"] { wrong.append("[a, b, c] reads back as \(secondRead)") }
        withKnownIssue("A1-08: a column with no cost, no row and default bounds is not written") {
            #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
        }
    }

    /// Columns a, b, c of every kind, 216 problems: 0 cost and row, 1 cost only, 2 row only,
    /// 3 nothing, 4 nothing but an upper bound, 5 nothing but integrality.
    @Test func columnsOfEveryKindAreKept() throws {
        var withNothing = 0
        var failures: [String] = []
        for code in 0..<216 {
            let kinds = [code % 6, code / 6 % 6, code / 36]
            var c: [Double] = []
            var row: [Double] = []
            var xu: [Double] = []
            var integer: [Int32] = []
            for (j, kind) in kinds.enumerated() {
                c.append(kind <= 1 ? Double(j + 1) : 0)
                row.append(kind == 0 || kind == 2 ? Double(j + 2) : 0)
                xu.append(kind == 4 ? 7 : inf)
                if kind == 5 { integer.append(Int32(j)) }
            }
            // A fourth column with a cost and an entry: the objective and the row are never empty.
            let lp = denseLP(
                rows: [row + [1]], rl: [1], ru: [inf], c: c + [9], xl: [0, 0, 0, 0], xu: xu + [inf],
                integer: integer, names: LPNames(columns: ["a", "b", "c", "w"], rows: ["r"]))
            if kinds.contains(3) { withNothing += 1 }
            let defects = try columnDefects(lp)
            if !defects.isEmpty { failures.append("kinds \(kinds): \(defects)") }
        }
        #expect(withNothing == 91)
        withKnownIssue("A1-08: the problems with a column of kind 3 lose it") {
            #expect(failures.isEmpty, "\(failures.count) of 216 problems, e.g. \(failures.prefix(3))")
        }
    }

    /// Controls: without such a column the text is what it has always been, and columns come
    /// back in order of first appearance (objective, then constraints), matched by name.
    @Test func columnsComeBackInOrderOfFirstAppearance() throws {
        let plain = denseLP(
            rows: [[1, -1]], rl: [-inf], ru: [3], c: [1, 1], xl: [0, 0], xu: [inf, inf],
            names: LPNames(columns: ["x", "y"], rows: ["cap"]))
        let text = try LPFormat.write(plain)
        #expect(text == """
            \\ Written by ZTronLPOptimizer
            Minimize
             obj: x + y
            Subject To
             cap: x - y <= 3.0
            End

            """)
        // `a` has no cost and is first named by the row.
        let lp = denseLP(
            rows: [[1, 1, 0]], rl: [1], ru: [inf], c: [0, 1, 2], xl: [0, 0, 0], xu: [inf, inf, inf],
            names: LPNames(columns: ["a", "b", "c"], rows: ["r"]))
        #expect(try LPFormat.read(LPFormat.write(lp)).names.columns == ["b", "c", "a"])
        let defects = try columnDefects(lp)
        #expect(defects.isEmpty, "\(defects)")
    }
}
