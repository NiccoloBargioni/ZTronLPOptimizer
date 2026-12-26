// MIPLIB 2017 sweep runner: reads one MPS file once, then runs each named strategy on it with
// the same limits, printing one JSON line per strategy as soon as it ends (so a crash or a kill
// keeps what finished). Built twice, against the current tree and against HEAD 3130157.
//   Runner <file.mps> <instance> <threads> <timeLimit s> <memoryBudget MB> <strategy>...
// With ZTRONLP_TOLERANCE_SCALE=<s> in the environment (DEF-14.6), the engines that take
// tolerances are built with `Tolerances().scaled(by: s)`, and every strategy's record carries
// `toleranceScale` and whether the scale reached its engine (`toleranceScaleApplied`).
//
// Two options (specification v0.2 §13.0 and §13.4, row DEF-04.6), each with its value, anywhere
// on the command line:
//   --solution-dir <dir>   every point a strategy returns is written to
//                          <dir>/<instance>.<strategy>.sol (the strategy's short name, as
//                          run-panel.py has it), in the format Scripts/miplib/check_solution.py
//                          reads, and the strategy's record names the file in `solution`
//   --reference <file>     a point in that format becomes `SolveContext.referenceSolution` of
//                          every strategy, and the read record carries the model's objective at
//                          it, `referenceObjective`
// ZTRONLP_AUDIT in the environment becomes `SolveContext.audit` (`auditSetting` below). Every
// strategy record carries `defenses`: the defense events of its analysis, each with the name of
// its kind and its detail.
import Foundation
import ZTronLPOptimizer

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

func emit(_ fields: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write("\n".data(using: .utf8)!)
}

/// The strategy a name stands for, built with `tolerances` where its initializer takes them; the
/// second value says whether it did. `CPSAT()` and `Automatic()` take no tolerances: with a
/// scale they run as without one, and their records say so.
/// `ZTRONLP_CUTS`: the cutting planes of the branch-and-bound strategies and of `Automatic()`
/// (specification v0.2 rows CUT-18.4 and CUT-22.4). `on` is `cuts: .default` and `off` is
/// `cuts: .none`; a comma list of `gomory`, `cover`, `mir` and `clique` (row CUT-23.5) switches on
/// the families it names and no other, with the limits of `.default` (`gomory,cover` is
/// `.default`). The records
/// carry the value as it was given, as `cuts`, and a search that ran a round of cuts adds
/// `rootBoundBefore` and `rootBoundAfter`, the root's bound before the first round and after
/// the last, in the sense of the model. Without the variable the strategies run without cuts
/// and the records have no `cuts`.
///
/// The options a value stands for, or the first name in it that is none of the four. `on`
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
        case "clique": cuts.clique = true
        default: return (nil, String(name))
        }
    }
    return (cuts, nil)
}

let cutsSetting: String? = ProcessInfo.processInfo.environment["ZTRONLP_CUTS"]
/// The options of `cutsSetting`. A name that is not one of the four stops the runner before it
/// reads the file (exit 2), so no record claims cuts that were not used.
let cutsValue: Cuts? = cutsSetting.map { value in
    let parsed = cutsOptions(value)
    guard let cuts = parsed.cuts else {
        FileHandle.standardError.write(
            "Runner: ZTRONLP_CUTS=\(value): unknown name \"\(parsed.unknown ?? "")\" (use on, off, or a comma list of gomory, cover, mir, clique)\n"
                .data(using: .utf8)!)
        exit(2)
    }
    return cuts
}
let cuts: Cuts = cutsValue ?? .none

/// `ZTRONLP_M1_TOLERANCE`: how rule M1 of the root presolve (bound tightening by activity,
/// specification v0.2 §7.3 and §13.17 item 42) reads the feasibility tolerance in the
/// strategies named `BranchAndBound(...)`: `column`, the default of the package, or `row`
/// (`BranchAndBound(boundTighteningTolerance:)`). The records of those strategies carry the
/// value as it was given, as `m1Tolerance`. Without the variable they run with the default
/// and their records have no `m1Tolerance`. `Automatic()` builds its own search and does not
/// take the reading: it runs with the default whatever the variable says, and its record does
/// not carry the field. Any other value stops the runner before it reads the file (exit 2),
/// so no record claims a reading that did not run.
let m1ToleranceSetting: String? = ProcessInfo.processInfo.environment["ZTRONLP_M1_TOLERANCE"]
let m1Tolerance: Presolve.Options.BoundTighteningTolerance = {
    switch m1ToleranceSetting {
    case nil, "column"?: return .column
    case "row"?: return .row
    case let value?:
        FileHandle.standardError.write(
            "Runner: ZTRONLP_M1_TOLERANCE=\(value): unknown value (use column or row)\n".data(using: .utf8)!)
        exit(2)
    }
}()
/// Whether the strategy `name` takes `m1Tolerance`.
func takesM1Tolerance(_ name: String) -> Bool { name.hasPrefix("BranchAndBound(") }

func strategy(_ name: String, tolerances: Tolerances?) -> (any SolverStrategy, scaled: Bool)? {
    if let t = tolerances {
        switch name {
        case "Simplex(.primal)": return (Simplex(.primal, tolerances: t), true)
        case "Simplex(.dual)": return (Simplex(.dual, tolerances: t), true)
        case "InteriorPoint()": return (InteriorPoint(tolerances: t), true)
        case "BranchAndBound()": return (BranchAndBound(engine: Simplex(.primal, tolerances: t), cuts: cuts, boundTighteningTolerance: m1Tolerance), true)
        case "BranchAndBound(engine: Simplex(.dual))": return (BranchAndBound(engine: Simplex(.dual, tolerances: t), cuts: cuts, boundTighteningTolerance: m1Tolerance), true)
        default: break
        }
    }
    guard let s = strategy(name) else { return nil }
    return (s, false)
}

func strategy(_ name: String) -> (any SolverStrategy)? {
    switch name {
    case "Simplex(.primal)": return Simplex(.primal)
    case "Simplex(.dual)": return Simplex(.dual)
    case "InteriorPoint()": return InteriorPoint()
    case "BranchAndBound()": return BranchAndBound(cuts: cuts, boundTighteningTolerance: m1Tolerance)
    case "BranchAndBound(engine: Simplex(.dual))": return BranchAndBound(engine: Simplex(.dual), cuts: cuts, boundTighteningTolerance: m1Tolerance)
    case "CPSAT()": return CPSAT()
    case "CPSAT(lpPropagator: false)": return CPSAT(lpPropagator: false)
    case "Automatic()": return Automatic(cuts: cuts)
    default: return nil
    }
}

/// Counters of the engine's own analysis (BEN-02): what the cast to the engine's type gives.
/// An analysis of another kind adds nothing.
/// `Automatic` returns its analysis wrapped in `AnySolutionAnalysis`: the casts below see the
/// concrete analysis only after `unwrap(as:)`, and the wrapper says which engine ran (`engine`).
/// `iterationsPerSecond` of an interior-point run is interior-point iterations over the whole
/// time, crossover included: it is not comparable with a simplex rate (the summary marks it).
func addCounters(_ fields: inout [String: Any], analysis wrapped: any SolutionAnalysis, seconds: Double) {
    var a: any SolutionAnalysis = wrapped
    if let any = wrapped as? AnySolutionAnalysis {
        fields["engine"] = any.engine
        if let b = any.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self) { a = b }
        else if let s = any.unwrap(as: SimplexAnalysis.self) { a = s }
        else if let ip = any.unwrap(as: InteriorPointAnalysis.self) { a = ip }
    }
    func lpCounters(_ s: SimplexAnalysis) {
        fields["iterations"] = s.iterations
        fields["phase1Iterations"] = s.phase1Iterations
        fields["refactorizations"] = s.refactorizations
        if seconds > 0 { fields["iterationsPerSecond"] = Double(s.iterations) / seconds }
    }
    if let b = a as? BranchAndBoundAnalysis<SimplexAnalysis> {
        fields["nodes"] = b.nodesProcessed
        fields["nodesOpen"] = b.nodesOpen
        fields["lpIterations"] = b.lpIterations
        var bySource: [String: Int] = [:]
        for event in b.incumbentHistory { bySource[event.source, default: 0] += 1 }
        fields["incumbentsBySource"] = bySource
        if let before = b.cuts.rootBoundBefore, before.isFinite { fields["rootBoundBefore"] = before }
        if let after = b.cuts.rootBoundAfter, after.isFinite { fields["rootBoundAfter"] = after }
        if seconds > 0 { fields["nodesPerSecond"] = Double(b.nodesProcessed) / seconds }
    } else if let s = a as? SimplexAnalysis {
        lpCounters(s)
    } else if let ip = a as? InteriorPointAnalysis {
        fields["iterations"] = ip.iterations
        fields["rateKind"] = "ipm"
        if seconds > 0 { fields["iterationsPerSecond"] = Double(ip.iterations) / seconds }
        if let c = ip.crossover {
            fields["crossoverIterations"] = c.iterations
            fields["crossoverPhase1Iterations"] = c.phase1Iterations
            fields["crossoverRefactorizations"] = c.refactorizations
        }
    }
}

/// Peak resident size of this process so far, in bytes. `ru_maxrss` is in bytes on macOS (it
/// is in kilobytes on Linux): this runner is built for macOS and assumes bytes.
func peakRSSBytes() -> Int {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Int(usage.ru_maxrss)
}

/// The command line without the options that `option` has taken out of it.
var arguments = CommandLine.arguments
/// The value of the option `name`, taken out of `arguments` together with the name; `nil`
/// when the command line does not have it. An option without a value stops the runner (exit 2).
func option(_ name: String) -> String? {
    guard let k = arguments.firstIndex(of: name) else { return nil }
    guard k + 1 < arguments.count else {
        FileHandle.standardError.write("Runner: \(name) needs a value\n".data(using: .utf8)!)
        exit(2)
    }
    let value = arguments[k + 1]
    arguments.removeSubrange(k...(k + 1))
    return value
}
let solutionDirectory: String? = option("--solution-dir")
let referencePath: String? = option("--reference")

/// `ZTRONLP_AUDIT`: the audits of specification v0.2 §13.0, `SolveContext.audit` of every
/// strategy of the run: `all`, or a comma list of `presolve`, `cuts`, `hotStart` and `prunes`.
/// The strategies' records carry the value as it was given, as `audit`. Without the variable
/// no audit is asked for and the records have no `audit`. Any other name stops the runner
/// before it reads the file (exit 2), so no record claims an audit that was not asked for.
let auditSetting: String? = ProcessInfo.processInfo.environment["ZTRONLP_AUDIT"]
let audit: AuditOptions = {
    guard let auditSetting else { return [] }
    var options: AuditOptions = []
    for name in auditSetting.split(separator: ",", omittingEmptySubsequences: false) {
        switch name {
        case "all": options.formUnion(.all)
        case "presolve": options.insert(.presolve)
        case "cuts": options.insert(.cuts)
        case "hotStart": options.insert(.hotStart)
        case "prunes": options.insert(.prunes)
        default:
            FileHandle.standardError.write(
                "Runner: ZTRONLP_AUDIT=\(auditSetting): unknown name \"\(name)\" (use all, or a comma list of presolve, cuts, hotStart, prunes)\n"
                    .data(using: .utf8)!)
            exit(2)
        }
    }
    return options
}()

/// The short names of the strategies, as Scripts/miplib/run-panel.py has them (`SHORT`): the
/// `<strategy>` of a point's file `<instance>.<strategy>.sol`.
let shortNames: [String: String] = [
    "Simplex(.primal)": "primal", "Simplex(.dual)": "dual", "InteriorPoint()": "ipm",
    "BranchAndBound()": "bb", "BranchAndBound(engine: Simplex(.dual))": "bbdual", "CPSAT()": "cpsat",
    "CPSAT(lpPropagator: false)": "cpsat-nolp", "Automatic()": "auto",
]

/// A number with 17 significant digits: the text reads back as the same `Double`.
func digits17(_ value: Double) -> String { String(format: "%.17g", value) }

/// Writes a point as `<directory>/<instance>.<strategy>.sol`, the format
/// Scripts/miplib/check_solution.py reads: `# objective <value>` (left out when the answer has
/// no finite objective), `# status <status>`, then one line `<name> <value>` per column, every
/// number with 17 significant digits. The directory is made if it is not there. Returns the
/// file's name, or `nil` when the file could not be written.
func writePoint(
    _ x: [Double], names: [String], objective: Double?, status: String, instance: String, strategy: String,
    directory: String
) -> String? {
    let file = "\(instance).\(shortNames[strategy] ?? strategy).sol"
    var text = ""
    if let objective, objective.isFinite { text += "# objective \(digits17(objective))\n" }
    text += "# status \(status)\n"
    for j in 0..<x.count { text += "\(names[j]) \(digits17(x[j]))\n" }
    do {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try text.write(
            to: URL(fileURLWithPath: directory).appendingPathComponent(file), atomically: true, encoding: .utf8)
        return file
    } catch {
        return nil
    }
}

/// The point of a `.sol` file as one value per column of the model, in the order of `names`:
/// lines `<name> <value>`; a line whose first field is `#` and an empty line are passed over.
/// `nil` and the reason when the file cannot be read, a line is not a name and a finite
/// number, a name is no column or comes twice, or a column is not given.
func readPoint(_ path: String, names: [String]) -> (point: [Double]?, problem: String) {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return (nil, "the file cannot be read") }
    var index: [String: Int] = [:]
    for (j, name) in names.enumerated() { index[name] = j }
    var point = [Double](repeating: .nan, count: names.count)
    var given = 0
    for line in text.split(whereSeparator: { $0.isNewline }) {
        let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
        if fields.isEmpty || fields[0] == "#" { continue }
        guard fields.count == 2, let value = Double(String(fields[1])), value.isFinite else {
            return (nil, "the line \"\(line)\" is not a name and a finite number")
        }
        guard let j = index[String(fields[0])] else { return (nil, "\(fields[0]) is no column of the model") }
        guard point[j].isNaN else { return (nil, "\(fields[0]) is given twice") }
        point[j] = value
        given += 1
    }
    guard given == names.count else { return (nil, "\(names.count - given) column(s) of the model are not given") }
    return (point, "")
}

/// The name of a defense kind as specification v0.2 §13.0 lists it: the name of the case
/// (its `description` is a sentence).
func kindName(_ kind: DefenseEvent.Kind) -> String {
    switch kind {
    case .postsolveRepaired: return "postsolveRepaired"
    case .invalidCut: return "invalidCut"
    case .hotStartDisagreed: return "hotStartDisagreed"
    case .finalCheckFailed: return "finalCheckFailed"
    case .presolveLostTheOptimum: return "presolveLostTheOptimum"
    case .escapeCheckContradiction: return "escapeCheckContradiction"
    case .governorLimit: return "governorLimit"
    case .fillFallback: return "fillFallback"
    case .updateDemoted: return "updateDemoted"
    case .memoryUnaccounted: return "memoryUnaccounted"
    case .pruneNotConfirmed: return "pruneNotConfirmed"
    case .symmetryRowsInvalid: return "symmetryRowsInvalid"
    case .proofContradiction: return "proofContradiction"
    case .pointRulesDisagreed: return "pointRulesDisagreed"
    }
}

let args = arguments
let path = args[1], instance = args[2]
let threads = Int(args[3])!, limit = Double(args[4])!, budgetMB = Int(args[5])!
let names = Array(args.dropFirst(6))

/// The scale of ZTRONLP_TOLERANCE_SCALE, nil when it is not set. A value that is not a positive,
/// finite number stops the runner before it reads the file (exit 2), so no record claims a scale
/// that was not used.
let toleranceScale: Double? = {
    guard let raw = ProcessInfo.processInfo.environment["ZTRONLP_TOLERANCE_SCALE"] else { return nil }
    guard let s = Double(raw), s > 0, s.isFinite else {
        FileHandle.standardError.write("Runner: ZTRONLP_TOLERANCE_SCALE=\(raw) is not a positive, finite number\n".data(using: .utf8)!)
        exit(2)
    }
    return s
}()
let tolerances = toleranceScale.map { Tolerances().scaled(by: $0) }

let readStart = now()
let lp: CompiledLP
do {
    lp = try MPSFormat.read(contentsOf: URL(fileURLWithPath: path))
} catch {
    emit(["instance": instance, "phase": "read", "error": "\(error)", "readSeconds": now() - readStart])
    exit(0)
}
var readRecord: [String: Any] = [
    "instance": instance, "phase": "read", "readSeconds": now() - readStart, "rows": lp.m, "columns": lp.n,
    "nonzeros": lp.nnz, "integers": lp.integerColumns.count, "sense": lp.sense == .maximize ? "max" : "min",
]
// The reference point of `--reference`. One that is no point of this model (a name that is no
// column, a column that is missing) stops the runner (exit 2), so no record claims a
// reference that no strategy had.
var reference: [Double]? = nil
if let referencePath {
    let read = readPoint(referencePath, names: lp.names.columns)
    guard let point = read.point else {
        FileHandle.standardError.write("Runner: --reference \(referencePath): \(read.problem)\n".data(using: .utf8)!)
        exit(2)
    }
    reference = point
    readRecord["referenceObjective"] = lp.objective(at: point)
}
emit(readRecord)

var context = SolveContext()
context.timeLimit = limit
context.threads = threads
context.memoryBudgetBytes = budgetMB * 1_048_576
context.audit = audit
context.referenceSolution = reference

for name in names {
    guard let built = strategy(name, tolerances: tolerances) else {
        emit(["instance": instance, "strategy": name, "error": "unknown strategy"])
        continue
    }
    let s = built.0, scaled = built.scaled
    func withScale(_ fields: [String: Any]) -> [String: Any] {
        guard let toleranceScale else { return fields }
        var fields = fields
        fields["toleranceScale"] = toleranceScale
        fields["toleranceScaleApplied"] = scaled
        return fields
    }
    let start = now()
    do {
        let a = try await s.solve(lp, context: context)
        var fields: [String: Any] = [
            "instance": instance, "strategy": name, "status": "\(a.status)", "wall": now() - start,
            "seconds": a.seconds, "warnings": a.warnings.count,
        ]
        if let v = a.objectiveValue, v.isFinite { fields["objective"] = v }
        if let b = a.bound, b.isFinite { fields["bound"] = b }
        if let x = a.primal {
            let v = lp.maxViolation(at: x)
            fields["violationBounds"] = v.bounds.isFinite ? v.bounds : -1
            fields["violationRows"] = v.rows.isFinite ? v.rows : -1
            var frac = 0.0
            for j in lp.integerColumns { let xj = x[Int(j)]; frac = max(frac, abs(xj - xj.rounded())) }
            fields["integrality"] = frac.isFinite ? frac : -1
            if let solutionDirectory {
                // The point goes to its file before the record is printed: a record that names
                // a file has it whole.
                if let file = writePoint(
                    x, names: lp.names.columns, objective: a.objectiveValue, status: "\(a.status)",
                    instance: instance, strategy: name, directory: solutionDirectory) {
                    fields["solution"] = file
                } else {
                    fields["solutionError"] = "the point could not be written to \(solutionDirectory)"
                }
            }
        }
        fields["defenses"] = a.defenses.map { ["kind": kindName($0.kind), "detail": $0.detail] }
        if let auditSetting { fields["audit"] = auditSetting }
        addCounters(&fields, analysis: a, seconds: a.seconds)
        if let cutsSetting { fields["cuts"] = cutsSetting }
        if let m1ToleranceSetting, takesM1Tolerance(name) { fields["m1Tolerance"] = m1ToleranceSetting }
        fields["peakRSSBytes"] = peakRSSBytes()
        emit(withScale(fields))
    } catch {
        emit(withScale(["instance": instance, "strategy": name, "error": "\(error)", "wall": now() - start]))
    }
}

// The presolve record comes last, so that it can neither delay nor lose the read record or a
// result. It is written only when the environment has ZTRONLP_PANEL_PRESOLVE=1: run-panel.py
// sets it for the first strategy of each instance, since one record per instance is enough.
// The counts are those of the default mode (`.full`, the LP engines' presolve): a search
// presolves in its own mode (`BranchAndBound` uses `.boundsOnly`, which removes nothing).
// The overload with `stop:` is public: it is stopped at the strategies' time limit.
if ProcessInfo.processInfo.environment["ZTRONLP_PANEL_PRESOLVE"] == "1" {
    let presolveStart = now()
    if let presolved = Presolve.run(lp, stop: { now() - presolveStart > limit }) {
        emit(["instance": instance, "phase": "presolve", "presolveRowsRemoved": presolved.removedRows,
              "presolveColumnsRemoved": presolved.removedColumns, "presolveSeconds": now() - presolveStart])
    } else {
        emit(["instance": instance, "phase": "presolve", "presolveStopped": true,
              "presolveSeconds": now() - presolveStart])
    }
}
