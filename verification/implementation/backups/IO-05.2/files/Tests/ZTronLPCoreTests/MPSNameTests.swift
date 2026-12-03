// A name is one field of a line of an MPS file. Whatever the names of a problem are, the
// free-format file that MPSFormat.write produces has to read back as the same problem.

import Testing
import ZTronLPCore

/// min x + 2y with x + y ≥ 1, x − y ≤ 3, 0 ≤ y ≤ 4, under the given names.
private func problem(columns: [String], rows: [String]) -> CompiledLP {
    denseLP(
        rows: [[1, 1], [1, -1]], rl: [1, -inf], ru: [inf, 3], c: [1, 2], xl: [0, 0], xu: [inf, 4],
        names: LPNames(columns: columns, rows: rows))
}

/// Every way in which the free-format file of `lp` is not `lp` under the names `columns`, `rows`.
private func fileDefects(_ lp: CompiledLP, columns: [String], rows: [String]) -> [String] {
    let read: CompiledLP
    do {
        read = try MPSFormat.read(MPSFormat.write(lp))
    } catch {
        return ["the reader refuses the file: \(error)"]
    }
    var defects: [String] = []
    if read.names.columns != columns { defects.append("columns \(read.names.columns)") }
    if read.names.rows != rows { defects.append("rows \(read.names.rows)") }
    if read.a != lp.a || read.c != lp.c || read.xl != lp.xl || read.xu != lp.xu || read.rl != lp.rl || read.ru != lp.ru {
        defects.append("the numbers differ")
    }
    return defects
}

@Suite("MPS names")
struct MPSNameTests {
    /// A1-07 and its family: the empty name and names with a line break. The names expected
    /// follow the writer's rule: a separator becomes `_`, the empty name becomes `_`, and
    /// equal names are numbered by `LPName.uniqued`.
    @Test func namesThatAreNotAFieldAreRewritten() {
        let cases: [(columns: [String], rows: [String], readColumns: [String], readRows: [String])] = [
            (["x", "y"], ["", "cap"], ["x", "y"], ["_", "cap"]),
            (["", "y"], ["lo", "cap"], ["_", "y"], ["lo", "cap"]),
            (["x", "y"], ["", ""], ["x", "y"], ["_", "__2"]),
            (["x", "y"], ["_", ""], ["x", "y"], ["_", "__2"]),
            (["x", "y"], ["a\nb", "cap"], ["x", "y"], ["a_b", "cap"]),
            (["x", "y"], ["a\r\nb", "cap"], ["x", "y"], ["a_b", "cap"]),
            (["x\ny", "y"], ["lo", "cap"], ["x_y", "y"], ["lo", "cap"]),
        ]
        var wrong: [String] = []
        for (index, names) in cases.enumerated() {
            let defects = fileDefects(
                problem(columns: names.columns, rows: names.rows), columns: names.readColumns, rows: names.readRows)
            if !defects.isEmpty { wrong.append("case \(index): \(defects.joined(separator: ", "))") }
        }
        withKnownIssue("A1-07: an empty name stays empty and a line break stays in the name") {
            #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
        }
    }

    /// A1-07 as found: the DSL takes `.named("")`.
    @Test func aConstraintNamedWithTheEmptyStringIsExported() throws {
        let model = LPModel<XY>()
            .minimizing(XY.x + XY.y)
            .subjectTo { (XY.x + XY.y >= 1).named("") }
        let lp = try model.compile().lp
        #expect(lp.names.rows == [""])
        let defects = fileDefects(lp, columns: lp.names.columns, rows: ["_"])
        withKnownIssue("A1-07: the MPS export of a constraint named \"\" does not read back") {
            #expect(defects.isEmpty, "\(defects.joined(separator: ", "))")
        }
    }

    /// Control: blanks and tabs become underscores, as before.
    @Test func blanksInNamesBecomeUnderscores() {
        let lp = problem(columns: ["a b", "y"], rows: ["c\td", "cap"])
        let defects = fileDefects(lp, columns: ["a_b", "y"], rows: ["c_d", "cap"])
        #expect(defects.isEmpty, "\(defects)")
    }

    /// Control: names that are fields are written as they are; the text is the writer's as it
    /// has always been. In fixed format an unusable name makes the writer generate names.
    @Test func plainNamesAreWrittenAsTheyAre() throws {
        let lp = problem(columns: ["x", "y"], rows: ["lo", "cap"])
        let text = MPSFormat.write(lp)
        #expect(text == """
            NAME          ZTRONLP
            ROWS
             N COST
             G lo
             L cap
            COLUMNS
                x COST 1.0
                x lo 1.0
                x cap 1.0
                y COST 2.0
                y lo 1.0
                y cap -1.0
            RHS
                RHS lo 1.0
                RHS cap 3.0
            BOUNDS
             UP BND y 4.0
            ENDATA

            """)
        #expect(try MPSFormat.read(text) == lp)

        var options = MPSFormat.ReadOptions()
        options.fixedColumns = true
        let fixed = try MPSFormat.read(
            MPSFormat.write(problem(columns: ["x", "y"], rows: ["", "cap"]), free: false), options: options)
        #expect(fixed.names.rows == ["R0000001", "R0000002"] && fixed.names.columns == ["x", "y"])
        #expect(fixed.rl == lp.rl && fixed.ru == lp.ru && fixed.a == lp.a)
    }
}
