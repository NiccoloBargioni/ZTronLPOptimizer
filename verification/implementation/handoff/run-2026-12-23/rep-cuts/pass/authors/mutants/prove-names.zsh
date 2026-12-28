# For prove-kit.sh: the three mutant folders of REP-final-2, each the kit with these files changed, and the names that have to be red (each built and seen red on 2026-12-28).
MUTANTS=(sign residual fix-out)
MUTANT_FILES[sign]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-cuts/authors/mutants/sign
MUTANT_NAMES[sign]='aRowBeyondTheInverseMayHaveTheMultiplierZeroAndNoneOfTheWrongSign() aRowWithOneSideNeedsTheSignOfItsMultiplierByTheMargin()'
MUTANT_FILES[residual]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-cuts/authors/mutants/residual
MUTANT_NAMES[residual]='aWrongInverseTakenForExactWouldCutOffAPoint() anInverseThatIsNotOneIsRefusedAndNothingIsChanged() anInverseThatIsOffByAThousandthIsPaidForInTheMargins()'
MUTANT_FILES[fix-out]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-cuts/authors/mutants/fix-out
MUTANT_NAMES[fix-out]='aCutOverTheLimitDropsAsManyTermsAsItHasTooManyAndTheCheapest() aCutThatHasNoCleaningWithinTheLimitIsStillRejected() aDropThatTakesTheViolationIsRejectedByTheEfficacy() aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother() anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut() coefficientsRaisedForNothingDoNotCostTheCutItsSupport() cutsOverTheLimitAreCleanedAndHoldWhereTheyHeld() freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut() rowsThatShareTheirFreeColumnsKeepTheirCutsAndNoneCutsOffAPoint() rowsWithOneSideAreAddedInTheirDirectionOnly() theBoundsHandedInAreTheOnesOfThePayOfTheWeakeningAndOfTheCleaning()'
# a filter that asks all of them:
F='CutJointPay|CutSupportLimit|CutReviewFinding|theBoundsHandedInAreTheOnesOfThePay|aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother|anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut'
