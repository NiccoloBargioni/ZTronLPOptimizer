# Brief: Lean 4 proofs for the solves of the sparse LU factorization (groups LU-05 to LU-07: `ftran`, `btran`, singular bases and their repair, the product-form update)

You write one Lean 4 file, `SparseLUSolves.lean`, that proves (or refutes, with the
nearest true statement) the claims three Swift groups are about to be built on. The code
is not written yet; your theorems decide what it may assume.

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/lean` (write
  `SparseLUSolves.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` freely; write nothing in
  that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SparseLUSolves.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. **Start from `verification/lean/SparseLUElimination.lean`** (the
  lane's first file, 734 lines: its sums over `List.range`, its one-step identity E1
  "a row of B is recovered from the reduced row, its multiplier and the U row", its
  induction over a list of pivots E2, and the tactics that work without Mathlib); copy
  what you need and keep its names.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 20 minutes; at 30 minutes stop and report what compiles and what is left.
  Keep `PROGRESS.md` current (what compiles so far), so a stop loses nothing. If the
  general statements S1 to S4 cost too much for n pivots, prove them for the pivot order
  as the identity order (pivot t is row t, position t) and say so: the code's row and
  position permutations are a relabelling.

## What the groups build

Design §5.2 to §5.4 of `SPECIFICATION-v0.2.md` (headings "### 5.2 The factorization",
"### 5.3 Solves", "### 5.4 Updates"; rows under "##### LU-05", "##### LU-06",
"##### LU-07"). The factorization of the m × m basis matrix B is m pivots (i_t, j_t)
(a row and a basis position; the rows are a permutation, the positions are one), for each
pivot a column eta (the multipliers ℓ_{k,t} of the rows k pivoted later) and a U row
(the entries U_t[j] of row i_t at the moment it was the pivot row, over the positions
pivoted at t or later; u_t = U_t[j_t] ≠ 0). From the first file's E1, by induction:
row i_t of B is `U_t + Σ_{s<t} ℓ_{i_t,s}·U_s`, that is B = L·U with L unit lower
triangular and U upper triangular in the pivot order. §5.3:

- `ftran` (B·x = b), y indexed by row, x by position: for t = 1…m, `y[k] −= ℓ_{k,t}·y[i_t]`
  over the eta of t; then for t = m…1, `x[j_t] = (y[i_t] − Σ_{j≠j_t} U_t[j]·x[j]) / u_t`.
- `btran` (Bᵀ·w = c): for t = 1…m, `v_t = c[j_t] / u_t`, then `c[j] −= U_t[j]·v_t` over the
  other entries of row t, and `w[i_t] = v_t`; then for t = m…1,
  `w[i_t] −= Σ_k ℓ_{k,t}·w[k]`.

## Statements

- **S1, the L part.** The column sweep of `ftran` (for t ascending, subtract
  ℓ_{k,t}·y[i_t] from every later row k) ends with y solving L·y = b:
  `y_t + Σ_{s<t} ℓ_{t,s}·y_s = b_t` for every t (pivot order). (The sweep is
  column-oriented, the equation row-oriented: prove that the sweep's result is the
  forward substitution.)
- **S2, the U part.** With every u_t ≠ 0, the back substitution for t descending gives x
  with `Σ_{j≥t} U_t[j]·x_j = y_t` for every t.
- **S3, `ftran` solves the system.** If B = L·U entrywise
  (`B k p = Σ_s L k s · U s p`, L unit lower triangular, U upper triangular with a
  nonzero diagonal), the x of S1 then S2 satisfies `Σ_p B k p · x p = b k` for every row
  k. And it is the only solution (two solutions are equal), so B is invertible exactly
  as far as the pivots are nonzero.
- **S4, `btran` solves the transposed system.** The column sweep over the U rows (first
  loop) ends with v solving Uᵀ·v = c (`Σ_{s≤t} U_s[t]·v_s = c_t`); the second loop gives
  w with Lᵀ·w = v; and then `Σ_k B k p · w k = c p` for every position p.
- **S5, the examples the tests stand on, by computation.** (a) a 4 × 4 of your choice with
  small integer entries and a pivot order that is NOT the identity on rows or on
  positions (state B, the pivots, the etas, the U rows; check B = L·U, and `ftran` and
  `btran` on one right-hand side each, with the numbers); (b) the all-logical basis: B
  has the entry −1 at (i_t, j_t) and nothing else; both solves return the negated
  right-hand side, permuted (`x[j_t] = −b[i_t]`, `w[i_t] = −c[j_t]`); (c) m = 0: nothing
  to solve.
- **S6, singular bases (LU-06).** Suppose the factorization ends after r < m pivots:
  every remaining active entry is zero (or refused). (a) *The counts pair:* each pivot
  removes one row and one position, so m − r rows are active and m − r positions are
  without a pivot. (b) *The repair factors, in exact arithmetic:* let B′ be B with each
  unpivoted position's column replaced by the column of a logical of one of the still
  active rows, paired one to one (a logical of row k is the column with −1 in row k and
  0 elsewhere). Then the same r pivots apply to B′ with the same multipliers (the
  multipliers read only the pivoted positions' columns, which are unchanged), the pivot
  rows have 0 in the replaced positions (a pivot row is not an active row), so the
  active part of B′ after the r steps is −1 at the paired places and 0 elsewhere: m − r
  more singleton pivots, B′ factors completely and is invertible. Prove it for one
  elimination step and one replaced column if the general statement costs too much, and
  on an example by computation: the 3 × 3 with a repeated column (columns 0 and 2
  equal), and the 3 × 3 with a zero column.
- **S7, the product-form update (LU-07; §5.4).** B′ is B with the column at position p
  replaced by a column a; α solves B·α = a; x⁰ solves B·x⁰ = b. If α_p ≠ 0, then
  x with `x_p = x⁰_p / α_p` and `x_j = x⁰_j − (x⁰_p / α_p)·α_j` for j ≠ p solves
  B′·x = b (the eta applied AFTER the base solve). Transposed: for a right-hand side c,
  let `c′_p = (c_p − Σ_{j≠p} α_j·c_j) / α_p` and `c′_j = c_j` for j ≠ p; if w solves
  Bᵀ·w = c′ then w solves B′ᵀ·w = c (the eta applied BEFORE the base solve). And if
  α_p = 0, B′ is singular when B is invertible (give the 2 × 2, and the general
  statement if cheap: α with α_p = 0 gives a nonzero vector in the null space of B′).
- **S8, where the claims stop.** (a) *A zero pivot that is skipped* (row LU-05.3: "a zero
  pivot value is skipped"): with u_t = 0 the back substitution leaves x[j_t] as it was;
  show on a 2 × 2 that the result then does not solve the system (or that the system has
  no solution): the skip is a guard against a division, not a solve. (b) *A tolerance
  relative to the largest entry refuses the −1 of a logical:* the matrix diag(10¹², −1)
  is invertible, and its second pivot is below 10⁻¹¹ times the largest entry: with the
  rule of LU-02 and LU-06.4 the repaired basis of S6 (b) can still be refused when a
  structural entry is above 10¹¹. (c) *The repair needs the pairing:* replacing an
  unpivoted position by the logical of a row that is NOT active can leave B′ singular
  (give the 2 × 2 or 3 × 3). (d) *The solves are exact only for exact factors:* if an
  entry of U_t is replaced by 0 (dropped), `ftran`'s x solves the system of the changed
  matrix, and the residual of the true system in row i_t is exactly the dropped entry
  times x at its position (one step, entrywise).

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved (and for S1 to S4
whether the pivot order is general or the identity); the last 12 lines of `compile.txt`;
the line count; the clock.
