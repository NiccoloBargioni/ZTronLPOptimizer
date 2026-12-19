# `verification/lean/DuplicateRowsMerge.lean` — the Lean agent's report, in short (2026-12-13)

Agent: Opus 5.5 at high effort (the permanent rule's). By the harness: 107,304 tokens, 10
tool uses, 3.9 minutes. The brief is `lean-brief.md` beside this file. The session
compiled the file in `verification/lean/` (exit 0, `lean-DuplicateRowsMerge-compile.txt`:
31 lines, each with the axioms `propext`, `Classical.choice`, `Quot.sound` and no other;
no `sorry`, `axiom`, `native_decide` or `import`; 563 lines, 46 theorems) and read each
main statement against the brief: **all eight are proved as written**, no hypothesis,
constant or conclusion changed.

| # | Statement | Theorems |
|---|---|---|
| 1 | One side at a time: `B ≤ λ·t ↔ B/λ ≤ t` and its three siblings by the sign of λ | `side_pos_lower`, `side_pos_upper`, `side_neg_lower`, `side_neg_upper` |
| 2 | The merged range is the intersection, for λ > 0 and λ < 0; three rows | `merge_pos`, `merge_neg`, `merge_three` |
| 3 | Over a box: `|λ·(a·x) − b·x| ≤ Σ|r_j|·M_j` when every entry is exact or has `|x_j| ≤ M_j` | `box_deviation` (with `dev_eq_sum`) |
| 4 | A point within τ of the merged row is within `|λ|·τ + E` of the removed row | `removed_lower_pos`, `removed_upper_pos`, `removed_lower_neg`, `removed_upper_neg` |
| 5 | Infeasibility with the gap beyond `E/|λ|`, four cases; the gap alone is not enough | `infeasible_pos_upper`, `infeasible_pos_lower`, `infeasible_neg_upper`, `infeasible_neg_lower`; `gap_alone_not_enough`, `gap_alone_not_enough_exists` |
| 6 | A rounded multiple has `|r_j| ≤ 4·u·|b_j|` (u ≤ 1/8) | `rounded_multiple` |
| 7 | Small residuals without a box: `|λ·(a·x) − b·x| ≤ c·Σ|b_j|·|x_j|` | `residual_deviation` |
| 8 | The duals: the reduced cost moves by `y_k·r_j`, the objective term is kept, the signs, complementarity | `dual_reduced_cost`, `dual_objective`, `dual_sign_pos_pos`, `dual_sign_pos_neg`, `dual_sign_neg_pos`, `dual_sign_neg_neg`, `complementarity` |

Beyond the brief: `rounded_multiple_25_7` (the constant 25/7 also holds for u ≤ 1/8, and
`rounded_multiple_25_7_tight`: none smaller does on that whole range);
`rounded_multiple_sharp`: `(1 − u)·|r_j| ≤ (3u + u²)·|b_j|` for u < 1, about 3u for
doubles (measured: 2.77u); `rounded_multiple_needs_a1` (a_1 ≠ 0 is needed).

Hypotheses the proofs do not need and keep: M_j ≥ 0 in 3; 0 ≤ E and 0 ≤ τ in 4; 0 ≤ E in
5; λ0 ≠ 0 in 6; 0 ≤ c in 7; λ ≠ 0 in `dual_objective`.

What the agent noticed: a factor applied twice (`exact-merge.out.txt`, part 1b: 3.40u) is
outside statement 6's model. The session adds: the code's threshold is 4u whatever the
row's history; statement 6 says a row rounded once always passes it, statement 7 says
what passing means; a row rounded twice passed in every measured case and is not proved
to.

Not in Lean (arguments and tests): the fused residual is the exact residual rounded once
and is 0 exactly when the residual is 0, for entries of at least 2⁻⁹⁶⁹ in magnitude
(`exact-merge.py`, part 1: 0 mismatches); E in doubles against the exact sum (part 2:
the exact sum is at most 1 + 3.4e-16 times E); that the expanded basis is nonsingular
(the row's test factors it).
