# Brief: the two repairs of group PRE-22 (the owner: "Repair both now")

You repair two defects that the review of group PRE-22 found in the default root presolve of
branch and bound (mode `.boundsOnly`: P2, P3 and P4 as bound changes). You are the author the
group's rows name (Fable 5.2 at high effort). The owner's word covers these two findings and
the stale sentences listed at the end; it covers nothing else.

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`, R = `S/repair`.

## Where you work, and the rules

- Write only under `S/pkg/Sources`, `S/pkg/Tests`, `R/logs`, `R/authors`. `S/pkg` is a copy of
  the package as the checkout has it now (group PRE-22 applied, the reviewer's four test
  files in). Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command that
  changes anything, no download, no `lean` (the proofs are done: see below).
- **Tests first, seen red.** Write the tests of a part, run them against the code as it is,
  keep the log (`R/logs/A-red.log`, `R/logs/B-red.log`), then repair, then green
  (`-green.log`). A test that is green before the repair is a confirmation: say so by name,
  do not count it as red. Every new thing you find in other code gets a bare failing test in
  `Tests/ZTronLPCoreTests/PresolveM2FindingTests.swift` and no repair.
- **Do not refuse a healthy case.** Each repair must leave every exactly forcing row and
  every row that stays redundant treated as before. Tests say so (below).
- No new public declaration. No new option, switch or statistic. Mode `.full` on a linear
  program must not change by one bit.
- The proofs: `R/lean/BoundRulesAsBounds.lean`, sections E and F, and `R/lean/REPORT-repair.md`.
  Read the report before you write code. If it says a statement of the brief was refuted,
  the report's true statement is what you build, and you say so first in your report. An
  unproved mathematical claim is not built on: if you need one that is not there, stop and
  report it.
- HiGHS v1.16.1's source is at `S/HiGHS` (`highs/presolve/HPresolve.cpp`, forcing rows near
  lines 3494-3549, the rounding of integer bounds 3955-3968); `/opt/homebrew/bin/highs
  --presolve on|off <model.lp>` runs a model. It settles an implementation doubt. Say in the
  report, in two or three sentences, what HiGHS does with an integer column in a forcing row
  and with which tolerance, and how the repair differs.
- Build and test in `S/pkg` with `swift build` / `swift test --filter …` (debug). Other
  suites fail there on purpose (findings kept red): judge a target by names, not by its
  exit code. The names that failed before the repair: `R/logs/core-names-before.txt`,
  `R/logs/bb-names-before.txt` (made by `zsh S/names.sh <log>`), plus the four tests of
  `ReviewPRE22SearchFindingTests` and `ReviewPRE22FindingTests`.
- **The clock.** Part A 10 minutes, part B 15, part C 5, part D 15. Note the clock at each
  part's start and end. At 45 minutes in all, stop and report where it stands and what is
  left. Do not add machinery, mutation runs or reviews.

## Part A (critical): P3 fixes an integer column only below one step

The defect: `forcingSide(row:)` (`Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`)
calls a row forcing when the distance d is of rounding size (`isRounding`: `|d| ≤ σ` and
`|d| + E ≤ ρ`, ρ = 1e-10 · min |a_ij|·max(1, |b_j|)). For an integer column with |b_j| ≥ 1e10
that admits d ≥ |a_ij|, a whole integer step, and `forcingRowsAsBounds()`
(`PresolveRules+MILP.swift`) fixes the column one step short. Red test, the reviewer's:
`ReviewPRE22SearchFindingTests/p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits`
(`Tests/ZTronLPBranchAndBoundTests/ReviewPRE22SearchFindingTests.swift`; the model is in
`ReviewPRE22Models` there).

The repair (Lean E1, E3, E4): an integer column j of a forcing row is fixed only where the
bound on the true distance is below its step, `reach < |a_ij|`, strictly, with `reach` the
`|d| + E` that `isRounding` already forms (rounded up as there). Build:
- a function beside `isRounding` that returns that reach for a row and side (one source of
  the number; `isRounding` uses it and behaves exactly as before);
- in `forcingRowsAsBounds()`: an integer forced column whose `|coefficient|` is not above
  the reach is skipped; every other forced column is fixed as before; the row stays (it
  does anyway). A row where nothing is replaced does not fire. The two existing guards
  (crossed bounds, a fractional forced value) stay as they are.
- mode `.full`, `forcingRows()`: there the row is removed with its columns, so a column
  cannot be left out. First a test: mode `.full` on the reviewer's model with its integer
  marks. If it shows the same loss, the row is left alone in mode `.full` when it has an
  integer column whose `|coefficient|` is not above the reach (the whole row, not the
  column). A row without such a column, and every row of a linear program, is treated as
  before. If the test is green as the code is, change nothing in mode `.full` and say so.

Tests first, in a new suite `Tests/ZTronLPCoreTests/PresolveM2RepairTests.swift`:
- the reviewer's model through `Presolve.run(lp, mode: .boundsOnly)`: x keeps its upper
  bound 2e10 + 1; the continuous y is fixed at 1e5 (the per-column reading) (red);
- the same with the row written as `≥` on the negated coefficients (the lower side) (red);
- not refused, exactly forcing: a row with d = 0 and an integer column whose bound is 1e10
  or more still fixes that column (confirmation: green before and after);
- not refused, the usual case: a forcing row over integer columns with small bounds fixes
  all of them as before (confirmation);
- the edge, if you can build it in doubles: a slack just below the step fixes, a slack at
  the step does not. If doubles do not let you place it, say what you tried;
- mode `.full` on the mixed model (as above);
- mode `.full` on the same model with no integer mark: unchanged (confirmation).

## Part B (high): a side P2 freed is judged again over the final bounds

The defect: `redundantRowsAsBounds()` frees a side that no point of the working box
violates. Later in the same run another rule can give a column a value outside its bound (a
crossing inside the tolerance: the singleton-row rule, M1's midpoint), the freed side is no
longer implied, and P4 has meanwhile fixed columns that the freed row no longer held. Red
test, the reviewer's:
`ReviewPRE22SearchFindingTests/aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox`.

**Giving the side back at the end is not the repair** (Lean F3: with the side back, the
column P4 fixed makes the problem infeasible). The repair (Lean F1, F2), on the pattern
`Presolve.run` already has for `impliedFreePromisesHold()` (`Presolve.swift`, about line
715):
- the workspace remembers every side `redundantRowsAsBounds()` frees: row, side, the bound
  it had;
- after the passes of a run where `removing` is false, each remembered side is judged
  again over the final working bounds, by the same judgement P2 makes
  (`redundantSides(row:)`, its tolerance included) on the row with that bound back. One
  walk per freed row; no copy of the workspace per row;
- if every side still holds: the run is the result, exactly as before the repair;
- if not: the passes run again from the start on a fresh workspace in which
  `redundantRowsAsBounds()` leaves those rows alone (a set of kept rows on the workspace),
  and that run is checked the same way. If it fails too, a third run frees no row at all
  and is the result. Three runs at most. `stop` is asked as the existing code asks it; a
  run that halts infeasible is the answer, as now.
- Mode `.full` is untouched: there P2 removes rows and the postsolve owns them.

Tests first, in the same new suite:
- the reviewer's model (`ReviewPRE22Models`, copy its numbers; do not import across
  targets) through `Presolve.run(lp, mode: .boundsOnly)`: the first row keeps its finite
  side in the result, and x1 is not fixed at 1 (red);
- a property, as a helper `everyFreedSideIsImplied(_ pre:)`: every row side that is finite
  in the model and infinite in the reduced problem is satisfied by the corner of the
  reduced box that is worst for it (work the activity in the test from the reduced bounds
  and the matrix). Asserted on the reviewer's model (red), and over the instance families
  of `PresolveMILPTests` (`boundRulesKeepTheOptimumInARun`'s) and 200 random mixed models
  of your making with crossings inside the tolerance planted (confirmation or red: say
  which, and how many models ran a second time, counted through whatever the test can
  observe without a new declaration; if nothing lets you count, say so);
- not refused: a model where P2 frees a row and nothing moves a column out afterwards
  gives the result it gave before the repair, bit for bit (compare with the expectations
  that `PresolveMILPTests/aDefaultRunFreesARedundantRow` already holds);
- `stop` answered yes between the first run and the second ends the run with `nil`;
- the third run: try to build a model whose second run fails the check too. If you cannot
  within a few minutes, say so plainly; do not add a seam for it.

When A and B are green: the reviewer's two search tests named above must pass; the other two
finding tests (`theIncumbentRuleStillGuardsARowThatP2Freed`,
`theSingletonRowAndTheRoundingDoNotTakeTurnsForever`) are not yours and must stay as they
are (report it if one changes). Kit: `mkdir R/kits/repair` and copy into it, with their
paths under `Sources`/`Tests`, every file of `S/pkg` that differs from `R/base` (which holds
`Sources` and `Tests` as they were before you started), with a `files.txt`.

## Part C: the sentences the group made stale or false

Correct each, wording only, no behaviour; list old and new in the report. A comment that
part A or B changes anyway is corrected there.
- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` near 726-728, 939-941, 1211-1213 ("in
  mode `.boundsOnly` that function still does nothing") and near 1256 ("not in the
  presolve's pass yet").
- `Sources/ZTronLPBranchAndBound/TreeSearch.swift` near 423: "`IncumbentRule`, on the problem
  as given": it reads the presolved problem (rows freed, columns fixed). Say what is true,
  including that a freed side is implied by the final bounds (part B) and that a point
  outside a bound by the tolerance can still miss it (the review's finding 3, open).
- `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` near 257-260 and 621-623 (`rootCuts`:
  "all of the feasible ones" is false since P4 keeps an optimum, not every point).
- `Tests/ZTronLPBranchAndBoundTests/RowAgainstABoundEngineTests.swift` near 276-279: "the
  branch and bound answer infeasible" is false for `merge(5e-8)` since PRE-22.5 (it answers
  "optimal", 2.50000005, violation 5e-8). The sentence only; the test's expectations stay.
- `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift` near 139 ("the rule is
  MILP-safe") and `PresolveRules+MILP.swift` near 403-404 and 432 ("admits rounding and no
  tolerance"): say what holds after part A.

## Part D: the targets

`swift test --filter ZTronLPCoreTests` and `swift test --filter ZTronLPBranchAndBoundTests`
in `S/pkg`, logs to `R/logs/core-after.log`, `R/logs/bb-after.log`; names with
`zsh S/names.sh`; compare with the lists before. Expected: gone, the reviewer's two tests;
new, nothing. Every other new or gone name is reported with its cause, and an older test
that the repair changes is brought up to date only where the repair is the reason, each
listed with old and new expectation. Then `swift test --filter ZTronLPSimplexTests` the same
way if the clock allows (it uses the presolve in mode `.full`).

## The report (`R/authors/report-repair.md`, and the same text handed back)

First: anything the Lean report refuted and what you built instead; then per part: the tests
by name with red and green counts and log paths, what was built (functions, files), what was
not built and why; the HiGHS sentences; the lists of part C and part D; the clock per part;
what you did not check.
