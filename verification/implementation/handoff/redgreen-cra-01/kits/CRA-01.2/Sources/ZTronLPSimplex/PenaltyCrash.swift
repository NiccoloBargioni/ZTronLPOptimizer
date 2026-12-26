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
    /// The column entries visited so far (CRA-01.4 says which visits count).
    var work: Int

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
}
