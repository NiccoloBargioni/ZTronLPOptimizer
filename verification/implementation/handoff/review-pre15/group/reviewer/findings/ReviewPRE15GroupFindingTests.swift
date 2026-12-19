// Findings of the closing review of group PRE-15 (rule P8, duplicate columns: detection and
// domination). Each test fails on the code as it stands and states what should hold. The rule
// runs only where `rules` names `.duplicateColumns`.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE15GroupFindingTests {
    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])

    private static func run(_ lp: CompiledLP) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: onlyP8)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func fixings(_ steps: [Presolve.Step]) -> [(column: Int, value: Double, atUpper: Bool)] {
        steps.compactMap { step -> (column: Int, value: Double, atUpper: Bool)? in
            if case .dominatedColumn(let column, let value, let atUpper) = step { return (column, value, atUpper) }
            return nil
        }
    }

    /// Finding A (review item 3b). Each near multiple inside its range passes the residual
    /// test on its own (|r|·w = 9e-11·11 = 9.9e-10 ≤ removalTolerance = 1e-9 of row 1), and
    /// three of them are fixed into the one staying column j in one call: together they move
    /// row 1 by 2.97e-9, three times its tolerance. Columns 0 = j (1, 1, 0), 1..3 = k
    /// (1, 1 + 9e-11, 0) on [0, 11], 4 = m (−1, −1, 1). Rows: row 0 = 0, row 1 = 33·9e-11,
    /// row 2: x_m = 33. Costs (0, 1, 1, 1, 0): j cheaper, λ = 1, k fixed at 0.
    /// The only point of the problem: x_j = 0, x_k = 11 each, x_m = 33 (to 1e-9 every point
    /// has Σx_k ≥ 21.9). With the k columns at 0 the reduced problem forces x_j = x_m = 33
    /// and misses row 1 by 2.97e-9.
    ///
    /// What should hold: the fixings of one call do not, together, move a row by more than
    /// its removal tolerance: the presolve keeps a point of the reduced problem whose
    /// expansion meets every row of the original to 1e-9 (here: at most one of the three is
    /// fixed). Measured on the code: three fixings, the expanded point misses row 1 by
    /// 2.97e-9.
    @Test func severalNearMultiplesIntoOneColumnStayInsideTheRowTolerance() throws {
        let delta = 9e-11
        let lp = denseLP(
            rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
            rl: [0, 33 * delta, 33], ru: [0, 33 * delta, 33],
            c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, 11, 11, 11, inf])
        // The problem is feasible: its point meets every row to 1e-15.
        let point = [0.0, 11, 11, 11, 33]
        for i in 0..<3 {
            var activity = 0.0
            for j in 0..<5 {
                for p in lp.a.range(ofColumn: j) where Int(lp.a.rowIndex[p]) == i { activity += lp.a.values[p] * point[j] }
            }
            #expect(Swift.abs(activity - lp.rl[i]) <= 1e-12, "row \(i): \(activity) against \(lp.rl[i])")
        }
        let result = try #require(Self.run(lp), "a feasible problem was declared infeasible")
        let steps = Self.fixings(result.workspace.steps)
        print("Finding A: \(steps.count) fixings \(steps); reduced columns \(result.pre.columnOrigin)")
        // The reduced problem's only point: x_m = 33 (row 2), x_j = 33 − Σ kept x_k (row 0);
        // the kept k columns at 11 (their best for row 1). Expanded, the miss of row 1.
        var reducedPoint = [Double](repeating: 0, count: result.pre.columnOrigin.count)
        var keptK = 0
        for (position, origin) in result.pre.columnOrigin.enumerated() where (1...3).contains(Int(origin)) {
            reducedPoint[position] = 11
            keptK += 1
        }
        for (position, origin) in result.pre.columnOrigin.enumerated() {
            if origin == 4 { reducedPoint[position] = 33 }
            if origin == 0 { reducedPoint[position] = 33 - 11 * Double(keptK) }
        }
        let x = result.pre.expandPrimal(reducedPoint)
        var activity = 0.0
        for j in 0..<5 {
            for p in lp.a.range(ofColumn: j) where lp.a.rowIndex[p] == 1 { activity += lp.a.values[p] * x[j] }
        }
        let miss = Swift.abs(activity - lp.rl[1])
        print("Finding A: expanded point \(x), row 1 missed by \(miss)")
        #expect(miss <= 1e-9, "the fixings of one call move row 1 by \(miss) together (\(steps.count) fixings into column 0)")
    }

    /// Finding B (review item 3c). A near multiple fixed through the range test comes back
    /// nonbasic at its bound with a reduced cost of the wrong sign: Lean statement 6's shift
    /// Σ y_i·r_i, with y large, is far beyond the cost band. Columns 0 = j (1, 1) on [0, ∞),
    /// 1 = k (1, 1 + 9e-11) on [0, 10], 2 = m (1, 0) on [0, ∞); rows x_j + x_k + x_m = 2 and
    /// x_j + (1 + 9e-11)·x_k = 1; costs (1, 1 + 1e-9, −1e4). j cheaper (gap 1e-9 against a
    /// band of 1e-10), λ = 1, residual 9e-11 in row 1, 9e-11·10 = 9e-10 ≤ 1e-9: k fixed at 0.
    /// The reduced problem has one point (x_j = 1, x_m = 1), basis {j, m}, duals
    /// y = (−1e4, 10001), which are its optimal duals. Expanded (no dual step), the reduced
    /// cost of k is c_k − (y_0 + (1 + 9e-11)·y_1) = −9.0e-7 at its lower bound: the point
    /// is not optimal in the original (moving x_k to 1/(1 + 9e-11) lowers the objective by
    /// 9.0e-7, from −9999).
    ///
    /// What should hold (as `dominatedDuplicatesPostsolve` asks of the planted pairs): the
    /// reduced cost of a column P8 fixed at a lower bound is at least −1e-9 under the
    /// expanded optimal duals.
    @Test func aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost() throws {
        let delta = 9e-11
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1],
            c: [1, 1 + 1e-9, -1e4], xl: [0, 0, 0], xu: [inf, 10, inf])
        let result = try #require(Self.run(lp), "a feasible problem was declared infeasible")
        let steps = Self.fixings(result.workspace.steps)
        #expect(steps.count == 1 && steps.first?.column == 1 && steps.first?.value == 0, "steps \(steps)")
        #expect(result.pre.columnOrigin == [0, 2] && result.pre.rowOrigin == [0, 1], "columns \(result.pre.columnOrigin)")
        // The reduced problem's optimal duals for the basis {x_j, x_m}: B^T y = c_B.
        let y0 = lp.c[2]
        let y1 = lp.c[0] - y0
        let y = result.pre.expandDual([y0, y1])
        var reducedCost = lp.c[1]
        for p in lp.a.range(ofColumn: 1) { reducedCost -= lp.a.values[p] * y[Int(lp.a.rowIndex[p])] }
        print("Finding B: duals \(y), reduced cost of the fixed column \(reducedCost)")
        #expect(reducedCost >= -1e-9, "the fixed column at its lower bound has reduced cost \(reducedCost)")
    }
}
