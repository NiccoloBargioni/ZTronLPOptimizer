// The parts that the repair of finding C of the closing review of group PRE-15 added, by name
// (2026-12-24, with Opus 5.6). What the repair is for is in `RoundedCostRepairTests.swift`, which
// knows nothing of them. The pass's two tests of the parts of finding B are not here: that repair
// is not in the package (§13.17 item 104).

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct RepairPRE15UnitTests {
    /// What counts as a number with all its digits, and what a term and a sum can have lost.
    @Test func theRoundingsOfTheNumbersBehindACost() {
        for exact in [0.0, 1, -3, 0.5, 0.375, 1e15, 0x1p53, 1.0 / 1024] { #expect(!PresolveWorkspace.mayBeRounded(exact), "\(exact)") }
        for rounded in [0.1, -0.3, 1.0 / 3, 1 + 9e-11, 1e15 + 0.1, 2.5e-7] { #expect(PresolveWorkspace.mayBeRounded(rounded), "\(rounded)") }
        let u = 0x1p-53
        func term(_ c: Double, _ w: Double, _ a: Double) -> Double {
            PresolveWorkspace.costTermRounding(cost: c, coefficient: a, entry: w, quotient: c / a)
        }
        // Whole numbers that give the term exactly in each of the three orders, 1/3 and 5/3 or not.
        #expect(term(6, 9, 3) == 0 && term(1, 3, 3) == 0 && term(6, 5, 3) == 0)
        // Whole numbers that do not: the distance of the worst order from the exact term, by
        // rational arithmetic. (7/3)·1 is nearer to 7/3 than (1/3)·7 is, and (7/5)·3 than either.
        #expect(term(3, 1, 7) == 0x1.b6db6db6db6dbp-56 && term(1, 7, 3) == 0x1.5555555555555p-52)
        #expect(term(7, 3, 5) == 0x1.999999999999ap-51 && term(10, 7, 3) == 0x1.5555555555555p-49)
        #expect(term(0.1, 1, 1) == u * 0.1)
        #expect(term(0.1, 0.3, 0.7) == 3 * u * (0.1 / 0.7 * 0.3))
        func sum(_ c: Double, _ size: Double, _ count: Int, _ areRounded: Bool) -> Double {
            PresolveWorkspace.costSumRounding(c, terms: size, count: count, areRounded: areRounded)
        }
        #expect(sum(7, 7, 5, false) == 0 && sum(7, 7, 5, true) == 2 * 7.0.ulp)
        #expect(sum(0.7, 0.7, 1, false) == 0.7.ulp / 2 && sum(0.7, 100, 5, false) == 2 * 100.0.ulp)
        // One term, 1, and a cost below it: the unit of the cost, half the one of the term.
        #expect(sum(1.0.nextDown, 1, 1, false) == 0x1p-54 && sum(1.0.nextDown, 1, 2, false) == 0x1p-53)
    }

    /// The threshold of finding C is no more than what the roundings can be: over the problems of
    /// `RoundedCostRepairTests` what is left of a cost that is meant to be 0 comes to 0.89 of what the
    /// numbers and the updates account for, so four fifths of it would let a record through.
    @Test func whatIsLeftOfAZeroComesNearToWhatTheNumbersAccountFor() throws {
        var largest = 0.0
        var kept = 0
        for seed in UInt64(0)..<1200 {
            let lp = RoundedCostRepairTests.paidBack(seed).problem()
            let x = lp.n - 1
            // Costs above 0: x is at its lower bound, and its cost was asked nothing.
            let workspace = try #require(RoundedCostRepairTests.run(lp, RoundedCostRepairTests.ruleSets[0]), "seed \(seed)")
            guard workspace.c[x] > 0 else { continue }
            kept += 1
            let known = workspace.costDataRounding(column: x) + (workspace.costLosses[x]?.error ?? 0)
            largest = Swift.max(largest, workspace.c[x] / known)
        }
        print("ROUNDEDCOSTS \(kept) costs above 0, the largest \(largest) of what the numbers and the updates account for")
        #expect(kept > 300 && largest > 0.8 && largest <= 1, "\(kept), \(largest)")
    }

    /// Terms that cancel leave a cost that ends in zeros though its sum was rounded: the cost as
    /// given does not say so, and its terms do (`areRounded`). Without that the roundings of the
    /// terms and of the updates alone are less than what is left on 136 of the 1,200 problems.
    @Test func whatIsLeftOfTermsThatCancelIsRoundedToo() throws {
        var short = 0
        var left = 0
        for seed in UInt64(0)..<1200 {
            let lp = RoundedCostRepairTests.cancelled(seed).problem()
            let x = lp.n - 1
            #expect(!PresolveWorkspace.mayBeRounded(lp.c[x]), "seed \(seed): \(lp.c[x])")
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
            workspace.freeColumnSingletons()
            let loss = try #require(workspace.costLosses[x], "seed \(seed)")
            let cost = workspace.c[x].magnitude
            if cost > 0 { left += 1 }
            if cost > loss.termRounding + loss.error { short += 1 }
            #expect(cost <= workspace.costDataRounding(column: x) + loss.error, "seed \(seed): \(cost)")
        }
        print("ROUNDEDCOSTS terms that cancel: \(left) of 1200 costs are not 0, \(short) beyond the roundings without the sum's")
        #expect(short == 136 && left == 641, "\(short) of \(left)")
    }

    /// `dropRoundedCost(column:)` answers for a cost that rule P6 has written, and leaves every other
    /// one alone: a cost of the problem as given is taken at its word, however small.
    @Test func onlyACostThatTheRuleHasWrittenCanBeRounding() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [inf], c: [-1e-300, 0.1], xl: [0, 0], xu: [inf, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(!workspace.dropRoundedCost(column: 0) && workspace.c[0] == -1e-300)
        workspace.costLosses[0] = PresolveWorkspace.CostLoss(error: 1, smallest: 1)
        #expect(!workspace.dropRoundedCost(column: 0) && workspace.c[0] == -1e-300)
        workspace.costLosses[0]?.terms = 1
        #expect(workspace.dropRoundedCost(column: 0) && workspace.c[0] == 0)
        #expect((workspace.costLosses[0]?.error ?? 0) > 1)
        workspace.costLosses[1] = PresolveWorkspace.CostLoss(error: .infinity, smallest: 1, terms: 1)
        #expect(!workspace.dropRoundedCost(column: 1) && workspace.c[1] == 0.1)
        workspace.costLosses[1] = PresolveWorkspace.CostLoss(error: 0, smallest: 1, terms: 1, termSize: 0.1, termRounding: 0)
        #expect(!workspace.dropRoundedCost(column: 1) && workspace.c[1] == 0.1)
    }
}
