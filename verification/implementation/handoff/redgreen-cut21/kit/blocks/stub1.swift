
// MARK: - CUT-21.1: the rows to start from

extension MIRCuts {
    static let rowTightness = BranchAndBoundConstants.mirRowTightness
    static let minFractionality = BranchAndBoundConstants.mirMinFractionality

    /// A stub for the red run: every slack is 0.
    static func slack(of base: MIRBase, at x: [Double]) -> Double { 0 }

    /// A stub for the red run: nothing is tight.
    static func isTight(_ base: MIRBase, at x: [Double]) -> Bool { false }

    /// A stub for the red run: no value has a distance.
    static func fractionality(_ value: Double) -> Double? { nil }

    /// A stub for the red run: no row to start from.
    static func startRows(lp: CompiledLP, x: [Double], integer: [Bool]? = nil) -> [(row: Int, base: MIRBase)] {
        []
    }
}
