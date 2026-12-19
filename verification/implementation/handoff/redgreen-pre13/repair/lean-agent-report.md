# `verification/lean/DuplicateRowsQuotientError.lean` — the Lean agent's report, in short (2026-12-13)

Agent: Opus 5.5 at high effort (the permanent rule's). By the harness: 81,003 tokens, 7
tool uses, 1.9 minutes. The brief is `lean-brief.md` beside this file. The session
compiled the file in `verification/lean/` (exit 0,
`lean-DuplicateRowsQuotientError-compile.txt`: 11 lines, each with the axioms `propext`,
`Classical.choice`, `Quot.sound` and no other; no `sorry`, `axiom`, `native_decide` or
`import`) and read each main statement against the brief: **all six are proved as
written**, no hypothesis, constant or conclusion changed.

| # | Statement | Theorem |
|---|---|---|
| 1 | The repaired test is sound: with pc, qc within h/2 of the exact quotients p, q, the allowance al at most ε·|pc| + h/2 and ε·|qc| + h/2, and `|pc − qc| + 2h ≤ al`: `|p − q| ≤ ε·|p|` and `≤ ε·|q|` | `repaired_sound` (`repaired_sound_p`, `repaired_sound_q`) |
| 2 | The test as built is not sound: p = 2, q = 12/5, pc = qc = 2, al = 0 in units of h, ε = 1/10^10 (the reviewer's pair in exact numbers) | `as_built_not_sound`, `as_built_not_sound_exists` |
| 3 | What 1 means for the entries: `|b_j − (b_1/a_1)·a_j| ≤ ε·|b_j|` and `|a_j − (a_1/b_1)·b_j| ≤ ε·|a_j|` | `entries_of_q`, `entries_of_p` |
| 4 | With the rounding of the returned ratio λ·(1 + θ), |θ| ≤ t: `|b_j − λc·a_j| ≤ (ε + t·(1 + ε))·|b_j|` | `rounded_ratio` |
| 5 | The mixed case: |pc| < M and |qc| ≥ 2M is refused by size alone | `mixed_refused` |
| 6 | The cost, for pc = qc: refused when ε·|pc| < 3h/2, accepted when ε·|pc| ≥ 5h/2 | `cost_refuses`, `cost_accepts` |

Hypotheses the proofs do not need and keep, as the brief states them: `0 ≤ ε` in 4 and 5,
`0 < M` in 5, `0 < h` in 6, one of the two bounds on al in each one-sided theorem, one of
the two non-zero hypotheses in each half of 3.

What the session adds, from the code to the hypotheses (an argument in doubles, checked
by `exact-subnormal-quotients.py`, not in Lean): a quotient below the normal range, and
one in the first binade above it, is a whole number of h and within h/2 of the exact
quotient; the product `fl(ε·min)` of a subnormal value is within h/2 of the exact
product; where one quotient is subnormal and the other at least twice the smallest normal
double, statement 5 applies. With ε the double nearest 1e-10 these are the hypotheses of
statement 1.
