// Review of group PRE-18 (2026-12-14, Opus 5.5 at high effort): gaps in the interior point,
// closed by green tests. Compiles inside pkg/Tests/ZTronLPInteriorPointTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

@Suite struct ReviewPRE18InteriorPointGapTests {
    /// Gap 4: `InteriorPoint(crossover: .none)` on the plants was not run. Its call site of
    /// the rule (`.infeasibleOrUnbounded where crossover == .none`) is reached by none of
    /// them: on the first 5 kept bases of each plant the worker ends "not converging" and the
    /// answer is a numerical failure, the same as without presolve, with no second solve
    /// (measured on 20 of each: 40 of 40). Where that call site is reached, its second solve
    /// has no crossover either, so it returns "infeasible or unbounded" again without a
    /// certificate: a second solve that cannot give what it is for. Pinned here so that a
    /// change in what the worker answers on the plants is seen.
    @Test func withoutCrossoverThePlantsEndWithoutASecondSolve() async throws {
        let marker = "presolve used rules whose rays are not mapped back"
        var kept = 0
        var seed: UInt64 = 0
        while kept < 5 {
            let base = InstanceGenerator.certificateBase(seed)
            defer { seed += 1 }
            guard Presolve.run(base.lp).unboundedColumn == nil else { continue }
            kept += 1
            for lp in [InstanceGenerator.plantedInfeasible(base, seed: seed).lp,
                       InstanceGenerator.plantedUnbounded(base, seed: seed).lp] {
                let answer = try await InteriorPoint(crossover: .none).solve(lp)
                let plain = try await InteriorPoint(crossover: .none, presolve: false).solve(lp)
                guard case .numericalFailure = answer.status, case .numericalFailure = plain.status else {
                    Issue.record("seed \(seed): \(answer.status), without presolve \(plain.status)")
                    continue
                }
                #expect(!answer.warnings.contains { $0.contains(marker) }, "seed \(seed)")
            }
        }
    }
}
