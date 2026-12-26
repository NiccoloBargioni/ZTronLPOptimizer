# PROGRESS — sections E and F (restart 2026-12-22, from 00:07 UTC) — DONE 00:16 UTC

- Stub `sections_EF.stub.part` discarded.
- Method: sections in `sec_E.part` / `sec_F.part` (+ `.axioms`); `build.sh` splices them into a
  copy of `BoundRulesAsBounds.orig.lean` before `end BoundRulesAsBounds`, appends the axiom
  lines, compiles; a clean candidate was copied over `BoundRulesAsBounds.lean`.
- `BoundRulesAsBounds.lean`: 2817 lines, compiles with exit 0, no warning, no sorry; every new
  theorem only propext / Classical.choice / Quot.sound. See `compile.txt`, `REPORT-repair.md`.
- Section E (all compile): E1 `slack_below_step_forces_integer` (+ `_down`), E2
  `slack_bounds_distance`, `negative_slack_no_point` (+ `_down`), E3 refuted
  `fixing_forced_needs_consistent_bounds`, corrected `fixing_forced_integers_same_mfeasible`,
  `_exactly_same_mfeasible`, `_keeps_opt`, `_down_same_mfeasible`, `_down_keeps_opt`;
  E4 `seen_plus_unseen_bounds_slack`; E5 `slack_equal_step_not_forced`.
- Section F (all compile): F1 `freed_sides_redundant_over_box_same_mfeasible`,
  `freed_sides_keeps_opt`; `end_check_keeps_opt`; F2 `dominated_fix_holds_with_freed_rows`
  (+ `_signs`, keeps-opt form `dominated_fix_keeps_opt_with_freed_rows`, mirrors `_down_`),
  refuted without xl ≤ u: `dominated_fix_needs_l_le_u`; F3 `restoring_alone_is_not_enough`;
  F4 `point_within_tolerance_of_box_misses_freed_row`.
