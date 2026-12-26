# Report: group SPX-01, steps 1 to 7 (author)

Author: claude-fable-5-2 (the rows ask for Fable 5.2 · xhigh). 2026-12-22.
Package: `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg` (debug builds only unless a
section says otherwise). Kits: `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/kits`.
Logs: `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/logs`.

The machine was shared for the whole run (load average 230 at the start, 8 cores). Every build
and test run is listed with its wall seconds. A step's clock is given twice: wall, from the
first file written to the kit, and the same without the seconds of its builds and test runs.

## Before step 1

| target | log | wall s | tests | failing names |
|---|---|---|---|---|
| ZTronLPSimplexTests | `simplex-before.log` | 357 | 610 | 48 (`simplex-names-before.txt`) |
| ZTronLPBranchAndBoundTests | `bb-before.log` | 453 | 1,245 | 230 (`bb-names-before.txt`) |
| ZTronLPOptimizerTests | `optimizer-before.log` | 63 | 82 | 8 (`optimizer-names-before.txt`) |

Lint before: 13 lines (`lint-before.txt`), none in the group's files.

## SPX-01.1: the order of the ratio test made explicit, the trace hash

Clock: first file 15:53:19, green with the 26 hashes compared 16:02:46 (567 s of wall time, 227 s of
them in three build-and-test runs of 109, 89 and 29 s under a load average of 230 to 990 on 8 cores:
340 s without them). Whole targets and comparison 16:02:46 to 16:19:43 (not counted: three target
runs, two probes of `israel`, the moved names alone under both orders). Records re-read, suite
green, lint and kit 16:19:43 to 16:21:50 (127 s, 98 s of them in two test runs). Counted my way
5:40 + 2:07 = 7:47; with every second from the first file to the kit but the target runs and the
comparison it is 11:34, over the stop. Said first in the final message.

Tests (5, all written first, all red against stubs: `SPX-01.1-red.log`, 20 issues):
`theTraceHashChangesWithThePivots(_:)` (dual, primal), `theTraceHashFoldsEachExchangeInItsOrder`,
`theBreakpointOrderIsRatioThenColumn`, `theHarrisPassPrefersMagnitudeThenRatioThenColumn`,
`aTieOfRatioAndMagnitudeEntersTheLowerColumn`. Second red with the hash built and the order as it
was (`SPX-01.1-red-order-hash-before.log`: the two hash tests green, the three order tests red, 11
issues; the tie model says "the logical of row 0 entered, the first to arrive"). Green:
`SPX-01.1-green.log` (5 tests).

Built:
- `pivotTraceHash: UInt64` (package) on the engine, folded in `exchange` with
  `foldPivot(hash, entering: q, leaving: p) = mix(hash ^ mix(q << 32 | p))`: order-dependent.
- `breakpointPrecedes(ratio, column, ratio, column)`: ratio, then column; `harrisPrefers`: larger
  magnitude, then that order. The sort and the second Harris pass of `runDual` call them.

What was implicit before: the sort compared ratios only, and equal ratios kept the order in which
the pivot row listed them (the standard library's sort is stable today and does not promise it;
measured by the probe: "keeps ties in the order of arrival: true"): ascending columns for a row
computed column-wise, the order of `rowTouched` for a row computed row-wise. The Harris pass asked
for a strictly larger magnitude while walking in sorted order, so of equal magnitudes the first
walked stayed.

Netlib: **0 of the 26 runs changed** (13 instances, dual and primal; hash, iterations, phase-1
iterations, factorizations, status and objective equal line for line:
`SPX-01.1-hashes-before.txt`, `SPX-01.1-hashes-after.txt`). On blend, sc105, sc50a and sc50b the
dual run and the primal run have the same hash and counts: 22 distinct hashes in 26.

Names against before (`*-names-after1.txt`): simplex 48 + 1, branch and bound 230 + 3 − 4,
optimizer 8 = 8. Issue lines compared by file and line as well: nothing moved inside a test that
failed before.

Records re-read, kind (a) (same status, same objective), old value in a comment above the new:
- `PhaseOneRunTests.demonstration_onIsraelTheStallPerturbationComesAfterPivot1100`: phase 1 of
  `israel` without presolve or scaling, hook at 1,400: **1,325 → 1,238** pivots. Status optimal and
  objective −896644.8218630463 with both orders; the whole run 1,475 → 1,346 iterations, 16 → 15
  factorizations (`SPX-01.1-israel-order-before.log`, `-after.log`).
- `CliqueCutTests.aSearchWithoutCliqueCutsIsWhatItWas`: the five fingerprints of `packing1`.
  `none` and `mir`: **n3 i111 → n4 i131**; `default`, `all3`, `default-reduce`: **i23 → i22** and
  the bound after the rounds **…1db503 → …1db505**. Status optimal and the point's hash unchanged.
  Green with the old order alone, red with the new (`bb-order-before-alone.log`,
  `bb-after1-alone.log`).

New names that are not the step's:
- `aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded`: red alone with both
  orders in 0.01 s (the standing finding of UNB-01). It was green in the run before only because
  its 5 s limit passed under the load.
- `theObservedEngineIsTheSearchOfSimplexItself(.dual)`: red in the whole run after step 1, green
  alone on step 1, red alone with the old order: intermittent, see the findings.
- The four names gone (`aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`,
  `aLimitOfTheCallerLeavesTheOldAnswer`, `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`,
  `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine`) failed before on a time limit.

My own slip: a probe build of mine went between the branch-and-bound run and the optimizer run, so
the first optimizer run after step 1 was built with the old order. Its log is kept as
`optimizer-after1-TAINTED-old-order.log`; the run was repeated on the step's source.

Lint: the same 13 lines (`lint-after1.txt`).

Open choices of step 1:
1. No run resets the hash: it lives as long as the engine (a caller may set 0). A reset in `run`
   is one line.
2. Bound flips are not folded: two runs with the same pivots and other flips have one hash.
3. A ratio that is not a number sorts after every number (two by column); a precondition is the
   other reading. No run produced one.
4. The pivot is folded also when the factorization refuses the update, and for every caller of
   `exchange` (both loops, the clean-ups, the push of crossover).
5. After the magnitude the Harris tie goes by ratio, then column, as the row says; "lower column
   first" would be another rule.

Not done by step 1: nothing is pinned (step 2); the candidates are still a local array and sorted
(steps 3 to 5). Comments at `PhaseOneRunTests.swift` 518 and 614 still say 1,325: they describe
the state when the finding was made.

## SPX-01.2: the pivot sequence on netlib is pinned

Clock: 16:23:13 to 16:25:12 (119 s; three test runs of 38, 25 and 23 s inside).

Tests: `thePivotSequenceOnNetlibIsPinned(_:)`, 26 cases (13 instances, dual and primal), each with
its literal. Red once with one wrong literal per method (afiro dual and afiro primal, last digit:
`SPX-01.2-red.log`, 2 issues, 24 cases green), then the right ones: green, and green again in a
second process (`SPX-01.2-green.log`, `SPX-01.2-pin-2.log`: the same 26 lines).
`thePinsCoverEveryNetlibInstanceWithBothMethods` is a confirmation, green when written.

What the pin holds: the hash only (the counts stand beside each literal as comments and are
printed, not compared); the status and the objective against the published value to 1e-6 are
separate expectations. What the engine sees: the file as read, relaxed, no presolve, the engine's
geometric equilibration, one thread, the all-logical basis. Named in the strategy: Devex, dense
LU, `.onStall`, `.onKeptFactors`.

Open choices of step 2:
1. 26 literals, with the conclusion `.onKeptFactors` named. 52 with `.afterRefactoring` as well is
   the other reading.
2. Read in a debug build. A release build was not run.
3. Only the scaled, unpresolved problem is pinned: the run of `israel` that moved in step 1
   (no scaling) is outside it, and so are searches. On blend, sc105, sc50a and sc50b the dual
   run has the primal run's hash and counts: which loop made those pivots was not looked at, so
   at least 9 of the 13 dual runs speak for the dual loop, and perhaps no more.

Not done by step 2: no source line changed. Lint: the same 13 lines.

## SPX-01.3: the buffers of the dual loop belong to the engine

Clock: 16:28:03 to 16:33:18 (315 s; four build-and-test runs of 111, 46, 55 and 25 s inside, the
first with a build of 92 s under load).

Tests, written first, red against a stub that declares the buffers and leaves the loop alone
(`SPX-01.3-red.log`, 3 tests, 3 issues): `theCandidateBufferIsReused` (capacity 0),
`theRejectedRowsAreClearedByTheirList`, `aRunOfTheDualLoopStartsWithNoRejectedRow`. Green:
`SPX-01.3-green.log` (10 tests); the pinned test twice (`SPX-01.3-green.log`, `SPX-01.3-pin-2.log`):
the 26 lines of step 2.

**The row's claim was false as the row builds it.** With `removeAll(keepingCapacity: true)` and
nothing else, the candidate buffer of degen2 (444 x 534, the largest of the 13; 609 iterations of
the dual method) has capacity 148 at iteration 100 and 596 at the end
(`SPX-01.3-red-2-growth.log`). Built: the dual loop gives both buffers room for n entries when it
is entered (a pivot row has at most one breakpoint for each nonbasic column), one allocation per
engine; then 596 and 596. The test also asks for capacity of at least n.

Built:
- `struct DualCandidate` at file scope; `candidateBuffer`, `flipBuffer` on the engine, emptied at
  each ratio test with their capacity kept. The nested function that captured the local array is
  the method `considerDualCandidate`.
- `rejectedRows` (m flags, the engine's) and `rejectedList`; `rejectRow`, `clearRejectedRows`
  (walks the list). The two places that cleared all m flags walk the list.
- How the test reads the capacity at iteration 100: a second engine stopped by its iteration limit
  (the same pivots); no hook in the loop.
- What resets the buffers: each ratio test empties them; nothing frees them. They survive a second
  run and a hot start (tested: a second run leaves the capacities as they were). The flags now
  outlive a run, so the loop clears them when it is entered (tested with every row set aside).

Open choices of step 3:
1. Room for n reserved at the entry of the loop (built, 28 bytes a column) against growth on
   demand with the row's claim dropped.
2. The buffers hold the last ratio test's entries between iterations and after a run.

Not done by step 3: the candidates are still sorted, and the sort allocates its own scratch
(step 5). Lint: the same 13 lines.

## SPX-01.4: a binary heap over the candidate buffer

Clock: 16:34:16 to 16:36:29 (133 s; three test runs of 37, 38 and 28 s inside).

Tests, written first, red against a stub (heapify does nothing, pop removes the last:
`SPX-01.4-red.log`, 2 tests, 14 issues): `theHeapPopsInRatioThenColumnOrder` (1,000 candidates on
40 ratios, three seeds: the pops are the sort of SPX-01.1, each candidate with its own entry, the
buffer empty with its storage kept) and `theHeapKeepsTheRestInOrderWhateverTheRatios` (after 300
pops the other 700 are there and form a heap; infinite ratios and ratios that are no number; 0 to
3 entries). Green: `SPX-01.4-green.log` (12 tests); the pinned test twice: the 26 lines of step 2.

Built: `heapifyCandidates()` (in place, linear), `popMinCandidate() -> DualCandidate`
(logarithmic; precondition: the buffer is not empty), `siftDown` over the buffer's storage, all
by `breakpointPrecedes`. The loop does not call them yet.

What the loop guarantees for the ratios: 0 or more; the entries it keeps are larger than the
pivot tolerance (at least 1e-12), so a ratio is infinite only by overflow and is no number only
if a reduced cost is none. What the heap does if they occur: the order of step 1 is total
(infinite is a ratio like another, no-number after every number, by column), so the pops are
still the sorted order: tested.

My own slip: the kit command of this step stood in the same shell line as its test runs, against
the brief. The runs were green (exit 0 in both logs) before the kit was made.

Open choice of step 4: a precondition on an empty buffer (built) against an optional result.

Not done by step 4: the loop still sorts. Lint: the same 13 lines.

## SPX-01.5: the long step pops from the heap, the Harris pass scans the rest; the sort is gone

Clock: 16:37:56 to green, pinned twice and lint at 16:40:48 (172 s; five test runs of 47, 20, 13,
18 and 21 s inside). Whole targets and the comparison after that (not counted); kit at 17:05:38.

Tests, written first: `theHeapAndTheScanChooseWhatTheSortedArrayChose`, red against a stub that
takes the heap's first entry (`SPX-01.5-red.log`: 1,208 of 2,000 sets differ). The test holds the
ratio test as the loop made it on a sorted array (the strict "larger magnitude" walk in sorted
order of before step 1) and compares, on 2,000 random sets of breakpoints with ties of ratio and
of magnitude, boxed and free columns, a quarter under Bland's rule: the entering column, the
flipped columns in their order and what is left of the gap, bit for bit. Green:
`SPX-01.5-green.log` (13 tests); the pinned test twice: the 26 lines of step 2.

Built: `chooseDualEntering(gap:)`: heapify, pop while the flip condition holds and more than one
breakpoint is left, then the two Harris passes over the rest as the heap holds it, with
`harrisPrefers`; with no candidate inside the Harris bound, the heap's first entry.
`candidates.sort` is deleted; no sort is left in `SimplexEngine+Dual.swift`. Why the unordered scan
gives the sorted choice: the bound of the first pass is a minimum, and the second pass keeps the
largest of a total order (step 1), so neither reads the order of the walk.

Names against after step 1 (`*-names-after5.txt`; `after5-alone-1..3.log`):
- simplex: the 48 of before (the name re-read in step 1 is green).
- branch and bound: the clique name re-read in step 1 is green. New in this run and green alone
  three times of three: `aLimitOfTheCallerLeavesTheOldAnswer`,
  `theSearchForAPointFindsThePointOfParityModels`,
  `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`,
  `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine` (time limits under load).
- optimizer: one new name, `anOptimalPointStaysInsideLargeIntegerBounds`: **intermittent on the
  base sources as well**, see the findings (2 of 10 alone on the base, 8 of 11 on this step, under
  different loads).

Lint: the same 13 lines.

Not done by step 5: the residual rule (step 6), the primal loop (step 7).

## SPX-01.6: the dual loop checks the residual when a check is due, not every 50 iterations

Clock: 17:06:52 to green, pinned twice and lint at 17:17:58: 666 s of wall time, 414 s of them
in the red run, whose build took 394 s (everything was built again, under a load average of 430
to 950: the base sources had been in the package for the comparison of step 5, my doing). Without
that run 252 s. Whole targets and the comparison after that (not counted); the record re-read and
run 17:38:58 to 17:40:04 (66 s); kit 17:40:04. Counted my way 5:18; from the first file to green
with every build it is 11:06, over the stop. Said first in the final message.

Tests, written first, red against a stub (the flag and the counter exist, the rule is the old
one: `SPX-01.6-red.log`, 3 tests, 5 issues):
- `aSmallPivotStillTriggersTheResidualCheck(_:)` (dual: minimize x with 1e-8·x ≥ 1; primal:
  minimize −x with 1e-8·x ≤ 1; unscaled, one pivot on the entry). Red in part: the engine stopped
  after the pivot does not hold the check as due. The count was right before the code and is a
  confirmation: 2 checks with the pivot of 1e-8, 1 with 1e-6, both methods, before and after.
- `theDualLoopChecksTheResidualOnlyWhenACheckIsDue`: 60 pivots of size 1 on one factorization
  made 2 checks and make 1, as 40 do.
- `aDueCheckIsLoweredByACheckAndByAFactorization`.
Green: `SPX-01.6-green.log` (16 tests); the pinned test twice, the 26 hashes and counts of step 2.

Built:
- `residualCheckDue` on the engine; `SimplexConstants.smallPivot = 1e-7` (the literal left both
  loops); `residualChecks` (package): the calls of `checkResidual` over the engine's life.
- `runDual`: the branch on `iterationsSinceResidualCheck >= 50` is deleted; `else if
  residualCheckDue` serves a due check at the top of the next iteration; the check after
  `refactorize()` and the one of a conclusion on kept factors stay.
- A small pivot raises the flag in both loops, and the primal loop reads the flag beside its own
  50 (two lines of `SimplexEngine+Primal.swift`), so that a check one loop leaves due at an
  iteration limit is served by the other, as the counter at 50 did.

What became of each write of the counter (it lives until step 7, for the primal loop):
- `SimplexEngine+Crossover.swift` 228 (`+= 1` a push): unchanged.
- `SimplexEngine+Driver.swift` 861 (`= 0` after the factorization of `refineResidual`): stays,
  and lowers the flag.
- `SimplexEngine.swift` 597 (`refactorize`) and 757 (`checkResidual`): stay, and lower the flag.
- `SimplexEngine+Dual.swift`: the `+= 1` a pivot stays (the primal loop reads it); the small
  pivot raises the flag where it set the counter to 50.

Residual checks on netlib (`SPX-01.6-checks-table.txt`): **96 before, 82 after over the 26 runs;
8 runs changed, all dual**: adlittle 3 to 2, beaconfd 3 to 2, degen2 14 to 8, israel 4 to 3, kb2
2 to 1, scagr7 5 to 3, share2b 4 to 3, stocfor1 4 to 3. The 13 primal runs and the dual runs of
afiro, blend, sc105, sc50a, sc50b are unchanged.

Does the conclusion's own check still run before an answer? Read in the code, not measured:
`.optimal` and `.infeasible` are answered after a pass that recomputes the values and checks
them (after a factorization or on kept factors) whenever the factorization carries updates, for
the first 8 conclusions of a call of the loop (`verifications < 8`); after those, and for
`.cutoff`, the answer rests on the values the pivots left, as before the step. What the step
changes there: those values were at most 50 pivots from a check and are now as far as the last
factorization (100 updates with the dense LU). No test of mine shows a drift that this lets
through; none shows that there is none.

Names against after step 1 (`*-names-after6.txt`, `after6-alone-1.log`):
- simplex: one new name, the record below.
- branch and bound: new in this run and green alone: `noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline`,
  `theSearchWithGomoryAndMIREnds` (time limit in the whole run, 0.03 s alone),
  `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`,
  `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine`.
- optimizer: `anOptimalPointStaysInsideLargeIntegerBounds` again (intermittent on the base too).

Record re-read, old values in comments above the new:
- `HotStartTests+ReviewGaps5.theResidualCheckComesDueAcrossHotStarts(.dual)`: **the planted
  failing check is taken by iteration 105 on 98 carried updates, with 2 factorizations in that
  run; it was iteration 56 on 49 updates, with 1.** Status optimal, objective and the 174
  iterations as before. The expectations were `taken <= 50 + 7` and `40 ..< 60` updates; for the
  dual they are `<= 100 + 7` and `90 ..< 110`. **This test stated the rule the row deletes**, and
  the mutant it closes (`iterationsSinceResidualCheck = 0` in `keepFactorization`) is now closed
  by its primal case alone. This is more than a count that moved: it is the row's consequence
  in a test, and the owner may want it otherwise.
- `DualPhaseOneTests.aThrowLeavesTheBoxesToTheConclusion` still passes, but no longer for the
  reason in its comment: it sets the counter to 49 to plant the failure after the first pivot,
  and the dual loop does not read the counter.

Lint: one new line, a note: `Scripts/tolerance-allowlist.txt` still allows one `1e-7` in each of
`SimplexEngine+Dual.swift` and `SimplexEngine+Primal.swift` (its lines 37 and 44); they are in
`Constants.swift` now. `Scripts/` is outside where I may write: the allowlist is to be written
again (`Scripts/lint.sh --write-tolerance-allowlist`).

Open choices of step 6:
1. The flag carries across runs and hot starts, as the counter did; a reset in `run` is the other
   reading.
2. `residualChecks` counts calls, not the factorizations a failing check makes; it costs one
   addition a check.
3. The two lines in the primal loop are in this step, not in step 7, so that the kit of step 6
   stands by itself.

Not done by step 6: the primal loop still checks every 50 iterations (step 7).

## SPX-01.7: the primal loop: the engine's buffers, the same residual rule

Clock: 17:41:21 to green, pinned twice, the adapted tests and lint at 17:51:41: 620 s of wall
time, 385 s of them in the red run, whose build took 328 s under a load average of 900. Without
that run 235 s. The record re-read and run 17:51:41 to 17:52:26 (45 s). Whole targets and the
comparison after that (not counted); kit 18:05:52. Counted my way 4:40; from the first file to
green with every build it is 10:20, over the stop. Said first in the final message.

Tests, written first, red against a stub that declares the buffers and keeps the old rule
(`SPX-01.7-red.log`, 3 tests, 3 issues): `thePrimalLoopChecksTheResidualOnlyWhenACheckIsDue` (60
pivots made 2 checks and make 1, as 40 do), `thePrimalBreakpointBufferIsReused` (degen2, primal,
1,011 iterations, 567 in phase 1: capacity 0, then 895 at iteration 100, at the end and after a
second run), `theKernelScanFillsTheEnginesBuffers` (share2b with the honest kernel of
`KernelSeamTests` forced). Green: `SPX-01.7-green.log` (19 tests); the pinned test twice: the 26
hashes and counts of step 2.

The arrays the primal loop made in an iteration, by their lines in the base file
`SimplexEngine+Primal.swift`, and what they are now:
- 375, `var breakpoints: [Breakpoint] = []` in `phase1RatioTest`, at every iteration of phase 1
  (twice when the test looks again at small pivots): `primalBreakpoints`, room for 2m at the
  first test, emptied with its capacity kept. `phase1RatioTest` is `mutating` for it.
- 212, 222 and 224 in `scanForEntering`, at every scan by a candidate kernel (never without
  one): the eligibility codes, `Array(cost[0..<n])` or n zeros, and `Array(devex[0..<n])`:
  `scanEligibility`, `scanCosts`, `scanWeights`, n entries each, written in place.
Left as they are, and why:
- 414: `breakpoints.sort { $0.t < $1.t }` stays (no ratio-test change), and a sort allocates its
  scratch. Its ties are in the order of arrival, as the dual's were before step 1.
- 551, 589, 590 (`primalRay` and the ray check): once, at an unbounded conclusion.
- `residualIsAcceptable` (`SimplexEngine.swift`): two arrays of m at every residual check, for
  both loops.

The residual rule: the primal loop's branch on the 50 is deleted; `else if residualCheckDue`
remains. The counter `iterationsSinceResidualCheck` has no reader and is deleted: its
declaration and its seven writes (`refactorize` and `checkResidual` in `SimplexEngine.swift`;
Driver 861; Crossover 228; the pivot of the dual loop; the flip and the pivot of the primal
loop).

Residual checks on netlib (`SPX-01.7-checks-table.txt`): **82 after step 6, 60 after step 7** (96
before the group). 12 runs changed: the primal runs of adlittle, beaconfd, blend, degen2 (21 to
11), israel, kb2, sc105, scagr7, share2b, stocfor1, and the dual runs of blend and sc105.

Tests that wrote or read the counter, adapted with the old lines in comments:
- `DualPhaseOneTests.aThrowLeavesTheBoxesToTheConclusion`: the line that set the counter to 49
  is gone; the expectation (`counted == 1`) is as it was and holds.
- `HotStartTests+KeptFactors.aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors`:
  `waited + child.iterations < 50` is gone (it showed that the periodic check was not the one
  that took the planted failure); `child.iterations > 0` stays.
Record re-read:
- `HotStartTests+ReviewGaps5.theResidualCheckComesDueAcrossHotStarts(.primal)`: **the planted
  failing check is taken by iteration 203 on 97 carried updates, with 2 factorizations in that
  run; it was iteration 56 on no carried update, with 1.** Status optimal, objective and the
  279 iterations as before. The expectations are now `taken <= 203 + 7` for the primal and `90
  ..< 110` carried updates for both methods. The mutant the test named cannot be written any
  more. As in step 6, this is the row's consequence, not only a count.

Names (`*-names-after7.txt`): simplex **the 48 of before, the same list**. Optimizer **the 8 of
before**. Branch and bound 229: the 230 of before, less two names that read a clock
(`aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`, `aLimitOfTheCallerLeavesTheOldAnswer`),
plus `aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded` (red alone on the
base order too). `L6SafeguardTests` of the liveness target, outside the three: green.

Lint: as after step 6 (the note on the allowlist).

Open choices of step 7:
1. The three arrays of the kernel scan are pricing's inputs. I moved them (the values handed to
   the kernel are the same); leaving them is the other reading of "no pricing change".
2. Room for 2m breakpoints reserved at the first phase-1 ratio test, as n was in step 3.
3. The phase-1 ratio test still sorts. A heap there needs the order of equal steps made
   explicit first, as step 1 did for the dual.

## Findings

1. Bare failing test, in no kit: `DualLoopFindingTests.anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen`
   (`Tests/ZTronLPSimplexTests/DualLoopFindingTests.swift`; `SPX-01-finding-cutoff-red.log`):
   the dual loop answers `.cutoff` after 31 pivots with 0 residual checks. `.cutoff` has no
   check of its own, and after 8 conclusions of a call `.optimal` and `.infeasible` have none
   either (read, not tested). Before the group such an answer was at most 50 pivots from a
   check; now it is as far as the last factorization.
2. `NodeHotStartReviewTests.theObservedEngineIsTheSearchOfSimplexItself(.dual)` is intermittent
   on the base sources: red 3 times of 3 alone on the base (`after5-base-observed-3.txt`), green
   in the whole runs before and after step 7. It is a control ("the observer changes
   nothing") for the tests below it. No new test: it is its own.
3. `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds` is intermittent on the
   base sources: `Automatic()` answers optimal [1e12 + 1] for max x in [1e12, 1e12 + 100], 2
   times of 10 alone on the base (`after5-base-largebounds-10.txt`), 8 of 11 on the step-5
   sources under a lower load. The model has no row; the group adds to its path the entry of
   the dual loop only. Whether the group changes the rate was not measured under equal load.
4. `ReviewUNB01GroupTests.aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded`
   is a failing test that passes when the machine is slow: its 5 s limit ends the solve and the
   test returns. It was green in the whole run before step 1 for that reason.
5. The brief's premise that the sort by ratio alone is "not stable": measured stable on sizes
   2 to 2,000; ties were in the order of arrival.

## Not checked

- No release build: the 26 hashes are read in debug only.
- That an iteration allocates nothing was not measured (no allocation counter was run): the
  arrays above were found by reading the two loop files. Callees in other files were not read
  for arrays, except `residualIsAcceptable`.
- The kits were not applied to a fresh copy of the base one by one: each was snapped from a
  tree that compiled and was green.
- The pin is the dense LU with `.onKeptFactors`. Nothing here pins the sparse LU or
  `.afterRefactoring`, and "100 updates" is the dense LU's interval.
- No test shows a wrong answer from a drift between two factorizations, and none shows there is
  none.
