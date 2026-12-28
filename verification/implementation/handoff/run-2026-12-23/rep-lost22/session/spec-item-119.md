119. **Healthy programs that ended without an answer in the default LP solve (the finding of
    item 117 (e), row 22 of the open high findings): the largest class repaired and proven.
    Where the run without scaling of §4.2 leaves no answer, the scaled problem is solved
    again and an optimum that its own duals prove is taken; a presolved solve that still has
    no answer is made once more without presolve** (pass `rep-lost22`, brief
    `rep-lost22.md`; Opus 5.6 at max effort, 07:09 to 08:54 UTC on 2026-12-28; its kit, 11
    files, 4 of them sources, is kept in `rep-lost22/pass/kits/REP-final/`; proven by the
    session 08:58 to 10:32 UTC, in the checkout since 10:34 UTC on 2026-12-28; papers
    `handoff/run-2026-12-23/rep-lost22/`; no Lean file, for no new mathematics is claimed).

    (a) **What was wrong.** The finding is
    `SecondSolveLostAnswerFindingTests/aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms`:
    of 4,020 healthy programs with a planted optimum over 4 to 8 decades, 19 ended without
    an answer in the default solve (even seeds by the dual method, odd ones by the primal),
    none with a wrong one. The brief expected a presolved problem that needs more iterations
    than the plain one is allowed. It is not that. The pass sorted the 19 by cause before it
    changed a line. Class 1, 15 programs: the scaled run ends optimal within 7 to 27
    iterations, its answer misses the problem before scaling by more than the tolerance, and
    the run without scaling that §4.2 makes after it leaves that optimum and goes in a
    circle to its limit of 50,000 iterations (the same objective and the same infeasibility
    at every 100th iteration), or ends in a numerical failure; the scaled answer misses by
    more than ten tolerances, so the table returns the failure and the answer is lost with
    it. On 12 of the 15 this happens in the solve of the presolved problem, on 3 (6541,
    6224, 23498) in a solve without presolve that a later step of the solve makes. Class 2,
    4 programs (20172 by the dual method; 21045, 24597, 24997 by the primal): the engine
    stands at the planted optimum and calls the program unbounded, because a reduced cost
    has the wrong sign by 4.8e-7 to 1.2e-3, the rounding of costs of 1e12 to 1e14; no ray
    proves the claim and the solve ends in that failure, with presolve and without. The
    counts of this item are the pass's unless it says that the session took them.

    (b) **What was built.** Sources, all in `Sources/ZTronLPSimplex/`, nothing public added,
    renamed or removed, nothing in the search. `Simplex+ProvedAnswers.swift` (new) has two
    steps, and each is asked only where a solve has no answer (`leavesNoAnswer`: a numerical
    failure, or the iteration limit that a solve has where the caller names none; an
    optimum, a claim, a cutoff, a stop and a limit of `maxIterations` are left as they are).
    Step 1, the further runs (`secondRunOrProvedAnswer`, `provedAnswer`, `furtherRuns`,
    `isProved`): where what the table of §4.2 returns is no answer, the scaled problem is
    solved again, by the solve's method from the basis of the scaled answer at the
    feasibility tolerance 1e-9 and then at 1e-11 (`furtherRunTolerances`), then by the other
    method from the start, then by the other method under the other scaling. The first of
    these runs that ends optimal at a point that the checker of §13.4 accepts on the problem
    before scaling and whose own duals put a floor under its objective within 1e-6 of it
    (`holdsByTheCheck`, the rule of item 95; `a_floor_close_to_the_objective_proves_it` in
    `verification/lean/CarriedMiss.lean`) is the answer, with a warning that names the run.
    No optimum without that proof is taken and no claim of such a run. Where none is proved
    the solve ends as before, with a warning. Each run has at most `furtherRunFactor` = 3
    times the iterations of the scaled run, or 500 if that is more, and is under the gate of
    the solve. A problem that arrived with scale factors is left alone, as by the table. On
    a presolved problem an "unbounded" that no ray proves keeps the step that it has since
    item 84 (the problem as given is solved without presolve) and is not asked. Step 2
    (`orWithoutPresolve`), after every other step of the end of a solve: a presolved solve
    that still has no answer is made once more without presolve, from the caller's own start
    and under the same deadline, and an optimum of that solve is the answer, by the rules of
    that solve; a claim of it is not taken, and where it has no optimum the solve ends as it
    did before it, with a warning. It is not asked under the `.presolve` audit, whose
    failure names a step and is what the caller asked for, nor of a problem that no presolve
    changed. `Simplex.swift` asks step 1 after the scaled run and step 2 at both ends of a
    solve, after `unlessItFallsForEver`; `Simplex+UnscaledCheck.swift` asks step 1 in the
    second solve after the postsolve; `Constants.swift` has the two constants. The table of
    §4.2 is not changed, so its theorems stay true of it. What the presolved problem needs
    is not more iterations but a smaller tolerance where it is well scaled: no limit is
    raised. Tests: `ProvedAnswersTests.swift` (13 tests: the 15 programs of class 1 and
    eight that step 2 answers by whole solves, a seeded family of 143 places of which the
    further runs prove 133 with the worst 1.14e-11 off, and one test for each guard) and
    `LostAnswersFindingTests.swift` (five bare failing tests, red on purpose: (e)). The
    finding's own test is not edited and is green. Six pinned counts in five older test
    files were read again, the old values kept in their comments, each because an answer
    came where a failure was: `noPlantedProblemIsAskedAgainForItsForcingRows`,
    `theWidePlantedModelsKeepTheirOptima`, `theModelsWhoseTermsCancelKeepTheirOptima`,
    `onlyTheWordDiffersAndOnlyBeyondTheCheck`,
    `whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules`,
    `onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve`. Measured by the pass
    before a source line changed, at the 419 places of 11,820 seeded programs where the run
    without scaling left no optimum (128 presolved, 291 not): the four runs prove an answer
    at 121 of the presolved places (74 at 1e-9, 27 more at 1e-11, 18 by the other method, 2
    under the other scaling) and at 240 of the others, none wrong; an optimum taken on the
    engine's word alone is off by up to 1.2e-4 at some of the places. Measured with the kit
    on 23,280 solves (5,820 healthy programs, the 4,020 of the finding and the 1,800 of item
    95, both methods, default and without presolve, debug build): of the 11,640 default
    solves 67 had no answer and 11 have none; the finding's count goes from 19 to 4, the
    four of class 2; the 56 new answers are within 2.8e-14 of their planted optimum; of the
    11,573 others none is lost and one moved, by 7.6e-16 (6541 by the dual method, whose
    second solve has an answer now). Without presolve 190 solves had no answer and 82 have
    none, the worst new answer 6.1e-10 off, none lost or moved (taken one build earlier; the
    change after it is asked of presolved problems only). No default solve is left without
    an answer where the solve without presolve has one (46 before). Of the 164 new answers
    156 come from the further runs and 8 from the solve without presolve. 11 of the 56 new
    default answers miss a row by more than the checker allows, by 0.15 to 2.7 last places
    of the row's largest term (5e10 to 3e14, beside a side of 0 in nine of them), and each
    carries the package's warning that says so; added up in doubles 7 of the 11 miss
    nothing. On three families that the pins count (5,600 solves) the 5,524 answers of
    before are the same to the bit and 14 are new. Time of the default solves on the family:
    1,500 s to 1,543 s (+2.8 %), 39 of the 43 s in one solve (548 by the dual method, which
    fails before and after and now tries the solve without presolve too); iterations +1.6 %.
    The 13 netlib models of the fixtures, both methods, with presolve and without: 52 solves
    the same to the bit; none of them makes the run without scaling.

    (c) **What the session's audit looked for.** Every changed source line, the tests and
    the diff of each mutant were read. A solve that has an answer or a claim is not touched:
    both steps return what they are handed unless `leavesNoAnswer` says otherwise, and a
    limit that the caller set is the caller's. The solves that `solveReduced` makes again
    from within (the certificate of a mapped claim, a point that presolve could not write, a
    refused record of presolve, an unverified ray) return early and do not reach step 2, and
    the identity presolve ends it, so step 2 is asked at most once. Nothing was found wrong,
    and the kit brings no finding of its own. Two guards have no mutant, and no answer rests
    on either: `!pre.isIdentityMapping` in step 2, which ends a recursion, and the limit of
    a further run, which bounds time and has a test
    (`whatStopsTheSolveStopsTheFurtherRunsAndEachHasItsLimit`).

    (d) **Proven by the session.** `prove-kit.sh` with `rep-lost22/session/prove.cfg`, 08:58
    to 10:32 UTC, in the lane, which differs from the checkout in the kit's files and in no
    other; logs and lists in `rep-lost22/prove/`. The filter is the brief's with the suites
    of the kit's two new test files and of the five files with pins, asked of every test
    target. 1. Thirteen mutants, each the kit with one line of a source changed (`fix-out`:
    the two files that ask the steps, as they were before the kit), each built without a
    warning in the kit's files; under each one every test that it owes is red, and with the
    kit each of those is green. `fix-out`: `aHealthyAnswerIsNotLostToTheRunWithoutScaling`,
    the finding's own test and `aProgramThatTheSolveWithoutPresolveAnswersIsAnswered`, and
    with them five of the six pins; the sixth,
    `noPlantedProblemIsAskedAgainForItsForcingRows`, is an upper limit and is green both
    ways. `unproved` (`isProved` returns true without `holdsByTheCheck`):
    `anOptimumThatNoDualsProveIsNotTaken`, and 11 more names. `status` (`isProved` does not
    ask for an optimum): `aRunWithoutAnOptimumHasNoneThatIsProved`, and 3 more.
    `answer-of-run` (an optimum of the run without scaling counts as no answer):
    `anAnswerOfTheRunWithoutScalingIsLeftAsItIs` and `onlyALostAnswerIsAskedForAgain`, and 5
    more. `claim-of-run` (a claim of that run counts as no answer):
    `onlyALostAnswerIsAskedForAgain`, and 5 more. `limit-of-run` and `limit-of-solve` (the
    caller's own iteration limit counts as no answer, of a run and of a solve):
    `theCallersOwnIterationLimitEndsTheSolve`, and under the second
    `onlyALostAnswerIsAskedForWithoutPresolve` too. `scale-factors` (a problem with scale
    factors of its own is asked): `aProblemWithScaleFactorsOfItsOwnIsLeftAlone`.
    `claim-without-presolve` (whatever the solve without presolve ends with is taken):
    `onlyAnOptimumOfTheSolveWithoutPresolveIsTaken`. `audit` (step 2 is asked under the
    `.presolve` audit): `onlyALostAnswerIsAskedForWithoutPresolve`, and
    `theReplayNamesTheFaultyStep`. `claim-of-solve` (every end of a solve that is no failure
    counts as no answer): `onlyALostAnswerIsAskedForWithoutPresolve`, and 26 more names.
    `own-step` (the guard for the step of item 84 taken out) and `A`, the session's (the
    call after the scaled run says that the problem is not presolved):
    `anUnprovedClaimOfThePresolvedProblemIsLeftToItsOwnStep`, and
    `aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer` under both. Three of the mutants
    turn a finding's test of (e) green, because they take another answer there
    (`answer-of-run` and `claim-of-solve` the test of (e) 2, `claim-of-run` the test of (e)
    1); nothing is claimed from that. 2. The kit's filter: 58 names red, none beyond the
    names that were red before or are red on purpose; `ProvedAnswersTests` is green, the
    finding's own test is green and the six pins are green. 3. The whole lists of every
    target against the lists of before (`rep-cuts/prove/`, 06:26 to 06:54 UTC): Simplex 99
    names to 103, gone the finding, new the five bare tests of (e) and nothing else (the
    pass's own list has 102, for its fifth test was written after it); Core 123,
    InteriorPoint 17, Optimizer 17, CPSAT 3, pins 1 and Numerics 27, the same names;
    Integration, Conditioning, Liveness and TestSupport none; branch and bound 315 to 314,
    gone two known flippers (`aDeadlineReturnsTheCandidatesFoundSoFar`,
    `theObservedEngineIsTheSearchOfSimplexItself`), new
    `theSearchForAPointFindsThePointOfParityModels`, ten searches under a time limit of 10 s
    each, red in the lists of two earlier kits (`rep-limit3f`, `rep-row16`), green in the
    list of before, and green asked alone, in 0.007 s: a flipper under the load of a whole
    list. The session did not take the pass's counts of (b) again. Applied with
    `apply-kit.sh`, 10:33 to 10:43 UTC: 11 files, none deleted; Sources and Tests of the
    checkout are those of the lane, file for file; the checkout builds and the release
    runner builds; the filter in the checkout has the lane's 58 red names and no other; the
    integration target has the three names of the runner's tests that are red in the
    checkout only, the same as at the applies of items 117 and 118
    (`anUnsetVariableLeavesTheInitializersDefault`, `columnIsTheDefaultReading`,
    `strategiesWithoutCutsCarryNoCutsField`; the lane's runner is not rebuilt by a proof, so
    the lane's list does not show them); the lint of the sources has 91 lines before and
    after.

    (e) **Met on the way and not repaired; each has a red test in
    `LostAnswersFindingTests.swift` and all are the same before the kit.** 1.
    `aHealthyProgramIsNotCalledInfeasible`: seed 5748 by the primal method with everything
    else at its default, and seed 24773 by the dual method without presolve, end
    "infeasible" although both have their planted optimum. The scaled run had the optimum;
    the run without scaling after it lost the way and claims "infeasible" with a certificate
    that passes the check, and the table takes such a claim over the answer. A wrong answer
    returned as right, critical by the letter of the rules; 1 of 11,640 default solves and 1
    of 11,640 without presolve. Row 23 of the open high findings. 2.
    `anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows`: seed 110,648 by the
    primal method ends "optimal" 3.7e-6 off, where the scaled answer was right to 1e-12; the
    run without scaling ends at another point that holds by the measure, and nothing asks
    whether its duals prove it. Critical by the letter and small. Row 24. 3.
    `aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves` (21045 and 24997 by the
    primal method): class 2 of (a), high, what is left of row 22. The other method, from the
    start and at the same tolerances, ends at the optimum of the presolved problem in 18 and
    19 iterations and its duals prove it; a repair could ask there whether the point at hand
    is proved. 4. `theRunWithoutScalingDoesNotGoInACircleToItsLimit` (21520 by the primal
    method): 50,010 iterations for a program of some 20 rows, with an answer at the end now.
    Medium. 215 of the 23,280 solves take more than 5,000 iterations, and nine tenths of the
    time of all. 5. `anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo`: problem 58 of
    the mixed family of `CancellingRows` ends "optimal" at -63.934 by the default solve, at
    a point that misses a row by 89,545 times what the checker allows, with the warning that
    says so; the optimum is 90.69614 (HiGHS 1.16.1: 90.69617). One of the 64 answers of that
    family that `theModelsWhoseTermsCancelKeepTheirOptima` counts as beyond the limit; seen
    because the primal method, which was lost on it, answers it right now. Critical by the
    letter, with its warning. Row 25. The session did not take these again beyond seeing the
    five tests red in its own lists.

    (f) **Left as it is, and decided without the owner.** 1. Step 2 does not ask for the
    proof: an optimum of the solve without presolve is taken by that solve's own rules, as a
    caller who turns the presolve off gets it. With the proof asked, 3 of the 46 programs
    that it answers right stay lost (2542, 21699, 1021); in 11,640 solves without presolve
    none was optimal and off by more than 1e-6. The pass's decision, kept by the session. 2.
    Only proved optima of a further run are taken. One that is clean by the measure and not
    proved would bring back 41 more places and none wrong there, but one such answer
    elsewhere is 3.7e-6 off ((e) 2). 3. A solve that fails costs more: after its failure it
    is made once more without presolve, under the caller's deadline and iteration limit. On
    the family that is one solve, which takes 39 s in a debug build where it took 0.004 s.
    4. Not in the kit, the pass's proposal: a first leg of the run without scaling of
    max(500, the scaled run's iterations), then the further runs, then the full run as
    today. Of the 212 places that have an answer today after more than 500 iterations the
    further runs prove 191, the worst 1.1e-11 off; it would save most of the time of (e) 4
    and changes the way to answers that are right today, so it is the owner's. 5. The first
    run that fails on the presolved problem is answered by step 2 only: no other method is
    asked on the presolved problem. 6. The crossover of the interior point
    (`InteriorPoint.swift`, its call of `secondRun`) can lose an answer in the same way and
    is neither measured nor changed. 7. The pass made six builds of its own where the brief
    allowed five: the whole list after the fifth showed
    `aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer` red (seed 1422, where a further run
    took the place of the step of item 84), and the sixth is the guard for it. 8. Not
    checked by anyone: release builds, models larger than the netlib fixtures, the solves
    without presolve on the sources as handed in (they are those of one build earlier). That
    the doubles of `holdsByTheCheck` bound what they claim is the state of the package since
    item 95 and was not looked at again.

