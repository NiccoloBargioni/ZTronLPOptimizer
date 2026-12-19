// Throwaway probe 3 (CUT-13): the loop's bound against the reduced LP.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    @Test func probeDroppingBound() async throws {
        var solved = try await solvedRelaxations(300, seed: 0x13_03)
        for k in 0..<300 {
            solved.append(
                try await roundsRoot(
                    InstanceGenerator.randomMILP(rows: 4 + k % 3, columns: 10 + k % 4, seed: 0x13_03 &+ 1000 &+ UInt64(k))))
        }
        let simplex = Simplex(.dual, presolve: false)
        var (results, above, aboveFull, abovePoint) = (0, 0, 0, 0)
        var (worst, worstFull) = (0.0, 0.0)
        var (dropAll, keepAll) = (0, 0)
        for (k, one) in solved.enumerated() {
            let result = try await roundsRun(one)
            guard result.summary.rounds > 0, !result.infeasible else { continue }
            results += 1
            let reduced = CutLoop.droppingSlackCuts(result, original: one.lp)
            if reduced.cuts.isEmpty { dropAll += 1 }
            if reduced.cuts.count == result.cuts.count { keepAll += 1 }
            let sign: Double = one.lp.sense == .maximize ? -1 : 1
            let r = sign * ((try await simplex.solve(reduced.lp)).objectiveValue ?? .nan)
            let f = sign * ((try await simplex.solve(result.lp)).objectiveValue ?? .nan)
            let point = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
            let excess = (result.bound - r) / max(1, abs(r))
            if excess > 1e-9 { above += 1; print("PROBE3 model \(k): bound \(result.bound) reduced \(r) full \(f) point \(point) rounds \(result.summary.rounds)") }
            worst = max(worst, excess)
            let excessFull = (result.bound - f) / max(1, abs(f))
            if excessFull > 1e-9 { aboveFull += 1 }
            worstFull = max(worstFull, excessFull)
            if (result.bound - point) / max(1, abs(point)) > 1e-9 { abovePoint += 1 }
        }
        print("PROBE3 results \(results); every cut dropped \(dropAll); none dropped \(keepAll)")
        print("PROBE3 bound above the reduced LP's cold optimum by >1e-9: \(above), worst \(worst); above the full LP's: \(aboveFull), worst \(worstFull); above the point's objective: \(abovePoint)")
        // The 24 models of the step's tests.
        var (rounds, dropped, kept, applied) = (0, 0, 0, 0)
        for (solved, result) in try await droppingLoopResults(seed: 0x13_02) {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            rounds += 1
            dropped += result.cuts.count - reduced.cuts.count
            kept += reduced.cuts.count
            applied += result.cuts.count
        }
        print("PROBE3 the tests' 24 models: \(rounds) with rounds, \(applied) applied, \(dropped) dropped, \(kept) kept")
    }
}
