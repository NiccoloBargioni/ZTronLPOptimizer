
// MARK: - CUT-20.5: complementing the other way

extension MIRCuts {
    static let complementationGain = BranchAndBoundConstants.mirComplementationGain
    static let exactRangeLimit = 9_007_199_254_740_992.0

    /// A stub for the red run: no term can be turned.
    static func complemented(_ r: RelaxedRow, term p: Int, at point: MIRPoint) -> (row: RelaxedRow, point: MIRPoint)? {
        nil
    }

    /// A stub for the red run: a pass that turns nothing.
    static func complementationPass(
        _ r: RelaxedRow, at point: MIRPoint
    ) -> (row: RelaxedRow, point: MIRPoint, best: (row: MIRRow, delta: Double)?) {
        (r, point, bestMIRRow(r, at: point))
    }
}
