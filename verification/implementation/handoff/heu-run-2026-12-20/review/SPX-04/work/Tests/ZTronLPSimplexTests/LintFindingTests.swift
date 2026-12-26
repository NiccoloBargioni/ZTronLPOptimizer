import Foundation
import Testing

// A finding beside STB-03.1 (2026-12-06), kept as a test at the owner's word ("document
// everything you find with a test"): `Scripts/lint.sh` exits 1 on the tree. The class `Heard`
// of `UnscaledResolveTests.swift`, which the review fixes of STB-02.4 added after that step's
// snapshot, breaks two of its rules. The lint's own output:
// `verification/implementation/handoff/redgreen-stb03/stb03.1-lint.txt`.
//
// The two rules are read here from the file itself. Their marks are put together from two
// pieces each, so that this file does not carry what it looks for.

@Suite struct LintFindingTests {
    static let lock = "NS" + "Lock"
    static let unchecked = "@un" + "checked Sendable"
    static let invariant = "// INVARIANT:"

    /// The lines of `UnscaledResolveTests.swift`, which lies beside this file.
    static func lines() throws -> [String] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("UnscaledResolveTests.swift")
        return try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
    }

    /// Rule C6: no lock in code. Rule C3: unchecked sendability carries its invariant in a
    /// comment directly above the declaration. Lines that are comments are not code.
    static func theFileBreaksNoRule(_ lines: [String]) {
        let code = lines.enumerated().filter { !$0.element.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        let locks = code.filter { $0.element.contains(lock) }.map { $0.offset + 1 }
        #expect(locks.isEmpty, "a lock on lines \(locks) (rule C6)")
        let bare = code.filter { $0.element.contains(unchecked) }
            .filter { $0.offset == 0 || !lines[$0.offset - 1].contains(invariant) }.map { $0.offset + 1 }
        #expect(bare.isEmpty, "unchecked sendability without its invariant on lines \(bare) (rule C3)")
    }

    @Test func findingTheTestsOfTheSecondRunBreakTwoRulesOfTheLint() throws {
        let lines = try Self.lines()
        // The file is the one meant: it has the class.
        #expect(lines.contains { $0.contains("final class Heard") })
        withKnownIssue("Scripts/lint.sh exits 1: the class Heard of UnscaledResolveTests.swift holds a lock (rule C6) and declares unchecked sendability without its invariant (rule C3)") {
            Self.theFileBreaksNoRule(lines)
        }
    }
}
