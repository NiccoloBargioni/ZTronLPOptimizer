// Throwaway probe (CUT-13.3): the row's literal form on the 30 results, and result 18 closely.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    @Test func probeTheWholeSolveOnTheThirty() async throws {
        let loopResults = try await droppingOptimumResults(count: 30)
        for (k, (solved, result)) in loopResults.enumerated() {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            var a = SolveContext()
            a.warmStart = .basis(reduced.basis)
            let whole = try await Simplex(.dual, presolve: false).solve(reduced.lp, context: a)
            var b = SolveContext()
            b.warmStart = .basis(result.basis)
            let wholeFull = try await Simplex(.dual, presolve: false).solve(result.lp, context: b)
            let control = try await loopRun(result.lp, from: .basis(result.basis))
            let m = solved.lp.m
            var worstY = 0.0
            for i in m..<result.lp.m where result.basis.status[result.lp.n + i] == .basic { worstY = max(worstY, abs(control.y[i])) }
            let cold = try await Simplex(.dual, presolve: false).solve(reduced.lp)
            let coldMin = cold.objectiveValue.map { reduced.lp.sense == .maximize ? -$0 : $0 } ?? .nan
            print("PROBE5 \(k): m \(m) n \(solved.lp.n) whole reduced \(whole.status) \(whole.iterations) | whole full \(wholeFull.status) \(wholeFull.iterations) | worst y of a dropped row \(worstY) | bound - cold reduced \((result.bound - coldMin) / max(1, abs(coldMin)))")
        }
        let (solved, result) = loopResults[18]
        let n = solved.lp.n, m = solved.lp.m
        print("PROBE5 18: lp m \(m) n \(n) sense \(solved.lp.sense) rounds \(result.summary.rounds)")
        let control = try await loopRun(result.lp, from: .basis(result.basis))
        let binding = Set(CutLoop.bindingCuts(of: result, originalRows: m))
        for i in m..<result.lp.m {
            let cut = result.cuts[i - m]
            let activity = zip(cut.columns, cut.coefficients).reduce(0.0) { $0 + $1.1 * result.x[Int($1.0)] }
            print("PROBE5 18: cut row \(i) \(binding.contains(i) ? "kept" : "dropped") status \(result.basis.status[n + i]) slack \(activity - cut.lower) y \(control.y[i]) family \(cut.family)")
        }
        let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
        let run = try await loopRun(reduced.lp, from: .basis(reduced.basis))
        print("PROBE5 18: x loop \(result.x)")
        print("PROBE5 18: x run  \(run.x)")
        print("PROBE5 18: c \(solved.lp.c)")
        print("PROBE5 18: control d \(control.d.prefix(n).map { $0 })")
    }
}
