# Lean: fixing one of two duplicate columns (rule P8, domination)

You write one Lean 4 file, `DuplicateColumns.lean`, in this folder
(`/private/tmp/claude-501/s/665872153694/scratchpad/pre15/lean`), and prove or refute the
statements below over the rationals. **Core Lean only** (`/opt/homebrew/bin/lean`, version
4.36): no Mathlib, no `import`, no download, no network. The file must compile with
`/opt/homebrew/bin/lean DuplicateColumns.lean` (exit 0, no warning about `sorry`), must
contain no `sorry`, no `axiom`, no `native_decide`, and must end with `#print axioms` for
every main theorem; only `propext`, `Classical.choice`, `Quot.sound` may appear.
`model-DuplicateRowsMerge.lean` and `model-DominatedColumns.lean` beside this brief are
earlier files of the same project, compiled clean with this Lean: use them for the tactics
and lemmas that work in core (`Rat.abs`, `grind`, the helper lemmas on absolute values and
on division by a signed number, `fixed_optimum_is_optimum`, `feasible_iff_with_lower` as
models for statement 5), and copy what you need (the new file imports nothing). Work only
in this folder; write nothing anywhere else; start no sub-agent.

**Prove or refute.** If a statement as written is false, say so, prove its negation or
give the counterexample as a theorem, and then state and prove the nearest true statement,
saying exactly what you changed. **Do not weaken a statement silently**: a hypothesis
added, a constant changed or a conclusion narrowed must be named in your report. Where a
division is awkward you may state `ck/λ < cj` in its multiplied form, provided statement
7(ii), which links the two, is proved as written.

**Budget.** This is sized as a short task. If you are not done after about 8 minutes of
work, stop, keep what compiles (no `sorry`: delete or comment out what is unfinished and
say so), and report where it stands. Statement 8 is last in priority.

## What it is about

A presolve rule of a linear-programming solver (minimization) has found two columns j and
k of the constraint matrix, with entries a_i (column j) and b_i (column k) in the rows
i < m, and a ratio λ ≠ 0 such that column k is λ times column j, exactly or nearly. The
residual of a row is **r_i = b_i − λ·a_i**. The costs are cj and ck. Row i's activity at a
point is `a_i·xj + b_i·xk + w_i`, where w_i is what the other columns contribute; the rule
never changes w_i. Write **z = xj + λ·xk**: with exact multiples the rows see only z.

The rule ("domination"): one of the two columns is the cheaper way to make z, the one
with the lower cost per unit of z, **cj against ck/λ**. If the cheaper column has no bound
in the direction that grows its share of z, the other column is fixed at the bound it is
pushed to, if that bound is finite, and removed. The four cases the code will build:

- (a+) `ck/λ < cj`, λ > 0: k has no upper bound; j is fixed at its lower bound B.
- (a−) `ck/λ < cj`, λ < 0: k has no lower bound; j is fixed at its lower bound B.
- (b)  `cj < ck/λ`, λ > 0: j has no upper bound; k is fixed at its lower bound B.
- (c)  `cj < ck/λ`, λ < 0: j has no upper bound; k is fixed at its upper bound B.

The two moves that take a point (xj, xk) onto one with the fixed column at B and the same z:

- **MoveJ(B):** `yj = B`, `yk = xk + (xj − B)/λ`.
- **MoveK(B):** `yj = xj + λ·(xk − B)`, `yk = B`.

Exact arithmetic was run first: `exact-duplicate-columns.py`, `.out.txt` (parts 1 to 5).
Write |x| as `Rat.abs x`. Every letter is a rational. A bound that is absent (−∞ or +∞) is
handled by not assuming it, or by a closed predicate as statement 5 says.

## The statements

**1. z is kept.** For λ ≠ 0 and both moves: `yj + λ·yk = xj + λ·xk`.

**2. The rows.** For λ ≠ 0 and all a, b, xj, xk, B, with r = b − λ·a:
- MoveJ: `a·yj + b·yk = a·xj + b·xk + r·(xj − B)/λ`;
- MoveK: `a·yj + b·yk = a·xj + b·xk − r·(xk − B)`.
(In particular a row with r = 0 keeps its activity.)

**3. The cost.** For λ ≠ 0:
- MoveJ: `cj·yj + ck·yk = cj·xj + ck·xk − (xj − B)·(cj − ck/λ)`;
- MoveK: `cj·yj + ck·yk = cj·xj + ck·xk − λ·(xk − B)·(ck/λ − cj)`.
So: (a) `ck/λ < cj` and `B ≤ xj` ⟹ MoveJ does not raise the cost, and lowers it exactly
when `B < xj`; (b) `cj < ck/λ`, λ > 0, `B ≤ xk` ⟹ MoveK does not raise the cost, and lowers
it exactly when `B < xk`; (c) `cj < ck/λ`, λ < 0, `xk ≤ B` ⟹ MoveK does not raise the
cost, and lowers it exactly when `xk < B`.

**4. The staying column moves the way it is free.** (a+) λ > 0, `B ≤ xj` ⟹ `xk ≤ yk`
(MoveJ). (a−) λ < 0, `B ≤ xj` ⟹ `yk ≤ xk` (MoveJ). (b) λ > 0, `B ≤ xk` ⟹ `xj ≤ yj`
(MoveK). (c) λ < 0, `xk ≤ B` ⟹ `xj ≤ yj` (MoveK).

**5. The fixing keeps the feasibility and an optimum (exact multiples).** Let
`R : Rat → Prop` be any property of z (the rows and the other columns, held fixed; with
exact multiples they see the pair only through z). A bound that may be finite or absent is
a closed predicate: `Up : Rat → Prop` is *downward closed* when `∀ x y, y ≤ x → Up x → Up y`
(an upper bound or none), `Lo` *upward closed* when `∀ x y, x ≤ y → Lo x → Lo y`.
For case (a+): λ > 0, `ck/λ < cj`, j has the lower bound B and an upper side `Up_j`
(downward closed), k has a lower side `Lo_k` (upward closed) and no upper bound. A point is
feasible when `R (xj + λ·xk) ∧ B ≤ xj ∧ Up_j xj ∧ Lo_k xk`. Prove:
- every feasible point moves by MoveJ(B) onto a feasible point with `xj = B` whose cost is
  not higher;
- there is a feasible point exactly when there is one with `xj = B`;
- a feasible point `(B, xk*)` whose cost is least among the feasible points with `xj = B`
  has the least cost among all feasible points.
The same three for (a−) (λ < 0; k has an upper side, downward closed, and no lower bound),
for (b) (λ > 0, `cj < ck/λ`; j has a lower side, upward closed, and no upper bound; k has
the lower bound B and an upper side, downward closed; the fixed column is k, by MoveK(B)),
and for (c) (λ < 0, `cj < ck/λ`; j as in (b); k has the upper bound B and a lower side,
upward closed; MoveK(B)).

**6. The sign of the reduced cost of the fixed column.** For all s and e (s stands for
y·a over the rows, e for Σ y_i·r_i), with `dj = cj − s` and `dk = ck − λ·s − e`:
- (a+) λ > 0, `0 ≤ dk` ⟹ `(cj − ck/λ) + e/λ ≤ dj`;
- (a−) λ < 0, `dk ≤ 0` ⟹ `(cj − ck/λ) + e/λ ≤ dj`;
- (b) λ > 0, `0 ≤ dj` ⟹ `(ck − λ·cj) − e ≤ dk`;
- (c) λ < 0, `0 ≤ dj` ⟹ `dk ≤ (ck − λ·cj) − e`.
And with e = 0 (exact multiples): (a+), (a−) with `ck/λ < cj` give `0 < dj`; (b) with
`cj < ck/λ` gives `0 < dk`; (c) with `cj < ck/λ` gives `dk < 0`. (A column without an
upper bound has a reduced cost ≥ 0 at an optimum, one without a lower bound ≤ 0; the
fixed column at its lower bound needs ≥ 0, at its upper bound ≤ 0.)

**7. The classification.**
(i) For λ ≠ 0 exactly one of `ck = λ·cj`, `ck/λ < cj`, `cj < ck/λ` holds.
(ii) λ > 0: `ck/λ < cj ↔ ck < λ·cj`. λ < 0: `ck/λ < cj ↔ λ·cj < ck`.
(iii) The band (p is λ·cj, p' its rounded product, ε the tolerance): for all ck, p, p', ε
with `0 ≤ ε`, `|p' − p| ≤ ε·|p'|` and `ε·|p'| < |ck − p'|`: `ck ≠ p`, and
`ck < p ↔ ck < p'`.
(iv) The other way round. The same pair read with k first has the ratio μ = 1/λ and
`z' = xk + μ·xj`; "j is the cheaper column" then reads `cj/μ < ck`. Prove: for λ > 0,
`cj/μ < ck ↔ cj < ck/λ` (the same column is the cheaper one in both readings); for λ < 0,
`cj/μ < ck ↔ ck/λ < cj` (the names swap).

**8. (Last in priority.) The general exchange.** For all dj, dk, t with `dj + λ·dk = 0`,
`cj·dj + ck·dk < 0` and `0 ≤ t`: the point `(xj + t·dj, xk + t·dk)` has the same z and a
cost lower by `t·(−(cj·dj + ck·dk))`. MoveJ(B) is this with `dj = −1`, `dk = 1/λ`,
`t = xj − B`; MoveK(B) is this with `dj = λ`, `dk = −1`, `t = xk − B` (for (b)) and with
`dj = −λ`, `dk = 1`, `t = B − xk` (for (c)). (So when λ < 0 both readings of 7(iv) name a
sound fixing: the improving direction moves both columns the same way, and either may be
the one that meets a finite bound.)

**9. A pair that is not exact: what a row moves by.**
(i) MoveK, with `lo ≤ xk ≤ hi` and `lo ≤ B ≤ hi`: `|r·(xk − B)| ≤ |r|·(hi − lo)`.
MoveJ, with `lo ≤ xj ≤ hi`, `lo ≤ B ≤ hi`, λ ≠ 0: `|r·(xj − B)/λ| ≤ |r|·(hi − lo)/|λ|`.
(ii) So, for MoveK with `|r|·(hi − lo) ≤ τ` and act = `a·xj + b·xk + w`,
act' = `a·yj + b·yk + w`: `L ≤ act ⟹ L − τ ≤ act'` and `act ≤ U ⟹ act' ≤ U + τ`. The
same for MoveJ with `|r|·(hi − lo)/|λ| ≤ τ`.
(iii) A rounded multiple: if `|r| ≤ c·|b|` with `0 ≤ c` then for MoveK
`|act' − act| ≤ c·|b|·|xk − B|`, and for MoveJ `|act' − act| ≤ c·|b|·|xj − B|/|λ|`.

**10. Without that test the rule is wrong for a near multiple (the numbers of part 3 of
the script).** Two rows, column j = (1, 1), column k = (1, 1 + 9/10^11), λ = 1, cj = 0,
ck = 1. Row 1: `xj + xk = 1`. Row 2: `1 + 5/10^5 ≤ xj + (1 + 9/10^11)·xk`. xj is free,
`0 ≤ xk ≤ 10^6`. As theorems about these numbers:
(i) the second entries are within 10^-10 relative: `|(1 + 9/10^11) − 1| ≤ (1/10^10)·1`
(the first entries are equal, so the detection, which compares the entries divided by the
first, accepts the pair with ratio 1);
(ii) `cj < ck/λ`, j has no upper bound, k's lower bound 0 is finite: case (b) applies and
fixes xk at 0;
(iii) the point `xk = (5/10^5)/(9/10^11)`, `xj = 1 − xk` satisfies both rows and
`0 ≤ xk ≤ 10^6`;
(iv) no xj satisfies both rows with `xk = 0`; every xj with `xj + 0 = 1` misses row 2 by
exactly 5/10^5;
(v) `|r_2|·(10^6 − 0) = 9/10^5`, which is more than 1/10^7; and with the upper bound 100
in place of 10^6, `|r_2|·(100 − 0) = 9/10^9 ≤ 1/10^7`.

**11. Why "if finite": the pair improves forever.** Case (a+) with no lower bound on j:
λ > 0, `ck/λ < cj`. For every point (xj, xk) and every `0 ≤ t` the point
`(xj − t, xk + t/λ)` has the same z, `xk ≤ xk + t/λ`, and its cost is lower by
`t·(cj − ck/λ)`. So for every M there is t ≥ 0 with cost below M. (The other three cases
are the same proof; state one more of your choice.)

## Your report

Your final message is the report: for each statement, proved as written or what was
changed and why; the names of the theorems; hypotheses the proofs do not need; anything
you noticed about the statements themselves. Save the compile output as `compile.txt` in
this folder.
