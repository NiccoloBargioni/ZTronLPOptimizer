# Brief: Lean 4 proofs for dual proofs in branch and bound (groups TRE-02 and TRE-03)

You write one Lean 4 file, `DualProofs.lean`, that proves (or refutes, with the nearest
true statement) the claims two Swift groups are about to be built on. The code is not
written yet; your theorems decide what it may assume. **State your exact model id in the
first line of your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/tre02/lean` (write
  `DualProofs.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` and the Swift sources named
  below freely; write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DualProofs.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`.
  Copy what you need from the files there and keep their names: `RayCheck.lean` (rows
  `rl ≤ A·x ≤ ru` with `Option Rat` bounds, sums over `Fin n`), `DualBound.lean`,
  `LoopBound.lean`, `NodeReach.lean` (a bound from multipliers by weak duality),
  `NodePropagation.lean` (the group before this one: boxes as predicates, "valid for F",
  "valid below c", reduced-cost fixing, a bound a row implies over a box, inward
  rounding; N1 to N8), `BoundTightening.lean` and `ImpliedFreeColumns.lean` (rule M1: a
  row implies a bound on a column over a box), `NodeBound.lean`. The files show which
  tactics work without Mathlib.
- Exact arithmetic over `Rat` and `Int`. No `sorry`, no `axiom`, no `native_decide`. End
  the file with one `#print axioms` line per headline theorem; only propext,
  Classical.choice, Quot.sound may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.
  Keep `PROGRESS.md` current, so a stop loses nothing. The machine is loaded.

## What the groups build

Design §8.9 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` ("### 8.9
Dual proofs") with §8.8 step 2, and the rows in
`/private/tmp/claude-501/s/149215044765/scratchpad/tre02/rows.md` (TRE-02 and TRE-03).
The search minimises `c·x` (+ a constant) over the integer-feasible points of a problem:
rows `rl ≤ A·x ≤ ru` (a bound may be infinite), a box `xl ≤ x ≤ xu`, some columns
integer. A NODE is the problem with a smaller box. The node's LP may also hold CUT ROWS
appended at the root (each valid for every integer-feasible point of the problem, not
for every point that satisfies the original rows).

- **From an infeasible node LP** the simplex returns a Farkas ray y, one entry per row
  (`farkasCheck` in `Sources/ZTronLPCore/Model/FarkasCertificate.swift`: read its sign
  convention and what it verifies: positive entries lean on lower row bounds, negative
  on upper ones). The group forms `p = Aᵀy` and `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)` and
  stores the row `p·x ≥ ρ` in a pool owned by the tree. At every later node, before the
  regular propagation, each pool row goes through rule M1 over the node's working box:
  if the row's largest activity over the box is below ρ (minus a tolerance) the node is
  closed without an LP; otherwise each entry may tighten a bound.
- **Cleaning before the pool** (the rule of CUT-03.4, `Cut.clean` in
  `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`: read it): a term `p_j·x_j` with a small
  coefficient is dropped and the constant falls by the term's largest value over the
  GLOBAL bounds of x_j (`p_j·u_j` for p_j > 0, `p_j·l_j` for p_j < 0); a dropped term on
  a column without that bound rejects the row; then the constant falls once more by
  1e-9·(1 + |ρ|).
- **From a node above the cutoff** (TRE-03): with the node LP's duals y and reduced costs
  `d = c − Aᵀy`, the group stores (d, ρ) with `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)` (plus the
  objective's constant) and reads the row as `d·x ≤ U − ρ`, U the cutoff AT THE TIME THE
  ROW IS USED (it tightens as the incumbent improves). Kept only "if the least `d·x`
  over the node's bounds exceeds U − ρ" (it would have closed its own node).

## The claims (name the theorems R1 … R9, with sub-letters)

- **R1 (the aggregated row).** For any y and any x with `rl ≤ A·x ≤ ru`:
  `(Aᵀy)·x ≥ Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`, where a term with an infinite bound is
  admitted only with a zero multiplier (y_i ≤ 0 where rl_i is missing, y_i ≥ 0 where
  ru_i is missing: state what the sum means then, as `RayCheck.lean` does). NOTHING
  about the box is used: the row holds at every point that satisfies the rows.
  (b) The row's example: rows `x + y ≥ 3` and `x − y ≤ 1`, ray (1, −0.5): the row is
  `0.5x + 1.5y ≥ 2.5`. (c) An equality row (rl = ru) takes either sign. (d) Refute the
  claim for a y with a positive entry on a row without a lower bound (a concrete
  instance where the "row" with that term read as 0 cuts a point off): so the code must
  reject such a ray or the sum must be −∞.
- **R2 (the certificate).** If the largest value of `p·x` over a box T (the sum of
  `p_j·u_j` for p_j > 0 and `p_j·l_j` for p_j < 0; +∞ if a needed bound is missing) is
  below ρ, no point of T satisfies the rows. Conversely `farkasCheck`'s condition, as
  the Swift function states it, implies exactly this (read the function; say what it
  checks beyond it, e.g. tolerances, which are not modelled).
- **R3 (valid everywhere, so valid at every node).** Let F be the integer-feasible set of
  the problem (rows, box, integrality). A row from R1 built from the ORIGINAL rows holds
  on all of F, hence at every node, whatever node produced the ray: closing a sibling
  with it loses no point (R2 on the sibling's box). (b) **With cut rows among the rows of
  the node LP** (each valid on F): the aggregated row still holds on F, with the cut
  rows' multipliers and right-hand sides inside p and ρ: so `fromRay(_ y:lp:)` must be
  given the LP the ray belongs to, cuts included; refute "p and ρ from the original rows
  alone" when y has a nonzero entry on a cut row (concrete instance). (c) **A row that is
  only valid in a subtree** (a local cut, a branching row, a row of bounds changed at the
  node and written as a row) among the aggregated ones makes the result valid in that
  subtree only: a concrete instance where the pooled row then cuts off a feasible point
  elsewhere. Say what the Swift must therefore check about the node LP's rows.
- **R4 (cleaning).** Dropping the term j from `p·x ≥ ρ` and lowering the constant by the
  term's largest value over a box G that is VALID FOR F (N1 of `NodePropagation.lean`)
  gives a row that holds on F. (a) the row's test: "the constant falls by the dropped
  term's largest value"; (b) lowering the constant further (the 1e-9·(1 + |ρ|)) keeps
  validity; (c) refuted with the wrong end (the term's smallest value); (d) refuted on a
  column without the needed bound (why the row is rejected); (e) **the global bounds of
  TRE-01 are of two kinds: valid for F (root propagation) and valid BELOW THE CUTOFF
  only (reduced-cost fixing, N4/N5). Cleaning with a bound that is valid only below the
  cutoff gives a row that is valid only below the cutoff:** a concrete instance where
  such a cleaned row fails at a feasible point (one that is not better than the
  incumbent). So either the pool row is marked `usesCutoff` when a cutoff-dependent
  bound was used, or cleaning uses the ORIGINAL bounds, or the row's enumeration test
  ("every pool row with `usesCutoff == false` holds at every feasible point", TRE-02.8)
  can fail. State and prove what IS true: the cleaned row holds at every point of F
  below the cutoff, and that is all the search needs (prove: closing a node or
  tightening a bound with a row valid below the cutoff c keeps every point of F with
  `f x < c`, and the minimum is still min(c, minimum inside)): the same shape as N2.
- **R5 (`tightenExtra`, rule M1 on a pool row).** For `p·x ≥ a` over a box T: (a) if the
  largest activity is below a, no point of T satisfies the row; (b) for p_j > 0,
  `x_j ≥ (a − largest activity of the others)/p_j`; for p_j < 0 the same quotient is an
  UPPER bound; an integer column rounds inward; (c) the row's example: `x + y ≥ 3`, x, y
  in [0, 2]: lower bounds 1 and 1; with x ≤ 0: infeasible; (d) nothing follows for an
  entry when another column's needed bound is missing; (e) a tolerance τ: "false when
  the maximum activity is below a − τ" refuses less: with τ ≥ 0 the node closed is
  still infeasible for the row; a bound from (b) moved OUTWARD by any amount stays
  valid (state it; the accepted-bound rule of `AcceptedBound.lean` is not re-proved).
- **R6 (cutoff rows, TRE-03).** For any y (signs as in R1) and `d = c − Aᵀy`: every x
  that satisfies the rows has `c·x ≥ ρ + d·x` (weak duality, with the objective's
  constant on both sides). So a point of F with `c·x ≤ U` has `d·x ≤ U − ρ`. (a) the row
  read at a LATER, smaller cutoff U' ≤ U is valid for the points with `c·x ≤ U'`; (b)
  **strict or not:** the search keeps looking for points with `f x < U` (or ≤ U − a
  step): a row valid for `c·x ≤ U` is valid for those; say which the proof needs; (c)
  the "kept if" rule: least `d·x` over the node's box above U − ρ means the node holds
  no point with `c·x ≤ U` (R2's shape); (d) `atLeastForm(cutoff:)` returns (−d, ρ − U):
  `(−d)·x ≥ ρ − U` is the same inequality; (e) duals y of ANY sign pattern admitted by
  R1 give a valid row (the node LP's own optimality is not needed: a run stopped on the
  cutoff has duals that are only dual feasible, or not even that: say exactly what is
  needed of y and d: is `d = c − Aᵀy` alone enough, with ρ taking the bound each y_i
  leans on, or must the reduced costs have the right signs at the bounds? Prove the
  weakest sufficient condition and refute the claim without it if it is needed).
  (f) **Cut rows in the node LP** as in R3 (b). (g) **Reduced costs of columns at bounds
  changed by the NODE:** the row `d·x ≤ U − ρ` is over x alone and uses no bound, so it
  is valid everywhere; refute the variant that folds the node's bounds into ρ (a
  concrete instance), since `lastDuals` of an engine might report an objective bound
  that includes the bound terms: say what ρ must NOT contain.
- **R7 (cleaning a cutoff row).** R4 for the ≥ form `(−d)·x ≥ ρ − U`: the dropped term's
  largest value over a valid box; a cutoff row is already "valid below the cutoff", so
  cutoff-dependent global bounds add nothing new here ((e) of R4 does not bite): state
  it. But the stored pair is (d, ρ) and U is read later: (a) cleaning done ONCE at
  insertion (constant lowered by a fixed amount) stays valid at every later cutoff
  U' ≤ U provided the box used was valid for the points below U (boxes valid below U
  are valid below U'); (b) the 1e-9·(1 + |ρ − U|) relaxation computed at insertion: is a
  relaxation by a constant amount still a relaxation at U'? (yes: prove); if the code
  recomputes it from the current constant each time, also fine: prove both.
- **R8 (the pool's bookkeeping loses nothing).** Removing a row from the pool (capacity,
  ageing) or refusing a duplicate never loses a point: propagation with a subset of
  valid rows is valid (one line; state it so the Swift tests need not argue it).
- **R9, where the claims stop.** Each as a concrete refutation or a plain remark in the
  report: (a) a ray that fails `farkasCheck` proves nothing (an instance: a y for which
  the "row" holds everywhere but closes no node: harmless; and one whose ρ is wrong
  because a sign is flipped: harmful: which of the two does the check exclude?); (b) a
  pool row is not given to the LP (§8.9): nothing to prove; (c) a row valid on F need
  not be valid on the LP relaxation's points once cuts are in it (R3 (b)): so the pool
  row must never be used to cut LP points, only to bound integer-feasible ones; (d)
  integrality is used only in R5 (b)'s rounding; (e) nothing about doubles, compensated
  sums or the tolerances 1e-9, 1e-7, 1e8.

## What you hand back

- `DualProofs.lean`, compiled: `compile.txt` ends with `exit 0` and holds no `error`, no
  `sorry` warning; one `#print axioms` per headline theorem.
- `REPORT.md`: FIRST what is false as worded and the nearest true statement; then claim by
  claim the theorem names; then a section **"What the Swift author must do differently
  from the rows"** (numbered, each one sentence of what to build and the theorem that
  says why); then what is not proved.
- Final message: at most 30 lines: model id; false claims first; the theorem count; the
  compile's last line; what is not proved.
