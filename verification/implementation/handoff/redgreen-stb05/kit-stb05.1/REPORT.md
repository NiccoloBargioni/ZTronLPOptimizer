*Saved by the orchestrating session from the author's final message (a sub-agent's write of a report file is refused).*

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.1/`

**One thing is missing from the kit: `REPORT.md` is not on disk.** The harness refused the write ("Subagents should return findings as text, not write report files"), and I did not go around it. Its content is below, complete; save it as `REPORT.md` if the kit needs the file.

The kit holds `edit.py`, its two sibling test files (`DualPhaseOneTests.swift`, `PhaseOneBoundsFindingTests.swift`), `baseline.txt`, `red.txt`, `green.txt`, `red-readers.txt`, `target.txt`, `warnings-as-errors.txt`, and the full logs in `logs/`.

---

# STB-05.1 — `phase1FreeBox`, `installPhaseOneBounds()`, flag `phaseOneBounds`

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok`; the checkout was not touched. All outputs are from one replay of the kit on a fresh sync of the scratch copy. Replayed on pristine copies of the three source files, the kit gives the same bytes as the scratch final state.

## What was built (line numbers of the final state)

| What | Where |
|---|---|
| `var phaseOneBounds = false` | `Sources/ZTronLPSimplex/SimplexEngine.swift` 219-221 |
| `static var phase1FreeBox: Double { 1000 }` (computed, as lint asks) | `SimplexEngine+Dual.swift` 25-35 |
| `mutating func installPhaseOneBounds()` | `SimplexEngine+Dual.swift` 122-153 |
| the cutoff test of `runDual` also needs `!phaseOneBounds` | `SimplexEngine+Dual.swift` 232-234 |
| `restoreTrueData()` also restores when `phaseOneBounds`, and lowers it | `SimplexEngine+Driver.swift` 10-14, 25 |
| `conclude(_:)` also restores when `phaseOneBounds` | `SimplexEngine+Driver.swift` 1240 |
| tests | `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` (new, 8 tests), `Tests/ZTronLPSimplexTests/PhaseOneBoundsFindingTests.swift` (new, 1 finding) |

This is 25 lines of code (21 + 1 + 3); the rest is doc comments.

`installPhaseOneBounds` sets the working bounds of every column and logical, basic or not, from its **true** bounds: free [−1000, 1000], lower only [0, 1], upper only [−1, 0], boxed or fixed [0, 0]. A nonbasic one becomes `.fixed` on a [0, 0] box, else `.atLower` if `d ≥ 0`, else `.atUpper`, then `placeNonbasic`. The basis hash is kept the way `installArtificialBounds` keeps it. `x_B` is left stale, since the row names `placeNonbasic` only.

Lean names cited in the doc comments: `placement_is_dual_feasible_in_the_box`, `phase_one_objective_formula`, `phase_one_objective_zero_iff_dual_feasible`, `nonbasic_values_are_bounded_by_the_free_box`, `box_feasible_values_are_bounded`, `values_are_bounded_by_the_free_box_false`. No mathematical claim beyond the Lean file is used.

## Decisions (your five questions first)

1. **Where the flag is read: here, in three places, not in STB-05.3.**
   - `restoreTrueData` (called by `prepare`, `secondOpinion`, `repeatUnbounded`, `refine`'s fallback, `reinstate`) and `conclude` (where every stop and every `EngineFailure` of `run` ends) now know the flag. A stop or failure thrown while the boxes are in place, a worker's next node on the same engine, and a stopped run's `x` are therefore covered before any run installs the boxes.
   - The cutoff test of `runDual` gets `!phaseOneBounds` beside `!artificialBounds`, because the objective under the boxes is the subproblem's.
   - *Other reading:* leave the flag write-only here and make `runDualPhaseOne` take the boxes off on every exit in STB-05.3. That stays open for STB-05.3 as a second belt; with this step a throw is already safe.
   - `restoreTrueData` is the restoration of an interrupted run and does not keep dual feasibility: a boxed column goes to the bound nearest to 0, not the one the sign of d asks for (`removal_status_rule_boxed_counterexample`). STB-05.2's `removePhaseOneBounds` is the removal that must.
   - The fourth place, `SimplexEngine+Crossover.swift:58`, is not a file of the group: see the finding.
2. Perturbation and shifts inside `runDual`: not this step (STB-05.3).
3. Built as you read it: boxes for all `n + m` variables, statuses for nonbasic ones only. Tested on the all-logical basis and on the basis of the five structural columns.
4. `d ≥ 0` → `.atLower`, with no tolerance (the Lean `place`): `d = 0` is at lower, `d = −1e-9` is at upper. `restoreDualFeasibilityByFlipping()` returns `remaining == 0`, `flipped == false`.
5. Computed `static var`. `Scripts/lint.sh <scratch>` prints the same two complaints as on the checkout (`UnscaledResolveTests.swift:1632-1633`), none from this step.
6. The kind is read from `trueLower`/`trueUpper` (the table's heading), not from the working bounds as `installArtificialBounds` does. A node's bounds (`applyBoundChanges`) are true bounds.
7. `.fixed` is decided by `lower[j] == upper[j]` after the box is set, which is the [0, 0] box. The Lean `place` tests the box, not the kind.
8. Stub: flag declared, `phase1FreeBox` returns 0, `installPhaseOneBounds() {}`. The four edits that read the flag are in `final`.
9. **Size.** The tests are 136 lines of code (204 with comments), not about 30. They cover five kinds × columns and logicals × four values of d, plus the four tests of decision 1. Say so if you want them cut; I did not cut on my own.
10. **Two test files, not one.** A test filter also matches the file name: `swift test --filter CheckedDualBoundTests` runs `CheckedDualBoundFindingTests`, which is in that file. A finding suite inside `DualPhaseOneTests.swift` would run, and fail, under the row's filter. It is therefore in `PhaseOneBoundsFindingTests.swift`, a file the header does not list.

## Tests (`swift test --filter DualPhaseOneTests`: 8 tests, 1 suite)

| Test | Against the stub | Shows |
|---|---|---|
| `phaseOneBoxesFollowTheTable` (the row's) | red, 25 issues | one column and one row of each kind, on both bases: the ten boxes, the flag, `phase1FreeBox == 1000`, `remaining == 0` and no flip (before: 5 and 15) |
| `aNonbasicIsPlacedByTheSignOfItsReducedCost` | red, 20 issues | d ∈ {−3, −1e-9, 0, 2} on nonbasic columns and on nonbasic logicals: statuses, values, basic ones untouched, hash equal to a rebuilt one (that line is a guard), nothing to flip |
| `theObjectiveIsMinusTheWeightedDualInfeasibility` | red, 2 issues | `phase_one_objective_formula` with computed duals: −3007 on the all-logical basis, −3020 on the structural one (row duals 3, −5, 15, 16, −17) |
| `theBoxIsChosenByTheTrueBounds` | red, 2 issues | working bounds of ±1e6 on the free column still give ±1000; a lower-only column that a node boxes gets [0, 0], `.fixed` |
| `aCutoffDoesNotEndARunUnderTheBoxes` | red, 1 issue, by accident: the stub installs nothing and the run on the true bounds hits the cutoff | `runDual(cutoff: −100)` under the boxes does not return `.cutoff` |
| `theTrueDataComesBackFromTheBoxes` | **guard** | `restoreTrueData` after the install: true bounds, flag down, values inside, hash consistent |
| `aStoppedRunIsConcludedOnTheTrueBounds` | **guard** | `conclude(.stopped)` after the install: true bounds, flag down, `x` inside its column bounds |
| `theNextRunSolvesTheTrueProblem` | **guard** | a run from `.basis` on an engine left with the boxes: −1 at (1, 0) (`finite_example_optimum`), not the subproblem's 0 at (0, 0) |

- The red run against the stub has 50 issues in all.
- The three guards and the cutoff test are red, 8 issues, on a tree that has the install but not the four reading edits (`red-readers.txt`). I made that tree by leaving those four replacements of `final` out, then put them back. Each edit has a test that fails without it.
- `#expect(engine.flag)` does not compile on the non-copyable engine, so such values are read into a `let` first.

## Finding

**`pushDuals` does not take the boxes off.** `PhaseOneBoundsFindingTests.pushingDualsStartsFromTheTrueBounds` fails at line 31; its control with the ±1e6 boxes, line 26, passes.

- `SimplexEngine+Crossover.swift:58` reads `if costsPerturbed || boundsPerturbed || artificialBounds { restoreTrueData() }`. It names the flags itself and the new one is not among them. The file is not in the group's header, so I did not repair it.
- It is not reachable today: nothing in `Sources` calls `installPhaseOneBounds`. It stays unreachable as long as the phase-1 run takes the boxes off before every normal return, because the line is reached only after `drive` returned `.optimal`.
- The repair is one token: `|| phaseOneBounds` there, or the call without its condition (`restoreTrueData` asks the same question). The test goes green with either. Your decision.

## Numbers

- **Baseline, before the first edit:** 247 tests, 44 suites, 120 issues (89 known). Failing suites: `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests`, `ResidualRefinementFindingTests`, `RoundingFloorWarningFindingTests`.
- **Final state:** 256 tests, 46 suites, 121 issues (89 known). The same four suites fail, plus `PhaseOneBoundsFindingTests` (1 issue). No other line of failure differs from the baseline.
- **`swift build --build-tests -Xswiftc -warnings-as-errors`:** `Build complete!`, no warning.

## What no test shows

- No run installs the boxes yet. A stop or a failure inside a real phase-1 run is STB-05.3's to test. Here the state is made by hand and `restoreTrueData`, `conclude`, `run`, `runDual` are called on it. `refine`'s fallback, `secondOpinion` and `repeatUnbounded` are covered only through `restoreTrueData`.
- Scaled engines: the boxes are in the scaled space, as the ±1e6 ones are, and the tests use engines without scaling.
- A reduced cost that is not a number (it goes `.atUpper`), crossed true bounds (`run` returns before any method), a problem without rows.
- Only `ZTronLPSimplexTests` was run. `ZTronLPBranchAndBoundTests` and `ZTronLPInteriorPointTests` use the engine. The flag is never up outside the new tests, so the four reading edits should change nothing there, but that was not measured.

## Commands and seconds (scratch copy, each with its build)

| Command | Seconds |
|---|---|
| `swift test --filter ZTronLPSimplexTests` (baseline) | 77.7 |
| `swift test --filter DualPhaseOneTests` after `tests` + `stub` (red; full rebuild after the sync) | 56.5 |
| `swift test --filter DualPhaseOneTests` after `final` (green) | 8.0 |
| the same on the tree without the four reading edits (`red-readers.txt`) | 7.5 |
| `swift test --filter ZTronLPSimplexTests` (final state) | 25.3 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 56.0 |
| `python3 -I edit.py <root> check` | under 1 |
