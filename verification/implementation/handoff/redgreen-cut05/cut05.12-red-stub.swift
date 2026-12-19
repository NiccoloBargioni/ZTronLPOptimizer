    // MARK: The cut of a whole row (§6.5 step 3) — STUB: the signatures, no behaviour

    struct GomoryRow: Sendable {
        var terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]
        var fraction: Double
        var valueError: Double
        var dropped: Double
        var basicColumn: Int32
    }

    static func divisors(of f0: Double) -> (complement: Double, room: Double) { (.nan, .nan) }

    static func gammaUpward(continuous a: Double, f0: Double) -> Double? { nil }

    static func gammaUpward(integer a: Double, f0: Double) -> Double? { nil }

    static func gomoryRow(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil, integer: [Bool]? = nil
    ) -> Result<GomoryRow, Refusal> {
        .failure(.cleaned)
    }
}
