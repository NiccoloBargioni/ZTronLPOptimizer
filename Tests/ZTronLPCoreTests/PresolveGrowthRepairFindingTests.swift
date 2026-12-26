// Found while the two high findings of `DoubletonRepairFindingTests.swift` were repaired.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct PresolveGrowthRepairFindingTests {
    /// The chain `x_i = 10·x_{i+1} − 9`, i = 0..<links, with the last column in [1, 2] and every
    /// other lower bound `excess` above what the next column's bound implies, beside
    /// `x_links + z ≤ 3`: minimize x_0 − z. The upper bounds are implied exactly.
    static func climbingChain(links t: Int, excess: Double = 0.9e-7) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<t { entries += [(i, i, 1), (i, i + 1, -10)] }
        entries += [(t, t, 1), (t, t + 1, 1)]
        var lower = [Double](repeating: 0, count: t + 2)
        var upper = [Double](repeating: 10, count: t + 2)
        (lower[t], upper[t]) = (1, 2)
        for i in (0..<t).reversed() { (lower[i], upper[i]) = (10 * lower[i + 1] - 9 + excess, 10 * upper[i + 1] - 9) }
        var c = [Double](repeating: 0, count: t + 2)
        (c[0], c[t + 1]) = (1, -1)
        let side = [Double](repeating: -9, count: t)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: t + 1, cols: t + 2, entries), c: c, c0: 0, sense: .minimize,
            xl: lower, xu: upper, rl: side + [-.infinity], ru: side + [3], integerColumns: [])
    }

    /// Critical (the default LP presolve, no option): a chain of implied free columns loses the
    /// bound its first column had, and with it the optimum. Rule P6 takes a column whose bounds
    /// its row implies within 1e-7 over the bounds of the row's other columns, and asks the same
    /// again at the end of the run; of a column that left later it reads the bounds, "which its
    /// own step answers for", to 1e-7 of its own. So each step of a chain is within 1e-7 and the
    /// first column is out by what the ratios make of it: 1e-6 after two links of ratio 10, 1e-5
    /// after three, 100 after ten (`each_step_alone_refuted` in
    /// `verification/lean/SingletonReach.lean`). Repaired 2026-12-23: what a step misses is
    /// carried to the columns that stay (`ImpliedFreeLoad`; `ImpliedFreeChainTests`).
    @Test(arguments: [2, 3]) func aChainOfImpliedFreeColumnsKeepsItsFirstBound(links: Int) throws {
        let lp = Self.climbingChain(links: links)
        let pre = Presolve.run(lp)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("the reduced problem has no optimum: \(pre.outcome)")
            return
        }
        let back = pre.expandPrimal(point)
        let violation = lp.maxViolation(at: back)
        #expect(violation.bounds <= 1.001e-7 && violation.rows <= 1e-9, "\(violation), \(pre.statistics.fired(.freeColumnSingletons)) steps of P6")
        // x_0 on its bound, the last column on what that implies for it, z what the last row leaves.
        var last = lp.xl[0]
        for _ in 0..<links { last = (last + 9) / 10 }
        #expect(abs(lp.internalObjective(at: back) - (lp.xl[0] - (3 - last))) <= 2e-7)
    }

    /// High (the default LP presolve, no option): the verdict "infeasible" rests on the last
    /// digits of one side. Row 0 is `1e-5·x_0 + 79759·x_1 = 159518.00002` with x_1 = 2, so what is
    /// left for x_0 is a difference of two numbers of 1.6e5, known to 1.5e-11, over 1e-5: x_0 =
    /// 2.00000068 ± 1.5e-6 against x_0 ≤ 2, and the singleton rule calls the model infeasible
    /// by the 1e-7 of the column. The point (2, 2, 0) misses the row by 6.8e-12. HiGHS 1.16.1
    /// says "Infeasible" with presolve and "Optimal" without. Repaired 2026-12-23
    /// (`PresolveVerdict.swift`; `HandedOnEndsTests`). (The engines over the model as it is say
    /// "infeasible" too: `theEngineFindsThePointOfACancelledRow` in the search's twin.)
    @Test func aSideKnownToItsLastDigitsOnlyDoesNotMakeAModelInfeasible() throws {
        let lp = denseLP(
            rows: [[1e-5, 79759, 0], [1, 0, 1]], rl: [159518.00002, 1], ru: [159518.00002, inf], c: [1, 0, 1],
            xl: [0, 2, 0], xu: [2, 2, 5])
        let violation = lp.maxViolation(at: [2, 2, 0])
        try #require(violation.bounds == 0 && violation.rows <= 7e-12)
        if case .infeasible(let reason) = Presolve.run(lp).outcome { Issue.record("\(reason)") }
    }

    /// Critical (the default LP presolve, no option; what `Simplex()` then answers:
    /// `theDefaultLPSolveKeepsARowItsPresolveRemoved` in the search's twin): rule P2 removes a
    /// row that holds over the bounds of its columns, and rule P6 then takes one of those columns
    /// with a bound its row implies to 9.9e-8 only. x_0 comes back at 1 + 9.9e-8, within the
    /// tolerance, and the removed row `1000·x_0 + 1000·w ≤ 0.5` is out by 1000 times that,
    /// 9.9e-5: a thousand times what a row may miss. Repaired 2026-12-24: the check at the end
    /// of the passes reads the rows that left too (`impliedFreePromisesHold()`;
    /// `RemovedRowsHoldTests`, with `verification/lean/RemovedRows.lean`).
    @Test func aRowThatHeldOverABoundStillHoldsWhereRuleP6LeavesTheBound() throws {
        let lp = denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [9.9e-8, -inf], ru: [9.9e-8, 0.5], c: [-0.5, -0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])
        let pre = Presolve.run(lp)
        let back: [Double]
        if pre.reduced.n == 0 {
            back = pre.expandPrimal([])
        } else {
            guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
                Issue.record("no optimum: \(pre.outcome)")
                return
            }
            back = pre.expandPrimal(point)
        }
        let violation = lp.maxViolation(at: back)
        #expect(violation.bounds <= 1.001e-7 && violation.rows <= 1.001e-7, "\(violation) at \(back)")
    }
}
