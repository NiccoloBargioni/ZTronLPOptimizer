// Gaps the closing review of group PRE-10 found in the tests of the fix cycle (2026-12-12):
// a change to `Simplex.swift` that no test noticed, and the reviewer's test that passes on
// the code and fails on that change. The mutants are in
// verification/implementation/handoff/review-pre10/group/mutants/; each was run by the session.

import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct SlackColumnsReviewGapTests {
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

    // Finding G2 of the closing review of PRE-10, settled by the repair of 2026-12-13
    // (§4.1 as revised: presolve's ray is put to the ray check before an engine answers
    // "unbounded" from presolve's record). The reviewer's test, moved here unchanged from
    // SlackColumnsReviewFindingTests.swift: red before the repair, green after it
    // (handoff/redgreen-pre11/repair/rayB-before.log, apply-B.log). Since the repair these
    // three models are not answered "unbounded" at all (the claim is withdrawn, as without
    // presolve), so the test passes at its guard; a record whose ray passes is held by
    // `PresolveRayCheckEngineTests.aRecordWhoseRayPassesIsAnsweredUnboundedWithThatRay`.

    /// G2 (medium). The ray the simplex returns for presolve's improving column is not put
    /// to the check every other "unbounded" of the simplex passes (§4.1: an "unbounded"
    /// comes with a ray that passes `rayCheck` on the problem as given, or the claim is
    /// withdrawn). `min −c·x`, `−k·x + y = 0`, x, y ≥ 0 (the suite's own `thinFalls`): y is a
    /// slack, presolve settles the model, and the answer is `.unbounded` with the ray (1, k),
    /// which is exact and which `rayCheck` refuses (the objective falls by c/k for each unit
    /// of its largest entry: 1e-8). Without presolve the same solve withdraws the claim.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven(_ method: Simplex.Method) async throws {
        for (c, k) in [(1e-5, 1e3), (1e-3, 1e5), (0.05, 1e6)] {
            let lp = denseLP(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [0])
            let answer = try await Simplex(method).solve(lp)
            guard answer.status == .unbounded else { continue }
            let ray = try #require(answer.primalRay)
            #expect(lp.rayCheck(ray) == nil, "cost \(c), ratio \(k): ray \(ray), rayCheck \(String(describing: lp.rayCheck(ray)))")
        }
    }

    // MARK: G5's test as filed, which PRE-12.3 made pass without a repair (2026-12-13)

    // Moved here unchanged from the suite of open findings. G5 is still open: its failing
    // test is `…WithTheSecondBlockKept` there, the same expectations on the same problem
    // with the second block's equation written as two inequalities. On the model below
    // rule P6 now takes u (implied free), presolve records v as improving forever, the ray
    // check refuses the record and the problem is solved again without presolve: the
    // answer is "unbounded" with the ray (1, 1, 0, 0) and the warning of the refused
    // record, so no warning speaks of a column in no row. The test guards that.

    /// G5 (low). Where the engine withdrew its own "unbounded" and presolve recorded an
    /// improving column, the answer's warning says the model is unbounded "along a column
    /// that is in no row". With rule P5 the column can be in a row of the problem as given
    /// and the ray is not the column alone: here x is in the row `x − s = 0` and the ray is
    /// (1, 1, 0, 0). The second block (`min −1e-5·u + 5e-9·v`, `−1000·u + v = 0`) is a thin
    /// fall whose claim the engine withdraws; v has a cost, so it is no slack.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRow(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, 0, -1e-5, 5e-9], rows: [[1, -1, 0, 0], [0, 0, -1000, 1]], rl: [0, 0], ru: [0, 0])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status)")
        let ray = try #require(answer.primalRay)
        #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
        // x is in row 0 of the problem as given.
        #expect(lp.a.range(ofColumn: 0).count == 1)
        for warning in answer.warnings {
            #expect(!warning.contains("a column that is in no row"), "ray \(ray); warning: \(warning)")
        }
    }
}
