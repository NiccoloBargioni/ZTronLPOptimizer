// Whether an interior point may be reported as a solution of the problem as given.
//
// The iteration stops on residuals that are small relative to the largest right-hand side of
// the presolved, scaled problem. That is a stopping rule, not a statement about the problem
// the caller handed in; this is the measure the strategy uses before it returns such a point
// in place of a vertex.

import ZTronLPCore

extension InteriorPoint {
    /// The largest amount by which `x` violates a column bound or a row of `problem` beyond
    /// what the tolerance and rounding explain; 0 when there is none.
    ///
    /// `problem` is the problem as given: unscaled, not presolved. A column bound may be
    /// missed by `tolerances.primalFeasibility` (absolute). A row may be missed by that much
    /// plus the rounding of its own evaluation, k·ε·Σ|a_ij·x_j| for a row of k entries: twice
    /// the classical bound for a sum of k rounded products, so a row that holds exactly is
    /// never reported, and each row has its own allowance, so a row with large terms hides
    /// nothing in a small one. A point of the wrong length, or with a value that is not
    /// finite, violates by `.infinity`.
    package func unexplainedViolation(at x: [Double], of problem: CompiledLP) -> Double {
        let n = problem.n
        let m = problem.m
        guard x.count == n, x.allSatisfy(\.isFinite) else { return .infinity }
        let tolerance = tolerances.primalFeasibility
        let a = problem.a
        var worst = 0.0
        var activity = [Double](repeating: 0, count: m)
        var magnitude = [Double](repeating: 0, count: m)
        var entries = [Double](repeating: 0, count: m)
        for j in 0..<n {
            let excess = Swift.max(problem.xl[j] - x[j], x[j] - problem.xu[j])
            if excess > tolerance { worst = Swift.max(worst, excess) }
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * x[j]
                activity[i] += term
                magnitude[i] += Swift.abs(term)
                entries[i] += 1
            }
        }
        for i in 0..<m {
            // An activity that overflowed, or a coefficient that is not a number.
            guard activity[i].isFinite else { return .infinity }
            let excess = Swift.max(problem.rl[i] - activity[i], activity[i] - problem.ru[i])
            let allowance = tolerance + entries[i] * Double.ulpOfOne * magnitude[i]
            if excess > allowance { worst = Swift.max(worst, excess) }
        }
        return worst
    }
}
