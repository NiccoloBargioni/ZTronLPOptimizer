##### MPR-01 — Mode `.reduceMILP` and its primal postsolve
*Files:* `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`. · *Design:* §7.7 · *Needs:* PRE-17, PRE-22
*Note:* `Presolve.Mode.reduceMILP` is a new case of a public enum: source-breaking for a client that switches exhaustively, like `Simplex.Factorization.sparseLU` (§3.3).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-01.1 | `Presolve.Mode.reduceMILP`; `Rules.milp` = `.all` plus `.doubletonEquations`; every `switch` over `Mode` compiles, with `.reduceMILP` removing rows and columns like `.full`. | `reduceMILPIsAMode`: on a planted LP without integer columns `.reduceMILP` and `.full` give the same reduced dimensions. | Fable 5.2 · high | no |
| MPR-01.2 | The rule table of §7.7 as `allows(_ rule:column:)`: v0.1 rules, P2, P3, P4, P7, M1 to M4 and doubletons always; P5, P6 and P8 only on continuous columns. | `integerColumnsAreNotSubstituted`: a pure-integer model with planted slack, free-singleton and duplicate columns keeps them; the same plants on continuous columns are removed. | Fable 5.2 · high | no |
| MPR-01.3 | The pass of `.reduceMILP`: the order of §7.4 with M3 after integer rounding, M1 after P1, M4 last. | `theMILPPassReachesAFixedPoint`: 50 planted MILPs reach a fixed point within 20 passes. | Fable 5.2 · high | no |
| MPR-01.4 | An integer column leaves only at an integral value: every fixing path (fixed columns, P3, P4) snaps with `integerSnap` and answers `.infeasible` when the value is not integral within `Tolerances.integrality`. | `integerColumnsLeaveAtIntegers`: on 200 small `randomMILP` instances with plants (40 in debug) every removed integer column has an integral `removedValue`. | Fable 5.2 · high | no |
| MPR-01.5 | Test only: the primal postsolve by enumeration. | `theReducedOptimumExpandsToAnOptimum`: on the 200 instances `expandPrimal` of `IntegerEnumeration.optimum` of the reduced problem is integral, has `maxViolation` ≤ 1e-9 on the original and the original's optimal objective to 1e-9. | Sonnet 5.5 · high | no |
| MPR-01.6 | `Presolve.hasDualPostsolve`: false in `.reduceMILP`, true otherwise; `.infeasible` and `unboundedColumn` are reported as in `.full`. | `reduceMILPHasNoDualPostsolve`, `anInfeasibleMILPIsCaughtByPresolve` and `anUnboundedColumnIsRecordedInReduceMILP` pass; filter `PresolveMILPTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |


### 7.7 A MILP presolve that removes rows and columns

§7.3 keeps the shape of the problem because HANDBOOK decision 7 wants node LPs, bases and the
root analysis in the original column space. On MIPLIB that leaves the search with every
redundant row at every node: the current presolve removes nothing from `a1c1s1`, `trento1`,
`aflow30a` and `air04`, and in the bounds-only mode nothing from any model. Cederberg and Boyd
(2026) measure that a presolver built from cheap rules alone — singleton rows, doubleton
equations, redundant rows, column singletons, variable locks — keeps about 90% of a
commercial presolver's reduction on LPs. Those are the rules of §7.2 plus §7.8.

**A third mode.** `Presolve.Mode.reduceMILP` removes rows and columns of a problem with integer
columns, with a **primal** postsolve only:

| Rule | In `.reduceMILP` |
|---|---|
| v0.1 rules, P2, P3, P4, P7, M1–M4 | as specified (all are MILP-safe) |
| P5, P6, P8 | on continuous columns only, as specified |
| doubleton equations (§7.8) | yes |

Integer columns leave the problem only fixed at an integral value, so `expandPrimal` of an
integral reduced point is integral.

**The search on the reduced problem.** `BranchAndBound(presolve:)` takes
`.boundsOnly` (today's behaviour) or `.reduce`; the default is decided by G4. With `.reduce`:

- node LPs, bases, bound changes, pseudocosts, cuts (§6) and heuristics (§8) live in the
  reduced column space;
- an incumbent is expanded with `expandPrimal` and admitted by `IncumbentRule.admits` on the
  **original** problem (§4.1) before the tree sees it; its objective is the original one;
- `BranchAndBoundAnalysis.root` is the engine's analysis of the reduced relaxation with its
  point expanded; its duals and reduced costs are `nil`, and one warning says the root
  analysis describes the presolved relaxation. `finalBasis` is the reduced basis through
  `expandBasis`;
- a presolve that proves infeasibility answers `.infeasible` as today; an unbounded column
  answers `.infeasibleOrUnbounded`.

HANDBOOK decision 7 is rewritten by X-03 to say which mode is the default and why.


### 7.3 Rules for mixed-integer programs (mode `.boundsOnly`)

In this mode branch and bound keeps every row and column (HANDBOOK, decision 7; §7.7
specifies the mode that does not), and reports no duals,
so its presolve may tighten anything that keeps the shape and needs only a primal postsolve
— which is the identity:

**M1 — Bound tightening by activity.** From row i and column j: for a_ij > 0,
`x_j ≤ (ru − (L_i − a_ij·xl_j)) / a_ij` and `x_j ≥ (rl − (U_i − a_ij·xu_j)) / a_ij`
(mirrored for a_ij < 0), when the activities involved are finite. Integer columns round
inward. A bound is replaced only when it improves by more than 1e-3·max(1, range) or
becomes finite, to keep the passes finite.

*The rounding and rows of one column (revised Dec 20, 2026, on the owner's word; §13.17
item 42).* An integer column's implied bound v becomes `floor(v + s)` above and
`ceil(v − s)` below, with the snap s the largest of three terms: the run's feasibility
tolerance (the pick of HiGHS, which rounds `floor(value + feastol)` in its presolve and in
its search), the relative term of rule 6 (`integerSnap`: 1e-9 of the value, at most the
integrality tolerance), and two units in the last place of v. The first keeps an integer
point that lies within the tolerance of the implied bound, which the search admits; the
third keeps an integer point at the exact bound against the rounding of the difference and
the quotient behind v, at any magnitude (`verification/lean/BoundTightening.lean`,
section 8). The tolerance is read in the column's units: behind a coefficient below 1 in
magnitude a point that misses the row by less than the tolerance in the row's units can be
cut off, as in HiGHS (item 42, open). The pass of M1 leaves a row of one active column to
the singleton-row rule where that rule runs, so that a row against a bound of its column is
judged once, by the pick of Dec 14, 2026 (§7.2, "Bounds that cross"). In a row of several
columns the same pick holds since the review of the group (Dec 20, 2026, finding 1): where
the bound M1 takes from a row lies beyond the column's other bound by no more than the
feasibility tolerance, a continuous column is fixed at the row's value, not at the midpoint
of the crossing; there the row holds with the other columns at their bounds and the
column's own bound is missed by no more than the tolerance (`BoundTightening.lean`,
section 9). Beyond the tolerance, and for an integer column's rounded bounds, a crossing
ends the run as infeasible.

*The switch of the tolerance (Dec 20, 2026, on the owner's word; §13.17 item 42).* The
paragraph above is the reading `.column` of `Presolve.Options.boundTighteningTolerance`,
the default. The reading `.row` takes a bound only where no point the incumbent rule of
§9.5 admits lies outside it: the bounds are those of the propagator of §8.2, run over the
problem from the working bounds, each row with its allowance; an integer column takes
them, a continuous column keeps its bounds (its bound with the allowance lies a hair
beyond the row, which stays in the problem, and an engine that stops there misses the row
by more than the incumbent rule admits), and so does a column whose propagated bounds pass
each other inside the tolerance. `BranchAndBound(boundTighteningTolerance:)` hands the
reading to the root presolve. Which reading the package keeps is decided by measurement.

**M2 — P2, P3 and P4 as bound changes.** A forcing row fixes its columns through their
bounds and stays; a redundant row has its bounds set to ±∞ and stays; a dominated column is
fixed through its bounds.

*As built (PRE-22, 2026-12-20; proofs in `verification/lean/BoundRulesAsBounds.lean`).* The
three judgements are those of mode `.full`, shared with it; only what follows the judgement
differs. Nothing is removed and no step is recorded, so the primal postsolve stays the
identity. Order in a pass: M1, P2, P3, the singleton rows, P4. A forcing row is left alone
where a column's working bounds cross (fixing there turns a problem without a point into
one with a point) and where it would fix an integer column at a fractional value; a
dominated integer column is fixed only at a whole bound. P4 keeps an optimum and not every
feasible point, so after it "every point of the model" is no longer a claim of the root
presolve. Behind M1, P3 fires seldom: M1 tightens the columns of a forcing row and P2 frees
it. Two things this design did not foresee were found by the group's review and repaired on
2026-12-22 (§13.17 item 57 (a), (b)). The judgement of P3 carries a rounding-size slack
that can be a whole integer step: an integer column of a forcing row is fixed only where
that slack is below its step, `|a_ij| > |d| + E`, strictly, and keeps its bounds otherwise
(in mode `.full`, where the row goes with all its columns, such a row is left alone). A
row freed by P2 is gone for every later rule, also when a later rule moves a column out of
the box the row was judged redundant on: every freed side is judged again over the final
bounds of the run, and where one fails the passes run again from the start with that row
kept (a third run frees no row; three runs at most). Giving the side back at the end
would not do: P4 has fixed columns meanwhile. Open: the incumbent rule reads the presolved
problem, and a point outside a bound by the tolerance can miss a freed side (item 57 (c)).

**M3 — Integer rows.** A row whose columns are all integer with coefficients that a power of
ten up to 10⁶ makes integral: divide by their greatest common divisor g and round the
bounds inward, `ru ← g·⌊ru/g⌋`, `rl ← g·⌈rl/g⌉`.

**M4 — Coefficient tightening.** For a row Σ a_j·x_j ≤ b and a
binary column with a_j > 0: if `U_i − a_j < b` the row is redundant whenever x_j = 0, and
with δ = b − (U_i − a_j) both a_j and b may be lowered by δ. This changes coefficients, so
the reduced problem gets a matrix with the same pattern and new values. Once the overlay of
§7.8 exists, the new values are written through it.


### 7.4 Order and limits

One pass: integer rounding and fixed columns; P1; P2 and P3; singleton rows; P4; P5 and P6;
empty rows and columns; P7; P8. In `.reduceMILP`, doubleton equations (§7.8) run after P6.
Passes repeat while something changed, at most
`Options.maxPasses` times. P7 and P8 hash every row or column and run at most twice per
solve. Each pass is O(z + m + n) expected.
