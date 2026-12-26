// Group IO-02 (specification §9.3, "Indicator constraints"): the MPS section INDICATORS, read
// as big-M rows. The mathematics is proved in verification/lean/IndicatorRows.lean.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// A model that uses what the reader has besides the section INDICATORS: a maximization, a
/// second N row, markers, `$` comments, an objective constant, ranges on the three row types,
/// a negative upper bound and an integer column without a bound.
private let writtenModel = """
    NAME t
    OBJSENSE
        MAX
    ROWS
     N obj
     L c1
     G c2
     E c3
     N free2
    COLUMNS
        x obj 1 c1 1
        x c2 1 $ a comment
        M1 'MARKER' 'INTORG'
        y obj 2 c1 1
        y c3 1 free2 4
        w obj -1 c2 2
        M2 'MARKER' 'INTEND'
        v c3 1.5 c1 0.1
    RHS
        rhs c1 4 c2 1
        rhs c3 2 obj -7
    RANGES
        rng c1 3 c2 2
        rng c3 -1
    BOUNDS
     UP bnd x 10
     UP bnd w 5
     MI bnd v
     UP bnd v -1
    ENDATA

    """

/// A fixed-format model with a column name that holds a blank: free tokenization fails on it
/// and the reader falls back to the column positions.
private let fixedModel = [
    "NAME          FIXED",
    "ROWS",
    " N  COST",
    " L  LIM 1",
    " G  LIM 2",
    "COLUMNS",
    "    X 1       COST                 1   LIM 1                1",
    "    X 1       LIM 2                1",
    "    Y         COST                 2   LIM 1                1",
    "RHS",
    "    RHS       LIM 1                4   LIM 2                1",
    "BOUNDS",
    " UP BND       X 1                  3",
    " BV BND       Y",
    "ENDATA",
    "",
].joined(separator: "\n")

/// Everything a read problem holds, as one number (FNV-1a over a text of its fields, the
/// doubles by their bits).
private func fingerprint(_ lp: CompiledLP) -> UInt64 {
    func bits(_ values: [Double]) -> String { values.map(\.bitPattern).description }
    var text = "\(lp.m) \(lp.n) \(lp.sense) \(lp.c0.bitPattern)"
    text += lp.a.colStart.description + lp.a.rowIndex.description + bits(lp.a.values)
    text += bits(lp.c) + bits(lp.xl) + bits(lp.xu) + bits(lp.rl) + bits(lp.ru)
    text += lp.integerColumns.description + lp.names.columns.description + lp.names.rows.description
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
    return hash
}

private func golden(_ name: String) throws -> String {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden/\(name)")
    return try String(contentsOf: url, encoding: .utf8)
}

/// The head of the documents of this suite: three rows of the three types, a continuous
/// column in [0, 10] and three integer columns without a bound (binary by the reader's
/// default). The section INDICATORS follows on line 20, its first line is line 21.
private let head = """
    NAME t
    ROWS
     N obj
     L c1
     G c2
     E c3
    COLUMNS
        x obj 1 c1 1
        x c2 1 c3 1
        M1 'MARKER' 'INTORG'
        z1 obj 1
        z2 obj 1
        $z obj 1
        M2 'MARKER' 'INTEND'
    RHS
        rhs c1 4 c2 1
        rhs c3 2
    BOUNDS
     UP bnd x 10

    """
private let firstLine = 21

/// `head`, the section INDICATORS with these lines, and ENDATA.
private func document(_ lines: [String]) -> String {
    head + (["INDICATORS"] + lines + ["ENDATA", ""]).joined(separator: "\n")
}

/// One line of fixed-format MPS: fields at columns 2–3, 5–12, 15–22, 25–36, 40–47.
private func fixedLine(_ f1: String = "", _ f2: String = "", _ f3: String = "", _ f4: String = "", _ f5: String = "") -> String {
    func pad(_ s: String, _ width: Int) -> String { s + String(repeating: " ", count: width - s.count) }
    let line = " " + pad(f1, 2) + " " + pad(f2, 8) + "  " + pad(f3, 8) + "  " + pad(f4, 12) + "   " + pad(f5, 8)
    var trimmed = Substring(line)
    while trimmed.last == " " { trimmed = trimmed.dropLast() }
    return String(trimmed)
}

/// The syntax error that reading the indicator lines of `document(lines)` gives.
private func lineError(_ lines: [String]) -> (line: Int, message: String)? {
    guard let diagnostic = invalidModelDiagnostic({ try MPSFormat.indicatorLines(in: document(lines)) }) else { return nil }
    guard case .syntax(let line, let message) = diagnostic.kind else {
        Issue.record("expected a syntax diagnostic, got \(diagnostic.kind)")
        return nil
    }
    return (line, message)
}

/// `head`, the section INDICATORS with these lines, a second section BOUNDS after it with
/// `bounds`, and ENDATA.
private func document(_ lines: [String], boundsAfter bounds: [String]) -> String {
    head + (["INDICATORS"] + lines + ["BOUNDS"] + bounds + ["ENDATA", ""]).joined(separator: "\n")
}

/// A model with a second N row, `other`, and an indicator on it.
private let indicatorOnASecondFreeRow = """
    NAME t
    ROWS
     N obj
     N other
     L c1
    COLUMNS
        M1 'MARKER' 'INTORG'
        z obj 1 c1 1
        z other 1
        M2 'MARKER' 'INTEND'
    INDICATORS
     IF other z 1
    ENDATA

    """

/// A document whose indicators must be refused, and the row the error has to name.
struct InvalidIndicator: Sendable, CustomTestStringConvertible {
    var what: String
    var text: String
    var row: String
    var keepFreeRows = false
    var testDescription: String { what }
}

private let invalidIndicators: [InvalidIndicator] = [
    .init(what: "a row the model does not have", text: document([" IF nope z1 1"]), row: "nope"),
    .init(what: "a column the model does not have", text: document([" IF c1 nope 1"]), row: "c1"),
    .init(what: "a continuous column", text: document([" IF c2 x 1"]), row: "c2"),
    .init(
        what: "a continuous column with the bounds of a binary",
        text: document([" IF c2 x 1"], boundsAfter: [" UP bnd x 1"]), row: "c2"),
    .init(
        what: "an integer column whose bounds, given after the section, are [0, 3]",
        text: document([" IF c3 z1 0"], boundsAfter: [" UP bnd z1 3"]), row: "c3"),
    .init(
        what: "an integer column fixed at 2", text: document([" IF c3 z1 0"], boundsAfter: [" FX bnd z1 2"]),
        row: "c3"),
    .init(
        what: "an integer column with bounds [-1, 1]",
        text: document([" IF c3 z1 0"], boundsAfter: [" LO bnd z1 -1", " UP bnd z1 1"]), row: "c3"),
    .init(what: "the objective", text: document([" IF obj z1 1"]), row: "obj"),
    .init(what: "a second N row, dropped by the reader", text: indicatorOnASecondFreeRow, row: "other"),
    .init(
        what: "a second N row, kept as a free row", text: indicatorOnASecondFreeRow, row: "other",
        keepFreeRows: true),
    .init(what: "a second indicator on one row", text: document([" IF c1 z1 1", " IF c2 z1 1", " IF c1 z2 0"]), row: "c1"),
]

/// The activities of the one row with these coefficients over these column bounds.
private func activity(_ coefficients: [Double], lower: [Double], upper: [Double]) -> RowActivity {
    let n = coefficients.count
    let a = SparseCSC.fromTriplets(
        rows: 1, cols: n, coefficients.enumerated().map { (row: 0, col: $0.offset, value: $0.element) })
    let lp = CompiledLP(
        a: a, c: [Double](repeating: 0, count: n), xl: lower, xu: upper, rl: [-.infinity], ru: [.infinity])
    return RowActivity(lp: lp, lower: lower, upper: upper)
}

/// 2⁻⁶⁰: far below the spacing of the doubles at 1, which is 2⁻⁵².
private let tiny = Double(sign: .plus, exponent: -60, significand: 1)

/// Whether the activity `s` of a row's other columns and the binary's value `z` meet a
/// rewritten row.
private func holds(_ row: IndicatorRows.Row, _ s: Double, _ z: Double) -> Bool {
    let value = s + row.binaryCoefficient * z
    return row.lower <= value && value <= row.upper
}

/// `head`, the section INDICATORS with these lines, then other sections line by line, and
/// ENDATA.
private func document(_ lines: [String], then sections: [String]) -> String {
    head + (["INDICATORS"] + lines + sections + ["ENDATA", ""]).joined(separator: "\n")
}

/// The entry of a named row in a named column of a read problem: 0 when none is stored,
/// `nil` when the problem has no such row or column.
private func entry(_ lp: CompiledLP, _ row: String, _ column: String) -> Double? {
    guard let i = lp.names.rows.firstIndex(of: row), let j = lp.names.columns.firstIndex(of: column) else { return nil }
    for p in lp.a.range(ofColumn: j) where Int(lp.a.rowIndex[p]) == i { return lp.a.values[p] }
    return 0
}

/// The problem read from `text`; a failure to read is recorded and gives `nil`.
private func readProblem(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) -> CompiledLP? {
    do {
        return try MPSFormat.read(text)
    } catch {
        Issue.record("the document does not read: \(error)", sourceLocation: sourceLocation)
        return nil
    }
}

@Suite struct MPSIndicatorTests {
    // MARK: A file without the section

    /// The fingerprints were taken with the reader as it stood before step IO-02.1
    /// (logs/IO-02.0-baseline.log): a file without the section INDICATORS reads as before.
    @Test func aFileWithoutTheSectionReadsAsBefore() throws {
        var kept = MPSFormat.ReadOptions()
        kept.keepFreeRows = true
        var byPosition = MPSFormat.ReadOptions()
        byPosition.fixedColumns = true
        let read: [UInt64] = [
            fingerprint(try MPSFormat.read(writtenModel)),
            fingerprint(try MPSFormat.read(writtenModel, options: kept)),
            fingerprint(try MPSFormat.read(fixedModel)),
            fingerprint(try MPSFormat.read(fixedModel, options: byPosition)),
            fingerprint(try MPSFormat.read(try golden("facility-location.mps"))),
            fingerprint(try LPFormat.read(try golden("facility-location.lp"))),
        ]
        let before: [UInt64] = [
            4_947_300_339_714_718_339, 12_988_358_220_512_481_032, 13_174_159_478_642_688_809,
            13_174_159_478_642_688_809, 5_902_167_383_598_594_204, 9_612_163_891_378_855_035,
        ]
        #expect(read == before)
    }

    // MARK: IO-02.1, the section's lines

    @Test func indicatorLinesAreParsed() throws {
        let lines = try MPSFormat.indicatorLines(in: document([" IF c1 z1 1", " IF c2 z2 0", " IF c3 z1 0"]))
        #expect(lines.count == 3)
        #expect(lines.map(\.row) == ["c1", "c2", "c3"])
        #expect(lines.map(\.column) == ["z1", "z2", "z1"])
        #expect(lines.map(\.value) == [1, 0, 0])
        #expect(lines.map(\.line) == [firstLine, firstLine + 1, firstLine + 2])

        let two = lineError([" IF c1 z1 1", " IF c2 z2 2"])
        #expect(two?.line == firstLine + 1)
        #expect(two?.message.contains("'2'") == true)
    }

    /// Another keyword, too few and too many fields, a value that is not 0 or 1.
    @Test(arguments: [" OF c1 z1 1", " IF c1 z1", " IF c1 z1 1 7", " IF c1 z1 one", " IF c1 z1 0.5", " IF c1 z1 -1", " IF"])
    func aMalformedIndicatorLineIsASyntaxErrorNamingItsLine(_ malformed: String) {
        #expect(lineError([" IF c1 z1 1", malformed, " IF c2 z2 0"])?.line == firstLine + 1)
    }

    /// The lines are split as in the other data sections: the keyword in any case, blank
    /// lines and `*` lines skipped, a `$` field after a complete line or in field 3 a comment,
    /// but a declared column whose name starts with `$` is that column (§9.3).
    @Test func indicatorLinesAreSplitAsInTheOtherSections() throws {
        let lines = try MPSFormat.indicatorLines(
            in: document([" if c1 z1 1 $ on", "* a note", "", " IF c2 $z 0", " IF c3 z2 1   $"]))
        #expect(lines.map(\.row) == ["c1", "c2", "c3"])
        #expect(lines.map(\.column) == ["z1", "$z", "z2"])
        #expect(lines.map(\.value) == [1, 0, 1])
        #expect(lines.map(\.line) == [firstLine, firstLine + 3, firstLine + 4])
        // An undeclared `$` name in field 3 is a comment: the line left is incomplete.
        #expect(lineError([" IF c1 $w 1"])?.line == firstLine)
    }

    /// In fixed format the fields stand at their columns, so a name may hold a blank.
    @Test func indicatorLinesAreReadByColumnPosition() throws {
        let text = [
            "NAME          FIXED", "ROWS", " N  COST", " L  LIM 1", "COLUMNS",
            fixedLine("", "X 1", "COST", "1", "LIM 1") + "       1",
            fixedLine("", "MARKER", "'MARKER'", "", "'INTORG'"),
            fixedLine("", "Z 1", "COST", "1"),
            fixedLine("", "MARKER", "'MARKER'", "", "'INTEND'"),
            "INDICATORS",
            fixedLine("IF", "LIM 1", "Z 1", "1"),
            "ENDATA", "",
        ].joined(separator: "\n")
        let lines = try MPSFormat.indicatorLines(in: text, fixed: true)
        #expect(lines.count == 1)
        #expect(lines.first?.row == "LIM 1")
        #expect(lines.first?.column == "Z 1")
        #expect(lines.first?.value == 1)
        #expect(lines.first?.line == 11)
    }

    /// A malformed line is a syntax error of the document for the reader too.
    @Test func aMalformedLineIsASyntaxErrorOfTheDocument() {
        let diagnostic = invalidModelDiagnostic { try MPSFormat.read(document([" IF c1 z1 2"])) }
        guard case .syntax(let line, _)? = diagnostic?.kind else {
            Issue.record("expected a syntax diagnostic, got \(String(describing: diagnostic?.kind))")
            return
        }
        #expect(line == firstLine)
    }

    // MARK: IO-02.2, validation

    @Test(arguments: invalidIndicators)
    func indicatorsAreValidated(_ invalid: InvalidIndicator) {
        var options = MPSFormat.ReadOptions()
        options.keepFreeRows = invalid.keepFreeRows
        let diagnostic = invalidModelDiagnostic { try MPSFormat.read(invalid.text, options: options) }
        #expect(diagnostic?.message.contains("'\(invalid.row)'") == true, "\(String(describing: diagnostic?.message))")
    }

    /// The error of a second indicator names the line of the second.
    @Test func theSecondIndicatorOfARowIsNamedByItsLine() {
        let diagnostic = invalidModelDiagnostic { try MPSFormat.read(document([" IF c1 z1 1", " IF c2 z1 1", " IF c1 z2 0"])) }
        guard case .syntax(let line, _)? = diagnostic?.kind else {
            Issue.record("expected a syntax diagnostic, got \(String(describing: diagnostic?.kind))")
            return
        }
        #expect(line == firstLine + 2)
    }

    /// Indicators that are in order pass the validation: a binary by the reader's default
    /// (an integer column without a bound), one with the bounds 0 and 1 given after the
    /// section, one declared by BV, one binary on two rows.
    @Test func indicatorsInOrderPassTheValidation() throws {
        let text = document(
            [" IF c1 z1 1", " IF c2 z1 0", " IF c3 $z 1"], boundsAfter: [" UP bnd z1 1", " BV bnd $z"])
        _ = try MPSFormat.read(text)
    }

    // MARK: IO-02.3, the M

    @Test func bigMFromActivity() {
        let box = activity([1, 1], lower: [0, 0], upper: [10, 10])
        #expect(IndicatorRows.bigM(activity: box, row: 0, side: .atMost, bound: 4) == 16)
        #expect(IndicatorRows.bigM(activity: box, row: 0, side: .atLeast, bound: 4) == 4)
        // 0 when M would be negative: the row holds on the whole box.
        #expect(IndicatorRows.bigM(activity: box, row: 0, side: .atMost, bound: 30) == 0)
        #expect(IndicatorRows.bigM(activity: box, row: 0, side: .atLeast, bound: -1) == 0)
        // An unbounded column: no M on the side that needs its bound, the M on the other.
        let open = activity([1, 1], lower: [0, 0], upper: [10, .infinity])
        #expect(IndicatorRows.bigM(activity: open, row: 0, side: .atMost, bound: 4) == nil)
        #expect(IndicatorRows.bigM(activity: open, row: 0, side: .atLeast, bound: 4) == 4)
        let mixed = activity([1, -1], lower: [0, 0], upper: [10, .infinity])
        #expect(IndicatorRows.bigM(activity: mixed, row: 0, side: .atLeast, bound: 4) == nil)
        #expect(IndicatorRows.bigM(activity: mixed, row: 0, side: .atMost, bound: 4) == 6)
    }

    /// A double M below the exact one cuts off a vertex of the box (IndicatorRows.lean, I6),
    /// so the M is rounded upward: on rows whose sum, or whose difference with b, is no
    /// double, it is the next double above, where rounding to nearest gives one below.
    @Test func bigMIsNeverBelowTheExactValue() {
        // x + y with x ≤ 1 and y ≤ 2⁻⁶⁰ is at most 1 + 2⁻⁶⁰, which is no double (the nearest
        // is 1). With b = 0.5 the exact M is 0.5 + 2⁻⁶⁰; 1 − 0.5 = 0.5 is below it.
        let inexactSum = activity([1, 1], lower: [0, 0], upper: [1, tiny])
        let fromSum = IndicatorRows.bigM(activity: inexactSum, row: 0, side: .atMost, bound: 0.5)
        #expect(fromSum == 0.5 + 1.0.ulp)
        // x ≤ 1 and b = −2⁻⁶⁰: the sum is exact, the exact M is 1 + 2⁻⁶⁰ and the difference
        // rounds to 1.
        let one = activity([1], lower: [0], upper: [1])
        #expect(IndicatorRows.bigM(activity: one, row: 0, side: .atMost, bound: -tiny) == 1.0.nextUp)
        // The mirror: x ≥ 1 with x ≥ −2⁻⁶⁰, exact M 1 + 2⁻⁶⁰.
        let below = activity([1], lower: [-tiny], upper: [1])
        #expect(IndicatorRows.bigM(activity: below, row: 0, side: .atLeast, bound: 1) == 1.0.nextUp)
        // x + y ≥ −0.5 with x ≥ −1 and y ≥ −2⁻⁶⁰: exact M 0.5 + 2⁻⁶⁰.
        let inexactMinimum = activity([1, 1], lower: [-1, -tiny], upper: [0, 0])
        #expect(IndicatorRows.bigM(activity: inexactMinimum, row: 0, side: .atLeast, bound: -0.5) == 0.5 + 1.0.ulp)
    }

    /// The binary in its own row (IndicatorRows.lean, I8 as corrected): the M is the one of
    /// the activity with the binary at the value that switches the indicator off. For value 0
    /// that is z = 1, so the binary's coefficient counts.
    @Test func theBinaryInItsOwnRowGetsTheProvedM() {
        // x + z ≤ 4 with x in [0, 10]. Value 0: the M over the row without the binary, 6,
        // cuts off (x, z) = (10, 1); the proved M is 10 + 1 − 4.
        let less = activity([1, 1], lower: [0, 0], upper: [10, 1])
        #expect(IndicatorRows.bigM(activity: less, row: 0, side: .atMost, bound: 4, binaryCoefficient: 1, value: 1) == 6)
        #expect(IndicatorRows.bigM(activity: less, row: 0, side: .atMost, bound: 4, binaryCoefficient: 1, value: 0) == 7)
        // x − z ≥ 4: value 0 needs 4 − 0 + 1; 4 cuts off (0, 1).
        let greater = activity([1, -1], lower: [0, 0], upper: [10, 1])
        #expect(IndicatorRows.bigM(activity: greater, row: 0, side: .atLeast, bound: 4, binaryCoefficient: -1, value: 1) == 4)
        #expect(IndicatorRows.bigM(activity: greater, row: 0, side: .atLeast, bound: 4, binaryCoefficient: -1, value: 0) == 5)
        // x − z ≤ 4, value 0: 10 − 1 − 4.
        #expect(IndicatorRows.bigM(activity: greater, row: 0, side: .atMost, bound: 4, binaryCoefficient: -1, value: 0) == 5)
    }

    // MARK: IO-02.4, a ≤ row

    @Test(arguments: [0, 1])
    func aLessRowHoldsExactlyWhenActive(value: Int) {
        // x + y ≤ 4 over [0, 10]²: M = 16.
        let box = activity([1, 1], lower: [0, 0], upper: [10, 10])
        guard let m = IndicatorRows.bigM(activity: box, row: 0, side: .atMost, bound: 4) else {
            Issue.record("no M")
            return
        }
        let new = IndicatorRows.rewrittenAtMost(bound: 4, value: value, bigM: m)
        #expect(new.binaryCoefficient == (value == 1 ? 16 : -16))
        #expect(new.bound == (value == 1 ? 20 : 4))
        var wrong: [String] = []
        var switchedOff = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                for y in stride(from: 0.0, through: 10, by: 0.5) {
                    let holds = x + y + new.binaryCoefficient * z <= new.bound
                    let wanted = Int(z) != value || x + y <= 4
                    if holds != wanted { wrong.append("(\(x), \(y), \(z))") }
                    if Int(z) != value && x + y > 4 { switchedOff += 1 }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) points, the first \(wrong.prefix(3))")
        #expect(switchedOff > 0)
    }

    /// The binary in its own row, x + z ≤ 4 with x in [0, 10]: the new row holds exactly
    /// when z differs from the value or the row, the binary's term included, holds.
    @Test(arguments: [0, 1])
    func aLessRowWithItsBinaryHoldsExactlyWhenActive(value: Int) {
        let box = activity([1, 1], lower: [0, 0], upper: [10, 1])
        guard
            let m = IndicatorRows.bigM(
                activity: box, row: 0, side: .atMost, bound: 4, binaryCoefficient: 1, value: value)
        else {
            Issue.record("no M")
            return
        }
        let new = IndicatorRows.rewrittenAtMost(bound: 4, binaryCoefficient: 1, value: value, bigM: m)
        #expect(new.binaryCoefficient == (value == 1 ? 7 : -6))
        #expect(new.bound == (value == 1 ? 10 : 4))
        var wrong: [String] = []
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                let holds = x + new.binaryCoefficient * z <= new.bound
                let wanted = Int(z) != value || x + z <= 4
                if holds != wanted { wrong.append("(\(x), \(z))") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) points, the first \(wrong.prefix(3))")
    }

    /// The numbers of the new row are sums, and they are rounded to the side that cuts off
    /// nothing: the raised right-hand side upward, the binary's coefficient downward.
    @Test func theNewLessRowIsRoundedToTheSideThatCutsNothingOff() {
        // b = 2⁻⁶⁰ and M = 1: b + M is no double, and the nearest, 1, is below it.
        let raised = IndicatorRows.rewrittenAtMost(bound: tiny, value: 1, bigM: 1)
        #expect(raised.bound == 1.0.nextUp)
        #expect(raised.binaryCoefficient == 1)
        // At z = 1 the row reads aᵀx ≤ bound − M: not below b, and above it by less than one
        // spacing of the doubles at b + M.
        #expect(raised.bound - raised.binaryCoefficient >= tiny)
        #expect(raised.bound - raised.binaryCoefficient - tiny < 1.0.ulp)
        // The binary's own coefficient −2⁻⁶⁰: a_z + M is no double; downward it is the double
        // below 1.
        let own = IndicatorRows.rewrittenAtMost(bound: 4, binaryCoefficient: -tiny, value: 1, bigM: 1)
        #expect(own.binaryCoefficient == 1.0.nextDown)
        #expect(own.bound == 5)
        // Value 0: a_z − M downward, and b kept.
        let off = IndicatorRows.rewrittenAtMost(bound: 4, binaryCoefficient: -tiny, value: 0, bigM: 1)
        #expect(off.binaryCoefficient == (-1.0).nextDown)
        #expect(off.bound == 4)
    }

    // MARK: IO-02.5, ≥ rows and equalities

    @Test(arguments: [0, 1])
    func greaterAndEqualRowsAreRewritten(value: Int) {
        let box = activity([1, 1], lower: [0, 0], upper: [10, 10])
        // x + y ≥ 4: M = 4, one row, in place.
        let greater = IndicatorRows.rows(name: "r", lower: 4, upper: .infinity, value: value, activity: box, row: 0) ?? []
        #expect(greater.map(\.name) == ["r"])
        #expect(greater.map(\.binaryCoefficient) == [value == 1 ? -4 : 4])
        #expect(greater.map(\.lower) == [value == 1 ? 0 : 4])
        #expect(greater.map(\.upper) == [.infinity])
        // x + y = 4: the ≤ half in place with M = 16, the ≥ half as the new row r_ge with M = 4.
        let equal = IndicatorRows.rows(name: "r", lower: 4, upper: 4, value: value, activity: box, row: 0) ?? []
        let coefficients: [Double] = value == 1 ? [16, -4] : [-16, 4]
        let lowers: [Double] = value == 1 ? [-.infinity, 0] : [-.infinity, 4]
        let uppers: [Double] = value == 1 ? [20, .infinity] : [4, .infinity]
        #expect(equal.map(\.name) == ["r", "r_ge"])
        #expect(equal.map(\.binaryCoefficient) == coefficients)
        #expect(equal.map(\.lower) == lowers)
        #expect(equal.map(\.upper) == uppers)

        var wrongGreater = 0
        var wrongEqual = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                for y in stride(from: 0.0, through: 10, by: 0.5) {
                    let s = x + y
                    if greater.allSatisfy({ holds($0, s, z) }) != (Int(z) != value || s >= 4) { wrongGreater += 1 }
                    if equal.allSatisfy({ holds($0, s, z) }) != (Int(z) != value || s == 4) { wrongEqual += 1 }
                }
            }
        }
        #expect(wrongGreater == 0)
        #expect(wrongEqual == 0)
    }

    /// A `≤` row stays one row, the one of step IO-02.4.
    @Test func aLessRowStaysOneRow() {
        let box = activity([1, 1], lower: [0, 0], upper: [10, 10])
        let less = IndicatorRows.rows(name: "r", lower: -.infinity, upper: 4, value: 1, activity: box, row: 0) ?? []
        #expect(less.map(\.name) == ["r"])
        #expect(less.map(\.binaryCoefficient) == [16])
        #expect(less.map(\.lower) == [-.infinity])
        #expect(less.map(\.upper) == [20])
    }

    /// A ranged row, 2 ≤ x + y ≤ 4, is read as an equality is: the `≤` half in place, the `≥`
    /// half as `_ge`, each with its own M (16 and 2).
    @Test(arguments: [0, 1])
    func aRangedRowIsRewrittenAsItsTwoHalves(value: Int) {
        let box = activity([1, 1], lower: [0, 0], upper: [10, 10])
        let ranged = IndicatorRows.rows(name: "r", lower: 2, upper: 4, value: value, activity: box, row: 0) ?? []
        let coefficients: [Double] = value == 1 ? [16, -2] : [-16, 2]
        #expect(ranged.map(\.name) == ["r", "r_ge"])
        #expect(ranged.map(\.binaryCoefficient) == coefficients)
        var wrong = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                for y in stride(from: 0.0, through: 10, by: 0.5) {
                    let s = x + y
                    if ranged.allSatisfy({ holds($0, s, z) }) != (Int(z) != value || (2 <= s && s <= 4)) { wrong += 1 }
                }
            }
        }
        #expect(wrong == 0)
    }

    /// The binary in its own `≥` row, x − z ≥ 4 with x in [0, 10] (I8, the mirror).
    @Test(arguments: [0, 1])
    func aGreaterRowWithItsBinaryHoldsExactlyWhenActive(value: Int) {
        let box = activity([1, -1], lower: [0, 0], upper: [10, 1])
        let rows = IndicatorRows.rows(
            name: "r", lower: 4, upper: .infinity, binaryCoefficient: -1, value: value, activity: box, row: 0) ?? []
        #expect(rows.map(\.binaryCoefficient) == [value == 1 ? -5 : 4])
        #expect(rows.map(\.lower) == [value == 1 ? 0 : 4])
        var wrong = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                if rows.allSatisfy({ holds($0, x, z) }) != (Int(z) != value || x - z >= 4) { wrong += 1 }
            }
        }
        #expect(wrong == 0)
    }

    /// A half whose activity is infinite gives no rows at all; the row is then unsupported.
    /// A row without a finite side has nothing to switch and stays as it is.
    @Test func aHalfWithoutAFiniteActivityGivesNoRows() {
        let open = activity([1, 1], lower: [0, 0], upper: [10, .infinity])
        #expect(IndicatorRows.rows(name: "r", lower: 4, upper: 4, value: 1, activity: open, row: 0) == nil)
        #expect(IndicatorRows.rows(name: "r", lower: -.infinity, upper: 4, value: 1, activity: open, row: 0) == nil)
        #expect(IndicatorRows.rows(name: "r", lower: 4, upper: .infinity, value: 1, activity: open, row: 0)?.count == 1)
        let free = IndicatorRows.rows(
            name: "r", lower: -.infinity, upper: .infinity, binaryCoefficient: 3, value: 1, activity: open, row: 0) ?? []
        #expect(free.map(\.name) == ["r"])
        #expect(free.map(\.binaryCoefficient) == [3])
        #expect(free.map(\.lower) == [-.infinity])
        #expect(free.map(\.upper) == [.infinity])
    }

    /// The `≥` half is rounded the other way round: the lowered right-hand side downward,
    /// the binary's coefficient upward.
    @Test func theNewGreaterRowIsRoundedToTheSideThatCutsNothingOff() {
        let lowered = IndicatorRows.rewrittenAtLeast(bound: -tiny, value: 1, bigM: 1)
        #expect(lowered.bound == (-1.0).nextDown)
        #expect(lowered.binaryCoefficient == -1)
        let own = IndicatorRows.rewrittenAtLeast(bound: 4, binaryCoefficient: tiny, value: 1, bigM: 1)
        #expect(own.binaryCoefficient == (-1.0).nextUp)
        #expect(own.bound == 3)
        let off = IndicatorRows.rewrittenAtLeast(bound: 4, binaryCoefficient: tiny, value: 0, bigM: 1)
        #expect(off.binaryCoefficient == 1.0.nextUp)
        #expect(off.bound == 4)
    }

    // MARK: IO-02.6, the reader converts

    /// c1: x ≤ 4, c2: x ≥ 1, c3: x = 2, with x in [0, 10]. By hand: c1, value 1, M = 10 − 4;
    /// c2, value 0, M = 1 − 0; c3, value 1, M = 10 − 2 for its ≤ half and 2 − 0 for its ≥ half.
    @Test func anIndicatorFileReadsAsBigMRows() {
        guard let lp = readProblem(document([" IF c1 z1 1", " IF c2 z1 0", " IF c3 $z 1"])) else { return }
        #expect(lp.names.rows == ["c1", "c2", "c3", "c3_ge"])
        #expect(lp.names.columns == ["x", "z1", "z2", "$z"])
        #expect(lp.m == 4)
        #expect(lp.rl == [-.infinity, 1, -.infinity, 0])
        #expect(lp.ru == [10, .infinity, 10, .infinity])
        #expect(["c1", "c2", "c3", "c3_ge"].map { entry(lp, $0, "x") } == [1, 1, 1, 1])
        #expect(["c1", "c2", "c3", "c3_ge"].map { entry(lp, $0, "z1") } == [6, 1, 0, 0])
        #expect(["c1", "c2", "c3", "c3_ge"].map { entry(lp, $0, "z2") } == [0, 0, 0, 0])
        #expect(["c1", "c2", "c3", "c3_ge"].map { entry(lp, $0, "$z") } == [0, 0, 8, -2])
        #expect(lp.nnz == 8)
        // The objective, the columns and their bounds are left alone.
        #expect(lp.c == [1, 1, 1, 1])
        #expect(lp.c0 == 0)
        #expect(lp.sense == .minimize)
        #expect(lp.xl == [0, 0, 0, 0])
        #expect(lp.xu == [10, 1, 1, 1])
        #expect(lp.integerColumns == [1, 2, 3])
    }

    /// The M is taken over the file's final bounds: here x's upper bound is given again, as
    /// 20, in a BOUNDS section after the indicators.
    @Test func theConversionUsesTheBoundsOfTheWholeFile() {
        guard let lp = readProblem(document([" IF c1 z1 1"], boundsAfter: [" UP bnd x 20"])) else { return }
        #expect(entry(lp, "c1", "z1") == 16)
        #expect(lp.ru.first == 20)
    }

    @Test func unboundedIndicatorsStayUnsupported() {
        // x has no upper bound: the ≤ row c1 and the equality c3 need one, the ≥ row c2 does not.
        let less = unsupportedMessage { try MPSFormat.read(document([" IF c1 z1 1"], boundsAfter: [" PL bnd x"])) }
        #expect(less == "indicator row c1 needs a finite activity bound")
        let equal = unsupportedMessage { try MPSFormat.read(document([" IF c3 z1 0"], boundsAfter: [" PL bnd x"])) }
        #expect(equal == "indicator row c3 needs a finite activity bound")
        if let lp = readProblem(document([" IF c2 z1 1"], boundsAfter: [" PL bnd x"])) {
            #expect(entry(lp, "c2", "z1") == -1)
            #expect(lp.rl == [-.infinity, 0, 2])
        }
    }

    @Test(arguments: ["LAZYCONS", "USERCUTS", "QUADOBJ", "QMATRIX", "QSECTION", "QCMATRIX", "SOS", "PWLOBJ", "GENCONS", "CSECTION"])
    func lazyConstraintsAreStillRefused(_ section: String) {
        let message = unsupportedMessage { try MPSFormat.read(head + "\(section)\n    x x 1\nENDATA\n") }
        #expect(message == "the MPS section \(section) is outside linear programming")
        // Also after a section INDICATORS that reads.
        let after = unsupportedMessage {
            try MPSFormat.read(document([" IF c1 z1 1"], then: [section, "    x x 1"]))
        }
        #expect(after == "the MPS section \(section) is outside linear programming")
    }

    /// A ranged row, 1 ≤ x ≤ 4 by RANGES, reads as its two halves: M = 6 and M = 1.
    @Test func aRangedRowOfAFileReadsAsTwoRows() {
        guard let lp = readProblem(document([" IF c1 z1 1"], then: ["RANGES", "    rng c1 3"])) else { return }
        #expect(lp.names.rows == ["c1", "c2", "c3", "c1_ge"])
        #expect(lp.rl == [-.infinity, 1, 2, 0])
        #expect(lp.ru == [10, .infinity, 2, .infinity])
        #expect(entry(lp, "c1", "z1") == 6)
        #expect(entry(lp, "c1_ge", "z1") == -1)
        #expect(entry(lp, "c1_ge", "x") == 1)
    }

    /// The new row of an equality `r` is named `r_ge`; where the file has a row of that name
    /// already, underscores are added until the name is free.
    @Test func theNewRowTakesANameThatIsFree() {
        let text = """
            NAME t
            ROWS
             N obj
             E r
             L r_ge
            COLUMNS
                x obj 1 r 1
                x r_ge 1
                M1 'MARKER' 'INTORG'
                z obj 1
                M2 'MARKER' 'INTEND'
            RHS
                rhs r 2 r_ge 7
            BOUNDS
             UP bnd x 10
            INDICATORS
             IF r z 1
            ENDATA

            """
        guard let lp = readProblem(text) else { return }
        #expect(lp.names.rows == ["r", "r_ge", "r_ge_"])
        #expect(lp.rl == [-.infinity, -.infinity, 0])
        #expect(lp.ru == [10, 7, .infinity])
        #expect(["r", "r_ge", "r_ge_"].map { entry(lp, $0, "x") } == [1, 1, 1])
        #expect(["r", "r_ge", "r_ge_"].map { entry(lp, $0, "z") } == [8, 0, -2])
    }

    /// The binary in its own row, x + z ≤ 4 with value 0: the proved M is 10 + 1 − 4 = 7, so
    /// the binary's coefficient becomes 1 − 7, and (x, z) = (10, 1) is kept.
    @Test func theBinaryInItsOwnRowReadsWithTheProvedM() {
        let text = """
            NAME t
            ROWS
             N obj
             L c
            COLUMNS
                x obj 1 c 1
                M1 'MARKER' 'INTORG'
                z obj 5 c 1
                M2 'MARKER' 'INTEND'
            RHS
                rhs c 4 obj -3
            BOUNDS
             UP bnd x 10
            INDICATORS
             IF c z 0
            ENDATA

            """
        guard let lp = readProblem(text) else { return }
        #expect(entry(lp, "c", "z") == -6)
        #expect(entry(lp, "c", "x") == 1)
        #expect(lp.ru == [4])
        #expect(lp.m == 1)
        // The binary's objective coefficient and the objective's constant are as written.
        #expect(lp.c == [1, 5])
        #expect(lp.c0 == 3)
    }

    /// A section without lines changes nothing.
    @Test func anEmptySectionReadsAsNoSection() {
        guard let with = readProblem(document([])), let without = readProblem(head + "ENDATA\n") else { return }
        #expect(fingerprint(with) == fingerprint(without))
    }

    // MARK: After the corpus: a binary fixed by its bounds

    /// Nine of the 39 files of MIPLIB 2017 with the section have an indicator on an integer
    /// column that BOUNDS fix at 0 or at 1 (logs/IO-02.6-corpus.tsv). Such a column is 0 or
    /// 1, which is all the proofs ask of it, so the row is rewritten like any other.
    @Test func aBinaryFixedByItsBoundsCarriesAnIndicator() {
        let text = document(
            [" IF c1 z1 1", " IF c2 z2 0", " IF c3 $z 1"],
            boundsAfter: [" FX bnd z1 1", " FX bnd z2 0", " UP bnd $z 0"])
        guard let lp = readProblem(text) else { return }
        #expect(lp.names.rows == ["c1", "c2", "c3", "c3_ge"])
        #expect(lp.xl == [0, 1, 0, 0])
        #expect(lp.xu == [10, 1, 0, 0])
        #expect(entry(lp, "c1", "z1") == 6)
        #expect(entry(lp, "c2", "z2") == 1)
        #expect(entry(lp, "c3", "$z") == 8)
        #expect(entry(lp, "c3_ge", "$z") == -2)
        #expect(lp.rl == [-.infinity, 1, -.infinity, 0])
        #expect(lp.ru == [10, .infinity, 10, .infinity])
    }

    /// A fixed binary in its own row: the activity without the binary is taken with the
    /// binary's own bounds, as `RowActivity` asks. x − z ≤ 4 with x in [0, 10] and z fixed at
    /// 1: the row is at most 9, and without the binary at most 10, so M = 6 for value 1 and
    /// 10 − 1 − 4 = 5 for value 0. With the bounds 0 and 1 taken for granted the row without
    /// the binary comes out as at most 9 and the M of value 1 as 5: at z = 0 the new row then
    /// reads x ≤ 9 and cuts off the box above it. The new row must hold exactly when z
    /// differs from the value or x − z ≤ 4.
    @Test(arguments: [0, 1])
    func aFixedBinaryInItsOwnRowGetsTheMOfTheOtherColumns(value: Int) {
        let box = activity([1, -1], lower: [0, 1], upper: [10, 1])
        let m = IndicatorRows.bigM(
            activity: box, row: 0, side: .atMost, bound: 4, binaryCoefficient: -1, binaryBounds: (1, 1), value: value)
        #expect(m == (value == 1 ? 6 : 5))
        let rows = IndicatorRows.rows(
            name: "r", lower: -.infinity, upper: 4, binaryCoefficient: -1, binaryBounds: (1, 1), value: value,
            activity: box, row: 0) ?? []
        #expect(rows.count == 1)
        var wrong = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 10, by: 0.5) {
                if rows.allSatisfy({ holds($0, x, z) }) != (Int(z) != value || x - z <= 4) { wrong += 1 }
            }
        }
        #expect(wrong == 0)
    }

    // MARK: IO-02.7, the golden file

    /// Golden/indicator.mps: the row cap, x + 2y ≤ 6, under `IF cap z 1`; the row need,
    /// x + y ≥ 2; x and y in [0, 5]; z binary. By hand: over the box x + 2y is at most
    /// 5 + 2·5 = 15, so M = 15 − 6 = 9, and the row reads x + 2y + 9z ≤ 15 (b + M = 6 + 9).
    @Test func theGoldenIndicatorModelReads() {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden/indicator.mps")
        let lp: CompiledLP
        do {
            lp = try MPSFormat.read(contentsOf: url)
        } catch {
            Issue.record("Golden/indicator.mps does not read: \(error)")
            return
        }
        #expect(lp.m == 2)
        #expect(lp.n == 3)
        #expect(lp.names.rows == ["cap", "need"])
        #expect(lp.names.columns == ["x", "y", "z"])
        #expect(entry(lp, "cap", "z") == 9)
        #expect(lp.ru == [15, .infinity])
        #expect(lp.rl == [-.infinity, 2])
        #expect(["x", "y"].map { entry(lp, "cap", $0) } == [1, 2])
        #expect(["x", "y", "z"].map { entry(lp, "need", $0) } == [1, 1, 0])
        #expect(lp.xl == [0, 0, 0])
        #expect(lp.xu == [5, 5, 1])
        #expect(lp.integerColumns == [2])
        #expect(lp.c == [1, 1, -3])
        #expect(lp.c0 == 0)
        // The file is laid out in the fixed columns as well: read by position it is the same.
        var byPosition = MPSFormat.ReadOptions()
        byPosition.fixedColumns = true
        let fixed = try? MPSFormat.read(contentsOf: url, options: byPosition)
        #expect(fixed.map(fingerprint) == fingerprint(lp))
        // The row as read holds exactly when z = 0 or x + 2y ≤ 6.
        var wrong = 0
        for z in [0.0, 1.0] {
            for x in stride(from: 0.0, through: 5, by: 0.25) {
                for y in stride(from: 0.0, through: 5, by: 0.25) {
                    let activity = lp.rowActivity([x, y, z])
                    let holds = activity.first.map { $0 <= lp.ru[0] } ?? false
                    if holds != (z == 0 || x + 2 * y <= 6) { wrong += 1 }
                }
            }
        }
        #expect(wrong == 0)
    }

    // MARK: After step 7: no negative zero

    /// A side that comes out as b − M = 0 is +0, not −0: x ≥ 4 with M = 4 and value 1 reads
    /// x − 4z ≥ 0. The two are equal as numbers, but a −0 would be written as `-0.0`.
    @Test func aSideThatComesOutAsZeroIsPlusZero() {
        let lowered = IndicatorRows.rewrittenAtLeast(bound: 4, value: 1, bigM: 4)
        #expect(lowered.bound == 0)
        #expect(lowered.bound.sign == .plus)
        #expect(IndicatorRows.sumDown(4, -4).sign == .plus)
        #expect(IndicatorRows.sumDown(0, 0).sign == .plus)
        #expect(IndicatorRows.sumDown(1, -tiny) == 1.0.nextDown)
        #expect(IndicatorRows.sumDown(0, -3) == -3)
        // Through the reader: c2 is x ≥ 1 with x in [0, 10], so M = 1, and with value 1 its
        // side comes out as 1 − 1.
        guard let lp = readProblem(document([" IF c2 z1 1"])) else { return }
        #expect(lp.rl == [-.infinity, 0, 2])
        #expect(lp.rl.map(\.sign) == [.minus, .plus, .plus])
        #expect(MPSFormat.write(lp).contains("-0.0") == false)
    }
}
