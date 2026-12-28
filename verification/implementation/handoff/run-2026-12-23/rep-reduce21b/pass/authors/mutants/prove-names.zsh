# The names that have to be red under each change (one folder each beside this file, the kit with the files of its folder over it), as a test
# list prints them. Seen red on 2026-12-28: fix-out in the proof build, the others in build 3 of the pass, in which every change stood behind a
# switch at its place in the real source files (S/logs/build-3-mutant-<name>.log). The filter that asks all of them:
F='ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts'
# One name of the kit is red with every change and without, a bare failing test: theDefaultSearchFindsTheOnePointThroughPrimalNodes() of
# OnePointThroughPrimalNodesFindingTests.swift (the filter does not ask it). The changes:
#   fix-out         the fix taken out: the search returns its first run, no rule sets the note (what the tests name stays declared)
#   note-never      the presolve never says that it worked with a coarse end
#   note-always     the presolve always says so (the count of 493 pins it)
#   after-a-limit   a run that a limit of the caller ended is made again
#   after-optimal   a run that ends "optimal" is made again
#   lost-point      the point of the first run is lost to a second run without one
#   worse-point     ... to a second run with a worse one
#   contradiction   a first point further below the second bound than two objectives of one answer may differ is called optimal
#   as-reduced      the second run reduces again, not as with .boundsOnly
MUTANTS=(fix-out note-never note-always after-a-limit after-optimal lost-point worse-point contradiction as-reduced)
MUTANT_FILES[fix-out]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/fix-out
MUTANT_NAMES[fix-out]="aDoubletonEquationAsksItsKeptColumn() aListenerSeesOneSearch() aModelThatFallsForEverIsCalledSoByTheSecondRun() aRowThatAColumnHasLeftSaysWhatItsEndIsKnownTo() aRunThatALimitEndedIsNotMadeAgain() anEndIsAskedAgainWhereItsColumnGetsALargerEntry() anEndThatWasNotTakenIsNotNoted() behindLargeSidesNoAnswerIsLost() noSiblingLosesItsAnswer(_:_:) onlyTheSearchOfACallerIsAskedOnceMore() severalWorkersFindThePointToo(_:_:) theBetterOfTwoPointsIsTheAnswer() theFirstAnswerStandsBesideASecondRunWithoutOne() theLimitIsThatOfTheEndThatIsHandedOn() theModelsOfTheFamilyThatRunTwiceHaveTheDefaultSearchsAnswer(_:) theNoteIsSetOnAsManyModelsOfTheFamilyAsItWas() theNoteIsSetWhereAnEndIsKnownTooCoarsely() thePrimalNodesFindThePointBehindLargeSidesToo() theReducedSearchFindsThePointOfSeed78427() theSecondRunHasWhatIsLeftOfTheTime() theSecondRunIsTheSearchWithBoundsOnly(_:_:) whatTheSecondRunProvesWithoutAPointIsTheAnswer() withoutACoarseEndOrWithAProofThereIsOneRun()"
MUTANT_FILES[note-never]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/note-never
MUTANT_NAMES[note-never]="aListenerSeesOneSearch() aRunThatALimitEndedIsNotMadeAgain() behindLargeSidesNoAnswerIsLost() noSiblingLosesItsAnswer(_:_:) onlyTheSearchOfACallerIsAskedOnceMore() theBetterOfTwoPointsIsTheAnswer() theFirstAnswerStandsBesideASecondRunWithoutOne() theLimitIsThatOfTheEndThatIsHandedOn() theModelsOfTheFamilyThatRunTwiceHaveTheDefaultSearchsAnswer(_:) theNoteIsSetOnAsManyModelsOfTheFamilyAsItWas() theNoteIsSetWhereAnEndIsKnownTooCoarsely() thePrimalNodesFindThePointBehindLargeSidesToo() theReducedSearchFindsThePointOfSeed78427() theSecondRunIsTheSearchWithBoundsOnly(_:_:) whatTheSecondRunProvesWithoutAPointIsTheAnswer() withoutACoarseEndOrWithAProofThereIsOneRun()"
MUTANT_FILES[note-always]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/note-always
MUTANT_NAMES[note-always]="noOtherModeSetsIt() theLimitIsThatOfTheEndThatIsHandedOn() theNoteIsSetOnAsManyModelsOfTheFamilyAsItWas() theNoteIsSetWhereAnEndIsKnownTooCoarsely() withoutACoarseEndOrWithAProofThereIsOneRun()"
MUTANT_FILES[after-a-limit]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/after-a-limit
MUTANT_NAMES[after-a-limit]="aRunThatALimitEndedIsNotMadeAgain() aRunThatTheMemoryEndedIsNotMadeAgain() onlyTheSearchOfACallerIsAskedOnceMore()"
MUTANT_FILES[after-optimal]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/after-optimal
MUTANT_NAMES[after-optimal]="noSiblingLosesItsAnswer(_:_:) onlyTheSearchOfACallerIsAskedOnceMore() theAnswerOfSeed68983IsTheOneOfBefore() theModelsOfTheFamilyThatRunTwiceHaveTheDefaultSearchsAnswer(_:) withoutACoarseEndOrWithAProofThereIsOneRun()"
MUTANT_FILES[lost-point]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/lost-point
MUTANT_NAMES[lost-point]="theFirstAnswerStandsBesideASecondRunWithoutOne() theRuleForEveryPairOfEnds()"
MUTANT_FILES[worse-point]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/worse-point
MUTANT_NAMES[worse-point]="theBetterOfTwoPointsIsTheAnswer() theRuleForEveryPairOfEnds()"
MUTANT_FILES[contradiction]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/contradiction
MUTANT_NAMES[contradiction]="theBetterOfTwoPointsIsTheAnswer() theRuleForEveryPairOfEnds()"
MUTANT_FILES[as-reduced]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/as-reduced
MUTANT_NAMES[as-reduced]="aListenerSeesOneSearch() aRunThatALimitEndedIsNotMadeAgain() behindLargeSidesNoAnswerIsLost() noSiblingLosesItsAnswer(_:_:) theBetterOfTwoPointsIsTheAnswer() theModelsOfTheFamilyThatRunTwiceHaveTheDefaultSearchsAnswer(_:) thePrimalNodesFindThePointBehindLargeSidesToo() theReducedSearchFindsThePointOfSeed78427() theSecondRunIsTheSearchWithBoundsOnly(_:_:)"
