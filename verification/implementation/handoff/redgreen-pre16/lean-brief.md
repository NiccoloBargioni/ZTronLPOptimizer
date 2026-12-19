# Lean: merging two duplicate columns (rule P8, the merge) and splitting the merged column

You write one Lean 4 file, `DuplicateColumnsMerge.lean`, in this folder
(`/private/tmp/claude-501/s/665872153694/scratchpad/pre16/lean`), and prove or refute the
statements below over the rationals. **Core Lean only** (`/opt/homebrew/bin/lean`, version
4.36): no Mathlib, no `import`, no download, no network. The file must compile with
`/opt/homebrew/bin/lean DuplicateColumnsMerge.lean` (exit 0, no warning about `sorry`), must
contain no `sorry`, no `axiom`, no `native_decide`, and must end with `#print axioms` for
every main theorem; only `propext`, `Classical.choice`, `Quot.sound` may appear.
`model-DuplicateColumns.lean` and `model-DuplicateRowsMerge.lean` beside this brief are
earlier files of the same project, compiled clean with this Lean: use them for the tactics
and lemmas that work in core (`Rat.abs`, `grind`, the helper lemmas on products and on
division by a signed number, the closed predicates for a bound that may be absent), and copy
what you need (the new file imports nothing). Work only in this folder; write nothing
anywhere else; start no sub-agent.

**Prove or refute.** If a statement as written is false, say so, prove its negation or give
the counterexample as a theorem, and then state and prove the nearest true statement, saying
exactly what you changed. **Do not weaken a statement silently**: a hypothesis added, a
constant changed or a conclusion narrowed must be named in your report. A division may be
stated in its multiplied form where that is the same statement for λ ≠ 0; say where you did.

**Budget.** This is sized as a short task. If you are not done after about 8 minutes of
work, stop, keep what compiles (no `sorry`: delete or comment out what is unfinished and say
so), and report where it stands. Priority: statements 1, 2, 3, 4, 5, then 6, 8, 7.

**Your final message is the report** (you cannot hand over a file other than the Lean file):
the map statement → theorem names; for each statement "proved as written", "proved with this
change: …" or "not done"; the exact compile command and its output; the `#print axioms`
output; how long you worked.

## What it is about

A presolve rule of a linear-programming solver (minimization) has found two columns j and k
of the constraint matrix, with entries `a` (column j) and `e` (column k) in a row, and a
ratio λ ≠ 0 (written `lam`) such that column k is λ times column j, exactly or nearly. The
residual of a row is **r = e − λ·a**. The costs are cj and ck, and **δ = ck − λ·cj**. The
box of j is `lj ≤ xj ≤ uj`, of k `lk ≤ xk ≤ uk`; a bound may be absent (−∞, +∞): handle that
by not assuming it, or with the closed predicates of the model files.

**The merge.** Where the costs are in the columns' ratio (δ = 0), the rule replaces the two
columns by one, **z = xj + λ·xk**, kept as column j (entries `a`, cost cj), with the bounds

    λ > 0:  [lj + λ·lk, uj + λ·uk]        λ < 0:  [lj + λ·uk, uj + λ·lk]

(an end is absent when one of its two bounds is). **The split** takes a value z of the merged
column back to a pair: with `b` a point of the box of k (the code takes k's finite bound
nearest zero, or 0 when k has none),

    xj = z − λ·b, xk = b                 when lj ≤ z − λ·b ≤ uj;
    xj = lj,      xk = (z − lj)/λ        when z − λ·b < lj;
    xj = uj,      xk = (z − uj)/λ        when z − λ·b > uj.

Exact arithmetic was run first: `exact-merged-columns.py` and `.out.txt` beside this brief
(parts 1 to 7). Every letter is a rational.

## The statements

**1. The merged bounds hold on the box, and an absent end is no bound.**
(i) λ > 0: `lj ≤ xj`, `lk ≤ xk` ⟹ `lj + λ·lk ≤ xj + λ·xk`; `xj ≤ uj`, `xk ≤ uk` ⟹
`xj + λ·xk ≤ uj + λ·uk`.
(ii) λ < 0: `lj ≤ xj`, `xk ≤ uk` ⟹ `lj + λ·uk ≤ xj + λ·xk`; `xj ≤ uj`, `lk ≤ xk` ⟹
`xj + λ·xk ≤ uj + λ·lk`.
(iii) No upper end where a bound is absent: for all xj, xk, M and λ > 0 there is `yk ≥ xk`
with `xj + λ·yk ≥ M`; for λ < 0 there is `yk ≤ xk` with `xj + λ·yk ≥ M`; and for any λ there
is `yj ≥ xj` with `yj + λ·xk ≥ M`. The mirror for the lower end.

**2. The split keeps z and stays in both boxes.** With `lk ≤ b ≤ uk` where those bounds are
present (state each branch with only the hypotheses it needs, so that an absent bound is
simply not assumed):
(i) `lj ≤ z − λ·b ≤ uj`: the pair `(z − λ·b, b)` has `xj + λ·xk = z`.
(ii) λ > 0, `z − λ·b < lj`: with `xj = lj`, `xk = (z − lj)/λ`: `xj + λ·xk = z`; `xk < b`; and
`lj + λ·lk ≤ z` ⟹ `lk ≤ xk`.
(iii) λ > 0, `z − λ·b > uj`: with `xj = uj`, `xk = (z − uj)/λ`: the sum is z; `b < xk`; and
`z ≤ uj + λ·uk` ⟹ `xk ≤ uk`.
(iv) λ < 0, `z − λ·b < lj`: `xj = lj`, `xk = (z − lj)/λ`: the sum is z; `b < xk`; and
`lj + λ·uk ≤ z` ⟹ `xk ≤ uk`.
(v) λ < 0, `z − λ·b > uj`: `xj = uj`, `xk = (z − uj)/λ`: the sum is z; `xk < b`; and
`z ≤ uj + λ·lk` ⟹ `lk ≤ xk`.

**3. At an end of the merged range the split is the pair of bounds that compose it.**
λ > 0, `lk ≤ b`, `z = lj + λ·lk`: the split is `(lj, lk)` (branch (i) when `b = lk`, branch
(ii) otherwise). λ > 0, `b ≤ uk`, `z = uj + λ·uk`: `(uj, uk)`. λ < 0, `b ≤ uk`,
`z = lj + λ·uk`: `(lj, uk)`. λ < 0, `lk ≤ b`, `z = uj + λ·lk`: `(uj, lk)`. State the split as
a function `split lj uj lam b z : Rat × Rat` (the three cases above) if that is convenient,
and prove these for it.

**4. Rows and cost through z.** For all values: `a·xj + e·xk = a·(xj + λ·xk) + r·xk` with
`r = e − λ·a`, and `cj·xj + ck·xk = cj·(xj + λ·xk) + δ·xk` with `δ = ck − λ·cj`. So with
`|xk| ≤ M`: `|a·xj + e·xk − a·z| ≤ |r|·M`.

**5. An exact pair: the merged problem has the feasibility and an optimum of the problem.**
Let `R : Rat → Prop` be any property of z (the rows and the other columns, held fixed; with
`r = 0` in every row they see the pair only through z), `BoxJ`, `BoxK : Rat → Prop` the two
boxes, `Range : Rat → Prop` the merged bounds. Assume (A) every point of the two boxes has
`Range (xj + λ·xk)` (statement 1) and (B) every z with `Range z` has a pair in the two boxes
with `xj + λ·xk = z` (statement 2). With `δ = 0` (so the cost of a pair is `cj·z`):
(i) there is a feasible pair (`BoxJ xj ∧ BoxK xk ∧ R (xj + λ·xk)`) iff there is a z with
`Range z ∧ R z`;
(ii) if `z₀` has `Range z₀ ∧ R z₀` and `cj·z₀ ≤ cj·z` for every z with `Range z ∧ R z`, then
every pair in the boxes with `xj + λ·xk = z₀` is feasible and
`cj·xj + ck·xk ≤ cj·yj + ck·yk` for every feasible pair `(yj, yk)`.
Then instantiate (A) and (B) for λ > 0 with all four bounds present (the boxes are
`lj ≤ · ≤ uj`, `lk ≤ · ≤ uk` with `lj ≤ uj`, `lk ≤ uk`, the range `lj + λ·lk ≤ · ≤ uj + λ·uk`)
and for λ < 0, using the split with `b = lk`.

**6. Reduced costs.** With `Sa`, `Se` the sums `Σ a_i·y_i`, `Σ e_i·y_i` over the rows,
`dj = cj − Sa`, `dk = ck − Se`, `ρ = Se − λ·Sa`: `dk = λ·dj + δ − ρ`. For an exact pair
(δ = 0, ρ = 0): λ > 0 ⟹ (`0 ≤ dj → 0 ≤ dk`) ∧ (`dj ≤ 0 → dk ≤ 0`); λ < 0 ⟹
(`0 ≤ dj → dk ≤ 0`) ∧ (`dj ≤ 0 → 0 ≤ dk`); `dj = 0 ↔ dk = 0`. With a cost that is off
(ρ = 0, `|δ| ≤ τ`): λ > 0, `0 ≤ dj` ⟹ `−τ ≤ dk`; λ > 0, `dj ≤ 0` ⟹ `dk ≤ τ`; λ < 0,
`0 ≤ dj` ⟹ `dk ≤ τ`; λ < 0, `dj ≤ 0` ⟹ `−τ ≤ dk`; and `dj = 0` ⟹ `|dk| ≤ τ`; and from the
other column, `dk = 0`, `|δ| ≤ τ·|λ|` ⟹ `|dj| ≤ τ`.

**7. Costs in the ratio only to 1e-10: the counterexample (exact arithmetic, part 4).**
`cj = 10000`, `ck = 10000 − 9/10^7`, λ = 1, one row `xj + xk ≥ 1`.
(i) The pair is inside the band: `|ck − λ·cj| ≤ (1/10^10)·max(|ck|, |λ·cj|)`.
(ii) Both boxes `[0, 10]`: every feasible pair costs at least `ck`, and `(0, 1)` is feasible
and costs `ck`; the merged optimum `z = 1` splits (b = 0) into `(1, 0)`, which costs `cj`,
more by `9/10^7`; with the dual `y = cj` of the row the reduced cost of k is
`ck − y = −9/10^7 < −1/10^7`.
(iii) With `xj ≤ 10` and no lower bound, `xk ≥ 0` and no upper bound: for every M there is a
feasible pair with a cost below M (the problem is unbounded), while every z with `z ≥ 1`
costs at least `cj` in the merged problem (it has an optimum).

**8. Rays (exact pair).** A direction `dz` of the merged column goes back to the pair as
`(dz, 0)` or as `(0, dz/λ)`: both have `dj + λ·dk = dz`, `a·dj + e·dk = a·dz` when
`e = λ·a`, and `cj·dj + ck·dk = cj·dz` when `ck = λ·cj`. Signs: λ > 0 ⟹ (`0 < dz → 0 < dz/λ`)
∧ (`dz < 0 → dz/λ < 0`); λ < 0 ⟹ (`0 < dz → dz/λ < 0`) ∧ (`dz < 0 → 0 < dz/λ`). So where
the merged range has no upper end (λ > 0: j or k has no upper bound; λ < 0: j has no upper
bound or k has no lower bound) a direction `dz > 0` is carried by a column that has no bound
on that side; state and prove that case split as one theorem with `Prop` hypotheses
`noUpperJ ∨ noUpperK` (λ > 0) and `noUpperJ ∨ noLowerK` (λ < 0), concluding that there is a
pair `(dj, dk)` with `dj + λ·dk = dz` and (`dk = 0 ∧ noUpperJ`) or (`dj = 0` and the sign of
`dk` is the side k has no bound on).

**9. A merged column that is free and nonbasic at 0 (exact arithmetic, part 7).**
(i) `xj ≥ 1` (no upper bound), `xk ≤ 5` (no lower bound), λ = 1: the merged column has no
bound, and no pair with `xj + xk = 0` in the boxes has both columns on a bound:
`xj + xk = 0 → ¬(xj = 1 ∧ xk = 5)`; more, `xj = 1 → xk = −1` and `xk = 5 → xj = −5`, which is
outside the box of j.
(ii) `xj ≥ 0`, `xk ≥ 0`, λ = −1: the split of `z = 0` with `b = 0` is `(0, 0)`: both on a
bound.
