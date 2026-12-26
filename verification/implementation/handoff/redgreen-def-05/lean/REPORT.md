# PresolveAudit.lean: report (model id: claude-opus-5-6)

1744 lines, core Lean only, 4.36.0: `exit 0`, no warning. 81 `#print axioms` lines: only propext,
Classical.choice, Quot.sound (2 theorems use none). No sorry, axiom, native_decide, import.

## 1. False as worded

| # | The claim | Counterexample | Nearest true statement |
|---|---|---|---|
| 1 | A1: a first-class firing removes a column at the reference's value (with "empty columns" in the first class, as §13.5 has it) | `A1_empty_column_other_value`: x in [0, 1], cost 1, no row, reference 1, removed at 0 | True exactly when every point has the value (`A1_fixing_keeps_iff`): fixed column, P3, probing. An empty column passes the check at any value, its value moves by `c_j·(v − x_j)` (`A1_empty_column`) |
| 2 | DEF-05.2/05.3: the check of the active columns and rows sees a wrong fixing | `A1_wrong_fixing_is_masked`: binaries, `x + y ≤ 2`, cost −x, reference (1, 0), x removed at 0: the check passes, the optimum −1 is lost | Compare the removed value with the point's entry: `A1_own_value_check` |
| 3 | A2: every second-class rule loses the restricted reference | P4 by removal, P5, P6 never do: `A2_P4_lower`, `A2_P4_upper`, `A2_P5_keeps`, `A2_P6_loses_nothing` (P6 even gives the same point back) | P4 as a bound change and both forms of P8 do: `A2_P4_as_bounds_loses`, `A2_P8_fixed_loses`, `A2_P8_merge_loses` |
| 4 | A3 (ii): the first failure names an unsound rule when second-class firings ran before | `A3_ii_refuted_P4_as_bounds` (P2 is accused, 1 column, 1 row), `A3_ii_refuted_P8` (the singleton row is accused, 2 columns, 1 row) | `A3_ii_true_for_identity_moves` (P4 by removal, P5, P6), design (a) `A3a_names_only_unsound`, design (b) `A3b_failure_names_the_rule`, `A3b_run` |
| 5 | DEF-05.4: `z > r + gap`, if the slack is taken at r | `A4_slack_at_the_reference_false_alarm`: default gap, r = 1, z = 10000/9999 | `A4_end_check` with gap ≥ e: the slack at z |
| 6 | DEF-05.5: a point with `cᵀx ≤ z − gap.slack(for: z)` contradicts the proof | `A5_slack_is_not_enough`: values {0.9999, 1}, z = 1, default gap | iff `g > e + t`: `A5_contradiction_iff`; with admitted points `g > e + t + w`: `A5_admitted_points` |
| 7 | A5/DEF-05.6: the re-solve with `.boundsOnly` uses no second-class rule | P4 runs in that mode (`dominatedColumnsAsBounds()`); `A5_boundsOnly_repeats_the_P4_fault` | `A5_resolve`, with P4 out of the rules |
| 8 | A6: a removal does not grow the miss, with columns held within d | `A6_removal_grows`: coefficient 1000, a miss of 0 becomes 1000·d | `A6_removal` (`s + abs(a)·d`); no growth only at the point's own value, `A6_removal_own_value` |
| 9 | "Tolerance × terms" covers the check | `A6_tolerance_times_terms_refuted`: for every factor K, one column, one term | `A6_implied_bound`: `(s + Σ abs(a_ik)·d_k)/abs(a_ij)`; it compounds (`A6_chain`); a rounded integer bound jumps by 1 (`A6_integer_jump`) |

## 2. Statement → theorems → row

| Statement | Theorems | Backs |
|---|---|---|
| A1 the first class keeps the point | `A1_fixed_column`, `A1_removed_at_own_value`, `A1_row_removed`, `A1_redundant_row_same`, `A1_forcing_values`, `A1_forcing_row`, `A1_implied_bound`, `A1_bound_from_row`, `A1_M1_upper`, `A1_integer_rounding`, `A1_probing`, `A1_duplicate_rows`, `A1_M3`, `A1_M4`, `A1_equation_substituted`, `A1_doubleton`, `A1_doubleton_ends` | DEF-05.1, 05.2 |
| A1 the reference must be integer-feasible | `A1_M3_loses_a_fractional_point`, `A1_M4_loses_a_fractional_point` | DEF-05.2 |
| the check spelled out | `drop_check`, `drop_ignores`, `drop_obj` | DEF-05.2 |
| A2 the moved points | P4 `x_j := bound`; P5, P6 the point as it is; P8 `x_j += λ(x_k − B)`, `x_k := B` (merge: B = 0): `A2_P4_*`, `A2_P5_keeps`, `A2_P6_loses_nothing`, `A2_P8_fixed`, `A2_P8_merged` | DEF-05.3 |
| A2 an optimum is kept | `A2_moves_keeps_an_optimum`, `A2_drop_back`, `A2_P4_keeps_an_optimum`; way back of the others: `SlackColumns.slack_feasible_of_reduced`, `FreeColumnSingletons.optimum_transfers`, `DuplicateColumnsMerge.exact_feasible_iff` | DEF-05.1 |
| A3 | `A3_first_failure_is_unsound`, `A3_sound_run_passes`, `A3_batch`, `A3a_*`, `A3b_*`, `A3_a_is_blind_b_is_not` | DEF-05.3 |
| A4 | `A4_end_check`, `A4_end_check_max`, `A4_small_gap_false_alarm`, `A4_stopped_search`, `A4_tolerant_reference`, `A3b_end_check` | DEF-05.4 |
| A5 | `A5_contradiction_iff`, `A5_contradiction`, `A5_admitted_points`, `A5_small_coefficient_worth`, `A5_infeasible`, `A5_infeasible_tolerant`, `A5_resolve` | DEF-05.5, 05.6 |
| A6 | `A6_removal`, `A6_implied_bound`, `A6_term`, `A6_chain`, `A6_integer_jump`, `A6_one_unit` | DEF-05.2 |

**(a) against (b).** `A3_a_is_blind_b_is_not`: unit square, cost x + y, reference (1, 0). P4 as a
bound change fixes x at 0, then an unsound fixing puts y at 1. (a) stops at P4 and its end check
is silent (1 is not above r = 1); (b) names the second firing. The rows' tests as written do not
tell the two apart: they need this case.

## 3. Where the claims stop

- Exact arithmetic only. That a Swift rule meets the hypotheses is the matter of its own file.
- A rule that RELAXES wrongly (a needed row removed) keeps every point: the audit, the end check
  and the escape check are all silent (`A1_wrong_row_removal_is_masked`). Only the feasibility of
  the final point for the problem as given sees it.
- One reference sees only faults that lose THAT point. A pass proves nothing about the rule.
- A stopped search gives no z to compare (`A4_stopped_search`).
- A reference feasible only within a tolerance can lie below the true optimum
  (`A4_tolerant_reference`), and an admitted point far below it behind a small coefficient
  (`A5_small_coefficient_worth`): `w` has no bound free of the coefficients.
- Not proved here: M1's three mirrors and P3 at the lower side (same line, sign changed; the
  firing itself is `A1_implied_bound`); the ends of a merged row (`DuplicateRowsMerge.merge_pos`,
  `merge_neg`); that P8's four cases meet `A2_P8_fixed`'s hypotheses
  (`DuplicateColumns.fix_aplus_move`, `fix_aminus_move`, `fix_b_move`, `fix_c_move`).
- Read from the code, not proved: with an objective step the cutoff is `z − step`, and exact
  points have no value between, so e is then 0 for exact points.

## 4. What the Swift author must do differently from the rows

1. **Compare the value when a first-class rule removes a column** (fixed column, P3, probing):
   point's entry against the removed value, before or beside `checkAuditPoint`. Without it the
   `.fixAtWrongBound` hook is missed wherever the rows have room. (`A1_wrong_fixing_is_masked`,
   `A1_own_value_check`)
2. **Exempt the empty column from that comparison**, and set the audit point's entry to the removed
   value. It is first class for the check only; by its value it belongs with P4.
   (`A1_empty_column_other_value`)
3. **Use the moving audit, design (b).** After P4 set `x_j` to the bound; after P8 put
   `x_j += λ(x_k − B)`, `x_k = B` (merge: B = 0); after P5 and P6 change nothing. Then go on
   checking. Without a move, P4 in `.boundsOnly` and P8 make the next sound rule the accused.
   (`A3_ii_refuted_P4_as_bounds`, `A3_ii_refuted_P8`, `A3b_run`)
4. **Check second-class firings too: feasibility after the move AND the value** (`c·x + c0` must not
   rise, to rounding). The P4 fault of DEF-05.4 leaves a feasible point; only its value shows it.
   (`A2_P4_expensive_bound_seen_by_value_only`, `A3b_failure_names_the_rule`)
5. **Check after every single firing, not after a rule's sweep or a pass.** Otherwise only "one of
   these" is known. (`A3_batch`)
6. **Do not read `removedValue` for P5, P6, P8's merge or a doubleton**: it is a placeholder 0 there.
   The rows are shifted already (`rl`, `ru` of the workspace are the ones to check against); the
   point's entry in a column that left is not read. (`drop_ignores`, `A1_equation_substituted`)
7. **The reference must be integer-feasible**, checked against the problem as given before the first
   firing; otherwise M3 and M4 are accused. (`A1_M3_loses_a_fractional_point`,
   `A1_M4_loses_a_fractional_point`)
8. **Tolerance: not tolerance × terms.** For a bound taken from a row allow
   `(s + Σ abs(a_ik)·d_k)/abs(a_ij)` with the point's measured misses s, d_k; for a removal
   `s + abs(a_ij)·abs(v − x_j)`. Simplest sound form: when the point misses the new bound, look at the
   source row's own miss and accuse only beyond this allowance. For a rounded integer bound or an M3
   side, compare before the rounding. (`A6_implied_bound`, `A6_removal`, `A6_integer_jump`)
9. **End check with `gap.slack(for: z)`, not at the reference's value**, plus the reference's own
   miss; only for a proved optimum. Hold z against the moved audit point's value, which is at
   most r. (`A4_slack_at_the_reference_false_alarm`, `A4_tolerant_reference`, `A3b_end_check`)
10. **Escape check: g strictly above `slack(z) + t + w`**, so not `gap.slack(for: z)`; for example
    2·slack(z) in the extra row. Then judge the point found by its own value `cᵀx` on the problem as
    given (that takes t out), and by its misses there: a point that is feasible only within
    tolerance behind a small coefficient contradicts nothing. The same for "infeasible".
    (`A5_contradiction_iff`, `A5_admitted_points`, `A5_infeasible_tolerant`)
11. **The re-solve must take `.dominatedColumns` out of the rules**, not only change the mode:
    `.boundsOnly` runs P4 as a bound change, and `rootPresolve` hands it `presolveRules`. With the P4
    hook left on, DEF-05.6's second solve can lose the optimum again. Recommended: subtract
    `keepsAnOptimum` from the rules. (`A5_boundsOnly_repeats_the_P4_fault`, `A5_resolve`)
12. **Keep the check of the final point against the problem as given** beside all of this: a row
    removed by mistake is seen by nothing else. (`A1_wrong_row_removal_is_masked`)
13. **Two tests the rows lack**: the case of `A3_a_is_blind_b_is_not`, and a wrong fixing whose rows
    all have room (`A1_wrong_fixing_is_masked`).
