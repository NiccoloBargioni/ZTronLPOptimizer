# Report: PRE-22.1, 22.2, 22.3 (P2, P3, P4 as bound changes in mode `.boundsOnly`)

All three steps are green and have their kits. The three functions exist, are gated, and are not called from `runPasses`. Nothing was written outside `pkg/Sources`, `pkg/Tests` and `logs`.

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`

## Per step

**Clock caveat.** For 22.1 and 22.2 I stamped the start in the same message that carried the test text, so the stamp falls after the tests were composed. The honest upper bound is from the previous clock reading. For 22.3 I stamped first, then wrote. Test designs were planned before each stamp (reading and planning time).

### PRE-22.1 — `redundantRowsAsBounds()`
- **Clock:** start stamp 16:14:53, end 16:17:51 (2 min 58 s). Upper bound from the previous reading (16:13:24, end of the baseline run): 4 min 27 s.
- **Files:**
  - `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`: new section "M2 of §7.3" and the function.
  - `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift`: new helper `redundantSides(row:)`; `redundantRows()` now calls it.
  - `S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: 8 tests under `// MARK: - PRE-22.1`, the helper `fullWorkspace(_:rules:)`, two static models.
- **Red** (`S/logs/PRE-22.1-red.log`): "Test run with 27 tests in 1 suite failed … with 24 issues". 7 of the 8 new tests failed. The eighth, `inModeFullARedundantRowIsStillRemoved`, passed, as it must: it guards mode `.full` and a stub cannot fail it. The 19 earlier tests passed.
- **Green** (`S/logs/PRE-22.1-green.log`): "✔ Test run with 27 tests in 1 suite passed after 5.757 seconds."
- **The `.full` form's own tests** (`S/logs/PRE-22.1-full-form.log`): 15 tests in 2 suites passed.
- **Kit:** `S/kits/PRE-22.1`, 3 files.

### PRE-22.2 — `forcingRowsAsBounds()`
- **Clock:** start stamp 16:20:04, end 16:22:09 (2 min 05 s). Upper bound from the end of 22.1: 4 min 18 s.
- **Files:**
  - `PresolveRules+MILP.swift`: the function.
  - `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`: new helper `forcedColumns(row:atUpper:)`; `forcingRows()` calls it.
  - `S/pkg/Sources/ZTronLPCore/Model/Presolve.swift`: doc comment of `Statistics.boundsTightened` only.
  - `PresolveMILPTests.swift`: 12 tests under `// MARK: - PRE-22.2`, the helper `forced(...)`, one static model.
- **Red** (`S/logs/PRE-22.2-red.log`): "Test run with 39 tests in 1 suite failed … with 29 issues". 11 of the 12 new tests failed; `inModeFullAForcingRowIsStillRemoved` passed (the `.full` guard). The premises that do not depend on the stub held in red: `forcingSide(row: 0) == .upper` on the crossed model, and a run on it is infeasible in both modes.
- **Green** (`S/logs/PRE-22.2-green.log`): "✔ Test run with 39 tests in 1 suite passed after 5.813 seconds."
- **The `.full` form's own tests** (`S/logs/PRE-22.2-full-form.log`): 40 tests in 7 suites, 3 failed. All three are in `baseline-failing-names.txt`: `aRowLeftByAnInexactSubstitutionIsForcing`, `aRowOfLargeTermsWithinBothMeasuresIsForcing`, `theHeaderOfTheSlackRuleSaysWhatHoldsOfAStoredZeroAndOfARemovedRow`.
- **Kit:** `S/kits/PRE-22.2`, 5 files.

### PRE-22.3 — `dominatedColumnsAsBounds() -> String?`
- **Clock:** start 16:24:06 (stamped before the tests were written), end 16:27:44 (3 min 38 s).
- **Files:**
  - `PresolveRules+MILP.swift`: the function.
  - `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift`: new `enum Dominance` and `dominance(column:)`; `dominatedColumns()` calls it.
  - `S/pkg/Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: the one line of `assemble()`; its `!removing` branch now passes `unboundedColumn: unboundedColumn, unboundedDirection: unboundedDirection`.
  - `Presolve.swift`: doc of `Statistics.boundsTightened`, now naming P3 and P4.
  - `PresolveMILPTests.swift`: 14 tests under `// MARK: - PRE-22.3`, the helper `dominated(_:rules:)`, two static models.
- **Red** (`S/logs/PRE-22.3-red.log`): "Test run with 53 tests in 1 suite failed … with 39 issues". 13 of the 14 new tests failed; `inModeFullADominatedColumnIsStillRemoved` passed (the `.full` guard).
- **Green** (`S/logs/PRE-22.3-green.log`): "✔ Test run with 53 tests in 1 suite passed after 5.728 seconds."
- **The `.full` form's own tests** (`S/logs/PRE-22.3-full-form.log`): 23 tests in 4 suites passed.
- **Kit:** `S/kits/PRE-22.3`, 8 files. It also holds `Tests/ZTronLPCoreTests/PresolveM2FindingTests.swift`, written between 22.2 and 22.3.

## The Core target after 22.3

- Log: `S/logs/core-after-22.3.log` (16:27:52 to 16:28:17).
- Result line: "✘ Test run with 996 tests in 100 suites failed after 21.757 seconds with 118 issues (including 18 known issues)."
- 72 failing test names, in `S/logs/core-after-22.3-failing-names.txt`. That file has one extra line, "run with 996 tests in 100 suites", because `names.sh` also matches the result line.
- 71 of the 72 are in `S/logs/baseline-failing-names.txt`.
- The one new name is `theFullFormOfP3FixesOverCrossedBounds()`, my finding test (below).
- I did not establish cleanly whether any Core test that failed in the baseline now passes: the baseline list covers the whole suite and does not say which target a name belongs to. A cross-check by file name from the baseline log found none, but that filter misses parameterized tests.

## Lint

Six lines before 22.1 and the same six after each step (`S/logs/lint-before-22.1.txt`, `lint-after-22.{1,2,3}.txt`, compared with `diff`):
```
lint: Tests/ZTronLPBranchAndBoundTests/CutSearchReviewFindingTests.swift:90: @unchecked Sendable without an // INVARIANT: comment directly above it (rule C3)
lint: Tests/ZTronLPBranchAndBoundTests/EngineStubTests.swift:150: @unchecked Sendable … (rule C3)
lint: Tests/ZTronLPBranchAndBoundTests/EngineStubTests.swift:178: @unchecked Sendable … (rule C3)
lint: Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift:1632: @unchecked Sendable … (rule C3)
lint: blocking primitive matching /NS(Recursive)?Lock|…/ (rule C6):
lint: raw tolerance literal 1e-3 in Sources/ZTronLPBenchmarks/main.swift: 1 in the code, 0 on Scripts/tolerance-allowlist.txt (rule D14); …
```
The brief names only the `UnscaledResolveTests.swift` line as known. The other five were there before my first edit. No new literal and no new constant.

## What was built (signatures for 22.5)

In `extension PresolveWorkspace`, `PresolveRules+MILP.swift`:
```swift
mutating func redundantRowsAsBounds()
mutating func forcingRowsAsBounds()
mutating func dominatedColumnsAsBounds() -> String?
```
Each starts with `guard !removing, rules.contains(<member>)`. Each has a doc comment covering the rule, the gate, what a firing is, what is not touched, the proofs by name and the cost.

Shared judgement, one helper per rule in its `.full` file; the `.full` function calls the helper and is otherwise unchanged:
```swift
func redundantSides(row i: Int) -> (lower: Bool, upper: Bool)                  // PresolveRules+RedundantRows.swift
func forcedColumns(row i: Int, atUpper: Bool) -> [Presolve.ForcedColumn]?      // PresolveRules+ForcingRows.swift
enum Dominance: Sendable, Equatable { case notDominated; case bound(value: Double, atUpper: Bool); case infeasible(String) }
mutating func dominance(column j: Int) -> Dominance                            // PresolveRules+DominatedColumns.swift
```
- `redundantSides` is the cheap test with `feasibility` followed by `removalTolerance(row:)`, moved verbatim.
- `forcedColumns` is the loop that chose the bound; it returns `nil` where the old code set `boundsAreFinite = false`.
- `dominance` is the old body of the loop up to the choice of the bound, moved verbatim: the sign and lock tests, `normalizeBounds(j)` with `changed` where it moved a bound, the lower-bound case first, and the PRE-09.3 record. It is `mutating` because that code always was.

Behaviour of the three functions:
- **P2:** every active row with `rowCount ≥ 2`. Each redundant side that is still finite goes through `relax(row:side:)`. One firing per row with at least one side relaxed: `record(nil, rule: .redundantRows)` and `changed = true`. Otherwise nothing.
- **P3:** rows in index order.
  1. `forcingSide(row:)`.
  2. If any active column stored in the row has `xl > xu`, the row is left alone.
  3. `forcedColumns`.
  4. If any integer forced column has a value that is not whole, the row is left alone.
  5. `setBounds(column:lower:upper:)` with both ends at the forced bound, for each column not already there.
  6. One firing with k = the number of ends replaced, when k > 0.
- **P4:** `dominance(column:)`; on `.bound`, skip if `xl == xu`; skip if the column is integer and the value is not whole; else `setBounds`, `record(nil, rule: .dominatedColumns, boundsTightened: 1)`, `changed = true`. `.infeasible` returns the reason.

## Where a row or a reading did not hold, and what I did

1. **P3's proofs cover exact forcing; the shared test admits rounding.**
   - The Lean theorems (`forcing_up_fixes`, `forcing_up_same_mfeasible`, …) assume L_i = ru_i exactly.
   - `forcingSide(row:)` admits a distance of rounding size: σ = 1e-12 relative in the row's units and ρ = 1e-10·min |a_ij|·max(1, |b_j|).
   - In exact arithmetic that distance is a slack, and `forcing_within_slack_loses_optimum` is the Lean witness that a slack loses the optimum.
   - The bound on what the code gives up (at most 1e-10·max(1, |b_j|) of each column's range) is argued in the header of `PresolveRules+ForcingRows.swift`, not proved in Lean.
   - The reading orders "the same tests, the same tolerances" as the `.full` form, so I shared `forcingSide` unchanged and built nothing new on the tolerance. The doc comment says where the proof stops.
   - Your call whether this needs a Lean statement before 22.5.

2. **Whether `.full`'s `forcingRows()` can meet crossed bounds.**
   - In a run: no. Every pass begins with `fixedColumns()`, which calls `normalizeBounds` on every active column whatever the rule set. In mode `.full` nothing writes a column bound between that and P3: P1 reads, M1 is gated off, P2 writes row bounds only.
   - The green confirmation is in `aRowWithCrossedBoundsIsNotForced`: `Presolve.run` with rules `[.forcingRows]` on the crossed model is infeasible in mode `.full` and in mode `.boundsOnly`.
   - Called by hand on a workspace: yes; it removes the row and fixes x = 1, y = 0. I wrote the failing test for that (see Defects) and repaired nothing.

3. **"No other rule records in this mode": holds.** `unboundedColumn` is written in two places: `emptyColumns()`, behind `guard removing`, and the P4 judgement, which in `.boundsOnly` is reached only through the new function.

4. **Who reads `Presolve.unboundedColumn` of a `.boundsOnly` run: nobody.**
   - `BranchAndBound.swift` has two `.boundsOnly` runs (lines 262 and 628) and reads only `pre.outcome` and `pre.reduced` from each.
   - The readers of the record are `Simplex.swift` and the interior point, each on its own `.full` run; no other target runs `.boundsOnly`.
   - So after 22.5 the search will not see the record. The column stays in the root LP, which is then unbounded or infeasible, and the engine says which.

5. **Lint baseline:** six known lines, not one (above).

6. **`rowCount ≥ 2` means something different in this mode.** In `.boundsOnly` nothing is substituted, so `rowCount` is the number of stored entries and never falls. A row with one unfixed column and several fixed ones counts as two or more and is P2's or P3's here; in `.full` it would have become a singleton row. I built the line as written. It is what lets P2 free a row after P3 fixed its columns (`aForcedRowIsRedundantAfterwards`).

## Decisions of my own

- **Crossing guard of P3 covers every active column stored in the row, stored zeros included.** That is the literal reading of "a row with a column whose working bounds cross". The alternative, forced columns only, is what the Lean hypothesis needs. Leaving the row alone is harmless either way, since such a problem has no point. One assertion in `aRowWithCrossedBoundsIsNotForced` pins it; flip that line if you read it the other way.
- **"Whole number" is tested exactly**, `value != value.rounded()`, with no tolerance, in P3 and P4. A tolerance would have been a new constant.
- **k for P3** is the number of ends replaced: `(xl != v ? 1 : 0) + (xu != v ? 1 : 0)` per column, which is 1 for each column not yet fixed under consistent bounds. The first test expects 2 for two columns.
- **Order inside P4:** `dominance` first (so `normalizeBounds` runs as in `.full`), then the equal-bounds skip, then the integer check. Consequences, each tested:
  - A column that `normalizeBounds` collapses to a midpoint sets `changed` and is no firing.
  - With `.integerRounding`, the rounding counts its own `.integerRounding` firing and 2 bounds before P4 counts 1.
  - An integer column with cost 0, neither lock, a fractional lower bound and a whole upper bound is left alone without `.integerRounding`: the bound to be taken is the lower one.
- **`usedRulesBeyondV01`** is set by every firing of the three rules through `record`, as for M1. The unbounded record does not set it. Only `Simplex.swift:810` reads the flag, on its own run.
- **Every "nothing happens" test carries a control** in the same test, so it was red on the stub.
- **Between steps** I wrote the finding test (16:22:09 to 16:24:02), outside any step's clock.

## Where the package now differs from HiGHS (v1.16.1, `S/HiGHS/highs/presolve/HPresolve.cpp`)

- **All three:** HiGHS removes (row, or row and columns, or column) and pushes a postsolve record, in MIP presolve too. In `.boundsOnly` this package keeps every row and column: a freed row stays with bounds ±∞, a fixed column stays with equal bounds.
- **Redundant row** (`isRedundant`, line 331):
  - HiGHS uses a flat `primal_feastol` on both sides; here it is `feasibility · min(1, max|a|)`, so stricter on rows of small coefficients.
  - HiGHS removes the whole row or nothing; here one side alone is also set to its infinity.
- **Forcing row** (`checkForcingRow`, line 3495):
  - HiGHS admits `|rowSide − impliedRowBound| ≤ max(primal_feastol / dynamism, ε)`; here only rounding (σ, ρ, E), so fewer rows are found forcing.
  - HiGHS reads the activity over the original column bounds (`getSumUpperOrig`, `getSumLowerOrig`) and fixes only when every column's model bound is as tight as its implied bound (`nfixings == rowsize`); here the working bounds are read as they stand.
  - HiGHS then removes the row singletons that arise; here that is left to the next pass.
- **Integer column at a fractional forced bound:** HiGHS rounds once at the start (`checkOriginalModelBounds`: `ceil(l − feastol)`, `floor(u + feastol)`) and never meets it. Here the row, or for P4 the column, is left alone when it is met, which is only without `.integerRounding` or by hand.
- **Dominated column** (`detectDominatedCol`, line 3755):
  - HiGHS judges by implied bounds on the column's dual with `dual_feasibility_tolerance`, strongly and weakly dominated. Here it is the sign of the cost and the locks, with no tolerance, so fewer columns are found.
  - With no finite bound, HiGHS returns `kDualInfeasible` ("unbounded or infeasible") at once. Here the column is recorded and the run goes on; with cost 0 nothing happens.
  - I read that function to line 3815 only.
- **Crossed bounds:** HiGHS checks `col_lower > col_upper` once at the start. Here `normalizeBounds` runs at every pass start, P4 judges its own column, and P3 has the guard.

## Defects noticed, and the test for each

One, in code that is not the steps' own. Nothing was repaired.

- **`PresolveM2FindingTests/theFullFormOfP3FixesOverCrossedBounds`**
  - File: `S/pkg/Tests/ZTronLPCoreTests/PresolveM2FindingTests.swift`, suite `PresolveM2FindingTests`.
  - Red log: `S/logs/PRE-22-finding-1-red.log`, 2 issues.
  - What it shows: mode `.full`'s `forcingRows()`, called by hand on `x + y ≤ 1` with x in [1, 0] and y in [0, 1], removes the row and both columns, and the crossing is gone.
  - Not reachable through `Presolve.run` (point 2 above). It is what a reordering of the pass would meet. Whether this by-hand case counts as a defect or the test should go is yours to judge.

## What I did not do or could not check

- **Whole suite and release build:** not run. Only the `PresolveMILPTests` filter, three filtered runs of the `.full` forms' tests, the finding suite, and the Core target once, all debug.
- **`runPasses`:** untouched, as ordered. No answer of the package changes. Termination of the passes with the three rules in them is untested; the "second call fires nothing and leaves `changed` alone" tests are the basis for it.
- **Lean:** not compiled, as ordered. Every theorem name in the doc comments was checked against the `theorem` lines of `S/lean/BoundRulesAsBounds.lean` and of `verification/lean/DominatedColumns.lean`. The doc comments cite the Lean file as `verification/lean/BoundRulesAsBounds.lean`, its repository path.
- **Docs left stale on purpose** (22.5's, or outside my files):
  - "Mode `.full` only" on the three members in `Presolve.swift`.
  - The headers of the three rule files.
  - The doc of `record` in `PresolveWorkspace.swift` ("mode `.full` only" for `.redundantRows` and `.forcingRows`).
  - The docs of `unboundedColumn` in `PresolveWorkspace.swift` and `Presolve.swift`.
  - The first header lines of `PresolveRules+MILP.swift`, which still name M1 only; the M2 section has its own header at its `MARK`.
- **Existing tests that 22.5 will have to change.** `PresolveTests.swift` lines 1031, 1100, 1645, 1680, 3934 and 4045 assert that a `.boundsOnly` run does nothing for these three rules or records no unbounded column. They hold today.
- **Not checked, for 22.5:** whether the search verifies an incumbent against the problem as given or against `pre.reduced`. Once P2 frees rows in the root presolve, a later loosening of a bound by up to the tolerance can leave a freed row missed by |a_ij|·g (`redundant_lost_when_box_grows`). In this mode the loosening can come from the midpoint of `normalizeBounds`, the singleton-row value, or M1's crossing within the tolerance. I found no `maxViolation(at:)` call in `BranchAndBound.swift` and did not look further.
- **`unboundedColumnRay()` of a `.boundsOnly` presolve:** tested in one case only (`[-1, 0]`).
- **No measurement of cost.**
- **Build time:** the brief's 50 s per build was about 20 to 30 s here.