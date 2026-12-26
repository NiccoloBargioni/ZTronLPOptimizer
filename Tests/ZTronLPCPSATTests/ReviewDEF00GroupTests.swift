import Foundation
import Testing

// Review of group DEF-00 (specification v0.2 §13.0): CP-SAT.

@Suite struct ReviewDEF00GroupFindingTests {
    /// The LP workers of CP-SAT run simplex engines, which record events: the record of the
    /// solve has to hold them. No hook reaches those engines, so the test reads the source.
    @Test func theRecordHoldsTheEventsOfTheRelaxationsEngines() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = root.appendingPathComponent("Sources/ZTronLPCPSAT/CPSAT.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        let record = try #require(text.range(of: "let record = SolveRecord("))
        #expect(text[record.upperBound...].prefix(400).contains("defenses:"))
    }
}
