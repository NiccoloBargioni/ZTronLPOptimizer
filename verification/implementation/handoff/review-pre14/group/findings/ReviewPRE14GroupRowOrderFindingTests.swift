// Closing review of group PRE-14 (2026-12-14), finding 3. A bare failing test: red on
// purpose, nothing is repaired.
//
// Three rows on x + y, cost x + y, x, y ≥ 0:
//
//     A:  x + y = 1          B:  x + y ≥ 1 + 9e-8          C:  x + y ≤ 1 − 9e-8
//
// The point (1, 0) is within 9e-8 of every row. In the order A, B, C the rule moves B's end
// and then C's onto A's end and the presolve answers "solved" at (1, 0). In the order
// B, A, C it moves A's end onto B's (the kept row is the first), the merged row is the
// equation x + y = 1 + 9e-8, and C is then 1.8e-7 away: "infeasible". The verdict looks at a
// removed row only through the end of the row that happens to be first. The default rules
// without rule P7 answer "solved" at (1, 0) in both orders. HiGHS 1.16.1 with its presolve
// answers "optimal" in both orders, without it "infeasible" in both (`work/highs/run.txt`).

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE14GroupRowOrderFindingTests {
    static let inf = Double.infinity
    static let abc = denseLP(
        rows: [[1, 1], [1, 1], [1, 1]], rl: [1, 1 + 9e-8, -inf], ru: [1, inf, 1 - 9e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])
    static let bac = denseLP(
        rows: [[1, 1], [1, 1], [1, 1]], rl: [1 + 9e-8, 1, -inf], ru: [inf, 1, 1 - 9e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])

    @Test func theAnswerDoesNotDependOnWhichRowComesFirst() {
        // The premise, which holds: a point within 9e-8 of every row, and "solved" at it in
        // the order A, B, C and, without the rule, in both orders.
        #expect(Self.bac.maxViolation(at: [1, 0]).rows <= 9.0000001e-8)
        let first = Presolve.run(Self.abc)
        #expect(first.outcome == .solved && first.expandPrimal([]) == [1, 0])
        let withoutP7 = Presolve.run(Self.bac, options: Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows)))
        #expect(withoutP7.outcome == .solved && withoutP7.expandPrimal([]) == [1, 0])
        // Red: the same rows with B first.
        let second = Presolve.run(Self.bac)
        #expect(second.outcome == first.outcome, "A, B, C: \(first.outcome); B, A, C: \(second.outcome)")
    }
}
