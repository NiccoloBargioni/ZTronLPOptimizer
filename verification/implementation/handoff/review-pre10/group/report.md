# Closing review of group PRE-10 (rule P5, slack column singletons, with the fix cycle and step 6)

Reviewer: a fresh agent, Fable 5.2 at xhigh effort (the row's reviewer for the whole group),
2026-12-12, on a built copy of the checkout as it stood after PRE-10.6. Cost: 316,188
tokens, 58 tool calls, 24.2 minutes. Brief: `brief.md`. The reviewer's tests as it wrote
them: `findings/`; its mutants: `mutants/`; its logs: `logs/reviewer-*`.

## What the session did with it

- **Filed, unchanged in what they hold.** The six tests through the simplex are
  `Tests/ZTronLPSimplexTests/SlackColumnsReviewFindingTests.swift` (a suite that fails on
  purpose); the Core test of G6 is in `PresolveReviewFindingTests.swift`; the two gap tests
  through the simplex are `Tests/ZTronLPSimplexTests/SlackColumnsReviewGapTests.swift`; the
  Core gap test is in `PresolveTests+ReviewGaps.swift`.
- **Run in the checkout** (`logs/checkout-*.log`): the six simplex findings fail with the
  numbers the reviewer gives (G1: `.optimal`, point (−100, 4, 1e10, −1e8), rows violated by
  200); the Core finding fails; the three gap tests pass; `PresolveTests` 162 pass.
- **The three mutants no test noticed, run by the session** in the reviewer's copy with
  the tests as filed (`logs/session-mutants.txt`): none: pass;
  `simplex-solved-unbounded-basis-without-point` →
  `theBasisOfAnUnboundedAnswerThatPresolveSettledNamesItsPoint` fails;
  `simplex-reduced-primal-only-basis-without-point` →
  `theBasisOfAnUnboundedAnswerOfTheEngineNamesItsPoint` fails;
  `widen-second-slack-overwrites` → `theWideningsOfTwoSlacksOfOneRowAddUp` fails. The source
  was restored after each and compared with the checkout's.
- **Recorded** as 6 findings, 1 settled (the gap), 5 open: G1 high, G2, G4, G6 medium, G5
  low. Nothing was repaired: the owner's word for this lane covered the three defects of
  the fix cycle and no other finding.
- **Not verified by the session:** the reviewer's fuzz counts (6,000, 8,000 and 16,000
  generated problems; 777 that go from infeasible to optimal, 759 of them without P5 too;
  62, 29 and 4 hits of G2, G4 and F2), its measurements for the seven red tests of other
  groups (matter A), and its readings marked "read, not run".

## The reviewer's report

Findings of my own: 0 critical, 1 high, 3 medium, 1 low. The group can stand as built, but
one decision is the owner's before the rule stays among the defaults: with it, some
problems that the engine and the presolve without P5 both call infeasible come back optimal
(G1).

I worked about 23 minutes. `pkg/Sources` is as I found it: the five files the group changed
are byte-identical to `after/`.

### Findings

**G1, high: an infeasible problem comes back optimal once P5 is among the defaults.**

- **Model:** row 0 is `10100000304 ≤ −x0 + x1 + x2 − s ≤ 10100000305`, row 1 is
  `x2 = 1e10`, with x0 = −100, x1 = 4 and s in [−100000000, −99999999].
- **Measured:** the row is missed by 200 at best. The simplex without presolve says
  infeasible. The presolve without P5 says infeasible ("column x4 has lower bound
  −100000000.0 above upper bound −100000200.0"). The default presolve says solved, and
  `Simplex.solve` answers optimal, objective 9999999896, with row 0 violated by 200.
- **Mechanism:** without P5 the row ends as a singleton row of s and is judged in the
  column's units, at a tolerance of 10. With P5 the slack leaves first, the row ends empty,
  and `emptyRowViolation` judges it at 1e-7·(1 + 1e10 + 104 + 1e8) = 1010.
- **Root:** the older empty-row tolerance, not the widening's own number. The same model
  with s fixed at −1e8 is solved without P5 too; without the column of 1e10 it is
  infeasible either way; with a miss of 5000 it is infeasible.
- **Reach:** on 6,000 generated problems with terms of 1e8 to 1e10, 777 go from infeasible
  to optimal. In 759 the presolve without P5 does the same; in 18 P5 changes the verdict.
  I traced one of the 18 by hand.
- **Why high and not critical:** the miss is 2e-8 of the row's largest term, inside the
  presolve's documented relative tolerance. If the owner reads that as infeasible, it is
  the consequence class of PRE-10.2 F1, and so are the 759.
- **Test:** `anInfeasibleProblemStaysInfeasibleWithTheSlackRuleAmongTheDefaults`
  (ZTronLPSimplexTests).

**G2, medium: the simplex returns the presolve's ray without the check every other
"unbounded" passes.**

- **Where:** `Simplex.swift`, the `.solved` branch and the `unboundedColumnRay()` site in
  `solveReduced`.
- **Measured:** on the suite's own thin falls (`min −c·x`, `−k·x + y = 0`, for (1e-5, 1e3),
  (1e-3, 1e5), (0.05, 1e6)) the answer is unbounded with the ray (1, k). That ray is exact,
  and `rayCheck` refuses it (it returns 0.0, the objective test alone). Without presolve
  the same solve answers `numericalFailure("an unbounded ray could not be verified")`.
- **Reach:** 62 of 8,000 solves on my family with small and large entries; none on the
  ordinary family.
- **Test:** `anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven`
  (ZTronLPSimplexTests).

**G6, medium: a rounding in the row's direction is multiplied into a slack that has a
bound there.**

- **Where:** `Presolve.slackRay` compares with 0 exactly, and the simplex returns the
  expanded ray unchecked. The proof assumes exact recession of the widened row; an engine's
  ray holds it only within tolerance.
- **Model:** `min −x − y − z`, `0.1x + 0.2y − 0.3z + a·s = 0`, `x = y`, `y = z`,
  x, y, z ≥ 0, s in [0, 1].
- **Measured:** for a = 1e-10 the default presolve returns (0.5, 0.5, 0.5, 2.8e-7) and
  `rayCheck` refuses it by 5.6e-7; for a = 1e-12 by 5.6e-5. Without presolve the ray has
  the slack at 0 and passes.
- **Tests:** `aRoundingOfTheRowsDirectionDoesNotMoveASlackAgainstItsBound`
  (ZTronLPSimplexTests) and
  `aRoundingOfTheRowsDirectionIsNotMultipliedIntoASlackThatHasABoundThere`
  (ZTronLPCoreTests).

**G4, medium: the basis of an optimal answer does not factor where the plain run's does.**

- **Where:** `expandedBasis`, case `.slackColumn`, with `slackValue` stage 3.
- **Model:** two rows, row 0 with slacks of entries −1e-6 and 1e-6, row 1 with entries
  ∓1e6.
- **Measured:** the postsolve makes the slack of entry 1e-6 basic at 2999998, and
  `DenseLUBasis.refactor` throws `singular(positions: [0], rows: [0])`. Without presolve x1
  is basic, the slack stays at −2, and the basis factors.
- **Reach:** 29 of 8,000 solves on the family with small and large entries (in 48 more
  neither basis factors); 0 of 8,000 on the ordinary family.
- **Test:** `theBasisOfAnAnswerFactorsWhereTheBasisOfThePlainRunDoes`
  (ZTronLPSimplexTests).

**G5, low, wording.**

- The warning in `solveReduced` says the model is unbounded "along a column that is in no
  row". With `c = [−1, 0, −1e-5, 5e-9]` and rows `x − s = 0`, `−1000u + v = 0`, the answer
  is unbounded along (1, 1, 0, 0) and x is in row 0.
- The doc of `slackRay` says "the ray check of the caller reads that excess like any
  other"; no caller in `Sources` checks an expanded ray on the problem as given.
- **Test:** `theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRow`
  (ZTronLPSimplexTests).

### The known findings F2 and F3 through `Simplex.solve`

- **F2 is reached.** On the family with small and large entries, 4 of 4,000 problems (both
  methods) name a slack at a bound its value is not on: off by 1.2e-4, 1.6e-4, 0.118 and
  0.5, in ranges of 1, 10, 10 and 1. The count of basic columns stays m, and the rows hold
  to 1e-8 relative. On the ordinary family: 0 of 8,000 solves.
  - Test: `theBasisOfAnAnswerNamesTheValueOfASlackOfASmallEntry` fails with column 2
    `.atUpper` (10) at 9.999843.
- **F3 was not reached:** 0 of 16,000 solves. By reading, it needs a free row to stay in
  the reduced problem with its logical nonbasic, and the default rules remove a free row
  in the next pass. I did not try a run that ends at `maxPasses`.

### The three repairs

- **A holds where I attacked it.** The widening's own number let nothing through; G1 comes
  from `rowShift`.
  - "A fixed slack is a fixed column" held on G1's variant, and it is why G1 exists.
  - Read, not run: `relax` leaves the widening number on a side it opens, and nothing
    judges an infinite side.
- **B holds on data whose sums are exact.** On 16,000 solves no ray was refused with an
  excess above 0 and no Farkas ray was refused. It fails by G2 and G6.
- **C holds on the optimal path:** 0 of 8,000 misnamed statuses on ordinary data. It also
  holds on the solved path and on the engine's unbounded path, but neither was held by a
  test (gaps below).

### Gaps in the tests

| Mutant (`mutants/`) | Noticed by an existing test? | The reviewer's test |
|---|---|---|
| `simplex-solved-unbounded-basis-without-point.diff` | No (whole ZTronLPSimplexTests target) | `theBasisOfAnUnboundedAnswerThatPresolveSettledNamesItsPoint` |
| `simplex-reduced-primal-only-basis-without-point.diff` | No (whole ZTronLPSimplexTests target) | `theBasisOfAnUnboundedAnswerOfTheEngineNamesItsPoint` |
| `widen-second-slack-overwrites.diff` | No (PresolveTests only; engine suites not run on it) | `theWideningsOfTwoSlacksOfOneRowAddUp` (ZTronLPCoreTests) |
| `simplex-reduced-ray-is-the-column-alone.diff` | Yes: `theSimplexReturnsARayOfTheProblemAsGiven` | none needed |
| `p1-verdict-reads-the-other-side.diff` | Yes: `theVerdictOfP1ReadsWhatMovedIntoTheSideItJudges` | none needed |

Each of my three gap tests passes on the code and fails on its mutant; the runs are in
`logs/`. The first two mutant runs still carried a misdesigned third test of mine in the
simplex target, red on code and mutant alike; I removed it afterwards.

### Open matters

**A. The seven red tests.** The rule's behaviour is right in all seven: the model's
cost-free column is a slack, and the presolve settles it correctly.

- `theRuleDoesNotCarryOverFromWhatPresolveLeaves` and
  `aPresolveThatRunsHandsOnAProblemWithoutFactors` pin what the presolve leaves. Measured
  with `Rules.all.subtracting(.slackColumns)`: 1×2 with one singleton row fired, and an
  identity mapping. Passing that rule set to `Presolve.run` is the smallest change.
- The three simplex findings (`findingF5…`, `findingF2…`,
  `findingAColumnThatMayNotEnter…`) still hold their defects. The smallest change is a cost
  of 1 on y, which leaves the optimum where it is. Measured with it:
  - default scaling gives the optimum, presolve on and off;
  - the F5 model with no scaling and presolve on is unbounded along (1, −5e-13), refused by
    5e-5;
  - the F2 model with no scaling is unbounded, presolve on and off;
  - the unenterable model with no scaling answers optimal at objective 1, where the
    optimum is −2e11 or −5e11.
- `findingF1TheInteriorPointWithdrawsATrueClaim`: with a cost of c/(2k) on y the interior
  point withdraws again with the default presolve (measured on three of the four models).
- `onTheReviewsModelTheInteriorPointAnswersUnbounded`: the status still holds. The
  smallest change is to ask for the crossover's ray only where the crossover ran, and
  otherwise check `Presolve.run(lp).unboundedColumnRay()`, which passes `rayCheck` on that
  model.

**B. The interior point's "unbounded" with a point and no ray.** That claim is checked by
nothing but the feasibility of the point. On the thin falls it now answers unbounded with
presolve on and numerical failure with presolve off. A caller that reads
`crossover?.primalRay` gets nil. The ray exists (`unboundedColumnRay()`), but for the thin
falls the §4.1 check would refuse it (G2).

**C. The two forms of `expandBasis` without the point.** In `Sources` only `solveReduced`
calls them, for an outcome without a primal point, where no point is returned and the basis
is a hint. Outside callers of the public API get what PRE-10.5 F1 measured. The interior
point and branch and bound call neither.

**D. The changed ray test.** It holds the same about the simplex, through the engine tests
and the noticed mutant. It holds less about the public pair `unboundedColumn` and
`unboundedDirection`: the demonstration now pins that the column alone is no ray, so a
caller who builds the ray by hand is no longer protected. No caller in `Sources` does.

**E. The author's three deviations.** None is a defect by consequence.

- P1's wide tolerance only withholds a verdict; the row goes on to the engine or the
  stricter checks (read, plus the fuzz).
- An overflowing product in the widening is judged strictly, which is the safer of the two
  treatments (read, not run).
- "The same tolerance as the fixed-column rule" is true up to the rounding of a sum taken
  in another order.

### Confirmations

- `SlackColumns.lean` recompiled here: exit 0, no error, no `sorry`, the 95 axiom lines
  identical to the recorded output.
- PresolveTests: 161 pass.
- In the ZTronLPSimplexTests target, every red test that is not mine is in the step-6 list.
- Ordinary family, 8,000 solves, P5 fired 3,283 times: status, objective, violation, basis
  count, factoring, status naming, complementarity, rays and Farkas certificates all agree
  with the run without presolve.
- `shift(row:side:)` has only the two readers the notes name (grep).
- `usedRulesBeyondV01` is set by P5 and read by no engine (grep).

### Not checked

- `.reduceMILP` and integer columns beyond reading the guards.
- Warm starts through `reduceBasis`, by run. By reading it is a hint, as documented.
- Singleton rows on slack columns beyond the existing test.
- Overflow cases, by run.
- Each row's test against its claim one by one, and the comments sentence by sentence
  beyond those named.
- The whole suite.
- On the family with small and large entries, 22 row-status flags and 2 complementarity
  flags on points with entries of 1e13 to 1e22. I read them as rounding at that size and
  did not pursue them.
