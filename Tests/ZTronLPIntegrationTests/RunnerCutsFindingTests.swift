import Foundation
import Testing
import ZTronLPOptimizer

/// The panel runner's `ZTRONLP_CUTS` (rows CUT-18.4 and CUT-22.4) and two findings of the review of group
/// CUT-18 (2026-12-18, Opus 5.5 · medium; `verification/implementation/handoff/review-cut15-18/
/// report.md`, findings 4 and 5). The runner is the release build of `Scripts/miplib`
/// (`swift build -c release` there); without it the suite is skipped. It runs as a process with
/// an absolute path and no shell, on the bundled netlib model `afiro`.
enum PanelRunner {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let binary = root.appendingPathComponent("Scripts/miplib/.build/release/Runner")
    static let source = root.appendingPathComponent("Scripts/miplib/Sources/Runner/main.swift")
    static let afiro = root.appendingPathComponent("Sources/ZTronLPTestSupport/Fixtures/netlib/afiro.mps")
    static var isBuilt: Bool { FileManager.default.isExecutableFile(atPath: binary.path) }

    /// The strategy records of one run of the runner: 1 thread, 10 s, 512 MB.
    static func records(_ strategies: [String], cuts: String?) throws -> [[String: Any]] {
        try run(strategies, cuts: cuts).records
    }

    /// One run of the runner on `model` (`afiro` where it is `nil`), 1 thread, 10 s, 512 MB:
    /// its strategy records, its exit status and what it wrote to standard error. The error
    /// text goes to a file, so that neither pipe can fill while the other is read.
    static func run(
        _ strategies: [String], cuts: String?, model: URL? = nil
    ) throws -> (records: [[String: Any]], status: Int32, errors: String) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-cuts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let errorFile = directory.appendingPathComponent("stderr.txt")
        FileManager.default.createFile(atPath: errorFile.path, contents: nil)
        let process = Process()
        process.executableURL = binary
        process.arguments = [(model ?? afiro).path, model == nil ? "afiro" : "model", "1", "10", "512"] + strategies
        var environment = ProcessInfo.processInfo.environment
        environment["ZTRONLP_CUTS"] = cuts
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

    /// A fixed-charge model as an MPS file in a new directory of its own: minimize
    /// `y₁ + y₂ + y₃ + y₄` with `x₁ + x₂ + x₃ + x₄ ≥ 5` and `x_i ≤ 2y_i`, y binary. Its
    /// relaxation has the optimum 2.5; every integer point has at least three binaries at 1,
    /// which is the mixed-integer rounding cut `y₁ + y₂ + y₃ + y₄ ≥ 3`. The caller removes the
    /// directory.
    ///
    /// Four pairs since 2026-12-20 (the owner: "Give it a new model"). With the three pairs
    /// of row CUT-20.6 the demand row gives each x_i ≥ 1, so y_i ≥ ½, and bound tightening
    /// by activity (rule M1, among the default presolve rules since PRE-21.6) rounds every
    /// binary to 1 at the root: the search ends in one node, no round of cuts runs and no
    /// root bound is recorded. With four pairs the row gives x_i ≥ −1, which is nothing, and
    /// the cut loop has the model: the same 2.5 before, 3 after and optimum 3.
    static func fixedChargeFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("fixedcharge.mps")
        let text = """
            NAME          FIXEDCHARGE
            ROWS
             N  COST
             G  DEMAND
             L  VUB1
             L  VUB2
             L  VUB3
             L  VUB4
            COLUMNS
                X1        DEMAND    1.0   VUB1      1.0
                X2        DEMAND    1.0   VUB2      1.0
                X3        DEMAND    1.0   VUB3      1.0
                X4        DEMAND    1.0   VUB4      1.0
                MARKER    'MARKER'  'INTORG'
                Y1        COST      1.0   VUB1      -2.0
                Y2        COST      1.0   VUB2      -2.0
                Y3        COST      1.0   VUB3      -2.0
                Y4        COST      1.0   VUB4      -2.0
                MARKER    'MARKER'  'INTEND'
            RHS
                RHS       DEMAND    5.0
            BOUNDS
             UP BND       Y1        1.0
             UP BND       Y2        1.0
             UP BND       Y3        1.0
             UP BND       Y4        1.0
            ENDATA

            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// A knapsack of six binaries as an MPS file in a new directory of its own: maximize
    /// `12x₁ + 11x₂ + 9x₃ + 8x₄ + 7x₅ + 5x₆` (written as a minimum) with
    /// `8x₁ + 7x₂ + 6x₃ + 5x₄ + 4x₅ + 3x₆ ≤ 17`. Each of the seven choices of cut families
    /// leaves the root on a bound of its own. The caller removes the directory.
    static func knapsackFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("knapsack.mps")
        let text = """
            NAME          KNAPSACK
            ROWS
             N  COST
             L  WEIGHT
            COLUMNS
                MARKER    'MARKER'  'INTORG'
                X1        COST      -12.0   WEIGHT    8.0
                X2        COST      -11.0   WEIGHT    7.0
                X3        COST      -9.0   WEIGHT    6.0
                X4        COST      -8.0   WEIGHT    5.0
                X5        COST      -7.0   WEIGHT    4.0
                X6        COST      -5.0   WEIGHT    3.0
                MARKER    'MARKER'  'INTEND'
            RHS
                RHS       WEIGHT    17.0
            BOUNDS
             UP BND       X1        1.0
             UP BND       X2        1.0
             UP BND       X3        1.0
             UP BND       X4        1.0
             UP BND       X5        1.0
             UP BND       X6        1.0
            ENDATA

            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}

/// Row CUT-18.4, green: the records of the three strategies with cuts carry `cuts: on`.
@Suite(.enabled(if: PanelRunner.isBuilt, "build the runner: swift build -c release in Scripts/miplib"))
struct RunnerCutsTests {
    @Test func onIsRecordedForBranchAndBound() throws {
        let records = try PanelRunner.records(
            ["BranchAndBound()", "BranchAndBound(engine: Simplex(.dual))", "Automatic()"], cuts: "on")
        #expect(records.count == 3)
        for record in records { #expect(record["cuts"] as? String == "on", "\(record["strategy"] ?? "?")") }
    }

    /// Row CUT-22.4: a comma list of `gomory`, `cover` and `mir` is taken, and the record's
    /// `cuts` is the value as it was given, whatever the order of the names.
    @Test func aListOfFamiliesIsEchoed() throws {
        for value in ["mir", "gomory,cover", "gomory,cover,mir", "mir,gomory", "off", "clique", "clique,gomory"] {
            let run = try PanelRunner.run(["BranchAndBound(engine: Simplex(.dual))"], cuts: value)
            #expect(run.status == 0 && run.records.count == 1, "\(value): exit \(run.status), \(run.errors)")
            #expect(run.records.first?["cuts"] as? String == value, "\(value)")
            #expect(run.records.first?["status"] as? String == "optimal", "\(value)")
        }
    }

    /// Row CUT-22.4: a name that is none of the list's is an error that names it (four names
    /// since row CUT-23.5 made `clique` one: the unknown name of the first case was `clique`
    /// until then, and is `zerohalf` now). The runner
    /// ends with status 2 before it reads the file, and writes no record. `on` and `off` are
    /// whole values: in a list they are unknown names, and so is the empty name.
    @Test func anUnknownNameIsAnErrorThatNamesIt() throws {
        for (value, name) in [("gomory,zerohalf", "zerohalf"), ("MIR", "MIR"), ("on,mir", "on"), ("gomory,", ""), ("", ""), ("gomory, mir", " mir")] {
            let run = try PanelRunner.run(["BranchAndBound()", "Simplex(.dual)"], cuts: value)
            #expect(run.status == 2 && run.records.isEmpty, "\(value): exit \(run.status), \(run.records.count) records")
            #expect(run.errors.contains("ZTRONLP_CUTS=\(value)") && run.errors.contains("\"\(name)\""), "\(value): \(run.errors)")
        }
    }

    /// Row CUT-22.4: a search that ran a round of cuts records the root's bound before the
    /// first round and after the last. On the fixed-charge model (four pairs, so that the
    /// root presolve does not decide it) with `mir`: 2.5, and 3 less the relaxation of the
    /// cut (4e-9). With `off` there is no round and neither field. The
    /// list `gomory,cover` is `on`: both records have the same two bounds, or neither has any.
    /// A strategy without cuts has neither.
    @Test func theRootBoundsAreRecorded() throws {
        let model = try PanelRunner.fixedChargeFile()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        for strategy in ["BranchAndBound()", "BranchAndBound(engine: Simplex(.dual))", "Automatic()"] {
            let mir = try PanelRunner.run([strategy], cuts: "mir", model: model).records
            #expect(mir.count == 1 && mir.first?["cuts"] as? String == "mir", "\(strategy)")
            let before = mir.first?["rootBoundBefore"] as? Double ?? .nan
            let after = mir.first?["rootBoundAfter"] as? Double ?? .nan
            #expect(abs(before - 2.5) <= 1e-9 && after > 3 - 1e-8 && after <= 3, "\(strategy): \(before), \(after)")
            #expect(abs((mir.first?["objective"] as? Double ?? .nan) - 3) <= 1e-9, "\(strategy)")
            let off = try PanelRunner.run([strategy], cuts: "off", model: model).records
            #expect(off.count == 1 && off.first?["rootBoundBefore"] == nil && off.first?["rootBoundAfter"] == nil, "\(strategy)")
            #expect(off.first?["cuts"] as? String == "off", "\(strategy)")
            let on = try PanelRunner.run([strategy], cuts: "on", model: model).records
            let list = try PanelRunner.run([strategy], cuts: "gomory,cover", model: model).records
            #expect(on.count == 1 && list.count == 1, "\(strategy)")
            for key in ["rootBoundBefore", "rootBoundAfter", "nodes"] {
                #expect(on.first?[key] as? Double == list.first?[key] as? Double, "\(strategy), \(key)")
            }
        }
        let lp = try PanelRunner.run(["Simplex(.dual)"], cuts: "mir", model: model).records
        #expect(lp.count == 1 && lp.first?["rootBoundBefore"] == nil && lp.first?["rootBoundAfter"] == nil)
    }

    /// The review of group CUT-22, finding 2 (a test gap): each name of a list turns on its own
    /// family and no other. The record does not name the families that ran, so the root bounds
    /// of the runner are compared with those of the library, called here with the families
    /// that the list names: on a knapsack on which each of the seven choices of families
    /// leaves the root on a bound of its own, which the test checks first. Mutants of
    /// `cutsOptions` that the tests before let pass: `mir` read as `gomory`
    /// (`theRootBoundsAreRecorded` takes any bound within 1e-8 of 3, which Gomory cuts reach
    /// too), and `cover` passed over (on the fixed-charge model the covers find nothing).
    @Test func eachNameTurnsOnItsOwnFamily() async throws {
        let model = try PanelRunner.knapsackFile()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        let lp = try MPSFormat.read(contentsOf: model)
        let lists: [(String, Cuts)] = [
            ("gomory", Cuts(gomory: true, knapsackCover: false, mir: false)),
            ("cover", Cuts(gomory: false, knapsackCover: true, mir: false)),
            ("mir", Cuts(gomory: false, knapsackCover: false, mir: true)),
            ("gomory,cover", Cuts(gomory: true, knapsackCover: true, mir: false)),
            ("cover,mir", Cuts(gomory: false, knapsackCover: true, mir: true)),
            ("mir,gomory", Cuts(gomory: true, knapsackCover: false, mir: true)),
            ("gomory,cover,mir", Cuts(gomory: true, knapsackCover: true, mir: true)),
        ]
        var bounds: [Double] = []
        for (value, cuts) in lists {
            let here = try await BranchAndBound(cuts: cuts).solve(lp).cuts
            let after = try #require(here.rootBoundAfter, "\(value): no round here")
            bounds.append(after)
            let record = try #require(try PanelRunner.run(["BranchAndBound()"], cuts: value, model: model).records.first)
            #expect(record["rootBoundBefore"] as? Double == here.rootBoundBefore, "\(value): \(String(describing: record["rootBoundBefore"]))")
            #expect(
                record["rootBoundAfter"] as? Double == after,
                "\(value): the runner \(String(describing: record["rootBoundAfter"])), the library \(after)")
        }
        #expect(Set(bounds).count == lists.count, "the lists do not all differ here: \(bounds)")
        let on = try #require(try PanelRunner.run(["BranchAndBound()"], cuts: "on", model: model).records.first)
        #expect(on["rootBoundAfter"] as? Double == bounds[3], "on is gomory,cover: \(String(describing: on["rootBoundAfter"]))")
    }
}

extension PanelRunner {
    /// K5 as an MPS file in a new directory of its own: minimize `−(x0 + … + x4)` over five
    /// binaries with the ten rows `x_i + x_j ≤ 1`. Its relaxation has the optimum −2.5 and
    /// the clique cut `Σx ≤ 1` brings the root bound to −1. The caller removes the directory.
    static func k5File() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("k5.mps")
        var pairs: [(Int, Int)] = []
        for i in 0..<5 {
            for j in (i + 1)..<5 { pairs.append((i, j)) }
        }
        var text = "NAME          K5\nROWS\n N  COST\n"
        for (i, j) in pairs { text += " L  E\(i)\(j)\n" }
        text += "COLUMNS\n    MARKER    'MARKER'  'INTORG'\n"
        for k in 0..<5 {
            text += "    X\(k)        COST      -1.0\n"
            for (i, j) in pairs where i == k || j == k { text += "    X\(k)        E\(i)\(j)       1.0\n" }
        }
        text += "    MARKER    'MARKER'  'INTEND'\nRHS\n"
        for (i, j) in pairs { text += "    RHS       E\(i)\(j)       1.0\n" }
        text += "BOUNDS\n"
        for k in 0..<5 { text += " UP BND       X\(k)        1.0\n" }
        text += "ENDATA\n"
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}

extension RunnerCutsTests {
    /// Row CUT-23.5: the runner accepts `clique`. On K5 the record of a run with `clique`
    /// echoes the value and has the two root bounds of the library called with clique cuts
    /// alone, −2.5 and −1; the name is not read as another family's: `gomory` alone leaves
    /// the root on another bound.
    @Test func cliqueIsANameOfTheList() async throws {
        let model = try PanelRunner.k5File()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        let lp = try MPSFormat.read(contentsOf: model)
        let only = Cuts(gomory: false, knapsackCover: false, mir: false, clique: true)
        let here = try await BranchAndBound(cuts: only).solve(lp).cuts
        #expect(here.applied[.clique] == 1 && abs((here.rootBoundBefore ?? .nan) + 2.5) <= 1e-9, "\(here.applied)")
        #expect(abs((here.rootBoundAfter ?? .nan) + 1) <= 1e-9, "\(String(describing: here.rootBoundAfter))")
        let run = try PanelRunner.run(["BranchAndBound()"], cuts: "clique", model: model)
        #expect(run.status == 0 && run.records.count == 1, "exit \(run.status), \(run.errors)")
        let record = run.records.first
        #expect(record?["cuts"] as? String == "clique" && record?["status"] as? String == "optimal")
        #expect(record?["rootBoundBefore"] as? Double == here.rootBoundBefore, "\(String(describing: record?["rootBoundBefore"]))")
        #expect(record?["rootBoundAfter"] as? Double == here.rootBoundAfter, "\(String(describing: record?["rootBoundAfter"]))")
        let gomory = try PanelRunner.run(["BranchAndBound()"], cuts: "gomory", model: model).records.first
        let other = gomory?["rootBoundAfter"] as? Double
        #expect(other != nil && other != here.rootBoundAfter, "gomory alone: \(String(describing: other))")
    }
}

/// Findings 4 and 5 of the review of group CUT-18: each test states what should hold and fails
/// on the runner as it stands, red on purpose.
@Suite(.enabled(if: PanelRunner.isBuilt, "build the runner: swift build -c release in Scripts/miplib"))
struct RunnerCutsFindingTests {
    /// Finding 5 (low): a strategy that takes no cuts (the LP engines, CP-SAT) should not carry a
    /// `cuts` field; today every record of a run with ZTRONLP_CUTS set has one.
    @Test func strategiesWithoutCutsCarryNoCutsField() throws {
        let records = try PanelRunner.records(["Simplex(.dual)", "Simplex(.primal)", "CPSAT()"], cuts: "on")
        #expect(records.count == 3)
        for record in records { #expect(record["cuts"] == nil, "\(record["strategy"] ?? "?")") }
    }

    /// Finding 4 (low, latent): without ZTRONLP_CUTS the branch-and-bound strategies should be
    /// built with the initializers' own default, not with `.none` written out, so that a change
    /// of the default reaches the panel. A behaviour cannot show it while the default is `.none`,
    /// so the test reads the runner's source for the line that writes `.none` out.
    @Test func anUnsetVariableLeavesTheInitializersDefault() throws {
        let text = try String(contentsOf: PanelRunner.source, encoding: .utf8)
        // The line as row CUT-22.4 left it (before: `cutsSetting == "on" ? .default : .none`).
        #expect(!text.contains("let cuts: Cuts = cutsValue ?? .none"))
    }
}
