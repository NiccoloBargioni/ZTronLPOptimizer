// Closing review of group PRE-10 (rule P5, slack column singletons): the findings, each a
// test that fails on the code as the group leaves it and says what should hold.
// Compiles inside `pkg/Tests/ZTronLPSimplexTests`.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct GroupReviewPRE10FindingTests {
    typealias Names = SlackColumnsBasisEngineTests

    /// G1 (high). An infeasible problem comes out optimal once the rule is among the default
    /// rules, through a widened row into which a column of 1e10 is substituted afterwards.
    ///
    ///     row 0:  10100000304 ≤ −x0 + x1 + x2 − s ≤ 10100000305
    ///     row 1:  x2 = 1e10
    ///     x0 = −100, x1 = 4 (equal bounds), s in [−100000000, −99999999]
    ///
    /// The row asks 100 + 4 + 1e10 − s ≥ 10100000304: s ≤ −100000200, and s ≥ −100000000.
    /// No point: the row is missed by 200 at best. The simplex without presolve says
    /// infeasible; the presolve without P5 says infeasible (row 0 ends as a singleton row of
    /// s and the bounds of s cross by 200, judged at 1e-7·(1 + 1e8) = 10). With P5 the slack
    /// leaves first, the row ends empty with `rl = 200`, and the empty-row check judges it at
    /// feasibility·(1 + 1e10 + 104 + 1e8) = 1010: the answer is optimal with the row violated
    /// by 200 (2e-6 of the slack's own bound).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anInfeasibleProblemStaysInfeasibleWithTheSlackRuleAmongTheDefaults(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [1, -1, 1, 0], rows: [[-1, 1, 1, -1], [0, 0, 1, 0]], rl: [10_100_000_304, 1e10],
            ru: [10_100_000_305, 1e10], xl: [-100, 4, -inf, -100_000_000], xu: [-100, 4, inf, -99_999_999])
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
}
