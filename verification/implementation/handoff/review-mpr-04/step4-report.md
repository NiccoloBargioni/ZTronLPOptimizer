# Review of step MPR-04.4 (the doubleton rule in mode `.full` when named; the round trip through the simplex)

Reviewer: claude-opus-5-6. Paths are relative to `step4/tree`. Core = `Sources/ZTronLPCore/Model`.

**Verdict.** The step does what its row says: no source line changes the default, the duals and the basis are
right on everything healthy I tried, and the restart needs no iteration there. The red older test is the
test's own reference; the workspace is not stale. As built, the rule must not join `Rules.all` (step 5): the
primal defects known from MPR-03 become wrong `.optimal` answers of linear programs.

## The three questions

**1. `activitiesStayCurrentThroughThePasses`: the test's reference, not a stale activity. (RAN)**
- 5,375 states: 200 seeds of three families (the older test's own shapes, planted doubletons, sparse equations
  with chains, fill and infinite bounds), `.full` and `.reduceMILP`, `.v01` and `.all` with the member, after every
  pass. 4,938 substitutions. Recomputed from the working entries, by the row view and by the column view: both
  sums to 1e-12 relative, both counts, `rowCount`, `columnCount`. Misses: **0**. The older test's reference
  differs on 858 of the same states. Test `theActivityIsThatOfTheWorkingMatrixAfterEveryPass`.
- Why: `RowActivity(lp:…)` reads the columns as given; after a substitution the kept column has other entries.
  Smallest instance (test `theOlderTestsReferenceReadsTheEntriesAsGiven`): `x0 + x1 = 4`, `3x0 + x1 + x2 >= 1`,
  x0 <= 10, x1 free, x2 >= 0. The second row becomes `-2x1 + x2 >= -11`: one infinite contribution on each side.
  The reference reads +1 for x1 and counts 0 and 2.
- The rest of its 14 issues (lines 641 to 652) compare with the `.v01` workspace, which is no longer the same where
  the rule fires: 3 of its 100 runs. On the other 97 everything it says holds
  (`whereTheRuleTakesNoStepTheOlderTestHolds`).
- Smallest repair of the test: reference from the working matrix (the helper `misses(_:)` of my file), and the
  comparison with `.v01` only where `fired(.doubletonEquations) == 0`. `.probing` cannot take the member's place:
  `activityTestRuns` leaves it out on purpose.

**2. "A column that improves forever" on instance 29: rule P4 (dominated columns) writes it, over a cost rule P6 left. (RAN)**
- P8 makes column 9 a singleton of row 7; P6 takes it and writes c0 = -2.4e-16 (as given -1.81; first and only change);
  the accounted rounding is 2.0e-16, so the zero rule does not catch it. P4 (`+DominatedColumns.swift:191`) sees a cost
  below 0, no up-lock, no upper bound. Without any of `.dominatedColumns`, `.freeColumnSingletons`,
  `.duplicateColumns` there is no record; removing any other rule of the default changes nothing.
- In exact arithmetic on the stored doubles the cost is -1.5e-16, so the stored model does fall along the ray by that much.
- **Known**: specification §13.17 items 28 and 37, on the same base (seed 7029: `ReviewPRE163FindingTests`,
  `PresolveRayCheckMeasurementTests`). Not the P6 finding 59 (j). `zeroCost: .withinRoundingFloor` gives no record.
- Who takes it unchecked: nobody in the package (read). Simplex, InteriorPoint and the search's `.reduce` root ask the
  ray check first; the `.boundsOnly` runs of the search do not read the field. A direct user of `Presolve.run` gets it raw.
- Seeds 0..<100: seed 29 alone, with and without the rule. Tests `theRecordOnInstance29IsP4sOverACostP6Rounded`,
  `onThePlantedInstancesTheRuleAddsNoRecord`.

**3. Large ratios. (RAN)** Three equations `t + q·x_k = b` beside a planted optimum, 20 seeds, both methods:

| size of q | steps | worst miss of the postsolved pair | iterations of the restart |
|---|---|---|---|
| 1e3 | 54 | 9e-13 | 0 on all |
| 1e4 | 52 | 1.2e-11 | 0 on all |
| 1e6 | 52 | 1.2e-9 | 0 on all |
| 1e-3 | 54 | 8e-13 | 0 on all |
| 1e-6 | 53 | 7e-10 | 0 on all |

At 1e8 the coefficient limit refuses nearly all (3 or 4 of 60). So one large ratio on ordinary data is sound for point,
duals and basis. Chains and crossings are not: findings 1 and 2.

## Findings

**1. CRITICAL for step 5 (RAN). A chain of equations gives a wrong optimum with status `.optimal`.** Core
`PresolveRules+Doubleton.swift:533` (the gate now lets it into linear programs). The primal cause is the finding of MPR-03's reviews; new is
what it does to a linear program. Reached only where a caller names the rule in `.full`; no solve of the package does.
Test (Simplex target) `aChainOfEquationsKeepsTheOptimumOfALinearProgram`.
`x_t - r·x_{t+1} = s`, x in [0, 100], `x_L + 2z <= 106.5`, min ±x_0 - z, both methods the same:

| r, s, equations, cost of x_0 | right | with the rule | outside the bounds |
|---|---|---|---|
| 10, -1, 20, +1 | -53.194 | **24.015** | 0 |
| 10, -1, 20, -1 | -153.194 | -130.404 | 0 |
| 2, -1, 54, +1 | -52.75 | -51.75 | 0 |
| 1000, -1, 7, -1 | -153.249 | -44.568 | 8.7 |
| 10, -0.5, 25, +1 | -53.222 | 332.327 | 285.5 |

- First wrong length (error above 1e-7): 1000: 4; 100: 7; 10: 12; 5: 17; 3: 22; 2: 54; 1.5: 49.
- **The duals and the basis are right.** The restart from the postsolved basis gives the right objective after 0
  iterations; the pair point/duals misses by 1.0. So the row's zero-pivot question stays green on a wrong answer
  (`theRestartIsRightAlsoWhereThePointHandedOnIsWrong`); only the comparison of objectives in `ask` sees it.
- Smallest repair: the growth limit MPR-03's reviews ask for, before step 5. A second one that this measurement
  suggests: after a postsolve with doubleton steps, take the point from the postsolved basis (one factorization and one
  solve) instead of from the chain of formulas. For the simplex only; the interior point has no such basis.

**2. CRITICAL for step 5 (RAN; the known crossing of MPR-03, step 5). x_j comes back outside its box, status `.optimal`.** Core
`PresolveRules+Doubleton.swift`, `moveBounds` as called by `substitute(doubleton:work:)`.
Test (Simplex target) `aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBox`: `x0 + 1e6·x1 = 1e6`, x1 >= 1 + 9e-8, x0 in [0, 1]:
x0 = **-0.045**; at q = 1e3, -4.5e-5. The model is feasible only within the tolerance. Rules `.v01` with the member; with `.all` other rules took this model
first. M1, which often ends such runs in `.reduceMILP`, does not run in `.full`. Repair as that review says: refuse where
`|q|·gap` is above the tolerance.

**3. MEDIUM (read; the test reads the files). Sentences this step makes false.** Test `noSentenceSaysThatTheRuleStaysOutOfModeFull`.
- `PresolveWorkspace.swift:1573`: "Only in mode `.reduceMILP` and when `rules` names the rule".
- `PresolveRules+FreeColumnSingletons.swift:232`: "In mode `.full` … no rule of `runPasses` derives a column bound from a row
  with two or more active columns". This one carries P6's argument against circular bounds. A doubleton equation does it now. I see
  no hole (the equation leaves, and the promise check runs at the end), but the argument has to be made again.
- `Tests/ZTronLPCoreTests/PresolveActivityTests.swift:391`: "in the modes `.full` and `.boundsOnly` … the member has no rule".
- No test: `PresolveRules+Doubleton.swift:508` still says "in the pass of mode `.reduceMILP`".
Repair: the sentences.

**4. LOW (RAN). Two re-read expectations cannot fail.** `PresolveMILPTests+Doubleton.swift:1890` and `:1891`:
`Rules.milp` without the member is `Rules.all`, the default, so a run is compared with itself. Harmless: the hash of the same test
pins `.full` with `.all` and did not move. Test `theTwinOfModeFullComparesTwoDifferentRuns`. Repair: delete the two, or compare with a pinned value.

**5. LOW (read). The allowance of refused records (open choice 9) does not say whose.** `DoubletonRoundTripTests.swift:292`:
any 10 of 100 (3 of 30 in debug). Known need: seed 29, which is refused without the rule too. No mutant I tried used the room. Test
`theRoundTripNamesTheRecordsItExcuses`. Repair: the set of refused seeds is the one refused under the default rules.

**6. LOW (RAN). Right-hand sides near 1e9 cost iterations in the restart.** Test (Simplex target)
`aLargeRightHandSideCostsNoIterationInTheRestart`. |q| 1 to 3, 200 seeds: primal not zero on 9 (at most 15), dual 5 (at most 4);
default rules: primal 0, dual 2. At 1e8: none in 200. At 1e10: 35 and 39, default 13 and 16. Status and objective stay right at 1e9. One unit in the last place of 1e9
is above the feasibility tolerance, so I do not call this data healthy. Repair: none needed; the second repair of finding 1 would not
change it.

## Checked and found sound

- **The gate** (RAN): 300 models with doubletons under the default: no step, no overlay, no edited row, no recorded row
  (`withoutTheMemberNothingOfTheRuleIsReached`). Read: the only changed code line is the guard at `:533`; nothing in Sources names
  the member in `.full`.
- **Other models** (RAN, `otherModelsRoundTripWithoutAnIteration`): 30 planted with all column kinds and 200 sparse whole-number
  models, both methods, `.all` and `.v01` with the member, 442 and 506 steps: same status, objective to 1e-9, pair to 1e-7, m basic columns,
  0 iterations. An earlier probe with 60 and 400: the same, worst pair 3.2e-14.
- **The step's own round trip** (RAN, debug): 30 instances, 121 steps, 0 iterations with both methods.
- **The six twins** (read): the two expectations of finding 4 say nothing any more; `theDoubletonRuleRunsInThePassAfterP6` asks less for `.full`
  (0 firings where it asked for equal bits), which the hash covers; the rest keep their statement.

## Mutants (RAN; sources restored after each, `cmp` clean)

| mutant | the group's tests | mine |
|---|---|---|
| A: cost of the kept column written without the zero threshold (`+Doubleton.swift`, `freeSingletonCost`) | **pass** | killed by `aCostThatIsExactlyZeroAfterTheSubstitutionIsZero` |
| C: the gate forgets `removing` (rule runs in `.boundsOnly`) | killed | killed |
| D: `setEntry` does not tell the activity about fill | killed (Simplex; the Core run crashed on an index, so its list is not complete) | killed (Simplex) |
| G: kept cost two units too low | killed (12 tests) | not killed |

A matters: the cost that is exactly 0 becomes -2.2e-16, and P4 records a ray on a model with an optimum. The planted
instances of `doubletonRoundTrips` do not contain the case (0 more refusals on 100). "The group's tests" are
`DoubletonRoundTripTests`, `PresolveActivityTests` and the doubleton tests of `PresolveMILPTests` and `PresolveTests`.

## State

- Files: `Tests/ZTronLPCoreTests/ReviewMPR04Step4Tests.swift`, `Tests/ZTronLPSimplexTests/ReviewMPR04Step4SolveTests.swift`; output `review.log`.
  6 finding tests red, 10 confirmation tests green. Test time in debug: 7 to 9 s; 39 s in the last run, on a loaded machine.
- `Presolve.swift` and `PresolveRules+Doubleton.swift` equal to `step4/scratch`, `PresolveWorkspace.swift` to its copy from before the mutants (`cmp`). The Sources
  differ from step 3's tree in the first two only.
- The finding and solve tests use a harness of mine that repeats `Simplex.solve` and `Simplex.postsolved` with a chosen rule set,
  because `Simplex` takes none. On the chains it agrees with the author's harness.

## Not checked

- Release build (so 30 instances of the round trip here, not 100, through the simplex); corpus; time of the pass on large models.
- The interior point with the rule; the search with `.reduce` (this step does not change it).
- How often chains or crossings of this kind occur in real models.
- Whether the crossing of finding 2 can be reached with `Rules.all` and the member: one model tried, other rules took it first.
- The 88 Core and 45 Simplex names already red; the repairs above (none built).
