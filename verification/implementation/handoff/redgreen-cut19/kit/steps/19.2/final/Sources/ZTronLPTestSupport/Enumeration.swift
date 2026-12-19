// The enumeration oracle of the test strategy (SPECIFICATION-v0.2 §10).
//
// A small pure-integer model has few enough points to list them all. What a cut, a presolve
// or a propagation claims about such a model is then checked against the list: nothing here
// is clever, so that nothing here needs an oracle of its own. It computes its own row
// activities and its own violations, so that it shares nothing with the package's checker
// (`CompiledLP.maxViolation(at:)`) either.
//
// A small mixed model has few enough integer assignments to list those (§6.10, CUT-19): the
// continuous columns of each are left to an LP solver that the caller hands in as a closure,
// so that this target imports no engine. That part does rest on something else: the solver's
// answers are taken as they come.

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

    // MARK: Mixed models (CUT-19, §6.10)

    /// The integer columns of a model, in ascending order, with the values each may take and
    /// the number of assignments, `size`: the product of the counts, 1 for a model without
    /// integer columns (the empty assignment) and 0 when an integer column has no value.
    ///
    /// The values of an integer column are those `box(of:)` gives a column of a pure-integer
    /// model: the integers of `[xl_j − feasibilityTolerance, xu_j + feasibilityTolerance]`. The
    /// continuous columns are not looked at.
    ///
    /// `nil` when an integer column has a bound that is infinite, NaN or beyond 2⁵³ in
    /// magnitude, when the product overflows `Int`, or when it is above `limit`.
    private static func integerBox(
        of lp: CompiledLP, limit: Int
    ) -> (columns: [Int], lower: [Int], count: [Int], size: Int)? {
        let isInteger = lp.integerMask()
        var columns: [Int] = []
        var lower: [Int] = []
        var count: [Int] = []
        for j in 0..<lp.n where isInteger[j] {
            guard lp.xl[j].isFinite, lp.xu[j].isFinite else { return nil }
            guard abs(lp.xl[j]) <= largestExactInteger, abs(lp.xu[j]) <= largestExactInteger else { return nil }
            let low = Int((lp.xl[j] - feasibilityTolerance).rounded(.up))
            let high = Int((lp.xu[j] + feasibilityTolerance).rounded(.down))
            columns.append(j)
            lower.append(low)
            count.append(high < low ? 0 : high - low + 1)
        }
        if count.contains(0) { return (columns, lower, count, 0) }
        var size = 1
        for values in count {
            let (product, overflows) = size.multipliedReportingOverflow(by: values)
            if overflows { return nil }
            size = product
        }
        return size <= limit ? (columns, lower, count, size) : nil
    }

    /// The next assignment of the odometer: the last position that can still step does, and
    /// those after it restart at 0. After the last assignment every position is 0 again.
    private static func advance(_ digit: inout [Int], over count: [Int]) {
        var p = digit.count - 1
        while p >= 0 && digit[p] == count[p] - 1 {
            digit[p] = 0
            p -= 1
        }
        if p >= 0 { digit[p] += 1 }
    }

    /// The optimum of a small mixed model by enumeration of its integer columns: for every
    /// integer assignment the LP over the continuous columns is solved by `solve`, and the best
    /// of those optima is returned — the largest for a maximization model, the smallest for a
    /// minimization model — with the point that has it.
    ///
    /// **The assignments** are listed by an odometer over the integer columns, in ascending
    /// order of column, the last one turning fastest; an integer column runs over the integers
    /// of `[xl_j − feasibilityTolerance, xu_j + feasibilityTolerance]`, as in
    /// `feasiblePoints(of:limit:)`. A model without integer columns has one assignment, the
    /// empty one: its LP is the model.
    ///
    /// **The LP of an assignment** is the model with each integer column fixed at its value
    /// (`withColumnBounds`, both bounds at the value: a value within the tolerance of a bound
    /// moves that bound by as much) and no integer column left (`relaxed()`); `solve` is
    /// called once for each, in the order of the list, and nothing else is asked of it.
    /// - `.infeasible`: the assignment has no point.
    /// - `.optimal` with a point of `lp.n` values: the assignment's optimum. Its objective is
    ///   `lp.objective(at:)` of that point, in the model's own sense and with its constant; the
    ///   solver's own figure is not read. The point is the solver's, as it came.
    /// - anything else (unbounded, stopped, a numerical failure, an optimal answer without a
    ///   point or with an objective that is not finite): no optimum is established, and the
    ///   answer is `nil` at once.
    /// Among assignments of equal objective the first one listed is returned.
    ///
    /// **What it rests on.** That `solve` answers each LP truly: whether an assignment is
    /// feasible is the solver's judgement, with the solver's tolerances, not
    /// `feasibilityTolerance`. Given that, the best of the assignments' optima is the optimum
    /// over the assignments listed (`O3_optimum` of `verification/lean/MIRSubstitution.lean`,
    /// which is stated for a minimum: for a maximization model it is read of the negated
    /// objective, and that reading has no proof of its own). The assignments listed are the
    /// model's own and, where a bound is not an integer, those the tolerance admits beside
    /// them.
    ///
    /// - Returns: `nil` means "no optimum from here": an integer column cannot be listed (a
    ///   bound that is infinite, a NaN or beyond 2⁵³), the number of assignments overflows or
    ///   is above `limit`, an LP was answered with neither "optimal" nor "infeasible", or
    ///   with "optimal" and no point of `lp.n` values or an objective that is not finite, or
    ///   no assignment has a point (an integer column without an integer within its bounds,
    ///   or every LP infeasible: the model is infeasible, as far as `solve` says). It is a
    ///   refusal in every case but the last; this function does not tell them apart.
    /// - Throws: what `solve` throws, at once.
    public static func mixedOptimum<Analysis: SolutionAnalysis>(
        of lp: CompiledLP, limit: Int = 20_000,
        lp solve: (CompiledLP) async throws -> Analysis
    ) async rethrows -> (objective: Double, point: [Double])? {
        guard let box = integerBox(of: lp, limit: limit) else { return nil }
        let relaxation = lp.relaxed()
        var best: (objective: Double, point: [Double])?
        var digit = [Int](repeating: 0, count: box.columns.count)
        var xl = lp.xl
        var xu = lp.xu
        for _ in 0..<box.size {
            for (p, j) in box.columns.enumerated() {
                let value = Double(box.lower[p] + digit[p])
                xl[j] = value
                xu[j] = value
            }
            let analysis = try await solve(relaxation.withColumnBounds(xl: xl, xu: xu))
            switch analysis.status {
            case .infeasible:
                break
            case .optimal:
                guard let point = analysis.primal, point.count == lp.n else { return nil }
                let objective = lp.objective(at: point)
                guard objective.isFinite else { return nil }
                if let incumbent = best {
                    let improves =
                        lp.sense == .maximize ? objective > incumbent.objective : objective < incumbent.objective
                    if improves { best = (objective, point) }
                } else {
                    best = (objective, point)
                }
            default:
                return nil
            }
            advance(&digit, over: box.count)
        }
        return best
    }

    /// How far the cut `Σ_t coefficients[t]·x[columns[t]] ≥ lower` is violated on a small mixed
    /// model, at worst: for every integer assignment the LP that minimizes `a·x` over the
    /// continuous columns is solved by `solve`, and the largest `lower − minimum` over the
    /// feasible assignments is returned. The cut is valid for the model exactly when that is
    /// not positive (`O1_valid_iff` of `verification/lean/MIRSubstitution.lean`,
    /// which assumes that every feasible assignment's LP has an optimum; `O2_needs_attains`
    /// shows that the statement fails without that). An LP that has a point and no optimum is
    /// unbounded below, so the cut fails on that assignment by any amount: the `+∞` below,
    /// which is a fact about LPs and none of the theorems.
    ///
    /// **The cut** is given as `Cut` stores one (§6.2), which this target cannot name: columns
    /// in any order, a column listed more than once counting with the sum of its coefficients.
    ///
    /// **The assignments and their LPs** are those of `mixedOptimum(of:limit:lp:)`, with the
    /// objective replaced by the cut's `a` (`withObjective`; for a maximization model by `−a`,
    /// which that model maximizes). The minimum of an assignment is `a·x` at the point the
    /// solver returned, summed here over the model's columns in ascending order (not in the
    /// order the cut lists them); the solver's own figure is not read.
    /// - `.infeasible`: the assignment has no point and counts for nothing.
    /// - `.optimal` with a point of `lp.n` values: `lower − a·x` at that point.
    /// - `.unbounded`: the cut's activity has no minimum on that assignment, and the answer
    ///   is `+∞` at once.
    /// - anything else (a stopped or failed solve, "optimal" without a point of `lp.n` values,
    ///   an activity that is a NaN): no number is established, and the answer is `nil` at once.
    /// The assignments are met in the order of the list, and the first of the last two cases
    /// that is met decides: a model with an unbounded assignment and an unsettled one answers
    /// `+∞` or `nil` by which of them comes first.
    ///
    /// **What it rests on.** That `solve` answers each LP truly, as in `mixedOptimum`. The
    /// number carries the solver's tolerances, and in no fixed direction: a point that the
    /// solver admits a little outside a row or a bound gives a violation above the exact one; a
    /// point that the solver takes for optimal within its tolerance on reduced costs has an
    /// activity above the minimum, and gives a violation below the exact one by as much (with
    /// the simplex this is measured for cuts whose coefficients are at or below that
    /// tolerance, 1e-7, on columns with wide ranges; `MIRCutReviewFindingTests` has one); an
    /// assignment whose feasibility the solver judges wrongly is counted, or lost, whole.
    ///
    /// - Returns: the largest violation, which is negative when every feasible assignment has
    ///   slack. `nil` means "no number": a coefficient, the sum of the coefficients of one
    ///   column, or `lower` is infinite or a NaN; an integer column cannot be listed (a bound
    ///   that is infinite, a NaN or beyond 2⁵³); the number of assignments overflows or is
    ///   above `limit`; an LP was answered with none of the three statuses above, or with
    ///   "optimal" and no point of `lp.n` values, or with a point at which the activity is a
    ///   NaN; or no assignment is feasible. This function does not tell them apart.
    /// - Throws: what `solve` throws, at once.
    /// - Precondition: `columns.count == coefficients.count`, and every column is one of `lp`.
    public static func worstCutViolation<Analysis: SolutionAnalysis>(
        columns: [Int32], coefficients: [Double], atLeast lower: Double, on lp: CompiledLP,
        limit: Int = 20_000,
        lp solve: (CompiledLP) async throws -> Analysis
    ) async rethrows -> Double? {
        precondition(
            columns.count == coefficients.count,
            "worstCutViolation: \(columns.count) columns and \(coefficients.count) coefficients")
        precondition(
            columns.allSatisfy { 0 <= $0 && Int($0) < lp.n }, "worstCutViolation: a column is not one of the model")
        guard lower.isFinite, coefficients.allSatisfy(\.isFinite) else { return nil }
        guard let box = integerBox(of: lp, limit: limit) else { return nil }
        var a = [Double](repeating: 0, count: lp.n)
        for (t, column) in columns.enumerated() { a[Int(column)] += coefficients[t] }
        guard a.allSatisfy(\.isFinite) else { return nil }
        // `withObjective` takes the coefficients in the model's own sense: a maximization model
        // maximizes what it is given, so it is given −a.
        let minimizing = lp.withObjective(lp.sense == .maximize ? a.map { -$0 } : a).relaxed()
        var worst: Double?
        var digit = [Int](repeating: 0, count: box.columns.count)
        var xl = lp.xl
        var xu = lp.xu
        for _ in 0..<box.size {
            for (p, j) in box.columns.enumerated() {
                let value = Double(box.lower[p] + digit[p])
                xl[j] = value
                xu[j] = value
            }
            let analysis = try await solve(minimizing.withColumnBounds(xl: xl, xu: xu))
            switch analysis.status {
            case .infeasible:
                break
            case .unbounded:
                return .infinity
            case .optimal:
                guard let point = analysis.primal, point.count == lp.n else { return nil }
                var activity = 0.0
                for j in 0..<lp.n where a[j] != 0 { activity += a[j] * point[j] }
                let violation = lower - activity
                guard !violation.isNaN else { return nil }
                if let incumbent = worst {
                    if violation > incumbent { worst = violation }
                } else {
                    worst = violation
                }
            default:
                return nil
            }
            advance(&digit, over: box.count)
        }
        return worst
    }
}
