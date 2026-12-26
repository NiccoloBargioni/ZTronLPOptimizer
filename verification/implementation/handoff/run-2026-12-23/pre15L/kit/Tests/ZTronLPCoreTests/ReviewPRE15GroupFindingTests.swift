// Findings of the closing review of group PRE-15 (rule P8, duplicate columns: detection and
// domination; Opus 5.5 at high effort, 2026-12-14). Each test failed on the code as it stood
// then and states what should hold. (When this was written the rule was not among the default
// rules. It is since PRE-16.6, and from then on both findings reached every caller of the
// default presolve.)
//
// Since 2026-12-25 (specification §13.17 item 106) options that name no reading leave a near
// multiple to the engine (`Presolve.Options.nearDuplicateColumns == .left`). The first test
// is as it was written, runs on those options and is green; the test after it is the same
// test with the two readings named that take a near multiple, whose finding it is since that
// day, and stays red for both. The test of finding B cannot be asked of options that name no
// reading: its premises are that the column is fixed, and its duals are those of the problem
// without the column. It names the reading `.acceptedInsideRange`, whose finding it is, and
// stays red for that reading. The finding as a caller of the default met it is in the
// engines' targets (`noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn` of
// `RepairPRE15SimplexFindingTests` and of `RepairPRE15InteriorPointFindingTests`: red until
// that day, green since, not edited).
//
// Both findings are in the second branch of the residual test (a near multiple inside its
// range; §7.2 P8, §13.17 item 35), the part the session wrote into the row before the build.
// The numbers are the session's, measured in the checkout: the reviewer's examples took a
// row's removal tolerance for 1e-9; it is the feasibility tolerance, 1e-7, times
// `min(1, max|a|)` (`removalTolerance(row:)`).

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE15GroupFindingTests {
    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])
    /// Rule P8 alone under the reading that was the default until 2026-12-25.
    private static let insideRange = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange)

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: onlyP8)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func runInsideRange(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: insideRange)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func fixings(_ steps: [Presolve.Step]) -> [(column: Int, value: Double, atUpper: Bool)] {
        steps.compactMap { step -> (column: Int, value: Double, atUpper: Bool)? in
            if case .dominatedColumn(let column, let value, let atUpper) = step { return (column, value, atUpper) }
            return nil
        }
    }

    private static func activity(_ lp: CompiledLP, row: Int, at x: [Double]) -> Double {
        var sum = 0.0
        for j in 0..<lp.n {
            for p in lp.a.range(ofColumn: j) where Int(lp.a.rowIndex[p]) == row { sum += lp.a.values[p] * x[j] }
        }
        return sum
    }

    /// Finding A (high). Each near multiple inside its range passes the residual test on its
    /// own, and nothing counts what the earlier fixings of the same call already took from
    /// the row: the column form of the chain defect of the duplicate-row merge (§13.17
    /// item 34).
    ///
    /// Columns 0 = j (1, 1, 0) on [0, ∞); 1, 2, 3 = k (1, 1 + 9e-11, 0) on [0, 1100];
    /// 4 = m (−1, −1, 1), free. Rows, all equations: row 0 = 0, row 1 = 3300·9e-11, row 2:
    /// x_m = 3300. Costs (0, 1, 1, 1, 0): j is the cheaper column, λ = 1, each k is fixed at
    /// 0. The residual of each k in row 1 is 9e-11, and 9e-11·1100 = 9.9e-8 is within the
    /// row's removal tolerance of 1e-7. The problem has one point: row 1 minus row 0 says
    /// `9e-11·(x_1 + x_2 + x_3) = 3300·9e-11`, so every k is at 1100, x_j = 0, x_m = 3300.
    /// With the three k at 0 the rows 0 and 1 say `x_j − x_m = 0` and
    /// `x_j − x_m = 2.97e-7`: 2.97 times the tolerance apart.
    ///
    /// What should hold: the fixings of one call do not, together, move a row by more than
    /// its removal tolerance (here: at most one of the three is fixed).
    @Test func severalNearMultiplesIntoOneColumnStayInsideTheRowTolerance() throws {
        let delta = 9e-11
        let range = 1100.0
        let lp = denseLP(
            rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
            rl: [0, 3 * range * delta, 3 * range], ru: [0, 3 * range * delta, 3 * range],
            c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, range, range, range, inf])
        // The problem is feasible: its point meets every row.
        let point = [0.0, range, range, range, 3 * range]
        for i in 0..<3 {
            let miss = Swift.abs(Self.activity(lp, row: i, at: point) - lp.rl[i])
            #expect(miss <= 1e-11, "row \(i) at the problem's point: missed by \(miss)")
        }
        let result = try #require(Self.run(lp), "a feasible problem was declared infeasible")
        let tolerance = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.onlyP8)
            .removalTolerance(row: 1)
        #expect(tolerance == 1e-7, "the removal tolerance of row 1 is \(tolerance)")
        let steps = Self.fixings(result.workspace.steps)
        // The reduced problem's best point for row 1: x_m = 3300 (row 2), every k that
        // stayed at its upper bound, x_j = 3300 − Σ of those (row 0).
        var reducedPoint = [Double](repeating: 0, count: result.pre.columnOrigin.count)
        var keptK = 0.0
        for (position, origin) in result.pre.columnOrigin.enumerated() where (1...3).contains(Int(origin)) {
            reducedPoint[position] = range
            keptK += 1
        }
        for (position, origin) in result.pre.columnOrigin.enumerated() {
            if origin == 4 { reducedPoint[position] = 3 * range }
            if origin == 0 { reducedPoint[position] = 3 * range - range * keptK }
        }
        let x = result.pre.expandPrimal(reducedPoint)
        let miss = Swift.abs(Self.activity(lp, row: 1, at: x) - lp.rl[1])
        let whole = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.v01.union([.duplicateColumns])))
        print("ReviewPRE15 finding A: \(steps.count) fixings \(steps); reduced columns \(result.pre.columnOrigin); "
            + "expanded point \(x); row 1 missed by \(miss) against \(tolerance); v0.1 with P8: \(whole.outcome)")
        #expect(miss <= tolerance,
            "\(steps.count) fixings into column 0 move row 1 by \(miss) together, its removal tolerance is \(tolerance)")
    }

    /// Finding A under the readings that take a near multiple: the test above, line for line,
    /// with the reading named where that one runs on options that name none. Red for both, on
    /// purpose: since 2026-12-25 the finding is theirs, and neither is repaired (§13.17 item
    /// 106; a caller reaches them through `Presolve.run` with the reading named, and no engine
    /// of the package asks for one).
    @Test(arguments: [Presolve.Options.NearDuplicateColumns.accepted, .acceptedInsideRange])
    func severalNearMultiplesIntoOneColumnStayInsideTheRowToleranceWhereTheyAreTaken(
        _ reading: Presolve.Options.NearDuplicateColumns
    ) throws {
        let options = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: reading)
        let delta = 9e-11
        let range = 1100.0
        let lp = denseLP(
            rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
            rl: [0, 3 * range * delta, 3 * range], ru: [0, 3 * range * delta, 3 * range],
            c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, range, range, range, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        let halt = workspace.runPasses(stop: { false })
        try #require(halt == nil, "\(reading): a feasible problem was declared infeasible")
        let pre = workspace.assemble()
        let tolerance = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options).removalTolerance(row: 1)
        #expect(tolerance == 1e-7, "the removal tolerance of row 1 is \(tolerance)")
        let steps = Self.fixings(workspace.steps)
        var reducedPoint = [Double](repeating: 0, count: pre.columnOrigin.count)
        var keptK = 0.0
        for (position, origin) in pre.columnOrigin.enumerated() where (1...3).contains(Int(origin)) {
            reducedPoint[position] = range
            keptK += 1
        }
        for (position, origin) in pre.columnOrigin.enumerated() {
            if origin == 4 { reducedPoint[position] = 3 * range }
            if origin == 0 { reducedPoint[position] = 3 * range - range * keptK }
        }
        let x = pre.expandPrimal(reducedPoint)
        let miss = Swift.abs(Self.activity(lp, row: 1, at: x) - lp.rl[1])
        #expect(miss <= tolerance,
            "\(reading): \(steps.count) fixings into column 0 move row 1 by \(miss) together, its removal tolerance is \(tolerance)")
    }

    /// Finding B (high). A near multiple fixed through the range test comes back nonbasic
    /// at its bound with a reduced cost of the wrong sign. The proof gives the reduced cost
    /// of the fixed column a shift of `Σ y_i·r_i` (`rc_…` in `DuplicateColumns.lean`); the
    /// test bounds `|r_i|·w`, and nothing bounds `|y_i|`.
    ///
    /// Columns 0 = j (1, 1) on [0, ∞), 1 = k (1, 1 + 9e-11) on [0, 10], 2 = m (1, 0) on
    /// [0, ∞); rows `x_j + x_k + x_m = 2` and `x_j + (1 + 9e-11)·x_k = 1`; costs
    /// (1, 1 + 1e-9, c_m). j is the cheaper column (the gap of 1e-9 is outside the band of
    /// 1e-10), λ = 1, and 9e-11·10 = 9e-10 is within the row's 1e-7: k is fixed at 0. The
    /// reduced problem has one point (x_j = 1, x_m = 1), basis {j, m}, duals
    /// `y = (c_m, 1 − c_m)`, which pass through `expandDual` as they are. The reduced cost of
    /// k at its lower bound is then `1e-9 − 9e-11·(1 − c_m)`: −9.0e-7 for c_m = −1e4 and
    /// −9.0e-3 for c_m = −1e8, against a dual feasibility tolerance of 1e-7. The point is
    /// not optimal: x_k near 1 lowers the objective by that much (9e-11 of its size).
    ///
    /// What should hold (as `dominatedDuplicatesPostsolve` asks of the planted pairs, to
    /// 1e-9): the reduced cost of a column P8 fixed at a lower bound is not below minus the
    /// dual feasibility tolerance under the expanded optimal duals.
    ///
    /// (Read again on 2026-12-25, §13.17 item 106: until then the run was on options that
    /// name no reading, which were this one. The model, the premises and what is asked are
    /// as written.)
    @Test(arguments: [-1e4, -1e8])
    func aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost(costOfM: Double) throws {
        let delta = 9e-11
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
            c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0], xu: [inf, 10, inf])
        let result = try #require(Self.runInsideRange(lp), "a feasible problem was declared infeasible")
        let steps = Self.fixings(result.workspace.steps)
        #expect(steps.count == 1 && steps.first?.column == 1 && steps.first?.value == 0, "steps \(steps)")
        #expect(result.pre.columnOrigin == [0, 2] && result.pre.rowOrigin == [0, 1], "columns \(result.pre.columnOrigin)")
        // The reduced problem's optimal duals for the basis {x_j, x_m}: B^T y = c_B.
        let y0 = lp.c[2]
        let y1 = lp.c[0] - y0
        let y = result.pre.expandDual([y0, y1])
        var reducedCost = lp.c[1]
        for p in lp.a.range(ofColumn: 1) { reducedCost -= lp.a.values[p] * y[Int(lp.a.rowIndex[p])] }
        print("ReviewPRE15 finding B: c_m \(costOfM), duals \(y), reduced cost of the fixed column \(reducedCost)")
        #expect(reducedCost >= -Tolerances.default.dualFeasibility,
            "c_m \(costOfM): the column fixed at its lower bound has reduced cost \(reducedCost)")
    }
}
