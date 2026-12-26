// Scratch probe of the review of MPR-04.3 (not a deliverable of the tree): solves.
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct ReviewMPR04Step3ProbeTests {
    static func planted(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton])
    }

    /// The columns `columns` in other units: x_j = s·x'_j.
    static func rescaled(_ lp: CompiledLP, _ factors: [Int: Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        var c = lp.c, xl = lp.xl, xu = lp.xu
        for j in 0..<lp.n {
            let s = factors[j] ?? 1
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p] * s)) }
            c[j] *= s
            xl[j] /= s
            xu[j] /= s
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: lp.n, entries), c: c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu,
            rl: lp.rl, ru: lp.ru, integerColumns: [], names: nil)
    }

    static let rules = Presolve.Options.Rules.all.subtracting([.boundTightening, .integerRows]).union(.doubletonEquations)

    struct Tally {
        var asked = 0, skipped = 0, steps = 0, small = 0, large = 0
        var worstDelta = 0.0, worstDeltaOverQ = 0.0, wrongSign = 0
        var withIterations = 0, mostIterations = 0, coldIterations = 0, notOptimal = 0
        var worstObjective = 0.0
        var transferredRuns = 0, wrongCountBack = 0, backIterations = 0, backWithIterations = 0, ownIterations = 0, reducedIterations = 0
        var smallest = Double.infinity, largest = 0.0
        var notes: [String] = []
    }

    static func ask(_ lp: CompiledLP, _ method: Simplex.Method, label: String, into t: inout Tally) async throws {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
        guard ws.runPasses(stop: { false }) == nil else { t.skipped += 1; return }
        if !ws.impliedFreePromisesHold() {
            ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
            ws.takesImpliedFree = false
            guard ws.runPasses(stop: { false }) == nil else { t.skipped += 1; return }
        }
        let pre = ws.assemble()
        guard case .reduced = pre.outcome, pre.unboundedColumn == nil else { t.skipped += 1; return }
        let strategy = Simplex(method)
        func run(_ start: WarmStart) async throws -> SimplexOutcome {
            let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
            var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
            engine.given = pre.reduced
            var gate = WorkGate(deadline: .none)
            return try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
        }
        let outcome = try await run(.none)
        guard outcome.status == .optimal else { t.skipped += 1; return }
        t.asked += 1
        let d = pre.reduced.reducedCosts(forDuals: outcome.y)
        let expanded = pre.expandBasis(outcome.basis, duals: outcome.y, primal: outcome.x)
        var transferred = false
        for step in ws.steps {
            guard case .doubleton(_, let removed, let kept, let record) = step else { continue }
            t.steps += 1
            let q = abs(record.ratio)
            t.smallest = min(t.smallest, q)
            t.largest = max(t.largest, q)
            if q <= 0.01 { t.small += 1 }
            if q >= 100 { t.large += 1 }
            if expanded.status[removed] != .basic { transferred = true }
            guard let k = pre.columnOrigin.firstIndex(of: Int32(kept)) else { continue }
            let status = outcome.basis.status[k]
            let wrong = status == .atLower ? max(0, -d[k]) : status == .atUpper ? max(0, d[k]) : 0
            let end = status == .atLower ? record.lowerFromRemoved : status == .atUpper ? record.upperFromRemoved : false
            if wrong > 0 && end {
                t.wrongSign += 1
                t.worstDelta = max(t.worstDelta, wrong)
                t.worstDeltaOverQ = max(t.worstDeltaOverQ, wrong / q)
            }
        }
        var context = SolveContext()
        context.warmStart = .basis(expanded)
        let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
        let cold = try await Simplex(method, presolve: false).solve(lp)
        t.coldIterations += cold.iterations
        if restart.status != .optimal { t.notOptimal += 1; t.notes.append("\(label) \(restart.status), cold \(cold.status)") }
        if restart.iterations > 0 { t.withIterations += 1; if t.notes.count < 10 { t.notes.append("\(label): \(restart.iterations) iterations, cold \(cold.iterations)") } }
        t.mostIterations = max(t.mostIterations, restart.iterations)
        let x = pre.expandPrimal(outcome.x)
        if let b = cold.objectiveValue { t.worstObjective = max(t.worstObjective, abs(lp.objective(at: x) - b) / max(1, abs(b))) }
        // The way back: the hint a warm start through the presolve would get.
        let back = pre.reduceBasis(expanded)
        t.reducedIterations += outcome.iterations
        t.ownIterations += try await run(.basis(outcome.basis)).iterations
        if transferred {
            t.transferredRuns += 1
            if back.basic.count != pre.reduced.m { t.wrongCountBack += 1 }
            let again = try await run(.basis(back)).iterations
            t.backIterations += again
            if again > 0 { t.backWithIterations += 1 }
        }
    }

    @Test func probe() async throws {
        for spread in [0.0, 2, 4] {
            for method in [Simplex.Method.dual, .primal] {
                var t = Tally()
                for seed in UInt64(0)..<150 {
                    let instance = Self.planted(seed)
                    var rng = SeededGenerator(seed: seed + 17)
                    var factors: [Int: Double] = [:]
                    for column in instance.plantedColumns where spread > 0 {
                        // A power of two, so the instance is the same one in other units.
                        let exponent = (rng.uniform(in: -spread...spread) * 3.32).rounded()
                        var s = 1.0
                        for _ in 0..<Int(abs(exponent)) { s *= exponent > 0 ? 2 : 0.5 }
                        factors[column.index] = s
                    }
                    try await Self.ask(Self.rescaled(instance.lp, factors), method, label: "seed \(seed)", into: &t)
                }
                print("REVIEW solve spread \(spread) \(method): \(t)")
            }
        }
    }

    /// x0 + q x1 = 1 + q with the lower end of x1 from the upper bound of x0, and a cost of
    /// x1 that is dual feasible within the engine's tolerance only.
    @Test func probeSmallRatio() async throws {
        for q in [1.0, 0.1, 0.01, 0.001] {
            for method in [Simplex.Method.dual, .primal] {
                var t = Tally()
                let lp = denseLP(
                    c: [0, -5e-8, 1], rows: [[1, q, 0], [1, q, 1]], rl: [1 + q, -.infinity], ru: [1 + q, 100], xl: [0, 0, 0], xu: [1, 3, 9])
                var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .doubletonEquations))
                _ = ws.doubletonEquations()
                let pre = ws.assemble()
                let reduced = try await Simplex(method, presolve: false).solve(pre.reduced)
                let expanded = pre.expandBasis(reduced.basis, duals: reduced.dual ?? [], primal: reduced.primal ?? [])
                var context = SolveContext()
                context.warmStart = .basis(expanded)
                let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
                t.asked += 1
                print("REVIEW small q \(q) \(method): reduced \(reduced.status) \(reduced.iterations) it, basis \(reduced.basis.status), expanded \(expanded.status), restart \(restart.status) \(restart.iterations) it")
            }
        }
    }

    /// The chain of MPR-03.6's critical finding, as a linear program.
    @Test func probeChain() async throws {
        for (ratio, shift, length) in [(10.0, -1.0, 12), (10, -1, 15), (10, -1, 20), (1000, -1, 7)] {
            let n = length + 2
            var rows: [[Double]] = []
            for t in 0..<length {
                var row = [Double](repeating: 0, count: n)
                row[t] = 1
                row[t + 1] = -ratio
                rows.append(row)
            }
            var last = [Double](repeating: 0, count: n)
            last[length] = 1
            last[length + 1] = 2
            rows.append(last)
            var c = [Double](repeating: 0, count: n)
            c[0] = 1
            c[n - 1] = -1
            let lp = denseLP(
                c: c, rows: rows, rl: [Double](repeating: shift, count: length) + [-.infinity], ru: [Double](repeating: shift, count: length) + [106.5],
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 100, count: n))
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .doubletonEquations))
            let reason = ws.runPasses(stop: { false })
            let pre = ws.assemble()
            let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            let expanded = pre.expandBasis(reduced.basis, duals: reduced.dual ?? [], primal: reduced.primal ?? [])
            var context = SolveContext()
            context.warmStart = .basis(expanded)
            let restart = try await Simplex(.dual, presolve: false).solve(lp, context: context)
            let cold = try await Simplex(.dual, presolve: false).solve(lp)
            let steps = ws.steps.filter { if case .doubleton = $0 { return true } else { return false } }.count
            print("REVIEW chain \(ratio) \(length): halt \(String(describing: reason)), steps \(steps), reduced \(pre.reduced.m)x\(pre.reduced.n) \(reduced.status) \(reduced.objectiveValue ?? .nan), restart \(restart.status) \(restart.objectiveValue ?? .nan) \(restart.iterations) it, cold \(cold.status) \(cold.objectiveValue ?? .nan) \(cold.iterations) it, basics \(expanded.basic.count) of \(lp.m)")
        }
    }
}
