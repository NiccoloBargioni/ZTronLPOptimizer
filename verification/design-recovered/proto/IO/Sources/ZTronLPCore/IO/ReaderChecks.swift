// What the MPS and LP readers check on the problem they assembled, before they return it.

extension CompiledLP {
    /// The value checks of `LPModel.compile()`, applied to a problem that came from a file, so
    /// that a file and the same model written in the DSL are treated alike: the objective
    /// constant and every coefficient are finite; no bound is NaN, no lower bound is +∞ and no
    /// upper bound is −∞. (−∞ as a lower and +∞ as an upper bound mean "no bound".)
    ///
    /// Throws `SolverError.invalidModel` with the diagnostic `compile()` gives the same value,
    /// in the order `compile()` looks: objective, rows, column bounds. Crossed bounds
    /// (`lower > upper`) are not looked at here.
    func requiringUsableValues() throws -> CompiledLP {
        func invalid(_ kind: ModelDiagnostic.Kind) -> SolverError { .invalidModel(.error(kind)) }
        guard c0.isFinite else { throw invalid(.nonFiniteValue(location: "the objective constant")) }
        for j in 0..<n where !c[j].isFinite {
            throw invalid(.nonFiniteCoefficient(variable: names.column(j), location: "the objective"))
        }
        for i in 0..<m {
            guard !rl[i].isNaN, !ru[i].isNaN, rl[i] < .infinity, ru[i] > -.infinity else {
                throw invalid(.nonFiniteValue(location: "a bound of constraint \(names.row(i))"))
            }
            for p in aT.range(ofColumn: i) where !aT.values[p].isFinite {
                throw invalid(.nonFiniteCoefficient(
                    variable: names.column(Int(aT.rowIndex[p])), location: "constraint \(names.row(i))"))
            }
        }
        for j in 0..<n {
            guard !xl[j].isNaN, !xu[j].isNaN, xl[j] < .infinity, xu[j] > -.infinity else {
                throw invalid(.nonFiniteValue(location: "a bound of variable \(names.column(j))"))
            }
        }
        return self
    }
}
