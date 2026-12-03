// SCRATCH (agent CPB): not part of the plan. Exploration of the findings on today's code.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

private func makeLP(
    xl: [Double], xu: [Double], rows: [([(Int, Double)], Double, Double)], cost: [Double], c0: Double = 0, maximize: Bool = false
) -> CompiledLP {
    let n = xl.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() { for (j, v) in row.0 { entries.append((i, j, v)) } }
    let flip: Double = maximize ? -1 : 1
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: cost.map { $0 == 0 ? 0 : flip * $0 },
        c0: c0 == 0 ? 0 : flip * c0, sense: maximize ? .maximize : .minimize, xl: xl, xu: xu,
        rl: rows.map { $0.1 }, ru: rows.map { $0.2 }, integerColumns: (0..<n).map { Int32($0) })
}

private func show(_ label: String, _ a: CPSATAnalysis, _ seconds: Double) {
    let primal = a.primal.map { $0.prefix(8).map { String(Int64($0)) }.joined(separator: ",") } ?? "-"
    print("REPRO \(label): \(a.status) obj=\(a.objectiveValue.map { String($0) } ?? "nil") bound=\(a.bound.map { String($0) } ?? "nil") c=\(a.conflicts) d=\(a.decisions) p=\(a.propagations) lp=\(a.lpSolves) win=\(String(describing: a.winningWorker)) x=\(primal) wall=\(String(format: "%.3f", seconds))")
}

private let inf = Double.infinity

@Suite struct ZZScratchRepro {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CPB_REPRO"] == "gap"))
    func gap() async throws {
        let configs: [(String, CPSAT)] = [
            ("det", CPSAT(deterministic: true)), ("detnolp", CPSAT(lpPropagator: false, deterministic: true)),
            ("par4", CPSAT(workers: 4)), ("default", CPSAT()),
        ]
        let m6 = makeLP(xl: [0], xu: [50], rows: [], cost: [1e-6], maximize: true)
        let n = 50
        let m5 = makeLP(
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rows: [(Array(zip(0..<n, [Double](repeating: 1, count: n))), 1, inf)], cost: (1...n).map { Double($0) * 1e-6 })
        let w = [3, 5, 7, 9, 11].map { Double($0) * 1e-6 }, v = [4, 6, 9, 11, 13].map { Double($0) * 1e-6 }
        let m6c = makeLP(xl: [0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1], rows: [(Array(zip(0..<5, w)), -inf, 20e-6)], cost: v, maximize: true)
        let d13 = makeLP(xl: [0], xu: [7], rows: [], cost: [1e-6], c0: 3.5, maximize: true)
        let four = makeLP(xl: [0], xu: [9], rows: [], cost: [1e-4], maximize: true)
        let three = makeLP(xl: [0], xu: [9], rows: [], cost: [1e-3], maximize: true)
        let big = makeLP(xl: [0], xu: [1_000_000], rows: [], cost: [1], c0: 0, maximize: true)
        let bigc = makeLP(xl: [0, 0], xu: [30, 30], rows: [([(0, 1), (1, 1)], 1, inf)], cost: [1, 2], c0: 1_000_000)
        for (name, lp) in [("M6", m6), ("M5", m5), ("M6c", m6c), ("D13", d13), ("1e-4", four), ("1e-3", three), ("big", big), ("bigc", bigc)] {
            for (cname, strategy) in configs {
                var context = SolveContext()
                context.timeLimit = 20
                let t = Date()
                let a = try await strategy.solve(lp, context: context)
                show("\(name) \(cname)", a, Date().timeIntervalSince(t))
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CPB_REPRO"] == "storm"))
    func storm() async throws {
        let u = Double(ProcessInfo.processInfo.environment["CPB_U"] ?? "100000")!
        let strip = makeLP(xl: [0, 0], xu: [u, u], rows: [([(0, 1), (1, -1)], 1, inf), ([(0, 1), (1, -1)], -inf, 0)], cost: [1, 1])
        let crossing = makeLP(xl: [0, 0], xu: [u, u], rows: [([(0, 652), (1, -552)], -1505, -1505)], cost: [1, 0])
        let cycle = makeLP(
            xl: [0, 0, 0], xu: [u, u, u],
            rows: [([(0, 1), (1, -1)], 1, inf), ([(1, 1), (2, -1)], 0, inf), ([(2, 1), (0, -1)], 0, inf)], cost: [0, 0, 0])
        let objpair = makeLP(xl: [0, 0], xu: [u, u], rows: [([(0, 1), (1, -1)], 5, inf)], cost: [1, -1])
        let objcycle = makeLP(
            xl: [0, 0, 0], xu: [u, u, u], rows: [([(0, 1), (1, -1)], 1, inf), ([(1, 1), (2, -1)], 0, inf)], cost: [1, 0, -1])
        let which = ProcessInfo.processInfo.environment["CPB_MODELS"] ?? "strip,crossing,cycle,objpair,objcycle"
        for (name, lp) in [("strip", strip), ("crossing", crossing), ("cycle", cycle), ("objpair", objpair), ("objcycle", objcycle)] where which.contains(name) {
            for (cname, strategy) in [("det", CPSAT(deterministic: true)), ("detnolp", CPSAT(lpPropagator: false, deterministic: true))] {
                let t = Date()
                let a = try await strategy.solve(lp)
                show("\(name) U=\(Int(u)) \(cname)", a, Date().timeIntervalSince(t))
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CPB_REPRO"] == "winner"))
    func winner() async throws {
        var mismatch = 0
        var runs = 0
        for seed in 0..<80 as Range<UInt64> {
            let formula = CNFFormula.random3SAT(variables: 50, clauses: 200, seed: 9_000 + seed)
            let recorder = EventRecorder()
            var context = SolveContext()
            context.progress = recorder.callback
            let a = try await CPSAT(workers: 4).solve(formula.compiled(), context: context)
            let sources = await recorder.finish().compactMap { event -> String? in
                if case .newIncumbent(_, _, let source) = event { return source }
                return nil
            }
            guard a.status == .optimal else { continue }
            runs += 1
            if let w = a.winningWorker, sources != ["cpsat[\(w)]"] {
                mismatch += 1
                print("REPRO winner seed \(seed): winningWorker=\(w) sources=\(sources)")
            }
        }
        print("REPRO winner: satisfiable runs \(runs), mismatches \(mismatch)")
    }
}
