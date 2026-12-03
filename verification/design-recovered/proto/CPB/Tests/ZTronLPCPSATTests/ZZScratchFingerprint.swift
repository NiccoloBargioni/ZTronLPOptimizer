// SCRATCH (agent CPB): not part of the plan. Prints the counters of deterministic solves so two
// source states can be compared line by line. Runs only when CPB_FINGERPRINT_OUT names a file.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

@Suite struct ZZScratchFingerprint {
    private func line(_ label: String, _ a: CPSATAnalysis) -> String {
        let primal = a.primal.map { $0.map { String(Int64($0)) }.joined(separator: ",") } ?? "-"
        return "\(label) | \(a.status) obj=\(a.objectiveValue.map { String($0) } ?? "nil") bound=\(a.bound.map { String($0) } ?? "nil") "
            + "c=\(a.conflicts) d=\(a.decisions) p=\(a.propagations) r=\(a.restarts) l=\(a.learnedClauses) lp=\(a.lpSolves) x=\(primal)"
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CPB_FINGERPRINT_OUT"] != nil))
    func fingerprint() async throws {
        let path = ProcessInfo.processInfo.environment["CPB_FINGERPRINT_OUT"]!
        var out: [String] = []
        var models: [(String, CompiledLP)] = []
        for seed in 0..<150 as Range<UInt64> {
            var options = RandomIPOptions()
            options.variables = 3 + Int(seed % 4)
            options.rows = 2 + Int(seed % 5)
            options.fractional = seed % 3 == 0
            options.maximize = seed % 2 == 1
            models.append(("rip\(seed)", randomIntegerProgram(seed: seed, options: options)))
        }
        for seed in 0..<40 as Range<UInt64> {
            var options = RandomIPOptions()
            options.variables = 8 + Int(seed % 5)
            options.rows = 3 + Int(seed % 6)
            options.generalIntegers = false
            options.maximize = seed % 2 == 0
            options.fractional = seed % 4 == 3
            models.append(("bin\(seed)", randomIntegerProgram(seed: 10_000 + seed, options: options)))
        }
        for seed in 0..<30 as Range<UInt64> {
            var options = RandomIPOptions()
            options.variables = 8 + Int(seed % 4)
            options.rows = 5 + Int(seed % 5)
            options.maximize = seed % 2 == 1
            options.fractional = seed % 3 == 0
            models.append(("snd\(seed)", randomIntegerProgram(seed: 5_000 + seed, options: options)))
        }
        for seed in 0..<8 as Range<UInt64> {
            models.append(("knap24-\(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 24, seed: seed)))
        }
        for seed in 0..<6 as Range<UInt64> {
            models.append(("knap22-\(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 22, seed: 40 + seed)))
            models.append(("wide9-\(seed)", InstanceGenerator.randomMILP(rows: 4, columns: 9, seed: 80 + seed, upper: 6)))
            models.append(("wide8-\(seed)", InstanceGenerator.randomMILP(rows: 4, columns: 8, seed: 300 + seed, upper: 10)))
        }
        for holes in [4, 5, 6] { models.append(("pigeon\(holes)", pigeonhole(holes: holes))) }
        for seed in 0..<12 as Range<UInt64> {
            models.append(("sat45-\(seed)", CNFFormula.random3SAT(variables: 45, clauses: 192, seed: 700 + seed).compiled()))
            models.append(("sat50-\(seed)", CNFFormula.random3SAT(variables: 50, clauses: 213, seed: 0xC0FFEE + seed).compiled()))
        }
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 3), (0, 1, 7)])
        models.append(("bisect-cover", CompiledLP(
            a: a, c: [1, 1], xl: [0, 0], xu: [10_000_000, 10_000_000], rl: [20_000_001], ru: [.infinity], integerColumns: [0, 1])))
        models.append(("bisect-eq", CompiledLP(
            a: a, c: [1, 1], xl: [0, 0], xu: [10_000_000, 10_000_000], rl: [20_000_002], ru: [20_000_002], integerColumns: [0, 1])))
        let e = SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 1), (0, 1, 1), (0, 2, 1), (1, 0, 1), (1, 1, -1)])
        models.append(("eqrange", CompiledLP(
            a: e, c: [3, -2, 1], xl: [-2, -2, 0], xu: [6, 6, 4], rl: [7, 1], ru: [7, 3], integerColumns: [0, 1, 2])))
        let r = SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 0.5), (0, 1, 1.5), (1, 0, 0.125), (1, 1, -0.5)])
        models.append(("rational", CompiledLP(
            a: r, c: [0.5, 0.25], xl: [0, 0], xu: [10, 10], rl: [4.2, -.infinity], ru: [.infinity, 0.3], integerColumns: [0, 1])))
        for family in ["uf50-218", "uuf50-218"] {
            for url in Corpora.satlib(family).prefix(15) {
                models.append(("\(family)/\(url.lastPathComponent)", try DIMACS.read(contentsOf: url).compiled()))
            }
        }
        for (label, lp) in models {
            for lpPropagator in [true, false] {
                let analysis = try await CPSAT(lpPropagator: lpPropagator, deterministic: true).solve(lp)
                out.append(line("\(label) lp=\(lpPropagator)", analysis))
            }
        }
        try out.joined(separator: "\n").appending("\n").write(toFile: path, atomically: true, encoding: .utf8)
        print("fingerprint: \(out.count) lines written to \(path)")
    }
}
