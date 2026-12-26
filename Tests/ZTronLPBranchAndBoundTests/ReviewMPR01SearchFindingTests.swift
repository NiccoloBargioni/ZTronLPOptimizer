// The review of group MPR-01 (2026-12-22) left one thing unchecked because it could only
// write tests of the Core target: what the default search answers on the model of its
// finding R1. This is that test attempt. Target: ZTronLPBranchAndBoundTests.

import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReviewMPR01Models {
    static let inf = Double.infinity

    /// The model of the review's R1. `min −x1 + y + z` s.t.
    ///   R0: `1e6·x0 + x1 ≤ 1e6 + 1`
    ///   R1: `x0 + y ≥ 1 + 5e-8`
    ///   R2: `z ≥ 0.5`
    /// x0, x1 in [0, 1], y in [−1, 0], z an integer in [0, 3]. In exact arithmetic the model
    /// has no point (R1 asks x0 ≥ 1 + 5e-8 against x0 ≤ 1). Within the feasibility tolerance
    /// (1e-7) it has two kinds: (1, 1, 0, 1), which misses R1 by 5e-8, objective 0 (what
    /// HiGHS answers, with and without its presolve); and (1 + 5e-8, 0.95, 0, 1), which
    /// stands outside the bound of x0 by 5e-8, objective 0.05.
    static func crossingSettledByM1() -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 4, [(0, 0, 1e6), (0, 1, 1), (1, 0, 1), (1, 2, 1), (2, 3, 1)]),
            c: [0, -1, 1, 1], xl: [0, 0, -1, 0], xu: [1, 1, 0, 3],
            rl: [-inf, 1 + 5e-8, 0.5], ru: [1e6 + 1, inf, inf], integerColumns: [3])
    }
}

@Suite("MPR-01 review: findings that need the search")
struct ReviewMPR01SearchFindingTests {
    typealias Rules = Presolve.Options.Rules

    /// A bare failing test (the finding is older than group MPR-01: M1 has been among the
    /// default rules since PRE-21.6). The default search (root presolve in mode
    /// `.boundsOnly`, M1 among its rules) should give one answer with the search without M1,
    /// and where it says "optimal", the objective 0 within 1e-6, as HiGHS does. FAILS,
    /// measured 2026-12-22: the default search answers "optimal", 0.0499999998, at
    /// (1.00000005, 0.95, 0, 1) (outside the bound of x0 by 5e-8, rows held); the search
    /// without M1 answers "infeasible"; HiGHS answers optimal, 0. The model has no point in
    /// exact arithmetic and two kinds within the tolerance: where a crossing inside the
    /// tolerance is settled decides the answer, and M1's settlement (x0 takes the row's
    /// value) costs 0.05 through the large coefficient of R0.
    @Test func theDefaultSearchOnTheModelOfR1() async throws {
        let lp = ReviewMPR01Models.crossingSettledByM1()
        let byDefault = try await BranchAndBound(deterministic: true).solve(lp)
        let withoutM1 = try await BranchAndBound(
            deterministic: true, presolveRules: Rules.all.subtracting([.boundTightening])).solve(lp)
        let pre = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly)
        print(
            "REVIEW-MPR01 R1 search, default: \(byDefault.status) \(String(describing: byDefault.objectiveValue))",
            "x \(String(describing: byDefault.primal)) violation \(String(describing: byDefault.violation));",
            "without M1: \(withoutM1.status) \(String(describing: withoutM1.objectiveValue))",
            "x \(String(describing: withoutM1.primal)) violation \(String(describing: withoutM1.violation));",
            "presolve \(pre.outcome) xl \(pre.reduced.xl) xu \(pre.reduced.xu)",
            "M1 \(pre.statistics.fired(.boundTightening))")
        #expect(byDefault.status == withoutM1.status, "default \(byDefault.status), without M1 \(withoutM1.status)")
        if let objective = byDefault.objectiveValue {
            #expect(objective <= 1e-6, "the default search answers \(objective); within the tolerance the model's optimum is 0")
        }
        if let a = byDefault.objectiveValue, let b = withoutM1.objectiveValue {
            #expect(abs(a - b) <= 1e-6, "default \(a), without M1 \(b)")
        }
    }
}
