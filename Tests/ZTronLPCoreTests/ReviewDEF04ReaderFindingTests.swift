// A finding of the step review of DEF-04.2 (2026-12-23; specification v0.2 §13.17 item 80)
// that reaches the package's own MPS reader. The review was of the independent checker
// (`Scripts/miplib/check_solution.py`); its reviewer read `MPSFormat.swift` and saw the same
// defect there. These tests run it. Two suites:
//
// - `ReviewDEF04ReaderFindingTests`: one bare failing test per case of the finding, red on
//   the tree as it was on 2026-12-23 before the repair.
// - `ReviewDEF04ReaderConfirmationTests`: green tests for what must stay as it is: the same
//   lines indented are read, and the two section lines that carry a field keep it.
//
// The finding: a line that starts in its first character is a section line for the reader,
// and only its first field was looked at. A right-hand side set that is itself named `RHS`
// (a common name) and whose lines are not indented (`RHS g 5`) was therefore taken for the
// section line a second time and its row and value dropped without a word. The problem read
// then has no bound on that row, and a solve of it is a wrong answer for the file: HiGHS
// 1.16.1 reads `g >= 5` from the same file and GLPK refuses the file. The same for RANGES.
// Target: ZTronLPCoreTests.

import Testing
import ZTronLPCore

/// One column x >= 0 with cost 1 and two rows, `s` (x <= ...) and `g` (x >= ...), in free
/// layout; `sections` holds everything between COLUMNS and ENDATA.
private func reviewDEF04Document(_ sections: String) -> String {
    "NAME t\nROWS\n N cost\n L s\n G g\nCOLUMNS\n x cost 1 s 1\n x g 1\n" + sections + "ENDATA\n"
}

/// The bounds of the row `g` of a read problem, or nil when the reader refused the text.
private func reviewDEF04RowG(_ sections: String) -> (lo: Double, hi: Double)? {
    guard let lp = try? MPSFormat.read(reviewDEF04Document(sections)),
          let i = lp.names.rows.firstIndex(of: "g")
    else { return nil }
    return (lp.rl[i], lp.ru[i])
}

@Suite("DEF-04 review, the package's reader: findings")
struct ReviewDEF04ReaderFindingTests {
    /// CRITICAL. `RHS g 5` in the first character: the pair is dropped and `g` reads as
    /// x >= 0, so the minimum of the file as read is 0 where the file says 5.
    @Test func aRightHandSideOnTheSectionLineIsReadOrRefused() {
        if let g = reviewDEF04RowG("RHS\n RHS s 10\nRHS g 5\n") {
            #expect(g.lo == 5, "the row g reads as [\(g.lo), \(g.hi)], the file says g >= 5")
        }
    }

    /// CRITICAL. `RANGES g 2` in the first character: the range is dropped and `g` reads as
    /// [5, inf) where the file says [5, 7].
    @Test func aRangeOnTheSectionLineIsReadOrRefused() {
        if let g = reviewDEF04RowG("RHS\n RHS g 5\nRANGES\nRANGES g 2\n") {
            #expect(g.lo == 5 && g.hi == 7, "the row g reads as [\(g.lo), \(g.hi)], the file says [5, 7]")
        }
    }

    /// The same line where no section of that name is open: `RHS g 5` right after COLUMNS,
    /// with no `RHS` line before it.
    @Test func aRightHandSideOnTheLineThatOpensTheSectionIsReadOrRefused() {
        if let g = reviewDEF04RowG("RHS g 5\n") {
            #expect(g.lo == 5, "the row g reads as [\(g.lo), \(g.hi)], the file says g >= 5")
        }
    }

    /// LOW (seen by the session beside the finding, 2026-12-23). A word after OBJSENSE that is
    /// neither MIN nor MAX is refused on a line of its own ("OBJSENSE must be MIN or MAX") and
    /// ignored on the section line: the problem is then minimised without a word.
    @Test func aSenseThatIsNoSenseIsRefusedOnTheSectionLineToo() {
        let text = "NAME t\nOBJSENSE LARGEST\nROWS\n N cost\n L s\nCOLUMNS\n x cost 1 s 1\nRHS\n RHS s 10\nENDATA\n"
        #expect(throws: (any Error).self) { _ = try MPSFormat.read(text) }
    }
}

@Suite("DEF-04 review, the package's reader: confirmations")
struct ReviewDEF04ReaderConfirmationTests {
    /// The same lines indented are data lines of a set named like its section, and are read.
    @Test func anIndentedLineOfASetNamedLikeItsSectionIsRead() throws {
        let rhs = try #require(reviewDEF04RowG("RHS\n RHS s 10\n RHS g 5\n"))
        #expect(rhs.lo == 5 && rhs.hi == .infinity)
        let range = try #require(reviewDEF04RowG("RHS\n RHS g 5\nRANGES\n RANGES g 2\n"))
        #expect(range.lo == 5 && range.hi == 7)
    }

    /// NAME keeps whatever follows it, and OBJSENSE its sense on the same line.
    @Test func theNameLineAndTheSenseOnItsLineKeepTheirFields() throws {
        let text = "NAME a model of three words\nOBJSENSE MAX\nROWS\n N cost\n L s\nCOLUMNS\n x cost 1 s 1\nRHS\n RHS s 10\nENDATA\n"
        let lp = try MPSFormat.read(text)
        #expect(lp.sense == .maximize)
        #expect(lp.m == 1 && lp.n == 1 && lp.ru[0] == 10)
    }

    /// The word that is no sense is refused on a line of its own, and MIN and MAX in either
    /// place, long or short, in any case, are read.
    @Test func theSenseOnItsOwnLineIsReadAndAWrongOneRefused() throws {
        func text(_ sense: String) -> String {
            "NAME t\n" + sense + "ROWS\n N cost\n L s\nCOLUMNS\n x cost 1 s 1\nRHS\n RHS s 10\nENDATA\n"
        }
        #expect(throws: (any Error).self) { _ = try MPSFormat.read(text("OBJSENSE\n LARGEST\n")) }
        for (lines, sense) in [("OBJSENSE\n MAX\n", ObjectiveSense.maximize), ("OBJSENSE\n MIN\n", .minimize),
                               ("OBJSENSE MAXIMIZE\n", .maximize), ("OBJSENSE minimize\n", .minimize),
                               ("OBJSENSE max\n", .maximize), ("", .minimize)] {
            #expect(try MPSFormat.read(text(lines)).sense == sense, "\(lines)")
        }
    }

    /// A section line by itself, with blanks after it, is a section line as before.
    @Test func aSectionLineWithBlanksAfterItIsRead() throws {
        let g = try #require(reviewDEF04RowG("RHS   \n RHS g 5\nRANGES\t\n RANGES g 2\n"))
        #expect(g.lo == 5 && g.hi == 7)
    }

    /// The one file of the MIPLIB 2017 collection whose section lines carry anything after
    /// the keyword (`ponderthis0517-inf`: `ROWS`, two blanks, a carriage return and a line
    /// feed; the scan of all 1,075 corpus files of 2026-12-23 found no other): blanks and the
    /// end of a line written by another system are no field, and the file is read.
    @Test func aSectionLineWithBlanksAndACarriageReturnIsRead() throws {
        let text = "NAME t\nROWS  \r\n N cost\r\n L s\r\n G g\r\nCOLUMNS  \r\n x cost 1 s 1\r\n x g 1\r\n"
            + "RHS  \r\n RHS s 10\r\n RHS g 5\r\nBOUNDS  \r\n UP BND x 8\r\nENDATA  \r\n"
        let lp = try MPSFormat.read(text)
        #expect(lp.m == 2 && lp.n == 1)
        #expect(lp.rl[1] == 5 && lp.ru[0] == 10 && lp.xu[0] == 8)
    }
}
