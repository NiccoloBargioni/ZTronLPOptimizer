# DoubletonDuals.lean: report (model claude-opus-5-6)

## False as worded, and the nearest true statement

1. **"If the bound of x_k that is active came from x_j" (design §7.8, MPR-04.1/.2) does not decide when x_k is fixed
   in the reduced problem.** `Y4d_wrong_end_refuted`: `x_j + x_k = 4`, x_j in [0, 2], x_k in [0, 2]; reduced box
   [2, 2], lower end from x_j, upper end x_k's own. With cost `x_k` (d'_k = 1) the first formula leaves d_k = 1 at an
   upper bound; with cost `−x_k` (d'_k = −1) the second leaves d_j = 1 at an upper bound; no statuses repair either.
   True: take the end by the sign of d'_k (lower if > 0, upper if < 0), then ask who supplied THAT end
   (`Y4d_choose_is_right`). For d'_k = 0 the two formulae give the same y_i (`Y4d_formulae_agree_iff`).
2. **"x_k as it was" is false in the same fixed case** (not in the brief). `Y4d_status_as_it_was_refuted`: the reduced
   status may be `fixed` or `atLower` while the original x_k is at its UPPER bound of a proper interval. True: the
   status is that of the end chosen, against the original bounds (`endStatus`).
3. **"Without duals: x_j basic" (MPR-04.3) is false as a usable rule.** `Y7_always_xj_basic_refuted`: `x_j + x_k = 4`,
   x_j in [0, 2], x_k in [0, 5]; the basis is nonsingular (`Y7_it_is_a_basis`) but its basic solution is (4, 0) or
   (−1, 5), both infeasible. True: `Y7_without_duals`, the choice by x_k's status and the supplier of that end.
4. **The brief's "at EITHER of its own bounds x_j is outside" is false in general** (`Y7_other_side_refuted`, x_k ≤ 3).
   True: the own bound on the SAME side as the transferred end puts x_j outside (`Y7_own_lower_is_outside`,
   `Y7_own_upper_is_outside`).
5. **Y5 needs one more hypothesis** (`hfree`): a free row whose logical is nonbasic "free, at 0" has activity a_rj·p,
   not 0, in the original (`Y5_free_row_refuted`). Its y is 0, so the duals stay right; only the status is wrong.

## Claim by claim

- Y1 `Y1_identity`, `Y1_other_columns`: true.
- Y2 `Y2_xj_basic`: true.
- Y3 `Y3_transferred`, `Y3_rests_on_its_bound`, `Y3_sign`, `Y3_four_cases`: true, all four sign cases.
- Y4 (a) `Y4a_first_formula_at_a_transferred_end`; (b) `Y4b_second_formula_at_an_own_bound`; (c) `Y4c_tie`;
  (d) `Y4d_choose_is_right`, `Y4d_wrong_end_refuted`, `Y4d_choose_on_the_instance`, `Y4d_two_transferred_ends`
  (then l_j = u_j), `Y4d_formulae_agree_iff`, `Y4d_status_as_it_was_refuted`.
- Y5 `Y5_primal`, `Y5_dual` (the other rows keep their duals' signs), `Y5_KKT` (every admissible choice), `Y5_choose`
  (the computable rule), `Y5_optimal` (KKT implies optimal; weak duality proved here), any m, n.
- Y6 `Y6_count`, `Y6_nonsingular`, `Y6_spans`; failure at 0: `Y6c_needs_aj` (own-bound case), `Y6c_needs_ak`.
- Y7 the names above, `Y7_duals_only_matter_when_fixed` (outside the fixed case the choice needs no duals),
  `Y7_fixed_case_undecided` (in it both choices are primal admissible, each optimal for one cost only).
- Y8 `Y8_optimal_basis`, `Y8_choose` (ties included): whatever basic solution and multipliers a simplex computes from
  the basis are feasible with the right signs. `Y8_example`: a model with two other rows and one other column.
- Y9 (a) `Y9a_inequality_refuted`; (b) `Y9b_third_column`, `Y9b_instance_refuted`; (c) `Y9c_rounded_end_refuted`:
  Y3 to Y8 are for the LP (`.full`), not for bounds rounded for an integer x_k; (d) no theorem: Y1 is exact for the
  y_r as given, so the formulae add only the rounding of their own sum and one division; (e) the group's note is
  right, with the exception of item 1.

## What the Swift author must do differently from the rows

1. Compute d'_k = c'_k − Σ a'_rk·y_r (or d_k after the first formula: the same number, Y2). x_k basic or free
   nonbasic: x_j basic, first formula. Otherwise take the end: lower if d'_k > 0, upper if d'_k < 0, by the status if
   0. That end supplied by x_j: x_k basic, x_j at the bound that supplied it, second formula. Otherwise: x_j basic,
   first formula. The two ends need separate suppliers; one "came from x_j" flag is not enough.
2. Write the status of x_k from the chosen end and x_k's bounds BEFORE the step (`fixed` only if those are equal);
   never copy `fixed` / `atLower` from the reduced basis. The same for x_j (`fixed` when l_j = u_j).
3. Without duals use the same rule with d'_k = 0, not "x_j basic". In the fixed case the result is a primal feasible
   basis, which need not be optimal: promise no zero iterations there.
4. In floating point the sign of d'_k matters only when the reduced ends coincide; elsewhere let the status name the
   end, so that a d'_k of the wrong sign by rounding cannot flip it.
5. A tie of the two suppliers may go either way.
6. Tests worth having: `exF` with cost +1 and −1; `exT` with and without duals; q < 0; both statuses of item 2.
   Do not count on random planted models to hit the fixed case (a guess, not measured).

## Not proved

- The reduced KKT point, basis and bounds are those of the problem just after this step, before any later rule. That
  the later rules' own postsolve restores them is assumed.
- `Y8` takes the reduced basis as nonsingular AND spanning; that one follows from the other with m basic columns (a
  dimension argument) is not proved.
- Nothing about tolerances, doubles or the Swift code (item 4 above is a judgement).
