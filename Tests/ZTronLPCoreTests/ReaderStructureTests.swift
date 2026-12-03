// README §2.2 ("a malformed file throws SolverError.invalidModel"), for the structure of a
// file: sections in another order or given twice, text the reader does not use, a file that
// stops early. A reader reads what the file says or refuses it; it does not return a smaller
// or a different problem.

import Testing
import ZTronLPCore

/// What a read ended with, in words, and the message when it was a `.syntax` diagnostic.
private func answer(_ read: () throws -> CompiledLP) -> (description: String, syntax: String?) {
    do {
        _ = try read()
        return ("accepted", nil)
    } catch SolverError.invalidModel(let diagnostic) {
        if case .syntax(let line, let message) = diagnostic.kind { return ("line \(line): \(message)", message) }
        return ("\(diagnostic.kind)", nil)
    } catch {
        return ("\(error)", nil)
    }
}

/// The lengths of the strict prefixes of `text` that `read` does not answer with a `.syntax`
/// diagnostic.
private func prefixesNotRefused(_ text: String, read: (String) throws -> CompiledLP) -> [Int] {
    (0..<text.count).filter { length in
        let prefix = String(text.prefix(length))
        return answer({ try read(prefix) }).syntax == nil
    }
}

/// Whether `result` is a `.syntax` diagnostic on `line`.
private func isSyntax(_ result: (description: String, syntax: String?), line: Int) -> Bool {
    result.syntax != nil && result.description.hasPrefix("line \(line): ")
}

@Suite("Reader structure: MPS")
struct MPSReaderStructureTests {
    private static let head = "NAME T\nROWS\n N obj\n L lim\n G need\n E bal\nCOLUMNS\n x obj -1 lim 1\n x need 1 bal 1\n"
    private static let rhs = "RHS\n rhs lim 5 need 1\n rhs bal 2\n"
    private static let ranges = "RANGES\n rng lim 2 need 3\n rng bal -1\n"
    private static let bounds = "BOUNDS\n UP bnd x 9\n"
    /// The sections in the usual order. By the rules of RANGES: lim ∈ [5 − 2, 5], need ∈
    /// [1, 1 + 3], bal ∈ [2 − 1, 2].
    private static let usual = head + rhs + ranges + bounds + "ENDATA\n"

    @Test func theUsualOrderIsReadAsBefore() throws {
        let lp = try MPSFormat.read(Self.usual)
        #expect(lp.rl == [3, 1, 1] && lp.ru == [5, 4, 2])
        #expect(lp.xl == [0] && lp.xu == [9])
        #expect(lp.c == [-1])
    }

    @Test func rhsRangesAndBoundsAreReadInAnyOrder() throws {
        let expected = try MPSFormat.read(Self.usual)
        let sections = [Self.rhs, Self.ranges, Self.bounds]
        var wrong: [String] = []
        for order in [[0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            let lp = try MPSFormat.read(Self.head + order.map { sections[$0] }.joined() + "ENDATA\n")
            if lp != expected { wrong.append("order \(order): rows [\(lp.rl), \(lp.ru)]") }
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
    }

    @Test func aSectionGivenTwiceAddsToWhatWasRead() throws {
        let expected = try MPSFormat.read(Self.usual)
        var wrong: [String] = []
        // RHS, RANGES, then RHS again for the remaining rows.
        let split = try MPSFormat.read(
            Self.head + "RHS\n rhs lim 5\n" + Self.ranges + "RHS\n rhs need 1\n rhs bal 2\n" + Self.bounds + "ENDATA\n")
        if split != expected { wrong.append("RHS twice: rows [\(split.rl), \(split.ru)]") }
        // A second ROWS section after the first right-hand side: lim ∈ [5 − 2, 5], late ≥ 4.
        let late = try MPSFormat.read(
            "NAME T\nROWS\n N obj\n L lim\nCOLUMNS\n x obj -1 lim 1\nRHS\n rhs lim 5\nROWS\n G late\nCOLUMNS\n x late 1\n"
                + "RANGES\n rng lim 2\nRHS\n rhs late 4\nENDATA\n")
        if late.rl != [3, 4] || late.ru != [5, inf] { wrong.append("ROWS twice: rows [\(late.rl), \(late.ru)]") }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
    }

    @Test func anMPSFileThatStopsEarlyIsRefused() throws {
        let complete = String(Self.usual.dropLast())            // ends with "ENDATA"
        // Controls: the whole text, with and without anything after ENDATA.
        let expected = try MPSFormat.read(Self.usual)
        #expect(try MPSFormat.read(complete) == expected)
        #expect(try MPSFormat.read(Self.usual + "anything after ENDATA\n is ignored\n") == expected)

        var wrong = prefixesNotRefused(complete) { try MPSFormat.read($0) }.map { "a prefix of \($0) characters is read" }
        let withoutEnd = answer { try MPSFormat.read(Self.head + Self.rhs) }
        if withoutEnd.syntax != "the document ends without ENDATA" { wrong.append("no ENDATA: \(withoutEnd.description)") }
        #expect(wrong.isEmpty, "\(wrong.count) defects, e.g. \(wrong.suffix(3))")
    }

    /// Refused before, and with the same message.
    @Test func anEmptyMPSDocumentKeepsItsMessage() {
        #expect(answer { try MPSFormat.read("") }.syntax == "the document has no ROWS or COLUMNS section")
        #expect(answer { try MPSFormat.read("NAME T\n") }.syntax == "the document has no ROWS or COLUMNS section")
        // ENDATA alone still ends a (trivial) document.
        #expect(answer { try MPSFormat.read("NAME T\nENDATA\n") }.description == "accepted")
    }

    @Test func aBoundsLineWithExtraFieldsIsRefused() throws {
        // `head` is nine lines, BOUNDS the tenth, the bound the eleventh.
        func file(_ bound: String) -> String { Self.head + "BOUNDS\n" + bound + "\nENDATA\n" }
        // Control: four fields are the most a BOUNDS line has; the fourth of FR is a dummy value.
        let free = try MPSFormat.read(file(" FR bnd x 0"))
        #expect(free.xl == [-inf] && free.xu == [inf])

        var wrong: [String] = []
        for bound in [" UP bnd x 9 extra 7", " UP bnd x 9 8", " FR bnd x 0 0", " MI bnd x 0 y 1"] {
            let result = answer { try MPSFormat.read(file(bound)) }
            if !isSyntax(result, line: 11) { wrong.append("\(bound): \(result.description)") }
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
    }
}

@Suite("Reader structure: LP")
struct LPReaderStructureTests {
    private static let text =
        "Minimize\n obj: x + 2 y\nSubject To\n c1: x + y >= 1\n c2: x - y <= 3\nBounds\n x <= 8\n y free\nGenerals\n x\nEnd\n"

    @Test func theUsualLPFileIsReadAsBefore() throws {
        let lp = try LPFormat.read(Self.text)
        #expect(lp.names.columns == ["x", "y"] && lp.names.rows == ["c1", "c2"])
        #expect(lp.c == [1, 2])
        #expect(lp.rl == [1, -inf] && lp.ru == [inf, 3])
        #expect(lp.xl == [0, -inf] && lp.xu == [8, inf])
        #expect(lp.integerColumns == [0])
        // Text after End is ignored, as before.
        #expect(try LPFormat.read(Self.text + "anything | after End\n") == lp)
        // One objective section may come after the constraints, as before.
        let late = try LPFormat.read("Subject To\n c1: x + y <= 1\nMinimize\n obj: x\nEnd\n")
        #expect(late.c == [1, 0] && late.ru == [1])
    }

    @Test func aSecondObjectiveSectionIsRefused() {
        let files: [(String, Int)] = [
            ("Minimize\n obj: x\nMaximize\n obj2: y\nSubject To\n c1: x + y <= 1\nEnd\n", 3),
            ("Minimize\n obj: x\nMinimize\n obj: y\nSubject To\n c1: x + y <= 1\nEnd\n", 3),
            ("Maximize\n obj: x\nSubject To\n c1: x + y <= 1\nMaximize\n y\nEnd\n", 5),
        ]
        var wrong: [String] = []
        for (text, line) in files {
            let result = answer { try LPFormat.read(text) }
            if result.description != "line \(line): a second objective section" { wrong.append(result.description) }
        }
        #expect(wrong.isEmpty, "\(wrong)")
    }

    @Test func textAfterABoundIsRefused() {
        var wrong: [String] = []
        for line in [" x <= 3 7 9", " x <= 3 y <= 4", " 1 <= x <= 3 y", " 1 <= x <= 3 4", " x = 2 3"] {
            let result = answer { try LPFormat.read("Minimize\n obj: x + y\nSubject To\n c1: x + y >= 1\nBounds\n\(line)\nEnd\n") }
            if result.description != "line 6: unexpected text after a bound" { wrong.append("\(line): \(result.description)") }
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
    }

    @Test func anLPFileThatStopsEarlyIsRefused() {
        let complete = String(Self.text.dropLast())            // ends with "End"
        var wrong = prefixesNotRefused(complete) { try LPFormat.read($0) }.map { "a prefix of \($0) characters is read" }
        let withoutEnd = answer { try LPFormat.read("Minimize\n obj: x\nSubject To\n c1: x >= 1\n") }
        if withoutEnd.syntax != "the file ends without 'End'" { wrong.append("no End: \(withoutEnd.description)") }
        #expect(wrong.isEmpty, "\(wrong.count) defects, e.g. \(wrong.suffix(3))")
    }
}

@Suite("Reader structure: one RHS and one RANGES value per row")
struct MPSReaderRepeatedValueTests {
    /// Eight lines; a section header that follows is line 9.
    private static let head = "NAME T\nROWS\n N obj\n L lim\n G need\nCOLUMNS\n x obj 1 lim 1\n x need 1\n"

    @Test func aSecondValueForARowIsRefused() {
        let files: [(String, Int)] = [
            ("RHS\n rhs lim 5\n rhs lim 7\n", 11),
            ("RHS\n rhs lim 5 lim 7\n", 10),
            ("RHS\n rhs1 lim 5\n rhs2 lim 7\n", 11),
            ("RHS\n rhs obj 1\n rhs obj 2\n", 11),
            ("RHS\n rhs lim 5\nRANGES\n rng lim 1\n rng lim 2\n", 13),
            ("RHS\n rhs lim 5\nRANGES\n rng need 1\nRHS\n rhs lim 6\n", 14),
        ]
        var wrong: [String] = []
        for (sections, line) in files {
            let result = answer { try MPSFormat.read(Self.head + sections + "ENDATA\n") }
            if !isSyntax(result, line: line) { wrong.append("\(sections): \(result.description)") }
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
    }

    /// Control: one value in RHS and one in RANGES for the same row are not a repetition.
    @Test func oneValueInEachSectionIsRead() throws {
        let lp = try MPSFormat.read(Self.head + "RHS\n rhs lim 5 need 1\nRANGES\n rng lim 2 need 3\nENDATA\n")
        #expect(lp.rl == [3, 1] && lp.ru == [5, 4])
    }
}
