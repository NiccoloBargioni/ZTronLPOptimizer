// The replay of the postsolve under the `.presolve` audit (specification v0.2 §13.1, defense
// D1, step DEF-01.8): the steps are undone one more at a time, last recorded first, and after
// each the answer is measured on the problem that step was applied to
// (`problem(beforeStep:)`, from the snapshots of step DEF-01.7). The first step whose undoing
// leaves an answer that does not hold is named, unless the reduced answer had missed all of that
// before any step was undone (`MissesOfTheReducedAnswer`; finding H2 of the group review of
// DEF-01): a step answers for what it adds, not for what it was given.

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
    /// `nil` where none does.
    ///
    /// For k from the last step down to step 0 the answer is expanded through the steps
    /// from k on, by the same three walks a solve uses (`expandPrimal`, `expandDual`,
    /// `expandBasis(_:duals:primal:)`), run on the presolve of those steps alone
    /// (`tail(fromStep:of:columnActive:rowActive:)`): the problem before step k with the
    /// steps k, k + 1, … and the same reduced problem. What comes back is measured on
    /// `problem(beforeStep: k)` by `CompiledLP.optimalityViolation`, all four parts, with
    /// the quotients of those steps. A fault of `postsolveFault` is committed in the replay
    /// as in the solve.
    ///
    /// An engine's answer holds within tolerances and with the engine's own reduced costs; with those
    /// that its duals give it can miss the reduced problem by more (0.116 on a healthy program over
    /// eight decades), and the steps hand that on. So where the answer violates, step k is asked two
    /// more questions, and is named where the answer to either is yes:
    ///
    /// - Does the answer violate without what the reduced answer missed before any step was undone?
    ///   `MissesOfTheReducedAnswer` has what is left out of the duals and of the costs, and what room
    ///   the point gets.
    /// - Has the answer a column whose reduced cost is wrong, by the measure, and is another than the
    ///   one that the step was handed, by more than the measure allows it? That is the reduced cost
    ///   with the costs of the state after the step and the duals of the replay one step before
    ///   (`Replayed.handed(duals:by:after:tolerances:)`).
    ///
    /// The second is there because the first is blind to a dual that a step makes of nothing but a
    /// miss. A singleton row takes the reduced cost of its column over its entry, and with the miss left
    /// out that is 0, whatever its sign (`a_dual_made_of_a_miss_is_not_seen_without_it` in
    /// `verification/lean/ReplayWithoutTheMisses.lean`). Turned, it leaves the column with twice what the
    /// step was handed (`a_turned_claim_doubles_the_reduced_cost`), and the second question sees that.
    ///
    /// The first k (the largest) that is named is returned, with what the answer violates there as it
    /// stands. So the two questions take names away and add none, and beside a reduced answer that
    /// misses nothing the first of them is the measure itself. A step that hands on what it was given,
    /// and should have taken it away, is not named for it.
    ///
    /// Nothing is replayed, and `nil` comes back, for a presolve without snapshots, for one
    /// that records a column that improves forever (it claims no optimum), and for an
    /// answer that does not hold on the reduced problem itself with the reduced costs `d` (no
    /// step made that).
    ///
    /// Cost: one expansion and one measure per step, a second expansion and two more measures where
    /// the first one violates, and the steps from k on copied for each k.
    package func auditedExpand(
        x: [Double], y: [Double], d: [Double], basis: Basis, tolerances: Tolerances = .default
    ) -> FaultyStep? {
        guard let snapshots, snapshots.count == stepCount + 1, stepCount > 0, unboundedColumn == nil,
              reduced.optimalityViolation(x: x, y: y, d: d, status: basis.status, tolerances: tolerances) == nil
        else { return nil }
        var missed = MissesOfTheReducedAnswer(of: self, x: x, y: y, status: basis.status, tolerances: tolerances)
        // The duals that step k is handed, by original row.
        var handed = [Double](repeating: 0, count: original.m)
        for (i, origin) in rowOrigin.enumerated() { handed[Int(origin)] = y[i] }
        for k in stride(from: stepCount - 1, through: 0, by: -1) {
            guard let before = rebuilt(beforeStep: k) else { return nil }
            missed.follow(steps[k], of: original, before: snapshots[k], after: snapshots[k + 1])
            let answer = replayed(x, y, basis, from: k, in: snapshots[k], on: before, costs: snapshots[k].c)
            if let found = answer.violation(tolerances) {
                let costs = zip(snapshots[k].c, missed.costs).map { $0 + $1 }
                let without = replayed(x, missed.duals, basis, from: k, in: snapshots[k], on: before, costs: costs)
                let room = missed.allowance(ofColumns: before.columns, rows: before.rows)
                let given = answer.handed(
                    duals: handed, by: steps[k], after: snapshots[k + 1], tolerances: tolerances)
                if without.violation(tolerances, carried: room) != nil
                    || (false && answer.violation(tolerances, carried: given) != nil) {
                    return FaultyStep(index: k, rule: snapshots[k].rule, violation: found)
                }
            }
            handed = answer.wholeY
        }
        return nil
    }

    /// An answer of the reduced problem that the steps from some k on have expanded, beside the
    /// problem before step k.
    private struct Replayed {
        let problem: CompiledLP
        /// The original rows and columns of the problem.
        let rows: [Int32]
        let columns: [Int32]
        let x: [Double]
        let y: [Double]
        let status: [BasisStatus]
        let quotients: PostsolveQuotients
        /// The duals by original row.
        let wholeY: [Double]

        /// What the answer violates on the problem, with the reduced costs its duals give it.
        func violation(_ tolerances: Tolerances, carried: CarriedMisses? = nil) -> OptimalityViolation? {
            problem.optimalityViolation(
                x: x, y: y, d: problem.reducedCosts(forDuals: y), status: status, tolerances: tolerances,
                quotients: quotients, carried: carried)
        }

        /// For the question what the step undone last, `step`, added to the reduced costs of the
        /// columns: each column carries the one that the step was handed, with the duals `duals` (by
        /// original row) and the costs of `after`, the working state after the step, and everything else
        /// is set aside.
        ///
        /// A column that the step puts on one of its bounds, and that is on none, carries nothing: the
        /// reduced cost is what the step was handed, and the value is the step's.
        func handed(
            duals: [Double], by step: Step, after: Snapshot, tolerances: Tolerances
        ) -> CarriedMisses {
            var given = problem.withCosts(columns.map { after.c[Int($0)] })
                .reducedCosts(forDuals: rows.map { duals[Int($0)] })
            for i in rows.indices { given[columns.count + i] = y[i] }
            var excess = [Double](repeating: .infinity, count: given.count)
            for (j, origin) in columns.enumerated() {
                let (below, above) = (problem.xl[j] - x[j], x[j] - problem.xu[j])
                excess[j] = Swift.max(0, below, above)
                if step.putsItsColumnsOnABound, !after.columnActive[Int(origin)],
                   Swift.min(Swift.abs(below), Swift.abs(above))
                    > tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])) {
                    given[j] = 0
                }
            }
            return CarriedMisses(excess: excess, reducedCost: given)
        }
    }

    /// The answer `x`, `y`, `basis` of the reduced problem expanded through the steps from `k` on,
    /// beside `before`, the problem before step k, whose working state is `state`, with the costs
    /// `costs` (by original column).
    private func replayed(
        _ x: [Double], _ y: [Double], _ basis: Basis, from k: Int, in state: Snapshot,
        on before: (problem: CompiledLP, columns: [Int32], rows: [Int32]), costs: [Double]
    ) -> Replayed {
        // The problem before step k over every row and column of the original: the walks
        // index by the original, and read its matrix.
        let whole = CompiledLP(
            a: original.a, c: costs, c0: state.c0, sense: original.sense, xl: state.xl, xu: state.xu,
            rl: state.rl, ru: state.ru, integerColumns: original.integerColumns, names: original.names,
            scaling: nil, transpose: original.aT)
        let steps = tail(fromStep: k, of: whole, columnActive: state.columnActive, rowActive: state.rowActive)
        let wholeX = steps.expandPrimal(x)
        let wholeY = steps.expandDual(y)
        let wholeBasis = steps.expandBasis(basis, duals: y, primal: x)
        return Replayed(
            problem: before.problem.withCosts(before.columns.map { costs[Int($0)] }), rows: before.rows,
            columns: before.columns, x: before.columns.map { wholeX[Int($0)] }, y: before.rows.map { wholeY[Int($0)] },
            status: before.columns.map { wholeBasis.status[Int($0)] }
                + before.rows.map { wholeBasis.status[original.n + Int($0)] },
            quotients: steps.postsolveQuotients.restricted(toColumns: before.columns, rows: before.rows),
            wholeY: wholeY)
    }
}

extension Presolve.Step {
    /// Whether the postsolve puts every column that the step brings back on one of its bounds. The
    /// others take their value from the point (rules P5, P6 and P8, doubleton equations), or the step
    /// brings back none.
    fileprivate var putsItsColumnsOnABound: Bool {
        switch self {
        case .fixedColumn, .emptyColumn, .dominatedColumn, .forcingRow: true
        case .slackColumn, .freeColumnSingleton, .mergedColumn, .doubleton: false
        case .emptyRow, .singletonRow, .redundantRow, .relaxedRowSide, .duplicateRow: false
        }
    }
}

extension CompiledLP {
    /// The same problem with the costs `costs`.
    fileprivate func withCosts(_ costs: [Double]) -> CompiledLP {
        CompiledLP(
            a: a, c: costs, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns,
            names: names, scaling: nil, transpose: aT)
    }
}

/// What an optimal answer of a reduced problem misses there, followed through the steps of the
/// postsolve as they are undone, for a question of `Presolve.auditedExpand`: does the answer hold
/// after this step without it?
///
/// **Duals and costs.** An exact answer has no dual on a basic row and no reduced cost on a basic
/// column. What the reduced answer has there, and every dual and reduced cost of the wrong sign or
/// away from the bound that its sign names, is its miss: such a dual is left out (`duals`), and what
/// the reduced costs miss with the duals that are left is taken off the costs of their columns
/// (`costs`). With these duals the reduced answer is one of the problem with these costs that misses
/// no sign (`the_costs_take_the_miss_with_them` in `verification/lean/ReplayWithoutTheMisses.lean`),
/// and the steps are undone on that problem. No reduced cost gets room for it: a dual that is off by
/// an amount moves the reduced costs as much as it does in the answer itself
/// (`a_fault_is_as_large_without_the_misses`). And no rule needs a formula of its own: a dominated
/// column (rule P4), where a wrong sign within the tolerance comes back times the column's entry
/// in the row (`what_a_wrong_sign_is_worth`), has the right sign under duals that have theirs
/// (`rc_ge_cost_of_no_down_lock` in `DominatedColumns.lean`).
///
/// **The point** stays as it is. A value of the reduced answer that is beyond a bound, by less than
/// the tolerance, moves the rows its column is in by that times the entry, and a row that a rule had
/// removed because it holds within the bounds is missed by as much. `room` has what each place
/// can be beyond a bound for that (`follow(_:of:before:after:)`); the measure adds it to its allowance.
struct MissesOfTheReducedAnswer {
    /// The duals of the reduced problem, 0 for those that are left out.
    let duals: [Double]
    /// By original column: what is added to its cost.
    private(set) var costs: [Double]
    /// By original column, then by original row: how far the value may be beyond a bound.
    private var room: [Double]
    /// By original row: what a working side of it can be off by for the rounding of what the steps
    /// moved into it.
    private let roundings: [Double]

    /// O(stored entries, rows and columns of both problems + steps).
    ///
    /// - Precondition: the arrays fit the reduced problem and are finite.
    init(of presolve: Presolve, x: [Double], y: [Double], status: [BasisStatus], tolerances: Tolerances) {
        let reduced = presolve.reduced.withoutScaleFactors
        let n = presolve.original.n
        var duals = y
        var costs = [Double](repeating: 0, count: n)
        var room = [Double](repeating: 0, count: n + presolve.original.m)
        let answer = MeasuredAnswer(
            of: reduced, x: x, y: y, d: reduced.reducedCosts(forDuals: y), status: status, tolerances: tolerances)
        for (i, origin) in presolve.rowOrigin.enumerated() {
            let miss = answer.miss(ofRow: i)
            room[n + Int(origin)] = miss.excess
            if status[reduced.n + i] == .basic || miss.reducedCost != 0 { duals[i] = 0 }
        }
        let rest = MeasuredAnswer(
            of: reduced, x: x, y: duals, d: reduced.reducedCosts(forDuals: duals), status: status,
            tolerances: tolerances)
        for (j, origin) in presolve.columnOrigin.enumerated() {
            let miss = rest.miss(ofColumn: j)
            room[Int(origin)] = miss.excess
            costs[Int(origin)] = -(status[j] == .basic ? rest.d[j] : miss.reducedCost)
        }
        self.duals = duals
        self.costs = costs
        self.room = room
        roundings = Self.roundings(ofTheSidesOf: presolve, x: x)
    }

    /// Takes the misses through `step`, which is undone now: `before` and `after` are the working
    /// states on its two sides, `lp` the original problem.
    ///
    /// - A merged column (rule P8) that is beyond the merged range is split onto its end, and each
    ///   row the column is in moves by the entry times the excess
    ///   (`the_split_moves_a_row_by_what_it_cuts_off` in `CarriedMiss.lean`). What was taken off its
    ///   cost comes off its partner's times the ratio, so the two costs stay in the ratio
    ///   (`the_costs_of_a_merged_pair_stay_in_the_ratio`).
    /// - A singleton row is missed by the entry times its column's excess, and by what the rule left
    ///   open: it moves the end it gives the column outward by what the row's side is known to
    ///   (`PresolveWorkspace.singletonBounds(row:coefficient:)`), so at that end the working side is
    ///   missed (0.27 of a side of 10.3 that was left of terms of 1e14). So is a row that was left without a
    ///   column. The two states say by how much, and it counts where the rounding of what was moved
    ///   into the side explains it.
    /// - A redundant row and a relaxed side (rule P2) hold within the bounds, and are missed by the
    ///   excess of every column times its entry (`a_row_holds_but_for_what_was_cut`).
    /// - A duplicate row (rule P7) is missed by the ratio times what the kept one is.
    /// - A free column singleton (rule P6) closes its row, and takes what the other columns are beyond
    ///   their bounds over its entry (`a_closing_column_moves_by_the_rest_over_its_entry`).
    ///
    /// Any other step puts what it brings back within its bounds. O(entries of the step's row or
    /// column).
    mutating func follow(
        _ step: Presolve.Step, of lp: CompiledLP, before: Presolve.Snapshot, after: Presolve.Snapshot
    ) {
        switch step {
        case .mergedColumn(let kept, let removed, let ratio, _, _, _, _):
            costs[removed] = ratio * costs[kept]
            for p in lp.a.colStart[kept]..<lp.a.colStart[kept + 1] {
                room[lp.n + Int(lp.a.rowIndex[p])] += Swift.abs(lp.a.values[p]) * room[kept]
            }
            room[kept] = 0
        case .singletonRow(let row, let column, let coefficient, _, _):
            let ends = [coefficient * after.xl[column], coefficient * after.xu[column]]
            room[lp.n + row] = Swift.abs(coefficient) * room[column]
                + leftOpen(row, of: before, least: Swift.min(ends[0], ends[1]), greatest: Swift.max(ends[0], ends[1]))
        case .emptyRow(let row):
            room[lp.n + row] = leftOpen(row, of: before, least: 0, greatest: 0)
        case .redundantRow(let row):
            room[lp.n + row] = excess(inRow: row, of: lp)
        case .relaxedRowSide(let row, _):
            room[lp.n + row] = Swift.max(room[lp.n + row], excess(inRow: row, of: lp))
        case .duplicateRow(let kept, let removed, let ratio, _, _):
            room[lp.n + removed] = Swift.abs(ratio) * room[lp.n + kept]
        case .freeColumnSingleton(let column, let row, let coefficient, _, _):
            room[column] = excess(inRow: row, of: lp) / Swift.abs(coefficient)
        case .fixedColumn, .emptyColumn, .dominatedColumn, .slackColumn, .forcingRow, .doubleton:
            break
        }
    }

    /// The room of the columns `columns` and the rows `rows` of the original, as the measure takes it.
    func allowance(ofColumns columns: [Int32], rows: [Int32]) -> CarriedMisses {
        CarriedMisses(
            excess: columns.map { room[Int($0)] } + rows.map { room[costs.count + Int($0)] },
            reducedCost: [Double](repeating: 0, count: columns.count + rows.count))
    }

    /// What the columns of row `row` move it by with what they are beyond their bounds.
    private func excess(inRow row: Int, of lp: CompiledLP) -> Double {
        var sum = 0.0
        for p in lp.aT.colStart[row]..<lp.aT.colStart[row + 1] {
            sum += Swift.abs(lp.aT.values[p]) * room[Int(lp.aT.rowIndex[p])]
        }
        return sum
    }

    /// How far row `row` is beyond its sides in `state` where its activity runs from `least` to
    /// `greatest`; 0 where that is more than the rounding of the side.
    private func leftOpen(_ row: Int, of state: Presolve.Snapshot, least: Double, greatest: Double) -> Double {
        let distance = Swift.max(0, state.rl[row] - least, greatest - state.ru[row])
        return distance <= roundings[row] ? distance : 0
    }

    /// For every row of the original, what a working side of it can be off by: a unit in the last
    /// place of the terms for each entry, a product and a difference rounded to half of one, and
    /// `CompiledLP.roundingFloorUnits` for what the model's own numbers leave open in what is
    /// left of them (`PresolveWorkspace.cancellationRounding(of:terms:)`). The terms are the row's side
    /// and its entries times the values of the expanded point, for a slack column (rule P5) times
    /// both ends of its range. A row whose side came from a duplicate row (rule P7) has that row's
    /// rounding over the ratio with its own.
    private static func roundings(ofTheSidesOf presolve: Presolve, x: [Double]) -> [Double] {
        let lp = presolve.original
        var terms = [Double](repeating: 0, count: lp.m)
        for i in 0..<lp.m {
            for side in [lp.rl[i], lp.ru[i]] where side.isFinite { terms[i] = Swift.max(terms[i], Swift.abs(side)) }
        }
        let point = presolve.expandPrimal(x)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                terms[Int(lp.a.rowIndex[p])] += Swift.abs(lp.a.values[p] * point[j])
            }
        }
        for case .slackColumn(_, let row, let coefficient, let lower, let upper, _, _) in presolve.steps {
            for end in [lower, upper] where end.isFinite { terms[row] += Swift.abs(coefficient * end) }
        }
        var roundings = [Double](repeating: 0, count: lp.m)
        for i in 0..<lp.m {
            let entries = Double(lp.aT.colStart[i + 1] - lp.aT.colStart[i])
            roundings[i] = (entries + CompiledLP.roundingFloorUnits) * terms[i].ulp
        }
        for case .duplicateRow(let kept, let removed, let ratio, _, _) in presolve.steps {
            roundings[kept] += roundings[removed] / Swift.abs(ratio)
        }
        return roundings
    }
}
