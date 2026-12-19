// The defect tests of the critical finding of the closing review of group PRE-12 for the
// interior point (the simplex's are `ReviewPRE12GroupSimplexFindingTests`, the reviewer's,
// and `ImpliedFreeRowMateTests`, the session's). Written by the session on 2026-12-13
// before the repair was applied, unchanged by it. The two models are repeated here: the
// two test targets share no code.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics

@Suite struct ImpliedFreeRowMateInteriorPointTests {
    /// `min x0 + 2r·x1`, `x0 + r·x1 = r`, a row `x1 ≥ 1 + eps`, x0 in [0, r], x1 in [0, 1]:
    /// the bounds of x1 cross in the pass in which rule P6 reads them.
    static func samePass(ratio r: Double, eps: Double) -> CompiledLP {
        let a = SparseCSC.fromTriplets(
            rows: 2, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: r), (row: 1, col: 1, value: 1.0)])
        return CompiledLP(a: a, c: [1, 2 * r], xl: [0, 0], xu: [r, 1], rl: [r, 1 + eps], ru: [r, .infinity])
    }

    /// The same with the bound of x1 arriving one pass later: `x1 + x2 ≥ 6 + eps`, `x2 = 5`.
    static func laterPass(ratio r: Double, eps: Double) -> CompiledLP {
        let a = SparseCSC.fromTriplets(
            rows: 3, cols: 3,
            [
                (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: r),
                (row: 1, col: 1, value: 1.0), (row: 1, col: 2, value: 1.0),
                (row: 2, col: 2, value: 1.0),
            ])
        return CompiledLP(
            a: a, c: [1, 2 * r, 0], xl: [0, 0, 0], xu: [r, 1, 10], rl: [r, 6 + eps, 5], ru: [r, .infinity, 5])
    }

    /// What should hold: an answer "optimal" under the default presolve keeps the bounds of
    /// the problem as given to 1e-6. (The status without presolve is printed, not asserted:
    /// the interior point has no proof of infeasibility of its own to compare with.)
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func anOptimalAnswerKeepsTheBoundsOfAColumnPresolveRemoved(_ crossover: InteriorPoint.Crossover) async throws {
        let models: [(String, CompiledLP)] = [
            ("same pass", Self.samePass(ratio: 1e6, eps: 1e-7)),
            ("later pass", Self.laterPass(ratio: 1e6, eps: 1e-7)),
            ("later pass, eps 1.9e-7", Self.laterPass(ratio: 1e6, eps: 1.9e-7)),
        ]
        for (name, lp) in models {
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            let plain = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp)
            if answer.status == .optimal, let x = answer.primal {
                let violation = lp.maxViolation(at: x)
                #expect(
                    violation.bounds <= 1e-6,
                    "\(name): optimal with x = \(x), \(violation); without presolve: \(plain.status)")
            }
        }
    }
}
