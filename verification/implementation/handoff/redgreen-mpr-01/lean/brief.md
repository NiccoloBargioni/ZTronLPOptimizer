# Brief: Lean 4 proofs for group MPR-01 (a MILP presolve that removes rows and columns)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/mpr01/lean/`: the file
`MILPReduction.lean`, `compile.txt` (the compiler's whole output and its exit code),
`REPORT.md`, and `PROGRESS.md` (update it after every statement that compiles, so a stop
loses nothing).

## The toolchain, and the rules

- Compile ONLY with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MILPReduction.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in
  `verification/lean/` of the repository. Copy the preamble you need (sums, `LP`, `act`,
  `obj`, `InBox`, `Feasible`, `IntegralOn`, `MFeasible`, `MOptimal`, `KeepsOpt`, `setv`, …)
  from `verification/lean/BoundRulesAsBounds.lean` (lines 1 to about 500) and keep its names.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (a concrete problem in the file), then state and prove the nearest true statement, and say
  so first in the report.
- No sub-agent, no background job, no git command that changes anything, no download.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.

## What the group builds, and what has to be true

`Presolve.Mode.reduceMILP` (specification v0.2 §7.7, rows MPR-01.1 to 01.6) removes rows and
columns of a problem that has integer columns, with a primal postsolve only. Its rule table:
the rules of v0.1 (fixed columns, singleton rows, empty rows and columns, integer rounding),
P2 (redundant rows), P3 (forcing rows), P4 (dominated columns), P7 (duplicate rows) on any
column; P5 (slack columns), P6 (free column singletons, implied free ones too) and P8
(duplicate columns) **on continuous columns only**, beside integer columns elsewhere in the
problem. "Integer columns leave the problem only fixed at an integral value, so the
expansion of an integral reduced point is integral."

Already proved in the repository, do not prove again, cite in the report:
`SlackColumns.lean` (P5 beside integer columns: `continuous_slack_mfeasible`,
`continuous_slack_optimal_extends`, `integer_slack_counterexample`),
`BoundRulesAsBounds.lean` (P2, P3, P4 as bound changes keep the mixed-integer optimum; the
places where they stop), `DominatedColumns.lean`.

The rule files, to read for what each rule does exactly (their headers say it):
`Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`,
`PresolveRules+DuplicateColumns.swift`, `PresolveRules+DuplicateRows.swift`; their LP proofs
`verification/lean/FreeColumnSingletons.lean`, `ImpliedFreeColumns.lean`,
`DuplicateColumns.lean`, `DuplicateColumnsMerge.lean`, `DuplicateRows.lean` (none of them
speaks of integer columns: that is the gap).

To avoid changing dimensions, model "row i removed" as row i with both sides free, and
"column j removed" as column j with a zero column, zero cost and no bounds (or fixed, where
the rule fixes it), on the same index sets; the expansion of a reduced point z is `setv z j v`
with the rule's value v.

## Statements

**G1. A rule that keeps the relaxation's feasible set keeps the mixed-integer problem.**
If `∀ x, Feasible P x ↔ Feasible Q x` and the costs are equal, then for every integer set I:
`MFeasible P I x ↔ MFeasible Q I x`, `MOptimal P I x ↔ MOptimal Q I x`. (The rules that do
not touch a column's value: P2 as removal, P7, a singleton row turned into a bound, an empty
row.)

**G2. P6 beside integer columns.** Row i is an equality `act_i = b`; column j has
`A i j = a ≠ 0`, `A r j = 0` for r ≠ i, and j ∉ I. Q is P with row i free, column j
zeroed (entry, cost) and free, and the costs `Q.c k = P.c k − P.c j · A i k / a` for k ≠ j;
`K = P.c j · b / a`. With `v(z) = (b − Σ_{k≠j} A i k · z k) / a`:
 (a) free column (`P.xl j = none`, `P.xu j = none`): `MFeasible Q I z` ⇒
     `MFeasible P I (setv z j (v z))` and `obj P (setv z j (v z)) = obj Q z + K`;
 (b) `MFeasible P I x` ⇒ `MFeasible Q I x` and `obj P x = obj Q x + K`;
 (c) hence `MOptimal Q I z` ⇒ `MOptimal P I (setv z j (v z))`, and Q has a mixed-integer
     point iff P has;
 (d) the implied free form: column j has bounds, and the hypothesis is "for every z in Q's
     box that satisfies Q's rows … v(z) lies within column j's bounds" in whatever exact form
     `ImpliedFreeColumns.lean` uses for the LP; (a) and (c) hold under it;
 (e) **false for j ∈ I**: a concrete problem (for instance `2·x_j + y = 1`, y integer in
     [0, 1], x_j an integer free column, min y): the reduced optimum expands to a
     fractional x_j and the true optimum is another.

**G3. P8 beside integer columns.** As `DuplicateColumnsMerge.lean` states the merge of two
proportional columns j and k (column k = λ · column j, costs in the same proportion) into
one: when j ∉ I and k ∉ I, the merged problem's mixed-integer optimum, split as the LP
proof splits it, is a mixed-integer optimum of P (the other columns, integer or not, are not
touched). **False when both are integer** (x_j, x_k integer in [0, 1], λ = 3: the merged
column would have to take the values {0, 1, 3, 4}, not an interval of integers) and **when
one is integer and one continuous** (x_j integer in [0, 1], x_k continuous in [0, 1/4],
λ = 1: the values [0, 1/4] ∪ [1, 5/4]): one concrete counterexample each, where the merged
problem (an interval for the merged column, integer or continuous as you choose, say which)
has an optimum that no split gives.

**G4. An integer column leaves only at an integral value** (row MPR-01.4).
 (a) exact: j ∈ I, `P.xl j = P.xu j = some v`, v not an integer ⇒ no `MFeasible` point;
 (b) the snap: with v within τ of an integer w (`|v − w| ≤ τ`), for every x,
     `|act P (setv x j w) i − act P (setv x j v) i| ≤ |A i j| · τ`, and
     `|obj P (setv x j w) − obj P (setv x j v)| ≤ |P.c j| · τ`;
 (c) so a point feasible for "P with column j fixed at w" misses each row of "P with column
     j fixed at v" by at most `|A i j| · τ` (state it as a bound on the row's activity
     against its sides).

**G5. The chain.** If `Q₁` is obtained from P and `Q₂` from `Q₁`, each with an expansion map
that sends mixed-integer optima to mixed-integer optima (and mixed-integer points to
mixed-integer points), then the composed expansion does. And integrality alone: if a
reduced point is integral on I and every removed column of I is given an integer value by
the expansion, the expanded point is integral on I.

## The report (`REPORT.md`, and the same text as your final message)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 15 lines of
`compile.txt`; the line count; the clock.
