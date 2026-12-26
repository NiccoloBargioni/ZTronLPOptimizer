// What the repair of `anUnboundedAnswerHasAPointThatTheCheckerAccepts` leaves wrong
// (`Simplex.unboundedWithinTheCheck`): models of nearly parallel rows, of the first 21,500, that a simplex solve calls
// unbounded and that are not, neither as given nor over the points that the checker of specification v0.2 §13.4
// accepts, and those of the first 11,500 that the interior point method does. Bare failing tests, red on purpose.

import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedNotProvedFindingTests {
    /// Medium: the status is wrong, and the answer says so far as it can: its warning ends "the answer is as it was,
    /// and is not proved", and the checker refuses its point. High by the letter, where the default solve does it.
    ///
    /// Behind each seed is what exact arithmetic on the numbers as stored says as given and over the points that
    /// the checker accepts, with the largest entry of the optimum there, and the call of HiGHS 1.16.1 with
    /// its defaults. These optima, rounded to doubles, miss the limit. The last run with the costs ends unbounded
    /// by a ray that holds within a tolerance only, but for 7038 (at a vertex that is optimal within a tolerance
    /// only), 9804 (in a certificate that does not hold) and 20726 (at its limit). On 18944 and 20661 no run ends in
    /// a certificate that proves that the checker accepts no point; the nearest are at 1.00002 and 1.589 of the limit.
    @Test(arguments: [
        (2238, .dual, true),  // no point; optimum at 2e+11; Infeasible
        (7038, .dual, true),  // no point; optimum at 2e+09; Unbounded
        (7830, .primal, true),  // no point; optimum at 8e+09; Infeasible
        (9417, .dual, true),  // optimum at 3e+09; optimum at 2e+10; Infeasible
        (9804, .dual, true),  // optimum at 2e+09; optimum at 2e+09; Infeasible
        (10431, .primal, false),  // optimum at 3e+15; optimum at 3e+15; Unbounded
        (13004, .primal, true),  // optimum at 4e+14; optimum at 4e+14; Infeasible
        (14089, .dual, true),  // no point; optimum at 8e+10; Infeasible
        (18944, .dual, true),  // no point; no point; Infeasible
        (20661, .dual, true),  // no point; no point; Infeasible
        (20726, .dual, true),  // no point; optimum at 2e+10; Infeasible
        (20888, .dual, true),  // no point; optimum at 6e+10; Infeasible
    ] as [(UInt64, Simplex.Method, Bool)])
    func anAnswerThatIsNotProvedIsNotCalledUnbounded(
        _ model: (seed: UInt64, by: Simplex.Method, presolve: Bool)
    ) async throws {
        let lp = ReviewPRE14GroupFamilies.lp(model.seed)
        let answer = try await Simplex(model.by, presolve: model.presolve).solve(lp, context: SolveContext())
        #expect(answer.status != .unbounded)
    }

    /// The same of the interior point method with its defaults, which takes the same step, of the same grade. The last run
    /// ends unbounded by a ray that holds within a tolerance only on 2238 and 9417, at its limit on 2996, and in a
    /// certificate that does not hold on 9804.
    @Test(arguments: [
        2238,  // no point; optimum at 2e+11; Infeasible
        2996,  // no point; optimum at 1e+10; Infeasible
        9417,  // optimum at 3e+09; optimum at 2e+10; Infeasible
        9804,  // optimum at 2e+09; optimum at 2e+09; Infeasible
    ] as [UInt64])
    func anAnswerOfTheInteriorPointThatIsNotProvedIsNotCalledUnbounded(_ seed: UInt64) async throws {
        let answer = try await InteriorPoint().solve(ReviewPRE14GroupFamilies.lp(seed), context: SolveContext())
        #expect(answer.status != .unbounded)
    }
}
