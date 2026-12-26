# Brief: Lean 4 proofs for the presolve rule "doubleton equations" (group MPR-03)

You write one Lean 4 file, `DoubletonEquations.lean`, that proves (or refutes, with the
nearest true statement) the claims a Swift group is about to be built on. The code is not
written yet; your theorems decide what it may assume. **State your exact model id in the
first line of your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/lean` (write
  `DoubletonEquations.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` freely; write nothing in
  that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DoubletonEquations.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy what you need from the files there and keep their names
  (`MILPReduction.lean`, `IntegerRows.lean`, `BoundRulesAsBounds.lean`,
  `CoefficientTightening.lean` and `FreeColumnSingletons.lean` are the presolve lane's
  files: rows as sums over `List.range` with `Rat`, boxes, integer columns, a column
  removed by a substitution, inward rounding of a bound of an integer column;
  `IntegerRows.lean` has "integral within a tolerance loses a point at large values";
  the files show which tactics work without Mathlib).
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
  is loaded: a compile may take longer than its usual second.

## What the group builds

Design §7.8 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` ("### 7.8
Doubleton equations") and the rows in
`/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/rows.md` (MPR-03, and MPR-04 for
what follows: MPR-04's dual and basis postsolve is NOT this file's; this file is the
primal side). Row i is an equality `a_j·x_j + a_k·x_k = b` with two active columns,
`a_j ≠ 0`, `a_k ≠ 0`. Column j is removed by `x_j = (b − a_k·x_k)/a_j`. Write
`q = a_k/a_j` and `p = b/a_j`, so `x_j = p − q·x_k`. The other rows r with an entry in
j get `a_rk ← a_rk − a_rj·q` and both row bounds shifted by `−a_rj·p`; the cost
`c_k ← c_k − c_j·q` and the constant `c0 ← c0 + c_j·p`; row i and column j leave the
problem; the bounds `l_j ≤ x_j ≤ u_j` become bounds on x_k, intersected with its own
(rounded inward when x_k is integer). A point of the reduced problem is expanded by
`x_j = p − q·x_k`.

## Statements

- **D1, the substitution is the row.** For `a_j ≠ 0`: `a_j·x_j + a_k·x_k = b` exactly
  when `x_j = (b − a_k·x_k)/a_j`.
- **D2, another row.** For any `rest`: `a_rj·x_j + a_rk·x_k + rest` with
  `x_j = p − q·x_k` equals `(a_rk − a_rj·q)·x_k + rest + a_rj·p`. Hence
  `lo ≤ a_rj·x_j + a_rk·x_k + rest ≤ hi` exactly when
  `lo − a_rj·p ≤ (a_rk − a_rj·q)·x_k + rest ≤ hi − a_rj·p` (each side alone too, so a row
  with one infinite side is covered: state the two sides as two theorems). Cover the row
  where x_k had no entry before (`a_rk = 0`: fill, the new coefficient is `−a_rj·q`) and
  the row where the new coefficient is 0 (`a_rk = a_rj·q`: the entry leaves the row, and
  the row no longer depends on x_k: prove that the row then reads `lo − a_rj·p ≤ rest ≤
  hi − a_rj·p`).
- **D3, the objective.** `c_j·x_j + c_k·x_k + restCost = (c_k − c_j·q)·x_k + restCost +
  c_j·p` under the substitution.
- **D4, the bounds of the removed column become bounds of its partner.** For `q > 0`:
  `l_j ≤ p − q·x_k ≤ u_j` exactly when `(p − u_j)/q ≤ x_k ≤ (p − l_j)/q`; for `q < 0`:
  exactly when `(p − l_j)/q ≤ x_k ≤ (p − u_j)/q`. (Each end alone, so an infinite bound
  of x_j gives no bound on that end: state per end, and say which bound of x_j supplies
  which end of x_k for each sign of q.) **The design sentence says "ends swapped when
  `a_k/a_j > 0`": check it against your theorem and say in the report whether the
  sentence is right as worded** (for q > 0 the UPPER bound of x_j gives the LOWER bound
  of x_k). The rows' example: `x + 2y = 4`, x in [0, 2], y in [0, 5], x removed: y in
  [1, 2], both ends supplied by x (prove the numbers); and an example with opposite
  signs (`x − 2y = −2`, x in [0, 2]: y in [1, 2], the ends supplied the other way round:
  check and correct my numbers if they are wrong).
- **D5, the two problems have the same points, values and optimum.** Model (as
  `MILPReduction.lean` does for a removed column): the original problem over (x_j, x_k,
  the others) with row i, m other rows, a box and a cost; the reduced problem over (x_k,
  the others) with the rewritten rows, the intersected bounds of x_k and the rewritten
  cost. (a) A feasible point of the original, with x_j dropped, is feasible for the
  reduced problem and has the same objective value (constant included). (b) A feasible
  point of the reduced problem, expanded by `x_j = p − q·x_k`, is feasible for the
  original (row i exactly, every other row with the same activity, x_j inside its
  bounds) and has the same value. (c) Hence one is infeasible exactly when the other is,
  and an optimal point of one maps to an optimal point of the other. A fixed number of
  other rows (two: one with an entry in j, one without) and one other column is enough
  if the general `List` statement costs too much; say which you proved.
- **D6, integrality.** (a) *Continuous x_j, any x_k:* nothing to prove beyond D5 (x_j has
  no integrality to keep): say so. (b) *Both integer, q and p integers:* x_k integer
  gives `x_j = p − q·x_k` integer, so D5 holds over the integer points too. (c) *Both
  integer, q integer and p not:* row i has NO integer point (prove), so the rule's `nil`
  there leaves an infeasible row to others; say so in the report. (d) *Both integer, q
  not an integer:* give the example where x_k integer in its bounds makes x_j
  non-integer (`2·x_j + x_k = 3`: x_k = 0 gives x_j = 3/2), so removing x_j there would
  gain points; and show that swapping roles can be right (`x_j + 2·x_k = 3` removes
  x_j): this is "x_j is the one whose substitution keeps integrality". (e) *Integer x_j,
  continuous x_k* (the row removes the continuous one: here that is x_k, not x_j): give
  the example showing that removing the integer column instead gains points.
- **D7, inward rounding of the transferred bounds for an integer x_k.** For an integer
  x_k and rational bounds lo ≤ x_k ≤ hi: the integers in [lo, hi] are the integers in
  [⌈lo⌉, ⌊hi⌋]; crossed rounded bounds mean no integer point. (Copy the statement and
  proof from `IntegerRows.lean` / `BoundRulesAsBounds.lean` if it is there under another
  name; cite the name.)
- **D8, the tolerance on integrality (the row says "integral to 1e-9").** If q is within t
  of an integer q̂ but is not q̂, then for an integer x_k with `|x_k| ≥ 1/(2·|q − q̂|)`
  ... state and prove the exact form: `x_j = p − q·x_k` is not an integer for some
  integer x_k in a wide enough box (give the concrete example with t = 1e-9:
  q = 1 + 1/10^10, p = 0, x_k = 10^10/2 gives x_j off an integer by 1/2), while for
  `|x_k|·|q − q̂| < 1/2`... say exactly what the code could assume: with the box of x_k
  bounded by M and `|q − q̂|·M + |p − p̂| < 1/2`, rounding x_j to the nearest integer
  gives the unique integer within that distance, **but it then misses row i by up to
  `|a_j|·(|q − q̂|·M + |p − p̂|)`**: prove that bound. This is "where the claim stops";
  the code will have to say what it does with a ratio that is integral only within the
  tolerance.
- **D9, where the claims stop (each with a concrete example in the file).** (a) `a_j = 0`:
  no substitution (the row is a singleton in x_k). (b) A row r that is row i itself must
  not be rewritten (it becomes `0 = 0` shifted: show `a_ik − a_ij·q = 0` and
  `b − a_ij·p = 0`, i.e. the rewritten row i is `0 = 0`: it is removed, not kept). (c)
  Three active columns: the substitution leaves a second column in every rewritten row;
  not this rule. (d) The limit "no new coefficient differs from the old ones of its row
  by more than 1e8 in ratio" is a judgement about doubles, not a theorem: say so, prove
  nothing. (e) A bound of x_k computed with q rounded in doubles: if the transferred
  lower bound is too HIGH by ε, the points of x_k in the gap are lost; say which way a
  writer must err (outward) and by D4 what that costs (x_j may leave its bounds by
  `|q|·ε`). (f) An inequality row with two columns is not a doubleton EQUATION: give the
  point gained if it is treated as one.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead (above all D4's sentence
about the swapped ends, my example with opposite signs, and D8); then every headline
theorem by name with its statement in one or two lines; what is not proved; the last 12
lines of `compile.txt`; the line count; the clock.
