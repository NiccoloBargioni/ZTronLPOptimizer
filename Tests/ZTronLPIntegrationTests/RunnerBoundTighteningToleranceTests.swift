import Foundation
import Testing
import ZTronLPOptimizer

/// The panel runner's `ZTRONLP_M1_TOLERANCE` (the owner, 2026-12-20: "Add the setting"):
/// `column` or `row`, the reading of the feasibility tolerance by rule M1 of the root presolve
/// (`BranchAndBound(boundTighteningTolerance:)`, specification §7.3 and §13.17 item 42), so
/// that a sweep can run with either. The runner is the release build of `Scripts/miplib`;
/// without it the suite is skipped. The model is the one on which the two readings answer
/// otherwise: maximize x subject to `0.05·x + y ≤ 0.04999998`, x binary, y in [0, 1]. The
/// point x = 1 misses the row by 2e-8, which the search admits: the column's reading rounds
/// x ≤ 1 − 4e-7 to x ≤ 0 (objective 0), the row's keeps x ≤ 1 (objective −1 as the runner
/// minimizes −x).
@Suite(.enabled(if: PanelRunner.isBuilt, "the runner is not built: swift build -c release --package-path Scripts/miplib"))
struct RunnerBoundTighteningToleranceTests {
    static let strategies = ["BranchAndBound()", "BranchAndBound(engine: Simplex(.dual))"]

    static func modelFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-m1-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("smallcoefficient.mps")
        let text = """
            NAME          SMALLCOEF
            ROWS
             N  COST
             L  ROW
            COLUMNS
                MARKER    'MARKER'  'INTORG'
                X         COST      -1.0   ROW       0.05
                MARKER    'MARKER'  'INTEND'
                Y         ROW       1.0
            RHS
                RHS       ROW       0.04999998
            BOUNDS
             UP BND       X         1.0
             UP BND       Y         1.0
            ENDATA

            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// One run of the runner on the model with the variable set to `setting` (unset where
    /// `nil`), without cuts: 1 thread, 10 s, 512 MB.
    static func run(_ strategies: [String], setting: String?) throws -> (records: [[String: Any]], status: Int32, errors: String) {
        let model = try modelFile()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        let errorFile = model.deletingLastPathComponent().appendingPathComponent("stderr.txt")
        FileManager.default.createFile(atPath: errorFile.path, contents: nil)
        let process = Process()
        process.executableURL = PanelRunner.binary
        process.arguments = [model.path, "model", "1", "10", "512"] + strategies
        var environment = ProcessInfo.processInfo.environment
        environment["ZTRONLP_CUTS"] = nil
        environment["ZTRONLP_M1_TOLERANCE"] = setting
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = try FileHandle(forWritingTo: errorFile)
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let records = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
        }.filter { $0["strategy"] != nil }
        return (records, process.terminationStatus, (try? String(contentsOf: errorFile, encoding: .utf8)) ?? "")
    }

    /// With `row` the search keeps x = 1 and the record says which reading ran.
    @Test func rowRunsTheRowsReading() throws {
        let run = try Self.run(Self.strategies, setting: "row")
        #expect(run.status == 0, "\(run.errors)")
        #expect(run.records.count == 2)
        for record in run.records {
            #expect(record["m1Tolerance"] as? String == "row", "\(record)")
            #expect(record["status"] as? String == "optimal", "\(record)")
            #expect(record["objective"] as? Double == -1, "\(record)")
        }
    }

    /// With `column` the search runs as it does without the variable, and the record names
    /// the reading; without the variable the record has no such field.
    @Test func columnIsTheDefaultReading() throws {
        let named = try Self.run(Self.strategies, setting: "column")
        let unnamed = try Self.run(Self.strategies, setting: nil)
        #expect(named.status == 0 && unnamed.status == 0)
        #expect(named.records.count == 2 && unnamed.records.count == 2)
        for record in named.records {
            #expect(record["m1Tolerance"] as? String == "column", "\(record)")
            #expect(record["objective"] as? Double == 0, "\(record)")
        }
        for record in unnamed.records {
            #expect(record["m1Tolerance"] == nil, "\(record)")
            #expect(record["objective"] as? Double == 0, "\(record)")
        }
    }

    /// Any other value stops the runner before it reads the file (exit 2, the value on
    /// standard error), so no record claims a reading that did not run.
    @Test func anUnknownValueStopsTheRunner() throws {
        let run = try Self.run(Self.strategies, setting: "rows")
        #expect(run.status == 2)
        #expect(run.records.isEmpty)
        #expect(run.errors.contains("ZTRONLP_M1_TOLERANCE=rows"), "\(run.errors)")
    }

    /// A strategy that does not take the reading does not claim it: the record of a simplex
    /// run, and of `Automatic()`, which builds its own search, has no `m1Tolerance`.
    @Test func aStrategyThatDoesNotTakeTheReadingDoesNotClaimIt() throws {
        let run = try Self.run(["Simplex(.dual)", "Automatic()"], setting: "row")
        #expect(run.status == 0 && run.records.count == 2)
        for record in run.records { #expect(record["m1Tolerance"] == nil, "\(record)") }
    }
}
