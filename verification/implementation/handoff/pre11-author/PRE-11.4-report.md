# PRE-11.4: the dual

## Not as the row words it
Row PRE-11.4 says "y_i = c_j / a_ij with the original cost". Built, as the brief asks: the cost
of the step, the working cost when the rule fired. The two differ only where an earlier firing
changed the cost of the column (a chain), and there the original cost is wrong: in the chain test
3/(−4) = −0.75 leaves the second singleton with the reduced cost −1, and 2/(−4) = −0.5 leaves 0.

## Built
- `Presolve.swift`: `writeFreeSingletonDuals(into:)` (private), called by `expandDual` before its
  reverse walk when `objective` is true; the step's arm in the walk does nothing; doc comments.
- The header of the rule file: the dual.

## Decisions
- **Where the dual is written: before the walk.** It depends on the step alone. A singleton row
  or a forcing row recorded after the firing is undone before the firing's step and reads the
  reduced cost of a column of the removed equation from the costs as given; without the
  equation's dual in the vector that reduced cost is off by a_ik·y_i.
- **Which costs the postsolve reads.** `singletonClaim` and `forcingDual` go on reading the costs
  of the problem as given. That is right beside P6: cost as given less a_ik·y_i is the cost in the
  reduced problem (`reduced_costs_agree`).
- **A dual ray** (`objective: false`) gets 0 on the row.
- The quotient is computed again from the step's cost and entry: the same double as the
  reduction's q, finite by the reduction's guard.

## Tests
- `theFreeSingletonDualZeroesItsReducedCost` (the row's): 100 instances, three rule sets: the
  dual of each removed row is the step's quotient; |d_j| ≤ 1e-9 for each singleton taken; kept rows
  keep their duals; the pair is feasible and complementary (`optimalityViolation` ≤ 1e-7, the
  helper the P5 test uses); each planted row has its known dual γ/a to 1e-9.
- `aFreeSingletonGivesItsRowTheDualThatPaysItsCost`: four sign cases by hand (dual, reduced costs
  equal to the reduced problem's costs, both objectives, a ray gets 0); the chain.
- `aSingletonRowReadsTheDualOfARemovedEquation`: a singleton row recorded after the firing whose
  claim is 2 with the equation's dual in place and 3 without; the pair by hand, y = (−2, 1, 2).

## Not checked
- A forcing row recorded after a firing, on a column of the removed equation: reasoned (it reads
  through the same costs and vector), no test.
- `expandBasis(_:duals:)` builds its own copy of the duals: it gets the same call in PRE-11.5.

## Red and green
`red.log`: three tests red against the placeholder. `green.log`: 182 tests pass.
