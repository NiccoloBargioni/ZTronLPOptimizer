// Review of group IO-02 (the MPS section INDICATORS read as big-M rows; specification v0.2
// §9.3, rows IO-02.1 to IO-02.7). Two suites:
//
// - `ReviewIO02FindingTests`: one bare failing test per finding of the review, red on the
//   tree as reviewed (state after kit IO-02.7b). Each comment says what fails and by how much.
// - `ReviewIO02ConfirmationTests`: green tests for what the review checked and found sound
//   and the group's own tests do not pin, and the tests that kill the mutants the group's
//   tests let pass (the report's mutants table names them).
//
// The exact checks add doubles and products of doubles with no rounding (`ExactSum`, from
// DualBoundTests+Oracle.swift in this target). Target: ZTronLPCoreTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

// MARK: - Helpers

/// SplitMix64: a seeded stream, the same numbers on every run.
private struct ReviewIO02Random {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func pick<T>(_ values: [T]) -> T { values[below(values.count)] }
    mutating func oneIn(_ n: Int) -> Bool { below(n) == 0 }
}

/// Everything a read problem holds, as one number (FNV-1a over a text of its fields, the
/// doubles by their bits): the fingerprint of the group's `aFileWithoutTheSectionReadsAsBefore`.
private func reviewFingerprint(_ lp: CompiledLP) -> UInt64 {
    func bits(_ values: [Double]) -> String { values.map(\.bitPattern).description }
    var text = "\(lp.m) \(lp.n) \(lp.sense) \(lp.c0.bitPattern)"
    text += lp.a.colStart.description + lp.a.rowIndex.description + bits(lp.a.values)
    text += bits(lp.c) + bits(lp.xl) + bits(lp.xu) + bits(lp.rl) + bits(lp.ru)
    text += lp.integerColumns.description + lp.names.columns.description + lp.names.rows.description
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
    return hash
}

/// The entries of row `i` of a read problem by column, and its sides.
private struct ReviewRow: Equatable {
    var entries: [Int: Double]
    var lower: Double
    var upper: Double
}

private func reviewRow(_ lp: CompiledLP, _ i: Int) -> ReviewRow {
    var entries: [Int: Double] = [:]
    for p in lp.aT.range(ofColumn: i) { entries[Int(lp.aT.rowIndex[p])] = lp.aT.values[p] }
    return ReviewRow(entries: entries, lower: lp.rl[i], upper: lp.ru[i])
}

/// The entry of a named row in a named column: 0 when none is stored, `nil` when the
/// problem has no such row or column.
private func reviewEntry(_ lp: CompiledLP, _ row: String, _ column: String) -> Double? {
    guard let i = lp.names.rows.firstIndex(of: row), let j = lp.names.columns.firstIndex(of: column) else { return nil }
    return reviewRow(lp, i).entries[j] ?? 0
}

/// The sign of Σ a·x + c·z − t, with no rounding.
private func exactSign(_ terms: [(Double, Double)], _ c: Double, _ z: Double, minus t: Double) -> Int {
    var sum = ExactSum()
    for (a, x) in terms { sum.add(a, times: x) }
    sum.add(c, times: z)
    sum.add(-t)
    return sum.sign
}

// MARK: - The models of the exact check

/// A column of a generated row other than the binary.
private struct FuzzColumn {
    var name: String
    var coefficient: Double
    var lower: Double
    var upper: Double
    var integer: Bool
}

/// A generated row under an indicator (or not).
private struct FuzzRow {
    var name: String
    var type: String
    var rhs: Double
    var range: Double?
    var others: [FuzzColumn]
    /// A column of coefficient 0 in the row with no bounds (`FR`): the reader drops the entry.
    var zeroColumn: String?
    var binary: String
    /// 0: the binary is not in the row.
    var binaryCoefficient: Double
    /// "BV", "FX 0" or "FX 1".
    var binaryBound: String
    var value: Int
    var indicator: Bool
}

private let smallCoefficients: [Double] = [
    1, -1, 0.1, -0.1, 1.0 / 3, -1.0 / 3, 2.5, -7, 0.7, 1e-5, 12345.678, -0.3, 3, 0x1p-30, 3e-7,
]
/// With bounds in [−1, 1] only, so that no contribution is above 1e15.
private let largeCoefficients: [Double] = [1e15, -1e15, 4.5e14, 1e15 / 3, -999_999_999_999_999.9, 0x1p49 + 1]
private let generalBounds: [Double] = [0, 1, -1, 0.1, 1.0 / 3, -1.0 / 3, 2.5, 10, -3, 1e-7, 0.5, 7.25, 100]
private let smallBounds: [Double] = [0, 1, -1, 0.1, 1.0 / 3, -1.0 / 3, 0.5, -0.5]
private let rightHandSides: [Double] = [
    0, 4, -4, 0.1, 1.0 / 3, -0.7, 1e15, -1e15, 0x1p53, -0x1p53, 0x1p60, -0x1p60, 1e19, -1e19, 12.5, 3e-9,
    0x1p53 + 2, 1e15 + 1, 0.30000000000000004, -2.5,
]
private let ranges: [Double] = [0, 0.5, 1.0 / 3, 2, 1e15, 0.1, 7]
/// The binary's own coefficient: 3e15 is a contribution `RowActivity` counts and does not sum.
private let binaryCoefficients: [Double] = [1, -1, 0.1, -0.1, 2.5, -7, 1.0 / 3, 1e15, -1e15, 3e15, -3e15, 0.7]

private func fuzzRows(_ random: inout ReviewIO02Random, count: Int, model: Int) -> [FuzzRow] {
    var rows: [FuzzRow] = []
    for k in 0..<count {
        let name = "r\(model)_\(k)"
        var others: [FuzzColumn] = []
        for t in 0..<random.below(5) {
            let large = random.oneIn(6)
            let coefficient = large ? random.pick(largeCoefficients) : random.pick(smallCoefficients)
            let pool = large ? smallBounds : generalBounds
            var lower = random.pick(pool)
            var upper = random.oneIn(6) ? lower : random.pick(pool)
            if lower > upper { swap(&lower, &upper) }
            others.append(FuzzColumn(
                name: "x\(model)_\(k)_\(t)", coefficient: coefficient, lower: lower, upper: upper,
                integer: random.oneIn(4)))
        }
        let type = random.pick(["L", "G", "E", "L", "G", "E"])
        var range: Double? = nil
        if random.oneIn(4) {
            let r = random.pick(ranges)
            range = type == "E" && random.oneIn(2) ? -r : r
        }
        let inRow = random.oneIn(3)
        rows.append(FuzzRow(
            name: name, type: type, rhs: random.pick(rightHandSides), range: range, others: others,
            zeroColumn: random.oneIn(10) ? "f\(model)_\(k)" : nil, binary: "z\(model)_\(k)",
            binaryCoefficient: inRow ? random.pick(binaryCoefficients) : 0,
            binaryBound: random.pick(["BV", "BV", "BV", "BV", "FX 0", "FX 1"]), value: random.below(2),
            indicator: !random.oneIn(8)))
    }
    return rows
}

/// The free MPS text of generated rows, with or without the section INDICATORS.
private func fuzzText(_ rows: [FuzzRow], indicators: Bool) -> String {
    var lines = ["NAME REVIEWIO02", "ROWS", " N obj"]
    for row in rows { lines.append(" \(row.type) \(row.name)") }
    lines.append("COLUMNS")
    for row in rows {
        for c in row.others where !c.integer { lines.append("    \(c.name) \(row.name) \(c.coefficient)") }
        if let f = row.zeroColumn { lines.append("    \(f) \(row.name) 0") }
    }
    lines.append("    M1 'MARKER' 'INTORG'")
    for row in rows {
        for c in row.others where c.integer { lines.append("    \(c.name) \(row.name) \(c.coefficient)") }
        lines.append(
            "    \(row.binary) obj 1" + (row.binaryCoefficient != 0 ? " \(row.name) \(row.binaryCoefficient)" : ""))
    }
    lines.append("    M2 'MARKER' 'INTEND'")
    lines.append("RHS")
    for row in rows { lines.append("    rhs \(row.name) \(row.rhs)") }
    lines.append("RANGES")
    for row in rows { if let r = row.range { lines.append("    rng \(row.name) \(r)") } }
    lines.append("BOUNDS")
    for row in rows {
        for c in row.others {
            if c.lower == c.upper {
                lines.append(" FX bnd \(c.name) \(c.lower)")
            } else {
                lines.append(" LO bnd \(c.name) \(c.lower)")
                lines.append(" UP bnd \(c.name) \(c.upper)")
            }
        }
        if let f = row.zeroColumn { lines.append(" FR bnd \(f)") }
        lines.append(row.binaryBound == "BV" ? " BV bnd \(row.binary)" : " \(row.binaryBound.prefix(2)) bnd \(row.binary) \(row.binaryBound.suffix(1))")
    }
    if indicators {
        lines.append("INDICATORS")
        for row in rows where row.indicator { lines.append(" IF \(row.name) \(row.binary) \(row.value)") }
    }
    lines.append("ENDATA")
    return lines.joined(separator: "\n") + "\n"
}

/// What the exact check of one indicator found.
private struct ExactCheck {
    var indicators = 0
    var halves = 0
    var vertices = 0
    /// Box points the indicator allows that a rewritten row cuts off (must stay 0).
    var cutOff: [String] = []
    /// Vertices the indicator forbids that the rewritten rows let through.
    var letThrough = 0
    /// The largest amount by which a rewritten row at z = value is looser than the row, in
    /// units of the spacings of the doubles at the new side and at the new coefficient.
    var largestExcessInSpacings = 0.0
    /// Halves whose looseness is above twice the spacings at the new side and the new
    /// coefficient (the bound the doc comment of `rewrittenAtMost` states, with a factor 2
    /// for a rounding across a power of two).
    var tooLoose: [String] = []
}

/// Compares, with no rounding, every row of `withSection` that an indicator switches with the
/// same row of `without` (the file read without the section INDICATORS): for z in {0, 1} the
/// rewritten rows must hold on every point of the box when z differs from the value, must
/// keep every point of the row when z is the value, and may let through only what the
/// rounding of `b + M` allows.
private func exactCheck(
    _ rows: [FuzzRow], without p0: CompiledLP, withSection p1: CompiledLP, into check: inout ExactCheck
) {
    let rowIndex = Dictionary(uniqueKeysWithValues: p1.names.rows.enumerated().map { ($0.element, $0.offset) })
    let columnIndex = Dictionary(uniqueKeysWithValues: p1.names.columns.enumerated().map { ($0.element, $0.offset) })
    for row in rows {
        guard let i = p0.names.rows.firstIndex(of: row.name), let jz = columnIndex[row.binary] else {
            check.cutOff.append("\(row.name): not read")
            continue
        }
        let original = reviewRow(p0, i)
        if !row.indicator {
            if reviewRow(p1, i) != original { check.cutOff.append("\(row.name): a row without an indicator changed") }
            continue
        }
        check.indicators += 1
        let a0 = original.entries[jz] ?? 0
        var others = original.entries
        others[jz] = nil
        let columns = others.keys.sorted()
        let twoSided = original.lower > -.infinity && original.upper < .infinity
        var halves = [reviewRow(p1, i)]
        if twoSided {
            guard let k = rowIndex[row.name + "_ge"] else {
                check.cutOff.append("\(row.name): no row \(row.name)_ge")
                continue
            }
            halves.append(reviewRow(p1, k))
        }
        for half in halves {
            var rest = half.entries
            rest[jz] = nil
            if rest != others { check.cutOff.append("\(row.name): the other coefficients changed") }
        }
        let v = Double(row.value)
        let maxTerms = columns.map { j in (others[j]!, others[j]! > 0 ? p0.xu[j] : p0.xl[j]) }
        let minTerms = columns.map { j in (others[j]!, others[j]! > 0 ? p0.xl[j] : p0.xu[j]) }
        for half in halves {
            check.halves += 1
            let az = half.entries[jz] ?? 0
            for z in [0.0, 1.0] {
                if z != v {
                    // Off: the half holds on the whole box.
                    if half.upper < .infinity, exactSign(maxTerms, az, z, minus: half.upper) > 0 {
                        check.cutOff.append("\(row.name) z=\(z): the ≤ half cuts the box (off)")
                    }
                    if half.lower > -.infinity, exactSign(minTerms, az, z, minus: half.lower) < 0 {
                        check.cutOff.append("\(row.name) z=\(z): the ≥ half cuts the box (off)")
                    }
                    continue
                }
                // On: the half's threshold on Σ a·x is not inside the row's, unless it is
                // beyond the box anyway.
                if half.upper < .infinity {
                    var excess = ExactSum()
                    excess.add(half.upper)
                    excess.add(-az, times: z)
                    excess.add(-original.upper)
                    excess.add(a0, times: z)
                    if excess.sign < 0 {
                        // The half is tighter than the row: it cuts off a point of the box
                        // unless the box's maximum is below the half's threshold.
                        if exactSign(maxTerms, az, z, minus: half.upper) > 0 {
                            check.cutOff.append("\(row.name) z=\(z): the ≤ half is tighter than the row by \(excess.estimate)")
                        }
                    }
                    let spacing = half.upper.ulp + az.ulp
                    if row.value == 0 && excess.sign != 0 { check.tooLoose.append("\(row.name): value 0 moved the ≤ side") }
                    check.largestExcessInSpacings = max(check.largestExcessInSpacings, excess.estimate / spacing)
                    if excess.compared(to: 2 * spacing) > 0 {
                        check.tooLoose.append("\(row.name): the ≤ half is looser by \(excess.estimate)")
                    }
                }
                if half.lower > -.infinity {
                    var excess = ExactSum()
                    excess.add(original.lower)
                    excess.add(-a0, times: z)
                    excess.add(-half.lower)
                    excess.add(az, times: z)
                    if excess.sign < 0 {
                        if exactSign(minTerms, az, z, minus: half.lower) < 0 {
                            check.cutOff.append("\(row.name) z=\(z): the ≥ half is tighter than the row by \(excess.estimate)")
                        }
                    }
                    let spacing = half.lower.ulp + az.ulp
                    if row.value == 0 && excess.sign != 0 { check.tooLoose.append("\(row.name): value 0 moved the ≥ side") }
                    check.largestExcessInSpacings = max(check.largestExcessInSpacings, excess.estimate / spacing)
                    if excess.compared(to: 2 * spacing) > 0 {
                        check.tooLoose.append("\(row.name): the ≥ half is looser by \(excess.estimate)")
                    }
                }
            }
        }
        // Every vertex of the box, z in {0, 1}: what the indicator allows, every rewritten
        // row keeps.
        for mask in 0..<(1 << columns.count) {
            let point = columns.enumerated().map { pair in
                (others[pair.element]!, mask & (1 << pair.offset) != 0 ? p0.xu[pair.element] : p0.xl[pair.element])
            }
            for z in [0.0, 1.0] {
                check.vertices += 1
                let meetsRow =
                    (original.upper == .infinity || exactSign(point, a0, z, minus: original.upper) <= 0)
                    && (original.lower == -.infinity || exactSign(point, a0, z, minus: original.lower) >= 0)
                let allowed = z != v || meetsRow
                let kept = halves.allSatisfy { half in
                    let az = half.entries[jz] ?? 0
                    return (half.upper == .infinity || exactSign(point, az, z, minus: half.upper) <= 0)
                        && (half.lower == -.infinity || exactSign(point, az, z, minus: half.lower) >= 0)
                }
                if allowed && !kept { check.cutOff.append("\(row.name): vertex \(mask) z=\(z) cut off") }
                if !allowed && kept { check.letThrough += 1 }
            }
        }
    }
}

// MARK: - The documents of the error fuzz

private let fuzzHead = ["NAME t"]
private let fuzzRowsSection = ["ROWS", " N obj", " L c1", " G c2", " E c3", " N free2"]
private let fuzzColumnsSection = [
    "COLUMNS", "    x obj 1 c1 1", "    x c2 1 c3 1", "    y c2 1 free2 1", "    M1 'MARKER' 'INTORG'",
    "    z1 obj 1 c3 1", "    z2 obj 1", "    M2 'MARKER' 'INTEND'",
]
private let fuzzRest = ["RHS", "    rhs c1 4 c2 1", "    rhs c3 2", "BOUNDS", " UP bnd x 10", " FR bnd y"]

/// A row model for the documents built by hand: one row `r` of type `type`, the columns
/// `x` (continuous, bounds `xBounds`) and `z` (integer, `zBound`), and `IF r z value`.
private func oneRow(
    type: String, x: Double, rhs: Double, range: Double? = nil, xBounds: (Double, Double),
    z: Double = 0, zBound: String = " BV bnd z", value: Int, indicator: Bool = true
) -> String {
    var lines = ["NAME t", "ROWS", " N obj", " \(type) r", "COLUMNS", "    x obj 1 r \(x)", "    M1 'MARKER' 'INTORG'"]
    lines.append("    z obj 1" + (z != 0 ? " r \(z)" : ""))
    lines += ["    M2 'MARKER' 'INTEND'", "RHS", "    rhs r \(rhs)"]
    if let range { lines += ["RANGES", "    rng r \(range)"] }
    lines += ["BOUNDS", " LO bnd x \(xBounds.0)", " UP bnd x \(xBounds.1)", zBound]
    if indicator { lines += ["INDICATORS", " IF r z \(value)"] }
    lines.append("ENDATA")
    return lines.joined(separator: "\n") + "\n"
}

/// The file of the tree that holds this test file, `Tests/ZTronLPCoreTests`, up to the package.
private func packageFile(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

// MARK: - Findings

@Suite("IO-02 review: findings")
struct ReviewIO02FindingTests {
    /// Finding 1 (medium; MPSFormat.swift, `convertingIndicators`, the throw after
    /// `IndicatorRows.rows`; IndicatorRows.swift `bigM`). A row whose activity bound is finite
    /// but holds a contribution above 1e15 (`RowActivity.largestSummedContribution`, open
    /// choice 10) is refused with "indicator row r needs a finite activity bound": x + z ≤ 4
    /// with x in [0, 2e15] has the finite maximum 2e15 and an exact M of 2e15 − 4, yet the
    /// file is refused and told that the row's activity bound is not finite. Row IO-02.3 says
    /// `nil` "when the activity needed is infinite"; this one is not. Whichever repair (read it
    /// with the M, or refuse it with a message that names the limit), the message must not
    /// say the bound is not finite.
    @Test func aFiniteActivityBoundAboveTheSummedLimitIsNotCalledInfinite() {
        let text = oneRow(type: "L", x: 1, rhs: 4, xBounds: (0, 2e15), value: 1)
        do {
            let lp = try MPSFormat.read(text)
            #expect(lp.m == 1)
        } catch SolverError.unsupported(let message) {
            print("REVIEW-IO02 F1: x + z ≤ 4, x in [0, 2e15]: unsupported: \(message)")
            #expect(!message.contains("needs a finite activity bound"), "the row's activity is at most 2e15: finite")
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    /// Finding 2 (medium, wording; README.md lines 236 and 566). The README still says that
    /// the MPS reader refuses indicators: line 236, "indicators, general constraints, … throw
    /// `.unsupported`", and line 566, "No … indicator constraints …; the MPS reader rejects
    /// those sections." After the group the section INDICATORS reads (only a row without a
    /// finite activity bound is unsupported). Fails while either sentence stands.
    @Test func theReadmeNoLongerSaysTheReaderRefusesIndicators() throws {
        let readme = try packageFile("README.md")
        let line236 = readme.contains(
            "quadratic terms, SOS sets, indicators, general constraints, cones, lazy constraints, user cuts and semi-continuous bounds throw `.unsupported`")
        let line566 = readme.contains("indicator constraints or semi-continuous variables; the MPS reader rejects those sections")
        #expect(!line236, "README.md line 236 says that indicators throw .unsupported")
        #expect(!line566, "README.md line 566 says that the MPS reader rejects indicator sections")
    }

    /// Finding 3 (low; MPSFormat.swift `read(_:options:)`, the fallback to fixed columns). A
    /// fixed-format file whose names hold blanks, with an indicator on a row that needs the
    /// bound of an unbounded column: the free reading fails on the blank (a syntax error at
    /// line 6), the reading by column position reaches the indicator and throws `unsupported`
    /// naming the row, and `read` swallows that (`try?`) and throws the free reading's syntax
    /// error. The user is told that line 6 is malformed, which it is not, and nothing names
    /// the indicator row. The same holds for an invalid indicator (a continuous column): its
    /// error, which names the row, is replaced by the syntax error of line 6.
    @Test func anIndicatorErrorOfAFixedFormatFileNamesTheRow() {
        func file(_ bound: String) -> String {
            [
                "NAME          FIXED",
                "ROWS",
                " N  COST",
                " L  LIM 1",
                "COLUMNS",
                "    X 1       COST                 1   LIM 1                1",
                "    MARKER1   'MARKER'                 'INTORG'",
                "    Z         COST                 1",
                "    MARKER2   'MARKER'                 'INTEND'",
                "RHS",
                "    RHS       LIM 1                4",
                "BOUNDS",
                bound,
                " BV BND       Z",
                "INDICATORS",
                " IF LIM 1     Z            1",
                "ENDATA",
                "",
            ].joined(separator: "\n")
        }
        var byPosition = MPSFormat.ReadOptions()
        byPosition.fixedColumns = true
        // Read by position, the file says what is wrong.
        let direct = unsupportedMessage { try MPSFormat.read(file(" PL BND       X 1"), options: byPosition) }
        #expect(direct == "indicator row LIM 1 needs a finite activity bound")
        // Read with the default options, it does not.
        do {
            _ = try MPSFormat.read(file(" PL BND       X 1"))
            Issue.record("the file read")
        } catch {
            print("REVIEW-IO02 F3: default read of the fixed file: \(error)")
            #expect("\(error)".contains("LIM 1"), "the error does not name the indicator row: \(error)")
        }
    }
}

// MARK: - Confirmations

@Suite("IO-02 review: confirmations")
struct ReviewIO02ConfirmationTests {
    /// Judge-first 1 and 2. 3,200 generated rows in 40 files (every row type, ranges of both
    /// signs on equalities, both values, the binary in its own row with either sign and with a
    /// coefficient above 1e15, the binary fixed at 0 or at 1 by BOUNDS, coefficients and sides
    /// that do not sum exactly: 0.1, 1/3, 1e15 beside 1, 2^60, 2^53 + 2, integer and continuous
    /// columns, bounds of 0 width, a column of coefficient 0 with no bounds). Each file is read
    /// with and without its section INDICATORS, and every rewritten row is compared with the
    /// row in exact arithmetic: nothing the indicator allows is cut off (on the whole box when
    /// the indicator is off, and at every vertex), the side moves only for value 1 and by at
    /// most twice the spacings at the new side and coefficient, and everything that has no
    /// indicator is read bit for bit as without the section.
    @Test func everyRewrittenRowKeepsWhatTheIndicatorAllowsInExactArithmetic() throws {
        var random = ReviewIO02Random(state: 0x10_02_2026_1222)
        var check = ExactCheck()
        var unsupported = 0
        for model in 0..<40 {
            let rows = fuzzRows(&random, count: 80, model: model)
            let p0 = try MPSFormat.read(fuzzText(rows, indicators: false))
            let p1: CompiledLP
            do {
                p1 = try MPSFormat.read(fuzzText(rows, indicators: true))
            } catch SolverError.unsupported {
                unsupported += 1
                continue
            }
            // Columns, costs, bounds and integrality as without the section; the rows of the
            // file in place, the new ones after them in the order of the indicators.
            #expect(p1.n == p0.n && p1.c == p0.c && p1.c0 == p0.c0 && p1.xl == p0.xl && p1.xu == p0.xu)
            #expect(p1.integerColumns == p0.integerColumns && p1.names.columns == p0.names.columns)
            let appended = rows.filter { row in
                guard row.indicator, let i = p0.names.rows.firstIndex(of: row.name) else { return false }
                return p0.rl[i] > -.infinity && p0.ru[i] < .infinity
            }.map { $0.name + "_ge" }
            #expect(p1.names.rows == p0.names.rows + appended)
            exactCheck(rows, without: p0, withSection: p1, into: &check)
        }
        print(
            "REVIEW-IO02 exact check: \(check.indicators) indicators, \(check.halves) halves,",
            "\(check.vertices) vertex cases, \(check.cutOff.count) cut off, \(check.letThrough) let through,",
            "largest excess \(check.largestExcessInSpacings) spacings, \(check.tooLoose.count) too loose,",
            "\(unsupported) files unsupported")
        #expect(unsupported == 0)
        #expect(check.indicators > 2500)
        #expect(check.cutOff.isEmpty, "\(check.cutOff.prefix(10))")
        #expect(check.tooLoose.isEmpty, "\(check.tooLoose.prefix(10))")
    }

    /// Judge-first 3: the binary in its own row, all four cases (≤ and ≥, value 0 and 1), its
    /// coefficient of either sign, free and fixed by BOUNDS at 0 and at 1: x + a·z against
    /// b = 4 (≤) or b = 1 (≥) with x in [0, 10]. The rewritten row must hold exactly when z
    /// differs from the value or the row holds, over a grid of x, for z in {0, 1}.
    @Test func theBinaryInItsOwnRowInAllFourCasesAndFixed() throws {
        var wrong: [String] = []
        for type in ["L", "G"] {
            for a in [1.0, -1.0, 3.0, -3.0, 0.5] {
                for value in [0, 1] {
                    for zBound in [" BV bnd z", " FX bnd z 0", " FX bnd z 1"] {
                        let b = type == "L" ? 4.0 : 1.0
                        let lp = try MPSFormat.read(
                            oneRow(type: type, x: 1, rhs: b, xBounds: (0, 10), z: a, zBound: zBound, value: value))
                        let row = reviewRow(lp, 0)
                        let az = row.entries[1] ?? 0
                        for z in [0.0, 1.0] {
                            for x in stride(from: 0.0, through: 10, by: 0.25) {
                                let s = x + a * z
                                let meets = type == "L" ? s <= b : s >= b
                                let new = x + az * z
                                let kept = row.lower <= new && new <= row.upper
                                if kept != (Int(z) != value || meets) {
                                    wrong.append("\(type) a=\(a) value \(value)\(zBound) z=\(z) x=\(x)")
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.prefix(8))")
        // Repair kit 6b's case: x − z ≤ 4, z fixed at 1, value 1 needs M = 6.
        let fixed = try MPSFormat.read(
            oneRow(type: "L", x: 1, rhs: 4, xBounds: (0, 10), z: -1, zBound: " FX bnd z 1", value: 1))
        #expect(reviewEntry(fixed, "r", "z") == 5.0)
        #expect(fixed.ru == [10])
    }

    /// Judge-first 4: a binary fixed by BOUNDS at the value that switches the indicator off
    /// leaves a row that holds on the whole box, kept (not dropped), with the M as for a free
    /// binary; fixed at the value that switches it on, the row reads as the row itself.
    @Test func aFixedBinaryOffKeepsARowThatHoldsOnTheBoxAndOnReadsTheRow() throws {
        // x + y ≤ 4 over [0, 10]², IF r z 1: M = 16.
        func text(_ zBound: String) -> String {
            [
                "NAME t", "ROWS", " N obj", " L r", "COLUMNS", "    x obj 1 r 1", "    y obj 1 r 1",
                "    M1 'MARKER' 'INTORG'", "    z obj 1", "    M2 'MARKER' 'INTEND'", "RHS", "    rhs r 4",
                "BOUNDS", " UP bnd x 10", " UP bnd y 10", zBound, "INDICATORS", " IF r z 1", "ENDATA", "",
            ].joined(separator: "\n")
        }
        let off = try MPSFormat.read(text(" FX bnd z 0"))
        #expect(off.m == 1)
        #expect(reviewEntry(off, "r", "z") == 16)
        #expect(off.ru == [20])
        // With z = 0 the row is x + y ≤ 20: it holds at the box's largest point (10, 10).
        #expect(off.rowActivity([10, 10, 0])[0] <= off.ru[0])
        let on = try MPSFormat.read(text(" FX bnd z 1"))
        #expect(reviewEntry(on, "r", "z") == 16)
        #expect(on.ru == [20])
        // With z = 1 the row is x + y ≤ 4.
        #expect(on.rowActivity([2, 2, 1])[0] <= on.ru[0])
        #expect(on.rowActivity([2, 2.5, 1])[0] > on.ru[0])
    }

    /// Judge-first 2: a product that underflows. x·1e-200 ≤ 0 with x in [0, 1e-200]: the
    /// largest activity is 1e-400 exactly, which no double holds (the product is 0 in
    /// doubles). `RowActivity` puts the smallest double into its allowance, so the M is
    /// above 0: the indicator is switched off at the largest point, (x, z) = (1e-200, 0).
    @Test func aProductThatUnderflowsStillGivesAnMAboveZero() throws {
        let lp = try MPSFormat.read(oneRow(type: "L", x: 1e-200, rhs: 0, xBounds: (0, 1e-200), value: 1))
        let az = reviewEntry(lp, "r", "z") ?? 0
        print("REVIEW-IO02 underflow: coefficient of z \(az), side \(lp.ru[0])")
        #expect(az > 0)
        // The largest point with z = 0, x·1e-200 = 1e-400, is below the smallest double and
        // so below the side: kept.
        #expect(lp.ru[0] >= Double.leastNonzeroMagnitude)
    }

    /// Judge-first 2: b + M rounded where b and M are 2^53 apart and of opposite signs, for
    /// the four cases; through `IndicatorRows` directly, with the row x ≤ b or x ≥ b and x in
    /// [lo, hi]. The rewritten row at z = value is never tighter than the row, and at the other
    /// z holds on the box, in exact arithmetic.
    @Test func bPlusMAcrossFiftyThreeBinadesIsRoundedToTheSafeSide() {
        // Bounds of at most 1e15 in magnitude: a larger contribution is counted, not summed.
        let cases: [(lower: Double, upper: Double, b: Double)] = [
            (0, 0x1p49, -0x1p-4), (0, 1.5, -0x1p60), (-0x1p49, 0, 0.75), (-0.75, 0.1, 0x1p53 + 2),
            (0, 1e15, 0.1), (-1e15, 0.3, -0.1), (0.1, 0.30000000000000004, -0x1p55), (0, 1, 0x1p60),
            (-1, 0, -0x1p60),
        ]
        var wrong: [String] = []
        for (lower, upper, b) in cases {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [0], xl: [lower], xu: [upper],
                rl: [-.infinity], ru: [.infinity])
            let activity = RowActivity(lp: lp, lower: [lower], upper: [upper])
            for (side, rowLower, rowUpper) in [(0, -Double.infinity, b), (1, b, Double.infinity)] {
                for value in [0, 1] {
                    guard
                        let rows = IndicatorRows.rows(
                            name: "r", lower: rowLower, upper: rowUpper, value: value, activity: activity, row: 0),
                        let row = rows.first
                    else {
                        wrong.append("no rows")
                        continue
                    }
                    for z in [0.0, 1.0] {
                        for x in [lower, upper] {
                            let meets =
                                side == 0
                                ? exactSign([(1, x)], 0, 0, minus: b) <= 0 : exactSign([(1, x)], 0, 0, minus: b) >= 0
                            let kept =
                                (row.upper == .infinity || exactSign([(1, x)], row.binaryCoefficient, z, minus: row.upper) <= 0)
                                && (row.lower == -.infinity || exactSign([(1, x)], row.binaryCoefficient, z, minus: row.lower) >= 0)
                            if (Int(z) != value || meets) && !kept { wrong.append("[\(lower), \(upper)] b=\(b) side \(side) value \(value) z=\(z) x=\(x)") }
                        }
                    }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong)")
    }

    /// Judge-first 5, open choice 6: names. Two equalities `a` and `a_ge` under indicators, a
    /// dropped N row `a_ge_`, and a column named `a_ge_ge`: the new rows get `a_ge__` and
    /// `a_ge_ge`, distinct from each other and from every row of the file; a row may share its
    /// name with a column (MPS keeps the two apart, and the written file reads back the same).
    @Test func newRowNamesNeverCollideAndTheProblemWritesBack() throws {
        let text = """
            NAME t
            ROWS
             N obj
             E a
             E a_ge
             N a_ge_
            COLUMNS
                x obj 1 a 1
                x a_ge 2 a_ge_ 1
                a_ge_ge obj 1 a 1
                M1 'MARKER' 'INTORG'
                z obj 1
                M2 'MARKER' 'INTEND'
            RHS
                rhs a 2 a_ge 3
            BOUNDS
             UP bnd x 10
             UP bnd a_ge_ge 1
            INDICATORS
             IF a z 1
             IF a_ge z 0
            ENDATA

            """
        let lp = try MPSFormat.read(text)
        #expect(lp.names.rows == ["a", "a_ge", "a_ge__", "a_ge_ge"])
        #expect(Set(lp.names.rows).count == lp.m)
        // Written in free format and read back: the same problem, bit for bit.
        let back = try MPSFormat.read(MPSFormat.write(lp))
        #expect(reviewFingerprint(back) == reviewFingerprint(lp))
    }

    /// Judge-first 6: after the rows are appended, the tables filled by row index are right.
    /// RHS and RANGES given after the section, a negative RHS on the objective (the constant)
    /// and on a dropped N row, rows named in an error after the append, and the writer.
    @Test func theAppendedRowsKeepEveryTableByRowIndexRight() throws {
        let text = """
            NAME t
            ROWS
             N obj
             E e1
             N gone
             L l2
             E e3
            COLUMNS
                x obj 1 e1 1
                x l2 1 e3 1
                x gone 4
                M1 'MARKER' 'INTORG'
                z obj 1 e3 2
                M2 'MARKER' 'INTEND'
            INDICATORS
             IF e1 z 1
             IF e3 z 0
             IF l2 z 1
            RHS
                rhs e1 2 l2 5
                rhs e3 3 obj -7
                rhs gone -9
            RANGES
                rng l2 4
            BOUNDS
             UP bnd x 10
            ENDATA

            """
        let lp = try MPSFormat.read(text)
        // The new rows come in the order of the indicators: e1, e3, l2.
        let names = ["e1", "l2", "e3", "e1_ge", "e3_ge", "l2_ge"]
        #expect(lp.names.rows == names)
        #expect(lp.c0 == 7)
        // By hand, x in [0, 10]. e1: x = 2, value 1: x + 8z ≤ 10 and x − 2z ≥ 0. l2: 1 ≤ x ≤ 5
        // by RANGES, value 1: x + 5z ≤ 10 and x − z ≥ 0. e3: x + 2z = 3, value 0, the binary
        // in its row: M = 10 + 2 − 3 = 9 for the ≤ half (x − 7z ≤ 3) and 3 − 0 − 2 = 1 for
        // the ≥ half (x + 3z ≥ 3).
        #expect(lp.ru == [10, 10, 3, .infinity, .infinity, .infinity])
        #expect(lp.rl == [-.infinity, -.infinity, -.infinity, 0, 3, 0])
        #expect(names.map { reviewEntry(lp, $0, "z") } == [8, 5, -7, -2, 3, -1])
        #expect(names.map { reviewEntry(lp, $0, "x") } == [1, 1, 1, 1, 1, 1])
        let back = try MPSFormat.read(MPSFormat.write(lp))
        #expect(reviewFingerprint(back) == reviewFingerprint(lp))
        let fixed = try MPSFormat.read(MPSFormat.write(lp, free: false), options: { var o = MPSFormat.ReadOptions(); o.fixedColumns = true; return o }())
        #expect(fixed.rl == lp.rl && fixed.ru == lp.ru && fixed.m == 6)
    }

    /// Judge-first 5, open choice 8 and the N rows: an L row with a side of 1e20 (no finite
    /// side) comes back as it is under an indicator; `keepFreeRows` keeps the other N rows and
    /// a file without indicators on them reads the same with it.
    @Test func aRowWithoutAFiniteSideIsLeftAsItIs() throws {
        let lp = try MPSFormat.read(oneRow(type: "L", x: 1, rhs: 1e20, xBounds: (0, 10), z: 2, value: 1))
        #expect(lp.ru == [.infinity] && lp.rl == [-.infinity])
        #expect(reviewEntry(lp, "r", "z") == 2)
        // A column of coefficient 0 with no bounds is not in the row: the activity is finite.
        let zero = try MPSFormat.read(
            "NAME t\nROWS\n N obj\n L r\nCOLUMNS\n    x obj 1 r 1\n    f r 0\n    M1 'MARKER' 'INTORG'\n    z obj 1\n    M2 'MARKER' 'INTEND'\nRHS\n    rhs r 4\nBOUNDS\n UP bnd x 10\n FR bnd f\nINDICATORS\n IF r z 1\nENDATA\n")
        #expect(reviewEntry(zero, "r", "z") == 6)
    }

    /// Mutant M19 of the report (the check "names the objective" taken out): the objective is
    /// then not a row of `rowIndex` and the indicator is refused all the same, as "a row the
    /// model does not have". The message must say what is wrong.
    @Test func anIndicatorOnTheObjectiveIsRefusedAsTheObjective() {
        let text = oneRow(type: "L", x: 1, rhs: 4, xBounds: (0, 10), value: 1).replacingOccurrences(of: " IF r z 1", with: " IF obj z 1")
        let diagnostic = invalidModelDiagnostic { try MPSFormat.read(text) }
        #expect(diagnostic?.message.contains("the indicator on row 'obj' names the objective") == true)
    }

    /// The golden file as read, written out in free MPS (for a second solver: review.log,
    /// "HiGHS") and read back: the same problem, bit for bit.
    @Test func theGoldenModelWritesOutAndReadsBack() throws {
        let lp = try MPSFormat.read(try packageFile("Tests/ZTronLPCoreTests/Golden/indicator.mps"))
        let text = MPSFormat.write(lp)
        print("REVIEW-IO02 golden written:\n" + text + "REVIEW-IO02 end")
        #expect(reviewFingerprint(try MPSFormat.read(text)) == reviewFingerprint(lp))
    }

    /// Judge-first 6: every MPS file the tree's tests hold, other than the indicator golden
    /// file, reads exactly as with the reader before step IO-02.1. The fingerprints were taken
    /// with `MPSFormat.swift` put back to its state before the group (the reverse of
    /// group.diff), in the review's scratch build (review.log, "fingerprints before").
    @Test func everyMPSFileOfTheTreeReadsAsBeforeTheGroup() throws {
        var printed: [String] = []
        for (path, expected) in reviewFilesBefore {
            let text = try packageFile(path)
            let read = try MPSFormat.read(text)
            var kept = MPSFormat.ReadOptions()
            kept.keepFreeRows = true
            let keptRead = try MPSFormat.read(text, options: kept)
            let now = "\(reviewFingerprint(read)) \(reviewFingerprint(keptRead))"
            printed.append("(\"\(path)\", \"\(now)\"),")
            #expect(now == expected, "\(path)")
        }
        print("REVIEW-IO02 fingerprints now:\n" + printed.joined(separator: "\n"))
    }

    /// Judge-first 7: a few thousand mutated sections (fields missing and added, an unknown row
    /// or column, the objective, an N row, a continuous column, values 2, 0.5, 1e400, NaN,
    /// inf, an empty or a `$` field, the keyword changed, the section twice, before ROWS, before
    /// COLUMNS, after ENDATA, tabs). Every read ends: with a problem, or with a `SolverError`
    /// whose syntax diagnostic gives a line of the document and, for an invalid indicator,
    /// names the row written on that line; an `unsupported` names the indicator row. A section
    /// after ENDATA changes nothing.
    @Test func everyMutatedSectionReadsOrGivesAnErrorThatNamesTheLineOrTheRow() throws {
        var random = ReviewIO02Random(state: 0xE770_7202)
        let rowsPool = ["c1", "c2", "c3", "obj", "free2", "nope", "$c1", "C1"]
        let columnsPool = ["z1", "z2", "x", "y", "obj", "nope", "$z1", "Z1"]
        let valuesPool = [
            "0", "1", "2", "0.5", "-0", "1.0", "+1", "1e0", "1e400", "-1e400", "nan", "NaN", "inf", "-inf", "0x1",
            "1e-400", "one", "$1", "1D0",
        ]
        let keywords = ["IF", "if", "If", "IFF", "OF", "$IF", "I"]
        var outcomes: [String: Int] = [:]
        var bad: [String] = []
        let baseline = try MPSFormat.read((fuzzHead + fuzzRowsSection + fuzzColumnsSection + fuzzRest + ["ENDATA", ""]).joined(separator: "\n"))
        for _ in 0..<3000 {
            var section: [[String]] = []
            for _ in 0..<(1 + random.below(3)) {
                var line = [random.pick(keywords), random.pick(rowsPool), random.pick(columnsPool), random.pick(valuesPool)]
                if random.oneIn(3) { line = ["IF", random.pick(["c1", "c2", "c3"]), random.pick(["z1", "z2"]), random.pick(["0", "1"])] }
                switch random.below(6) {
                case 0: line.remove(at: random.below(line.count))
                case 1: line.insert(random.pick(valuesPool + rowsPool), at: random.below(line.count + 1))
                case 2: line.append("$ a comment")
                default: break
                }
                section.append(line)
            }
            let separator = random.oneIn(5) ? "\t" : " "
            let body = section.map { " " + $0.joined(separator: separator) }
            let block = ["INDICATORS"] + body + (random.oneIn(8) ? ["INDICATORS"] + body : [])
            let place = random.below(5)
            var lines = fuzzHead
            switch place {
            case 0: lines += block + fuzzRowsSection + fuzzColumnsSection + fuzzRest + ["ENDATA"]
            case 1: lines += fuzzRowsSection + block + fuzzColumnsSection + fuzzRest + ["ENDATA"]
            case 2: lines += fuzzRowsSection + fuzzColumnsSection + fuzzRest + ["ENDATA"] + block
            default: lines += fuzzRowsSection + fuzzColumnsSection + fuzzRest + block + ["ENDATA"]
            }
            let text = lines.joined(separator: "\n") + "\n"
            do {
                let lp = try MPSFormat.read(text)
                outcomes["read", default: 0] += 1
                if place == 2 && reviewFingerprint(lp) != reviewFingerprint(baseline) { bad.append("after ENDATA changed the problem") }
            } catch let error as SolverError {
                switch error {
                case .invalidModel(let diagnostic):
                    guard case .syntax(let line, let message) = diagnostic.kind else {
                        bad.append("not a syntax diagnostic: \(diagnostic.kind)")
                        continue
                    }
                    outcomes["syntax", default: 0] += 1
                    if line < 1 || line > lines.count {
                        bad.append("line \(line) of \(lines.count): \(message)")
                        continue
                    }
                    if message.hasPrefix("the indicator on row '") {
                        outcomes["invalid indicator", default: 0] += 1
                        let fields = lines[line - 1].split(whereSeparator: { $0 == " " || $0 == "\t" })
                        if fields.count < 2 || !message.contains("'\(fields[1])'") {
                            bad.append("line \(line) '\(lines[line - 1])': \(message)")
                        }
                    }
                case .unsupported(let message):
                    outcomes["unsupported", default: 0] += 1
                    if !message.hasPrefix("indicator row ") { bad.append("unsupported: \(message)") }
                case .internalInconsistency(let message):
                    bad.append("internal: \(message)")
                }
            }
        }
        print("REVIEW-IO02 error fuzz: \(outcomes.sorted { $0.key < $1.key })")
        #expect(bad.isEmpty, "\(bad.prefix(10))")
        #expect((outcomes["read"] ?? 0) > 100 && (outcomes["invalid indicator"] ?? 0) > 100 && (outcomes["unsupported"] ?? 0) > 20)
    }
}

/// The fingerprints of every MPS file the tree's tests hold (default options, then
/// `keepFreeRows`), taken with the reader as it was before step IO-02.1.
private let reviewFilesBefore: [(String, String)] = [
    ("Tests/ZTronLPCoreTests/Golden/facility-location.mps", "5902167383598594204 5902167383598594204"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/adlittle.mps", "3777108519739334065 3777108519739334065"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/afiro.mps", "8954623519626885046 8954623519626885046"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/beaconfd.mps", "10426525770143830678 10426525770143830678"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/blend.mps", "1889445574878834065 1889445574878834065"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/degen2.mps", "6714676093272271522 6714676093272271522"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps", "7318317993108748058 7318317993108748058"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/kb2.mps", "5612139229741362284 5612139229741362284"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/sc105.mps", "3813038367430410462 3813038367430410462"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/sc50a.mps", "2874003651913493294 2874003651913493294"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/sc50b.mps", "9369438643464469946 9369438643464469946"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/scagr7.mps", "13233318231026469023 13233318231026469023"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/share2b.mps", "10572404452673081099 10572404452673081099"),
    ("Sources/ZTronLPTestSupport/Fixtures/netlib/stocfor1.mps", "12422041103608916857 12422041103608916857"),
]
