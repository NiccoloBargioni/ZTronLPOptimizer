# Closing review of group PRE-15: duplicate columns, detection and domination (presolve rule P8)

You are the reviewer the rows name for this group (the whole group: steps PRE-15.1 to
PRE-15.6). The package is a linear and mixed-integer solver in Swift 6 with Swift Testing.
Rule P8 of the presolve treats two continuous columns that are multiples of one another
(`a_k = λ·a_j`). Where their costs are in the same ratio the two are one column, and the
merge is the next group's (PRE-16, not built). Where they are not, one of the two is the
cheaper way to make `z = x_j + λ·x_k`, and **this group fixes the other at a bound and
removes it** when the cheaper one has no bound on the side that grows its share of z
(the domination). The rule runs only where `rules` names `.duplicateColumns`, which is
**not** among the default rules.

- **PRE-15.1** `normalizedColumn(column:)`, `columnKey(column:)`,
  `columnsAreProportional(_:_:)`: the detection of the duplicate rows (PRE-13), handed a
  column's entries; continuous columns only.
- **PRE-15.2** `duplicateColumnPairs()`: every `(kept, removed, ratio)`.
- **PRE-15.3** `classify(pair:)`: `.proportional` or `.dominated(cheaper:)`, by the working
  costs, without a quotient.
- **PRE-15.4** `duplicateColumns()`: the four cases, the residual test, the fixing (P4's
  step `.dominatedColumn`), and the call at the end of a pass in `runPasses()`.
- **PRE-15.5**, **PRE-15.6** tests only: the postsolve, and what must be left alone.

All in `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (new), one constant
in `Sources/ZTronLPCore/Constants.swift`, one call in
`Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, the tests at the end of
`Tests/ZTronLPCoreTests/PresolveTests.swift` (the six `// MARK: - PRE-15.x` sections).

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre15/review`.

- `pkg/` is a full copy of the package with the whole group applied (its build folder is
  cloned: the first build compiles little). Build, run, change and break it as you like.
  `swift test --filter ZTronLPCoreTests.PresolveTests` runs the group's tests (all pass).
  Suites of `ZTronLPCoreTests` that are red on purpose (open findings kept as failing
  tests): `PRE15FindingTests` (2 issues, this group's, see below), the `PRE14…Finding…`,
  `PRE13FindingTests`, `PRE12FindingTests`, `ReviewPRE1…FindingTests`,
  `PresolveReviewFindingTests` suites and a few others of earlier groups. The whole suite
  takes five minutes and is red on purpose elsewhere: run a filter.
- `spec.md`: rule P7's merge test (the model of P8's residual test) and rule P8 of the
  design as they stand, §7.4, §7.5, the rows of PRE-15 (as amended before the build, with
  what was built) and PRE-16, and items 31 to 35 of the open questions.
- `notes.md`: the notes on `PresolveWorkspace`, the planted columns of the test generator,
  dominated columns (P4, whose step and postsolve this rule uses), the duplicate-row
  detection and merge, and the constant registry.
- `before/`, `after/`, `group.diff`: the files the group changed, before and after.
- `DuplicateColumns.lean`: the proof the group rests on, over the rationals, with
  `lean-report.md` and the compile output (`lean-compile.txt`). Core Lean 4 only is installed
  (`/opt/homebrew/bin/lean`); there is no Mathlib.
- `author/`: the briefs and reports of the two authors (`author-report.md` for steps 1 to
  4 with its nine decisions and nine findings; `steps-5-6-report.md`),
  `exact-duplicate-columns.py` and its output (the exact arithmetic run before the proof,
  six parts).
- `logs/whole-before-pre15.red.txt`: the names of the tests that were red in the whole
  suite before this group.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## Known already — do not spend your time finding these again

Each is on file and is the owner's to decide. Judge whether the description and the test
are right, and what else follows from them; do not re-derive them.

1. **A column and its multiple do not always share a key** (as for rows; open question
   31): a pinned pair, missed, not wrong. `PRE15FindingTests`, red.
2. **A rounded multiple is fixed whatever the bounds** (open question 35, the rows' 33):
   far out a row moves by up to four rounding units of the fixed column's term.
   `PRE15FindingTests.aRoundedMultipleColumnFarOutDoesNotLoseTheProblemsOnlyPoint`, red:
   a problem whose only point is at x_k = 1e10 is answered infeasible.
3. **The residual test is the session's decision, written into the row before the build**
   (open question 35): the row as first written fixed every detected pair and lost a
   feasible problem for a multiple to 1e-10 (exact arithmetic part 3, Lean statement 10).
4. The author's nine findings (`author/author-report.md`, "Found and not repaired"): the
   247 base pairs not looked at (the session then measured them: `PRE15NoteTests`); for
   λ < 0 the table takes one of two sound fixings; a product below the normal range
   called proportional; `forever_` theorems only for two cases; doc comments elsewhere
   that do not name P8; no cap of two runs per solve (PRE-17.2's); the cost of the range
   test; a guard that cannot fire; the first build's time.
5. Branches the author says no test judges: the `/|λ|` of the range test when the fixed
   column is j; a rounded multiple fixed at a non-zero value over an infinite range; the
   reason path of `normalizeBounds` on a pair's column and its `changed`; the 2⁻⁹⁶⁹ entry
   guard; a pair skipped because an earlier pair of the same call fixed its kept column.
   **These five are yours to judge** (item 7 below): a test that passes on the code and
   fails on the change, or the smallest example that shows the branch wrong.

## What to judge

1. **Each step against its row** (`spec.md`): is what the row asks built, is the row's
   named test the row's claim, and where the build departs from the row, is the departure
   named in the row as it stands now?
2. **A wrong fixing.** This rule removes a column: its one way to a wrong answer is to fix
   a column where the problem has no optimal point (or no feasible point) with the column
   at that bound. Look for the smallest problem, with its numbers, on which the presolve
   with `[.duplicateColumns]` (alone, with `.v01`, and added to `.all`) returns a reduced
   problem whose optimum, expanded, is not an optimum of the problem, or says "infeasible"
   of a feasible problem. Where to look: the four cases and their signs, λ < 0 above all
   (the planted family has no negative ratio); "no bound" read as exact infinity against
   bounds that a singleton row or `normalizeBounds` moved in the same pass; the working
   costs after P6 changed them; a kept column that is in several pairs, and what the
   second fixing assumes of a column the first one fixed; three or more columns that are
   multiples of one another, in every order of cost; the classification's band at costs
   near 0, of mixed sign, or huge; `classify` for a pair whose ratio is a rounded
   quotient (does the product `λ·c_j` with the rounded λ name the right column where the
   costs differ by about the band?).
3. **The residual test** (the part the session wrote; judge it hardest). (a) Is the test
   as coded the test as proved (`dev_moveK`, `dev_moveJ`, `act_move…`, `rounded_move…`)?
   The fused residual, the `/|λ|` for a fixed kept column, the range `xu − xl`, the
   comparison against `removalTolerance(row:)` of each row on its own. (b) **Several
   fixings into one staying column**: each near multiple inside its range moves a row by
   up to that row's tolerance; what do three such columns do to one row together? Build
   it and measure (the duplicate-row merge has this defect in its chain: open question
   34). (c) What does a near multiple do to the **dual** side: Lean statement 6 gives the
   reduced cost of the fixed column a shift of `Σ y_i·r_i`; find the smallest problem
   where the fixed column comes back nonbasic at its bound with a reduced cost of the
   wrong sign by more than 1e-9, or say why none exists inside the test. (d) Is anything
   healthy refused: a pair that is an exact multiple in the reals, given in decimal data,
   that the test leaves alone though fixing it is right?
4. **The detection on columns.** Anything the rows' functions, handed a column, get wrong
   that they get right for a row: an entry in a removed row, a stored zero, two entries of
   one row in a column, `rowActive` against `columnActive`, integer columns in either
   place, the order of the walk. Singleton columns of one row are all multiples of one
   another: are they all paired, at what cost, and what does the rule then do with slack
   columns that P5 would have taken (order in the pass: P8 is last)?
5. **The pass.** `changed` and termination (a pair left alone after `normalizeBounds`
   moved a bound; a rule that fires on every pass); statistics and `usedRulesBeyondV01`
   for a fixing recorded under `.duplicateColumns` with P4's step (§7.5 relies on it);
   the postsolve of that step when the bound taken was made by a singleton row
   (`notes.md`, "Dominated columns": the row's step makes the column basic); `expandBasis`
   and `reduceBasis` through such steps; the engines' answer through the rule
   (`Simplex`, `InteriorPoint` with `Presolve.Options(rules: .all.union([.duplicateColumns]))`
   on a few planted instances: objective against the known one).
6. **The rest of the package.** The group must change nothing for a caller who does not
   name the rule: confirm that no path reaches `duplicateColumns()` without
   `.duplicateColumns` in `rules`, that `.all` does not hold it, and that the changed
   files are the only ones (`group.diff`).
7. **The tests.** Find the changes to the code that no test notices (the five branches of
   "Known already" 5, and: each sign in the four cases, the band's side and its `max`,
   `removedIsCheaper`, the `atUpper` of case 4, the finite-bound guard, the
   `rounded` constant, the skip of a pair whose column left, `!isInteger` in each place).
   For the tests of steps 5 and 6: does each fail when its claim is broken?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`, and say so. No locks, no `Thread.sleep`, no
  `@unchecked Sendable` in a test (the repository's lint refuses them).
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file, so that `patch <file> < diff` applies it), and a
  test that passes on the code and fails on that change, with both runs in a log in
  `logs/`. Put the gap tests in `gaps/`.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence. A fixing that makes the presolve return a wrong optimum or call
  a feasible problem infeasible, with the rule on, on data that is not at the edge of the
  doubles: critical. The same on constructed data at the edge of the tolerances (thin
  ranges, entries 1e-10 off a multiple, costs inside twice the band): high. A postsolved
  dual or basis that is wrong where the point is right; a pass that does not terminate; a
  result that differs between runs: high. A missed reduction, a cost that breaks §7.4's
  promise on constructed data: medium. Wording: low. Do not raise a severity to make a
  point and do not lower one to be kind. The rule is off by default: say for each finding
  whether it can reach a caller who did not name the rule (it should not).
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 15 minutes; stop at 25 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
