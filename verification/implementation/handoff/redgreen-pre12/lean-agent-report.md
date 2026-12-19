# The Lean proof of group PRE-12 — the agent's report, as received (2026-12-13)

Agent: Opus 5.5 at high effort, one round. By the harness: 84,728 tokens, 8 tool uses,
106 seconds. The session compiled the file itself in `verification/lean/`
(`lean-ImpliedFreeColumns-compile.txt` beside this file): exit 0; 21 lines, 18 of them
`[propext, Classical.choice, Quot.sound]`, 3 "does not depend on any axioms"; no `sorry`,
`axiom`, `native_decide` or `import` in the file (284 lines). The session read every
statement against the brief (`/private/tmp/…/lean-implied/BRIEF.md`, the statements S1 to
S6 are repeated in the file's header): none was weakened. Exact arithmetic was run first:
`exact-implied.py` beside this file (240,000 points, 0 failures; part 2 is a measurement
on doubles, not a claim of the proof).

What the agent reported (its words are its own, not the owner's):

- S1, a row bounds a column: `implied_upper_pos`, `implied_lower_pos`, `implied_lower_neg`,
  `implied_upper_neg`.
- S2, outward residuals never claim more: `outward_upper_pos`, `outward_lower_pos`,
  `outward_lower_neg`, `outward_upper_neg`.
- S3, the residual range of a box: `minAct_le_residual`, `residual_le_maxAct`.
- S4, the postsolved value lies within the bounds: `expanded_le_upper_pos`,
  `lower_le_expanded_pos`, `expanded_le_upper_neg`, `lower_le_expanded_neg`,
  `expanded_within_bounds_of_box_pos`, `expanded_within_bounds_of_box_neg`.
- S5, dropping implied bounds changes nothing: `relaxed_optimum_is_optimal`,
  `relaxed_optimum_is_a_bound`, `implied_bounds_change_no_feasible_set`.
- S6, no multiplier is needed for the bounds: `zero_reduced_cost_is_complementary`,
  `own_reduced_cost_zero`.
- Helpers: `sumN_le`, `mul_le_mul_of_nonneg`, `mul_le_mul_of_nonpos`, `scale_pos`,
  `scale_neg` (from `SlackColumns.lean`), `mul_div_cancel_of_ne`, `expand_mul`.
- Changes from the brief: the combined theorem of S4 is one per sign of a (allowed); the
  hypothesis 0 ≤ τ is carried by the two box theorems and used by no proof (the tolerance
  enters only through the tests); each of the four one-sided theorems of S4 takes only the
  half of `L' ≤ Σ ≤ U'` it uses; `relaxed_optimum_is_a_bound` has the proof of
  `relaxed_optimum_is_optimal`, whose `F x` is not used.
- Nothing false, nothing left unproved.

What the proof does not cover: doubles. The residuals the code reads are rounded outward
(`L' ≤ L`, `U' ≥ U`, the hypotheses of S2 and S4); the difference and the quotient after
them are rounded to nearest in the row's reading, and `exact-implied.py` part 2 measures
what that costs (628 of 200,000 random cases cut off one double, by one unit in the last
place).
