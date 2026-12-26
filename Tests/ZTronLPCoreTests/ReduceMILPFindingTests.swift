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

    // MARK: Step MPR-01.6: `expandDual` and `expandBasis` on a result of mode `.reduceMILP`

    /// `min −x − y`, R0: `2x + 3y ≤ 12.5`, R1: `x − y ≥ −2.5`, x and y in [0, 10], a linear
    /// program. In mode `.reduceMILP` M1 writes x ≤ 6.25 and y ≤ 12.5/3; nothing is removed
    /// and no step is recorded. The optimum is (6.25, 0), where R0 and M1's bound of x both
    /// bind: (−1/3, 0) are optimal duals of the reduced problem (x leans on its bound 6.25
    /// with the reduced cost −1/3), and "x at its upper bound, R0 at its upper side, y and
    /// R1's logical basic" is an optimal basis of it.
    static func boundOfM1AtTheOptimum() -> CompiledLP {
        denseLP(rows: [[2, 3], [1, -1]], rl: [-inf, -2.5], ru: [12.5, inf], c: [-1, -1], xl: [0, 0], xu: [10, 10])
    }

    /// `expandDual` on a result of mode `.reduceMILP`: optimal duals of the reduced problem
    /// come back as optimal duals of the model. They do not: the bound they lean on is
    /// M1's, the model has x ≤ 10, and nothing undoes the tightening.
    @Test func theExpandedDualsOfAReduceMILPResultAreDualsOfTheModel() {
        let lp = Self.boundOfM1AtTheOptimum()
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        let x = [6.25, 0.0]
        let y = [-1.0 / 3, 0.0]
        #expect(optimalityViolation(pre.reduced, x: x, y: y) <= 1e-9, "the pair is not optimal for the reduced problem")
        let gap = optimalityViolation(lp, x: pre.expandPrimal(x), y: pre.expandDual(y))
        print("MPR-01.6 expandDual on a .reduceMILP result: duals \(pre.expandDual(y)), off by \(gap) on the model; hasDualPostsolve \(pre.hasDualPostsolve)")
        #expect(gap <= 1e-9, "the expanded pair misses optimality on the model by \(gap)")
    }

    /// `expandBasis` on a result of mode `.reduceMILP`: an optimal basis of the reduced
    /// problem comes back as a basis whose vertex is a point of the model. It does not:
    /// "x at its upper bound" is 6.25 in the reduced problem and 10 in the model, where
    /// R0 at its upper side then gives y = −2.5.
    @Test func theExpandedBasisOfAReduceMILPResultNamesAPointOfTheModel() {
        let lp = Self.boundOfM1AtTheOptimum()
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        let basis = Basis(status: [.atUpper, .basic, .atUpper, .basic], basic: [1, 3])
        // The vertex the statuses name on a problem of this shape: x at the bound its status
        // names, R0 at the side its logical names, y from R0.
        func vertex(_ basis: Basis, on problem: CompiledLP) -> [Double] {
            let x = basis.status[0] == .atUpper ? problem.xu[0] : problem.xl[0]
            let side = basis.status[2] == .atUpper ? problem.ru[0] : problem.rl[0]
            return [x, (side - 2 * x) / 3]
        }
        let inReduced = pre.reduced.maxViolation(at: vertex(basis, on: pre.reduced))
        #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "the basis is not one of the reduced problem: \(inReduced)")
        let expanded = pre.expandBasis(basis, duals: [-1.0 / 3, 0], primal: [6.25, 0])
        let point = vertex(expanded, on: lp)
        let violation = lp.maxViolation(at: point)
        print("MPR-01.6 expandBasis on a .reduceMILP result: statuses \(expanded.status), the vertex on the model \(point), violation \(violation)")
        #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "the vertex of the expanded basis on the model is \(point): \(violation)")
    }
}
