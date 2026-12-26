// Group PRE-22 (M2 of specification v0.2 §7.3: rules P2, P3 and P4 as bound changes in the
// root presolve of branch and bound): the one answer of the default search that the step
// PRE-22.5 was seen to change, kept as a test.
//
// The model is `RowAgainstABoundModels.Neighbour.merge(5e-8)` (the model of the review of
// step PRE-16.2) with the integer column the search needs: `min x0 + x1 + x3 + x4 + x5`,
// `x0 + x1 ≥ 1`, `3·x0 + 3·x1 ≤ 20`, `x1 + 1e-4·x2 = 1`, `x1 − x3 ≥ 1 + 5e-8`,
// `x4 + x5 ≥ 1.5`, x0 and x1 in [0, 1], x2 in [0, 1e4], x3 and x5 ≥ 0, x4 an integer in
// [0, 3]. In exact arithmetic it has no point: x1 ≤ 1 and x1 ≥ 1 + 5e-8 + x3. It misses by
// 5e-8, half the feasibility tolerance.
//
// Before the step the default search answered "infeasible" (the root presolve reads the
// equation with x1 at the row's value and finds x2 below its bound by 5e-4). Since the step
// it answers "optimal" at x1 = 1 + 5e-8, with a violation of 5e-8 on the model as given:
// M1 fixes x1 at the row's value, P2 frees the rows that x1 then satisfies, P4 fixes the
// costless x2 at 0, and the equation's other side is then missed by 5e-8, inside P2's
// tolerance. Without `.redundantRows` or without `.dominatedColumns` the answer is the old
// one. HiGHS 1.16.1 answers this mixed model "optimal", 2.5, with and without its presolve
// (handoff/redgreen-pre22/highs/misses-by-5e-8.lp); the model without its integer part it
// answers both ways, "infeasible" with its presolve and "optimal" without
// (`RowAgainstABoundEngineTests`). So the new answer is the one HiGHS gives here. This test
// says what happens; whether a model that misses by less than the tolerance is to be
// answered so is among the open choices of specification §13.17.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore

@Suite struct PresolveM2AnswerTests {
    typealias Rules = Presolve.Options.Rules
    static let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]

    @Test func demonstration_theDefaultSearchAdmitsTheModelThatMissesByHalfTheTolerance() async throws {
        let mixed = RowAgainstABoundModels.Neighbour.merge(5e-8).lp(integer: true)
        let tolerance = Tolerances.default.primalFeasibility

        let byDefault = try await BranchAndBound().solve(mixed)
        let withoutM2 = try await BranchAndBound(presolveRules: Rules.all.subtracting(Self.m2)).solve(mixed)
        let withoutP2 = try await BranchAndBound(presolveRules: Rules.all.subtracting(.redundantRows)).solve(mixed)
        let withoutP4 = try await BranchAndBound(presolveRules: Rules.all.subtracting(.dominatedColumns)).solve(mixed)
        let withoutP3 = try await BranchAndBound(presolveRules: Rules.all.subtracting(.forcingRows)).solve(mixed)
        print(
            "PRE-22 the model that misses by 5e-8: default \(byDefault.status), objective",
            "\(String(describing: byDefault.objectiveValue)), violation \(String(describing: byDefault.violation));",
            "without M2 \(withoutM2.status); without P2 \(withoutP2.status); without P4 \(withoutP4.status);",
            "without P3 \(withoutP3.status)")

        // Without the three rules, and without P2 or P4 alone: the answer of before the step.
        #expect(!withoutM2.status.hasSolution)
        #expect(!withoutP2.status.hasSolution)
        #expect(!withoutP4.status.hasSolution)
        // By default, and without P3 (which does not fire here): a point within the tolerance.
        #expect(byDefault.status == .optimal)
        #expect(withoutP3.status == .optimal)
        if let violation = byDefault.violation {
            #expect(violation.bounds <= tolerance && violation.rows <= tolerance, "\(violation)")
            #expect(Swift.max(violation.bounds, violation.rows) > 0, "the point is not exact: \(violation)")
        } else {
            Issue.record("no violation reported with the point")
        }
        if let objective = byDefault.objectiveValue {
            #expect(abs(objective - 2.50000005) <= 1e-9, "\(objective)")
        } else {
            Issue.record("no objective")
        }
    }
}
