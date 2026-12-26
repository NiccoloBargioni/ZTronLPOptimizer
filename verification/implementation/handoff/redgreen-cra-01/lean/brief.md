# Brief: Lean 4 proofs for group CRA-01 (a penalty crash: coordinate sweeps on an augmented Lagrangian)

You write one Lean 4 file, `PenaltyCrash.lean`, that proves (or refutes, with the nearest
true statement) the claims a Swift group is about to be built on. The code is not written
yet; your theorems decide what it may assume.

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/642156962994/scratchpad/cra01/lean` (write `PenaltyCrash.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there).
  Read `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` freely; write nothing
  in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean PenaltyCrash.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy what you need from the files there (sums over lists or over
  `Fin n` with `Rat`: `RayCheck.lean` has `sumN`, `dot`; `CutAccounting.lean`,
  `ImpliedFreeColumns.lean` and `IndicatorRows.lean` have row activities; the files show
  which tactics work without Mathlib) and keep their names.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.
  Keep `PROGRESS.md` current (what compiles so far), so a stop loses nothing.

## What the group builds, and what has to be true

Design §5.15 (repository file `SPECIFICATION-v0.2.md`, heading "### 5.15", and the rows
under "##### CRA-01"). For an LP with column bounds l ≤ x ≤ u (either may be infinite),
costs c, rows with ranges rl_i ≤ a_iᵀx ≤ ru_i (either end may be infinite), multipliers λ_i
and a penalty parameter μ > 0:

    r(act) = act − ru  if act > ru;   act − rl  if act < rl;   0 otherwise   (rl ≤ ru)
    h(x)   = cᵀx + Σ_i λ_i·r_i + (1/(2μ))·Σ_i r_i²,   r_i = r(a_iᵀx)

A sweep visits column j: over the rows of the column with r_i ≠ 0,
`g = c_j + Σ a_ij·(λ_i + r_i/μ)`, `H = (1/μ)·Σ a_ij²`; if H > 0 the column moves by
`t = −g/H`, clipped to its bounds; if H = 0 it moves to the finite bound the sign of c_j
prefers (lower when c_j > 0, upper when c_j < 0), else stays. A move that raises h is
undone and tried once at half the step, then dropped. After a round of sweeps
`λ_i ← λ_i + r_i/μ`, then `μ ← μ/10`; 6 rounds of 5 sweeps.

Model an infinite end as an `Option Rat` (none = infinite) or as two cases; a row's
contribution along a move of column j by t is `act_i + a_ij·t`.

## Statements

- **P1, the residual.** For rl ≤ ru: r = 0 exactly when rl ≤ act ≤ ru; r > 0 exactly above
  ru and then r = act − ru; r < 0 exactly below rl; the row's own example (range [1, 3],
  activities 0, 1, 3, 5 give −1, 0, 0, 2).
- **P2, the model is exact while no row changes side.** One row's term
  φ(act) = λ·r(act) + r(act)²/(2μ). If act and act + a·t are both above ru (or both below
  rl), then φ(act + a·t) − φ(act) = (λ + r/μ)·a·t + a²·t²/(2μ) with r = r(act). If both
  are inside the range the difference is 0. Hence, summed over a finite list of rows
  each of which stays on its side (violated the same way, or inside), with the cost
  term: h(x + t·e_j) − h(x) = g·t + H·t²/2 with the g and H above (the sums over the
  violated rows).
- **P3, the Newton step lowers the model.** For H > 0 and t* = −g/H: g·t* + H·t*²/2 =
  −g²/(2H) ≤ 0, no t gives less, and every t between 0 and t* (the clipped step, the
  half step) gives g·t + H·t²/2 ≤ 0. For H = 0 the model is g·t (and g = c_j when no row
  of the column is violated): a move against the sign of c_j does not raise it.
- **P4, clipping.** For l ≤ x ≤ u and any t, the clipped move t' = clip(x + t, l, u) − x
  keeps x + t' in the box, has the sign of t or is 0, and |t'| ≤ |t|; with P3 a clipped
  Newton step does not raise the model.
- **P5, where P2 stops: a row that changes side.** φ is not convex when λ ≠ 0 (give the
  example), and the model sees only the rows violated at the start. Give concrete
  instances, each with the values of h: (a) a column with no violated row (H = 0) and
  c_j < 0 moves to its upper bound and RAISES h, because a row that held is now violated
  (for instance c = −1, x in [0, 10], the row x ≤ 1, μ = 1, λ = 0: h goes from 0 to
  −10 + 81/2); (b) the same model: the half step raises h too (−5 + 16/2 = 3), although
  the step to x = 1 would lower it to −1: the rule "half once, then drop" leaves the
  column where it is; (c) a Newton step with H > 0 that raises h because a violated row
  crosses to the other side of its range or another row leaves its range. So "h never
  rises" holds only because the code measures h and undoes the move: prove the trivial
  statement that a move accepted only when h(new) ≤ h(old) gives a non-increasing
  sequence (a fold over a list of accepted or rejected moves), and that with the
  allowance of the row (accept when h(new) ≤ h(old) + ε·(1 + |h(old)|)) k accepted moves
  can raise h by at most what that allowance sums to (state the bound you can prove; for
  h ≥ 0 bounded by B it is at most k·ε·(1 + B)).
- **P6, the multiplier update.** With λ' = λ + r/μ at a point x: for every column j the g
  of the sweep at (λ, μ) equals c_j + Σ a_ij·λ'_i over the violated rows (the Lagrangian's
  reduced cost at the new multipliers, without a penalty term); a row inside its range
  keeps its multiplier (r = 0). After 6 divisions by 10, μ is the first μ times 10⁻⁶
  exactly in rationals (say in the report that in doubles it is not exact, so a test
  must compare within a relative tolerance).
- **P7, the start.** The bound nearer to zero (the lower one on a tie; 0 when the column
  is free, i.e. both infinite; the finite one when one is infinite... as §5.15 words it:
  "each column at its bound nearer to zero, or 0 when free") lies in [l, u] whenever
  l ≤ u; say what "nearer to zero" gives when 0 is strictly inside a box with two finite
  bounds (a bound, not 0), and that it is still inside the box.
- **P8, the work count.** A move makes at most 4 passes over the column's entries that
  change the activity (apply, undo, apply half, undo), and exactly 1 when the first try
  is kept; with 30 sweeps the passes are at most 120 per entry and exactly 30 when no
  move is undone (arithmetic; state it over a list of per-move pass counts in {1, 3, 4}).
  Note in the report that a pass which only reads the column (to compute g and H) is not
  in that count: if it were, the bounds would be 2 and 5 per move.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
