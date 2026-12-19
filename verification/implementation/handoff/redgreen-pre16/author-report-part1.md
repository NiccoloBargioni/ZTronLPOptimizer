# Report of the author of PRE-16, part 1 (Fable 5.2 at xhigh effort, 2026-12-14): stopped at step 2

Saved by the session from the agent's final message (274,084 tokens, 57 tool calls, 15.2
minutes up to this stop). The author stopped as the brief says, because step 2 could not be
green without changing existing tests. The session's answer is in
`author-continue-message.md`; part 2 of the report follows the rest of the run.

## Why step 2 could not be green

1. **Compile.** The test helper `attainingColumn(ofStep:in:lp:duals:)` has an exhaustive
   `switch` over `Presolve.Step`: the new case `.mergedColumn` needs a line there, as
   PRE-14.2 added `.duplicateRow`.
2. **`plantedDominatedDuplicatesAreFixed` (PRE-15.4) contradicts the merge.** With P8 alone
   it asserts that every `.duplicateProportional` column is kept and that firings, removed
   columns and steps all equal the number of dominations. With the merge: 423 issues
   (323 + 100).
3. **`dominatedDuplicatesPostsolve` (PRE-15.5) is red at step 2**: 344 issues (176 on
   `optimalityViolation ≤ 1e-7`, 168 on `complementarity ≤ 1e-7`). Cause, by reading: the
   test reduces and expands the planted point, and `reducePrimal` (step 4) does not yet add
   `λ·x_k`. Expected red through step 3 and green after step 4; not verified at this stop.

There is no way to run "domination only" under `.duplicateColumns`.

Measured with the one line added temporarily and then taken back:
`swift test --filter ZTronLPCoreTests.PresolveTests`: 243 tests, 767 issues, all in the two
tests above; no compiler warning. The four new tests pass. `swift test --filter
"PRE15|ReviewPRE15"`: the green suites green, the red ones red with four names, five issues.

## Step PRE-16.1 — green, snapped, 86 s

`mergedBounds(_:_:ratio:)` on the working bounds, and the static
`PresolveWorkspace.mergedBounds(keptLower:keptUpper:removedLower:removedUpper:ratio:)` it
calls. Test `mergedBoundsMatchHandComputation`: eight pairs by hand (λ = 2 and −2 with
finite bounds; one infinite bound, three ways; both free for λ = 3 and −3; `0.1 + 3·0.2`
and `0.7 + 3·0.3` as written, not rounded outward); three overflows giving `nil`, and the
same bounds with an infinite part giving a range; the working bounds read after
`setBounds`; `nil` for a ratio of 0, NaN or ∞, a NaN bound, a column with no finite value.
Seen red with a stub returning `nil` (10 issues). Kit: the rule file and the test file.

## Step PRE-16.2 — built, not green at the stop, 375 s

Built: the workspace's field `dualFeasibility`; `Step.mergedColumn(…)` counted as one
column removed; `Presolve.splitMergedColumn(z:keptLower:keptUpper:removedLower:removedUpper:ratio:)`
with `enum MergedSplit` (`.lowerEnd`, `.upperEnd`, `.removedAtItsBound`, `.keptAtLower`,
`.keptAtUpper`, `.notANumber`) and `Presolve.boundNearestZero(lower:upper:)` (test 3 needs
the split; not yet wired into `expandPrimal`); the doc of `NearDuplicateColumns`;
placeholder cases in `undoRowDefinedColumns`, `expandDual`, `expandedBasis`, `reduceBasis`;
`mergeColumnsTest`, `mergeCostsTest`, `freeMergeSplitsOntoBounds`,
`mergeProportional(kept:removed:ratio:)`; `duplicateColumns()` sends a `.proportional` pair
to the merge after `normalizeBounds` on both columns; one case in
`impliedFreePromisesHold()` (`PresolveRules+FreeColumnSingletons.swift`).

Tests: `plantedProportionalDuplicatesAreMerged`, `eachMergeTestRefusesItsPair` (nine pairs
under the three readings), `threeProportionalColumnsBecomeOne`.

| Pair | `.accepted` | `.acceptedInsideRange` | `.left` |
|---|---|---|---|
| near columns, x_k in [0, 1e6] | merged | left | left |
| near columns, x_k in [0, 100] | merged | merged | left |
| near columns, x_k in [0, +∞) | merged | left | left |
| costs 1e4 and 1e4·(1 − 9e-11) | merged | left | left |
| costs 1 and 1 − 9e-11 | merged | merged | left |
| costs 3 and 6, λ = 2 | merged | merged | merged |
| x_j ≥ 1, x_k ≤ 5, λ = 1 | left | left | left |
| x_j ≥ 0, x_k ≥ 0, λ = −1 | merged | merged | merged |
| bounds 1e308, λ = 2 (overflow) | left | left | left |

Printed: `PRE-16.2: 323 planted proportional duplicates on the 100 instances, 323 merged
with P8 alone; test 1 (the columns): exact 228, rounded 95; test 2 (the costs):
roundedProduct 323; 369 proportional pairs of the detection, 7 left by test 3 (a merged
column without bounds)`.

## Decisions the brief did not settle

- `mergedBounds` also answers `nil` for a ratio of 0 or not finite, a NaN bound, a lower
  bound of +∞ or an upper bound of −∞.
- The split: the lower end is asked first (a point range is `.lowerEnd`); where
  `mergedBounds` is `nil` it goes straight to the two bound branches; a NaN z gives
  (NaN, NaN, `.notANumber`).
- The four tests are asked in the order 2, 4, 3, 1 (cheapest first; all must hold).
- `rowCount` is decremented for every stored entry of k in an active row, stored zeros
  included; `rowShift` and the rounding numbers are untouched.
- `impliedFreePromisesHold()`: `case .mergedColumn: continue` (the removed column stays out
  of the sums, because the kept column's working bounds are already the merged range).
  Untested at this stop.
- `normalizeBounds` now runs on a proportional pair even when the merge then refuses it.

## False or doubtful

- "Change no existing test" cannot hold for step 2 (the three points above).
- The brief's file list omits `PresolveRules+FreeColumnSingletons.swift`.
- Stale docs left for step 6: the header of `Presolve.swift` ("no rule behind them yet"),
  `Rules.duplicateColumns` ("Parallel columns (reserved)"), the `runPasses` comment.
- The adding-up of several near multiples was not shown with numbers.

## Not tested at this stop

`splitMergedColumn` directly; the four placeholder postsolve cases and
`impliedFreePromisesHold` with a merge; a merge followed by a domination on the same kept
column; a column with stored zeros; a pair `dominationResiduals` cannot judge; the
`normalizeBounds` reason path for a proportional pair; a dual tolerance other than the
default; reduced bounds under v0.1 with P8; `Scripts/lint.sh`.

Timing: preparation about 5.4 minutes (with one baseline run, 239 tests green); step 1
86 s; step 2 375 s at the stop.
