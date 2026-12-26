# Review of step MPR-02.4 (objectives are the original's)

Reviewer: Opus 5.5 · high, this step alone. Tree: `step4/tree` (the package after step 7).
Test file: `step4/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step4Tests.swift`, 5
findings red (8 issues) and 2 confirmations green, 0.010 s in debug (`step4/review.log`).
Sources were put back byte for byte after the mutant runs (`cmp` against
`step4/scratch/*.orig`).

## Findings

### 1. High: on a model with a free singleton of large cost, `.reduce` answers a worse "optimal" objective and a bound above the optimum

- Where: what the step reports, `BranchAndBound.swift` 703–718 (objective at the expanded
  point, bound `min(tree bound, objective)`), over a tree that compares in the reduced
  problem's numbers (`TreeSearch.swift` 434–441, open choice 5). The numbers come from rule
  P6's arithmetic (`PresolveRules+FreeColumnSingletons.swift` 74: `fl(c_k − q·a_ik)`,
  `fl(c0 + q·b)`).
- Model `ReviewMPR02Step4Models.tieInTheReducedCosts`: z free continuous of cost 1e14 in
  `z + x1 + x2 = 1`; `x1 + x2 ≤ 1`, binaries of cost 0.30 and 0.29, minimized. Optimum 0.29 at
  x2 = 1 (`.boundsOnly` finds it). P6 gives the reduced problem the constant 1e14 and the
  costs `fl(0.30 − 1e14)` and `fl(0.29 − 1e14)`, the same double (the unit in the last place
  of 1e14 is 1/64). The search with `.reduce` answers `.optimal`, x1 = 1, objective 0.30,
  `bound` 0.296875, `gap` 0: the objective is worse than the optimum by 0.01, and the bound of
  the minimization lies 0.006875 above the optimum. Ran it.
- Conditions: a cost/entry ratio large against the objective's scale (here 1e14 against
  0.3; at 1e10 the reduced numbers are off by 7.6e-7, at 1e8 by about 1.5e-8). The cause is
  shared with the presolve (P6) and step 2 (the tree's numbers are the reduced problem's);
  step 4 is where the answer's objective and bound are said to be the model's.
- Smallest repair: in P6, decline the substitution where the update cancels, i.e. where
  `|q·a_ik|` (or `|q·b|` for the constant) is so large that its unit in the last place
  exceeds a tolerance on the result (say `1e-9·max(1, |result|)`); that bounds the reduced
  problem's deviation from the model. In the search alone, no sound one-line repair: the
  reduced problem's bound is not a bound of the model.
- Test: `ReviewMPR02Step4FindingTests.theReducedSearchFindsTheOptimumOfAModelWithAFreeSingletonOfLargeCost`
  (0.30 vs 0.29; bound 0.296875 > 0.29).

### 2. Medium: `.boundImproved` events pass the model's optimum

- Where: `SearchTree.boundEvent` / `progressEvents` (unchanged), and the step's choice
  "nothing is built for `.boundImproved`"; the step lowers the answer's `bound`
  (`BranchAndBound.swift` 718) but not the events.
- Model `freeSingletonOfLargeCost()` (z of cost 1e10, P6): optimum 2.4000000000000004;
  the bound event of `.reduce` is 2.4000007629394533, 7.6e-7 above it (minimized); maximized,
  −2.4000007629394533, 7.6e-7 below. `.boundsOnly` sends the optimum. The answer's `bound` is
  right (lowered). A listener that takes the event as a proof is told a bound the model does
  not have. Ran it.
- Smallest repair: the root cause of finding 1; at the step's level, clamp the bound of an
  event to the last reported incumbent in the minimization form (it does not help an event
  sent before the first incumbent).
- Test: `noBoundEventPassesTheModelsOptimum` (both senses, 7.6e-7 each).

### 3. Medium: doc comments say the reduced number and the model's differ by rounding of a reordered sum

- Where: `TreeSearch.swift` 436–440 ("the two differ by rounding only (the reduced problem's
  constant is the same sum in another order)"); `BranchAndBound.swift` 705–708 ("differs from
  it by rounding"), 44–47 (`MILPPresolve.reduce`: "`bound` and the `.boundImproved` events are
  bounds of the reduced problem, whose constant holds the cost of the removed columns",
  read as bounds of the model).
- P6 changes the costs and the constant, not the order of a sum: on `tieInTheReducedCosts`
  the reduced sum is 0.296875 at both points where the model's objectives are 0.30 and 0.29
  (0.003125 and 0.006875 apart). Read and ran.
- Repair: say that with P6 (and P8) the reduced problem's numbers are the model's up to the
  rounding of the substituted costs, which can be far larger than the objective's own
  rounding; drop "the same sum in another order".
- Test: `theReducedSumIsTheModelsObjectiveToARounding`.

### 4. Low: the event sequence ends above the answer's bound on the row's own model

- `fixedColumnOfCostFive` (seed 7): the last `.boundImproved` is 4.4, the answer's `bound`
  and `objectiveValue` 4.3999999999999995 (one unit in the last place). Before the step
  event, bound and objective were all 4.4; `.boundsOnly` ends at 4.3999999999999995 in both.
  The step made the answer's bound lower than the last bound it announced. Ran it.
- Repair: as in finding 2 (clamp the event to the reported incumbent), or say in the doc of
  `.reduce` that the final bound may lie below the last event by a rounding.
- Test: `theLastBoundEventIsNotAboveTheAnswersBound`.

### 5. Low: the reported `gap` is not the gap of the reported objective and bound

- Where: `BranchAndBound.swift` 754–758 (the gap from the tree's numbers, as the comment at
  716 says) against the public doc at line 140 ("The relative gap between incumbent and
  bound").
- `freeSingletonOfLargeCost(cost: 0.3)` with `Gap(relative: 0, absolute: 0)`: `.optimal`,
  `gap` 0.0, objective 2.5, bound 2.499999237060547 (3.05e-7 relative apart). `.boundsOnly`:
  2.5, 2.5, 0. Ran it.
- Repair: with a reduction, compute the reported gap from the reported objective and bound;
  or say in the doc that it is the search's own.
- Test: `theReportedGapIsTheGapOfTheReportedObjectiveAndBound`.

## Checked and found sound

- The default (`.boundsOnly`) path: with `reduction == nil` every changed line gives the
  same bits as before (`flip * objective` in `offer`; `lp.reportedObjective` for objective
  and bound; `point` only moved). Read; `theDefaultSearchIsWhatItWasBeforeTheGroup` pins it.
- Signs under maximization: `objective(at:)` is in the model's sense, `internalObjective`
  and the tree's bound in the minimization form, `lp.reportedObjective` flips back; the
  lowered bound is `max` in the model's sense. Confirmed by
  `aMaximizationReportsTheModelsObjectiveAndABoundAboveIt` (the group's step-4 tests
  minimize only).
- Index spaces on a model whose presolve removes a middle column (column 1 of 4): the point
  is `.boundsOnly`'s bit for bit with the fixed column back in place; objective, bound,
  history, record violation are the model's: `aColumnRemovedInTheMiddleComesBackInItsPlace`.
- Every `offer` caller (`expand` "lp", rounding, diving) passes `lp.internalObjective`, which
  includes `c0`; no heuristic offers a number without the constant (FJ and FPR are not wired
  into the search). `objectiveStep(of: lp)` ignores `c0`, which is right: it is used only as
  a difference from the incumbent.
- Lowering the bound to the objective at a point never claims more (it is a lower bound below
  a lower bound) as long as the tree's bound is a bound of the model; finding 1 is where it
  is not.
- The pure-LP / `.solved` path: objective and bound are the model's at the expanded point
  (pinned by `solvedWithDecimalCosts`). The same finding-1 cause gives a bound above the LP
  optimum there too (a pure-LP variant of the tie model); not tested separately.

## Mutants (one-line, run)

- A: `TreeSearch.offer` `reported = reduction.original.internalObjective(at: expanded)`:
  survives all 18 `ReducedSearchTests`; killed by
  `aMaximizationReportsTheModelsObjectiveAndABoundAboveIt` (events positive, last ≠ objective).
- B: `reportedBound = Swift.min(boundValue, problem.objective(at: point))`: survives the 18;
  killed by the same test (bound 8.8 off the objective of the maximization).
- C: `reportedBound = boundValue` (no lowering): killed by the group's
  `aReportedObjectiveIsTheModelsAtTheExpandedPoint` (`bound <= objective`).
  (A and B were run together; their failing expectations are disjoint.)

## Row as worded

The row's test (`eventsCarryTheOriginalObjective`, 1e-9 on a model with a fixed column of
cost 5 at 2) meets the "done when" and was green before the code (the author says so). The
row is met on such models; finding 1 shows where "include the constant" is not enough
because the reduced costs themselves moved.

## Not checked

- `.reduce` with cuts on, with several workers, with `InteriorPoint` as node engine.
- Whether P8 (merged columns) can give a similar deviation; only P6 was built.
- The release build; the corpus; other test targets. No Lean.
- Root-analysis numbers (step 5's) beyond reading that they are the reduced relaxation's.
