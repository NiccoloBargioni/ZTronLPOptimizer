import Testing
import ZTronLPCore
import ZTronLPTestSupport

@Suite struct PresolveInstancesTests {
    @Test func theGeneratorIsDeterministicAndFeedsEveryPresolveRule() {
        var removedRows = 0
        var removedColumns = 0
        var solved = 0
        for seed in 0..<200 {
            let lp = InstanceGenerator.presolveRich(seed: UInt64(seed))
            #expect(lp == InstanceGenerator.presolveRich(seed: UInt64(seed)), "seed \(seed)")
            #expect((2...8).contains(lp.m) && (2...9).contains(lp.n) && lp.sense == .minimize, "seed \(seed)")
            #expect(zip(lp.xl, lp.xu).allSatisfy { $0 <= $1 } && zip(lp.rl, lp.ru).allSatisfy { $0 <= $1 }, "seed \(seed)")
            let pre = Presolve.run(lp)
            removedRows += pre.removedRows
            removedColumns += pre.removedColumns
            if pre.outcome == .solved { solved += 1 }
        }
        // The family is about presolve: rows and columns go on most seeds, and some go entirely.
        #expect(removedRows > 300 && removedColumns > 300 && solved > 10, "\(removedRows) \(removedColumns) \(solved)")
    }

    /// min x + 2y  s.t.  x + y ≥ 2,  x, y ≥ 0. The optimal basis has x basic: its dual is 1,
    /// d_y = 2 − 1 = 1 and the logical's reduced cost is 1, both right for a lower bound.
    @Test func theOracleKnowsADualFeasibleBasisFromAnotherOne() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 2], xl: [0, 0],
            xu: [.infinity, .infinity], rl: [2], ru: [.infinity])
        let optimal = Basis(status: [.basic, .atLower, .atLower], basic: [0])
        #expect(BasisOracle.duals(of: optimal, in: lp) == [1])
        #expect(BasisOracle.dualInfeasibility(of: optimal, in: lp) == 0)
        // y basic instead: the dual is 2 and d_x = 1 − 2 = −1 at a lower bound.
        let wrong = Basis(status: [.atLower, .basic, .atLower], basic: [1])
        #expect(BasisOracle.duals(of: wrong, in: lp) == [2])
        #expect(BasisOracle.dualInfeasibility(of: wrong, in: lp) == 1)
        // The logical basic: the dual is 0 and both costs are positive at lower bounds.
        #expect(BasisOracle.duals(of: .allLogical(for: lp), in: lp) == [0])
        #expect(BasisOracle.dualInfeasibility(of: .allLogical(for: lp), in: lp) == 0)
        // With the row's logical at its (infinite) upper bound a positive dual is the wrong sign.
        let upper = Basis(status: [.basic, .atLower, .atUpper], basic: [0])
        #expect(BasisOracle.dualInfeasibility(of: upper, in: lp) == 1)
        // Not a basis: two basic columns for one row, or a status array of the wrong length.
        #expect(BasisOracle.duals(of: Basis(status: [.basic, .basic, .atLower], basic: [0, 1]), in: lp) == nil)
        #expect(BasisOracle.dualInfeasibility(of: Basis(status: [.basic], basic: [0]), in: lp) == nil)
    }
}
