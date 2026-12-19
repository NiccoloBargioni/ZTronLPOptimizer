
// MARK: - CUT-20.4: the best divisor

extension MIRRow {
    /// A stub for the red run: no violation.
    func violation(at point: MIRPoint) -> Double { 0 }

    /// A stub for the red run: no efficacy.
    func efficacy(at point: MIRPoint) -> Double? { nil }
}

extension MIRCuts {
    static let halvings = BranchAndBoundConstants.mirHalvings

    /// A stub for the red run: no row.
    static func bestMIRRow(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double)? { nil }

    /// A stub for the red run: no row.
    static func bestRounding(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double, efficacy: Double)? { nil }
}
