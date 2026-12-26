# Report: step LU-05.6 (tests only): the all-logical basis and m = 0, for both solves

Model: `claude-fable-5-2`. Package: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg`
(debug). Logs: `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/logs`. Times are UTC,
2026-12-22.

## What was written

One file: `Tests/ZTronLPNumericsTests/SparseLUTests.swift`, lines 3549 to 3744, under
`// MARK: - LU-05.6: the all-logical basis and the empty basis`. Its first 3547 lines are byte
for byte kit `LU-05.5`. No source file was changed (`SparseLU.swift` is byte for byte kit
`LU-05.5`). Four private helpers (`problemBesideALogicalBasis`, `positionOrders`,
`exactRightHandSides`, `firstBitDifference`) and the row's two tests. No existing test was
changed. **Both tests are green; no solve returned anything the row would call wrong.**

- Clock: first written line 12:37:18, kit 12:41:18: **4 min 00 s** on the wall. Builds:
  45.57 s (red), 39.14 s (green), 1.88 s (the whole target); load average 473 at the start.
  No command went to the background.

## `theAllLogicalBasisSolvesExactly` (S5 (b) of `SparseLUSolves.lean`)

- The bases: m = 1, 2, 3, 5, 17, 40; for each, six orders of the basis positions (position p
  holds the logical of row π(p), `basic[p] = n + π(p)`): the identity, the reversal, the shift
  by one, three seeded shuffles (seeds 5601 to 5603 plus m). 36 bases, through
  `SparseLU(basic:lp:)` at the default tolerances.
- The problem beside the basis: m rows and **m + 3 structural columns, none in the basis**,
  each with entries in up to three rows, one of them **1e30** (row 0, column 0). The test
  checks the problem holds them (`nnz == (m + 3) · min(m, 3)`). They reach nothing: with a
  `largest` taken over the whole problem the −1 pivots would be below 1e-11 · 1e30 and the
  initializer would throw; it does not.
- The factors, for every basis: `m`; **`fillRatio == 1`** (the type's doc: "1 when no step
  fills"); m pivots, every position once, **each pivot in row π(its position), value −1 bit
  for bit**; m etas, **none holds a row or a multiplier**, each eta's `pivotRow` its pivot's
  row; m U rows, each its pivot's own entry alone (position and value).
- The solves, 17 right-hand sides per basis (1,224 solves; the count is pinned):
  `ftran` of b returns at position p exactly `−b[π(p)]`; `btran` of c returns at row r exactly
  `−c[π⁻¹(r)]`. **"Exactly" is the bit pattern with the sign bit turned and nothing else**
  (the expectation is `bitPattern ^ (1 << 63)`, not a `-` in the test), entry by entry, and
  the length m.
- The right-hand sides: fifteen special values turned through every place, so each stands in
  every row once (+0, −0, the largest finite double and its negative, the smallest
  subnormal 5e-324 and its negative, the subnormal 2^−1060, the smallest normal number, 1,
  −3.5, 0.1, −1e17, 1e-300, 1e300, the ulp of one), then two seeded vectors of mixed size
  (a value in [−1, 1] times 2^e, e from −900 to 900).

## The sign of a zero (the brief's question)

- **Both solves turn the sign of a zero: +0 comes back −0, and −0 comes back +0.** The two
  solves do **not** differ in this. Why: `ftran` computes `x = b / −1` and `btran`
  `v = c / −1`; with no multiplier and no other U entry nothing else touches the value (the
  second loop of `btran` reads and writes each w back unchanged).
- This is the row's "negated right-hand side" taken bit for bit: the negation of +0 is −0.
  It is pinned twice: in the 1,224 solves (zeros of both signs are in every vector of the
  fifteen), and written out for m = 2: in the natural order (+0, −0) comes back (−0, +0); with
  position 0 holding the logical of row 1 it comes back (+0, −0); the same from both solves.
- A consequence, not a defect: on a basis of logicals a right-hand side of +0 entries comes
  back as −0 entries. Equal to zero by `==`; not equal by bit pattern or by `sign`.

## `anEmptyBasisSolvesNothing` (S5 (c))

- **An LP without rows can be built with the package's types**: `SparseCSC.fromTriplets(rows:
  0, cols: n, [])` and `CompiledLP` take it; nothing had to be left out. Two problems: no row
  and three structural columns (which can hold no entry: there is no row), and no row and no
  column.
- Six factorizations, through all three initializers: `SparseLU(basic: [], lp:)` on both
  problems (**no throw**: 0 pivots of 0 are not short of m); `init(factors:)` of
  `Workspace(basic: [], lp:)` after `factorize` on both (which returns 0); `SparseLU(m: 0)`;
  `init(factors:)` of a fresh `Workspace(m: 0)`.
- For each: `m == 0`, no pivot, no eta, no U row, `fillRatio == 1` (the doc: 1 "for a matrix
  with no entry"); `ftran` and `btran` of an empty vector leave it empty; so do the two parts
  (`solveL` leaves it empty, `solveUTranspose` leaves it empty and returns an empty vector).
  **No trap** (the run went through; a trap would have ended the process).

## Red, then green

- Red (`LU-05.6-red.log`, build 45.57 s), against stubs **in the test**: 96 tests, 900
  issues, the two new tests and no other (94 passed).
  - `theAllLogicalBasisSolvesExactly`: **886** = 612 (`ftran`, expected vector not negated:
    every one of the 36 × 17) + 238 (`btran`, expected with π in the place of π⁻¹: the 14
    orders that are not their own inverse × 17; every order of m = 1 and 2, the identities
    and the reversals pass, as they must) + 36 (the pivot value expected +1).
  - `anEmptyBasisSolvesNothing`: **14** = 2 (an error expected from `init(basic:lp:)`: "none
    was thrown") + 6 + 6 (`ftran`, `btran`: one entry expected back).
  - **The red log holds 866 of the 886 issue blocks of the first test**: for one basis
    (m = 3, shuffle 5603) the right-hand sides 3 to 12 are not in the log, for both solves
    (20 blocks). The test's own line says 886, which is 612 + 238 + 36. Output lost by the
    runner under the load, as `names.sh` already says of long logs; I did not rerun.
- Green (`LU-05.6-green.log`, build 39.14 s): **96 tests in 1 suite passed** (94 + 2).
- The whole target (`numerics-after-6.log`): 235 tests in 18 suites, 12 issues: the twelve
  expected names, byte for byte `numerics-names-final.txt` (one of `ReviewLU01`, three of
  `ReviewLU02`, three of `ReviewLU03`, five of `SparseLUFindingTests`); nothing of mine.
- Lint (not asked; `LU-05.6-lint.log`): byte for byte `lint-before.log`.

## Where this departs from the brief

1. **The kit `LU-05.6` lists 2 files, not one**: `Sources/ZTronLPNumerics/SparseLU.swift` and
   the test file. `snap.sh` compares with `lu05/base`, which holds the source as it was
   before group LU-05; the copy in the kit is byte for byte kit `LU-05.5`'s (`cmp`). I changed
   no source file. The base is not mine to write, so the kit stands as the script made it.
2. One scratch file was first written as `authors/scratch6-red-plain.txt` and moved at once to
   `authors/scratch6/red-plain.txt` (the red log without colour codes);
   `authors/scratch6/names-after-6.txt` holds the twelve names.
3. Sizes 3 and 17 beside the brief's 1, 2, 5, 40 (m = 3 is the smallest order with an order
   that is not its own inverse).

## Not checked

- **The pivot order.** S5 (b) is "for every pivot order"; the test takes the order
  `init(basic:lp:)` chooses for each basis and asks only which pivots there are. No factors
  written by hand in another pivot order, and the order chosen is not pinned.
- A right-hand side with a NaN or an infinity on a basis of logicals; the wrong length at
  m = 0 (a one-entry vector would stop at the precondition: not run).
- Other tolerances than the defaults for the initializer; a basis with logicals and
  structurals mixed (steps 3 and 5 have those); an order above 40.
- No release build; no test of another target ran. No timing. No mutation of the source: the
  tests were seen red only against the stubs in the test, by the brief.
- The stubs of the red run did not touch the fill ratio, the etas, the U rows, the two
  parts' checks at m = 0 or the written-out zeros: those expectations were only seen green.
- No review, no Lean, no git command, no sub-agent, no background job. Written: the test
  file, `lu05/logs` (four logs), `lu05/authors` (this report, `scratch6/`), and the kit by
  the script.
