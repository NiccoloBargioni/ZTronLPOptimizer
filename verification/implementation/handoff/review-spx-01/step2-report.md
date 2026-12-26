# Review of step SPX-01.2 (the pivot sequence on 13 netlib instances is pinned)

Reviewer: claude-opus-5-6. 2026-12-22. Tree: `step2/tree` (debug only; no release build). Logs:
`review.log` (my tests), `group1.log` to `group3.log` (the group's suite, three processes),
`probe/measure1.log`, `probe/measure2.log`, `probe/group-mut*.log` (counters and mutants).

**Verdict: the step does what its row asks. 0 critical, 0 high, 1 medium, 3 low.** The 26 literals
pin the tie order against a reversal (7 of the 9 dual-loop runs move) and pin nothing between
"lower column" and "order of arrival".

## What the 26 literals pin (RAN, counters in an instrumented build; all 26 hashes unchanged by it)

13 runs of `.primal` and 9 of the dual loop: 22 sequences. In every run pivots = iterations.

| `.dual` run | pivots in the dual loop (of them in phase 1) | tests with equal ratios | tests a tie decides | long steps (2 flips or more) | Harris picks among several | of these, equal magnitude |
|---|---|---|---|---|---|---|
| adlittle | 71 (18) | 20 | 3 | 15 (10) | 13 | 3 |
| afiro | 20 (12) | 9 | 6 | 2 (1) | 8 | 5 |
| beaconfd | 106 (0) | 14 | 4 | 0 | 7 | 4 |
| degen2 | 609 (118) | 272 | **0** | 99 (71) | 30 | 0 |
| israel | 128 (12) | 90 | 18 | 8 (5) | 40 | 22 |
| kb2 | 57 (0) | 28 | 7 | 2 (0) | 26 | 5 |
| scagr7 | 167 (44) | 14 | **0** | 27 (13) | 0 | 0 |
| share2b | 111 (22) | 34 | 6 | 8 (3) | 33 | 1 |
| stocfor1 | 150 (130) | 55 | 46 | 90 (46) | 37 | 4 |
| blend, sc105, sc50a, sc50b | **0**: 88, 99, 49, 49 primal pivots | - | - | - | - | - |
| all | 1,419 (356) | 536 | 90 | 251 (149) | 194 | 44 |

"A tie decides": the entering column or the set of flipped columns is another when equal ratios go
by the higher column. The 13 `.primal` runs make 2,101 pivots, all in the primal loop; 923 of their
phase-1 ratio tests have equal steps.

**What the known result means for the pin.** The order before step 1 (ratio, then arrival) gives the
same 26 hashes because the two orders never decide differently here: in 5 of the 1,419 tests
(beaconfd 1, degen2 3, kb2 1) equal ratios arrive out of column order, and in 0 of the 1,419 does that
change the entering column or the flips. So "the pin holds" proves that a later step did not reverse
or drop the tie rule on these runs; it does not prove (ratio, column) against (ratio, arrival). The
two direct tests of step 1 do that. The largest run, degen2, says nothing about ties at all.

## Findings

**Medium 1. Two docs say that every option that chooses a pivot is named; two are not.**
`DualLoopTests.swift`, doc of `strategy` ("Everything that chooses a pivot is named, so that a later
default cannot move a sequence that is pinned"), repeated in the doc of `pins` ("What chooses the
pivots is named in `strategy`"). `tolerances` and `rebuildSolveErrorTolerance` are left to their
defaults. RAN: `dropZero` 1e-12 in place of 1e-14 moves 5 literals (adlittle, degen2, israel dual;
degen2, israel primal); a solve-error tolerance of -1 (keep no factors) moves 3 (adlittle, degen2,
israel dual). A primal tolerance of 1e-6, a dual one of 1e-6 or 1e-8, a pivot tolerance of 1e-9 and
a Harris tolerance of 1e-7 move none.
Test: `theStrategyOfThePinsNamesEveryOptionThatChoosesAPivot` (red, 2 cases; reads the source);
the measurement: `theOptionsLeftToTheirDefaultsChoosePivotsOfThePinnedRuns` (green).
Repair: pass both with literal values in `strategy`.

**Low 2. Four literals named `.dual` never enter the dual loop.** blend, sc105, sc50a, sc50b: the
all-logical basis violates no bound and has a reduced cost of the wrong sign, so
`runDualFromAnyStart` (`SimplexEngine+Driver.swift` 1291) returns `runPrimal` before the first pivot.
The doc's "the two methods make the same pivots" is true and reads as an agreement of two loops; it is
one loop run twice. The author's report left this open ("which loop made those pivots was not looked
at"); its "at least 9 of 13" is exactly 9. Low, because the other nine cover the loop. RAN.
Test: `everyRunPinnedAsDualEntersTheDualLoop` (red on 4 of 13).
Repair: say it in the doc; for four more dual sequences, start those LPs from a dual feasible basis.

**Low 3. The literals are one machine's rounding, and the doc does not say so.** The dense LU is
Accelerate's `dgetrf`/`dgetrs`, the weights go through vDSP. RAN: one unit in the last place on half
the entries of each entering column moves 23 of the 26 literals (two noise patterns, 23 each). I have
one machine (Apple M3), so whether another processor or system changes those bits is not measured.
If one does, the test goes red with no defect in the loop.
Test: `theDocOfThePinsSaysThatTheyAreOneMachinesRounding` (red; reads the source); the measurement:
`aLastBitMovesThePins` (green).
Repair: name the machine, the system and Accelerate in the doc of `pins`, and what to do on a mismatch
elsewhere (read the 26 again on the commit before the change).

**Low 4. A fold skipped on a refused update passes the group's suite.** None of the 26 runs meets a
refused update, and no other test does. RAN: with that mutant all 7 tests of `DualLoopTests` pass.
Closed by the green test `aRefusedUpdateIsFoldedToo`; no red test, the code is right.

## Mutants (RAN; literals that move, of 26)

| mutant | moves |
|---|---|
| column tie reversed in the sort only | 6: adlittle, afiro, israel, kb2, share2b, stocfor1 (dual) |
| column tie reversed in the comparator (sort and Harris) | 7: those and beaconfd; 3 tests of step 1 red too |
| Harris: equal magnitude, larger ratio first | 3: adlittle, israel, stocfor1 |
| Harris: equal magnitude and ratio, higher column | 7 |
| Harris: equal magnitude, lower column whatever the ratio | 3: adlittle, israel, stocfor1 |
| Harris: the last of equals in the order walked | 7 |
| the whole order before step 1 | **0** (known) |
| no fold when the update is refused | **0** (finding 4) |
| fold without the leaving column | 26 (the suite of step 1 alone let it through; the pins do not) |
| no long step | 8 (all dual-loop runs but beaconfd) |
| no Harris pass (first remaining breakpoint) | 8 (all but scagr7) |
| flipped columns applied in reverse order | 0 (not a change of a pivot: rounding only) |
| primal phase 1, equal steps walked backwards | 4 |
| primal phase 2, the last of equal magnitudes | 9 |

## Found sound

- The literals and all 78 counts in the comments equal the runs, and the author's
  `SPX-01.1-hashes-after.txt`, which equals `-before.txt`.
- Repeats: three processes of the group's suite, one with `VECLIB_MAXIMUM_THREADS=1` and one with
  fixed hashing, print the same 26 lines; in one process with runs beside each other
  `thePinsRepeatWithinOneProcess`.
- Environment: `traced` leaves the threads at the processor count, but `makeEngine` gives no
  concurrency budget, so "one thread" is true in effect; 1, 2 and 16 threads move none of the 26
  (`theThreadCountDoesNotMoveThePins`, three instances). No candidate kernel is attached. No clock:
  the gate has no deadline. The scaling default is named, and so is the conclusion.
- Status and objective are separate expectations; a missing reference value fails.
- `reversedTiesMoveSevenOfTheNineDualPins`: a transcription of the dual run in test code gives the nine
  pinned hashes, seven others with ties reversed, and none with ties by arrival.

## What the pin does not cover (not findings; the test claims none of it)

- Bound flips are not in the hash. Paths no pinned run meets (0 times in 26): Bland's rule, a row set
  aside (what step 3 rewrites), a fragile pivot, a pivot below 1e-7, a failed residual check (what steps
  6 and 7 reschedule), a refused update, a cost shift, any perturbation, a basis repair, the ±1e6
  boxes, a clean-up, a pivot in the refinement pass, a primal bound flip. Bland's rule, the row set
  aside, the fragile pivot and the pivot below 1e-7 were counted in the dual loop only.
- Hot starts, cutoffs, unscaled problems, other pricings, the sparse factorizations,
  `.afterRefactoring` (would move 3), `.automatic` perturbation (would move 4; `.off` moves none).

## The test file

`tree/Tests/ZTronLPSimplexTests/ReviewSPX01Step2Tests.swift`: 11 tests, 6.7 s. 3 finding tests red
(7 failing cases), 8 confirmation tests green. READ: the engine and test names I looked up exist in
`kits/SPX-01.7`; not compiled there. The replay leaves out the check every 50 iterations, so step 6
does not touch it.

Sources restored: the three files `cmp` equal to `scratch/`, the probe file removed from the tree (kept
in `probe/`). No background job left.

## Not checked

Release; another machine or system; the sparse factorizations; step 7's state. A slip of mine: one
`git status --short` ran in the owner's checkout, which the brief does not allow; I edited nothing there.
