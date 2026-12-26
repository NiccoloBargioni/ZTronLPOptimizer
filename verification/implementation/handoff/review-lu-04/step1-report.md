# Review of step LU-04.1 (the scatter arrays), this step alone

Reviewer: `claude-opus-5-6` (the row names Opus 5.5 · high).
Tests: `tree/Tests/ZTronLPNumericsTests/ReviewLU04Step1Tests.swift`: 7 tests, 1 red (the
finding), 6 green (`review.log`).

## Finding

**1. Low. `Sources/ZTronLPNumerics/SparseLU.swift`, the comment on `Workspace` ("The
invariant between two pivots (group LU-02; `expectConsistent` of the tests):"), line 34 of
the kit of step 1.** The step added the line "`scatter` and `scatterMark` are all zero and
all false, and `scatterLoaded` is empty" to a list whose heading names `expectConsistent` as
its check. `expectConsistent` (`SparseLUTests.swift`, line 348) reads none of the three
arrays, in this kit or after step 5. The heading was true of the list before the step.
- Effect: none on the factors. A later group that calls `expectConsistent` (LU-05, LU-06)
  would believe the scatter checked. The property itself holds (see below) and other tests of
  the group check it (`everyStepOnTheFamilyIsTheDenseStep` and others).
- The brief's scale calls a false sentence medium; I grade it low because it is a pointer to
  a test helper and says nothing false about the code.
- How I know: read it; the test reads both files.
- Smallest repair: one line in `expectConsistent` that reads `workspace.scatter`,
  `workspace.scatterMark` and `workspace.scatterLoaded`. Its callers after a load clear first.
- Test: `theNamedCheckOfTheInvariantReadsTheScatter`.

## Checked and found sound

- **The row as worded.** Met: the two arrays by position, `loadPivotRow(_ i:)`,
  `clearPivotRow()`, and `theScatterRoundTrips` on all 36 `mixedBasis` cases.
- **Open choice 1, `scatterLoaded`: safe.** The other reading (two arrays, `clearPivotRow()`
  walking `rows[i]`) does not work with `eliminate`: `takePivot` has emptied `rows[i]` by the
  time the clear runs, so it would have to walk `uRows[t]` or be given the row. The list costs
  one append per entry.
- **Cost (ran, processor time of the thread).** 20,000 load/clear pairs of rows of 3 entries:
  0.0325 s at m = 200, 0.0357 s at m = 20,000, ratio 1.10 (other runs 0.82 to 1.17). With a
  clear or a load that walks m, 500 pairs give a ratio of 114 or 102. The test runs 500 pairs,
  bound 15 (0.69 in the last run).
- **A position held twice.** The brief's parenthesis is not what happens: a column named twice
  stands in two positions, one entry each (`aColumnNamedTwiceIsLoadedInTwoPositions`), and
  `SparseCSC.fromTriplets` merges doubled entries. So only a workspace written by hand, or a
  `SparseCSC` built through its memberwise initializer with a row index repeated in a column,
  has such a row. For a position other than the pivot's the loaded sum is what step 3 needs:
  the result is the Schur complement of `denseMatrix()`, with one update and one fill
  (`theLoadedSumAndAMarkedZeroGiveTheSchurComplement`).
- **A marked zero** (stored, or two entries that add up to 0) spreads nothing in step 3, at
  the default drop tolerance and at 0: a fill of 0 is dropped whatever the tolerance (same
  test). The build and the drops leave no stored zero, so this too needs a row written by hand.
- **Marks left behind.** A pivoted row is empty and loads nothing. An index out of range traps
  at `rows[Int(i)]`, after the clear and before any mark (read). A row made inactive by hand
  with its entries still in place would be loaded; no call of the type makes one (read).
- **The invariant after every mutating call.** On 60 small matrices (regular, singular, with
  cancellations; one with a NaN and an infinity): clear after the seeding, both singleton
  pivots, taken and refused steps, `runSingletons`, `factorize`
  (`theScatterIsClearAfterEveryMutatingCall`, run on the tree after step 5). In the kit of
  step 1 only `loadPivotRow` and `clearPivotRow` write the arrays and nothing calls them
  (read), so there it holds for every call but `loadPivotRow` itself, whose purpose is to load.
- **Values that are not finite** load as they are and leave nothing behind
  (`valuesThatAreNotFiniteLeaveNothingBehind`).
- **F4 confirmed** (ran): with an empty `loadPivotRow`, `theScatterRoundTrips` is red (37
  issues) because it reads the loaded state. As the row words it, it would pass.
- **LU-01 to LU-03.** The step's diff removes no line of a test and changes no function that
  existed. All `SparseLUTests` pass on the restored tree. `SparseLU*` and `ReviewLU*`
  together: 114 tests, 11 red: the 10 known ones and mine (`lu-all.log`).

## Mutants (all ran, on the tree after step 5, `SparseLUTests` and my file)

| Mutant | Red in `SparseLUTests` | Red in my file |
|---|---|---|
| 1 empty `loadPivotRow` | 20 tests | 3 |
| **2 `clearPivotRow` also walks all m positions** | **none: survives** | `clearingTouchesOnlyTheLoadedPositions`, `aLoadAndAClearCostTheRowAndNotTheOrder` |
| 3 a load does not clear first | 2 | 2 |
| 4 `scatter[p] = value` for `+=` | 1 | 1 |
| **5 clear by `scatter[p] -= scatter[p]`** (leaves a NaN after an infinity or a NaN) | **none: survives** | `valuesThatAreNotFiniteLeaveNothingBehind`, `theScatterIsClearAfterEveryMutatingCall` |
| 6 a stored zero is not marked | 1 | 0 |
| 7 a doubled position is listed twice | 1 | 1 |
| 8 a load that walks all m positions | 1 (only through the order of a doubled row, not the cost) | the cost test |
| 9 clear leaves the values | 14 | 6 |
| 10 clear leaves the list | at least 14 (run stopped: the ever-growing list never let it end) | at least 1 |

Mutant 2 is the row's own words "walking the row, not m": no test of the group pins them.
That is a gap in the tests, not in the code, and my two tests close it.

The mutants were switched by an environment variable in one edited `SparseLU.swift`; the file
was put back and `cmp` against `scratch/SparseLU.swift` is clean. `Constants.swift` was not
touched. Five test processes of mine that a time limit had orphaned were stopped; none is left.

## For other steps (read, no test)

- Step 3: the comment on `scatterMark` ("the loaded row holds an entry in position p") does
  not hold inside `subtractPivotRow`, which takes marks off and puts them back. The comment
  there says so; the property's does not.
- Steps 2 and 3: `takePivot` takes only the first of two entries a row holds in the pivot's
  position. It needs a `SparseCSC` with a repeated row index in a column, which its
  initializer does not check.

## Not checked

- No release build, no lint, no target but `ZTronLPNumericsTests`, and there only the
  `SparseLU*` and `ReviewLU*` suites.
- The kit of step 1 was read, not built by itself: every run is on the tree after step 5.
- No basis of a real LP; no order above 160 but the cost test (20,000).
- An index out of range was read, not run (it traps).
