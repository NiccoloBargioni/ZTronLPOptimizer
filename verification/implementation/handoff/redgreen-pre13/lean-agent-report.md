# `verification/lean/DuplicateRows.lean` — the Lean agent's report, in short (2026-12-13)

Agent: Opus 5.5 at high effort (the permanent rule's). By the harness: 95,543 tokens, 11
tool uses, 3.9 minutes. The brief is `lean-brief.md` beside this file. The session
compiled the file in `verification/lean/` (exit 0, `lean-DuplicateRows-compile.txt`: 19
lines, each with the axioms `propext`, `Classical.choice`, `Quot.sound` and no other; no
`sorry`, `axiom`, `native_decide` or `import` in the file) and read each main statement
against the brief: none is weakened.

| # | Statement | Theorem | Result |
|---|---|---|---|
| 1 | Normalization does not see the scale | `normalize_scale_invariant` | proved as written |
| 2 | Equal normalized values give the ratio | `ratio_of_equal_normalized` | proved as written (the hypothesis `a f ≠ 0` is not needed in Lean, where x/0 = 0; kept) |
| 3 | The ratio is the quotient of the first entries, and unique | `ratio_eq_first_quotient`, `ratio_unique` | proved as written |
| 4 | The pattern | `pattern_eq` | proved as written |
| 5 | Exact proportionality is an equivalence | `prop_refl_one`, `prop_symm_inv`, `prop_trans_mul`, `inv_ratio_ne_zero`, `mul_ratio_ne_zero`, `exactProp_refl`, `_symm`, `_trans` | proved as written |
| 6 | What the rule reads off a duplicate | `dot_of_prop` | proved as written |
| 7 | What the tolerance means | `dot_tolerance` | proved as written: `|b·x − λ·a·x| ≤ ε·Σ|b_j|·|x_j|` |
| 8 | The tolerant relation is not transitive | `tolFix_counterexample`, `candidate_free_AC_holds`, `tolProp_not_transitive` | transitivity refuted under both definitions. With the ratio fixed as the quotient of the first entries (how the detection computes it): A = (1, 1), B = (1, 1 + 9e-11), C = (1, 1 + 1.8e-10). With the ratio free: that triple is **not** a counterexample (λ = 1 + 9e-11 serves A and C), and A = (1, 1), B = (1, 1 + 2ε), C = (1, 1 + 4ε) is. |
| 9 | No rounding keeps close values together | `rounding_separates` | proved as written, for every step h > 0 (only "within h/2" is used) |

Not proved in Lean, the agent's remark: for rows (1, 1) and (1, c), c > 0, the free-ratio
relation holds exactly when c ≤ (1+ε)/(1−ε).

What follows for the build: statement 9 is why the row's "proportional rows share a key"
cannot hold for every pair, whatever the number of bits (the exact arithmetic has a pair
of doubles, part 2b); statement 8 is why `duplicateRowPairs()` has to say which kept row
a row is compared with; statement 7 is the meaning of the 1e-10 for the merge of PRE-14.
