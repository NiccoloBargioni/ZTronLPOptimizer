# Review of group SPX-01 (steps 1 to 7) and, in full, of step SPX-01.7

Reviewer: Fable 5.2 (`claude-fable-5-2`), 2026-12-22. Debug builds only. Everything below marked RAN
was run in `group/tree` (after step 7) and, for "before", in `group/tree-base`, with the same files
and seeds. G stands for `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group`.

**In one paragraph.** Nothing critical and nothing high. The group changed no answer I could
measure: 0 of 4,584 primal runs differ from before the group to the bit, 0 of 1,960 runs on
ill-conditioned LPs, 0 of 3,480 searches in status or objective. Every difference there is (dual
runs: iterations in 297 of 4,584, 2 searches with one LP iteration more) is the tie order of step 1:
with that order alone put back the runs are those before the group to the bit. Removing the two
checks every 50 iterations (steps 6 and 7) changed nothing in any of these runs. Step 7 does what
its row says. Two medium findings, both about what two of step 7's tests read. Four things older
than the group came up on the way and are listed apart: they are not the group's, and one of them
(runs that are not the same twice in one process) limits every "to the bit" pin in the package.

## 1. Findings by grade

**Critical: none. High: none.**

### M-1. Medium. The breakpoint test passes with the buffer made anew at every ratio test (RAN)
`Tests/ZTronLPSimplexTests/DualLoopTests.swift:594`, `thePrimalBreakpointBufferIsReused`. It reads
`primalBreakpoints.capacity` at iteration 100, at the end and after a second run. A buffer that is
released and reserved again at each test has that capacity every time.
- Mutant M1, plant 5 (`primalBreakpoints = []; reserveCapacity(2 * m)` at the top of
  `phase1RatioTest`): this test passes, the netlib pin passes, all 19 tests of `DualLoopTests` pass.
  The loop then asks for one array of 21,216 bytes at every ratio test of phase 1 (1.0 an iteration).
- Red test (what the test reads, on a kept buffer and on a new one):
  `ReviewSPX01GroupFindingTests.whatTheBreakpointTestReadsTellsABufferThatIsKeptFromOneMadeAnewAtEveryRatioTest`.
- The test that does see it: `ReviewSPX01GroupConfirmationTests.anIterationOfThePrimalLoopAsksForNoArray`
  (green on the tree, red under plant 5).
- Why medium and not high: the thing named is the purpose of the row, but its loss costs time and
  no answer. By the letter of the brief ("green with the thing it names broken, where the thing
  matters") it could be read as high; that is the coordinator's to settle.
- Smallest repair (not built): count the allocator's requests over a window of iterations, as the
  confirmation test does, in place of the capacity.

### M-2. Medium. The kernel-scan test reads sizes only: stale or wrong entries pass (RAN)
`DualLoopTests.swift:617`, `theKernelScanFillsTheEnginesBuffers` ("filled in place at each scan").
It reads the three sizes and the objective of one run on share2b. It passes, and so do all 19 tests
of `DualLoopTests` and the netlib pin, with each of:
- plant 6: the three arrays made anew at every scan (3.0 requests of 3,384 bytes an iteration);
- plant 2: the eligibility code written for nonbasic columns only, so a column that entered the
  basis keeps its old code (the very leftover the step could have introduced);
- plant 3: the costs of phase 2 handed to the kernel in phase 1.
The engine looks at every candidate again, so answers stand; what goes wrong is the pricing the row
says is unchanged.
- Red test: `ReviewSPX01GroupFindingTests.whatTheKernelScanTestReadsTellsArraysWrittenInPlaceFromArraysMadeAnewOrLeftStale`.
- The tests that do see them: `theCandidateKernelIsHandedWhatItWasHandedBeforeTheGroup` (red under
  plants 2 and 3), `aRunOfThePrimalMethodEndedInTheMiddleLeavesNothingForTheNextRun` and
  `aNodeEndedInTheMiddleLeavesNothingForTheNextNode` (red under 2 and 3),
  `anIterationOfThePrimalLoopAsksForNoArray` (red under 6).
- Smallest repair (not built): a digest of what the kernel is handed, pinned; and the count of M-1.

**On the two red tests.** In both findings the code is right and the test is weak, so a red test
that shows the defect on the engine is not possible (as for step 3's H1). The two tests in
`ReviewSPX01GroupFindingTests` are the attempt: each shows on a stand-in that what the author's test
reads is the same with the thing broken. They do not turn green when the author's test is repaired;
they are to be taken out then. The tests that go red under the mutants are the confirmation tests.

**Low: none of my own.** The open findings of the six step reviews and of the author stand as they
are and are not repeated: step 1 M1, M2, L3, L4; step 2 M1, L2 to L4; step 3 H1, M1, M2, L1; step 4
L1; step 6 F1 to F5; the author's 1 to 5. Two of them I measured again, see 5 (step 3 M1: still 3
arrays a dual pivot) and 4 (the author's 1: `.cutoff` on unchecked values, now with a frequency).

## 2. Step 7 in full (`SimplexEngine+Primal.swift`)

### (a) Old ratio test and pricing against the new (RAN)
540 seeded LPs in nine families of 60 (degenerate packing and covering rows, transport, unit boxes,
constructed optima with free columns and range rows, equalities that start in phase 1, wide boxes
that flip, some infeasible). For each: a whole scaled run, six starts from a parent's basis on the
kept engine (odd ones on the factorization it holds, even ones from the root's basis), an unscaled
run, a run with the defaults of `Simplex(.primal)`.

| primal method | runs | iterations | in phase 1 | optimal / infeasible | lines that differ |
|---|---|---|---|---|---|
| before the group against after | 4,584 (2,964 from a parent's basis) | 88,029 = 88,029 | 45,287 | 4,315 / 269 | **0** (status, iterations, phase-1 iterations, factorizations, bits of objective and point) |
| kit 6's primal loop against step 7's, one build (M1), trace hash included | 4,584 | same | same | same | **0 of 540 LPs**; also 0 with its check alone, 0 with its arrays alone |
| the same with a candidate kernel forced | 1,518 runs, 180 LPs, 63,506 scans | | | | **0** |
| what the kernel is handed, before the group against after | 36 LPs, 6,942 scans | | | | digest of every array of every scan and of the runs: equal (0x310249776d493739) |

So there is no difference to explain on the primal side. Step 1's order shows on the dual side only:

| dual method, 4,584 runs | before | after | with the order before SPX-01.1 alone put back (M1) |
|---|---|---|---|
| iterations | 46,823 | 46,921 | 46,823 |
| runs whose iteration count differs from before | | 297 | 0 |
| runs whose point differs | | 473 | 0 |
| optimal runs whose objective differs | | 66 by bits, 0 beyond 1e-9 relative | 0 |
| status | | 1 differs (transport 47, run 2) | 0 |

The one status (transport, seed 47, run 2) is not comparable: that run is a node whose bound I
derive from the root's point, and the root ends on another optimal vertex after step 1 (46 pivots
before, 44 after, the same objective), so the two trees solve different nodes. With all four switches of M1 on (old order, both
checks every 50, kit 6's arrays) the 9,168 runs are those before the group in every field.

Ill-conditioned LPs (rows over 8 decades, columns over 8 decades, both with rows parallel to 1e-4 …
1e-9, parallel rows, big-M rows, a degenerate vertex, pairs of rows 1e-7 apart), a node's kind of run
(limit 1,500, no refinement), scaled and unscaled, both methods: 700 runs on 175 LPs of 60 to 90 rows
(538 optimal, 108 at the limit, 54 numerical failures), and 1,260 runs on 630 LPs of 2 to 24 rows.
**0 of 1,960 differ**, iteration counts and objective bits included.

### (b) No buffer entry of one iteration or run seen by the next (RAN)
- 346 whole runs on an engine whose run before was ended (338 of them in the middle: 200 by an
  iteration limit at one and two thirds, 50 by a stop flag raised at the kernel's scan in the middle,
  96 dual runs ended by their cutoff): each is the run of a new engine to the bit, trace hash included.
- 94 second nodes from the root's basis after a node ended by a limit (38), by three failing residual
  checks (38, a numerical failure) or by a stop flag (19): each is that node after a node that ran to
  its answer.
- What the kernel is handed over a root run and six node runs on one kept engine (36 LPs, 6,942
  scans) is entry for entry what the sources before the group handed, which made the arrays anew at
  each scan: no entry of an earlier scan or run is in them.
- With and without a kernel. What these tests can see: they compare runs, not buffers. Under plant 3
  the first test reports a run that differs; under plant 2 (a stale code left for a basic column)
  no run differs, because the engine prices every candidate again, and the two tests go red only on
  their counts of ended runs; the digest of the line above is what sees plant 2. Plant 1
  (breakpoints not emptied) turns three of the author's tests red; my suite did not end under it in
  6 minutes and I stopped it, which is not a red test.
- By reading: `primalBreakpoints` is emptied at the top of every ratio test; the three scan arrays
  are written in all n entries at every scan. Nothing else was added.

### (c) What the removed check was worth (RAN, M1 with the check put back and with a check that only looks)
350 primal runs on the 175 ill-conditioned LPs (scaled and unscaled, limit 1,500):

| kind | due | would have failed | worst residual over the limit of the check | status / objective / pivots that differ with the check back |
|---|---|---|---|---|
| rows8 | 194 | 0 | 5.1e-9 | 0 / 0 / 0 |
| columns8 | 140 | **1** | **23.7** | 0 / 0 / 0 |
| both8Parallel | 343 | 0 | 0.039 | 0 / 0 / 0 |
| parallel | 86 | 0 | 0.0048 | 0 / 0 / 0 |
| bigM | 105 | 0 | 1.9e-6 | 0 / 0 / 0 |
| degenerate | 164 | 0 | 3.0e-4 | 0 / 0 / 0 |
| nearContradictory | 120 | 0 | 5.0e-9 | 0 / 0 / 0 |
| all | 1,152 | 1 | | 0 / 0 / 0; checks 3,690 now, 4,840 with it; iterations 152,862 both |

The one: columns8, seed 22, unscaled, 81 rows: at iteration 236 the residual was 23.7 times the
limit. The run ends at its iteration limit either way, with the same pivots, objective bits and
point; the next factorization (28 in 1,500 iterations) checks anyway. Healthy families, 540 whole
runs: due 182 times, 0 failing, worst 6.5e-9 of the limit. Netlib, 13 instances scaled and unscaled:
due 40, 0 failing, worst 4.0e-7. No loss shown: not a finding.

### (d) Which answers of the primal loop rest on values no check has seen (read)
- `.optimal`: none. With updates since the factorization the loop verifies or runs the residual test
  before it concludes.
- `.unbounded`: the same, and the ray is checked in `run`.
- `.infeasible` of phase 1: after the eighth verification it rests on the Farkas check in `run`.
- `.iterationLimit` and a stop: nothing is checked. The values are up to one factorization's updates
  away from a checked state (100 with the dense LU), where they were at most 50 iterations away. The
  search reads no value of such a run.
- Flips make no update: a run of flips after a fresh factorization concludes unchecked, where the old
  count included flips. A flip changes x by exact bound values; I found no case.

## 3. The search (RAN)

660 seeded small models with a listed optimum (360 pure integer, 120 mixed, 180 with big-M rows, rows
over 8 decades or near-parallel rows), deterministic, four searches each:

| node engine, cuts | searches | nodes before = after | LP iterations before | after | status or objective differs |
|---|---|---|---|---|---|
| dual, off | 660 | 4,856 | 30,782 | 30,783 | 0 |
| dual, on | 660 | 2,922 | 19,248 | 19,249 | 0 |
| primal, off | 660 | 5,021 | 43,783 | 43,783 | 0 |
| primal, on | 660 | 3,027 | 31,232 | 31,232 | 0 |
| all | 2,640 | 15,826 | 125,045 | 125,047 | **0** |

With the old order alone put back: 125,045, as before. Against the listed optimum: 2,630 searches
optimal and right, 10 numerical failures with the default cuts on six models (mixed 22, 23, 45, 51
with both engines; fixedCharge 35, 47 with the dual one), the same 10 before.
Audited (every node's answer looked at): 12,113 node LPs, 1,058 ended by the cutoff, **0 wrongly**;
9,977 optimal, 0 beyond 1e-6. The same counts before.

Looking for a node cut off wrongly without planting: 280 larger mixed models (14 to 25 rows, the
seven defects of 2 (a), integer columns unscaled), limit 250 nodes, dual and primal engine and dual
with cuts: 840 searches, 73,286 node LPs.

| | before | after |
|---|---|---|
| searches whose status, objective, nodes or LP iterations differ | | **0 of 840** |
| nodes / LP iterations | 66,946 / 479,312 | 66,946 / 479,312 |
| nodes ended by the cutoff | 14,624 | 14,624 |
| of them wrongly by the audit (LP optimum below the cutoff by more than 1e-6) | **33** | **33** |
| nodes answered infeasible / of them with a feasible LP | 6,749 / 0 | 6,749 / 0 |
| optimal node answers / beyond 1e-6 by my yardstick / of those integral | 51,894 / 964 / 10 | 51,894 / 964 / 10 |
| incumbents of the answers beyond 1e-6 | 0 | 0 |

- **What was found.** Nodes are cut off wrongly on unplanted models, 33 times, all in the two kinds
  with near-parallel rows (31 with both spreads, 2 with parallel rows alone), all with the dual
  engine, and as many before the group, which still had the check every 50. In each the bound handed
  over was below the cutoff, and each of the 9 searches ended `.feasible(stoppedBy: .searchExhausted)`
  (8) or in a numerical failure (1): none claimed `.optimal`. This is the author's finding 1 in
  numbers. The group did not make it and did not make it more frequent.
- **The unrefined answers beyond 1e-6.** I did not read the step folders, so I could not rebuild
  step 6's 3,790; on my own 1,260 small runs there is 1 such answer a method (parallel, seed 28, 7
  rows, miss 2.2e-5), the same point before and after. In the searches 964 node answers miss a row
  beyond 1e-6 of its largest term (my yardstick does not know the engine's scale factors), the same
  964 before. Does a search act on one: never as an incumbent (0 of the answers' incumbents beyond
  1e-6, the largest 7.1e-8; `IncumbentRule.admits` tests the point on the model). It branches on such
  a point and takes the node's checked bound, not its objective.

## 4. Older than the group (not the group's; for the owner)

1. **A run is not always the same twice in one process** (RAN, both trees). 400 runs of the
   ill-conditioned LPs made four times each on a new engine: 6 are not the same each time (the last
   bits of the objective; once 315 against 382 iterations), the same 6 before the group. The same
   deterministic search with cuts gives one of two fingerprints from run to run (unit vertex cover
   22/60 #1, dual, cuts on): that is why `theObservedEngineIsTheSearchOfSimplexItself` is
   intermittent. Cause not established; the dense LU goes through LAPACK, which I suspect and did not
   test. It also moved one of my own measurements (a check that only looks "changed" one run).
2. **Nodes cut off wrongly**, 33 of 14,624 on near-parallel rows: section 3.
3. **both8Parallel, seed 28**: the dual search answers optimal 73.618 and the primal one holds an
   admitted point of 61.654 (miss 8e-11), before and after alike. Probably a model whose optimum
   moves with the tolerance, as step 6's reviewer found for LPs. Not settled.
4. Ten numerical failures with the default cuts on six small mixed models.

## 5. Allocations per pivot (RAN, hook of the system's allocator, traced by frame)

One LP of 331 rows and 419 columns; requests that 40 more iterations of one run make.

| loop | 256 bytes or more: before | after | smaller: before | after |
|---|---|---|---|---|
| dual | 3.075 | **3.0** | 4,388 | 4,345 |
| primal, phase 1 | 0.925 | **0** | 6,550 | 6,519 |
| primal, phase 2 | 0.05 | **0** | 2,623 | 2,597 |
| primal with a kernel, phase 1 / phase 2 | 3.875 / 3.0 (kit 6, M1) | **0 / 0** | | |

- The three that remain, each an array of m numbers: `SimplexEngine+Dual.swift:848`
  (`Vec.multiply(work, tau, into: &tau)`), `:850` (`Vec.multiply(work, work, into: &work)`), `:852`
  (`Vec.clip(dse, …, into: &dse)`). Step 3's M1, and as old as the sources before the group.
- The small ones are all of 40 bytes, at compiler-made code of each `for … in a..<b` loop (m or n a
  loop, 1,309 in `SparseCSC.dot`): the frame of the range's read accessor under
  `IndexingIterator.next()`. An unoptimized build makes them; whether an optimized one does was not
  measured (no release build allowed).
- The dual loop makes 43 small requests an iteration fewer than before the group. Which of them
  are the candidate and flip arrays the group took out was not separated.

## 6. The second pin (RAN)
`theDualSequencesOfTwelveDegenerateLPsArePinned`: trace hash and iteration count of the dual method
on 12 seeded degenerate LPs, unscaled. Green on the tree; with the order before SPX-01.1 it fails
(85 of 300 such sequences move, the twelve are from those).

## 7. Time
Not measured. By reading: the dual ratio test now builds a heap in O(k) and pops once a flip of the
long step, O(log k) each, where it sorted all k breakpoints; the two passes of the Harris test are
linear as before, the second with up to three comparisons where it had one. Added per pivot: one hash
fold in `exchange` (two mixes), the list entry of a rejected row. Removed: the m-loop that cleared
the rejected rows, and two matrix passes with two arrays of m every 50 iterations in each loop. The
primal ratio test of phase 1 still sorts its breakpoints (`SimplexEngine+Primal.swift:434`); the
design asks for nothing else there.

## 8. The two name comparisons (each target once, in the tree as the author left it)

**Simplex target**: 630 tests, 49 failing names = the 48 of `simplex-names-before.txt` plus
`anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen()`, the author's own finding test. None turned
green.

**Branch and bound target**: 1,245 tests, 231 failing names against 230. Each run alone three times
in both trees:

| name | in my whole run | alone, tree | alone, before | reading |
|---|---|---|---|---|
| `aDeadlineEndsTheRun()` | new | red 3/3 | red 3/3 | standing, a clock; the list before missed it |
| `aDeadlineReturnsTheCandidatesFoundSoFar()` | new | green 3/3 | green 3/3 | a clock under the load of the whole run |
| `aRayThatIsOneOnlyWithinTheTolerance…()` | new | red 3/3 | red 3/3 | standing (UNB-01), as the author says |
| `theObservedEngineIsTheSearchOfSimplexItself(_:)` | new | red 3/3 | green 3/3 (author's log: red 3/3) | intermittent in both: section 4, item 1 |
| `aLimitOfTheCallerLeavesTheOldAnswer()` | turned green | green 3/3 | green 3/3 | red only inside a whole run |
| `aLooseGapStopsEarlyAndReportsIt(_:)` | turned green | green 3/3 | green 3/3 | the same |
| `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers()` | turned green | green 3/3 | green 3/3 | the same |
| `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps()` | red, as in the list before; green in the author's list after step 7 | green 3/3 | not run | a clock under the load of the whole run |

Against the author's list after step 7 (229 names): mine has four more (`aDeadlineEndsTheRun()`,
`aDeadlineEndsTheSearchWithinAStepAfterCheapSteps()`, `aDeadlineReturnsTheCandidatesFoundSoFar()`,
`theObservedEngineIsTheSearchOfSimplexItself(_:)`) and two fewer (`aLooseGapStopsEarlyAndReportsIt(_:)`,
`theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers()`): all in the table. No name is the
group's. The set of failing names of this target moves from one whole run to the next by clocks and
by section 4, item 1; a comparison of two whole runs cannot tell a regression of a few names from that.

## 9. Mutants (all in `G/mutants/M1`, made by `make_m1.py`; the tree's sources are restored)

| mutant | author's tests | my tests |
|---|---|---|
| order before SPX-01.1 | (step 1's review) | the pin red; the rest green |
| kit 6's primal arrays | | allocation test red; digests green |
| primal check every 50 | | allocation test red (the check's two arrays); digests green |
| dual check every 50 | | dual allocation test red; the rest green |
| plant 1, breakpoints not emptied | 3 of 4 red | did not end in 6 minutes, stopped: no verdict |
| plant 2, stale eligibility codes | **19 of 19 green** | the kernel digest red; the two run-after-run tests red on their counts only |
| plant 3, phase-2 costs in phase 1 | **19 of 19 green** | the kernel digest red; a run after an ended run differs; counts |
| plant 4, a due check never served | `aSmallPivotStillTriggersTheResidualCheck` red | green (not theirs to see) |
| plant 5, buffer made anew each test | **4 of 4 green** | allocation test red |
| plant 6, scan arrays made anew | **4 of 4 green** | allocation test red |

M1 with every switch off is the tree: the digests taken under it pass on the restored sources.

## 10. What is sound
- Step 7 as a rewrite: same runs to the bit, same arrays to the kernel, nothing left between runs,
  no array requested in an iteration of the primal loop.
- The group as a whole in the search: no answer, no node count moved.
- Dropping the checks every 50 iterations: no run of mine shows a loss.
- The author's `aSmallPivotStillTriggersTheResidualCheck(.primal)` guards the rule that is left.

## 11. What was not checked
- Time, and anything in a release build.
- The sparse LU: every engine I drove by hand uses the dense LU, as the pin does.
- Step 6's own 3,790 LPs (the step folders were outside my reading list).
- The larger searches with all four old switches (stopped to free the tree; before against after is
  already equal there).
- Plant 1 against my tests (no verdict). The search suite under any mutant: by the tables the order
  before SPX-01.1 moves the LP iterations of two of its small searches, so its first test would
  fail there; that was not run.
- Searches with several threads or not deterministic. MIPLIB.
- `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps()` alone in the tree before the group.
- The cause of section 4, item 1, and which answer of item 3 is right.

## 12. What is handed back
- `G/tree/Tests/ZTronLPSimplexTests/ReviewSPX01GroupTests.swift`: `ReviewSPX01GroupFindingTests` (2,
  red, stand-ins: see section 1), `ReviewSPX01GroupConfirmationTests` (7, green, 32 to 43 s).
- `G/tree/Tests/ZTronLPBranchAndBoundTests/ReviewSPX01GroupSearchTests.swift`:
  `ReviewSPX01GroupSearchConfirmationTests` (4, green, 82 s together, the longest 28 s). No search
  finding, so no suite of failing tests there.
- `G/review.log`: their run on the restored tree. `G/out/`: the raw lines behind every table.
  `G/probe/`: the probes. `G/tree-base` still holds four probe files in its test folders.
- The six sources of `G/tree` compare equal to `G/scratch`. No job is left running.
