# Author of PRE-18.5 (Sonnet 5.5, high): what it reported

One test, `v01RaysAreStillMappedBack`, at the end of the simplex target's
`PresolveCertificateTests`; no source change. Two small models, each a plant with a
singleton row on a plant column (the infeasible plant with `x_a ≥ 0.5`; the unbounded one
with `u ≥ 1`). For `rules: .v01` and for the default options: `.reduced`, only the
singleton-row rule fired, `usedRulesBeyondV01` false, `certificateSolve` nil for the
expected status, for `.infeasibleOrUnbounded` and for `.optimal`. The reduced problem solved
by both methods and its ray mapped back by `expandDual(_:objective:)` or
`expandPrimalRay(_:)`: it passes the check on the model as given. The default engine on
each: the right status, a certificate that passes, no second-solve warning.

Seen red: a first version whose models had an extra column, on which a rule beyond v0.1
fired under the default rules (12 issues): the no-second-solve claims bite.

The author's doubts, and what it did not test:
- The model of `aDualRayIsHandedBackToTheRowThatCreatedTheBound` cannot go through the
  default engine (with the newer rules P1 calls it infeasible first); that test covers one
  exact mapping, this one the engine path.
- The mapping is through the presolve's own functions, not `Simplex.postsolved`.
- Only the singleton-row rule of v0.1 is exercised; no fixed column, empty row, empty
  column or integer rounding. No integer model, no warm start, no sink, no interior point.
