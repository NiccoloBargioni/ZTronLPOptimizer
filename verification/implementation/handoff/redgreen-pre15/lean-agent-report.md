# `DuplicateColumns.lean`: the proof agent's report (Opus 5.5, high effort, 2026-12-14)

Saved by the session from the agent's final message (a sub-agent cannot write a report
file). The session copied the file to `verification/lean/DuplicateColumns.lean` and
compiled it there: exit 0, no warning, 65 `#print axioms` lines, each
`[propext, Classical.choice, Quot.sound]` (`lean-DuplicateColumns-compile.txt`). Cost by the
harness: 113,439 tokens, 12 tool calls, 5.1 minutes. Brief: `lean-brief.md`.

All eleven statements are proved; none turned out false and none was weakened. No `sorry`,
`axiom` or `native_decide`. λ is `lam`, |x| is `Rat.abs`, `cost cj ck xj xk = cj*xj + ck*xk`.

| Statement | Theorems | Hypotheses the proofs do not need |
|---|---|---|
| 1. z is kept | `z_moveJ`, `z_moveK` | λ ≠ 0 for `z_moveK` |
| 2. The rows | `row_moveJ`, `row_moveK` | λ ≠ 0 for `row_moveK` |
| 3. The cost | `cost_moveJ`, `cost_moveK`; (a) `cost_moveJ_le`, `cost_moveJ_lt_iff`; (b) `cost_moveK_le_b`, `cost_moveK_lt_iff_b`; (c) `cost_moveK_le_c`, `cost_moveK_lt_iff_c` | λ ≠ 0 for `cost_moveJ` (Lean's division by 0); the sign of λ in case (a); strictness of the cost comparison for "does not raise" |
| 4. The staying column | `stay_aplus`, `stay_aminus`, `stay_b`, `stay_c` | |
| 5. Feasibility and the optimum | `DownClosed`, `UpClosed`, `FeasAplus`, `FeasAminus`, `FeasB`, `FeasC`; `fix_<case>_move`, `fix_<case>_exists`, `fix_<case>_optimum` for aplus, aminus, b, c (through `fixJ_exists`, `fixJ_optimum`, `fixK_exists`, `fixK_optimum`) | strictness of the cost comparison |
| 6. The reduced cost | `rc_aplus`, `rc_aminus`, `rc_b`, `rc_c`; with e = 0: `rc_<case>_exact` | the general forms take no cost comparison |
| 7. The classification | (i) `classify_trichotomy`; (ii) `classify_pos`, `classify_neg`; (iii) `band`; (iv) `reverse_pos`, `reverse_neg` | `0 ≤ ε` in `band` |
| 8. The general exchange | `exchange`; `exchange_moveJ`, `exchange_moveK_b`, `exchange_moveK_c` | the identity needs neither the improving direction nor `0 ≤ t` |
| 9. A pair that is not exact | (i) `dev_moveK`, `dev_moveJ`; (ii) `act_moveK_lower`, `act_moveK_upper`, `act_moveJ_lower`, `act_moveJ_upper`; (iii) `rounded_moveK`, `rounded_moveJ` | λ for `dev_moveK`; `0 ≤ c` in (iii) |
| 10. The near multiple of part 3 | `near_i`, `near_ii`, `near_iii`, `near_iv_none`, `near_iv_miss`, `near_v` | |
| 11. Improves forever | `forever_aplus`, `forever_aplus_below`, `forever_aplus_feasible` (added); case (b) with no lower bound on k: `forever_b`, `forever_b_below` | `ck/λ < cj` for the identities |

The agent's notes on the statements: `near_ii` is encoded trivially (0 < 1 for λ, 0 < 1/1 for
`cj < ck/λ`, j's upper bound `none`, k's lower bound `some 0`); in statement 5 the
feasibility of the candidate point is kept as a hypothesis because it is what makes the
point an optimum, though the inequality alone does not use it. It reported about 8 minutes
of work and nothing cut.

What the session read itself: the statements of `FeasB`, `fix_b_move`, `fix_b_optimum`,
`fix_c_optimum`, `band`, `classify_neg`, `act_moveK_lower`, `act_moveJ_upper`,
`near_iv_none`, `near_iv_miss`, `near_v`, `rc_c`, `dev_moveJ`: each says what the brief
asked. Not proved by this file and not claimed: anything about doubles (the fused residual,
the comparisons of the residual test in doubles, the rounded-multiple bound of 4 units,
which is `rounded_multiple` of `DuplicateRowsMerge.lean` for the same arithmetic).
