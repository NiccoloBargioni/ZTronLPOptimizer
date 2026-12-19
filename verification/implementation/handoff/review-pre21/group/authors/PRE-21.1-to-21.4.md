# The author's report: PRE-21.1 to PRE-21.4 (Fable 5.2 at high effort)

Saved by the session from the author's final message (a sub-agent cannot write a report
file). 187,880 tokens, 36 tool calls, 13 minutes of wall clock (23:33 to 23:46). Shortened
only where the author repeats the brief; its doubts and decisions are in full.

All four steps built, each test-first (red seen, then green), each inside the 8-minute
limit, each with its kit. The Core target shows no new failing name; the lint no new line.

Two things off the brief, both the author's: a stray kit written by a relative `snap.sh`
into the older scratch folder (the session removed it; the right kit PRE-21.2 was made 23
seconds later), and the Core target run twice (its first parsing of names was faulty; both
runs gave the same result line).

| Step | Start | End (kit) | Files changed |
|---|---|---|---|
| PRE-21.1 | 23:36:08 | 23:38:40 | `PresolveRules+MILP.swift` (new), `PresolveMILPTests.swift` (new) |
| PRE-21.2 | 23:39:10 | 23:40:21 | `Constants.swift`, `PresolveRules+MILP.swift`, `PresolveMILPTests.swift` |
| PRE-21.3 | 23:41:23 | 23:42:07 | the same three |
| PRE-21.4 | 23:43:37 | 23:45:01 | `PresolveRules+MILP.swift`, `PresolveWorkspace.swift`, `Presolve.swift`, `PresolveMILPTests.swift` |

## PRE-21.1
- Red (stubs returning 0): 5 tests failed with 23 issues; for example `ws.xu == [3, inf]` was false.
- Green, 5 tests. `aRowTightensAColumnBound`: `x + y ≤ 4`, y ≥ 1, x in [0, 10] gives x ≤ 3; with y free nothing changes for x. `tighteningIsGatedByItsRule`: without the member nothing changes; the member alone is enough. `aNegativeCoefficientGivesTheOtherBound`: x ≥ −1.5 and x ≤ 5.5. `aLowerBoundFromAGreaterOrEqualRow`: x ≥ 3; an equation gives [2, 3] in one call, returning 2. `aColumnOutsideTheRowIsLeftAlone`: no entry returns 0; the row activity follows the bounds M1 writes.

## PRE-21.2
- Red (against 21.1's code): 2 new tests failed with 16 issues (the quotients 3.5 and 3 − 1e-12 were left unrounded).
- Green, 7 tests. `integerBoundsRoundInward`: `2x ≤ 7` gives 3; 3 − 1e-12 stays 3; `2x ≥ 5` gives 3; 2 + 1e-12 stays 2. The snap is pinned from both sides: 3 − 5e-10 gives 3, 3 − 2e-9 gives 2, and the mirror on the lower side. Also: negative coefficients, a continuous column keeps 3.5, the rounding is not gated by `.integerRounding`. `anIntegerColumnInARowOfTwoRoundsInward`: floor(3.75) = 3 and ceil(1.5) = 2.
- The snap was not widened. The doc comment says the rounding is valid where the computed value is within the snap of the exact one and can cut off an integer point for values of about 1e7 and above.

## PRE-21.3
- Red (against 21.2's code): 3 new tests failed with 14 issues. Without the threshold the hand-driven loop on the creeping system took 30 passes, ending with x's upper bound 1.1e-16 above 2/3 and y's 2.2e-16 above 4/3.
- Green, 10 tests. `tighteningStopsOnSmallImprovements`: 8 passes (seven replace two bounds each, the eighth nothing), below `maxPasses` = 20. It ends with x in [0, 0.667724609375] (0.00106 above 2/3) and y in [0, 1.3338623046875] (0.00053 above 4/3); exact, as worked by hand. `aBoundIsReplacedOnlyWhenItImprovesEnough`: on [0, 10] an improvement of 0.005 is not taken and 0.02 is; `max(1, range)` holds on [0, 0.5]; for an integer column the rounded value is judged; on [0, 5000] an improvement of 4 units is not taken and 6 is. `aFiniteEndOfAHalfBoundedColumnIsNotImproved`: x ≥ 0 under an implied [5, 8] gets upper 8 and keeps lower 0; a second call, now with range 8, takes 5. The mirror and the free column (both ends at once) are covered too.

## PRE-21.4
- Red (against 21.3's code, no rule in the passes): 4 new tests failed with 13 issues; the crossing model came back `.reduced`. Two new tests were green already because they assert that nothing changes: `inModeFullTheRuleDoesNothing` and `theBoundsOnlyModelWithM1Named`.
- Green, 16 tests.
  - `tighteningThatCrossesBoundsIsInfeasible`: `x + y ≤ 2`, `x − y ≥ 3` is `.reduced` without the member and `.infeasible("column x1 has lower bound 3.0 above upper bound 2.0")` with it. An integer case that only the rounding decides (`2x + y ≥ 5`, `2x + y ≤ 5.5`, y in [0, 0.5]) behaves the same.
  - `tighteningThatCrossesWithinTheToleranceIsOneValue`: a crossing of 5e-8 is `.reduced`, with x fixed at 2.000000025 and y at −1.25e-8.
  - `aRunCountsWhatM1Tightened`: `fired(.boundTightening)` = 2 and `boundsTightened` = 2; an equation gives one firing and two bounds; the mapping is the identity.
  - `inModeFullTheRuleDoesNothing`: on 5 models, outcome, reduced problem and statistics equal the run without the member.
  - `theCreepingSystemEndsInARun`: the same bounds as in 21.3, with 14 firings and 14 bounds. Identical under limits of 7, 8, 20 and 100 passes; a limit of 3 leaves [0.9375, 1.46875].
  - `theBoundsOnlyModelWithM1Named`: the model of `boundsOnlyKeepsEveryRowAndColumn` with the member named has the same bounds as without, xl [1.5, 1, 4] and xu [inf, 2, 4], and M1 fired 0 times. Its infeasible model stays infeasible.
- `PresolveTests/boundsOnlyKeepsEveryRowAndColumn` passes unchanged; the whole `PresolveTests` suite (257 tests) passed before the kit.

## Core target and lint
- Core: `Test run with 900 tests in 93 suites failed after 19.345 seconds with 106 issues (including 18 known issues).` 63 failing names, all in the list of 193; none new, none in `PresolveMILPTests`.
- Lint: the two known lines about `UnscaledResolveTests.swift` only.

## Where a row or a reading met the code
1. **`removing` is the right flag.** It is `mode == .full`, so `!removing` is `.boundsOnly` in every run through `Presolve.run`, which returns the identity for `.off` before a workspace exists. A workspace built directly with mode `.off` would also have `removing == false`; only a test could do that.
2. **M1 takes singleton rows before the singleton-row rule does.** "Every active row" includes rows with one column, and M1 runs earlier in the pass. With the member named, such a row's bound is written by M1 and counted under `.boundTightening`, and a crossing is judged by `normalizeBounds`, not by the singleton rule's own judgement. Built as read; the author did not look for cases where the two judges disagree.
3. **The literal half-bounded reading bites on the usual MILP column.** A column with x ≥ 0 and no upper bound never has its lower bound improved by M1 until some row gives it a finite upper bound. In the `boundsOnly` model, `2·x0 ≥ 3` is left to the singleton rule for that reason. Pinned green and stated in the doc comment.
4. **A crossing within the tolerance moves a column outside the model's own bound.** In the 5e-8 case y ends fixed at −1.25e-8 although the model says y ≥ 0. That is the documented midpoint behaviour of `normalizeBounds`; no new judge.
5. **Two doc comments are now stale, outside the places the brief allowed.** `record(_:rule:boundsTightened:)` lists what one firing is per rule and has no entry for `.boundTightening`. `Statistics.boundsTightened` says "by a singleton row, by integer rounding". Not touched (the session gave them to step 21.6).

## Decisions of the author
- Signatures: `tighten(row:column:) -> Int` and `tighten(row:column:coefficient:) -> Int`, both `@discardableResult mutating`; `boundTightening() -> String?`. The gate sits in the coefficient form, so both go through it.
- Constants: `CoreConstants.boundTighteningIntegerSnap = 1e-9` and `CoreConstants.boundTighteningImprovement = 1e-3`, each with a `Protects:` line; read through `PresolveWorkspace.boundTighteningIntegerSnap` and `PresolveWorkspace.boundTighteningImprovement`.
- Threshold: the comparison is strict (`>`), with one range read before either end is written.
- Crossing check: in `boundTightening()` it runs after every `tighten` call, not only when a bound was replaced. Inside `runPasses` the two are the same, because `fixedColumns()` normalizes every column at the start of the pass.
- What one firing is: one entry (row, column) at which at least one bound was replaced; `boundsTightened` adds 1 or 2.
- Tests beyond the rows' names: the gate, negative coefficients, an equation, the snap's two sides, threshold units, the within-tolerance crossing, counts, mode `.full`, pass limits.
- `runPasses` cites "rows MPR-01.3 and PRE-22.5" for the order, as the brief gives it; the author did not look those rows up.

## Not done or not checked
- `Rules.all` unchanged (21.6). The whole suite not run; `lean` not called.
- Not tested: an improvement exactly at the threshold, NaN bounds, bounds already crossed on entry to `tighten`, stored zero entries, removed rows or columns (none exist in `.boundsOnly`).
- The integer cut-off at about 1e7 and above is left as the brief says.
