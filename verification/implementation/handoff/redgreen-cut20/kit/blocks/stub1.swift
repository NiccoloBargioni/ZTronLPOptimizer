
// MARK: - CUT-20.1: the relaxation

/// A substituted row after the relaxation (§6.10 step 2), as `MIRCuts.relaxed` returns it.
struct RelaxedRow: Sendable, Equatable {
    /// One continuous term that stays.
    struct SlackTerm: Sendable, Equatable {
        var column: Int32
        var weight: Double
        var kind: ContinuousSubstitution.Kind
    }

    var integerTerms: [SubstitutedRow.IntegerTerm]
    var slackTerms: [SlackTerm]
    var rhs: Double
}

extension MIRCuts {
    /// A stub for the red run: a row without a term.
    static func relaxed(_ row: SubstitutedRow) -> RelaxedRow {
        RelaxedRow(integerTerms: [], slackTerms: [], rhs: 0)
    }
}
