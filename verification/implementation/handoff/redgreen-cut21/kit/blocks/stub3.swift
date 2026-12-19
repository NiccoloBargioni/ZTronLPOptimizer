
// MARK: - CUT-21.3: the row that cancels it

extension MIRCuts {
    /// A stub for the red run: a row has no side.
    static func side(ofRow i: Int, upper: Bool, lp: CompiledLP) -> MIRBase? { nil }

    /// A stub for the red run: a base holds no column.
    static func coefficient(of column: Int32, in base: MIRBase) -> Double? { nil }

    /// A stub for the red run: no row qualifies.
    static func partner(
        for column: Int32, in base: MIRBase, used: Set<Int>, x: [Double], lp: CompiledLP
    ) -> (row: Int, multiplier: Double)? {
        nil
    }
}
