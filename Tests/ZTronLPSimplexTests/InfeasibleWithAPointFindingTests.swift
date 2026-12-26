// A finding met during the second pass on the checker's limit, with the cause of
// `thePrimalSimplexFindsTheOptimumOfModel399`: a bare failing test, red on purpose.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct InfeasibleWithAPointFindingTests {
    /// Critical by the letter (a wrong "infeasible" of the default LP solve), older than the repair and
    /// not touched by it. `CompiledLP.farkasCheck` skips the multiplier of a column that leans on a bound
    /// the column does not have where it is within `farkasNegligible` of the column's largest entry,
    /// however large it is beside its own terms. Here it is 5e-11 of them and more, hundreds of
    /// thousands of times their rounding, and it is the whole proof: the rays of these models (660, 1205
    /// and 1368 of the nearly parallel rows) say that x₁ ≥ 16,000, x₀ ≥ 28,285 and x₀ ≥ 3,888, and not
    /// that there is no point. Each has one, by exact arithmetic, and rounded to doubles it misses
    /// nothing by more than 4e-7 of what the checker of specification v0.2 §13.4 allows.
    ///
    /// The default solve does so on 29 of the 1,500 models of that family. HiGHS 1.16.1 says
    /// "Infeasible" on 28 of them with presolve and "Unbounded" on the other, 474; without presolve it
    /// has an optimum on 660.
    @Test(arguments: [
        (c: [0, 0], rows: [[1, 0.100000000005], [2, 0.2], [-7, -0.7000000000000001], [-7, -0.7000000000000001], [1, -1]],
         rl: [9e-08, 0, -7e-06, -6.999999999999998e-08, -.infinity], ru: [2.00000009, .infinity, .infinity, 6.3e-07, 3],
         xl: [-10000, 0], xu: [10000, .infinity], point: [-1799.9998510673447, 17999.998510673446]),
        (c: [1, 0, 0.5],
         rows: [
             [-0.35, -1.5, -0.35], [2.0999999999999996, 9, 2.0999999999999996], [0.7, 3, 0.7], [0.700000000035, 3, 0.7],
         ],
         rl: [2.5e-08, -.infinity, -9e-08, 1e-06], ru: [2.5e-08, 1.5e-07, 9.999999999999997e-09, .infinity],
         xl: [-.infinity, -1, -.infinity], xu: [.infinity, 1, .infinity],
         point: [29999.997517789074, 1, -30004.283232146216]),
        (c: [0, 0.5, 0.5], rows: [[-1.99999999982, 0.7, 0.7], [-0.002, 0.0007, 0.0007], [-4, 1.4, 1.4]],
         rl: [-5.0000003, -.infinity, -.infinity], ru: [.infinity, -0.00500000005, -10.000002],
         xl: [0, -.infinity, 0], xu: [.infinity, .infinity, 10], point: [3888.8885681578195, 11103.967336165199, 0]),
    ] as [(c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], point: [Double])])
    func aModelWithAPointIsNotCalledInfeasible(
        _ model: (c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], point: [Double])
    ) async throws {
        let lp = denseLP(c: model.c, rows: model.rows, rl: model.rl, ru: model.ru, xl: model.xl, xu: model.xu)
        try #require(WithinTheCheckTests.miss(model.point, lp) <= 1e-6)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status != .infeasible)
    }
}
