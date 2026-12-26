// Review of group PRE-22 (rules P2, P3, P4 as bound changes in the root presolve of branch
// and bound, M2 of specification v0.2 §7.3): findings that need the search. Each test is a
// bare failing test: it states what should hold, and fails on the code as it is.
// Target: ZTronLPBranchAndBoundTests.

import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReviewPRE22Models {
    static let inf = Double.infinity
    typealias Rules = Presolve.Options.Rules
    static let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]

    /// Finding 2 of the report. `min −x1 + x2 + x3` s.t.
    ///   R0: `big·x0 + x1 ≤ big + 1`
    ///   R1: `1000·x0 ≥ 1000·(1 + eps)` (a row of one column: asks x0 ≥ 1 + eps)
    ///   R2: `x2 + x3 ≥ 1.5`
    /// x0, x1 in [0, 1], x2 an integer in [0, 3], x3 ≥ 0. R0 cannot bind over the box
    /// (big + 1 at x0 = x1 = 1): P2 frees it in pass 1, before the singleton rows. Then R1
    /// asks x0 for 1 + eps, above its bound 1 by eps ≤ the tolerance: the column takes the
    /// row's value, x0 = 1 + eps, outside the box P2 judged. P4 then fixes x1 at 1 (cost −1,
    /// no up-lock on the freed R0). R0 is missed by big·eps.
    static func freedThenLoosened(big: Double = 1e6, eps: Double = 5e-8) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 4, [(0, 0, big), (0, 1, 1), (1, 0, 1000), (2, 2, 1), (2, 3, 1)]),
            c: [0, -1, 1, 1], xl: [0, 0, 0, 0], xu: [1, 1, 3, inf],
            rl: [-inf, 1000 * (1 + eps), 1.5], ru: [big + 1, inf, inf], integerColumns: [2])
    }

    /// Finding 1 of the report. `min −x + y + (2e10 − 1e5)` s.t. `5e-8·x + y ≤ 101000 + 9e-8`, x an integer in
    /// [2e10, 2e10 + 1], y in [1e5, 1e5 + 5e-4]. The least activity is 101000, 9.0e-8 below the
    /// row bound: within σ (1e-12 × 101000 = 1.01e-7) and ρ (1e-10 × min(5e-8·2e10, 1e5) =
    /// 1e-7), so `forcingSide` calls the row forcing and P3 fixes x at 2e10. But that slack is
    /// a range of 1.8 of x: x = 2e10 + 1 satisfies the row exactly (activity 4.0e-8 below the
    /// bound, `scripts/p3_integer_room.py`), objective −1. M1 leaves both columns alone (x's
    /// implied bound 2e10 + 1.8 rounds to its own; y's improvement, 5e-4, is below M1's
    /// threshold), so P2 does not free the row first and P3 fires in the default run. HiGHS
    /// 1.16.1, with and without its presolve: optimal, −1 at x = 2e10 + 1
    /// (`review/highs/p3-integer-room-default.lp`, `runs.txt`).
    static func forcingWithinRoundingOfAnIntegerColumn() -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 5e-8), (0, 1, 1)]),
            c: [-1, 1], c0: 2e10 - 1e5, xl: [2e10, 1e5], xu: [2e10 + 1, 1e5 + 5e-4],
            rl: [-inf], ru: [101000 + 9e-8], integerColumns: [0])
    }

    /// Finding 3 of the report. `big·x0 + x1 ≤ big + 1` with x0, x1 in [0, 1]: no data off by a hair, the row
    /// cannot bind over the box. The default root presolve frees it (and P4 then fixes x0 and
    /// x1 at 1: costs −1, no up-lock on the freed row).
    static func plainRedundantRow(big: Double = 1e6) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 4, [(0, 0, big), (0, 1, 1), (1, 2, 1), (1, 3, 1)]),
            c: [-1, -1, 1, 1], xl: [0, 0, 0, 0], xu: [1, 1, 3, inf],
            rl: [-inf, 1.5], ru: [big + 1, inf], integerColumns: [2])
    }
}

@Suite("PRE-22 review: findings that need the search")
struct ReviewPRE22SearchFindingTests {
    typealias Rules = Presolve.Options.Rules

    /// Finding 2 of the report, high. The default search's point must satisfy the model as given within
    /// the feasibility tolerance, as the search without the three members does. On
    /// `freedThenLoosened` it misses the freed row R0 by 1e6·5e-8 = 0.05 and reports
    /// "optimal", objective 0.5; without M2 the answer is 0.55 with the row held.
    @Test func aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox() async throws {
        let lp = ReviewPRE22Models.freedThenLoosened()
        let tolerance = Tolerances.default.primalFeasibility
        let byDefault = try await BranchAndBound(deterministic: true).solve(lp)
        let without = try await BranchAndBound(
            deterministic: true, presolveRules: Rules.all.subtracting(ReviewPRE22Models.m2)).solve(lp)
        let pre = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly)
        print(
            "REVIEW-PRE22 F1 default: \(byDefault.status) \(String(describing: byDefault.objectiveValue))",
            "x \(String(describing: byDefault.primal)) violation \(String(describing: byDefault.violation));",
            "without M2: \(without.status) \(String(describing: without.objectiveValue))",
            "x \(String(describing: without.primal)) violation \(String(describing: without.violation));",
            "presolve xl \(pre.reduced.xl) xu \(pre.reduced.xu) rl \(pre.reduced.rl) ru \(pre.reduced.ru)",
            "P2 \(pre.statistics.fired(.redundantRows)) P3 \(pre.statistics.fired(.forcingRows)) P4 \(pre.statistics.fired(.dominatedColumns))",
            "singleton \(pre.statistics.fired(.singletonRows)) M1 \(pre.statistics.fired(.boundTightening))")
        #expect(byDefault.status == without.status)
        if let v = byDefault.violation {
            #expect(v.rows <= tolerance && v.bounds <= tolerance, "default: \(v)")
        }
        if let a = byDefault.objectiveValue, let b = without.objectiveValue {
            #expect(abs(a - b) <= 1e-6, "default \(a), without M2 \(b)")
        }
    }

    /// Finding 1 of the report, critical. P3 must not cut off an integer point that satisfies the model
    /// exactly: the default search must find the objective −1 or better on
    /// `forcingWithinRoundingOfAnIntegerColumn` (the search without the three members does).
    @Test func p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits() async throws {
        let lp = ReviewPRE22Models.forcingWithinRoundingOfAnIntegerColumn()
        let pre = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly)
        let byDefault = try await BranchAndBound(deterministic: true).solve(lp)
        let without = try await BranchAndBound(
            deterministic: true, presolveRules: Rules.all.subtracting(ReviewPRE22Models.m2)).solve(lp)
        print(
            "REVIEW-PRE22 F3 presolve xl \(pre.reduced.xl) xu \(pre.reduced.xu) ru \(pre.reduced.ru)",
            "P3 \(pre.statistics.fired(.forcingRows)) M1 \(pre.statistics.fired(.boundTightening)) P2 \(pre.statistics.fired(.redundantRows)) P4 \(pre.statistics.fired(.dominatedColumns));",
            "default \(byDefault.status) \(String(describing: byDefault.objectiveValue)) x \(String(describing: byDefault.primal)) violation \(String(describing: byDefault.violation));",
            "without M2 \(without.status) \(String(describing: without.objectiveValue)) x \(String(describing: without.primal)) violation \(String(describing: without.violation))")
        #expect(pre.reduced.xu[0] >= 2e10 + 1, "the presolve cut x = 2e10 + 1 off: xu \(pre.reduced.xu[0])")
        #expect(byDefault.status == .optimal)
        if let objective = byDefault.objectiveValue {
            #expect(objective <= -1 + 1e-6, "default objective \(objective); x = 2e10 + 1 gives −1 exactly")
        }
    }

    /// Finding 3 of the report, medium. The incumbent rule is applied to the search's problem, which since
    /// PRE-22.5 has the rows P2 freed with infinite sides; the rule then admits a point that
    /// stands inside its column tolerance and misses the freed row as given by big·1e-7.
    /// Before the group the search's problem kept the row's sides and the rule refused it.
    /// What should hold: a point the search may take as an incumbent satisfies every row of the
    /// problem as given within the rule's allowance.
    @Test func theIncumbentRuleStillGuardsARowThatP2Freed() {
        let lp = ReviewPRE22Models.plainRedundantRow()
        let pre = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly)
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        // x0 at its bound plus 0.9 of the tolerance: a column value the rule admits.
        let point = [1 + 0.9 * feasibility, 1, 1, 0.5]
        let onSearch = IncumbentRule.admits(point, on: pre.reduced, feasibility: feasibility)
        let onGiven = IncumbentRule.admits(point, on: lp, feasibility: feasibility)
        let withoutM2 = Presolve.run(
            lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly,
            options: .init(rules: Rules.all.subtracting(ReviewPRE22Models.m2)))
        let before = IncumbentRule.admits(point, on: withoutM2.reduced, feasibility: feasibility)
        print(
            "REVIEW-PRE22 F2 rl \(pre.reduced.rl) ru \(pre.reduced.ru); admitted on the search's problem \(onSearch),",
            "on the problem as given \(onGiven), on the search's problem without M2 \(before);",
            "row miss \(1e6 * point[0] + point[1] - (1e6 + 1))")
        #expect(!before && !onGiven)
        #expect(onSearch == onGiven, "the rule admits on the search's problem what the problem as given refuses")
    }
}
