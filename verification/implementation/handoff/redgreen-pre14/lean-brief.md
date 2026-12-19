# Lean: merging a duplicate row into the row it is a multiple of

You write one Lean 4 file, `DuplicateRowsMerge.lean`, in this folder
(`/private/tmp/claude-501/s/917492272677/scratchpad/lean-dup3`), and prove or refute the
statements below over the rationals. **Core Lean only** (`/opt/homebrew/bin/lean`, version
4.36): no Mathlib, no `import`, no download, no network. The file must compile with
`/opt/homebrew/bin/lean DuplicateRowsMerge.lean` (exit 0, no warning about `sorry`), must
contain no `sorry`, no `axiom`, no `native_decide`, and must end with `#print axioms` for
every main theorem; only `propext`, `Classical.choice`, `Quot.sound` may appear.
`model-DuplicateRows.lean` and `model-DuplicateRowsQuotientError.lean` beside this brief
are earlier files of the same project, compiled clean with this Lean: use them for the
tactics and lemmas that work in core (`Rat.abs`, `grind`, `sumN`, `dot`, `abs_sumN_le`,
`sumN_le`, `sumN_mul_left`, `sumN_sub`, the helper lemmas on absolute values), and copy
what you need (the new file imports nothing).

**Prove or refute.** If a statement as written is false, say so, prove its negation or
give the counterexample as a theorem, and then state and prove the nearest true statement,
saying exactly what you changed. **Do not weaken a statement silently**: a hypothesis
added, a constant changed or a conclusion narrowed must be named in your report.

## What it is about

A presolve rule of a linear-programming solver has found two rows of a matrix, the kept
row a and the removed row b (entries a_j, b_j over the same n columns), with a ratio λ ≠ 0
such that b is λ·a, exactly or nearly. The rows say

    li ≤ a·x ≤ ui        (kept)
    L  ≤ b·x ≤ U         (removed)

The rule deletes the removed row and writes into the kept row the intersection: the
removed row says `L/λ ≤ a·x ≤ U/λ` when λ > 0 and `U/λ ≤ a·x ≤ L/λ` when λ < 0. Write
t = a·x and s = b·x. The residual of an entry is r_j = λ·a_j − b_j. Exact arithmetic was
run first: `exact-merge.py`, `exact-merge.out.txt`.

Write |x| as `Rat.abs x`. Every letter is a rational. Avoid `max`/`min`: "lo is the
larger of p and q" is the three facts p ≤ lo, q ≤ lo, (lo = p ∨ lo = q); "hi is the
smaller" likewise. A one-sided bound that is absent (−∞ or +∞) is handled by stating each
side on its own, as below.

## The statements

**1. One side at a time.** For λ > 0 and all t, B:
`B ≤ λ·t ↔ B/λ ≤ t` and `λ·t ≤ B ↔ t ≤ B/λ`. For λ < 0 and all t, B:
`B ≤ λ·t ↔ t ≤ B/λ` and `λ·t ≤ B ↔ B/λ ≤ t`.

**2. The merged range is the intersection (exact multiples).** For λ > 0, with lo the
larger of li and L/λ and hi the smaller of ui and U/λ, for all t:
`(li ≤ t ∧ t ≤ ui ∧ L ≤ λ·t ∧ λ·t ≤ U) ↔ (lo ≤ t ∧ t ≤ hi)`.
For λ < 0, with lo the larger of li and U/λ and hi the smaller of ui and L/λ: the same
equivalence. And three rows: if lo1, hi1 are the merged ends of the kept row with a first
removed row (λ1, L1, U1) and lo2, hi2 those of [lo1, hi1] with a second (λ2, L2, U2), then
lo2 ≤ t ≤ hi2 holds exactly when all three rows hold (state it for λ1 > 0, λ2 < 0; the
other sign cases are the same proof).

**3. The deviation of a pair that is not exact, over a box.** For all n, a, b, λ, x and
M (M_j ≥ 0): if for every j either r_j = 0 or |x_j| ≤ M_j, then
`|λ·(a·x) − b·x| ≤ Σ_j |r_j|·M_j`.
(`a·x` is `dot a x`. A column whose entry is exact needs no bound: M_j is arbitrary there.)

**4. What a point of the merged row means for the removed row.** For all t, s, λ, E, τ,
L, U with 0 ≤ E, 0 ≤ τ, |λ·t − s| ≤ E:
- λ > 0, `L/λ − τ ≤ t` ⟹ `L − λ·τ − E ≤ s`; λ > 0, `t ≤ U/λ + τ` ⟹ `s ≤ U + λ·τ + E`;
- λ < 0, `t ≤ L/λ + τ` ⟹ `L − (−λ)·τ − E ≤ s`; λ < 0, `U/λ − τ ≤ t` ⟹
  `s ≤ U + (−λ)·τ + E`.
(So a point that satisfies the merged row within τ satisfies the removed row within
|λ|·τ + E.)

**5. Infeasibility.** For all t, s, λ, E, ui, li, L, U with 0 ≤ E, |λ·t − s| ≤ E:
- λ > 0, t ≤ ui, L ≤ s, `L/λ − ui > E/λ` ⟹ False;
- λ > 0, li ≤ t, s ≤ U, `li − U/λ > E/λ` ⟹ False;
- λ < 0, t ≤ ui, s ≤ U, `U/λ − ui > E/(−λ)` ⟹ False;
- λ < 0, li ≤ t, L ≤ s, `li − L/λ > E/(−λ)` ⟹ False.
And the gap alone is not enough: there are t, s, λ, E, τ, ui, L with 0 < τ, λ = 1,
|λ·t − s| ≤ E, t ≤ ui, L ≤ s and `L/λ − ui > τ` (the candidate: τ = 1, E = 2, t = 0,
ui = 0, s = 2, L = 2). State it as a theorem about these numbers.

**6. A rounded multiple has small residuals.** For all u, λ0, a_1, a_j, δ1, δj, δ' with
0 ≤ u ≤ 1/8, a_1 ≠ 0, λ0 ≠ 0, |δ1| ≤ u, |δj| ≤ u, |δ'| ≤ u, and

    b_1 = λ0·a_1·(1 + δ1),   b_j = λ0·a_j·(1 + δj),   λ = (b_1/a_1)·(1 + δ'):

`|λ·a_j − b_j| ≤ 4·u·|b_j|`.
(b is the product of a by a factor λ0 rounded entry by entry, λ the rounded quotient of
the first entries. Exact arithmetic measured at most 2.77·u. If 4 cannot be proved but a
larger constant can, prove the smallest you can and say which; if a smaller one can,
prove 4 and say which smaller constant also holds.)

**7. What small residuals mean without a box.** For all n, a, b, λ, c with 0 ≤ c: if
|r_j| ≤ c·|b_j| for every j, then for every x:
`|λ·(a·x) − b·x| ≤ c·Σ_j |b_j|·|x_j|`.

**8. The duals.** For λ ≠ 0 and all y, a_j, b_j, B:
`y·a_j − (y/λ)·b_j = (y/λ)·(λ·a_j − b_j)` (the reduced cost of column j moves by
y_k·r_j when the dual y of the merged row is given to the removed row as y_k = y/λ and
the kept row gets 0), and `y·(B/λ) = (y/λ)·B` (the dual objective term is kept). The
signs: λ > 0 and y > 0 ⟹ y/λ > 0; λ > 0 and y < 0 ⟹ y/λ < 0; λ < 0 and y > 0 ⟹
y/λ < 0; λ < 0 and y < 0 ⟹ y/λ > 0. Complementarity: λ ≠ 0, t = B/λ, s = λ·t ⟹ s = B.

## Your report

Your final message is the report: for each statement, proved as written or what was
changed and why; the names of the theorems; hypotheses the proofs do not need; anything
you noticed about the statements themselves. Save the compile output as `compile.txt` in
this folder.
