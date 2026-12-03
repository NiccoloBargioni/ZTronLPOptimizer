// The answer of a scaled run, measured on the problem that was scaled (finding B1-02).

import ZTronLPCore

extension Simplex {
    /// What an answer violates on the unscaled problem beyond the tolerances; both absolute.
    struct UnscaledViolation: Sendable, Equatable {
        /// The largest excess over a column bound or a row bound.
        var primal: Double
        /// The largest reduced cost of the wrong sign at a nonbasic column or row.
        var dual: Double
    }

    /// Measures an optimal outcome, its unscaled values and its basis, on `lp`, the problem
    /// before scaling. `nil` when every bound and every reduced-cost sign holds.
    ///
    /// A violation counts when it exceeds the feasibility tolerance times max(1, t), where t
    /// is the sum of the magnitudes of the terms the quantity is computed from: |x_j| for a
    /// column bound, the sum of |a_ij x_j| for a row, |c_j| plus the sum of |a_ij y_i| for a
    /// column's reduced cost, |y_i| for a row's. So the tolerance is absolute for quantities
    /// of size up to 1, as documented, and relative beyond, where an absolute 1e-7 lies below
    /// rounding. The sign rule is the engine's (`SimplexEngine.dualInfeasibility`): at its
    /// lower bound a reduced cost must not be negative, at its upper bound not positive, on a
    /// free nonbasic column it must vanish; basic and fixed columns have none.
    ///
    /// An answer with a value that is not finite violates everything. An outcome whose arrays
    /// do not fit `lp` is not an answer to it and is not measured.
    static func unscaledViolation(
        of outcome: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances
    ) -> UnscaledViolation? {
        let n = lp.n
        let m = lp.m
        let x = outcome.x
        let y = outcome.y
        let d = outcome.d
        let status = outcome.basis.status
        guard x.count == n, y.count == m, d.count == n + m, status.count == n + m else { return nil }
        guard x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite), d.allSatisfy(\.isFinite) else {
            return UnscaledViolation(primal: .infinity, dual: .infinity)
        }
        var worstPrimal = 0.0
        var worstDual = 0.0
        /// Records `excess` when it is above `limit` (or is not a number).
        func note(_ excess: Double, limit: Double, into worst: inout Double) {
            if excess <= limit { return }
            worst = Swift.max(worst, excess.isNaN ? .infinity : excess)
        }
        func wrongSign(_ reducedCost: Double, _ status: BasisStatus) -> Double {
            switch status {
            case .atLower: return -reducedCost
            case .atUpper: return reducedCost
            case .free: return Swift.abs(reducedCost)
            case .basic, .fixed: return 0
            }
        }
        let a = lp.a
        var activity = [Double](repeating: 0, count: m)
        var rowTerms = [Double](repeating: 0, count: m)
        for j in 0..<n {
            var terms = Swift.abs(lp.c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(a.values[p] * y[i])
            }
            note(
                Swift.max(lp.xl[j] - x[j], x[j] - lp.xu[j]),
                limit: tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])), into: &worstPrimal)
            note(wrongSign(d[j], status[j]), limit: tolerances.dualFeasibility * Swift.max(1, terms), into: &worstDual)
        }
        for i in 0..<m {
            note(
                Swift.max(lp.rl[i] - activity[i], activity[i] - lp.ru[i]),
                limit: tolerances.primalFeasibility * Swift.max(1, rowTerms[i]), into: &worstPrimal)
            note(
                wrongSign(d[n + i], status[n + i]),
                limit: tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i])), into: &worstDual)
        }
        guard worstPrimal > 0 || worstDual > 0 else { return nil }
        return UnscaledViolation(primal: worstPrimal, dual: worstDual)
    }

    /// The warning of a run whose scaled optimum did not hold on the problem as given.
    static func unscaledWarning(_ violation: UnscaledViolation) -> String {
        "the basis that is optimal for the scaled problem is not optimal for the problem as given: unscaled, a bound "
            + "is exceeded by \(violation.primal) and a reduced cost has the wrong sign by \(violation.dual), beyond "
            + "the tolerances; solved again without scaling, from that basis"
    }
}
