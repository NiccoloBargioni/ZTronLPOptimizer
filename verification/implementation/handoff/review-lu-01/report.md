# Review of group LU-01 (active matrix from a basis), the whole group

Reviewer: Opus 5.5 · high. Tree: `REVIEW/tree` (frozen copy after LU-01.5), debug builds only.
Test file: `tree/Tests/ZTronLPNumericsTests/ReviewLU01Tests.swift` (1 finding test, red; 9
confirmation tests, green). Output: `review.log`. Source edited only for the mutants and
put back: `cmp scratch/SparseLU.swift.orig tree/Sources/ZTronLPNumerics/SparseLU.swift` is
identical, and the file equals the `+` side of `group.diff`.

## Findings

The code is sound. One finding, about the specification's wording, not the code.

1. **Low, wording of the specification.** `SPECIFICATION-v0.2.md` row LU-01.2 (line 4017 of
   the tree): "append ... for every entry of that column of `lp.a`". A zero that
   `SparseCSC.init` stores is an entry of that column; `SparseLU.swift:67` leaves it out
   (open choice 4). The code is right: row LU-01.4 counts "nonzeros", and a stored zero in
   the active matrix would become the pivot of a position singleton in LU-02.3, which has
   no magnitude test (E8 (d) of `SparseLUElimination.lean`: a zero pivot eliminates
   nothing). Found by reading; the row's done-when test is met. Repair: the row reads "for
   every nonzero entry". Test: `ReviewLU01FindingTests.rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros`
   (1 issue while the sentence stands). Graded low, not medium: the row's done-when is met
   and the built reading is the one the next groups need.

## Judge first

1. **The workspace is B, entry for entry, for every basis a caller can hand in.** Checked
   against `basisMatrix` on 54 random bases of my own (m from 1 to 60, n from 0 to 90,
   stored 0 and −0, 1e-300, empty columns, every structural/logical mix, more than 10 bases
   naming a column twice): rows (positions and value bit patterns), position lists, counts,
   `largest`, `denseMatrix()` all exact. 1 × 1 (structural, logical, empty column) and
   m = 0 sound. Basis shorter or longer than m, index −1, index n + m: each traps (exit
   tests); no wrong matrix is built. `SparseCSC` promises sorted rows only in a doc comment
   (`SparseCSC.swift:14`); `init` checks neither order nor uniqueness. A repeated row in a
   CSC column gives two entries in one (row, position), counted twice
   (`colCount` 3 for 2 distinct rows in my case), and `denseMatrix()` adds them as
   `SparseCSC.multiply` does (while `DenseLUBasis`'s `scatter` and `basisMatrix` keep the
   last); unsorted rows leave `rows[i]` ascending and `positionRows[p]` in storage order.
   No producer of the package makes either: `fromTriplets` (MPS, LP readers) merges and
   sorts; `compile` sorts each row and builds columns by ascending row; presolve's reduced
   copy and scaling keep a column's order. Not a finding; pinned in
   `aRepeatedOrUnsortedRowOfACSCColumnIsCopiedAsStored` for LU-02.
2. **The open choices.**
   1. Nesting `SparseLU.Workspace.Entry`: sound; LU-12.1 writes `Workspace.Entry`.
   2. Order (ascending in both lists): sound at build. LU-04.3 appends fill-in, so the order
      is lost after the first elimination; LU-03.5's insertion-order test already expects
      that. Nothing in LU-01 relies on it beyond the init's doc, which is scoped to the build.
   3. A column named twice copied twice: sound; the elimination reports `.singular`, as
      `DenseLUBasis` does. The other reading (refuse) would cost a set per build.
   4. A stored zero is not an entry: sound and required (E8 (d)); see finding 1. The other
      reading would let LU-02.3 pivot on 0 and put inf/NaN in U.
   5. `largest` with a NaN or infinity: a NaN is stored and counted, `largest` passes over
      it wherever it stands (it starts at 0 and `max(x, NaN) == x`); an infinity makes it
      infinite, so LU-03.5's `columnMax < 1e-11 · largest` would refuse every finite
      position and LU-04 would throw `.singular` naming them. Neither reaches a basis:
      `compile`, the MPS and LP readers refuse non-finite coefficients. Sound; pinned in
      `aNaNIsPassedOverAndAnInfinityIsTheLargest` (which kills mutant M17). For LU-02/03, a
      note: the singleton phase (LU-02.3/02.4) has no magnitude test against `largest`, so a
      position whose only entry is 1e-20 beside entries of 9 is pivoted there while
      LU-03.5 would refuse it in the nucleus; §5.2's singularity paragraph reads as if it
      applied to every position.
   6. m = 0: sound.
   7. Types (`Int32` positions/rows, `[Int]` counts, `Entry` not `Equatable`): sound.
   8. `precondition(basic.count == lp.m)`: sound, as `DenseLUBasis.refactor`; it holds in
      release (`precondition` is kept at `-O`). Pinned by two exit tests (kills M12).
   9. `denseMatrix()` adds entries sharing a position: sound for its purpose (a doubled
      fill-in shows as a wrong value); it is what `multiply` means by a repeated row.
3. **Counts and order:** `rowCount[i] == rows[i].count` and `colCount[p] ==
   positionRows[p].count` by construction (one pass after the build), and both equal B's
   nonzeros on every basis I built. Nothing else relies on the order. Sentence for LU-04:
   the init's doc says the lists are ascending; after LU-04.3 appends fill-in they are not.
4. **Cost:** linear. Debug, in the confirmation suite, two runs: all-logical m = 20,000 in
   0.016–0.030 s and m = 40,000 in 0.033–0.039 s; all-structural with 30 % density,
   m = 1,000 (300k entries) 0.07–0.33 s and m = 2,000 (1.2M entries) 0.29–1.12 s (×4 in
   entries, about ×4 in time; machine load near 30). One allocation per non-empty row list
   and per position list, plus their growth; nothing quadratic but `denseMatrix()`, which is
   for tests.
5. **Nothing existing changed:** `group.diff` holds two new files, and `SparseLU.swift`
   equals its `+` side. `swift test --filter ZTronLPNumericsTests` (debug): 127 tests in 13
   suites, 1 issue, my finding test only (104 + 13 + 10). `@testable`: 266 test files of
   other targets (Core, Liveness, CPSAT, InteriorPoint, Conditioning, Benchmarks) already use
   it, and `swift test` builds every test target with `--enable-testable-imports` by
   default (`swift test --help`), so `swift test -c release`, the form the release rows use,
   needs nothing new. A plain `swift build -c release --build-tests` without
   `-enable-testing` was already broken by those targets. Not run in release (see below).

## Checked and found sound (what I ran)

- `swift test --filter ZTronLPNumericsTests.SparseLUTests`: 13 of 13 (first build 3 min 50 s).
- `ReviewLU01ConfirmationTests`, 9 tests, green: `everyBasisOfARandomMatrixIsTheBasisMatrix`,
  `oneByOne`, `aNaNIsPassedOverAndAnInfinityIsTheLargest`,
  `aRepeatedOrUnsortedRowOfACSCColumnIsCopiedAsStored`, `aBasisShorterThanMStops`,
  `aBasisLongerThanMStops`, `aNegativeIndexStops`, `theIndexNPlusMStops`,
  `buildingIsLinearInTheEntries` (5 s in all).
- The doc comments of `SparseLU.swift` and of the test file read true (the test file's
  "the other suites of the target use the public interface only": only `SparseLUTests`
  has `@testable` in the target). The five rows' done-when tests are met as worded.

## Mutants

One build with an environment switch in `SparseLU.swift` (put back, `cmp` identical), each
mutant run on `SparseLUTests` and on my confirmation suite (`scratch/mutants.txt`,
`scratch/mutant-*.log`).

| # | Mutant | `SparseLUTests` | Review suite |
|---|---|---|---|
| M1 | logical entry +1 | killed | killed |
| M2 | logical entry in row p | killed | killed |
| M3 | `positionRows[p]` gets p | killed | killed |
| M4 | `largest` without magnitude | killed | killed |
| M5 | counts include stored zeros | killed | killed |
| M6 | `denseMatrix()` transposed | killed | killed |
| M7 | stored zero kept as an entry | killed | killed |
| M8 | `j > n` for a logical column | killed (trap) | killed (trap) |
| M9 | `largest` over structural entries only | killed | killed |
| M10 | positions walked descending | killed | killed |
| M11 | `rowCount`/`colCount` swapped | killed | killed |
| M12 | precondition on `basic.count` removed | **survived** | killed (`aBasisShorterThanMStops`) |
| M13 | `denseMatrix()` assigns instead of adds | killed | killed |
| M16 | logical `positionRows[p]` gets p | killed | killed |
| M17 | `max(magnitude, largest)` (arguments swapped: a NaN sticks) | **survived** | killed (`aNaNIsPassedOverAndAnInfinityIsTheLargest`) |

## Not checked

- No release build or release test run: the debug rebuild of the Numerics target took
  3 min 50 s to 5 min 37 s under a load near 30, and a release test build compiles every
  module with testability, so it would not finish within ten minutes; the conclusion on
  `@testable` is from reading `swift test --help` and the other targets' imports.
- Other test targets than `ZTronLPNumericsTests` were not run (only the two new files
  changed, nothing uses `SparseLU`).
- Memory of the nested arrays at large m was not measured; the lint was not run.
- The base copy is not in the review folder: "only two new files" rests on `group.diff`
  and the author's report.
