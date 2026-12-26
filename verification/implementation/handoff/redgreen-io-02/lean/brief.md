# Brief: Lean 4 proofs for group IO-02 (indicator constraints as big-M rows)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/io02/lean/`: the file
`IndicatorRows.lean`, `compile.txt` (the compiler's whole output and its exit code),
`REPORT.md`, and `PROGRESS.md` (update it after every statement that compiles, so a stop
loses nothing).

## The toolchain, and the rules

- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean IndicatorRows.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy what you need from the files there (sums over `Fin n` or over
  lists with `Rat`: `RayCheck.lean` has `sumN`, `dot`; `CutAccounting.lean` and
  `ImpliedFreeColumns.lean` have row activities over a box) and keep their names.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.

## What the group builds, and what has to be true

Specification v0.2 §9.3 (the bullet "Indicator constraints") and rows IO-02.1 to IO-02.7
(read them in `SPECIFICATION-v0.2.md`: search for "##### IO-02" and "### 9.3"). An MPS
file's section `INDICATORS` gives lines `IF row column value`: the row must hold when the
binary column z has that value (0 or 1). The reader rewrites the row with a big M taken
from the row's activity bounds over the box of the other columns: for a row `aᵀx ≤ b`,
`M = maxActivity − b` (0 when that is negative); for value 1 the row becomes
`aᵀx + M·z ≤ b + M`, for value 0 `aᵀx − M·z ≤ b`. A `≥ b` row uses
`M = b − minActivity` and the mirror. An equality becomes its `≤` half and a new row with
its `≥` half. `bigM` is computed "over the row without the binary".

Setting: columns x_1..x_n with finite bounds l_j ≤ x_j ≤ u_j where the row needs them
(maxActivity = Σ_{a_j>0} a_j·u_j + Σ_{a_j<0} a_j·l_j, minActivity the mirror), a binary z
in {0, 1}. "The indicator constraint holds at (x, z)" means: z = value → the row holds.

## Statements

**I1. The activity bounds.** For x in the box, minActivity ≤ aᵀx ≤ maxActivity (over the
columns of the row; a column with coefficient 0 needs no bound).

**I2. A `≤` row, value 1.** With M = max(maxActivity − b, 0), for x in the box and z in
{0, 1}: `aᵀx + M·z ≤ b + M  ↔  (z = 0 ∨ aᵀx ≤ b)`. (Row IO-02.4: "the new row holds
exactly when z differs from the value or aᵀx ≤ b".)

**I3. A `≤` row, value 0.** `aᵀx − M·z ≤ b  ↔  (z = 1 ∨ aᵀx ≤ b)`.

**I4. A `≥` row**, with M = max(b − minActivity, 0): value 1: `aᵀx − M·z ≥ b − M  ↔
(z = 0 ∨ aᵀx ≥ b)`; value 0: `aᵀx + M·z ≥ b  ↔  (z = 1 ∨ aᵀx ≥ b)`. (Find the mirror
the rows mean and state it; these are the forms that follow from I2, I3 by negating a.)

**I5. An equality** `aᵀx = b` as its two halves, each with its own M: both rewritten rows
hold ↔ (z ≠ value ∨ aᵀx = b).

**I6. Any larger M is as good, a smaller one is not.** For M' ≥ max(maxActivity − b, 0)
the statements I2, I3 hold with M' in place of M (so an M rounded up in floating point is
safe). For 0 ≤ M' < maxActivity − b there is a point of the box (when the box's maximum
is attained, which it is: give the point) that the rewritten row cuts off although the
indicator is off: concrete counterexample, and the general statement at the
activity-maximizing vertex. So: an M computed in doubles that comes out BELOW the exact
one cuts off feasible points; say in the report what the code has to do about rounding.

**I7. The rows' examples**, as concrete theorems: `x + y ≤ 4` with x, y in [0, 10] gives
M = 16; `x + y ≥ 4` gives M = 4; with M negative (a row that the box already satisfies,
say `x + y ≤ 30`) M is 0 and the rewritten row is the row, which holds on the whole box.

**I8. The binary in its own row.** Suppose the indicator's binary z itself has a
coefficient a_z in the row (the row reads `aᵀx + a_z·z ≤ b`), and M is computed "over the
row without the binary" as above; the rewrite adds ±M to the coefficient a_z. For value 1
(`aᵀx + (a_z + M)·z ≤ b + M`) and for value 0 (`aᵀx + (a_z − M)·z ≤ b`): is the new row
equivalent to "z = value → aᵀx + a_z·z ≤ b" on the box? Prove each case that is true and
refute each that is false with a concrete model; for a false one give the M that makes it
true (it will involve a_z) and prove that.

**I9. Where the claims stop** (each concrete, each a theorem): (a) x outside its box: the
rewritten row with z off can fail (so the equivalence is on the box only; the model keeps
the bounds, so this is fine, but say it); (b) z fractional (the relaxation): the rewritten
row is weaker than the indicator in the sense that a point with z = 1/2 can violate
`aᵀx ≤ b` — expected, the big-M relaxation; (c) an infinite activity bound: no finite M
works (for every M there is a point of the box with the indicator off that the row cuts
off): one unbounded column, concrete for an arbitrary M; (d) a column that is not binary
(z in {0, 1, 2}): the rewrite with value 1 at z = 2 — say what it does.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
