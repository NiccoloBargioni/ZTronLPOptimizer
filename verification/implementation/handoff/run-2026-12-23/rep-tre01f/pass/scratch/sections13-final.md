
# Second cycle (18:25 to 19:24 UTC, 2026-12-25)

## 13. The decision, and what is handed in

`.optimal` promises the optimum among the points that the rule for incumbents admits on the problem as given **and that lie at most 1e-6, absolute, in the
column's own units, beyond the ends that rule M1 shows at the root on the model as given** (run on until nothing moves, whole columns between their bounds and
not rounded, the ends rounded outward). The decision is the session's; I have not widened or moved it.

**Take `kits/REP-final3`** (19:24:16 UTC, eight files; the tree that the sixth build compiled). `kits/REP-final2` is the tree of the fifth build and stays as it was: the
same code, with wrong numbers in three comments and one test case less. `kits/by-catch` holds the finding test of section 12 and is no part of the repair.

What was built, by the five points of section 11:

| point | where | what |
|---|---|---|
| 1 | `RootEnds.swift` (new), `Constants.swift` | the ends; `rootEndsReach` = 1e-6 is the threshold and stands once, with its measurement; `rootEndsStep` 1e-9 and `rootEndsSweeps` 16 end the run |
| 2 | `RuleReading.swift`, `bestAdmitted` | the second search's problem has its columns no further out than the line (`RootEnds.narrowing`), before its presolve; so have the LPs "from inside", by the same shares as their sides |
| 3 | `TreeSearch.isAdmittedByTheRule` | in a second search a point beyond the line is refused (`RootEnds.hold`) |
| 4 | `RuleReading.init`, `close`, `leaveOpen` | a part is kept as far as it reaches within the line, and not at all where it lies beyond it |
| 5 | `BranchAndBound.swift` | the promise in the doc of the type; the verdict takes "infeasible before the first node" for a proof where the answer in hand lies beyond the line itself |

## 14. The ends, and what they cost

Each row gives each of its columns an end from the ends of the others. The sums are kept in two doubles, and an end is moved outward by more than the sum and the
quotient can be off by, so no point that the model has as written lies beyond one (test `noPointAsWrittenLiesBeyondAnEnd`, 2,000 models met exactly by a planted
point; Lean T4). The rows of a column are asked again after a step above 1e-9. The run ends after 16 sweeps over the nonzeros at the latest: 200 of 2,200
planted and hostile models reach that limit, the mean is 4.5 sweeps, seeds 29680 and 62572 take 6.0 and 4.4.

Cost, debug, load 4.5, on build 3: 0.06 s beside 4.8 s of root presolve on 96,000 nonzeros (20,000 columns, 12,000 rows); 4 to 11 % of a root presolve on the ten
MIPLIB 3 models. Not taken again with the change of section 15, which adds comparisons and no sweep.

**The hole of build 3, my own.** The run stopped where two ends of a column cross. Then a row that contradicts itself in the last places takes the line away
from the whole model: behind `1000 y + 0.001 z = 1000.001` with y and z fixed at 1 (missed by 2.4e-14, z's ends cross by 2.4e-11) **207 of 222 models were `.optimal` below their
optimum**, by both engines, seed 1305 among them with 4.0733 for 4.25. The 222 are the four models of items 92 and 100 and the 218 siblings whose admitted point beats the optimum. HiGHS has all 29 of them
that I asked right, at its defaults. Nothing of the lists asked for would have shown it.

M1 itself goes on past a crossing within its tolerance (`tighten`: the column takes the row's value). From build 4 on the run goes on too:
- an end that crosses the other by at most 1e-9 meets it;
- where they cross by more, the column keeps both, and a row reads it where the line lets it lie, 1e-6 beyond both;
- where a column has no value left within the line (crossed by more than 2e-6) the run is over, there is no reading, and the answer is the first search's, as before the kit.

Six ways to read a crossed column were tried offline (`authors/scratch/ends5.py`). Taking the row's value as M1 does, the other end as HiGHS does, or what lies between puts the
better point of model 980 at 1.2e-6 to 1.8e-6, beyond the line, because the contradiction of a planted model (about 1e-7) grows from row to row. The way taken leaves it at 1.3e-7 and keeps
the siblings' false points at 9.95e-4.

Test: `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers`, all 218 siblings behind that row and behind the same with its side 1e-10 less (z's ends cross by 1e-7), both
engines, 872 searches, all right. So both rules for a crossing are tested by an answer. On build 4 all 222 models behind the first row were right by both engines (`contra-c2b4.out`).

## 15. The 14 planted points that crossed the line with that change

`thePlantedPointsBeatNoAnswer` counted 935 points within the line and 65 beyond on build 3, and 921 and 79 since build 4. The 14 are seeds
180, 235, 353, 357, 411, 570, 593, 700, 709, 810, 847, 862, 881 and 885 (`authors/scratch/crossed14b.py`, which makes the 1,000 models bit for bit as the package does).

Why: none of the 14 has a point as written, and two ends cross in each, because the planted point stands at nine tenths of what the rule allows in several rows at once. Build 3 stopped at
the first crossing, in the middle of a row, where the point was 9e-8 to 8.0e-7 beyond an end. Read on, the other rows put an end 1.0e-6 to 3.5e-6 from the point in 13 of them and 2.8e-4 in 881.
All 14 are answered "infeasible" by both engines, before the kit and with it, and none is among the models whose answer moved. So the count moved and no answer did.

## 16. What had to hold

- **Both finding tests** green, unedited, on every build of this cycle.
- **The seven pins** green, unedited, on every build: `theSiblingsOfSeed1305` (2,184 of 2,184), `theSiblingsOfSeed1305InTheFacade`, `seed1305`, `theModelBesideSeed1305`,
  `seed1305IsAnsweredInEveryOrderOfItsColumns`, `aSearchThatHadNoProofHasOne` (29680), `aBoundThatDecidesInItsLastPlaceHasOneOfItsTwoOptima` (62572). By my runner also with the dual
  simplex: 2,184 of 2,184.
- **Families** (build 4 against the state before; "the same" is status, objective to the last digit, nodes and iterations):

| family | searches | the same in everything | moved |
|---|---|---|---|
| planted, every default | 2,000 | 1,942 | 58, of 30 models |
| planted, without the presolve's rules | 2,000 | 1,949 | 51, of 27 models |
| the review's own | 600 | 600 | 0 |
| healthy | 2,600 | 2,600 | 0 |
| hostile (holds the planted ones again) | 4,400 | 4,332 | 68, of 35 models |

- **Every answer that build 6 moved still moves**, to the same status and value; no other answer moves. bigside-77, which build 6 stopped at my runner's 30 s, is again as before the kit. All moved points are
  taken by the rule and by the checker, and lie within the line; `f` is `.feasible(searchExhausted)`, all others are `.optimal`:

  | model | searches | before | now | beyond an end by at most |
  |---|---|---|---|---|
  | 14 | 4 | -4.9011302 | -6.9011313 | 1e-07 |
  | 52 | 4 | f 16.42127 | 12 | 1e-07 |
  | 63 | 3 | 8.9999999, f 9 | 4.9999999 | 9e-08 |
  | 82 | 4 | 16.606091 | 8.8958178 | 1.3e-07 |
  | 85 | 2 | -13.698465 | -16.701237 | 1e-07 |
  | 141 | 4 | 8.170803 | 1.9999994 | 3.6e-07 |
  | 155 | 3 | 0.070885476 | -0.29880626 | 3.4e-07 |
  | 178 | 2 | 22.762192 | 16.890672 | 1e-07 |
  | 186 | 4 | -12.450242 | -19.272535 | 1e-07 |
  | 256 | 4 | -15.302729 | -17.931028 | 1e-07 |
  | 270 | 2 | -3.3505129 | -5.9205578 | 1e-07 |
  | 326 | 4 | -7.2397428 | -10.396154 | 9e-08 |
  | 382 | 4 | -14.204229 | -16.346011 | 1e-07 |
  | 393 | 4 | 2.2114603 | 1.9997832 | 8.8e-08 |
  | 406 | 2 | -21.422789 | -25.000002 | 1.8e-07 |
  | 499 | 4 | -11.863104 | -11.999999 | 1.8e-07 |
  | 559 | 4 | 9.1455112 | -1.6132966 | 1e-07 |
  | 657 | 2 | 21.483599 | 21.280765 | 1.7e-07 |
  | 674 | 4 | 1.2450862 | -2.1183345 | 1.1e-07 |
  | 712 | 4 | 1.2687737 | 0.99999833 | 1e-07 |
  | 729 | 4 | -28 | -32.000001 | 1e-07 |
  | 758 | 4 | 0.50412587 | -5.1125487 | 8.6e-08 |
  | 772 | 4 | -7.9161474 | -11.418112 | 1.2e-07 |
  | 778 | 3 | 10.720209 | 4.6926384 | 1e-07 |
  | 793 | 4 | -25.934901 | -31.619559 | 1e-07 |
  | 800 | 4 | -12.053699 | -22.365834 | 1.8e-07 |
  | 815 | 4 | 1.4873902 | -9.6397753 | 1e-07 |
  | 831 | 4 | 22.526084 | 19 | 9e-08 |
  | 853 | 2 | 12.618035 | 12.28962 | 6.6e-07 |
  | 940 | 4 | -57.932049 | -66.050193 | 1.5e-07 |
  | 980 | 4 | 16.434008 | 11 | 1.3e-07 |
  | hair-63 | 2 | -8.9999995 | -11 | 9e-08 |
  | hair-64 | 2 | 2.1025302 | -5.046311 | 2e-07 |
  | hair-130 | 2 | 13.291419 | -7.3752478 | 2e-07 |
  | hair-138 | 2 | -23.208403 | -25.763626 | 2e-07 |
  | hair-164 | 2 | 12.000001 | 6.0000001 | 2e-07 |

  831 is the one that beats the reference, which is wrong there (section 5).
- **The four superseded tests** are red under the narrower reading as well, all four, each with its green twin of section 5: `theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs`
  (model 52: 12.0, 1e-7 beyond), `theRowReadingOfM1IsNotReadByTheReducingRun` (4e-7 beyond; HiGHS -0.99999998 at its defaults and -0.04999998 at 1e-9, in the twin's doc), `withoutTheOptionTheEngineIsNotAsked`,
  `besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint`.
- **The other lists, by filter, on build 4**: the names of the early lists, 21 tests, red exactly those four; the neighbours, 66 tests, and the 75 Optimizer tests in 20 suites: nothing red that was not red before the first
  cycle. `theModelsListedAsFailingWithTheOptionStillFail` (F4) is red as it was before me.

## 17. The line, on both its sides

- Siblings of seed 1305 (`thePointsOfTheSiblingsLieBeyondTheLineAndBeatNoAnswer`): 1,560 have a point with x1 = 0 that the rule takes, all beyond the line, by 9.9e-4 to 0.80; 218 of them beat the optimum; every answer is exact.
- Planted models (`thePlantedPointsBeatNoAnswer`): 921 points within, 79 beyond, none better than an `.optimal` answer.
- One whole column (`aWholeNumberBesideTheEndOfItsColumn`): 0.99e-6 taken, 1.01e-6 refused, as HiGHS 1.16.1 at every one of 19 distances from 0.9e-6 to 1e-3.
- One continuous column behind a choice (`aContinuousColumnBesideItsEndBehindAChoice`): ours turns between 1.09e-6 and 1.11e-6, HiGHS between 0.99e-6 and 1.01e-6. The row beside the column may be missed by
  1e-7 as well, so the best point lies d - 1e-7 beyond the end: by the words of the decision it is within the line up to d = 1.1e-6.

**A limit, for the session to judge.** On that second model at d = 1.11e-6, 1.15e-6 and 1.2e-6 (ends 1, 20, 200, both engines) the answer has the right value, 1, but is `.feasible(stoppedBy: .searchExhausted)` with a warning;
at 1.09e-6 and below and from 1.25e-6 on it is `.optimal`. The first search alone calls it `.optimal`, and so must the state before the kit, which has no second one (by reasoning: it was not run on these models). Cause: the node engine meets the line within its own 1e-7, the point it finds lies just beyond, and the
second search leaves the leaf open. By the letter of the first brief ("changes an optimal that is right today") that is a change; no model of the families lies in that strip. Remedy, not built because the brief says "nothing else": ask the leaf's LP once more over the whole
share in the finer units of `insideUnits` and close the leaf where it has no point; about ten lines in `offerFromInside`, and the strip would shrink from about 1e-7 to about 1e-9 (an estimate).

## 18. The by-catch

`ReviewTRE01GroupLineFindingTests.noSiblingWithItsBoundInARowIsAnsweredBelowItsOptimum` (Optimizer target; primal simplex, default gap, deterministic): 2,184 answers, all `.optimal`, **230 below the optimum**. The narrower reading does not
change the count: 230 on build 6 and on builds 1 to 4 of this cycle; by my runner one and the same set of models on build 6, on builds 3 and 4, and there by the dual simplex too. They are points of the first search's own leaves, about which the line is not asked. HiGHS on those
230: 114 below at its defaults, 230 without its presolve, 0 at 1e-9. By 0.004 to 0.19; the rule takes 217 of the points, the checker all 230. Ten more answers are above the optimum, by at most 8e-5 of the value and so within the default gap.
**Not run on the checkout without the kit**, which is what the session does with it. Its header comment was corrected after build 4 (type checked).

## 19. Mutants for the session (line numbers of `kits/REP-final3`; none was built)

| | file, line | as it is | replacement |
|---|---|---|---|
| A | `RootEnds.swift` 41 | `        var sweep = (0..<problem.m).filter { hasASide[$0] }` | `        var sweep: [Int] = []` |
| B | `BranchAndBound.swift` 1296 | `            let parts = await search.reading?.openParts ?? []` | `            let parts: [[BoundChange]] = []` |
| C | `BranchAndBound.swift` 1326 | `                    && (second.nodesProcessed > 0 \|\| !RootEnds(of: problem).hold(held))` | `                    && (second.bound != nil \|\| !RootEnds(of: problem).hold(held))` |
| D | `RootEnds.swift` 114 | `                if lower[j] - upper[j] > 2 * BranchAndBoundConstants.rootEndsReach { return nil }` | `                if lower[j] > upper[j] { return nil }` |

(In C the two bars are plain `||` in the file.) What has to turn red, by reasoning, and for A and B from build 6 and the state before the kit:

- **A**, the ends taken out: the seven pins; of mine `thePointsOfTheSiblingsLieBeyondTheLineAndBeatNoAnswer`, `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers`, `thePlantedPointsBeatNoAnswer` (its count), `aWholeNumberBesideTheEndOfItsColumn`,
  `aContinuousColumnBesideItsEndBehindAChoice`, `noPointAsWrittenLiesBeyondAnEnd` (its count), `theEndsRunOnUntilNothingMoves`, `endsThatCrossLeaveTheColumnWhatIsInReachOfBoth`, `aColumnKeepsWhatLiesWithinTheLine`, `aPartIsKeptAsFarAsItReachesWithinTheLine`.
- **B**, the second search taken out: both finding tests; of mine `theSearchEndsOnTheOptimumOfItsOwnRule`, `noModelOfTheFamilyHasTwoOptima`, `everyOptimalAnswerOfTheFamilyIsTheOptimumOfTheRule`, `theWholeNumberThatTheRootPresolveTookIsLookedAt`,
  `theAnswerOfTheSecondSearchIsWhole`, `anAnswerThatTheSecondSearchLeavesOpenIsNotCalledOptimal`, `thePlantedPointsBeatNoAnswer`, `aWholeNumberBesideTheEndOfItsColumn` and `aContinuousColumnBesideItsEndBehindAChoice` (at 0.99e-6). The pins stay green.
- **C**, the correction of build 6 taken out: `RuleReadingTests.theSecondSearchLooksOnlyInThePartsItIsAskedAbout` with the primal simplex. Perhaps also `WholeRowsRepairTests.aModelWhoseIntegerRowRefusesTheWiderPointsHasItsOptimum`, red on build 5 from the same defect; with the line not established.
- **D**, not asked for, the hole of section 14: `aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers` (its second row; behind the first the ends meet before that line), `endsThatCrossLeaveTheColumnWhatIsInReachOfBoth` (1e-7 and 1.9e-6), and the count of `thePlantedPointsBeatNoAnswer` (934 and 66 by my prototype).

## 20. Lean

`lean/ClosedOnTheRule.lean` is brought up to date and **not compiled**. New since the first cycle: T4 `no_point_beyond_the_ends` and `ends_that_cross_show_no_point`; T5 `nothing_better_within_the_line`; T6 `how_far_beyond_the_end_of_a_row`; refuted, R3 `an_admitted_point_can_lie_far_beyond` and
R4 `a_point_within_the_line_can_be_none_as_written`. So: no point as written is beyond the line; where every part that was called empty has nothing within the line, or has been searched there, nothing of the rule within the line is better but by what a bound's
own sides are worth. It does not say that 1e-6 is the right line, and nothing about a point beyond it, about doubles, or about the ends of the others behind a column whose ends cross.

## 21. Which run was made on which build, and what was not checked

| build (UTC) | what | asked on it |
|---|---|---|
| 1 (18:41 to 18:47), 2 (18:53), 3 (18:56) | the five additions; 2 has no allocation in the loop, 3 corrects tests | the finding, the pins, mine, the by-catch, all families, the early lists; neighbours and Optimizer suites on 1 and 3 |
| 4 (19:12) | the hole closed: **the code of the kit** | all of that again; the four, the siblings and the variants of section 18 by both engines; the 222 contradictions; 152 searches along the line |
| 5 (19:18), granted | three numbers in a test and two comments: `REP-final2` | the finding, the pins, my 28 tests: green but for F4 |
| 6 (19:23), granted | three comments, one more case in one test: `REP-final3` | the same: green but for F4 |

Between build 4 and REP-final3 no line of code in `Sources` changes, only comments (checked by diff).

**Not checked:** no whole list on any build of this cycle (the session takes all twelve). No mutant was built. Lean not compiled. Debug builds only. The families are deterministic searches with one worker, by both simplex methods; several workers, node propagation, the
rows of `dualProofs`, the interior point method, cuts and `.reduce` were asked on build 4 of the first cycle only, without the line. No MIPLIB model's answer was compared in this cycle. `whatTheRuleCostsOnAModelOfAHundredThousandEntries`, a timing, was left out. HiGHS was asked about 29 of the 222 models behind a contradiction, for each of the two rows.

## 22. Decided alone

- The run goes on past a crossing, and how a row reads such a column (section 14); it ends at 16 sweeps and below steps of 1e-9. An end left further out lets in more points and none less.
- Where a column has no value within the line there is no reading and the first search's answer stands: by the decision no point is left to compare it with.
- "Infeasible" from before the tree is a proof where the answer in hand lies beyond the line itself.
- A computed value of a continuous column may lie beyond the line by the rule's own part for rounding (2.2e-12 of the end); a whole one may not.
- The points of the first search's own leaves are not asked about the line (section 18). It is said in the doc of `BranchAndBound`.
- `RootEnds` stands in a file of its own, so the kit has eight files and not six.
- The strip of section 17 is left as it is and reported.
- The by-catch test is in the Optimizer's target, where the siblings are.
- Two numbers that I had written into comments without computing them were wrong by a factor of 1,000, and a third was out of date after build 4; they are the reason for the sixth build.

**To apply:** copy the eight files of `kits/REP-final3`. At 19:18 UTC the checkout's `BranchAndBound.swift`, `Constants.swift` and `TreeSearch.swift` were still those of `S/base`, and the other five files do not exist there.
