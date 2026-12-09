// The answer of a scaled run, measured on the problem that was scaled (finding B1-02).

import ZTronLPCore

extension Simplex {
    /// What an answer violates on the unscaled problem beyond the tolerances; both absolute.
    package struct UnscaledViolation: Sendable, Equatable {
        /// The largest excess over a column bound or a row bound.
        package var primal: Double
        /// The largest reduced cost of the wrong sign at a nonbasic column or row.
        package var dual: Double

        package init(primal: Double, dual: Double) {
            self.primal = primal
            self.dual = dual
        }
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
    ///
    /// `Simplex.solve` measures its scaled run's answer with it, and so does the interior
    /// point's crossover (`InteriorPoint.runCrossover`), whose engine also works on a scaled copy
    /// of the presolved problem.
    package static func unscaledViolation(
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

    /// How many times the tolerances an answer may miss on the problem as given and still be
    /// returned as optimal, with a warning (specification v0.2 §4.2, §4.9).
    ///
    /// **A choice, and potentially a problematic one** (the owner's decision of 2026-12-06;
    /// §13.17 of the specification). It bounds the violation of what is returned as optimal,
    /// not its distance from the optimum, and it can be wrong both ways. An answer within it
    /// can be far from the optimum: the distance is the violation of a reduced cost times how
    /// far its column can still move (`KeptAnswerTests.theLimitKeepsAnAnswerFarFromTheOptimum`:
    /// 5 tolerances, 500 above the optimum). An answer beyond it can be as good as the optimum
    /// (`theLimitRefusesAnAnswerCloseToTheOptimum`: 100 tolerances, 1e-8 above it). The number
    /// is one decade; the answer the rule was written for, the scaled optimum of
    /// `supportcase35`, misses by 2.384 tolerances.
    package static let nearMissFactor = SimplexConstants.nearMissFactor

    /// Whether `outcome`, an optimal answer, is near on `lp`, the problem before scaling: it
    /// violates nothing at `nearMissFactor` times the feasibility tolerances. The measure is
    /// `unscaledViolation`'s, asked again: an excess within ten times its allowance is one
    /// within the allowance of ten times the tolerance
    /// (`verification/lean/UnscaledResolve.lean`, `a3_near_iff_clean_scaled`). An answer that
    /// holds is near, and one with a value that is not finite is not. An outcome whose arrays
    /// do not fit `lp` is not measured, as there, and counts as holding.
    package static func isNear(_ outcome: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances) -> Bool {
        var relaxed = tolerances
        relaxed.primalFeasibility *= nearMissFactor
        relaxed.dualFeasibility *= nearMissFactor
        return unscaledViolation(of: outcome, on: lp, tolerances: relaxed) == nil
    }

    /// The warning of a run whose scaled optimum did not hold on the problem as given.
    package static func unscaledWarning(_ violation: UnscaledViolation) -> String {
        "the basis that is optimal for the scaled problem is not optimal for the problem as given: unscaled, a bound "
            + "is exceeded by \(violation.primal) and a reduced cost has the wrong sign by \(violation.dual), beyond "
            + "the tolerances; solved again without scaling, from that basis"
    }
}
