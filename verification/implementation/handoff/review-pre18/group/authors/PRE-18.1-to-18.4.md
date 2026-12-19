# Author of PRE-18.1 to 18.4 (Fable 5.2, high): what it reported

Steps green in 3 min 55 s, 2 min 9 s, 53 s and 1 min 49 s. No existing test edited; no test
newly red in either engine's target.

**18.1.** `CertificatePlant` (`lp`, `columns`, `rows`, `seed`); `certificateBase(_:)` (the
recipe of the planted fixtures plus 5 to 10 planted columns); `plantedInfeasible` (a, b ≥ 0,
cost 0, `a + b ≥ 3`, `a + 2b ≤ 1`); `plantedUnbounded` (u, v, w ≥ 0, cost −1 on u,
`u − v ≤ 5`, `v − w ≤ 5`, `w − u ≤ 5`: the session's candidate, because the presolve decides
the row's own plant); `plantedUnboundedBySlack` (the row's own plant: u, v, `u − v ≤ 5`).
The plant is appended; the seed permutes the letters and the rows. Tests:
`plantedCertificateInstancesSurvivePresolve`, `theUnboundedPlantOfTheRowIsDecidedByThePresolveItself`
(50 of 50: `unboundedColumn` is u). Bases 22, 27 and 29 are left out everywhere: the
presolve records a column of the base itself as improving forever (an open finding,
`noColumnOfAPlantedProblemIsRecordedAsImprovingForever`).

**18.2, 18.3.** `Simplex.certificateSolve(after:reducedStatus:)` (package static): the
warning, or nil for no second solve; reads `pre.usedRulesBeyondV01` and the status
(`.infeasible`, `.unbounded`, `.infeasibleOrUnbounded`). Called in `solveReduced` after the
engine's run and the unscaled second run, before the two older second-solve checks; it calls
`solveReduced(pre: .identity(original), …)` with the same `deadline`. Warm start: the
caller's own, unmapped. Sink: the warning once, `.finished` once by the public `solve`.
`seconds`: both runs. Iterations: the second run's only.

**18.4.** `certifiedOnTheOriginal(reducedEnded:)` inside the interior point's private
`solve`, asked at three places: the iterations' `.infeasibleOrUnbounded` without crossover;
after the crossover of the stalled or not-converging path; after the crossover of the
converged path. It reads the failure `Simplex.uncertifiedInfeasibility` back as
"infeasible".

**The author's doubts, and what it did not test:**
- **The new tests of steps 2, 3 and 4 are red without the rule only on the warning and the
  decision function.** On the plants the solves already gave the right status and a ray
  that passes, identical to the ray without presolve. Where the rule changes an answer:
  the three tests of `ReviewPRE14GroupMergedScaleFindingTests` (green since) and
  `aRoundingOfTheRowsDirectionDoesNotMoveASlackAgainstItsBound` (green since step 3).
- The presolve still hands over an infeasible reduced problem for those models; the defect
  is behind a second solve and a warning, not repaired.
- **The interior point's second solve starts a fresh time limit** (the recursive `solve`
  makes a new deadline; the older red test `theSecondSolveKeepsTheTimeLimitOfTheFirst`).
  "Under the same deadline" holds for the simplex and not for the interior point.
- On presolve's own "infeasible" the interior point returns `.infeasible` with no
  certificate and no second solve; §7.5's sentence "what `Simplex` already does" is not
  true of it. Not part of the rows.
- "Neither can be told" is `.infeasibleOrUnbounded` only, which the simplex engine never
  returns; no numerical failure is taken, the withdrawn "unbounded" included.
- The reading of `uncertifiedInfeasibility` as "infeasible" is exercised by no run.
- Not tested: warm starts through the second solve; the progress sink; `seconds` and the
  remaining deadline; `InteriorPoint(crossover: .none)`; which crossover call site fired;
  the cost (how many solves now run twice); the whole suite.
