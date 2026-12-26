The Lean file is written and compiles cleanly. B2 and its mirror in B4 are false as worded: I prove a counterexample and a corrected version with one added hypothesis. Every other statement is proved as worded, and the counterexample models you asked for are built and proved.

**File:** `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/lean/BoundRulesAsBounds.lean` (1906 lines, standalone, core Lean only). I wrote nothing in the repository. Temporary part files were deleted, so this is the only file left. The definitions are copied unchanged from DominatedColumns.lean.

New definitions:
- `withCols`, `setUpper P j v` and `setLower P j v`, and `updOpt` for changing one entry of a bound vector.
- `MUnbounded`.
- For P2: `RowRedundant`, `LowerRedundant`, `UpperRedundant`, `freeRow`, `freeLowerSide`, `freeUpperSide`.
- For P3: `ForcingUp`, `ForcingDown`, `fixRowCols P i b`, `BoundsConsistent`.
- For P4: `fixAtCeil`.
- For D: `KeepsOpt`, `KeepsFeas`, `Step`, `Steps`.

## A. P2
- **A1: proved.** Both sides: `free_row_same_mfeasible`, `free_row_same_moptimal`. Lower side alone: `free_lower_same_mfeasible`, `free_lower_same_moptimal`. Upper side (mirror): `free_upper_same_mfeasible`, `free_upper_same_moptimal`. Any set of redundant sides freed at once: `relax_same_mfeasible`, `relax_same_moptimal`.
- **A2: proved.** `redundant_survives_tightening`. The same for a whole set of freed sides: `relax_rows_survive_tightening`. Tighter bounds column by column give a smaller box: `tighter_bounds_box_contained`.
- **A3: proved.** `freed_within_tolerance`; it does not need τ ≥ 0. The freed problem keeps every feasible point of P: `freed_contains_feasible`. The miss of τ is actually reached: `freed_tolerance_is_reached` (row x ≤ 1/2, box [0, 1], τ = 1/2, point x = 1).
- **A4: proved.** `redundant_lost_when_box_grows`: the row x ≤ 1 is redundant over the box [0, 1] but not over [0, 2], where x = 2 breaks it.

## B. P3
- **B1: proved.** `forcing_up_fixes`.
- **B2: refuted as worded.** `forcing_needs_consistent_bounds`:
  - The model is one row x ≤ 1 with column bounds xl = 1 > xu = 0. The row is forcing at its upper side, since L = 1 = ru.
  - P has no feasible point at all, because its box is empty.
  - The fixed problem has the point x = 1, which is optimal there. So both "keeps the optimum" and "keeps feasibility" fail.
  - The cause: the column's other bound, the one the row does not use, can lie on the wrong side of b_j. Fixing then repairs an empty box.
- **B2 corrected, proved.** Added hypothesis `BoundsConsistent P i b`: for each column with a_ij ≠ 0, b_j lies within that column's own bounds. Only the row's own columns need this. Theorems: `forcing_up_same_mfeasible`, `forcing_up_same_moptimal`.
  - The second half of B2 needs no added hypothesis. Over the fixed box the row's activity equals L_i: `fixed_box_act`. The upper side is then redundant, and both sides are when rl_i is absent or ≤ ru_i: `forcing_up_row_redundant_after`.
  - This hypothesis is the natural one but not strictly necessary: without it P has no feasible point, and the fixed problem may or may not have one.
- **B3: proved.** `forcing_up_fractional_no_mfeasible`: P and the fixed problem both have no MFeasible point, and leaving the row alone keeps P itself. Also `fixed_fractional_no_mfeasible`. B3 needs no consistency hypothesis.
- **B4: mirror.** `forcing_down_fixes` is proved. `forcing_down_same_mfeasible` and `forcing_down_same_moptimal` are proved with the same `BoundsConsistent` correction as B2. `forcing_down_row_redundant_after` and `forcing_down_fractional_no_mfeasible` are proved.
- **B5: proved for any ε > 0.** `forcing_within_slack_loses_optimum`:
  - L = 0 = ru − ε.
  - (0, 1) is MOptimal for P with cost −1 and lies outside the fixed box.
  - The fixed problem's optimum is (0, 0) with cost 0, which is exactly 1 worse.

## C. P4
- **C1: proved as worded.**
  - (i) `fix_lower_back`
  - (ii) `fix_lower_forward`, with the point part alone in `fix_lower_forward_feasible`
  - (iii) `fix_lower_optimum_is_optimum`
  - (iv) `fix_lower_optimum_exists_iff`
  - All four together: `fix_lower_keeps_opt`; for feasibility: `fix_lower_keeps_feas`.
  - Your hypothesis l ≤ u is shown to be needed: `fix_lower_needs_l_le_u`.
- **C2: proved (mirror).** `fix_upper_back`, `fix_upper_forward`, `fix_upper_optimum_is_optimum`, `fix_upper_optimum_exists_iff`, `fix_upper_keeps_opt`.
- **C3:**
  - **(a) proved.** `fix_at_fractional_l_loses_optimum`: minimise x with x ≥ 1/2 integer has optimum x = 1; fixed at 1/2 it has no MFeasible point. Every other hypothesis of C1 holds in that model.
  - **(b) proved.** `leave_alone_keeps_opt`.
  - **(c) proved.** `fix_at_ceil_keeps_opt`, which goes through `ceil_tighten_same_mfeasible` (raising xl_j to ⌈l⌉ loses no point). When ⌈l⌉ > u, P has no MFeasible point: `ceil_above_upper_no_mfeasible`.
  - **Where (c) stops:** `fix_at_ceil_above_upper_wrong`. With 1/2 ≤ x ≤ 1/2 and x integer, P has no point, but the problem fixed at ⌈1/2⌉ = 1 has x = 1. So when ⌈l⌉ > u the rule must report the problem infeasible, not fix the column.
  - I did not state the floor mirror (a fractional upper bound u).
- **C4: proved.** `mimproves_forever_unbounded` takes whole steps of ⌈q⌉; also `munbounded_no_moptimal` and `mimproves_forever_no_moptimal`. Mirror: `mimproves_forever_up_unbounded`, `mimproves_forever_up_no_moptimal`.
- **C5: proved as worded.** `locks_on_freed_rows` (the same as `locks_on_freed_rows_keeps_opt`).
  - Also proved when the column is fixed in P itself and the rows are not freed: `locks_on_freed_rows_rows_kept`, via A2.
  - Mirror: `locks_on_freed_rows_up_keeps_opt`, `locks_on_freed_rows_up_rows_kept`.
- **C6: proved.** `fix_lower_drops_points`.

## D. Composition: proved
- Reflexive and transitive: `keeps_opt_refl`, `keeps_opt_trans`, and the same for feasibility with `keeps_feas_refl`, `keeps_feas_trans`.
- Each rule keeps the optimum:
  - A1: `relax_keeps_opt`, `free_row_keeps_opt`
  - B2: `forcing_up_keeps_opt`
  - B4: `forcing_down_keeps_opt`
  - C1: `fix_lower_keeps_opt`
  - C2: `fix_upper_keeps_opt`
  - C3 (c): `fix_at_ceil_keeps_opt`
- `Step` has six cases: freeing redundant sides, forcing at upper, forcing at lower, fixing at the lower bound, fixing at the upper bound, and fixing at ⌈l⌉. The two forcing cases require `BoundsConsistent`.
- Per step: `step_keeps_opt`, `step_keeps_feas`.
- Conclusion: `steps_keep_opt`, `steps_keep_feas` and `bound_rules_keep_optimum`. Any finite sequence of the rules, in any order, gives a problem whose every optimum is an optimum of P. It has an optimum exactly when P has one, and an MFeasible point exactly when P has one.
- The shared tool is `keeps_opt_of_back_and_forth`: if every point of Q is a point of P, and every point of P has a point of Q that costs no more, then Q keeps P's optimum.

## Compile
Command: `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean /private/tmp/claude-501/s/894850763072/scratchpad/pre22/lean/BoundRulesAsBounds.lean`
- Exit 0, no errors, no warnings. The only output is the 142 `#print axioms` lines, one for every theorem in the file.
- No `sorry`, no `axiom`, no `native_decide`.

The `#print axioms` lines:
- 134 theorems: `[propext, Classical.choice, Quot.sound]`. These include every main theorem.
- 5 helpers: `[propext, Quot.sound]` (`fin_cases_last`, `set_integral`, `integral_setv`, `fin2_cases`, `fixAtCeil_bounds`).
- 3 helpers: `[propext]` (`setv_self`, `setv_other`, `fin1_eq`).

Examples:
```
'BoundRulesAsBounds.bound_rules_keep_optimum' depends on axioms: [propext, Classical.choice, Quot.sound]
'BoundRulesAsBounds.forcing_needs_consistent_bounds' depends on axioms: [propext, Classical.choice, Quot.sound]
'BoundRulesAsBounds.forcing_up_same_mfeasible' depends on axioms: [propext, Classical.choice, Quot.sound]
```

## For the code
1. **Forcing rule (P3):** before fixing, check that each fixed column's other bound does not cross b_j (that is, xl_j ≤ xu_j for the row's columns). Otherwise the rule can turn an infeasible problem into a feasible one.
2. **Fixing at ⌈l⌉ (C3 c):** when ⌈l⌉ > u, report the problem infeasible instead of fixing.
3. **Forcing within a slack (B5):** a row that is forcing only up to a tolerance on the row must not be treated as forcing. B5 shows this loses the optimum.

The Lean file still needs committing by explicit path (the standing owner rule). I did not commit or copy it into the repository.