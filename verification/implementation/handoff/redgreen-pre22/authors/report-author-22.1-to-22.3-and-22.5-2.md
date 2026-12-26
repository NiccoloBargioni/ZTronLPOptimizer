# PRE-22.5 report: the three rules are in the `.boundsOnly` pass

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`

**Status.** Both parts are done inside their clocks. Suite `PresolveMILPTests` is green, and the two targets have no failing test that was not already failing before the group, except the expected finding test. Three things need your decision:

1. **One kind 3:** the default search's answer changed from `.infeasible` to `.optimal` on one model of a baseline-failing test. Nothing was touched.
2. **The baseline list is short by 9 names** of the branch and bound target, so `comm` against it reports 9 false "new" names.
3. **One open low finding now passes** as a side effect of a doc sentence I wrote.

---

## Part 1: wiring, tests, suite green

**Clock:** start 16:40:07, end 16:45:45 (5 min 38 s: over the 5-minute package, under the 8-minute stop). Red was read at 16:42:47, green at 16:44:21.

**Sources changed** (all under `S/pkg/Sources/ZTronLPCore/Model/`):
- `PresolveRules+RedundantRows.swift`, `PresolveRules+ForcingRows.swift`, `PresolveRules+DominatedColumns.swift`:
  - The wiring: the first line of each of `redundantRows()`, `forcingRows()`, `dominatedColumns()` is now `guard removing else { return …AsBounds() }`, followed by the old `rules.contains` guard. Nothing of mode `.full` changes.
  - The header and the gate of each now say what the rule does in each mode.
- `PresolveRules+MILP.swift`: the file header names the M2 section; the three gates say the pass reaches them through the `.full`-named functions.
- `PresolveWorkspace.swift`: `runPasses` doc and inline comments (the `.boundsOnly` pass is rounding, P1, M1, P2, P3, singleton rows, P4); `record`'s doc says what one firing of the three rules is in each mode.
- `Presolve.swift`: docs of `.redundantRows`, `.forcingRows`, `.dominatedColumns`, `Mode.boundsOnly`, `Rules.all`.

**Tests changed:** `S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift` and `S/pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`.

**New tests** under `// MARK: - PRE-22.5` (6 functions; the suite goes from 55 to 61):
- `aDefaultRunFreesARedundantRow`
- `aDefaultRunFixesTheColumnsOfAForcingRow`
- `inADefaultRunM1MeetsAForcingRowFirst`
- `aDefaultRunFixesADominatedColumn`
- `thePassesEndWhereTheRulesFeedOneAnother`
- `boundRulesKeepTheOptimumInARun` (3 arguments)

Each per-rule test has the run without the member and the mode `.full` run on the same model.

**Red** (`S/logs/PRE-22.5-red.log`): "✘ Test run with 61 tests in 1 suite failed after 13.384 seconds with 35 issues." Eleven names failed:
- The six new ones. Of `boundRulesKeepTheOptimumInARun`'s three cases only "family 2, without M1" recorded issues (the quarter expectations); the comparison itself already held, with 0 firings of the three rules printed.
- Five older ones I had brought up to date before the red run: `aRunCountsWhatM1Tightened`, `tighteningThatCrossesBoundsIsInfeasible`, `inModeFullARedundantRowIsStillRemoved`, `inModeFullAForcingRowIsStillRemoved`, `inModeFullADominatedColumnIsStillRemoved`.

**Green:**
- `S/logs/PRE-22.5-green.log`: "✔ Test run with 61 tests in 1 suite passed after 12.268 seconds."
- `S/logs/PRE-22.5-green-2.log` (suites `PresolveMILPTests` and `PresolveTests` together, after the `PresolveTests` edits): "✔ Test run with 318 tests in 2 suites passed after 13.875 seconds."

**Summary lines printed (green):**
- `PRE-22.5 boundRulesKeepTheOptimumInARun, family 1, default rules: 40 instances, 0 failed, P2 (redundantRows) fired on 9, P3 (forcingRows) on 0, P4 (dominatedColumns) on 6 instances, 13 row sides freed and 37 columns fixed in all; M1 fired on 31 instances`
- `PRE-22.5 boundRulesKeepTheOptimumInARun, family 2, default rules: 40 instances, 0 failed, P2 (redundantRows) fired on 40, P3 (forcingRows) on 0, P4 (dominatedColumns) on 34 instances, 100 row sides freed and 251 columns fixed in all; M1 fired on 40 instances`
- `PRE-22.5 boundRulesKeepTheOptimumInARun, family 2, without M1: 40 instances, 0 failed, P2 (redundantRows) fired on 40, P3 (forcingRows) on 38, P4 (dominatedColumns) on 32 instances, 90 row sides freed and 238 columns fixed in all; M1 fired on 0 instances`
- 22.4's two lines are unchanged (8/0/6 and 40/38/33).
- `PRE-21.6 tighteningFindsSomethingOnMostInstances: M1 fired on 31 of 40 instances in the default run of mode .boundsOnly, 88 bounds tightened in all (by every rule; without M2: M1 on 31, 79 bounds)`
- `PRE-21.5 tighteningKeepsEveryIntegerPoint: 40 instances, 0 failed, 51076 feasible points in all, M1 fired on 31 instances, 79 bounds tightened, …`

**A rule that fires on no instance of a run:** P3 fires on 0 of 40 in both default-rule runs. M1 runs first, tightens the forcing row's columns to the forced values, and P2 frees the row in the same pass. `inADefaultRunM1MeetsAForcingRowFirst` shows this on `forcingModel`. Without M1, P3 fires on 38 of 40 of family 2.

**The passes end:** on the model of `thePassesEndWhereTheRulesFeedOneAnother` (P3 fixes, the next pass's P2 frees both rows, P4 then takes z) two passes do everything. The result and statistics are identical under limits 2, 3 and 100; at limit 1 only P3 has fired.

**Kits:**
- `S/kits/PRE-22.5`: 9 files, snapped at the end of Part 1 as the brief orders.
- `S/kits/PRE-22.5-part2`: 14 files, snapped after Part 2. This one is my own decision: Part 2 changed five more test files and `snap.sh` refuses an existing kit.

### Older tests brought up to date in Part 1

`PresolveMILPTests`:

| Test | Old expectation | New expectation | Reason |
|---|---|---|---|
| `tighteningKeepsEveryIntegerPoint` | run with `withM1` | run with `withM1.subtracting(.dominatedColumns)`, said in its comment | P4 keeps the optimum, not every point (`fix_lower_drops_points`). Lists equal on all 40, numbers unchanged: no finding. |
| `tighteningFindsSomethingOnMostInstances` | M1 on more than half in the default run | assertion unchanged; M1 still on 31 of 40 | The premise holds. The printed bound count of the default run is 88 (79 without M2); a second run without M2 was added for that count only. |
| `aRunCountsWhatM1Tightened` | default run: xu [3, 4], M1 fired 2, 2 bounds; without M1: xu [10, 10] | those on `m1WithoutM2` and `neitherM1NorM2`; default run added: xl [0, 1], xu [0, 1], ru [inf], M1 2, P4 2, P2 1, 4 bounds | P4 fixes both columns, then P2 frees the row. |
| `theBoundsOnlyModelWithM1Named` | default run and `withoutM1` | same assertions on `m1WithoutM2` and `neitherM1NorM2` | The default run now also frees row 2 and fixes x1. |
| `tighteningThatCrossesBoundsIsInfeasible` | `withoutM1` leaves xu [10, 10] | that on `neitherM1NorM2`; `withoutM1` now gives xu [10, 0] | P4 fixes the costless y. |
| `inModeFull…IsStillRemoved` (my three of 22.1 to 22.3) | last block: the `.full`-named function does nothing in a `.boundsOnly` workspace | it hands over: row freed (rl [−inf, −inf], ru [inf, 0.5]); columns fixed ([1, 2]); column fixed ([3, 0] to [3, 3]); `fallingModel` recorded (column 0, direction −1) | The wiring itself. |

`PresolveTests`:

| Test | Old expectation | New expectation |
|---|---|---|
| `boundsOnlyKeepsEveryRowAndColumn` | rows the model's, xu [inf, 2, 4] | default run: rl [3, −inf], xu [inf, 1, 4], P2 1, P4 1, P3 0 (worked by hand in the comment). The old expectation is kept as a second run with the three members taken out. |
| `everyPlantedRedundantRowIsRemoved` (`.boundsOnly` part) | identity, 0 firings, rows the model's | identity, nothing removed, every planted redundant row has both sides infinite, every side is the model's or its infinity, fired > 0 exactly where a side changed. Holds on all 100 seeds. |
| `aRedundantSideIsRelaxed` | ru [5], 0 firings | rl [1], ru [inf], 1 firing, 0 rows removed |
| `everyPlantedForcingRowIsFound` (`.boundsOnly` part) | 0 firings, bounds equal to the v0.1 run's | at least 1 firing, nothing removed, rows the model's, every column of a planted row has xl == xu, every column has the v0.1 bounds or is fixed within them |
| `aForcingRowFixesItsColumnsAndGoes` | `.isIdentityMapping` only | identity, xl [1, 2, 0], xu [1, 2, 10], rows the model's, 1 firing, 2 bounds, nothing removed |
| `aDominatedColumnGoesToItsUpperBound` | 0 firings, bounds the model's, `!usedRulesBeyondV01` | 1 firing, xl [3, 0, 0], xu [3, 10, 10], `usedRulesBeyondV01`, rows the model's, 1 bound |
| `aDominatedColumnThatImprovesForeverIsRecorded` | `.boundsOnly`: `unboundedColumn == nil` | column 0, direction −1, identity, empty statistics, bounds the model's |

---

## Part 2: the two targets

**Clock:** start 16:45:49, end 16:55:33 (9 min 44 s, under the 15-minute stop).

**Result lines** (final runs, after the updates below):
- Core (`S/logs/core-after-22.5.log`): "✘ Test run with 1004 tests in 100 suites failed after 31.603 seconds with 117 issues (including 18 known issues)." 71 failing names; the only one not in the baseline list is `theFullFormOfP3FixesOverCrossedBounds()`, as expected.
- Branch and bound (`S/logs/bb-after-22.5.log`): "✘ Test run with 1022 tests in 90 suites failed after 43.569 seconds with 267 issues (including 28 known issues)." 164 failing names; 9 are not in the baseline list and none of them is new (next section).
- First runs, before the updates, are kept as `S/logs/core-after-22.5-first.log` (128 issues, 75 names) and `S/logs/bb-after-22.5-first.log` (88275 issues, 167 names).

### The baseline list is short by 9 names

`S/logs/baseline-failing-names.txt` lacks nine names of the branch and bound target. In `S/logs/whole-suite-baseline.clean.log` each of them has its "started" line and the same "recorded an issue" lines as now, but no "✘ Test … failed after" line, which is what `names.sh` reads. I did not find out why the lines are missing.

All nine are in `CutReviewFindingTests.swift`, which is identical to `S/base` by `cmp`:
- `aCoefficientStoredInTwoPartsIsEliminatedThroughItsSum()`
- `aCutRowHasANameOfItsOwn()`
- `aNoiseEntryOnALogicalWithoutABoundDoesNotCostTheRow()`
- `aRhoThatIsNotFiniteGivesAnErrorThatIsNot()`
- `aRowWhoseOwnIntegerColumnHasABoundThatIsNotAnIntegerIsCutByItsOwnFraction()`
- `aSideWithoutAViolatedCutIsTriedWithTheOtherKey()`
- `theBoundHoldsWhereTheOptimumIsOutsideTheBox(seed:) with 3 test cases` (same three seeds: 3070, 3379, 4431)
- `theCoverStepsDoNoWorkThatIsThrownAway()`
- `theDocsOfTheShiftOnADistanceAndOnARefusal()`

So I compared by issue lines per test instead:
- **Branch and bound:** baseline part is lines 10450 to 38245 of the clean log ("✘ Test run with 1022 tests in 90 suites failed after 57.077 seconds with 268 issues (including 28 known issues)"). 164 tests recorded issues then and the same 164 now, with the same count each, except one test that went from 7 to 6 (the kind 3 below). Files: `S/logs/baseline-bb-issue-counts.txt`, `S/logs/bb-after-22.5-issue-counts.txt`.
- **Core:** baseline part is lines 6201 to 10356 ("… 961 tests in 99 suites … 116 issues"). 70 tests with issues then and 70 now: `theDocOfRecordSaysWhatAFiringOfP4Is` is gone, my finding test (2 issues) is added.

### New failing names by kind

**Kind 1:** none.

**Kind 2:** seven tests, all brought up to date, all passing now.
- `S/logs/PRE-22.5-part2-core-updated.log`: "✔ Test run with 21 tests in 3 suites passed after 5.686 seconds."
- `S/logs/PRE-22.5-part2-bb-updated.log`: "✔ Test run with 4 tests in 2 suites passed after 3.395 seconds."

| Test | Old expectation | New expectation |
|---|---|---|
| Core `ReviewPRE14GroupGapTests/inBoundsOnlyTheRuleNeitherMergesNorGivesAVerdict` | with default rules less M1, and in the default run, rows are the model's on the pair that merges | the duplicate-rows claim is tested with default rules less M1 and less the three members; default run of "merges": rl [−inf, 3], ru [10, inf] (M1 takes y ≤ 5, P2 frees one side of each row); "moves" keeps its rows; both stay identity with m = 2 |
| Core `BoundTighteningRepairTests/thePassLeavesARowOfOneColumnToTheSingletonRowRule` | xu [3], with M1 equal to without | that on rule sets without `.dominatedColumns`; with it: x fixed at 0 (after the singleton row writes x ≤ 3), with M1 equal to without, M1 fired 0, P4 fired 1 |
| Core `BoundTighteningToleranceSwitchTests/theRowsReadingTightens` | chain model: xu [1, 10, 10] | that without `.dominatedColumns`; default: xu [1, 10, 0] (P4 fixes the costless z) |
| Core `BoundTighteningToleranceSwitchTests/theRowsReadingKeepsEveryIntegerPoint` | default rules | both readings run without `.dominatedColumns`; 0 failed, 51076 points, M1 on 31 (column) and 33 (row) |
| B&B `BoundTighteningReviewProbeTests/m1KeepsEveryExactIntegerPointOnFractionalData` | default rules, 0 cut off | both runs without `.dominatedColumns`: 1500 models, 91243 points, 0 cut off, 0 wrongly infeasible |
| B&B `BoundTighteningAggregation11Tests/m1sBoundsKeepEveryPointOfAggregation11` | default presolve, 0 lost | presolve without `.dominatedColumns`: 30 feasible, 0 lost, 0 moved |
| B&B `BoundTighteningAggregation11Tests/thePointTheTreeRefusesIsRefusedByTheRowsAsGiven` | default presolve, "the rows are the model's" | M1's bounds read from the run without the three members (old assertions intact); default run added: entries the model's, every side the model's or freed |

- **What the three "every point" tests showed before the update.** With P4 in the default run, 87980 of 91243 exact points were cut off in the dyadic probe (87527 issues) and 25 of 30 assignments were lost on aggregation 11. With only `.dominatedColumns` taken out (P2 and P3 in) nothing is lost. That matches the Lean file: P2 and P3 keep every point, P4 keeps the optimum only.
- **The default presolve on aggregation 11, printed by the last test.** P2 fired 2, P3 0, P4 2; x2 is fixed at 2 and x4 at 1; the first two rows are freed and the fifth loses its upper side; the point the tree refuses is inside those bounds.

**Kind 3:** one answer that differs. Not touched: no test, no rule.

- **Test:** `ZTronLPBranchAndBoundTests/RowAgainstABoundEngineTests/whereTheColumnStandsInAnotherRowTheEnginesGiveOneAnswer(_:)`, argument `merge(5e-8)`. It fails in the baseline and still fails; its issue count went from 7 to 6 because the search no longer disagrees with the dual simplex.
- **Model** (the mixed one the search gets), minimise:
  - c = [1, 1, 0, 1, 1, 1]
  - x0 in [0, 1], x1 in [0, 1], x2 in [0, 1e4], x3 ≥ 0, x4 integer in [0, 3], x5 ≥ 0
  - x0 + x1 ≥ 1
  - 3·x0 + 3·x1 ≤ 20
  - x1 + 1e-4·x2 = 1
  - x1 − x3 ≥ 1 + 5e-8
  - x4 + x5 ≥ 1.5
  - It has no exact feasible point: it misses by 5e-8, below the 1e-7 tolerance.
- **Before** (same as the rules without the three members now): the root presolve ends `infeasible("column x3 has lower bound 0.0 above upper bound -0.0004999999991817106")` and the search answers `.infeasible`.
- **Now** (default): the presolve returns `.reduced` with:
  - xl [0, 1.00000005, 0, 0, 0, 0], xu [0, 1.00000005, 0, −0, 3, inf]
  - the first four rows freed on both sides
  - M1 fired 2, P2 5, P3 0, P4 2
  - The search answers `.optimal`, objective 2.5000000499999997, x = [0, 1.00000005, 0, 0, 1, 0.5]. The violation on the model as given is 4.9999999918171056e-08 on bounds and the same on rows, below the tolerance.
- **Which rule**, each member taken out in turn:
  - without P2: infeasible, as before
  - without P4: infeasible, as before
  - without P3: optimal, as the default
  - So P2 and P4 together make the difference. Without M1 (with or without the three) the search answers infeasible.
- **Probe output:** `S/logs/PRE-22.5-kind3-probe.log`. The probe was a temporary test file, removed after its run and in no kit.
- **My reading of the mechanism**, from the printed presolve states, not stepped through:
  1. M1 takes x1 to the row's value 1.00000005, a crossing within the tolerance.
  2. P2 then frees the first two rows and the lower side of the equation.
  3. P4 fixes x0 and the costless x2 at 0, which the equation's freed side no longer holds.
  4. The equation's upper side is then missed by 5e-8 and freed within P2's tolerance.
  - Not traced: why M1's second pass does not report the crossing of x2 once x2 is fixed.
- **Context from the test's own doc:** on the LP the three solves through the whole presolve answer "optimal" and the three without answer "infeasible"; HiGHS answers "infeasible" with its presolve and "optimal" without. That doc's sentence "the branch and bound answer infeasible" is now wrong for this model; I left it.
- **No finding test written:** which answer is wanted is not decided.

### Baseline names of the two targets that now pass

- **Core:** `theDocOfRecordSaysWhatAFiringOfP4Is()` (`PresolveReviewFindingTests`, finding W3, low, of the review of PRE-09). It passes because `record`'s doc now names `.dominatedColumns`, a sentence I wrote while bringing that doc up to date for the two modes. It is a side effect, not a repair I set out to do. If the finding is to stay open as a failing test, that sentence in the doc of `record(_:rule:boundsTightened:)` in `PresolveWorkspace.swift` is what to take out.
- **Branch and bound:** none.

### Other differences seen in printed lines (no test asserts them)

- **Aggregation 11, default search with mir:** the same `numericalFailure` as the baseline in both methods (item 48 unchanged).
- **Aggregation 11, "without M1", primal:** objective −4.424098637538576 now against −4.4240986375385765 in the baseline (last place); dual unchanged.
- **PRE-21 review mixed probe:** same answers on seeds 119 and 191, "optimal with M1 276, differ 2" unchanged; "M1 fired on 262" against 263.

---

## Lint

The same six lines as before 22.1; nothing new (`S/logs/lint-after-22.5-part2.txt`):
- rule C3 at `CutSearchReviewFindingTests.swift:90`
- rule C3 at `EngineStubTests.swift:150` and `:178`
- rule C3 at `UnscaledResolveTests.swift:1632`
- the rule C6 line
- rule D14 for `1e-3` in `Sources/ZTronLPBenchmarks/main.swift`

## Where the row or the brief did not hold on the code

1. **"One small model per rule through a default run" does not hold for P3 on 22.2's `forcingModel`.** There the fixing is M1's and P3 fires 0 times. The default-run test of P3 needs a model M1 leaves alone, so I built `narrowForcingModel` with ranges of 2⁻¹¹, below M1's improvement threshold. In a default run P3 as bounds acts only on such rows.
2. **The baseline list** has 272 names (the brief's text says 278) and lacks nine, as above.
3. **The step's kit** was snapped before Part 2's five test edits, hence the second kit.

## My own decisions

- **Wiring form:** the bounds forms keep their own member check, so the `.full` functions test `removing` first.
- **Helpers in `PresolveMILPTests`:** `m2`, `m1WithoutM2`, `neitherM1NorM2`. `judgeBoundRules` was moved out of 22.4's `compareBoundRules` unchanged, so "by hand" and "in a run" are judged by the same lines. `tighteningOn` was added to the tally and is not in `summary`.
- **M1's tests keep their subject** by naming rule sets; each small one also got a default-run assertion.
- **"Every point" tests:** only `.dominatedColumns` is taken out, so they now also test P2 and P3.
- **Also on my own:** the sentence on `.dominatedColumns` in `record`'s doc, the temporary probe, the second kit, and writing no test for the kind 3.

## Differences from HiGHS

- **Order.** HiGHS's `rowPresolve` tests a row for redundancy first and removes it (`HPresolve.cpp` lines 2651 to 2657) before anything else is drawn from the row. Here a `.boundsOnly` pass sweeps M1 over every row before P2, which is the row's order. That is why P3 fires on no default run. Where HiGHS tightens bounds inside `rowPresolve` I did not re-read for this step.
- **Otherwise as reported for 22.1 to 22.3:** HiGHS removes with a postsolve stack; its tolerances and its dual-bound test for dominated columns differ.
- **HiGHS was not run on the kind 3 model.**

## Defects noticed

None new beyond the kind 3 above. `theFullFormOfP3FixesOverCrossedBounds` is red as before.

## Not done or not checked

- **Whole suite:** not run, by order. The Integration, Liveness and Benchmarks targets and the runner were not run; they use the default search and may show the new default.
- **Release build:** not run; the 40-instance counts are debug.
- **Lean:** nothing run. No git command, nothing written outside `S/pkg/Sources`, `S/pkg/Tests`, `S/logs` and the kits through `snap.sh`. `S/base` and the repository are untouched.
- **`SPECIFICATION-v0.2.md` and the doc of `Presolve.unboundedColumn`:** not changed (the latter already reads true for both modes).
- **The review's question** whether a default search can return an incumbent that misses a freed row beyond the tolerance: not answered. In the one changed answer the reported violation is 5e-8.