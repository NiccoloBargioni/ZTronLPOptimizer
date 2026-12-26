// What `InteriorPoint(crossover: .none)` checks before it calls an interior point optimal (§8.4).
//
// The residuals the iterations test are measured on the presolved, scaled problem in the
// standard form of §8.1, relative to its magnitudes: a column with bounds ±B is shifted to
// x' = x + B there, so a duality gap of 1e-8·B passes for 1e-8. With crossover the simplex has
// the last word. Without it, this file measures the point on the problem as given.

import ZTronLPCore

/// A point x and row duals y measured against a problem as given, in its minimization form.
/// `rejection` is `nil` when the objective at x can be called optimal within the tolerances:
///
/// - no multiplier (a row dual, or a reduced cost d = c − Aᵀy) pushes on a side that has no
///   bound by more than `Tolerances.dualFeasibility`; one that does so by less is left out;
/// - the gap between the objective at x and the bound the duals prove is at most
///   `Tolerances.ipmResidual` × (1 + |objective|). The bound is c₀ plus every multiplier times
///   the bound it pushes on (a positive one the lower bound, a negative one the upper bound):
///   no point that satisfies the problem has a smaller objective.
///
/// Each comparison also allows the rounding of its own evaluation, and nothing else: a sum of
/// k products is off by at most k + 1 units of roundoff on the sum of their magnitudes.
struct InteriorPointCheck: Sendable {
    /// cᵀx + c₀.
    let objective: Double
    /// The lower bound on the objective that the duals prove.
    let dualObjective: Double
    /// What the gap between the two may be.
    let gapAllowance: Double
    /// The first test the pair fails, in words; `nil` when it passes both.
    let rejection: String?

    /// |objective − dualObjective|.
    var gap: Double { Swift.abs(objective - dualObjective) }

    init(_ lp: CompiledLP, x: [Double], y: [Double], tolerances: Tolerances) {
        let n = lp.n
        let m = lp.m
        guard x.count == n, y.count == m else {
            self.objective = .nan
            self.dualObjective = .nan
            self.gapAllowance = 0
            self.rejection = "the point has \(x.count) values and \(y.count) duals for \(n) columns and \(m) rows"
            return
        }
        let a = lp.a
        let roundoff = Double.ulpOfOne
        var primal = lp.c0
        var primalTerms = Swift.abs(lp.c0)
        var bound = lp.c0
        var boundTerms = Swift.abs(lp.c0)
        // The largest multiplier that pushes on a side without a bound by more than allowed.
        var fault = 0.0
        var faultAllowed = 0.0
        var faultIndex = -1
        var faultIsRow = false

        // A NaN fails every comparison below, so it is never accepted: it either lands in
        // `bound` (and in the gap) or is recorded as a fault.
        func price(_ multiplier: Double, lower: Double, upper: Double, allowed: Double, index: Int, isRow: Bool) {
            if multiplier == 0 { return }
            let side = multiplier > 0 ? lower : upper
            if side.isFinite {
                bound += multiplier * side
                boundTerms += Swift.abs(multiplier * side)
            } else if !(Swift.abs(multiplier) <= allowed), !(Swift.abs(multiplier) <= fault) {
                fault = Swift.abs(multiplier)
                faultAllowed = allowed
                faultIndex = index
                faultIsRow = isRow
            }
        }

        for j in 0..<n {
            primal += lp.c[j] * x[j]
            primalTerms += Swift.abs(lp.c[j] * x[j])
            var d = lp.c[j]
            var dTerms = Swift.abs(lp.c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let product = a.values[p] * y[Int(a.rowIndex[p])]
                d -= product
                dTerms += Swift.abs(product)
            }
            let entries = a.colStart[j + 1] - a.colStart[j]
            price(
                d, lower: lp.xl[j], upper: lp.xu[j],
                allowed: tolerances.dualFeasibility + Double(entries + 2) * roundoff * dTerms, index: j, isRow: false)
        }
        for i in 0..<m {
            price(y[i], lower: lp.rl[i], upper: lp.ru[i], allowed: tolerances.dualFeasibility, index: i, isRow: true)
        }

        let gap = Swift.abs(primal - bound)
        // The two sums have at most n + 1 and n + m + 1 terms.
        let allowance = tolerances.ipmResidual * (1 + Swift.abs(primal))
            + Double(n + m + 2) * roundoff * (primalTerms + boundTerms)
        self.objective = primal
        self.dualObjective = bound
        self.gapAllowance = allowance
        if faultIndex >= 0 {
            let what = faultIsRow ? "the dual of row \(faultIndex)" : "the reduced cost of column \(faultIndex)"
            self.rejection = "\(what) has the wrong sign by \(fault), where \(faultAllowed) is allowed"
        } else if !(gap <= allowance) {
            self.rejection = "the duality gap is \(gap), where \(allowance) is allowed (objective \(primal), proven bound \(bound))"
        } else {
            self.rejection = nil
        }
    }
}

extension InteriorPoint {
    /// Why the worker's iterate may not be reported as a solution of `original`, the problem
    /// as given (unscaled, not presolved, in its minimization form); `nil` when it may.
    ///
    /// The point must satisfy every row and bound (`unexplainedViolation(at:of:)`), and its
    /// duals must prove its objective (`InteriorPointCheck`). When presolve parked an improving
    /// empty column the answer will be "unbounded", which needs a feasible point and no duals.
    /// That holds for a record that is proved on the problem as given, by the ray check
    /// (specification v0.2 §4.1 as revised on 2026-12-12) or in whole numbers, and
    /// `InteriorPoint.solve` asks that before it iterates (`Simplex.provenPresolveRay`): with a
    /// record that proves nothing it solves again without presolve and never calls this with
    /// that record. A caller that hands in such
    /// a record gets `nil` for a feasible point all the same; this function does not check
    /// the ray.
    package func answerRejection(of outcome: IPMOutcome, presolve pre: Presolve, original: CompiledLP) -> String? {
        let x = pre.expandPrimal(outcome.x)
        let violation = unexplainedViolation(at: x, of: original)
        if violation > 0 {
            return "the point violates a row or a bound by \(violation) (tolerance \(tolerances.primalFeasibility))"
        }
        if pre.unboundedColumn != nil { return nil }
        return InteriorPointCheck(original, x: x, y: pre.expandDual(outcome.y), tolerances: tolerances).rejection
    }

    /// The text of the numerical failure that ends a run whose iterate was refused.
    static func refusalMessage(_ reason: String) -> String {
        "the interior point met its residual test, but its answer is not an optimal solution of the problem as given: \(reason); the simplex, or crossover: .lite, decides it"
    }
}

extension IPMWorker {
    /// How many iterates in a row of events "the relative test passes, the strategy refuses"
    /// a run survives. An iteration takes up to 0.99 of the Newton step, so ten span twenty
    /// orders of magnitude in μ and in the residuals: what they do not reach, more would not.
    static var acceptanceAttempts: Int { InteriorPointConstants.acceptanceAttempts }
}
