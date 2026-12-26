// Feasibility Jump (specification v0.2 §8.3): a local search for a feasible point that solves
// no LP, after Luteberget and Sartor (2023).

import ZTronLPCore

/// The state of one run of Feasibility Jump on a problem: a value for every column, inside its
/// bounds and integral on the integer columns.
struct FeasibilityJump: Sendable {
    /// The problem the run works on.
    let lp: CompiledLP
    /// The tolerances the run measures with.
    let tolerances: Tolerances
    /// Whether column j is an integer column.
    let isInteger: [Bool]
    /// The current value of every column.
    private(set) var values: [Double]
    /// The activity a_i·x of every row at the current values.
    private(set) var activity: [Double]
    /// The weight of every row. Whoever changes a weight keeps `weightedViolation` current, or
    /// calls `refreshTotals()` afterwards.
    var weights: [Double]
    /// The rows that are violated at the current values, in no particular order.
    private(set) var violatedRows: [Int]
    /// Where row i stands in `violatedRows`; -1 when it is not violated.
    private(set) var violatedPosition: [Int]
    /// The work done so far, in stored entries of the matrix visited.
    private(set) var work: Int
    /// Σ w_i·violation_i over the rows, at the current values and weights.
    private(set) var weightedViolation: Double
    /// c·x at the current values, in the minimization form and without the constant.
    private(set) var objective: Double
    /// The weight of the objective beside the rows' violations.
    var objectiveWeight: Double
    /// What a violated row's weight grows by at the next local minimum.
    var increment: Double

    /// A run on `lp`. Each column starts at its entry of `start` moved into the column's bounds,
    /// or, when `start` is `nil` or the entry is not a finite number, at the bound nearer zero
    /// (the lower one when both are as near; 0 for a free column). The value of an integer
    /// column is then rounded to the nearest integer and moved between the integers next inside
    /// its bounds; when no integer lies between the bounds it is the one below the upper bound.
    ///
    /// - Precondition: a given `start` has one entry for each column.
    init(lp: CompiledLP, tolerances: Tolerances, seed: UInt64, run: Int, start: [Double]? = nil) {
        precondition(start == nil || start?.count == lp.n, "a start point must have one entry for each column")
        self.lp = lp
        self.tolerances = tolerances
        isInteger = lp.integerMask()
        var values = [Double](repeating: 0, count: lp.n)
        for j in 0..<lp.n {
            let lower = lp.xl[j]
            let upper = lp.xu[j]
            var value = Self.boundNearerZero(lower, upper)
            if let given = start?[j], given.isFinite { value = Swift.min(Swift.max(given, lower), upper) }
            if isInteger[j] {
                value = Swift.min(Swift.max(value.rounded(), lower.rounded(.up)), upper.rounded(.down))
            }
            values[j] = value
        }
        self.values = values
        // Row i of the matrix is column i of the transpose, its columns ascending.
        let rows = lp.aT
        var activity = [Double](repeating: 0, count: lp.m)
        for i in 0..<lp.m {
            var sum = 0.0
            for p in rows.colStart[i]..<rows.colStart[i + 1] { sum += rows.values[p] * values[Int(rows.rowIndex[p])] }
            activity[i] = sum
        }
        self.activity = activity
        weights = [Double](repeating: 1, count: lp.m)
        violatedRows = []
        violatedPosition = [Int](repeating: -1, count: lp.m)
        work = lp.nnz
        weightedViolation = 0
        objective = 0
        objectiveWeight = 0
        increment = 1
        for i in 0..<lp.m { noteViolation(row: i) }
        refreshTotals()
        _ = (seed, run)
    }

    /// Computes `weightedViolation` and `objective` anew from the values, the activities and
    /// the weights.
    mutating func refreshTotals() {
        var violation = 0.0
        for i in violatedRows { violation += weights[i] * self.violation(row: i) }
        weightedViolation = violation
        var cost = 0.0
        for j in 0..<lp.n { cost += lp.c[j] * values[j] }
        objective = cost
    }

    /// Gives column `column` the value `value` and brings the activities, the list of violated
    /// rows and the two totals up to date along the column: the activity of each of its rows
    /// changes by the entry times the change of the value, `weightedViolation` by the row's
    /// weight times the change of its violation, and `objective` by the cost times the change
    /// of the value. `work` grows by the column's stored entries. The value is taken as it is:
    /// keeping it inside the bounds, and integral on an integer column, is the caller's part.
    mutating func move(column: Int, to value: Double) {
        let delta = value - values[column]
        values[column] = value
        objective += lp.c[column] * delta
        let entries = lp.a.range(ofColumn: column)
        for p in entries {
            let row = Int(lp.a.rowIndex[p])
            let before = violation(row: row)
            activity[row] += lp.a.values[p] * delta
            weightedViolation += weights[row] * (violation(row: row) - before)
            noteViolation(row: row)
        }
        work += entries.count
    }

    /// How far the activity of row `row` is outside the row's sides at the current values:
    /// max(rl − activity, activity − ru, 0), and 0 when that is within the feasibility
    /// tolerance. A row is violated exactly when this is positive.
    func violation(row: Int) -> Double {
        let violation = Swift.max(lp.rl[row] - activity[row], activity[row] - lp.ru[row], 0)
        return violation > tolerances.primalFeasibility ? violation : 0
    }

    /// Puts row `row` into the list of violated rows when it is violated and not listed, and
    /// takes it out when it is listed and not violated, in constant time: a row taken out
    /// gives its place to the last one of the list.
    private mutating func noteViolation(row: Int) {
        let position = violatedPosition[row]
        if violation(row: row) > 0 {
            guard position < 0 else { return }
            violatedPosition[row] = violatedRows.count
            violatedRows.append(row)
        } else if position >= 0 {
            let last = violatedRows[violatedRows.count - 1]
            violatedRows[position] = last
            violatedPosition[last] = position
            violatedRows.removeLast()
            violatedPosition[row] = -1
        }
    }

    /// The finite bound of smaller magnitude, the lower one when both are as near; 0 when
    /// neither is finite.
    private static func boundNearerZero(_ lower: Double, _ upper: Double) -> Double {
        if lower.isFinite && upper.isFinite { return abs(upper) < abs(lower) ? upper : lower }
        if lower.isFinite { return lower }
        if upper.isFinite { return upper }
        return 0
    }
}
