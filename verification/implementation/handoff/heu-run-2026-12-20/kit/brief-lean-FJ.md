# Brief: a Lean file for the jump values of Feasibility Jump (group FJ-02), before they are built

The owner's rule for this repository: a mathematical claim is stated in exact arithmetic and
proved in Lean before the code that rests on it is written. You write that file. Nothing else:
no Swift, no change to the repository.

## Where and how

- Write `/private/tmp/claude-501/s/225754098142/scratchpad/heu/lean/FeasibilityJump.lean`
  (make the folder). Do not write into `/Users/admin/Documents/ZTronLPOptimizer`; you may read
  its `verification/lean/` for the style of earlier files (`LockCounts.lean`,
  `KnapsackCover.lean`, `RayCheck.lean` are short models).
- Core Lean 4.36.0 only: **no Mathlib, no Batteries, no `import` that needs a download.**
  `Rat` is in core. Compile with the binary itself, never the launcher:
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads another toolchain).
- The file must compile with no error, no `sorry`, no `admit`, no `axiom` of yours. End it with
  `#print axioms` for each main theorem; only `propext`, `Classical.choice`, `Quot.sound` may
  appear.
- **Prove or refute, and never weaken a statement silently.** If a statement below is false,
  prove a counterexample in the file and say so in the report. If you must change a
  hypothesis to make something provable, say which and why.

## The setting (over the rationals, no tolerances)

One column with value v. It appears in rows i = 1…k. Row i holds when
`rl_i ≤ rest_i + a_i·v ≤ ru_i`, with `a_i ≠ 0`, `rest_i` the row's activity without the column;
a side may be missing (−∞ below, +∞ above): model a row as a lower condition, an upper
condition, or both, whichever is easiest (two one-sided rows with the same weight are a fine
model of a ranged row). The row's violation is
`viol_i(v) = max(rl_i − (rest_i + a_i·v), (rest_i + a_i·v) − ru_i, 0)`, its weight `w_i > 0`.
The function the heuristic minimizes over the column's bounds `[l, u]` is
`F(v) = Σ_i w_i·viol_i(v) + ω·c·v` (ω ≥ 0 the objective weight, c the cost).

## The statements

A. **The interval of a row** (row FJ-02.1 of the specification). For `a > 0`:
   `rl ≤ rest + a·v ≤ ru` iff `(rl − rest)/a ≤ v ≤ (ru − rest)/a`. For `a < 0` the ends swap.
   Two instances by computation: `2x + y ≤ 6` with `y = 2` holds exactly for `x ≤ 2`;
   `−x + y ≥ 1` with `y = 3` holds exactly for `x ≤ 2`.

B. **The violation through the interval** (FJ-02.2). With `[lo, hi]` the interval of A (one
   end possibly missing), `viol(v) = |a|·max(lo − v, v − hi, 0)`. So each finite end is a
   breakpoint of F whose slope change is `w·|a|`, and
   `F(v) = Σ_i α_i·(max(lo_i − v, 0) + max(v − hi_i, 0)) + γ·v` with `α_i = w_i·|a_i| ≥ 0`,
   `γ = ω·c`.

C. **The walk finds the minimum** (FJ-02.3). Define the right slope
   `D⁺(p) = γ − Σ_{lo_i > p} α_i + Σ_{hi_i ≤ p} α_i` and the left slope
   `D⁻(p) = γ − Σ_{lo_i ≥ p} α_i + Σ_{hi_i < p} α_i`.
   C1: for `v ≥ p`, `F(v) − F(p) ≥ D⁺(p)·(v − p)`; for `v ≤ p`, `F(p) − F(v) ≤ D⁻(p)·(p − v)`.
   C2: so `D⁺(p) ≥ 0` gives `F(v) ≥ F(p)` for every `v ≥ p`, and `D⁻(p) ≤ 0` gives it for every
   `v ≤ p`; a point of `[l, u]` with both (or `p = l` with the first, or `p = u` with the
   second) minimizes F over `[l, u]`.
   C3: the base slope: for p below every finite end, `D⁺(p) = γ − Σ_{lo_i finite} α_i`
   ("the weights of the rows violated to the left of everything").
   C4 (if it comes at a fair price; say so if not): when no end lies strictly between `q < p`,
   `D⁻(p) = D⁺(q)`, which is why "the first breakpoint where the slope turns nonnegative" has
   `D⁻ ≤ 0`.

D. **Integer columns: the row's rule, prove or refute** (FJ-02.4). The row says: "each
   breakpoint is rounded to the integer on its row's feasible side [up for a lower end `lo_i`,
   down for an upper end `hi_i`]; candidates are those integers and the bounds; the best
   candidate is returned", and its test asks that the result equal the minimum of F over every
   integer of `[l, u]`. I believe this is false. Suspected counterexample: two rows with
   `α = 1`, `x ≥ 10` and `x ≤ 5/2`, `γ = 0`, bounds `[0, 20]`: the candidates are 0, 20, 10
   and 2 with `F = 10, 35/2, 15/2, 8`… compute them yourself; `F(3) = 15/2` is the true
   minimum over the integers and 3 is not a candidate, and whether 10 ties it matters for
   what the counterexample shows, so find one where the candidates' best is strictly worse
   than the integer minimum (weights 1 and 11/10 should do) and prove it by computation.

E. **The repair of D, proved.** F is convex (`F(t·x + (1 − t)·y) ≤ t·F(x) + (1 − t)·F(y)` for
   `0 ≤ t ≤ 1`). For a convex F with a minimizer p over the rationals in `[l, u]` (l, u
   integers here, `l ≤ u`): if `lo ≤ p ≤ hi` with `lo, hi` integers of `[l, u]` and
   `hi − lo ≤ 1`, then every integer z of `[l, u]` has `F(z) ≥ min(F(lo), F(hi))`. So the
   integer jump value is the better of the two integers around the continuous one. State it
   with integers cast to rationals, without `floor` or `ceil` if those are awkward in core.
   Also the flat case the tie rule of FJ-02.5 needs: if F is constant on `[p₁, p₂]` and both
   are minimizers, every integer in `[p₁, p₂]` is an integer minimizer.

## The report (your final message)

For each of A to E: proved, refuted or changed, with the theorem's name in the file and the
statement as it stands there in one line; any hypothesis you added; the counterexample of D
in numbers; the compile command you ran and its output (it should be empty apart from the
`#print axioms` lines). Then one paragraph: what the Swift code of FJ-02.3 and FJ-02.4 should
compute, in words, as the file's theorems justify it.
