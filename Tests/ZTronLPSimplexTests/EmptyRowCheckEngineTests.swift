// The empty-row check of the presolve as the simplex meets it (specification v0.2 §4.3 as
// revised 2026-12-12, §13.17 item 27; the owner: "Yes, make the empty-row check stricter").
// The rule's own tests are in ZTronLPCoreTests/PresolveTests+EmptyRowCheck.swift; the proof is
// verification/lean/EmptyRowCheck.lean.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct EmptyRowCheckEngineTests {
    /// Finding G1 (high) of the closing review of group PRE-10, the reviewer's test as it
    /// wrote it: red before the repair (`handoff/redgreen-pre10/emptyrow/before.log`), green
    /// after (`after.log`), moved here unchanged from `SlackColumnsReviewFindingTests`.
    ///
    ///     row 0:  10100000304 ≤ −x0 + x1 + x2 − s ≤ 10100000305
    ///     row 1:  x2 = 1e10
    ///     x0 = −100, x1 = 4 (equal bounds), s in [−100000000, −99999999]
    ///
    /// The row asks 100 + 4 + 1e10 − s ≥ 10100000304: s ≤ −100000200, and s ≥ −100000000.
    /// No point: the row is missed by 200 at best. The simplex without presolve says
    /// infeasible; the presolve without P5 says infeasible (row 0 ends as a singleton row of
    /// s and the bounds of s cross by 200, judged at 1e-7·(1 + 1e8) = 10). With P5 the slack
    /// leaves first and the row ends empty with `rl = 200`. Before the repair the empty-row
    /// check judged it at feasibility·(1 + 1e10 + 104 + 1e8) = 1010 and the answer was
    /// optimal with the row violated by 200; now the side may miss 0 by 4·ulp(1.01e10) =
    /// 7.6e-6 (nothing was rounded), the presolve says infeasible, and the simplex solves
    /// the problem as given for the certificate.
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

    /// A confirmation, written after the repair. `x + y ≥ 3e10 + 1` and `x + y ≥ 3e10 + 0.001`
    /// with x = 1e10 and y = 2e10 (equal bounds): the row is missed by 1 and by 0.001
    /// (0.00099945068359375 in doubles), 3e-11 and 3e-14 of its terms. The simplex without
    /// presolve says infeasible. The presolve finds the row empty; the side may miss 0 by
    /// 4·ulp(3e10) = 1.5e-5 plus the accounted rounding of the bound, and both misses are
    /// beyond it, so the answer with presolve is infeasible too. Before the repair the
    /// empty-row tolerance was 1e-7·(1 + 3e10) = 3000 and the presolve solved both models.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRowMissedByMoreThanRoundingIsInfeasibleWithAndWithoutPresolve(_ method: Simplex.Method) async throws {
        for lower in [30_000_000_001.0, 30_000_000_000.001] {
            let lp = denseLP(c: [1, 1], rows: [[1, 1]], rl: [lower], ru: [inf], xl: [1e10, 2e10], xu: [1e10, 2e10])
            var presolveRefuses = false
            if case .infeasible = Presolve.run(lp).outcome { presolveRefuses = true }
            #expect(presolveRefuses, "lower \(lower): \(Presolve.run(lp).outcome)")
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(answer.status == .infeasible, "lower \(lower), presolve \(presolve): \(answer.status)")
            }
        }
    }
}
