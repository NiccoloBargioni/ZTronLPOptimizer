// Findings of the closing review of group PRE-10 (rule P5, slack column singletons; Fable 5.2
// at xhigh effort, 2026-12-12) that show through the simplex with the default presolve: one
// test each, failing as the code stands, saying what should hold. The reviewer's tests, as
// it wrote them. The suite fails on purpose. A test leaves this file when its finding is
// repaired or decided. Report: verification/implementation/handoff/review-pre10/group/report.md.
// The findings of the presolve alone are in ZTronLPCoreTests/PresolveReviewFindingTests.swift.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct SlackColumnsReviewFindingTests {
    typealias Names = SlackColumnsBasisEngineTests

    /// G1 (high), what is left of it after the empty-row check was made stricter
    /// (2026-12-12; the review's own test is green and moved to `EmptyRowCheckEngineTests`).
    /// An infeasible problem still comes out optimal with the rule among the default rules,
    /// where the widened row ends as a singleton row and not as an empty one (the family of
    /// the review, seed 448: 13 of its 6,000 problems are of this kind, 125 with those that
    /// go the same way without P5).
    ///
    ///     row 0:  −19899999797 ≤ −x0 + x1 + s ≤ −19899999796
    ///     row 1:  x1 = 1e8
    ///     x0 ≥ 1e10 (cost 1), s in [−1e10, −9999999997]
    ///
    /// The largest the row can be is −1e10 + 1e8 − 9999999997 = −19899999997: it is missed
    /// by 200 at best, and every number is an integer a double holds. The simplex without
    /// presolve says infeasible; the presolve without P5 says infeasible (row 0 ends empty
    /// and is refused, since the repair). With P5 the slack s leaves first, x1 is fixed by
    /// its row, row 0 ends as a singleton row of x0 whose bounds then cross by 200, under
    /// feasibility·(1 + 1e10) = 1000, and `normalizeBounds` makes them one value: the answer
    /// is optimal at (9999999900, 1e8, −9999999997), x0 below its bound by 100 and row 0
    /// missed by 100. That verdict was not part of the repair (specification §13.17
    /// item 27 (b)).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anInfeasibleProblemStaysInfeasibleWhereTheWidenedRowEndsAsASingletonRow(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [1, 0, 0], rows: [[-1, 1, 1], [0, 1, 0]], rl: [-19_899_999_797, 1e8], ru: [-19_899_999_796, 1e8],
            xl: [1e10, -inf, -1e10], xu: [inf, inf, -9_999_999_997])
        let plain = try await Simplex(method, presolve: false).solve(lp)
        #expect(plain.status == .infeasible, "without presolve: \(plain.status)")
        let withoutP5 = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.slackColumns)))
        var verdictWithoutP5 = false
        if case .infeasible = withoutP5.outcome { verdictWithoutP5 = true }
        #expect(verdictWithoutP5, "presolve without P5: \(withoutP5.outcome)")
        let answer = try await Simplex(method).solve(lp)
        let violation = answer.primal.map { lp.maxViolation(at: $0) }
        #expect(
            answer.status == .infeasible,
            "default presolve: \(answer.status), point \(String(describing: answer.primal)), violation \(String(describing: violation))")
    }

    /// G3 (medium; finding F2 of the step review of PRE-10.5, now on the simplex's path).
    /// The basis of an optimal answer names a bound its own point is not on. Two slacks in
    /// an equation with entries 1e-6 and −1e6: the reduced point sits on the widened bound
    /// up to the rounding of a sum of size 1e6, the first case of the basis postsolve names
    /// the supplying bound without reading the value, and the value is that rounding over
    /// 1e-6 away: column 2 is called `.atUpper` (10) at 9.999843.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBasisOfAnAnswerNamesTheValueOfASlackOfASmallEntry(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [0, 0, 0, 0], rows: [[0.5, 3, 0, 0], [-1, 0, 1e-6, -1e6]], rl: [20, -1000001.999995],
            ru: [inf, -1000001.999995], xl: [0, -inf, 0, 0], xu: [inf, inf, 10, inf])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal)
        let x = try #require(answer.primal)
        for j in 0..<lp.n {
            #expect(
                Names.names(answer.basis.status[j], x[j], lp.xl[j], lp.xu[j]),
                "column \(j) is \(answer.basis.status[j]) at \(x[j]) in [\(lp.xl[j]), \(lp.xu[j])]")
        }
    }

    /// G4 (medium). The basis of an optimal answer does not factor where the basis of the
    /// same solve without presolve does. Row 0 has two slacks with entries −1e-6 and 1e-6;
    /// the postsolve makes the one of entry 1e-6 basic at 2999998 beside a basic column of
    /// entry −1e6 in row 1, and `DenseLUBasis.refactor` calls the basis singular. Without
    /// presolve x1 is basic in row 0 and the slack stays at −2.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBasisOfAnAnswerFactorsWhereTheBasisOfThePlainRunDoes(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, 0, 0, 0, 0, 0], rows: [[0.5, 1, -1e-6, 1e-6, 0, 0], [1, 2, 0, 0, -1e6, 1e6]],
            rl: [-1.000002, -1999980], ru: [1.999998, -1999980], xl: [2, -5, 0, -2, 1, -1e7],
            xu: [2, 5, inf, inf, inf, 1e7])
        let plain = try await Simplex(method, presolve: false).solve(lp)
        var plainFactors = DenseLUBasis()
        #expect(throws: Never.self) { try plainFactors.refactor(basic: plain.basis.basic, lp: lp) }
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal)
        var factors = DenseLUBasis()
        #expect(throws: Never.self, "basis \(answer.basis.status), point \(String(describing: answer.primal))") {
            try factors.refactor(basic: answer.basis.basic, lp: lp)
        }
    }

    /// G6 (medium), through the engine; the same finding at the presolve is in
    /// `GroupReviewPRE10CoreFindingTests`. `min −x − y − z`, `0.1·x + 0.2·y − 0.3·z + a·s = 0`,
    /// `x = y`, `y = z`, x, y, z ≥ 0, s in [0, 1], a = 1e-10. In doubles the model falls
    /// along (1, 1, 1) with the slack at rest: the simplex without presolve says so and its
    /// ray passes `rayCheck`. With the default presolve the engine's ray of the reduced
    /// problem gives the first row a direction of −2.8e-17, a rounding, `slackRay` cancels it
    /// with the slack, and the answer's ray moves s by 2.8e-7 towards its upper bound:
    /// `rayCheck` refuses it on the problem as given by 5.6e-7 (5.6e-5 for a = 1e-12).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRoundingOfTheRowsDirectionDoesNotMoveASlackAgainstItsBound(_ method: Simplex.Method) async throws {
        for a in [1e-10, 1e-12] {
            let lp = denseLP(
                c: [-1, -1, -1, 0], rows: [[0.1, 0.2, -0.3, a], [1, -1, 0, 0], [0, 1, -1, 0]], rl: [0, 0, 0],
                ru: [0, 0, 0], xl: [0, 0, 0, 0], xu: [inf, inf, inf, 1])
            let plain = try await Simplex(method, presolve: false).solve(lp)
            #expect(plain.status == .unbounded)
            #expect(plain.primalRay.map { lp.rayCheck($0) == nil } == true, "without presolve: \(String(describing: plain.primalRay))")
            let answer = try await Simplex(method).solve(lp)
            guard answer.status == .unbounded else { continue }
            let ray = try #require(answer.primalRay)
            #expect(lp.rayCheck(ray) == nil, "entry \(a): ray \(ray), excess \(String(describing: lp.rayCheck(ray)))")
        }
    }

    /// G5 (low). Where the engine withdrew its own "unbounded" and presolve recorded an
    /// improving column, the answer's warning says the model is unbounded "along a column
    /// that is in no row". With rule P5 the column can be in a row of the problem as given
    /// and the ray is not the column alone: here x is in the row `x − s = 0` and the ray is
    /// (1, 1, 0, 0). The second block (`min −1e-5·u + 5e-9·v`, `−1000·u + v = 0`) is a thin
    /// fall whose claim the engine withdraws; v has a cost, so it is no slack.
    ///
    /// The model as changed by the session on 2026-12-13, the expectations as filed. Since
    /// PRE-12.3 rule P6 takes u of the model as filed (its bound u ≥ 0 is implied by its
    /// row), the reduced problem is empty, the ray check refuses presolve's record and the
    /// second solve answers: the wording is not reached and the test as filed passes
    /// without G5 being repaired (it is in `SlackColumnsReviewGapTests`, unchanged). Here
    /// the equation of the second block is written as its two inequalities, so that u and
    /// v are in two rows each and no rule takes them: the same problem, and the warning
    /// is back (measured: both methods, "…along a column that is in no row…").
    ///
    /// Since step PRE-14.6 (2026-12-14) this test passes again, and G5 is still not
    /// repaired: rule P7, now among the default rules, makes one equation of the two
    /// inequalities, rule P6 takes u as on the model as filed, and the wording is not
    /// reached. No model that reaches it under the default rules has been built since;
    /// the finding itself is in `SlackColumnsReviewGapTests`, unchanged.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRowWithTheSecondBlockKept(
        _ method: Simplex.Method
    ) async throws {
        let lp = denseLP(
            c: [-1, 0, -1e-5, 5e-9], rows: [[1, -1, 0, 0], [0, 0, -1000, 1], [0, 0, -1000, 1]], rl: [0, 0, -inf],
            ru: [0, inf, 0])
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
