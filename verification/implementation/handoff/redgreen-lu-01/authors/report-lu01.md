# Report: group LU-01, steps 1 to 5 (author)

Package: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (debug). Logs:
`/private/tmp/claude-501/s/642156962994/scratchpad/lu01/logs`. Times are UTC, 2026-12-22.

## Before step 1

- `swift test --filter ZTronLPNumericsTests`: 104 tests in 10 suites passed
  (`numerics-before.log`; the build alone took 155 s with nothing changed, machine load 21).
- `numerics-names-before.txt` is empty: no test of the target fails before.
- The other suites of the target import `ZTronLPNumerics` without `@testable`.
  `SparseLUTests.swift` uses `@testable import ZTronLPNumerics`: `Workspace` and `Entry` are
  internal, as the rows say, and nothing was made public for the tests. A testable import
  works in a debug build; a release run of this suite needs `-enable-testing`
  (`swift test -c release -Xswiftc -enable-testing`), as the other targets that use it. Not run.

## LU-01.1

- Clock: 06:28:45 to 06:31:50 (3 min 05 s; 156 s of it the first build with the new file).
- Red (`LU-01.1-red.log`): `aFreshWorkspaceIsEmpty` failed with 2 issues (the stub's
  `init(m:)` left both lists empty). Green (`LU-01.1-green.log`): 1 test passed.
- Built: `struct SparseLU: Sendable` (internal, `let m: Int`), nested `SparseLU.Workspace`
  (`Sendable`) with nested `Entry` (`Sendable`, `var position: Int32`, `var value: Double`),
  `let m`, `var rows: [[Entry]]`, `var positionRows: [[Int32]]`, `init(m:)`.
- Lint: 9 lines, none names `SparseLU` or a file of mine (`LU-01.1-lint.log`). I did not run
  the lint on the base copy (it has no `Scripts`); the later steps are compared with this log.
- Kit `LU-01.1`: 2 files.

## LU-01.2

- Clock: 06:32:47 to 06:33:43 (56 s; builds 29 s and 5 s).
- Red (`LU-01.2-red.log`, against a stub `init(basic:lp:)` that only called `init(m:)`):
  `structuralColumnsFillTheWorkspace` (36 issues), `aStructuralColumnNamedTwiceIsCopiedTwice`
  (3), `aStoredZeroIsNotAnEntry` (5). Green (`LU-01.2-green.log`): 4 tests passed.
- Built: `Workspace.init(basic:lp:)` for structural columns: positions walked ascending, every
  stored entry of column `basic[p]` of `lp.a` that is not zero (open choice 4) appended as `Entry(p, value)` to `rows[i]` and
  `i` to `positionRows[p]`; a column at or past `n` is skipped (step 3).
  `precondition(basic.count == lp.m)`, as `DenseLUBasis.refactor` and `SparseQRBasis.refactor`.
- Test family: `mixedBasisCases()` in the test file is the family of
  `BasisFactorizationTests.randomBasesMatchDenseSolve`: (m, density) = (4, 0.5), (12, 0.05),
  (12, 0.9), (40, 0.1), (40, 0.6), (90, 0.03), (90, 0.3), (160, 0.02), (160, 0.15); trial 0…3
  with shares 1.0, 0.7, 0.4, 0.1; `seed = m·1000 + trial` for `matrixLP`, `seed + 7` for
  `mixedBasis`: 36 bases. The row's test takes the 9 with share 1.0 and checks that each is
  all structural. `expectReproducesBasisMatrix` compares positions and values of every row
  (exactly, ascending position) and every `positionRows[p]` (ascending row) with `basisMatrix`.
- Lint: unchanged from step 1 (`LU-01.2-lint.log`). Kit `LU-01.2`: 2 files.

## LU-01.3

- Clock: 06:34:08 to 06:34:40 (32 s; builds 2 s and 7 s).
- Red (`LU-01.3-red.log`, against the code of step 2, which skipped a logical column):
  `logicalColumnsAreMinusUnit` (64 issues), `aLogicalColumnNamedTwiceIsCopiedTwice` (4); the
  four earlier tests stayed green. Green (`LU-01.3-green.log`): 6 tests passed.
- Built: a column `n + i` in position p appends `Entry(p, −1)` to `rows[i]` and `i` to
  `positionRows[p]`.
- The row's test: the all-logical basis of `matrixLP(rows: 25, density: 0.3, seed: 1)` in
  order and reversed (one entry −1 per row, at the position that names the row's logical
  column), then all 36 bases of the family against `basisMatrix`; the test also checks that
  the family holds a basis with both kinds of column.
- Lint: unchanged (`LU-01.3-lint.log`). Kit `LU-01.3`: 2 files.

## LU-01.4

- Clock: 06:35:10 to 06:36:02 (52 s; builds 24 s and 5 s).
- Red (`LU-01.4-red.log`, against a stub: the three properties declared, zero in `init(m:)`,
  not filled by `init(basic:lp:)`): `countsMatchTheBasisMatrix` (180 issues: 5 for each of the
  36 bases), `theCountsLeaveOutAStoredZero` (3), `largestOfATinyBasisIsItsLargestMagnitude`
  (3). **Green before the code, a confirmation:** `aFreshWorkspaceCountsNothing` (the stub
  already has to set the zeros for `init(m:)` to compile). Green (`LU-01.4-green.log`): 10
  tests passed.
- Built: `var rowCount: [Int]`, `var colCount: [Int]`, `var largest: Double`; `init(m:)`
  sets zeros; `init(basic:lp:)` ends with one pass: `rowCount[i] = rows[i].count`,
  `colCount[p] = positionRows[p].count`, `largest` = the largest `value.magnitude` over the rows.
- Lint: unchanged (`LU-01.4-lint.log`). Kit `LU-01.4`: 2 files.

## LU-01.5

- Clock: 06:36:33 to 06:37:20 (47 s; builds 23 s and 5 s).
- Red (`LU-01.5-red.log`, against a stub `denseMatrix()` that returned m empty rows):
  `denseMatrixEqualsBasisMatrix` (36 issues, one per basis), `denseMatrixReadsTheRowsAlone`
  (1). **Green before the code, a confirmation:** `anEmptyBasisBuildsAnEmptyWorkspace`: the
  case m = 0 needed no code of its own; the initializers of steps 1 to 4 already give an
  empty workspace, and the stub's dense matrix of 0 rows is the right one.
  Green (`LU-01.5-green.log`): 13 tests passed.
- Built: `Workspace.denseMatrix() -> [[Double]]`: m rows of m values, `[i][p]` the value of
  row i in position p; it reads `rows` alone and adds entries that name the same position.
- m = 0 is tested three ways: `matrixLP(rows: 0, …)` (n = 0), a problem with 0 rows and 3
  columns, and `Workspace(m: 0)`.
- Lint: unchanged (`LU-01.5-lint.log`). Kit `LU-01.5`: 2 files; it is the tree as it stands.

## After step 5

- `swift test --filter ZTronLPNumericsTests`: 117 tests in 11 suites passed
  (`numerics-after.log`): the 104 of before and the 13 of `SparseLUTests`.
- `numerics-names-after.txt` is empty, as `numerics-names-before.txt`: no failing name before
  or after, none of mine.
- Against `base`: the only differences under `Sources` and `Tests` are the two new files. No
  existing file changed; no engine uses `SparseLU`; nothing is `public`.
- No compiler warning names `SparseLU` in the green logs.
- No defect noticed in code that is not this group's: no `SparseLUFindingTests.swift`.
- All five steps kept the 8-minute stop; the longest was step 1 (3 min 05 s, 156 s of it one
  build under a machine load of 21).

## Open choices (each built as the nearest reading; none asked)

1. **Nesting.** `Workspace` is `SparseLU.Workspace` and `Entry` is
   `SparseLU.Workspace.Entry`. The row's test writes `Workspace(m: 4)`: the test file has
   `private typealias Workspace = SparseLU.Workspace`. The other reading is two file-scope
   types. LU-12.1 writes `[[Entry]]` inside `SparseLU`: with this nesting that is
   `[[Workspace.Entry]]` there.
2. **Order inside the lists.** `rows[i]` is in ascending position and `positionRows[p]` in
   ascending row. Both readings of the brief give the same order here: positions are walked
   ascending, and `SparseCSC` keeps the rows of a column sorted. The tests pin the order
   (`expectReproducesBasisMatrix`). A matrix built with `SparseCSC.init` and unsorted rows
   inside a column would give `positionRows[p]` in storage order: not tested.
3. **A column named twice** (structural or logical) is copied into both positions; nothing
   crashes and nothing is repaired: `aStructuralColumnNamedTwiceIsCopiedTwice`,
   `aLogicalColumnNamedTwiceIsCopiedTwice`.
4. **A zero that `lp.a` stores is not an entry** (either sign), against the letter of row 2
   ("every entry of that column") and with row 4 ("the nonzeros of `basisMatrix`"). So
   `rowCount[i] == rows[i].count`, `colCount[p] == positionRows[p].count`, and both equal the
   nonzeros of `basisMatrix`. Reason: as an active entry a zero would be the pivot of a
   position singleton in LU-02.3, which has no magnitude test. The other reading keeps it as
   an entry and counts it; then row 4's "nonzeros" would have to read "stored entries".
   Tests: `aStoredZeroIsNotAnEntry`, `theCountsLeaveOutAStoredZero`.
   `SparseCSC.fromTriplets` keeps zeros out, so only a matrix built with `SparseCSC.init`
   can hold one.
5. **`largest`** is the largest magnitude as it is: no floor, 0 when there is no entry, and a
   logical column brings its 1 (`largestOfATinyBasisIsItsLargestMagnitude`). An entry below
   `dropTolerance` (1e-14) is kept at the build; only an exact zero is left out.
6. **m = 0** gives no rows, no position lists, empty counts, `largest == 0` and an empty
   dense matrix, whatever n is.
7. **Types.** Positions and rows are `Int32`, counts `[Int]`, as the rows write them.
   `m` is `let` in both types; every other stored property is `var` (the later groups change
   them). `Workspace` and `Entry` are `Sendable`; `Entry` is not `Equatable` (the tests
   compare fields), LU-03.5 may want it.
8. **`precondition(basic.count == lp.m)`**, as `DenseLUBasis.refactor`: not in the rows.
9. **`denseMatrix()`** reads every row of `rows` (there is no active flag before LU-02.1) and
   adds entries of a row that share a position (`denseMatrixReadsTheRowsAlone`); addition
   rather than overwriting so that a doubled fill-in entry in a later group shows up as a
   wrong value. LU-02 and LU-04 have to say whether it shows inactive rows.

## Not checked

- A column index out of range (negative, or n + m and above): by reading it traps on an array
  index, as `basisMatrix` and `DenseLUBasis.refactor` do. No test (it would need an exit test).
- The precondition on `basic.count`: no test, for the same reason.
- A NaN or an infinity in `lp.a`: by reading, a NaN is stored as an entry and `largest`
  ignores it (`max` keeps its first argument), an infinity makes `largest` infinite. Not tested.
- A release build (`@testable` needs `-enable-testing` there). Only debug was run.
- Any target but `ZTronLPNumericsTests` (the whole package compiled at each `swift test`; the
  other targets' tests were not run).
- Time and memory of the nested arrays at sizes above m = 160.
- The lint on the base copy (see step 1).
- No review, no mutation run, no sub-agent, no Lean, no git command.
