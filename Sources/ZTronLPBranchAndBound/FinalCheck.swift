// The final check of a returned point (specification v0.2 §13.4, rows DEF-04.9 and DEF-04.10).

import ZTronLPCore

/// The check a point passes before a search strategy returns it (specification v0.2 §13.4): a
/// second look at the end, on the problem the caller handed in, whatever the search did in
/// between (a presolve, cuts, a heuristic's point, a point expanded from a reduced problem).
///
/// - The point passes when the rule that admits an incumbent admits it
///   (`IncumbentRule.admits`), and also, where that rule refuses it, when the independent
///   checker of §13.4 accepts it (`Scripts/miplib/check_solution.py`): no bound and no row
///   missed by more than 1e-6 · max(1, |side|), no integer column more than 1e-6 from a whole
///   number (`isAcceptedByTheChecker(_:on:)`).
/// - The objective passes when it is the problem's objective at the point, summed again with
///   compensated summation, to one part in a billion
///   (`BranchAndBoundConstants.finalCheckObjective`), or, where the costs cancel and that is
///   more, to what the rounding of a plain sum explains (`plainSumRounding(of:at:)`).
///
/// The search itself takes no such point where a row of integer columns alone refuses it, or one
/// with continuous columns too that no values of these bring back to its side
/// (`isTakenByTheSearch(_:on:feasibility:)`): with whole values nothing of what follows is an
/// error of the point. This check is the defense at the end, wider on purpose.
///
/// This is wider than the letter of row DEF-04.9, which has only the first half of each. That
/// refused correct answers (the review of the row, findings 1 to 3). An engine meets the rows
/// of the problem it solves, a scaled copy or one with a presolve's bounds, within its
/// tolerance; on the problem as given the same point can miss a row with the side 46,230 by
/// 8e-5, which the rule for incumbents refuses and the checker, with 0.046, does not. And a
/// reported objective is a plain sum: with costs of 1e7 that cancel it is 1.04e-9 away from
/// the objective 0.37 of its own point.
///
/// What the check does not see: a point that is feasible and not optimal, a bound that is
/// wrong, an answer without a point, a row of large terms missed within the first rule's
/// allowance for rounding, 2.2e-12 of the size of the terms (0.02 beside terms of 1e10), which
/// the checker can reject, and a point that is whole units beyond a side of 1e7 in whole
/// numbers, which the checker accepts. What it lets through it does not hide: the record's `violation`
/// states by how much the returned point misses a bound and a row, and an answer whose point
/// only the first rule passes carries the event `.pointRulesDisagreed` and its warning, with
/// the row, the miss and the checker's limit there.
package enum FinalCheck {
    /// The message of the status that replaces an answer whose point the check refused.
    package static let failure = "the returned point failed its final check"

    /// Fault hook (package; row DEF-04.9), a task-local value: inside
    /// `FinalCheck.finalCheckFault.withValue(true) { … }` a `BranchAndBound` search moves the
    /// value of the first integer column of the point it is about to return by 0.5 before the
    /// check, so the check has a point to refuse. A search inside that search (the one for a
    /// point behind an unbounded root) is in the same task and has the fault too. `false`
    /// everywhere else: no caller sets it. A constant that holds the task-local key, read with
    /// `get()`: the `@TaskLocal` form needs a stored `static var`, which rule C2 refuses.
    package static let finalCheckFault = TaskLocal<Bool>(wrappedValue: false)

    /// `point` as the fault hook leaves it: with the hook on and an integer column in
    /// `problem`, the value of the first one moved up by 0.5; else `point` itself.
    package static func faulted(_ point: [Double], on problem: CompiledLP) -> [Double] {
        guard finalCheckFault.get(), let column = problem.integerColumns.first, Int(column) < point.count else {
            return point
        }
        var moved = point
        moved[Int(column)] += 0.5
        return moved
    }

    /// The objective of `problem` at `point` in the model's own sense, `c·x + c₀`: the rounded
    /// products summed by Neumaier's compensated summation (the sum, and beside it the sum of
    /// what each addition rounded away, taken from the larger of the two operands). On costs
    /// 1e16, 1, −1e16 at (1, 1, 1) it gives 1, where the plain loop of
    /// `CompiledLP.objective(at:)` gives 0. `point` has `problem.n` values.
    package static func objective(of problem: CompiledLP, at point: [Double]) -> Double {
        var sum = problem.c0
        var compensation = 0.0
        for j in 0..<problem.n {
            let term = problem.c[j] * point[j]
            let next = sum + term
            if Swift.abs(sum) >= Swift.abs(term) {
                compensation += (sum - next) + term
            } else {
                compensation += (term - next) + sum
            }
            sum = next
        }
        return problem.reportedObjective(sum + compensation)
    }

    /// Whether the independent checker of specification v0.2 §13.4
    /// (`Scripts/miplib/check_solution.py`) accepts `point` on `problem`: every integer column
    /// within 1e-6 of a whole number, and every column and every row's activity outside a bound
    /// `b` by at most 1e-6 · max(1, |b|).
    ///
    /// The checker computes in fractions and this in doubles, so what is asked here is
    /// stricter, by what rounding can do: the limit is 0.999999e-6
    /// (`BranchAndBoundConstants.finalCheckAcceptance`), and a row's miss, measured with the
    /// compensated activity that the record's `violation` is measured with, is taken larger by
    /// ((t + 1) · 2⁻⁵²)² times the size of its t terms, which is more than that activity can be
    /// wrong by. A point accepted here is one the checker accepts. A point the checker accepts
    /// is refused here only within a few millionths of its limit, as long as no tight row has
    /// terms of 1e17 times its side (for 10 terms; 1e13 times for 1,000), where that second
    /// part takes over (`verification/lean/FinalCheckAcceptance.lean`, `margin_covers_the_sum`,
    /// `accepted_lower`, `accepted_upper`, `room_is_enough_lower`, `room_is_enough_upper`).
    ///
    /// `false` as well for a point of another length, a value that is not finite, a bound that
    /// is NaN or an infinity on the wrong side, and a row with a side whose activity overflows.
    static func isAcceptedByTheChecker(_ point: [Double], on problem: CompiledLP) -> Bool {
        guard point.count == problem.n, point.allSatisfy(\.isFinite) else { return false }
        let tolerance = BranchAndBoundConstants.finalCheckAcceptance
        for column in problem.integerColumns {
            // The difference is exact: a double and the whole number nearest to it.
            let value = point[Int(column)]
            guard Swift.abs(value - value.rounded()) <= tolerance else { return false }
        }
        // Every comparison is false for NaN.
        func holds(_ value: Double, _ lower: Double, _ upper: Double, margin: Double) -> Bool {
            func within(_ miss: Double, _ side: Double) -> Bool {
                side.isFinite && value.isFinite && miss + margin <= tolerance * Swift.max(1, Swift.abs(side))
            }
            return (lower == -.infinity || within(lower - value, lower))
                && (upper == .infinity || within(value - upper, upper))
        }
        for j in 0..<problem.n {
            guard holds(point[j], problem.xl[j], problem.xu[j], margin: 0) else { return false }
        }
        let activity = problem.compensatedRowActivity(at: point)
        let size = problem.rowTermMagnitudes(at: point)
        for i in 0..<problem.m {
            let terms = problem.aT.colStart[i + 1] - problem.aT.colStart[i]
            let units = Double(terms + 1) * Double.ulpOfOne
            guard holds(activity[i], problem.rl[i], problem.ru[i], margin: units * units * size[i]) else { return false }
        }
        return true
    }

    /// Whether the search takes `point` on `problem` where the rule for incumbents refuses it: the
    /// checker of §13.4 accepts it (`isAcceptedByTheChecker`), no row of integer columns alone
    /// refuses it by the rule for incumbents, and no row with continuous columns too has whole values that these
    /// cannot complete (`IncumbentRule.refusingIntegerRows` for both).
    ///
    /// The checker's allowance, 1e-6 of a side, stands for what an engine's scaled copy of a row can
    /// miss it by, and an engine computed the values of the continuous columns there. In a row
    /// without one the point stands for whole values and its activity is known: 330000025 is beyond
    /// the side 330000024 by a unit of the model, where the checker allows 330
    /// (`verification/lean/WholeRows.lean`, `the_checkers_allowance_is_no_account_of_a_whole_point`).
    /// Such a point is worth more than the optimum, and was the answer. In a row that has a continuous column the
    /// allowance is for that column's value, and stands only where some value of it would hold the row
    /// (`verification/lean/MixedRows.lean`, `no_completion_no_point`).
    static func isTakenByTheSearch(_ point: [Double], on problem: CompiledLP, feasibility: Double) -> Bool {
        isAcceptedByTheChecker(point, on: problem)
            && IncumbentRule.refusingIntegerRows(of: problem, at: point, feasibility: feasibility).isEmpty
    }

    /// `problem` with every side moved outward by what `isTakenByTheSearch` lets a value miss it:
    /// every point with whole integers that is taken there is a point of this one, and its objective
    /// is the same. For a column and for a row with a continuous column that is the checker's
    /// allowance (`verification/lean/WiderRule.lean`, `accepted_iff_in_the_widened`); for a row of
    /// integer columns alone it is the most that the rule for incumbents allows a point there, over
    /// the columns as they are moved (`IntegerRow.mostAllowed`; `verification/lean/WholeRows.lean`,
    /// `taken_is_in_the_moved_row`), and the checker's allowance where that is less. So a bound of
    /// this one holds for all of them (`the_bound_of_the_moved_problem_holds`), which a bound of
    /// `problem` does not: that is one for the points that meet the sides as they are
    /// (`the_optimum_as_written_bounds_no_accepted_point`).
    ///
    /// `feasibility` is the tolerance of the rule for incumbents, `modelRows` how many rows, from
    /// the first, are read so (`IncumbentRule.admits`).
    static func widened(
        _ problem: CompiledLP, feasibility: Double = Tolerances.default.primalFeasibility, modelRows: Int = .max
    ) -> CompiledLP {
        func allowed(_ side: Double) -> Double {
            BranchAndBoundConstants.finalCheckAcceptance * Swift.max(1, Swift.abs(side))
        }
        func moved(_ sides: [Double], _ direction: Double) -> [Double] {
            sides.map { $0.isFinite ? $0 + direction * allowed($0) : $0 }
        }
        let (xl, xu) = (moved(problem.xl, -1), moved(problem.xu, 1))
        var (rl, ru) = (moved(problem.rl, -1), moved(problem.ru, 1))
        if problem.hasIntegerColumns {
            let isInteger = problem.integerMask()
            for i in 0..<Swift.min(problem.m, modelRows) {
                guard let row = IntegerRow(i, of: problem, isInteger: isInteger) else { continue }
                let most = row.mostAllowed(on: problem, lower: xl, upper: xu, feasibility: feasibility)
                let (lower, upper) = (problem.rl[i], problem.ru[i])
                if lower.isFinite { rl[i] = lower - Swift.min(allowed(lower), most) }
                if upper.isFinite { ru[i] = upper + Swift.min(allowed(upper), most) }
            }
        }
        return CompiledLP(
            a: problem.a, c: problem.c, c0: problem.c0, sense: problem.sense, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: problem.integerColumns, names: problem.names, scaling: problem.scaling,
            transpose: problem.aT)
    }

    /// Whether `ray` proves that `isTakenByTheSearch` takes no point of `problem`: a certificate of the
    /// problem with every side moved outward by what that lets a value miss it (`widened`, with
    /// its `feasibility` and `modelRows`). One of `problem` as it is says only that no point meets
    /// the sides as they are: where it holds by less than those misses come to, there may be a point
    /// that is taken (`verification/lean/WiderRule.lean`, `an_empty_leaf_holds_an_accepted_point`).
    /// `false` without a ray. O(nonzeros + m + n).
    static func provesNoAcceptedPoint(
        _ ray: [Double]?, on problem: CompiledLP, feasibility: Double = Tolerances.default.primalFeasibility,
        modelRows: Int = .max
    ) -> Bool {
        guard let ray else { return false }
        return widened(problem, feasibility: feasibility, modelRows: modelRows).farkasCheck(ray).certifies
    }

    /// A bound or a row that a point misses, by how much, and what the two rules that judge a
    /// point allow there: what a record says of a point that only one of them passes.
    struct Miss: Sendable {
        /// "row r3" or "column x1".
        var place: String
        var miss: Double
        /// `IncumbentRule.admits`: its tolerance and its allowance for rounding, in a row of integer
        /// columns alone the narrower one (`IntegerRow.allowance`).
        var incumbents: Double
        /// The independent checker of §13.4: 1e-6 · max(1, |side|).
        var checker: Double

        var text: String {
            "\(place) is missed by \(miss); the rule for incumbents allows \(incumbents) there, the checker of §13.4 \(checker)"
        }
    }

    /// Of the bounds and rows of `problem` that `point` misses, the one it misses by the most
    /// times what `rule` allows there; `nil` where it misses none. A row's activity is the
    /// compensated one, as in the record's `violation`. `feasibility` is the tolerance of
    /// `IncumbentRule.admits`; `point` has `problem.n` finite values.
    static func furthestMiss(
        of point: [Double], on problem: CompiledLP, feasibility: Double, by rule: (Miss) -> Double
    ) -> Miss? {
        var furthest: Miss?
        func see(_ value: Double, _ lower: Double, _ upper: Double, place: () -> String, incumbents: (Double) -> Double) {
            for (side, miss) in [(lower, lower - value), (upper, value - upper)] where side.isFinite && miss > 0 {
                let found = Miss(
                    place: place(), miss: miss, incumbents: incumbents(side),
                    checker: BranchAndBoundConstants.checkerTolerance * Swift.max(1, Swift.abs(side)))
                if let held = furthest, miss / rule(found) <= held.miss / rule(held) { continue }
                furthest = found
            }
        }
        for j in 0..<problem.n {
            see(point[j], problem.xl[j], problem.xu[j], place: { "column \(problem.names.column(j))" }) {
                feasibility + IncumbentRule.roundoff * Swift.abs($0)
            }
        }
        let activity = problem.compensatedRowActivity(at: point)
        let size = problem.rowTermMagnitudes(at: point)
        let isInteger = problem.integerMask()
        for i in 0..<problem.m {
            see(activity[i], problem.rl[i], problem.ru[i], place: { "row \(problem.names.row(i))" }) { _ in
                if let row = IntegerRow(i, of: problem, isInteger: isInteger) {
                    return row.allowance(on: problem, activity: activity[i], size: size[i], feasibility: feasibility)
                }
                let entries = problem.aT.colStart[i]..<problem.aT.colStart[i + 1]
                let largest = entries.reduce(0) { Swift.max($0, Swift.abs(problem.aT.values[$1])) }
                return feasibility * (largest > 0 ? Swift.min(1, largest) : 1) + IncumbentRule.roundoff * size[i]
            }
        }
        return furthest
    }

    /// Whether `value` lies below `objective` by more than the checker of §13.4 lets two objectives
    /// of one answer differ: 1e-6 · max(1, |objective|).
    static func isBelow(_ value: Double, _ objective: Double) -> Bool {
        objective - value > BranchAndBoundConstants.checkerTolerance * Swift.max(1, Swift.abs(objective))
    }

    /// What rounding explains between an objective summed in the plain way and
    /// `objective(of:at:)`, at the same point: (n + 4) · 2⁻⁵³ · (|c₀| + Σ |c_j·x_j|), for `n`
    /// columns.
    ///
    /// A plain sum of n products and a constant is off by at most γ_(n+1) times the sum of the
    /// sizes of its terms, in whatever order it is taken; γ_k = k·u / (1 − k·u) and u = 2⁻⁵³
    /// (Higham, Accuracy and Stability of Numerical Algorithms, §3.1 and §4.2). The 3 units
    /// above that are for the compensated sum on the other side and for this product itself
    /// (`verification/lean/FinalCheckAcceptance.lean`, `plain_sum_is_never_refused`, for fewer
    /// than 2²⁵ columns). 0 where the sizes overflow: nothing is explained then.
    static func plainSumRounding(of problem: CompiledLP, at point: [Double]) -> Double {
        var size = Swift.abs(problem.c0)
        for j in 0..<problem.n { size += Swift.abs(problem.c[j] * point[j]) }
        let units = Double(problem.n) + BranchAndBoundConstants.finalCheckObjectiveUnits
        let rounding = units * (Double.ulpOfOne / 2) * size
        return rounding.isFinite ? rounding : 0
    }

    /// Why the check refuses `point` as the point of an answer that reports `objective`, in
    /// one line; `nil` where the point passes.
    ///
    /// - The point is admitted on `problem` by `IncumbentRule.admits` at `feasibility` (as
    ///   many values as columns, all finite, integer columns exactly integral, bounds and rows
    ///   met within the tolerance and the rule's allowance for rounding, the same one in every
    ///   row), or it is within the tolerances of the independent checker
    ///   (`isAcceptedByTheChecker(_:on:)`), which are fixed and do not follow `feasibility`.
    ///   This is wider than what the search takes (`isTakenByTheSearch(_:on:feasibility:)`).
    /// - With an `objective` (an answer `.unbounded` has a point and none): it is finite and
    ///   differs from `objective(of:at:)` by at most 1e-9 · max(1, |objective|), relative to
    ///   the reported value and absolute below 1, or by at most `plainSumRounding(of:at:)`.
    package static func refusal(
        of point: [Double], objective: Double?, on problem: CompiledLP, feasibility: Double
    ) -> String? {
        guard IncumbentRule.admits(point, on: problem, feasibility: feasibility, modelRows: 0)
            || isAcceptedByTheChecker(point, on: problem)
        else {
            return "the point is not admitted on the problem as given"
        }
        guard let objective else { return nil }
        let recomputed = Self.objective(of: problem, at: point)
        let difference = Swift.abs(recomputed - objective)
        guard objective.isFinite,
            difference <= BranchAndBoundConstants.finalCheckObjective * Swift.max(1, Swift.abs(objective))
                || difference <= plainSumRounding(of: problem, at: point)
        else {
            return "the objective at the point is \(recomputed), the answer reports \(objective)"
        }
        return nil
    }
}
