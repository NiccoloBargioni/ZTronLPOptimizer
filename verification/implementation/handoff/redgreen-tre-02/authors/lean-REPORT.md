# DualProofs.lean: report (model claude-opus-5-6)

`compile.txt` ends with `exit 0`; no error, no warning, no `sorry`. 66 headline theorems, each with a
`#print axioms` line: 64 use propext, Classical.choice, Quot.sound; 2 use no axiom.

## 1. False as worded, and the nearest true statement

1. **R3 (b), "p and ρ from the original rows alone" is wrong.** It is not invalid: with the cut
   rows left out of BOTH p and ρ the row is R1 for y with zeros there, so it holds on F
   (`R3b_original_part_is_valid`). It loses the certificate: in the instance it is `0 ≥ 0` and
   closes nothing. What cuts off feasible points is a mixture: ρ with the cut and p without
   (`0 ≥ 1`, closes every node: `R3b_cut_multiplier_instance`) or p with and ρ without
   (`R3b_rho_without_cut_cuts_a_point`). True and useful: `R3b_with_cuts`.
2. **R2, the converse ("farkasCheck implies exactly this")** fails when the check skipped a column
   (`|z_j| ≤ 1e-9·max|y|·`column maximum, on a missing bound): `R2_skipped_column` has a positive
   value and a feasible point. True: `R2_farkasCheck` (no column skipped, and for the ray with the
   negligible multipliers set to 0). The pooled ROW stays valid in either case.
3. **R4 (e): cleaning at a bound valid only below the cutoff** breaks "holds at every feasible
   point": `R4e_cutoff_bound_breaks_enumeration` (missed by about 1, not by a tolerance).
   True: valid below the cutoff (`R4e_clean_below`), or everywhere with the problem's own bounds
   (`R4e_original_bounds`).
4. **R7, "cutoff-dependent bounds add nothing new to a cutoff row"** is false at a point with value
   EXACTLY U when the box is valid only strictly below U: `R7_strict_box_fails_at_the_cutoff`.
   TRE-03.6 tests such points ("at most that cutoff"). True: `R7a_later_cutoff` (box valid for
   `f x ≤ U`, which NodePropagation's `N4_rule_lower` gives), `R7_strict_box` (strict box: strict row).
5. **R6 (e), "the node's reduced costs"**: the row needs `d = c − Aᵀy` for the TRUE costs. With
   perturbed costs, or an error of 1e-9 in one entry over a column of width 1e10, it cuts off a
   feasible point: `R6e_reported_reduced_costs_cut_a_point`. Repair: `R6e_reported_repaired`.
6. **R9 (a): the check excludes the harmless case only.** A ρ with a flipped sign convention passes
   (`R9a_flipped_sign_passes_the_check`): `farkasCheck` reads y, not the row built from it.

Refuted as the brief expected: R1 (d), R3 (c), R4 (c), R4 (d), R6 (g).

## 2. Claim by claim

- **R1** `R1_row` (any y whose ρ exists; no box, no certificate), `R1_support` (only rows with a
  nonzero multiplier must hold), `R1_rho_formula`, `R1_rho_none_iff`; (b) `R1b_example`;
  (c) `R1c_equality`; (d) `R1d_missing_bound`.
- **R2** `R2_closes`, `R2_farkasCheck`, `R2_skipped_column`. Beyond the exact condition the Swift
  function: rejects a wrong length or a ray that is not finite, sets negligible row multipliers to 0,
  skips negligible columns, and asks `value > noise` in place of `value > 0`. The first two of the
  tolerances are modelled as parameters; `noise` is not.
- **R3** `R3_valid`, (a) `R3a_original_rows`, `R3a_closes_sibling`; (b) `R3b_with_cuts`,
  `R3b_original_part_is_valid`, `R3b_cut_multiplier_instance`, `R3b_rho_without_cut_cuts_a_point`;
  (c) `R3c_subtree_only`, `R3c_local_row_cuts_elsewhere`; `R3d_rows_valid_below` (cuts valid only
  below a cutoff give a row valid only below it).
- **R4** `R4_general` (any change of coefficients), (a) `R4a_drop`, `R4a_one_term_pos`,
  `R4a_one_term_neg`; (b) `R4b_relaxation`; (c) `R4c_wrong_end`; (d) `R4d_missing_bound` (no constant
  works); (e) `R4e_clean_below`, `R4e_cutoff_bound_breaks_enumeration`, `R4e_original_bounds`,
  `R4e_close`, `R4e_tighten`, `R4e_minimum`, `R4e_later_cutoff`; the raising way of `Cut.clean`:
  `R4f_raise_pos`, `R4f_raise_neg`; `R4g_cleaned_row_may_not_close`.
- **R5** (a) `R5a_closes`; (b) `R5b_lower`, `R5b_upper`, `R5b_integer`; (c) `R5c_example`;
  (d) `R5d_nothing_follows`; (e) `R5e_tolerance`, `R5e_outward`.
- **R6** `R6_weak_duality`; (a) `R6a_row_at_any_cutoff`; (b) `R6b_strict`; (c) `R6c_kept_rule`,
  `R6c_is_dual_bound`; (d) `R6d_at_least_form`, `R6d_same_test`; (e) `R6_weak_duality` itself, whose
  condition is "ρ exists and d is c − Aᵀy" (no sign of d, no optimality, no box),
  `R6e_missing_bound`, `R6e_reported_reduced_costs_cut_a_point`, `R6e_reported_repaired`;
  (f) `R6f_with_cuts`; (g) `R6g_node_bounds_in_rho`; `R6_objective_constant`.
  (b): the row is proved for `f x ≤ U`; the search needs only `f x < U`, which is weaker.
- **R7** `R7_cleaned_point` (no cutoff in the statement), (a) `R7a_later_cutoff`, (b) the same theorem
  with `r` constant or recomputed, `R7b_relaxations`; `R7_strict_box`,
  `R7_strict_box_fails_at_the_cutoff`.
- **R8** `R8_any_subset` (any subset, any order, stopped anywhere).
- **R9** (a) `R9a_harmless`, `R9a_flipped_sign_passes_the_check`; (b) nothing to prove;
  (c) last part of `R3b_cut_multiplier_instance`; (d) remark: integrality enters only through
  `R5b_integer`, and through F when cuts are among the rows; (e) not proved.

## 3. What the Swift author must do differently from the rows

1. **Build d in `fromCutoff` as `c − Aᵀy` from `lp`'s own costs and matrix, by compensated sums, and
   do not store the engine's `reducedCosts`** (the engine's working costs may be perturbed or
   shifted; TRE-03.2's 1e-9 agreement is not enough on wide columns):
   `R6e_reported_reduced_costs_cut_a_point`, `R6_weak_duality`.
2. **Zero first, then build:** in `fromRay` and `fromCutoff`, a multiplier leaning on an infinite row
   bound is set to 0 if negligible (as `farkasCheck` does), otherwise the row is refused; p (or d) AND
   ρ come from the zeroed y, never one of them from the raw y: `R1d_missing_bound`,
   `R6e_missing_bound`, `R2_farkasCheck`.
3. **Pass `fromRay` / `fromCutoff` the LP that was solved, cut rows included,** and refuse y when its
   length is not that LP's row count; never cut rows in only one of p and ρ: `R3b_with_cuts`,
   `R6f_with_cuts`, `R3b_cut_multiplier_instance`.
4. **Decide how TRE-02.3 cleans a ray row:** at the bounds of the problem as given (then
   `usesCutoff = false` is right, `R4e_original_bounds`), or at the tree's global bounds with a flag
   "valid below the cutoff only" set whenever a bound used came from reduced-cost fixing
   (`R4e_clean_below`). With the global bounds and no flag TRE-02.8 can fail:
   `R4e_cutoff_bound_breaks_enumeration`.
5. **Do not let one flag mean two things:** a ray row cleaned at cutoff-dependent bounds is valid
   only below the cutoff but keeps its fixed constant; `atLeastForm(cutoff:)` must not be applied to
   it (it has no U to read): `R4e_clean_below` against `R6a_row_at_any_cutoff`.
6. **If a root cut was itself separated or cleaned at cutoff-dependent bounds,** a ray row with a
   nonzero multiplier on it is valid only below that cutoff too: `R3d_rows_valid_below`.
7. **Assert that the node LP's rows are the root LP's rows** (today `lp.applying(changes)` changes
   column bounds only); a later local cut or branching row needs a zero multiplier or the ray is not
   pooled: `R3c_local_row_cuts_elsewhere`, `R1_support`.
8. **A node closed through a cutoff row, a flagged ray row, or global bounds tightened by the cutoff
   hands over the cutoff, not +∞:** `R4e_close`.
9. **ρ of a cutoff row is `c0 + Σ(y⁺·rl − y⁻·ru)` and no column-bound term;** the engine's objective
   bound must not be used for it, and U must hold the same constant c0:
   `R6g_node_bounds_in_rho`, `R6_objective_constant`.
10. **Test the row, not only the ray:** `farkasCheck` cannot see a sign error in `fromRay`; check in a
    test that the row's own ρ minus its largest activity over the node's box equals the check's value:
    `R9a_flipped_sign_passes_the_check`, `R2_farkasCheck`.
11. **Do not read the "kept if" rule, or a passed `farkasCheck`, as "the pooled row closes its node":**
    cleaning can destroy that. For rows that still do, repeat the test after cleaning:
    `R4g_cleaned_row_may_not_close`. A row from a ray with a skipped column closes nothing.
12. **TRE-03.6 reads rows at `f ≤ U`:** that holds if the global bounds used for cleaning are valid
    for `f ≤ U`; if they are only valid strictly below U, test `f < U`:
    `R7_strict_box_fails_at_the_cutoff`, `R7a_later_cutoff`.
13. **In `tightenExtra`, a missing bound in ONE column still gives a bound for that column** (the
    others' activity is finite) and nothing for the rest: `R5b_lower`, `R5d_nothing_follows`.

Free choices, all valid: relaxation fixed at insertion or recomputed at each U (`R7a_later_cutoff`);
dropping or raising a small coefficient (`R4f_raise_pos`); any ageing, capacity or refusal of
duplicates (`R8_any_subset`); any y at all, also from a run stopped early (`R1_row`,
`R6_weak_duality`).

## 4. Not proved

- Doubles, compensated sums, `noise`, and the values 1e-9, 1e-7, 1e8 as such. In particular the
  rounding error of the computed p or d is covered only through `R4_general` / `R6e_reported_repaired`,
  which need finite bounds on the columns concerned.
- That the engine's ray certifies, or that its duals are good: the theorems do not need it.
- The accepted-bound rule (`AcceptedBound.lean`), and that a pool row makes the search faster.
- `R4e_minimum` assumes that a minimiser over the kept points exists; termination is not treated.
- The statement about today's `applying(_:)` and about perturbed costs was read in the Swift sources,
  not proved.
