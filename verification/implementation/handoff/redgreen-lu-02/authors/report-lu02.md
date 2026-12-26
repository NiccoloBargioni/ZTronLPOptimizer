# Report: group LU-02, steps 1 to 5 (author)

Package: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (debug). Logs:
`/private/tmp/claude-501/s/642156962994/scratchpad/lu02/logs`. Times are UTC, 2026-12-22.

## Before step 1

- `swift test --filter ZTronLPNumericsTests`: 117 tests in 11 suites passed
  (`numerics-before.log`, 14 s, nothing to build). `numerics-names-before.txt` is empty.
- Lint before: 9 lines, none in a file of this group (`lint-before.log`); every step's lint
  log is compared with it byte for byte before its kit.
- The lint has no rule on the length of a file: the tests stay in `SparseLUTests.swift`
  (they need its file-private `Workspace` alias and `mixedBasisCases()`), as extensions of
  the suite under "Group LU-02".

## LU-02.1

- Clock: 06:48:36 to 06:49:44 (1 min 08 s; the red run ended at 06:49:14).
  The build times were not measured apart from these timestamps, here and below.
- Red (`LU-02.1-red.log`, against a stub: the records and lists declared, the flags all
  false): `aFreshWorkspaceHasEverythingActive`, 74 issues (both flag lists on each of the
  36 bases and on `Workspace(m: 4)`). Green (`LU-02.1-green.log`): 14 tests passed.
- Built in `Workspace`: `struct Pivot: Sendable { var row, position: Int32; var value: Double }`,
  `struct Eta: Sendable { var pivotRow: Int32; var rows: [Int32]; var multipliers: [Double] }`,
  `var pivots: [Pivot]`, `var rowActive`, `var positionActive: [Bool]` (all true),
  `var lEtas: [Eta]`, `var uRows: [[Entry]]`; all set by `init(m:)`.
- Lint: as before. Kit `LU-02.1`: 2 files.

## LU-02.2

- Clock: 06:50:12 to 06:53:14 (3 min 02 s; the red run ended at 06:52:38: a slow build,
  the machine load was near 20).
- Red (`LU-02.2-red.log`, against a stub: both queues declared and empty,
  `seedSingletonQueues()` with an empty body): `theQueuesHoldExactlyTheSingletons` (7 issues),
  `theSeedingIsAscendingAndLeavesOutWhatIsNoSingleton` (4). Green (`LU-02.2-green.log`): 16
  tests passed.
- Built: `var positionQueue`, `var rowQueue: [Int32]` (empty at the start) and
  `seedSingletonQueues()`: both lists replaced by the active positions with `colCount == 1`
  and the active rows with `rowCount == 1`, ascending. Seeding twice queues nothing twice.
- The row's test has its expected lists written out: the full lower triangle
  (2; 1,3; 4,5,6; 7,8,9,10) gives positions [3], rows [0]; a sparser one gives [3] and [0, 1];
  with row 0 and position 3 deactivated by hand, [] and [1]. The second test: the reversed
  all-logical basis of order 25 queues 0…24 twice; a dense 3 × 3 queues nothing; a row or
  position with count 0 is not a singleton.
- Test helper `handBuilt(_ dense: [[Double]])` (file-private): a workspace written by hand
  from dense rows, counts and `largest` filled as the initializer does.
- Lint: as before. Kit `LU-02.2`: 2 files.

## LU-02.3

- Clock: 06:54:00 to 06:58:11 (4 min 11 s; the red run ended at 06:56:17; two slow builds:
  the machine load went from 20 to 92 during the step).
- Red (`LU-02.3-red.log`, against a stub that returns false and changes nothing):
  `anUpperTriangularMatrixPivotsByPositions` (22 issues),
  `aPositionThatIsNoSingletonIsNotPivoted` (7), `aPositionSingletonOfValueZeroIsNotAPivot`
  (6: the control cases that must pivot). Green (`LU-02.3-green.log`): 19 tests passed.
- Built: `pivotPositionSingleton(_ p: Int32, floor: Double = 0) -> Bool`
  (`@discardableResult`) and `static canBePivot(_:floor:)`. The one active row i of p is found
  through `positionRows[p]` (rows no longer active, or without the entry, are passed over);
  `uRows` gets `rows[i]` as it stands (the pivot's entry among the row's other active
  entries, in the row's order), `pivots` the pivot, `lEtas` an empty eta with `pivotRow` i;
  i and p are deactivated; `colCount` falls by one along the row (the pivot's own position
  ends at 0) and each other position that reaches 1 is appended to `positionQueue`;
  `rows[i]` is emptied and `rowCount[i]` set to 0 (the row has moved to U).
- It returns false and changes nothing when p is not an active position with count 1, or
  when the entry is 0, NaN or below `floor` in magnitude (open choice 1).
- Test helper `expectConsistent`: the invariant of the workspace (open choice 3), checked
  after every pivot of the tests from here on.
- Lint: as before. Kit `LU-02.3`: 2 files.

## LU-02.4

- Clock: 06:59:06 to 07:00:41 (1 min 35 s; the red run ended at 06:59:46).
- Red (`LU-02.4-red.log`, against a stub that returns false and changes nothing), 45 issues:
  `aLowerTriangularMatrixPivotsByRows` (25, the log's own count). **The log lost lines:** it
  holds 24 of the 45 issue lines (22 of the lower triangle's, 2 of
  `aRowThatIsNoSingletonIsNotPivoted`) and no line of the other two tests. That all four
  were red is a count, not a reading: against that stub exactly 25 + 8 + 9 + 3 = 45
  expectations can fail (`aRowThatIsNoSingletonIsNotPivoted` 8,
  `aRowSingletonOfValueZeroIsNotAPivot` 9 in its three control cases that must pivot,
  `aRowSingletonIsTakenWhateverTheSizeOfItsPosition` 3), and the run's total is 45. I did
  not run the red again. Green (`LU-02.4-green.log`): 23 tests passed.
- Built: `pivotRowSingleton(_ i: Int32, floor: Double = 0) -> Bool` (`@discardableResult`).
  The one entry (p, v) of row i is the pivot; `positionRows[p]` is walked, and every other
  active row k that holds an entry in p gets `a_kp / v` in the eta (rows and multipliers in
  the order of that list) and loses the entry at once: removed from `rows[k]` keeping the
  row's order, `rowCount[k]` and `colCount[p]` one less; a row that reaches count 1 is
  appended to `rowQueue`; the U row is the pivot alone; i and p are deactivated, `rows[i]`
  emptied, both counts 0. `positionRows[p]` is not touched (lazy).
- It returns false and changes nothing when i is not an active row with count 1 or when its
  entry is 0, NaN or below `floor` (open choice 1).
- The invariant is written on `Workspace` (open choice 3) and the comment of
  `denseMatrix()` now says that it is the active matrix. The code of `denseMatrix()` did not
  change.
- The row's test is E7's lower triangle (2; 1,3; 4,5,6; 7,8,9,10): etas (1/2, 2, 7/2),
  (5/3, 8/3) (compared with the same division), (3/2), (); U rows the pivots alone.
- Lint: as before. Kit `LU-02.4`: 2 files.

## LU-02.5

- Clock: 07:02:59 to 07:05:12 (2 min 13 s; the red run ended at 07:04:37).
- Red (`LU-02.5-red.log`, against a stub that returns 0 and leaves the queues), 114 issues,
  all six tests: `aPermutedTriangularMatrixIsAllSingletons` (12),
  `theAllLogicalBasisTakesMPivots` (16), `theQueuesDrainPositionsFirstInTheOrderQueued` (7),
  `staleQueueEntriesAreSkipped` (7), `aSingletonBelowTheToleranceIsLeftForThePivotSearch`
  (12), `theSingletonPhaseKeepsEveryBasisOfTheFamilyConsistent` (60). Green
  (`LU-02.5-green.log`): 29 tests passed.
- Built: `runSingletons(singularityTolerance: Double = NumericsConstants.sparseLUSingularityTolerance) -> Int`
  and the constant `NumericsConstants.sparseLUSingularityTolerance = 1e-11` in
  `Sources/ZTronLPNumerics/Constants.swift` (the only existing file of `Sources` that
  changed). The loop: while the position queue has an entry left, take the next one; else
  the next row; stop when both are used up; then both queues are emptied. The floor of a
  pivot is `singularityTolerance · largest`. The staleness test is the primitives' own guard
  (not active, or count not 1): the loop counts the pivots they report.
- Tests: the row's two; the order of the queues on a 4 × 4 where the two readings differ
  (pivots in positions 0, 3, 2, 1); stale entries written by hand; the tolerance (E8 (b):
  rows (1, 0), (0, 1e-12) give one pivot and leave row 1 and position 1 active with count
  1; at tolerance 1e-12 two pivots; a row singleton of 1e-12 beside a dense 2 × 2; a stored
  zero at tolerance 0); the 36 bases of the family: `expectConsistent`, no singleton left,
  no entry gained or lost, the rows of B recovered from the active rows, the multipliers
  and the U rows to 1e-12 (E1), at least the logical columns pivoted; the test also
  requires that some basis has a non-empty eta and that some basis is left with a nucleus.
- Lint: as before (the new literal is in `Constants.swift`). Kit `LU-02.5`: 3 files; it is
  the tree as it stands.

## After step 5

- `swift test --filter ZTronLPNumericsTests`: 133 tests in 11 suites passed
  (`numerics-after.log`): the 117 of before and 16 new ones of `SparseLUTests` (1, 2, 3, 4
  and 6 by step). `numerics-names-after.txt` is empty, as before: no failing name, none of
  mine.
- Against `base`: three files differ (`Sources/ZTronLPNumerics/SparseLU.swift`,
  `Sources/ZTronLPNumerics/Constants.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`),
  none is new or deleted. `SparseLU` is named in no other file of `Sources`; nothing is
  `public`. LU-01's 13 tests are unchanged and green.
- No compiler warning in the green logs.
- Every step kept the 8-minute stop; the longest was step 3 (4 min 11 s, under a machine
  load of 20 to 92).
- No test was green before its code. No `#require` in the new tests.

## Open choices (each built as the nearest reading; none asked)

1. **A singleton that cannot be a pivot (E8 (d)).** A singleton whose one entry is 0, NaN
   or below `singularityTolerance · largest` in magnitude is not a pivot: it stays active
   with its count, out of the queues, and is left for the pivot search of LU-03. For that
   the two primitives take `floor: Double = 0` (the smallest magnitude accepted; with the
   default only a zero or a NaN is refused) and return whether they pivoted, and
   `runSingletons` takes `singularityTolerance` with the default 1e-11 from the new
   constant. "Below" is strict, as LU-03.5 words it: an entry at the tolerance is a pivot
   (`DenseLUBasis` refuses at equality). A workspace written by hand that leaves `largest`
   at 0 has floor 0. **LU-04.5 has to pass its own `singularityTolerance` on**:
   `runSingletons()` without an argument uses the default. Other readings: refuse only an
   exact zero here; keep the tolerance in the workspace. Tests:
   `aPositionSingletonOfValueZeroIsNotAPivot`, `aRowSingletonOfValueZeroIsNotAPivot`,
   `aSingletonBelowTheToleranceIsLeftForThePivotSearch`.
2. **A row singleton has no threshold.** It is the pivot whatever the other entries of its
   position are, as row 4 says; the multipliers are then not bounded by 10 (E6 does not
   apply, E8 (e)); E4 says no other entry changes. Test:
   `aRowSingletonIsTakenWhateverTheSizeOfItsPosition` (multiplier 1024).
3. **"Those rows lose the entry": at once.** The invariant, written on `Workspace` and
   tested by `expectConsistent` after every pivot: `rows[i]` holds the active entries of row
   i and nothing else (empty once row i is pivoted: the row has moved to `uRows`; an entry
   in a pivoted position is removed from its row, keeping the row's order);
   `rowCount[i] == rows[i].count` and `colCount[p]` is the number of rows holding an entry
   in p, both 0 for what is pivoted; `denseMatrix()` is therefore the active matrix (zero in
   pivoted rows and positions); `positionRows[p]` alone is lazy: it names every row that
   holds an entry in p and may name rows no longer active or without the entry. This is
   what LU-03.2 (`columnMax` "skipping lazily dropped ones", `entry(row:position:)`) and
   LU-04.2 ("remove those entries") read. The other reading leaves the entry in the row and
   only lowers the count; then `denseMatrix()` and `rows[k].count` would not be the active
   part.
4. **The order of the queues.** Each queue is first in, first out: the seeded part
   ascending, then what the pivots queued in the order they queued it (the order of the
   pivot row's entries, or of the position's list). A position goes before any row, at
   every turn. It is deterministic: nothing but the workspace decides. The other reading
   ("lower index first" among everything queued) needs a heap. Test:
   `theQueuesDrainPositionsFirstInTheOrderQueued`.
5. **`runSingletons()` does not seed.** `seedSingletonQueues()` is called once by the
   caller and replaces the lists; later pivots append; a run ends with both queues empty.
   A caller that never seeds gets 0 pivots from the first run.
6. **`uRows[t]` holds the pivot's own entry**, where the row had it (not first): "as it
   stands" for a position, "the pivot alone" for a row; only so the nonzeros of etas and U
   rows are those of B. The U solve of LU-05.3 has to pass over the entry in
   `pivots[t].position`.
7. **One eta per pivot**, empty for a position singleton; its rows stand in the order of
   the position's list. A stored zero in another row of the position would get the
   multiplier 0 (not filtered; LU-01 keeps zeros out).
8. **Signatures.** Rows and positions are `Int32` arguments; the primitives are
   `@discardableResult … -> Bool` and refuse what is not a live singleton themselves.
9. **Two rows whose one entry is in the same position:** the second is left active with
   count 0 and is not queued (the matrix is singular; reporting it is LU-06's).
   Test: the end of `aRowThatIsNoSingletonIsNotPivoted`.
10. **The tests stay in `SparseLUTests.swift`** (824 lines): the lint has no rule on a
   file's length and the helpers of the file are private to it.

## Findings

- **F1, the design's "in O(nonzeros)" (§5.2, phase 1) does not hold for row singletons
  with this layout.** The values are in the rows alone (LU-01), so each multiplier of
  `pivotRowSingleton` needs a search of its row, and the removal a shift: one removed
  entry costs the length of its row, in all up to the sum of the squared row lengths (a
  dense lower triangle of order m: about m³/6 steps for m²/2 nonzeros). Position
  singletons are O(nonzeros). On rows as short as an LP basis has, the difference is small.
  **No test:** it needs a work counter in `Sources` (no row has one) or a timing; I wrote
  neither and measured nothing. It is my reading of my own loop.
- **F2, row 5's test cannot reach a row singleton.** With positions first, a triangular
  matrix is taken by positions alone (seen: all 200 etas empty). I added the same matrix
  with the position queue emptied by hand (200 row pivots, the etas hold everything off the
  diagonal) and the family test, which requires a basis with a non-empty eta.
- **F3, the red log of step 4 is incomplete** (24 of 45 issue lines): see LU-02.4.
- No defect noticed in code that is not this group's: no `SparseLUFindingTests.swift`.

## Not checked

- A release build (`@testable` needs `-enable-testing`); any target but
  `ZTronLPNumericsTests` (the whole package compiled at each run; other tests not run).
- An argument out of range for the primitives (a trap on an array index); an infinite
  entry (an infinite pivot passes `canBePivot`; an infinite `largest` makes the floor
  infinite and nothing pivots); a NaN or negative tolerance.
- A row that holds two entries in one position (possible after LU-04's fill):
  `expectConsistent` does not look for it, and a position pivot would lower that count twice.
- How many of the 36 bases have a row pivot or a nucleus: the test only requires one of each.
- Time and memory above order 200; the cost of F1.
- The matrix of LU-02.6 (another agent's step).
- The lint on the base copy; the red of step 4 was not run a second time.
- No review, no mutation run, no sub-agent, no Lean, no git command.
