// Findings beside the repair of the healthy programs that ended without an answer in the default solve
// (specification v0.2 §13.17 item 117, part (e)): what is left of that count, and what was met on the way. Not
// repaired: bare failing tests, red on purpose. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPSimplex
import ZTronLPCore

@Suite struct LostAnswersFindingTests {
    /// Healthy programs over 8 decades that the engine calls unbounded, with presolve and without: "an unbounded
    /// ray could not be verified". 4 of the 19 lost programs of the count end so: these two, 24597 (primal) and
    /// 20172 (dual). In all four the scaled run stands at the planted optimum when it makes the claim, after some
    /// 20 iterations: the same objective to 14 digits and no bound missed. A reduced cost has the wrong sign, by
    /// 1.2e-3 and 4.8e-7 on these two: the rounding of costs of 1e14 and 1e12. The column that it lets in is
    /// stopped by nothing, the ray does not pass the check, and the solve ends in that failure with the optimum in
    /// its hands. There is no answer whose miss a further run could mend, so none is asked for
    /// (`Simplex.provedAnswer`). HiGHS 1.16.1 has the planted optimum of these two. The other method, from the
    /// start and at the same tolerances, ends at it on the presolved problem in 18 and 19 iterations, and its
    /// duals prove it.
    @Test(arguments: [(21045, Simplex.Method.primal), (24997, .primal)])
    func aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off")
    }

    /// Healthy programs called infeasible, a wrong answer: 5748 by the primal method with everything else at its
    /// default, 24773 by the dual one without presolve. The scaled run ends at the planted optimum, which misses
    /// the problem before scaling by more than 10 tolerances; the run without scaling after it (§4.2) loses the
    /// way and ends in "infeasible" with a certificate that passes the check, and the table of §4.2 takes such a
    /// claim over the answer. 2 of the 23,280 solves of 5,820 healthy programs (both methods, with presolve and
    /// without) end so.
    @Test(arguments: [(5748, Simplex.Method.primal, true), (24773, .dual, false)])
    func aHealthyProgramIsNotCalledInfeasible(s: Int, method: Simplex.Method, presolve: Bool) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method, presolve: presolve).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off")
    }

    /// An "optimal" that is off by 3.7e-6: the scaled answer was right to 1e-12, the run without scaling after it
    /// ends at another point that holds by the measure, and nothing asks whether its duals prove it.
    @Test func anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows() async throws {
        let planted = ReviewDEF01Group.healthy(110_648)
        let answer = try await Simplex(.primal).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off")
    }

    /// A program of some 20 rows takes 50,000 iterations: the run without scaling goes in a circle to its limit
    /// before the further runs are asked, which prove the answer in a few. 215 of the 23,280 solves took more than
    /// 5,000 iterations, and nine tenths of the time of all of them.
    @Test func theRunWithoutScalingDoesNotGoInACircleToItsLimit() async throws {
        let planted = ReviewDEF01Group.healthy(21520)
        let answer = try await Simplex(.primal).solve(planted.lp)
        #expect(answer.iterations <= 5_000, "\(answer.status) after \(answer.iterations) iterations")
    }

    /// An "optimal" that no point of the problem is worth: problem 58 of the mixed family of rows whose terms cancel
    /// (`CancellingRows`) ends at -63.934 by the default, at a point that misses a row by 89,545 times what the
    /// checker allows, and says so in a warning. The optimum is 90.69614 (the primal method, proved by its duals
    /// since a lost answer is asked for again; HiGHS 1.16.1 has 90.69617). One of the 64 answers of the family that
    /// `theModelsWhoseTermsCancelKeepTheirOptima` counts as beyond the limit; 58 of the other family is replaced
    /// (`anOptimumThatNoPointIsWorthIsReplaced`), this one is not.
    @Test func anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo() async throws {
        let lp = CancellingRows.lp(58, mixed: true)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        let off = ReviewDEF01Group.relative(answer.objectiveValue, 90.69614299637125)
        #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off, \(answer.warnings)")
    }
}
