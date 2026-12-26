// Findings met while group MPR-01 (mode `.reduceMILP`) was built, in code that is not the
// group's. Each is a bare failing test: nothing here is repaired.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("MPR-01: findings in other code")
struct ReduceMILPFindingTests {
    static let inf = Double.infinity

    /// The model of specification §13.17 item 57 (b), by its numbers (`ReviewPRE22Models.freedThenLoosened`
    /// in the branch-and-bound tests). `min −x1 + x2 + x3` s.t.
    ///   R0: `1e6·x0 + x1 ≤ 1e6 + 1`
    ///   R1: `1000·x0 ≥ 1000·(1 + 5e-8)`
    ///   R2: `x2 + x3 ≥ 1.5`
    /// x0, x1 in [0, 1], x2 an integer in [0, 3], x3 ≥ 0.
    static func freedThenLoosened(big: Double = 1e6, eps: Double = 5e-8) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 4, [(0, 0, big), (0, 1, 1), (1, 0, 1000), (2, 2, 1), (2, 3, 1)]),
            c: [0, -1, 1, 1], xl: [0, 0, 0, 0], xu: [1, 1, 3, inf],
            rl: [-inf, 1000 * (1 + eps), 1.5], ru: [big + 1, inf, inf], integerColumns: [2])
    }

    /// An optimum of what `pre` leaves of `freedThenLoosened()`, expanded. By hand, the model
    /// being tiny: the three rows share no column, so whatever columns are left, the reduced
    /// problem is at an optimum with x0 at the least value its bounds allow (it has no
    /// cost), x1 at the most (cost −1) and `x2 + x3 = 1.5` with x2 = 1, x3 = 0.5 (cost 1
    /// each: 1.5 is the least their sum can be). A column that is not left takes the value
    /// the presolve removed it with.
    static func expandedOptimum(_ pre: Presolve) -> [Double] {
        let reduced = pre.reduced
        var point = [Double](repeating: 0, count: reduced.n)
        for (k, origin) in pre.columnOrigin.enumerated() {
            switch Int(origin) {
            case 0: point[k] = reduced.xl[k]
            case 1: point[k] = reduced.xu[k]
            case 2: point[k] = 1
            default: point[k] = 0.5
            }
        }
        return pre.expandPrimal(point)
    }

    /// By how much `x` misses the first row of the model, `1e6·x0 + x1 ≤ 1e6 + 1`.
    static func missOfTheFirstRow(_ x: [Double]) -> Double {
        1e6 * x[0] + x[1] - (1e6 + 1)
    }

    /// Reading 5 of the brief, mode `.full` with the model's integer mark, as the presolve
    /// is today: the expanded optimum of the reduced problem holds the first row of the
    /// model within the feasibility tolerance.
    @Test func theExpandedOptimumHoldsTheFreedRowInModeFull() {
        let lp = Self.freedThenLoosened()
        let pre = Presolve.run(lp, mode: .full)
        let x = Self.expandedOptimum(pre)
        let miss = Self.missOfTheFirstRow(x)
        print(
            "MPR-01 reading 5, mode .full: outcome \(pre.outcome), kept columns \(pre.columnOrigin),",
            "kept rows \(pre.rowOrigin), expanded optimum \(x), the first row missed by \(miss),",
            "P2 fired \(pre.statistics.fired(.redundantRows)), P4 fired \(pre.statistics.fired(.dominatedColumns))")
        #expect(miss <= Tolerances.default.primalFeasibility, "the first row is missed by \(miss)")
    }

    /// The same in mode `.reduceMILP` (step MPR-01.1), under `Rules.milp`: P2 removes the
    /// first row over the box, the singleton row then moves x0 out of that box by 5e-8, and
    /// P4 fixes x1 at 1 through the missing row. Nothing judges the removed row again.
    @Test func theExpandedOptimumHoldsTheFreedRowInModeReduceMILP() {
        let lp = Self.freedThenLoosened()
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        let x = Self.expandedOptimum(pre)
        let miss = Self.missOfTheFirstRow(x)
        print(
            "MPR-01 reading 5, mode .reduceMILP: outcome \(pre.outcome), kept columns \(pre.columnOrigin),",
            "kept rows \(pre.rowOrigin), expanded optimum \(x), the first row missed by \(miss),",
            "P2 fired \(pre.statistics.fired(.redundantRows)), P4 fired \(pre.statistics.fired(.dominatedColumns))")
        #expect(miss <= Tolerances.default.primalFeasibility, "the first row is missed by \(miss)")
    }
}
