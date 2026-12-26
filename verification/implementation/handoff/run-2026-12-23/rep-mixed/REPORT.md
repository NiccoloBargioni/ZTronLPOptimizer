# rep-mixed: a point whole units beyond a side of a row with a continuous column

Model: claude-opus-5-6. Finding: `WholeRowsRepairFindingTests/onSeededMixedRowsTheSearchFindsTheOptimum`.

## Mechanism (probe on the unmodified state, `logs/probe-base.log`)
- 43: 50000000007x0+10000000004x1+90000000003x2-1e7s <= 420000000019, s <= 5e-7; truth 58 at (2,4,3,0).
  `.optimal` 60 at (4,4,2,0): 31 beyond, s gives 5 at most. Taken at a leaf by the final check's rule (rule for
  incumbents allows 0.93, checker 420000). Whole solve with the integer columns fixed in the row: 60, miss 31 (3.4e-10 of
  the largest coefficient). With their terms in the side: infeasible.
- 68: 4000000000004x0+5000000000005x1+2000000000002x2-s <= 26000000000024, s <= 3, a unit costs 0.01; truth 25.98 at
  (2,2,4,2). `.optimal` 26 at s = 0: miss 2; `IncumbentRule.admits` itself takes it (1e4 units in the last place: 57).
  A completion exists. Whole solve: 25.98016 at s = 1.984; terms in the side: 25.98 at s = 2.
- 28: 200000004x0+600000006x1+300000005x2-1e7s <= 3000000043, s <= 5e-8; truth 27 at (4,1,4,0). `.optimal`
  27.9999999995 at (3,2,4,5e-8): miss 0.5. Both whole solves say s = 1e-7, outside the bound by 5e-8, inside the tolerance.
- 145: 600000004x0+900000006x1+600000005x2+1e7s <= 4200000027, s <= 0.5; truth 29.005. 32 at (1,4,0,-1e-7).
- 1788 of the family with shared columns, `.reduce`: the presolve decides the three integer columns, the LP that is left is
  the answer: 21 at (3,1,2,0,0), 4 and 1 beyond two sides, `.optimal`; each row has a completion, all of them none.

Classes: A no completion (43, 77, 108, 9); B completion, wrong continuous value and objective (68, 114); C the tolerance on a
bound times the coefficient is a whole unit (28, 70, 145, 189); D as A or B, the integer columns decided by the presolve.

## Counts, probe, one thread (primal / primal .reduce / dual / dual .reduce)
- finding family (200): wrong 25/33/25/33 -> 0; nodes 557/537/554/534 -> 726/856/715/840; LP iterations
  2111/2040/1407/1354 -> 2413/2407/1624/1607.
- own family (600): wrong 46/61/46/61 -> 0 (552 with dual: right value, no proof); nodes 2440/2325/2439/2318 ->
  2838/3007/2841/2990; iterations 8963/8333/6122/5755 -> 9826/9391/6552/6343.
- shared columns (3,000 models, primal, dual, dual .reduce): wrong 848 -> 2 (908, 2354, `.reduce`, rounding), open 32 -> 6,
  right without proof 9 -> 25; right before and not after: 736 primal, 1407 dual twice, value right, no proof.
- healthy: 3,000 planted points at the edge of the tolerance, primal and dual: 6,000 answers the same. 1,500 edge cycles and
  1,500 planted ones with `.reduce`, with options, without presolve rules: 5,999 of 6,000 the same, 349 better (14.238 for
  18.954, which the dual with rules finds before the repair too).
- pinned searches of the SPX-01 group (720 mixed ones, 48 larger): the same but for "mixed 58" with the default cuts, dual and
  primal: 89.9039883483711 in 1 node where it was 89.90398837933836 in 2.

## Proof
- Finding test red on S/base in all 6 cases (`logs/red-before.log`), green on the kit (`logs/own-6.log`), unedited.
- Fix out: S/base's sources, compiled with my test file as part of another test target in the same build as the final state
  (build 6; `authors/scratch/mkproof.py`, `authors/scratch/MixedRowsProof/`; the target is as it was again). `logs/proof.log`: 14 of 18 red.
  Green there: the four healthy ones (aBoundIsReadAsTheRuleReadsItWhereThatIsNoStep,
  aContinuousColumnWithoutABoundLeavesEveryPointItsCompletion, aPointWithinTheToleranceIsNoPointWithoutACompletion,
  wholeValuesWithACompletionAreNeverRefused): they guard against refusing too much and nothing else.
  Red through a stub and no more (the function did not exist): continuousValuesWithinAnEnginesErrorAreLeftAlone,
  termsInTheSidesChangeNoPoint, whereARowSpeaksOfItsMultiplesNoWholeValuesHaveACompletion.
- Without the fix the seeded tests count 50 to 64 of 600 wrong (own family) and 44 to 51 of 600 (shared columns); with it 0.

## Repair cycles
- Build 3 refused four healthy cases (cycle models: rows short by 2.6e-7 of a continuous coefficient; planted 183: a bound cut at 1e-6).
  Repaired: an engine's error is measured on the continuous values; the tolerance on the bounds is cut only where it is half a step.
- Build 5 turned `theOptimumOfAReducedProblemIsJudgedAndSearchedOnceMore` red (a presolved point 3e-6 beyond a side of 6 was lost).
  Repaired in build 6: ten times the error is let pass there.

## Final state (build 6, 13:55 UTC) and what ran on it
- `logs/build6.log` exit 0. `logs/own-6.log`: 40 tests, red only my two bare finding tests and two that were red before.
- Brief's filter (`logs/filter-6.log`, 341 tests): new names none; gone the finding test and `aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded()`.
- Alone, `--no-parallel` (`logs/again-6.log`): the 13 names that were red in `bb-5` through a time limit are green; still red: three of item 77 (i)
  (the probe gives the same searches with S/base's sources, `logs/pinned-base-final.log` against `logs/pinned-next-final.log`) and the pin of SPX-01.
- Corpus: miplib3OptimaHoldOnTheReducedProblem 83.8 s, miplib3WithCutsPrimalNodes 48.7 s, miplib3WithCutsDualNodes 25.3 s, all passed.
- Whole target: `logs/bb-5.log` on build 5 (before the last code change), `logs/bb-6.log` on build 6 (stopped by the clock, see its names).
- The kit differs from build 6 in two comments and one more bare finding test (`rowsThatShareTheirColumnsKeepTheProofOfTheirOptimum`), which is
  type-checked and was not run by `swift test`; the probe gives its three searches as `.feasible(searchExhausted)`.

## Left
- 674 with `.reduce` still returns a point 2 units beyond a side (`.feasible`, with a defense event), as before the repair: two rows share the
  column that would complete it, and the reduced problem has no completion to offer. Bare test, medium.
- 1569, 2206 with `.reduce`, 1928 on every way: a right point that is not the optimum, `.feasible`. 1928 and 2206 were `.optimal` and wrong before. Same test.
- 552 with the dual simplex method: the optimum 64 without its proof (it was `.optimal` 65, wrong). Bare test, low.
- 736 (primal, `.reduce`) and 1407 (dual): the optimum without its proof at a gap of 1e-6, `.optimal` before; at the default gap `.optimal` still.
  736: a leaf with every integer column fixed, whose completion is known, keeps the bound of its LP (11.00031 for 11); it could take the
  completion's. 1407: the leaf's bound is 3.9e-5 above the value; cause not traced. Bare test, low.
- 908 and 2354 with `.reduce`: 2.2e-6 and 7.4e-6 relative off, rounding of terms of 10^12.

## Slip
- One link of the scratch probe (a few seconds of swiftc) ran at 14:05:40 outside a hold: the corpus run had just released it.
- `logs/bb-6.log`, build 6: 1,807 of about 1,898 tests ended when it was stopped at 14:16. New names beside those of bb-5, none run alone: `aDeadlineReturnsTheCandidatesFoundSoFar`,
  `aSideShortOfAnActivityByMoreThanItsRoundingLosesIt`, `theSearchWithGomoryAndMIREnds` (messages: the clock), `theObservedEngineIsTheSearchOfSimplexItself` (item 77 (i)).
