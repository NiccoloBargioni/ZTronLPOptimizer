// Throwaway probe (CUT-13.3): what dropping the slack cuts does on engine output.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    struct ProbeTally {
        var results = 0, dropped = 0, kept = 0, withDrop = 0
        var coldNotOptimal = 0, optimumOff = 0, worstOptimum = 0.0
        var wholeNotOptimal = 0, wholePivots = 0, wholeNonzero = 0
        var runNotOptimal = 0, runPivots = 0, runNonzero = 0
        var fullRunPivots = 0, fullRunNonzero = 0
        var yNonzero = 0, yWorst = 0.0, yRows = 0
        var pointOff = 0
        var lines: [String] = []
    }

    func probeOne(_ name: String, original: CompiledLP, result: CutLoopResult, into t: inout ProbeTally) async throws {
        let m = original.m
        let reduced = CutLoop.droppingSlackCuts(result, original: original)
        t.results += 1
        t.dropped += result.cuts.count - reduced.cuts.count
        t.kept += reduced.cuts.count
        if reduced.cuts.count < result.cuts.count { t.withDrop += 1 }
        let simplex = Simplex(.dual, presolve: false)
        let coldFull = try await simplex.solve(result.lp)
        let coldReduced = try await simplex.solve(reduced.lp)
        guard coldFull.status == .optimal, coldReduced.status == .optimal,
            let f = coldFull.objectiveValue, let r = coldReduced.objectiveValue
        else {
            t.coldNotOptimal += 1
            t.lines.append("\(name): cold full \(coldFull.status), cold reduced \(coldReduced.status)")
            return
        }
        let off = abs(f - r) / max(1, abs(f))
        t.worstOptimum = max(t.worstOptimum, off)
        if off > 1e-9 {
            t.optimumOff += 1
            t.lines.append("\(name): optimum full \(f) reduced \(r) rel \(off)")
        }
        // The whole solve, warm.
        var context = SolveContext()
        context.warmStart = .basis(reduced.basis)
        let whole = try await simplex.solve(reduced.lp, context: context)
        if whole.status != .optimal { t.wholeNotOptimal += 1; t.lines.append("\(name): whole warm \(whole.status)") }
        t.wholePivots += whole.iterations
        if whole.iterations > 0 { t.wholeNonzero += 1; t.lines.append("\(name): whole warm \(whole.iterations) pivots (cold \(coldReduced.iterations)); m \(m) n \(original.n) cuts \(result.cuts.count)->\(reduced.cuts.count)") }
        // The engine run, warm.
        let run = try await loopRun(reduced.lp, from: .basis(reduced.basis))
        if run.status != .optimal { t.runNotOptimal += 1; t.lines.append("\(name): run warm \(run.status)") }
        t.runPivots += run.iterations
        if run.iterations > 0 { t.runNonzero += 1; t.lines.append("\(name): run warm \(run.iterations) pivots") }
        // Control: the full LP from its own basis.
        let fullRun = try await loopRun(result.lp, from: .basis(result.basis))
        t.fullRunPivots += fullRun.iterations
        if fullRun.iterations > 0 { t.fullRunNonzero += 1 }
        // Multipliers of the rows that go.
        if fullRun.status == .optimal {
            for i in m..<result.lp.m where result.basis.status[result.lp.n + i] == .basic {
                t.yRows += 1
                if fullRun.y[i] != 0 { t.yNonzero += 1; t.yWorst = max(t.yWorst, abs(fullRun.y[i])) }
            }
        }
        if run.status == .optimal, zip(run.x, result.x).contains(where: { abs($0 - $1) > 1e-9 * max(1, abs($1)) }) {
            t.pointOff += 1
        }
    }

    func probeReport(_ title: String, _ t: ProbeTally) {
        print("PROBE \(title): results \(t.results), with a drop \(t.withDrop), dropped \(t.dropped), kept \(t.kept)")
        print("PROBE \(title): cold not optimal \(t.coldNotOptimal); optimum off by >1e-9: \(t.optimumOff), worst \(t.worstOptimum)")
        print("PROBE \(title): whole warm: not optimal \(t.wholeNotOptimal), pivots \(t.wholePivots), LPs with pivots \(t.wholeNonzero)")
        print("PROBE \(title): engine warm: not optimal \(t.runNotOptimal), pivots \(t.runPivots), LPs with pivots \(t.runNonzero); point off \(t.pointOff)")
        print("PROBE \(title): control full LP from its basis: pivots \(t.fullRunPivots), LPs with pivots \(t.fullRunNonzero)")
        print("PROBE \(title): multipliers of dropped rows: \(t.yRows) rows, nonzero \(t.yNonzero), worst \(t.yWorst)")
        for line in t.lines.prefix(40) { print("PROBE   \(line)") }
    }

    @Test func probeDroppingOnLoopResults() async throws {
        var t = ProbeTally()
        var solved = try await solvedRelaxations(300, seed: 0x13_03)
        for k in 0..<300 {
            solved.append(
                try await roundsRoot(
                    InstanceGenerator.randomMILP(rows: 4 + k % 3, columns: 10 + k % 4, seed: 0x13_03 &+ 1000 &+ UInt64(k))))
        }
        for (k, one) in solved.enumerated() {
            let result = try await roundsRun(one)
            guard result.summary.rounds > 0, !result.infeasible else { continue }
            try await probeOne("model \(k)", original: one.lp, result: result, into: &t)
        }
        probeReport("loop results", t)
    }

    @Test func probeDroppingOnWideLPs() async throws {
        var t = ProbeTally()
        for seed in UInt64(1)...1500 {
            guard let (solved, cuts) = try await loopWideCase(seed: seed) else { continue }
            let outcome = try await loopResolve(solved, with: cuts)
            guard case .optimal = outcome.status else { continue }
            let result = CutLoopResult(
                lp: CutLoop.augmented(solved.lp, with: cuts, firstName: 1), x: outcome.x, basis: outcome.basis,
                bound: outcome.dualBound ?? -.infinity, cuts: cuts, summary: .empty, infeasible: false)
            try await probeOne("wide \(seed)", original: solved.lp, result: result, into: &t)
        }
        probeReport("wide LPs", t)
    }
}
