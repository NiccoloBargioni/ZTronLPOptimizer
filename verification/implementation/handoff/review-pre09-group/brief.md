# Review of group PRE-09: rule P4, dominated columns

You are the reviewer the rows name for this group (the whole group, steps PRE-09.1 to
PRE-09.6). The package is a linear and mixed-integer solver in Swift 6 with Swift Testing.
The group adds one presolve rule and puts it among the default rules.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/917492272677/scratchpad/review-pre09`.

- `pkg/` is a full, already built copy of the package with the whole group applied. Build,
  run, change and break it as you like. `swift test --filter 'ZTronLPCoreTests.PresolveTests'`
  runs the rule's suite (113 tests, all pass). `ZTronLPCoreTests.PresolveReviewFindingTests`
  holds findings kept as failing tests (5 fail on purpose).
- `spec.md`: section 7 of the specification (P4 is in 7.2, the pass order in 7.4, the second
  solve in 7.5) and the six rows of the group, with what was built.
- `notes.md`: what the earlier rule P3 left for every later rule (the list "What a later
  rule must keep").
- `before/`, `after/`, `group.diff`: the files the group changed, before and after.
- `DominatedColumns.lean` and its compile output: the proof the rule cites, over the
  rationals. Core Lean 4 only is installed (`/opt/homebrew/bin/lean`); there is no Mathlib.
- `found-tests/`: two test files written after the build (they are already in `pkg`).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to judge

1. Is the rule right, as built, against section 7.2 and 7.4: the test (signs, locks on the
   working row bounds, finite bound), the fixing (what it writes: row bounds through
   `substitute`, the objective constant, the step), the column's own bounds judged first,
   the column that improves forever, the mode `.boundsOnly`, termination of the passes?
2. Is the postsolve right in doubles, not only in the proof: primal value, statuses, duals,
   the number of basic columns, where the bound taken was made by a singleton row, by
   integer rounding, by the collapse of two bounds that cross by rounding
   (`normalizeBounds`), or by an earlier rule? Does anything the proof assumes fail to hold
   in the code (a row with two infinite bounds and a dual that is not 0, a side that P2
   relaxed, a column that leaves the problem while a row it is in is still to be judged)?
3. Interplay with the rules that run before and after it in a pass (P1, P2, P3, singleton
   rows, empty rows, empty columns), and with the three engines that read the result
   (simplex primal and dual, interior point): `unboundedColumn`, `unboundedDirection`,
   `usedRulesBeyondV01`, the statistics.
4. Integer columns (the rule is meant to be safe for a mixed-integer problem).
5. The tests: does each row's test hold the row's claim? Find the changes to the rule that
   no test notices.
6. The comments and doc comments of the changed files: is each sentence true of the code?

## Open matters to judge, with your own measurements

A. With the rule among the defaults, three tests of other groups turn red in
   `ZTronLPSimplexTests`: `aLargeTermRowIsMetAfterThePass` (RefinementTests),
   `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` (RoundingFloorWarningTests),
   `aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven` (UnboundedClaimTests, two of its
   entries). Nobody has edited them. For each: what does the test hold, why is it red, is
   the rule's behaviour right there, is there a defect behind it (in this rule or in an
   older one), and what is the smallest change to the test that keeps what it holds?
B. A column that is in no row and passes the rule's test is taken by this rule, because it
   runs before the empty-column rule. What follows from that, for the counts, for
   `usedRulesBeyondV01`, and for a column in no row that improves forever (which the
   empty-column rule records and removes, and this rule records and keeps)? Run it.
C. The record of a column that improves forever is not counted as a firing. What follows?
D. Two tests of the rule's own suite were changed in the last step:
   `postsolvedDualsAreOptimalOnConstructedProblems` (an exemption for a removed column with
   cost and known reduced cost of 0) and
   `aSingletonRowOnAnIntegerColumnIsRoundedOnTheNextPass`. Does either now hold less than
   it should?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests` or `pkg/Tests/ZTronLPSimplexTests`, and say which.
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`),
  and a test that passes on the code and fails on that change, with both runs in a log.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence: a wrong answer returned as right is critical; a wrong status,
  dual or count, or a healthy case refused, is high; a weakness that needs constructed data
  is medium; wording is low. Do not raise a severity to make a point and do not lower one
  to be kind.
- Say what you did not check.

Aim for 25 minutes; stop at 35 and report what you have. Do not repair anything: findings
and tests only.
