
// MARK: - CUT-20.5: complementing the other way

extension MIRCuts {
    /// By how much the efficacy must rise for a term to stay complemented the other way
    /// (§6.10 step 4; 1e-9, `BranchAndBoundConstants.mirComplementationGain`).
    static let complementationGain = BranchAndBoundConstants.mirComplementationGain
    /// 2⁵³: below it the `upper` of an integer term is its range `U − L` exactly, and the
    /// term can be complemented the other way.
    static let exactRangeLimit = 9_007_199_254_740_992.0

    /// `r` with its integer term `p` substituted the other way (§6.10 step 4), and `point`
    /// in the variables of that row; or `nil` where the term cannot be turned.
    ///
    /// **The change.** With R the term's `upper`, `x̄ = R − x̄′`: the term `a′·x̄` becomes
    /// `(−a′)·x̄′`, `a′·R` goes off the right-hand side, the term's `complemented` is turned
    /// over and `upper` stays (`K1_complement` of `verification/lean/MIRRounding.lean`). A
    /// term that was `x − L` is now `U − x` and the other way round, which is what
    /// `complemented` says of it; done twice, the row is the first one again (`K4_twice`).
    /// The point's `x̄*` becomes `R − x̄*`, to nearest.
    ///
    /// **Validity.** `x̄′ = R − x̄` is an integer, and at least 0 wherever `x̄ ≤ R`
    /// (`K2_range`), so the row returned is one a rounding may be built on. That needs R to
    /// be the range itself. `upper` is `U − L` to nearest: below 2⁵³ that is the range,
    /// exactly, because a difference of two integers below 2⁵³ is a double. From 2⁵³ on it
    /// can be a double below the range, and `x̄′` would be below 0 at a point of the problem
    /// (`K3_range_below_loses`): **`nil`** there, and for an `upper` that is `+∞`, a NaN or
    /// below 0. The coefficient is negated, exactly; the right-hand side is held to second
    /// order (`Tableau.addProduct`) and stored not below the exact one, so the row stored is
    /// implied by `r`. **`nil`** also where it is not finite.
    ///
    /// - Precondition: `p` is a term of `r`, and `point.integer` has one value per integer
    ///   term of `r`.
    static func complemented(_ r: RelaxedRow, term p: Int, at point: MIRPoint) -> (row: RelaxedRow, point: MIRPoint)? {
        precondition(r.integerTerms.indices.contains(p), "MIRCuts: term \(p) of \(r.integerTerms.count)")
        precondition(
            point.integer.count == r.integerTerms.count,
            "MIRCuts: a point of \(point.integer.count) values for \(r.integerTerms.count) integer terms")
        let term = r.integerTerms[p]
        guard term.upper >= 0, term.upper < exactRangeLimit else { return nil }
        var (high, low, error) = (r.rhs, 0.0, 0.0)
        Tableau.addProduct(-term.coefficient, term.upper, high: &high, low: &low, error: &error)
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        var (row, moved) = (r, point)
        row.integerTerms[p].coefficient = -term.coefficient
        row.integerTerms[p].complemented.toggle()
        row.rhs = rhs
        moved.integer[p] = term.upper - point.integer[p]
        return (row, moved)
    }

    /// The complementation pass (§6.10 step 4): each integer term of `r` whose `x̄*` is
    /// strictly between its bounds is substituted the other way, one at a time in the order
    /// of the row (ascending column), and the change is kept when the efficacy of
    /// `bestMIRRow` rises by more than `complementationGain`.
    ///
    /// **Per term,** with the row and the point as the kept changes before it left them:
    /// `0 < x̄* < upper` (as in `divisors`: exact comparisons) and `complemented(_:term:at:)`
    /// gives a row. The efficacy of `bestMIRRow` on that row at its point is compared with
    /// the one held; a row without a violated rounding counts as 0. Above the one held by
    /// more than `complementationGain` (absolute), the change is kept and is what the next
    /// term starts from; otherwise the term stays as it was.
    ///
    /// **The answer** is the row and the point after the pass, in the variables the kept
    /// changes left, and the best rounding of that row there: `nil` where it has none, and
    /// then nothing was kept. The efficacy never goes down: it starts as `bestMIRRow`'s on
    /// `r` and each kept change raises it.
    ///
    /// **Validity.** Every row of the pass is `r` in other variables, with the right-hand
    /// side stored not below the exact one (`complemented`), and the rounding returned is a
    /// `mirRow` of the last of them. Which changes are kept decides which valid row comes
    /// back, and nothing else. A term the first substitution left at a multiple of the
    /// divisor gives the same cut both ways (`K5_multiple`, `K5_cut_coefficient`), and is
    /// not kept.
    ///
    /// Cost: one `bestMIRRow` for `r` and one per term strictly between its bounds.
    ///
    /// - Precondition: `point` has one value per term of `r`.
    static func complementationPass(
        _ r: RelaxedRow, at point: MIRPoint
    ) -> (row: RelaxedRow, point: MIRPoint, best: (row: MIRRow, delta: Double)?) {
        var (row, moved) = (r, point)
        var best = bestRounding(row, at: moved)
        for p in r.integerTerms.indices {
            let (value, upper) = (moved.integer[p], row.integerTerms[p].upper)
            guard value > 0, value < upper, let turned = complemented(row, term: p, at: moved) else { continue }
            let candidate = bestRounding(turned.row, at: turned.point)
            if (candidate?.efficacy ?? 0) > (best?.efficacy ?? 0) + complementationGain {
                (row, moved, best) = (turned.row, turned.point, candidate)
            }
        }
        return (row, moved, best.map { ($0.row, $0.delta) })
    }
}
