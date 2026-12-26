# Brief: Lean 4 proofs for group PRB-01 (probing on binary columns in a MILP presolve)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/prb01/lean/`: the file `Probing.lean`,
`compile.txt` (the compiler's whole output and its exit code), `REPORT.md`, and
`PROGRESS.md` (update it after every statement that compiles, so a stop loses nothing).

## The toolchain, and the rules

- Compile ONLY with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean Probing.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy the preamble you need (sums, `LP`, `act`, `obj`, `InBox`,
  `Feasible`, `IntegralOn`, `MFeasible`, `MOptimal`, `MUnbounded`, `KeepsOpt`, `KeepsFeas`,
  `setv`, `withCols`, `setUpper`, `setLower`, …) from
  `verification/lean/BoundRulesAsBounds.lean` (lines 1 to about 500) or
  `verification/lean/MILPReduction.lean`, and keep their names.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (a concrete problem in the file), then state and prove the nearest true statement, and say
  so first in the report.
- No sub-agent, no background job, no git command that changes anything, no download.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.

## What the group builds, and what has to be true

Specification v0.2 §7.9 (after Savelsbergh 1994), rows PRB-01.1 to 01.7 (read them in
`SPECIFICATION-v0.2.md`: search for "##### PRB-01" and "### 7.9"). For a binary column x (an
integer column with bounds 0 and 1), a propagator fixes x at 1, propagates, records the
outcome and the bounds it implies, undoes; the same at 0. Then:

| The two outcomes | What is concluded |
|---|---|
| both infeasible | the problem is infeasible |
| one infeasible | the column is fixed at the other value |
| another column has bounds [l⁰, u⁰] in one branch and [l¹, u¹] in the other | its bounds become [min(l⁰, l¹), max(u⁰, u¹)] where that is tighter |
| in the branch x = 1 a binary y is fixed at 0 (or at 1) | the edge (x, y) (or (x, ȳ)) enters the clique table; the same from the branch x = 0 with x̄ |

"Everything probing concludes keeps every feasible point", where feasible means
mixed-integer feasible (`MFeasible P I`): the relaxation's points are NOT kept, and that is
intended.

Model a probe by what it guarantees, not by how the propagator works. With
`fixCol P x v` = P with both bounds of column x set to `some v`:
- "the probe at v is infeasible" is the hypothesis `∀ y, ¬ MFeasible (fixCol P x v) I y`;
- "the probe at v leaves column z in [l, u]" is `∀ y, MFeasible (fixCol P x v) I y → l ≤ y z ∧ y z ≤ u`
  (a missing side is no claim on that side: use `Option Rat` sides as the preamble's
  `Within1` does, or two separate statements, as is simpler).
That the propagator's bounds do have this guarantee is the subject of
`verification/lean/BoundTightening.lean` and `FixPropagateCovering.lean` (cite, do not
prove again).

A literal is a column with a flag: `lval y (x, false) = y x`, `lval y (x, true) = 1 − y x`.
An edge (a, b) is valid for (P, I) when `∀ y, MFeasible P I y → lval y a + lval y b ≤ 1`.

## Statements

Throughout: `Binary P I x` means `I x`, `P.xl x = some 0`, `P.xu x = some 1`.

**H1. The split.** `Binary P I x`, `MFeasible P I y` ⇒ `y x = 0 ∨ y x = 1`, and
`MFeasible (fixCol P x (y x)) I y`. Conversely `MFeasible (fixCol P x v) I y` with
v ∈ {0, 1} ⇒ `MFeasible P I y` and `y x = v`.

**H2. Both probes infeasible.** No `MFeasible` point of `fixCol P x 0` and none of
`fixCol P x 1` ⇒ none of P.

**H3. One probe infeasible.** No `MFeasible` point of `fixCol P x 1` ⇒
`∀ y, MFeasible P I y ↔ MFeasible (fixCol P x 0) I y`; hence the same optima
(`MOptimal P I y ↔ MOptimal (fixCol P x 0) I y`) and the same unboundedness. The mirrored
statement with 0 and 1 exchanged. Note in the report that nothing is asked of the other
probe (it may have ended at its work limit).

**H4. The hull.** If the probe at 0 leaves column z in [l⁰, u⁰] and the probe at 1 leaves
it in [l¹, u¹], every `MFeasible` point of P has `min l⁰ l¹ ≤ y z ≤ max u⁰ u¹`; so P with
column z's upper bound replaced by `max u⁰ u¹` (and, separately, its lower bound by
`min l⁰ l¹`) has exactly the `MFeasible` points of P, the same optima and the same
unboundedness. One side at a time is enough (the code changes a side only where the hull is
tighter than the bound in place). Also the degenerate case as a corollary: when one branch
only repeats the column's own bound, the hull is no tighter than that bound.

**H5. Implications are edges.** `Binary P I x`, and column y has bounds 0 and 1 (say in the
report whether y's integrality is used: it should not be needed for the inequality):
 (a) the probe at 1 leaves y at 0 (`∀ p, MFeasible (fixCol P x 1) I p → p y = 0`) ⇒ the
     edge ((x, false), (y, false)) is valid;
 (b) the probe at 1 leaves y at 1 ⇒ ((x, false), (y, true)) is valid;
 (c) the probe at 0 leaves y at 0 ⇒ ((x, true), (y, false)) is valid;
 (d) the probe at 0 leaves y at 1 ⇒ ((x, true), (y, true)) is valid.
Check the three examples of row PRB-01.5 as concrete problems: `x + y ≤ 1` gives (x, y);
`x − y ≤ 0` gives (x, ȳ); `x + y ≥ 1` gives (x̄, ȳ) (each as: the hypothesis of the right
case holds on that problem, so the edge is valid).

**H6. The chain.** Conclusions are kept and the next column is probed on the tightened
problem. If P and Q have the same `MFeasible` points, an edge valid for Q is valid for P,
and a conclusion H3 or H4 drawn on Q gives a problem with the same `MFeasible` points as P
(transitivity). State it so that an induction over a list of conclusions is one line.

**H7. Where the claims stop** (concrete problems in the file, each a theorem):
 (a) the relaxation is not kept: a problem where H3 fixes x at 0 and a point of the LP
     relaxation with x = 1/2 is lost (so no dual postsolve exists; say so);
 (b) x must be integer: with x continuous in [0, 1], both "probes" may be infeasible while
     the problem has a point (x = 1/2);
 (c) x must have the bounds 0 and 1: an integer column in [0, 2] probed at 0 and 1 only;
     both infeasible, and the problem has the point x = 2;
 (d) a point that is feasible only within a tolerance is not kept: a problem with a row
     `x + y ≥ 1 + ε` (y ≤ 0, so the branch x = 1 has no exact point and one point within ε)
     and a row with a large coefficient M: state as arithmetic what a bound derived in a
     branch that holds only within ε can cost another column (M·ε), in the manner of
     `BoundTightening.lean` section 9 (`midpoint_misses_row_by_half`, `witness_…`). Keep it
     small: two or three witness theorems are enough.

## The report (`REPORT.md`, and the same text as your final message, at most 60 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 15 lines of
`compile.txt`; the line count; the clock.
