# The names that have to be red under each change (one folder each beside this file, the kit with the files of its folder over it), as a test
# list prints them. Seen red on 2026-12-28 by the pass: fix-out in its proof build, the folder as it is; the others in builds 3 and 4, in which
# every change stood behind a switch at its place in the real source files (S/logs/build-3-mutant-<name>.log, build-4-mutant-<name>.log), but
# for these names, which no build has shown red, because their tests are newer than the last build with switches:
#   aClaimOfThePresolvedProblemThatStandsIsAskedOnce()  under scaled-claim (its second change) and fix-out
#   aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:)  under floors-and-sides (its third change) and fix-out
# The filter that asks all of them:
F='ProofBesideAnAnswerTests|ProvedAnswersTests|LostAnswersFindingTests|ClaimOfTheScaledRunFindingTests|SecondSolveLostAnswerFindingTests'
# Red with the kit too, and so in no list below:
#   onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s:method:)      its case 24773 pins the "infeasible" of row 23 (the twin with the right
#                                                                 answer is theSolveWithoutPresolveThatIsAskedLastAnswers24773())
#   aHealthyProgramIsNotCalledInfeasibleByItsScaledRun(s:method:) a bare failing test of the kit
#   aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves(s:method:), theRunWithoutScalingDoesNotGoInACircleToItsLimit(),
#   anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo()     the bare failing tests of item 119 (e) 3 to 5
# The changes:
#   fix-out              the fix taken out: Simplex.swift as it was, nothing is held against a proof (what the tests name stays declared)
#   after-a-proof        further runs are asked after a proved optimum of the run without scaling too
#   without-the-checker  an optimum is proved by its duals alone, whatever its point misses
#   without-the-duals    an optimum is proved by a point that the checker accepts, whatever its duals say
#   scaled-claim         an "infeasible" is held against further runs where the scaled run had not ended optimal; and a claim that
#                        stands is asked again after its own step (`claim == nil` out)
#   no-warning           neither of the two warnings is written
#   any-proof            an optimum is replaced by whatever is proved beside it, however near the two are
#   claim-unasked        an "infeasible" is replaced by whatever is proved beside it: its certificate is not asked
#   floors-and-sides     a proved optimum below the floor of the duals counts; the certificate is read with the sides as they are
#                        stored; and the step after a presolve by the rules of v0.1 is asked of the identity presolve instead
MUTANTS=(fix-out after-a-proof without-the-checker without-the-duals scaled-claim no-warning any-proof claim-unasked floors-and-sides)
MUTANT_FILES[fix-out]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/fix-out
MUTANT_NAMES[fix-out]="aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:) aClaimOfThePresolvedProblemThatStandsIsAskedOnce() aClaimOfThePresolvedProblemThatWouldStandIsHeldAgainstAProof() aClaimThatStandsHasTheEventsOfBothSolves() aHealthyProgramIsNotCalledInfeasible(s:method:presolve:) aRightOptimumThatNothingProvesStays(s:method:presolved:asked:) aThirdHealthyProgramIsNotCalledInfeasible() anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows() anInfeasibleWhoseCertificateShutsTheProvedPointOutStays() anOptimumIsHeldAgainstShortRunsOnly() anOptimumOfAPresolvedProblemIsAskedOnce() anOptimumThatAProofContradictsIsReplaced() noProgramWithoutAPointIsGivenOneOnASeededFamily() noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily() theSolveWithoutPresolveThatIsAskedLastAnswers24773()"
MUTANT_FILES[after-a-proof]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/after-a-proof
MUTANT_NAMES[after-a-proof]="anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s:method:) whatIsProvedAsksForNoFurtherRun()"
MUTANT_FILES[without-the-checker]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/without-the-checker
MUTANT_NAMES[without-the-checker]="aClaimOfThePresolvedProblemThatWouldStandIsHeldAgainstAProof() aProofIsAPointThatTheCheckerAcceptsAndDualsThatProveIt() aRightOptimumThatNothingProvesStays(s:method:presolved:asked:) anOptimumIsHeldAgainstShortRunsOnly() anOptimumThatNoDualsProveIsNotTaken(s:method:presolved:) noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily() whatTheFurtherRunsProveIsTheOptimumOnASeededFamily()"
MUTANT_FILES[without-the-duals]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/without-the-duals
MUTANT_NAMES[without-the-duals]="aProofIsAPointThatTheCheckerAcceptsAndDualsThatProveIt() aRightOptimumThatNothingProvesStays(s:method:presolved:asked:) anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows() anOptimumIsHeldAgainstShortRunsOnly() anOptimumThatAProofContradictsIsReplaced() anOptimumThatNoDualsProveIsNotTaken(s:method:presolved:) noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily() whatContradictsAnOptimum()"
MUTANT_FILES[scaled-claim]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/scaled-claim
MUTANT_NAMES[scaled-claim]="aClaimOfThePresolvedProblemThatStandsIsAskedOnce() anInfeasibleOfTheScaledRunStandsAsItIs()"
MUTANT_FILES[no-warning]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/no-warning
MUTANT_NAMES[no-warning]="aClaimOfThePresolvedProblemThatWouldStandIsHeldAgainstAProof() aRightOptimumThatNothingProvesStays(s:method:presolved:asked:) anInfeasibleWhoseCertificateShutsTheProvedPointOutStays() anOptimumThatAProofContradictsIsReplaced()"
MUTANT_FILES[any-proof]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/any-proof
MUTANT_NAMES[any-proof]="aRightOptimumThatNothingProvesStays(s:method:presolved:asked:) noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily() whatContradictsAnOptimum()"
MUTANT_FILES[claim-unasked]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/claim-unasked
MUTANT_NAMES[claim-unasked]="anInfeasibleWhoseCertificateShutsTheProvedPointOutStays() noProgramWithoutAPointIsGivenOneOnASeededFamily()"
MUTANT_FILES[floors-and-sides]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/mutants/floors-and-sides
MUTANT_NAMES[floors-and-sides]="aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:) anInfeasibleWhoseCertificateShutsTheProvedPointOutStays() whatACertificateShutsOut() whatContradictsAnOptimum()"
