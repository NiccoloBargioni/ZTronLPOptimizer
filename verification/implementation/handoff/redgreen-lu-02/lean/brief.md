# Brief: Lean 4 proofs for the sparse LU factorization (groups LU-02 to LU-04: singleton pivots, threshold pivot choice, elimination and fill)

You write one Lean 4 file, `SparseLUElimination.lean`, that proves (or refutes, with the
nearest true statement) the claims three Swift groups are about to be built on. The code
is not written yet; your theorems decide what it may assume.

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/642156962994/scratchpad/lu/lean` (write `SparseLUElimination.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there).
  Read `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` freely; write nothing
  in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SparseLUElimination.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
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

## What the groups build, and what has to be true

Design §5.2 (repository file `SPECIFICATION-v0.2.md`, heading "### 5.2 The factorization",
and the rows under "##### LU-02", "##### LU-03", "##### LU-04"). The m × m basis matrix
B is factored by m pivots (i_t, j_t) (a row and a basis position): for the pivot (i, j)
with value a_ij ≠ 0 the row i as it stands becomes a row of U; every other active row k
with an entry in position j gets the multiplier ℓ_k = a_kj / a_ij (stored in a column eta
of L) and becomes row k − ℓ_k·row i; row i and position j leave the active matrix.

Model a matrix as a function `Nat → Nat → Rat` (or over `Fin`), a row as a function of the
position; keep statements entrywise wherever you can (no matrix product is needed for E1
to E6).

## Statements

- **E1, one elimination step.** With a' k p = a k p − (a k j / a i j)·a i p for k ≠ i:
  a' k j = 0; for every p, a k p = a' k p + ℓ_k·a i p (the row of B is recovered from the
  reduced row, its multiplier and the U row: the identity the product of the etas and
  the U rows rests on); for p ≠ j, a' k p is the Schur complement entry
  a k p − a k j·a i p / a i j.
- **E2, the step keeps the solutions.** For a right-hand side b (a function of the row)
  and a finite number of positions (a sum over `List.range n` or `Fin n`): x satisfies
  every row equation Σ_p a k p·x p = b k of the matrix before the step exactly when it
  satisfies row i's equation and, for k ≠ i, Σ_p a' k p·x p = b k − ℓ_k·b i. (This is
  the forward pass applied to b, and why the reduced system plus the U row is the
  original system.) State it for one step; then by induction for a list of steps if it
  comes cheaply (say in the report whether the induction is proved).
- **E3, a position singleton** (position j has one active entry, in row i: a k j = 0 for
  k ≠ i): every multiplier is 0 and no row changes (a' = a on the other rows): no
  elimination, no fill; the eta is empty.
- **E4, a row singleton** (row i has one active entry, in position j: a i p = 0 for
  p ≠ j): a' k p = a k p for p ≠ j, and a' k j = 0: the other rows lose their entry in
  j and nothing else changes; the U row is the pivot alone; the multipliers are the
  column below the pivot divided by it.
- **E5, fill only where both patterns meet.** a' k p ≠ a k p implies a k j ≠ 0 and
  a i p ≠ 0. So a new nonzero in row k, position p (a k p = 0, a' k p ≠ 0) needs an
  entry of row k in the pivot position and an entry of the pivot row in p: at most
  (rowCount − 1)·(colCount − 1) of them (prove the count if it is cheap over finite
  lists; otherwise the entrywise statement and say so).
- **E6, the threshold bounds the multipliers.** If |a i j| ≥ u·|a k j| with u > 0 then
  |ℓ_k| ≤ 1/u (u = 1/10 gives 10), and |a' k p| ≤ |a k p| + (1/u)·|a i p|. And the
  entry of largest magnitude in its column always passes the threshold for u ≤ 1 (so a
  position with a nonzero active entry always has a candidate).
- **E7, the examples the tests stand on, by computation.** (a) the dense 3 × 3 of your
  choice with small integer entries: one step leaves the 2 × 2 Schur complement (give
  the numbers); (b) a 3 × 3 where one update cancels exactly and leaves a row singleton:
  rows (2, 1, 0), (4, 2, 1), (0, 1, 1), pivot (row 0, position 0): row 1 becomes
  (0, 0, 1); (c) a lower triangular 4 × 4 pivots by row singletons with etas equal to
  the columns below the pivots divided by them, and an upper triangular 4 × 4 by
  position singletons with empty etas.
- **E8, where the claims stop.** (a) *Singularity, exact:* if after some steps an active
  position has only zeros in the active rows while a row is still active, the matrix is
  singular: show it on rows (1, 2), (2, 4) (after the step the remaining active entry is
  0, and the vector (2, −1) is in the null space), and, if it comes cheaply, in general
  for one step (a zero active column after one step gives a nonzero x with Bx = 0).
  (b) *Singularity, by tolerance, is a judgement:* the matrix with rows (1, 0),
  (0, 10⁻¹²) is invertible, and its second pivot is below 10⁻¹¹ times the largest entry:
  the rule refuses an invertible matrix (as the dense factorization does). (c) *Dropping
  is an error, not an identity:* if an entry a' k p is replaced by 0 (|a' k p| below the
  drop tolerance), the row recovered by E1 differs from the row of B by exactly a' k p
  in position p and nowhere else. (d) *A pivot of 0* (a i j = 0): the formulas of E1 do
  not recover the row (give the 2 × 2). (e) *Without the threshold* a multiplier is
  unbounded: rows (ε, 1), (1, 1) with pivot ε give ℓ = 1/ε.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
