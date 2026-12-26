// The values a reader may hand over (README §2.2: a malformed file throws
// `SolverError.invalidModel`).

/// Throws `SolverError.invalidModel` when a problem assembled by a reader holds a value that
/// `LPModel.compile()` refuses from the DSL: NaN anywhere, an infinite coefficient or objective
/// constant, +∞ as a lower bound, −∞ as an upper bound. −∞ below and +∞ above mean "no bound"
/// and pass. The diagnostics are the ones `compile()` gives for the same value. Crossed bounds
/// are not looked at here.
///
/// `cost` and `constant` may be given before or after the sign change of a maximization:
/// negation keeps a value finite or not. One pass over columns, rows and stored entries.
func refuseUnusableReadValues(
    a: SparseCSC, cost: [Double], constant: Double, xl: [Double], xu: [Double], rl: [Double], ru: [Double],
    columnNames: [String], rowNames: [String]
) throws {
    func invalid(_ kind: ModelDiagnostic.Kind) -> SolverError { .invalidModel(.error(kind)) }

    guard constant.isFinite else { throw invalid(.nonFiniteValue(location: "the objective constant")) }
    for j in cost.indices where !cost[j].isFinite {
        throw invalid(.nonFiniteCoefficient(variable: columnNames[j], location: "the objective"))
    }
    for i in rl.indices {
        guard !rl[i].isNaN, !ru[i].isNaN, rl[i] < .infinity, ru[i] > -.infinity else {
            throw invalid(.nonFiniteValue(location: "a bound of constraint \(rowNames[i])"))
        }
    }
    for j in 0..<Int(a.cols) {
        for k in a.range(ofColumn: j) where !a.values[k].isFinite {
            let row = rowNames[Int(a.rowIndex[k])]
            throw invalid(.nonFiniteCoefficient(variable: columnNames[j], location: "constraint \(row)"))
        }
    }
    for j in xl.indices {
        guard !xl[j].isNaN, !xu[j].isNaN, xl[j] < .infinity, xu[j] > -.infinity else {
            throw invalid(.nonFiniteValue(location: "a bound of variable \(columnNames[j])"))
        }
    }
}
