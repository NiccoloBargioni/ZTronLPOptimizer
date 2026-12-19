# Report of the Lean agent (Opus 5.5 at high effort, 2026-12-14): `DuplicateColumnsMerge.lean`

Saved by the session from the agent's final message. 100,592 tokens, 10 tool calls, 4.3
minutes. The session compiled the file in the repository afterwards
(`verification/lean/DuplicateColumnsMerge.lean`, `/opt/homebrew/bin/lean`, exit 0; output in
`lean-DuplicateColumnsMerge-compile.txt`: 57 `#print axioms` lines, each
`[propext, Classical.choice, Quot.sound]`, nothing else) and read the statements of the
main theorems against the brief.

All nine statements are done; the file has no `sorry`, `axiom`, `native_decide` or `import`;
70 theorems in the namespace `DuplicateColumnsMerge`. Divisions are stated as written.

`split lj uj lam b z : Rat × Rat`: `(z − λb, b)` if `lj ≤ z − λb ≤ uj`; else
`(lj, (z − lj)/λ)` if `z − λb < lj`; else `(uj, (z − uj)/λ)`.

| Statement | Theorems | Status |
|---|---|---|
| 1 merged bounds | `merged_lower_pos`, `merged_upper_pos`, `merged_lower_neg`, `merged_upper_neg`; no end where a bound is absent: `no_upper_k_pos`, `no_upper_k_neg`, `no_upper_j`, `no_lower_k_pos`, `no_lower_k_neg`, `no_lower_j` | proved as written |
| 2 the split | `split_mid`, `split_pos_low`, `split_pos_up`, `split_neg_low`, `split_neg_up` | proved as written (in the middle branch only the sum is a theorem: the box is the branch's own hypothesis) |
| 3 the ends | `split_end_pos_lower`, `split_end_pos_upper`, `split_end_neg_lower`, `split_end_neg_upper`; counterexample `split_end_needs_box_j` | **false as written**: where b is the composing bound, `z − λb` is `lj` (or `uj`) and the middle branch needs `lj ≤ uj`. Counterexample proved: `lj = 1, uj = 0, λ = 1, lk = b = 0, z = 1`. **Proved with the hypothesis `lj ≤ uj` added** to all four. |
| 4 rows and cost through z | `row_through_z`, `cost_through_z`, `row_deviation` | proved as written |
| 5 an exact pair | `exact_feasible_iff`, `exact_optimum`; instances `hA_pos`, `hB_pos`, `hA_neg`, `hB_neg`, `exact_feasible_iff_pos`, `exact_feasible_iff_neg` | proved as written (δ = 0 is `ck − λ·cj = 0`; (ii) needs only (A); the optimum is generic and not instantiated again) |
| 6 reduced costs | `rc_identity`, `rc_exact_of_defs`, `rc_exact_pos`, `rc_exact_neg`, `rc_exact_zero`, `rc_off_pos_nonneg`, `rc_off_pos_nonpos`, `rc_off_neg_nonneg`, `rc_off_neg_nonpos`, `rc_off_zero`, `rc_off_other` | proved with these changes: the sign theorems take `dk = λ·dj` (exact) or `dk = λ·dj + δ` (ρ = 0) in place of the sums, linked to the sums by `rc_identity` and `rc_exact_of_defs`; `rc_exact_zero` and `rc_off_other` assume λ ≠ 0; in `rc_off_other`, `dk = 0` is `λ·dj + δ = 0` |
| 7 costs in the ratio only to 1e-10 | `cx_in_band`, `cx_box_lower`, `cx_box_attained`, `cx_split_costs_more`, `cx_unbounded`, `cx_merged_optimum` | proved as written (bounds a proof does not need are not hypotheses) |
| 8 rays | `ray_j`, `ray_k`, `ray_sign_pos`, `ray_sign_neg`, `ray_carried_pos`, `ray_carried_neg` | proved as written |
| 9 a free merged column at 0 | `free_merged`, `free_not_both_bounds`, `split_zero_neg` | (i) as written; (ii) with this change: `split` needs a finite `uj`, so `split 0 uj (−1) 0 0 = (0, 0)` is proved for every `uj ≥ 0`, and the branch form without an upper bound is stated beside it |

What the session takes from the change to statement 3: the split at an end needs the bounds
of the kept column in order, which `normalizeBounds` gives before the rule reads them (a
pair whose bounds cross ends the call with a reason); the step records the bounds after it.
