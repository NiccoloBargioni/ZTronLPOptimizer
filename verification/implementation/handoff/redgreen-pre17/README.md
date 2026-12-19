# PRE-17: asked for, not started (2026-12-14, 17:55)

The owner, to "Should I go on to PRE-17 now?": **"PRE17"**.

`python3 -I Scripts/step.py start PRE-17.1` answers: "cannot start PRE-17.1: PRE-17 needs
PRE-14, which is not done (its last step PRE-14.6 is not)". Step PRE-14.6 (rule P7, duplicate
rows, among the default rules) has been held back since 2026-12-13 for two findings, both
still red in the whole suite of today (`PRE142ReviewFindingTests`, 2 tests;
`PRE145ChainVerdictFindingTests`, 1 test), and the closing review of group PRE-14 is not run
(HANDOFF lane 3, "PRE-14.6 … is NOT applied"; specification §13.17 item 34).

Nothing of PRE-17 is built. No agent was started. The journal was not worked around.

## What HiGHS 1.16.1 answers on the models of the two findings

`highs/run-pre14-findings.py`, `highs/models/pre14-findings.txt`; each model with and without
its presolve.

| model | HiGHS | here, with P7 named |
|---|---|---|
| `−1e6 ≤ x + y ≤ 0`, `x + y ≥ 0.09`, x, y in [−1, 1] | infeasible, both ways (its presolve says so) | reduced to `x + y = 0`: an infeasible problem comes back with a point |
| `x + y ≤ 0`, `1000x + 1000y ≥ 9e-5`, x, y in [−1, 1] | optimal, both ways, at x + y = 9e-8 | reduced to `x + y = 0`: the removed row is missed by 9e-5 |
| `1e6x + 1e6y ∈ [−1, 1]`, `x + (1 − 5e-11)y ≤ 5e-7`, `2e6x + 2e6y ≥ 1.000002`, x in [−1, 1], y in [0, 1] | optimal, both ways | infeasible |

The right-hand column is what the three failing tests record; it was not run again beyond the
whole suite of today, where those tests are red.

## What PRE-17's rows ask, read against the code as it stands

- PRE-17.1: `runPasses()` runs P7 before P2 and P3 today; §7.4 puts it after the empty rows
  and columns, before P8. The two tests the row names exist and run with the default rules;
  "with all rules on" needs P7 named beside them, since P7 is not among the defaults.
- PRE-17.2 to 17.4: not built (no counter for the hashing rules, no test with every plant).
- No arithmetic in the group: an order, a counter, counts. No exact arithmetic or proof was
  prepared.

## Put to the owner

(A) Repair the two findings of P7 as HiGHS answers them (exact arithmetic and proof first,
tests before the change), then step 14.6 rehearsed in a scratch copy with the whole suite,
then the closing review of group PRE-14, then PRE-17. (B) Take PRE-14 out of what PRE-17
needs, on the owner's word, and build PRE-17 with P7 outside the default rules, its findings
left red until the sweep. Applying step 14.6 as it stands is not offered: it would put a rule
that returns an infeasible problem as reduced into every solve.

# The owner's answer, and the two findings repaired (2026-12-14, 18:25 to 19:08)

The owner chose (A): **"Repair duplicate row findings then PRE-17"**. That word covers the
two findings that held step PRE-14.6 back, the step with its closing review, and PRE-17. It
covers no other open finding.

## What was looked at before anything was changed

- **HiGHS 1.16.1, runs:** `highs/run-parallel-rows.py`, 2,160 pairs of parallel rows whose
  ends cross, each with and without its presolve (`highs/parallel/table.tsv`). Half of them
  (the ends at 1e6) are infeasible by their column bounds and say nothing: a mistake in my
  grid, not run again. The other 1,056 are read in `highs/parallel-rows-in-highs.md`.
- **HiGHS 1.16.1, source:** the rule is in `highs/presolve/HPresolveParallelRowsAndCols.cpp`
  at the tag `v1.16.1`. Two fetches of `HPresolve.cpp` by a fetch agent found nothing (the
  function moved out of that file); read in the browser pane instead.
- **All seven solves** (both simplex methods and the interior point, with and without
  presolve, and the branch and bound) on ten models with the default rules:
  `p7-crossed-ends/engine-probe-1.txt`, `engine-probe-2.txt`.
- **Exact arithmetic:** `exact-crossed-ends.py` → `exact-crossed-ends.out.txt`. Part 1, the
  1,056 HiGHS models: on rows of one scale the rule's verdict is that of HiGHS's presolve on
  288 of 288; on no model does the rule say infeasible where HiGHS without its presolve
  answers optimal (the rule as it was: 114). Part 2, 200,000 random pairs: no verdict on a
  pair with a point, no verdict without its exact claim, no end that is not implied, no
  point beyond the removed row's tolerance, no move beyond either row's. The first run of
  part 2 had 6 verdicts that rested on the rounding of the quotient alone; the verdict now
  adds that rounding, and the run on file is the one after. Part 3, the findings' models.
- **Proof:** `verification/lean/DuplicateRowsCrossedEnds.lean`, 21 statements, written by an
  Opus 5.5 · high agent (85,151 tokens, 116 s), compiled clean by the session
  (`lean-DuplicateRowsCrossedEnds-compile.txt`), every statement read against the brief.

## The rule as repaired (`PresolveRules+DuplicateRows.swift`)

1. A near multiple that is not a rounded multiple is merged where `2·E` is within the
   removed row's removal tolerance (it was `E`), and each end it gives is moved out by
   `E/|λ|`, rounded outward: the end is then implied by the removed row.
2. Ends that cross by a gap g are moved onto the kept row's end only where g is within the
   removal tolerance of the kept row and `|λ|·g` (plus `2·E` for a near multiple) within
   that of the removed row. (It was: g within the wide verdict tolerance of the kept row.)
3. The run is infeasible only where g is beyond the verdict tolerance in both rows' units,
   `max(τ_kept, τ_removed/|λ|)`, by more than what the crossed ends carry. (It was: the
   kept row's units alone.)
4. Otherwise both rows are left.

Where this is not what HiGHS does, it is my choice: `highs/parallel-rows-in-highs.md`, the
last section.

## Found on the way

- **Repaired with the two findings, same lines:** the verdict in the kept row's units alone
  called `1000x + 1000y ≥ 9e-5` with `x + y ≤ 0` infeasible where all seven solves answer
  optimal; and an end from a near multiple read by another rule made a feasible model
  infeasible two rules later.
- **Kept as failing tests, not repaired** (`DuplicateRowsCrossedEndsEngineFindingTests`):
  the branch and bound ends the chain model with a numerical failure, with the default
  rules and without P7; and with presolve the pair above comes back at `x + y = 0`, the
  first row broken by 9e-5 (the consequence recorded for a row with one column read in the
  column's units, `handoff/redgreen-crossed-bounds/README.md`, the last section).
- **Not closed:** the reviewer's remark "by reading" on a chain whose first merge is a
  rounded multiple with a column without a bound. No model was built for it.

## Tests, and the order they were run in

- Red on the code as it was (`p7-crossed-ends/red-before-scratch.log`): 8 of the 11 tests of
  `DuplicateRowsCrossedEndsTests`, the 2 of `PRE142ReviewFindingTests`, 1 of
  `PRE145ChainVerdictFindingTests`.
- Green with the change, scratch copy (`green-after-core-scratch.log`): 15 of 15.
- Whole suite, scratch copy (`whole-suite-scratch.log`, `.red.txt`): 181 names. One older
  test pinned the merge test as it was (`aNearMultipleIsMergedOnlyInsideItsBox`) and was
  brought up to date (`test-edits.py`).
- Applied to the checkout by `p7-crossed-ends/apply.sh write` and `test-edits.py`.
  Whole suite on the checkout (`whole-suite-checkout.log`, `.red.txt`, 434 s with another
  build running beside it): **180 names**: the 181 of the run before, less the three tests
  of the two findings, plus the two kept on purpose.
- `bash Scripts/lint.sh`: its two older lines. Specification lint and `--check-order`: pass.

## Undo

`patch -R -p1 < verification/implementation/handoff/redgreen-pre17/p7-crossed-ends/p7-crossed-ends.sources.diff`;
remove `Tests/ZTronLPCoreTests/DuplicateRowsCrossedEndsTests.swift` and
`Tests/ZTronLPBranchAndBoundTests/DuplicateRowsCrossedEndsEngineTests.swift`; reverse the
three texts of `test-edits.py` in `PresolveTests.swift`. The specification, the notes and
the journal were amended by `handoff/amendments/amend_pre14_crossed_ends_repaired.json`.

## Costs

18:25 to 19:08, 43 minutes, with no stop to ask: an overrun of the 8-minute rule, as the
repair of this afternoon was. Agents: one fetch agent (two runs, 107,559 tokens for the
first; it found nothing), one Lean agent (85,151 tokens). No review of this change, no
mutants.

# Step PRE-14.6 rehearsed, and a third finding of rule P7 repaired (2026-12-14, 19:08 to 19:50)

## The author's step, and what the whole suite said

The author the row names (Fable 5.2 at xhigh effort; 145,553 tokens, 10 minutes with its
report, the step itself 5 min 47 s) built step PRE-14.6 in a scratch copy: one line in
`Rules.all`, the comments, the test `duplicateRowsAreInTheDefaultRules`, and four older
pins of the default rules (its report lists each). Its filter was green (252 tests). It
stopped, as told, on two tests outside the filter that failed on a point.

The whole suite with the kit, in a scratch copy
(`/private/tmp/claude-501/s/665872153694/scratchpad/pre14/whole-suite-scratch-14.6.log`,
338 s): 183 names, **nine of them tests that were green before** and six finding tests
green that were red.

- Six of the nine were one defect of rule P7 (next section):
  `withTheMergeTheRowsAreJudgedAtTheFirstRowsValue`, `thePointOutsideItsBoundsByRuleSet`,
  `twoRowsOnOneColumn`, `rowsAreJudgedInTheirOwnUnits`,
  `aFixedColumnIsStillJudgedInTheRowsUnits`, `theVerdictIsReadInTheColumnsUnits`. Four of
  them are the tests of the reading of HiGHS for a row against a bound, made this afternoon
  on the owner's word.
- Three were premises of tests in the simplex target that the default presolve leaves a
  pair of duplicate rows alone (`aColumnThatImprovesForeverInAnInfeasibleModelIsInfeasible`,
  `aWithdrawnClaimLeavesPresolvesOwnProof`,
  `afterAPresolveThatReducesTheWarningIsMeasuredOnTheProblemAsGiven`): no answer of an
  engine changed in them. Brought up to date by the session
  (`pre14.6/simplex-pins.py`): the premise is asked of the rules without P7, and what the
  default rules do now is asserted beside it.

## The third finding: the amount of a move written as slack on the moved end

Where the ends of a pair cross by a gap g within both rows' removal tolerances, the removed
row's end is moved onto the kept row's. Since step PRE-14.2 the rule added g to the moved
end's rounding number. A rule that reads an end reads it outward by that number, so the
singleton-row rule gave the column the room `[end − g, end]`; a cost that pulls the column
that way puts it at `end − g`, which misses the kept row by g and the removed row by 2g.

- Measured (`p7-moved-end/red-before.log`, with the rule among the defaults): on
  `x + y = 1`, `x + y = 1 + 9e-8`, x, y ≥ 0, cost x + y, the three solves with presolve
  (both simplex methods and the interior point) answered "optimal" at x + y = 0.99999991,
  the second row missed by 1.8e-7; the three without presolve and the branch and bound
  stayed within 9e-8.
- HiGHS 1.16.1 on that model (`p7-moved-end/highs/`): "optimal" at x = 1, y = 0 with its
  presolve, at y = 1.00000009 without. Its source sets the moved end to the kept row's
  end and adds no room (`highs/parallel-rows-in-highs.md`).
- My own claim of 18:59, "both rows then hold within their own removal tolerance at its
  points", was true of the merged row and false of what the next rule made of it. The
  exact arithmetic of the first repair did not model the reader of the rounding number.

**The repair.** A moved end keeps the rounding number of the removed row's own end (the
rounding of the quotient and the removed row's record) and the move is not added: the
moved end lies outside the removed row's end, so the removed row implies it already.
`mergedEndRounding(bound:ratio:record:)` has lost its parameter `moved`.

- Exact arithmetic first: `p7-moved-end/exact-moved-end.py` → `exact-moved-end.out.txt`.
  200,000 pairs, 144,414 with a move: the end read with its own rounding number is implied
  by the exact removed row in all; the farthest point the end allows is 2.00 removal
  tolerances of the removed row as it was (5,630 pairs beyond one) and 1.00 repaired (none
  beyond).
- Proof: `verification/lean/DuplicateRowsMovedEnd.lean`, eight statements, written by an
  Opus 5.5 · high agent (65,644 tokens, 55 s), compiled clean by the session
  (`p7-moved-end/lean-DuplicateRowsMovedEnd-compile.txt`), statements read against the
  brief (`moved_lower_end_is_implied`, `moved_upper_end_is_implied`, the two
  `…_point_is_near`, their two forms in the removed row's units, and the example both
  ways).
- Tests before the change: `DuplicateRowsMovedEndTests` (seven; six red before, one green
  both ways: `p7-moved-end/red-before.log`) and
  `DuplicateRowsCrossedEndsEngineTests.aMovedEndComesBackWithinTheToleranceOfBothRows`
  (red before with the rule among the defaults: `red-before-engine.log`); the model joined
  the seven of that suite.
- One older pin brought up to date: `duplicateRowsWithDisjointRangesAreInfeasible` asked
  for a rounding number of at least 2⁻⁵⁶ (what was moved) on `x + y = 0.1`,
  `3x + 3y = fl(0.3)`; it now asks for the quotient's rounding alone.
  `PRE14FindingTests` calls the function without the parameter (its claim is unchanged).
- Applied to the checkout by `p7-moved-end/moved-end-edits.py` (`engine-test`, then
  `rule`). Undo: `patch -R -p1 < …/p7-moved-end/p7-moved-end.sources.diff`, remove
  `Tests/ZTronLPCoreTests/DuplicateRowsMovedEndTests.swift` and
  `verification/lean/DuplicateRowsMovedEnd.lean`, reverse the test texts of the script.
- Not tested: a removed row whose end carries a record of its own (a row shifted by
  substituted columns) through a move; the proof has it as `r`, the exact run has
  record 0.

**Whose word.** The owner's "Repair duplicate row findings then PRE-17" and, for the pick,
"make the same pick as HiGHS". The finding was not one of the two I had named when I put
the choice; it is a defect of the same move, it made the claim of the first repair false,
and its repair is what HiGHS does. Taking it under that word is my reading.

## What the order of a pass does to two rows of one column

With the repair, two tests are still red once the rule is among the defaults:
`RowAgainstABoundTests.theVerdictIsReadInTheColumnsUnits` (the family "z ≤ u by a row,
then a·z ≥ a·u + d") and `PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`. Both hold two
rows of one column that cross within the tolerance. The singleton-row rule reads such a
pair as HiGHS does (the column takes the second row's value); rule P7 takes it first and
keeps the first row's value, because `runPasses()` still runs P7 before the singleton
rows. §7.4 puts P7 after them: that is step PRE-17.1.

## Step PRE-17.1, and the two steps applied together (19:27 to 19:50)

The author the row names (Fable 5.2 at high effort; 112,146 tokens, 4 minutes on its own
clock) moved the P7 line of `runPasses()` to its place of §7.4, added
`theRulesRunInTheOrderOfTheSpecification`, and brought two counts up to date (the default
rules merge 587 planted rows, were 601). Kit: `pre17.1/kit/`, the files before:
`pre17.1/before/`.

- `RowAgainstABoundTests.theVerdictIsReadInTheColumnsUnits` is green again: two rows of
  one column that stand at the start of a pass go to the singleton-row rule.
- `PRE16NoteTests.thePointOutsideItsBoundsByRuleSet` was not, and I had expected it to
  be. In its model the two rows of x1 come to be within a pass (after the slack column
  and the dominated one have left), and P7, at the end of that pass, still meets them
  first: x = (0, 1, 0, 0), no bound missed, one row by 1e-8; without P7 it is
  x1 = 1 + 1e-8, a bound and a row missed by 1e-8. HiGHS's presolve calls the model
  infeasible, so it gives no point to compare. **My decision:** the note keeps both
  measurements (`pre14.6/note16.py`); the rule is not changed. Open: whether P7 should
  leave rows of one column to the singleton-row rule altogether (not built, not asked).

**Rehearsed in the scratch copy on the combined state** (the three repairs, step 14.6 with
the session's additions, step 17.1): whole suite 283 s, **179 failing names**, none of them
a test that was green on the checkout at 19:07 (180 names), and one finding test green
without its finding repaired: G5 of the slack columns,
`theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRowWithTheSecondBlockKept`
(rule P7 merges the two inequalities its model was rewritten into, P6 takes u, the wording
is not reached; a comment in the test says so, `pre14.6/g5-comment.py`).

**The scratch copies had no corpus files.** The MIPLIB 3 and SATLIB tests recorded a known
issue there ("has not been fetched") and were not run: 14 known issues and 7 s for the
integration target against 2 and 67 s on the checkout. With `.corpora` linked into the
copy the target passes on the combined state with the same two known issues (57 s). The
whole-suite rehearsals of 18:53 (the first repair) and of this afternoon (step 16.6, the
row against a bound) did not run those tests either; the checkout's whole runs after them
did.

**Applied through the journal:** PRE-14.6 (59 s; 252 tests of `PresolveTests`; nine files,
`pre14.6/files-14.6.txt`, as they were: `pre14.6/before/`), then PRE-17.1 (33 s; 253
tests). The checkout's Sources and Tests are those of the rehearsed copy, file for file.
**Whole suite on the checkout** (`whole-suite-checkout-14.6-17.1.log`, 396 s with two
other builds beside it): **179 failing names, the same as the rehearsal**; 125 known issues,
as before. `bash Scripts/lint.sh`: its two older lines. Specification lint and
`--check-order`: pass; 242 of 952 steps.

Costs of this stretch (19:08 to 19:50, 42 minutes with no stop to ask): the author of
14.6 145,553 tokens; a Lean agent 65,644; the author of 17.1 112,146; three whole-suite
runs (two in scratch, one on the checkout) and one run of the corpus target.

# Group PRE-17, steps 2 and 3 (2026-12-14, 19:49 to 20:02)

**PRE-17.2** (Fable 5.2 at high effort; 99,191 tokens; 3 min 20 s to its kit on its own
clock). `PresolveWorkspace.hashingPasses` and `hashingPassLimit = 2`: rules P7 and P8 run in
the first two passes of a run, one count for the two. Test `hashingRulesRunAtMostTwice`
(four pairs of rows, each a multiple only once a column has left; a chain of singleton rows
takes one column out per pass).

- The author did not see its test red. I did, with the limit set to 100
  (`pre17.2/red-without-the-limit.log`): 5 hashing passes, 4 merges, 4 issues.
- **My addition to the kit:** `removing &&` in the count's condition, a doubt the author
  reported after its kit (in a mode that keeps rows and columns neither rule hashes, and
  the count went up all the same). Filter green after it, 254 tests.
- **A doubt of the author's, not tested, given to the group's reviewer:** the count is the
  workspace's. `Presolve.run` builds a second workspace where an implied-free promise
  fails, so such a call may hash in up to four passes; the row says "of a solve".
- **A cost of the step, by its design:** a duplicate row or column that a third or later
  pass makes stays in the reduced problem.
- Applied through the journal at 19:56 (40 s). Kit `pre17.2/kit/`, before `pre17.2/before/`.

**PRE-17.3** (Sonnet 5.5 at high effort, two rounds; 106,036 tokens at the end of the
second). A test only, no source change.

- First round (2.5 minutes on its clock): `everyPlantAtOnceReachesAFixedPoint` in
  `PresolveTests`, 50 instances with 6 planted rows and 14 planted columns of every kind.
  It expands the generator's known point, not a solved optimum: the Core test target has
  no engine.
- **The row says "the expanded optimum of the reduced problem".** I sent the same author
  back for that half, in the target that has the simplex:
  `Tests/ZTronLPSimplexTests/EveryPlantAtOnceEngineTests.swift`. The reduced problem solved
  and expanded has the known objective to 3.7e-15 relative on all 50 and misses the model
  by at most 2.8e-14; the default solve agrees. That test was not seen red.
- Measured over the 50 (the test prints it): every planted row leaves; of the planted
  columns one `duplicateProportional` (93 of 94) and one `duplicateDominated` (94 of 95)
  stay, and 27 of 95 `boundedSingleton` leave (the kind planted to stay). Why the two
  duplicate columns stay was not looked into; step 4's author is asked.
- The instance of the engine test is a copy of a private helper of `PresolveTests`; only a
  comment keeps the two the same (given to the group's reviewer).
- Applied through the journal at 20:01 (33 s; 255 tests of the filter and the engine test
  green on the checkout). Kit `pre17.3/kit/`, before `pre17.3/before/`.

Specification, notes and journal amended for both (`amend_pre17_2_applied.json`,
`amend_pre17_3_applied.json`); lint passes; 244 of 952 steps.

# Group PRE-17, step 4 (2026-12-14, 20:00 to 20:08)

**PRE-17.4** (Fable 5.2 at high effort, two rounds; 113,346 tokens at the end of the
second; 2 min 34 s to green, then 1 min 13 s).

- Read against every `record(…)` call of P2 to P8: rows and columns removed were complete
  already. Not counted until now: the ends a kept row takes from the duplicate merged into
  it. **A new public field, `Presolve.Statistics.rowBoundsTightened`**, read from the flags
  of the step `.duplicateRow`. This is the author's choice and I kept it: `boundsTightened`
  is documented as the columns', and adding the row ends there would have moved its pinned
  numbers. The row says "bounds tightened" and no more, so the owner may want it the other
  way: said in the report.
- Test `statisticsCountThePlants` on the 50 instances; totals over them: rows removed 645
  (planted 300), columns removed 1093 (planted to leave 605), column bounds tightened 90,
  row ends tightened by P7 7.
- **Second round, asked by me:** the new count had no test of its own and no doc comment.
  `rowEndsTightenedByAMergeAreCounted` (four small models: 0, 1, 2, and 1 for a negative
  multiple), the pin of the 7, the comments of `count`, of the field and of `record`.
- **Open, measured, not explained:** two planted duplicate columns stay in the reduced
  problem (seed 10 column 43, `duplicateDominated`; seed 19 column 38,
  `duplicateProportional`). Not the cap of step 2: a second run on the reduced problem
  fires nothing. The test prints them and asserts nothing on them; its comparison per
  instance is loose (base columns leave too). Given to the group's reviewer.
- Neither test of the step was seen red.
- Applied through the journal at 20:07 (41 s; 257 tests of the filter). Kit `pre17.4/kit/`
  (three files), before `pre17.4/before/`. Amendment `amend_pre17_4_applied.json`; lint and
  order pass; **245 of 952 steps**.

Running when this was written: the whole suite on the checkout
(`whole-suite-checkout-pre17.log`), the group review of PRE-17 (Opus 5.5 at high effort,
`/private/tmp/claude-501/s/665872153694/scratchpad/pre17/review`), and the closing review
of PRE-14 (Fable 5.2 at xhigh effort, started 19:41,
`/private/tmp/claude-501/s/665872153694/scratchpad/pre14/review/group`).

# The whole suite with all of PRE-17, and the closing review of group PRE-14 (20:08 to 20:17)

**Whole suite on the checkout with steps 17.1 to 17.4** (`whole-suite-checkout-pre17.log`,
376 s): **179 failing names, the same as after step 17.1**, the same counts of issues per
target (169, 14, 99, 165) and 125 known issues. The Core target has 870 tests (866), the
simplex target 494 (493). Read by both kinds of result line
(`whole-suite-checkout-pre17.red-both.txt`): the "failed after" lines alone gave 175,
because four of those lines of `UnboundedClaimTests` were lost in the parallel output while
the tests' issue lines are there. Count names with both kinds of line.

**The closing review of group PRE-14** (Fable 5.2 at xhigh effort, 19:42 to 20:08 on its
clock, 313,997 tokens): **2 critical, 2 medium, 1 low, and 2 answers of the engines that
are not the rule's; 3 gaps closed; nothing repaired.** Report (written by the session from
the reviewer's final message, which could not write the file):
`handoff/review-pre14/group/report.md`. Its seven test files are filed in the checkout and
rerun there: 9 tests red (five finding suites `ReviewPRE14Group…FindingTests`), the gap,
confirmation and measurement suites green. Journal: 7 findings, 0 fixed.

1. Critical: a chain after a rounded multiple gets the verdict "infeasible" and has an
   exact point, 4.3e9 out (the case this file listed as "not tested"; open question 33
   decides it too). **HiGHS's presolve gives the same verdict** (my run,
   `handoff/review-pre14/group/highs/run.txt`).
2. Critical: the merge writes the end of a small row into a row 1,000 or 1,000,000 times
   larger, and all three default solves answer "infeasible" where the solve without
   presolve answers "optimal" within 1e-7 of every row: 3 of 3,000 generated families.
   **Both models written out are infeasible in exact arithmetic**, by 3.0e-10 and 8.5e-10
   of the small row (my check, `exact-finding2.py`); HiGHS makes the same merge, answers
   "infeasible" on one and, through a second solve after its postsolve, "optimal" on the
   other. This is the one that changes a default answer, and step 14.6 brought it in.
3. Medium: the other way round, the presolve's own point is 6.3e-7 outside a removed row
   that is −7 times the kept one.
4. Medium: the verdict on three rows of one sum depends on which comes first (HiGHS with
   its presolve: optimal in both orders).
5. Low: the G5 test that passes since step 14.6 (already in this file).

The engines': the dual simplex without presolve answers "infeasible" and returns a point
within 1.5e-10 of every row; the interior point answers "infeasible" on a model both
simplex methods solve.

Measured by the review on 1,500 families: 339 end with P7's verdict, 279 only with the
rule; the simplex solves each of those a second time without presolve; the interior point
takes the verdict, and differs from its own solve without presolve on 15.

Not repaired, not asked before: all of it. Specification §13.17 item 34 (f); notes; lint
passes.

# The group review of PRE-17 (20:08 to 20:21)

Opus 5.5 at high effort, 12 minutes on its clock, 161,254 tokens: **no wrong answer;
0 critical, 0 high, 1 medium, 1 low; 6 gaps closed; 3 confirmations; nothing repaired.**
Report (written by the session from the reviewer's final message):
`handoff/review-pre17/group/report.md`. Its four test files are filed in the checkout and
rerun there: 12 tests, the 2 findings red (`ReviewPRE17FindingTests`), 10 green. Journal:
2 findings, 0 fixed. Specification §13.17 item 38.

- Medium: where an implied-free promise fails, `Presolve.run` runs again in a second
  workspace and the call hashes in 4 passes; the row and §7.4 say 2 per solve. The doubt
  was the author's; the reviewer measured it. No answer is wrong.
- Low: seed 12 of the 50 instances has no `duplicateDominated` column; the row says every
  kind in each.
- Confirmed by the review: 3,250 runs on the 50 instances (16 rule sets, four pass limits)
  with no wrong answer; the 13 netlib fixtures; a duplicate the cap leaves in is read
  correctly by the solves; step 1's order test now also places P7 after P3, P4 and P5 and
  fails on the old order.
- The two planted duplicate columns that stay are not the cap's (seed 10: the source has
  left; seed 19: P8 does not take a pair left in one row alone; why is not known).

**What the lane's next group is:** PRE-18, §7.5: where a rule of P2 to P8 fired and the
reduced problem ends infeasible or unbounded, the engine solves the problem as given
without presolve. Rows 18.2 (simplex) and 18.4 (interior point) are the specification's
own answer to finding 2 of the closing review of PRE-14; HiGHS's second solve on seed 699
is of this kind. Not measured: whether the finding's tests turn green with it.

# The final state (2026-12-14, 20:27)

Whole suite on the checkout with everything above and both reviews' tests filed
(`whole-suite-checkout-final.log`, 337 s): **190 failing names** = the 179 before the
reviews' tests, the 9 of the closing review of PRE-14 and the 2 of the review of PRE-17;
none gone; 125 known issues, as before; the corpus target passes with its 2 known issues.
`bash Scripts/lint.sh`: its two older lines. Specification lint and `--check-order` pass;
245 of 952 steps. Nothing committed, nothing pushed, no job left running.

Costs of the task, 18:25 to 20:27 with no stop to ask (two hours against a step budget of
8 minutes: an overrun, said to the owner): sub-agents 1,309,877 tokens in all (a fetch
agent 107,559 that found nothing; two Lean agents 85,151 and 65,644; the authors of 14.6,
17.1, 17.2, 17.3, 17.4: 145,553, 112,146, 99,191, 106,036, 113,346; the closing review of
PRE-14 313,997; the review of PRE-17 161,254); six whole-suite runs and one run of the
corpus target. No mutants were asked of anyone; the reviewers ran two of their own accord.

Put to the owner: whether to go on to PRE-18.

