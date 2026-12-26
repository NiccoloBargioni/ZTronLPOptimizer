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
//     sign. But its sign says nothing, and since 2026-12-24 no column is recorded as improving
//     forever for it (§13.17 item 28, (c): five of 300 presolve runs on the planted instances
//     had such a record, and 46 of 1,995 on wider ones). Rule 4 and rule P4 ask
//     `dropRoundedCost(column:)` before they record. It holds the cost against what rounding can
//     have left in it, and no more: the measured error of the updates (`CostLoss.error`); where
//     the cost as given or a term of it has all its digits, half a unit in the last place of the
//     sum of the terms' sizes for each addition that it takes, in whatever order they were made,
//     and for a single term half a unit in the last place of the cost
//     (`costSumRounding`); and for each term one unit roundoff for each of c_j, a_ij and a_ik
//     that has all its digits or, where that is more, what computing `c_j·a_ik/a_ij` from them is
//     off by, in the worst of its three orders (`costTermRounding`). A number that ends in zeros (a
//     whole number, a short binary fraction) was not rounded, and adds nothing. A cost that is
//     meant to be 0 is within that (`a_meant_zero_is_caught` in `NearTwins.lean`), is then written as
//     0, and the column is judged without it; a cost beyond it has the sign of the one that was
//     meant (`a_kept_cost_has_the_meant_sign`), and the column is recorded as before. Nothing
//     changes for a column that would not be recorded: to write every such cost as 0 when it is
//     computed was tried, takes a hundred more columns out of the 1,995 problems, and made
//     one of them a problem that the simplex does not end on. The engines still put every
//     record to the ray check on the problem as given before they answer `unbounded` from it
//     (§4.1 as revised); a fall of a few units in the last place of its terms does not pass, so a
//     record that is no longer made cost a second solve and nothing else.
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
// - A cost that the update would lose keeps the column where it is (2026-12-23, §13.17 item
//   59 (j)). `c_k − q·a_ik` is one double: beside a product of 1e14 the costs 0.30 and 0.29
//   of two columns became one number, and every engine then took the dearer one. What the
//   optimum can lose is at most the error of each cost times what its column moves (`loss`,
//   attained: `loss_attained`, refuted without the error: `rounded_once_is_refuted`, in
//   `CostLoss.lean`); an engine that stops at reduced costs down to −τ, τ the dual
//   feasibility tolerance, leaves τ times that (`the_engine_leaves_as_much`). So the error
//   is measured, carried on (along a chain it is multiplied by the ratios:
//   `error_after_an_update`, `each_update_alone_refuted`), and the step is made where it is
//   at most τ, or 1e-7 of the smallest number that went into the cost where that is more
//   than 1 (`costLoss`, `costLossIsSmall`). HiGHS 1.16.1 takes quotient and product in
//   double-double and rounds the new cost once, as here, and asks nothing: on the model of
//   item 59 (j) its two costs are equal too. Where the tie goes the wrong way the simplex
//   run it makes over the LP as given, after the postsolve, mends it (1 iteration); a MIP
//   keeps the wrong answer.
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
//   half the gap outside (the workspace's known exception), and except where this rule
//   takes one of those columns later: it comes back within its own τ, not in its box ("The
//   columns behind a column" below). An engine's point lies in them to its own tolerance,
//   which the entries of the row carry into the column.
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
//   derived through this row from the bounds of the column. (A doubleton equation, where
//   `rules` names that rule, gives its bounds to the column that stays and leaves with
//   them, so no row is left that they were derived through.)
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
// The columns behind a column (2026-12-23). The test reads the bounds of the row's other
// columns, and one of those can leave later through a row of its own. It then comes back
// within τ of its bounds, not inside them, and the first column is out by that much times
// the ratio of the two entries, on top of what it missed already. One τ for each step says
// nothing about a chain: ten links `x_i = 10·x_{i+1} − 9`, every step within 1e-7, gave back
// x_0 = 1 for x_0 ≥ 101 (`each_step_alone_refuted` in `SingletonReach.lean`). So what a step
// misses is measured (`impliedFreeMiss`: 0 where the bounds are implied exactly) and goes
// with the columns of its row that stay (`ImpliedFreeLoad`): the largest miss behind each,
// and how much that grows per unit by which the column leaves its box. A column is taken
// when what stands behind it stays within its tolerance (`carried_above_pos` and its three
// siblings), and stays with its row otherwise. Growth alone refuses nothing: a chain whose
// bounds are implied exactly is taken whole, whatever its ratios multiply to
// (`exact_steps_are_kept`). The doubleton equations take part: what a column stands for
// through one is behind it here (`DoubletonLoad`), and a column that leaves through one
// hands on what this rule took behind it (`impliedFreeLoad(substituting:lower:upper:)`).
// HiGHS 1.16.1 has no such account: `HPresolve::isImpliedFree` asks each step for 1e-7 over
// the bounds of the row's columns, and what a chain has lost is left to the simplex run it
// makes over the LP as given after its postsolve.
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
// read, for a column that left at one value that value alone, and for a column the rule
// took later its bounds moved out by what its own step
// missed them by (`held_hull` in `SingletonReach.lean`: every column then comes back within
// its tolerance, however many steps lie between). That is also what sees two columns of one
// row whose misses add up, of which the account above keeps the larger
// (`two_partners_add_up`). Where one does not hold, `Presolve.run` runs the passes again on a fresh workspace
// with `takesImpliedFree` off, the rule as it was before PRE-12.3 (free columns only),
// and that run's result is the result: at most two runs.
//
// The rows that left before the column (2026-12-24). A column of this rule was in other rows
// once, or it would not be a singleton now, and some of them left because its bounds implied
// them: a row or a side of a row of rule P2, a row of one column (rule 2). The column within
// its tolerance is not enough for those: `1000·x0 + 1000·x2 ≤ 0.5`, removed over x0 ≤ 1 and
// x2 ≤ −0.9995, was missed by 9.9e-5 when x0 came back through `x0 − x1 = 9.9e-8` at
// 1 + 9.9e-8 (`columns_within_tolerance_are_not_enough` in
// `verification/lean/RemovedRows.lean`). So the same check reads each of them too, at its
// place among the steps and over the same boxes, and asks that no point there misses it by
// more than the incumbent rule of §4.1 admits (`removed_rows_hold`; `removedRowHolds`). A
// row none of whose columns can be out of its bounds is not read: it holds as it was judged.
// The other rules that take rows away:
//
// - P7 (duplicate rows): the removed row is a multiple of a kept one and is missed with it,
//   as many times more. It is read through the kept one (`largestMultiple`).
// - P3 (forcing rows): every column of the row left with it, at a value the postsolve gives
//   back as it is. None can leave through this rule afterwards.
// - A row without columns (rule 3) has none to come back, and the rows of this rule and of the
//   doubleton equations are closed by the value of the column that left with them.
// - P4, P5 and P8 take columns only.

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

    /// By how much the value `(rhs − rest) / a` of a column lies above `bound` (`above`) or
    /// below it, rounded up; 0 where it does not. The three operations are taken with
    /// their exact remainders, so with integer data of moderate size the 0 is exact, and
    /// otherwise the result is at most a few units in the last place of the terms too
    /// large. `.infinity` where a term is not a number. O(1).
    static func excess(rhs: Double, rest: Double, coefficient a: Double, bound: Double, above: Bool) -> Double {
        let difference = rhs - rest
        let restPart = difference - rhs
        let differenceError = (rhs - (difference - restPart)) - (rest + restPart)
        let product = a * bound
        let productError = (-product).addingProduct(a, bound)
        let gap = difference - product
        let productPart = gap - difference
        let gapError = (difference - (gap - productPart)) - (product + productPart)
        // (rhs − rest) − a·bound = gap + differenceError + gapError − productError, exactly.
        let lost = differenceError.magnitude + gapError.magnitude + productError.magnitude
        let beyond = (a > 0) == above ? gap : -gap
        let most = lost == 0 ? beyond : (beyond + 2 * lost).nextUp
        if most.isNaN { return .infinity }
        return most > 0 ? (most / a.magnitude).nextUp : 0
    }

    /// Whether every column that rule P6 took with a finite bound ("implied free", PRE-12.3)
    /// still has its bounds implied, now over the **final** working bounds: the test of
    /// `isImpliedFree` asked again after the passes (the header of this file says why).
    ///
    /// For each recorded step whose column has a finite working bound (a removed column
    /// keeps the bounds it left with), the range of `(rhs − Σ a_ik·x_k) / a` over the
    /// working bounds of the columns the row had when the rule fired: the active ones and
    /// those removed since (the reverse walk of the postsolve; a column that left before is
    /// in `rhs`). A removed column is read where the postsolve can put it: a fixed, a
    /// forced, a dominated or an empty column at the one value it left with (over the box it
    /// had, a run in which nothing is missed would be refused: `the_value_it_left_with` in
    /// `RemovedRows.lean`), a slack over its own range, and a column of P6 over its bounds,
    /// each moved out by what that column's own step can miss it by
    /// (`excess`). The sums are rounded outward, the difference and the quotient are as
    /// `impliedBounds` has them, and the comparison and τ
    /// (`impliedFreeTolerance(coefficient:)`) are those of `isImpliedFree`; where a bound
    /// that was moved out is among those read, with `allowedImpliedMiss` for τ, which leaves
    /// room for the rounding of a bound of any size.
    /// A side that is infinite or a NaN where the column has a finite bound: not held.
    ///
    /// And whether every row and every side that left because the bounds of its columns imply
    /// it (rule P2, and rule 2 for a row of one column) still holds where such a column comes
    /// back: a row with a column that can be out of its bounds is read at its own step, over
    /// the bounds as the walk has them there (`removedRowHolds`; "The rows that left before the
    /// column" in the header).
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
    /// O(steps + stored entries of the rows P6 removed), and where a column can miss a bound
    /// also those of the rows that rules P2 and 2 removed before it. Reads, changes nothing;
    /// where a column left at a value, a merge step is met or a column can miss a bound, the
    /// two arrays of bounds are copied once.
    func impliedFreePromisesHold() -> Bool {
        var present = columnActive
        // The bounds the sums read: the working ones, for a column that left at a value that
        // value twice, and for the kept column of a merge that has been undone, its own.
        // Copied only when one is written.
        var boxLower = xl
        var boxUpper = xu
        // The columns of P6 whose bounds were moved out by what their own steps can miss.
        var movedOut: Set<Int> = []
        // The sides of the steps `.relaxedRowSide` that the walk has not met yet.
        var relaxedSides = freedSides[...]
        let aT = lp.aT
        for index in steps.indices.reversed() {
            let step = steps[index]
            switch step {
            case .fixedColumn(let column, let value), .emptyColumn(let column, let value, _),
                .dominatedColumn(let column, let value, _):
                present[column] = true
                (boxLower[column], boxUpper[column]) = (value, value)
            case .forcingRow(_, _, let columns):
                for forced in columns {
                    present[forced.column] = true
                    (boxLower[forced.column], boxUpper[forced.column]) = (forced.value, forced.value)
                }
            case .emptyRow, .duplicateRow:
                continue
            case .redundantRow(let row), .singletonRow(let row, _, _, _, _):
                // Nothing writes a row that has left: its sides and entries are those it had.
                guard !movedOut.isEmpty else { continue }
                guard removedRowHolds(
                    row, lower: rl[row], upper: ru[row], entries: entries(ofRow: row),
                    present: present, boxLower: boxLower, boxUpper: boxUpper, movedOut: movedOut)
                else { return false }
            case .relaxedRowSide(let row, let upper):
                let side = relaxedSides.popLast()
                guard !movedOut.isEmpty, let side else { continue }
                let (least, most) = upper ? (-Double.infinity, side.bound) : (side.bound, Double.infinity)
                let holds =
                    if let rewritten = side.entries {
                        removedRowHolds(
                            row, lower: least, upper: most,
                            entries: rewritten.columns.indices.lazy.map {
                                (column: rewritten.columns[$0], value: rewritten.values[$0])
                            },
                            present: present, boxLower: boxLower, boxUpper: boxUpper, movedOut: movedOut)
                    } else {
                        removedRowHolds(
                            row, lower: least, upper: most,
                            entries: aT.range(ofColumn: row).lazy.map {
                                (column: aT.rowIndex[$0], value: aT.values[$0])
                            },
                            present: present, boxLower: boxLower, boxUpper: boxUpper, movedOut: movedOut)
                    }
                guard holds else { return false }
            case .mergedColumn(let kept, let removed, _, let keptLower, let keptUpper, _, _):
                // Rule P8, the merge: for the steps recorded before it the two columns
                // are two again, each with its own bounds.
                present[removed] = true
                boxLower[kept] = keptLower
                boxUpper[kept] = keptUpper
                movedOut.remove(kept)
            case .slackColumn(let column, _, _, _, _, _, _):
                present[column] = true
            case .doubleton(_, let removed, let kept, let record):
                // The column was in the problem before the step, with the bounds it left
                // with (its partner took them over: MPR-03.4), and where its partner can be
                // out of its box, with what the equation makes of that.
                present[removed] = true
                guard movedOut.contains(kept) else { continue }
                for end in [boxLower[kept], boxUpper[kept]] where end.isFinite {
                    let value = Presolve.doubletonValue(kept: end, record: record)
                    // Written so that a NaN fails.
                    if boxLower[removed] > -.infinity && !(value >= boxLower[removed]) {
                        guard value >= xl[removed] - feasibility - LinearPropagator.roundoff * xl[removed].magnitude
                        else { return false }
                        boxLower[removed] = value.nextDown
                        movedOut.insert(removed)
                    }
                    if boxUpper[removed] < .infinity && !(value <= boxUpper[removed]) {
                        guard value <= xu[removed] + feasibility + LinearPropagator.roundoff * xu[removed].magnitude
                        else { return false }
                        boxUpper[removed] = value.nextUp
                        movedOut.insert(removed)
                    }
                }
            case .freeColumnSingleton(let column, let row, let a, _, let rhs):
                defer { present[column] = true }
                let lower = boxLower[column]
                let upper = boxUpper[column]
                if lower == -.infinity && upper == .infinity { continue }
                var least = 0.0
                var most = 0.0
                var readsOneMovedOut = false
                // The row as the rule read it: the compiled one, or what `record` kept of a
                // row that a doubleton equation had rewritten by then (MPR-03.6).
                func add(_ k: Int, _ w: Double) {
                    guard present[k], k != column, !(w == 0) else { return }
                    least = Self.addingOutward(least, w, w > 0 ? boxLower[k] : boxUpper[k], down: true)
                    most = Self.addingOutward(most, w, w > 0 ? boxUpper[k] : boxLower[k], down: false)
                    if !movedOut.isEmpty && movedOut.contains(k) { readsOneMovedOut = true }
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
                    let allowed = readsOneMovedOut ? allowedImpliedMiss(of: lower, coefficient: a) : tolerance
                    guard impliedLower.isFinite, lower - allowed <= impliedLower else { return false }
                    let miss = Self.excess(
                        rhs: rhs, rest: a > 0 ? most : least, coefficient: a, bound: lower, above: false)
                    if miss > 0 {
                        boxLower[column] = (lower - miss).nextDown
                        movedOut.insert(column)
                    }
                }
                if upper < .infinity {
                    let allowed = readsOneMovedOut ? allowedImpliedMiss(of: upper, coefficient: a) : tolerance
                    guard impliedUpper.isFinite, impliedUpper <= upper + allowed else { return false }
                    let miss = Self.excess(
                        rhs: rhs, rest: a > 0 ? least : most, coefficient: a, bound: upper, above: true)
                    if miss > 0 {
                        boxUpper[column] = (upper + miss).nextUp
                        movedOut.insert(column)
                    }
                }
            }
        }
        return true
    }

    /// Whether row `row`, which left the problem as `lower ≤ Σ w·x ≤ upper` because the bounds
    /// of its columns imply it, holds over the boxes `boxLower`, `boxUpper` that
    /// `impliedFreePromisesHold()` has when its walk meets the row. `true` without a judgement
    /// where none of the row's columns is in `movedOut`.
    ///
    /// `entries` are those of the row when it left, of which the columns in `present` count.
    /// The two sums are rounded outward. What a side may be missed by is what the incumbent
    /// rule of §4.1 lets a point miss it by (`IncumbentRule.admits`, in the module
    /// ZTronLPBranchAndBound): the tolerance of P2 (`removalTolerance(row:largest:)`), and
    /// `LinearPropagator.roundoff` times the size of the terms, those that had moved into the
    /// side among them. So a row is not refused for the rounding of its own terms, whatever
    /// their size.
    private func removedRowHolds(
        _ row: Int, lower: Double, upper: Double, entries: some Sequence<(column: Int32, value: Double)>,
        present: [Bool], boxLower: [Double], boxUpper: [Double], movedOut: Set<Int>
    ) -> Bool {
        var least = 0.0
        var most = 0.0
        var sizeOfLeast = shift(row: row, side: .lower)
        var sizeOfMost = shift(row: row, side: .upper)
        var largest = 0.0
        var readsOneMovedOut = false
        for (column, w) in entries {
            let k = Int(column)
            guard present[k], !(w == 0) else { continue }
            let low = w > 0 ? boxLower[k] : boxUpper[k]
            let high = w > 0 ? boxUpper[k] : boxLower[k]
            least = Self.addingOutward(least, w, low, down: true)
            most = Self.addingOutward(most, w, high, down: false)
            sizeOfLeast += (w * low).magnitude
            sizeOfMost += (w * high).magnitude
            largest = Swift.max(largest, w.magnitude)
            if movedOut.contains(k) { readsOneMovedOut = true }
        }
        guard readsOneMovedOut else { return true }
        let tolerance = removalTolerance(row: row, largest: largest)
        // Written so that a NaN fails, and a term without an end: its size is not finite.
        let lowerHolds =
            lower == -.infinity
            || (sizeOfLeast.isFinite && least >= lower - (tolerance + LinearPropagator.roundoff * sizeOfLeast))
        let upperHolds =
            upper == .infinity
            || (sizeOfMost.isFinite && most <= upper + (tolerance + LinearPropagator.roundoff * sizeOfMost))
        return lowerHolds && upperHolds
    }

    /// What stands behind a column in the tests of rule P6 ("The columns behind a column" in
    /// the header of this file): the columns the rule took whose bounds were implied over
    /// this one's, directly or through another column the rule has taken since. A miss is
    /// a share of what the column that is out may miss (`allowedImpliedMiss`), so 1 is the
    /// limit for every column alike.
    struct ImpliedFreeLoad: Sendable, Equatable {
        /// One of the two directions in which the column can leave its box.
        struct Side: Sendable, Equatable {
            /// The largest miss of a bound that this direction pushes at, while the column
            /// is still in its box.
            var miss = 0.0
            /// By how much that grows, at most, per unit beyond the box.
            var growth = 0.0

            /// The largest miss once the column can be out by `excess` on this side.
            func miss(outBy excess: Double) -> Double {
                excess > 0 && growth > 0 ? miss + growth * excess : miss
            }

            /// Whether what this direction pushes at stays within its limit once the column
            /// is out by `excess`. A column that is not out pushes at nothing.
            func holds(outBy excess: Double) -> Bool {
                // Written so that a NaN does not hold.
                excess <= 0 || miss(outBy: excess) <= 1
            }

            /// Takes on what stands behind another column, of which this one moves
            /// `size` units per unit of its own.
            mutating func take(_ other: Side, size: Double) {
                miss = Swift.max(miss, other.miss)
                growth = Swift.max(growth, size * other.growth)
            }
        }
        /// Above the upper bound.
        var above = Side()
        /// Below the lower bound.
        var below = Side()
    }

    /// How far a column that rule P6 takes may come back outside its bound `bound` once the
    /// columns of its row have left too: τ of the test, and `LinearPropagator.roundoff` of
    /// the bound for the rounding of the way there, which counts only beside a bound of
    /// 1e4 or more. O(1).
    func allowedImpliedMiss(of bound: Double, coefficient: Double) -> Double {
        impliedFreeTolerance(coefficient: coefficient) + LinearPropagator.roundoff * bound.magnitude
    }

    /// How far column `column` can come back below its lower and above its upper bound once
    /// it has the value that the equation `row` leaves it, while the row's other columns
    /// are in their working bounds; 0 for a bound it cannot miss and for an infinite one.
    /// Reads the residuals `isImpliedFree(column:row:coefficient:)` read. O(1).
    ///
    /// - Precondition: as for `impliedBounds(column:row:coefficient:)`, and the row is an
    ///   equation.
    func impliedFreeMiss(column: Int, row: Int, coefficient a: Double) -> (below: Double, above: Double) {
        let lower = xl[column]
        let upper = xu[column]
        if lower == -.infinity && upper == .infinity { return (0, 0) }
        let least = activity.minActivityBelow(row, withoutEntry: a, lower: lower, upper: upper)
        let most = activity.maxActivityAbove(row, withoutEntry: a, lower: lower, upper: upper)
        func miss(_ bound: Double, _ rest: Double, above: Bool) -> Double {
            bound.isFinite ? Self.excess(rhs: rl[row], rest: rest, coefficient: a, bound: bound, above: above) : 0
        }
        return (miss(lower, a > 0 ? most : least, above: false), miss(upper, a > 0 ? least : most, above: true))
    }

    /// What a column of `row` that stays takes on when `column` leaves through that
    /// equation, per unit of the value of `column` (`carry(_:to:ratio:)` has the ratio);
    /// or `nil` where a column behind `column` could then be out by more than it may, and
    /// the column stays. A column that misses no bound of its own is always taken. The
    /// columns it stands for through doubleton equations (`DoubletonLoad`, which has one
    /// number for both directions) are behind it like those of this rule. O(1).
    ///
    /// - Precondition: `freeSingletonEntry(column:)` answered `row` and `coefficient`.
    func impliedFreeLoad(leaving column: Int, row: Int, coefficient: Double) -> ImpliedFreeLoad? {
        var load = impliedFreeLoads[column] ?? ImpliedFreeLoad()
        if let doubleton = doubletonLoads[column] {
            let side = ImpliedFreeLoad.Side(miss: doubleton.miss / feasibility, growth: doubleton.growth / feasibility)
            load.above.take(side, size: 1)
            load.below.take(side, size: 1)
        }
        let miss = impliedFreeMiss(column: column, row: row, coefficient: coefficient)
        guard load.above.holds(outBy: miss.above), load.below.holds(outBy: miss.below) else { return nil }
        load.above.miss = load.above.miss(outBy: miss.above)
        load.below.miss = load.below.miss(outBy: miss.below)
        // The column itself is behind the others from here on.
        for (bound, out, side) in [
            (xl[column], miss.below, \ImpliedFreeLoad.below), (xu[column], miss.above, \ImpliedFreeLoad.above),
        ] where bound.isFinite {
            let allowed = allowedImpliedMiss(of: bound, coefficient: coefficient)
            load[keyPath: side].take(ImpliedFreeLoad.Side(miss: out / allowed, growth: 1 / allowed), size: 1)
        }
        return load
    }

    /// What the kept column of `doubleton` takes on of what this rule took behind the
    /// removed one, per unit of the removed one (`carry(_:to:ratio:)`), with `lower`,
    /// `upper` the box the kept column gets; or `nil` where a column behind one of the two
    /// could be out by more than it may: behind the removed one by what its value misses its
    /// bounds at the ends of that box, behind the kept one where that box is wider than its
    /// own (ends that crossed). O(1).
    func impliedFreeLoad(substituting doubleton: Doubleton, lower: Double, upper: Double) -> ImpliedFreeLoad? {
        if impliedFreeLoads.isEmpty { return ImpliedFreeLoad() }
        let j = doubleton.removed
        let k = doubleton.kept
        if let own = impliedFreeLoads[k] {
            guard own.below.holds(outBy: xl[k] - lower), own.above.holds(outBy: upper - xu[k]) else { return nil }
        }
        guard var load = impliedFreeLoads[j] else { return ImpliedFreeLoad() }
        var below = 0.0
        var above = 0.0
        for end in [lower, upper] where end.isFinite {
            let value = doubleton.removedValue(at: end)
            if xl[j].isFinite { below = Swift.max(below, xl[j] - value) }
            if xu[j].isFinite { above = Swift.max(above, value - xu[j]) }
        }
        guard load.above.holds(outBy: above), load.below.holds(outBy: below) else { return nil }
        load.above.miss = load.above.miss(outBy: above)
        load.below.miss = load.below.miss(outBy: below)
        return load
    }

    /// Column `k` takes on `load`, what stands behind a column that has left and whose value
    /// moves by `ratio` per unit of column `k`: for a positive ratio the same way, for a
    /// negative one the other way (`carried_above_pos`, `carried_above_neg` and their
    /// siblings). O(1).
    mutating func carry(_ load: ImpliedFreeLoad, to k: Int, ratio: Double) {
        var carried = impliedFreeLoads[k] ?? ImpliedFreeLoad()
        carried.above.take(ratio > 0 ? load.above : load.below, size: ratio.magnitude)
        carried.below.take(ratio > 0 ? load.below : load.above, size: ratio.magnitude)
        impliedFreeLoads[k] = carried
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

    /// What is known of a working cost that updates have written, as the header of this file
    /// says ("A cost that the update would lose").
    struct CostLoss: Sendable, Equatable {
        /// How far the working cost may be from the one of exact arithmetic. Measured: 0 where
        /// no update rounded anything.
        var error = 0.0
        /// The smallest magnitude, 0 left out, among the numbers the cost was put together
        /// from: the cost as given and each product taken off it.
        var smallest = Double.infinity
        /// What the updates by rule P6 have taken off the cost: how many terms, the sum of their
        /// sizes, and the sum of what rounding can have left in them before the presolve read
        /// their numbers (`costTermRounding`). Read by `costDataRounding(column:)` alone.
        var terms = 0
        var termSize = 0.0
        var termRounding = 0.0
    }

    /// Whether a number has all its digits, so that it can be the rounding of another one: not a
    /// whole number of up to 53 bits, nor a multiple of `CoreConstants.exactDifferenceUnits` units
    /// in its last place, as short binary fractions are. A number that was rounded ends so by
    /// chance once in 8192 times, and is then taken for exact. O(1).
    static func mayBeRounded(_ value: Double) -> Bool {
        if value.magnitude <= 0x1p53, value == value.rounded() { return false }
        return cancellationRounding(of: value, terms: value.magnitude) > 0
    }

    /// What can have been rounded away where the cost `c`, as the problem has it, was summed from
    /// `count` terms whose sizes add up to `size`, in whatever order: half a unit in the last
    /// place of `size` for each of the `count − 1` additions, since no partial sum is larger
    /// (`a_sum_in_any_order`, `no_partial_sum_is_larger` in `NearTwins.lean`), and for one term
    /// half a unit in the last place of `c`, the number that was written down. 0 where nothing
    /// says that the sum was rounded: `c` does not have all its digits (`mayBeRounded(_:)`) and
    /// neither had a term (`areRounded`). `c` alone does not say it: where the terms cancel, it
    /// ends in zeros and was rounded all the same. O(1).
    static func costSumRounding(_ c: Double, terms size: Double, count: Int, areRounded: Bool) -> Double {
        guard c.isFinite, areRounded || mayBeRounded(c) else { return 0 }
        if count < 2 { return c.ulp / 2 }
        let largest = Swift.max(c.magnitude, Swift.min(size, Double.greatestFiniteMagnitude))
        return Double(count - 1) * (largest.ulp / 2)
    }

    /// What rounding can have left in the term `cost·w/a` of another column's cost before rule P6
    /// takes it off: a unit roundoff of the term for each of the three numbers that has all its
    /// digits (they were rounded when they were written down, and the term was not), or what the
    /// term is off by when it is computed from them (they were not, and the term was), whichever is
    /// more. Whoever wrote the term may have computed it as `(cost·w)/a`, as `(cost/a)·w` or as
    /// `cost·(w/a)`: the one that is off by the most counts. 0 for whole numbers that give the
    /// exact term in each order, as 1·3/3 does. `q` is `fl(cost/a)`. 0 as well where the term is
    /// not finite. O(1).
    static func costTermRounding(cost: Double, coefficient a: Double, entry w: Double, quotient q: Double) -> Double {
        let product = cost * w
        guard product.isFinite, (product / a).isFinite else { return 0 }
        // `cost·w` is `product + tail` exactly, so this is how far `term` is from `cost·w/a`.
        let tail = (-product).addingProduct(cost, w)
        func distance(_ term: Double) -> Double {
            term.isFinite ? (((-product).addingProduct(term, a) - tail) / a).magnitude : 0
        }
        let computed = Swift.max(distance(product / a), distance(q * w), distance(cost * (w / a)))
        let numbers = (mayBeRounded(cost) ? 1.0 : 0) + (mayBeRounded(a) ? 1 : 0) + (mayBeRounded(w) ? 1 : 0)
        return Swift.max(computed, numbers * (Double.ulpOfOne / 2) * (q * w).magnitude)
    }

    /// How far the working cost of `column` may be, for what was rounded in the numbers of the
    /// problem before the presolve read them, from the cost that was meant: the roundings of the
    /// terms that rule P6 has taken off it and of the sum that it was. 0 where the rule has taken
    /// none. O(1).
    func costDataRounding(column k: Int) -> Double {
        guard let loss = costLosses[k], loss.terms > 0 else { return 0 }
        return loss.termRounding
            + Self.costSumRounding(lp.c[k], terms: loss.termSize, count: loss.terms, areRounded: loss.termRounding > 0)
    }

    /// Asked by rule 4 (`emptyColumns()`) and by rule P4 (`dominance(column:)`) before they record
    /// `column` as one that improves forever: whether its working cost, not 0, is no more than what
    /// the updates of rule P6 and the numbers they read can have left of a cost that is meant to
    /// be 0 (`costDataRounding(column:)`, `CostLoss.error`). Then the cost is written as 0 and its
    /// size goes into the error; the rule judges the column again. Otherwise nothing changes: the
    /// cost has the sign of the one that was meant. False as well for a column whose cost no
    /// update by rule P6 has touched: the cost of the problem as given is taken at its word. O(1).
    @discardableResult
    mutating func dropRoundedCost(column k: Int) -> Bool {
        guard c[k] != 0, var loss = costLosses[k], loss.terms > 0 else { return false }
        let known = costDataRounding(column: k) + loss.error
        // Not finite where the terms are not: then nothing is known.
        guard known.isFinite, c[k].magnitude <= known else { return false }
        loss.error = (loss.error + c[k].magnitude) * (1 + 4 * Double.ulpOfOne)
        costLosses[k] = loss
        c[k] = 0
        return true
    }

    /// What is known of the cost of `column` once `written` stands for its working cost less
    /// the product of `factors`, a product that may itself be off by `productError`
    /// (`error_after_an_update` in `verification/lean/CostLoss.lean`). O(1).
    func costLoss(
        column k: Int, factors: (Double, Double), productError: Double, written: Double
    ) -> CostLoss {
        let c = self.c[k]
        var loss = costLosses[k] ?? CostLoss(error: 0, smallest: c == 0 ? .infinity : c.magnitude)
        let product = factors.0 * factors.1
        if product != 0 { loss.smallest = Swift.min(loss.smallest, product.magnitude) }
        // The product and the difference, each in two exact parts, less what is written.
        let productRest = (-product).addingProduct(factors.0, factors.1)
        let sum = c - product
        let back = sum - c
        let sumRest = (c - (sum - back)) - (product + back)
        let rounded = ((sum - written) + (sumRest - productRest)).magnitude
        let added = productError + rounded
        if added != 0 { loss.error = (loss.error + added) * (1 + 4 * Double.ulpOfOne) }
        return loss
    }

    /// Whether a cost of which `loss` is known may be written for a column that can move by
    /// `range`: its error is at most the dual feasibility tolerance, per unit of the column or
    /// over a range shorter than that; relative to the smallest number that went into the cost
    /// where that is above 1. O(1).
    func costLossIsSmall(_ loss: CostLoss, range: Double) -> Bool {
        // Written so that a NaN is not small.
        loss.error == 0 || loss.error * Swift.min(1, range) <= dualFeasibility * Swift.max(1, loss.smallest)
    }

    /// Rule P6 over the active columns (the header of this file has the rule, its proof and
    /// its limits): a free column singleton is removed together with its equality row, its
    /// cost moves onto the other columns of the row and into the objective constant. A cost
    /// that comes out within the rounding of its own update is written as 0
    /// (`freeSingletonCost`, `Presolve.Options.zeroCost`).
    /// Nothing to do where rows and columns are kept. The rule finds no infeasibility: a
    /// free column has no bounds to cross and an equation's two bounds are one number.
    /// A column whose removal would take one that left before it out of its bounds is left
    /// where it is (`impliedFreeLoad(leaving:row:coefficient:)`), and so is one whose cost
    /// would take the digits of another column's (`costLoss`).
    ///
    /// One firing is one column and one row removed. O(stored entries of the active columns
    /// and of the rows taken) per pass.
    mutating func freeColumnSingletons() {
        guard removing, rules.contains(.freeColumnSingletons) else { return }
        for j in 0..<lp.n where columnActive[j] {
            guard let (row, coefficient) = freeSingletonEntry(column: j) else { continue }
            // A column that would take one behind it out of its bounds stays.
            guard let load = impliedFreeLoad(leaving: j, row: row, coefficient: coefficient) else { continue }
            let cost = c[j]
            let rhs = rl[row]
            // q = c_j / a_ij, rounded once; the dual the postsolve gives the row.
            let quotient = cost / coefficient
            let constant = c0.addingProduct(quotient, rhs)
            // Nothing that is not a finite number is written: such a column is declined.
            guard quotient.isFinite, constant.isFinite else { continue }
            // How far q may be from the exact c_j / a_ij: what the division left, and what
            // the updates of c_j did.
            let residual = cost.addingProduct(-quotient, coefficient).magnitude + (costLosses[j]?.error ?? 0)
            let quotientError = residual / coefficient.magnitude
            // What was rounded in the numbers behind c_j, where updates have written it.
            let singletonRounding = costDataRounding(column: j)
            var isKept = true
            var losses: [(column: Int, loss: CostLoss)] = []
            let others = entries(ofRow: row)
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                // A cost within the rounding of its own update is written as 0 (`zeroCost`).
                let written = Self.freeSingletonCost(
                    c[k], quotient: quotient, entry: entry.value, exactQuotient: cost == 0, zeroCost: zeroCost)
                guard written.isFinite else {
                    isKept = false
                    break
                }
                if cost == 0, residual == 0 { continue }
                var loss = costLoss(
                    column: k, factors: (quotient, entry.value), productError: quotientError * entry.value.magnitude,
                    written: written)
                guard costLossIsSmall(loss, range: xu[k] - xl[k]) else {
                    isKept = false
                    break
                }
                // The term that is taken off, and what was rounded in it before (`dropRoundedCost`).
                if cost != 0 {
                    loss.terms += 1
                    loss.termSize += (quotient * entry.value).magnitude
                    loss.termRounding +=
                        Self.costTermRounding(cost: cost, coefficient: coefficient, entry: entry.value, quotient: quotient)
                        + singletonRounding * (entry.value.magnitude / coefficient.magnitude)
                }
                losses.append((k, loss))
            }
            guard isKept else { continue }
            for (k, loss) in losses { costLosses[k] = loss }
            // The other columns of the row: the cost moves, and the row leaves their count.
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                // A cost within the rounding of its own update is written as 0 (`zeroCost`).
                c[k] = Self.freeSingletonCost(
                    c[k], quotient: quotient, entry: entry.value, exactQuotient: cost == 0, zeroCost: zeroCost)
                columnCount[k] -= 1
                // (A whole number is never out of its box, and P6 takes no integer column.)
                if load != ImpliedFreeLoad(), !isInteger[k], !(entry.value == 0) {
                    carry(load, to: k, ratio: -entry.value / coefficient)
                }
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
