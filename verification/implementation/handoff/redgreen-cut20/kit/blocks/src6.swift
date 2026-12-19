
// MARK: - CUT-20.6: the cut

extension MIRCuts {
    /// `x` in the variables of `r`: `x̄* = x_j − L` or `U − x_j` for each integer term, as its
    /// `complemented` says, with `L = ⌊xl_j⌋` and `U = ⌈xu_j⌉`; `t* = x_j − xl_j`,
    /// `xu_j − x_j` or `bound·y − x_j` for each slack term, as its kind says. Each to
    /// nearest. At a point that a solver admits with a tolerance a value can be below 0 by
    /// that tolerance (and a `t` on a variable upper bound by more: `variableUpperBounds`).
    ///
    /// - Precondition: the columns of `r` are columns of `lp`, and `x` has at least `lp.n`
    ///   values.
    static func point(of r: RelaxedRow, x: [Double], lp: CompiledLP) -> MIRPoint {
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let integer = r.integerTerms.map { term -> Double in
            let j = Int(term.column)
            return term.complemented ? lp.xu[j].rounded(.up) - x[j] : x[j] - lp.xl[j].rounded(.down)
        }
        let slack = r.slackTerms.map { term -> Double in
            let j = Int(term.column)
            switch term.kind {
            case .lowerBound: return x[j] - lp.xl[j]
            case .upperBound: return lp.xu[j] - x[j]
            case .variableUpperBound(let binary, let bound): return bound * x[Int(binary)] - x[j]
            }
        }
        return MIRPoint(integer: integer, slack: slack)
    }

    /// `row` on the structural columns of `lp` (§6.10 step 5): the substitutions undone, as a
    /// cut of family `.mir`; or `nil`.
    ///
    /// **Per term.** An integer term `G·x̄` is `G·(x − L)` or `G·(U − x)`: `G` or `−G` on its
    /// column, and `G·L` goes onto the right-hand side or `G·U` off it, with `L = ⌊xl⌋` and
    /// `U = ⌈xu⌉` read from `lp` again (`U1_integer` of `verification/lean/MIRRounding.lean`).
    /// A slack term `−ω·t` is `−ω·(x − xl)`, `−ω·(xu − x)` or `−ω·(bound·y − x)`: `−ω` or `ω`
    /// on its column, `ω·xl` off the right-hand side or `ω·xu` onto it, and for a variable
    /// upper bound `−ω·bound` on the binary y (`U2_slack`). A term whose coefficient or
    /// weight is 0 is no term.
    ///
    /// **One coefficient per column.** A column with one term has that term's coefficient,
    /// exactly. A column with more (a binary with its own term and what its variable upper
    /// bounds give it) has their sum, held to second order (`Tableau.addProduct`) and stored
    /// not above the exact one. A coefficient stored as exactly 0 is left out.
    ///
    /// **Validity.** In exact arithmetic the cut is the row: the same inequality at every
    /// point, with the same violation (`U3_same_violation`). As stored it is implied by the
    /// row: the right-hand side is the row's with each product added to second order, stored
    /// not below the exact one, and a coefficient that is a sum is stored not above it, which
    /// weakens the cut because its column is at least 0 (`U4_stored`). That the column is at
    /// least 0 is read from `lp`: a column with several terms whose lower bound in `lp` is
    /// below 0 or a NaN gives **`nil`**.
    ///
    /// **`nil`** also for a cut without a term, and where the right-hand side or a
    /// coefficient is not finite (a term measured from a bound that `lp` does not have).
    ///
    /// The cut's `efficacy` is 0, as for every cut that `Cut.clean` or `setEfficacy` has not
    /// seen.
    ///
    /// Cost: O(terms · log terms); per term at most one `Tableau.addProduct`.
    ///
    /// - Precondition: `lp.scaling == nil`, and the columns of `row` are columns of `lp`.
    static func cut(of row: MIRRow, lp: CompiledLP) -> Cut? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        // What each column gets: a coefficient of its own (`bound` nil) or a product.
        var parts: [(column: Int32, coefficient: Double, bound: Double?)] = []
        var (high, low, error) = (row.rhs, 0.0, 0.0)
        for term in row.integerTerms where term.coefficient != 0 {
            let j = Int(term.column)
            if term.complemented {
                parts.append((term.column, -term.coefficient, nil))
                Tableau.addProduct(-term.coefficient, lp.xu[j].rounded(.up), high: &high, low: &low, error: &error)
            } else {
                parts.append((term.column, term.coefficient, nil))
                Tableau.addProduct(term.coefficient, lp.xl[j].rounded(.down), high: &high, low: &low, error: &error)
            }
        }
        for term in row.slackTerms where term.weight != 0 {
            let j = Int(term.column)
            switch term.kind {
            case .lowerBound:
                parts.append((term.column, -term.weight, nil))
                Tableau.addProduct(-term.weight, lp.xl[j], high: &high, low: &low, error: &error)
            case .upperBound:
                parts.append((term.column, term.weight, nil))
                Tableau.addProduct(term.weight, lp.xu[j], high: &high, low: &low, error: &error)
            case .variableUpperBound(let binary, let bound):
                parts.append((term.column, term.weight, nil))
                parts.append((binary, -term.weight, bound))
            }
        }
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        // By column; within a column in the order met.
        let order = parts.indices.sorted { parts[$0].column != parts[$1].column ? parts[$0].column < parts[$1].column : $0 < $1 }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        var p = 0
        while p < order.count {
            let column = parts[order[p]].column
            var end = p + 1
            while end < order.count, parts[order[end]].column == column { end += 1 }
            let coefficient: Double
            if end == p + 1, parts[order[p]].bound == nil {
                coefficient = parts[order[p]].coefficient
            } else {
                // Stored not above the exact sum: valid on a column that is at least 0.
                guard lp.xl[Int(column)] >= 0 else { return nil }
                var (high, low, error) = (0.0, 0.0, 0.0)
                for q in p..<end {
                    let part = parts[order[q]]
                    Tableau.addProduct(part.coefficient, part.bound ?? 1, high: &high, low: &low, error: &error)
                }
                guard let stored = storedDownward(high: high, low: low, error: error) else { return nil }
                coefficient = stored
            }
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(column)
                coefficients.append(coefficient)
            }
            p = end
        }
        guard !columns.isEmpty else { return nil }
        return Cut(columns: columns, coefficients: coefficients, atMost: rhs, family: .mir)
    }

    /// The mixed-integer rounding cut of `base` at `x` (§6.10 steps 1 to 5), or `nil`.
    ///
    /// **The steps.** `substituteContinuous` and `substituteIntegers` (step 1); `relaxed`
    /// (step 2); `complementationPass` at `point(of:x:lp:)`, which rounds the row for each
    /// divisor and each change it tries and keeps the most efficacious rounding (steps 3 and
    /// 4); `cut(of:lp:)` (step 5, the way back). **`nil`** where a step gives nothing: a
    /// column without a bound to be measured from, no rounding that `x` violates, a cut
    /// without a term or with a number that is not finite.
    ///
    /// **Validity.** The cut holds at every point of the problem that satisfies the base,
    /// its bounds and the rows the variable upper bounds were read from, exactly, with the
    /// columns flagged integer at integers: each step returns an inequality implied by the
    /// one before it, in doubles as well (`W5_stored_row_implied` of
    /// `verification/lean/MIRSubstitution.lean` for the substitutions; `R2_relax`,
    /// `D5_stored_cut_implied`, `K1_complement`, `U4_stored` of
    /// `verification/lean/MIRRounding.lean` for the steps here). `x` decides which cut, never
    /// whether it holds.
    ///
    /// **Exact points only.** The rounding takes every `t` as at least 0. At a point that a
    /// solver admits with a tolerance, a `t` can be below 0 by E and the base missed by τ,
    /// and the cut can then be missed by `(E + τ)/(1 − f)`, at most 20 times as much
    /// (`T2_tolerance`, `T3_plain_cut_fails`); for the distance from a variable upper bound E
    /// is the row's tolerance over the size of the column's coefficient in that row
    /// (`T1_vub_tolerance`), which nothing here bounds. `Cut.clean` relaxes a `.mir` cut as
    /// it does a `.gomory` one, by 1e-9·(1 + |rhs|), and that is all that is allowed for it.
    ///
    /// The cut is not cleaned and its `efficacy` is 0: `Cut.clean(against:…)` is the
    /// caller's (CUT-22). The violation of the cut at `x` is the violation of its row in the
    /// substituted space, up to rounding (`U3_same_violation`), which was above 0 there.
    ///
    /// Cost: the substitutions, then at most (terms + 1)·(`maxDivisors` + 3) roundings of the
    /// row.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`. As in
    ///     `substituteContinuous`.
    /// - Precondition: as `substituteContinuous`.
    static func mirCut(
        base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)],
        integer: [Bool]? = nil
    ) -> Cut? {
        guard let continuous = substituteContinuous(base, x: x, lp: lp, vubs: vubs, integer: integer),
            let row = substituteIntegers(continuous, x: x, lp: lp)
        else { return nil }
        let r = relaxed(row)
        guard let best = complementationPass(r, at: point(of: r, x: x, lp: lp)).best else { return nil }
        return cut(of: best.row, lp: lp)
    }
}
