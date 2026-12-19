# Closing review of group PRE-10: rule P5, slack column singletons

You are the reviewer the rows name for this group (the whole group, steps PRE-10.1 to
PRE-10.6, and the fix cycle that came between step 5 and step 6). The package is a linear
and mixed-integer solver in Swift 6 with Swift Testing. The group adds one presolve rule,
its postsolve (value, dual, basis, and since the fix cycle the ray), and puts the rule among
the default rules.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/917492272677/scratchpad/review-pre10/group`.

- `pkg/` is a full, already built copy of the package with the whole group applied. Build,
  run, change and break it as you like. `swift test --filter 'ZTronLPCoreTests.PresolveTests'`
  runs the rule's suite (161 tests, all pass). `ZTronLPCoreTests.PresolveReviewFindingTests`
  holds findings kept as failing tests (17 fail on purpose). Through an engine:
  `SlackColumnsEngineTests`, `SlackColumnsBasisEngineTests`, `SlackColumnsRayEngineTests` in
  `Tests/ZTronLPSimplexTests`. The whole suite takes five minutes: run a target or a filter.
- `spec.md`: section 7 of the specification (P5 is in 7.2, the pass order in 7.4,
  certificates in 7.5) and the six rows of the group, each with what was built, what its
  step review found and what the fix cycle repaired.
- `notes.md`: the state of the rule as the group leaves it, for every later rule.
- `before/`, `after/`, `group.diff`: the files the group changed, before and after.
- `SlackColumns.lean` and its compile output: the proof the rule cites, over the rationals
  (the last section, "Rays", was added for the fix cycle). Core Lean 4 only is installed
  (`/opt/homebrew/bin/lean`); there is no Mathlib.
- `step-reviews/`: the five step reviews (Opus 5.5 at high effort). What they found is
  known: do not report it again as yours. Judge whether what was repaired is repaired, and
  whether what was left open is rightly described.
- `logs/`: the tests that end red in the whole suite after PRE-10.5, after the fix cycle,
  and after step 6 (one name per line).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to judge

1. The rule as built against sections 7.2 and 7.4: what a slack is, the judgments before
   the reduction (the column's bounds, the row's bounds), the widening in doubles (both
   signs, infinite bounds, overflow, the rounding numbers), the order in a pass, the mode
   `.boundsOnly`, termination, integer columns, two slacks in one row, a slack whose row
   another rule later removes, relaxes or forces.
2. The postsolve in doubles, not only in the proof: the value (four stages), the dual, the
   basis with and without the point, the count of basic columns, and what the proof assumes
   that the code may not hold.
3. **The fix cycle.** Three repairs, each to be attacked:
   - A. A widened row is judged one side at a time (`rlWidening`, `ruWidening`,
     `shift(row:side:)`, `emptyRowTolerance(row:side:)`, `activityVerdictTolerance`). Is
     there still an infeasible problem that comes out feasible or solved, or a feasible one
     refused, through a widened row: on the side that moved, through `relax`, through a
     second slack of the same row, through a substitution after the widening, through P3
     (forcing rows) or any other reader of a row's bounds that uses a tolerance of its own?
     Is "a fixed slack is a fixed column" true beyond the cases tested?
   - B. The ray of a removed slack (`Presolve.slackRay`, `expandPrimalRay`,
     `unboundedColumnRay()`, the two call sites in `Simplex.swift`). Is every ray the
     simplex now returns with the default presolve a ray of the problem as given
     (`CompiledLP.rayCheck`)? Look for: a slack with a small or large entry, a row direction
     that is a rounding away from 0 (the rule compares with 0 exactly), two slacks in one
     row, a slack in a row that P2 or P3 later removed, an improving column recorded by P4
     that stays in its rows, a ray of a problem that was scaled, and the dual ray of an
     infeasible reduced problem judged by `CompiledLP.farkasCheck` on the problem as given.
   - C. The simplex passes the point with the basis. Is the basis it returns the basis of
     the point it returns, on every path (optimal, the solved path with an empty reduced
     problem, an outcome without a point, the second run without scaling, a warm start that
     goes through `reduceBasis`)? Findings F2 and F3 of the review of PRE-10.5 are on that
     path now: show through `Simplex.solve` with the default presolve what they cost, with
     numbers, or that they cannot be reached.
4. The interplay with P1 to P4 and the v0.1 rules in a pass, and with the three engines
   that read the result (simplex primal and dual, interior point with and without
   crossover): `unboundedColumn`, `usedRulesBeyondV01`, the statistics, warm starts.
5. The tests: does each row's test hold the row's claim? Find the changes to the rule and
   to the three repairs that no test notices.
6. The comments and doc comments of the changed files: is each sentence true of the code?

## Open matters to judge, with your own measurements

A. With the rule among the defaults, seven tests of other groups turn red (the difference
   between `logs/whole-after-repair.red.txt` and `logs/whole-after-step6.red.txt`). Nobody
   has edited them. For each: what does the test hold, why is it red, is the rule's
   behaviour right there, is a defect behind it (in this rule or in an older one), and what
   is the smallest change to the test that keeps what it holds? Four of them are findings
   kept under `withKnownIssue` that no longer occur: is the defect each one holds still
   there, and on which input does it still show with the default presolve?
B. The interior point answers "unbounded" from the presolve's recorded column with a point
   and no ray, and step 6 makes that path more frequent. What follows?
C. The two forms of `expandBasis` without the point are public and unchanged. Who can still
   reach them, and what do they get?
D. The session's test of the wrong ray was changed in how it builds the ray (see
   `aColumnThatImprovesForeverAfterItsSlackWasTakenHasARayOfTheProblemAsGiven` and the
   demonstration after it in `PresolveTests+ReviewGaps.swift`). Does the changed test hold
   less than the old one meant to?
E. The author's deviations, by its own report: P1's `rowMagnitudeTolerance(row:)` takes the
   largest bound magnitude of both sides, so a widened bound of −5 − 1e10 widens P1's
   tolerance on the other side (the author left it: "a wide P1 refuses nothing"); a product
   that overflows is treated differently by `substitute` (`rowShift` +∞) and by the widening
   (the side goes to ∓∞ and keeps 0); "the same tolerance as the fixed-column rule" was
   tested for sums of at most two terms. Is any of these a defect?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests` or `pkg/Tests/ZTronLPSimplexTests`, and say which.
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file, so that `patch <file> < diff` applies it), and a
  test that passes on the code and fails on that change, with both runs in a log in `logs/`.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence: a wrong answer returned as right is critical; a wrong status,
  dual, ray, basis or count, or a healthy case refused, is high; a weakness that needs
  constructed data is medium; wording is low. Do not raise a severity to make a point and
  do not lower one to be kind.
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 25 minutes; stop at 35 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; write no report file.
