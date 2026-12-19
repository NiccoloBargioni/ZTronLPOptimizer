# Report of the author of PRE-16, part 2 (Fable 5.2 at xhigh effort, 2026-12-14): steps 1 to 5 snapped, step 6 stopped

Saved by the session from the agent's final message. The task notification for the resumed
run gives 102,462 tokens, 79 tool calls and 6,851,899 ms (114 minutes, which includes the
wait between the stop at step 2 and the session's answer, and one build of 1130 s). What an
agent reports is not the owner's word; the session checks it before it is used.

## A. Where it stands and what needs a decision

1. **Step 6 stopped, not green, no kit.** With `.duplicateColumns` in `Rules.all`, the
   filter run ended in a trap: `Swift/ContiguousArrayBuffer.swift:695: Fatal error: Index
   out of range`. 250 tests, 245 started, 13 reported (all passed), 232 gave no result.
   Issues recorded before the trap:
   - `forcingRowsAreInTheDefaultRules` (PresolveTests.swift:1485): pins `Rules.all ==` the
     exact set of five beyond v0.1; it now has six. 1 issue.
   - `emptyRowsAreCheckedAndRemoved` (lines 216, 217): its problem has two identical
     columns (1, 1) with costs (1, 1); P8 merges them, the outcome is `.solved` instead of
     `.reduced`, `reduced.m` is not 1. 2 issues.
   - The fatal error follows these lines in the log. Lines 218–219 of that test hand a
     one-row dual and a three-status basis to a presolve whose reduced problem now has no
     rows; that is probably the trap. Not confirmed (no serial run).
2. **Kits PRE-16.2 to PRE-16.5 carry a defect in `impliedFreePromisesHold()`**, found only
   in step 6. With `case .mergedColumn: continue`, the promise of rule P6 is called broken
   where it holds, when P6 took a column before a merge and its row holds a column of the
   pair. The new test `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` was red on the
   step-5 source, 2 issues (`workspace.impliedFreePromisesHold()` false;
   `pre.columnOrigin == [1] && pre.rowOrigin == [1, 2]` false). The author believes
   `Presolve.run` then ran again without implied free columns (a lost reduction, not a
   wrong answer); not shown.
   - The repair and the test exist only in `pkg` (unsnapped): the walk puts the removed
     column back as present and reads the kept column with the bounds the merge step
     carries. **Not seen green**: the only run with it is the one that trapped.
   - The test names its rules (`[.freeColumnSingletons, .duplicateColumns]`), so repair and
     test are separable from the `Rules.all` line.
3. **Not run:** the closing `swift test --filter "PRE15|ReviewPRE15"`. Its only run was at
   step 2. Steps 3 to 5 are unchecked against those suites.
4. `pkg` holds the step-6 state. Against kit PRE-16.5 it differs in the same five files
   (changed lines: Presolve.swift 25, PresolveRules+DuplicateColumns.swift 3,
   PresolveRules+FreeColumnSingletons.swift 37, PresolveWorkspace.swift 5,
   PresolveTests.swift 41).

## B. Per step

| Step | Built | Tests added | Seen red | Time | Suite | Kit files |
|---|---|---|---|---|---|---|
| 16.1 | `mergedBounds` (instance and static form) | `mergedBoundsMatchHandComputation` | yes, 10 issues on a stub | 86 s | 240 pass | 2 |
| 16.2 | the four merge tests, `mergeProportional`, `Step.mergedColumn`, split and ray functions, `dualFeasibility` field | `plantedProportionalDuplicatesAreMerged`, `eachMergeTestRefusesItsPair`, `threeProportionalColumnsBecomeOne` | no (first runs were compile errors) | 407 s measured, plus unmeasured reading of the decisions | 243, only `dominatedDuplicatesPostsolve` red, 344 issues | 5 |
| 16.3 | point and ray through the reverse walk | `theSplitOfAMergedColumnByHand`, `aMergedColumnSplitsInsideBothBounds`, `mergedColumnsExpandThroughTheWalk` | no, passed first run | 353 s | 246, only `dominatedDuplicatesPostsolve` red, 344 issues (168 + 176) | 5 |
| 16.4 | `reducePrimal` adds `ratio·x_k` to the kept column | `aPointOfTheOriginalMapsToTheMergedColumn` | yes, 1079 issues with the line disabled (`dominatedDuplicatesPostsolve` 344) | 99 s | 247 pass, existing test green unchanged | 5 |
| 16.5 | statuses in `expandedBasis` (four forms) and `reduceBasis`, helper `nonbasicStatus(at:lower:upper:)`, docs | `theStatusesOfAMergedColumnByHand`, `mergedColumnsPostsolveTheBasis` | yes, 31 and 56 issues on the step-4 source | 363 s (the first 128 s include writing a context summary) | 249 pass, no warning | 5 |
| 16.6 | `Rules.all` line, docs, `impliedFreePromisesHold` repair | `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` | yes, 2 issues on the step-5 source | stopped at about 1276 s | trapped | none |

Step 6 timing: the test was red at 109 s; the run after the edits spent 1130.33 s in the
build (earlier builds 4 to 45 s), not investigated; the 8-minute mark passed while it
compiled. It compiled without warning.

Existing test code changed, all on the session's word: `attainingColumn` (one case),
`plantedDominatedDuplicatesAreFixed` (two marked changes).

## C. Decisions the brief did not settle

- `mergedBounds` returns nil for ratio 0 or non-finite, a NaN bound, `xl = +∞` or
  `xu = −∞`, or an overflowing end; an infinite end is written without arithmetic.
- The split was built in step 2 (the third merge test needs it); the lower end is asked
  first; NaN gives `(NaN, NaN, .notANumber)`.
- `rowCount` is decremented directly, stored zeros included; `normalizeBounds` now runs on
  a proportional pair even when the merge refuses.
- Ray: dz goes to x_j if it has no bound on that side, else to x_k over λ if x_k is
  unbounded there, else x_j.
- `reducePrimal` copies the point only when a merge step exists.
- Step 5: the branches come from one walk of the point inside `expandedBasis`, consumed in
  the order the merge steps are undone; z basic at an end of its range: x_k nonbasic at the
  composing bound, x_j basic; z `.fixed` on a range that is not one value: the end the
  point is at; a status naming an end the range lacks is treated as `.free` (split of 0);
  `reduceBasis` leaves the kept status alone when `mergedBounds` is nil.

## D. Found false or doubtful

- "Change no existing test" could not hold at step 2.
- The brief's file list omits `PresolveRules+FreeColumnSingletons.swift`.
- The step-2 case in `impliedFreePromisesHold` was wrong (A.2).
- `mergedColumnsPostsolveTheBasis` deviates from the row: the planted instances have no
  known optimal basis, so statuses are built from the reduced point and the count "basics
  + rows that came back" is asserted. "m basic columns" and factorability are asserted only
  for `allLogical` and `basisOfColumns` in the four forms. It prints pairs of statuses, not
  split branches.
- "Every nonbasic column on its bound" is asserted for P8 alone; with v01+P8 it is counted
  (0 off).
- z `.free` or `.fixed` never occurred on the 100 instances; covered only by hand.
- The PRE-16.3 line printed different branch counts from step 4 on (believed: that test
  takes points through `reducePrimal`; not checked).

## E. Not tested

A merge followed by a domination on the same kept column; a column with stored zeros; a
pair `dominationResiduals` cannot judge; a non-default dual tolerance; a chain where a
removed column was the kept one of an earlier merge; statuses of a chain by hand; the
by-hand status tests pass duals `[0, 0]` (no reduced cost is checked there); the clamp of
the split (only the 1e308 case; 0 of 1795 in the sweep); the adding-up of several near
multiples; `Scripts/lint.sh`.

## F. Lines the tests printed

- `PRE-16.2: 323 planted proportional duplicates on the 100 instances, 323 merged with P8 alone; test 1 (the columns): exact 228, rounded 95; test 2 (the costs): roundedProduct 323; 369 proportional pairs of the detection, 7 left by test 3 (a merged column without bounds)`
- `PRE-16.3 by hand: 4221 splits; branches keptAtLower 898, keptAtUpper 897, lowerEnd 63, removedAtItsBound 2306, upperEnd 57; 0 quotients outside the box of x_k before the clamp; worst |x_j + ratio*x_k - z| = 3.552713678800501e-15`
- `PRE-16.3` (step 3): `400 points expanded on the 100 instances, 1480 splits; worst distance outside a box 0.0; worst |x_j + ratio*x_k - z| = 8.881784197001252e-16; branches keptAtUpper 3, lowerEnd 759, removedAtItsBound 556, upperEnd 162; 501 ends of a merged column judged`
- `PRE-16.3` (steps 4 to 6): same, with branches keptAtLower 20, keptAtUpper 51, lowerEnd 759, removedAtItsBound 438, upperEnd 212
- `PRE-16.4: 200 points reduced and expanded on the 100 instances (740 merges); 32 come back as they were; worst change of the objective 4.263256414560601e-14, of the violation 3.552713678800501e-15; worst of the reduced point against the known one 2.842170943040401e-14`
- `PRE-15.5` (at step 4): `674 columns fixed by P8 over the 100 instances (two rule sets); worst reduced cost against its sign 0.0; worst dual infeasibility 0.0; worst complementarity 1.4210854715202004e-14`
- `PRE-16.5: 740 merges on the 100 instances (two rule sets); the merged column in the statuses of the point: atLower 311, atUpper 50, basic 361; the two columns after the expansion: (atLower, atLower) 311, (atLower, basic) 12, (atUpper, atLower) 2, (atUpper, atUpper) 50, (atUpper, basic) 50, (basic, atLower) 311, (basic, free) 4; with v01+P8, 0 merged columns off the bound their status names; 1600 bases expanded in four forms, 1600 reduce to what they came from; worst dual infeasibility 0.0, worst complementarity 1.4210854715202004e-14`
