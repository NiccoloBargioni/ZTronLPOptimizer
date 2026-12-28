# The names that have to be red under each change (one folder each beside this file, the kit with the files of its folder over it), as a test
# list prints them. Seen red on 2026-12-28 in build 5 of the pass, in which every change stood behind a switch at its place in the real source
# files (S/logs/mutants-5/<name>.log); the folders themselves were typechecked and not built. The filter that asks all of them:
F='OpenEnds|ReducedEnds'
# One name of the kit is red with every change and without: theDefaultSearchFindsTheOnePointThroughPrimalNodes(), a bare failing test.
# The changes:
#   fix-out              the fix taken out: the six files as they were (PresolveWorkspace.swift with two stored numbers and two parameters declared that the tests read and no rule does)
#   every-end            every end is moved out, not only one that is known to more than coarseEnd
#   run-half             the run gets the end moved out by the half units too, not by four
#   beyond               an end that is still beyond the other bound once it is moved out is written so
#   worth                an end that is not worth writing any more once it is moved out is written
#   meet-always          two ends that meet are one value whatever they are open by
#   meet-units           ... one value only within four last places of the value
#   meet-tolerance       ... one value only within the feasibility tolerance
#   engine-known         the engine gets the four units, not the half units
#   cap                  the engine's end may be outside the bound that the run worked with
#   kept                 an end that the run did not take is carried behind another bound
#   upward               what an end is open by is not rounded up
#   inherited            ... leaves out what the ends it was read from are open by
#   near                 ... leaves out what the sums of nearEnd round away
#   run-side             ... leaves out what substitutions have rounded in the side
#   side-half            ... leaves out the half unit of the side
#   terms-half           ... leaves out the half units of the other terms
#   own-half             ... leaves out the half unit of the entry of the column itself
#   moved-side           ... leaves out what a side that columns have moved into is known to
#   carry                the inner end is forgotten behind the tighter bound of a row left with one column
#   placed-distance      the rows of a placed column get the distance to the working bound
#   placed-open          ... get what the end is open by
#   placed-nothing       ... get nothing
#   dominated-distance   ... the distance, rule P4 alone
#   duplicate-distance   ... the distance, the duplicate columns alone
#   forced-distance      ... the distance, the forcing rows alone
#   forcing-bounds       the columns of a forcing row go to the working bounds
#   forcing-near         ... to the ends as computed, whether the row holds there or not
MUTANTS=(fix-out every-end run-half beyond worth meet-always meet-units meet-tolerance engine-known cap kept upward inherited near run-side side-half terms-half own-half moved-side carry placed-distance placed-open placed-nothing dominated-distance duplicate-distance forced-distance forcing-bounds forcing-near)
MUTANT_FILES[fix-out]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/fix-out
MUTANT_NAMES[fix-out]="aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded() aForcingRowBehindALargeSideKeepsThePoint() aForcingRowPutsAColumnWhereTheRowHolds() anEndThatIsNotWorthWritingOnceItIsMovedOutIsNotWritten() anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn() behindLargeSidesNoAnswerIsLost() everyPartOfWhatIsOpenCounts() noModelBehindLargeSidesLosesItsPoint() theEngineHasEveryEndAsTyped() thePrimalNodesFindThePointBehindLargeSidesToo() theReducedProblemHasThePointAsTyped() theReducedSearchFindsThePointOfSeed78427() theRunAndTheEngineHaveTheEndAsTyped() twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart() whatAnEndIsOpenByGoesOnToTheNextOne() whatTheNumbersOfARowLeaveOpenIsKept()"
MUTANT_FILES[every-end]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/every-end
MUTANT_NAMES[every-end]="anEndThatIsKnownWellStaysWhereItWas()"
MUTANT_FILES[run-half]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/run-half
MUTANT_NAMES[run-half]="aForcingRowPutsAColumnWhereTheRowHolds() anEndThatIsNotWorthWritingOnceItIsMovedOutIsNotWritten() anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn() theRunAndTheEngineHaveTheEndAsTyped() whatTheNumbersOfARowLeaveOpenIsKept()"
MUTANT_FILES[beyond]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/beyond
MUTANT_NAMES[beyond]="aModelWithoutAPointIsStillCalledSo()"
MUTANT_FILES[worth]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/worth
MUTANT_NAMES[worth]="anEndThatIsNotWorthWritingOnceItIsMovedOutIsNotWritten()"
MUTANT_FILES[meet-always]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/meet-always
MUTANT_NAMES[meet-always]="twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart()"
MUTANT_FILES[meet-units]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/meet-units
MUTANT_NAMES[meet-units]="twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart()"
MUTANT_FILES[meet-tolerance]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/meet-tolerance
MUTANT_NAMES[meet-tolerance]="twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart()"
MUTANT_FILES[engine-known]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/engine-known
MUTANT_NAMES[engine-known]="theEngineGetsTheNearerOfTheTwoEnds(_:_:) theRunAndTheEngineHaveTheEndAsTyped() whatAnEndIsOpenByGoesOnToTheNextOne() whatTheNumbersOfARowLeaveOpenIsKept()"
MUTANT_FILES[cap]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/cap
MUTANT_NAMES[cap]="anEndIsHandedOnAsFarInAsItIsKnown() anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn() theOtherRulesSayWhatTheirEndsAreKnownTo()"
MUTANT_FILES[kept]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/kept
MUTANT_NAMES[kept]="anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn()"
MUTANT_FILES[upward]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/upward
MUTANT_NAMES[upward]="whatAnEndIsOpenByIsRoundedUpward()"
MUTANT_FILES[inherited]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/inherited
MUTANT_NAMES[inherited]="whatAnEndIsOpenByGoesOnToTheNextOne()"
MUTANT_FILES[near]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/near
MUTANT_NAMES[near]="theEngineHasEveryEndAsTyped()"
MUTANT_FILES[run-side]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/run-side
MUTANT_NAMES[run-side]="everyPartOfWhatIsOpenCounts()"
MUTANT_FILES[side-half]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/side-half
MUTANT_NAMES[side-half]="anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn() noModelBehindLargeSidesLosesItsPoint() theEngineHasEveryEndAsTyped() theReducedProblemHasThePointAsTyped() theReducedSearchFindsThePointOfSeed78427() theRunAndTheEngineHaveTheEndAsTyped() twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart() whatAnEndIsOpenByGoesOnToTheNextOne() whatAnEndIsOpenByIsRoundedUpward() whatTheNumbersOfARowLeaveOpenIsKept()"
MUTANT_FILES[terms-half]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/terms-half
MUTANT_NAMES[terms-half]="theEngineHasEveryEndAsTyped()"
MUTANT_FILES[own-half]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/own-half
MUTANT_NAMES[own-half]="everyPartOfWhatIsOpenCounts()"
MUTANT_FILES[moved-side]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/moved-side
MUTANT_NAMES[moved-side]="everyPartOfWhatIsOpenCounts()"
MUTANT_FILES[carry]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/carry
MUTANT_NAMES[carry]="anInnerEndIsNotLostToTheNextRow(_:_:) anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn()"
MUTANT_FILES[placed-distance]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/placed-distance
MUTANT_NAMES[placed-distance]="aColumnPutOnItsEndGivesTheRowsWhatTheRunRounded() aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded() aForcingRowPutsAColumnWhereTheRowHolds()"
MUTANT_FILES[placed-open]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/placed-open
MUTANT_NAMES[placed-open]="aColumnPutOnItsEndGivesTheRowsWhatTheRunRounded() aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded() aForcingRowPutsAColumnWhereTheRowHolds()"
MUTANT_FILES[placed-nothing]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/placed-nothing
MUTANT_NAMES[placed-nothing]="aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded()"
MUTANT_FILES[dominated-distance]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/dominated-distance
MUTANT_NAMES[dominated-distance]="aColumnPutOnItsEndGivesTheRowsWhatTheRunRounded() aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded()"
MUTANT_FILES[duplicate-distance]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/duplicate-distance
MUTANT_NAMES[duplicate-distance]="aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded()"
MUTANT_FILES[forced-distance]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/forced-distance
MUTANT_NAMES[forced-distance]="aForcingRowPutsAColumnWhereTheRowHolds()"
MUTANT_FILES[forcing-bounds]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/forcing-bounds
MUTANT_NAMES[forcing-bounds]="aForcingRowPutsAColumnWhereTheRowHolds()"
MUTANT_FILES[forcing-near]=/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/mutants/forcing-near
MUTANT_NAMES[forcing-near]="aForcingRowPutsAColumnWhereTheRowHolds()"
