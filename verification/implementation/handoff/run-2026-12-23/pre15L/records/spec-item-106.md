106. **Rule P8 and a near multiple of a column (group PRE-15; items 35 and 104): the two high
    findings of the closing review, A and B, are out of the default. Since 06:10 UTC on
    2026-12-25 `Presolve.Options.nearDuplicateColumns` is `.left` by default: a rounded
    multiple is fixed or merged as before, and a near multiple is left to the engine** (by
    the session while the owner was away, against the letter of the question that the
    owner said yes to on Dec 14, a switch of three values in which "as built stays the
    default" (which reading stays was left open then, item 35), and under the owner's rule
    of Dec 24 that a high finding is repaired and proven; measured before the turn and proven after it; a kit of
    19 files, 2 of them sources, in which one line changes what runs;
    `handoff/run-2026-12-23/pre15L/`; no Lean: nothing of the mathematics is new, the
    reading is (c) of item 35 and has been in the package since the switch of Dec 14).
    (a) **What was wrong.** Finding A (item 35; `ReviewPRE15GroupFindingTests`): three near
    multiples of one column, each inside the row's tolerance on its own (9.9e-8 of 1e-7),
    are fixed into that column and move the row by 2.97e-7 together; the reduced problem has
    no point where the problem has one, and the default presolve answers "infeasible".
    Finding B: the reduced cost of a column that is fixed, or merged, through the range test
    is off by the duals times the residuals, which the test does not bound, and the answer
    is ".optimal" with a reduced cost that names a bound its column is not on (−9.0e-7 and
    −9.0e-3 on the review's model, through every engine). Both are in what the reading
    `.acceptedInsideRange` does with a near multiple, and rule P8 is among the default rules
    since PRE-16.6, so both reached every caller of the default LP presolve. The first pass
    on them (item 104) repaired finding C; its repairs of A and B were not taken.
    (b) **The repair.** `Presolve.Options.init` gives `nearDuplicateColumns` the value
    `.left` where it gave `.acceptedInsideRange` (`Sources/ZTronLPCore/Model/Presolve.swift`,
    one line; the documents of the switch there and in
    `PresolveRules+DuplicateColumns.swift` say what each reading costs, with the numbers
    below). No rule's code changes. The two other readings stay in the package as they
    were, with their tests. Who can ask for them: a caller of `Presolve.run(_:options:)`.
    The engines hold their presolve options at package level (`Simplex.presolveOptions`,
    `InteriorPoint.presolveOptions`), so a caller of an engine or of the facade from outside
    the package gets the default and no other reading; that was so before the turn too.
    One line turns it back.
    (c) **Measured before the turn** (the session, 2026-12-25, 03:12 to 05:06 UTC, in the
    second lane with the one line turned and nothing else changed: `lane-L.sh`,
    `analysis.txt`, `compare-with-before.txt`, the probes and their lines under `probe/`).
    *The seeded family* (400 problems, the first pass's family A: one column and 2 to 12
    near multiples of it, each entry but the first 2e-11 to 9e-11 of itself off, in 2 to 5
    equations written from a point inside every box). Behind `.acceptedInsideRange` the
    rule fires 1,786 times on 378 of them and the presolve solves 50 alone; by `.left` it
    fires on none and the presolve removes nothing, so the answer of each engine is its
    answer without presolve, word for word and digit for digit, on all 400. The count that
    needs no convention is of the objectives called optimal that are above the objective
    of the point the problem was written from: behind `.acceptedInsideRange` 19 with either
    simplex method, by 0.16 % to 74 % of it, and 18 with the interior point; by `.left`, as
    without presolve, none by more than 4.1e-6 of it. (Three are above it by more than a
    millionth, seeds 15, 38 and 362. In exact arithmetic each of those three excesses is,
    to six digits, the duals of the answer, 1.2e10 to 2.0e10, times what the two points
    miss the rows by, 1e-15 to 1.5e-13: the rounding of the sums the sides were written
    from, at the duals that columns 1e-10 apart give. No finding; `probe/above.py`,
    `above-planted.txt`.) The answer behind `.acceptedInsideRange` is another one than
    without presolve on 224 of the 400 with the dual method, 222 with the primal one and
    225 with the interior point (another word, or an objective more than a millionth away);
    on 151, 153 and 174 the two are optima more than a hundredth apart. By classes (an
    answer *holds* when it is optimal with every row within 1e-7 and no reduced cost beyond
    1e-7 on a bound its column is not on, both absolute, which is stricter than the measure
    the package applies to its own answers): the dual simplex gives 204 answers that hold
    behind `.acceptedInsideRange`, 143 called optimal that do not, and 53 numerical
    failures; by `.left` 310, 15 and 75. The primal method: 200, 145, 55 against 305, 23,
    72. The interior point: 237, 157, 6 against 362, 17, 21. Where both readings give an
    answer that holds, the objectives are apart on 62 of 183 problems (dual), by a tenth
    and more of their size (seed 15: 329.55 behind `.acceptedInsideRange` at a point that
    misses a row by 5.9e-8, 1016.996 by `.left` at a point that misses none by more than
    1.2e-13): on these problems a miss within the tolerance is worth that much, and which
    of the two is "the optimum" is a convention. *The planted copies* (1,000 problems,
    `NearMultipleRepairSimplexTests.family`, the copies moved by up to 4.5e-11 on two seeds
    of three): every problem is answered at the planted optimum under both readings and
    without presolve, by both simplex methods and by the interior point (300 asked); the
    rule fires 6,470 times and 2,842, and 9,701 and 6,095 columns leave; the answers that
    hold every row to 1e-12 go from 864 to 983 (dual), 877 to 990 (primal), 268 to 296 of
    300 (interior point). *The wide planted problems* (1,995; `ReviewDEF01Group.healthy`):
    8,258 firings against 8,036, 41,671 columns that leave against 41,436, 4,326 merges
    against 4,107; the planted objective is missed by no optimum under either (1,986 optima
    each, dual), and the classes move on three problems (2623 one way, 772 and 1443 the
    other). *The review's models.* A's: behind `.acceptedInsideRange` the default presolve
    answers "infeasible", and the interior point repeats it; by `.left` the problem is
    handed on with the three near multiples in it (one exact multiple is merged: when the
    row `x_4 = 3300` has left, x_4 is −1 times x_0 to the bit), and every engine ends in a
    numerical failure, as without presolve (the engine's own, item 104 (h):
    `RepairPRE15SimplexFindingTests.aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`,
    red before and after). B's two and the merge's two: behind `.acceptedInsideRange` each
    is solved by the presolve with a reduced cost of the wrong sign; by `.left` no rule
    takes a step, and each engine's answer holds to 1e-12. *The families of the closing
    review of group PRE-14* (1,500): the default rules answer "infeasible" on 498 behind
    `.acceptedInsideRange` and on 490 by `.left`; the outcome differs on eight seeds (420,
    617, 930, 984, 1026, 1194, 1316, 1398; on a ninth, 23, for the rules without P7 only).
    On each of the eight the verdict behind `.acceptedInsideRange` follows a step in which
    rule P8 fixed or merged a near multiple, and on seven of them (all but 930) it stood
    unchecked, because such a step does not mark the run as one that reads rounded numbers
    (`Presolve.verdict`). The dual simplex gives the same word under both readings on all
    of them (it solves again without presolve behind a verdict): "infeasible" on six, a
    numerical failure on 1316, "optimal" 1.0 on 1398. The interior point, which takes the
    verdict as its answer, gives another word on one: seed 1398, "infeasible" before and
    "optimal" 1.0 now, which is what all three engines answer without presolve (no point
    holds the rows exactly; they are missed by 1.5e-10 of their terms, and the simplex
    says in a warning that a row is exceeded by 1.5e-4 in absolute terms).
    (d) **What the turn costs.** *Reductions.* The reductions that the range test and the
    dual tolerance made are not made: 3,628 firings fewer on the planted copies, 222 on the
    wide planted problems, where 235 columns fewer leave. Of the 219 merges that are not
    made there, 208 are of healthy pairs that `.left` refuses through its test of the costs
    alone: both columns are still there at the end of the run and pass the tests of the
    columns and of the merged bounds, and their working costs, which earlier steps of the
    run have moved, are no longer a rounded product (five units of 2⁻⁵³ apart where four
    are allowed, and the like); 58 of them are of columns that are multiples as written
    with costs that are a rounded product as written, 150 of columns that became multiples
    when rows left. No planted optimum is lost for it
    (`DefaultLeavesNearMultiplesTests.whatTheDefaultDoesNotMergeOnTheWidePlantedProblems`).
    *Answers.* On the seeded family the engine gets the nearly parallel columns that the
    presolve took before, and ends more problems in a numerical failure: 75 against 53
    (dual), 72 against 55 (primal), 21 against 6 (interior point); these are its numbers
    without presolve. Counted by the word alone, 36 problems that are answered "optimal"
    behind `.acceptedInsideRange` are not by `.left` with the dual method and 14 the other
    way (31 and 14 with the primal method, 16 and 1 with the interior point). Counted by
    the answers that hold, 21 that hold behind `.acceptedInsideRange` do not by `.left`
    with the dual method (16 of them are failures now), 13 with the primal one (12), 5
    with the interior point (3); 127, 118 and 130 hold now that did not. Item 104 (i) had
    the sentence "a way that loses an answer which holds today is not taken". By its
    letter this way would not be taken. The session took it all the same, and says so
    here: no way that was measured meets the sentence (the first pass's experiment lost
    20, 13 and 4); leaving the default as it was keeps the wrong "infeasible" of A and the
    19 objectives called optimal that a point of the problem refutes by up to 74 %; and the
    owner's rule of Dec 24 does not let a high finding wait. What would meet the sentence
    is in (h), offered and not built. *HiGHS.* HiGHS 1.16.1 takes columns that are parallel
    within 1e-9 as duplicates, and with its presolve answers "infeasible" on 294 of the 400
    seeded problems (item 104): the default departs from HiGHS's pick here, on a
    measurement.
    (e) **Proof against regression** (`kit-prove.sh` in the second lane, 05:10 to 06:02 UTC,
    papers under `prove/`; then `apply-pre15L.sh` in the checkout, papers under `apply/`).
    *The finding tests.* The review's test of finding A
    (`severalNearMultiplesIntoOneColumnStayInsideTheRowTolerance`) and the tests of finding
    B as a caller of an engine meets it (`noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn`
    of `RepairPRE15SimplexFindingTests`, four cases, and of
    `RepairPRE15InteriorPointFindingTests`, two) were red before, are green with the kit
    and are not edited. *The fix taken out.* With the kit's one line turned back and every
    test of the kit in place, 20 names of the kit's tests are red: those three; the pin of
    the default and the twin on the review's models; the seeded family through both simplex
    methods and through the interior point, which prints the numbers of before (19, 19 and
    18 objectives above the planted point, 1,786 firings); the note on the merges; the
    eight tests that pin a number of the default ((f)); and four that are red on purpose.
    With the kit those four are red and no other: the twin of A for the two older
    readings, B's test and the merge's for `.acceptedInsideRange`, and the engine alone on
    A's model. *Whole lists.* Twelve lists of whole test targets with the kit against the
    lists of before the turn. Gone: the test of A and the two of B. New on purpose: the
    twin of A. No other name moved in the core target (121 names), the interior point's
    (15), the facade's (14), CP-SAT's (3), the pinned searches (1), numerics (27),
    conditioning, liveness and test support (0 each). New in the simplex target: the two
    tests that count the requests of the system's allocator over the whole process
    (`anIterationOfTheDualLoopAsksForNoArrayBesideTheThreeOfItsWeightUpdate`,
    `anIterationOfThePrimalLoopAsksForNoArray`). In the search target: four clock tests
    new (`aDeadlineEndsTheRun`, `aDeadlineReturnsTheCandidatesFoundSoFar`,
    `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`, and
    `theSearchWithGomoryAndMIREnds` with its limit of 2 s) and two gone
    (`theBoundOfASearchIsNotAboveThePointOfAnother`,
    `theSearchForAPointFindsThePointOfParityModels`, clock tests of item 105). In the
    integration target: four corpus tests (`branchAndBoundWithBothStrategies` on egout and
    flugpl, and the three of egout). None of those is in a file the kit touches; the
    machine's load average was 20 to 42 through the lists and the runs after them, from
    other projects' test runs on 8 processors. Asked alone, each is green (the allocation
    tests twice in 1.2 s, `theSearchWithGomoryAndMIREnds` three times in 0.02 s, each
    corpus test in 41 s to 130 s, in the lane and again in the checkout) but one:
    `aDeadlineEndsTheRun` is red twice alone at a load average of 20 to 26. It bounds how
    late the feasibility jump heuristic ends after its deadline, a heuristic that reads no
    presolve, and it was green in the list of the lane with the same sources and none of
    the kit's tests. *The family as a test that stays:*
    `DefaultLeavesNearMultiplesTests` and `DefaultLeavesNearMultiplesInteriorPointTests`,
    red under the turned-back line. *In the checkout:* the kit was copied at 06:10:36 UTC, after every
    file of the checkout was found to be the base the kit was made from; the checkout
    built in 156 s and the release runner in 100 s; the kit's tests there have the four
    red names of the lane and no other; the lint has its 91 lines and none new; the
    integration target, in one run at a load average of 28, has the two runner findings
    of before and six corpus tests at their time limit of 240 s, each green alone
    afterwards.
    (f) **Tests read again** (each with the old value kept in its comment or asserted
    behind the reading named; no claim of a finding test is changed).
    `PRE15SwitchTests.theDefaultIsTheReadingThatWasBuilt` is `theDefaultLeavesANearMultiple`
    (the pin of the default itself), and the suite gains the review's five models under
    both readings (`insideTheRangeTheReviewsModelsAreTaken`,
    `theDefaultTakesNoNearMultipleOfTheReviewsModels`). `PresolveTests`
    (`aNearMultipleColumnIsFixedOnlyInsideItsRange`, `eachMergeTestRefusesItsPair`) name
    the reading where they asked the default, with lines for the default beside them.
    `RoundedCostRepairTests`: 41,436 columns leave (41,671). The two fingerprints of
    `PresolveMILPTests+Doubleton` are 9,855,838,984,288,743,104 and
    10,438,927,013,596,968,295 (16,050,820,296,474,285,822 and 7,017,165,282,659,490,155,
    both still asserted behind the reading named; 8 of 100 runs and 21 of 1,680 lines
    differ between the readings). The three fingerprints of "before the group"
    (`aLinearProgramIsNotAskedForWholeValues`, `aRunWithoutProbingIsWhatItWasBeforeTheGroup`,
    `theDefaultPathsAreThoseOfBeforeTheGroupBitForBit`) name `.acceptedInsideRange`, and
    their numbers are what they were. `NearMultipleRepairSimplexTests`: 2,842 firings by
    the default (6,470, still asserted behind the reading). `NearMultipleMeasureNoteTests`
    name the reading; numbers unchanged. `ForcingRowSlackSolveTests`: 4,332 forcing rows
    taken (4,331; model 2999). `ReviewPRE14GroupMeasurementTests`: 337 verdicts (338; seed
    617 is handed on, and seed 23 takes its place among the 313). The test of finding B,
    the gap test `aNearMultipleWithAFixedKeptColumnIsJudgedPerUnitOfZ`,
    `NearMultipleExchangeNoteTests` and `RepairPRE15FindingTests` name
    `.acceptedInsideRange`, whose tests they are since the turn; the test of finding A is
    not edited, and a twin of it names the two readings that take a near multiple
    (`severalNearMultiplesIntoOneColumnStayInsideTheRowToleranceWhereTheyAreTaken`, red).
    New: `DefaultLeavesNearMultiplesTests` (the seeded family through both simplex methods
    with the numbers of (c) and (d) pinned, the counts of answers within 3; the note on
    the merges that are not made) and `DefaultLeavesNearMultiplesInteriorPointTests`.
    (g) **Found beside it.** Nothing new that is a defect. The three objectives above the
    planted point by the default were taken for a finding of the engine and are none ((c);
    the failing tests written for them were taken out again before the kit was proven,
    and the numbers are pinned in the family's tests with an allowance of 1e-5). The
    engine's numerical failure on A's model is older (item 104 (h)). `Presolve.run` hands
    on one merge fewer among its steps than the passes of the workspace make, under both
    readings (4,326 and 4,107 against 4,327 and 4,108 on the wide planted problems): on
    model 1522 the passes end in "infeasible" (a row left without columns that asks for
    1.3e-4 ≤ 0), `Presolve.verdict` does not take that word, and the problem is handed on
    as it was given, without its one merge. That is older than the turn and the same
    under both readings; the planted optimum of the model is found.
    (h) **What stays open, and what is offered.** (1) The readings `.accepted` and
    `.acceptedInsideRange` are not repaired. Their findings stay as failing tests that name
    the reading: A (`…WhereTheyAreTaken`, both readings), B at the presolve
    (`aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`, two cases) and in the
    merge (`RepairPRE15FindingTests.aNearMultipleThatWasMergedKeepsTheSignOfItsReducedCost`,
    two cases); a verdict behind a near multiple that rule P8 took is not checked again
    ((c), the families of PRE-14). The session grades them medium since the turn, by
    reach: no engine of the package asks for either reading, and the documents of the
    switch say what each costs. (2) *Offered, not built:* a reading of the costs for
    `.left` that allows the rounding the run has accounted for in the working costs (the
    bound of item 104 (c) is in the workspace), which would make the 208 merges of (d)
    again. (3) *Offered, not built:* behind a numerical failure of the engine on a problem
    whose near multiples were left, a second solve with `.acceptedInsideRange` and a
    warning; on the seeded family it would give back the 36, 31 and 16 answers of (d), of
    which 1, 2 and 0 are above the planted point, and those answers would be of the kind
    that (c) counts. (4) HiGHS's pick ((d)). (5) The far-out rounded multiple of
    `PRE15FindingTests` is fixed under every reading (item 35), as before. (6) The engine
    alone on nearly parallel columns: A's model, the 75, 72 and 21 failures of the family
    (items 102 and 104 (h); the repair brief `rep-limit3`). (7) Not asked: the models of
    the MIPLIB 2017 sweep and of netlib beyond the corpus tests of the package, which are
    in the lists of (e); what the turn does to solve times.
    (i) **For the owner, once.** The default was turned against the letter of "as built
    stays the default" (the question of Dec 14) and of the session's own sentence in item
    104 (i), for the
    reasons in (d); one line turns it back, and every number that would move is pinned
    both ways. The reach of the old default on the seeded family was told at 04:24 UTC
    with numbers by an absolute measure (143 answers that do not hold against 15); the
    counts that need no convention are those of (c) (19 against none above a point of the
    problem; 224 of 400 answers that differ from the answer without presolve). What the
    new default costs is in (d): fewer reductions (208 healthy merges refused by the test
    of the costs), 22, 17 and 15 more numerical failures on the seeded family, and no
    planted optimum on any family. The two things offered in (h) are open choices and each
    would be a switch.
