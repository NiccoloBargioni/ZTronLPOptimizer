// Specification §14.2 ("Compile"): the MPS reader and writer — round trips and hand-written
// samples in fixed and free format.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// One line of fixed-format MPS: fields at columns 2–3, 5–12, 15–22, 25–36, 40–47 and 50–61.
private func fixed(
    _ f1: String = "", _ f2: String = "", _ f3: String = "", _ f4: String = "", _ f5: String = "",
    _ f6: String = ""
) -> String {
    func pad(_ s: String, _ width: Int) -> String {
        precondition(s.count <= width, "'\(s)' does not fit a \(width)-character field")
        return s + String(repeating: " ", count: width - s.count)
    }
    let line = " " + pad(f1, 2) + " " + pad(f2, 8) + "  " + pad(f3, 8) + "  " + pad(f4, 12) + "   " + pad(f5, 8) + "  " + pad(f6, 12)
    var trimmed = Substring(line)
    while trimmed.last == " " { trimmed = trimmed.dropLast() }
    return String(trimmed)
}

private func syntaxError(_ text: String, options: MPSFormat.ReadOptions = .init()) -> (line: Int, message: String)? {
    guard let diagnostic = invalidModelDiagnostic({ try MPSFormat.read(text, options: options) }) else { return nil }
    guard case .syntax(let line, let message) = diagnostic.kind else {
        Issue.record("expected a syntax diagnostic, got \(diagnostic.kind)")
        return nil
    }
    return (line, message)
}

@Suite("MPS format")
struct MPSFormatTests {
    // MARK: Round trips

    @Test(arguments: ReferenceValues.netlib)
    func netlibFixturesRoundTrip(_ instance: ReferenceInstance) throws {
        let lp = try NetlibFixtures.load(instance.name)
        let text = MPSFormat.write(lp)
        let again = try MPSFormat.read(text)
        #expect(again == lp)
        // Writing is a pure function of the problem.
        #expect(MPSFormat.write(again) == text)
    }

    /// An oracle that does not come from this package: the netlib README lists, for every
    /// instance, its rows (with the objective row), columns and nonzeros (with the objective's).
    /// A reader that dropped, duplicated or misplaced entries would not reproduce them.
    @Test(arguments: ReferenceValues.netlib)
    func parsedNetlibFixturesHaveTheCountsOfTheReadme(_ instance: ReferenceInstance) throws {
        let readme = try #require(NetlibFixtures.readme())
        var published: (rows: Int, columns: Int, nonzeros: Int)? = nil
        for line in readme.split(separator: "\n") {
            let tokens = line.split(separator: " ")
            guard tokens.count >= 5, tokens[0] == instance.name.uppercased()[...],
                  let rows = Int(tokens[1]), let columns = Int(tokens[2]), let nonzeros = Int(tokens[3])
            else { continue }
            published = (rows, columns, nonzeros)
            break
        }
        let counts = try #require(published, "\(instance.name) is not in the README's summary table")
        let lp = try NetlibFixtures.load(instance.name)
        #expect(lp.m == counts.rows - 1)                         // the README counts the objective row
        #expect(lp.n == counts.columns)
        #expect(lp.nnz + lp.c.filter { $0 != 0 }.count == counts.nonzeros)
        #expect(lp.c0 == 0 && lp.integerColumns.isEmpty)
        #expect(Set(lp.names.columns).count == lp.n && Set(lp.names.rows).count == lp.m)
    }

    @Test func randomProblemsOfEveryShapeRoundTrip() throws {
        var rangeRows = 0
        var integerColumns = 0
        for seed in 0..<120 {
            let lp = RandomProblems.everyShape(rows: 4 + seed % 9, columns: 5 + seed % 13, seed: UInt64(seed) &* 7919 &+ 3)
            for i in 0..<lp.m where lp.rl[i] > -inf && lp.ru[i] < inf && lp.rl[i] < lp.ru[i] { rangeRows += 1 }
            integerColumns += lp.integerColumns.count
            let again = try MPSFormat.read(MPSFormat.write(lp))
            #expect(again == lp, "seed \(seed)")
            if again != lp {
                // Say where the round trip broke; a bare inequality is no help.
                #expect(again.rl == lp.rl, "seed \(seed): row lower bounds")
                #expect(again.ru == lp.ru, "seed \(seed): row upper bounds")
                #expect(again.xl == lp.xl && again.xu == lp.xu, "seed \(seed): column bounds")
                #expect(again.c == lp.c && again.c0 == lp.c0, "seed \(seed): objective")
                #expect(again.a == lp.a, "seed \(seed): matrix")
                #expect(again.integerColumns == lp.integerColumns, "seed \(seed): integrality")
            }
        }
        // The generator really produced the shapes this test is about.
        #expect(rangeRows > 50 && integerColumns > 100)
    }

    @Test func rangeRowsReadBackBitForBit() throws {
        // Range rows are written as an anchor and a width; the width is chosen so that the
        // other bound is reproduced exactly even when the subtraction is inexact.
        let pairs: [(Double, Double)] = [
            (0.1, 0.3), (-0.3, 0.3), (-0.2, 0.3), (1e-9, 1e9), (-1e9, -1e-9), (0, 5), (-5, 0),
            (1.0 / 3.0, 2.0 / 3.0), (-7.123456789012345, 9.87654321098765e-5), (1e15, 1.5e15 + 0.25),
            (-1e-300, 1e-300), (123456.789, 123456.7890001),
        ]
        let n = 2
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in pairs.indices {
            entries.append((i, 0, 1))
            entries.append((i, 1, Double(i + 1)))
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: pairs.count, cols: n, entries), c: [1, 1],
            xl: [0, 0], xu: [inf, inf], rl: pairs.map(\.0), ru: pairs.map(\.1))
        let again = try MPSFormat.read(MPSFormat.write(lp))
        for i in pairs.indices {
            #expect(again.rl[i].bitPattern == lp.rl[i].bitPattern, "row \(i) lower")
            #expect(again.ru[i].bitPattern == lp.ru[i].bitPattern, "row \(i) upper")
        }
    }

    @Test func freeRowsSurviveOnlyWhenAskedFor() throws {
        let lp = denseLP(
            rows: [[1, 2], [3, 0], [1, 1]], rl: [-inf, -inf, 1], ru: [inf, 4, inf], c: [1, 1],
            xl: [0, 0], xu: [inf, inf])
        let text = MPSFormat.write(lp)
        // By default a free row is dropped, as every mainstream reader does.
        let dropped = try MPSFormat.read(text)
        #expect(dropped.m == 2 && dropped.names.rows == ["c2", "c3"])
        #expect(dropped.ru == [4, inf] && dropped.rl == [-inf, 1])
        var options = MPSFormat.ReadOptions()
        options.keepFreeRows = true
        #expect(try MPSFormat.read(text, options: options) == lp)
    }

    @Test func aMaximizationProblemWithAConstantRoundTrips() throws {
        let model = LPModel<XY>()
            .maximizing(3 * XY.x - 2 * XY.y + 7.5)
            .subjectTo {
                (XY.x + XY.y + XY.z(0) <= 4).named("cap")
                (XY.x - XY.z(0)).within(-1...2.5)
            }
            .integer(.z(0))
            .bounding(.y, .free)
        let lp = try model.compile().lp
        let text = MPSFormat.write(lp)
        #expect(text.contains("OBJSENSE"))
        #expect(text.contains("MARKER"))
        #expect(text.contains("RANGES"))
        let again = try MPSFormat.read(text)
        #expect(again == lp)
        #expect(again.sense == .maximize && again.c0 == -7.5 && again.c == [-3, 2, 0])
        #expect(again.names.columns == ["x", "y", "z[0]"])
        #expect(again.objective(at: [1, 1, 0]) == 8.5)
    }

    @Test func emptyColumnsAndAnEmptyProblemRoundTrip() throws {
        let empty = denseLP(rows: [], rl: [], ru: [], c: [], xl: [], xu: [])
        #expect(try MPSFormat.read(MPSFormat.write(empty)) == empty)
        // Columns that appear in no row and have no cost still have to be declared.
        let lonely = denseLP(rows: [[0, 1, 0]], rl: [1], ru: [inf], c: [0, 2, 0], xl: [0, 0, -1], xu: [inf, inf, 1])
        let again = try MPSFormat.read(MPSFormat.write(lonely))
        #expect(again == lonely)
        #expect(again.n == 3)
    }

    @Test func fixedFormatOutputIsReadableByColumnPosition() throws {
        var options = MPSFormat.ReadOptions()
        options.fixedColumns = true
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let text = MPSFormat.write(lp, free: false)
            let again = try MPSFormat.read(text, options: options)
            #expect(again.m == lp.m && again.n == lp.n && again.nnz == lp.nnz, "\(instance.name)")
            #expect(again.names == lp.names, "\(instance.name)")          // netlib names fit eight characters
            #expect(again.a.colStart == lp.a.colStart && again.a.rowIndex == lp.a.rowIndex, "\(instance.name)")
            // Twelve characters per number: values agree to the precision that fits.
            for p in 0..<lp.nnz {
                #expect(abs(again.a.values[p] - lp.a.values[p]) <= 1e-6 * max(1, abs(lp.a.values[p])), "\(instance.name)")
            }
            for j in 0..<lp.n {
                #expect(abs(again.c[j] - lp.c[j]) <= 1e-6 * max(1, abs(lp.c[j])), "\(instance.name)")
                #expect(again.xl[j] == lp.xl[j] || abs(again.xl[j] - lp.xl[j]) <= 1e-6 * max(1, abs(lp.xl[j])))
                #expect(again.xu[j] == lp.xu[j] || abs(again.xu[j] - lp.xu[j]) <= 1e-6 * max(1, abs(lp.xu[j])))
            }
            for i in 0..<lp.m {
                #expect(again.rl[i] == lp.rl[i] || abs(again.rl[i] - lp.rl[i]) <= 1e-6 * max(1, abs(lp.rl[i])))
                #expect(again.ru[i] == lp.ru[i] || abs(again.ru[i] - lp.ru[i]) <= 1e-6 * max(1, abs(lp.ru[i])))
            }
            // The automatic fallback reaches the same result without the option.
            #expect(try MPSFormat.read(text).a.colStart == lp.a.colStart, "\(instance.name)")
        }
    }

    @Test func fixedFormatWriterReplacesNamesThatDoNotFit() throws {
        let lp = try FacilityExample.model().compile().lp      // names such as ship[Plant[id_0],Market[id_0]]
        let text = MPSFormat.write(lp, free: false)
        var options = MPSFormat.ReadOptions()
        options.fixedColumns = true
        let again = try MPSFormat.read(text, options: options)
        #expect(again.names.columns == (1...lp.n).map { "C" + String(format: "%07d", $0) })
        #expect(again.names.rows == (1...lp.m).map { "R" + String(format: "%07d", $0) })
        #expect(again.a == lp.a && again.c == lp.c)
        #expect(again.xl == lp.xl && again.xu == lp.xu && again.rl == lp.rl && again.ru == lp.ru)
        #expect(again.integerColumns == lp.integerColumns)
        for line in text.split(separator: "\n") { #expect(line.count <= 61) }
    }

    // MARK: Hand-written fixed format

    private static let fixedSample: String = [
        "NAME          TESTFIX",
        "ROWS",
        " N  COST",
        " L  LIM1",
        " G  LIM2",
        " E  MYEQN",
        " E  EQ2",
        " L  PLAIN",
        "COLUMNS",
        fixed("", "X ONE", "COST", "1.0", "LIM1", "1.0"),
        fixed("", "X ONE", "LIM2", "1.0"),
        fixed("", "MARKER", "'MARKER'", "", "'INTORG'"),
        fixed("", "YTWO", "COST", "2.0", "LIM1", "1.0"),
        fixed("", "YTWO", "MYEQN", "-1.0"),
        fixed("", "MARKER", "'MARKER'", "", "'INTEND'"),
        fixed("", "ZTHREE", "COST", "-1.0", "MYEQN", "1.0"),
        fixed("", "ZTHREE", "EQ2", "1.0", "PLAIN", "1.D0"),
        "RHS",
        fixed("", "RHS", "COST", "-5.0", "LIM1", "4.0"),
        fixed("", "RHS", "LIM2", "1.0", "MYEQN", "7.0"),
        fixed("", "RHS", "EQ2", "2.0", "PLAIN", "9.0"),
        "RANGES",
        fixed("", "RNG", "LIM1", "2.5", "LIM2", "3.0"),
        fixed("", "RNG", "MYEQN", "4.0", "EQ2", "-1.5"),
        "BOUNDS",
        fixed("UP", "BND", "X ONE", "4.0"),
        fixed("LO", "BND", "YTWO", "-1.0"),
        fixed("UP", "BND", "YTWO", "1.0"),
        "ENDATA",
    ].joined(separator: "\n") + "\n"

    @Test func fixedFormatWithRangesMarkersAndSpacesInNames() throws {
        // "X ONE" has an embedded space: whitespace tokenization fails and the reader falls
        // back to the fixed column positions on its own.
        let lp = try MPSFormat.read(Self.fixedSample)
        #expect(lp.names.columns == ["X ONE", "YTWO", "ZTHREE"])
        #expect(lp.names.rows == ["LIM1", "LIM2", "MYEQN", "EQ2", "PLAIN"])
        #expect(lp.sense == .minimize)
        #expect(lp.c == [1, 2, -1])
        #expect(lp.c0 == 5)                              // RHS on the objective row is −c₀
        // RANGES: L → [rhs − |R|, rhs]; G → [rhs, rhs + |R|]; E with R ≥ 0 → [rhs, rhs + R];
        // E with R < 0 → [rhs − |R|, rhs].
        #expect(lp.rl == [1.5, 1, 7, 0.5, -inf])
        #expect(lp.ru == [4, 4, 11, 2, 9])
        #expect(lp.xl == [0, -1, 0] && lp.xu == [4, 1, inf])
        #expect(lp.integerColumns == [1])
        #expect(lp.a[0, 0] == 1 && lp.a[1, 0] == 1 && lp.a[0, 1] == 1 && lp.a[2, 1] == -1)
        #expect(lp.a[2, 2] == 1 && lp.a[3, 2] == 1 && lp.a[4, 2] == 1)   // 1.D0: a Fortran exponent
        #expect(lp.nnz == 7)

        // The explicit option gives the same problem.
        var options = MPSFormat.ReadOptions()
        options.fixedColumns = true
        #expect(try MPSFormat.read(Self.fixedSample, options: options) == lp)

        // Free format cannot carry the space; the writer replaces it and the result round-trips.
        let rewritten = try MPSFormat.read(MPSFormat.write(lp))
        #expect(rewritten.names.columns == ["X_ONE", "YTWO", "ZTHREE"])
        #expect(rewritten.a == lp.a && rewritten.rl == lp.rl && rewritten.ru == lp.ru)
    }

    @Test func fixedFormatWithBlankSetNames() throws {
        // RHS, RANGES and BOUNDS lines may leave the set name blank.
        let text = [
            "NAME",
            "ROWS",
            " N  OBJ",
            " L  R1",
            " G  R2",
            "COLUMNS",
            fixed("", "A", "OBJ", "1.", "R1", "1."),
            fixed("", "A", "R2", "2."),
            fixed("", "B", "OBJ", ".5", "R1", "-3."),
            "RHS",
            fixed("", "", "R1", "6.", "R2", "1."),
            "RANGES",
            fixed("", "", "R2", "2."),
            "BOUNDS",
            fixed("UP", "", "A", "10."),
            fixed("FR", "", "B"),
            "ENDATA",
        ].joined(separator: "\n")
        let lp = try MPSFormat.read(text)
        #expect(lp.names.columns == ["A", "B"])
        #expect(lp.c == [1, 0.5])
        #expect(lp.rl == [-inf, 1] && lp.ru == [6, 3])
        #expect(lp.xl == [0, -inf] && lp.xu == [10, inf])
        #expect(lp.a[0, 1] == -3 && lp.a[1, 0] == 2)
    }

    // MARK: Hand-written free format

    private static let freeSample = """
        * comment lines start with an asterisk
        NAME sample in free format
        OBJSENSE
            MAX
        ROWS
         N obj
         L c1
         G c2
         E c3
         N freebie

        COLUMNS
            x obj 3 c1 1
            x c2 1
            M1 'MARKER' 'INTORG'
            b obj 1 c1 2
            i obj 1.5 c3 1
            M2 'MARKER' 'INTEND'
            y obj -2 c2 1
            y c3 -1 freebie 4
            w c1 1
            v c2 1
            u c3 1
            t c1 1
            s c2 1
        RHS
            rhs c1 10 c2 -3
            rhs c3 1.5e1
            rhs obj 4
        BOUNDS
         UP bnd x -2
         MI bnd y
         UP bnd y 5
         FR bnd w
         BV bnd v
         LI bnd u -3
         UI bnd u 7
         PL bnd t
         FX bnd s 2.5
         LO bnd i 1
        ENDATA
        """

    @Test func freeFormatWithEveryBoundType() throws {
        let lp = try MPSFormat.read(Self.freeSample)
        #expect(lp.names.columns == ["x", "b", "i", "y", "w", "v", "u", "t", "s"])
        #expect(lp.names.rows == ["c1", "c2", "c3"])       // the second N row is dropped
        #expect(lp.sense == .maximize)
        // Stored as the minimization of the negated objective.
        #expect(lp.c == [-3, -1, -1.5, 2, 0, 0, 0, 0, 0])
        #expect(lp.c0 == 4)                               // maximize … − 4, negated
        #expect(lp.objective(at: [1, 0, 0, 0, 0, 0, 0, 0, 0]) == -1)
        #expect(lp.rl == [-inf, -3, 15] && lp.ru == [10, inf, 15])
        // UP with a negative value and no lower bound makes the lower bound −∞; an integer
        // column between markers with no bound at all is binary; LO on such a column keeps it
        // a general integer.
        #expect(lp.xl == [-inf, 0, 1, -inf, -inf, 0, -3, 0, 2.5])
        #expect(lp.xu == [-2, 1, inf, 5, inf, 1, 7, inf, 2.5])
        #expect(lp.integerColumns == [1, 2, 5, 6])
        #expect(lp.a[0, 0] == 1 && lp.a[1, 0] == 1 && lp.a[0, 1] == 2 && lp.a[2, 2] == 1)
        #expect(lp.a[1, 3] == 1 && lp.a[2, 3] == -1)
        #expect(lp.nnz == 11)
        #expect(try MPSFormat.read(MPSFormat.write(lp)) == lp)

        var options = MPSFormat.ReadOptions()
        options.keepFreeRows = true
        let kept = try MPSFormat.read(Self.freeSample, options: options)
        #expect(kept.names.rows == ["c1", "c2", "c3", "freebie"])
        #expect(kept.rl[3] == -inf && kept.ru[3] == inf && kept.a[3, 3] == 4)
    }

    @Test(arguments: [
        ("OBJSENSE\n    MAX", ObjectiveSense.maximize),
        ("OBJSENSE\n    MAXIMIZE", .maximize),
        ("OBJSENSE MAX", .maximize),
        ("OBJSENSE MAXIMIZE", .maximize),
        ("OBJSENSE\n    MIN", .minimize),
        ("OBJSENSE MINIMIZE", .minimize),
        ("", .minimize),
    ])
    func objectiveSenseSpellings(_ header: String, _ expected: ObjectiveSense) throws {
        let text = "NAME t\n" + (header.isEmpty ? "" : header + "\n") + """
            ROWS
             N obj
             L c1
            COLUMNS
                x obj 2 c1 1
            RHS
                rhs c1 3
            ENDATA
            """
        let lp = try MPSFormat.read(text)
        #expect(lp.sense == expected)
        #expect(lp.c == [expected == .maximize ? -2 : 2])
        #expect(lp.objective(at: [3]) == 6)
    }

    @Test func rhsAndBoundLinesWithoutSetNames() throws {
        let text = """
            NAME t
            ROWS
             N obj
             L c1
             G c2
            COLUMNS
                x obj 1 c1 1
                y obj 1 c2 1
            RHS
                c1 5 c2 2
                obj -1.5
            RANGES
                c1 4
            BOUNDS
             UP x 9
             FR y
            ENDATA
            """
        let lp = try MPSFormat.read(text)
        #expect(lp.rl == [1, 2] && lp.ru == [5, inf])
        #expect(lp.c0 == 1.5)
        #expect(lp.xu == [9, inf] && lp.xl == [0, -inf])
    }

    @Test func duplicateEntriesAreSummedAndAnObjectiveIsOptional() throws {
        let text = """
            ROWS
             L c1
             G c2
            COLUMNS
                x c1 1 c1 2
                x c2 1
                y c2 4
            RHS
                rhs c1 5
            ENDATA
            """
        let lp = try MPSFormat.read(text)
        #expect(lp.c == [0, 0] && lp.c0 == 0)
        #expect(lp.a[0, 0] == 3)
        #expect(lp.rl == [-inf, 0] && lp.ru == [5, inf])
    }

    @Test func readingFromAFile() throws {
        let lp = try NetlibFixtures.load("afiro")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ztronlp-\(UUID().uuidString).mps")
        defer { try? FileManager.default.removeItem(at: url) }
        try MPSFormat.write(lp).write(to: url, atomically: true, encoding: .utf8)
        #expect(try MPSFormat.read(contentsOf: url) == lp)
        #expect(throws: (any Error).self) {
            try MPSFormat.read(contentsOf: url.appendingPathExtension("missing"))
        }
    }

    // MARK: Errors

    @Test func syntaxErrorsCarryTheirLineNumber() {
        let prefix = "NAME t\nROWS\n N obj\n L c1\nCOLUMNS\n"          // five lines
        #expect(syntaxError(prefix + "    x obj 1 nosuchrow 2\nENDATA\n")?.line == 6)
        #expect(syntaxError(prefix + "    x obj 1 nosuchrow 2\nENDATA\n")?.message.contains("nosuchrow") == true)
        #expect(syntaxError(prefix + "    x obj 1\n    x c1 abc\nENDATA\n")?.line == 7)
        #expect(syntaxError(prefix + "    x obj 1\n    x c1 abc\nENDATA\n")?.message.contains("abc") == true)
        #expect(syntaxError(prefix + "    x obj\nENDATA\n")?.line == 6)
        #expect(syntaxError(prefix + "    x obj 1\nRHS\n    rhs nosuchrow 1\nENDATA\n")?.line == 8)
        #expect(syntaxError(prefix + "    x obj 1\nBOUNDS\n UP bnd nosuchcolumn 1\nENDATA\n")?.line == 8)
        #expect(syntaxError(prefix + "    x obj 1\nBOUNDS\n ZZ bnd x 1\nENDATA\n")?.line == 8)
        #expect(syntaxError(prefix + "    x obj 1\nBOUNDS\n UP bnd x\nENDATA\n")?.line == 8)
        #expect(syntaxError(prefix + "    x obj 1\n    M 'MARKER' 'WHAT'\nENDATA\n")?.line == 7)
        #expect(syntaxError("NAME t\nROWS\n N obj\n Q c1\nENDATA\n")?.line == 4)
        #expect(syntaxError("NAME t\nROWS\n N obj\n L c1\n L c1\nENDATA\n")?.line == 5)
        #expect(syntaxError("NAME t\nROWS\n N obj\nNONSENSE\nENDATA\n")?.line == 4)
        #expect(syntaxError("NAME t\nOBJSENSE\n    SIDEWAYS\nROWS\nENDATA\n")?.line == 3)
        #expect(syntaxError("") != nil)

        // Bounds that cross are a model error, not a syntax error.
        let crossed = invalidModelDiagnostic {
            try MPSFormat.read(prefix + "    x obj 1 c1 1\nBOUNDS\n LO bnd x 5\n UP bnd x 2\nENDATA\n")
        }
        #expect(crossed?.kind == .inconsistentVariableBounds(variable: "x", lower: 5, upper: 2))
    }

    @Test func sectionsOutsideLinearProgrammingAreUnsupported() {
        let prefix = "NAME t\nROWS\n N obj\n L c1\nCOLUMNS\n    x obj 1 c1 1\n"
        // The section INDICATORS has its lines read since step IO-02.1: `MPSIndicatorTests`.
        for section in ["QUADOBJ", "QMATRIX", "QCMATRIX", "SOS"] {
            let message = unsupportedMessage { try MPSFormat.read(prefix + "\(section)\n    x x 1\nENDATA\n") }
            #expect(message?.contains(section) == true)
        }
        let semicontinuous = unsupportedMessage { try MPSFormat.read(prefix + "BOUNDS\n SC bnd x 5\nENDATA\n") }
        #expect(semicontinuous?.contains("SC") == true)
    }

    @Test func hugeBoundsAndRightHandSidesAreInfinite() throws {
        // By long-standing convention a bound or right-hand side of magnitude 1e20 or more
        // means "none": a "finite" 1e30 bound would poison ratio tests and bound flips.
        let text = """
            NAME t
            ROWS
             N obj
             L c1
             G c2
            COLUMNS
                x obj 1 c1 1
                x c2 1
                y obj 1 c1 1
                y c2 1
                z obj 1 c1 1
            RHS
                rhs c1 1e30 c2 -1e+30
            BOUNDS
             UP bnd x 1e30
             LO bnd y -1.0E+30
             UP bnd y 1e20
             UP bnd z 9.9e19
            ENDATA
            """
        let lp = try MPSFormat.read(text)
        #expect(lp.ru[0] == inf && lp.rl[1] == -inf)
        #expect(lp.xu[0] == inf && lp.xl[0] == 0)
        #expect(lp.xl[1] == -inf && lp.xu[1] == inf)
        #expect(lp.xu[2] == 9.9e19)                       // below the threshold: a real bound
        // Coefficients are never reinterpreted.
        #expect(lp.a[0, 0] == 1)
    }

    // MARK: `$` comments (§9.3, IO-01)

    /// Line 319,610 of neos-5044663-wairoa as the file has it (its line ends are CRLF), which
    /// the reader refused before IO-01: fixed columns, the `$` at column 40, the first
    /// character of field 5. Its names have no spaces, so it is a free-format line too.
    private static let wairoaLine = "    C0063540  LB_full              0   $ empty column"

    /// A model around wairoa's line: the row `LB_full`, a column with entries and the empty
    /// column `C0063540`, declared by a zero entry. Every other line keeps the fixed columns.
    private static func wairoaModel(_ emptyColumnLine: String, lineEnd: String = "\n") -> String {
        [
            "NAME          wairoa-tail",
            "ROWS",
            " N  OBJ",
            " G  LB_full",
            "COLUMNS",
            fixed("", "x_63537", "OBJ", "1", "LB_full", "1"),
            emptyColumnLine,
            "RHS",
            fixed("", "RHS1", "LB_full", "540"),
            "BOUNDS",
            fixed("UP", "BND", "C0063540", "1"),
            "ENDATA",
        ].joined(separator: lineEnd) + lineEnd
    }

    @Test func aDollarCommentEndsAColumnsLine() throws {
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        // The file without the comment: the problem the commented file must read to.
        let uncommented = Self.wairoaModel("    C0063540  LB_full              0")
        let reference = try MPSFormat.read(uncommented)
        #expect(reference.names.columns == ["x_63537", "C0063540"] && reference.names.rows == ["LB_full"])
        #expect(reference.nnz == 1 && reference.c == [1, 0] && reference.xu == [inf, 1])
        #expect(reference.rl == [540] && reference.ru == [inf])
        #expect(try MPSFormat.read(uncommented, options: fixedColumns) == reference)

        // The row's literal, its spacing collapsed (free format only; a data line starts with a blank).
        #expect(try MPSFormat.read(Self.wairoaModel("    C0063540  LB_full  0   $ empty column")) == reference)
        // The file's line as it stands, free and fixed format, with either line end.
        for lineEnd in ["\n", "\r\n"] {
            let commented = Self.wairoaModel(Self.wairoaLine, lineEnd: lineEnd)
            #expect(try MPSFormat.read(commented) == reference, "line end \(lineEnd.debugDescription)")
            #expect(try MPSFormat.read(commented, options: fixedColumns) == reference, "line end \(lineEnd.debugDescription)")
        }
    }

    /// A model with a `$` comment after every kind of complete line, and the same model without
    /// them. Most comments would not read as data (too many fields, a word where a number
    /// belongs), so a comment the reader kept would refuse the file or change the problem.
    /// The ROWS lines are the exception: the reader never read past a row's name.
    @Test func dollarCommentsInEverySection() throws {
        func freeModel(_ comments: Bool) -> String {
            func c(_ line: String, _ comment: String = "$ the rest is a comment") -> String { comments ? line + "   " + comment : line }
            return [
                "NAME t",
                "ROWS",
                c(" N obj"),
                // rvb-sub (223 lines) and ivu59 (3,436) write their rows this way: `$t5` in field 3.
                comments ? " E  s0        $t5                  0" : " E  s0",
                c(" L c1"), c(" G c2", "$"), c(" L c3"), c(" G c4"), c(" E c5"), c(" L c6"),
                "COLUMNS",
                c("    x obj 1 c1 1"),                  // after two pairs
                c("    x c2 1"),                        // after one pair
                c("    y s0 1 c3 2"),
                c("    y c4 1 c5 1", "$c6 1"),          // a pair after the comment is not read
                c("    z c6 1"),
                "    w c1 -1",
                "RHS",
                c("    rhs c1 5 c2 1"),                 // a set name and two pairs
                c("    c3 7"),                          // one pair, no set name
                c("    rhs c4 1", "$set and one pair"), // a set name and one pair
                c("    c5 2 c6 9"),                     // two pairs, no set name
                "RANGES",
                c("    rng c1 4 c2 3"),
                c("    c3 2"),
                c("    rng c4 6"),
                c("    c5 -1 c6 4"),
                "BOUNDS",
                c(" UP bnd x 9"),                       // a value bound with a set name
                c(" LO y -2"),                          // a value bound without
                c(" FR bnd z"),                         // no value, a set name
                c(" MI w"),                             // no value, no set name
                "ENDATA",
            ].joined(separator: "\n")
        }
        let reference = try MPSFormat.read(freeModel(false))
        #expect(reference.names.rows == ["s0", "c1", "c2", "c3", "c4", "c5", "c6"])
        #expect(reference.names.columns == ["x", "y", "z", "w"])
        #expect(reference.nnz == 8 && reference.c == [1, 0, 0, 0])
        #expect(reference.rl == [0, 1, 1, 5, 1, 1, 5] && reference.ru == [0, 5, 4, 7, 7, 2, 9])
        #expect(reference.xl == [0, -2, -inf, -inf] && reference.xu == [9, inf, inf, inf])
        #expect(try MPSFormat.read(freeModel(true)) == reference)

        // Fixed format: a comment in field 3 of a ROWS line and in field 5 of the others, which
        // follows a complete line with or without a blank set name.
        func fixedModel(_ comments: Bool) -> String {
            func f5(_ text: String) -> String { comments ? text : "" }
            return [
                "NAME",
                "ROWS",
                fixed("N", "OBJ"),
                fixed("L", "R1", f5("$ a row")),
                fixed("G", "R2", f5("$")),
                "COLUMNS",
                fixed("", "A", "OBJ", "1.", f5("$ the"), f5("rest")),
                fixed("", "A", "R1", "1.", f5("$R2"), f5("2.")),
                fixed("", "A", "R2", "2."),
                fixed("", "B", "OBJ", ".5", "R1", "-3."),
                "RHS",
                fixed("", "RHS", "R1", "6.", f5("$ set"), f5("1.")),
                fixed("", "", "R2", "1.", f5("$ no set")),
                "RANGES",
                fixed("", "", "R2", "2.", f5("$ range"), f5("3.")),
                "BOUNDS",
                fixed("UP", "BND", "A", "10.", f5("$ bound"), f5("1.")),
                fixed("FR", "", "B", "", f5("$ free")),
                "ENDATA",
            ].joined(separator: "\n")
        }
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        let fixedReference = try MPSFormat.read(fixedModel(false), options: fixedColumns)
        #expect(fixedReference.c == [1, 0.5] && fixedReference.nnz == 3)
        #expect(fixedReference.rl == [-inf, 1] && fixedReference.ru == [6, 3])
        #expect(fixedReference.xl == [0, -inf] && fixedReference.xu == [10, inf])
        #expect(try MPSFormat.read(fixedModel(true), options: fixedColumns) == fixedReference)
        #expect(try MPSFormat.read(fixedModel(true)) == fixedReference)
    }

    /// The first field of a line is never a comment: a column named `$x` in COLUMNS and a row
    /// named `$r` in ROWS (field 2 of both) are names, free and fixed format. So is a column
    /// right after a bound's type when the bound has no set name (`UP $x 4`).
    @Test func aNameMayStartWithADollarInFieldTwo() throws {
        let free = """
            NAME t
            ROWS
             N obj
             L $r
             G c1
            COLUMNS
                $x obj 1 c1 1
                y c1 2
            RHS
                rhs c1 3
            BOUNDS
             UP $x 4
            ENDATA
            """
        let lp = try MPSFormat.read(free)
        #expect(lp.names.columns == ["$x", "y"])
        #expect(lp.names.rows == ["$r", "c1"])
        #expect(lp.c == [1, 0] && lp.xu == [4, inf])
        #expect(lp.nnz == 2 && lp.a[1, 0] == 1 && lp.a[1, 1] == 2)
        #expect(lp.rl == [-inf, 3] && lp.ru == [0, inf])

        let fixedText = [
            "NAME",
            "ROWS",
            fixed("N", "obj"),
            fixed("L", "$r"),
            fixed("G", "c1"),
            "COLUMNS",
            fixed("", "$x", "obj", "1", "c1", "1"),
            fixed("", "y", "c1", "2"),
            "RHS",
            fixed("", "rhs", "c1", "3"),
            "BOUNDS",
            fixed("UP", "", "$x", "4"),
            "ENDATA",
        ].joined(separator: "\n")
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        #expect(try MPSFormat.read(fixedText, options: fixedColumns) == lp)
    }

    /// What the rule of §9.3 still does to a name that starts with `$` at the positions of
    /// field 3 and field 5, counted over the fields a line has (in fixed format a blank set name
    /// moves field 3 off them: §13.17 item 25), when no row (COLUMNS, RHS, RANGES) or column
    /// (BOUNDS) of that name is declared: it reads as a comment (a declared one is a name, repair
    /// (b) of §13.17 item 24). As the only name of a line, the line is left incomplete and
    /// refused; after a complete pair, in COLUMNS and in RHS and RANGES, a misspelt name is not
    /// refused as unknown: its value is dropped without a word. Over the MIPLIB 2017 collection
    /// (scanned 2026-12-09) no name starts with `$`; the `$` that start a field are wairoa's
    /// comment and the ROWS comments of rvb-sub and ivu59.
    @Test func demonstration_anUndeclaredNameThatStartsWithADollarInFieldThreeOrFiveIsAComment() throws {
        let prefix = "NAME t\nROWS\n N obj\n L r\n G c1\nCOLUMNS\n"
        #expect(syntaxError(prefix + "    y $r 1\nENDATA\n")?.message.contains("a COLUMNS line needs") == true)
        #expect(syntaxError(prefix + "    y c1 1\nRHS\n    rhs $r 5\nENDATA\n")?.message == "incomplete line")
        #expect(syntaxError(prefix + "    y c1 1\nBOUNDS\n UP bnd $y 4\nENDATA\n")?.message.contains("needs a column and a value") == true)
        let dropped = try MPSFormat.read(prefix + "    y c1 1 $r 2\nENDATA\n")
        #expect(dropped.nnz == 1 && dropped.a[0, 0] == 0 && dropped.a[1, 0] == 1)
        // RHS and RANGES drop the same way, with a set name and without (review of IO-01, F9).
        for line in ["    rhs c1 5 $r 1", "    c1 5 $r 1"] {
            for section in ["RHS", "RANGES"] {
                let read = try MPSFormat.read(prefix + "    y c1 1\n\(section)\n\(line)\nENDATA\n")
                if section == "RHS" {
                    #expect(read.rl == [-inf, 5] && read.ru == [0, inf], "\(section): \(line)")
                } else {
                    #expect(read.rl == [-inf, 0] && read.ru == [0, 5], "\(section): \(line)")
                }
            }
        }
    }

    // MARK: The review of IO-01: test gaps closed (F2, F4, F5) and a corrected sentence (F6)

    /// The first field is never searched (F2): a name that starts with `$` there stays a name
    /// in COLUMNS, RHS and RANGES, and a comment after such a name is still dropped.
    @Test func theFirstFieldIsNeverAComment() throws {
        let text = """
            NAME t
            ROWS
             N obj
             L $r
             L c1
            COLUMNS
                $x obj 1 c1 1   $ the rest is a comment
            RHS
                $r 5
            RANGES
                $r 2   $ a range
            ENDATA
            """
        let lp = try MPSFormat.read(text)
        #expect(lp.names.columns == ["$x"] && lp.names.rows == ["$r", "c1"])
        #expect(lp.c == [1] && lp.nnz == 1 && lp.a[1, 0] == 1)
        #expect(lp.rl == [3, -inf] && lp.ru == [5, 0])
    }

    /// A `$` field where a value belongs (F4, and the sentence of F6 in the doc comment of
    /// `droppingComment`): COLUMNS leaves it to the parser, which refuses it as not a number;
    /// RHS, RANGES and BOUNDS end the line there and read what is left.
    @Test func aDollarFieldWhereAValueBelongs() {
        let prefix = "NAME t\nROWS\n N obj\n L c1\n L c2\nCOLUMNS\n"
        #expect(syntaxError(prefix + "    x c1 $5\nENDATA\n")?.message == "'$5' is not a number")          // position 2
        #expect(syntaxError(prefix + "    x c1 1 c2 $5\nENDATA\n")?.message == "'$5' is not a number")     // position 4
        let columns = prefix + "    x c1 1\n"
        #expect(syntaxError(columns + "RHS\n    rhs c1 $5\nENDATA\n")?.message == "'c1' is not a number")
        #expect(syntaxError(columns + "RANGES\n    c1 $5\nENDATA\n")?.message == "incomplete line")
        #expect(syntaxError(columns + "BOUNDS\n UP x $5\nENDATA\n")?.message == "a UP bound needs a column and a value")
    }

    /// No MPS line has three pairs, so a `$` after three pairs is not a comment of the row's
    /// rule (F4): the line is refused, although the same three pairs without it are read.
    @Test func aDollarAfterThreePairsIsNotAComment() throws {
        let prefix = "NAME t\nROWS\n N obj\n L c1\n L c2\n L c3\nCOLUMNS\n    x c1 1\nRHS\n"
        #expect(try MPSFormat.read(prefix + "    c1 5 c2 1 c3 2\nENDATA\n").ru == [5, 1, 2])
        #expect(syntaxError(prefix + "    c1 5 c2 1 c3 2   $ c\nENDATA\n") != nil)
        #expect(syntaxError(prefix + "    rhs c1 5 c2 1 c3 2   $ c\nENDATA\n") != nil)
    }

    /// The first `$` field where a comment may start decides (F5; §13.17 item 26): a comment may
    /// hold another one.
    @Test func aCommentMayHoldAnotherDollar() throws {
        let prefix = "NAME t\nROWS\n N obj\n L c1\nCOLUMNS\n"
        let reference = try MPSFormat.read(prefix + "    x obj 1 c1 1\nENDATA\n")
        #expect(try MPSFormat.read(prefix + "    x obj 1 c1 1   $ was $3\nENDATA\n") == reference)
        #expect(try MPSFormat.read(prefix + "    x obj 1   $ c1 $3\n    x c1 1\nENDATA\n") == reference)
    }

    // MARK: §13.17 item 24, both repairs (owner, 2026-12-09: "repair both")

    /// min x + 2y with x + y ≥ 1 (row `$r`), x − y ≤ 3 (row `$s`), 0 ≤ y ≤ 4 (column `$y`).
    static let dollarNamed = denseLP(
        rows: [[1, 1], [1, -1]], rl: [1, -inf], ru: [inf, 3], c: [1, 2], xl: [0, 0], xu: [inf, 4],
        names: LPNames(columns: ["x", "$y"], rows: ["$r", "$s"]))

    /// Repair (a) for the free writer. It puts row names in field 3 of COLUMNS, RHS and RANGES
    /// lines and column names in field 3 of BOUNDS lines, where a field that starts with `$` is a
    /// comment to a reader that follows §9.3; since IO-01.1 its file for such a model was
    /// refused (the finding of IO-01.2). It now writes `_` in place of a leading `$`, as it
    /// writes `_` for a blank, so no field of its file starts with `$`, and names made equal are
    /// numbered. What should hold: the file reads back as the same problem, with those names.
    @Test func aWrittenModelWhoseNamesStartWithADollarReadsBack() throws {
        let lp = Self.dollarNamed
        let text = MPSFormat.write(lp)
        let again: CompiledLP
        do {
            again = try MPSFormat.read(text)
        } catch {
            Issue.record("the written file is refused: \(error)\n\(text)")
            return
        }
        #expect(again.names.columns == ["x", "_y"] && again.names.rows == ["_r", "_s"])
        #expect(again.a == lp.a && again.c == lp.c && again.xl == lp.xl && again.xu == lp.xu)
        #expect(again.rl == lp.rl && again.ru == lp.ru)
        let dataFields = text.split(separator: "\n").filter { $0.first == " " }.flatMap { $0.split(separator: " ") }
        #expect(!dataFields.contains { $0.first == "$" })
        let clash = denseLP(
            rows: [[1, 1]], rl: [1], ru: [inf], c: [1, 1], xl: [0, 0], xu: [inf, inf],
            names: LPNames(columns: ["$y", "_y"], rows: ["$"]))
        let clashRead = try MPSFormat.read(MPSFormat.write(clash))
        #expect(clashRead.names.columns == ["_y", "_y_2"] && clashRead.names.rows == ["_"])
    }

    /// Repair (a) for the fixed-format writer (review of IO-01, F10): a name that starts with
    /// `$` makes it use its generated names, as a name longer than 8 characters does. What
    /// should hold: the file reads back, in fixed columns, as the same problem.
    @Test func aModelWrittenInFixedFormatWhoseNamesStartWithADollarReadsBack() throws {
        let lp = Self.dollarNamed
        let text = MPSFormat.write(lp, free: false)
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        let again: CompiledLP
        do {
            again = try MPSFormat.read(text, options: fixedColumns)
        } catch {
            Issue.record("the written file is refused: \(error)\n\(text)")
            return
        }
        #expect(again.names.columns == ["C0000001", "C0000002"] && again.names.rows == ["R0000001", "R0000002"])
        #expect(again.a == lp.a && again.c == lp.c && again.xl == lp.xl && again.xu == lp.xu)
        #expect(again.rl == lp.rl && again.ru == lp.ru)
    }

    /// Repair (b): where a row name may stand (COLUMNS positions 1 and 3; RHS and RANGES 1 to 3,
    /// with or without a set name) or a column name (BOUNDS position 2, after a set name), a
    /// field that starts with `$` is that name when the row or column is declared, the objective
    /// and a dropped `N` row included (review of IO-01, F11), and the search for a comment goes
    /// on after it. What should hold: a file another writer made with such names reads, free
    /// and fixed, as the same problem as the file with the `$` taken off, and keeps the names.
    @Test func aDeclaredNameThatStartsWithADollarIsAName() throws {
        let free = """
            NAME t
            ROWS
             N $obj
             N $n
             L $r
             G c1
            COLUMNS
                x $obj 1 $r 1
                $y $obj 2 $r 1   $ a comment after two kept names
                $y c1 1 $n 3
            RHS
                rhs $r 5 $obj -3
                c1 1 $n 7
            RANGES
                rng $r 2
            BOUNDS
             UP bnd $y 4
            ENDATA
            """
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        let fixedText = ([
            "NAME", "ROWS", fixed("N", "$obj"), fixed("N", "$n"), fixed("L", "$r"), fixed("G", "c1"),
            "COLUMNS", fixed("", "x", "$obj", "1", "$r", "1"), fixed("", "$y", "$obj", "2", "$r", "1"),
            fixed("", "$y", "c1", "1", "$ note"), fixed("", "$y", "$n", "3"),
            "RHS", fixed("", "RHS", "$r", "5", "$obj", "-3"), fixed("", "RHS", "c1", "1", "$n", "7"),
            "RANGES", fixed("", "RNG", "$r", "2"), "BOUNDS", fixed("UP", "BND", "$y", "4"), "ENDATA",
        ]).joined(separator: "\n")
        func plain(_ text: String) -> String {
            // The same file with the `$` taken off each name (a blank put after it keeps the columns).
            ["$obj": "obj ", "$n": "n ", "$r": "r ", "$y": "y "].reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        }
        for (text, options) in [(free, MPSFormat.ReadOptions()), (fixedText, fixedColumns)] {
            let reference = try MPSFormat.read(plain(text), options: options)
            #expect(reference.c == [1, 2] && reference.c0 == 3 && reference.nnz == 3)
            #expect(reference.rl == [3, 1] && reference.ru == [5, inf] && reference.xu == [inf, 4])
            let read: CompiledLP
            do {
                read = try MPSFormat.read(text, options: options)
            } catch {
                Issue.record("refused: \(error)\n\(text)")
                continue
            }
            #expect(read.names.columns == ["x", "$y"] && read.names.rows == ["$r", "c1"])
            #expect(read.a == reference.a && read.c == reference.c && read.c0 == reference.c0)
            #expect(read.rl == reference.rl && read.ru == reference.ru && read.xl == reference.xl && read.xu == reference.xu)
        }
    }

    /// Repair (b) keeps the row's rule where no name belongs: a declared name after the type
    /// and the name of a ROWS line, after two pairs (COLUMNS, RHS, RANGES) or after a full bound
    /// (positions 3 and 4 of BOUNDS) starts a comment like any other `$` field. What should hold: each such line reads as it
    /// does without the comment.
    @Test func aDeclaredNameIsACommentWhereNoNameBelongs() throws {
        func model(_ comment: String = "") -> String {
            """
            NAME t
            ROWS
             N obj
             L $r
             L c1\(comment)
             L c2
            COLUMNS
                $y $r 1 c1 1\(comment)
                $y c2 1
            RHS
                c1 5 c2 1\(comment)
            RANGES
                rng $r 2 c1 3\(comment)
            BOUNDS
             UP bnd $y 4\(comment)
             MI bnd $y\(comment)
            ENDATA
            """
        }
        let reference = try MPSFormat.read(model())
        #expect(reference.nnz == 3 && reference.rl == [-2, 2, -inf] && reference.ru == [0, 5, 1])
        #expect(reference.xl == [-inf] && reference.xu == [4])
        for comment in ["   $r", "   $y", "   $r 2", "   $y 7"] {
            #expect(try MPSFormat.read(model(comment)) == reference, "\(comment)")
        }
    }

    /// What repair (b) costs (review of IO-01, F11): a comment whose first word is a declared
    /// name, where a name may stand, is read as that name. After a complete pair it is read
    /// without a word when a number follows, and refused otherwise; at BOUNDS position 2 of a
    /// bound with no value it is read as the column, as a declared name there already is
    /// (`FR x y` frees `y`), without a word. As the only name of a line it is refused, as it was
    /// under the row's rule. No MIPLIB 2017 name starts with `$`.
    @Test func aCommentThatStartsWithADeclaredNameIsReadAsTheName() throws {
        let prefix = "NAME t\nROWS\n N obj\n L $r\n L c1\nCOLUMNS\n"
        let read = try MPSFormat.read(prefix + "    x c1 1 $r 2\nENDATA\n")
        #expect(read.nnz == 2 && read.a[0, 0] == 2)
        #expect(syntaxError(prefix + "    x c1 1 $r note\nENDATA\n")?.message == "'note' is not a number")
        #expect(syntaxError(prefix + "    x c1 1 $r is a note\nENDATA\n")?.message.contains("a COLUMNS line needs") == true)
        #expect(syntaxError(prefix + "    x $r is ignored\nENDATA\n")?.message.contains("a COLUMNS line needs") == true)
        let freed = try MPSFormat.read(prefix + "    x c1 1\n    $y c1 1\nBOUNDS\n FR x $y\nENDATA\n")
        #expect(freed.xl == [0, -inf] && freed.xu == [inf, inf])
    }

    /// §13.17 item 26 (found while building the two repairs of item 24, repaired at the owner's
    /// word, 2026-12-09): a `$` field where no comment may start is left to the parser and the
    /// search for a comment goes on after it. In BOUNDS, position 1 is the column of a bound
    /// with no set name, or the set name; before, a column or set named `$…` there kept a later
    /// comment on the line, and the line was refused ("at most four fields"), before IO-01 too,
    /// when no comment was dropped. What should hold: the comment is dropped and `$y` is bounded.
    @Test func aCommentAfterABoundOnAColumnThatStartsWithADollarIsDropped() throws {
        let prefix = "NAME t\nROWS\n N obj\n L c1\nCOLUMNS\n    $y c1 1\nBOUNDS\n"
        for line in [" UP $y 4   $ note", " UP $b $y 4   $ note"] {
            let read: CompiledLP
            do {
                read = try MPSFormat.read(prefix + line + "\nENDATA\n")
            } catch {
                Issue.record("refused: \(error), line '\(line)'")
                continue
            }
            #expect(read.xu == [4], "\(line)")
        }
    }
}

/// The review of IO-01, F1, kept as a test that fails until the owner chooses (§13.17 item 25).
@Suite("MPS format: fixed field 3 of IO-01")
struct MPSFixedFieldThreeFindingTests {
    /// The row's reading of IO-01.1: in fixed format a `$` as the first character of field 3
    /// (column 15) starts a comment, also when field 2 is blank. The reader counts positions
    /// over the fields a line has, so with a blank set name the `$` field is the line's first
    /// and never a comment: an RHS line holding only a comment in field 3 is refused
    /// ("incomplete line"), before IO-01 and since. What should hold under the row's reading:
    /// the line is skipped. Under that reading `UP` with a blank set name and `$x` in field 3
    /// would no longer bound `$x`, and the fixed half of `aNameMayStartWithADollarInFieldTwo`
    /// would change with it.
    @Test func aCommentInFieldThreeOfAFixedLineWithABlankSetNameIsSkipped() throws {
        var fixedColumns = MPSFormat.ReadOptions()
        fixedColumns.fixedColumns = true
        func model(_ extra: [String]) -> String {
            (["NAME", "ROWS", fixed("N", "OBJ"), fixed("L", "R1"), "COLUMNS", fixed("", "A", "OBJ", "1", "R1", "1"),
              "RHS", fixed("", "RHS", "R1", "6")] + extra + ["ENDATA"]).joined(separator: "\n")
        }
        let reference = try MPSFormat.read(model([]), options: fixedColumns)
        let commented = model([fixed("", "", "$ note")])
        #expect(commented.contains("\n              $ note\n"))         // `$` at column 15
        let read: CompiledLP
        do {
            read = try MPSFormat.read(commented, options: fixedColumns)
        } catch {
            Issue.record("the comment line is refused: \(error)")
            return
        }
        #expect(read == reference)
    }
}
