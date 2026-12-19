
// MARK: - CUT-20.6: the cut

extension MIRCuts {
    /// A stub for the red run: a point of zeros.
    static func point(of r: RelaxedRow, x: [Double], lp: CompiledLP) -> MIRPoint {
        MIRPoint(integer: [Double](repeating: 0, count: r.integerTerms.count), slack: [Double](repeating: 0, count: r.slackTerms.count))
    }

    /// A stub for the red run: no cut.
    static func cut(of row: MIRRow, lp: CompiledLP) -> Cut? { nil }

    /// A stub for the red run: no cut.
    static func mirCut(
        base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)],
        integer: [Bool]? = nil
    ) -> Cut? { nil }
}
