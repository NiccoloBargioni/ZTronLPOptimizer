
// MARK: - CUT-20.4: the best divisor

extension MIRRow {
    /// `Σ G_j·x̄*_j − Σ ω_k·t*_k − rhs`: above 0 where `point` violates the row, by that
    /// much. Summed to nearest, in the order of the terms: a figure to choose rows by, on
    /// which nothing of a row's validity rests.
    ///
    /// - Precondition: `point` has one value per term of the row.
    func violation(at point: MIRPoint) -> Double {
        precondition(
            point.integer.count == integerTerms.count && point.slack.count == slackTerms.count,
            "MIRRow: a point of \(point.integer.count) + \(point.slack.count) values for \(integerTerms.count) + \(slackTerms.count) terms")
        var activity = 0.0
        for (p, term) in integerTerms.enumerated() { activity += term.coefficient * point.integer[p] }
        for (q, term) in slackTerms.enumerated() { activity -= term.weight * point.slack[q] }
        return activity - rhs
    }

    /// The efficacy of the row at `point` in the substituted space (§6.10 step 4): the
    /// violation over `√(Σ G_j² + Σ ω_k²)`, the Euclidean norm of the coefficients of the
    /// `x̄` and the `t`. `nil` where the norm is 0 (a row without a coefficient cuts nothing
    /// off) or the norm or the quotient is not finite.
    ///
    /// - Precondition: as `violation(at:)`.
    func efficacy(at point: MIRPoint) -> Double? {
        var squares = 0.0
        for term in integerTerms { squares += term.coefficient * term.coefficient }
        for term in slackTerms { squares += term.weight * term.weight }
        let norm = squares.squareRoot()
        let efficacy = violation(at: point) / norm
        return norm > 0 && norm.isFinite && efficacy.isFinite ? efficacy : nil
    }
}

extension MIRCuts {
    /// What the best divisor is divided by for three rows more (§6.10 step 4; 2, 4 and 8,
    /// `BranchAndBoundConstants.mirHalvings`).
    static let halvings = BranchAndBoundConstants.mirHalvings

    /// The most efficacious rounding of `r` at `point` (§6.10 step 4) and its divisor, or
    /// `nil` where no row that is tried is violated.
    ///
    /// **The rows tried.** `mirRow(r, delta:)` for each of `divisors(r, at: point)`, in that
    /// order. The best of them is the one of the highest efficacy, whatever its sign; among
    /// equal efficacies the one of the larger δ. Then that divisor over 2, over 4 and over
    /// 8 (each a division of the best divisor itself, exact but for underflow). A divisor
    /// that gives no row, or a row without an efficacy (`MIRRow.efficacy(at:)`), is passed
    /// over.
    ///
    /// **The answer** is the row of the highest efficacy among all of those, if that
    /// efficacy is above 0; among equal efficacies the one of the larger δ: a part of the
    /// best divisor replaces it only where its efficacy is strictly higher. An efficacy of 0
    /// or below is no answer: the row is not violated at the point.
    ///
    /// **Where no divisor of the list gives a row, nothing is divided** and the answer is
    /// `nil`: there is no best one to take parts of. (Each divisor's fraction of `b′/δ` was
    /// outside the window, or the list was empty; a part of one of them could give a row.
    /// §6.10 has "the best of them divided by 2, 4 and 8".)
    ///
    /// **Validity.** Every row returned is a `mirRow` of `r`, valid by what is said there.
    /// The efficacies choose among valid rows and are computed to nearest.
    ///
    /// Cost: at most `maxDivisors` + 3 roundings of the row and as many efficacies.
    ///
    /// - Precondition: `point` has one value per term of `r`.
    static func bestMIRRow(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double)? {
        guard let best = bestRounding(r, at: point) else { return nil }
        return (best.row, best.delta)
    }

    /// `bestMIRRow` with the efficacy of its answer, which is above 0.
    static func bestRounding(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double, efficacy: Double)? {
        precondition(
            point.integer.count == r.integerTerms.count && point.slack.count == r.slackTerms.count,
            "MIRCuts: a point of \(point.integer.count) + \(point.slack.count) values for \(r.integerTerms.count) + \(r.slackTerms.count) terms")
        func rounding(_ delta: Double) -> (row: MIRRow, delta: Double, efficacy: Double)? {
            guard let row = mirRow(r, delta: delta), let efficacy = row.efficacy(at: point) else { return nil }
            return (row, delta, efficacy)
        }
        var best: (row: MIRRow, delta: Double, efficacy: Double)?
        for delta in divisors(r, at: point) {
            guard let tried = rounding(delta) else { continue }
            if let held = best, !(tried.efficacy > held.efficacy || (tried.efficacy == held.efficacy && tried.delta > held.delta)) {
                continue
            }
            best = tried
        }
        guard let first = best else { return nil }
        var winner = first
        // The parts come in descending order, so among equal efficacies the larger δ is kept.
        for part in halvings {
            guard let tried = rounding(first.delta / part), tried.efficacy > winner.efficacy else { continue }
            winner = tried
        }
        return winner.efficacy > 0 ? winner : nil
    }
}
