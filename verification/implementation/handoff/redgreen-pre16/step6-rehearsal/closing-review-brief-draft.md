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

Steps 1 to 5 were each reviewed on their own (Opus 5.5): `step-reviews/PRE-16.k/report.md`.
Nothing they found was repaired but the defect of `impliedFreePromisesHold()` (step 6).
**This review is of the group as a whole and of step 6**, which no one has reviewed.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/group`.

- `pkg/` is a full copy of the package with the whole group applied. Build, run, change and
  break it as you like. The first build is a full one (about 90 s); run **one swift command
  at a time** (the machine has 8 cores and other work on it), and prefer a test you write to
  a mutant you build. `swift test --filter ZTronLPCoreTests.PresolveTests` runs the group's
  tests (251, all pass). Suites that are red on purpose (open findings kept as failing
  tests): `ReviewPRE163FindingTests` (this group's, see below), `PRE15FindingTests`,
  `ReviewPRE15GroupFindingTests`, the `PRE14…Finding…`, `PRE13FindingTests`,
  `PRE12FindingTests`, `ReviewPRE1…FindingTests`, `PresolveReviewFindingTests` suites and
  others of earlier groups and of the cuts. The whole suite takes five minutes and is red
  on purpose elsewhere: run a filter.
- `logs/whole-with-the-group.red.txt`: the names of the tests that are red in the whole
  suite on this state; `logs/whole-before-step6.red.txt`: before step 6 (178 names).
- `spec.md`: rule P8 of the design, §7.4 to §7.6, the rows of PRE-15 and PRE-16 as they
  stand, and items 35 to 37 of the open questions.
- `notes.md`: the notes on the merge and its postsolve, on the domination, on the implied
  free columns (P6) and their promise, and on `PresolveWorkspace`.
- `before/`, `after/`, `group.diff`: the files the group changed, before step 1 and after
  step 6. `step6.diff`: step 6 alone (sources and tests).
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
   presolve and warns; measured on 100 planted instances with both simplex methods before
   the repair of step 6. **The interior point and the branch and bound were never run
   through the rule by anyone**: that is yours (item 2 below).
2. **The promise of rule P6 and a merge** (review of step 16.2, one high and one medium):
   `impliedFreePromisesHold()` skipped a merge step. Repaired in step 6; the four tests
   that were red are green (`PRE16FindingTests`, `ReviewPRE16Step2FindingTests`). **The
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
6. **Step 6 pinned eleven older tests to the rules before P8**
   (`beforeDuplicateColumns` in `PresolveTests`, and two option sets written out): their
   small models are decided by P8 before the rule under test shows anything. What the
   default rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.
   The invariant test `postsolvedDualsAreOptimalOnConstructedProblems` got an exception:
   on a seed where P8 fired, any column whose reduced cost at the known duals is 0 may come
   back elsewhere than the known point has it (the steps are not read there). **Judge the
   pins and the exception** (item 6 below).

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

Aim for 20 minutes; stop at 30 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
