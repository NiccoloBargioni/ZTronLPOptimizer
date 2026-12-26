# Review of the whole group MPR-02 (`BranchAndBound(presolve: .reduce)`)

2026-12-22. Debug builds only. Tests: `tree/Tests/ZTronLPSimplexTests/ReviewMPR02LPFindingTests.swift`
(1 test, red, 10 issues) and `tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02GroupTests.swift`
(suite `ReviewMPR02GroupFindingTests`: 5 tests, red, 6 issues, for 4 findings; suite
`ReviewMPR02GroupConfirmationTests`: 9 tests, green). Run in `review.log`: 4.0 s of tests in the
first run, 7.7 s for the whole file in the run appended after the addition (finding 3).
Sources edited for one print and three mutants (`TreeSearch.swift`, `BranchAndBound.swift`) and
put back byte for byte: `cmp` against `scratch/TreeSearch.swift.orig` and
`scratch/BranchAndBound.swift.orig` is clean. The scratch probe file is out of the tree
(`scratch/ReviewMPR02GroupProbeTests.swift.txt`). Nothing is repaired.

## Findings

### 1. CRITICAL: a wrong LP optimum in the default path (not made by this group, found through it)

- Where: rule P6, `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift` 516–528
  (the cost update `c_k ← fl(c_k − q·a_ik)`), reached by the default `Simplex.solve` and
  `InteriorPoint.solve` (`Presolve.run(mode: .full)`); the answer is then checked on the presolved
  problem only (`Simplex.swift` 382, 535).
- What: `min big·z + 0.30·x1 + c2·x2`, `z + x1 + x2 = 1`, `x1 + x2 ≤ 1`, z free, x in [0, 1]. The
  optimum is `c2` at (0, 0, 1). Where `0.30 − c2` is below the unit in the last place of `big`,
  both costs become one double, the presolve ends `.solved` on x1, and the default solve answers
  `.optimal` 0.30 at (0, 1, 0), no warning. Default `Simplex(.dual)`, `Simplex(.primal)` and
  `InteriorPoint()` alike; `presolve: false` answers `c2`:
  big 1e14 / c2 0.29 (off 1e-2), 1e13 / 0.2995 (5e-4), 1e12 / 0.29995 (5e-5), 1e11 / 0.29999
  (1e-5), 1e10 / 0.299999 (1e-6). With the costs apart by more than that unit (0.30 and 0.29 at
  1e12, 1e10, 1e8) the default is right. At 3e15 the primal simplex without presolve answers
  0.30 too, at 1e16 both do: there the model is beyond doubles.
- Why nothing catches it: on the model the reduced costs come out 0 in doubles
  (y = [1e14, −99999999999999.7]); the relative dual rule allows about 2e7 there.
- HiGHS 1.16.1: the linear programs at 1e14, 1e13, 1e12, 1e10 are answered `c2`, presolve on and
  off. Its mixed-integer presolve makes the mistake of step 4's finding to the digit (1e14:
  "Optimal", primal bound 0.296875, x1 = 1, objective 0.3; 1e10: 0.299999237061; presolve off
  right). So for the reference solver the `.reduce` case is its own behaviour, the LP case is not.
- How I know: ran (`scratch/probe-lp-1.log`, `probe-lp-2.log`, `highs-lp-twins.log`, `highs-band.log`).
- The default mixed-integer search is not exposed: mode `.boundsOnly` has no P6, node LPs run
  without presolve. `.reduce` is (step 4, high, already reported).
- Smallest repair: P6 refuses a column whose update would lose the cost it is added to (the
  measured error: `ulp(q·a_ik)` against `|c_k|` and the distance to the row's other updated
  costs), or the LP engines compare the expanded answer with the model once more.
- Test: `ReviewMPR02LPFindingTests.theDefaultSolveAnswersTheOptimumOfAFreeSingletonWithALargeCost`.

### 2. HIGH: an answer lost after a drop where the reduced problem has admissible points (wider than item 57 (b) and than step 3's remark)

- Where: `TreeSearch.swift` 289–298 (an integral leaf whose point `offer` dropped is closed as
  a leaf) and `BranchAndBound.swift` 734 (no point after a drop: `.numericalFailure`).
- What: `droppedAtTheRoot` (item 57 (b)'s rows, two integer columns, `x2 + x3 ≤ 3`). Nine of
  the ten integer points of the reduced problem are admitted on the model (best −3.5). The root
  LP is integral at the tenth, (0, 3); it is dropped; the search ends
  `.numericalFailure("… ended without a point after it dropped 1 candidate …")`, bound −4.0, one
  node. Primal, dual, interior-point nodes, cuts, 4 workers, node limits 1 to 4: the same.
  `.boundsOnly`: `.optimal` −3.9500000001283952. In item 57 (b) no reduced point is admissible, so
  there the reduced search has nothing to find; here it has and does not look.
- How I know: ran (`scratch/probe-3.log`).
- Repair: the fallback of open choice 1 (below). A search that branches on around a dropped
  point would repair this model and not item 57 (b).
- Test: `aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched`.

### 3. MEDIUM: the root presolve of a search is never asked whether to stop (rule L1; DEFAULT path, older than this group)

Added on the coordinator's word after the first hand-back: it stood under "seen, no test".

- Where: `BranchAndBound.rootPresolve`, `BranchAndBound.swift` 800–814, called at 388 and 402:
  `Presolve.run` without `stop:`, in both modes. The search first looks at its deadline in the
  root LP (line 445), after the presolve, the tree and the worker are built. The default
  `.boundsOnly` is the mode that matters; it was so before the group, which left it and added
  the reducing run and the bounds-only run it falls back to, called the same way. The linear
  engines ask (`Simplex.swift` 224–231, "Presolve is a stage of the solve: it asks between its
  passes whether to stop (rule L1)").
- What, without a clock: with a time limit of 0, on x0, x1 integers in [0, 10], `2·x0 + x1 ≤ 7`,
  `x0 + x1 ≥ 1`, the node engine's `makeWorker` is handed the upper bounds (3, 7) in place of
  (10, 10), in both modes: the passes ran to their end after the deadline. The answer is
  `.noSolution(stoppedBy: .timeLimit)` and with `.boundsOnly` shows nothing of it (also on a
  model that only the presolve proves infeasible: checked, `scratch/run-addition-1.log`); with
  `.reduce` it carries "the root analysis describes the presolved relaxation".
- What, with a clock (debug, time limit 0, seconds until the answer): 0.3 M nonzeros
  (`randomMILP` 400 × 1500): `Simplex(.dual)` 0.10, `.boundsOnly` 1.02 to 1.07, `.reduce` 1.31 to
  1.34 (alone; 0.33, 3.23, 2.98 beside the file's other tests). 3.0 M nonzeros (1500 × 4000):
  `.boundsOnly` 12.2 (the presolve alone 8.5), `.reduce` 14.9 (10.9). Rule L1's bound is 0.8 s in
  debug and 0.2 s optimized (`LatencyBounds`). A cancellation is not seen either (read, not run).
- Grade: a stated rule of the specification not met, no wrong answer: medium.
- How I know: ran (`scratch/probe-4.log`, `scratch/run-addition-2.log`, the appended part of `review.log`).
- Repair: `stop: { gate.pendingStop != nil }` into `rootPresolve`, and `.noSolution` with the
  gate's reason where the run comes back `nil`, as `Simplex.stoppedInSetUp` does.
- Test: `theRootPresolveOfASearchAsksWhetherToStop` (red, 2 issues, one per mode; it reads what
  the worker is handed, so it does not depend on the machine's speed; the clock's numbers are
  printed and not asserted).

### 4. LOW by the brief's scale (status honest): the expansion of a merged duplicate column refuses a healthy candidate

- Where: `Sources/ZTronLPCore/Model/Presolve.swift` 628–656 (`splitMergedColumn`: both parts
  inside their bounds exactly, the excess of a merged value outside its range dropped), met by
  `TreeSearch.offer` 447–452 (admission on the model at the same tolerance).
- What: `mixed(17)` with Gomory cuts. The node's point has the merged column 1.19e-8 below 0
  and a reduced row 9.2e-8 over (both allowed: 1e-7). Expanded, the model's row is 2.63e-7 over
  (entry ≈ 14.3 times the excess). The candidate is the optimum, 342.9610; it is dropped;
  `.reduce` ends `.feasible(stoppedBy: .searchExhausted)` 341.7468 (0.35 % worse), bound
  342.96102318, gap 0.0036, one drop warning. Without cuts both modes: 342.9610226781664. With
  the cuts `.boundsOnly` loses the model too (`.numericalFailure`, the cut lane's known matter).
  On 160 models × 3 cut families this is the only drop; without cuts none in 480 searches.
  Not built: a model where this ends a search without any point (that would be high).
- HiGHS 1.16.1 (`HighsPostsolveStack::DuplicateColumn::undo`): the duplicate goes on the bound it
  passes and `col = mergeVal − colScale·duplicateCol`, not clamped; the sum is kept.
- How I know: ran, with a print in `offer` since removed (`scratch/probe-7-instrumented.log`,
  `probe-8-instrumented.log`).
- Repair: let the kept column carry the rest where z is outside the merged range; or widen the
  admission on the model by the excess the expansion removed times the row's entry.
- Tests: `theExpansionOfAPointTheReducedProblemAdmitsIsAdmittedByTheModel` (the mechanism),
  `withGomoryCutsTheReducedSearchKeepsTheOptimumOfAHealthyModel` (the search).

### 5. LOW: a `.reduce` search says nowhere what the presolve removed

- Where: `BranchAndBound.swift` 355 (`.started` with the model's sizes; no `.presolved` event,
  which `Simplex.swift` 235 and `InteriorPoint.swift` 138 send; no count in `BranchAndBoundAnalysis`).
- What: on `mixed(4)` (2 rows and 4 columns removed) the listener sees 0 `.presolved` events.
  Step 8's corpus test runs `rootPresolve` a second time itself to print the counts.
- Test: `aSearchOnTheReducedProblemSaysWhatThePresolveRemoved`.

### The step reviews' findings: where one is wider

- Step 4, finding 1 (high): right, and wider in two ways: finding 1 above; and the objective
  step of the reduced problem is computed from the cancelled costs (`objectiveStep(of:)` gives
  999999999999.7 at 1e12 where the two costs are one unit in the last place apart and the model
  has no step), so the tree's cutoff is a lattice the model does not have. Measured the step
  (`scratch/probe-4.log`); did not build a wrong answer from it.
- Step 3's remark on a dropped leaf: finding 2 above, now run.
- Step 5's surviving mutant M4: killed now (`anInteriorRootsViolationIsMeasuredOnTheModel`).
- No step finding is wrong or graded wrongly as far as I checked.

## Judge first

1. **Yes**: finding 1. The LP path is not sound in the band described.
2. **The open choices.**
   1. Drop, count, `.numericalFailure`: sound as a claim (no "optimal" and no bound past the
      model's optimum after a drop, 10 configurations and the limits, tests below); it loses
      answers (finding 2, item 57 (b)), and drops happen on a healthy model once cuts are on
      (finding 4). `.noSolution(.searchExhausted)` instead would only rename the loss. The
      fallback "run again with `.boundsOnly`" costs a second presolve and a whole second search
      inside what is left of the deadline, after the first ran to exhaustion (worst case twice the
      time; one node on `droppedAtTheRoot`). A second run would inherit, unless rebuilt: the
      listener's stream (`.started` already sent; the reduced problem's `.boundImproved` events,
      which the second run's first bound can fall behind; `.newIncumbent` events where a point
      was kept); `warnings` (the "presolved relaxation" warning becomes false); the deadline and
      `started`; the node limit and the counts; the memory budget; which run's `rootAnalysis`,
      `finalBasis` and cut summary are reported. Nothing else: `BranchAndBound` is a struct of
      constants, and `SearchTree` (with `lastBound` and the stop flag), `TreeSearch`, the drop
      counter and the cut loop are built per call (read). A kept incumbent is a valid start for
      the second run.
   2. Checked record, fallback to the bounds-only presolve: sound; the unchecked reading would
      answer from a ray that does not hold (step 6's test). New, sound: where every integer
      column is removed and the rest is unbounded, `.reduce` says `.unbounded` and `.boundsOnly`
      `.infeasibleOrUnbounded` (pinned).
   3. `finalBasis` a start, rays nil: sound. The warning on a search that removed nothing (4 of
      10 corpus instances) is noise; treating a reduction that removed nothing as `.boundsOnly`
      would keep the duals there, at the cost of one branch.
   4. No points in the history: sound; points would cost n doubles per incumbent and an API change.
   5. Objective of the model at the point, bound lowered: sound (bit-equal and no bound past the
      objective on 285 searches). Events unchanged: step 4's findings 2 and 4.
   6. Engine tolerances, `Rules.milp` less the caller's: sound; the row's letter would presolve
      at tolerances the search does not use.
   7. No warm start: sound; clearing `context.warmStart` under `.reduce` would cost one line (not run).
   8. The words "bound tightening found the model infeasible" under `.reduce`: imprecise, not
      false enough to count; `.boundsOnly` gives no warning on the same empty-row model.
3. **Dropped and kept** (`droppedAndKept`): `.feasible(stoppedBy: .searchExhausted)`, objective
   −4.0 at (1.00000005, 1, 2, 2), bound −4.5, gap 0.125, 3 nodes, "dropped 3 candidate points".
   The model's optimum is −4.45 (`.boundsOnly`), at a point the reduced problem cannot say. No
   "optimal"; the bound does not pass the optimum. Node limit: `.noSolution(.nodeLimit)`, bound
   −4.5. Gap 0.13 asked: `.optimal` within that gap; 0.12: not.

## Checked and found sound (what I ran)

- After a drop, 10 configurations (primal, dual, interior point, no heuristics, default and MIR
  cuts, best bound, depth first, gap 0, 4 workers without `deterministic`), node, time and memory
  limits, the gap on both sides of 0.125, maximization with a constant:
  `afterADropNoClaimPassesTheModelsOptimum`, `limitsAfterADropKeepTheStatusAndTheBound`.
- 120 mixed models that lose rows and columns to P2, P5, P6, P8 and a fixed column (decimal data
  on half, a third minimized, a third with a constant), 285 searches: same status, objective to
  2e-6, point admitted on the model, objective the model's bit for bit, no bound past the
  objective, no drop: `reduceAndBoundsOnlyAgreeOnAMixedFamily`.
- Each cut family alone on 60 models: no "optimal" beyond 1e-5 of the optimum, points admitted:
  `eachCutFamilyOnTheReducedProblemClaimsNoOptimumItHasNot`. The cut loop loses models in both
  modes (160 seeds: Gomory 10 with `.boundsOnly`, 11 with `.reduce`; MIR 6 and 8; covers 0 and 0;
  all the cut lane's `.numericalFailure`). Cut rows live in the reduced problem's columns; the
  answer is admitted on the model without them (read and seen in the print: searched m 9, reduced m 5).
- Determinism: the whole answer and the events equal on 1, 4, 8 threads, on a search with drops
  and on trees of 168 and 140 nodes; pinned numbers equal in three separate test processes on the clean tree:
  `aDeterministicReducedSearchIsTheSameOnEveryThreadCount`, `…IsTheSameInAnotherProcess`.
- Shapes: n = 0 and m = 0, m = 0, n = 0 with a row that holds and one that does not, every row
  removed with columns left (also with cuts and interior-point nodes): `theEmptyShapesAnswerAsWithBoundsOnly`.
- `.unbounded` behind a removed integer column: `aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`.
- The default path is unchanged by the group's diff (read: every change is behind the reduction).

## Steps 7 and 8

- Step 8's test claims what the row claims (ten instances, both engines, `.optimal`, the
  published optimum to 1e-4 relative, the point's shape, integrality, violation, the objective at
  the point). It cannot notice: a search that ignores `.reduce` (it reads answers only, and the
  presolve removes nothing on enigma, stein27, mod008, stein45); dropped candidates (printed, not
  asserted; none in the 20 runs of the log); `bound` and `gap`. One run each, not deterministic.
- Step 7's test compares point, nodes, iterations, status, objective, bound, history and warnings
  over 20 runs in one process on trees of 1 to 15 nodes, none with a drop. It does not compare
  events, gap, root, `finalBasis`, thread counts, or another process (a hash-order dependence in
  the presolve repeats within a process). My two determinism tests compare those.

## Mutants (run, applied together; each killing test reads only what its mutant changes)

All three leave the group's 18 tests, the author's finding test and the six step files exactly as
on the clean tree (`scratch/baseline-group.summary` against `scratch/mutants.summary`):

| Mutant | Killed by |
|---|---|
| `TreeSearch.swift` 296: a leaf closed without `pruned: subtreeBound` (a dropped leaf's bound is lost: `.optimal` −4.0 with bound −4.0 where the optimum is −4.45) | `afterADropNoClaimPassesTheModelsOptimum` (20 issues), `limitsAfterADropKeepTheStatusAndTheBound` (5), `eachCutFamily…` (2) |
| `BranchAndBound.swift` 228: step 5's M4, the root violation not measured again | `anInteriorRootsViolationIsMeasuredOnTheModel` |
| `BranchAndBound.swift` 492: `problem.hasIntegerColumns` for `lp.hasIntegerColumns` | `aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided` |

Named, not run: `rootPresolve` answering the bounds-only run for `.reduce` (step 8's test stays
green; step 2's tests kill it); a drop count that depends on worker order; a presolve that walks
a dictionary.

## Not checked

- Finding 3 in an optimized build, and with a cancellation in place of the time limit.
- No release build; the corpus test was not run again (read from `logs/MPR-02.8-release.log`;
  the tree's `.corpora` links into the checkout I was told not to read).
- `Conditioned`, `Portfolio`, `Automatic` around a `.reduce` search: read, not run (`Automatic`
  cannot ask for `.reduce`; the conditioning analyzer gets the expanded basis, of the model's shape).
- A third-party node engine; a caller's warm start.
- Finding 1 with the interior point is in the probe log, not in the test (the simplex test
  target does not link it). No sweep for how often such costs occur in real models.
- The mutants were run against the group's and the reviews' files, not the whole test target.
- Cuts with `.reduce` only on my family; several workers without `deterministic` after a drop
  only once per run; the memory limit only at 1 byte.
