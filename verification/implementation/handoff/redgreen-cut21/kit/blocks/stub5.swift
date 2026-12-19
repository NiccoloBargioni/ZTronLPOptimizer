
// MARK: - CUT-21.5: the cuts of an aggregation

extension MIRCuts {
    static let maxAggregation = BranchAndBoundConstants.mirMaxAggregation
    static let minViolation = BranchAndBoundConstants.mirMinViolation

    /// A stub for the red run: the cut of the start base alone, whatever its violation.
    static func aggregatedMIRCuts(
        start: (row: Int, base: MIRBase), x: [Double], lp: CompiledLP,
        vubs: [Int32: (binary: Int32, bound: Double)], integer: [Bool]? = nil
    ) -> [Cut] {
        mirCut(base: start.base, x: x, lp: lp, vubs: vubs, integer: integer).map { [$0] } ?? []
    }
}
