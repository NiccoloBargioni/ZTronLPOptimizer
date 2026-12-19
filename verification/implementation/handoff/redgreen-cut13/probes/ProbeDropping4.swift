// Throwaway probe (CUT-13.3): the 30 results of the test, one by one.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    @Test func probeTheThirtyResults() async throws {
        let loopResults = try await droppingOptimumResults(count: 30)
        for (k, (solved, result)) in loopResults.enumerated() {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            let target = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
            let scale = max(1, abs(target))
            let run = try await loopRun(reduced.lp, from: .basis(reduced.basis))
            let control = try await loopRun(result.lp, from: .basis(result.basis))
            let cold = try await Simplex(.dual, presolve: false).solve(reduced.lp)
            let full = try await Simplex(.dual, presolve: false).solve(result.lp)
            func mini(_ v: Double?, _ lp: CompiledLP) -> Double { v.map { lp.sense == .maximize ? -$0 : $0 } ?? .nan }
            // Slack of each dropped cut at the loop's point.
            var worstSlack = Double.infinity
            let m = solved.lp.m
            let binding = Set(CutLoop.bindingCuts(of: result, originalRows: m))
            for i in m..<result.lp.m where !binding.contains(i) {
                let cut = result.cuts[i - m]
                let activity = zip(cut.columns, cut.coefficients).reduce(0.0) { $0 + $1.1 * result.x[Int($1.0)] }
                worstSlack = min(worstSlack, activity - cut.lower)
            }
            let dx = zip(run.x, result.x).map { abs($0 - $1) }.max() ?? 0
            let dc = zip(control.x, result.x).map { abs($0 - $1) }.max() ?? 0
            print(
                "PROBE4 \(k): cuts \(result.cuts.count)->\(reduced.cuts.count) target \(target) run \(run.status) piv \(run.iterations) d \((run.objective - target) / scale) dx \(dx) | control piv \(control.iterations) d \((control.objective - target) / scale) dx \(dc) | cold d \((mini(cold.objectiveValue, reduced.lp) - target) / scale) full d \((mini(full.objectiveValue, result.lp) - target) / scale) | least slack of a dropped cut \(worstSlack) bound \(result.bound)")
        }
    }
}
