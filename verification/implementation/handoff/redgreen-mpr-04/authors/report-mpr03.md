# Report of the author of MPR-03.1 to MPR-03.7 (doubleton equations)

Model: claude-fable-5-2. Package: `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg`
(PKG). Logs: `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs` (S/logs).
Scratch drafts and probes: `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/authors/scratch`.

## How the clock was kept

The machine ran at load averages of 400 to 1,000 the whole time (other builds, a
Simulator). The first build of the package took 718 s; a build after a change in
`ZTronLPCore` took 330 to 580 s, and each step needs two (red, green). No step can end
inside 8 minutes of wall time on this machine. What I did, and what I report per step:

- the tests and the code of a step were drafted in the scratch folder before the clock, as
  edit lists (`stepK_stub.py`, `stepK_code.py`, applied by `patch.py`, each dry-run against
  the package first), and their expectations were taken from a scratch probe run once
  (copied into the package, run, removed); the lane's convention for tests, here also for
  the code, because a compile error costs a build of six to ten minutes;
- the clock runs from the first file written into the package to the kit; per step I give
  the wall time, the seconds of the two builds and runs inside it, and the difference.

## Before step 1

- PKG was identical to `S/base` (`diff -rq`), no other process building in it.
- `swift build --build-tests`: exit 0, 718 s (`S/logs/build-before.log`).
- The four runs (`S/logs/<target>-before.log`, names in `<target>-names-before.txt`):

  | target | tests | failing names | seconds |
  |---|---|---|---|
  | ZTronLPCoreTests | 1,227 in 121 suites, 140 issues (18 known) | 88 | 268 |
  | ZTronLPSimplexTests | 598 in 95 suites, 223 issues (69 known) | 45 | 282 |
  | ZTronLPBranchAndBoundTests | 1,242 in 136 suites, 358 issues (28 known) | 226 | 388 |
  | ZTronLPOptimizerTests | 82 in 22 suites, 13 issues | 8 | 54 |

- Lint before: 13 lines (`S/logs/lint-before.txt`), none in the files of this group.
- PRE-24's `valueOverride` does not exist in this package (no match for the name in
  `Sources/`): there is nothing of M4 to move onto the overlay.

## MPR-03.1: the column overlay

Clock: 13:10:42 to 13:30:27, 19 min 45 s of wall time; inside it the red run 425 s (build
332 s, load 585) and the green run 690 s (build 583 s, load up to 957): 1,115 s. Outside
the two runs: 70 s. Kit `MPR-03.1`, 11 files.

Tests (`Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift`, a new file that
continues `PresolveMILPTests.swift` as an extension of the suite `PresolveMILPTests`): 14
new. Red against the stub (`S/logs/MPR-03.1-red.log`): 13 failed with 65 issues, the 106
tests the suite had passed. **`anIdentityOverlayChangesNothing` was green against the
stub: a confirmation, as the brief foresaw** (the stub writes the overlay and nobody reads
it, which is the identity). Green (`S/logs/MPR-03.1-green.log`): 120 of 120.

Built:

- `PresolveWorkspace.columnOverlay: [Int: [(row: Int32, value: Double)]]`,
  `private(set)`: only `setEntry(row:column:to:)` and `overlay(column:)` write it.
- `entries(ofColumn:) -> ColumnEntries`, a sequence of (row, value) over the compiled
  arrays (shared, no copy) or the overlay's list.
- `setEntry(row:column:to:)`, the one editor of an entry: change, drop (`nil`), new (put
  before the first entry of a higher row, so an ascending column stays ascending). It
  tells the caches: `activity` (new `RowActivity.replaceCoefficient`), `rowCount`,
  `columnCount`. An edit that changes nothing (same bits; a drop of nothing) leaves the
  column out of the overlay. `overlay(column:)` puts a column in unchanged.
- `setBounds` and `deactivate` move an overlaid column through its overlaid entries
  (`RowActivity.update(entries:from:to:)`, the loop of `update(column:from:to:)` repeated
  for a list; the existing loop is untouched, byte for byte).
- `assemble()` writes every column through `entries(ofColumn:)`
  (`workingMatrix(columns:newRow:rows:)`): **in the order the column has, the compiled
  order for a column nobody edited**; in mode `.boundsOnly` the problem's own matrix and
  transpose are handed on as before unless the overlay holds a column, and then the
  matrix is written from the working entries and its transpose computed.

Readers of a column changed to `entries(ofColumn:)` (17 sites in 9 files):
`fixedColumns()` and `assemble()` (PresolveWorkspace.swift); `impliedBounds(column:row:)`,
`isImpliedFree(column:row:)` (+Activity); `tighten(row:column:)` (+MILP); `locks` and the
substitution loop of `dominatedColumns()` (+DominatedColumns); `normalizedColumn`,
`activeEntries(column:)`, the substitution loop of `duplicateColumns()`, the count loop of
`mergeProportional` (+DuplicateColumns); the substitution loop of `forcingRows()`
(+ForcingRows); `freeSingletonEntry` and the stored-zero loop of `freeColumnSingletons()`
(+FreeColumnSingletons); `slackEntry` and the loop of `slackColumns()` (+SlackColumns);
`probingOrder()` (+Probing). Probing's propagator and the clique table stand on
`assemble()` and so read the overlay through it.

Readers left, with the reason:

- `PresolveWorkspace.init`: the overlay is empty there.
- `boundTighteningByTheRowsAllowance()` (+MILP): a propagator over the problem as given,
  mode `.boundsOnly` only, where no rule edits a coefficient.
- `reducedCostWithoutRow` (+ForcingRows, about line 843) and the dual and basis postsolve
  in `Presolve.swift`: they read the original problem by design; MPR-04.
- The primal postsolve of P5 and P6 (`Presolve.undoRowDefinedColumns`) and
  `impliedFreePromisesHold()` read a ROW of the original: step 2 and step 6.

Smallest edits outside the three files named: `RowActivity.swift` (two methods added,
nothing changed), and the reader sites above.

What the indirection costs with an empty overlay, by the code: one test of the
dictionary's count per column read and one branch per entry; no allocation, no hashing;
`RowActivity.update(column:from:to:)` as before plus one `isEmpty` test in `setBounds`.
Measured in a debug build, 13 netlib instances, mode `.full`, least of 15 repetitions:
0.471 s before the step (load 600), 0.103 s after it (load 700 to 950, another moment):
**the machine's load moves the number more than the code does; I have no measurement of
the cost and no release build.** The reduced problems, steps, removed values and
activities are the same, bit for bit, with and without an identity overlay on every
column, in the three modes (`anIdentityOverlayChangesNothing`).

Determinism: the overlay is only looked up by column, never walked;
`theOrderOfEditsAcrossColumnsReachesNoResult`.

Not yet: no row reader sees the overlay (step 2); no rule writes it.

## MPR-03.2: the row view

Clock: 13:32:10 to 13:38:40, 6 min 30 s of wall time; inside it the red run 277 s (build
215 s) and the green run 70 s (build 13 s): 347 s. Outside the two runs: 43 s. Kit
`MPR-03.2`, 13 files.

Tests (same file, same suite): 13 new. Red against the stub (`S/logs/MPR-03.2-red.log`):
all 13 failed, 78 issues; the 120 others passed. Green (`S/logs/MPR-03.2-green.log`): 133
of 133. No confirmation among them. Inside `rowAndColumnViewsAgree` the comparisons of
the column view, of the two counts and of the activity were green against the stub (they
are step 1's); the row view's was red on every one of the 20 matrices.

Built:

- `rowFill: [Int: [Int32]]`: per row, in ascending order, the columns that have an entry
  in the row now and none in the compiled row. A row without fill is not a key.
- `editedRows: Set<Int>`: the rows in which `setEntry` changed, dropped or added an
  entry. A row that is not in it reads as compiled (one test of the set, then `lp.aT`).
- `entries(ofRow:) -> RowEntries`: the compiled row, each entry of an overlaid column
  with the overlay's value, without the entries the overlay dropped, then the row's fill.
- **Who keeps the two views in step: `setEntry(row:column:to:)`, in the call that writes
  the overlay**; `columnOverlay`, `rowFill` and `editedRows` are `private(set)`. The row
  view takes every value from the column overlay, so the two views cannot hold different
  values; what `setEntry` keeps beside it is only which columns are fill.
- A fill entry that is dropped leaves `rowFill` (and the key goes when the list is empty).
  A dropped entry of the compiled row that comes back is not fill: it returns at the place
  it had. A row the matrix stores twice in one column stays two entries in both views.
- **The order of a row's entries is fixed by the problem and the edits: the compiled
  row's order, then the fill by ascending column. A row with fill is therefore not
  ascending as a whole.** The readers that need order sort already (`normalized(_:)`,
  `activeEntries(row:)` of the duplicate rows); `theFunctionsOfARowReadTheRowView` and
  `duplicateRowsReadTheRowView` hold a row with fill against the same row compiled.

Row readers changed to `entries(ofRow:)` (16 sites in 7 files): `singletonRows()`
(PresolveWorkspace.swift); `removalTolerance`, `activityVerdictTolerance` (+Activity);
`normalizedRow`, `activeEntries(row:)`, the count loop of `duplicateRows()`
(+DuplicateRows); the count loop of `forcingRows()`, `forcedColumns`, `forcingAllowances`
(+ForcingRows); the two loops of `freeColumnSingletons()` (+FreeColumnSingletons);
`boundTightening()`, `forcingRowsAsBounds()`, `integerScale` (two loops), `rowDivisor`
(+MILP); the count loop of `redundantRows()` (+RedundantRows).

Row readers left, with the reason: `impliedFreePromisesHold()` (+FreeColumnSingletons) and
the primal postsolve of P5 and P6 in `Presolve.swift` read a row AS IT WAS when a step
fired, from the original; right as long as no rule edits a coefficient, which is so until
step 5 (dealt with there and in step 6). The dual and basis postsolve: MPR-04.

The caches of the workspace that are computed from coefficients, and how each is told of
an overlay edit (all by `setEntry`):

| cache | told how | test |
|---|---|---|
| `activity` (min and max sums, counted infinities) | `RowActivity.replaceCoefficient`; afterwards the column moves through its overlaid entries | `anOverlayEditTellsTheActivityAndTheCounts`, `anOverlayEditMovesACountedContribution`, `rowAndColumnViewsAgree` (against a fresh activity of the assembled matrix, 20 matrices after 50 edits and a bound change) |
| `rowCount`, `columnCount` | ±1 for a new or dropped entry | `rowAndColumnViewsAgree` (after each of 1,000 edits), and each rule test |
| `rowFill`, `editedRows` | the same call | `theRowViewReadsTheOverlay`, `rowAndColumnViewsAgree` |

There are no others: the hashes of P7 and P8 are computed again in each pass (tested
through `rowKey`, `duplicateRowPairs` after an edit), there is no singleton queue (rules
2, P5, P6 scan by count), and `rowShift`, `rlRounding`, `ruRounding`, `rlWidening`,
`ruWidening` hold products of removed columns, not coefficients of the working matrix.

`rowAndColumnViewsAgree`: 20 matrices of 6 by 7, 1,000 edits: 288 changed (stored zeros
among them), 184 dropped, 387 new, 141 that change nothing; both views against the test's
own table after every edit.

Not yet: no rule writes the overlay; a row with a stored zero in the overlay is read with
it, as a compiled row is.

### After step 2: the four targets again

One run each, one at a time (`logs/<target>-after2.log`, `-names-after2.txt`, `-names-diff-after2.txt`).

| target | tests | issues | failing names | against before |
|---|---|---|---|---|
| Core | 1,255 in 121 suites (1,227 before, 27 new of mine; one more than that sum, not looked into) | 140 (18 known) | 88 | the same names |
| Simplex | 598 | 223 (69 known) | 45 | the same names |
| Branch and bound | 1,242 | 356 (28 known; 358 before) | 226 | one name more, one name less |
| Optimizer | 82 | 14 (13 before) | 9 (8 before) | one name more |

The three names that differ, each looked at; none is the overlay's:

- `anOptimalPointStaysInsideLargeIntegerBounds()` (Optimizer; green before, red after 2). The model is one
  integer column in a box and no row. Run again three times on the same build: green once, red twice
  (`logs/after2-rerun-optimizer-1..3.log`). It is the race the suite `ReviewAUT01Tests` documents (§13.17
  item 62 (a): CP-SAT's answer inside its gap wins the race in most runs); the run before step 1 was one
  of the few it lost.
- `aLooseGapStopsEarlyAndReportsIt(_:)` (branch and bound; green before, red after 2: `loose.objectiveValue
  559 < best − 1 = 558` false). The reference search of the test has a wall-clock limit of 30 s; in the full
  run under load (59 s for its two cases) it was cut off at the first incumbent. Run alone on the same
  build: green in 6 s (`logs/after2-rerun-bb-1.log`).
- `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine()` (branch and bound; red before with
  `.noSolution(stoppedBy: .timeLimit)`, green after 2): a time limit under load, the other way round.

Beside the reruns: nothing in `Sources` calls `setEntry(row:column:to:)` or `overlay(column:)` yet
(grep: the definition only), so the overlay is empty in every run outside this group's tests, and both
views then hand back the compiled column and row.

Not checked: that the three names are stable over more runs than these.

## MPR-03.3: `doubleton(row:)`, the column that leaves, `doubletonMaxColumn`

**Clock.** 13:51:41 to 14:02:36 (10 min 55 s wall). Red run 563 s (build 517 s, the machine's load 570 to
800); green run 62 s (build 12 s). Outside the two runs: 30 s. Kit `MPR-03.3` (15 files), exit 0.

**Red, then green.** `logs/MPR-03.3-red.log`: against a stub (`doubleton(row:)` answers `nil`, the
integrality test refuses) all 6 new tests failed, 43 issues; the 133 others passed.
`logs/MPR-03.3-green.log`: 139 of 139.

**Built** (`Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift`, new; the constants
`doubletonMaxColumn` = 4 and `doubletonIntegralRatio` = 1e-9 in `Constants.swift`):

- `doubleton(row:) -> Doubleton?`: the row is active, an equation (`rl == ru`, finite), has exactly two
  stored entries, in two different columns that are in the problem and can move (`xl < xu`), both entries
  finite and not 0. The roles are tried in the order "fewer entries (`columnCount`), then the lower index";
  a role is taken when `allows(.doubletonEquations, column: j)` says yes, column j has at most 4 other
  entries, and: a continuous column leaves beside any partner; an integer column leaves only beside an
  integer partner, and only where the integrality test accepts that role. The answer carries the row, the
  two columns, a_j, a_k, b, p, q and whether the pair is integral (then p, q are the whole numbers).
- `doubletonIntegrality(removedCoefficient:keptCoefficient:rhs:kept:)`: the two tests, and both verdicts in
  the answer so that a test can count them.
  1. The row's: q = a_k/a_j and p = b/a_j within 1e-9 of whole numbers q^, p^ (residuals by one fused
     operation, `|q^·a_j − a_k| / |a_j|`), q^ not 0.
  2. D8's: with M the larger magnitude of x_k's bounds, `d = |q − q^|·M + |p − p^|` below 1/2 and
     `|a_j|·d` at most the feasibility tolerance (1e-7). An infinite M passes only with `q == q^` and
     `p == p^` as the doubles the division gives.

**What the proofs changed against the row's wording.**

- "Integral to 1e-9" alone is refuted (D8: the rounded x_j misses the row by up to `|a_j|·d`, attained), so
  the second test stands beside it. **Its cost, counted** (`theMissTestRefusesNoPairOfWholeData`, 3,000
  integer pairs, entries 1 to 9 times a ratio 1 to 9, boxes up to 1e6 or infinite):
  - whole data, 1,000 pairs: refused by the first test 0, by the second 0;
  - the same pairs in tenths (0.3·x + 0.6·y = 1.2: ratios whole in exact arithmetic), 1,000 pairs: refused
    by the first test 0, by the second 92, **all 92 with an infinite box** (there the quotient of two
    doubles is not the whole number, e.g. 0.3/0.1); none with a finite box;
  - ratios off a whole number by a relative 1e-13, 1e-11 or 2e-10, 1,000 pairs: the first test accepts 815,
    the second refuses 785 of those (the cases D8 is about: a box of 1e6 times a ratio error of 1e-11 is a
    miss of 1e-5).
  The 92 are healthy cases refused: an open choice (below).
- Both integer, q whole and p not (`2x + 4y = 7`): the row has no integer point (D6 (c)). `doubleton(row:)`
  answers `nil` and gives no verdict; checked in `twoIntegerColumnsNeedWholeRatiosInTheRoleTaken` that M3
  (`integerRows()`) then ends the run on `2x + 4y = 7` and `3x + 3y = 7`.
- Neither role integral (`2x + 3y = 5`): `nil` and no verdict from anyone (the point (1, 1) exists; D6 (d)).
  Both roles are tried: in `2x + y = 3` x may not leave (x = 3/2 − y/2) and y does, with q = 2, p = 3,
  although x comes first in the order; in `3x + 3y = 6` both may, and the order decides.
- A mixed pair removes the continuous column, never the integer one (D6 (e)), also when the integer
  column has the fewer entries.
- An inequality or a range is not a doubleton (D9 (f)).

**Tests** (6): `doubletonsAreRecognised` (the row's: six hand-built rows of one model), `aDoubletonIsAn
EquationOfTwoColumnsThatCanMove`, `theColumnThatLeavesHasTheFewerOtherEntriesAndAtMostFour`,
`twoIntegerColumnsNeedWholeRatiosInTheRoleTaken`, `aRatioWholeWithinTheToleranceIsTakenOnlyWhereItsMissIs
Tolerated`, `theMissTestRefusesNoPairOfWholeData`.

**Open choices of this step.**

1. The second integrality test (D8) beside the row's 1e-9 test: the row's bare reading takes 785 of 1,000
   near-whole pairs that can miss their row by more than the feasibility tolerance.
2. An infinite box of x_k: "exact ratios" is read as `q == q^` and `p == p^` in the computed doubles. That
   refuses decimal data whose ratios are whole (92 of 1,000 pairs in tenths). The other reading (the fused
   residual `q^·a_j − a_k` is exactly 0) would take them, and is as exact; not built, because the row is
   then met to within the rounding of the data and D8's bound has no finite M to be multiplied with.
3. A stored zero beside the two entries (three stored entries): not a doubleton here, the row is left.
4. `allows(_:column:)` is asked, and answers yes for every column today: no test can see the call.

**Does not yet do.** Nothing is substituted or removed: the function only answers. No bounds move
(MPR-03.4); no pass, no step, no postsolve.

## MPR-03.4: the bounds of the removed column become bounds of its partner

**Clock.** 14:03:22 to 14:15:30 (12 min 8 s wall). Red run 612 s (build 543 s, load about 700); green run
85 s (build 11 s). Outside the two runs: 31 s. Kit `MPR-03.4` (15 files), exit 0.

**Red, then green.** `logs/MPR-03.4-red.log`: against a stub (`doubletonBounds` returns the partner's own
box with no end moved, `moveBounds` writes nothing) the 4 new tests failed, 24 issues; the 139 others
passed. `logs/MPR-03.4-green.log`: 143 of 143.

**Built** (in `PresolveRules+Doubleton.swift`):

- `doubletonBounds(_:) -> DoubletonBounds?` (`lower`, `upper`, `lowerFromRemoved`, `upperFromRemoved`):
  the ends that the bounds of x_j give x_k through `x_k = (b − a_j·x_j) / a_k`, intersected with x_k's own.
  **Which bound supplies which end is by the sign of q = a_k / a_j, as D4 proves it:** q > 0: the UPPER
  bound of x_j gives the LOWER end of x_k and the lower bound the upper end; q < 0: lower gives lower, upper
  gives upper. An infinite bound of x_j gives no end. A flag is set only where the end is strictly tighter
  than x_k's own bound (an end equal to it is x_k's own).
- In doubles an end is `fl(fl(b − a_j·bound) / a_k)` with the numerator by one fused operation; for two
  integer columns `(p^ − bound) / q^`, the whole numbers the rule decided on. For an integer x_k the end is
  rounded inward **after the workspace's snap** (`integerSnap`: 1e-9 relative, at most the integrality
  tolerance): `ceil(end − snap)`, `floor(end + snap)`. An end that is not finite: `nil` (the row is not
  taken; step 5 reads this as a refusal).
- `moveBounds(_:to:) -> String?`: writes the box through `setBounds` (the one place where a working bound
  changes: the activity follows) where a flag is set, then asks `normalizeBounds`, the workspace's own
  rule for crossed bounds: its reason ends the run.

**Tests** (4): `theRemovedColumnsBoundsMoveToItsPartner` (the row's two examples worded by which bound
supplies which end: `x + 2y = 4`, x in [0, 2]: y in [1, 2], lower end from x's upper bound; `x − 2y = −2`:
lower from lower; each end alone; a negated row), `anEndIsTheRemovedColumnsOnlyWhereItIsTighter`,
`theEndsOfAnIntegerPartnerAreRoundedInwardAfterTheSnap` (`0.1·x + 0.7·y = 2.5`, x in [0, 4]: the lower end
is 3 and comes out as 3.0000000000000004; y = 3 and not the crossed [4, 3], which is D9 (e)'s lost point),
`theMovedBoundsAreWrittenAndCrossedBoundsEndTheRun` (the activity of a second row follows; crossed bounds
give the workspace's reason; an end that overflows gives `nil`).

**Against the row's wording.** "Opposite signs swap the ends" holds only relative to the row's first
example; the tests say which bound of x_j supplies which end (D4), as the brief asks.

**Open choices of this step.**

1. A continuous end is written as computed, not widened: it can be off its exact value by about 2 units
   in the last place either way. Too tight by that, it cuts nothing a feasibility tolerance would see; too
   loose, the expanded x_j can leave its own bound by `|q|` times that (D9 (e)); 4.4e-16·|q| relative.
   Widening it outward by the rounding was not built (the workspace does not widen M1's ends either).
2. An integer end is snapped by `integerSnap` before rounding inward: an end within 1e-9 (relative) above a
   whole number is that number. The snap can admit a point that the exact end excludes by less than 1e-9.
3. An end that is not finite (overflow): the row is not taken at all. The other reading, "no end on that
   side", would lose a bound of x_j.

**Does not yet do.** Nothing calls `moveBounds` outside the tests: no substitution, no step, no pass.
The flags are computed and not yet recorded anywhere (the step of MPR-03.5 carries them).

## MPR-03.5: the substitution, the step `.doubleton`, the 1e8 limit, the pass

**Clock.** 14:17:05 to 14:41:56 (24 min 51 s wall). Red run 761 s (build 687 s, load 670 to 970); first
green run 373 s (build 302 s); second green run 126 s (build 52 s). Outside the three runs: 235 s, of
which 210 s were a wait of mine after the red run had ended (a timer, no work) and 14 s the correction
below. The second green run was caused by me, not by the load: with it, 361 s (6 min 1 s). Kit
`MPR-03.5` (17 files), exit 0.

**Red, then green.** `logs/MPR-03.5-red.log`: against a stub (`substitute(doubleton:)` refuses every row,
the pass does nothing; the step, its record and every switch case exist) all 9 new tests failed, 363
issues; the 143 others passed. `logs/MPR-03.5-green-1.log`: 151 of 152; **one expectation of mine was
wrong**: in `aPassOfDoubletonsStopsAtItsWorkLimit` I had written the entries of a row with fill in
ascending columns, and the row view lists the compiled entries first and the fill after them (step 2).
The test was corrected (two lines, the order only), nothing in the code. `logs/MPR-03.5-green.log`: 152
of 152.

**Built.**

- `substitute(doubleton:work:) -> DoubletonOutcome` (`.substituted`, `.refused(.coefficientRatio(row:))`,
  `.refused(.notFinite)`, `.infeasible(reason)`). **Everything is decided before the first write**: the
  bounds (step 4), every new coefficient, every shift, the cost. A refusal has changed nothing (tested by
  the workspace's whole state, the overlay and the steps).
  - Another active row r of x_j: the entry of x_k becomes `fl(a_rk − a_rj·q)` by one fused operation,
    written through `setEntry` (changed, new as fill, or dropped); both bounds of r less `a_rj·p` through
    `substitute(row:coefficient:value:valueRounding:)`; a stored zero of x_j only leaves the row's count.
  - `c_k` by P6's cost function (`freeSingletonCost`: `c_k − q·c_j` fused, written as 0 where it is within
    the accounted rounding of its own update, as `Presolve.Options.zeroCost` says); the constant
    `+ c_j·p`.
  - Row i and column j leave; the bounds move (step 4); the step is recorded with the ends that moved as
    `boundsTightened`; `changed` is set.
- The step `.doubleton(row:removed:kept:record:)` with `DoubletonRecord`: a_j, a_k, b, p, q, whether the
  pair is integral, c_j, the column of x_j in its other active rows **as the working matrix had it** (an
  entry an earlier substitution wrote is recorded as written), the bounds x_j left with, and which column
  supplied each end. `Statistics`: one row and one column removed per firing.
- `doubletonEquations() -> String?`, the pass: gated to mode `.reduceMILP` with `.doubletonEquations`
  named (never in mode `.full`, never in `.boundsOnly`); rows in ascending index, each judged as the
  workspace stands at its turn; a refusal leaves the row and goes on; a work limit.
- Constants (`Constants.swift`): `doubletonCoefficientRatio` 1e8, `doubletonCancellationUnits` 4,
  `doubletonWorkPerEntry` 20, `doubletonWorkFloor` 10,000.

**Edits in other files** (the smallest that compile and are right for the new step):
`PresolveWorkspace.swift`: `substitute(row:coefficient:value:)` has a fourth parameter `valueRounding`,
default 0 (every caller before: bit for bit as it was), which puts the rounding of p into the row's
rounding numbers. `Presolve.swift`: the case, the two record types, and one case in each exhaustive
switch over the steps: `Statistics.count`; `undoRowDefinedColumns` (the column is marked present, **no
value yet**); `expandDual` (nothing: the removed equation keeps the 0 the vector starts with);
`expandedBasis` (removed column basic, the equation's logical `.fixed`: keeps m basic); `reduceBasis`
(dropped). `PresolveRules+FreeColumnSingletons.swift`: one case in `impliedFreePromisesHold()`.
`Tests/ZTronLPCoreTests/PresolveTests.swift`: one `case .doubleton: break` in the exhaustive switch of
the helper `attainingColumn` (a test file not mine: it would not compile otherwise).

**Tests** (9): `aDoubletonIsSubstituted` (the row's: `D5_example` of the Lean file; the workspace, the
step, the statistics and the reduced problem against the hand result compiled as it is, bit for bit;
and the 1e8 refusal with nothing changed), `aSubstitutionWritesFillDropsACancellationAndShiftsBothSides`
(one model with a fill row, a cancelled row, a changed entry with a negative a_rj, a range; M1 run
afterwards agrees with M1 on the hand result: the activity was told), `aCancellationOfRoundingSizeIs
DroppedAndASmallEntryIsKept`, `theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow`,
`aPassTakesTheRowsInOrderAndFollowsAChainThroughTheOverlay` (a chain in one pass, the second
substitution reading an entry the first wrote; a column in two doubleton equations),
`theDoubletonRuleRunsInModeReduceMILPAloneAndOnlyWhenNamed`, `aSubstitutionKeepsEveryRowAndTheObjective
OnRandomModels`, `aPassOfDoubletonsStopsAtItsWorkLimit`, `theDualSideOfADoubletonKeepsTheModelsShape`.

**Measured.**

- 300 random models with exact data (`aSubstitutionKeepsEveryRow…`): 300 substituted, **0 refused**; of
  the other rows 70 got fill, 8 a cancellation, 285 a changed entry; for 4 points each, every other row's
  activity less its bound and the objective are the same numbers before and after, exactly (D2, D3).
- The work limit: 300 equations whose substitutions each copy the long column of their partner: 97 rows
  in the first pass, all 300 in 4 passes.

**Open choices of this step.**

1. **The pass is not called by `runPasses` in this kit; step 6 adds the call with the primal postsolve.**
   Between the two a search with `presolve: .reduce` would hand back points with x_j = 0. The brief's
   "after step 5 a search with `.reduce` runs the rule" is true from kit MPR-03.6 on. Its place is
   decided here: after P5 and P6, before the empty rows.
2. A cancellation: the entry is dropped where it is exactly 0 **or at most 4 rounding units (4·2^-53) of
   the product `a_rj·q`** (`0.3 − 3·0.1` is 2.8e-17). Cost: an entry that really is that small, relative
   to the product, is lost: at most 4.5e-16·|a_rj·q|·|x_k| of the row's activity. The bare reading
   ("exactly 0") keeps entries of rounding size, which the 1e8 limit then refuses.
3. What the 1e8 limit compares: a coefficient the substitution writes (changed or new; not one that is
   dropped or left as it is), in magnitude, with the smallest and with the largest entry the row has in
   the columns still in the problem before the substitution, x_j's own entry among them; either way
   round; equal to the limit is made. Cost in numbers: 0 of 300 healthy models refused; a leftover that is
   real and more than 1e8 times smaller than the row's largest entry is refused
   (`(2e9 + 1) − 1e9·2 = 1` beside 1e9). Other readings: against the entry of x_k alone; against the
   whole problem.
4. The order of a pass: ascending rows, each read as the workspace stands then. A chain is followed in
   one pass where the rows ascend along it, otherwise in the next pass.
5. The work limit: 20 entries read per stored entry of the problem plus 10,000; no further row in that
   pass. A judgement, as M1's.
6. The dual side until MPR-04: `expandDual` leaves 0 on the removed equation, the basis has x_j basic.
   `DoubletonDuals.lean` says that basis is not feasible in general. Mode `.reduceMILP` owes neither
   (`hasDualPostsolve` is false), and no test here says more than "the shape, and no trap".

**Does not yet do.** `runPasses` does not call the pass. `expandPrimal` gives the removed column no value
(it comes back as 0); a column that P5 or P6 takes from a row the substitution rewrote is undone from the
compiled row, which is wrong there. No plant in the generator.

## MPR-03.6, first part: the primal postsolve and the rule in the pass, to the stop without a kit

(As written at the stop. What the session then decided, the edits and the kit: the section "MPR-03.6, second part" below.)

**Why there is no kit.** With the rule called from `runPasses` (the row's "doubletons after P6") the
filter `ZTronLPCoreTests.PresolveMILPTests` does not pass in full: my 5 new tests are green and **3 tests
of before fail**, each because it pinned what mode `.reduceMILP` under `Rules.milp` leaves of a *linear
program* without the rule. The brief says of such a test "do not edit it: the session decides", and of a
kit "only on a green tree". Both cannot hold, so I made no kit and did not start step 7. The package
stands as kit MPR-03.5 plus step 6 (tests and code) plus three confirmation tests written after the stop;
`snap.sh … MPR-03.6` takes the kit as soon as the six pinned expectations below are decided.

**Clock.** 14:42:48 start; red run 82 s; code applied 14:44:18; green run 423 s (build 363 s, load about
900); result read and the three failures classified by 14:54:17, where I stopped. Outside the two runs:
184 s. It is the kit's condition that stopped the step, not the 8 minutes.

**Red, then green.** `logs/MPR-03.6-red.log` (against kit 5, no stub needed: the pass exists and is not
called, the step has no value in `expandPrimal`): all 5 new tests failed, 221 issues, the 152 others
passed. The part of `theDoubletonRuleRunsInThePassAfterP6` that says modes `.full` and `.boundsOnly`
under `Rules.milp` are the runs under `.all`, bit for bit, held before the code: a confirmation.
`logs/MPR-03.6-green-1.log`: 154 of 157, the 5 new ones green, the 3 below red (`logs/MPR-03.6-green.log` is the run after the decision).

**Built.**

- `runPasses` calls `doubletonEquations()` after P6 and before the empty rows; an infeasible move of
  bounds ends the run with its reason.
- `expandPrimal` / `expandPrimalRay`: the step `.doubleton` is undone in reverse order with the numbers
  recorded when the rule fired (the row as the working matrix had it). A continuous pair:
  `x_j = fl(fl(b − a_k·x_k) / a_j)`, the subtraction fused; an integral pair: `x_j = fl(p̂ − q̂·x_k)`,
  fused, **not rounded afterwards** (see the open choice). A ray: `−(a_k·d_k)/a_j`, or `−q̂·d_k`.
  `reducePrimal` needs nothing new (the kept column keeps its value).
- **Rows as recorded.** P5 and P6 undo their column from the row *of the original problem*. After a
  substitution has rewritten that row this is the wrong row. `record(_:rule:)` now keeps, for a
  `.slackColumn` or `.freeColumnSingleton` step whose row is in `editedRows`, the row as the working
  matrix has it (`Presolve.rowsAsRecorded: [step index: StepRow]`, empty on every run without a
  doubleton: a linear program in mode `.full` pays nothing and is the same bits);
  `undoRowDefinedColumns` and `impliedFreePromisesHold()` read it where there is one.

**Edits in other files:** `Presolve.swift` (`StepRow`, `rowsAsRecorded`, its init parameter with a default,
the fourth closure of `undoRowDefinedColumns`, the two statics, doc lines), `PresolveWorkspace.swift`
(`rowsAsRecorded`, the snapshot in `record`, the call in `runPasses`, `assemble()` hands the table over),
`PresolveRules+FreeColumnSingletons.swift` (`impliedFreePromisesHold()` reads the recorded row).

**Tests** (5): `doubletonsExpandToSatisfyTheirRow` (the row's 100 hand-seeded models),
`aDoubletonIsUndoneByItsEquation` (`D5_example` by hand, `3x0 + 5x1 = 2`, a pair whole within the
tolerance, a chain, rays, `reducePrimal`), `aColumnTakenFromARewrittenRowIsUndoneFromTheRowAsItWas` (P6
free and implied free, P5 before and after the doubleton), `theReducedProblemHasTheModelsOptimumOnSmall
IntegerModels` (100 models against enumeration, the rule alone and beside the rules of v0.1),
`theDoubletonRuleRunsInThePassAfterP6`.

**Measured.**

- 100 hand-seeded models, 172 doubletons: the known point reduced violates the reduced problem by at
  most 7.1e-15; expanded, **it violates the model by 0.0**, the objective differs by at most 2.8e-14, the
  point by at most 8.9e-16 (the row asks 1e-9 and 1e-9 relative).
- 100 small integer models by enumeration: the optimum of the reduced problem, expanded, is the model's on
  all (106 doubletons under the rule alone, 103 beside the rules of v0.1; 45 runs left no column).

**The six tests of before that fail with the rule in the pass** (Core target, `logs/core-after6.log`,
names in `logs/core-names-after6.txt`; the first three are in the step's own filter). None is edited.

| test (file) | what it pinned | checked |
|---|---|---|
| `aLinearProgramIsNotAskedForWholeValues` (`PresolveMILPTests.swift:2345`) | one fingerprint of the steps and results of 50 planted LPs, half of it mode `.reduceMILP` under `Rules.milp`, "measured on the code of step MPR-01.3" | without the member the fingerprint is the pinned 9989463277006734977; mode `.full` same bits and steps with and without the member; the rule fires 15 times on 12 of the 50 |
| `theImpliedFreePromiseIsAskedInModeReduceMILP` (`:2004`, `:2005`) | on `withdrawnAndFeasible(eps: 5e-8)` under `Rules.milp`: outcome `.reduced` and "x0 stays in the problem" | what is left there is `x0 + x3 = b'`, a doubleton: the rule takes it, the last column has no row, the run ends `.solved`; its answer is bit for bit the point of the two-column problem solved by its vertices, objective 2000000.5749999995 both ways |
| `reduceMILPHasNoDualPostsolve` (`:2524`) | the same model: `second.outcome == .reduced` (its subject, `!hasDualPostsolve`, still holds) | the same |
| `ProbingTests.aRunWithoutProbingIsWhatItWasBeforeTheGroup` (`ProbingTests.swift:116`) | a fingerprint of everything a result shows, 420 models, four runs, one of them `.reduceMILP` under `Rules.milp` | without the member: the pinned 1706415927732343413; the rule fires on 35 of the 420 |
| `CliqueTableTests.theRestOfAResultIsWhatItWasBeforeTheGroup` (`CliqueTableTests.swift:647`) | the same kind, 320 models, five runs, two of them `.reduceMILP` with the whole of `Rules.milp` | without the member: the pinned 10678624405203931432 |
| `ReviewPRB01…probingKeepsThePointsTheEdgesAndTheOptimumOfMixedModels` (`ReviewPRB01Tests.swift:435`) | a floor on its own power: probing fires under `Rules.milp ∪ .probing` on more than half of 150 mixed models (it was 80) | now 43. Each of the 37 is a model where the rule fired (where it does not, the run is the one of before); why probing then finds nothing was not looked into (the family has exactly-one rows and equations with a continuous column). **The same test's verdicts did not move: optimum wrong with/without probing 0/0 of 150 by enumeration, points lost 0/0, broken edges 0** |

The three confirmation tests (written after the stop, in my file, green: `logs/core-after6.log` and
`logs/MPR-03.6-after-stop-confirmation.log`): `withoutTheDoubletonMemberTheFingerprintOfTheLinearPrograms
IsTheOneOfBefore`, `theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum`,
`withoutTheDoubletonMemberTheFingerprintsOfTheProbingGroupsAreTheOnesOfBefore`. They can be dropped
with the decision.

**Open choices of this step.**

1. **The six pinned expectations** (above): with the rule in the pass they need new numbers (three
   fingerprints), a new outcome on one model (two tests), and a new floor or a rule set without the
   member (one test). The other way is a rule that does not run on a problem without integer columns:
   all three failures of the step's filter are linear programs; nothing in §7.8 says that, M1 runs on a
   linear program in this mode by decision 2 of MPR-01.3, and I did not build it.
2. An integral pair is undone as `p̂ − q̂·x_k` and **not rounded**: at a whole x_k the result is whole
   because p̂ and q̂ are (D6); at an x_k that an LP hands back whole only within 1e-6 the result is as far
   from whole as |q̂| times that, and rounding it would hide exactly the miss D8 measures. The brief's
   "rounded (D8)" is the other reading; one line.
3. A continuous pair is undone from b, a_k, a_j and not from p, q: the equation then holds to one
   rounding of the division (violation 0.0 on the 172 above); p, q would add their own.
4. Rows as recorded: a side table by step index, not a new field of the P5/P6 steps (their cases and
   every switch over them stay as they are). Memory: one row per P5/P6 step taken in a rewritten row.

**Does not yet do.** The duals and the basis of a doubleton (MPR-04: `expandDual` leaves 0, the basis has
x_j basic). No plant in the generator (step 7, not started: `authors/scratch/step7_stub.py`,
`step7_code.py`, `step7_tests.swift`, `step7_fixture_tests.swift` are drafts that were never compiled).

## After step 6 (no kit): the four targets again

Run on the tree as it stands (kit MPR-03.5 + step 6 + the confirmation tests), one at a time; logs
`logs/<core|simplex|bb|optimizer>-after6.log`, names `logs/<target>-names-after6.txt`. This is the
comparison the brief orders after step 7, made here because the rule is in the pass from this tree on
and step 7 was not started.

| target | before step 1 | now | names |
|---|---|---|---|
| Core | 1,227 tests, 140 issues, 88 names | 1,281 tests, 147 issues, 94 names | **6 new: the six pinned expectations of the section above** |
| Simplex | 598 tests, 223 issues, 45 names | 598 tests, 223 issues, 45 names | the same |
| Branch and bound | 1,242 tests, 358 issues, 226 names | 1,242 tests, 359 issues, 225 names | 1 new, 2 gone, none the rule's |
| Optimizer | 82 tests, 13 issues, 8 names | 82 tests, 15 issues, 10 names | 2 new, neither the rule's |

- **Branch and bound.** New: `aLooseGapStopsEarlyAndReportsIt(_:)`, the same as after step 2: its
  reference search has a wall-clock limit of 30 s and ended `.timeLimit` after 34 s under the load; alone
  on the same build it passes in 6.7 s (`logs/after6-rerun-bb-1.log`); it runs the default presolve, not
  the rule. Gone: `aLimitOfTheCallerLeavesTheOldAnswer()` and
  `theCliqueSeparatorsCostGrowsWithItsLiteralsNotWithTheirSquare()` (both read a clock).
- **Optimizer.** New: `anOptimalPointStaysInsideLargeIntegerBounds()` (as after step 2) and
  `ordinaryIntegerBoundsAreUnaffected()`. Both solve `max x` over one integer column **without any row**
  (no doubleton can exist) and fail with `Automatic` answering `optimal [low + 1]`: the race of
  `ReviewAUT01Tests.automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid` (§13.17 item 62 (a)).
  Three reruns of the suite on the same build (`logs/after6-rerun-optimizer-1..3.log`): the second name
  green once and red twice, the first red three times at other sizes each time. **For the session, not a
  finding of this lane: the race now shows at 1e6 too, in the test that is the control "of ordinary
  size"** (it was green before step 1 and after step 2).
- **Lint:** the same 13 lines as before step 1, none in my files (`logs/lint-after6.txt`).

## MPR-03.6, second part: the session's decision, the probing question, the kit

**Decided by the orchestrating session** (not by the owner, who is to be told): the five tests whose
subject is "what it was before a group" or something other than the outcome of the whole pass keep
their numbers and assertions and name the rule set without the member; a twin with the rule on stands
beside each; the probing floor only after its cause is known.

**C, the probing floor (80 to 43 of 150): the rule took it away honestly; no reader was stale.**
Looked into outside the clock with a scratch probe (`authors/scratch/MPR03Probe3Tests.swift`, copied into
the package, run, removed; output `logs/MPR-03.6-probe3.log`, lines `PROBE3 |`).

- By reading: `probeAll()` takes its columns through `entries(ofColumn:)` (`probingOrder()`), its problem
  from `assemble()` (the working matrix, overlay, fill and dropped entries included) and propagates on
  that assembled problem; the clique table is built from the same assembled problem
  (`cliqueTable(of: reduced, …)`, `addRows(of:)`). None of them reads the compiled columns or rows.
- By measurement on the 150 models: probing fires on 80 without the rule (403 conclusions) and on 43
  with it (186); 43 on both, **37 lost, 0 gained**, 70 on neither. The rule fires on 50 of the 150 (49
  when `.probing` is not named). Optimum wrong against enumeration: 0 with the rule and probing, 0 with
  the rule, 0 without the rule.
- On the 37: a replication of `probeAll()` at the fixed point of the passes gives exactly what each run
  counts (37 of 37). Before, probing concluded 11 fixings, 3 hull sides and 147 edges there. **Of the 147
  edges, 132 join two columns that a doubleton substitution now ties to one column** (the equation says
  what the edge said: `x_a + x_b = 1` is "not both 1" and "not both 0"), **15 are excluded by the bounds
  and values the passes now reach, none is open.** Of the 29 columns whose bounds probing and its
  propagation had moved, 28 are inside those bounds in the state the passes now reach without probing;
  the other is a continuous column that has left by another rule and was not compared.
- The reduced problems on the 37, probing named in both: without the rule 75 columns, 57 rows, 119
  entries, 66 integer columns in all; **with it 8 columns, 7 rows, 14 entries, 5 integer columns**. No
  larger in columns or rows on any of the 37; the same size on 9 (both runs end `.solved`).
- Three of the 37, in full in the log:
  - seed 0 (7 columns, 5 rows): the passes leave x0, x2 and the row `x0 + x2 = 1`; probing drew 4 edges,
    all between x0 and x2. Now the rule takes that row (`x0 = 1 − x2`), x2 has no row left and goes to
    its better bound, the run ends `.solved`; no binary column is left to probe.
  - seed 1 (9 columns, 3 rows): the same with x2, x5 and `x2 + x5 = 1` (4 edges); now `x2 = 1 − x5`, the
    cost 3 of x2 moves to x5 (−3), x5 goes to 1, `.solved`.
  - seed 2 (6 columns, 7 rows): the passes leave x0, x1, x2 and four rows; probing fixed x1 at 0 (at 1
    the rows `x0 + x1 = 1` and `−x0 + x1 ≤ 0` cannot both hold), which gave x0 = 1 and x2 = 0. Now the
    rule takes `x0 + x1 = 1`, the second row becomes `2·x1 ≤ 1`, a singleton row: x1 ≤ 0.5, rounded to
    0, fixed; x2 = 0, x0 = 1. The same three values, by the passes alone.

**The older tests edited** (each: the rule set of its `.reduceMILP` run without the member, a comment
that names MPR-03.6 and the twin; no assertion and no number changed):

| test | file and line of the edit | twin with the rule on (in `PresolveMILPTests+Doubleton.swift`) |
|---|---|---|
| `aLinearProgramIsNotAskedForWholeValues` | `Tests/ZTronLPCoreTests/PresolveMILPTests.swift:2344` (comment 2340) | `theFingerprintOfTheLinearProgramsWithTheDoubletonRule`: 7231215727735192011; the rule fires 15 times on 12 of 50; mode `.full` same bits and steps with and without the member |
| `theImpliedFreePromiseIsAskedInModeReduceMILP` | `PresolveMILPTests.swift:2007` (comment 2003) | `theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum` |
| `reduceMILPHasNoDualPostsolve` | `PresolveMILPTests.swift:2535` (comment 2531) | the same twin (it asserts `!hasDualPostsolve` on the `.solved` result) |
| `ProbingTests.aRunWithoutProbingIsWhatItWasBeforeTheGroup` | `Tests/ZTronLPCoreTests/ProbingTests.swift:114` (comment 110) | `theFingerprintOfProbingsFamiliesWithTheDoubletonRule`: 8011931385887005692; the rule fires on 35 of 420 |
| `CliqueTableTests.theRestOfAResultIsWhatItWasBeforeTheGroup` | `Tests/ZTronLPCoreTests/CliqueTableTests.swift:643` (comment 639) | `theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule`: 13392836802720092125 |
| `ReviewPRB01ConfirmationTests.probingKeepsThePointsTheEdgesAndTheOptimumOfMixedModels` | `Tests/ZTronLPCoreTests/ReviewPRB01Tests.swift:414` to 416 (comment 409) | `probingWithTheDoubletonRuleOnTheMixedModels` |

In the two fingerprint tests of the probing groups the member is taken out of every run of the loop, as
the line of PRE-23.5 beside it does for `.integerRows` (in modes `.full` and `.boundsOnly` the member
does nothing). The three confirmation tests written at the stop are gone: what they said about the
numbers without the member is now what the edited tests assert; the rest is in the twins.

**The new test of C:** `probingWithTheDoubletonRuleOnTheMixedModels` pins **exactly** (not as a floor),
"as measured on the code of step MPR-03.6": 43 of 150 with 186 conclusions (80 and 403 without the
member), 0 gained and 37 lost, the rule on 50 and 49; on the 37 the replication equal to the run, 11
fixings, 3 hull sides, 147 edges, 132 by substitution, 15 by bounds, 0 open, 28 bounds held, 0 not held,
1 not compared, no reduced problem larger, 75 and 8 columns, 57 and 7 rows; and the optimum check of the
older test on all 150, with `.probing` and without: 0 wrong, no unbounded model called infeasible. An
exact pin will move with any later rule of this mode (M4 has its place in the pass and no rule yet);
a floor a little below 43 is the other choice.

**Clock.** Resumed 15:28:28 from 184 s. The filter run 161 s (build 116 s, load 260 to 360): **162 of
162** (`logs/MPR-03.6-green.log`). The whole Core target 102 s: 1,284 tests, 140 issues, **the same 88
failing names as before step 1** (`logs/core-after6-decided.log`, `logs/core-names-after6-decided.txt`),
so `ProbingTests`, `CliqueTableTests` and the `ReviewPRB01` suites are as before the step. Kit
`MPR-03.6` (21 files) 15:33:03, exit 0. Outside the two runs after the resumption: 12 s; step 6 in all
196 s of my own, 459 s with these two runs counted in full.

**Open choices kept, not built** (the session's point F):

1. "The rule does not run on a problem without integer columns": the other way out of A and B. Nothing
   in §7.8 says it; M1 runs on a linear program in this mode (decision 2 of MPR-01.3).
2. An integral pair is undone as `p̂ − q̂·x_k` and not rounded afterwards (the brief's "rounded (D8)" is
   one line).
3. The exact pin of the probing test against a floor (above).

## MPR-03.7: planted doubletons in the generator

**Clock.** 15:34:00 to 15:41:58 (7 min 58 s wall). Four runs inside it, 442 s: red Core filter 216 s (build
119 s), red `FixtureTests` 52 s, green `FixtureTests` 96 s (build 45 s), green Core filter 78 s. Outside
the four runs: 36 s. Kit `MPR-03.7` (23 files), exit 0.

**Red, then green.** Against a stub (the kind exists and is never planted): `logs/MPR-03.7-red.log`:
`plantedDoubletonsAreRemoved` failed, the 162 others passed; **it failed with one issue only** (the
count: 0 plants), because with no plant its per-plant expectations had nothing to read.
`logs/MPR-03.7-red-fixtures.log`: `plantedDoubletonsKeepTheKnownPoint` failed with 302 issues, the 22
others of `FixtureTests` passed. Green: `logs/MPR-03.7-green-fixtures.log` 23 of 23,
`logs/MPR-03.7-green.log` 163 of 163.

**Built** (`Sources/ZTronLPTestSupport/Generators.swift`).

- `PlantedColumnKind.doubleton`, and `PlantedColumnKind.plantable = everyKind + [.doubleton]`, the list
  the generator now filters the kinds it is given by. The kind is in neither `allCases` nor `everyKind`:
  a list without it is drawn exactly as before (the same calls of the seeded generator).
- `plantDoubleton`: a new equality row `a·t + w·x_k = b` of the new continuous column t and a column k
  of the base that is not fixed and has no duplicate; t has a cost γ ≠ 0, a value τ strictly inside its
  bounds (0.5 to 4 away on each side, or no bound one time in four) and an entry e_r in one or two rows
  of the base that hold no planted column. Compensated: those rows' bounds move by `e_r·τ` (their
  activity does, their duals stay); the equation's dual is `(γ − Σ e_r·y_r)/a` (reduced cost of t: 0);
  `c_k += w·y` (reduced cost of x_k as it was); `c0 −= w·y·x_k + γ·τ` (objective as it was).
- The equation is closed: no later plant enters it, no duplicate copies x_k; planting on an instance
  that has doubletons closes their equations again. `PlantedColumn.row` is the equation, `.source` the
  partner.

**Edit in a file not mine:** `Tests/ZTronLPTestSupportTests/FixtureTests.swift`: `.doubleton` joins the
case "not in the default mix" of the one exhaustive switch over the kinds
(`plantedColumnsKeepTheirStructureInAMix`); my test is appended to the file as an extension of
`FixtureTests`.

**Tests** (2): `FixtureTests.plantedDoubletonsKeepTheKnownPoint` (100 seeds, 4 doubletons each: an optimal
pair, violation ≤ 1e-9, the objective and the base's point and duals unchanged, the equation of two
columns, t's cost, bounds and one or two entries, the moved row bounds exact, every other bound and cost
of the base untouched; then on top of 20 mixes of planted rows and every other kind);
`PresolveMILPTests.plantedDoubletonsAreRemoved` (the row's: 100 instances under the rule alone, by explicit
`rules`).

**Measured.**

- 400 doubletons on 100 bases: 188 with two entries beside the equation, 183 with an infinite bound; the
  known point violates nothing by more than 1.4e-14. On top of 20 mixes: 52 doubletons of 60 asked (a mix
  leaves few rows without a planted column).
- **400 plants on 100 instances: 400 recognised and substituted, 0 refused** (not recognised 0, the 1e8
  limit 0, not finite 0); 251 with the planted column leaving, 149 with the other column of the row (the
  column with fewer other entries leaves). The whole runs under the rule alone fire 414 times: the 400
  planted equations, all removed, and 14 equations of two columns the bases have by themselves (18 on
  the bases alone, in the red run). The known point, reduced, is a point of the reduced problem with the
  known objective and comes back: violation at most 1.4e-14, distance from the known point 4.4e-15.

**Open choices of this step.**

1. `.doubleton` outside `allCases` and `everyKind`: `everyKind` is pinned by
   `FixtureTests.theDefaultMixOfPlantedColumnsIsTheFiveKindsOfBefore` and used with seeds by tests of
   several targets; inside it every one of those instances would change. A third list holds the kind.
2. t enters only rows of the base without a planted column, one doubleton column per row at most, and its
   partner has no duplicate. The other readings (any open row; a partner with a duplicate, whose copy
   would make the equation one of three columns) were not built.
3. t is continuous. A planted integer pair (the roles of step 3) is not in the generator.

**Does not do.** No plant for the dual side of a doubleton (MPR-04). The planted instances were not run
under `Rules.milp` or in a search.

## After step 7: the four targets against "before step 1", by name

One at a time on the tree of kit MPR-03.7; logs `logs/<core|simplex|bb|optimizer>-after7.log`, names
`logs/<target>-names-after7.txt`.

| target | before step 1 | after step 7 | names |
|---|---|---|---|
| Core | 1,227 tests, 140 issues, 88 names | 1,285 tests, 140 issues, 88 names | **the same** |
| Simplex | 598 tests, 223 issues, 45 names | 598 tests, 223 issues, 45 names | **the same** |
| Branch and bound | 1,242 tests, 358 issues, 226 names | 1,242 tests, 360 issues, 227 names | 2 new, 1 gone; all three read a clock |
| Optimizer | 82 tests, 13 issues, 8 names | 82 tests, 14 issues, 9 names | 1 new, the race of item 62 (a) |

- **Branch and bound, new:** `aLooseGapStopsEarlyAndReportsIt(_:)` (as after steps 2 and 6: a reference
  search under a wall-clock limit of 30 s; alone on the same build it passes in 3.7 s) and
  `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps()` (`FeasibilityJumpTests+Repair4.swift:85`: how late
  the heuristic returns after a deadline, in units of a step it times itself, limit 2 steps + 50 ms; its
  model is built by hand, no presolve and no planting). The lateness it prints was 1.82 steps before step
  1, 0.29 after step 2, 1.45 after step 6, **2.70 in this run**, and alone on the same build 2.17 (red),
  1.71 (green), 0.37 (green): `logs/after7-rerun-bb-1..3.log`. Load averages 385 to 900 during these.
  **Gone:** `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine()` (it failed before with
  `.timeLimit`).
- **Optimizer, new:** `anOptimalPointStaysInsideLargeIntegerBounds()` (`Automatic` answers `optimal
  [1000000000]` for `max x` in [999999999, 1000000099]; one integer column, no row).
  `ordinaryIntegerBoundsAreUnaffected()` is green in this run.
- **Test support** (no "before" to compare with): `--filter ZTronLPTestSupportTests`, 43 tests in 5
  suites, all green (`logs/testsupport-after7.log`).
- **Lint:** the same 13 lines as before step 1 (`logs/lint-after7.txt`).

**For the session to cite (point F; not looked into): the runs of the Optimizer's
`LargeIntegerBoundsTests.ordinaryIntegerBoundsAreUnaffected()`**, `max x` over one integer column in
[1e6, 1e6 + 100] without any row, `Automatic` answering `optimal [1000001.0]`:

| run | file | `ordinaryIntegerBoundsAreUnaffected` |
|---|---|---|
| whole target, tree of step 6 | `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs/optimizer-after6.log` | red |
| suite alone, same build, 1 | `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs/after6-rerun-optimizer-1.log` | green |
| suite alone, same build, 2 | `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs/after6-rerun-optimizer-2.log` | red |
| suite alone, same build, 3 | `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs/after6-rerun-optimizer-3.log` | red |
| whole target, tree of kit 7 | `/private/tmp/claude-501/s/149215044765/scratchpad/mpr03/logs/optimizer-after7.log` | green |

It was green before step 1 (`logs/optimizer-before.log`) and after step 2 (`logs/optimizer-after2.log`,
`logs/after2-rerun-optimizer-1..3.log`).

## State at the end

- Kits MPR-03.1 to MPR-03.7, each taken on a green filter. PKG is the tree of kit MPR-03.7: it differs
  from `S/base` in exactly that kit's 23 files (checked file by file).
- `ZTronLPCoreTests.PresolveMILPTests`: 163 tests, all green (106 before step 1; 57 new: 14, 13, 6, 4, 9,
  5 and the 5 of the decision, 1). `ZTronLPTestSupportTests.FixtureTests`: 23, all green.
- Files changed that are not the rows' own: `RowActivity.swift`, ten rule files and `Presolve.swift`
  (readers, the step's cases), and six test files not mine: `PresolveTests.swift` (one case in a helper's
  switch, step 5), `PresolveMILPTests.swift`, `ProbingTests.swift`, `CliqueTableTests.swift`,
  `ReviewPRB01Tests.swift` (the session's decision, step 6), `FixtureTests.swift` (one case in a switch
  and my test, step 7).
- No probe file left in PKG; nothing written outside `PKG/Sources`, `PKG/Tests`, `S/logs`, `S/authors`;
  no background job; no `DoubletonFindingTests.swift` (no defect found that needed one).

## Not checked

- No search (`BranchAndBound(presolve: .reduce)`) on a model made to hold a doubleton, and the planted
  instances of step 7 were not run in a search or under `Rules.milp`. The rule's answers were checked on
  the presolve alone: 100 integer models and 150 mixed models against enumeration, 100 hand-seeded and
  100 planted round trips of a known point. The branch-and-bound target's names say that its tests
  still pass, not that any of them fires the rule.
- Coefficients far from 1 in a doubleton beyond the 1e8 limit's own tests; the corpus (MIPLIB) was not
  run; the time of the pass on a large model (only the work limit's own test).
- The exact pins of the twins and of the probing test will move with the next rule of mode
  `.reduceMILP`; nothing here says which of them should then become floors.
- The clique table after a doubleton in the last pass (a probing edge whose column then leaves is
  dropped by the table, by reading; no test of mine fires that).
