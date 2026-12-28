# The names that have to be red under each mutant (one folder each beside this file; every one is the kit with the file or
# files of its folder over it). Seen red one by one by the pass (S/logs/mutants/<name>.log).
# The guards of the repair in Sources/ZTronLPSimplex/Simplex+ProvedAnswers.swift:
#   unproved                the answer of a further run is taken without the proof (`isProved` always true)
#   status                  a run that did not end at an optimum counts as proved where its point and duals prove one
#   answer-of-run           an optimum of the run without scaling counts as no answer, and a further run takes its place
#   claim-of-run            a claim of the run without scaling counts as no answer, and further runs are asked in its place
#   limit-of-run            the caller's own iteration limit no longer ends the run without scaling
#   limit-of-solve          the caller's own iteration limit no longer ends the solve before the solve without presolve
#   scale-factors           a problem that arrived with scale factors is asked too
#   claim-without-presolve  whatever the solve without presolve says is taken, a claim or a failure too
#   audit                   the failure by which the presolve audit names a step is replaced
#   claim-of-solve          a claim, a stop or an optimum of the presolved solve counts as no answer
#   own-step                an unproved "unbounded" of the presolved problem is no longer left to the step that it has
#   fix-out                 the fix taken out: Simplex.swift and Simplex+UnscaledCheck.swift as they were (no caller is left)
MUTANT_NAMES[unproved]="anOptimumThatNoDualsProveIsNotTaken(s:method:presolved:)"
MUTANT_NAMES[status]="aRunWithoutAnOptimumHasNoneThatIsProved()"
MUTANT_NAMES[answer-of-run]="anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s:method:) onlyALostAnswerIsAskedForAgain()"
MUTANT_NAMES[claim-of-run]="onlyALostAnswerIsAskedForAgain()"
MUTANT_NAMES[limit-of-run]="theCallersOwnIterationLimitEndsTheSolve()"
MUTANT_NAMES[limit-of-solve]="theCallersOwnIterationLimitEndsTheSolve() onlyALostAnswerIsAskedForWithoutPresolve()"
MUTANT_NAMES[scale-factors]="aProblemWithScaleFactorsOfItsOwnIsLeftAlone()"
MUTANT_NAMES[claim-without-presolve]="onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s:method:)"
MUTANT_NAMES[audit]="onlyALostAnswerIsAskedForWithoutPresolve()"
MUTANT_NAMES[claim-of-solve]="onlyALostAnswerIsAskedForWithoutPresolve()"
MUTANT_NAMES[own-step]="anUnprovedClaimOfThePresolvedProblemIsLeftToItsOwnStep()"
MUTANT_NAMES[fix-out]="aHealthyAnswerIsNotLostToTheRunWithoutScaling(s:method:) aProgramThatTheSolveWithoutPresolveAnswersIsAnswered(s:method:) aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms(s:method:)"
