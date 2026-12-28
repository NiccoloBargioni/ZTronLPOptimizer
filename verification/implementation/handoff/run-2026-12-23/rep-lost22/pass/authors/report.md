# Pass rep-lost22: healthy programs that end without an answer in the default LP solve (row 22)

Model: claude-opus-5-6. Started 07:09 UTC on 2026-12-28, hand back by 09:13 UTC. PKG = run/lane/pkg, S = run/rep-lost22.

## 0. In short

- **Source files changed**, all in `Sources/ZTronLPSimplex`, nothing public: `Simplex+ProvedAnswers.swift` (new: the two steps of the repair),
  `Simplex.swift` (377 to 381, 457 to 466 and 586 to 591: where they are asked), `Simplex+UnscaledCheck.swift` (323 and 426: the same in the second
  solve after the postsolve), `Constants.swift` (127 to 141: two constants).
- **The finding is green.** 15 of the 19 lost programs are answered (one cause, repaired); 4 are of another cause and have a bare failing test.
- Of 11,640 default solves of healthy programs 67 had no answer before and 11 have none now; the 56 new answers are the planted optima (worst
  2.8e-14 off), none of the 11,573 others is lost, and one moved, by 7.6e-16.
- Time of the default on that family +2.8 % (iterations +1.6 %), almost all of it one solve that fails before and after; the netlib fixtures: no
  iteration more. No test that was green before is red. Kit: S/kits/REP-final (4 sources, 7 test files).
- Defects met and left, with bare failing tests: section 7. Three of them are wrong answers by the letter of the rules; all are as they were before.

## 1. The 19 sorted by cause (sources as they were; S/logs/before/anatomy-*.txt, trace-*.txt, S/logs/highs-19.txt)

The brief expected "a presolved problem that needs more iterations than the plain one is allowed". It is not that: on every
one of the programs that stop at the limit the scaled run of the presolved problem ends **optimal within 7 to 27
iterations** (5372 19, 20022 23, 20374 19, 20497 26, 20895 20, 21595 12, 22424 15, 23421 23, 23774 27, 24722 18, 6121 7,
23146 16; without presolve 6224 32, 23498 25). The 50,000 iterations are those of the run that comes after it: specification v0.2 §4.2 solves the
problem again without scaling where the scaled answer misses the unscaled problem by more than the tolerance, and that run
goes in a circle until its own limit (`Simplex.iterationCap`: `maxIterations ?? max(50_000, 100 (m + n))`, so 50,000), or ends
in a failure. The scaled answer is then not returned either, because it misses by more than 10 tolerances.

| seed | method | presolved | scaled run misses by (bound / sign) | what ends the run without scaling | second solve after the postsolve | without presolve | HiGHS 1.16.1 |
|---|---|---|---|---|---|---|---|
| 5372 | dual | 18x21 | 0 / 2.1e-6 | limit (50,019 it.) | none | optimal, right | "Unbounded" (wrong, without its presolve too) |
| 20022 | dual | 19x22 | 0 / 6.1e-5 | limit | none | optimal, right | optimal, right |
| 20374 | dual | 13x20 | 10.7 / 0 | limit | none | optimal, right | "Infeasible" (wrong, without its presolve too) |
| 20497 | primal | 16x29 | 0 / 1.1e-4 | limit | none | "unbounded" that no ray proves | optimal, right |
| 20895 | primal | 16x17 | 4.5e-5 / 0 | limit | none | optimal, right | optimal, right |
| 21595 | primal | 13x15 | 3.8e-3 / 0 | limit | none | optimal, right | optimal, right |
| 22424 | dual | 14x24 | 0.105 / 0 | limit | none | optimal, right | optimal, right |
| 23421 | primal | 12x24 | 0.223 / 0 | limit | none | optimal, right | optimal, right |
| 23774 | dual | 20x32 | 4.0e-5 / 0 | limit | none | optimal, right | optimal, right |
| 24722 | dual | 17x23 | 0.068 / 0 | limit | none | optimal, right | optimal, right |
| 6121 | primal | 10x20 | 0 / 0.453 | "primal feasibility could not be maintained" | none | optimal, right | optimal, right |
| 23146 | dual | 18x27 | 0.022 / 0 | optimal, but misses by 1.5e-3: "neither ... holds" | none | optimal, right | optimal, right |
| 6541 | primal | 15x20 | in the second solve: 1.7e-5 / 0 | in the second solve: "primal feasibility ..." | 1 | optimal, right | optimal, right |
| 6224 | dual | 15x24 | in the second solve: 0 / 2.5e-5 | in the second solve: limit | 1 | limit (the same place) | optimal, right |
| 23498 | dual | 17x20 | solved again without presolve for the certificate of an "infeasible"; there 914 / 0 | there: limit | none | limit (the same place) | "Infeasible" (wrong); right without its presolve |
| 20172 | dual | 10x16 | - | - | none | "unbounded" that no ray proves | "Infeasible" (wrong); no answer without its presolve |
| 21045 | primal | 14x29 | - | - | none | "unbounded" that no ray proves | optimal, right |
| 24597 | primal | 8x18 | - | - | none | "unbounded" that no ray proves | "infeasible or unbounded" (wrong); right without its presolve |
| 24997 | primal | 12x25 | - | - | none | "unbounded" that no ray proves | optimal, right |

**Class 1, 15 of the 19** (the first 15 rows): the run without scaling of §4.2 ends without an answer and takes the scaled
one with it; 12 in the solve of the presolved problem, 3 in a solve without presolve that a later step of the solve makes.
**Class 2, 4 of the 19** (the last four): the engine calls a program with an optimum unbounded, no ray proves it, and the solve
ends in that failure, with presolve and without.

In a circle means: the same objective and the same infeasibility at every 100th iteration, often with a refactorization at
each one (S/logs/before/trace-*.txt). The run starts at the optimum of the scaled problem, leaves it for the small miss that
is left, and with one absolute tolerance for numbers of every size it does not find back.

## 2. What was tried before a source line changed (S/logs/before/candidates-*.txt, authors/scratch/ZZLost22CandidateTests.swift.txt)

At every place where a solve makes the run without scaling (1,619 places on the 5,820 programs of the brief and 6,000 fresh ones,
seeds 100,000 to 114,999 over 6 and 8 decades; both methods, presolved and not) ten other runs were asked. At 419 of the places
the run without scaling left no optimum (128 presolved, 291 not). T9 = the solve's method on the scaled problem, on from the
basis of the scaled answer, at the feasibility tolerance 1e-9; T11 = the same at 1e-11; O = the other method from the start;
OE = the other method, scaled by equilibration alone. "Proved" = `Simplex.holdsByTheCheck`: the checker's rule accepts the point
and the duals put a floor under the objective within 1e-6 of it.

| taken | presolved, of 128 | not presolved, of 291 | wrong |
|---|---|---|---|
| T9, proved | 74 | | 0 |
| then T11, proved | 27 more | | 0 |
| then O, proved | 18 more | | 0 |
| then OE, proved | 2 more, 121 in all | 240 in all | 0 |
| the same four, "clean" by the measure too | 122 | 280 | 0 here; one of 1,200 at the places that have an answer today is 3.7e-6 off |

So only proved answers are taken. An answer that is optimal by the engine's word alone is off by up to 1.2e-4 at some of the places.
The scaled answer itself (kept where it is proved) would give none on presolved problems and one on the others: left out.

## 3. The repair (source files changed, and why each)

All in `Sources/ZTronLPSimplex`; nothing public is added, renamed or removed; nothing in `ZTronLPBranchAndBound`.

- **`Simplex+ProvedAnswers.swift` (new).** Two steps, each asked only where a solve has no answer (`leavesNoAnswer`: a numerical
  failure, or the iteration limit that a solve has where the caller names none).
  1. *The further runs* (`secondRunOrProvedAnswer`, `provedAnswer`, `furtherRuns`, `isProved`): where the run without scaling of §4.2
     left no answer, the scaled problem is solved again, by the solve's method from the basis of the scaled answer at 1e-9 and then
     at 1e-11, then by the other method from the start, then by it under the other scaling. The first optimum that the checker
     accepts and whose own duals prove its objective is the answer. Nothing else is taken: no unproved optimum, no claim.
     Each run has at most 3 times the iterations of the scaled run, and 500 if that is more. Not asked where the run without scaling
     of a *presolved* problem ended in "an unbounded ray could not be verified": that has a step of its own since item 84 (the problem as
     given is solved again without presolve, `unverifiedReducedRay`), and it is left to it (build 6; the build before took a further run
     there, on seed 1422 dual, and turned `aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer(s:)` red, which asks for that step's warning).
  2. *The solve without presolve, asked last* (`orWithoutPresolve`): where a presolved solve still has no answer after every step it
     has, the problem as given is solved without presolve, from the caller's own start and under the same deadline, and its
     optimum is the answer, by the rules of that solve. A claim of that run is not taken. Not asked under the `.presolve` audit.
- **`Simplex.swift`**: the call after the scaled run goes to `secondRunOrProvedAnswer`; both ends of a solve go through
  `orWithoutPresolve`, after `unlessItFallsForEver`.
- **`Simplex+UnscaledCheck.swift`**: the same call for the second solve after the postsolve (`certifiedAfterPostsolve`), and its comment.
- **`Constants.swift`**: `furtherRunTolerances` (1e-9, 1e-11) and `furtherRunFactor` (3).

What the presolved problem needs is not more iterations but a smaller tolerance where it is well scaled. Of the 121 presolved places of
section 2 that get a proved answer, 74 get it at 1e-9 after a median of 2.5 pivots more (63 at most), 27 at 1e-11 after 6, 18 by the
other method after 20 and 2 by the other scaling after 26; the median place takes 4 iterations in all. No limit is raised.

Mathematics: no new claim. An answer of a further run rests on `a_floor_close_to_the_objective_proves_it`
(`verification/lean/CarriedMiss.lean`) and weak duality, both in the repository; the table of §4.2 is not changed, so
`b2_optimal_is_clean_or_near` and `b3_far_first_never_returned` (`UnscaledResolve.lean`) stay true of it. No Lean file was written.

The steps at the end of a solve (items 107, 112, 115, 116, 117) are kept, in their order. What they see: at the places where they had a
failure before, a proved optimum. The last step comes after all of them, and the solve that it makes goes through all of them itself.

## 4. The tests

`Tests/ZTronLPSimplexTests/ProvedAnswersTests.swift` (13 tests, green) and `LostAnswersFindingTests.swift` (5 bare failing tests, red on
purpose). The finding's own test is not edited and is green.

Five older test files pin counts of answers that a repair of lost answers moves. The rules ask for them to be read again with the old value
in the comment. No test was dropped; in each case the number moved because an answer came where a failure was (section 6
names the programs), and two counts of answers whose point is beyond the checker's limit, each with its warning, are higher by one new answer
(117 to 118, 21 to 22): `GivenUpSlackTests` (`noPlantedProblemIsAskedAgainForItsForcingRows`), `WithinTheCheckTests`
(`theWidePlantedModelsKeepTheirOptima`, `theModelsWhoseTermsCancelKeepTheirOptima`), `BeyondTheCheckSwitchSimplexTests`
(`onlyTheWordDiffersAndOnlyBeyondTheCheck`), `NearMultipleMeasureNoteTests` (`whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules`) and
`DefaultLeavesNearMultiplesTests` (`onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve`).

## 5. The counts of "What must not move"

23,280 solves: 5,820 healthy programs with a planted optimum (the 4,020 of the finding and the 1,800 of item 95), both methods, default and
without presolve, one by one (S/logs/before/baseline-*.txt, S/logs/after/baseline-*.txt, S/logs/compare-baseline.txt; debug build).

| | without an answer before | with the kit |
|---|---|---|
| the finding's count (4,020, even seeds dual, odd ones primal, default) | 19 | 4 (20172, 21045, 24597, 24997: class 2) |
| default, 4,020 programs, dual / primal | 22 / 18 | 2 / 4 |
| default, 1,800 programs, dual / primal | 16 / 11 | 3 / 2 |
| without presolve, 4,020 programs, dual / primal | 68 / 41 | 23 / 22 |
| without presolve, 1,800 programs, dual / primal | 52 / 29 | 25 / 12 |
| all | 257 | 93 |

- These are the counts of build 5. The 11,640 default solves were taken again with the sources as they are handed in (build 6;
  S/logs/final/baseline-*.txt, S/logs/compare-final.txt): one solve is different from build 5, 1422 dual, which is again what it was before the
  pass, to the bit. The solves without presolve were not taken again: the change of build 6 is asked of presolved problems only.
- Of the 23,023 solves that were "optimal" before, 23,022 are the same to the bit (status, objective, counts, point, duals) and one moved, by
  7.6e-16 relative (6541 dual: its second solve has an answer now, and it is the one returned). None is lost.
- 164 answers are new, 56 of them default solves. Every one was checked against its planted optimum: the worst is 6.1e-10 off, of the
  default ones 2.8e-14. 156 come from the further runs, 8 from the solve without presolve.
- No default solve is left without an answer where the solve without presolve has one (46 before).
- The points of the 56 new default answers (S/logs/probe-8-new-answers-56.log, S/logs/probe-8-new-answers.log): 45 are within the checker's limit with the
  rows added up exactly. 11 miss a row by more, 3 to 34,280 times the limit, and each of these answers has the package's warning that says so: 647, 6224,
  21699 dual, 548, 3166, 4271, 20497, 20895, 23421, 24098, 24998 primal. Each miss is 0.15 to 2.7 last places of the row's largest term (5e10 to 3e14,
  beside a side of 0 in nine of them), so it is the rounding of the row; added up in doubles 7 of the 11 miss nothing.
- Default solves left without: 548, 973, 4222, 20172, 20497 dual; 973, 3372, 5748 (called infeasible), 21045, 24597, 24997 primal. All but 548 and
  5748 end in the "unbounded" that no ray proves (class 2).
- Time (load 4.3 to 10 before, 4.3 to 10.4 after, 8 processors): default 1,500 s to 1,543 s (+2.8 %), 39 of the 43 s in one solve (548 dual,
  which has no answer before or after and now also tries the solve without presolve, 50,000 iterations); iterations 3,488,525 to
  3,545,185. The default solves answered before and now: 597 s to 592 s, 1,517,466 to 1,517,484 iterations. Without presolve 4,197 s to 4,258 s.
  The default solves of build 6 took 1,379 s at a load of 5.5 to 7, with 3,545,168 iterations (+1.62 %).
- netlib (13 models of the fixtures, both methods, with presolve and without): 52 solves the same to the bit (S/logs/before/netlib.txt,
  S/logs/after/netlib.txt). None of them makes the run without scaling.

## 6. The lists

The brief's filter, simplex target only, before (S/logs/filter-before.log, 207 tests) and with the kit (S/logs/filter-final.log, 208 tests):
25 red names each. Gone: `aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms(s:method:)`, the finding, green now. New:
`aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves(s:method:)`, this pass's bare failing test of class 2.

The whole simplex target (S/logs/whole-Simplex-final.log, 1,089 tests) against the list of the session of 06:26 to 06:54 UTC: 102 red names
against 99. Gone: the finding. New: the first four bare failing tests of section 7 and no other (the
fifth was written after that list; it is in S/logs/kit-tests-final.log). The interior point's target
(S/logs/whole-InteriorPoint-final.log): the same 17 names. So no test that was green before is red now.
The branch-and-bound target in its six parts, on the kit (S/logs/whole-bb<k>-after.log), against the lists of the session:
    bb1:  Test run with 791 tests in 59 suites failed after 71.677 seconds with 154 issues. | red names 114 [08:32:32; 10.01 7.78 7.37]
    gone: | new:
    bb2:  Test run with 447 tests in 49 suites failed after 172.291 seconds with 130 issues. | red names 70 [08:35:27; 10.33 9.21 8.06]
    gone: aDeadlineReturnsTheCandidatesFoundSoFar() theObservedEngineIsTheSearchOfSimplexItself(_:) | new:
    bb3:  Test run with 298 tests in 49 suites failed after 34.704 seconds with 225 issues (including 16 known issues). | red names 36 [08:36:04; 10.78 9.49 8.21]
    gone: | new:
    bb4:  Test run with 107 tests in 25 suites failed after 77.860 seconds with 39 issues. | red names 32 [08:37:24; 8.12 9.22 8.24]
    gone: | new:
    bb5:  Test run with 306 tests in 65 suites failed after 73.409 seconds with 104 issues. | red names 55 [08:38:40; 7.97 9.08 8.28]
    gone: | new:
    bb6:  Test run with 57 tests in 14 suites failed after 3.570 seconds with 36 issues. | red names 6 [08:38:46; 7.81 9.03 8.26]
    gone: | new:
No name is new. The two that are gone are on the start message's list of names that flip with the clock or the load.
The integration target with the corpus tests (S/logs/whole-Integration-final.log): Integration:  Test run with 50 tests in 12 suites passed after 184.868 seconds with 2 known issues. | red names 0 [08:43:16; 11.33 9.72 8.69] gone: | new:

The pinned counts that moved, and why each is a lost answer that came back:

| test | before | now | the answers that are new |
|---|---|---|---|
| `theWidePlantedModelsKeepTheirOptima` (optimal by slice) | 253, 254, 254, 255, 254, 239, 239, 238 | 255, 255, 255, 255, 255, 239, 239, 240 | 17, 1021; 647; 2274; 3324; 395, 3197 (planted optimum, worst 2.8e-14 off) |
| `noPlantedProblemIsAskedAgainForItsForcingRows` (optimal after a second solve, by slice) | 32, 34, 34, 24, 27, 19, 22, 26 | 34, 35, 35, 24, 28, 19, 22, 28 | the same seven |
| `whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules` (optimal of 255, three ways) | 253, 253, 250 | 255, 255, 255 | 17, 1021; without presolve 21, 1016, 1421, 2222, 3021 |
| `theModelsWhoseTermsCancelKeepTheirOptima` (optimal: dual, primal, mixed dual, mixed primal) | 499, 498, 299, 297 | 500, 499, 299, 298 | 473 dual, 66 primal, mixed 58 primal |
| `onlyTheWordDiffersAndOnlyBeyondTheCheck` (optimal, renamed) | 499, 117; 498, 118 | 500, 118; 499, 118 | 473 dual, 66 primal |
| `onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve` (without an answer behind `.acceptedInsideRange`) | 11, 10 | 6, 6 | 3, 43, 68, 210, 242 dual; 3, 43, 210, 242 primal |

The last three rows solve by solve, before (the proof run's build) and with the kit: 5,600 solves (S/logs/families-before, S/logs/families-after,
S/logs/compare-families.txt). The 5,524 that were optimal before have the same objective and the same miss to the bit, none is lost, 14 are new:
473 dual and 66 primal by the default, mixed 58 primal by the default, the latter two without presolve too, and 9 behind the option
`.acceptedInsideRange`. Checked: 473 is the answer of the other method and of the solve without presolve to the bit (-178.7380338; HiGHS
-178.7380326), 66 that of the dual method to the bit (407.0806246; HiGHS 407.0806225), mixed 58 is 90.6961430 against 90.6961694 of HiGHS, 2.9e-7 off. The
nine behind the option are to the bit what the default and the solve without presolve answered before; HiGHS is no reference on those (it
calls all five infeasible with its presolve, although each is written around a point that it has).

## 7. Defects met that are not repaired (each a bare failing test in `LostAnswersFindingTests.swift`; red in S/logs/kit-tests-final.log)

1. `aHealthyProgramIsNotCalledInfeasible`: seed 5748 by the primal method, everything else at its default, and seed 24773 by the dual
   method without presolve end "infeasible" although both have an optimum (planted; HiGHS finds the one of 24773 without its
   presolve, says "Infeasible" with it, and ends in "Solve error" on 5748). The scaled run had the optimum; the run without scaling after
   it lost the way and claims it with a certificate that passes the check. A wrong answer returned as right in the default solve by
   the primal method: **critical by the letter of the rules**, 1 of 11,640 default solves, 1 of 11,640 without presolve. It was so
   before this pass and is the same with the kit.
2. `anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows`: seed 110,648 by the primal method ends "optimal" with an objective
   that is 3.7e-6 off (HiGHS has the planted one). The scaled answer was right to 1e-12. **Critical by the letter, small.** The same before.
3. `aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves` (21045, 24997 primal): class 2 of section 1. In all four programs of the class
   the run stands at the planted optimum when it claims "unbounded" (the same objective to 14 digits, no bound missed): a reduced cost
   of 4.8e-7 to 1.2e-3 has the wrong sign, the rounding of costs of 1e12 to 1e14, and the column it lets in is stopped by nothing. High.
   A repair could ask there whether the point at hand is proved (`holdsByTheCheck`).
4. `theRunWithoutScalingDoesNotGoInACircleToItsLimit` (21520 primal): 50,010 iterations for a program of some 20 rows, now with an answer at the
   end. Medium. See section 8.
5. `anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo`: problem 58 of the mixed family of `CancellingRows` ends "optimal" at -63.934 by the
   default solve, at a point that misses a row by 89,545 times what the checker allows, with the warning that says so. The optimum is 90.69614
   (HiGHS 90.69617). **Critical by the letter, but with its warning**: one of the 64 of that family that `theModelsWhoseTermsCancelKeepTheirOptima`
   counts as beyond the limit. The same before; seen because the primal method, which was lost on it, answers it now.

`InteriorPoint.swift` 686 (the crossover) calls `secondRun` too and can lose an answer in the same way. Not measured, not changed: outside the brief.

## 8. A proposal that is not in the kit

215 of the 23,280 solves take more than 5,000 iterations, and nine tenths of the time of all. A first leg of the run without scaling of
max(500, the scaled run's iterations), then the further runs, then the full run as today would save most of it: of the 212 places that have
an answer today after more than 500 iterations the further runs prove 191, worst 1.1e-11 off. It changes the way to answers
that are right today, so it is left to the owner.

## 9. Decisions taken alone

- Only proved optima of a further run are taken (section 2). An optimum that is clean by the measure and not proved would bring back 41
  more places in the data and none wrong there, but one such answer elsewhere is 3.7e-6 off.
- The optimum of the last solve without presolve is taken by the rules of that solve, not by the proof: with the proof asked, 3 of the 46
  programs that it answers right stay lost (2542, 21699, 1021), of 21699 because the last places of a row are worth more than the
  checker's limit. In 11,640 solves without presolve none was optimal and off by more than 1e-6.
- A solve that fails costs more now: after its failure it is made once more without presolve. In the family that is one solve of 0.004 s that takes
  39 s in a debug build (548 dual); a caller's deadline and iteration limit hold for it. The factor 3 bounds each further run by the scaled run.
- The counts of five older tests were read again (section 4), and the fifth bare failing test is about a family outside the brief (section 7).
- The class of the first run that fails on the presolved problem (section 1 has none of the finding's 19 in it) is answered by that last
  step only: no other method is asked on the presolved problem.

## 10. PROOF

1. *Red before, green after, by the same test.* `aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms(s:method:)`: red in
   S/logs/filter-before.log (the sources of S/base), green in S/logs/kit-tests-final.log (the kit). Its file is not edited.
2. *The fix taken out again* (S/logs/mutants/fix-out.log; `Simplex.swift` and `Simplex+UnscaledCheck.swift` as S/base has them, the new file left
   in, so that the tests that call it compile): 8 names are red: the finding's test, `aHealthyAnswerIsNotLostToTheRunWithoutScaling(s:method:)`,
   `aProgramThatTheSolveWithoutPresolveAnswersIsAnswered(s:method:)` and five of the six re-read pins (the sixth asks for "at most" and stays green).
   The other tests of `ProvedAnswersTests` stay green there, for they ask the new functions themselves; each of them is red under a mutant of
   point 3 (`anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s:method:)`, the healthy input, is green with the fix out by nature).
3. *Each guard taken out on the real source file* (S/authors/mutants/<name>/, the names in S/authors/mutants/prove-names.zsh, the logs in
   S/logs/mutants/):
   - `unproved`: red `aProgramThatTheSolveWithoutPresolveAnswersIsAnswered(s:method:)`, `anOptimumThatNoDualsProveIsNotTaken(s:method:presolved:)`, `whatStopsTheSolveStopsTheFurtherRunsAndEachHasItsLimit()`, `whatTheFurtherRunsProveIsTheOptimumOnASeededFamily()`
   - `status`: red `aRunWithoutAnOptimumHasNoneThatIsProved()`, `whatStopsTheSolveStopsTheFurtherRunsAndEachHasItsLimit()`, `whatTheFurtherRunsProveIsTheOptimumOnASeededFamily()`
   - `claim-of-run`: red `onlyALostAnswerIsAskedForAgain()`, `onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s:method:)`
   - `answer-of-run`: red `anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s:method:)`, `onlyALostAnswerIsAskedForAgain()`
   - `limit-of-run`: red `theCallersOwnIterationLimitEndsTheSolve()`
   - `limit-of-solve`: red `onlyALostAnswerIsAskedForWithoutPresolve()`, `theCallersOwnIterationLimitEndsTheSolve()`
   - `scale-factors`: red `aProblemWithScaleFactorsOfItsOwnIsLeftAlone()`
   - `claim-without-presolve`: red `onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s:method:)`
   - `audit`: red `onlyALostAnswerIsAskedForWithoutPresolve()`
   - `claim-of-solve`: red `onlyALostAnswerIsAskedForWithoutPresolve()`
   - `own-step`: red `anUnprovedClaimOfThePresolvedProblemIsLeftToItsOwnStep()`
4. *Nothing else moved*: section 6.
5. *The family stays in the suite*: `whatTheFurtherRunsProveIsTheOptimumOnASeededFamily()` (143 places, 133 proved, the worst 1.14e-11 off), and the
   re-read counts of section 4 (1,995 wide planted programs, 1,600 with cancelling terms, 400 with near multiples).
6. After the mutants the kit's files are back in PKG (`cmp`, no difference), built (S/logs/build-last.log) and tested (S/logs/kit-tests-final.log). The
   whole lists were taken on the same sources; after them one comment of `ProvedAnswersTests.swift` was changed, and built and tested again.

Builds: 6 of my own (one over the brief's 5: build 6 is the change of section 3 for seed 1422, which the whole list of build 5 showed), one for
each of the 12 mutants, one of the kit's files after each round of them, and four of a diagnostic beside the finished kit (the points of the new
answers, section 5), each followed by one of the kit alone. All incremental: 4 to 30 s, the first with the new file 79 s.

## 11. Not checked

- The targets Core, Optimizer, CPSAT, the list "pins" and the small ones; release builds; large models (the largest of the netlib fixtures is
  what was run).
- The crossover of the interior point (`InteriorPoint.swift` 686), which calls `secondRun` and can lose an answer in the same way.
- The solves without presolve on the sources of build 6 (they are those of build 5: the change is asked of presolved problems only).
- The proof of a further run is exact mathematics over the rationals; that the doubles of `holdsByTheCheck` bound what they claim is the
  state of the package, not looked at again.

## 12. Text for the specification (not written there by this pass)

To §4.2, after the table of `resolved`: "Where the run without scaling leaves no answer (a numerical failure, or the iteration limit that a solve
has where the caller names none), the scaled problem is solved again: by the solve's method from the basis of the scaled answer at the feasibility
tolerances 1e-9 and 1e-11, by the other method from the start, and by the other method under the other scaling. The first optimum whose point the
checker accepts and whose own duals prove its objective to 1e-6 is the answer. No unproved optimum and no claim of these runs is taken; each has at
most 3 times the iterations of the scaled run, or 500. On a presolved problem an 'unbounded' that no ray proves keeps the step it has."

To §13.17, item 117 part (e): "A presolved solve that still has no answer after every step of its end is made once more without presolve, and an
optimum of that solve is the answer; a claim of it is not."
