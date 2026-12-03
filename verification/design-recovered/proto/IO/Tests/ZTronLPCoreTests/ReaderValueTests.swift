// README §2.2 ("a malformed file throws SolverError.invalidModel"), for the numbers in a file:
// a reader hands over only values that `compile()` accepts from the DSL. NaN is never a
// number. An infinite coefficient or objective constant, +∞ as a lower bound and −∞ as an
// upper bound are refused. −∞ below and +∞ above mean "no bound" and are read as that.

import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// How a read ended.
private enum ReadOutcome {
    case accepted(CompiledLP)
    case invalidModel(ModelDiagnostic)
    case unsupported
    case unexpected(String)
}

private func outcome(of read: () throws -> CompiledLP) -> ReadOutcome {
    do {
        return .accepted(try read())
    } catch SolverError.invalidModel(let diagnostic) {
        return .invalidModel(diagnostic)
    } catch SolverError.unsupported {
        return .unsupported
    } catch {
        return .unexpected("\(error)")
    }
}

/// What a file with an unusable value has to be answered with.
private enum Refusal {
    /// `invalidModel`, whatever the diagnostic.
    case invalid
    /// `invalidModel` with a `.syntax` diagnostic.
    case syntax
    /// `invalidModel` with exactly this diagnostic.
    case kind(ModelDiagnostic.Kind)
}

/// The cases that were not refused as expected, each with what happened instead.
private func notRefused(_ cases: [(String, String, Refusal)], read: (String) throws -> CompiledLP) -> [String] {
    var wrong: [String] = []
    for (label, text, expected) in cases {
        switch (outcome(of: { try read(text) }), expected) {
        case (.invalidModel, .invalid):
            break
        case (.invalidModel(let diagnostic), .syntax):
            if case .syntax = diagnostic.kind { break }
            wrong.append("\(label): \(diagnostic.kind)")
        case (.invalidModel(let diagnostic), .kind(let kind)):
            if diagnostic.kind != kind { wrong.append("\(label): \(diagnostic.kind)") }
        case (.accepted(let lp), _):
            wrong.append("\(label): accepted with rows [\(lp.rl), \(lp.ru)], columns [\(lp.xl), \(lp.xu)], c \(lp.c), c0 \(lp.c0)")
        case (.unsupported, _):
            wrong.append("\(label): unsupported")
        case (.unexpected(let error), _):
            wrong.append("\(label): \(error)")
        }
    }
    return wrong
}

/// Free-format MPS for min x + y over the rows `lim` (≤), `need` (≥) and `bal` (=). Each
/// argument is a run of whole lines.
private func mps(columns: String = "", rhs: String = "", ranges: String = "", bounds: String = "") -> String {
    var text = "NAME T\nROWS\n N obj\n L lim\n G need\n E bal\nCOLUMNS\n"
    text += " x obj 1 lim 1\n x need 1 bal 1\n y obj 1 lim 1\n y need 1\n" + columns
    if !rhs.isEmpty { text += "RHS\n" + rhs }
    if !ranges.isEmpty { text += "RANGES\n" + ranges }
    if !bounds.isEmpty { text += "BOUNDS\n" + bounds }
    return text + "ENDATA\n"
}

/// LP format for an objective over x and y and the given rows and bounds (whole lines).
private func lp(objective: String = "x + y", rows: String = " c1: x + y >= 1\n", bounds: String = "") -> String {
    "Minimize\n obj: \(objective)\nSubject To\n" + rows + (bounds.isEmpty ? "" : "Bounds\n" + bounds) + "End\n"
}

@Suite("Reader values")
struct ReaderValueTests {
    // MARK: MPS

    private static let mpsCases: [(String, String, Refusal)] = [
        ("RHS nan", mps(rhs: " rhs lim nan\n"), .syntax),
        ("RHS nan on the objective row", mps(rhs: " rhs obj nan\n"), .syntax),
        ("RANGES nan", mps(rhs: " rhs lim 5\n", ranges: " rng lim nan\n"), .syntax),
        ("RHS inf on the objective row", mps(rhs: " rhs obj inf\n"), .kind(.nonFiniteValue(location: "the objective constant"))),
        ("RHS -1e400 on the objective row", mps(rhs: " rhs obj -1e400\n"), .kind(.nonFiniteValue(location: "the objective constant"))),
        ("RHS -inf on an L row", mps(rhs: " rhs lim -inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint lim"))),
        ("RHS -1e400 on an L row", mps(rhs: " rhs lim -1e400\n"), .kind(.nonFiniteValue(location: "a bound of constraint lim"))),
        ("RHS inf on a G row", mps(rhs: " rhs need inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint need"))),
        ("RHS 1e400 on a G row", mps(rhs: " rhs need 1e400\n"), .kind(.nonFiniteValue(location: "a bound of constraint need"))),
        ("RHS inf on an E row", mps(rhs: " rhs bal inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint bal"))),
        ("RHS -inf on an E row", mps(rhs: " rhs bal -inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint bal"))),
        ("RHS inf and RANGES inf on an L row", mps(rhs: " rhs lim inf\n", ranges: " rng lim inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint lim"))),
        ("RHS inf and RANGES 2 on an L row", mps(rhs: " rhs lim inf\n", ranges: " rng lim 2\n"), .kind(.nonFiniteValue(location: "a bound of constraint lim"))),
        ("UP -inf", mps(bounds: " UP bnd x -inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("UP -1e400", mps(bounds: " UP bnd x -1e400\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("LO inf", mps(bounds: " LO bnd x inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("LO 1e400", mps(bounds: " LO bnd y 1e400\n"), .kind(.nonFiniteValue(location: "a bound of variable y"))),
        ("FX inf", mps(bounds: " FX bnd x inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("FX -inf", mps(bounds: " FX bnd x -inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("LI inf", mps(bounds: " LI bnd x inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("entries of one position that sum to inf", mps(columns: " x lim 1e308\n x lim 1e308\n"),
         .kind(.nonFiniteCoefficient(variable: "x", location: "constraint lim"))),
        ("objective entries that sum to inf", mps(columns: " y obj 1e308\n y obj 1e308\n"),
         .kind(.nonFiniteCoefficient(variable: "y", location: "the objective"))),
    ]

    @Test func mpsFilesWithUnusableValuesAreRefused() {
        let wrong = notRefused(Self.mpsCases) { try MPSFormat.read($0) }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Refused before this suite existed, and still refused with the same diagnostics.
    @Test func mpsRefusalsThatDoNotChange() {
        let unchanged: [(String, String, Refusal)] = [
            ("coefficient nan", mps(columns: " x lim nan\n"), .syntax),
            ("coefficient 1e400", mps(columns: " x lim 1e400\n"), .syntax),
            ("UP nan", mps(bounds: " UP bnd x nan\n"), .syntax),
            ("UI -inf", mps(bounds: " UI bnd x -inf\n"), .kind(.inconsistentVariableBounds(variable: "x", lower: 0, upper: -inf))),
        ]
        let wrong = notRefused(unchanged) { try MPSFormat.read($0) }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Controls: an infinite value on the side where it means "no bound" is read as before, and
    /// a huge finite value on the other side stays the finite number it is.
    @Test func mpsInfinitiesThatMeanNoBoundAreStillRead() throws {
        let harmless = try MPSFormat.read(mps(
            rhs: " rhs lim inf\n rhs need -inf\n rhs bal 2\n", bounds: " UP bnd x inf\n LO bnd y -inf\n"))
        #expect(harmless.rl == [-inf, -inf, 2] && harmless.ru == [inf, inf, 2])
        #expect(harmless.xl == [0, -inf] && harmless.xu == [inf, inf])

        let ranged = try MPSFormat.read(mps(
            rhs: " rhs lim 5\n rhs need 1e30\n", ranges: " rng lim inf\n", bounds: " LO bnd x 1e30\n UP bnd y 1e400\n"))
        #expect(ranged.rl == [-inf, 1e30, 0] && ranged.ru == [5, inf, 0])
        #expect(ranged.xl == [1e30, 0] && ranged.xu == [inf, inf])
        #expect(ranged.c == [1, 1] && ranged.c0 == 0 && ranged.a.values == [1, 1, 1, 1, 1])
    }

    // MARK: LP

    private static let lpCases: [(String, String, Refusal)] = [
        ("an infinite coefficient", lp(rows: " c1: inf x + y >= 1\n"), .kind(.nonFiniteCoefficient(variable: "x", location: "constraint c1"))),
        ("a coefficient that overflows", lp(rows: " c1: x + 1e999 y >= 1\n"), .kind(.nonFiniteCoefficient(variable: "y", location: "constraint c1"))),
        ("terms of one variable that sum to inf", lp(rows: " c1: 1e308 x + 1e308 x + y >= 1\n"),
         .kind(.nonFiniteCoefficient(variable: "x", location: "constraint c1"))),
        ("inf x - inf x", lp(rows: " c1: inf x - inf x + y >= 1\n"), .kind(.nonFiniteCoefficient(variable: "x", location: "constraint c1"))),
        ("an infinite objective coefficient", lp(objective: "inf x + y"), .kind(.nonFiniteCoefficient(variable: "x", location: "the objective"))),
        ("an objective coefficient that overflows", lp(objective: "x + 1e400 y"), .kind(.nonFiniteCoefficient(variable: "y", location: "the objective"))),
        ("an infinite objective constant", lp(objective: "x + y + inf"), .kind(.nonFiniteValue(location: "the objective constant"))),
        ("an objective constant inf - inf", lp(objective: "x + y + inf - inf"), .kind(.nonFiniteValue(location: "the objective constant"))),
        ("a right-hand side inf - inf", lp(rows: " c1: x + y + inf <= inf\n"), .syntax),
        ("a left side inf - inf of a double-sided row", lp(rows: " c1: inf - inf <= x + y <= 3\n"), .syntax),
        ("a right side inf - inf of a double-sided row", lp(rows: " c1: 1 <= x + y <= inf - inf\n"), .syntax),
        ("row >= inf", lp(rows: " c1: x + y >= inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint c1"))),
        ("row >= 1e400", lp(rows: " c1: x + y >= 1e400\n"), .kind(.nonFiniteValue(location: "a bound of constraint c1"))),
        ("row = inf", lp(rows: " c1: x + y = inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint c1"))),
        ("row = -inf", lp(rows: " c1: x + y = -inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint c1"))),
        ("row <= -inf", lp(rows: " c1: x + y <= -inf\n"), .kind(.nonFiniteValue(location: "a bound of constraint c1"))),
        ("inf <= row <= 3", lp(rows: " c1: inf <= x + y <= 3\n"), .invalid),
        ("x >= inf", lp(bounds: " x >= inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("x >= 1e400", lp(bounds: " x >= 1e400\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("y = 1e400", lp(bounds: " y = 1e400\n"), .kind(.nonFiniteValue(location: "a bound of variable y"))),
        ("x = -inf", lp(bounds: " x = -inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
        ("inf <= x <= inf", lp(bounds: " inf <= x <= inf\n"), .kind(.nonFiniteValue(location: "a bound of variable x"))),
    ]

    @Test func lpFilesWithUnusableValuesAreRefused() {
        let wrong = notRefused(Self.lpCases) { try LPFormat.read($0) }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Refused before this suite existed, and still refused with the same diagnostic.
    @Test func lpRefusalsThatDoNotChange() {
        let unchanged: [(String, String, Refusal)] = [
            ("x <= -inf", lp(bounds: " x <= -inf\n"), .kind(.inconsistentVariableBounds(variable: "x", lower: 0, upper: -inf))),
        ]
        let wrong = notRefused(unchanged) { try LPFormat.read($0) }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Controls: the harmless side, and a huge finite value on the other side.
    @Test func lpInfinitiesThatMeanNoBoundAreStillRead() throws {
        let read = try LPFormat.read(lp(
            rows: " a: x + y <= inf\n b: x + y >= -inf\n c: -inf <= x - y <= 3\n d: x + y >= 1e30\n",
            bounds: " -inf <= x <= inf\n y >= 1e30\n"))
        #expect(read.names.rows == ["a", "b", "c", "d"])
        #expect(read.rl == [-inf, -inf, -inf, 1e30] && read.ru == [inf, inf, 3, inf])
        #expect(read.xl == [-inf, 1e30] && read.xu == [inf, inf])
        #expect(read.c == [1, 1] && read.c0 == 0 && read.nnz == 8)
    }
}
