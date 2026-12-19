
// MARK: - CUT-20.2: the rounding for a divisor

/// A relaxed row rounded for a divisor (§6.10 step 3), as `MIRCuts.mirRow` returns it.
struct MIRRow: Sendable, Equatable {
    var integerTerms: [SubstitutedRow.IntegerTerm]
    var slackTerms: [RelaxedRow.SlackTerm]
    var rhs: Double
}

extension MIRCuts {
    static let minFraction = BranchAndBoundConstants.mirMinFraction
    static let maxFraction = BranchAndBoundConstants.mirMaxFraction

    /// A stub for the red run: no row.
    static func mirRow(_ r: RelaxedRow, delta: Double) -> MIRRow? { nil }

    /// A stub for the red run: the quotient to nearest.
    static func quotientDownward(_ x: Double, _ y: Double) -> Double { x / y }
}
