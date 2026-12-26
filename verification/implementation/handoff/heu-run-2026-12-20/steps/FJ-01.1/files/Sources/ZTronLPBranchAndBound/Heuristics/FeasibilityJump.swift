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
        _ = (seed, run)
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
