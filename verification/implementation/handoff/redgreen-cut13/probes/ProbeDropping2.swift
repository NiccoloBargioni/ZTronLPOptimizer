// Throwaway probe 2 (CUT-13.3): the causes.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    @Test func probeDroppingCauses() async throws {
        var solved = try await solvedRelaxations(300, seed: 0x13_03)
        for k in 0..<300 {
            solved.append(
                try await roundsRoot(
                    InstanceGenerator.randomMILP(rows: 4 + k % 3, columns: 10 + k % 4, seed: 0x13_03 &+ 1000 &+ UInt64(k))))
        }
        let simplex = Simplex(.dual, presolve: false)
        var (results, wholeFullNonzero, wholeReducedNonzero, nodeNonzero, runNonzero) = (0, 0, 0, 0, 0)
        var (fullVsPoint, reducedVsPoint, reducedVsFull, warmVsPoint, reducedBelowFull, reducedAboveFull) = (0, 0, 0, 0, 0, 0)
        var (tightDropped, tightResults, violatedDropped) = (0, 0, 0)
        var (offWithTight, offWithoutTight, pivotWithTight, pivotWithoutTight) = (0, 0, 0, 0)
        var worstReducedVsPoint = 0.0
        func rel(_ a: Double, _ b: Double) -> Double { abs(a - b) / max(1, abs(b)) }
        for (k, one) in solved.enumerated() {
            let result = try await roundsRun(one)
            guard result.summary.rounds > 0, !result.infeasible else { continue }
            results += 1
            let (m, n) = (one.lp.m, one.lp.n)
            let reduced = CutLoop.droppingSlackCuts(result, original: one.lp)
            // min form everywhere
            let point = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
            let coldFull = try await simplex.solve(result.lp)
            let coldReduced = try await simplex.solve(reduced.lp)
            let sign: Double = one.lp.sense == .maximize ? -1 : 1
            let f = sign * (coldFull.objectiveValue ?? .nan)
            let r = sign * (coldReduced.objectiveValue ?? .nan)
            // slack of the dropped cuts at the point
            let activity = result.lp.rowActivity(result.x)
            var minSlack = Double.infinity
            for i in m..<result.lp.m where result.basis.status[n + i] == .basic {
                let scale = max(1, abs(result.lp.rl[i]))
                let slack = (activity[i] - result.lp.rl[i]) / scale
                minSlack = min(minSlack, slack)
                if slack <= 1e-7 { tightDropped += 1 }
                if slack < 0 { violatedDropped += 1 }
            }
            let hasTight = minSlack <= 1e-7
            if hasTight { tightResults += 1 }
            if rel(f, point) > 1e-9 { fullVsPoint += 1 }
            if rel(r, point) > 1e-9 { reducedVsPoint += 1; worstReducedVsPoint = max(worstReducedVsPoint, rel(r, point)) }
            if rel(r, f) > 1e-9 {
                reducedVsFull += 1
                if r < f { reducedBelowFull += 1 } else { reducedAboveFull += 1 }
                if hasTight { offWithTight += 1 } else { offWithoutTight += 1 }
                print("PROBE2 model \(k): point \(point) full \(f) reduced \(r); min slack of a dropped cut \(minSlack); cuts \(result.cuts.count)->\(reduced.cuts.count)")
            }
            var context = SolveContext()
            context.warmStart = .basis(result.basis)
            let wholeFull = try await simplex.solve(result.lp, context: context)
            if wholeFull.iterations > 0 { wholeFullNonzero += 1 }
            context.warmStart = .basis(reduced.basis)
            let wholeReduced = try await simplex.solve(reduced.lp, context: context)
            if wholeReduced.iterations > 0 { wholeReducedNonzero += 1 }
            let run = try await loopRun(reduced.lp, from: .basis(reduced.basis))
            if run.iterations > 0 {
                runNonzero += 1
                if hasTight { pivotWithTight += 1 } else { pivotWithoutTight += 1 }
                print("PROBE2 model \(k): engine warm \(run.iterations) pivots, objective \(run.objective) against point \(point); min slack \(minSlack)")
            }
            if rel(run.objective, point) > 1e-9 { warmVsPoint += 1 }
            let node = try await loopRun(reduced.lp, from: .incremental(parent: reduced.basis, changes: []))
            if node.iterations > 0 { nodeNonzero += 1 }
        }
        print("PROBE2 results \(results)")
        print("PROBE2 whole solve from the basis with pivots: full LP \(wholeFullNonzero), reduced LP \(wholeReducedNonzero)")
        print("PROBE2 engine run with pivots: .basis \(runNonzero), node start \(nodeNonzero)")
        print("PROBE2 off by >1e-9: cold full vs point \(fullVsPoint); cold reduced vs point \(reducedVsPoint) (worst \(worstReducedVsPoint)); cold reduced vs cold full \(reducedVsFull) (below \(reducedBelowFull), above \(reducedAboveFull)); warm run vs point \(warmVsPoint)")
        print("PROBE2 dropped cuts within 1e-7 of their bound: \(tightDropped) in \(tightResults) results; violated: \(violatedDropped)")
        print("PROBE2 off with/without such a cut: \(offWithTight)/\(offWithoutTight); pivots with/without: \(pivotWithTight)/\(pivotWithoutTight)")
    }
}
