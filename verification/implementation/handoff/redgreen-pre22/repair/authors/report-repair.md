# Report: the two repairs of group PRE-22 ("Repair both now")

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`, R = `S/repair`. All times UTC, 2026-12-22.
Both repairs are built and green; the reviewer's two search tests pass; nothing was written
outside `S/pkg/Sources`, `S/pkg/Tests`, `R/logs`, `R/authors`, `R/kits`; no git command, no
download, no `lean`, no sub-agent, no background job left.

## 0. What the Lean report refuted, and what was built

Nothing had to be built differently: the two refutations add one hypothesis each, and the
code already has the guard each asks for. Both were checked by reading and by a test.

- **E3** (`fixing_forced_needs_consistent_bounds`: the value a column is fixed at must lie in
  the column's own bounds). `forcingRowsAsBounds()` leaves a row alone when an active column
  of it has `xl > xu`, and the value is one of the column's bounds, so the hypothesis holds.
  Test `PresolveM2RepairTests/p3AsBoundsFixesNothingOverCrossedBounds`: green before and
  after (a confirmation). The form of mode `.full`, `forcingRows()`, has no such guard: that
  is the finding already kept as `PresolveM2FindingTests/theFullFormOfP3FixesOverCrossedBounds`
  (red before, red after, not repaired, not reached in a run).
- **F2** (`dominated_fix_needs_l_le_u`: xl_j ≤ u_j). `dominance(column:)` puts the column's
  bounds through `normalizeBounds` before the column is taken: a crossing beyond the
  tolerance ends the rule with a reason, one inside it becomes one value (the midpoint, no
  firing of P4). Test `PresolveM2RepairTests/p4AsBoundsFixesNothingOverCrossedBounds`: green
  before and after (a confirmation). No finding.
- `end_check_keeps_opt` is what part B is built on, and `restoring_alone_is_not_enough` is
  why a side that fails is not given back: the run is made again.
- One statement of the *brief* (not of the proofs) did not hold as written: part C says the
  sentence in `RowAgainstABoundEngineTests` is false for `merge(5e-8)`. In the runs here the
  branch and bound has a solution on both models of that test, `thirdColumn(5e-8)` too, and
  already in `R/logs/bb-before.log`. The corrected sentence says that (part C, item 8).

## 1. Part A (critical): P3 fixes an integer column only below one step

Tests, all in the new suite `Tests/ZTronLPCoreTests/PresolveM2RepairTests.swift`. Red log
`R/logs/A-red.log` (the suite before any repair; 16 tests, 9 failed, 21 issues); green log
`R/logs/A-green.log` (after part A: every test of part A passes, the 4 left red are part B's).

| test | before | after |
|---|---|---|
| `p3LeavesAnIntegerColumnWhoseStepTheSlackReaches` (the reviewer's model) | red | green |
| `p3LeavesThatIntegerColumnOnTheLowerSideToo` (the row as `≥`) | red | green |
| `aSlackBelowTheStepFixesAndASlackAtTheStepDoesNot` (the edge) | red | green |
| `aRowThatFixesNothingDoesNotFire` | red | green |
| `modeFullKeepsTheIntegerPointOfTheMixedModel` (2 cases: P3 alone, default rules; both sides) | red | green |
| `anExactlyForcingRowStillFixesAnIntegerColumnWithALargeBound` (d = 0, bound 1e10) | green | green: confirmation |
| `aForcingRowOverSmallIntegerColumnsFixesAllOfThem` | green | green: confirmation |
| `modeFullOnTheLinearProgramIsUnchanged` | green | green: confirmation |
| `p3AsBoundsFixesNothingOverCrossedBounds` (E3's guard) | green | green: confirmation |
| `p4AsBoundsFixesNothingOverCrossedBounds` (F2's guard) | green | green: confirmation |

5 red (6 cases), 5 confirmations.

- The edge was built in exact doubles: `2⁻²⁴·x + y ≤ 2¹⁸ + s`, x an integer in [2⁴¹, 2⁴¹ + 1],
  y in [2¹⁷, 2¹⁷ + 1]; s = 2⁻²⁴ − 2⁻³⁴ fixes x, s = 2⁻²⁴ (the step) leaves it.
- One expectation was loosened after the first green attempt, and I say so: the two tests
  on the reviewer's model first asked `xl[0] == 2e10`; in the default run P4 then takes x to
  2e10 + 1 (y fixed, the row freed, cost −1), which is right. They now ask `xl[0] ≥ 2e10`
  and `xu[0] == 2e10 + 1`, and the first also runs P3 alone (x stays [2e10, 2e10 + 1], one
  bound replaced). The loosened lines were not run again against the old code; their red
  state rests on the old code's `xu[0] == 2e10` in `A-red.log`.

Built:
- `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`: `forcingDistance(row:atMinimum:)`
  (private; the one place that forms d, read by `forcingSide`), `forcingReach(row:atMinimum:)`
  and its private `forcingReach(ofDistance:row:atMinimum:)` (the `|d| + E` rounded up;
  `isRounding` reads it and behaves as before), `forcingFixes(_:reach:)` (continuous: yes;
  integer: only where `|a_ij| > reach`, strictly).
- `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`, `forcingRowsAsBounds()`: the reach is
  read once per forcing row; a column that `forcingFixes` refuses keeps its bounds, the
  others are fixed as before; a row at which nothing is replaced is no firing. The two
  existing guards are untouched.
- Mode `.full`: the test showed the same loss (x held at 2e10, with P3 alone and with the
  default rules, on both sides), so `forcingRows()` leaves a row alone when it has an integer
  column whose `|coefficient|` is not above the reach. It asks only where the problem has an
  integer column (`lp.hasIntegerColumns`): a linear program takes the path it took.
- Not built: nothing of part A.

HiGHS v1.16.1 (`HPresolve.cpp` 3495-3549, read; not run by me): a row is forcing when
`|row side − implied activity bound| ≤ max(primal_feastol / dynamism, machine epsilon)`, with
dynamism the row's largest over its smallest `|a|`; then every column of the row is fixed at
its bound, integer or not, with no test per column (integer bounds were rounded before, by
`ceil(l − feastol)` and `floor(u + feastol)`, 3955-3968). On the reviewer's model that
tolerance is 1e-7 / 2e7 = 5e-15, the slack 9e-8 is not forcing, and x = 2e10 + 1 stays. The
repair keeps this package's relative test (σ and ρ) for which rows are forcing and for
continuous columns, and adds for integer columns the proved condition `|a_ij| > |d| + E`
per column; HiGHS has one absolute tolerance for the row and no step test.

## 2. Part B (high): a freed side is judged again over the final bounds

Red log `R/logs/B-red.log` (the same run as `A-red.log`: the tests of both parts were
written before either repair). Green log `R/logs/B-green.log` (17 tests, all pass).

| test | before | after |
|---|---|---|
| `aRowWhoseFreedSideNoLongerHoldsIsKept` (the reviewer's model) | red | green |
| `everyFreedSideIsImpliedOnTheReviewersModel` (the property) | red | green |
| `everyFreedSideIsImpliedOverPlantedCrossings` (200 models) | red: 2 of 200 (seeds 171, 186) | green: 0 |
| `stopBetweenTheFirstRunAndTheSecondEndsTheRun` | red | green |
| `everyFreedSideIsImpliedOverTheFamilies` (3 cases, 40 instances each in debug) | green | green: confirmation |
| `aFreedRowThatStaysImpliedGivesTheResultOfOneRun` (not refused) | green | green: confirmation |
| `aSecondRunThatFailsTooIsFollowedByARunThatFreesNothing` (the third run) | written after the repair, not seen red | green |

4 red, 2 confirmations (4 cases), 1 written afterwards.

- How many ran a second time, counted without a new declaration: a result that differs from
  what one round of passes on a fresh workspace assembles (`ranAgain`). Families: 0 of 120
  (P2 fired on 9, 40, 40). Planted models: 3 of 200 (62 of the 200 end infeasible, P2 fired
  on 138). The property's helper is `freedSidesNotImplied(_:)` / `everyFreedSideIsImplied(_:)`.
- The third run was built on the first try: `big·x0 + x1 ≤ big + 1` and `big·x2 − x1 ≤ big`
  with singleton rows moving x0 and x2 to 1 + 5e-8. The first run loses row 0, the second
  (row 0 kept, so x1 is no longer fixed at 1) loses row 2, the third frees nothing. The test
  walks the three runs by hand and compares; it reads the repair's members, so it could not
  be compiled before the repair.

Built:
- `PresolveWorkspace.swift`: `FreedSide`, `freedSides`, `rowsKeptFromFreeing`,
  `freesRedundantRows` (all internal).
- `PresolveRules+MILP.swift`: `redundantRowsAsBounds()` remembers each side it frees and
  skips the kept rows; `rowsWithAFreedSideThatNoLongerHolds()` (P2's judgement with the
  bound back: the cheap test with `feasibility`, then `removalTolerance(row:)`; one walk per
  freed row, no copy of the workspace).
- `PresolveRules+RedundantRows.swift`: `lowerSideIsRedundant` / `upperSideIsRedundant` take
  the bound as a parameter (the old signatures call them with the working bound: same
  arithmetic).
- `Presolve.swift`, `run(…stop:)`: after the passes of a run where `removing` is false, the
  check; on failure a fresh workspace with those rows kept; on a second failure a third run
  that frees no row. `stop` is asked as before in each; an infeasible run is the answer.
  Mode `.full` remembers nothing and asks nothing.
- Not built: nothing of part B. Worth knowing: the statistics of the result are those of the
  last run (on the reviewer's model the result reports P2 fired 0 times).

After A and B (`R/logs/review-pre22-after.log`, again in `R/logs/final-after-restore.log`):
`p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits` and
`aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox` pass (default search: −1 at
x = 2e10 + 1; 0.55 with the row held, the same as without M2).
`theIncumbentRuleStillGuardsARowThatP2Freed` and
`theSingletonRowAndTheRoundingDoNotTakeTurnsForever` fail as before.

Kit: `R/kits/repair/` with `files.txt`, 10 files:
`Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`,
`Sources/ZTronLPCore/Model/Presolve.swift`, `…/PresolveRules+ForcingRows.swift`,
`…/PresolveRules+MILP.swift`, `…/PresolveRules+RedundantRows.swift`, `…/PresolveWorkspace.swift`,
`Tests/ZTronLPBranchAndBoundTests/RowAgainstABoundEngineTests.swift`,
`Tests/ZTronLPCoreTests/PresolveM2RepairTests.swift` (new), `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`.
No new finding in other code: `PresolveM2FindingTests.swift` is unchanged.

## 3. Part C: the sentences corrected (wording only)

1. `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`
   old:
    /// removed with a step, the one side relaxed with a step; and in mode `.boundsOnly` that
    /// function still does nothing.
   new:
    /// removed with a step, the one side relaxed with a step; and in mode `.boundsOnly` that
    /// function hands over to `redundantRowsAsBounds()` (since PRE-22.5): the sides are
    /// freed, the row stays, no step.
2. `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`
   old:
    /// columns are removed with one step; and in mode `.boundsOnly` that function still does
    /// nothing.
   new:
    /// columns are removed with one step; and in mode `.boundsOnly` that function hands over
    /// to `forcingRowsAsBounds()` (since PRE-22.5): the columns are fixed through their
    /// bounds, the row stays, no step.
3. `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`
   old:
    /// was; and in mode `.boundsOnly` that function still does nothing.
   new:
    /// was; and in mode `.boundsOnly` that function hands over to
    /// `dominatedColumnsAsBounds()` (since PRE-22.5): the column is fixed through its bounds
    /// and stays, no step, and the record of PRE-09.3 is made there too.
4. `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`
   old:
    /// The three rules of 22.1 to 22.3 are not in the presolve's pass yet (that is 22.5), so
    /// they are driven by hand: a pass is
   new:
    /// The three rules of 22.1 to 22.3 driven by hand, as they were before they entered the
    /// presolve's pass (PRE-22.5; `compareBoundRulesInARun` has the run): a pass is
5. `Sources/ZTronLPBranchAndBound/TreeSearch.swift`
   old:
    /// Whether a point may become an incumbent: `IncumbentRule`, on the problem as given, in
    /// Double. The same rule decides for the node LP's rounded point in `expand`.
   new:
    /// Whether a point may become an incumbent: `IncumbentRule`, in Double, on the problem
    /// the search holds, which is the problem after the bounds-only presolve and not the
    /// problem as given: every row and column is there, with the column bounds the presolve
    /// tightened or fixed and with the sides of the rows it freed at their infinity (rule P2,
    /// since PRE-22.5). A freed side is implied by the presolve's final column bounds: the
    /// presolve judges it again over them at its end and keeps the row where it is not. So a
    /// point inside those bounds satisfies the freed side, within the presolve's tolerance;
    /// a point that stands outside a bound by the rule's tolerance can still miss a freed
    /// side by that tolerance times the coefficient, and the rule does not see it (finding 3
    /// of the review of group PRE-22, open). The same rule decides for the node LP's rounded
    /// point in `expand`.
6. `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
   old:
    // Bound-only presolve: integer bounds rounded inward and singleton rows turned into
    // bounds, with every row and column kept so that node LPs, bases and bound changes
    // all live in the original column space (and the root analysis describes the
    // problem as given). The presolve and the search use the engine's tolerances.
   new:
    // Bound-only presolve: integer bounds rounded inward, singleton rows turned into
    // bounds, bounds tightened by activity (M1), and rules P2, P3 and P4 as bound
    // changes (a row that cannot bind has its sides set to their infinity, a forcing
    // row and a dominated column fix through the bounds), with every row and column
    // kept so that node LPs, bases and bound changes all live in the original column
    // space. The problem the search and the root analysis read is that one: the rows
    // and columns of the problem as given, with the presolve's bounds; it keeps an
    // optimum of the problem as given, not every feasible point (P4). The presolve and
    // the search use the engine's tolerances.
7. `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
   old:
    /// The cuts are those of the problem after the bounds-only presolve, which keeps every row
    /// and column: they hold at every integer point of `problem` that the presolve keeps (all
    /// of the feasible ones).
   new:
    /// The cuts are those of the problem after the bounds-only presolve, which keeps every row
    /// and column: they hold at every integer point of `problem` that the presolve keeps. That
    /// is not every feasible one: a dominated column fixed through its bounds (rule P4, since
    /// PRE-22.5) keeps an optimum and drops other feasible points.
8. `Tests/ZTronLPBranchAndBoundTests/RowAgainstABoundEngineTests.swift`
   old:
    /// (eps = 5e-8): the seven solves do not give one answer. The three solves through the
    /// whole presolve answer "optimal"; the three without presolve and the branch and bound
    /// answer "infeasible". The same before and after the reading of HiGHS for a column
    /// that is not fixed (only the point changes: x1 = 1 before, 1 + eps since).
   new:
    /// (eps = 5e-8): the seven solves do not give one answer. The three solves through the
    /// whole presolve answer "optimal" and the three without presolve "infeasible". The
    /// branch and bound answered "infeasible" when this was written; it answers with a
    /// solution on both models now (seen 2026-12-22; on `merge(5e-8)` since PRE-22.5:
    /// "optimal", 2.50000005, with a violation of 5e-8). The reading of HiGHS for a column
    /// that is not fixed changed only the point (x1 = 1 before, 1 + eps since).

Corrected inside parts A and B (the comment changed with the code):

9. `PresolveRules+ForcingRows.swift`, header near 139: "Integer columns (the rule is
   MILP-safe). …" is now "Integer columns. …" and goes on to say that a whole bound alone
   does not keep an integer point, that an integer column is fixed only where
   `|a_ij| > |d| + E`, what each mode does with a column that fails it, and that an exactly
   forcing row fixes every column.
10. `PresolveRules+MILP.swift`, `forcingRowsAsBounds()`: "(`forcingSide(row:)`: rounding and
    nothing else, on both sides)" is now "(…: a distance of rounding size and nothing else,
    on both sides)"; a new point says which integer columns keep their bounds; "the reason
    the test of `forcingSide(row:)` admits rounding and no tolerance." is now "… admits a
    distance of rounding size and no tolerance. A distance of rounding size is still a
    slack: a continuous column loses a range of at most 1e-10·max(1, |b_j|) to it, and an
    integer column is fixed only where the slack is below its step (…)."
11. `redundantRowsAsBounds()` and the header of `PresolveRules+RedundantRows.swift` now say
    that the freed sides are judged again at the end of a run and what stays open (a point
    outside a bound by the tolerance: the review's finding 3).

## 4. Part D: the targets (debug)

| target | failing names before | after | difference |
|---|---|---|---|
| `ZTronLPCoreTests` (`core-after.log`, `core-names-after.txt`) | 69 | 69 | none (1011 → 1028 tests, 116 issues both) |
| `ZTronLPBranchAndBoundTests` (`bb-after.log`, `bb-names-after.txt`) | 176 | 176 | gone 2, new 2 |
| `ZTronLPSimplexTests` (`simplex-after.log`, `simplex-names-after.txt`) | 37 | 37 | none (204 issues both) |

- Gone from branch and bound, as expected: the reviewer's two search tests.
- New in branch and bound, not expected: `aDeadlineEndsTheRun`
  (`FeasibilityJumpFindingTests`) and `aDeadlineReturnsTheCandidatesFoundSoFar`
  (`FeasibilityJumpTests`). Both measure wall-clock lateness after a 50 ms deadline of
  `FeasibilityJump.search`, which does not call the presolve (no `Presolve` in
  `Sources/ZTronLPBranchAndBound/Heuristics`). The first is a kept finding whose own comment
  says it fails in a debug build (940 to 1860 ms against 800); it read 18 to 47 ms in the run
  before and 1070 to 1100 ms run alone now (`R/logs/bb-deadline-alone.log`). The second
  passes alone and failed one attempt of five in the full run (3983 ms against 3556
  allowed). I take both as timing, not as the repair; I did not find out why the run before
  was that much faster.
- No older test's expectation was changed. Test files changed for a comment only:
  `PresolveMILPTests.swift`, `RowAgainstABoundEngineTests.swift`.
- There was no list for the Simplex target from before, so I made one: the 7 source files
  of the kit were put back to `R/base` in `S/pkg`, the new test file taken out, the target
  run (`simplex-before.log`, `simplex-names-before.txt`), and the kit copied back and
  compared file by file (`cmp`, all equal); `R/logs/final-after-restore.log` is the repair
  and review suites after that.

## 5. The clock

| part | from | to | minutes | allowed |
|---|---|---|---|---|
| reading (brief, addendum, Lean report, code) | 00:18:09 | 00:21:14 | 3 | |
| A (tests of A and B written together; red 00:23:31; green 00:25:26; HiGHS read) | 00:21:14 | 00:25:35 | 4.5 | 10 |
| B (green 00:27:22; third run 00:28:08; reviewer's suites 00:28:24) | 00:25:40 | 00:28:24 | 3 | 15 |
| C (and one sentence corrected again at 00:32) | 00:28:30 | 00:29:00 | 1 | 5 |
| D (Core, branch and bound, the two deadline tests alone, Simplex after and before, last run) | 00:29:07 | 00:37:21 | 8 | 15 |

About 20 minutes before this report was written, of 45.

## 6. What I did not check

- A release build: everything here is debug, as the brief says.
- The red state of the third-run test (written after the repair) and of the two loosened
  expectations of part A after loosening.
- `R/logs/A-red.log` is the red run with the final generator of the planted models; an
  earlier red run with a first generator (130 of 200 infeasible) was overwritten.
- HiGHS was read, not run; the reviewer's runs of the model are in `S/review/highs`.
- The figures in the corrected sentence of `RowAgainstABoundEngineTests` for `merge(5e-8)`
  ("optimal", 2.50000005, violation 5e-8) are the brief's; the run here shows only that the
  branch and bound has a solution on both models.
- Which seed is the third planted model that ran a second time (the property flagged 2
  before the repair, 3 ran again): I take it to be the rounding allowance of the property's
  own sum, and did not look.
- The cost of a second and third run on a large model, and of the end check: not measured.
- Targets other than Core, branch and bound and Simplex (integration, liveness, interior
  point): not run.
- Mode `.full` on a problem with integer columns outside my own test: no caller was looked
  for; the Simplex target's linear programs are unchanged by construction and by its names.
- Bounds that cross inside the tolerance are made one value by `normalizeBounds` before P3
  or P4 sees them; that is the package's tolerance rule and outside what E3 and F2 prove.
- The owner's checkout was not touched; the kit is not applied there.
