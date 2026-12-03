// The enumeration oracle of the test strategy (SPECIFICATION-v0.2 §10).
//
// A small pure-integer model has few enough points to list them all. What a cut, a presolve
// or a propagation claims about such a model is then checked against the list: nothing here
// is clever, so that nothing here needs an oracle of its own. It computes its own row
// activities and its own violations, so that it shares nothing with the package's checker
// (`CompiledLP.maxViolation(at:)`) either.

import ZTronLPCore

/// Every integer point of a small, bounded, pure-integer model, by brute force.
public enum IntegerEnumeration {
    /// How far a point may violate a column bound, and — relative to the size of the row —
    /// a row, and still count as feasible.
    ///
    /// It protects the list from rounding: a bound written as 2.9999999999 means 3, and a
    /// row activity summed in floating point is off by a few units in its last place. On a
    /// model whose coefficients and bounds are all integers, with `Σ_j |a_ij·x_j|` below 2⁵³
    /// in every row, the activities are exact and a violation is 0 or at least 1; the
    /// tolerance then decides nothing as long as the row's allowance stays below 1, which is
    /// while `Σ_j |a_ij·x_j|` and the row's bounds are below 1e9. On other data a violation
    /// can be any size, and one below the allowance is taken for rounding.
    public static let feasibilityTolerance = 1e-9

    /// 2⁵³: up to this magnitude every integer is a `Double`. Beyond it `Double(k)` rounds, so
    /// a list of points would repeat one integer and miss another; such a box is refused.
    private static let largestExactInteger = 9_007_199_254_740_992.0

    /// The integer values each column may take: column j runs over `lower[j]`,
    /// `lower[j] + 1`, …, `count[j]` values in all (none when its bounds cross).
    ///
    /// The values of a column are the integers of
    /// `[xl_j − feasibilityTolerance, xu_j + feasibilityTolerance]`: an integer within the
    /// tolerance of a bound is in the box, and the feasibility check of each point decides.
    ///
    /// `nil` when a column is continuous, or when a bound is infinite, NaN or beyond 2⁵³ in
    /// magnitude.
    private static func box(of lp: CompiledLP) -> (lower: [Int], count: [Int])? {
        let isInteger = lp.integerMask()
        var lower: [Int] = []
        var count: [Int] = []
        for j in 0..<lp.n {
            guard isInteger[j], lp.xl[j].isFinite, lp.xu[j].isFinite else { return nil }
            guard abs(lp.xl[j]) <= largestExactInteger, abs(lp.xu[j]) <= largestExactInteger else { return nil }
            // Both are integers of magnitude at most 2⁵³ + 1: they fit in `Int`, and so does
            // their difference.
            let low = Int((lp.xl[j] - feasibilityTolerance).rounded(.up))
            let high = Int((lp.xu[j] + feasibilityTolerance).rounded(.down))
            lower.append(low)
            count.append(high < low ? 0 : high - low + 1)
        }
        return (lower, count)
    }

    /// The number of integer points in the box of the column bounds: the product over the
    /// columns of the number of integers in
    /// `[xl_j − feasibilityTolerance, xu_j + feasibilityTolerance]`, which is `xu_j − xl_j + 1`
    /// for integral bounds.
    ///
    /// A column whose bounds cross has no value and makes the product 0. A model without
    /// columns has one point, the empty one.
    ///
    /// - Returns: `nil` when the box cannot be enumerated: a column is continuous, a bound is
    ///   infinite (or NaN) or beyond 2⁵³ in magnitude, or the product overflows `Int`.
    public static func boxSize(of lp: CompiledLP) -> Int? {
        guard let box = box(of: lp) else { return nil }
        if box.count.contains(0) { return 0 }
        var size = 1
        for values in box.count {
            let (product, overflows) = size.multipliedReportingOverflow(by: values)
            if overflows { return nil }
            size = product
        }
        return size
    }

    /// True when `point` violates no column bound by more than `feasibilityTolerance` and no
    /// row i by more than `feasibilityTolerance · max(1, Σ_j |a_ij·x_j|, |the bound tested|)`.
    ///
    /// Every test is written as "the violation is at most the allowance", so that a NaN — in
    /// a coefficient, an activity or a bound — fails it: a comparison with NaN establishes
    /// nothing. A row whose activity is not finite admits no point. An infinite row bound on
    /// the side that cannot be violated (`rl = −∞`, `ru = +∞`) is not tested; on the other
    /// side no point satisfies it.
    private static func isFeasible(_ point: [Double], in lp: CompiledLP) -> Bool {
        for j in 0..<lp.n {
            guard lp.xl[j] - point[j] <= feasibilityTolerance else { return false }
            guard point[j] - lp.xu[j] <= feasibilityTolerance else { return false }
        }
        // One pass over the columns in order: activity[i] = Σ_j a_ij·x_j, and
        // magnitude[i] = Σ_j |a_ij·x_j|, the size the rounding of that sum scales with.
        var activity = [Double](repeating: 0, count: lp.m)
        var magnitude = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let term = lp.a.values[k] * point[j]
                activity[Int(lp.a.rowIndex[k])] += term
                magnitude[Int(lp.a.rowIndex[k])] += abs(term)
            }
        }
        for i in 0..<lp.m {
            guard magnitude[i].isFinite else { return false }
            if lp.rl[i] != -.infinity {
                guard lp.rl[i].isFinite else { return false }
                let allowance = feasibilityTolerance * max(1, magnitude[i], abs(lp.rl[i]))
                guard lp.rl[i] - activity[i] <= allowance else { return false }
            }
            if lp.ru[i] != .infinity {
                guard lp.ru[i].isFinite else { return false }
                let allowance = feasibilityTolerance * max(1, magnitude[i], abs(lp.ru[i]))
                guard activity[i] - lp.ru[i] <= allowance else { return false }
            }
        }
        return true
    }

    /// The feasible points of a pure-integer model: every integer point of the box that
    /// violates no column bound by more than `feasibilityTolerance` and no row i by more than
    /// `feasibilityTolerance · max(1, Σ_j |a_ij·x_j|, |the row's bound it is tested against|)`.
    ///
    /// The points are listed in lexicographic order: an odometer over the box that starts at
    /// the lower bounds and turns the last column fastest. The list is empty when the model
    /// is infeasible.
    ///
    /// - Returns: `nil` means "no list": `boxSize(of:)` is `nil`, or it is above `limit`.
    ///   That is a refusal, not a claim of infeasibility; an infeasible model that was
    ///   enumerated gives an empty list.
    public static func feasiblePoints(of lp: CompiledLP, limit: Int = 200_000) -> [[Double]]? {
        guard let box = box(of: lp), let size = boxSize(of: lp), size <= limit else { return nil }
        var points: [[Double]] = []
        if size == 0 { return points }
        // digit[j] counts the steps of column j above its lower bound.
        var digit = [Int](repeating: 0, count: lp.n)
        for _ in 0..<size {
            let point = (0..<lp.n).map { Double(box.lower[$0] + digit[$0]) }
            if isFeasible(point, in: lp) { points.append(point) }
            // Advance: the last column that can still step does, and those after it restart.
            var j = lp.n - 1
            while j >= 0 && digit[j] == box.count[j] - 1 {
                digit[j] = 0
                j -= 1
            }
            if j >= 0 { digit[j] += 1 }
        }
        return points
    }

    /// The optimum of a pure-integer model by enumeration: the best `CompiledLP.objective(at:)`
    /// over `feasiblePoints(of:limit:)` — the largest for a maximization model, the smallest
    /// for a minimization model — and the point that has it. The objective is in the model's
    /// own sense and includes its constant; among points of equal objective the first one
    /// listed is returned. `limit` is that of `feasiblePoints(of:limit:)`, passed through.
    ///
    /// - Returns: `nil` means "no list or no point": `feasiblePoints(of:limit:)` is `nil`
    ///   (the model is not pure integer and bounded, or its box is above `limit`), or it is
    ///   empty (the model is infeasible). A caller who must tell the two apart asks
    ///   `feasiblePoints(of:limit:)`.
    public static func optimum(
        of lp: CompiledLP, limit: Int = 200_000
    ) -> (objective: Double, point: [Double])? {
        guard let points = feasiblePoints(of: lp, limit: limit) else { return nil }
        var best: (objective: Double, point: [Double])?
        for point in points {
            let objective = lp.objective(at: point)
            guard let incumbent = best else {
                best = (objective, point)
                continue
            }
            let improves = lp.sense == .maximize ? objective > incumbent.objective : objective < incumbent.objective
            if improves { best = (objective, point) }
        }
        return best
    }
}
