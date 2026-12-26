// The replay of the postsolve under the `.presolve` audit (specification v0.2 §13.1, defense
// D1, step DEF-01.8): the steps are undone one more at a time, last recorded first, and after
// each the answer is measured on the problem that step was applied to
// (`problem(beforeStep:)`, from the snapshots of step DEF-01.7). The first step whose undoing
// leaves an answer that does not hold is named.

extension Presolve {
    /// A step of the postsolve after whose undoing the answer no longer holds.
    package struct FaultyStep: Sendable, Equatable {
        /// The index of the step among the recorded steps.
        package let index: Int
        /// The rule that recorded it.
        package let rule: Options.Rules
        /// What the answer violates on the problem before the step.
        package let violation: OptimalityViolation
    }

    /// Replays the postsolve of an optimal answer of the reduced problem (`x`, `y`, `d` in
    /// the minimization form, with its `basis`) and names the first step that breaks it, or
    /// `nil` where every step holds.
    ///
    /// For k from the last step down to step 0 the answer is expanded through the steps
    /// from k on, by the same three walks a solve uses (`expandPrimal`, `expandDual`,
    /// `expandBasis(_:duals:primal:)`), run on the presolve of those steps alone
    /// (`tail(fromStep:of:columnActive:rowActive:)`): the problem before step k with the
    /// steps k, k + 1, … and the same reduced problem. What comes back is measured on
    /// `problem(beforeStep: k)` by `CompiledLP.optimalityViolation`, all four parts, with
    /// the quotients of those steps. The first k (the largest) at which it violates is
    /// returned: the steps after it were undone and held. A fault of `postsolveFault` is
    /// committed in the replay as in the solve.
    ///
    /// Nothing is replayed, and `nil` comes back, for a presolve without snapshots, for one
    /// that records a column that improves forever (it claims no optimum), and for an
    /// answer that does not hold on the reduced problem itself (no step made that).
    ///
    /// Cost: one expansion and one measure per step, and the steps from k on copied for
    /// each k.
    package func auditedExpand(
        x: [Double], y: [Double], d: [Double], basis: Basis, tolerances: Tolerances = .default
    ) -> FaultyStep? {
        guard let snapshots, snapshots.count == stepCount + 1, stepCount > 0, unboundedColumn == nil,
              reduced.optimalityViolation(x: x, y: y, d: d, status: basis.status, tolerances: tolerances) == nil
        else { return nil }
        for k in stride(from: stepCount - 1, through: 0, by: -1) {
            guard let before = rebuilt(beforeStep: k) else { return nil }
            let state = snapshots[k]
            // The problem before step k over every row and column of the original: the walks
            // index by the original, and read its matrix.
            let whole = CompiledLP(
                a: original.a, c: state.c, c0: state.c0, sense: original.sense, xl: state.xl, xu: state.xu,
                rl: state.rl, ru: state.ru, integerColumns: original.integerColumns, names: original.names,
                scaling: nil, transpose: original.aT)
            let steps = tail(fromStep: k, of: whole, columnActive: state.columnActive, rowActive: state.rowActive)
            let wholeX = steps.expandPrimal(x)
            let wholeY = steps.expandDual(y)
            let wholeBasis = steps.expandBasis(basis, duals: y, primal: x)
            let pointX = before.columns.map { wholeX[Int($0)] }
            let pointY = before.rows.map { wholeY[Int($0)] }
            let status = before.columns.map { wholeBasis.status[Int($0)] }
                + before.rows.map { wholeBasis.status[original.n + Int($0)] }
            if let violation = before.problem.optimalityViolation(
                x: pointX, y: pointY, d: before.problem.reducedCosts(forDuals: pointY), status: status,
                tolerances: tolerances,
                quotients: steps.postsolveQuotients.restricted(toColumns: before.columns, rows: before.rows)) {
                return FaultyStep(index: k, rule: state.rule, violation: violation)
            }
        }
        return nil
    }
}
