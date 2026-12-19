# Review of step PRE-16.4 (`reducePrimal` through a merge), Opus 5.5 at high effort, 2026-12-14

Saved by the session from the reviewer's final message (a sub-agent cannot write here).
Cost as the task notification gives it: 93,115 tokens, 18 tool calls, 343,551 ms. What a
reviewer reports is not the owner's word.

**Count: 0 critical, 0 high, 0 medium, 0 low. One gap in the tests (the order in which
merges are applied on a chain), closed by a gap test; two mutants survive the suite without
it. The step can stand.**

## What the session ran and read

- `swift test --filter ReviewPRE164GapTests` in the checkout at the state after step 16.4:
  2 tests passed (`logs/session-gap-run.log`). The suite is in
  `Tests/ZTronLPCoreTests/ReviewPRE164GapTests.swift`, unchanged.
- Read, the reviewer's logs: `baseline.log` 249 tests in 2 suites pass;
  `reversed-order.log` and `reads-original-removed-value.log`: 249 tests, 2 issues each,
  both in `aChainOfMergesReducesInTheOrderRecorded`, and the 247 tests of `PresolveTests`
  pass under each mutant (the gap); `sign-lost.log`: 213 issues, among them 138 in
  `aPointOfTheOriginalMapsToTheMergedColumn`, 58 in `dominatedDuplicatesPostsolve`, 15 in
  `aMergedColumnSplitsInsideBothBounds`, 2 in the reviewer's `aNegativeRatioReducesWithItsSign`.
- **Not run by the session:** the three mutants (they are the reviewer's runs).

## The reviewer's report

### Gap

- **The order of merges on a chain is unchecked.** Two mutants of `reducePrimal` in
  `Presolve.swift` pass all 247 tests of `ZTronLPCoreTests.PresolveTests`, the step's own
  test among them: `mutants/reversed-order.diff` walks the steps backwards
  (`steps.reversed()`); `mutants/reads-original-removed-value.diff` reads `x[removed]`
  instead of `full[removed]`. The reason: with v01+P8 the 100 planted instances contain no
  chain, and the step's exact check on z skips chained merges on purpose.
- **The gap test** `aChainOfMergesReducesInTheOrderRecorded` builds a real chain with
  v01+P8: rows [2,1,2,1] ≥ 1, [4,2,4,−1] ≤ 40 and [0,1,2,0] ≤ 10; costs [2,1,2,1]; boxes
  [0,10], [0,4], [1,6], [0,5]. P8 merges (1,2) with ratio 2; the third row is then a
  singleton row and goes; P8 then merges (0,1) with ratio 0.5: the removed column 1 is the
  kept column of the earlier merge. Steps recorded [[1,2],[0,1]], `columnOrigin` [0,3]. The
  point (3,1,2,1) reduces to [5.5, 1]; the reduced objective and rows match the original's
  to 1e-12. On both mutants it reduces to [3.5, 1] and the reduced objective is off (2
  issues on each mutant).

### Confirmations

1. **Order of steps, run.** The chain case comes out right: 3 + 0.5·(1 + 2·2) = 5.5.
2. **λ's sign, run.** The mutant `mutants/sign-lost.diff` (`abs(ratio)`) is caught by the
   step's test (`aPointOfTheOriginalMapsToTheMergedColumn`, 138 issues) and by the extra
   by-hand test `aNegativeRatioReducesWithItsSign` (columns (1,2) and (−2,−4), point (3,1)
   reduces to [1]).
3. **The row's test is the row's claim, run.** Objective and `maxViolation` unchanged to
   1e-9 after reduce and expand, z exact for single merges. Baseline: 200 points, 740
   merges, 32 back as they were; worst objective change 4.26e-14, worst violation change
   3.55e-15, worst reduced point against the known one 2.84e-14: the author's printed line.
   It catches a skipped merge and a lost sign but not a reversed order (the gap).
4. **A point inside the boxes stays inside the merged bounds, read, not run.**
   `mergedBounds` computes `keptLower + ratio * removedAtLowerEnd`, the same float
   expression `reducePrimal` uses; rounding is monotone. Points outside their boxes are not
   clamped, as the documentation says; the step's test pins 350 against xu = 21.
5. **A kept column that another rule removes later, read.** Its z is computed and then
   dropped by `columnOrigin`: harmless, since no step other than a merge changes column
   values or coefficients.
6. **No change for a caller who does not name `.duplicateColumns`, read and run.** Without
   a `.mergedColumn` step the `hasMerge` guard returns the old `columnOrigin.map` exactly.
7. **Callers of `reducePrimal`, read.** The only caller in `Sources` is the `.primalPoint`
   warm start in `Simplex.solveReduced` (`Simplex.swift:357`), which needs only a point of
   the reduced problem. `Simplex` calls `Presolve.run` with the default rules, and
   `.duplicateColumns` is not among them: at this step a warm start through `Simplex`
   cannot reach the merge at all; that comes with step 16.6. The interior-point crossover
   passes its own point of the reduced problem and does not call `reducePrimal`.

### Not checked by the reviewer

A warm-start solve with a merged presolve. Whether reducing an expanded point gives back
the same z bit for bit (no caller relies on it). Non-finite points beyond reading (for
example x_j = −∞ with λ·x_k = +∞, which gives NaN). Statuses, the split, and the known
items of the brief (out of scope). The reviewer created a stray `/tmp/x` by mistake and
deleted it at once; nothing else was written outside the review folder.
