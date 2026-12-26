# Report: group LU-04, steps 1 to 5 (author)

Package: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (debug). Logs:
`/private/tmp/claude-501/s/642156962994/scratchpad/lu04/logs`. Times are UTC, 2026-12-22.
The open choices, the findings and what was not checked are at the end; each step's section
says what the step does NOT yet do.

## First: two primitives of LU-02 were changed

1. **`pivotRowSingleton` (step 2).** Its body from "the eta" to "the row is emptied" moved
   into a private `takePivot(row:slot:)`, which `eliminate` shares; `pivotRowSingleton`
   calls it and then queues, as before. No behaviour changed: the tests of LU-01 to LU-03
   and the confirmation tests of both reviews pass without an edit, and
   `eliminationOnASingletonRowEqualsTheSingletonPivot` compares the two field by field.
2. **`canBePivot` (step 5).** It now also asks `magnitude < .infinity`: an infinite entry
   is no pivot. Before, it was accepted (a NaN never was). This changes
   `pivotPositionSingleton`, `pivotRowSingleton`, `columnMax` and `choosePivot` for a
   matrix that holds an infinity: none of their tests had one (grep before the change;
   all pass after it, unedited). The brief asked for it ("must not be chosen as a
   pivot"). The red run of step 5 shows the old helper accepting one: in
   `anEntryThatIsNotFiniteIsNeverAPivot` the lines `!onInfinity` (`eliminate` on an
   entry that overflowed) and `!byRow && !byPosition` (the two singleton pivots) failed.
   `factorize` itself was never run with the old helper (the red run had a stub), so
   "it would take the infinite pivot" is an inference from those two lines, not a run.
   The comment of `choosePivot` gained the two words "an infinity".

Nothing else that existed was changed: `SparseLU.swift`, `SparseLUTests.swift` and
`Constants.swift` only, plus the new `SparseLUFindingTests.swift` after the last kit.

## Before step 1

- `swift test --filter ZTronLPNumericsTests`: 171 tests in 15 suites, 4 issues
  (`numerics-before.log`, 23 s, nothing to build). `numerics-names-before.txt` holds the four
  names that are red on purpose: `rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros()`
  (`ReviewLU01Tests.swift`), `aRunThatWasNotSeededTakesNothingAndRowLU045DoesNotSaySeed()`,
  `rowLU025SaysLowerIndexFirstWhereTheQueuesAreFirstInFirstOut()`,
  `rowSingletonsCostTheSquareOfALongRow()` (`ReviewLU02Tests.swift`).
- Lint before: 9 lines, none in a file of this group (`lint-before.log`); every step's lint
  log is compared with it before its kit.
- The tests continue in `SparseLUTests.swift`, as extensions of the suite under "Group
  LU-04", not in a file of their own: `handBuilt`, `expectConsistent`, `mixedBasisCases()`,
  `recoveredRows`, the patterns of LU-03 and the `Workspace` alias are private to that file.
- **The machine.** The load average was 16 when I began, 25 to 48 during step 1 and 403 at
  the end of its first build: that build (the red run of step 1, a stub of two empty
  functions and three stored properties) took 609.69 s by its own "Build complete" line.
  It was the only slow one. The builds after it took 8 to 97 s (9.58, 46.99, 96.63, 20.76,
  44.50, 53.40, 28.36, 64.63, 8.04, 29.38, 8.12 s), and steps 2 to 5 ended inside their
  clock. (An earlier version of this paragraph, written during step 1, said that no step
  could meet 8 minutes on this machine: that was wrong, a guess from one build.) Step 1
  is the one step over 8 minutes on the wall; its section gives the build's share.

## LU-04.1

- Clock: 08:06:19 to 08:18:15 on the wall (11 min 56 s). The red run's build alone took
  609.69 s (`LU-04.1-red.log`, "Build complete"; the load average reached 403 while it
  ran); the green run took 17 s in all (build 9.58 s). Outside the first build: about
  1 min 45 s. **By the wall the step is past the 8-minute stop; by the brief's rule (a slow
  build does not count) it is not.** I kept the kit; say if it should not count.
- Red (`LU-04.1-red.log`, against a stub: the three arrays declared and empty, both
  functions with an empty body), 250 issues, all four tests: `theScatterRoundTrips` (109),
  `theScatterLoadsTheActiveEntriesOfARow` (109), `theScatterIsSizedOnceAndHoldsOneRow`
  (22), `theScatterMarksAStoredZeroAndAddsADoubledPosition` (10). Green
  (`LU-04.1-green.log`): 52 tests passed.
- Built in `Workspace`: `var scatter: [Double]` and `var scatterMark: [Bool]`, by position,
  sized m once in `init(m:)`; `var scatterLoaded: [Int32]` (the positions loaded, each once,
  in the row's order: open choice 1); `loadPivotRow(_ i: Int32)` (clears what was loaded,
  then walks `rows[i]`: the value is added into `scatter[p]`, the mark set, the position
  listed once); `clearPivotRow()` (walks `scatterLoaded`, not m). One line more in the
  invariant on `Workspace`: all three are zero, false and empty between two steps.
- The row's test as the row words it ("load then clear leaves both arrays zero and false")
  passes against two empty functions, so `theScatterRoundTrips` also compares the loaded
  state: on each of the 36 bases, for every row, the scatter is the row of `denseMatrix()`,
  the marks are its pattern, the list is the row's positions in the row's order; then the
  clear. The other tests: the sizes for m = 0, 1, 5; a load replaces a load; a row with no
  entry; a clear with nothing loaded; a stored zero is marked; a row that holds a position
  twice loads the sum and lists the position once; after `runSingletons()` on the 36
  bases a pivoted row loads nothing and no pivoted position is loaded.
- **Not yet in this step:** nothing calls the scatter (`eliminate` is step 2, its use of
  the scatter step 3).
- Lint: as before (`LU-04.1-lint.log`). Kit `LU-04.1`: 2 files.

## LU-04.2

- Clock: 08:19:13 to 08:22:39 (3 min 26 s; builds 46.99 s and 96.63 s).
- Red (`LU-04.2-red.log`, against a stub that returns false and changes nothing), 89
  issues, all five tests: `eliminationOnASingletonRowEqualsTheSingletonPivot` (39),
  `eliminationOnAPositionSingletonEqualsThePositionPivot` (16),
  `theFirstHalfRecordsThePivotTheURowAndTheEta` (15),
  `anEliminationThatCannotPivotChangesNothing` (10),
  `theFirstHalfQueuesWhatIsLeftWithOneEntry` (9). Green (`LU-04.2-green.log`): 57 tests
  passed.
- Built: `eliminate(row: Int32, position: Int32, floor: Double = 0) -> Bool`
  (`@discardableResult`), the first half: the guards, then `takePivot`, then the queues.
- **A primitive of LU-02 changed (no behaviour change, its tests untouched and green):**
  the body of `pivotRowSingleton` after its guards moved into a private helper,
  `takePivot(row:slot:)`, written for a row of any length (the U row is the row as it
  stands; `colCount` falls along the whole row), and `pivotRowSingleton` now calls it and
  queues the rows of the eta with count 1 after it (it queued them inside the loop: the
  same rows in the same order, since a row is in an eta once). `eliminate` calls the same
  helper, so the first half is not written twice. `pivotPositionSingleton` is untouched.
- Refusal (the brief's question): `eliminate` returns a `Bool`, as LU-02's primitives, not
  a precondition: false, and nothing changes, when the row or the position is not active,
  when the row holds no entry in the position, and when the entry is 0, NaN or below
  `floor` in magnitude (`canBePivot`, LU-02's judge; `floor` defaults to 0 and `factorize`
  passes `singularityTolerance · largest`). Why a `Bool`: the two primitives it has to
  equal answer that way, and `factorize` can stop on it instead of looping.
- Queues: at the end of the step, the positions of the pivot row (the U row's order) that
  are active with count 1, then the rows of the eta with count 1. Written once here; steps
  3 and 4 put the update before it, so the counts it reads are final.
- Tests: the row's (the lower triangle of E7, pivot for pivot against `pivotRowSingleton`,
  the whole workspace compared bit for bit by a new helper `differences`, also on 5
  shuffles of the lists); the same against `pivotPositionSingleton` on an upper triangle
  (E3), with two positions queued in the row's order; a 4 × 4 with a pivot row of three
  entries and an eta of two rows, chosen with no fill and no cancellation so that its
  expectations stay true in steps 3 and 4; the queues, and twins (count 0: active, not
  queued); the refusals (no entry, 0, −0, NaN, below the floor, at the floor, a pivoted
  row, a pivoted position, the flags by hand), each with "nothing changed" by `differences`.
- **Not yet in this step:** the rows of the eta keep their other entries unchanged (no
  update, no fill, no drop): after a pivot on a row with more than one entry the active
  matrix is not the Schur complement until step 3. The scatter is not used. The doc
  comment of `eliminate` says so.
- Lint: as before (`LU-04.2-lint.log`). Kit `LU-04.2`: 2 files.

## LU-04.3

- Clock: 08:24:37 to 08:26:47 (2 min 10 s; builds 20.76 s and 44.50 s).
- Red (`LU-04.3-red.log`, against the code of step 2: the first half alone), 61 issues, all
  four tests: `everyStepOnTheFamilyIsTheDenseStep` (35),
  `fillIsAppendedToTheRowAndToThePositionsList` (10),
  `fillIntoAPositionThatStillNamesTheRowListsItTwice` (10),
  `oneEliminationLeavesTheSchurComplement` (6). Green (`LU-04.3-green.log`): 61 tests
  passed.
- Built in `eliminate`: `loadPivotRow(i)` after the guards (before the first half moves
  the row to U); after `takePivot`, for each (row, multiplier) of the eta, the private
  `subtractPivotRow(from:multiplier:pivotPosition:)`; the queues; `clearPivotRow()`.
  `subtractPivotRow`: one walk over row k (an entry in a marked position becomes
  `value − multiplier · scatter[p]` in place, keeping its slot, and the mark is taken off),
  one walk over the loaded positions (a position still marked, other than the pivot's, is
  fill: `Entry(q, −multiplier · scatter[q])` appended to `rows[k]`, k appended to
  `positionRows[q]`, both counts raised; every mark is put back). Cost: the length of row
  k plus the length of the pivot row.
- **The invariant after a fill into a position whose list still names the row** (the
  brief's question; written on `Workspace`): the list is not searched, so the row is named
  twice. A second naming is not a second entry: a row holds at most one entry in a
  position (fill is appended only where the walk over the row found none), the counts
  count entries, and every reader of a list reads the row's one entry or finds it gone
  (`columnMax` is a maximum; `choosePivot` meets the same candidate twice and its total
  order keeps the first; `takePivot` removes the entry at the first naming and finds none
  at the second; the position singleton stops at the first row found). Test:
  `fillIntoAPositionThatStillNamesTheRowListsItTwice` (the list becomes [0, 1, 2, 3, 1];
  counts, `columnMax`, `entry`, `sparsestPositions`, the choice against `referencePivot`,
  and a later pivot in that position: one multiplier for row 1). The other way (take the
  row out of the list at a drop) costs a scan of the list per drop and is not what §5.2
  says ("dropped lazily"). In this step's kit only a workspace written by hand can have
  such a list (no drop exists before step 4).
- Tests: the row's (E7, exact: multipliers 2 and 4, Schur complement [[1,1],[3,5]]; and
  the pivot (2, 1) of the same matrix against the dense step and against the fractions,
  to 1e-14); a 5 × 5 with four fill entries written out (slots, order of fill, the
  positions' lists, both counts, rows not in the eta untouched, E1 exact); the stale
  list; the family: the 20 bases of order 40 or less, each eliminated to the end by
  `choosePivot` and `eliminate` alone, with, after every step, the active matrix against a
  dense step written apart in the test (`denseStep`, ≤ 1e-14), the counts against the
  nonzeros, E5's bound on the entries gained, the scatter cleared, and at the end m
  pivots, E6's bound on every multiplier (≤ 10) and E1 (the rows of B to 1e-10).
- **Not yet in this step:** nothing is dropped. An update that cancels exactly leaves a
  stored zero in the row, with its counts; a fill whose product is zero is appended as a
  stored zero. Nothing is queued on a cancellation. There is no `dropTolerance` parameter.
- Lint: as before (`LU-04.3-lint.log`). Kit `LU-04.3`: 2 files.

## LU-04.4

- Clock: 08:28:54 to 08:31:36 (2 min 42 s; builds 53.40 s and 28.36 s).
- Red (`LU-04.4-red.log`, against a stub: the constant, and the parameter `dropTolerance`
  declared and not read), 105 issues, all six tests:
  `anEntryBelowTheDropToleranceIsRemovedAndOneAtItStays` (50),
  `cancellationsOnSignMatricesLeaveNoStoredZero` (24),
  `aCancelledEntryIsDroppedAndQueuesASingleton` (13),
  `fillBelowTheDropToleranceIsNotAppended` (9),
  `aDropThatEmptiesARowOrAPositionQueuesNothing` (5), `aDroppedEntryCanComeBackAsFill`
  (4). Green (`LU-04.4-green.log`): 67 tests passed.
- Built: `NumericsConstants.sparseLUDropTolerance = 1e-14` in `Constants.swift` (rule D14);
  `eliminate(row:position:floor:dropTolerance:)` with that default;
  `static isDropped(_:dropTolerance:)`: `value == 0 || value.magnitude < dropTolerance`;
  in `subtractPivotRow`, an updated entry that is dropped leaves the row (the entries
  after it move up, in order; `rowCount[k]` and `colCount[p]` one less; the position's
  list is not touched), and a product that would be fill and is dropped is not appended.
  The queues of step 2 now read the counts after the drops: nothing else was needed.
- What the rule is (open choices 5 to 7): strict "below"; absolute; applied to every
  value the step computes, an update in place and a fill alike; an exact zero goes at any
  tolerance, also 0 or negative; an entry the step does not compute (a position where the
  pivot row holds none) is not looked at; a NaN or an infinity is not dropped.
- **HiGHS, read in `highs/util/HFactor.cpp` (`buildKernel`, section 2.4.2, lines 1260 to
  1272):** `value -= my_pivot * mwz_column_array[iRow]; if (fabs(value) < kHighsTiny)
  { value = 0; nCancel++; }` with `kHighsTiny = 1e-14` (`lp_data/HConst.h`): the same
  test, strict and absolute, on an updated entry, which is then removed (2.4.3) with its
  row count. Fill is inserted without the test (2.4.4.2, `colInsert(iCol, iRow, -my_pivot
  * mwz_column_array[iRow])`): there this group differs (open choice 6). HiGHS factors
  the scaled LP; whether the basis this package hands over is scaled is not this group's
  to say (finding F2).
- Tests: the row's (E7's second example: the 2 of (1, 1) cancels; row 1 and position 1
  are queued; the list of position 1 still names row 1; the singleton phase then takes
  position 1 and position 2; E1 exact); the tolerance on 12 trials with an update of
  exactly ±2⁻⁴⁶, ±2⁻⁴⁷, ±0.25 or 0 (the default; at the tolerance: kept; one ulp above:
  dropped; tolerance 0 keeps 2⁻⁴⁷ and still drops an exact 0, as does −1), each with E8
  (c): the row the factors give back differs from B by exactly the dropped value, there
  and nowhere else; fill of −2⁻⁴⁸ not appended at the default and appended at 0; a stored
  zero in the pivot row and one in the pivot's position (multiplier 0) spread nothing;
  rows (1,2), (2,4): row 1 and position 1 active with count 0, nothing queued,
  `choosePivot` nil; a drop, then a fill in the same place (the list names the row
  twice, both queues hold it twice, one pivot is taken); 24 matrices of −1, 0, 1 of
  order 6 to 29, each step against the dense step and the counts against the nonzeros.
- **Not yet in this step:** nothing drives the steps (`factorize` is step 5); `fillRatio`
  does not exist; a non-finite entry can still be chosen as a pivot (an infinite one:
  `canBePivot` accepts it until step 5).
- Lint: as before (`LU-04.4-lint.log`); the literal is in `Constants.swift` only. Kit
  `LU-04.4`: 3 files.

## LU-04.5

- Clock: 08:36:02 to 08:39:34 (3 min 32 s; builds 64.63, 8.04, 29.38 and 8.12 s).
- Red, against a stub (`fillRatio` and `factorized` declared, `factorize` returning
  `pivots.count` and doing nothing, `canBePivot` as LU-02 left it). **The first red run
  (`LU-04.5-red-first.log`, 175 issues) left one of the seven tests green:**
  `theFactorsDoNotDependOnInsertionOrder` compared zero pivots with zero pivots. I added
  the line `#expect(count > 0 && lines.count == count …)` to it and ran red again
  (`LU-04.5-red.log`): 206 issues, all seven red: `everyBasisOfTheFamilyFactorsCompletely`
  (82), `smallMatricesFactorCompletely` (45), `theFactorsDoNotDependOnInsertionOrder` (31),
  `factorizeSeedsTheQueuesAndPassesItsArgumentsOn` (15),
  `factorizeAlternatesTheSingletonsWithTheSearch` (13),
  `anEntryThatIsNotFiniteIsNeverAPivot` (11), `factorizeStopsWhereNoPivotIsLeftAndRunsOnce`
  (9). The insertion-order test is red only by that guard: its comparison of the factors
  across shuffles was never seen to fail (see "Not checked").
- Green: 74 tests passed (`LU-04.5-green-first.log`). Then one change to a test after
  green: `everyBasisOfTheFamilyFactorsCompletely` ran the family up to order 90 (I had
  feared its time); I took the bound off, so it runs the whole family (order 4 to 160),
  and ran again: 74 passed, that test in 1.76 s (`LU-04.5-green.log`, the log the kit
  stands on).
- Built: `factorize(pivotThreshold:dropTolerance:singularityTolerance:) -> Int`, no
  defaults, as the row writes it: `seedSingletonQueues()`, then
  `runSingletons(singularityTolerance:)`, `choosePivot`, `eliminate(row:position:floor:
  dropTolerance:)` with the floor `singularityTolerance · largest`, until m pivots, `nil`,
  or a refusal by the step (which the search rules out; the loop ends rather than spins);
  returns `pivots.count`. Stored `fillRatio: Double` (1 at `init`) and `factorized: Bool`.
  `canBePivot` refuses an infinity (see "First").
- **The seeding** (the open finding of the review of LU-02): `factorize` seeds, once,
  before its first singleton phase; pinned by a row singleton of 2⁻¹⁰ beside entries of 1
  (first pivot (0, 0), multipliers 1024 and 1024: the search would not take it) and by the
  all-logical basis (25 position singletons, no eta). The review's test
  `aRunThatWasNotSeededTakesNothingAndRowLU045DoesNotSaySeed` stays red: it calls
  `runSingletons()` by itself and reads the row's text, and neither changed. No finding
  test of either review turned green.
- **`fillRatio`**: (multipliers of all etas + entries of all U rows, each with its pivot's
  own entry) / (nonzeros of B). The nonzeros of B are counted at the start of the call:
  the active entries plus what is already in the factors, so singleton pivots taken by
  hand before the call are counted on both sides. 1 for a matrix with no entry (m = 0, or
  m = 3 and nothing stored): 0/0 is not returned. Short of m pivots it counts the factors
  as far as they go (the unusable pattern: 2 pivots; the test pins the ratio as the
  count of the factors so far over the 20 nonzeros of B, I did not note its value). Exact values pinned: 1
  (dense 3 × 3, a triangle, the logical basis), 7/6 (a matrix where every pivot fills),
  6/7 (E7's second example: finding F1).
- **m = 0**: returns 0, nothing traps. **Called twice**: the second call returns the same
  count and changes nothing, whatever its arguments (compared field by field).
- **Non-finite values.** An entry that an update makes infinite (1e308 + 2e308) stays in
  its row and is never a pivot: `factorize` returns 2 of 3 with row 1 and position 1
  active. A matrix that holds an infinity from the start has `largest` infinite, so the
  floor is infinite and nothing is a pivot: 0. A NaN in B is passed over by `largest`
  (`max(largest, NaN)` is `largest`), is never a pivot, and spreads: 2 of 3, the NaN's row
  and position left active. Nothing traps in any of these. Not pinned: a NaN or a
  negative number as an argument of `factorize`.
- **Determinism under shuffles** (the brief's question). Measured: 31 workspaces (11
  patterns, 20 family bases of order ≤ 40), 6 shuffles each, 186 in all: the same number
  of pivots, and per pivot the same row, position, value, multipliers and U entries, bit
  for bit; the fill ratio equal. 1 of the 186 took its pivots in another order. This is
  not proved, and it is false for a singular matrix: finding F3. My argument for the
  complete case (not in Lean, so nothing is built on it): position singletons only make
  position singletons, row singletons only row singletons, positions go first, two
  singletons compete only when two positions have their one entry in the same row (or two
  rows in the same position), which makes the matrix singular; the search breaks its ties
  by index (LU-03); an update is computed entry by entry.
- **Not yet in this step, and not this group's steps 1 to 5:** `denseProduct()` and the
  random family of LU-04.6; the solves; which rows and positions are left when the count
  is below m (LU-06); `init(basic:lp:pivotThreshold:…)` with the defaults (LU-05.1).
- Lint: as before (`LU-04.5-lint.log`). Kit `LU-04.5`: 3 files.

## After step 5

- `swift test --filter ZTronLPNumericsTests` (`numerics-after.log`, before the finding
  tests were written): 197 tests in 15 suites, 4 issues; `numerics-names-after.txt` is
  byte for byte `numerics-names-before.txt`. 171 before + 26 of this group (4, 5, 4, 6, 7).
- Then `SparseLUFindingTests.swift` (3 bare tests, red: `findings-red.log`). With it
  (`numerics-final.log`): 200 tests in 16 suites, 7 issues: the four of before and my
  three (`numerics-names-final.txt`). `SparseLUTests` passes in full. Lint as before
  (`final-lint.log`).
- `SparseLU` is used by no other source file (grep: `SparseLU.swift`, `Constants.swift`,
  the three test files; `ZTronLPBenchmarks/main.swift` only names `SparseLUBasis` in a
  heading string).

## Open choices

1. **The scatter has a third array**, `scatterLoaded` (the positions loaded, each once, in
   the row's order), so `clearPivotRow()` walks the row and not m; `loadPivotRow` clears
   first. A position that a row holds twice is added (as `denseMatrix()` does) and listed
   once; a stored zero is marked. The row names two arrays.
2. **`eliminate` returns `Bool`** (discardable) and has a `floor` (default 0): it refuses,
   changing nothing, an inactive row or position, a position the row does not hold, and a
   value `canBePivot` refuses. Not a precondition: a caller can ask. An index out of range
   traps, as everywhere in the type.
3. **The queues are written once, at the end of the step**, from the counts after fill and
   drops: positions of the U row with one entry (row order), then rows of the eta with
   one. A row or position left with none stays active and is not queued.
4. **Fill is appended to the position's list without a search**: a row that the list
   still names (its entry there was taken out earlier) is named twice. The invariant now
   says so; `pivotPositionSingleton`, `takePivot`, `columnMax` and the search read each
   naming and find the entry or not, so a second naming is passed over or (in the search)
   the same candidate twice. A list is never compacted: its length can pass m.
5. **"Below" is strict and absolute**: `magnitude < dropTolerance`; an entry of exactly
   the tolerance stays. HiGHS: the same (`fabs(value) < kHighsTiny`, 1e-14).
6. **A fill is tested like an update.** HiGHS tests only an entry that existed and
   inserts fill of any size. Mine is the reading of "entries below `dropTolerance`
   dropped" (§5.2); the other needs one line less. E8 (c) covers both.
7. **An exact zero is dropped at any tolerance**, also 0 or a negative one (no stored
   zero after a cancellation); **a NaN or an infinity is kept**.
8. **`factorize` has no default arguments** (the row gives none; the defaults are row
   LU-05.1's). `eliminate` has the default 1e-14 for its tolerance, from `Constants.swift`.
9. **`fillRatio`** counts each U row with its pivot, is 1 before `factorize` and for a
   matrix with no entry, and is the ratio so far when the count is short of m.
10. **`factorize` runs once per workspace** (`factorized`); a second call is not an error.
11. **Non-finite**: `canBePivot` changed (see "First"); `factorize` returns the count of
    finite pivots it could take, never throws and never traps; it does not say that it
    saw a non-finite entry.
12. **The tests are in `SparseLUTests.swift`**, not a file of their own (private helpers).
13. **Row LU-04.5 says "alternate `runSingletons()`"**: built as seed once, then
    `runSingletons(singularityTolerance:)` with the call's tolerance.

## Findings

Each has a bare red test in `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift`
(suite `SparseLUFindingTests`, `findings-red.log`) unless it says otherwise. None repaired.

- **F1 (rows LU-04.6 and LU-07.3, wording; DEF-07 reads the ratio too).** They expect
  `fillRatio` ≥ 1. An entry that cancels is in B and not in the factors: E7's second
  example factors with 6 nonzeros for the 7 of B, 0.857.
  `theFillRatioIsAtLeastOneAsRowsLU046AndLU073Say`.
- **F2 (§5.2, medium for me to judge, the owner's rule on healthy cases applies).** The
  drop tolerance is absolute, the singularity tolerance relative. 1e-15 · [[2, 1], [1, 2]]
  (condition number 3) is reported with 1 pivot of 2 at the defaults: its update,
  1.5e-15, is dropped. HiGHS has the same absolute 1e-14, on a scaled matrix. Whether the
  basis reaches this type scaled is not said in §5.2. I did not look for a model of the
  corpus where it happens. `aWellConditionedMatrixOfSmallEntriesIsFactored`.
- **F3 (my own wording in step 5, and a limit of the determinism).** The doc comment of
  `factorize` says the factors do not depend on the order of the entries inside a row,
  without a condition. On a singular matrix they do: rows (1, 2, 3), (0, 4, 5), (0, 0, 0):
  after the pivot on (0, 0) positions 1 and 2 are both singletons of row 1, and the one
  row 0 names first is taken: pivots at positions [0, 1] or [0, 2]. The count is 2 either
  way. It matters to LU-06 (which position is repaired). I left the comment as the kit
  has it (a kit is made once); the correction is "for a matrix factored completely;
  measured, not proved". `thePivotsOfASingularMatrixDoNotDependOnTheOrderInsideARow`.
- **F4 (row LU-04.1, wording, no test).** `theScatterRoundTrips` as the row words it
  (load, clear, "both arrays as before") passes against two empty functions: before and
  after are both all zero. My test also reads the arrays between the two calls.
- **F5 (row LU-04.5, wording, no test of mine).** The row does not say seed; the review
  of LU-02 holds the red test for it. The row also says "until m pivots or `nil`" and
  nothing about a second call, m = 0, or non-finite entries: open choices 9 to 11.

## Not checked

- No release build; no test of another target (only `ZTronLPNumericsTests`); no timing
  beyond the test durations in the logs; no size above order 160.
- The comparison in `theFactorsDoNotDependOnInsertionOrder` was never seen to fail on a
  wrong implementation (no mutation run, by the brief); F3 shows it can fail in principle.
- Arguments out of range, a NaN or negative tolerance or threshold passed to `factorize`,
  a row with a doubled position through `eliminate` (only through the scatter).
- Whether a drop makes a nonsingular basis of the corpus fall short of m (F2), and what a
  list that names rows twice costs on a large nucleus (open choice 4).
- Step 1's first build made its wall clock 11 min 56 s (609.69 s of it the build): the
  one step over 8 minutes. Steps 2 to 5: 3 min 26 s, 2 min 10 s, 2 min 42 s, 3 min 32 s.
- No review, no mutation run, no Lean, no git command that writes, no sub-agent. Nothing
  outside `pkg/Sources`, `pkg/Tests`, `lu04/logs`, `lu04/authors` was written; no
  background job is left.
