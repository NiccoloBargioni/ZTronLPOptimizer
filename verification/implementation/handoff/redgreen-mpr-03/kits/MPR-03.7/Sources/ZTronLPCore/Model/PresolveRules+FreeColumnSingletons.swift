// Rule P6 (specification v0.2 §7.2): free column singletons in equality rows.
//
// A continuous column without bounds (or, since PRE-12.3, with bounds that the row implies:
// "implied free") that is in one row only, an equation, does nothing but
// close that equation: whatever the other columns of the row do, one value of the column
// makes the row hold, and no other does. The rule (the later steps of PRE-11) removes the
// column and the row together. The proof is `FreeColumnSingletons.lean` (Lean 4, over the
// rationals, no tolerance): `expand_satisfies_row`, `row_defines_column`.
//
// What a free singleton is (PRE-11.1), which the rule's test reads.
//
// - Continuous. §7.2 says so, and the proof has no theorem for an integer singleton: the
//   value that closes the row need not be whole. Other columns of the row may be integer
//   (the proof's statements hold for any set of points of the other columns).
// - Active. A column that has left the problem is in no row.
// - Free, or implied free (PRE-12.3). Free: both working bounds are infinite, `xl = −∞` and
//   `xu = +∞`. The working bounds are the ones read: a column that a singleton row gave a
//   bound is not free any more. Implied free: the column has a finite bound and its one
//   row implies its bounds, `isImpliedFree(column:row:coefficient:)` in
//   `PresolveRules+Activity.swift`: each finite bound lies at or beyond the bound the row
//   gives for that end over the working bounds of the row's other columns (the residuals
//   rounded outward), within τ = feasibility / max(1, |a|), a tolerance in the column's
//   units; an end the row does not bound must have no bound. What that test declines is
//   said there (crossed bounds, a NaN). "Implied free columns (PRE-12)" below says why the
//   rule, unchanged, is right for such a column.
//   A free column has no bounds to cross. A column with finite bounds can have crossed
//   ones, and `isImpliedFree` answers false for it, so the rule takes no column that
//   `normalizeBounds` would have to judge first: the column stays for the bound check.
// - One entry: exactly one stored entry of the column that is not 0 lies in an active row.
//   An entry in a row that was removed is no entry of the working problem. A stored entry
//   equal to 0 says nothing about its row and is not counted, in whatever row it is; a
//   column whose only entries in active rows are stored zeros is in no row and is not a
//   free singleton. As for a slack (P5), a column with two stored entries that are not 0 in
//   one row is refused: the entries are counted, not the rows.
// - That one entry is finite. A NaN or an infinite entry counts as an entry (it is not 0),
//   and no value of the column closes a row through it: such a column is not a free
//   singleton. With the entry 0 the row would not define the column
//   (`expanded_basis_needs_a_nonzero_entry`); a stored zero is no entry, see above.
// - Its row is an equation: the working bounds of the row are equal and finite, `rl = ru`
//   compared as doubles, with no tolerance (§7.2 gives P6 none). The working bounds are the
//   ones read, what earlier substitutions and widenings left:
//   - a row whose two bounds are the same infinity is no equation (no finite value is its
//     right-hand side);
//   - a row that carries rounding (`rlRounding`, `ruRounding` above 0) and whose bounds are
//     still equal is an equation. `substitute` takes the same product off both sides, so an
//     equation stays one. Its right-hand side is then known to within that rounding, and
//     the column closes the row as stored: the rounding is given up into the value of the
//     column, as the fixed-column rule gives it up into the row;
//   - a row that a slack widened is an equation only where the slack had one value (the
//     same product left both sides); otherwise its bounds differ and the row is a range;
//   - a row whose bounds differ by a unit in the last place is a range. That is the one
//     healthy input the test declines: an equation in intent whose two bounds were written
//     apart. It cannot come from the presolve's own arithmetic (see above), only from the
//     model as given. 0 of the 400 planted singletons.
//
// Signs, "0 or not", "finite or not" and equality of doubles only: no tolerance.
//
// The reduction (PRE-11.2). With a the entry of the singleton j in its row i, c_j its working
// cost and b the working bound of the row (`rl = ru`, what earlier substitutions left of
// it), the row says x_j = (b − Σ a_ik·x_k) / a, and the objective with that put in is
//
//     c_k ← c_k − c_j·a_ik / a   for every other active column k of the row,
//     c0  ← c0 + c_j·b / a,
//
// and the row and the column leave together (`objective_preserved`: the two objectives
// agree at every point; `optimum_transfers`, `optimum_transfers_back`: an optimum of one
// problem is an optimum of the other, whatever the other rows and bounds are, integer
// columns among them). Mode `.full` only (`removing`): in `.boundsOnly` the rule does
// nothing and counts nothing, and that mode's reduced problem keeps the costs of the
// problem as given. One step `.freeColumnSingleton` carries the column, the row, the entry,
// and the cost and the bound as they were when the rule ran.
//
// - The arithmetic. q = fl(c_j / a) is taken once, and each cost is one fused operation,
//   `fl(c_k − q·a_ik)`, as is the constant, `fl(c0 + q·b)`. So a cost computed is within
//   2⁻⁵³·|q·a_ik| (the rounding of q) and half a unit in its own last place of the exact
//   one. q is the double the postsolve gives the row as its dual (PRE-11.4), so the cost
//   computed is the reduced cost of column k under that dual, rounded once.
// - What is not a finite number is never written. Where q, the new constant or one of the
//   new costs is infinite or a NaN (a tiny entry under a large cost, a NaN cost, a cost of
//   another column that is not finite already), the column is declined and nothing has
//   changed: it stays in the problem with its row. A tiny entry that leaves q finite makes
//   large costs; that is the model's own scaling, and §7.2 gives no threshold for it.
//   Declined on the planted family: 0 of 400 (the largest |q| there is 6.6).
// - A cost within the rounding of its own update is written as 0 (§7.2, P6 as revised on
//   2026-12-12; §13.17 item 28). Three rules read a working cost's sign or its being 0: P4
//   (dominated columns) and rule 4 (empty columns) fix a column by the sign of its cost
//   and record one that improves forever, and P5 takes only a column whose cost is 0. A
//   cost that is 0 in exact arithmetic (a column that pays for itself through the removed
//   equation) comes out of the update as the rounding of q times the entry, of either
//   sign: in `min x + t`, `3x + 3t = 6` the update gives x the cost 2⁻⁵⁴, and with x ≤ 5 and
//   no lower bound x was recorded as improving forever although the objective is 2 at
//   every point (12 of 300 presolve runs on the 100 planted instances before the revision).
//   So the cost the update leaves is compared with the accounted rounding of the update,
//   2⁻⁵³·|q·a_ik| rounded once (`freeSingletonCostRounding`), and at or below it `+0.0` is
//   written (`freeSingletonCost`). Proved in `FreeColumnSingletonCost.lean` (Lean 4, over
//   the rationals, rounding as a monotone odd function): every cost that is 0 in exact
//   arithmetic is written as 0 (`exact_zero_is_caught`); a cost that is kept has the sign
//   of the exact cost (`kept_cost_has_the_exact_sign`); a cost written as 0 was within
//   ((1 + 2⁻⁵³)² + 1)·2⁻⁵³·|q·a_ik| of the exact one (`written_zero_is_near_zero`), and the
//   objective moves by at most that times |x_k| (`objective_moves_within_the_rounding`).
//   - The switch `Presolve.Options.zeroCost`. `.withinAccountedRounding`, the default, is
//     the rule above. `.withinRoundingFloor` adds `CompiledLP.roundingFloorUnits` units in
//     the last place of the larger of |c_k| and |q·a_ik| to the threshold, for a cost whose
//     own data were rounded (`floor_catches_rounded_data`).
//   - What the default leaves. A cost whose data are a unit or more in the last place off
//     the product (a compensation the modeller summed in another order) is kept, with its
//     sign: the presolve can still record such a column as improving forever. The engines
//     put that record to the ray check on the problem as given before they answer
//     `unbounded` from it (§4.1 as revised).
//   - What writing 0 costs. A cost written as 0 need not be 0 in exact arithmetic: a
//     problem whose data, read as exact numbers, fall by a cost of that size along a column
//     without a bound is answered as having an optimum (§13.17 item 28, (b)).
//   - Doubles beyond the relative bound. A quotient that is subnormal is rounded by an
//     absolute amount, not a relative one, and there the threshold is 2⁻¹⁰⁷⁵·|a_ik|: the
//     three properties hold with the absolute bound as well (section 9 of the same file,
//     `exact_zero_is_caught_abs`, `kept_cost_has_the_exact_sign_abs`,
//     `written_zero_is_near_zero_abs`, with `the_subnormal_example`). A product q·a_ik that
//     overflows as a double gives a finite threshold all the same
//     (`freeSingletonCostRounding` has both).
//   - A singleton without cost moves no cost, and none is written as 0 for it.
//   - The postsolve does not change: the dual of the row is q, and the reduced cost of
//     column k on the problem as given is then the rounding that was written as 0.
// - The counts: every other active column of the row loses the row (`columnCount`; one
//   with a stored zero there loses the entry and keeps its cost), so it can be a column
//   singleton or an empty column on the next pass (the rule sets `changed`). Every other
//   active row in which the singleton has a stored zero loses that entry (`substitute`
//   with the value 0, which moves and rounds nothing). The activity loses the column in
//   `deactivate`. `removedValue` stays 0: the value is the postsolve's.
// - No row bound is written, so P3's measure E and the empty-row check are not touched.
//   The bound b that goes into c0 and into the step is known to within the row's rounding
//   number; that rounding is given up into the constant (|q| times it) and into the value
//   of the column.
// - A free singleton without cost (c_j = 0) is P6's too: the row and the column leave and
//   no cost moves. Where P5 is on, it runs first and takes that column as a slack (its row
//   becomes free and is P2's); either way the row's dual is 0.
//
// The order in a pass (§7.4): after P5, before the empty rows and columns. The columns
// are taken in ascending order, and a column that a firing of the same pass left with one
// row is taken in that pass if its index is higher, else in the next
// (`two_in_a_row_costs`, `two_in_a_row_const`: the order does not change the result in
// exact arithmetic).
//
// The postsolve (`Presolve.swift`).
//
// The value (PRE-11.3): `Presolve.freeSingletonValue`, x_j = (b − Σ a_ik·x_k) / a, with b the
// bound of the step and the sum over the columns the row had when the rule fired: the kept
// ones and those removed later. A column that left before is in b. The steps are undone in
// reverse in one walk with the slacks of P5 (`undoRowDefinedColumns`), because each rule
// reads values the other writes; two singletons in a chain come back last first.
//
// - Nothing checks the equation afterwards. The row is gone, and x_j takes whatever value
//   closes it for the point it is given: a point that misses another row or a bound by a
//   tolerance still closes this row, up to the rounding of the sum, the difference and the
//   quotient. Measured on the 100 planted instances, three rule sets, 1,227 firings: the
//   row is missed by at most 1.0e-16 of the sum of the magnitudes of its terms and of b.
// - The value has no bound to stay in. With a tiny entry it is huge (b − r over a), which
//   is right in exact arithmetic and is what the returned point then looks like: one
//   column of a size the rest of the point does not have, and a row that holds only
//   because a product of a tiny and a huge number is taken. A quotient that overflows is
//   an infinity. The largest |x_j| on the planted family is 11.3.
//
// The directions (PRE-11.3; beyond §7.5, as for P5): in a ray the singleton moves by
// −(Σ a_ik·d_k) / a (`Presolve.freeSingletonRay`; `ray_keeps_row`, `ray_is_forced`,
// `ray_objective`, `ray_improves_iff`), in the same walk, for an engine's ray
// (`expandPrimalRay`) and for the presolve's own along a recorded improving column
// (`unboundedColumnRay()`). A column that improves forever and stood in a removed equation
// is no ray of the problem as given without it.
//
// The dual (PRE-11.4): y_i = c_j / a, from the cost and the entry of the step, and no other
// dual moves (`own_reduced_cost_zero`, `reduced_costs_agree`, `dual_objective_agrees`).
//
// - Which cost. Row PRE-11.4 says "the original cost". What is built is the cost of the
//   step, the working cost when the rule fired. The two are the same number unless an
//   earlier firing changed the cost, and then only the working cost is right: in a chain
//   the second singleton's cost as given is paid in part by the first row's dual.
// - Which costs the rest of the postsolve reads. `singletonClaim` and `forcingDual` read the
//   costs of the problem as given and all duals restored so far. That stays right beside
//   P6 because the reduced cost of a column k of a removed equation is the same number
//   either way: its cost as given less a_ik·y_i, or its cost in the reduced problem.
// - Where it is written: before the reverse walk (`Presolve.writeFreeSingletonDuals`), so
//   that a singleton row or a forcing row recorded after the firing, which is undone
//   before it, finds the dual in the reduced costs it reads.
// - A dual ray gets 0 on the row.
// - In doubles the singleton's reduced cost c_j − a·fl(c_j/a) is the rounding of the
//   quotient, at most 2⁻⁵³·|c_j|; where an earlier firing changed the cost, it is that and
//   the rounding of the earlier update.
//
// The basis (PRE-11.5): the singleton is basic and the logical of its row nonbasic, `.fixed`,
// in all four forms of `expandBasis`. The row comes back with one basic column, and the
// expanded basis is nonsingular exactly as the reduced one is, because the entry is not 0
// (`expanded_basis_injective`, `expanded_basis_surjective`; with the entry 0 it would be
// singular: `expanded_basis_needs_a_nonzero_entry`). `reduceBasis` drops the column and the
// row and changes no kept status, so an expanded basis reduces to the basis it came from.
// With duals, the basis expansion writes the duals of the removed equations before its
// walk, as `expandDual` does, so that the basis and the duals agree.

// Implied free columns (PRE-12.3). The rule takes a column with bounds that its row implies
// exactly as it takes a free one: the same reduction, cost update, step and postsolve. The
// bounds are dropped with the column and nothing records them. Why each part still holds
// (`ImpliedFreeColumns.lean`, Lean 4 over the rationals, with the test's τ ≥ 0):
//
// - The point. The value the postsolve gives the column, (b − Σ a_ik·x_k) / a, lies in
//   [xl − τ, xu + τ] whenever the other columns of the row lie in the working bounds the
//   test read (`expanded_within_bounds_of_box_pos`, `expanded_within_bounds_of_box_neg`;
//   the residual range rounded outward only widens what the test asks,
//   `outward_upper_pos` and its siblings). Those bounds only tighten afterwards, except
//   where `normalizeBounds` collapses crossed bounds of another column to their midpoint,
//   half the gap outside (the workspace's known exception); and an engine's point lies
//   in them to its own tolerance, which the entries of the row carry into the column.
// - The optimum. Every point that is feasible with the bounds is feasible without them, so
//   an optimum of the problem without them that satisfies them is an optimum with them
//   (`relaxed_optimum_is_optimal`), and with τ = 0 dropping them changes no feasible set
//   (`implied_bounds_change_no_feasible_set`). Where the postsolved value lies outside a
//   bound within τ, the point is feasible to the tolerance and its objective is a bound on
//   every point that satisfies the bounds exactly (`relaxed_optimum_is_a_bound`). The
//   transfer of the optimum through the removed equation is PRE-11's (`optimum_transfers`),
//   which reads no bound of the column.
// - The duals. The row's dual c_j / a leaves the column the reduced cost 0
//   (`own_reduced_cost_zero`), and a reduced cost of 0 is complementary wherever the
//   column lies between its bounds, on one of them or inside
//   (`zero_reduced_cost_is_complementary`): the bounds need no multiplier.
// - The basis. The column is basic and the row's logical nonbasic, as for a free column;
//   the entry is not 0, so the expanded basis is nonsingular as before. A basic column
//   may lie on a bound (the row's other columns at the bounds that attain the end of the
//   range): a degenerate basic column, which a basis allows.
// - The ray. In a direction of the other columns the column moves by −(Σ a_ik·d_k) / a. An
//   end at which the column has a finite bound is an end the row bounds (the test), so
//   every bound of the other columns that enters that end is finite and no direction that
//   keeps those bounds moves the residual, and with it the column, towards that end
//   without limit.
// - Circularity. The implied range is read from the working bounds of the row's other
//   columns. In mode `.full`, where the rule runs, no rule of `runPasses` derives a column
//   bound from a row with two or more active columns: bounds are written by the
//   singleton-row rule (a row with one active column, from the row's bounds), by integer
//   rounding and by the collapse of crossed bounds (the column's own bounds); P3 and P4
//   fix a column at a bound it has and remove it. So no bound of another column was
//   derived through this row from the bounds of the column. (Doubleton equations are
//   mode `.reduceMILP` and not built.)
//   In mode `.reduceMILP` that is no longer so: since step MPR-01.3 M1, bound tightening
//   by activity, runs in the pass in front of this rule, and it does derive a bound of
//   another column through this row from the bounds of the column (on `xj + xk = 5` with
//   xj ≥ 0 it writes xk ≤ 5, and xj is then implied free over xk in [0, 5]). What answers
//   it: M1 writes its bounds into the working box, and they are bounds of the reduced
//   problem. In exact arithmetic a point of the reduced problem lies inside them, so the
//   removed column comes back inside its bounds whichever row a bound of the box came
//   from: `p6_expands_implied_box` in `verification/lean/MILPReduction.lean`, whose
//   hypothesis is over the box of the reduced problem. With the tolerances (M1's
//   threshold and snap, τ of the test, a crossing M1 settles at the row's value) nothing
//   is proved; the guard is the check of the promises at the end of a run, described
//   next, which runs in mode `.reduceMILP` as in mode `.full`. HiGHS does it otherwise:
//   it keeps the implied bounds apart from the column bounds, each with the row it came
//   from, computes them from the columns' own bounds, and drops those a row gave when
//   the row changes or leaves.
//
// The promise is checked at the end (repair of the closing review's critical finding,
// 2026-12-13). The point above rests on the other columns of the row ending inside the box
// the test read. Two places break that box, by no more than the feasibility tolerance:
// a singleton row that asks a column that is not fixed for a value just outside its bounds
// gives it that value (`singletonRows()`), and `normalizeBounds` collapses bounds that cross
// by noise to their midpoint, half the gap outside every box read before, whether they
// crossed before the test read them (in the same pass) or in a later pass; the removed
// column then comes back outside its bound by the ratio of the two entries times half the
// gap, and nothing limits the ratio. So `impliedFreePromisesHold()` asks the test's
// question again after the passes, for every column the rule took with a finite bound,
// over the final working bounds of the columns its row had when it was taken: the same
// theorem (`expanded_within_bounds_of_box_pos`, `_neg`) with the final boxes for the boxes
// read. Where one does not hold, `Presolve.run` runs the passes again on a fresh workspace
// with `takesImpliedFree` off, the rule as it was before PRE-12.3 (free columns only),
// and that run's result is the result: at most two runs.

extension PresolveWorkspace {
    /// One term of a row's residual added to `sum`, rounded outward: not above the exact
    /// `sum + a·bound` when `down`, not below it otherwise. Exact where the product and the
    /// sum are (integer data of moderate size); otherwise the two exact remainders (of the
    /// product, by a fused operation, and of the sum, by an error-free sum) are taken off
    /// in magnitude and the result moved one double further. An infinite or NaN sum is
    /// returned as it is.
    static func addingOutward(_ sum: Double, _ a: Double, _ bound: Double, down: Bool) -> Double {
        let product = a * bound
        let total = sum + product
        guard total.isFinite else { return total }
        let productError = (-product).addingProduct(a, bound)
        let part = total - sum
        let sumError = (sum - (total - part)) + (product - part)
        if productError == 0 && sumError == 0 { return total }
        let lost = productError.magnitude + sumError.magnitude
        return down ? (total - lost).nextDown : (total + lost).nextUp
    }

    /// Whether every column that rule P6 took with a finite bound ("implied free", PRE-12.3)
    /// still has its bounds implied, now over the **final** working bounds: the test of
    /// `isImpliedFree` asked again after the passes (the header of this file says why).
    ///
    /// For each recorded step whose column has a finite working bound (a removed column
    /// keeps the bounds it left with), the range of `(rhs − Σ a_ik·x_k) / a` over the
    /// working bounds of the columns the row had when the rule fired: the active ones and
    /// those removed since (the reverse walk of the postsolve; a column that left before is
    /// in `rhs`). A removed column's working bounds hold the value it left with: equal for
    /// a fixed column and after a collapse, the bound it was fixed at among them for a
    /// forced, a dominated or an empty column, the slack's own range for a slack, and for a
    /// column of P6 its bounds, which its own step answers for. The sums are rounded
    /// outward, the difference and the quotient are as `impliedBounds` has them, and the
    /// comparison and τ (`impliedFreeTolerance(coefficient:)`) are those of `isImpliedFree`.
    /// A side that is infinite or a NaN where the column has a finite bound: not held.
    ///
    /// A column that rule P8 merged (PRE-16). When the merge step is undone in the walk,
    /// the removed column is in the problem again, with the bounds it left with, and the
    /// kept column is read with the bounds the step carries, those it had before the
    /// merge: a row that P6 removed before the merge was not among the rows the two
    /// columns were compared over, so they need not be multiples of one another there,
    /// and the postsolve gives each of them a value inside those bounds
    /// (`Presolve.splitMergedColumn`). A row that P6 removed after the merge is undone
    /// before it: it holds the merged column alone, with its final working bounds.
    ///
    /// O(steps + stored entries of the rows P6 removed). Reads, changes nothing; where a
    /// merge step is met, the two arrays of bounds are copied once.
    func impliedFreePromisesHold() -> Bool {
        var present = columnActive
        // The bounds the sums read: the working ones, and for the kept column of a merge
        // that has been undone, its own. Copied only when one is written.
        var boxLower = xl
        var boxUpper = xu
        let aT = lp.aT
        for index in steps.indices.reversed() {
            let step = steps[index]
            switch step {
            case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                present[column] = true
            case .forcingRow(_, _, let columns):
                for forced in columns { present[forced.column] = true }
            case .emptyRow, .singletonRow, .redundantRow, .relaxedRowSide, .duplicateRow:
                continue
            case .mergedColumn(let kept, let removed, _, let keptLower, let keptUpper, _, _):
                // Rule P8, the merge: for the steps recorded before it the two columns
                // are two again, each with its own bounds.
                present[removed] = true
                boxLower[kept] = keptLower
                boxUpper[kept] = keptUpper
            case .slackColumn(let column, _, _, _, _, _, _):
                present[column] = true
            case .doubleton(_, let removed, _, _):
                // The column was in the problem before the step, with the bounds it left
                // with (its partner took them over: MPR-03.4).
                present[removed] = true
            case .freeColumnSingleton(let column, let row, let a, _, let rhs):
                defer { present[column] = true }
                let lower = boxLower[column]
                let upper = boxUpper[column]
                if lower == -.infinity && upper == .infinity { continue }
                var least = 0.0
                var most = 0.0
                // The row as the rule read it: the compiled one, or what `record` kept of a
                // row that a doubleton equation had rewritten by then (MPR-03.6).
                func add(_ k: Int, _ w: Double) {
                    guard present[k], k != column, !(w == 0) else { return }
                    least = Self.addingOutward(least, w, w > 0 ? boxLower[k] : boxUpper[k], down: true)
                    most = Self.addingOutward(most, w, w > 0 ? boxUpper[k] : boxLower[k], down: false)
                }
                if let recorded = rowsAsRecorded[index] {
                    for (position, k) in recorded.columns.enumerated() { add(Int(k), recorded.values[position]) }
                } else {
                    for p in aT.range(ofColumn: row) { add(Int(aT.rowIndex[p]), aT.values[p]) }
                }
                let fromLeast = (rhs - least) / a
                let fromMost = (rhs - most) / a
                let impliedLower = a > 0 ? fromMost : fromLeast
                let impliedUpper = a > 0 ? fromLeast : fromMost
                let tolerance = impliedFreeTolerance(coefficient: a)
                // Written so that a NaN fails.
                if lower > -.infinity {
                    guard impliedLower.isFinite, lower - tolerance <= impliedLower else { return false }
                }
                if upper < .infinity {
                    guard impliedUpper.isFinite, impliedUpper <= upper + tolerance else { return false }
                }
            }
        }
        return true
    }

    /// The one entry of a free column singleton (rule P6; the header of this file says what
    /// one is): its row, an equation, and its coefficient, which is finite and not 0. `nil`
    /// for a column that is not one: a column that is not active, an integer column, one
    /// with no entry or with two or more entries that are not 0 in active rows, one whose
    /// single entry is not finite, one whose row does not have equal finite working
    /// bounds, and one with a finite working bound that its row does not imply
    /// (`isImpliedFree(column:row:coefficient:)`, PRE-12.3; a column with both bounds
    /// infinite is free and passes without the row being asked).
    ///
    /// Stored zeros are not counted, in whatever row they are. O(stored entries of the
    /// column), and it stops at the second entry; no allocation.
    func freeSingletonEntry(column j: Int) -> (row: Int, coefficient: Double)? {
        guard columnActive[j], allows(.freeColumnSingletons, column: j) else { return nil }
        let free = xl[j] == -.infinity && xu[j] == .infinity
        var row = -1
        var coefficient = 0.0
        for entry in entries(ofColumn: j) {
            let i = Int(entry.row)
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(entry.value == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = entry.value
        }
        guard row >= 0, coefficient.isFinite else { return nil }
        // An equation: equal bounds, and finite (the same infinity twice is no equation).
        guard rl[row] == ru[row], rl[row].isFinite else { return nil }
        // Free, or with bounds that this row implies (PRE-12.3).
        guard free || (takesImpliedFree && isImpliedFree(column: j, row: row, coefficient: coefficient)) else {
            return nil
        }
        return (row, coefficient)
    }

    /// Whether column `column` is a free column singleton in an equality row (rule P6,
    /// PRE-11.1): continuous, active, both working bounds infinite or implied by its row
    /// (`isImpliedFree`, PRE-12.3), exactly one entry that is not 0 in an active row, that
    /// entry finite, and the working bounds of that row equal and finite.
    /// `freeSingletonEntry(column:)` is the same test and gives the entry.
    func isFreeSingleton(column j: Int) -> Bool {
        freeSingletonEntry(column: j) != nil
    }
}

extension PresolveWorkspace {
    /// The cost of another column of a free singleton's row as the update computes it (rule
    /// P6): `c − q·w`, with `c` the column's working cost, `q` the quotient `c_j / a_ij` of the
    /// singleton and `w` the column's entry in the row. One fused operation, so the product
    /// is not rounded: the result is the exact `c − q·w` rounded once. With the rounding of
    /// `q` itself it is within `2⁻⁵³·|q·w|` and half a unit in its own last place of the
    /// exact `c − c_j·w / a_ij`. An entry of 0 (a stored zero) leaves `c` as it is. What the
    /// rule writes is `freeSingletonCost`, which reads this number.
    static func costAfterFreeSingleton(_ c: Double, quotient q: Double, entry w: Double) -> Double {
        c.addingProduct(-q, w)
    }

    /// The accounted rounding of `costAfterFreeSingleton`: what the rounding of the quotient
    /// `q = fl(c_j / a_ij)` can put into the cost of a column with the entry `w`, rounded
    /// once. A cost that is 0 in exact arithmetic is at most this in magnitude
    /// (`FreeColumnSingletonCost.lean`, `exact_zero_is_caught`, whose `Td` this is).
    ///
    /// - A quotient in the normal range is within `2⁻⁵³·|q|` of the exact one, and the result
    ///   is `2⁻⁵³·|q·w|` rounded once. The larger of the two factors is scaled by 2⁻⁵³ before
    ///   the product is taken: scaling by a power of two is exact (unless both factors are
    ///   below 2⁻⁹⁶⁹, and then the product is 0 whatever the order), so this is the number
    ///   `2⁻⁵³·fl(|q·w|)` of §7.2 wherever that is finite and not subnormal, and it stays
    ///   finite where `fl(|q·w|)` overflows (there §7.2's number is an infinity that would
    ///   write every cost as 0) and is rounded once, not twice, where it is subnormal.
    /// - A quotient that is subnormal, or that underflowed to 0, is rounded by up to half
    ///   the smallest subnormal whatever its size, which is more than `2⁻⁵³·|q|`: the result
    ///   is then 2⁻¹⁰⁷⁵·|w| rounded once. `exact_zero_is_caught` assumes the relative bound
    ///   and does not cover this case; `exact_zero_is_caught_abs` (section 9 of the same
    ///   file) does, with the absolute bound, and `the_subnormal_example` is a case where
    ///   the relative threshold would keep an exact zero as a cost.
    /// - `exactQuotient`: the singleton has no cost, the quotient is an exact 0 and nothing
    ///   was rounded. The result is 0.
    static func freeSingletonCostRounding(quotient q: Double, entry w: Double, exactQuotient: Bool) -> Double {
        if exactQuotient { return 0 }
        if q.magnitude < Double.leastNormalMagnitude {
            return Double.leastNonzeroMagnitude * (w.magnitude / 2)
        }
        let roundoff = Double.ulpOfOne / 2                  // 2⁻⁵³, the unit roundoff
        let scaled = q.magnitude >= w.magnitude ? (q * roundoff) * w : q * (w * roundoff)
        return scaled.magnitude
    }

    /// The cost rule P6 writes for another column of a free singleton's row (§7.2, P6 as
    /// revised): `costAfterFreeSingleton`, or `+0.0` where that is within the threshold of
    /// `zeroCost` (`Presolve.Options.ZeroCost` says what each case promises and leaves).
    ///
    /// - `.withinAccountedRounding`: `|cost| ≤ freeSingletonCostRounding`. Every cost that is
    ///   0 in exact arithmetic is written as 0 (`exact_zero_is_caught`), a cost that is kept
    ///   has the sign of the exact cost (`kept_cost_has_the_exact_sign`), and a cost written
    ///   as 0 was within `((1 + 2⁻⁵³)² + 1)·2⁻⁵³·|q·w|` of the exact one
    ///   (`written_zero_is_near_zero`).
    /// - `.withinRoundingFloor`: that threshold plus `CompiledLP.roundingFloorUnits` units in
    ///   the last place of the larger of `|c|` and `fl(|q·w|)` (`floor_is_never_stricter`,
    ///   `floor_written_zero_is_near_zero`, `floor_catches_rounded_data`). A product that
    ///   overflows counts as the largest finite double.
    ///
    /// A singleton without cost (`exactQuotient`) changes no cost and none is written as 0:
    /// the cost comes back as it went in. A cost that is not finite is never within a
    /// threshold and comes back as it is (the rule declines the column before it writes).
    static func freeSingletonCost(
        _ c: Double, quotient q: Double, entry w: Double, exactQuotient: Bool,
        zeroCost: Presolve.Options.ZeroCost
    ) -> Double {
        let cost = costAfterFreeSingleton(c, quotient: q, entry: w)
        if exactQuotient { return cost }
        var threshold = freeSingletonCostRounding(quotient: q, entry: w, exactQuotient: false)
        if zeroCost == .withinRoundingFloor {
            let product = Swift.min((q * w).magnitude, Double.greatestFiniteMagnitude)
            threshold += CompiledLP.roundingFloorUnits * Swift.max(c.magnitude, product).ulp
        }
        return cost.magnitude <= threshold ? 0 : cost
    }

    /// Rule P6 over the active columns (the header of this file has the rule, its proof and
    /// its limits): a free column singleton is removed together with its equality row, its
    /// cost moves onto the other columns of the row and into the objective constant. A cost
    /// that comes out within the rounding of its own update is written as 0
    /// (`freeSingletonCost`, `Presolve.Options.zeroCost`).
    /// Nothing to do where rows and columns are kept. The rule finds no infeasibility: a
    /// free column has no bounds to cross and an equation's two bounds are one number.
    ///
    /// One firing is one column and one row removed. O(stored entries of the active columns
    /// and of the rows taken) per pass.
    mutating func freeColumnSingletons() {
        guard removing, rules.contains(.freeColumnSingletons) else { return }
        for j in 0..<lp.n where columnActive[j] {
            guard let (row, coefficient) = freeSingletonEntry(column: j) else { continue }
            let cost = c[j]
            let rhs = rl[row]
            // q = c_j / a_ij, rounded once; the dual the postsolve gives the row.
            let quotient = cost / coefficient
            let constant = c0.addingProduct(quotient, rhs)
            // Nothing that is not a finite number is written: such a column is declined.
            guard quotient.isFinite, constant.isFinite else { continue }
            var finite = true
            let others = entries(ofRow: row)
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                if !Self.costAfterFreeSingleton(c[k], quotient: quotient, entry: entry.value).isFinite {
                    finite = false
                    break
                }
            }
            guard finite else { continue }
            // The other columns of the row: the cost moves, and the row leaves their count.
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                // A cost within the rounding of its own update is written as 0 (`zeroCost`).
                c[k] = Self.freeSingletonCost(
                    c[k], quotient: quotient, entry: entry.value, exactQuotient: cost == 0, zeroCost: zeroCost)
                columnCount[k] -= 1
            }
            c0 = constant
            rowActive[row] = false
            // A stored zero of the column in another active row: that row loses the entry
            // from its count and nothing else.
            for entry in entries(ofColumn: j) where Int(entry.row) != row && rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: 0, value: 0)
            }
            deactivate(column: j)
            record(
                .freeColumnSingleton(column: j, row: row, coefficient: coefficient, cost: cost, rhs: rhs),
                rule: .freeColumnSingletons)
            changed = true
        }
    }
}
