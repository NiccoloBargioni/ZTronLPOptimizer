// "Unbounded" of the default solve on models that have an optimum, at a point that the checker of specification
// v0.2 §13.4 accepts and with a warning that the claim is not proved: what the repair of the finding
// `aModelWithAnOptimumIsNotCalledUnbounded` leaves (`Simplex.unboundedWithinTheCheck`). Bare failing tests, red
// on purpose.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedByAToleranceRayLeftFindingTests {
    /// The models of the finding on which the default still ends "unbounded", with the call of HiGHS 1.16.1 with its
    /// defaults. Beside each, the optimum in exact arithmetic as given and over the points that the checker accepts.
    static let left: [(seed: Int, highs: String)] = [
        (914, "Infeasible"),  // none; -5.44391e+10
        (1277, "Infeasible"),  // none; -9.60264e+10
        (147, "Unbounded"),  // -2.48002e+12; -4.9598e+12
        (318, "Unbounded"),  // -1000; -2.16173e+13
        (504, "Unbounded"),  // -3.38986e+09; -1.38498e+11
        (559, "Unbounded"),  // -1.41863e+10; -1.89165e+14
        (685, "Unbounded"),  // -5.56667e+09; -5.5667e+09
        (739, "Infeasible"),  // 1.62146e+10; -1.06479e+12
        (889, "Unbounded"),  // -1.40737e+14; -1.40738e+14
        (895, "Unbounded"),  // -6.7554e+08; -1.7564e+10
        (918, "Unbounded"),  // -2.70918e+13; -2.7362e+13
        (981, "Unbounded"),  // -2.4995e+17; -2.49951e+17
        (1101, "Unbounded"),  // -6.21187e+14; -6.23674e+14
        (1169, "Unbounded"),  // -4.8e+13; -9.60624e+13
        (1263, "Unbounded"),  // -6.91753e+09; -6.91822e+13
        (1291, "Unbounded"),  // -3.60288e+15; -3.60649e+15
        (1298, "Unbounded"),  // -9.57015e+16; -9.57781e+16
        (1305, "Unbounded"),  // -8.82706e+16; -8.82709e+16
    ]

    /// Medium (the answer says that it is not proved). The direction goes to a side by at most 1.5e-16 of the size of
    /// the row's terms a step, the rounding of a decimal, which no pivot tells from 0; on 739 it is 4.5e-11 of it. No
    /// run with the costs ends in an answer that holds with no tolerance. 914 and 1277 have no point as
    /// given and an optimum over the accepted ones, and HiGHS calls both infeasible; so it does 739. On the
    /// other fifteen its call is the package's.
    @Test(arguments: left)
    func aModelWithAnOptimumIsNotCalledUnboundedWithAWarning(_ model: (seed: Int, highs: String)) async throws {
        let lp = try #require(UnboundedByAToleranceRayFindingTests.model(model.seed))
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status != .unbounded, "HiGHS: \(model.highs)")
    }
}
