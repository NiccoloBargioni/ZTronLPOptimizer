// A bare failing test, open for the sweep: the default search ends `.optimal` below the optimum of the model
// where a point of its own leaves lies far beyond what the rows leave a column. Found on 2026-12-25 beside
// the repair of finding F1 of the closing review of group TRE-01 (specification v0.2 §13.17, items 75 and
// 92), and not part of it: that repair looks in the parts of a model that a search had called empty, and
// these points come from leaves that the search itself has solved.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

@Suite struct ReviewTRE01GroupLineFindingTests {
    /// The 2,184 siblings of seed 1305 with x4's lower bound at 16 times its size, and the old bound in a row
    /// that asks for it only where x0 = 0: `x4 + 10·x0 ≥ −size`. A point with x0 ≥ 1 pays 1 for each and gains
    /// less, so every optimum stays what it was, over fractions. But the bound that says where x2 may begin
    /// (`3000·x4 − x2/scale = side`) is one of a branch now and not of the root, where rule M1 sees it, and
    /// with x0 = x1 = 0 the engine has a point there with x2 1e-3 to 0.21 below its beginning.
    ///
    /// When this was written 230 answers were `.optimal` and below the optimum, by 0.004 to 0.19. Their points
    /// miss the new row by up to 7e-7: the rule for incumbents takes 217 of them, and the checker of §13.4 all
    /// 230. HiGHS 1.16.1 has the same: of those 230 models it answers 114 below the optimum with its defaults,
    /// 230 without its presolve, and none with its tolerances at 1e-9.
    @Test func noSiblingWithItsBoundInARowIsAnsweredBelowItsOptimum() async throws {
        var below: [String] = [], optimal = 0
        for model in LargeSidesRepairSearchTests.siblings {
            let optimum = try #require(model.optimum), lp = model.lp
            var least = lp.xl
            least[4] = -16 * Double(model.size)
            let variant = lp.withColumnBounds(xl: least, xu: lp.xu).appendingRows(
                [(columns: [0, 4], coefficients: [10, 1], lower: -Double(model.size), upper: .infinity)])
            let answer = try await BranchAndBound(engine: Simplex(.primal), deterministic: true)
                .solve(variant, context: LargeSidesRepairSearchTests.context())
            guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
            optimal += 1
            if value < optimum - 1e-5 * max(1, abs(optimum)) { below.append("\(model): \(value), not \(optimum)") }
        }
        print("siblings with their bound in a row: \(optimal) optimal, \(below.count) of them below the optimum")
        #expect(below.isEmpty, "\(below.count) below, the first: \(below.prefix(6).joined(separator: "\n"))")
    }
}
