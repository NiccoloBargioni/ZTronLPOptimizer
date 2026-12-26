import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// Findings of the review of group FPR-01 (the fix-and-propagate dive, specification §8.4).
/// Each test says what should hold and fails on the code as it stands.
@Suite struct FixPropagateRepairReviewFindingTests {
    /// A minimization problem with the given rows (entries as (column, coefficient), and the
    /// two sides), costs and column bounds.
    private static func reviewProblem(
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)],
        cost: [Double], lower: [Double], upper: [Double], integer: [Int32]
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for entry in row.entries { triplets.append((i, entry.0, entry.1)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: cost.count, triplets),
            c: cost, xl: lower, xu: upper,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integer)
    }

    // Finding 1. Seen in `FixPropagateRepair.dive`
    // (Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift, line 183 with lines
    // 208–216): when the root propagation ends `.infeasible` because a tightening crossed a
    // column, the dive goes into repair mode without an undo, and the assignment is read from
    // the crossed working bounds. `tighten(row:)` sets a bound that passes the other one as
    // it is ("Nothing is clamped", Propagation.swift), so a crossed bound can lie outside the
    // problem's bounds. Input: x and z binary, the row 10x + z = 5.5. Tightening the row sets
    // x to [1, 0] (0.45 and 0.55 rounded inward), and z, measured against x's crossed bounds,
    // to [6, −5]. The dive returns z = 6 (objective strategy, c = 0: down, the lower bound),
    // outside [0, 1]; rows FPR-01.5 and §8.4 step 3 hand such an assignment on as a start
    // point "inside the original bounds".
    @Test func aRootThatCrossesAColumnStillGivesAnAssignmentInsideTheBounds() {
        let lp = Self.reviewProblem(
            rows: [(entries: [(0, 10), (1, 1)], lower: 5.5, upper: 5.5)],
            cost: [0, 0], lower: [0, 0], upper: [1, 1], integer: [0, 1])
        let dive = FixPropagateRepair(lp: lp)
            .dive(strategy: .objective, attempt: 0, seed: 1, workLimit: 100 * lp.nnz)
        #expect(dive.repairMode == true)
        for j in 0..<lp.n {
            #expect(dive.assignment[j] >= lp.xl[j] && dive.assignment[j] <= lp.xu[j], "column \(j): \(dive.assignment[j])")
        }
    }

    // Finding 2. Seen in `FixPropagateRepair.dive` (FixPropagateRepair.swift, lines 193–194,
    // with `preferredDown`, line 68): the domain strategy's direction is decided once, on the
    // bounds before any propagation, and the dive then takes the bound in that direction from
    // the working bounds. When the propagation has moved both bounds to one side of zero, that
    // is the bound farther from zero, not "the bound nearer to zero" of the table of §8.4 and
    // row FPR-01.1. Input: one integer column x in [−3, 10] and the row x ≤ −1. The root
    // propagation leaves x in [−3, −1]; −3 is nearer zero than 10, so the direction is down,
    // and the dive fixes x at −3, where −1 is the bound nearer zero.
    @Test func theDomainStrategyFixesAtTheWorkingBoundNearerZero() {
        let lp = Self.reviewProblem(
            rows: [(entries: [(0, 1)], lower: -.infinity, upper: -1)],
            cost: [0], lower: [-3], upper: [10], integer: [0])
        let dive = FixPropagateRepair(lp: lp)
            .dive(strategy: .domain, attempt: 0, seed: 1, workLimit: 100 * lp.nnz)
        #expect(dive.repairMode == false)
        #expect(dive.assignment == [-1])
    }

    // Finding 3 (a sentence that states a checkable fact). The doc comment of
    // `FixPropagateRepair.dive` (FixPropagateRepair.swift, lines 157–159) says the work limit
    // "can be passed by the fixing of one column and by the row a propagation was at when it
    // passed it". The dive also does, after the last check of line 188 passed, the undo of
    // line 198 (which counts the stored entries of every column the failed propagation
    // changed), the second fixing of line 201, and the undo of line 203. The work is not
    // visible from outside the dive, so this test makes the dive's own calls of lines
    // 183–203 on a `LinearPropagator` of the same problem, in the same order and with the
    // same limits, and checks that the dive took that path (repair mode, x0 at its other
    // bound). Input: binary x0 … x60, the rows x_i − x_{i+1} ≤ 0 and x0 + x60 ≤ 1, cost −1 on
    // x0 (objective strategy: x0 first, fixed at 1), and the limit set to the work at which
    // the propagation after x0 = 1 ends `.infeasible`. The sentence allows the limit plus the
    // fixing (2) and one row with the columns it changes (2 + 2·2): limit + 8. The work at the
    // end is the limit plus the undo of 61 columns and a fixing.
    @Test func aDivePassesItsWorkLimitByNoMoreThanOneFixingAndOneRow() {
        let k = 60
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<k { rows.append((entries: [(i, 1), (i + 1, -1)], lower: -.infinity, upper: 0)) }
        rows.append((entries: [(0, 1), (k, 1)], lower: -.infinity, upper: 1))
        var cost = [Double](repeating: 0, count: k + 1)
        cost[0] = -1
        let lp = Self.reviewProblem(
            rows: rows, cost: cost, lower: [Double](repeating: 0, count: k + 1),
            upper: [Double](repeating: 1, count: k + 1), integer: (0...k).map { Int32($0) })
        let heuristic = FixPropagateRepair(lp: lp)
        #expect(heuristic.order(strategy: .objective, attempt: 0, seed: 1).first == 0)
        #expect(heuristic.preferredDown(column: 0, strategy: .objective) == false)

        // Without a limit: the work at which the propagation after x0 = 1 ends.
        var probe = LinearPropagator(lp)
        #expect(probe.propagate(workLimit: Int.max) == .consistent)
        let probeMark = probe.mark()
        probe.fix(column: 0, value: 1)
        guard case .infeasible = probe.propagate(workLimit: Int.max) else {
            Issue.record("x0 = 1 should fail")
            return
        }
        _ = probeMark
        let limit = probe.work

        // The dive's calls with that limit (lines 183–203).
        var working = LinearPropagator(lp)
        let workAtStart = working.work
        #expect(working.propagate(workLimit: limit) == .consistent)
        #expect(working.work - workAtStart < limit)
        let mark = working.mark()
        working.fix(column: 0, value: 1)
        let first = working.propagate(workLimit: limit - (working.work - workAtStart))
        guard case .infeasible = first else {
            Issue.record("the limited propagation should fail as the unlimited one did: \(first)")
            return
        }
        working.undo(to: mark)
        working.fix(column: 0, value: 0)
        let second = working.propagate(workLimit: limit - (working.work - workAtStart))
        #expect(second == .limit)

        // The dive itself took this path: repair mode, x0 at its other bound.
        let dive = heuristic.dive(strategy: .objective, attempt: 0, seed: 1, workLimit: limit)
        #expect(dive.repairMode == true)
        #expect(dive.assignment[0] == 0)

        let allowed = limit + 2 + (2 + 2 * 2)
        let done = working.work - workAtStart
        #expect(done <= allowed, "limit \(limit), work \(done), the sentence allows \(allowed)")
    }
}
