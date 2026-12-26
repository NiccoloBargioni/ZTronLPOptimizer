# Repair of the step reviews' high findings, group DEF-01 (certified postsolve)

Model: claude-opus-5-6. Started 2026-12-23 14:15 UTC. Tree PKG, base S/base.

## Baseline
`swift test --skip-build --filter ReviewDEF01`: 30 finding tests red (`logs/red-before-names.txt`), confirmations green.

## A. False alarms of `complementarity` (REP-A)
Probes (scratch/, no kit): `logs/probe-before.log`, `logs/probe2.log`, `logs/probe3.log`; exact check `logs/exact-quotients.txt`.
- 7 of the reviewer's 160 surplus models, 22 of his 270 slack models re-solved (all healthy). Rows with entries of either
  sign and sizes of 1e9: 14 of 30 (m 10), 15 of 16 (m 30), 8 of 8 (m 60), 3 of 3 (m 120): with real data nearly every solve.
- Distance of a resting slack from its bound, in u*T/|a| (T the terms of its row): at most 2.8 on every family, both
  methods, m up to 120 and netlib in standard form; it does not grow with m. Allowance (n + 4)*u*T/|a|: largest share 0.20.
  Exact rational check on the reviewer's 8 slacks: largest 1.698 u*T, share 0.154, none beyond.
- NOT covered (no alarm seen): a row whose own terms are all about 0 while other rows are large (netlib share2b, stocfor1,
  degen2 in standard form): the engine's miss there is no multiple of the row's own u*T; it was 2e-9 of the tolerance.
- Same false alarm in the default, not in the reviewer's list: merged duplicate rows with a small ratio (P7: 1e-6 gives
  1e-5), a loose singleton row that has a slack of its own, a slack whose bound is a row (13 of 200), two slacks of a row (6 of 200).
- Choice by "which changes fewer answers": the measure changes 0. Snapping the slack: 7 of 160, 9 of 59 planted (dual),
  7 (primal), kb2 and blend. Claiming only beyond the column's allowance: scagr7 (4 duals).
- Lean: `lean/PostsolveQuotients.lean` (Q1 to Q3, D1 to D5; compiled clean before the code).
- The repair: the presolve hands the measure what its postsolve divided by a small entry (`Presolve.postsolveQuotients`,
  new file `Presolve+PostsolveQuotients.swift`): for a slack the rounding of its row over its entry, for a loose singleton
  row the column its dual came from. The measure takes back exactly that much and nothing else. Answers reported before
  and after: rows of 1e9 (10 rows) 17 of 30 to 0, (30 rows) 10 of 10 to 0; rows of 1e5 with the entry 1e-4 18 of 30 to 0;
  the bound is a row 16 of 30 to 0; two slacks 10 of 30 to 0; loose rows 5 of 476 to 0. Without quotients the measure is
  what it was, bit for bit (`withoutQuotientsNothingOfTheMeasureChanged`).
- Second cycle: the first form turned a confirmation of step 5 red (`aTurnedDualWithinTheToleranceIsReturned`,
  `logs/I-red.log`): a dual with its sign turned is a quotient too, and one from a reduced cost of 6e-8 was taken back,
  though the column is left with 1.2e-7. Now a dual is taken back only where it leaves its column no larger a reduced
  cost than the column has without it (`a_claim_takes_the_cost_off_its_column`, D6 in the Lean file): a healthy claim leaves
  0, a turned one twice its cost. New defect test `aTurnedDualFromWithinTheToleranceIsCaught(_:)` (4e-8 over the entry 1e-3).
- P7 (merged duplicate rows, ratio 1e-6), medium, not repaired: `aDuplicateRowsDualFromWithinToleranceIsNoViolation(_:)`.

## Finding I (critical), `REP-unbounded`: an unbounded program answered `.optimal`

**The path today** (release, probe `authors/scratch/SC35Probe.swift`, logs `probe35-dual.log`, `probe35-small.log`).
Default `Simplex(.dual)` on `supportcase35` (6,334 x 12,941), 41.2 s, 5,721 iterations, 6 warnings:
1. presolve (8,810 steps, to 3,415 x 7,034) records column 4258 as improving forever; its ray is refused by
   `rayCheck` (`presolveRecordIsRefused`), and the problem is solved again without presolve;
2. the scaled run of that solve ends `.optimal` -76,799.99999999997; unscaled, one reduced cost has the wrong
   sign by 2.384185823434674e-07 (a slack column of cost 0 with no upper bound; allowed 1e-7), so §4.2's run
   without scaling starts from its basis;
3. that run claims "unbounded" at once, its ray is refused, it runs once more with pivot tolerance 1e-6, claims it
   again, is refused again: `numericalFailure("an unbounded ray could not be verified")`;
4. `Simplex.resolved` (Simplex.swift, row "limit or numerical failure, first answer near"): the first answer misses
   by 2.4 tolerances, less than `nearMissFactor` = 10, and is returned `.optimal`.
So both claims of the package were right and both were refused.

**The ray** (rational arithmetic, `authors/scratch/sc35/exact_ray.py`): x1157, x4737, x4757, x4777, x11011, each by 1;
no row and no column stops it by any amount; cost -7.152557e-07, terms 39. `rayCheck` wants a fall of
1e-7 x 39 = 3.9e-06: refused by a factor 5.45 with an error of the ray of exactly 0.

**Its own ray, as the engine has it when it is refused** (`probe35-ray.log`): norm 1, five entries of 1 (off a multiple of
1/400 by at most 2.2e-16) and 196 below 9.1e-14; leaves a column's bound by 9.0e-14 and a row by 1.8e-13; c.r =
-7.152556571908225e-07, terms 38.99999928, ratio -1.834e-08; `rayCheck` says 0 (the objective test alone). So the whole
numbers beside it are the five ones, at the second accuracy (2^-36).

**Red before the repair** (`logs/I-red-corpus.log`, release, 102 s): `anUnboundedRelaxationIsNotAnsweredOptimal`,
`theRelaxationIsAnsweredUnboundedWithARayThatHoldsExactly`; green: the exact witness
`theRelaxationFallsForEverAlongFiveColumns` and the old `supportcase35IsBounded`.

**The other engines today** (`probe35-small2.log`, the loops): `InteriorPoint()` `.optimal` -4.47e-08 for entries 8 and 16 by
the same table (its crossover's second run); `crossover: .none` a numerical failure, honest. `BranchAndBound()` with whole
columns: `.optimal` for entry 1, `.feasible(searchExhausted)` with the bounds -3.6e-4 and -7.2e-4 for 8 and 16, all false. On
the instance the owner's sweep of 2026-11-28 has the same: `BranchAndBound()` and `Automatic()` end at 60 s with the bound
-76,511.54, above the known point -448,327.52: the root's bound reads a missing column bound as 1,000 times the point
(`BranchAndBoundConstants.boundBox`), which is right only where an optimum lies in that box. Not repaired:
`ThinFallSearchFindingTests.aModelThatFallsForEverIsNotGivenABound(_:)`.

**In small** (`UnboundedAfterRefusedRayTests.loop`): the same five columns with the cost 6.5 - 2^-26 and a slack entry
of 8 or 16; both methods, presolve on and off: `.optimal` -4.47e-08 by the same line.

**What the addendum expects of the measure does not hold in tolerances**: "on an unbounded program that certificate
cannot exist" is true in exact arithmetic only. On this program the least possible worst wrong sign of a reduced cost
is 1.43e-7 absolute (HiGHS refuses that) and 1.79e-8 relative to max(1, |c_j|), which is how this package measures: a
measure within tolerances can pass an answer here. `ThinRays.lean`: `a_clean_measure_does_not_prove_an_optimum`,
`no_tolerance_proves_an_optimum`. So the repair rests on a proof of the claim, not on the measure alone.

**The repair.**
(a) `CompiledLP.wholeRay(near:)` (new file `ExactRay.swift`): where `rayCheck` refuses a ray for the size of its fall
alone, the whole numbers its entries are in proportion to are looked for, and the conditions are decided on them in
exact arithmetic, the fall beyond the rounding of its own costs. Used by the engine's check in whole solves
(`unboundedIsVerified`), by the table (`resolved`) and by the group's second solve (`certifiedAfterPostsolve`).
`rayCheck` itself, public and the rule of §4.1, is unchanged. The runs of a search (cutoff or iteration limit) keep the
old check: a node that ends unbounded is dropped by the tree (older finding), a failed one is tried again.
(b) Where the claim stays unproved, a near answer is kept unless it leaves the claim open: a reduced cost or a row's
dual beyond the measure's own allowance that names a side without a bound (`CompiledLP.leavesUnboundedOpen`). Then the
end is the honest `numericalFailure("an unbounded ray could not be verified")` of 2026-12-05. (Two earlier drafts asked
for a floor under the objective, `dualBound` at 0 and at the tolerance: beside a cost of 1e10 the rounding of a basic
column is about 3e-7, and healthy near answers would have been refused. `theRoundingBesideLargeTermsIsNoReasonToRefuse
ANearAnswer` holds that reason.)
Theorems: `unbounded_of_exactRay`, `not_unbounded_of_lower` (RayCheck.lean), `weak_duality` (DualBound.lean), and new in
`lean/ThinRays.lean`: `the_fall_survives_the_rounding_of_the_costs`; refuted: `an_exact_fall_is_not_enough`.

**Pinned tests that hold the old behaviour** (left as they are, each with a twin in `UnboundedClaimTwinTests`,
`UnboundedClaimRootTwinTests`, `UnboundedClaimInteriorPointTwinTests`, `UnboundedRelaxationCorpusTests`): listed with the
results below.

**Results in debug** (`logs/I-green.log`, build 476 s; before `logs/I-red.log`): green now, red before:
`anUnboundedLoopIsNotAnsweredOptimal(_:entry:)`, `theLoopIsAnsweredUnboundedWithARayThatHoldsExactly(_:entry:)`,
`aNearAnswerWithNoBoundIsNotKeptBesideARefusedClaim(_:entry:)`, `aDirectionThatARowStopsIsStillRefused(_:)`, the interior
point's `anUnboundedLoopIsNotAnsweredOptimal(_:)` (its crossover ends by the same table), and A's
`aTurnedDualWithinTheToleranceIsReturned`. Pins `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests`: 30 of 30
(`logs/I-pins.log`; with A and B alone `logs/AB-pins.log`, 30 of 30).
Red now, green before, all seven foreseen and with a twin:
- three are known-issue tests of an older finding (F1 of STB-01, "the engine withdraws its own true rays") that say now
  "Known issue was not recorded", so the finding is gone: `findingF1TheEngineDoesNotVerifyItsOwnTrueRays(_:)`,
  `findingF1BranchAndBoundWithdrawsATrueClaim()`, `findingF1TheInteriorPointWithdrawsATrueClaim()`;
- two hold the near half of §4.2's row "claim without a proof, first answer near" on an answer that leaves the claim open:
  `ChosenAnswerTests.theRayOfAnUnboundedClaimIsCheckedOnTheProblem()`, `aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer(_:)`;
- `theThinFallsAreAWithdrawnClaimAgain(_:)` asks for the numerical failure where the thin fall is proved now, and
  `aRecordWhoseRayIsRefusedGetsTheAnswerOfTheRunWithoutPresolve(_:)` for `rayCheck` to pass the ray that comes back (it is
  in whole numbers; the claim and the status are as asked).

**On the instance after the first part** (release, load average of the machine about 1,000; `logs/probe35-after-*.log`):
`Simplex(.dual, presolve: false)` `.unbounded`, 5,721 iterations, 69.8 s, the ray in whole numbers (five ones, no row and no
column left, exact). `Simplex(.primal)` **still `.optimal` -76,799.99999999997**, 14,487 iterations, 205 s, and the whole
measure finds nothing at 1 tolerance: its engine never claims "unbounded", so nothing of the first part is reached. The two
default solves of the corpus tests ran into their 120 s limit beside each other (`logs/I-corpus.log`); the limit of my own
tests is 600 s since.

**Second part: presolve's record.** All three linear engines have a claim in hand before they iterate: presolve's record of
column 4258, whose ray is the same five columns and was refused by `rayCheck` for the same reason. `Simplex.provenPresolveRay`
proves it in whole numbers as the engine's own ray is, with one condition more: the fall is more than the dual tolerance
for each unit of the largest entry (here 7.2e-7 against 1e-7), because presolve records a column however little it improves.
Below that nothing changes (`min -1e-9 z` stays `.optimal` 0, as HiGHS's presolve has it, which takes such a cost for 0).
The search keeps the old question (`presolveRayHolds`). HiGHS on the small model of the test (`authors/scratch/sc35/small`):
its presolve "infeasible or unbounded", its dual simplex "unbounded", its primal simplex and interior point "optimal".

**On the instance with the whole repair** (hold 6, 18:49 to 18:54 UTC, release, the tree of `REP-final`, `logs/I2-corpus.log`):
`Simplex(.dual)` `.unbounded`, 4,916 iterations, 17.3 s (before: `.optimal` -76,800, 5,721 iterations, 41.2 s); `Simplex(.primal)`
`.unbounded`, 28.1 s (before: `.optimal`, 14,487 iterations, 205 s); `InteriorPoint()` `.unbounded`, 0.09 s (never run on the instance
before the repair). Green: the witness, `anUnboundedRelaxationIsNotAnsweredOptimal`,
`theRelaxationIsAnsweredUnboundedWithARayThatHoldsExactly`, `noOtherEngineAnswersAnOptimumEither(_:)` for both. Red by decision:
`MIPLIB2017StabilityTests.supportcase35IsBounded`, whose expectation (`.optimal`, -76,800) is false.

## B: the measure's own test

`theMovedMeasureAgrees` over 80 answers near every limit. The four mutants, each red on the products of `repB-1`:
A (column's lower bound dropped) 12 issues, B (row's limit from the activity) 24, C (row's sign limit without size) 36,
D (column terms without |a_ij y_i|) 36; without a mutant 0 (`logs/mutant-*.log`).

## C, D, E: the simplex's measure, table and gate (results in "The first run with everything in")

Code: `authors/scratch/fixCDE/apply_cde.py`, over finding I. In `Simplex+UnscaledCheck.swift` and `OptimalityCheck.swift`.
- C: the guard `original.scaling == nil` is gone; the answer that came through a presolve is measured, and solved again,
  on `withoutScaleFactors` (same numbers, `scaling: nil`). The interior point the same.
- D: `firstIsNear` and `secondIsNear` are measured (`nearTolerances`, the whole measure; a count of basic entries that is
  off has no tolerance and makes no answer far). Differences from row DEF-01.4 to name to the owner: (1) an answer that is
  not near is not returned beside a second solve at its limit: the solve ends at that limit, or in the failure
  `noPostsolvedAnswerHolds`; (2) a second run that a limit ended on a point that holds by the whole measure is read as
  optimal (`optimalAtItsLimit`; the review's own finding test for E runs with `maxIterations: 1` and asks for a repaired
  `.optimal`).
- E: the gate compares part by part: excused is at most `carriedMissFactor` = 2 times what the reduced answer violates
  itself, i.e. the postsolve added no more than was there (`beyond_the_carried_part`); a count is never excused.
Tests: `CertifiedPostsolveTableTests.swift` (three suites).

## F, G: the interior point (results in "The first run with everything in")

Code: `authors/scratch/fixFG/apply_fg.py`. `InteriorPoint+CertifiedPostsolve.swift`, two hunks in `InteriorPoint.swift`.
- F: §4.2's table, as in the simplex: a claim of the second solve that its certificate proves on the problem as given is
  the answer (`provesItsClaim`); near and far as in D.
- G: the answer of a model that presolve solved alone is measured with `pre.expandBasis`, all four parts.
Tests: `CertifiedPostsolveInteriorPointRepairTests.swift`, among them one for each of the three mutants of step 6 that both
suites let pass.

## H and the medium ones (results in "The first run with everything in")

Code: `authors/scratch/fixM/apply_m.py`. The snapshots are a stored value of the run's workspace (`PresolveWorkspace.trail`),
written by `record` itself; the task-local and the overload of `record` are gone, and so is the block at the head of
`Presolve.run`. The snapshot after the last step is the state the reduced problem is built from. The interior point hands
`context.audit` to its presolve. Sentences: `postsolveChecks` (both records), `Crossover.none`, `InteriorPointAnalysis
.crossover`, `snapshotBudget`, step 0 of the planted instances (three comments in two test files).
One edit of a review test file, to compile: `ReviewDEF01Step7Tests.swift`, `theReadOfTheTrailIsASmallShareOfAPresolveRun`
read the task-local; it asks the workspace's trail now, no expectation changed.
Tests: `CertifiedPostsolveSnapshotRepairTests.swift`.

## The first run with everything in (hold 5a, 18:01 to 18:18 UTC; `logs/I2-red.log`, `logs/F-1.log`, `logs/F-1-names.txt`)

Red before the second part of finding I: `UnboundedPresolveRecordTests`, `UnboundedPresolveRecordInteriorPointTests`, 10
issues. Then the second part of I and the repairs C to M in one build (320 s). 54 red names against 56 before; all twelve
high and medium findings of C to M that were to turn green did (`aWrongPostsolveOfAProblemThatArrivesScaledIsNoticed`,
`aProblemThatArrivesScaledIsMeasuredAfterItsPostsolve`, `aFarPostsolvedAnswerIsNotReturnedAsOptimal`,
`aNearSecondAnswerReplacesAFarFirstOne`, `aNearReducedAnswerDoesNotExcuseAWrongPostsolve`,
`aReducedBasisThatIsShortIsNotPassedInSilence`, `aSecondSolveThatProvesTheModelInfeasibleIsTheAnswer`,
`aWrongDualOfAModelThatPresolveSolvesAloneIsFound`, `theProblemAfterTheLastStepIsTheReducedProblemWithIntegerColumns`,
`theInteriorPointHandsTheAuditToItsPresolve`, `aPresolveInsideTheStopQuestionLeavesTheSnapshotsAlone`,
`theBudgetsCommentCountsWhatASnapshotHolds`), and with them the low `theKeptAnswerListsTheWarningsOfTheSecondSolve`.
The four tests that hold the behaviour of before are red as foreseen, each for its foreseen line, twins green.

Five of my own new tests were red, on their first run:
- `aHealthyProblemThatArrivesScaledIsNotSolvedAgain`: **a gap in repair C**, met on planted seed 15. Where the presolve is given
  up (a refused record, a model it finds infeasible, a certificate, a point that is no double), the run without presolve still
  had the scale factors, and gave the point of one space with the objective of another: `.optimal` -9.87 (dual) and -5.27
  (primal) for -54.73. High for a problem that arrives scaled (`Scaler.scale` is public), older than the group with presolve
  off (`ScaledInputTests`, known issue, left), new to say of the default. Repaired as C's second cycle (one statement each in
  `Simplex.solve` and `InteriorPoint.solve`), red first: `theRunWithoutPresolveAnswersInTheNumbersThatArrived(_:)`, both targets.
- four expectations of mine that were wrong, not the code: a second solve stopped on the optimum's own basis IS the optimum
  (now two tests, one for each case); an infeasible record carries the point its run ended on, as everywhere in the package;
  `min -2e-7 x` with `0.3 x = 0.1 y` has an optimum within the tolerances (reduced cost 6.7e-8), so its second solve was right
  to end `.optimal` (now a loop with no whole ray, checked in rational arithmetic); most planted models with every second
  column integer have no point (60 + 10 models compared, not 120).

## The runs after it, and the kit `REP-final`

- Hold 5b (18:25 to 18:31 UTC): `logs/C2-red.log`, red before the repair of the gap: planted seed 15 and
  `theRunWithoutPresolveAnswersInTheNumbersThatArrived(_:)` (`.optimal` 192.9375 for 36 by both simplex methods and by
  `InteriorPoint()`; a numerical failure without crossover). Then the repair, one build, `logs/F-2.log` (433 tests of 70
  suites, 248 s): 52 red names, all expected or red before this pass, but for one expectation of mine about the interior point;
  the pins `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` 30 of 30 (`logs/F-2-pins.log`).
- Hold 5c (18:44 to 18:46 UTC): that test corrected (the presolve handed to it must not remove the loop's slack column: with
  its quotient the same answer holds, a reduced cost of 4.5e-8 times 8 or 16, which is finding A's healthy case), two
  comments, the instance probe out of `ZTronLPBenchmarks`. `logs/F-3.log`: 23 red names of the group's suites, each accounted
  for in `authors/scratch/expected-red.txt`, none new.
- Kit `REP-final`, 34 files, cumulative, made on that tree. It replaces `REP-A` (never to be merged) and `REP-unbounded` (A, B and
  the first part of I only: with it alone `Simplex(.primal)` still answers `supportcase35` `.optimal`).
- Lean: `lean/PostsolveQuotients.lean` and `lean/ThinRays.lean` compiled once more in their final state, no warning, axioms
  `propext`, `Classical.choice`, `Quot.sound` (`logs/lean-*.log`). All 18 theorem names cited on lines this pass added exist.
- Lint (`logs/lint-final.log`): rc 1 for a literal in `ZTronLPBenchmarks/main.swift` line 245 and lines of other groups' test
  files, all from before this pass; nothing in a file of this pass.

**New findings, not repaired, each a bare failing test**
- high, behind an option: `CertifiedPostsolveRepairFindingTests.withoutPresolveAFallNoEngineSeesIsNoOptimum(_:)`: with
  `presolve: false` both simplex methods answer `.optimal` 0 on a three-column problem that falls for ever by 7 dual tolerances a
  unit. HiGHS 1.16.1 answers "unbounded" by dual simplex, primal simplex and interior point, with and without presolve. The
  measure allows a reduced cost 1e-7 times the size of its terms (39 here); HiGHS allows 1e-7 whatever they are.
- high, in the default search: `ThinFallSearchFindingTests.aModelThatFallsForEverIsNotGivenABound(_:)` and
  `aModelWhoseFallNoEngineSeesIsNotGivenABound()`: false bounds (-4.5e-5, -3.6e-4, -7.2e-4, -7.2e-4) on integer models without one.
- medium: `aDuplicateRowsDualFromWithinToleranceIsNoViolation(_:)`: a false alarm of rule P7 (a ratio of 1e-6 between two rows),
  a second solve for nothing.

## The end measurements (holds 7 and 8, 18:55 to 19:15 UTC) and the kit `REP-final2`

**`REP-final2` is the kit to merge** (35 files, cumulative). It is `REP-final` plus comments: five sentences that named the ray check
as the only proof of presolve's record (`InteriorPoint+AnswerCheck.swift` 117-121, new in the kit; `InteriorPoint.swift` 377-379,
568-571; `Simplex.swift` 845-846, 855-856) and one twin's comment (`UnboundedAfterRefusedRayTests.swift`). No code line differs. The core
target and the group's suites ran on that tree; the Simplex and the interior point target ran just before it, on `REP-final` with the probe.

**Whole targets, each once, against the author's lists after step 8 plus the reviewers' red tests** (`logs/W-*.log`, `W-*-names.txt`):
- `ZTronLPSimplexTests` (787 tests, 269 s): 76 red names against 52 + 25 = 77. Gone: the 12 repaired ones. New, 11, all accounted for: two new
  findings left red (`aDuplicateRowsDualFromWithinToleranceIsNoViolation`, `withoutPresolveAFallNoEngineSeesIsNoOptimum`); three tests that
  hold the behaviour before C and D (`aProblemWithItsOwnScaleFactorsIsNotMeasured`, `aRepairThatIsNoBetterKeepsThePostsolvedAnswer`,
  `aPassedDeadlineStopsTheSecondSolve`); six that hold the behaviour before I. One of those six was met only in this run:
  `SlackColumnsReviewGapTests.anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven(_:)`: "an unbounded answer carries a ray
  that `rayCheck` passes". Its three models are thin falls; the ray returned is exact, and `rayCheck` refuses it with the excess 0 (the
  fall alone is short). Twin, with those models: `UnboundedClaimTwinTests.theThinFallsAreAnsweredUnbounded(_:)`. The test stays as it is.
- `ZTronLPInteriorPointTests` (152 tests, 62 s): 11 against 7 + 5 = 12. Gone: 3. New: `findingF1TheInteriorPointWithdrawsATrueClaim` (I),
  `withoutTimeLeftTheFirstAnswerIsKept` (F, G). Both have twins.
- `ZTronLPCoreTests` (1,319 tests, 167 s): 90 against 90, the same names.
- `CertifiedPostsolve|ReviewDEF01` (151 tests, `logs/green-after.log`): 21 red names; before the pass 30 (`logs/red-before.log`), of which 15 are
  green. Of the 21: ten low ones and one medium left open on the brief's word, four whose sentence or data was corrected (twins), the
  four above that hold the behaviour before C, D, F and G (twins), and the two new findings.
- Pins inside the whole Simplex run: `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` passed.

**The measurement again** (`logs/measure-simplex.txt`, 11,277 measured answers, 1,315 of them with a planted fault; `logs/measure-interior.txt`,
1,858, 185 planted). Largest share of its own limit over the answers that hold:

| answers | primal | dual | complementarity | second solves |
|---|---|---|---|---|
| netlib sizes, 309 (26 in the interior target) | 3.1e-9 (3.1e-9) | 4.1e-6 (3.7e-7) | 7.3e-5 (7.3e-5) | 0 |
| sizes of the planted family, 1,138 (50) | 1.2e-7 (1.7e-8) | 5.1e-8 (8.6e-9) | 5.1e-8 (8.6e-9) | 0 |
| whole Simplex target, 9,660 | 0.9 | 2.5e-5 | 0.25 | 2 |
| whole interior point target, 174 | 0.75 | 3.7e-7 | 7.3e-5 | 7 |

The netlib row is the author's to the digit. 0.9 is the step 4 reviewer's crossing by 9e-8, 0.25 the slack equations of finding A.
Second solves without a planted fault: in the Simplex target 2, the open finding on rule P7 with both methods. In the interior point target 7,
all on the models of finding F, which have no point within the rows' tolerances (rows missed by 5e-5, 0.025, 0.05): six end
`.infeasible`; `Simplex(.dual)` on K = 1e6 ends at x = 0, which misses its bound by 5e-8 and is within the tolerance.
Violations kept without a second solve: 4, the near miss of STB-02 (a reduced cost wrong by 5e-7) that the brief wants kept.

**Lines of the repository this repair makes untrue** (read on 2026-12-23, 19:20 UTC): `SPECIFICATION-v0.2.md` 483, 529-531 and 565-580 (the ray check as the
only proof of `unbounded`; the thin falls are no longer a withdrawn claim), 599-602 (the relaxation of `supportcase35` "is −76,800", "HEAD
answers correctly"), 618 (the last row of the table, near first answer beside an unbounded claim), 641-642, 676, 6181, and the false optimum in 212, 3345 (gate G6), 4029 (STB-08.2);
`NOTES.md` 2447, 2603, 2875, 2900, 5525, 5848; `HANDOFF.md` 4418, 4763.

**The grade of the two findings on the search, looked at again** (HiGHS 1.16.1, `authors/scratch/grade/`, 19:30 UTC). The test file says "high".
- `aModelThatFallsForEverIsNotGivenABound(_:)`, entry 1 (`.optimal`, bound -4.5e-5): the model falls by 4.5e-8 a unit, less than the dual tolerance.
  HiGHS answers "optimal" too, as a linear and as an integer program, with presolve and without. Exactly the model has no optimum; within the
  tolerances the package and the reference agree, so the line `status != .optimal` for entry 1 may ask for more than a repair should give.
- Entries 8 and 16 (`.feasible`, bounds -3.6e-4, -7.2e-4): HiGHS answers "unbounded" for the relaxation, with presolve and without; for the integer
  program "infeasible or unbounded" with presolve, "optimal" without.
- `aModelWhoseFallNoEngineSeesIsNotGivenABound()` (`.feasible`, bound -7.2e-4, a fall of 7.2e-7 a unit, seven dual tolerances): HiGHS answers "unbounded" for
  the relaxation both ways and for the integer program without presolve, "infeasible or unbounded" with it.
A finite bound for a model that has none, reported by the default search, is a wrong answer returned as right: by the letter of the scale critical,
not high. No repair was tried (it does not block this pass); the cause is the root relaxation's near-zero reduced cost times `boundBox` = 1,000.


# The finding of the merge: `noNodeIsCutOffBelowItsCutoff` (2026-12-23, 20:15 to 22:00 UTC), kit `REP-cutoff`

Base: `S/base2`, the owner's checkout after `REP-final2` was merged. Everything of this part is in `authors/scratch/cutoff/` and `logs/K-*`.

## Whose number changed

**No cutoff is wrong, and no answer of a search changed. The audit's reference solve did.** `ReviewSPX01GroupAuditedSimplex` solves the node's LP after
each `.cutoff` with the default `Simplex(.primal)`, whose answer comes through a presolve and so is certified by group DEF-01.
- The digests of the searches are the same in `filter-rep-search3.log` and in `filter-after-def01.log` (48 larger searches: `0x69fac972c60c425b`, 2,870 node LPs,
  493 cutoffs; the small ones: `0x8cf903581c794641`).
- In the three red searches 24 different reference solves were solved again after their postsolve (5 on `both8Parallel` 21, the same with and without cuts, 19 on 9
  with cuts), all for `complementarity` alone, 1.1e-7 to 2.4e-5.
- **Judged in rational arithmetic** (`exact.py`: a simplex over fractions, `certify.py` and `all.py`: the bound that its multipliers prove, equal to its objective to the last
  digit; 32 small models checked against HiGHS before, 0 differences): all 24 cutoffs are right, by 0.022 to 133. All 24 answers before the second solve are the exact
  optimum to 3e-9 relative. After it: 9 kept, 3 answered `.optimal` too low (0.33 %, 0.81 % and 9.0 % below the optimum), 12 without an answer (10 at the iteration limit, 2 numerical failures).
- **HiGHS is no judge on these LPs.** It answers what our run without scaling answers: 196.923 on node 51 of 21, whose optimum is 198.539 (200.881 and 201.554 on node 41, 200.487 and
  209.836 on node 17, 211.401 and 232.150 on node 18 of 9) on copies with rows and columns scaled by powers of two: at 1e-7 with its presolve and without, at 1e-9 with it. (Without it, at 1e-9, it gives
  no answer on three of the four. On the LPs as given it drops the entries below 1e-9, and at 1e-10 it answers more than the optimum on three.) On node 51 its point misses row 20 (side 1.02e-2) by 7.3e-10,
  and our second solve's point misses row 21, the parallel twin (side 1.02e-3), by 7.3e-11: 7.1e-8 of the side both times, within every absolute tolerance, and worth 0.8 % of the objective.

## The cause

A basic row has the dual 0. On these LPs (pairs of rows parallel to 1e-7, rows and columns over 8 decades) the multipliers reach 5.2e11, and the solve they come from leaves up to 1.6e-4 on a basic
row. The measure allows a row's dual 1e-7 times max(1, |dual|), and knows nothing of the others. 71 such rows were looked at one by one (`items/`): every one basic, the dual at most 1.1e-12 of the largest
multiplier, and at most 0.27 of the allowance of any column of the row. No column and no other row was objected to.
- The rows were flagged before my first pass too. The author's gate let them go, because the reduced answer has the same (probe 3: 46 of 46 flagged answers, the same number to the last digit).
- My repair of finding E (`accounts`, `Simplex+UnscaledCheck.swift` 201-205 and the gate, 302-308) holds a reduced cost off its bound against the reduced answer's wrong sign, which is 0 here: so the second solve
  started. It runs without scaling (310), where an absolute 1e-7 on rows of size 1e-3 is another problem.
- The gate is right to ask: §4.2 does not read that part of the reduced answer. What was wrong is the measure.

## The repair (one cycle)

`MeasuredAnswer.takeBack` takes back a third thing: a dual on a **basic** row that is flagged and that is **within the dual allowance of every column of the row**. It is set to 0 and each column gets its part of
the reduced cost back (`takeDual`, as for the quotients of singleton rows), only where that makes the worst violation of the row and its columns smaller. So the same point is measured with other multipliers, and holds
with them or does not. Nothing is excused: `duals_taken_off_their_rows`, `what_is_left_on_a_column` in `lean/RoundedRowDuals.lean` (new, 11 theorems with the lemmas; the 6 that are cited, 2 of them refutations, are printed with their axioms; clean with the 4.36.0 binary, only
`propext`, `Classical.choice`, `Quot.sound`).
- The answer of the second solve is asked by the same measure (both engines). Needed in the interior point, whose second solve is scaled: 35 of 106 optimal answers of `Simplex(_, presolve: false)` break the plain measure
  on these models and nodes, none with the rule. In the simplex, whose second solve is not scaled, no such case was seen in 48 answers (one breaks the measure, with the rule too,
  and rightly: basic columns with reduced costs of up to 4 allowances, 116.57 for 118.23 on the root of model 17); it is there so that both answers are asked alike.
- `CompiledLP.leavesUnboundedOpen` asks the same way: such a dual on a side that is not there would have refused a healthy near answer beside an unproved "unbounded". No whole solve was seen to do that; two tests
  hold it.
- The plain measure (without `quotients`) is unchanged, bit for bit: `withoutQuotientsNothingOfTheMeasureChanged` stands.

## Tests

Red with the sources of `base2` (`logs/K-new-red.log`), green with the repair (`logs/K-new-green.log`, `K-node.log`):
- healthy: `CertifiedPostsolveBasicRowTests.aRoundedDualOnABasicRowIsNoViolation(_:)`, `CertifiedPostsolveNodeTests.aNodeWithNearlyParallelRowsKeepsItsOptimum(_:_:)` (five nodes, both methods, exact optima),
  `noRootOfTheHardModelsIsSolvedAgain(_:)` (420 answers), `theSecondSolveOfTheInteriorPointIsTaken(_:)`;
- wrong, still found: `aDualThatIsWorthSomethingToAColumnIsFound(_:)`, `aLooseRowThatIsNotBasicKeepsItsDual()`, `whatTheDualOfALooseRowHidesOnAColumnIsFoundThere()`,
  `aDualThatIsWorthSomethingIsFoundAmongLargeMultipliers(_:)`; both ways: `whatPassesHoldsWithTheMultipliersThatAreZeroOnBasicRows()` (3,000 answers: passes exactly where the answer with zeros holds and no column has
  more than its allowance), `onlyADualThatIsWorthSomethingLeavesUnboundedOpen(_:isOpen:)`.
- `theSecondSolveOfTheInteriorPointIsTaken(_:)` was not run against the old sources. It says in itself that it needs the rule: the plain measure puts the second answer of node 17 beyond ten tolerances.
- Closed with it: the open medium finding `aDuplicateRowsDualFromWithinToleranceIsNoViolation(_:)` (rule P7: the dual comes back on a basic row). Its comment says so now; the test is as it was.

**New and open, low**: `CertifiedPostsolveNodeFindingTests.theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst()`: where a postsolve is really wrong (a planted fault), the second solve of step DEF-01.4 on node 51 answers
196.923 instead of 198.539, because it runs without scaling. §13.1 asks for "without presolve" only. The remedy would be a scaled second solve with §4.2 behind it.

**Seen and not looked into**: the audit of `.presolve` (`Presolve+Audit.swift` 42) measures the reduced answer as it stands, so it is still skipped for an answer with such a dual.

## What the runs show

- `noNodeIsCutOffBelowItsCutoff(_:)`, unedited: red on `base2` (`logs/K-red.log`: 3 issues, 291 s), green with the repair (`logs/K-green.log`; 63 s inside the filter, against 80 s before `REP-final2` and 344 s with it).
- **Search filter of the afternoon** (34 suites, 225 tests, 433 s, `logs/K-filter.log`, `K-filter-names.txt`): 32 red names. Against the 31 from before `REP-final2`: one more, `theReadmeNamesTheFinalCheckAmongTheNumericalFailures()`,
  which reads `README.md`: my tree has an older one, the checkout's names the final check. Against the 33 with it: `noNodeIsCutOffBelowItsCutoff` and `searchesWithAnUnresolvedLeafAgree()` are gone (the second runs two threads;
  nothing of this repair is on its way). Issue by issue the log is the one from before `REP-final2`, times apart; one more test names another line because `NodePropagation.lean` is not in my tree. Both digests are the same.
- The group's suites and the pins (`logs/K-group.log`, 31 red names; `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` passed): every name is one that was accounted for at the end of the first pass, and the new open
  finding; `aDuplicateRowsDualFromWithinToleranceIsNoViolation` is gone.
- Release, final tree (`logs/K-corpus.log`): `supportcase35` is `.unbounded` with both methods and the interior point; `supportcase35IsBounded()` red by decision. The times there (44 s, 39 s) are those of a machine under a load of 300.
- On the 108 solves of the roots of `both8Parallel` and of the nodes (`items/probe3.log`): second solves 40 before (38 on the nodes, 2 on the roots; the other 6 flagged roots
  have a presolve that did nothing, and are not measured), 0 now; the 48 answers of the nodes are within 1e-6 of the exact optimum.

**For the specification** (§13.1, D1), if it is to say what the measure does: "The dual of a basic row is 0; where rounding, or the postsolve of a duplicate row, leaves another number there that is within the dual allowance of
every column of the row, the measure asks the columns with 0 in its place."

The commands of the two corpus suites: they are inside `#if !DEBUG` (`UnboundedRelaxationCorpusTests.swift` 1-73, `MIPLIB2017StabilityTests.swift` 1-321), so a debug build has no such suites. In release:
`swift build -c release --build-tests -Xswiftc -enable-testing`, then `swift test -c release --skip-build -Xswiftc -enable-testing --filter 'UnboundedRelaxationCorpusTests|MIPLIB2017StabilityTests/supportcase35IsBounded'`.

**Whole targets, debug, final tree** (one build, 530 s; `logs/K-InteriorPoint.log`, `K-Core.log`, `K-Simplex.log`, each with its `-names.txt`):
- `ZTronLPSimplexTests`: 892 tests, 90 red names: those of `whole-simplex-after-def01-names.txt` (91) less `aDuplicateRowsDualFromWithinToleranceIsNoViolation`; the issues are the same, file by file and line by line.
  `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` passed.
- `ZTronLPCoreTests`: 1,517 tests, 125 red names, exactly those of `whole-core-after-rep-mpr-names.txt`. (The checkout's later run, `whole-core-after-pre2`, differs by two names that the repair of PRE merged since then made green and by two
  tests that are not in this tree.)
- `ZTronLPInteriorPointTests`: 156 tests, 12 red names. Against the end of my first pass: two more, `theCrossoverEnginesLogReachesTheAnalysis` and `theSolveWithoutPresolveInheritsTheEvents`, findings of the group review of DEF-00 that came
  with the sync and read a source file this repair does not touch; one less, `theCertificateSolveKeepsTheTimeLimitOfTheFirst`, which is **not repaired**: it passed after 3.1 s, and its own comment says that a loaded machine makes it pass.
- `ZTronLPBranchAndBoundTests` was not run whole: the search filter (225 tests), the group's suites and the new tests only.
- Lint: no line names a file of this kit.

My release script stops its build when the two products it needs are linked; three compilers of that build (`ZTronLPCoreTests`, `ZTronLPSimplexTests`, `ZTronLPBranchAndBoundTests`, `-O`) ran on from 21:37 to 22:11 UTC, outside the lock, and took time from
the others. Found at the end and stopped by their ids. Whoever uses `authors/scratch/release-part.sh` again has to stop the build's children too.
