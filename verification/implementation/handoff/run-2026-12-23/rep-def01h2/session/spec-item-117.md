117. **Under the `.presolve` audit the replay named a step of a healthy solve (finding H2 of
    the group review of DEF-01, item 84; what item 95 left of row 9 of the open high
    findings): repaired and proven. A step is named for what it adds to the answer, and not
    for what the answer of the reduced problem missed before any step was undone** (pass
    `rep-def01h2`, brief `rep-def01h2.md`; Opus 5.6 at max effort, 02:01 to 03:10 UTC on
    2026-12-28; its kit, 3 files, 1 of them a source, is kept in
    `rep-def01h2/pass/kits/REP-final/`; proven by the session 03:14 to 04:01 UTC, in the
    checkout since 04:01 UTC on 2026-12-28; papers `handoff/run-2026-12-23/rep-def01h2/`;
    Lean file `verification/lean/ReplayWithoutTheMisses.lean`, 17 headline theorems, two of
    them refuted statements, written by the pass without a compiler and compiled by the
    session with no error and no warning).

    (a) **What was wrong.** `Presolve.auditedExpand` took the answer of the reduced problem
    where it holds with the engine's own reduced costs, and then measured the answer after
    every step with the reduced costs that its duals give. The two are apart by the solve
    for the multipliers (item 95), by 0.116 on a healthy program over eight decades. So a
    step was named for a miss that the reduced answer had before any step was undone: on
    seed 199 step 9 of 19 for 0.0002247510747509127, on seed 322 step 17 of 18 for
    0.11649601520791691, each to the last digit what the reduced answer misses on the
    reduced problem. An audited solve of a healthy program ended as a numerical failure that
    named an innocent step: on all 8 seeds of
    `ReviewDEF01GroupFindingTests/theAuditNamesNoStepOfAHealthySolveOverEightDecades`, on 8
    of the review's 300 programs, on 41 of 1,020 others over 4, 6 and 8 decades and on 120
    of 3,000 on seeds that no decision of the design had seen. Only with the audit asked
    for: a default solve never reaches the replay.

    (b) **What was built.** Only `Sources/ZTronLPCore/Model/Presolve+Audit.swift` changed
    (70 lines before, 359 now). The measure of the answer after a step is as it was. Where
    it violates, the step is asked two more questions and is named where the answer to
    either is yes. First: does the answer violate without what the reduced answer missed?
    `MissesOfTheReducedAnswer` leaves out the duals that miss (one on a basic row, one of
    the wrong sign or off the side that its sign names), takes what the reduced costs then
    miss off the costs of their columns, and the steps are undone on the problem with those
    costs. The point stays as it is, and each place gets room for what a value beyond a
    bound, within the tolerance, does to it through the steps (the split of a merged column,
    a singleton row, a redundant row, a relaxed side, a duplicate row, a free column
    singleton). Second: has the answer a column whose reduced cost is wrong and is another
    than the one that the step was handed, by more than the measure allows? "Handed" is the
    reduced cost with the duals of the replay one step before and the costs of the state
    after the step; a column that the step itself puts on a bound and that is on none
    carries nothing. The second question is there because the first is blind to a dual that
    a step makes of nothing but a miss: a singleton row takes the reduced cost of its column
    over its entry, with the miss left out that is 0, and 0 turned is 0 (seeds 7124 and
    2596). The first step, from the last one down, that is named is returned with what the
    answer violates there as it stands, in the words and with the number of before. The two
    questions take names away and add none: no solve is named that was not named before,
    though the step that is named can be another. `auditedExpand` has one caller,
    `Simplex.certifiedAfterPostsolve`, under the audit and for an optimal answer; without
    the audit no changed line runs, and an audited healthy solve is the plain one bit for
    bit (status, point, duals, objective, basis, iterations, second solves) on 1,320
    programs of the kit's tests. The interior point asks no replay: nothing changed there,
    and its owed test `underTheAuditTheInteriorPointNamesTheFaultyStep` stays red. No public
    declaration is new.

    (c) **Why the repair is not the one the brief worded.** The brief asked that a step be
    faulty only where the answer misses more than `Presolve.carriedMisses` carries to its
    place. Measured by the pass before a source line was changed: that form still names 11
    of 993 healthy programs, because a step makes of a small miss one of another size, and
    it needs a formula for each rule. A dominated column behind a dual of −7.2e-10 with the
    entry −3.0e9 comes back 1.71 off (seed 6666); a singleton row whose side 10.34375 is
    left of two terms of 1.63e14 is missed by 0.265, 4.2 units in the last place of their
    sum (seed 5295); a redundant row behind a value 7.58e-12 below 0 with the entry 730,810
    by 5.54e-6 (seed 6071); what the split of a merged column cuts off by 1.27e-6 (seed
    5948). The form with the first question alone names none of the healthy programs and
    lost two turned duals, and stayed out. The mathematics is in
    `ReplayWithoutTheMisses.lean`, in exact arithmetic over the rationals: a number taken
    off a column's cost comes off its reduced cost (`the_costs_take_the_miss_with_them`);
    what a step gets wrong in the duals moves every reduced cost by the same amount with the
    misses and without them, which is why the first question gives the reduced costs no room
    (`a_fault_is_as_large_without_the_misses`); a singleton row's claim leaves 0 and,
    turned, twice the reduced cost (`a_turned_claim_doubles_the_reduced_cost`); where the
    reduced cost is the miss alone the turned dual is the right one
    (`a_dual_made_of_a_miss_is_not_seen_without_it`). Refuted and kept: "question 1 sees
    every turned dual" (`question_one_does_not_see_every_turned_dual`) and "a step that
    hands on the reduced cost it was handed did its work"
    (`a_step_that_hands_on_can_have_left_out_its_work`). Where the claims stop: nothing
    about doubles; not that a healthy solve is never named (0 of 4,328 measured) and not
    that every fault is named; the room that a singleton row gets for the rounding of its
    side counts units in the last place, which is measured and not proved; not that the
    Swift code meets the hypotheses.

    (d) **Proven by the session.** Every changed source line read; no high finding of the
    kit's own seen. Four mutants, each built and asked the kit's filter, and no name that
    had to be red was green. The fix taken out: the finding and 11 of the kit's 12 tests red
    (`noStepOfAHealthySolveIsNamedOverFourToEightDecades`,
    `noStepIsNamedOnTheReviews300Programs`, `noStepIsNamedWhereAStepMakesTheMissLarger`,
    `theAuditNamesNoStepForWhatWasCarried`, `aTurnedDualIsNamedWhereItShows`,
    `aStepRecordedWrongIsNamedWhereItShows`, `aTurnedDualThatIsMadeOfAMissIsNamed`,
    `aWrongSignBehindADominatedColumnIsNotItsStepsDoing`,
    `aRowBehindAValueBeyondItsBoundIsNotItsStepsDoing`,
    `aSideLeftOfLargeTermsIsNotItsStepsDoing`, `whatASplitCutsOffIsNotItsStepsDoing`). The
    clause on the bound taken out of the second question:
    `aColumnThatIsPutOffItsBoundIsNamedBesideAMiss` red, which the pass had never seen red.
    The second question taken out: that test, `aTurnedDualThatIsMadeOfAMissIsNamed`,
    `theAuditNamesNoStepForWhatWasCarried` and `aTurnedDualIsNamedWhereItShows` red. A
    replay that names no step, the repair that trusts too much: eight of the kit's tests and
    the older `aSolveUnderTheAuditHasSnapshots` red. The kit's filter: 10 red names, each
    expected (9 older ones, among them
    `theReplayNamesTheFaultyStepBesideADoubletonEquation`, and the test of (e)). The whole
    lists against those of item 116: Simplex 99 and 99 (gone: the finding; new: the test of
    (e)); Core 123, InteriorPoint 17, Optimizer 17, CPSAT 3, pins 1, Numerics 27, the same
    names; Conditioning, Liveness and TestSupport green. The search target went from 316
    names to 326 and the integration target from 2 to 1 by names that the kit does not
    touch: nine tests that read `README.md`, this file or a Lean file, which the lane that
    was rebuilt after the restart of the machine did not have (green alone once it had
    them); the two runner tests of the integration target, which are not asked in a lane
    without the runner; `searchesWithAnUnresolvedLeafAgree` and `aDeadlineEndsTheRun`, which
    flip; `theObservedEngineIsTheSearchOfSimplexItself`, green alone; and
    `theModelOfSeed20234` ((f) 3). At the apply (04:01 to 04:10 UTC: 3 files, the checkout
    and the release runner built, the filter in the checkout red by the same 10 names as in
    the lane, the integration list red by the two runner findings and
    `columnIsTheDefaultReading` (item 113) as at item 116, lint 91 lines as before).

    (e) **A new finding, high, not repaired, with a failing test: healthy programs that end
    without an answer in the default solve.** Found by the pass while it counted its healthy
    programs; the defect is older than the kit. Of 4,020 healthy programs over 4, 6 and 8
    decades (seeds 5,000 to 6,699 and 20,000 to 24,999, even seeds dual, odd ones primal) in
    the default solve, no audit asked, 19 end without their optimum and none with a wrong
    one; 18 of the 19 are over 8 decades. 12 of the 19 are solved right without presolve
    (seeds 6121, 6541, 22424, 23146, 5372, 21595, 20374, 23421, 23774, 20895, 20022, 24722),
    and 9 of those 12 stop at the iteration limit on the presolved problem with no second
    solve, so this is mostly not finding H1, whose repair (item 95) counted none left on
    1,800 programs. The other 7 fail without presolve too: 20172, 21045, 24597 and 24997
    with "an unbounded ray could not be verified", 6224 and 23498 at the iteration limit,
    20497 at the iteration limit and without presolve with the ray. Bare failing test:
    `SecondSolveLostAnswerFindingTests/aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms`
    (6541 with the primal method: "primal feasibility could not be maintained" after a
    second solve, and right to 7.6e-16 without presolve; 6224 with the dual method: the
    iteration limit). Row 22 of the open high findings. The count is the pass's, by a
    diagnostic that is not in the kit
    (`rep-def01h2/pass/authors/scratch/ZZCountLostTests.swift.txt`); the session did not
    take it again.

    (f) **Left as it is, and decided without the owner.** 1. By the brief's letter a planted
    fault that the replay named before and no longer names is a finding against the repair.
    On the review's own family every fault is named at the same step as before (237 of 237
    under the default rules, 33 of 33 under `.milp`). On the pass's wider families (1,000
    programs, and 19 whose reduced answer misses) 315 turned duals that were named before
    are not named now: each is a dual of 0 or one that is worth less than the allowance, its
    turning shows nowhere in the answer, and the step that was named is the innocent one
    that is named without the fault too. The session does not count them against the repair:
    the name was not the fault's. Another 185 moved from an innocent step to the step where
    the fault shows. Of the turned duals that show, 4,799 of 4,799 are named at their step
    (4,614 before); of the steps recorded wrong that show (a value or a ratio off by a part
    in 1024, a forcing row at its other side, a dual left on the wrong row), 8,457 of 8,458
    (8,224 before). These are the pass's counts. 2. The one that is not named (seed 7124,
    step 22, a singleton row made to claim nothing) hands on the 0.0038 that the reduced
    answer had missed at its column, where it should have taken it away. It adds nothing;
    before the repair an innocent step was named there. A limit of the replay, low. 3.
    `ReviewPRE22SearchConfirmationTests/theModelOfSeed20234` writes its model into a scratch
    folder of an earlier session (`/private/tmp/claude-501/s/894850763072/…`), which the
    restart of the machine on 2026-12-28 removed: red in the lane and, asked alone, in the
    checkout since then, by its own path and not by a kit. A defect of the test, low; not
    edited. 4. The family `decades` of `aTurnedDualIsNamedWhereItShows` is green without the
    fix too: its helper solves the reduced problem alone and leaves out the answers that
    miss. A turned dual beside such an answer is held by
    `theAuditNamesNoStepForWhatWasCarried` and `aTurnedDualThatIsMadeOfAMissIsNamed`. 5.
    `theReplayNamesTheFaultyStepBesideADoubletonEquation` stays red: a presolve with a
    doubleton step keeps no snapshots (under `.milp` 90 of 200 and 76 of 200 programs were
    not replayed for that, before and after). 6. The kit's list named two Finder files
    (`.DS_Store`) as deleted, which only the pass's base had; the session took the two lines
    out of the list and deleted nothing. 7. Not checked by anyone: corpus models under the
    audit; release builds.
