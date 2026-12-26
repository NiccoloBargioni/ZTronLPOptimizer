# Review of step TRE-02.5 (`LinearPropagator.tightenExtra`)

Reviewer: claude-opus-5-6. Everything marked RAN was run in `step5/tree` in debug.
File under review: `Sources/ZTronLPCore/Model/Propagation.swift`, lines 1399 to 1515.
Tests handed back: `Tests/ZTronLPCoreTests/ReviewTRE02Step5Tests.swift` (4 red, 6 green, 1.1 s;
output in `review.log`). It uses only names that exist in kit TRE-02.8 (that kit has the same
`Propagation.swift` as this step, by `diff`); it was not compiled there.

## Findings

### F1, critical by the brief's scale, but rare: the slack ignores the size of the terms (RAN)
`Propagation.swift`, `let slack = tau > 0 ? Rounded.product(tau, unit, up: true) : 0`.
Test: `anExtraRowKeepsAnExactlyFeasiblePointWithLargeValues`.

- The slack is at most 1e-7 whatever the terms are. A row of the matrix gets 3r·Σ|a_j·b_j| more
  (r = 2.2e-12), and the incumbent rule allows r·Σ|a_j·x_j|.
- A pooled row has rounded coefficients. `fromRay` says so ("nothing here widens it for that"), and
  `cleaned` pays 1e-9·(1 + |constant|), which is 1e-9 when the constant is 0.
- Example: 1552x − 9312z ≥ 0 over integers; x = 7,491,060, z = 1,248,510 satisfies it **exactly**. With
  the multiplier 1/3 the point misses the row by 4.8e-7, and the box that holds it is answered `false`.
  `propagate` on the matrix row answers `.consistent`.
- How often (a Python model of the function's directed rounding, `probe/logs/search2.py`; not the Swift code):
  exactly tight rows with right-hand side 0, random coefficients up to 1e4 and values up to 1e7
  to 1e9: 0 to 3 of 400 draws in each class (under 1 %), the worst miss 2.4e-4 at values of 4e8. None
  at values up to 1e6. None with a random right-hand side: there the 1e-9·|constant| pays.
- Smallest repair: add 3r·Σ|a_t·b_t|, summed upward over the terms, to the slack (for U′ without the
  term's own part, or with it, which is weaker and simpler).

### F2, high: the room of the continuous columns is missing (RAN)
Same line. Test: `anExtraRowKeepsThePointsTheSameRowOfTheMatrixKeeps`.

- A row of the matrix also gets τ·Σ|a_j| over its continuous columns, each of which may lie τ outside
  its bound. An extra row does not.
- Example: x + y ≥ 2.0000002 over [0, 1]², continuous. The rule admits (1.00000009, 1.00000009);
  `propagate` keeps the box; the same row given to `tightenExtra` with multiplier 1 answers `false`.
- **Not the author's finding 1.** Σ|y_i|·τ·u_i is 1e-7 here and is granted. A repair of finding 1 by
  that sum alone leaves this one. With 50 continuous columns of coefficient 1 the shortfall is 5e-6.
- The function's documentation does not hide it: it promises only the points within the working bounds.
- Graded high and not critical because the point lost is feasible only within the tolerance.
- Smallest repair: add τ·Σ|a_t| over the terms of continuous columns to the slack. The function knows
  `isInteger`, so the caller has nothing to supply.

### F3, low: a partial sum that overflows downward is read as a proof (RAN)
The guard `!total.isNaN, total < .infinity` and the comment above it ("one below every double is below
the threshold, as its exact value is"). Test: `aPartialSumThatOverflowsDownwardProvesNothing`.

- True of the whole sum, false of a partial one: −2e308 first and then twenty terms of 1e308 have the
  exact sum 1.8e309, and the answer is `false` although the row holds in the box.
- Needs terms near 1e308, so no real model. Low for that reason, although the answer is wrong.
- Smallest repair: `guard total.isFinite else { return true }`.

### F4, low: a very large finite bound costs its own column the tightening (RAN)
The residual `total − own term`. Test: `aVeryLargeBoundCostsItsColumnNoTightening`.

- x + y ≥ 3, y ≤ 2: x without an upper bound gets x ≥ 1; x ≤ 1e18 gets nothing. The matrix row gives
  x ≥ 1 there, as it sums in two doubles. Valid, only weaker.
- 1e20 and more never arrives: the readers take it as no bound.
- Smallest repair: sums from the left and from the right instead of a subtraction, or a double-double total.

## The author's known finding 1: can a search lose its optimum by it? (RAN, one part missing)

Yes as far as this step goes. Probe `probe/ReviewTRE02Step5ProbeTests-cycle.swift` (output
`probe/probe3.log`; not left in the tree): b binary and three rows z_i − z_(i+1) + k·b ≥ k + e in a cycle, k =
0.001 to 0.003, e = 1e-9 to 2.7e-8 (a right-hand side written with a rounded last digit).

- 191 node LPs (both simplex methods) at b = 1 were optimal at a point the rule admits. In **191 of 191**
  the default search (no option on) ends `.optimal` with b = 1, and in **191 of 191** the cleaned row
  of the ray of the sibling b = 0 makes `tightenExtra` answer `false` on the whole box b = 1, where that
  optimum lies. That ray passes `farkasCheck`.
- Example: rays (16, 16, 16), row 0.144·b ≥ 0.144000143; its slack is 1.4e-8, because the unit of the
  summed row is 0.144 while the rows' units are 1.
- **Not shown:** a run with `dualProofs` on that ends wrong. This tree has no caller of `tightenExtra`. In
  these models the root is integral, so the search ends at one node and would never make the row; a
  larger model in which b = 0 is searched first is needed.
- A first family (`probe/ReviewTRE02Step5ProbeTests.swift`, `probe1.log`, `probe2.log`) gave 18 of 54 such
  boxes, but there the default search itself reports `.infeasible`: those are not evidence.

## Found right

- **Validity by enumeration** (`everyPointOfTheRowStaysAndNothingElseIsClaimed`, RAN): 2,000 rows, exact
  integer oracle, integer and continuous columns (quarters), coefficients over 8 decades, bounds up to
  1e9, zeros, fixed columns, a column twice, one and two missing bounds: 0 points lost, 0 wrong `false`.
  Half of the rows (small terms) also have the converse: `false` whenever no point is left, and each
  integer column gets exactly the bound the row implies. One missing bound still bounds that column
  and only it; two give nothing. The coefficients there are exact, so F1 does not show.
- **Rounding of U** (`fiftyLargeTermsAreSummedUpward`, RAN): 200 rows of 50 terms of about 1e8·1e9 with the
  constant at the exact maximum: none refused. `Rounded` really rounds up (two-sum and FMA). A sum to
  nearest falls below in at least 20 of the 200.
- **Integer rounding** (`theTolerancesAreThoseOfTheDocumentation`, RAN): a lower bound of 2.9999999 is 3,
  3.0000005 is 3, 3.00001 is 4; mirrored alike. The slack is τ·min(1, largest |a|), tested on both sides.
- **Undo** (`undoTakesBackExtraRowsInAnyOrder`, RAN): 500 random sequences, marks up to three deep, against
  a copy taken at each mark: bounds, activities and trail height equal to the bit after each of more
  than 1,000 undos, and a propagation from there ends where the copy's ends. No write bypasses the trail.
- **Work, queue, limit** (`workAndQueueAreCountedAlsoAfterTheLimit`, RAN): `work` grows by the terms and the
  entries of the moved columns. `tightenExtra` has no limit of its own: after `.limit` it still works
  and answers `true` for a row with a point. So no node is closed wrongly by a limit; the caller has to
  bound the number of rows (kit TRE-02.8 does, read only).
- **Malformed rows** (`theCornersAreThoseOfTheDocumentation`, RAN): uneven arrays, columns out of range, a
  number that is not finite: `true`, nothing changed, no work counted. `true` is right for each: it claims
  nothing. An empty row or stored zeros: `false` exactly for a constant above the slack. A column twice is
  two terms: weaker, valid.
- **Presolve and probing** (read): the diff of `Propagation.swift` only adds; no older line is removed or
  changed.
- Remark, no finding: "crossed … by it" cannot happen (read). Every bound derived from U ≥ threshold stays
  inside the column's other bound, also for a column given twice. `return crossedColumns == 0` is a guard.

## Mutants

One build with a switch, run against the group's four tests of this step and my confirmations.

| Mutant | Group's tests | Mine |
|---|---|---|
| no τ in the slack | red | red |
| a missing bound still bounds the others | red | red |
| integer bounds rounded outward (lower side) | red | red |
| the trail skipped | red | red |
| U summed to nearest | **green** | red |
| slack not in the row's unit | **green** | red |
| terms not counted in `work` | **green** | red |
| crossed column not looked at first | **green** | red (a second build, `probe/logs/mut8b.log`) |
| two missing bounds not refused | red | red |
| integer bounds rounded too far inward | red | red |
| the last line always `true` | green | green: equivalent, see the remark |

## Restored

The five source files of the step are equal to `scratch/` (`cmp`, after the last mutant build), and
`tree/Sources` has no file that differs from kit TRE-02.5. The build products in `tree/.build` are still
those of the last mutant build; the next build replaces them. The probe is out of the tree. No background job is left.

## Not checked

- A whole search with `dualProofs` on (steps 6 and 7); whether F1 or F2 ends one wrong.
- The rate of F1 on rows of real rays; the rate above is from random rows and a Python model.
- The repairs (none built). Release builds. The whole Core target (the author's log was read, not re-run).
- Tolerances other than the default ones, NaN bounds, negative τ.
