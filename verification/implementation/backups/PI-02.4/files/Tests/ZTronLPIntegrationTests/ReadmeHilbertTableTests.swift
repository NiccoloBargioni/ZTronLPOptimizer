import Foundation
import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// README §5 publishes a table of what the engines return on Hilbert LPs. This test computes
// it and compares it with README.md. When it fails, its message ends with the table as
// measured, in the README's own markdown: paste those rows over the rows of the table.

@Suite struct ReadmeHilbertTableTests {
    /// The engines of the table's three columns, in the table's order.
    static func engines() -> [(name: String, strategy: any SolverStrategy)] {
        [("Simplex(.dual)", Simplex(.dual)), ("Simplex(.primal)", Simplex(.primal)), ("InteriorPoint()", InteriorPoint())]
    }

    /// README.md at the package root, found from this file's location.
    static func readme() throws -> String {
        // …/Tests/ZTronLPIntegrationTests/ReadmeHilbertTableTests.swift → three levels up.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
    }

    /// The cells of the table's data rows: the lines `| <order> | … |` of the section.
    static func publishedRows(in readme: String) -> [[String]] {
        var rows: [[String]] = []
        var inSection = false
        for line in readme.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("### ") { inSection = line == "### Linear programs: ill-conditioned ones" }
            guard inSection, line.hasPrefix("| ") else { continue }
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if let first = cells.first, Int(first) != nil { rows.append(cells) }
        }
        return rows
    }

    /// Whether a published number and a measured one agree to a factor of ten. The entries
    /// are rounding noise times the condition number: their digits depend on the machine's
    /// BLAS kernels, their magnitude does not. Nothing below 1e-15 is told apart.
    static func sameMagnitude(_ published: Double, _ measured: Double) -> Bool {
        let floor = 1e-15
        let a = max(published, floor)
        let b = max(measured, floor)
        return a <= 10 * b && b <= 10 * a
    }

    @Test func theTableInTheReadmeIsWhatTheEnginesReturn() async throws {
        let readme = try Self.readme()
        let published = Self.publishedRows(in: readme)
        var measured: [HilbertTable.Row] = []
        for order in HilbertTable.orders {
            measured.append(try await HilbertTable.row(order: order, engines: Self.engines()))
        }

        var mismatches: [String] = []
        if published.count != measured.count {
            mismatches.append("README has \(published.count) rows, the table has \(measured.count)")
        }
        for (cells, row) in zip(published, measured) {
            let numbers = [row.conditionEstimate, row.denseSolve] + row.distance + [row.objectiveError]
            guard cells.count == numbers.count + 2, cells[0] == String(row.order) else {
                mismatches.append("order \(row.order): README row is \(cells)")
                continue
            }
            for (k, value) in numbers.enumerated() {
                guard let text = Double(cells[k + 1]), Self.sameMagnitude(text, value) else {
                    mismatches.append("order \(row.order), column \(k + 2): README \(cells[k + 1]), measured \(HilbertTable.oneDigit(value))")
                    continue
                }
            }
            // The count is exact: an answer has a warning or it has none.
            let count = "\(row.warned) of \(row.answers)"
            if cells[cells.count - 1] != count {
                mismatches.append("order \(row.order), answers with a warning: README \(cells[cells.count - 1]), measured \(count)")
            }
        }
        let table = measured.map(\.markdown).joined(separator: "\n")
        let notOptimal = measured.flatMap { row in row.notOptimal.map { "order \(row.order), \($0)" } }
        // The header names the columns, and the sentence above the table is there.
        #expect(readme.contains(HilbertTable.header(engines: Self.engines().map { $0.name })[0]))
        #expect(readme.contains("Every solve at every order ends `optimal`."))
        withKnownIssue("A2-05, A3-10, A7-02, B7-03: the table of README §5 is not what the engines return") {
            #expect(mismatches.isEmpty, "README §5 differs from the engines:\n\(mismatches.joined(separator: "\n"))\nThe table as measured:\n\(table)")
            #expect(notOptimal.isEmpty, "README §5 says every solve at every order ends optimal: \(notOptimal)")
        }
    }
}
