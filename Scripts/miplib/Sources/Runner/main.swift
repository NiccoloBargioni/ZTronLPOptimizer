// MIPLIB 2017 sweep runner: reads one MPS file once, then runs each named strategy on it with
// the same limits, printing one JSON line per strategy as soon as it ends (so a crash or a kill
// keeps what finished). Built twice, against the current tree and against HEAD 3130157.
//   Runner <file.mps> <instance> <threads> <timeLimit s> <memoryBudget MB> <strategy>...
import Foundation
import ZTronLPOptimizer

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

func emit(_ fields: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write("\n".data(using: .utf8)!)
}

func strategy(_ name: String) -> (any SolverStrategy)? {
    switch name {
    case "Simplex(.primal)": return Simplex(.primal)
    case "Simplex(.dual)": return Simplex(.dual)
    case "InteriorPoint()": return InteriorPoint()
    case "BranchAndBound()": return BranchAndBound()
    case "BranchAndBound(engine: Simplex(.dual))": return BranchAndBound(engine: Simplex(.dual))
    case "CPSAT()": return CPSAT()
    case "CPSAT(lpPropagator: false)": return CPSAT(lpPropagator: false)
    case "Automatic()": return Automatic()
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

let args = CommandLine.arguments
let path = args[1], instance = args[2]
let threads = Int(args[3])!, limit = Double(args[4])!, budgetMB = Int(args[5])!
let names = Array(args.dropFirst(6))

let readStart = now()
let lp: CompiledLP
do {
    lp = try MPSFormat.read(contentsOf: URL(fileURLWithPath: path))
} catch {
    emit(["instance": instance, "phase": "read", "error": "\(error)", "readSeconds": now() - readStart])
    exit(0)
}
emit([
    "instance": instance, "phase": "read", "readSeconds": now() - readStart, "rows": lp.m, "columns": lp.n,
    "nonzeros": lp.nnz, "integers": lp.integerColumns.count, "sense": lp.sense == .maximize ? "max" : "min",
])

var context = SolveContext()
context.timeLimit = limit
context.threads = threads
context.memoryBudgetBytes = budgetMB * 1_048_576

for name in names {
    guard let s = strategy(name) else {
        emit(["instance": instance, "strategy": name, "error": "unknown strategy"])
        continue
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
        }
        addCounters(&fields, analysis: a, seconds: a.seconds)
        fields["peakRSSBytes"] = peakRSSBytes()
        emit(fields)
    } catch {
        emit(["instance": instance, "strategy": name, "error": "\(error)", "wall": now() - start])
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
