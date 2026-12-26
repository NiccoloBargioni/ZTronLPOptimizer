# Brief: Lean 4 proofs for the postsolve of the presolve rule "doubleton equations" (group MPR-04): duals and basis

You write one Lean 4 file, `DoubletonDuals.lean`, that proves (or refutes, with the
nearest true statement) the claims a Swift group is about to be built on. The code is not
written yet; your theorems decide what it may assume. **State your exact model id in the
first line of your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/mpr04/lean` (write
  `DoubletonDuals.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` freely; write nothing in
  that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DoubletonDuals.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy what you need from the files there and keep their names:
  `DoubletonEquations.lean` (the primal side of this same rule, committed: `Orig`, `Red`,
  `reduce`, `Orig.p`, `Orig.q`, D1 to D9: build on its structures so the two files read as
  one), `FreeColumnSingletons.lean` (a column removed by a substitution, with its dual
  `yRow`, `reduced_costs_agree`, `dual_objective_agrees`, `expanded_basis_injective`,
  `expanded_basis_surjective`: the same shape of claims for another rule),
  `ExtendedBasis.lean` (`Status`, `atStatus`, `signOK`, `Nonsingular`: statuses of a basis
  and the sign of a reduced cost at each), `SlackColumns.lean`, `DuplicateRowsMerge.lean`,
  `DominatedColumns.lean` (dual postsolve of other rules). The files show which tactics
  work without Mathlib.
- Exact arithmetic over `Rat` and `Int`. No `sorry`, no `axiom`, no `native_decide`. End
  the file with one `#print axioms` line per headline theorem; only propext,
  Classical.choice, Quot.sound may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.
  Keep `PROGRESS.md` current (what compiles so far), so a stop loses nothing. The machine
  is heavily loaded: a compile may take much longer than its usual second.

## What the group builds

Design §7.8 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` ("### 7.8
Doubleton equations", its last bullet "Postsolve (duals and basis)") and the rows MPR-04.1
to MPR-04.5 in `/private/tmp/claude-501/s/149215044765/scratchpad/mpr04/rows.md` (with the
group's *Note*). The problem is a linear program in minimization form: columns with bounds
`l_v ≤ x_v ≤ u_v` (either end may be absent), rows `lo_r ≤ Σ_v a_rv x_v ≤ hi_r`, cost
`Σ c_v x_v + c0`. Duals `y_r` per row; reduced cost `d_v = c_v − Σ_r a_rv·y_r`. Sign
convention (the package's, "the minimization form"): a row leaning on its lower end has
`y_r ≥ 0`, on its upper end `y_r ≤ 0`, strictly inside `y_r = 0`, an equality row any
sign; a column nonbasic at its lower bound has `d_v ≥ 0`, at its upper bound `d_v ≤ 0`,
basic (or strictly inside its bounds) `d_v = 0`, a fixed column any sign.

Row i is the equality `a_j·x_j + a_k·x_k = b`, `a_j ≠ 0`, `a_k ≠ 0`, no other column in
it. `q = a_k/a_j`, `p = b/a_j`, `x_j = p − q·x_k`. The reduced problem has neither row i
nor column j; column k has the entries `a'_rk = a_rk − a_rj·q` (r ≠ i) and the cost
`c'_k = c_k − c_j·q`; the bounds of x_k are its own intersected with those that the
bounds of x_j give ("transferred": from `l_j ≤ p − q·x_k ≤ u_j`; for q > 0 the upper
bound of x_j gives the lower end of x_k, see D4 of `DoubletonEquations.lean`). Every other
column and row is as it was (the rows' bounds shifted by `−a_rj·p`, D2). The reduced
optimum hands back: x (reduced), `y_r` for r ≠ i, and a basis (a status per column and per
row's logical: basic, at lower, at upper, fixed).

## The claims (label the theorems Y1 … Y9)

**Y1. One identity carries everything.** For every value of `y_i`:
`d_k − q·d_j = d'_k`, where `d'_k = c'_k − Σ_{r≠i} a'_rk·y_r` is the reduced problem's
reduced cost of x_k and `d_j`, `d_k` are the original problem's with `y_i`. And for every
other column v: `d_v` is the same in both problems (its entry in row i is 0).

**Y2. Row MPR-04.1** (x_j comes back basic): with
`y_i = (c_j − Σ_{r≠i} a_rj·y_r)/a_j`: `d_j = 0` and `d_k = d'_k`.

**Y3. Row MPR-04.2** (transferred bound): with `y_i = (c_k − Σ_{r≠i} a_rk·y_r)/a_k`:
`d_k = 0` and `d_j = −d'_k/q`. The sign: when x_k rests on a transferred LOWER end in
the reduced optimum (`d'_k ≥ 0`) then, for q > 0, x_j is at its UPPER bound and
`d_j ≤ 0`; for q < 0, x_j is at its LOWER bound and `d_j ≥ 0`; the two mirrored cases
for a transferred upper end (`d'_k ≤ 0`). All four: the sign of `d_j` is the one the
convention asks at the bound x_j rests on, and x_j IS at that bound (its value
`p − q·x_k` at the transferred end equals the bound of x_j the end came from).

**Y4. The case split is needed, and it is the right one.**
(a) With Y2's formula while x_k rests on a transferred end that is strictly inside its own
bounds and `d'_k ≠ 0`: `d_k = d'_k ≠ 0` at a column strictly inside its bounds: the
expanded duals are NOT complementary. Give a concrete instance (two columns, one row, or
the smallest that shows it).
(b) With Y3's formula while x_k rests on its OWN bound (tighter than the transferred one)
and `d'_k ≠ 0`: x_j is strictly inside its bounds with `d_j = −d'_k/q ≠ 0`: not
complementary either. Concrete instance.
(c) A tie (the transferred end equals the own bound): both choices give complementary,
dual feasible answers. Prove.
(d) **x_k fixed in the reduced problem by a transferred end on one side and its own bound
on the other** (or by two transferred ends, which forces `l_j = u_j`): "the bound of x_k
that is active" does not say which case applies: BOTH ends are active. Prove that the
right choice is by the sign of `d'_k`: the end x_k "leans on" is the lower one for
`d'_k > 0` and the upper one for `d'_k < 0`, and the case is Y3's when that end is the
transferred one, Y2's otherwise; and give a concrete instance where the other choice
leaves a reduced cost of the wrong sign. (For `d'_k = 0` either.)

**Y5. KKT comes back.** Suppose the reduced point, duals and statuses are primal feasible,
dual feasible and complementary in the reduced problem (the convention above). Then the
expanded point (`x_j = p − q·x_k`), the duals with `y_i` chosen by Y2/Y3 as Y4 says, and
the statuses of row MPR-04.3 (transferred end: x_j nonbasic at that bound, x_k basic;
otherwise x_j basic and x_k as it was; the logical of row i nonbasic, fixed) are primal
feasible (cite or restate D5), dual feasible and complementary in the original problem;
`y_i` needs no sign (an equality row). State it for any number of other rows and columns
(`Fin m`, `Fin n` as in `DoubletonEquations.lean`). The other rows: their activities
against their ends are the same in both problems (D2), so their duals keep their signs:
say it as a theorem. And the value of the dual objective, or (simpler, and enough) that
KKT implies optimality in the original: if a file of the repository has "KKT ⇒ optimal"
in a reusable form use it, else prove the weak-duality step you need or state plainly
that optimality is taken from D5c (the optimum transfers) and Y5 is about the multipliers.

**Y6. The basis has m basic columns and is a basis.** The reduced basis has m − 1 basic
columns (structurals and logicals) for its m − 1 rows. (a) Count: in both cases exactly
one more column is basic in the original (x_j in the first case; x_k, which was nonbasic
in the reduced basis, in the second), and the logical of row i is nonbasic: m. (b) It is a
basis: the original basis matrix has only the solution 0 for the homogeneous system (and
every right-hand side is reached) whenever the reduced one has: in the first case with x_k
basic in the reduced basis (column k of the original differs from the reduced one by
`q` times column j: say why that does not matter), in the first case with x_k nonbasic,
and in the second case. In the style of `expanded_basis_injective` /
`expanded_basis_surjective` of `FreeColumnSingletons.lean` (no determinants needed). (c)
Where it fails: `a_j = 0` or, in the second case, `a_k = 0`.

**Y7. "Without duals: x_j basic" (row MPR-04.3's last sentence).** Suspected FALSE as a
rule that returns a usable basis; settle it. Without duals the STATUSES of the reduced
basis are still there. If x_k is nonbasic at a transferred end (strictly inside its own
bounds) and the rule makes x_j basic and leaves x_k nonbasic, then in the original problem
x_k is "nonbasic" at a value that is none of its bounds: the basic solution of that basis
(x_k at its own bound) puts x_j outside its bounds. Prove with a concrete instance that
the basis is then not primal feasible (the basic solution with x_k at either of its own
bounds violates a bound of x_j), although Y6 still holds (it IS a basis). Then the nearest
true rule: the choice between the two cases needs only the status of x_k and which end is
the transferred one, not the duals, EXCEPT in the fixed case of Y4 (d), where without
duals both choices are primal feasible bases and neither can be called optimal. State and
prove what a caller without duals may rely on (primal feasibility of the basic solution in
both cases; m basic columns; a basis).

**Y8. Zero iterations (row MPR-04.4's claim, the exact part).** With Y5 and Y6: the
expanded basis is primal feasible and dual feasible for the original problem, so a simplex
warm-started from it is optimal at once. State as a theorem what "optimal basis" means in
the file's terms and that the expanded one is one. Degenerate ties (Y4 (c)) do not break
it.

**Y9. Where the claims stop** (each a theorem or a concrete counterexample, labelled):
(a) row i an inequality or a range row: the formulae give a `y_i` whose sign may be the
wrong one for the end the row leans on (instance); (b) a third column in row i with a
nonzero entry: Y1's "every other column is unchanged" fails (instance); (c) the transferred
end rounded inward for an integer x_k (the MILP mode): x_j is then not at its bound, so
Y3's status "x_j nonbasic at that bound" is false: say plainly that Y3 to Y8 are for the
LP (mode `.full`), not for the rounded bounds; (d) errors in the `y_r` handed back: Y1's identity is exact for the `y_r` as given, so
the formulae add no error of their own beyond one division (a sentence in the report is
enough; no floating point in the file); (e) the note of the
group ("when x_k's active bound was supplied by x_j, y_i is taken from column k instead,
so that the reduced cost of the column that becomes basic is zero"): right (Y3), with the
exception Y4 (d).

## What to hand back

- `DoubletonDuals.lean` compiling clean (exit 0, no warning you can avoid), `compile.txt`.
- `REPORT.md`: first what is false as worded and its nearest true statement; then one line
  per claim with its theorem names; then what the Swift author of MPR-04 must do
  differently from the rows because of the proofs (above all Y4 (d) and Y7); then what is
  not proved.
- Final message: at most 30 lines, model id first, the same order as the report.
