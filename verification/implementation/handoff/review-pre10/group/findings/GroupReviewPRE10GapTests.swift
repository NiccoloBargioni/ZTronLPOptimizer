// Closing review of group PRE-10: gaps in the tests of the fix cycle. Each test passes on the
// code as the group leaves it and fails on the mutant named for it (`mutants/`).
// Compiles inside `pkg/Tests/ZTronLPSimplexTests`.

import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct GroupReviewPRE10GapTests {
    typealias Names = SlackColumnsBasisEngineTests

    /// Mutant `simplex-solved-unbounded-basis-without-point.diff`: on the path where presolve
    /// settles the model and answers "unbounded", the basis is expanded without the point.
    /// `min x − y`, `3 ≤ x + s ≤ 8`, x in [0, 10], s in [1, 4], y ≥ 0 in no row: the answer is
    /// unbounded along y from (0, 4, 0), and s is nonbasic at its upper bound, where it is.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBasisOfAnUnboundedAnswerThatPresolveSettledNamesItsPoint(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 0, -1], rows: [[1, 1, 0]], rl: [3], ru: [8], xl: [0, 1, 0], xu: [10, 4, inf])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded)
        let x = try #require(answer.primal)
        #expect(lp.maxViolation(at: x).rows == 0 && lp.maxViolation(at: x).bounds == 0, "point \(x)")
        #expect(answer.basis.status.filter { $0 == .basic }.count == lp.m, "\(answer.basis.status)")
        for j in 0..<lp.n {
            #expect(Names.names(answer.basis.status[j], x[j], lp.xl[j], lp.xu[j]), "column \(j) is \(answer.basis.status[j]) at \(x[j])")
        }
    }

    /// Mutant `simplex-reduced-primal-only-basis-without-point.diff`: an outcome of the
    /// engine with a point and no duals (an "unbounded" of the reduced problem) has its basis
    /// expanded without the point. The same row and slack beside `0 ≤ y − z ≤ 1`, y, z ≥ 0,
    /// costs −1: unbounded along (y, z) = (1, 1).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBasisOfAnUnboundedAnswerOfTheEngineNamesItsPoint(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [1, 0, -1, -1], rows: [[1, 1, 0, 0], [0, 0, 1, -1]], rl: [3, 0], ru: [8, 1], xl: [0, 1, 0, 0],
            xu: [10, 4, inf, inf])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded)
        let x = try #require(answer.primal)
        let ray = try #require(answer.primalRay)
        #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
        #expect(answer.basis.status.filter { $0 == .basic }.count == lp.m, "\(answer.basis.status)")
        for j in 0..<lp.n {
            #expect(Names.names(answer.basis.status[j], x[j], lp.xl[j], lp.xu[j]), "column \(j) is \(answer.basis.status[j]) at \(x[j])")
        }
    }
}
