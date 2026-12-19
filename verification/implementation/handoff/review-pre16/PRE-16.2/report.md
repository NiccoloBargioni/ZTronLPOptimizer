# Review of step PRE-16.2 (the merge in `duplicateColumns()`), Opus 5.5 at high effort, 2026-12-14

Saved by the session from the reviewer's final message (a sub-agent cannot write here).
Cost as the task notification gives it: 116,784 tokens, 17 tool calls, 294,520 ms. What a
reviewer reports is not the owner's word.

**Count: 1 high, 1 medium, 0 critical, 0 low. No gap tests and no mutants (the reviewer
made none). The reviewer's line: the reduction can stand; no wrong merge was found in the
reduced problem; both findings are in `impliedFreePromisesHold()`.**

## What the session ran

- `swift test --filter ReviewPRE16Step2FindingTests` in the checkout at the state after
  step 16.2: 2 tests, both red, 3 issues, as the reviewer reports
  (`logs/session-findings-run.log`): `aPromiseOverTheKeptColumnIsNotCalledBroken` 2 issues
  (the promise check returns false; the reduced problem is not 2 × 1),
  `aPromiseOverTheRemovedColumnIsNotCalledKept` 1 issue (the promise check returns true).
  The suite is in `Tests/ZTronLPCoreTests/ReviewPRE16Step2FindingTests.swift`, unchanged.
- **Not yet shown at this point:** finding 1's value of x_f (−5e-5) is computed in the test
  from the row and the final bound of x_k, not taken from `expandPrimal` (the split is step
  3's). The session measures it through the postsolve once step 5 is applied
  (`PRE16FindingTests`, `PRE16NoteTests`).
- Nothing is repaired.

## The reviewer's report

### Finding 1 (high): a broken promise of rule P6 is called kept

- **Where:** `impliedFreePromisesHold()` in `PresolveRules+FreeColumnSingletons.swift`, the
  case `case .mergedColumn: continue`.
- **Cause:** when the row P6 removed holds the removed column k, the walk leaves k out of
  the row's sum entirely. It does not read k's final box. So a move of k's box outside the
  box P6 read is invisible, and the rerun on a fresh workspace without implied free columns
  never happens.
- **Measured in `pkg`:** 4 columns (j, k, f, h), all costs 1 except c_f = 0. Rules are
  `v01 ∪ [.dominatedColumns, .freeColumnSingletons, .duplicateColumns]`. Rows:
  x_j + x_k ≥ 1; 3x_j + 3x_k ≤ 20; 1e-4·x_f + x_k = 1; x_k − x_h ≥ 1 + 1e-8. Boxes:
  x_j ∈ [0,1], x_k ∈ [0,1], x_f ∈ [0,1e4], x_h ∈ [0,∞).
- **What happens:** pass 1: P4 fixes h at 0, and P6 takes f with row 2, reading
  x_k ∈ [0,1]. Pass 2: the singleton row tightens x_k's lower bound to 1 + 1e-8, which
  crosses its upper bound by noise; step 2 of `duplicateColumns()` (`normalizeBounds`)
  collapses the bounds to 1.000000005, half the gap outside P6's box. k then merges into
  j: the step is `mergedColumn(kept: 0, removed: 1, ratio: 1, removedLower: 1.000000005, …)`.
- **Result:** `impliedFreePromisesHold()` returns true. The value the postsolve gives x_f
  from its row is (1 − x_k)/1e-4 = −4.999999969612645e-05: outside its bound 0 by about 500
  times τ = 1e-7 (`impliedFreeTolerance` for a = 1e-4).
- **Severity:** a postsolved point outside its bounds, on constructed data at the edge of
  the tolerances (noise-crossed bounds): high. The value was measured from the row and the
  final box of k, not through `expandPrimal`.
- **Control, read not run:** without the merge, k stays in the sum with the box
  [1.000000005, 1.000000005]; the walk then gives the same −5e-5 and calls the promise
  broken.
- **Reaches a default caller:** no, `.duplicateColumns` is not a default rule.
- **Test:** `aPromiseOverTheRemovedColumnIsNotCalledKept`, red with 1 issue.

### Finding 2 (medium): a kept promise is called broken (the author's case)

A lost reduction, not a wrong answer, as the author believed.

- **Where:** same function. **Cause:** when P6's row holds the kept column j, the walk
  reads x_j with the merged range z.
- **Measured:** rules `[.freeColumnSingletons, .duplicateColumns]`. Rows: x_j + x_k ≥ 1;
  3x_j + 3x_k ≤ 20; x_j + x_f = 1. All three boxes [0,1], c = (1, 1, 0). P6 takes f
  (x_f = 1 − x_j ∈ [0,1]); j and k merge into z ∈ [0,2]; the walk computes x_f ∈ [−1,1]
  and returns false, although x_j comes back inside [0,1]; `Presolve.run` reruns without
  implied free columns. The reduced problem is 3 rows × 3 columns where 2 × 1 was expected:
  f is kept and the pair is no longer merged.
- **Reaches a default caller:** no.
- **Test:** `aPromiseOverTheKeptColumnIsNotCalledBroken`, red with 2 issues.

### Confirmations (read, not run, unless noted)

- **Workspace counts:** `mergeProportional` updates them consistently: `setBounds(j, merged)`
  moves j's activity to z's range; `deactivate(k)` takes k's activity to [0,0]; `rowCount`
  is decremented per stored entry of k in active rows, stored zeros included, which matches
  how the init counts; for an exact multiple, a_ij·[z] equals a_ij·[x_j] + a_ik·[x_k], so
  the activity bounds are unchanged. Run: in the finding 1 run the final `rowCount` and
  `columnCount` were consistent with the removals.
- **Cost test:** the merge needs `classify == .proportional` (1e-10 relative) and
  `mergeCostsTest`, so δ = |c_k − fl(λc_j)| ≤ min(1e-10·max, 1e-7·min(1,|λ|)), and the
  reduced costs are off by at most the dual tolerance. A problem that is unbounded only
  through a reduced cost of −1e-7 is merged; a simplex at dual tolerance 1e-7 would also
  accept that vertex as optimal, so it is not counted. Near-0, mixed-sign and overflowing
  costs are left by `classify`, which returns nil on an overflowing product.
- **Test 1, the residuals:** `mergeColumnsTest` uses |r_i|·max(|xl_k|,|xu_k|) ≤
  `removalTolerance(row:)`; both bounds of x_k must be finite.
- **Test 3, a merged column without bounds:** it calls the split's own code
  (`Presolve.splitMergedColumn` with z = 0).
- **`mergedBounds`:** writes infinities without arithmetic and returns nil on overflow.
- **Domination after a merge in the same call:** a later dominated pair (j, k2) reads j's
  merged bounds; fixing j at xl[j] substitutes a_ij·z and adds c_j·z to c0, correct for z.
- **Termination:** every merge removes a column and sets `changed`; a refused merge leaves
  `changed` alone unless `normalizeBounds` moved a bound, and that is idempotent.
- **Gates:** `.boundsOnly` is guarded by `removing`; integer columns are excluded by the
  detection.
- **Statistics:** one firing of `.duplicateColumns` per merge, and `usedRulesBeyondV01` is
  set. Run: columnsRemoved = 4 and the counts matched in the finding 1 run.

### Not checked by the reviewer

No mutation runs, so no test gaps are reported: signs, λ < 0, the strictness of each
comparison and each branch are unprobed. The workspace's activity bounds after a merge
were not compared row by row against a workspace built from the reduced problem. Three or
more multiples in every order of index; λ < 0 merges on concrete data. A column in a
dominated pair and in a proportional pair of the same call, beyond reading. The `.accepted`
and `.left` readings, beyond reading. `.all ∪ [.duplicateColumns]` on any problem, and P1's
activity test after a merge. The named tests of the row and whether they match its claim;
the departures from the row. Whether the step changes anything for a caller who does not
name the rule, beyond the reading that the gate is `rules.contains(.duplicateColumns)`.
