# REP-19: "unbounded" by a ray that holds within a tolerance only, at a point that the checker accepts (row 19)

Model: claude-opus-5-6. Kit: `S/kits/REP-19` (11 files), S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-row19`.
Builds: A1 (PKG brought up to date), A2, A3, A4 (the kit), and one for the proof. All times are UTC of 2026-12-25.

## The measurements first

### 3. What it costs right answers (processor time of a debug build; loads 3.3 to 5.7)

"No whole ray": no ray in whole numbers is near the answer's (T2 of the brief). "Said": right answers that end with the warning
of R4, with the trigger alone / in the kit. Iterations and times: before / trigger alone / kit.

| family, method | no whole ray | said | iterations | seconds | largest solve before / kit |
|---|---|---|---|---|---|
| generated 1,000, dual | 81 | 77 / 0 | 10,214 / 10,284 / 10,214 | 1.36 / 1.40 / 1.38 | 3.7 / 3.8 ms |
| generated 1,000, primal | 66 | 62 / 0 | 8,149 / 8,215 / 8,149 | 1.08 / 1.12 / 1.10 | 3.5 / 3.5 ms |
| generated, dual, no presolve | 372 | 363 / 0 | 10,295 / 10,710 / 10,295 | 0.87 / 1.14 / 0.92 | 2.3 / 2.4 ms |
| generated, primal, no presolve | 309 | 300 / 0 | 8,237 / 8,549 / 8,237 | 0.63 / 0.87 / 0.68 | 1.9 / 2.0 ms |
| decimals 1,000, dual | 726 | 722 / 0 | 3,826 / 3,987 / 3,826 | 0.63 / 0.90 / 0.68 | 1.7 / 1.8 ms |
| decimals 1,000, primal | 714 | 713 / 0 | 3,134 / 3,341 / 3,134 | 0.50 / 0.78 / 0.56 | 1.4 / 1.5 ms |
| decimals, dual, no presolve | 758 | 752 / 0 | 4,141 / 4,306 / 4,141 | 0.30 / 0.58 / 0.35 | 0.8 / 0.8 ms |
| decimals, primal, no presolve | 740 | 738 / 0 | 3,385 / 3,594 / 3,385 | 0.22 / 0.50 / 0.28 | 0.7 / 0.8 ms |
| larger decimals 40, dual | 39 | 39 / 0 | 2,780 / – / 2,780 | 2.03 / 2.14 / 2.04 | 121 / 122 ms |
| larger decimals 40, primal | 36 | 36 / 0 | 2,163 / – / 2,163 | 1.29 / 1.43 / 1.30 | 94 / 95 ms |

- The trigger alone puts the warning on 72 of 100 right answers of the decimal family: more than a third, so a cheaper proof was
  looked for and built (next section). With it no right answer of these families is solved again but one: decimals 286 with
  presolve, whose claim is presolve's and has no vertex behind it; a later run gives a ray in its place (0 iterations more, one
  warning, the same status and the same point).
- The one pass that looks for whole numbers (T1): 22 to 30 µs a solve in the debug build, 1.6 % of a generated solve by the
  dual method. The check of the ray after it: 70 to 140 µs a solve that needs it (one factorization and a few solves).
  "Before" and "kit" were taken in one hold at loads 3.45 and 3.66 (13:36:39 to 13:37:24, `logs/final.log`), "trigger alone" earlier
  at 3.3 to 5.7 (`logs/run7.log`).
- Generated: the 1,000 models of the pass before (seed 20261225). Decimals: my family (`typed(_:)` of the new families test),
  2 to 6 columns and rows, coefficients in tenths and hundredths, unbounded by construction in exact arithmetic on the doubles.
  Larger: the same with 30 to 80 columns and 20 to 60 rows.

### 1. The 1,500 nearly parallel models (exact arithmetic, both readings)

| | "unbounded" before → after | optimal before → after | of the 33: optimum / left with the word / wrong without a word | right with the word |
|---|---|---|---|---|
| dual, presolve on and off | 92 → 77 | 570 → 585 (561 → 576 off) | 15 / 18 / 0 | 3 (166, 514, 599) |
| primal, on and off | 91 → 77 | 572 → 586 (563 → 577 off) | 14 (1302 it finds itself) / 18 / 0 | 4 (879 too) |

- Optimum: 40 233 242 272 357 494 624 687 695 861 896 1089 1254 1302 1416. Left: 914 1277 147 318 504 559 685 739 889 895 918
  981 1101 1169 1263 1291 1298 1305. Every optimum is within 1e-9 of the exact optimum of the problem at the share named.
- Against `C-rays-T-judged.txt`: the same, but 1254 has its optimum too (share 0.24975, a quarter of the most), and 3 and 4 right
  ones carry the word, not 17 and 18, because the rays of the others are proved.
- No answer that is wrong in both readings, no right "unbounded" that moved its status or its point. One right one has a
  later run's ray: 519 (dual), 293 (primal). Iterations 2,333 → 2,415, 2,356 → 2,432, 2,635 → 2,715, 2,778 → 2,852.

### 2. The 34,390 healthy solves and the 80,000 further ones

- 34,390: 58 lines move their status, all "unbounded" → "optimal" in the family of the finding (15 + 15 + 14 + 14); 90 gain a word
  only. Iterations 852,311 → 852,623.
- 80,000 (seeds 1,500 to 21,499): 615 move, all "unbounded" → "optimal" (154, 156, 151, 154); left with the word 265, 264, 265, 266;
  a later run's ray 21, 19, 20, 19. Iterations 892,513 → 896,869. Judged exactly (dual and primal, both ways): 0 wrong in both
  readings, 0 right ones moved. By the dual method 760 of these "unbounded" are right (699 untouched, 21 with a later ray, 40 with the
  word: 5.3 %), 225 are wrong and say that they are not proved.
- No new failure, no "optimal" that changed. The lists of before are byte for byte those of the pass before me.

### 4. The interior point on the 1,500

| way | wrong without a word before | after: optimal / with the word / without | right with the word |
|---|---|---|---|
| default | 20 | 5 (233 357 494 685 1416) / 15 / 0 | 4 (166 514 599 846) |
| no presolve | 22 | 8 (301 896 1302 too) / 14 / 0 | 4 |
| no crossover | 7 | 0 / 7 / 0 | 0 |

"Unbounded" 78 → 73, 81 → 73, 29 → 29; optimal 557 → 562 by default. On 400 + 400 healthy models nothing moves but 286.

## What was built

`Simplex.unboundedWithinTheCheck` (`Simplex+UnboundedPoint.swift`): it returned an accepted point at once
(`guard miss > 1`). Now, at an accepted point:

- T1: a ray in whole numbers is near, **or the ray that the answer's basis stands for holds with no tolerance**
  (`hasRayWithNoTolerance(beside:from:on:)`, new): not touched, nothing solved again, no warning. The second half is the
  cheaper proof. It is wider than the brief's T1 and is the choice to look at first.
- T2: everything else goes on from the answer's basis with the costs (`behindTheRayPivot`, the shares), as from a found
  point before. "Optimal" as the brief says (R2). "Unbounded" beside a ray of one of those runs, in whole numbers or proved
  from that run's basis: the answer keeps its own status, point and basis and has that ray (R1, wider in the same way).
  "Infeasible" cannot come (R3): where the checker accepts a point no such certificate exists. Else the answer as it
  was, with one warning (R4): "... its ray holds within a tolerance, and nothing shows that it holds with none: ... the answer is as it was,
  and the claim is not proved". That is true of a right answer too.
- T3: a refused point goes the way it went before: 330 and 756 by the four configurations are the same lines, word for word.

The interior point reaches the step as before; its entry for presolve's claim is taken at an accepted point too where no ray
in whole numbers is near (`withinTheCheck` in `InteriorPoint.swift`).

### The proof of a ray from its basis

What is outside the basis moves as along the ray or rests (up to `SimplexConstants.rayRoundings`, 1e-9 and then 1e-12 of the
largest entry or of the row's terms); the basic columns and rows are solved from `[A −I]·d = 0` in twice the working precision with
the errors of the last corrections, as `holdsWithNoTolerance` does for a vertex. A sign counts where the value is more than twice its error.
Where it is not, the entry must be exactly 0, which a count shows: the rows that something moving is in, less exact multiples of a
row that rests, are as many as the basic ones that move. The objective must fall by more than errors and rounding can take.

- The two shares decide only what is tried, not what is proved: a row whose move was taken for 0 rests at exactly 0 in the system that
  is solved. Measured on 5,787 rays with none in whole numbers near: roundings up to 1e-13 (16 columns) and 1e-12 (80 columns), moves
  above 1e-7 but for 38 parallel rows at 1e-11 to 1e-10.
- Tried first and left: a single share of 1e-12 (at the edge of the roundings with 80 columns), and no share (14 to 80 generated and 42 decimal answers
  refused, because entries that are the rounding of 0 made a row's sum all rounding).
- What it does not find: a row that is the sum of two that rest and a multiple of neither
  (`aRowThatIsTheSumOfTwoThatAreHeldIsNotKnownToBeHeld`). Then the step runs, as with no check.

**Held against exact arithmetic outside the package** (`authors/scratch/basis19.swift`, `exactray.py`, `logs/exactray.txt`): for every
"unbounded" of the 1,000 generated, 1,000 decimal, 40 larger and 21,500 parallel models by the four configurations that has no ray in whole numbers near,
the system of its basis solved in fractions and every sign held against its bounds. 4,532 that the check lets through: all 4,532
directions are rays. 1,201 that it does not: 1,185 are none, 16 are (879, 2947, 9752, 10131, 13719, 14750 by one method or both).
In 1,386 of the proved ones a basic place with a bound rests at exactly 0: there the count decides.

Mathematics: `unbounded_of_ray_rows` (RayCheck.lean) for the claim, `accepted_iff_a_point_of_the_widened` (WiderRule.lean) for the reading,
`the_fall_survives_the_rounding_of_the_costs` (ThinRays.lean). The count is new: `S/lean/BasisRay.lean`, `what_rests_is_zero`
(with `more_unknowns_than_equations`, `multiple_of_crosswise`, `the_fall_is_known`; refuted: "an entry smaller than its error is 0", "a multiple up to a rounding
is held"). **Written without a compiler: the session has to compile it before the kit goes in; two doc comments cite it.** Not in it: that an error
bounds what it is the error of (taken from the last corrections) and that the basis is nonsingular (it was factored and the corrections shrank).

## PROOF

1. Red before, green after: `aModelWithAnOptimumIsNotCalledUnbounded` (not edited) red on 33 of 33 on S/base (`logs/mine-before.log`), on
   18 of 33 on the kit (`logs/mine-A4.log`); the 18 are the models of the Left finding, each with the warning.
2. The trigger put back (`authors/proof.sh`: the kit with `guard miss > 1, miss.isFinite else { return answer }`, as S/base has it; build
   `logs/build-proof.log`, `logs/mine-proof.log`, 13:55:35 to 13:55:52, load 7.9): 21 names red, the finding on 33 again. Beside the 6 that are red
   on the kit, 15: `theOptimumBehindTheRayIsTheAnswer`, `aClaimThatIsNotProvedSaysSo`, `theRayOfALaterRunIsGivenWithTheFirstPoint`,
   `theClaimStandsWhereTheStepCannotRun`, `noUnboundedAnswerIsWithoutAProofAndWithoutAWord`,
   `noUnboundedAnswerOfTheInteriorPointIsWithoutAProofAndWithoutAWord`, `modelsTypedInDecimalsAreProvedUnbounded`,
   `theOptimumBehindTheRayIsTheAnswerOfTheInteriorPointToo`, `aClaimOfPresolvesThatIsNotProvedSaysSo`,
   `theRayOfALaterRunIsGivenWithPresolvesPoint`, and the five older ones whose pins were read again.
   Green there: `aRayTypedInDecimalsIsProvedWithNothingSolvedAgain`, `largerModelsTypedInDecimalsAreProvedUnboundedToo`,
   `aHealthyClaimIsNotSolvedAgain` (the healthy side: before, nothing was solved again; they guard against the trigger without the check of
   the ray, whose runner says "not proved" on 722 of 1,000 and 39 of 40), and the four tests of the check itself
   (`aSideThatIsMetByTheLastPlaceOfAnEntryIsMet`, `whatIsOutsideTheBasisIsHeldOrHasNoBoundThere`,
   `aRowThatIsTheSumOfTwoThatAreHeldIsNotKnownToBeHeld`, `onlyAnExactMultipleIsOne`), which the trigger does not touch.
   The kit's sources were put back and all 11 files compared (`cmp`); PKG's build is that of the proof run, older than its sources.
3. Nothing else moved (all on build A4, the kit; before = the lists of `rep-limit3f/prove` and of the pass before):
   - whole simplex target 92 → 93 names (13:45:49 to 13:49:17, load 2 to 11): new `aModelWithAnOptimumIsNotCalledUnboundedWithAWarning`, mine, red on purpose;
   - whole interior-point target 15 → 15, the same names;
   - the search on an unbounded root (filter of `E-unbounded.log`) 31 → 30: gone `theSearchForAPointFindsThePointOfAFeasibleModel` (a limit of
     2 s; green or red by the clock: red on A3 seven minutes before). On A3 `theSearchForAPointHasWhatIsLeftOfTheCallersTime` was new: a clock of
     1.5 s, in the whole list of before, green alone (`logs/alone1.log`), green on A4;
   - `NetlibCorpusTests`: 2 tests green;
   - beyond the brief: the search's seeded suites 17 → 17 and the suites of the other engines 42 → 42, the same names.
4. No high finding of my own: no right answer changes its status or its point, no new failure, no answer of the step is wrong in
   both readings (measurements 1, 2 and 4).
5. The pinned seeded tests: the 1,500 by both methods and by the interior point's three ways, the 1,000 decimal models with their iterations.

## Tests

- The finding's test, unedited: red on 33 before (`logs/mine-before.log`), on 18 now. Its models are asked by the default (dual) only; by the
  primal method 14 of the 33 are optimal by the step, 1302 by itself, 18 left.
- New: `UnboundedByAToleranceRayTests` (simplex: the 15 optima by model, method, presolve and sense; the 18 and one right model
  that are left; three decimal models handed back word for word; the check; `isMultiple`; a later run's ray; deadline, scale factors, wide
  tolerance), `UnboundedByAToleranceRayFamiliesTests` (the 1,500 by both methods and by the interior point's three ways; the 1,000 decimal
  ones with their iterations; 20 larger ones), `UnboundedByAToleranceRayInteriorTests`.
- Red on purpose: `UnboundedByAToleranceRayLeftFindingTests/aModelWithAnOptimumIsNotCalledUnboundedWithAWarning` (18 models, medium, with HiGHS's
  call; 914 and 1277 first).

## Pins read again (old value in a comment)

- `UnboundedPointFamiliesTests`: "unbounded" 92 and 91 → 77 and 77; interior point 78 and 81 → 73 and 73.
- `LeftOutColumnsFamiliesTests`: [570, 835, 92, 3] → [585, 835, 77, 3]; [572, 835, 91, 2] → [586, 835, 77, 2].
- `WithinTheCheckFamiliesTests`: optimal 570 → 585; interior point 557 → 562.

## What is left, and what to know

- The 18 that are left: on all but 739 the direction goes to a side by at most 1.5e-16 of the row's terms a step, the rounding of a
  decimal, which no pivot tells from 0 (739: 4.5e-11). HiGHS 1.16.1 calls 914, 1277 and 739 infeasible and the other fifteen unbounded.
  685's last run ends optimal with a reduced cost of the wrong sign by 1.002 times the tolerance; the interior point's default finds its optimum.
- 1416 gets the optimum over the widened bounds (-31712.9, share 0.999); as given it is 7.6. The warning names the share.
- Right answers that carry the word: 3 to 4 of 1,500, 5.3 % of the right "unbounded" on the further parallel models, none of
  2,040 healthy ones.
- One public thing changes in kind: an "unbounded" can now carry a warning and a ray of a later run beside its own point.

## Not checked

- `S/lean/BasisRay.lean` has not been compiled (no `lean` here).
- No release build, no corpus but netlib, no whole search target (its suites on this path only).
- Problems of thousands of rows: the check is one factorization and a few solves beside a solve of thousands of iterations.
