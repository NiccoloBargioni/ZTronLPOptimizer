// Closing review of group PRE-16 (2026-12-14), finding F6 (low), filed by the session as a
// test that fails on purpose. With `.duplicateColumns` taken out of `Rules.all` (the
// reviewer's mutant M5) the test of step PRE-16.6, `duplicateColumnsAreInTheDefaultRules`,
// does not fail: it traps ("Index out of range") and ends the test process, so every test
// after it in the run is lost with it. Read by the session in the mutant's log: the trap is
// `preDown.expandPrimal([])` on an outcome that is not `.solved` (the expectation before it
// has failed and does not stop the test; the loop above it has a `guard` for this). A trap
// cannot be shown by a test of the same process; what can be read is whether the test
// stops before that call. Nothing is repaired.

import Foundation
import Testing

@Suite struct ReviewPRE16GroupTestFindingTests {
    @Test func theTestOfTheDefaultRulesStopsRatherThanTrapsWhenTheRuleIsNotAmongThem() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("PresolveTests.swift"), encoding: .utf8)
        let start = try #require(text.range(of: "let preDown = Presolve.run(down)"))
        let rest = text[start.upperBound...]
        let call = try #require(rest.range(of: "preDown.expandPrimal([])"))
        let between = rest[..<call.lowerBound]
        #expect(
            between.contains("guard ") || between.contains("#require(") || between.contains("if preDown.outcome == .solved"),
            "nothing stops the test between the failed expectation on the outcome and `expandPrimal([])`")
    }
}
