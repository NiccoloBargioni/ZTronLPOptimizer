
// MARK: - CUT-21.2: the column to cancel

extension MIRCuts {
    static let boundDistance = BranchAndBoundConstants.mirBoundDistance

    /// A stub for the red run: no column to cancel.
    static func columnToCancel(_ base: MIRBase, x: [Double], lp: CompiledLP, integer: [Bool]? = nil) -> Int32? {
        nil
    }
}
