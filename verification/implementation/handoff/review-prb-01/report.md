# Review of group PRB-01 (probing on binary columns), the whole group

Reviewer: Opus 5.5 · high. Tree: `REVIEW/tree` (frozen after step 7), debug build.
Tests: `tree/Tests/ZTronLPCoreTests/ReviewPRB01Tests.swift`, suites `ReviewPRB01FindingTests`
(3 tests, all red) and `ReviewPRB01ConfirmationTests` (8 tests, all green); 11 tests, 2.9 s
in debug (7 s with the incremental build). Output: `REVIEW/review.log`.
Every source file edited for a mutant was put back: the five files of the group compared
with `cmp` against the copies in `scratch/orig/` and `scratch/`, and all 106 files under
`tree/Sources` against `scratch/all-sources.sha` (`shasum -c`: 0 differences), after the last
mutant and again before the final run.

## Findings

No wrong answer was found: no lost point, no broken edge, no lost optimum, no false
`.infeasible`, no crash, on 3000 + 3000 seeded models (below). The three findings are about
doc comments.

### 1. Medium: `probeAll()` says the base propagation's bounds are not written; they are

- Where: `Sources/ZTronLPCore/Model/PresolveRules+Probing.swift`, doc comment of `probeAll()`,
  lines 347 to 349 ("The bounds that the base propagation found before the first probe are
  not written: they are not probing's conclusions."); the code at lines 411 to 429. The
  author's report says the same (open choice 2).
- What happens: the write-back walks the columns of the trail above the base, each once,
  but writes each column's bounds as the propagator holds them, both sides. A side the base
  propagation tightened is written whenever a conclusion moved the other side of that
  column. Model: binaries x, w, y, integer z in [0, 10]; `x + w ≤ 1`, `x − w ≤ 0`,
  `z + y ≤ 5`, `z + 3x ≥ 3`; rules `[.fixedColumns, .probing]`. Probing fixes x at 0, then z
  ≥ 3; z ends in [3, 5], the 5 being the base propagation's (without the rule z stays in
  [0, 10]). `boundsTightened` is 3 where the conclusions moved 2 sides.
- Sound: the base bound is valid (the propagator's promise). Only the sentence is false, and
  `boundsTightened` counts base sides as probing's.
- How I know: ran it.
- Repair: change the sentence ("a column a conclusion changed takes all of the propagator's
  bounds, those of the base included"), or write only the sides that moved above the base.
- Test: `ReviewPRB01FindingTests.theBaseBoundsAreWrittenWhereTheDocCommentSaysTheyAreNot`
  (green when the sentence is gone, or when z keeps 10).

### 2. Medium: "at most about three sweeps" between two questions of `stop` is false with `.probing`

- Where: `Sources/ZTronLPCore/Model/Presolve.swift` line 754, doc comment of
  `Presolve.run(_:tolerances:mode:options:stop:)`.
- What happens: `stop` is asked before probing and before the pass after it, not inside;
  probing may do `probingWorkFactor` = 50 times nnz of work in between. Measured with a
  replica of `probeAll()`'s loop on a chain `x0 ≤ x1 ≤ … ≤ x39` of binaries: 3918 entries
  visited over 78 stored, 50.2 sweeps (chain of 200: 20012 over 398, 50.3); `stop` is asked
  3 times in the whole run. The author named it (open choice 8) and left it, Presolve.swift's
  step being closed.
- How I know: read and measured.
- Repair: name probing's 50·nnz in the sentence, or ask `stop` per column in `probeAll()`.
- Test: `ReviewPRB01FindingTests.theThreeSweepsBetweenTwoQuestionsOfStopDoNotHoldWithProbing`.

### 3. Medium (an omission): the lists of what is counted do not name probing

- Where: `Sources/ZTronLPCore/Model/Presolve.swift` lines 406 to 411 (public doc comment of
  `Statistics.boundsTightened`: "Column bounds that were tightened: by a singleton row, by
  integer rounding, by bound tightening by activity …, and by a forcing row and a dominated
  column …"); `Sources/ZTronLPCore/Model/PresolveWorkspace.swift` lines 214 to 242 (doc
  comment of `record`: "What one firing is" rule by rule, and the rules that pass
  `boundsTightened`).
- What happens: since PRB-01.6 probing adds to both (`fired(.probing)` one per fixing, hull
  side and edge; `boundsTightened` the working bounds it replaced); neither list names it.
- How I know: read.
- Repair: one clause in each.
- Test: `ReviewPRB01FindingTests.theListsOfWhatIsCountedDoNotNameProbing`.

## Judge first

1. **Which problem the propagator stands on: right.** `probeAll()` builds the propagator on
   `assemble().reduced` (active rows and columns, working bounds and sides, the original
   entries of active rows; P8's kept column carries the merged range, P5 and P6 have moved
   their values into the sides). Every index that crosses is right, read line by line: the
   order is in workspace indices and goes through `reducedIndex` (built from
   `columnOrigin`); probes, fixings and hulls are in propagator indices; edges go back
   through `columnOrigin`; the write-back takes `j = columnOrigin[k]`; the reasons name the
   column by `j` and the row by `rowOrigin`; `probingOrder()`'s lengths count the entries of
   active rows, which is the reduced column's length. Run: 3000 seeded mixed models of my
   generator under `Rules.milp.union(.probing)`; on the 1652 where probing fired, P5 fired
   on 149, P6 on 93, P8 on 25 before it; every expanded reduced optimum is the oracle's to
   1e-9 (0 wrong, 0 wrong without probing). The mutant that leaves edges in reduced indices
   (M13) is killed by the group's test and by mine.
2. **The author's open choices.**
   1. Row PRB-01.4's example gets z ≤ 5 from the base propagation, not from the hull: sound
      reading (the base must be consistent before the first mark); the row's example should
      be the author's second model (`z + 6x ≤ 10` beside it), where the hull gives z ≤ 4.
      Other reading (no base propagation) breaks the note of PRP-02's review.
   2. Base bounds not written back: a sound policy, but not what the code does for a column
      a conclusion touched (finding 1). Writing everything would make a run with the bit
      differ from the run without it even where probing concludes nothing.
   3. Continuous columns written back: sound by the propagator's promise; on my models with
      continuous columns (big-M rows, equations, free columns) nothing was lost. Other
      reading (integer only) loses hull and propagated continuous bounds; the search cost
      that M1's `.row` measured was not measured here.
   4. One firing per conclusion, edges included, (x, y) and (y, x) both: sound; the count is
      dominated by edges (the chain of 40: 468 firings for 12 columns probed), and one edge
      alone sets `usedRulesBeyondV01`. Other reading (fixings and hull sides only) reads
      more plainly; it changes no answer.
   5. P1's gate (`activityTestRuns` ignores `.probing`): sound and needed. Without it (mutant
      M15) three of the group's tests fail: under `.v01` plus the bit, `x + y ≥ 3` over
      binaries turns infeasible in every mode. It is in a file the rows do not name
      (`PresolveRules+Activity.swift`): the row should name it.
   6. The knob is a stored property set through `@testable`; "reached" (`>=`); the factor 0
      runs nothing, base included: sound, and what row 6's test needs.
   7. Exactly one pass after probing, also beyond `maxPasses`, and only when a bound was
      replaced: sound (any reduced problem is valid). With `maxPasses` 0 probing runs on the
      problem as given and one pass follows on 43 of 100 models, every point kept
      (`withNoPassesProbingStillRunsAndKeepsEveryPoint`). Other reading (loop to the fixed
      point within `maxPasses`) finds what the fixings open up, at more passes.
   8. `stop` not asked inside probing: up to 50 sweeps between questions (finding 2).
   9. `conclude` takes `isInteger` and concludes on a binary only: sound and needed (H7 (b),
      (c)); mutant M7 (integer columns with upper bound 1 or more probed) is killed.
   10. `counts` grows at the first firing of bit 16: sound; prints and the older
       fingerprints stay as they were; synthesized `==` still right.
   11. A base propagation that ends `.infeasible` ends the run: on my models it never
       happened under `Rules.milp` (0 of 3000 clean models, 0 of 6000 with noise; P1 runs
       before it there and catches what one row shows). It does happen where P1 is off
       (`[.fixedColumns, .probing]` on `x + y ≥ 3`, the group's own test) and in the
       author's finding (a substituted large magnitude).
3. **The hull: no loosening path.** A side is offered only for a column in both `.bounds`
   lists, the probed column excepted; `accepted` returns a value only when it is strictly
   tighter by its threshold (or the side had no bound), one side at a time; a refused side
   goes to `setBounds` as ∓∞, and `setBounds` intersects. A `.limit` probe has no list, so
   it gives no hull (mutant M5 is killed by `aProbeOutOfWorkSaysLimitAndLeavesThePropagatorAsItWas`);
   the bounds are read before `undo` (mutant M22, reading after the undo, is killed by 14 of
   the group's tests). Mutants min/max swapped (M1, M8) and a hull from one probe (M11) are
   killed by the group's enumeration test and by mine.
4. **The base and the marks: right.** The base is propagated before the first mark: `.limit`
   means no probing and nothing written, `.infeasible` ends the run (open choice 11). After a
   fixing the propagation runs at once; after hull sides it runs when a side moved; edges
   write nothing; so every mark is taken on an empty queue. `.limit` in a conclusion breaks
   the loop (and `.limit` implies that work has passed the budget, so the loop's own guard
   would stop it too); `.infeasible` returns. Nothing is concluded from a state that is not
   consistent. `undo(to:)` only ever gets the mark the same `probe` call took one line
   before, which is live.
5. **"Binary": no path.** `probingOrder()` takes active integer columns with working bounds
   exactly 0 and 1; `probeAll()` checks the propagator's bounds at the column's turn (a
   column fixed by an earlier conclusion is skipped); `conclude` checks integer and 0/1
   again; an edge's partner must be integer and 0/1 in the base after the hulls, and the
   probed column's edges are made only while it is still 0/1. Mutants M7 and M12 are killed.
6. **Tolerances, measured.** 6000 models with noise of the tolerance's size (3000 of my
   family, 3000 of `ReviewMPR01Support.noisyModel`), `Rules.milp` with and without
   `.probing`, against the oracle at 1e-9: probing changed the category on 11 (0.18 %):
   worse on 10 (5 declared infeasible, 5 an optimum lost), better on 1. Each one I
   worked out is a model whose answer in exact arithmetic differs from the answer within
   the tolerance: 611 has no exact point (the run with probing says infeasible), and on the
   three pure-integer ones the run with probing gives the exact optimum (minimization form;
   594: 3, 1082: −3, 2107: 0, where the oracle at 1e-9 has 0, −5, −3); the five mixed ones
   other than 611 were not worked out. The declared infeasibilities come
   from the pass after probing (`column … has lower bound 1.0 above upper bound 0.0`), not
   from a probe: a probe's exact fixing lets that pass's rounding see the crossing.
   No exact point is lost: 1037 pure-integer noisy models, 10712 points exact to 1e-13,
   point-keeping rules with probing, 0 lost (0 without). A false fixing by a probe or a hull
   tighter than the exact points allow was not met.

## Checked and found sound (what I ran)

- Validity by enumeration (`probingKeepsThePointsTheEdgesAndTheOptimumOfMixedModels`;
  generator `ReviewPRB01Support.model`: 3 to 8 binaries, now and then a general integer,
  0 to 2 continuous columns with finite, half-bounded and free bounds, packing, implication,
  cover, exactly-one, forcing pairs, big-M ties, equations, knapsacks, plants for P5, P6,
  P8; 150 seeds in the suite, 3000 and 5000 in my long runs). 3000 seeds: 104113 feasible
  integer assignments, 468 infeasible and 468 unbounded models; probing fired on 2192 under
  the point-keeping rules (`[.fixedColumns, .singletonRows, .emptyRows, .integerRounding,
  .redundantRows, .forcingRows, .boundTightening, .probing]`) and 1652 under `Rules.milp`;
  10946 edges. Lost points 0, broken edges 0 (each checked against every feasible
  assignment), wrong optima 0, unbounded called infeasible 0. Both probes infeasible ended
  51 runs, all on models the oracle finds infeasible.
- The work limit (`whatProbingConcludesUnderASmallWorkLimitIsKeptAndValid`): factors 1, 2,
  3, 5, 10 on 3000 models (15000 runs, probing concluded something on 6769): every point
  kept, every edge valid; the factor 0 is the run without the rule, whole. By reading, a
  probe passes the limit by at most one row's tightening and its undo, and the probes after
  it get a negative limit and end `.limit` at once; on the chain the replica stopped at
  3918 for a budget of 3900.
- Determinism (`probingIsDeterministic`): 40 models, 20 runs each, same result whole and
  same edges.
- Default paths unchanged: read the diff (the loop is the old one when the bit is absent;
  `counts` keeps 16 entries; the gate is the old one without the bit; two new stored
  properties nobody else reads); the group's `aRunWithoutProbingIsWhatItWasBeforeTheGroup`
  (1680 runs, hash of before the group) and `ReviewMPR01ConfirmationTests.theDefaultPathsAreThoseOfBeforeTheGroupBitForBit`
  pass on this tree.
- Counts: `fired(.probing)` is fixings + hull sides + edges; `boundsTightened` the sides
  replaced (with finding 1's base sides). The row's tests read them as worded.
- The rows' "done when" are met as worded (PRB-01.4's z ≤ 5 by the base, see open choice 1).
- Two write-back details pinned: a bound crossed inside the tolerance is not written
  (`aBoundCrossedInsideTheToleranceIsNotWrittenBack`), and a propagator bound looser than
  the working one is not written (`theWriteBackNeverLoosensAWorkingBound`: an integer z with
  working upper bound 2.9999995, which the propagator reads as 3, keeps 2.9999995).

## Mutants

Applied by `scratch/mutate.py`, run by `scratch/run-mutant.sh` (filter `ProbingTests` and
`ReviewPRB01ConfirmationTests`); each log in `scratch/mutant-<name>.log`.

| Mutant | Group's tests | Mine |
|---|---|---|
| M1 hull lower takes max | killed (enumeration, `theHullTakesBothSidesOfAColumn`) | killed |
| M2 edge from the probe at 0 uncomplemented | killed (`implicationsBecomeEdges`, …) | killed |
| M3 probe not undone | killed (26 tests) | killed |
| M4 order by shortest column | killed (`theProbingOrderIsByColumnLength`, …) | — |
| M5 a `.limit` probe reports bounds (hull from it) | killed (`aProbeOutOfWorkSaysLimit…`) only | — |
| M6 fixed at the wrong value | killed (10 tests) | killed |
| M7 integer columns wider than 0/1 probed | killed (`theProbingOrderTakesActiveBinary…`) | killed |
| M8 hull upper takes min | killed | killed |
| M9 write-back of a crossing inside the tolerance | **survives** | killed by `aBoundCrossedInsideTheToleranceIsNotWrittenBack` |
| M10 write-back from the whole trail (base included) | killed (`aHullReachesTheWorkingBounds…`) | — |
| M11 hull from a column one probe changed | killed (enumeration) | killed |
| M12 edge to a partner that is not binary | killed (`noEdgeGoesToAColumnThatIsNotBinary`, …) | — |
| M13 edges in reduced indices | killed (`edgesCollectInTheWorkspace…`) | killed |
| M14 no base propagation | killed (2 tests) | — |
| M15 P1's gate counts `.probing` | killed (3 tests) | — |
| M16 no pass after probing | killed (4 tests) | — |
| M17 edge from the probe at 1, partner at 1, uncomplemented | killed | killed |
| M18 no `break` on a conclusion's `.limit` | survives: equivalent (`.limit` means work > budget, so the loop's guard breaks) | — |
| M19 edges without the check that the probed column is still 0/1 | survives: equivalent in practice (a hull's propagation cannot fix the probed column unless a probe would have been infeasible; edges stay valid either way) | — |
| M20 no budget check between columns | survives: equivalent in results (later probes get a negative limit and end `.limit`; only work differs, which nothing exposes) | — |
| M21 write-back without the intersection with the working bounds | **survives** | killed by `theWriteBackNeverLoosensAWorkingBound` |
| M22 bounds read after the undo | killed (14 tests) | — |
| M23 column length over all rows | killed (`theProbingOrderTakesActiveBinary…`) | — |

Per step: the tests of steps 1 to 5 let no mutant of mine pass but M19 (equivalent); those of
step 6 let M9 and M21 pass (now killed) and M18, M20 (equivalent).

## Not checked

- No release build; no test target but Core; no branch-and-bound or search run with
  `.probing`; no MIPLIB or other corpus model; no time or memory on a large problem
  (`assemble()` and a propagator per run, `probingEdges` growing with the work: 2388 edges
  on the chain of 200).
- Probing after a restart (§8.11) and the hand-over of `probingEdges` (PRB-02): not built.
- `Probing.lean` read only through its `REPORT.md`; the proofs were not re-checked.
- HiGHS was not run: no question came up that needed a reference answer.
- A second run of `Presolve.run` (implied-free promise broken) with the bit; mode
  `.boundsOnly`/`.full` beyond the group's own test.
- The search cost of writing back continuous bounds (open choice 3), which M1's `.row`
  reading measured for itself.
