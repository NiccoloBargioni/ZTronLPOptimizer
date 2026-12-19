
// MARK: - CUT-20.1: the relaxation

/// A substituted row after the relaxation (§6.10 step 2), as `MIRCuts.relaxed` returns it:
///
///     Σ a′_j·x̄_j  −  s  ≤  rhs,        s = Σ_k weight_k·t_k
///
/// At the points of the problem every `x̄_j` is an integer that is at least 0 and every `t_k`
/// is at least 0, as in the `SubstitutedRow` it comes from. Every weight is above 0, so `s`
/// is at least 0 there.
struct RelaxedRow: Sendable, Equatable {
    /// One continuous term that stays: the distance `t` of a column from a bound, and what it
    /// weighs.
    struct SlackTerm: Sendable, Equatable {
        /// The structural column `x` that `t` is measured on.
        var column: Int32
        /// What `t` weighs in `s`: `−c′`, above 0. The row holds `−weight·t`.
        var weight: Double
        /// The bound `t` is measured from.
        var kind: ContinuousSubstitution.Kind
    }

    /// The integer terms, as the substituted row has them.
    var integerTerms: [SubstitutedRow.IntegerTerm]
    /// The terms of `s`, in the order of the substituted row.
    var slackTerms: [SlackTerm]
    /// `b′`.
    var rhs: Double
}

extension MIRCuts {
    /// `row` without the continuous terms that can only help it (§6.10 step 2): a term
    /// `c′·t` with `c′ ≥ 0` is dropped, and the others make `s = Σ (−c′)·t`. The integer terms
    /// and `b′` are the row's own.
    ///
    /// **Validity.** A term `c′·t` with `c′ ≥ 0` is at least 0 wherever `t ≥ 0`, so the row
    /// without it holds wherever the row does (`R1_drop`, `R2_relax` of
    /// `verification/lean/MIRRounding.lean`). Not conversely: the relaxed row holds at points
    /// where the row does not (`R4_not_conversely`). Nothing is computed: every number is the
    /// row's or its negation, exactly.
    ///
    /// **Which terms stay** is asked as "not `c′ ≥ 0`": a coefficient below 0, and one that is
    /// a NaN, which then is a weight that is a NaN and stops the rounding (`mirRow` gives no
    /// row for it). A coefficient of 0, with either sign, is dropped.
    ///
    /// Cost: O(terms).
    static func relaxed(_ row: SubstitutedRow) -> RelaxedRow {
        var slackTerms: [RelaxedRow.SlackTerm] = []
        for term in row.continuousTerms where !(term.coefficient >= 0) {
            slackTerms.append(.init(column: term.column, weight: -term.coefficient, kind: term.kind))
        }
        return RelaxedRow(integerTerms: row.integerTerms, slackTerms: slackTerms, rhs: row.rhs)
    }
}
