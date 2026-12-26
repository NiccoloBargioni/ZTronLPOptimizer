// A penalty crash for the primal simplex: the sweeps (specification v0.2 §5.15, group CRA-01).
//
// With r_i(x) the amount by which a_iᵀx lies outside [rl_i, ru_i] (signed, 0 inside), the crash
// roughly minimizes, over the box of the column bounds,
//
//     h(x) = cᵀx + Σ_i λ_i·r_i(x) + (1 / 2μ)·Σ_i r_i(x)²
//
// by a few sweeps over the columns, and returns the point it ends on. This file is the type
// alone: nothing in the package calls it yet (the group CRA-02 hands its point to the primal
// method as a `WarmStart.primalPoint`).
//
// What is proved about it, in exact arithmetic, is in `verification/lean/PenaltyCrash.lean`;
// the comments below name the statements they rest on. Nothing is claimed about how far the
// point is from an optimal one, or from a feasible one.

import ZTronLPCore
import ZTronLPNumerics

/// The state of the crash on one LP: a point in the box of the column bounds, the row
/// activities at it, the multipliers and the penalty parameter.
struct PenaltyCrash {
    /// The problem. `lp.c` is the cost of the minimization form already: `CompiledLP` stores a
    /// maximization negated and keeps the sense only for reporting, so no sign is turned here.
    /// The objective constant `c0` is not part of h.
    let lp: CompiledLP
    /// The point, inside the box of the column bounds whenever no lower bound is above its
    /// upper bound (`start_in_box`).
    var x: [Double]
    /// The row activities A·x, kept along with `x`.
    var activity: [Double]
    /// The multipliers λ, one a row.
    var lambda: [Double]
    /// The penalty parameter μ.
    var mu: Double
    /// The column entries visited so far, as `moveColumn` counts them: the passes over a
    /// column that change `activity`, and one pass for a column that does not move.
    var work: Int
    /// h as the kept moves have left it: `value()` at the last `resetRunningValue()` plus the
    /// measured change of every move kept since, in a compensated sum. `moveColumn` takes its
    /// allowance from it, so that no move costs a pass over the rows.
    private var running = CompensatedSum()
    /// The activities of one column's rows before a step, to undo it exactly.
    private var saved: [Double]

    /// The start of §5.15: every column at its bound nearer zero, or at 0 when it has no
    /// bound; λ = 0; μ = max(1, ‖c‖∞).
    init(lp: CompiledLP) {
        self.lp = lp
        var start = [Double](repeating: 0, count: lp.n)
        var largestCost = 0.0
        for j in 0..<lp.n {
            start[j] = Self.startValue(lower: lp.xl[j], upper: lp.xu[j])
            largestCost = Swift.max(largestCost, abs(lp.c[j]))
        }
        x = start
        activity = lp.rowActivity(start)
        lambda = [Double](repeating: 0, count: lp.m)
        mu = Swift.max(1, largestCost)
        work = 0
        var longest = 0
        for j in 0..<lp.n { longest = Swift.max(longest, lp.a.count(inColumn: j)) }
        saved = [Double](repeating: 0, count: longest)
        running.add(value())
    }

    /// Where a column starts, to the letter of §5.15: with two finite bounds the one nearer
    /// zero, the lower one on a tie, also when 0 lies strictly between them; with one finite
    /// bound that bound, also when 0 is inside ([−5, ∞) starts at −5); with none, 0
    /// (`start_examples`).
    static func startValue(lower: Double, upper: Double) -> Double {
        switch (lower.isFinite, upper.isFinite) {
        case (true, true): return abs(lower) <= abs(upper) ? lower : upper
        case (true, false): return lower
        case (false, true): return upper
        case (false, false): return 0
        }
    }

    // MARK: - The penalty function (CRA-01.2)

    /// r_i: the amount by which row i's activity lies outside [rl_i, ru_i], signed:
    /// `activity − ru` above the range, `activity − rl` below it, 0 inside (`resid_zero_iff`,
    /// `resid_above`, `resid_below`). An infinite end gives no residual on its side; a row
    /// with `rl == ru` has the signed distance to its one value. The upper end is asked
    /// first, so a row whose ends are crossed reads as above its range when it is both.
    func residual(_ i: Int) -> Double {
        let value = activity[i]
        if value > lp.ru[i] { return value - lp.ru[i] }
        if value < lp.rl[i] { return value - lp.rl[i] }
        return 0
    }

    /// h at the current point, multipliers and μ: `cᵀx + Σ λ_i·r_i + (1/2μ)·Σ r_i²`, in one
    /// compensated sum (`CompensatedSum` of ZTronLPNumerics: every product and every addition
    /// keeps what it rounds away). The term of a row is `λ_i·r_i + r_i·(r_i / 2μ)`; the one
    /// division of a row rounds. It reads `activity`, not A·x: one pass over the columns and
    /// one over the rows, no pass over the matrix.
    func value() -> Double {
        var total = CompensatedSum()
        for j in 0..<lp.n { total.addProduct(lp.c[j], x[j]) }
        let twiceMu = 2 * mu
        for i in 0..<lp.m {
            let r = residual(i)
            if r == 0 { continue }
            total.addProduct(lambda[i], r)
            total.addProduct(r, r / twiceMu)
        }
        return total.value
    }

    // MARK: - One column (CRA-01.3)

    /// The step a sweep proposes for column j, as a change of `x[j]` that keeps the column in
    /// its box.
    ///
    /// Over the rows of the column whose residual is not zero, `g = c_j + Σ a_ij·(λ_i + r_i/μ)`
    /// and `H = (1/μ)·Σ a_ij²`. While every row of the column stays on the side it is on, the
    /// change of h along the column by t is exactly `g·t + H·t²/2` (`model_exact`), and `−g/H`
    /// is where that model is lowest (`newton_is_min`).
    /// - H > 0: `−g/H`, clipped to the bounds. A clipped step lies between 0 and the step
    ///   (`clip_between`), so the model does not rise along it (`clipped_newton_nonpos`).
    /// - H = 0 (no violated row in the column, or no row at all; then g = c_j,
    ///   `g_without_violated_rows`): to the finite bound the sign of c_j prefers, the lower one
    ///   for a positive cost and the upper one for a negative cost (`zero_H_against_cost`); 0
    ///   when the cost is zero or that bound is not finite, whatever the other bound is.
    ///
    /// The model is not h: a row that changes side, or a multiplier that is not zero, makes
    /// the true change another one, and it can be a rise (`example_a_raises`,
    /// `example_c_crossing_raises`, `example_c_leaving_raises`). Nothing here measures it;
    /// `moveColumn` does. A step that is not finite is returned as 0.
    func proposedStep(_ j: Int) -> Double {
        var g = lp.c[j]
        var squares = 0.0
        for p in lp.a.range(ofColumn: j) {
            let i = Int(lp.a.rowIndex[p])
            let r = residual(i)
            if r == 0 { continue }
            let entry = lp.a.values[p]
            g += entry * (lambda[i] + r / mu)
            squares += entry * entry
        }
        let curvature = squares / mu
        let step: Double
        if curvature > 0 {
            step = -g / curvature
        } else if lp.c[j] > 0, lp.xl[j].isFinite {
            step = lp.xl[j] - x[j]
        } else if lp.c[j] < 0, lp.xu[j].isFinite {
            step = lp.xu[j] - x[j]
        } else {
            return 0
        }
        let inside = clipped(step, column: j)
        return inside.isFinite ? inside : 0
    }

    /// `step` cut at the bound it would pass: a step of the same sign, no longer, that keeps
    /// the column in its box (`clip_in_box`, `clip_abs_le`). A column on the bound it would
    /// pass does not move. A NaN gives 0.
    private func clipped(_ step: Double, column j: Int) -> Double {
        if step > 0 { return Swift.min(step, Swift.max(0, lp.xu[j] - x[j])) }
        if step < 0 { return Swift.max(step, Swift.min(0, lp.xl[j] - x[j])) }
        return 0
    }

    // MARK: - A move (CRA-01.4)

    /// The rise of h, relative to 1 + |h|, up to which a move is kept.
    static let riseAllowance = SimplexConstants.penaltyCrashRiseAllowance
    /// The part of a step tried once after the whole step raised h.
    static let retryFactor = SimplexConstants.penaltyCrashRetryFactor

    /// h as the kept moves have left it; equal to `value()` but for rounding as long as `x`
    /// and `activity` are changed by `moveColumn` alone and `resetRunningValue()` follows
    /// every change of `lambda` or `mu`.
    var runningValue: Double { running.value }

    /// Reads h anew (one `value()`). To be called after `lambda`, `mu`, `x` or `activity` were
    /// set from outside `moveColumn`. Without it the next moves take their allowance from the
    /// value before the change; what they measure, the change of h itself, is not affected.
    mutating func resetRunningValue() {
        running = CompensatedSum()
        running.add(value())
    }

    /// Moves column j by its proposed step if that does not raise h, else by half of it if
    /// that does not raise h, else not at all.
    ///
    /// That h does not rise is measured, not concluded from the step's model, which is not h
    /// (see `proposedStep`): the change is summed over every row of the column, whichever
    /// side of its range the row ends on, and the cost term. A change above
    /// `riseAllowance·(1 + |h|)`, or one that is not a number, undoes the step, and the
    /// activities are put back as they were, bit for bit. h is the running value: the change
    /// alone is compared, and no move reads `value()`.
    ///
    /// `work` grows by the entries of the column once for every pass that changes `activity`:
    /// 1 pass for a step that is kept, 3 when it is undone and the half is kept, 4 when both
    /// are undone (`passes_bounds`). A column whose step is 0 counts one pass. The pass of
    /// `proposedStep`, which only reads the column for g and H, is not counted: the column is
    /// really passed over 2, 4 or 5 times (once when the step is 0).
    mutating func moveColumn(_ j: Int) {
        let step = proposedStep(j)
        if step == 0 {
            work += lp.a.count(inColumn: j)
            return
        }
        if tryStep(step, column: j) { return }
        _ = tryStep(step * Self.retryFactor, column: j)
    }

    /// Applies `step` to column j and keeps it when h did not rise by more than the
    /// allowance; otherwise restores `activity` and leaves `x[j]`. Returns whether it was kept.
    ///
    /// The column goes to `x[j] + step` held in its bounds, and what is applied to the rows
    /// and to the cost is the difference of that value and the old one, so that `activity`
    /// and the measured change belong to the value `x[j]` takes. With r and r′ a row's
    /// residual before and after, the row's part of the change is
    /// `λ·(r′ − r) + (r′² − r²)/2μ`, summed as `(r′ − r)·(λ + (r′ + r)/2μ)`.
    private mutating func tryStep(_ step: Double, column j: Int) -> Bool {
        let range = lp.a.range(ofColumn: j)
        let target = Swift.min(Swift.max(x[j] + step, lp.xl[j]), lp.xu[j])
        let moved = target - x[j]
        work += range.count
        if moved == 0 { return true }
        var change = CompensatedSum()
        change.addProduct(lp.c[j], moved)
        let twiceMu = 2 * mu
        var slot = 0
        for p in range {
            let i = Int(lp.a.rowIndex[p])
            let before = residual(i)
            saved[slot] = activity[i]
            slot += 1
            activity[i] += lp.a.values[p] * moved
            let after = residual(i)
            let difference = after - before
            if difference != 0 { change.addProduct(difference, lambda[i] + (after + before) / twiceMu) }
        }
        let rise = change.value
        if rise <= Self.riseAllowance * (1 + abs(running.value)) {
            x[j] = target
            running.add(rise)
            return true
        }
        slot = 0
        for p in range {
            activity[Int(lp.a.rowIndex[p])] = saved[slot]
            slot += 1
        }
        work += range.count
        return false
    }

    // MARK: - A sweep (CRA-01.5)

    /// One sweep: the gate is checked once, then every column is moved once, in index order.
    /// A gate that is stopped (a cancelled task, a raised stop flag, a passed deadline) throws
    /// before any column has moved; between the columns of a sweep nothing is asked.
    mutating func sweep(gate: inout WorkGate) async throws(StopSignal) {
        try await gate.check()
        for j in 0..<lp.n { moveColumn(j) }
    }

    // MARK: - The schedule (CRA-01.6)

    /// The rounds of a run.
    static let rounds = SimplexConstants.penaltyCrashRounds
    /// The sweeps of a round.
    static let sweepsPerRound = SimplexConstants.penaltyCrashSweepsPerRound
    /// What μ is divided by at the end of a round.
    static let shrink = SimplexConstants.penaltyCrashShrink

    /// The crash: `rounds` rounds of `sweepsPerRound` sweeps. At the end of every round, the
    /// last one too, `λ_i += r_i/μ` with the residuals the round ends on and the μ of the
    /// round, then μ is divided by `shrink`. Returns `x`, which the last update does not
    /// change; it is inside the box of the column bounds.
    ///
    /// With the new multiplier λ′ = λ + r/μ, the g of the round's sweeps is the reduced cost
    /// at λ′ over the rows that are violated, and only over those
    /// (`g_is_lagrangian_reduced_cost`, `g_not_full_reduced_cost`); a row inside its range
    /// keeps its multiplier (`inside_keeps_multiplier`). Within a round λ and μ stand, so h is
    /// one function and no kept move raises it by more than the allowance; from one round to
    /// the next h is another function, and its value may be higher.
    ///
    /// The gate is checked once a sweep, `rounds · sweepsPerRound` times. A stop leaves the
    /// state where the last finished sweep left it and returns no point.
    mutating func run(gate: inout WorkGate) async throws(StopSignal) -> [Double] {
        for _ in 0..<Self.rounds {
            for _ in 0..<Self.sweepsPerRound { try await sweep(gate: &gate) }
            for i in 0..<lp.m {
                let r = residual(i)
                if r != 0 { lambda[i] += r / mu }
            }
            mu /= Self.shrink
            resetRunningValue()
        }
        return x
    }
}
