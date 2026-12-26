// One reading of a model for the members of the integer portfolio (specification v0.2 §9.4,
// §13.17 item 62).
//
// CP-SAT reads every side as a whole activity (`CPModel.wholeSide`). Branch and bound compares
// doubles within tolerances, and not with one: its presolve, its node LPs and its check of a
// point each have their own. On a side that is a whole number they all say the same, whatever
// the tolerance, as long as that is below one unit (`verification/lean/WholeSides.lean`,
// `a_whole_side_is_read_alike`). On a side that is nearly one they do not: "x + y = 5 − 4e-9"
// was 10 for one member and infeasible for the other, and `Automatic` gave either. (Since 2026-12-24
// branch and bound reads the sides of such a row with the same function, `SideReading.reach`, before
// anything else looks at them. A column's bound it does not.)

import ZTronLPCore

extension CPSAT {
    /// `problem` with every side that the tolerances of the package can read in two ways, a
    /// column's bound or a row's side that lies within 1e-6 · max(1, |side|) of a whole activity
    /// without being one, replaced by the whole activity CP-SAT reads it as; `nil` when there is
    /// none, which is every model whose sides are whole. Two solvers that are given the result
    /// have one model: what CP-SAT reads in it is what it reads in `problem`, and no tolerance
    /// below one unit of a row reads it otherwise.
    ///
    /// Nothing else is touched. A side further from a whole activity stays as it is: a point
    /// that misses it is refused by every check, so both solvers round it inward. A row whose
    /// two sides leave no whole activity between them comes out with sides that cross.
    ///
    /// For a model that `accepts` accepts; a row whose coefficients no power of 10 makes whole
    /// is left as it is. O(m + n), and one pass over a row that has a fractional side.
    package static func withWholeSides(_ problem: CompiledLP) -> CompiledLP? {
        var moved = false
        /// The upper side `bound` as the whole activity that `read` takes it for, where that is in doubt.
        func upper(_ bound: Double, scale: Double, as read: (Double) -> Double) -> Double {
            let product = bound * scale
            guard bound.isFinite, Swift.abs(product) < CPModel.exactIntegerLimit else { return bound }
            let nearest = product.rounded()
            // Both are correctly rounded quotients: a side that is a decimal of the row is equal.
            guard nearest / scale != bound,
                Swift.abs(nearest - product) <= CPSATConstants.widestMiss * Swift.max(scale, Swift.abs(product))
            else { return bound }
            moved = true
            return read(bound)
        }
        func lower(_ bound: Double, scale: Double, as read: (Double) -> Double) -> Double {
            let opposite = upper(-bound, scale: scale, as: read)
            return opposite == -bound ? bound : 0 - opposite
        }
        func wholeBound(_ bound: Double) -> Double { Double(CPModel.wholeBound(bound)) }
        func isWhole(_ bound: Double) -> Bool { bound.rounded() == bound }

        var xl = problem.xl
        var xu = problem.xu
        for j in 0..<problem.n {
            if !isWhole(xl[j]) { xl[j] = lower(xl[j], scale: 1, as: wholeBound) }
            if !isWhole(xu[j]) { xu[j] = upper(xu[j], scale: 1, as: wholeBound) }
        }
        var rl = problem.rl
        var ru = problem.ru
        let aT = problem.aT
        for i in 0..<problem.m where !isWhole(rl[i]) || !isWhole(ru[i]) {
            // A whole number is a whole activity at every scale: only here is the scale needed.
            let range = aT.colStart[i]..<aT.colStart[i + 1]
            guard let scale = CPModel.integralScale(for: range.lazy.map { aT.values[$0] }) else { continue }
            let largest = CPModel.largestMagnitude(aT.values, range)
            let divisor = CPModel.commonDivisor(range.compactMap { CPModel.scaledInteger(aT.values[$0], scale: scale) })
            /// The next multiple of the row's common divisor, where the side is read as that; a whole
            /// activity as if there were no divisor otherwise, which is as good: no point lies between.
            func wholeSide(_ bound: Double) -> Double {
                let multiple = Double(CPModel.wholeSide(bound, scale: scale, largest: largest, divisor: divisor)) * Double(divisor) / scale
                return multiple >= bound ? multiple : Double(CPModel.wholeSide(bound, scale: scale, largest: largest)) / scale
            }
            rl[i] = lower(rl[i], scale: scale, as: wholeSide)
            ru[i] = upper(ru[i], scale: scale, as: wholeSide)
        }
        guard moved else { return nil }
        return CompiledLP(
            a: problem.a, c: problem.c, c0: problem.c0, sense: problem.sense, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: problem.integerColumns, names: problem.names, scaling: problem.scaling, transpose: problem.aT)
    }
}
