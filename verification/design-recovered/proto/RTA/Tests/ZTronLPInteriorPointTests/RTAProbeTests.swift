// TEMPORARY measurement probe of design agent RTA. Not part of the plan; deleted before the
// final comparison.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite(.serialized) struct RTAProbeTests {
    static func ms(_ t0: UInt64) -> String { String(format: "%.1f", Double(Deadline.now &- t0) / 1e6) }
    static func env(_ name: String, _ fallback: Int) -> Int {
        Int(ProcessInfo.processInfo.environment[name] ?? "") ?? fallback
    }

    static func stages(_ label: String, _ lp: CompiledLP) async throws {
        print("RTA [\(label)] m=\(lp.m) n=\(lp.n) nnz=\(lp.nnz)")
        var t = Deadline.now
        let original = lp.relaxed()
        print("RTA [\(label)] relaxed: \(ms(t)) ms")
        t = Deadline.now
        let pre = Presolve.run(original)
        print("RTA [\(label)] presolve: \(ms(t)) ms (removed \(pre.removedRows) rows, \(pre.removedColumns) cols)")
        t = Deadline.now
        let factors = Scaler.factors(for: pre.reduced, mode: .geometricEquilibration)
        print("RTA [\(label)] scale factors: \(ms(t)) ms")
        t = Deadline.now
        let scaled = Scaler.apply(factors, to: pre.reduced)
        print("RTA [\(label)] scale apply: \(ms(t)) ms")
        t = Deadline.now
        let form = StandardForm(scaled, primalRegularization: 1e-8)
        print("RTA [\(label)] standard form: \(ms(t)) ms rows=\(form.rows) cols=\(form.columns)")
        t = Deadline.now
        var worker = try IPMWorker(lp: scaled, config: InteriorPoint())
        print("RTA [\(label)] worker init (form+pattern+symbolic): \(ms(t)) ms useDense=\(worker.useDense) pattern=\(worker.patternRows.count)")
        if !worker.useDense {
            t = Deadline.now
            let solver = try SparseSymmetricSolver(
                n: form.rows, lowerColStart: worker.patternStart, lowerRowIndex: worker.patternRows, kind: .cholesky)
            print("RTA [\(label)] symbolic alone: \(ms(t)) ms nnz=\(solver.nnz)")
        }
        worker.threads = 8
        worker.budget = ConcurrencyBudget(threads: 8)
        t = Deadline.now
        let values = await worker.normalMatrixValues(theta: worker.theta, delta: 0)
        print("RTA [\(label)] normal matrix values: \(ms(t)) ms (\(values.count))")
        t = Deadline.now
        try await worker.factorNormalEquations()
        print("RTA [\(label)] factorNormalEquations (values+numeric): \(ms(t)) ms")
        t = Deadline.now
        let v = worker.solveNormalEquations(form.b)
        print("RTA [\(label)] solveNormalEquations: \(ms(t)) ms \(v.count)")
        var gate = WorkGate(deadline: .none)
        t = Deadline.now
        let config = InteriorPoint(crossover: .none, maxIterations: 3)
        var second = try IPMWorker(lp: scaled, config: config)
        second.threads = 8
        second.budget = ConcurrencyBudget(threads: 8)
        let outcome = try await second.run(gate: &gate)
        print("RTA [\(label)] run of 3 iterations incl. init and start: \(ms(t)) ms status=\(outcome.status) checks=\(gate.checks)")
    }

    @Test func stageTimings() async throws {
        let which = ProcessInfo.processInfo.environment["RTA_CASE"] ?? "transport"
        if which == "transport" {
            let sources = Self.env("RTA_SOURCES", 200)
            let sinks = Self.env("RTA_SINKS", 2500)
            try await Self.stages("transport \(sources)x\(sinks)", InstanceGenerator.transport(sources: sources, sinks: sinks, seed: 3))
        } else if which == "dense" {
            let rows = Self.env("RTA_ROWS", 3000)
            var options = ConstructedOptions()
            options.density = 0.08
            let lp = InstanceGenerator.constructedOptimum(rows: rows, columns: 2 * rows, seed: 32, options: options).lp
            try await Self.stages("constructed dense \(rows)", lp)
        } else {
            let rows = Self.env("RTA_ROWS", 3500)
            var options = ConstructedOptions()
            options.density = 0.0015
            let lp = InstanceGenerator.constructedOptimum(rows: rows, columns: 2 * rows, seed: 31, options: options).lp
            try await Self.stages("constructed sparse \(rows)", lp)
        }
    }

    @Test func dpotrfTiming() throws {
        for n in [500, 1000, 2000, 3000] {
            var rng = SeededGenerator(seed: UInt64(n))
            var a = DenseMatrix(rows: n, cols: n)
            for j in 0..<n {
                for i in j..<n { a.storage[j * n + i] = rng.uniform(in: -1...1) }
                a.storage[j * n + j] += Double(n)
            }
            var best = Double.infinity
            for _ in 0..<3 {
                let t = Deadline.now
                _ = try DenseCholesky(lowerTriangleOf: a)
                best = min(best, Double(Deadline.now &- t) / 1e6)
            }
            print("RTA dpotrf n=\(n): best of 3 \(String(format: "%.1f", best)) ms, \(String(format: "%.1f", Double(n) * Double(n) * Double(n) / 3 / best / 1e6)) GFlops")
        }
    }
}
