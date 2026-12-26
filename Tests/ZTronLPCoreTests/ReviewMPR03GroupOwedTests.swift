// The three tests that the group review of MPR-03 (2026-12-24) left out: guards of the doubleton
// equations (specification v0.2 §7.8) that no test read. The review took each guard out (its
// mutants 5, 7 and 9), and neither the suites nor 3,600 of its seeded models noticed. Each test
// here is green on the code and red with its guard taken out; the runs are in the report of the
// repair pass of the same day.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite("Presolve: doubleton equations, three guards that no test read")
struct ReviewMPR03GroupOwedTests {
    /// Mutant 5: ends that cross by more than one tolerance and less than two are no proof that
    /// there is no point. In `x + y = 10` with x ≤ 5 and y ≤ 4.99999985 the end of y lies 1.5e-7
    /// above its own bound: neither column alone may miss its bound by that much, but a point that
    /// has each of them 1e-7 out holds the row. So nothing is said and the row is left to the
    /// engine. 3.5e-7 apart, no two misses within the tolerance make up for it. (At a side of 1 the
    /// guard decides nothing: P1 calls the row violated by more than its own tolerance, 1e-7 of the
    /// magnitudes it sums, before the rule comes to it.)
    @Test func endsThatCrossWithinTheTwoTolerancesTogetherAreNoVerdict() throws {
        func model(_ gap: Double) -> CompiledLP {
            denseLP(rows: [[1, 1]], rl: [10], ru: [10], c: [1, 1], xl: [0, 0], xu: [5, 5 - gap])
        }
        let ws = DoubletonRepairTests.workspace(model(1.5e-7))
        let found = try #require(ws.doubleton(row: 0))
        let bounds = try #require(ws.doubletonBounds(found))
        #expect(bounds.lower > bounds.upper + ws.feasibility)
        #expect(ws.settledBox(found, bounds) == .unclear)
        let left = Presolve.run(model(1.5e-7), mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        #expect(left.outcome == .reduced && left.reduced.m == 1 && left.reduced.n == 2, "\(left.outcome)")
        let none = Presolve.run(model(3.5e-7), mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        guard case .infeasible = none.outcome else {
            Issue.record("no point is within the tolerances of the second model: \(none.outcome)")
            return
        }
    }

    /// Mutant 7: an end that a doubleton equation computed is a number of the presolve, and a
    /// contradiction that rests on it is checked against the rows as given (`Presolve.verdict`).
    /// `0.1·x + y/1024 = 100000000.0009765625` with x ≥ 1e9 leaves y ≤ 1 of the numbers typed, and
    /// 0.99999431 of the stored ones: 0.1 is stored 5.6e-18 too large, which is 5.6e-9 of the row
    /// and 5.7e-6 of y. `y + z ≥ 1` with z ≤ 0 asks for y = 1. The point (1e9, 1, 0) is one of the
    /// model, and it misses the stored row by 5.6e-17 of its size.
    @Test func anEndThatADoubletonComputedIsNoProofThatThereIsNoPoint() throws {
        let side = 100_000_000 + 1.0 / 1024
        let lp = denseLP(
            rows: [[0.1, 1.0 / 1024, 0], [0, 1, 1]], rl: [side, 1], ru: [side, inf], c: [0, 1, 1], xl: [1e9, 0, -5],
            xu: [2e9, 5, 0])
        let ws = DoubletonRepairTests.workspace(lp)
        let found = try #require(ws.doubleton(row: 0))
        let bounds = try #require(ws.doubletonBounds(found))
        #expect(found.kept == 1 && bounds.upperFromRemoved)
        #expect(bounds.upper < 1 - 5e-6, "the model has the defect: \(bounds.upper)")
        // The rule alone, so that no other rule computes an end and no side is rounded.
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        // Healthy: a contradiction of the rows as given stays one.
        let none = denseLP(
            rows: [[0.1, 1.0 / 1024, 0], [0, 1, 1]], rl: [side, 4], ru: [side, inf], c: [0, 1, 1], xl: [1e9, 0, -5],
            xu: [2e9, 5, 0])
        guard case .infeasible = Presolve.run(none, mode: .reduceMILP, options: .init(rules: [.doubletonEquations])).outcome
        else {
            Issue.record("y ≤ 1 and y ≥ 4 have no point")
            return
        }
    }

    /// Mutant 9: a column whose doubles lie further apart than the tolerance, times what it is
    /// worth to the column that left, does not stand for that one. In `x0 + 2·x1 = 2e10` with x0 in
    /// [0, 5] the doubles x1 are 1.9e-6 apart: x0 is on its bounds at both ends of the box, and
    /// between them it could only be put 3.8e-6 apart. The growth is 2, which the limit on it lets
    /// through, so this guard alone keeps the row (the older test of it, `aColumnTooCoarseToPlaceStays`,
    /// has a ratio of 8e7 and is refused by that limit first). The other role of the row is taken.
    @Test func aColumnTooCoarseForTheOneItStandsForDoesNotStandForIt() throws {
        func pair(_ rhs: Double) -> (PresolveWorkspace, PresolveWorkspace.Doubleton) {
            (
                DoubletonRepairTests.workspace(PresolveMILPTests.pairModel(1, 2, rhs, others1: 1, box0: (0, 5), box1: (0, rhs))),
                PresolveWorkspace.Doubleton(
                    row: 0, removed: 0, kept: 1, removedCoefficient: 1, keptCoefficient: 2, rhs: rhs, constant: rhs, ratio: 2,
                    integral: false)
            )
        }
        let (coarse, role) = pair(2e10)
        let wanted = 3.3
        let nearest = ((2e10 - wanted) / 2).nextDown
        for x1 in [nearest, nearest.nextUp, nearest.nextUp.nextUp] {
            #expect(abs(role.removedValue(at: x1) - wanted) > 1e-7, "no double x1 puts x0 at 3.3")
        }
        #expect(role.removedValue(at: 1e10 - 2.5) == 5 && role.removedValue(at: 1e10) == 0, "both ends are exact")
        var copy = coarse
        var work = 0
        #expect(copy.substitute(doubleton: role, work: &work) == .refused(.precision))
        #expect(PresolveMILPTests.state(copy) == PresolveMILPTests.state(coarse), "a refusal changes nothing")
        // Healthy: a thousandth of that size, and the doubles are close enough.
        var fine = pair(2e7)
        #expect(fine.0.substitute(doubleton: fine.1, work: &work) == .substituted)
    }
}
