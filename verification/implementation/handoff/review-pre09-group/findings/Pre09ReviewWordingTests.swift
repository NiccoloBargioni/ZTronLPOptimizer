import Foundation
import Testing
@testable import ZTronLPCore

/// Closing review of group PRE-09 (P4, dominated columns): wording findings, all low. Each
/// test first shows the behaviour (green), then reads the doc comment of the changed file
/// that should say it (red on the code as it stands). Compiles in `Tests/ZTronLPCoreTests`.
@Suite struct Pre09ReviewWordingTests {
    /// The source of `PresolveWorkspace.swift`, found from this file's own path.
    static func workspaceSource() throws -> String {
        let here = URL(fileURLWithPath: #filePath)
        let file = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/ZTronLPCore/Model/PresolveWorkspace.swift")
        return try String(contentsOf: file, encoding: .utf8)
    }

    /// The lines of the doc comment just above the first line that contains `declaration`.
    static func docComment(above declaration: String, in source: String) -> String {
        let lines = source.components(separatedBy: "\n")
        guard let k = lines.firstIndex(where: { $0.contains(declaration) }) else { return "" }
        var doc: [String] = []
        var i = k - 1
        while i >= 0, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("///") {
            doc.insert(lines[i], at: 0)
            i -= 1
        }
        return doc.joined(separator: "\n")
    }

    /// Finding W1 (low). `PresolveWorkspace.unboundedColumn` is documented as "The first
    /// empty column whose cost improves forever". Since PRE-09.3 P4 records a column that is
    /// in rows and stays in them: `min x − y`, `x + y ≤ 10`, x ≤ 5 free below, y in [0, 20]
    /// records column 0, which keeps its row.
    @Test func theRecordOfAnImprovingColumnIsDocumentedAsAnEmptyColumn() throws {
        let inf = Double.infinity
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, -1],
            xl: [-inf, 0], xu: [5, 20], rl: [-inf], ru: [10])
        let pre = Presolve.run(lp)
        #expect(pre.unboundedColumn == 0 && pre.columnOrigin.contains(0) && pre.reduced.m == 1)   // green
        let doc = Self.docComment(above: "var unboundedColumn: Int?", in: try Self.workspaceSource())
        #expect(!doc.contains("first empty column"), "the doc comment reads: \(doc)")             // red
    }

    /// Finding W2 (low). The doc comment of `runPasses(stop:)` lists one pass as "integer
    /// rounding and fixed columns, P1's infeasibility test …, redundant rows (P2), forcing
    /// rows (P3), singleton rows, empty rows, empty columns": P4, which runs between the
    /// singleton rows and the empty rows since PRE-09.2, is not in it.
    @Test func theDocOfThePassesNamesP4() throws {
        let doc = Self.docComment(above: "mutating func runPasses(", in: try Self.workspaceSource())
        #expect(doc.contains("forcing rows (P3)"))                                                // green: the list is there
        #expect(doc.contains("P4") || doc.contains("dominated"), "the doc comment reads: \(doc)")   // red
    }

    /// Finding W3 (low). The doc comment of `record(_:rule:boundsTightened:)` says "What one
    /// firing is" for every rule up to `.forcingRows`; `.dominatedColumns` (one column
    /// removed; the record of an improving column is none) is not among them.
    @Test func theDocOfRecordSaysWhatAFiringOfP4Is() throws {
        let doc = Self.docComment(above: "mutating func record(", in: try Self.workspaceSource())
        #expect(doc.contains("`.forcingRows`, one row removed"))                                  // green
        #expect(doc.contains("`.dominatedColumns`"), "the doc comment reads: \(doc)")             // red
    }
}
