# PRB-01 (probing on binary columns), steps 1 to 6: the author's report

Author: Fable 5.2. Package: /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg.
Logs: /private/tmp/claude-501/s/642156962994/scratchpad/prb01/logs. Times are UTC, 2026-12-22.

## Before step 1 (no clock)

- Baseline of the Core target: `logs/core-before.log` (1065 tests, 121 issues, 18 known);
  failing names `logs/core-names-before.txt` (74). `PresolveMILPTests` 86 of 86
  (`logs/milp-before.log`), `PresolveTests` 257 of 257 (`logs/presolve-before.log`).
  Lint before: `logs/lint-before.txt` (8 lines, none in the group's files).
- A scratch test file, `Tests/ZTronLPCoreTests/ProbingScratchTests.swift`, written, run on
  the code as it was and removed again before step 1 (the copy was compared with `base`
  afterwards: no file differs). Its output is `authors/scratch/scratch-1.log`. What it read:
  the fingerprint of 1680 runs without `.probing` (hash 1706415927732343413, the number of
  the test `aRunWithoutProbingIsWhatItWasBeforeTheGroup`); that P8 merges on the model of
  the test of brief point 1 and that a propagator over the problem as given then fixes x at
  0 falsely; that the row's model of PRB-01.4 (`z − 2x ≤ 3`, z in [0, 10]) gets z ≤ 5 from
  the base propagation already (see the open choices); the model of Lean H7 (b).
- One `touch` of `Sources/ZTronLPCore/Constants.swift` (no byte changed) to time a rebuild.

## PRB-01.1 — clock 04:02:04 to 04:04:21 (2 min 17 s), kit `kits/PRB-01.1` (3 files)

- Red (`logs/PRB-01.1-red.log`, stub: `.probing` on the bit of `.doubletonEquations`,
  `probingOrder()` empty): 9 issues, 3 of 4 tests red. Green (`-green.log`): 4 of 4.
- **Green before the code, a confirmation:** `aRunWithoutProbingIsWhatItWasBeforeTheGroup`
  (its number was read on the code as it was, by the scratch test).
- Built: `Rules.probing = 1 << 16` (in neither `.all` nor `.milp`); `public struct Literal`
  (`column: Int32`, `complemented: Bool`, both `var`, a public initializer) in the rule's
  file; `PresolveWorkspace.probingOrder()` (active, integer, working bounds exactly 0 and 1;
  length = stored entries in active rows, counted afresh, not `columnCount`, which the
  duplicate-columns file says is not that number).
- `Presolve.Statistics`: the private `counts` keeps its 16 entries and grows by one at the
  first firing of a later bit; `fired` walks `counts.indices`. So the statistics of a run in
  which probing did not fire are stored and printed as before (the fingerprint of
  `ReviewMPR01ConfirmationTests.theDefaultPathsAreThoseOfBeforeTheGroupBitForBit` hashes
  `"\(statistics)"`: an array of 17 would have turned that test red). Synthesized `==`
  still compares the arrays: equal statistics have equal arrays, since an entry is added
  only with a count.
- After the kit: `PresolveMILPTests` 86 of 86, `PresolveTests` 257 of 257
  (`theRuleSetsAreConsistent` passes, unchanged), `swift build --build-tests` clean (0
  warnings), `ReviewMPR01ConfirmationTests` 7 of 7, lint as before.

## PRB-01.2 — clock 04:05:57 to 04:07:29 (1 min 32 s), kit `kits/PRB-01.2`

- Red (`logs/PRB-01.2-red.log`, stub: `fix` and return `.limit`, no undo): 21 issues, the 4
  new tests red. Green: 8 of 8.
- Built: `enum ProbeOutcome` (`.infeasible`, `.limit`, `.bounds([Bounds])`; `Bounds` is
  column, lower, upper, in the propagator's indices) and `Probing.probe(column:value:on:
  workLimit:)` in a namespace `enum Probing`: mark, fix, propagate, the columns of
  `trail[mark...]` each once in ascending column order (sorted, no set), undo. The probed
  column itself is in the list.
- Tests: `aProbeLeavesThePropagatorAsItWas` (the row's), and three more:
  `aProbeWithoutAPointSaysInfeasibleAndLeavesThePropagatorAsItWas`,
  `aProbeOutOfWorkSaysLimitAndLeavesThePropagatorAsItWas`,
  `aProbeReportsEachChangedColumnOnceInColumnOrder`.

## PRB-01.3 — clock 04:08:36 to 04:10:20 (1 min 44 s), kit `kits/PRB-01.3`

- Red (`logs/PRB-01.3-red.log`, stub: `conclude` answers state `.limit`, fixed at −1): 26
  issues, the 8 new tests red. Green: 16 of 16.
- Built: `struct ProbeConclusion` (`state`: `.consistent`, `.infeasible`, `.limit`;
  `fixedAt`) and `Probing.conclude(column:atZero:atOne:on:isInteger:workLimit:)`: both
  probes infeasible is `.infeasible` and writes nothing (H2); one infeasible fixes at the
  other value with `fix`, then `propagate` (H3), whose `.infeasible` is infeasibility and
  whose `.limit` leaves the column fixed and says stop; a `.limit` probe concludes nothing
  alone; `.infeasible` with `.limit` still fixes.
- **A guard the row does not name:** `conclude` concludes only on an integer column whose
  bounds in the propagator are exactly 0 and 1 (H7 (b), (c)); for any other column it
  returns with nothing concluded. That is why it takes `isInteger` (the propagator's own
  mask is private and `Propagation.swift` is not a file of the group).
- Tests: the row's two, and `aColumnInfeasibleAtZeroIsFixedAtOneAndPropagated`,
  `oneProbeInfeasibleAndTheOtherOutOfWorkStillFixes`,
  `aFixingWhosePropagationFindsNoPointIsInfeasibility`,
  `aFixingWhosePropagationRunsOutOfWorkStopsProbing`,
  `aProbeOutOfWorkConcludesNothingByItself`, `onlyABinaryColumnIsConcludedOn` (the models
  of H7 (b) and (c): both probes infeasible, a point exists, nothing is concluded).

## PRB-01.4 — clock 04:11:31 to 04:12:21 (50 s), kit `kits/PRB-01.4`

- Red (`logs/PRB-01.4-red.log`; the stub is wrong on purpose, it takes the bounds of one
  probe as if they were the hull, so that the tests that ask for nothing are seen red too):
  14 issues, 5 of the 6 new tests red. Green: 22 of 22.
- **Green before the code, a confirmation:** `aHullThatIsNoTighterIsNotWritten` (the
  outcomes of `hull_loosening_counterexample` made by hand; `setBounds` intersects, so even
  the stub cannot loosen).
- Built: in `conclude`, for two probes that both ended with bounds, one walk over the two
  ascending lists; for a column in both, the probed one excepted, each side of
  `[min(l⁰, l¹), max(u⁰, u¹)]` goes through `accepted(new:old:range:integer:lowerSide:)`
  and only a side it returned is given to `setBounds` (a refused side is given as ∓∞);
  `hullSides` counts the sides that moved; then `propagate`, with the three ends of step 3.
- **The row's letter does not hold (open choice 1):** on `z − 2x ≤ 3`, z in [0, 10], the
  bound z ≤ 5 is found by the base propagation the note of the group asks for before the
  first mark (it is M1's bound over x ≤ 1); the probe x = 1 then changes nothing on z and
  the hull has nothing to add. `theHullOfTwoBranchesTightensAThirdColumn` asserts that (z ≤
  5 after probing, 0 hull sides) and, on the model with `z + 6x ≤ 10` beside it, the hull
  z ≤ 4 against the base's 5 (integer z exactly; continuous z within its allowance).
- Other tests: `aColumnChangedInOneProbeOnlyKeepsItsBounds`,
  `aProbeOutOfWorkContributesNothingToTheHull`, `theHullTakesBothSidesOfAColumn`,
  `aHullWhosePropagationFindsNoPointIsInfeasibility` (outcomes made by hand).

## PRB-01.5 — clock 04:13:22 to 04:15:03 (1 min 41 s), kit `kits/PRB-01.5` (4 files)

- Red (`logs/PRB-01.5-red.log`; the stub is wrong on purpose: an edge for every column an
  outcome fixes, never complemented): 9 issues, the 5 new tests red. Green: 27 of 27 (the
  green log is of the second green run, see below).
- Built: `ProbeConclusion.edges: [(Literal, Literal)]` (the probed column's literal first,
  the probe at 1 before the probe at 0, ascending partner), filled by `conclude` when
  neither probe was infeasible: a partner that is binary in the base as the hulls left it
  (integer, bounds exactly 0 and 1) and that the probe fixed at 0 or 1 (H5). No edge after
  a fixing, none to a column a hull fixed, none from a `.limit` probe. The workspace's
  `probingEdges: [(Literal, Literal)]` (in `PresolveWorkspace.swift`), empty until step 6
  fills it.
- **Inside the clock, after the first green:** the workspace's `probingEdges` was missing
  from the first green run (04:14:06); added with one expectation, second green 04:15:02.
- Tests: `implicationsBecomeEdges` (the row's three and the fourth of the table),
  `noEdgeGoesToAColumnThatIsNotBinary`, `noEdgeGoesToAColumnTheHullFixed`,
  `aProbeOutOfWorkGivesNoEdgeAndTheOtherProbeKeepsIts`, `aColumnThatIsFixedGivesNoEdge`.

## PRB-01.6 — clock 04:19:38 to 04:22:17 (2 min 39 s), kit `kits/PRB-01.6` (6 files)

- Before the clock: a second scratch test file (written, run, removed; output
  `authors/scratch/scratch-2.log`) read the model of brief point 9 without probing, the
  model `x + y ≥ 3` under rules of v0.1 with the bit (P1's gate), and the 60 mixed models.
- Red (`logs/PRB-01.6-red.log`, stub: the constant at 0, the workspace's factor, nothing
  wired): 58 issues, 8 of the 9 new tests red. Green: 36 of 36.
- **Green before the code, a confirmation:**
  `aProbeThatMeetsACrossingInsideTheToleranceConcludesNothing` (brief point 9; see below).
- Built:
  - `CoreConstants.probingWorkFactor = 50` (`Constants.swift`); the workspace's stored
    `probingWorkFactor` (the knob of the tests) beside `probingEdges`.
  - `PresolveWorkspace.probeAll() -> String?` (the reason when infeasible): mode
    `.reduceMILP` with the bit, else nothing. **It stands on `assemble().reduced`** with
    `columnOrigin` as the map back (brief point 1): the workspace's own assembling. Base
    propagated to `.consistent`; base `.limit`: no probing; base `.infeasible`: the run is
    infeasible with a reason that names the row, which is what M1's reading `.row` does
    (`boundTighteningByTheRowsAllowance`). Per column of `probingOrder()` still binary in
    the propagator: probe at 1, probe at 0, `conclude`, each with the work left. Stops when
    `work` has reached factor × nnz, or on a conclusion's `.limit`.
  - Write-back: the columns of the trail above the base height, each once: the working
    bounds take the propagator's where tighter (`setBounds`, no step); a column crossed
    inside the tolerance is skipped. Edges to `probingEdges` in workspace indices.
  - Counting: one firing of `.probing` per conclusion (a fixing, a hull side taken in the
    propagator, an edge); `boundsTightened` grows by the working bounds replaced (with the
    first firing's `record`).
  - `runPasses`: the loop is `while true` with the old condition as its first test; when
    it ends and the bit is set, `stop` is asked, `probeAll()` runs once, and when
    `boundsTightened` grew one more pass runs and is the last. Without the bit the loop is
    the old one.
  - `PresolveRules+Activity.swift`, `activityTestRuns`: the bit is not counted as a rule
    beyond v0.1 (open choice 5).
- Tests: the row's `aPlantedImpliedFixingIsFound` and `probingStopsAtItsWorkLimit` (67
  models × 2 rule sets with the factor 0, whole result equal);
  `whatProbingConcludedBeforeItsLimitStays` (two planted blocks, factors 0 to 50: columns
  fixed 0, 0, 1, 1, 1, 1, 1, 2, …, 2; sound at each stop by the brute-force oracle);
  `probingStandsOnTheWorkingProblemAndNotOnTheProblemAsGiven` (brief point 1: P8 fires; a
  propagator over the given problem fixes x at 0 and calls x = 1 infeasible; probing leaves
  x, fixes p, and the optimum −13 at x = 1 comes back);
  `aHullReachesTheWorkingBoundsAndTheBasePropagationDoesNot`;
  `edgesCollectInTheWorkspaceInItsColumnIndices` (also: the same run twice is the same);
  `inModesBoundsOnlyAndFullTheBitDoesNothing` (67 models × 2 modes × 3 rule sets);
  `infeasibilityFoundByProbingEndsThePresolve`;
  `aProbeThatMeetsACrossingInsideTheToleranceConcludesNothing`.
- **Brief point 9, measured.** Model of item 58 (g) with a binary b:
  `min −x1 + y + z − 5b`, R1 `x0 + y − (1 + 5e-8)·b ≥ 0`. The pass loop leaves y, b and
  `y − (1 + 5e-8)·b ≥ −1`. The probe b = 1 reads y ≥ 5e-8 less the allowance (y in
  [−5.0007e-8, 0]): no crossing for the propagator, nothing concluded. With and without
  `.probing` the result is the same, whole; each expanded optimum (oracle at 1e-9) is
  (1, 1, −1, 1, 0), objective −1, the optimum in exact arithmetic. The point within the
  tolerance, b = 1 at −5, is on both reduced problems alike. So on this model probing adds
  no loss; the test is green and stands in `ProbingTests`.
- After the kit: `PresolveMILPTests` 86 of 86, `PresolveTests` 257 of 257
  (`theRuleSetsAreConsistent` passes), the Core target 1101 tests, 121 issues, the same 74
  failing names (`logs/core-after-01.6.log`, `core-names-after-01.6.txt`), lint as before, 0
  warnings in every green build log.

## Open choices (each built in its nearest safe reading; the other reading named)

1. **Row PRB-01.4's example is not the hull's.** `z − 2x ≤ 3`, z in [0, 10]: z ≤ 5 comes
   from the base propagation; the hull adds nothing. Built: base first (the group's note),
   the test asserts both that and a model where the hull tightens. Other reading: no base
   propagation, which the note of PRP-02's review rules out.
2. **What the base propagation tightens is not written back**, only the trail above the
   base (conclusions and what follows from them). Other reading: write everything and
   count it in `boundsTightened` (simpler; then with nothing concluded the run already
   differs from the run without the rule).
3. **Continuous columns are written back too** (a hull on a continuous column, and what
   follows by propagation, with the row's allowance on it). M1's reading `.row` writes
   integer columns only, for a measured reason (a second face next to the row; search gave
   up on 3 and 8 of 300 models). In mode `.reduceMILP` M1's reading `.column` writes
   continuous bounds anyway. Other reading: integer columns only.
4. **Firings:** one per conclusion, edges included (so `usedRulesBeyondV01` is set by an
   edge alone); the same implication found from both columns is two edges, (x, y) and
   (y, x). Other reading: fixings and hull sides only.
5. **P1's gate.** `activityTestRuns` does not count `.probing`. Without that, a rule set
   inside v0.1 plus the bit switches P1's test on in every mode (measured before the
   step: `x + y ≥ 3` over binaries is `.reduced` under `.v01` and infeasible under `.v01`
   with the bit, in all three modes; on the red run, where nothing but the gate could
   differ, the mode test had 32 issues). Other reading: leave the gate; then "the bit does
   nothing in `.boundsOnly` and `.full`" and "factor 0 equals the run without the rule"
   hold only for rule sets that go beyond v0.1 already. A file the rows do not name.
6. **The work factor's knob** is a stored property of the workspace, set through
   `@testable`; no option. The limit is "reached" (`work >= factor·nnz`), so the factor 0
   runs nothing, not even the base propagation.
7. **"One more pass" is exactly one**, also beyond `maxPasses` (0 passes and the bit still
   gives one pass when probing replaced a bound), and only when probing replaced a bound.
   Other reading: continue the loop to its fixed point within `maxPasses`.
8. **`stop` is asked before probing and before the pass after it, not inside.** Probing
   can do 50 sweeps of the nonzeros between two questions; the doc comment of
   `Presolve.run(…stop:)` still says "about three sweeps" (not edited: Presolve.swift's
   step was closed). Other reading: `probeAll(stop:)` asking per column.
9. **`conclude` takes `isInteger` and concludes on a binary column only** (H7 (b), (c)); a
   guard and a parameter the rows do not name.
10. **`Statistics.counts`** grows at the first firing of bit 16 instead of holding 17
    entries (keeps the printed statistics, and an older fingerprint test, as they were).
11. Base `.infeasible` ends the run (as M1's reading `.row`). Other reading: no probing,
    and the engine decides. See the finding.

## Findings

- **`ProbingFindingTests.probingDoesNotCallInfeasibleWhatTheRunWithoutItHandsOn`** (file
  `Tests/ZTronLPCoreTests/ProbingFindingTests.swift`, written after kit 6, **in no kit**;
  red output `logs/finding-1-red.log`). `0.1·c + x + y ≥ 3e9 + 2 + 1e-5`, c fixed at 3e10,
  x and y binary, rules `[.fixedColumns]`. The row is missed by 1.0e-5 at (3e10, 1, 1),
  where the incumbent rule's allowance on the model as given is about 6.7e-3. The
  fixed-column rule leaves `x + y ≥ 2.0000100136`; without `.probing` the run is
  `.reduced`; with it the base propagation says infeasible. Cause: the propagator's
  promise is about the problem it stands on, and on the working problem the substituted
  column's magnitude is gone from the row's allowance. The loss is the substitution's (an
  engine held to 1e-7 on that reduced problem finds no point either); probing is where the
  presolve itself says it. The same holds for a probe's `.infeasible`. Not repaired.

## Names against before

Core target after step 6: the same 74 names as before. With the finding's file: 75, the
one more being `probingDoesNotCallInfeasibleWhatTheRunWithoutItHandsOn()`
(`logs/core-final.log`: 1102 tests, 122 issues).

## Not checked

- No release build; no test target other than Core was run (`swift build --build-tests`
  builds them all, clean); no MIPLIB or other corpus model; no mutant; no review.
- `Probing.lean` itself was not read, only its report (`lean/REPORT.md`).
- The cost of `assemble()` and of a new propagator on a large problem, once per run of the
  passes; the memory of a trail that is never cut below the base (§13.17 item 53 (b)).
- The 60 seeded mixed models leave 4 binary columns after the passes in all: they say
  little about probing itself. PRB-01.7 is the property test and is another author's.
- Probing after a restart (§8.11); the hand-over of `probingEdges` out of the workspace
  (PRB-02): `Presolve` does not carry them.
- Whether a row whose columns were substituted (large `rowShift`) makes a probe
  `.infeasible` on a healthy model more often than the one finding shows.
- A second run of `Presolve.run` (implied-free promise broken) with the bit: not tested.

## Files changed against `base`

`Sources/ZTronLPCore/Constants.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`,
`…/PresolveRules+Activity.swift`, `…/PresolveRules+Probing.swift` (new, 437 lines),
`…/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/ProbingTests.swift` (new, 36 tests),
`Tests/ZTronLPCoreTests/ProbingFindingTests.swift` (new, 1 test, in no kit).
