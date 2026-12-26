# Brief: Lean 4 proofs for propagation at the nodes of branch and bound (group TRE-01)

You write one Lean 4 file, `NodePropagation.lean`, that proves (or refutes, with the
nearest true statement) the claims a Swift group is about to be built on. The code is not
written yet; your theorems decide what it may assume. **State your exact model id in the
first line of your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/lean` (write
  `NodePropagation.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` and the Swift sources named
  below freely; write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean NodePropagation.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`.
  Copy what you need from the files there and keep their names: `NodeBound.lean` (points
  of any type, boxes as predicates, `Sub B' B`, bounds of a node, the cutoff hand-over),
  `BoundTightening.lean` and `ImpliedFreeColumns.lean` (a row implies a bound on a
  column over a box; inward rounding for an integer column), `DualBound.lean`,
  `LoopBound.lean`, `NodeReach.lean` (a lower bound from multipliers by weak duality,
  rows as sums over `List.range` with `Rat`), `Probing.lean`, `UnboundedInteger.lean`
  (integer points). The files show which tactics work without Mathlib.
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

## What the group builds

Design §8.8 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` ("### 8.8
Propagation at the nodes") and the rows in
`/private/tmp/claude-501/s/149215044765/scratchpad/tre01/rows.md` (TRE-01; TRE-02 and
TRE-04 only so that you see what reads the global bounds later). The search minimises
`f` over the integer-feasible points of a problem (rows, a box, some columns integer).
The tree keeps **global bounds** G (a box inside the problem's box), tightened (a) at the
root by activity propagation of the rows, (b) after each improving incumbent by the
**reduced-cost fixing rule with the root LP's state and the new cutoff** (the rule is
`applyReducedCostFixing` in
`/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPBranchAndBound/TreeSearch.swift`:
read it: a column nonbasic at its lower bound l in the LP with reduced cost d > 0 gets
the upper bound `l + floor((cutoff − z)/d)`, z the LP's optimal value; symmetric at the
upper bound). A node's box is G intersected with the node's own bound changes; before
its LP the propagator runs on that box; "infeasible" closes the node; tightened bounds
of integer columns are merged into the node's changes (its children inherit them),
tightened bounds of continuous columns are given to this node's LP only. A worker may
hold an OLDER snapshot of G (it refreshes by a version number).

Model it as `NodeBound.lean` does: points of a type α, `f : α → Rat`, the problem's
feasible set `F : α → Prop` (integrality inside F), boxes as predicates. Say that a box
`T` is **valid for F** when every point of F is in T, and **valid below c** when every
point of F with `f x < c` is in T.

## Statements

- **N1, a tightening that is valid keeps the optimum.** If T is valid for F then
  `F ∧ T = F`; if T is valid below c and x* in F has `f x* = c` (the incumbent, the
  cutoff c), then the minimum of f over F is `min(c, minimum over F ∧ T)`: precisely,
  (a) every point of F with value below c is in `F ∧ T`; (b) if `F ∧ T` has no point with
  value below c then x* is optimal for F. So the search may work inside T as long as it
  keeps x*.
- **N2, intersections and stale snapshots.** If T1 and T2 are valid (for F, or below c)
  then so is their intersection; if T is valid below c and c' ≤ c then T is valid below
  c' (a later, better cutoff keeps earlier tightenings); a box LOOSER than a valid one
  is valid (a worker with an older snapshot is safe). And the mixed case: T1 valid for F
  and T2 valid below c gives `T1 ∧ T2` valid below c ONLY (not for F): give the example
  where a point of F with value c is outside (so **the global bounds, once reduced-cost
  fixing has written into them, must not be used to judge whether a point is feasible**:
  state it as a theorem with the counterexample: a feasible point with value ≥ c outside
  G).
- **N3, root propagation.** A bound implied by a row over a box that is valid for F is
  valid for F (take "the row implies `x_j ≤ v` on the box" as a hypothesis, as
  `BoundTightening.lean` does, or re-prove `implied_upper_pos` for one row; cite the
  name), and for an integer column the inward rounding keeps validity. The rows'
  example: `2x + 3y ≤ 6`, x and y integers in [0, 10]: the global upper bounds become 3
  and 2 (prove the numbers: `x ≤ (6 − 3·0)/2 = 3`, `y ≤ 6/3 = 2`), and every integer
  point of the row in the box is inside.
- **N4, reduced-cost fixing at the root with a cutoff.** Rows `rl ≤ A x ≤ ru`, box
  `l ≤ x ≤ u`, cost c, minimise. Let y be ANY multipliers, `d = c − Aᵀy`, and
  `z = dualBound` (the weak-duality bound over the box, as `DualBound.lean` /
  `LoopBound.lean` define it: each term at its minimising side). Prove: for every point
  x of the box that satisfies the rows, and a column j with `d_j > 0`:
  `f x ≥ z + d_j·(x_j − l_j)`. Hence a point with `f x < cutoff` has
  `x_j − l_j < (cutoff − z)/d_j`, and for an integer column and integer l_j:
  `x_j ≤ l_j + floor((cutoff − z)/d_j)`: wait: check the edge `x_j − l_j =
  (cutoff − z)/d_j` exactly: the rule keeps it (floor), and such a point has `f x ≥
  cutoff`: say whether the rule is "valid below cutoff" (it must be) and whether it is
  also valid for `f x ≤ cutoff` (the code adds 1e-9 before the floor: with the 1e-9 the
  bound is looser, never tighter: prove "looser keeps validity" from N2). Symmetric at
  the upper bound with `d_j < 0`. **Crucial hypothesis to make explicit: l_j is the
  bound the term of column j was taken at in z** (the LP's lower bound when it was
  solved). If the global lower bound has since moved UP to l'_j > l_j and the rule is
  applied with l'_j in place of l_j (`x_j ≤ l'_j + floor((cutoff − z)/d_j)`): is that
  still valid below the cutoff? (z was computed with l_j; a point has
  `f x ≥ z + d_j·(x_j − l_j) ≥ z + d_j·(x_j − l'_j)`: prove or refute, and say exactly
  which combination of "old z, new bounds" is safe; the code tests `|value − lower| ≤
  1e-6` with the CURRENT lower and the LP's value.) Also: z taken from a root LP that
  held cuts (rows valid for every integer point of F, added to A): nothing changes;
  say so in one theorem (rows valid for F may be added to the rows used for z).
- **N5, the fixing with a root state that is not exactly optimal.** The inequality of N4
  holds for any y (weak duality), but the code uses `z = the LP's reported objective`
  and `d = the reported reduced costs`, which equal `dualBound` only when the reported
  solution is exactly dual feasible and complementary. Give the example where one OTHER
  column k has a reduced cost of the wrong sign by ε (nonbasic at lower with d_k = −ε,
  x_k free to rise to u_k): then `f x ≥ z_reported + d_j·(x_j − l_j)` FAILS by up to
  `ε·(u_k − l_k)`, and the rule with the reported z cuts off a point with value below
  the cutoff. State the safe form: with `z_safe = dualBound(y)` (computed term by term
  from the reported multipliers) the rule is valid for any y. (The search already has a
  "safe bound" of this kind for node bounds: `NodeReach.lean` / `LoopBound.lean`; say
  whether the existing rule at the nodes, which uses `parent.objective`, has the same
  gap: it is older code, not this group's, but the report must say it.)
- **N6, a node.** The node's box `N = G ∧ changes`. (a) A bound the propagator derives on
  N from a row is valid for `F ∧ N` (N3 applied to the node). (b) Merging it into the
  node's changes gives a box N' with `F ∧ N' = F ∧ N` (when G is valid for F), or the
  same below c: so the node's subtree loses no point worth having, and each child (N'
  with one more bound change) is inside N'. (c) "Infeasible" by propagation (two bounds
  of a column cross) means `F ∧ N` is empty (or has no point below c): the node may be
  closed, and its contribution to the tree's lower bound is +∞ in the first case and
  "at least c" in the second: **say which the tree may report**: with G valid only
  below c, a node closed by propagation proves only that the node has no point below
  c, so the search's final bound claim must be `min(c, bounds of the open nodes)`, as
  it is for a node cut off by its LP bound (`cutoff_hand_over_rule` of `NodeBound.lean`:
  cite and connect). (d) The tightened bounds of continuous columns given to this
  node's LP only: the LP over `N'` (all tightened bounds) has a minimum not below the
  LP over N and still a lower bound for `F ∧ N` (`bound_of_sub_box`): one theorem.
  (e) What the children lose by NOT inheriting the continuous bounds: nothing in
  validity (a looser box, N2).
- **N7, the integer rounding of a propagated bound at a node uses the node's bounds, not
  the global ones**: a bound derived on N is not valid for G: give the example (a child
  with `x ≥ 1` derives `y ≤ 0`; writing `y ≤ 0` into the GLOBAL bounds cuts off a point
  of the sibling). So only root propagation (on G itself) and the fixing rule of N4
  write into G; a node's derivations go to the node's changes.
- **N8, where the claims stop (each with a concrete example in the file where one is
  asked).** (a) The work limit `10·nnz`: a propagation that stops early has derived
  fewer bounds, each still valid: one line. (b) Tolerances: the propagator rounds an
  integer bound inward with a tolerance (`BoundTightening.lean`'s ε): with ε > 0 a
  point within ε of the implied bound... cite what `BoundTightening.lean` proved and
  refuted; do not redo it. (c) The 5% claim of row TRE-01.7 (node LPs rise by at most
  5%) is a measurement, not a theorem: say so. (d) A point offered as an incumbent
  that lies outside G: by N2 it has value ≥ c when G is valid below c exactly; with
  the 1e-9 of the rule and inexact z (N5) a better point can be outside: say what the
  code must do (admit a point by the problem as given, never by G).

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead (above all N4's "old z, new
bounds" and N5); then every headline theorem by name with its statement in one or two
lines; what is not proved; the last 12 lines of `compile.txt`; the line count; the clock.
