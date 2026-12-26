# The repair of §13.17 item 91 (no point beyond a side of whole numbers): the pass's hand-back

The final message of the repair agent (a3514e4b84c80595f, 06:08 to 08:18 UTC on 2026-12-24),
as it came, kept here by the session because it exists nowhere else as a file. It is the
agent's report, not the session's findings: what the session checked itself is in
SPECIFICATION-v0.2.md §13.17 item 91 (d) to (h) and in `../apply-rep-whole.log`,
`../rep-whole-own-in-checkout.log`, `../rep-whole-filter-in-checkout.log`,
`../rep-whole-corpus-in-checkout.log`. The agent's own logs are in
`/private/tmp/claude-501/s/149215044765/scratchpad/rep-whole/logs/` (a scratch folder: a
reboot clears it); its name lists are copied beside this file.

---

claude-opus-5-6

RESULT: the critical finding is repaired, and so is the healthy model my own repair had refused (your condition 1). Two points need your decision (OPEN 1 and 2). 6 of 6 builds used, lock released, no job of mine running, nothing written into R.

KIT: /private/tmp/claude-501/s/149215044765/scratchpad/rep-whole/kits/REP-final (8 files) is build 6 plus later edits that are type-checked but not built: comments in IntegerRows.swift, and in WholeRowsRepairTests.swift one comment, one test's model and one new red test. REP-build5 is the state before the correction. Do not use REP-part1: an older test hangs with it.

MECHANISM (events, primal and dual alike): in the leaf x = 4, z ≥ 1 the node LP is optimal at [4, 0, 0.99999998], because the engine holds the scaled row only to about 8 units. Rounded, [4,0,1] misses the row by 1.0. The rule for incumbents refused it (allows 7.3e-4), the checker's rule took it (allows 330): `.pointRulesDisagreed`, `.optimal` 35. Now `.optimal` 32 at [4,0,0], bound 32, 5 nodes, no defense, no warning.

REPAIR, in PKG/Sources/ZTronLPBranchAndBound: IntegerRows.swift (new, 388 lines) holds what a row of integer columns allows and what a refused point says of its node: no point there, a column's range drawn in, or a split at the point's value. Changed: IncumbentRule 15–39, 65–79; FinalCheck 131–207, 241–246, 284–294; TreeSearch 157–161, 229–262, 423–428, 778–782, 1188–1197, 1258–1287; BranchAndBound 419–422, 684–688, 1062–1063, 1232–1237, 1262–1270, 1308–1322; Constants 21–61.

USES of `isAcceptedByTheChecker`: FinalCheck 102 definition; 142 inside the new `isTakenByTheSearch` (checker's rule AND no integer row refuses); 295 the final gate, as wide as before; BranchAndBound 575 (record at the gate) and 837 (which of two root points is closer), unchanged. The search now asks `isTakenByTheSearch`: BranchAndBound 688, 1269, 1322; TreeSearch 1197, 1280.

USES of `widened`: definition FinalCheck 159. The model's integer rows move out by the most the rule allows over the box, everything else as before. Read by the ray proof (FinalCheck 197, called at TreeSearch 427) and the second search (BranchAndBound 1264).

ALLOWANCE on an integer row = how a side is read + what the sum rounds by. The reading is CP-SAT's formula with its constants, in the row's units: max(f, min(f + roundoff·|activity|, 1e-6/scale)). `theTwoReadingsOfASideAreOneFormula()` compares it with `CPModel.sideAllowance` on 8 rows × 10 activities: equal to 4 units in the last place. The sum's part is 0 for whole coefficients with Σ|a·x| < 2⁵³, else at most (t+2)·2⁻⁵²·Σ|a·x|. By that much the search allows more than CP-SAT, never less (at the default tolerance; the search uses the run's own), so the hypothesis of WholeSides.lean holds. Whole sides stay exact.

CONDITION 1: `aSideThatWasComputedKeepsItsPoints(_:_:)` is green on build 6 (16 solves, all 5700). I showed the red on build 5's code with a probe on the same models (a small main.swift compiled with swiftc against build 5's object files), not with the test itself. It was worse than I wrote to you: no answer within 10 s in the 7 of 16 variants the probe reached, because the search goes through 5,701 refused points one by one.

RED → GREEN in `WholeNumbersRowFindingTests` (all four green on build 6): `theSearchReturnsNoPointBeyondAWholeSide(_:)`, `theRuleForIncumbentsTakesNoPointAUnitBeyondAWholeSide(_:)`, `onSeededRowsOfLargeWholeNumbersTheSearchFindsTheEnumeratedOptimum()`. The mixed-row guard `theSearchReturnsNoPointBeyondAWholeSideOfAMixedRow(_:)` was and is green.

RED → GREEN elsewhere: `automaticHasOneAnswerOnARowOfLargeWholeNumbers()`, `theIncumbentRuleRefusesAPointThatMissesAnExactRowByOne()`, `theHiGHSModelsThroughTheSearch()`.

MEASURED (a), 600 whole models on build 6, wrong before → now (nodes): primal 66 → 0 (3137 → 5322), dual 66 → 0 (3128 → 5286); 3 threads 64 → 0 (2919 → 4673) and 65 → 0 (2983 → 4627); `.reduce` 64 → 0 (3136 → 6249) and 62 → 0 (2946 → 5487). `Automatic()` 62 → 0 at one thread, 27 → 0 at two. 300 models with default cuts: none wrong.

MEASURED (b), 200 mixed models: unchanged, as you asked. Wrong before and now at one thread: 25 primal, 25 dual, 33 with `.reduce`; at three threads 23 to 32, varying from run to run. 23 of the 25 are `.optimal` at 0.5 to 31 units beyond the row. HiGHS is right on 11 of the 33.

MEASURED (c), counted on build 3: on the filter's tests the checker's rule took 54 points on integer rows of five models, now 0 (mixed rows 1335 → 1337). Those five now: 35 → 32 (HiGHS 32); 10 → infeasible (HiGHS 10 at 1e-6, infeasible at 1e-9); 3 → 2 (HiGHS 2); 3 in one of two runs → infeasible (HiGHS the same); feasible 12.48 → optimal 21.461245 (HiGHS the same).

COST: 1.55 to 2 times the nodes on set (a). A refused point costs about three nodes (181, 666, 3,921 nodes for 66, 231, 1,326 points). Depth: each split takes a value from one column's range, so at most 4 nodes per column of the row and refused point. Where no whole activity lies near the sides, one division closes the node.

RED NOW, GREEN BEFORE: five tests that ask for the wider allowance on integer rows, left as written, each with a green twin:
- `aBetterPointOfTheWiderRuleTakesTheWordAwayAndLeavesThePoint(_:_:)` → `aModelWhoseIntegerRowRefusesTheWiderPointsHasItsOptimum(_:)`
- `theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf()` → `anEquationThatEveryWholePointMissesIsInfeasibleWithoutThePresolvesRuleToo(_:)`
- `theCopiesOfTheRuleInTheCoreTestsDifferByTheGuardOnly()` → `theCopiesOfTheRuleInTheCoreTestsDifferByTheGuardAndTheIntegerRowsOnly()`
- `theRowKeepsEveryPointTheRuleAdmits()` → `thePooledRowKeepsEveryPointOfTheWiderRule()`
- `pointsAreKeptWhereOnlyTheCutoffBoundsTheColumns()` → `pointsOfTheWiderRuleAreKeptWhereOnlyTheCutoffBoundsTheColumns()`

Not mine in the filter: `theLoadOfTheChoiceIsInsideTheLimitAndCancellable()` (clock; red in about 40 earlier logged runs, green in 3). `searchesWithAnUnresolvedLeafAgree()` flickers: red before, green on build 5, red on build 6.

OPEN 1 (high, brought by the repair; red test `aSideThatWasComputedAtALargerSizeKeepsItsPoints(_:)`): sides computed at 8.6e9 and above, where one unit in the last place is more than CP-SAT's 1e-6. For 10⁷x + 10⁷y ≤ 0.57·10¹¹ branch and bound alone has no answer after 10 s (debug); the old allowance took x + y = 5700 (arithmetic, not run). HiGHS without presolve: 5699.9999999 at 1e-6, 5699 at 1e-9; with presolve, a solve error. CP-SAT reads that side as 56999999999, for which branch and bound says 5699 at one node (probe; `Automatic()` itself not run). Proposal: a cap of max(1e-6, two units in the last place of the side), kept below 1, in `IntegerRow.reading` and `CPModel.sideAllowance` together.

OPEN 2: `aBoundOffAMultipleByLessThanTheSearchAdmitsIsNotInfeasible()` was red before me, green on build 5, and is red again. For x + y = 10⁸ − 5e-7 the search now takes 10⁸, as CP-SAT's formula does, but rule M3 in Core says `.infeasible`. M3 needs the same reading; Core is closed to me.

OTHER FINDINGS OF MINE LEFT RED: `onSeededMixedRowsTheSearchFindsTheOptimum(_:)` is set (b). `aRowThatEndlesslyManyPointsMissEndsTheSearch(_:)`: 10⁸x − 10⁸y + 100000003w = 5 with x, y unbounded does not end. `anEquationThatNoWholeActivityMeetsEndsWithoutRuleM3(_:)`: only when the caller switches M3 off; both models ran without an answer, the test itself has not run.

ONE TEST OF MINE was red in build 6's run through a wrong example: `aSideThatNoWholeActivityIsNearIsAnsweredAtOnce(_:_:)`. I replaced that model; on build 6's objects the probe answers both its models `.infeasible` in all 16 variants, at most one node each. The corrected test has not run.

WIDER SUITES on build 6: cut short at 252 s, 1,094 tests ended (1,145 on build 5). New reds against build 5: OPEN 2 and `aDeadlineEndsTheRun()`, a clock test, green when rerun alone.

CORPUS: all three ran on build 5, none on build 6, each alone in its own hold, all passed: `miplib3OptimaHoldOnTheReducedProblem` 69 s, `miplib3WithCutsPrimalNodes` 67 s, `miplib3WithCutsDualNodes` 42 s.

LEAN: /private/tmp/claude-501/s/149215044765/scratchpad/rep-whole/lean/WholeRows.lean, not compiled by me. W1 `taken_is_in_the_moved_row`, W2 `the_bound_of_the_moved_problem_holds`, W3 `no_point_of_the_box_is_taken`, W4 `a_refused_fixed_row_empties_the_box`, W5 `a_split_at_the_value_splits`, W6 `a_whole_sum_is_exact`, W7 `the_units_cover`, W8 `no_multiple_no_point`; new W9 for the reading: `reading_grows`, `reading_grows_slowly`, `beyond_the_reading_stays_beyond`, `a_whole_side_is_not_moved`, `a_computed_side_keeps_its_points`; refuted R1 to R3. W9 was written after the correction's code, before its build.

NOT CHECKED: no release build, no whole test target. Bounds of integer columns still have the checker's 1e-6·|bound|.

DECISIONS TAKEN ALONE: the narrow allowance is for the model's own rows only; cuts, reduced rows and the final gate keep the wide one. Values within 1e-6 of a whole number are judged as that number. A node without a point closes before branching, but not where it carries a `proofOrigin`. A limit of 10,000 splits on columns without a bound (`splitsWithoutEnd`) is built in, but no test shows it is needed: keep or remove. Three swiftc compiles of the probe came on top of the six builds.
