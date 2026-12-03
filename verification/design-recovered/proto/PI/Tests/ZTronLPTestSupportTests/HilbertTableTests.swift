import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// A stand-in engine: answers every Hilbert LP with the point (1 + offset, …, 1 + offset),
/// the status and the warnings it was given.
private struct Canned: SolverStrategy {
    var offset = 0.0
    var status = SolveStatus.optimal
    var warnings: [String] = []

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        let x = [Double](repeating: 1 + offset, count: problem.n)
        return SolveRecord(status: status, objectiveValue: problem.objective(at: x), primal: x, warnings: warnings)
    }
}

@Suite struct HilbertTableTests {
    @Test func oneDigitIsHowTheReadmePrintsANumber() {
        #expect(HilbertTable.oneDigit(748.3) == "7e2")
        #expect(HilbertTable.oneDigit(3.4e10) == "3e10")
        #expect(HilbertTable.oneDigit(1.2e-15) == "1e-15")
        #expect(HilbertTable.oneDigit(0.61) == "6e-1")
        #expect(HilbertTable.oneDigit(1.68) == "2")
        #expect(HilbertTable.oneDigit(9.96) == "1e1")
        #expect(HilbertTable.oneDigit(0) == "0")
        #expect(HilbertTable.oneDigit(.nan) == "nan")
        #expect(HilbertTable.oneDigit(.infinity) == "inf")
        // What the table prints reads back as a number of the same magnitude.
        #expect(Double(HilbertTable.oneDigit(3.4e10)) == 3e10)
    }

    @Test func theHeaderNamesTheEngines() {
        let header = HilbertTable.header(engines: ["A()", "B()"])
        #expect(header == [
            "| Order | Condition estimate | Dense solve | `A()` | `B()` | Objective, worst relative error | Answers with a warning |",
            "|---|---|---|---|---|---|---|",
        ])
    }

    /// The last column counts the answers that carry a warning, whatever it says, and an
    /// answer that is not optimal is named.
    @Test func aRowCountsEveryAnswerWithAWarning() async throws {
        let row = try await HilbertTable.row(order: 4, engines: [
            ("exact", Canned()),
            ("noted", Canned(offset: 0.5, warnings: ["a notice that has nothing to do with conditioning"])),
            ("failing", Canned(status: .numericalFailure("canned"), warnings: ["first", "second"])),
        ])
        #expect(row.order == 4 && row.answers == 12)
        #expect(row.distance == [0, 0.5, 0])
        #expect(row.warnedByEngine == [0, 4, 4])
        #expect(row.warned == 8)
        #expect(row.notOptimal.count == 4 && row.notOptimal.allSatisfy { $0.contains("failing") })
        // The point (1.5, …, 1.5) has 1.5 times the objective of (1, …, 1).
        #expect(abs(row.objectiveError - 0.5) < 1e-12)
        // The 4 × 4 Hilbert matrix: condition number 28,375, solved to rounding by LAPACK.
        #expect(row.conditionEstimate > 1e4 && row.conditionEstimate < 1e5)
        #expect(row.denseSolve < 1e-9)
        #expect(row.markdown.hasPrefix("| 4 | ") && row.markdown.hasSuffix(" | 0 | 5e-1 | 0 | 5e-1 | 8 of 12 |"))
    }
}
