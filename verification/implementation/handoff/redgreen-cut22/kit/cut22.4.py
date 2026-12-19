#!/usr/bin/env python3
"""Step CUT-22.4 applied to a tree, by exact replacements.

    python3 -I cut22.4.py <tree> tests | final

`tests`: the runner's tests (integration target). `final`: the runner and the panel script's
note. The red run is the tests against the runner as it was.
"""
import os, sys

tree, mode = sys.argv[1], sys.argv[2]
RUNNER = "Scripts/miplib/Sources/Runner/main.swift"
PANEL = "Scripts/miplib/run-panel.py"
TESTS = "Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift"


def replace(rel, old, new):
    path = os.path.join(tree, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if text.count(old) != 1:
        sys.exit(f"{rel}: {text.count(old)} matches of {old[:70]!r}")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text.replace(old, new))


if mode == "final":
    replace(
        RUNNER,
        '''/// `ZTRONLP_CUTS=on` or `off` (anything else, or nothing, leaves the strategies as they are): the
/// cutting planes of the branch-and-bound strategies and of `Automatic()` (specification v0.2
/// row CUT-18.4). The records carry it as `cuts`.
let cutsSetting: String? = {
    guard let value = ProcessInfo.processInfo.environment["ZTRONLP_CUTS"], value == "on" || value == "off" else {
        return nil
    }
    return value
}()
let cuts: Cuts = cutsSetting == "on" ? .default : .none
''',
        '''/// `ZTRONLP_CUTS`: the cutting planes of the branch-and-bound strategies and of `Automatic()`
/// (specification v0.2 rows CUT-18.4 and CUT-22.4). `on` is `cuts: .default` and `off` is
/// `cuts: .none`; a comma list of `gomory`, `cover` and `mir` switches on the families it names
/// and no other, with the limits of `.default` (`gomory,cover` is `.default`). The records
/// carry the value as it was given, as `cuts`, and a search that ran a round of cuts adds
/// `rootBoundBefore` and `rootBoundAfter`, the root's bound before the first round and after
/// the last, in the sense of the model. Without the variable the strategies run without cuts
/// and the records have no `cuts`.
///
/// The options a value stands for, or the first name in it that is none of the three. `on`
/// and `off` are whole values, not names of a list; an empty value has the empty name.
func cutsOptions(_ value: String) -> (cuts: Cuts?, unknown: String?) {
    if value == "on" { return (.default, nil) }
    if value == "off" { return (Cuts.none, nil) }
    var cuts = Cuts.none
    for name in value.split(separator: ",", omittingEmptySubsequences: false) {
        switch name {
        case "gomory": cuts.gomory = true
        case "cover": cuts.knapsackCover = true
        case "mir": cuts.mir = true
        default: return (nil, String(name))
        }
    }
    return (cuts, nil)
}

let cutsSetting: String? = ProcessInfo.processInfo.environment["ZTRONLP_CUTS"]
/// The options of `cutsSetting`. A name that is not one of the three stops the runner before it
/// reads the file (exit 2), so no record claims cuts that were not used.
let cutsValue: Cuts? = cutsSetting.map { value in
    let parsed = cutsOptions(value)
    guard let cuts = parsed.cuts else {
        FileHandle.standardError.write(
            "Runner: ZTRONLP_CUTS=\\(value): unknown name \\"\\(parsed.unknown ?? "")\\" (use on, off, or a comma list of gomory, cover, mir)\\n"
                .data(using: .utf8)!)
        exit(2)
    }
    return cuts
}
let cuts: Cuts = cutsValue ?? .none
''')
    replace(
        RUNNER,
        '''        fields["incumbentsBySource"] = bySource
''',
        '''        fields["incumbentsBySource"] = bySource
        if let before = b.cuts.rootBoundBefore, before.isFinite { fields["rootBoundBefore"] = before }
        if let after = b.cuts.rootBoundAfter, after.isFinite { fields["rootBoundAfter"] = after }
''')
    replace(
        PANEL,
        '''The environment variable `ZTRONLP_CUTS=on` or `off` (CUT-18.4) is passed on to the runner as the
shell has it: `on` runs the strategies `bb`, `bbdual` and `auto` with `cuts: .default`, `off` with
`cuts: .none`; anything else, or nothing, leaves them as they are. The runner's records of such a
run carry `cuts` (`on` or `off`).
''',
        '''The environment variable `ZTRONLP_CUTS` (CUT-18.4, CUT-22.4) is passed on to the runner as the
shell has it: `on` runs the strategies `bb`, `bbdual` and `auto` with `cuts: .default`, `off` with
`cuts: .none`, and a comma list of `gomory`, `cover` and `mir` with those families and no other;
without it they run without cuts. Any other name stops the runner (exit 2, the name on stderr), and
every job of the run is then an error record. The runner's records of such a run carry `cuts`, the
value as given, and a search that ran a round of cuts adds `rootBoundBefore` and `rootBoundAfter`.
''')
elif mode == "tests":
    replace(
        TESTS,
        '''/// The panel runner's `ZTRONLP_CUTS` (row CUT-18.4) and two findings of the review of group
''',
        '''/// The panel runner's `ZTRONLP_CUTS` (rows CUT-18.4 and CUT-22.4) and two findings of the review of group
''')
    replace(
        TESTS,
        '''    /// The strategy records of one run of the runner: 1 thread, 10 s, 512 MB.
    static func records(_ strategies: [String], cuts: String?) throws -> [[String: Any]] {
        let process = Process()
        process.executableURL = binary
        process.arguments = [afiro.path, "afiro", "1", "10", "512"] + strategies
        var environment = ProcessInfo.processInfo.environment
        environment["ZTRONLP_CUTS"] = cuts
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\\n").compactMap { line in
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
        }.filter { $0["strategy"] != nil }
    }
}
''',
        '''    /// The strategy records of one run of the runner: 1 thread, 10 s, 512 MB.
    static func records(_ strategies: [String], cuts: String?) throws -> [[String: Any]] {
        try run(strategies, cuts: cuts).records
    }

    /// One run of the runner on `model` (`afiro` where it is `nil`), 1 thread, 10 s, 512 MB:
    /// its strategy records, its exit status and what it wrote to standard error. The error
    /// text goes to a file, so that neither pipe can fill while the other is read.
    static func run(
        _ strategies: [String], cuts: String?, model: URL? = nil
    ) throws -> (records: [[String: Any]], status: Int32, errors: String) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-cuts-\\(UUID().uuidString)")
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
        let records = String(decoding: data, as: UTF8.self).split(separator: "\\n").compactMap { line in
            (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
        }.filter { $0["strategy"] != nil }
        return (records, process.terminationStatus, (try? String(contentsOf: errorFile, encoding: .utf8)) ?? "")
    }

    /// The fixed-charge model of row CUT-20.6 as an MPS file in a new directory of its own:
    /// minimize `y₁ + y₂ + y₃` with `x₁ + x₂ + x₃ ≥ 5` and `x_i ≤ 2y_i`, y binary. Its
    /// relaxation has the optimum 2.5; every integer point has three binaries at 1, which is
    /// the mixed-integer rounding cut `y₁ + y₂ + y₃ ≥ 3`. The caller removes the directory.
    static func fixedChargeFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-model-\\(UUID().uuidString)")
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
            COLUMNS
                X1        DEMAND    1.0   VUB1      1.0
                X2        DEMAND    1.0   VUB2      1.0
                X3        DEMAND    1.0   VUB3      1.0
                MARKER    'MARKER'  'INTORG'
                Y1        COST      1.0   VUB1      -2.0
                Y2        COST      1.0   VUB2      -2.0
                Y3        COST      1.0   VUB3      -2.0
                MARKER    'MARKER'  'INTEND'
            RHS
                RHS       DEMAND    5.0
            BOUNDS
             UP BND       Y1        1.0
             UP BND       Y2        1.0
             UP BND       Y3        1.0
            ENDATA

            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
''')
    replace(
        TESTS,
        '''        for record in records { #expect(record["cuts"] as? String == "on", "\\(record["strategy"] ?? "?")") }
    }
}
''',
        '''        for record in records { #expect(record["cuts"] as? String == "on", "\\(record["strategy"] ?? "?")") }
    }

    /// Row CUT-22.4: a comma list of `gomory`, `cover` and `mir` is taken, and the record's
    /// `cuts` is the value as it was given, whatever the order of the names.
    @Test func aListOfFamiliesIsEchoed() throws {
        for value in ["mir", "gomory,cover", "gomory,cover,mir", "mir,gomory", "off"] {
            let run = try PanelRunner.run(["BranchAndBound(engine: Simplex(.dual))"], cuts: value)
            #expect(run.status == 0 && run.records.count == 1, "\\(value): exit \\(run.status), \\(run.errors)")
            #expect(run.records.first?["cuts"] as? String == value, "\\(value)")
            #expect(run.records.first?["status"] as? String == "optimal", "\\(value)")
        }
    }

    /// Row CUT-22.4: a name that is none of the three is an error that names it. The runner
    /// ends with status 2 before it reads the file, and writes no record. `on` and `off` are
    /// whole values: in a list they are unknown names, and so is the empty name.
    @Test func anUnknownNameIsAnErrorThatNamesIt() throws {
        for (value, name) in [("gomory,clique", "clique"), ("MIR", "MIR"), ("on,mir", "on"), ("gomory,", ""), ("", ""), ("gomory, mir", " mir")] {
            let run = try PanelRunner.run(["BranchAndBound()", "Simplex(.dual)"], cuts: value)
            #expect(run.status == 2 && run.records.isEmpty, "\\(value): exit \\(run.status), \\(run.records.count) records")
            #expect(run.errors.contains("ZTRONLP_CUTS=\\(value)") && run.errors.contains("\\"\\(name)\\""), "\\(value): \\(run.errors)")
        }
    }

    /// Row CUT-22.4: a search that ran a round of cuts records the root's bound before the
    /// first round and after the last. On the fixed-charge model with `mir`: 2.5, and 3 less
    /// the relaxation of the cut (4e-9). With `off` there is no round and neither field. The
    /// list `gomory,cover` is `on`: both records have the same two bounds, or neither has any.
    /// A strategy without cuts has neither.
    @Test func theRootBoundsAreRecorded() throws {
        let model = try PanelRunner.fixedChargeFile()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        for strategy in ["BranchAndBound()", "BranchAndBound(engine: Simplex(.dual))", "Automatic()"] {
            let mir = try PanelRunner.run([strategy], cuts: "mir", model: model).records
            #expect(mir.count == 1 && mir.first?["cuts"] as? String == "mir", "\\(strategy)")
            let before = mir.first?["rootBoundBefore"] as? Double ?? .nan
            let after = mir.first?["rootBoundAfter"] as? Double ?? .nan
            #expect(abs(before - 2.5) <= 1e-9 && after > 3 - 1e-8 && after <= 3, "\\(strategy): \\(before), \\(after)")
            #expect(abs((mir.first?["objective"] as? Double ?? .nan) - 3) <= 1e-9, "\\(strategy)")
            let off = try PanelRunner.run([strategy], cuts: "off", model: model).records
            #expect(off.count == 1 && off.first?["rootBoundBefore"] == nil && off.first?["rootBoundAfter"] == nil, "\\(strategy)")
            #expect(off.first?["cuts"] as? String == "off", "\\(strategy)")
            let on = try PanelRunner.run([strategy], cuts: "on", model: model).records
            let list = try PanelRunner.run([strategy], cuts: "gomory,cover", model: model).records
            #expect(on.count == 1 && list.count == 1, "\\(strategy)")
            for key in ["rootBoundBefore", "rootBoundAfter", "nodes"] {
                #expect(on.first?[key] as? Double == list.first?[key] as? Double, "\\(strategy), \\(key)")
            }
        }
        let lp = try PanelRunner.run(["Simplex(.dual)"], cuts: "mir", model: model).records
        #expect(lp.count == 1 && lp.first?["rootBoundBefore"] == nil && lp.first?["rootBoundAfter"] == nil)
    }
}
''')
    # Finding 4 of the review of CUT-18 reads the runner's source for the line that writes
    # `.none` out. Step CUT-22.4 rewrites that line and keeps what it does (an unset variable
    # is `.none` written out), so the test reads for the line as it now is and stays red.
    replace(
        TESTS,
        '''        #expect(!text.contains(#"let cuts: Cuts = cutsSetting == "on" ? .default : .none"#))
''',
        '''        // The line as row CUT-22.4 left it (before: `cutsSetting == "on" ? .default : .none`).
        #expect(!text.contains("let cuts: Cuts = cutsValue ?? .none"))
''')
else:
    sys.exit("mode?")
print(f"22.4 {mode}: applied to {tree}")
