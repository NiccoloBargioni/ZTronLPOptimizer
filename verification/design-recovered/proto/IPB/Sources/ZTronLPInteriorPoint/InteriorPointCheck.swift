// What `InteriorPoint(crossover: .none)` checks before it calls an interior point optimal
// (specification §8.4).
//
// With crossover the simplex has the last word: it ends on a vertex of the problem and proves
// it optimal there. Without it the interior point is the answer, and the residuals the
// iterations test say little about that answer: they are measured on the presolved, scaled
// problem in the standard form of §8.1, relative to the magnitudes of that form. A column
// with bounds ±B is shifted to x' = x + B there, so a duality gap of 1e-8·B passes for 1e-8.
// `InteriorPointCheck` measures the point where the caller will: on the problem as given,
// unscaled and with every row and column that presolve removed.

import ZTronLPCore

/// A primal point x and row duals y, measured against a problem as given in its minimization
/// form. `rejection` is `nil` when the objective at x can be called optimal within the
/// tolerances:
///
/// - no multiplier — a row dual, or a reduced cost d = c − Aᵀy — pushes against a side that
///   has no bound by more than `Tolerances.dualFeasibility`;
/// - the duality gap is at most `Tolerances.ipmResidual` × (1 + |objective|). The gap is the
///   objective at x less the bound the duals prove: each multiplier times the bound it prices
///   (a positive one the lower bound, a negative one the upper bound), summed, plus c₀. No
///   point that satisfies the problem has a smaller objective than that bound, so a small gap
///   is a proof that the objective is right, not an estimate of it.
///
/// Each comparison allows for the rounding of its own evaluation and for nothing else: a sum
/// of k products is computed with an error of at most k + 1 units of roundoff on the sum of
/// their magnitudes, and k + 2 such units are added to the tolerance. For data of ordinary
/// size that is nothing (2e-11 for a sum whose terms add up to 1e4).
struct InteriorPointCheck: Sendable {
    /// cᵀx + c₀.
    let objective: Double
    /// The lower bound on the objective that the duals prove.
    let dualObjective: Double
    /// What the gap between the two may be.
    let gapAllowance: Double
    /// The first test the pair fails, in words; `nil` when it passes them all.
    let rejection: String?

    /// |objective − dualObjective|.
    var gap: Double { Swift.abs(objective - dualObjective) }

    init(_ lp: CompiledLP, x: [Double], y: [Double], tolerances: Tolerances) {
        let n = lp.n
        let m = lp.m
        guard x.count == n, y.count == m else {
            objective = .nan
            dualObjective = .nan
            gapAllowance = 0
            rejection = "the point has \(x.count) values and \(y.count) duals for \(n) columns and \(m) rows"
            return
        }
        let a = lp.a
        let roundoff = Double.ulpOfOne
        var objective = lp.c0
        var objectiveTerms = Swift.abs(lp.c0)
        var dualObjective = lp.c0
        var dualTerms = Swift.abs(lp.c0)
        // The worst offender: what it is, by how much, and what was allowed.
        var dualFault: (what: String, by: Double, allowed: Double)? = nil

        /// A multiplier's term of the dual objective: a positive one prices the lower bound, a
        /// negative one the upper bound. Where that side has no bound the multiplier has the
        /// wrong sign, by its own size. `terms` is the sum of the magnitudes the multiplier was
        /// computed from and `entries` their number. A NaN fails every comparison, here or in
        /// the gap, so it is never accepted.
        func price(_ multiplier: Double, _ lower: Double, _ upper: Double, terms: Double, entries: Int, _ what: String) {
            if multiplier == 0 { return }
            let side = multiplier > 0 ? lower : upper
            if side.isFinite {
                dualObjective += multiplier * side
                dualTerms += Swift.abs(multiplier * side)
                return
            }
            let size = Swift.abs(multiplier)
            let allowed = tolerances.dualFeasibility + Double(entries + 2) * roundoff * terms
            if !(size <= allowed), !(size <= (dualFault?.by ?? 0)) { dualFault = (what, size, allowed) }
        }

        for j in 0..<n {
            let xj = x[j]
            objective += lp.c[j] * xj
            objectiveTerms += Swift.abs(lp.c[j] * xj)
            var d = lp.c[j]
            var dTerms = Swift.abs(lp.c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let v = a.values[p]
                d -= v * y[i]
                dTerms += Swift.abs(v * y[i])
            }
            price(
                d, lp.xl[j], lp.xu[j], terms: dTerms, entries: a.colStart[j + 1] - a.colStart[j],
                "the reduced cost of column \(j)")
        }
        for i in 0..<m {
            price(y[i], lp.rl[i], lp.ru[i], terms: 0, entries: 0, "the dual of row \(i)")
        }

        self.objective = objective
        self.dualObjective = dualObjective
        // The two sums have at most n + 1 and n + m + 1 terms.
        gapAllowance = tolerances.ipmResidual * (1 + Swift.abs(objective))
            + Double(n + m + 2) * roundoff * (objectiveTerms + dualTerms)
        let gap = Swift.abs(objective - dualObjective)
        if let fault = dualFault {
            rejection = "\(fault.what) has the wrong sign by \(fault.by), where \(fault.allowed) is allowed"
        } else if !(gap <= gapAllowance) {
            rejection = "the duality gap is \(gap), where \(gapAllowance) is allowed"
        } else {
            rejection = nil
        }
    }
}
