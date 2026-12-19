# Review of step PRE-16.2: the merge (presolve rule P8, the merge of duplicate columns)

You are the reviewer the row names for this step (this step only). The package is a linear
and mixed-integer solver in Swift 6 with Swift Testing. Rule P8 of the presolve treats two
continuous columns that are multiples of one another (`a_k = λ·a_j`, j the kept column, the
lower index, k the removed one). Where their costs are not in that ratio one of them is
fixed (the domination, group PRE-15, built and reviewed: not yours). Where they are, **group
PRE-16 merges the two into one column** `z = x_j + λ·x_k`, kept as column j, and the
postsolve splits z again. The rule runs only where `rules` names `.duplicateColumns`, which
is **not** among the default rules at this step.

The group's steps: 16.1 `mergedBounds`; 16.2 the merge in `duplicateColumns()` and the step
`.mergedColumn`; 16.3 the split in `expandPrimal` (and rays); 16.4 `reducePrimal`; 16.5
statuses (`expandBasis`, `reduceBasis`). **Yours is 16.2: the reduction itself in `duplicateColumns()`: which proportional pairs are merged (four tests), what the workspace does (bounds of j, column k leaves), the step `.mergedColumn`.**

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/step2`.

- `pkg/` is a full copy of the package **as it stands after step 16.2** (built once
  by the session: the first build compiles little). Build, run, change and break it as you like.
  `swift test --filter ZTronLPCoreTests.PresolveTests` runs the suite (one test is red at this step and is known: `dominatedDuplicatesPostsolve` of PRE-15.5, which takes a point through `reducePrimal` and `expandPrimal` (steps 4 and 3); every other test passes). Suites of
  `ZTronLPCoreTests` that are red on purpose (open findings kept as failing tests):
  `PRE15FindingTests`, `ReviewPRE15GroupFindingTests`, the `PRE14…Finding…`,
  `PRE13FindingTests`, `PRE12FindingTests`, `ReviewPRE1…FindingTests`,
  `PresolveReviewFindingTests` and a few others of earlier groups. The whole suite takes
  six minutes and is red on purpose elsewhere: run a filter.
- `step.diff`: what this step changed (`before/` and `after/` hold the files).
- `spec.md`: rule P8 of the design as it stands (with "Which pairs are merged, and how the
  merged column is split" and the switch), §7.4 to §7.6, the rows of PRE-16 as amended
  before the build, items 35 and 36 of the open questions.
- `DuplicateColumnsMerge.lean`: the proof the group rests on, over the rationals, with
  `lean-report.md`. Core Lean 4 only is installed (`/opt/homebrew/bin/lean`); no Mathlib.
- `exact-merged-columns.py`, `.out.txt`: the exact arithmetic run before the proof.
- `author-brief.md`, `author-report-part1.md`, `author-continue-message.md`,
  `author-report-part2.md`: what the author was asked, what they reported at their stop in
  step 2, what the session answered, and their final report (their decisions, what they
  found doubtful, what they did not test). Times in the reports are wall clock on a machine
  that slept in between: do not judge them.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## Known already — do not spend your time finding these again

Each is on file and is the owner's to decide. Judge whether what follows from them in this
step is right; do not re-derive them.

1. Which pairs are merged was written into the rows by the session before the build (open
   question 36): the columns by the switch `nearDuplicateColumns` (open question 35), the
   costs a rounded product or within the dual tolerance, a merged column without any bound
   only where the split of 0 leaves both columns on a bound.
2. Under the default reading several near multiples merged (or fixed) into one kept column
   add up past a row's tolerance; a rounded multiple far out moves a row by rounding units
   of a huge term (open questions 35, 36; `ReviewPRE15GroupFindingTests`, `PRE15FindingTests`).
3. The detection misses a pair whose keys differ (open question 31).
4. What the author's report lists as found and not repaired. One of them is in the code you
   read (steps 2 to 5): `impliedFreePromisesHold()` in
   `PresolveRules+FreeColumnSingletons.swift` skips a `.mergedColumn` step, and rule P6's
   promise is then called broken where it holds (part 2 of the report, A.2). The author
   believes the consequence is a lost reduction, not a wrong answer, and did not show it.
   Do not rediscover it. If your step is 16.2: say with a measured example which of the
   two it is. Look at both directions: a promise called broken where it holds (the
   author's case), and a promise called kept where it is broken, for instance where the row
   P6 removed before the merge also holds the removed column k with an entry that is not λ
   times column j's (that row is no longer among the rows the two columns are compared
   over), so that leaving k out of the sum hides its share.
5. Step 16.6 (the rule joining the default rules) is not built; tests that pin the default
   rule set are not this step's.

## What to judge

**A wrong merge.** Look for the smallest problem, with its numbers, on which the presolve
with `[.duplicateColumns]` (alone, with `.v01`, and added to `.all`) returns a reduced
problem whose optimum is not the problem's (the postsolve of the point is the next step's:
judge the reduced problem itself, by its feasible set and optimal value against the
problem's), says infeasible of a feasible problem, or leaves an optimum where the problem is
unbounded. Where to look: the four tests and their order; the cost test at costs near 0, of
mixed sign, huge, and with a rounded ratio; λ < 0; the working costs after P6 changed them;
the residual test with `max(|xl_k|, |xu_k|)` against `removalTolerance(row:)`; test 3 (a
merged column without bounds): is it the split's own code, and is it right for every shape
of the boxes; three or more multiples in every order of index; a column in a dominated pair
and in a proportional pair of the same call; the kept column's bounds after a merge and what
the domination then reads on them; **the workspace's counts** (`rowCount`, `columnCount`,
the row activities) after column k left without a substitution: compare every active row's
activity bounds and count with a workspace built from the reduced problem; `changed` and
termination; statistics and `usedRulesBeyondV01`; P1's activity test after a merge; integer
columns; each of the three readings of the switch, for the columns and for the costs.

And for every step: is what the row asks built; is the row's named test the row's claim;
where the build departs from the row, is the departure in the row as amended; does the step
change anything for a caller who does not name `.duplicateColumns`; which changes to this
step's code does no test notice (signs, λ < 0, an infinite bound on each side, each branch,
each guard, each comparison's strictness)?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the step can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  **as you measured them in `pkg`** (not estimated; check every tolerance against the
  code's own constant before you compare with it: `removalTolerance(row:)` is the
  feasibility tolerance, 1e-7, times `min(1, max|a|)`; `Tolerances.default.dualFeasibility`
  is 1e-7), and a Swift Testing test that fails on the code as it stands and says what
  should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`, and say so. No locks, no `Thread.sleep`, no
  `@unchecked Sendable` in a test (the repository's lint refuses them).
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file, so that `patch <file> < diff` applies it), and a
  test that passes on the code and fails on that change, with both runs in a log in
  `logs/`. Put the gap tests in `gaps/`.
- A confirmation: what you checked and found right, and by which run or reading. Say "read,
  not run" where that is the case.
- Severity by consequence. A wrong optimum or a feasible problem called infeasible, with
  the rule on, on data that is not at the edge of the doubles: critical. The same on
  constructed data at the edge of the tolerances: high. A postsolved point outside its
  bounds or off its rows by more than the tolerances, a dual or basis that is wrong where
  the point is right, a count of basic columns that is not m, a pass that does not
  terminate, a result that differs between runs: high. A missed reduction: medium.
  Wording: low. Do not raise a severity to make a point and do not lower one to be kind.
  Say for each finding whether it can reach a caller who did not name the rule.
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 10 minutes; stop at 15 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
