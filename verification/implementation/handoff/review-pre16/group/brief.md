# Closing review of group PRE-16: duplicate columns, the merge and its postsolve (presolve rule P8)

You are the reviewer the rows name for this group (the whole group: steps PRE-16.1 to
PRE-16.6). The package is a linear and mixed-integer solver in Swift 6 with Swift Testing.
Rule P8 of the presolve treats two continuous columns that are multiples of one another
(`a_k = λ·a_j`). Where their costs are not in the same ratio, one of the two is fixed at a
bound (the domination, group PRE-15, reviewed). Where they are, **this group makes one
column of the two**: `z = x_j + λ·x_k` takes the place of x_j with the range of z, column k
leaves, and the postsolve splits z again. With step 6 the rule is **among the default
rules** (`Presolve.Options.Rules.all`): it now runs on every solve of every engine.

- **PRE-16.1** `mergedBounds(_:_:ratio:)`: the range of z.
- **PRE-16.2** `mergeProportional(kept:removed:ratio:)` and its four tests (costs, merged
  range, a merged column without bounds, columns), called from `duplicateColumns()`; the
  step `.mergedColumn`.
- **PRE-16.3** `Presolve.splitMergedColumn`, `expandPrimal`, `expandPrimalRay`,
  `unboundedColumnRay()` through a merge.
- **PRE-16.4** `reducePrimal`.
- **PRE-16.5** `expandBasis` (four forms) and `reduceBasis`.
- **PRE-16.6** the rule joins `.all`; **a repair** of `impliedFreePromisesHold()`
  (`PresolveRules+FreeColumnSingletons.swift`), which skipped a merge step; the tests of
  older rules whose small models hold two proportional columns pinned to the rules before
  P8.
- **Before step 6, the same day: the rule on bounds that cross.** Not a step of the rows; the
  owner's decision (next section). `CompiledLP.boundsCross` (`CrossedBounds.swift`) takes the
  tolerance as an absolute number; `PresolveWorkspace.singletonRows()` judges a row with one
  column that asks for a value outside the column's bounds with the column at the end of its
  bounds, by the check of a row with no column left (`singletonRowHolds`,
  `emptyRowViolation`). It runs in every solve of every engine.

Steps 1 to 5 were each reviewed on their own (Opus 5.5): `step-reviews/PRE-16.k/report.md`.
Nothing they found was repaired but the defect of `impliedFreePromisesHold()` (step 6).
**This review is of the group as a whole, of step 6 and of the rule on bounds that cross**,
which no one has reviewed.

## Why the rule on bounds that cross exists

When step 6 was first rehearsed, the engines answered "optimal" on a model without a point:
`x + y = 1e8` and `x + y = 1e8 + 1` with x, y ≥ 0. P8 makes one column z of the two; the two
rows are then two rows on one column, and v0.1's rule read bounds that cross by at most the
feasibility tolerance times (1 + |bound|) as one value, the midpoint. The owner's decision:
do as HiGHS does. HiGHS 1.16.1 (its source read; 32 models run with and without its
presolve: `crossing/README.md`, `crossing/highs/`) takes the tolerance as an absolute number,
1e-7, and judges the second of two rows on one column in that row's own units, with the
column at the first row's value. Built in two parts (`crossing.diff`):

1. `CompiledLP.boundsCross`: crossed when `lower − upper > tolerance`. `normalizeBounds`
   reads it; within the tolerance the two bounds become one value, the midpoint.
2. `singletonRows()` returns a reason when the problem is infeasible. For a continuous column
   (or an integer one without `.integerRounding`): a row whose own bounds cross beyond (1) is
   infeasible, within it the row's value is the midpoint; a row that asks for a value outside
   the column's working bounds is judged with the column at the end of its bounds nearest to
   the row: `singletonRowHolds` substitutes that value, asks `emptyRowViolation` (the
   feasibility tolerance, or four units in the last place of what was moved where that is
   more, plus the accounted rounding) and restores the row. Where the row holds, the column
   is fixed at that end; where not, the problem is infeasible.

The first reading built, the absolute tolerance on the two bound values alone, refused 6 of
2,000 healthy rows (`noEmptyRowThatHoldsIsRefused`) and disagreed with HiGHS on 5 of 13
models; part 2 replaced it. Exact arithmetic came first (`crossing/exact-*.py` and their
outputs), then two proofs over the rationals (`CrossedBounds.lean`,
`SingletonRowAtTheBoxEnd.lean`), compiled clean.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/group`.

- `pkg/` is a full copy of the package with the whole group applied. Build, run, change and
  break it as you like. The first build is a full one (about 90 s); run **one swift command
  at a time** (the machine has 8 cores and other work on it), and prefer a test you write to
  a mutant you build. `swift test --filter ZTronLPCoreTests.PresolveTests` runs the group's
  tests (251, all pass); `swift test --filter CrossedBound` runs the rule's
  (`CrossedBoundsRuleTests`, `CrossedBoundTests`, and in the simplex target
  `CrossedBoundsEngineNoteTests`, green, and `CrossedBoundsEngineFindingTests`, red on
  purpose). Suites that are red on purpose (open findings kept as failing
  tests): `ReviewPRE163FindingTests` (this group's, see below), `PRE15FindingTests`,
  `ReviewPRE15GroupFindingTests`, the `PRE14…Finding…`, `PRE13FindingTests`,
  `PRE12FindingTests`, `ReviewPRE1…FindingTests`, `PresolveReviewFindingTests` suites and
  others of earlier groups and of the cuts. The whole suite takes five minutes and is red
  on purpose elsewhere: run a filter.
- `logs/whole-with-the-group.red.txt`: the names of the tests that are red in the whole
  suite on this state (174); `logs/whole-with-the-rule-before-step6.red.txt`: with the rule
  on bounds that cross and before step 6 (177); `logs/whole-before-the-rule-and-step6.red.txt`:
  before both (178; three more, the `PRE166…Finding…` suites, were filed after that run and
  are green now).
- `spec.md`: §4.3 (the check of a row with no column left), the promise of rule P6 and the
  rule on bounds that cross (§7.2), rule P8, §7.4 to §7.6, the rows of PRE-15 and PRE-16 as
  they stand, and items 27, 28 and 35 to 37 of the open questions (37 (6) and (7) are this
  day's).
- `notes.md`: the notes on the merge and its postsolve, on the domination, on the implied
  free columns (P6) and their promise, and on `PresolveWorkspace`.
- `before/`, `after/`, `group.diff`: the files the group and the rule changed, before step 1
  and now. `crossing.diff`: the rule on bounds that cross alone (five source files, the older
  tests it brought up to date, its two new test files). `step6.diff`: step 6 alone, on top of
  the rule (four source files, six test files).
- `crossing/`: `README.md` (the owner's words, the table of HiGHS's answers, what was built),
  the exact arithmetic, `highs/` (the 32 models; `highs` 1.16.1 is installed at
  `/opt/homebrew/bin/highs`: `highs --presolve off model.lp`, nothing to download),
  `probe-old-rule.log` (the simplex on the models with the rule as it was).
- `CrossedBounds.lean`, `SingletonRowAtTheBoxEnd.lean`: the rule's two proofs.
- `DuplicateColumnsMerge.lean`, `lean-report.md`: the proof the group rests on, over the
  rationals (core Lean 4 at `/opt/homebrew/bin/lean`, no Mathlib). `ImpliedFreeColumns.lean`:
  the proof of P6's promise.
- `author/`: the author's brief and two reports, the exact arithmetic run before the proof.
- `step-reviews/`: the five step reviews, with their findings, gap tests and mutants.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## Known already — do not spend your time finding these again

Each is on file and is the owner's to decide. Judge whether the description and the test
are right, and what else follows from them; do not re-derive them.

1. **On planted seed 29 the default rules record a column as improving forever on a
   problem with an optimum** (review of step 16.3; `ReviewPRE163FindingTests`, red). It is
   open question 28 (the zero-cost reading) reached through a merge: two one-sided columns
   merge into a column without bounds, P6 takes it, the cost left on column 0 is −2.4e-16.
   The simplex refuses the record (`Simplex.presolveRayHolds`), solves again without
   presolve and warns. With step 6 seed 29 is solved a second time by both simplex methods
   and by the interior point (`PresolveRayCheckMeasurementTests`,
   `PresolveRayCheckInteriorPointMeasurementTests`: four seeds of 100 where three were).
   **The branch and bound was never run through the rule by anyone, and the interior point
   only by that measurement**: that is yours (item 2 below).
2. **The promise of rule P6 and a merge** (review of step 16.2, one high and one medium):
   `impliedFreePromisesHold()` skipped a merge step. Repaired in step 6. Of the four tests
   that were red for it (`PRE16FindingTests`, `ReviewPRE16Step2FindingTests`), two are green
   by the repair (`aPromiseOverTheKeptColumnIsNotCalledBroken`,
   `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise`). The two over the removed column
   were built on a row with one column that made bounds cross and collapse to a midpoint;
   the rule on bounds that cross now fixes that column at the end of its bounds: one is
   green by that rule alone, the other was rewritten to say so
   (`aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds`). **So no test on
   file shows any more that the repair's reading of the removed column matters: is there
   still a problem on which it does?** **The
   repair has no proof of its own**: it rests on two proved facts read together (the split
   puts each column inside the bounds the step carries; the promise holds over a box).
   **Judge it hardest** (item 3 below).
3. **Which pairs are merged** is the session's decision, written into the rows before the
   build (open question 36): costs a rounded product or within the dual tolerance times
   `min(1, |λ|)`; the columns by the residual test of the switch
   `Presolve.Options.nearDuplicateColumns`; a merged column without bounds only where the
   split of 0 leaves both columns on a bound. The switch reads the costs too (one knob).
4. **The open findings of PRE-15** (open questions 31, 34, 35; `PRE15FindingTests`,
   `ReviewPRE15GroupFindingTests`: a rounded multiple fixed far out; a near multiple fixed
   through the range and the sign of its reduced cost; several near multiples into one
   column) reach every solve since step 6.
5. The gaps the step reviews closed (`ReviewPRE161GapTests`, `ReviewPRE164GapTests`,
   `ReviewPRE165GapTests`, `ReviewPRE165SimplexProbeTests`), and: two of the four mutants
   of the review of step 16.1 were run by no one; costs 5e-8 apart are neither merged nor
   fixed (`PRE16NoteTests`).
6. **Step 6 changed fifteen older tests of `PresolveTests`, nine of them pinned to the rules
   before P8** (`beforeDuplicateColumns`; two more with the option set written out): their
   small models are decided by P8 before the rule under test shows anything. What the
   default rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.
   The invariant test `postsolvedDualsAreOptimalOnConstructedProblems` got an exception:
   on a seed where P8 fired, any column whose reduced cost at the known duals is 0 may come
   back elsewhere than the known point has it (the steps are not read there). **Judge the
   pins and the exception** (item 6 below).

7. **The rule on bounds that cross answers otherwise than HiGHS in two places, on purpose**
   (`CrossedBoundsRuleTests.whereThePackageAnswersOtherwiseThanHiGHS`). From 2²⁷ on, a
   crossing of up to four units in the last place is read as rounding (the floor of the
   empty-row check, decided by the owner on 2026-12-12): `z = 1e12`, `z = 1e12 + 1.2e-4` is
   one value here and infeasible in HiGHS; `0.1·z = 1e11`, `0.7·z = 7e11` (feasible in
   intent) is solved here in both orders, HiGHS answers both ways. And `1e6·z ≥ 1e6 + 0.05`
   with z ≤ 1 is infeasible here, where HiGHS answers "optimal" by missing the bound by 5e-8.
8. **The engines without presolve disagree with HiGHS on three models, with the rule and
   before it** (`CrossedBoundsEngineFindingTests`, red; the answers as they are:
   `CrossedBoundsEngineNoteTests`; `crossing/probe-old-rule.log`). `1e6·z = 1e6`,
   `1e6·z = 1e6 + 0.05` is answered "optimal" by both simplex methods, with presolve too:
   the presolve says "infeasible", and the session's reading is that the simplex then solves
   again without presolve and its engine accepts the point (**check that reading: is it
   what the driver does, and why?**). `0.1·z = 1e8`, `0.7·z = 7e8` and `0.001·z = 1`,
   `0.001·z = 1 + 5e-8` are answered "infeasible" without presolve where HiGHS says
   "optimal". The interior point was not run on these models.
9. **Step 6 changed `InfeasibleModelTests.anImprovingEmptyColumnDoesNotMakeAnInfeasibleModelUnbounded`**:
   with P8 the presolve answers "infeasible" itself on that model, without a crossover and
   so without a dual ray; the test now asks the engine without presolve for the ray. Judge
   whether a caller loses something it had (an "infeasible" without a certificate where
   there was one).

## What to judge

1. **Each step against its row** (`spec.md`): is what the row asks built, is the row's named
   test the row's claim, and where the build departs from the row, is the departure named in
   the row as it stands now? Step 6 above all.
2. **The rule on every solve.** No caller names the rule any more. Run the engines with
   their default options on problems that hold proportional columns and compare with the
   same solve with `Presolve.Options(rules: .all.subtracting(.duplicateColumns))` and with
   presolve off: `Simplex` (both methods), **`InteriorPoint`**, **`BranchAndBound`** (integer
   columns must never be merged or fixed by this rule; continuous duplicates beside integer
   columns; node problems, cuts and warm starts through a presolve that merges). Status,
   objective, the point's violation on the problem as given, duals and basis where the
   engine returns them. Use the planted family (`duplicateColumnInstance` /
   `PRE15NoteTests.instance`), the netlib fixtures (`NetlibFixtures`: does any instance
   hold proportional columns, and is each answer the pinned one with the rule on?), and
   small problems of your own with λ < 0, with a free merged column (`x⁺ − x⁻`: the most
   common duplicate in practice), with three and more multiples, and with duplicates of
   mixed cost ratios (a merge and a domination in one call). Look for a wrong answer first;
   then for a solve that now re-solves without presolve (the warning
   `refusedPresolveRay`) or warns where it did not, and count them.
3. **The repair of `impliedFreePromisesHold()`** (`step6.diff`). The claim: walking the
   steps backwards, at a merge step the removed column is present again with the bounds it
   left with and the kept column is read with the bounds the step carries; a row P6 took
   after the merge reads the merged column with its final bounds. Find the smallest
   problem on which the promise is called kept and a column comes back outside a bound by
   more than the tolerance, or called broken where it is kept (a lost reduction, or a
   second run that answers differently). Where to look: a kept column whose bounds were
   tightened between P6's step and the merge, or after the merge (the final bounds of z
   against the bounds the step carries: `xl[kept]` after a singleton row moved it); a chain
   (three columns into one, a P6 step between the two merges); a removed column that was a
   kept one earlier; a kept column that left later (fixed, dominated, slack, P6, forcing
   row) and what `present` and the box then say of it; the removed column's working bounds
   (`xl[removed]`, `xu[removed]`) against the step's `removedLower`, `removedUpper`: can
   they differ; λ < 0; a merged column whose split takes a column to the bound nearest
   zero rather than into the range the promise read; the copy of the two bound arrays on
   every call (cost on a problem with no merge). Is the doc comment of the function true
   of the code?
4. **The parts together.** What no step review could see: a merge and then P5, P6, a
   forcing row or a singleton row on the merged column, and the postsolve of each through
   the merge (point, duals, basis); `expandDual` through a merge when the costs are in
   ratio only within the dual tolerance (the removed column's reduced cost is off by the
   cost residual: how far can dual feasibility of the expanded pair be from the reduced
   pair's, and is that inside what the engines' answer check allows); a merged column that
   the domination then fixes; a kept column that a later merge removes; `reducePrimal`
   then `expandPrimal` of a warm start; statistics and `usedRulesBeyondV01`.
5. **Cost and termination** (§7.4's promise). The detection now runs at the end of every
   pass of every solve: measure the presolve's time with and without the rule on the
   largest problems at hand (the netlib fixtures, the largest planted or generated
   instances; a problem with many singleton columns of one row, which are all multiples of
   one another), and the number of passes. Is there an input on which the pass loop does
   not end, or on which the rule is quadratic?
6. **The pins and the exception of step 6** ("Known already" 6). For each pinned test: is
   it true that the rule under test has nothing to show under the default rules now, and
   is the default's new answer on that model right (`duplicateColumnsAreInTheDefaultRules`)?
   Does a pin hide a defect of the merge (a model the default now answers wrongly, a basis
   that is not optimal)? Is the exception in the invariant test narrower than it could be,
   and does the test still fail when a merge's split is wrong (build the mutant or say by
   reading)? Tests outside `PresolveTests` that run the default presolve on models with
   proportional columns and went on passing: do any pass for a different reason now?
7. **The tests.** The changes to the code that no test notices, for step 6 and for the
   group together: `.duplicateColumns` taken out of `.all`; each of the three lines of the
   repair's `case .mergedColumn`; the kept column read with the merged range instead of the
   step's bounds; `present[removed]` left false. For each a test that passes on the code
   and fails on the change.

8. **The rule on bounds that cross** (`crossing.diff`). Judge it as hard as item 3: it has
   had no review and it says "infeasible" on every solve.
   - *A healthy model refused.* The owner's standing rule: a defense must not refuse a
     healthy case. Find a model that has a point (in exact arithmetic, or within the
     tolerances any solver grants) and that the package now calls infeasible where it did
     not before. `boundsCross` is read by `normalizeBounds` for every column, by rule P5, by
     both engines and by the simplex driver, and its tolerance no longer grows with the
     magnitude. Bounds the presolve computes itself can cross by rounding at a large
     magnitude: tightened through an activity (P5, forcing rows), the range of a merged
     column (`mergedBounds`, products with λ), a slack column's widened row, a duplicate
     row's quotient, P6; the bounds the branch and bound sets at a node; an integer column
     without `.integerRounding`. `noEmptyRowThatHoldsIsRefused` (2,000 rows, green) covers
     rows with one column, not those.
   - *A model without a point accepted.* Through the end of the bounds: a row within the
     tolerance in its own units fixes the column at the end; what then of the other rows on
     that column, and of n such rows in a chain (does the miss add up beyond what the
     engines' answer check grants on the expanded point)? Through the midpoint of a row's or
     a column's own bounds crossed within 1e-7. Through the floor: how far, in the units of
     the column, can a row be missed by it for a coefficient far from 1?
   - *`singletonRowHolds`* saves six numbers of the row, calls
     `substitute(row:coefficient:value:)`, reads `emptyRowViolation`, restores. Read
     `substitute`: does it change anything else (activity counts or caches, the column's
     count or its entries, a cost shift or the objective's constant, the record of steps,
     the statistics, a work list, a removed flag)? `askingWhetherARowHoldsChangesNothing` is
     the test: does it fail on a `substitute` that leaves one more thing changed?
   - *The order of the rows.* Two rows on one column, three, a row and a bound: is the answer
     the same whichever comes first (HiGHS's is not, on `0.1·z = 1e11`, `0.7·z = 7e11`)? A
     row judged at the end of bounds that an earlier row of the same pass moved.
   - *The edges.* An end that is infinite; a row with one side infinite; a negative
     coefficient; a tiny or a huge coefficient (a quotient that overflows or underflows); a
     row whose own bounds cross (which of the two reasons is given; the midpoint within the
     tolerance); an integer column with and without `.integerRounding`; NaN.
   - *The proofs.* Do `CrossedBounds.lean` and `SingletonRowAtTheBoxEnd.lean` state what the
     code does (their hypotheses against the code's guards; the rationals against the
     doubles)? What does the code rely on that no theorem covers?
   - *The comparison with HiGHS.* Is each line of the table in `crossing/README.md` what the
     package answers (`CrossedBoundsRuleTests` pins them), and is "the same pick, with two
     exceptions" true? A model of your own on which the presolve and HiGHS disagree and that
     is neither exception is a finding.
   - *The engines.* `boundsCross` changed under both engines and the simplex driver: a model
     given with a column's bounds crossed by rounding at a large magnitude was accepted
     before and is infeasible now (as in HiGHS). Does anything inside the package hand an
     engine such bounds (the presolve's reduced problem, a node of the branch and bound, a
     cut, the crossover, a warm start)?
   - *The tests brought up to date* (the test files of `crossing.diff`): the older tests that
     pinned the midpoint were brought up to date, in eight files, five of them under a new name. Does a rewritten test no longer test what its
     name says, or hide a defect the old one showed?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand with the
rule among the default rules.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside the
  test target it names (`pkg/Tests/ZTronLPCoreTests`, `ZTronLPSimplexTests`,
  `ZTronLPInteriorPointTests`, `ZTronLPBranchAndBoundTests`), one `@Suite` per file with a
  name that starts with `ReviewPRE16Group`, and say so. No locks, no `Thread.sleep`, no
  `@unchecked Sendable` in a test (the repository's lint refuses them).
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file), and a test that passes on the code and fails on
  that change, with both runs in a log in `logs/`. Put the gap tests in `gaps/`.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case. Measurements worth keeping (the engines through
  the rule, the times): as a test that prints and passes, in `confirmations/`.
- Severity by consequence, **and the rule is on by default now**. A wrong optimum, a
  feasible problem called infeasible or a bounded one unbounded, by an engine with its
  default options, on data that is not at the edge of the doubles: critical. The same on
  constructed data at the edge of the tolerances, or only with a rule set that is not the
  default: high. A postsolved dual or basis that is wrong where the point is right; a pass
  that does not terminate; a result that differs between runs: high. A solve that pays a
  second run or loses a reduction; a cost that breaks §7.4's promise on constructed data:
  medium. Wording: low. Do not raise a severity to make a point and do not lower one to be
  kind.
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 25 minutes; stop at 30 and report what you have (items 3 and 8 first, then 2). Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
