# Report: group LU-05, steps 1 to 5 (author)

Model: `claude-fable-5-2`. Package: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg`
(debug). Logs: `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/logs`. Times are UTC,
2026-12-22. The open choices, the findings and what was not checked are at the end; each
step's section says what the step does NOT yet do.

## Before step 1

- `swift test --filter ZTronLPNumericsTests` (`numerics-before.log`, build 3.09 s): 212 tests
  in 18 suites, 10 issues. `numerics-names-before.txt` holds the ten names that are red on
  purpose (one of `ReviewLU01Tests.swift`, three of `ReviewLU02Tests.swift`, three of
  `ReviewLU03Tests.swift`, three of `SparseLUFindingTests.swift`). `SparseLUTests`: 75 passed.
- Lint before: 9 lines, none in a file of this group (`lint-before.log`); every step's lint
  log is compared with it byte for byte before its kit.
- **The clock.** A step's clock starts when its first file is written (the tests) and ends
  at its kit's `time.txt`. The text of that first file is composed before it is written, so
  the composing of the tests is not inside the clock; everything after it is.
- **The machine.** The load average was 431 to 1018 while step 1 ran. A change to
  `SparseLU.swift` rebuilds every test product of the package (they all link the module).

## LU-05.1

- Clock: 11:42:37 to 11:57:13 on the wall (14 min 36 s). The red run's build alone took
  679.82 s (`LU-05.1-red.log`, "Build complete"; the harness moved the command to the
  background after 180 s and I waited for it, editing nothing meanwhile); the green run's
  build took 14.32 s. Outside the red build: 3 min 16 s. **By the wall the step is past the
  8-minute stop; by the brief's rule (a build slow by the machine's load does not count) it
  is not.** I kept the kit; say if it should not count.
- Red (`LU-05.1-red.log`, against a stub: the five stored properties, `init(factors:)`
  keeping m alone, `init(basic:lp:…)` never throwing), 403 issues, all three tests:
  `theInitializerKeepsMPivots` (380),
  `theInitializerPassesItsArgumentsOnAndThrowsAnEmptySingularWhenShort` (12),
  `theFactorsOfAWorkspaceAreKeptAsTheyStand` (11). Green (`LU-05.1-green.log`): 78 passed.
- Built, in `SparseLU`: stored `pivots: [Workspace.Pivot]`, `etas: [Workspace.Eta]`,
  `uRows: [[Workspace.Entry]]`, `fillRatio: Double` (all `let`, beside `m`);
  `init(factors: Workspace)` (takes the four out of a workspace as they stand; asks
  nothing); `init(basic:lp:pivotThreshold:dropTolerance:singularityTolerance:)
  throws(NumericalError)` with the defaults `NumericsConstants.sparseLUPivotThreshold`,
  `.sparseLUDropTolerance`, `.sparseLUSingularityTolerance` (0.1, 1e-14, 1e-11: the constants
  of LU-03, LU-04, LU-02; `Constants.swift` is not touched): `Workspace(basic:lp:)`,
  `factorize`, then **`throw .singular(positions: [], rows: [])`** when the count is below m,
  else `init(factors:)`; and `init(m:)` written out (see below).
- **The type copies the factors out; it does not keep the `Workspace`.** Why: after
  `factorize` the workspace's other storage is dead weight that a factorization kept per
  worker would carry (the lazy lists of the positions, as long as the nonzeros plus the
  fill; the scatter, the counts, the flags and the queues, O(m)); the arrays move (no entry
  is copied); LU-06 needs what is left active only when the count is short, and then no
  `SparseLU` exists: the workspace is still a local of the initializer where LU-06.2 will
  call `unpivoted()` on it before the throw; LU-07's product-form etas are `SparseLUBasis`'
  `EtaFile`, not this type's; LU-10 builds its flat arrays from `etas` and `uRows` "at the
  end of the initializer" and then removes "the nested `etas` and `uRows` from the stored
  factors" (row LU-10.4's words: stored properties of this type by these names).
- **`init(m:)` is kept, written out**: `aFreshWorkspaceIsEmpty` of LU-01.1 reads
  `SparseLU(m: 4).m`, and the memberwise initializer it used is gone with the new
  properties. It gives factors with no pivot (of no matrix). Its test is unchanged.
- Tests: the row's on the 76 matrices (the 40 of `randomSparseFamily()` and the 36 of
  `mixedBasisCases()`): no throw, m pivots, rows a permutation, positions a permutation;
  with it the factors are those `factorize` leaves at the defaults, in its order, bit for
  bit (`factorDifferences`), each eta and U row is its pivot's, and the shape the solves
  will read (an eta names only rows pivoted later, a U row only its pivot's position and
  positions pivoted later). The arguments: the three constants; threshold 0.05 against 0.1
  on LU-03's threshold pattern (first pivot (0, 0) against (0, 1)); drop tolerance 0.5
  (throws) against 0.25 on [[4, 1], [4, 1.25]]; singularity tolerance 0.5 (throws) against
  0.25 on diag(1, 0.25). The throw, exactly `.singular(positions: [], rows: [])`: those two,
  a column named twice (m = 12), the repeated column and the zero column of the proofs
  (S6 (b)). `init(factors:)`: the 4 × 4 example of the proofs (S5 (a)), eliminated by hand
  on (2, 1), (0, 3), (3, 0), (1, 2), holds the pivots, multipliers and U rows the Lean file
  writes out; a workspace 2 pivots short of 3 is kept as it is; `SparseLU(m: 3)`.
- **Not yet in this step:** no solve; nothing reads the factors. The `.singular` names no
  position and no row (LU-06.2). m = 0 and the all-logical basis have no test here (step 6).
- Lint: as before (`LU-05.1-lint.log`). Kit `LU-05.1`: 2 files.

## LU-05.2

- Clock: 11:58:27 to 12:05:26 on the wall (6 min 59 s). The red run's build took 183.85 s
  (slow by the load, 566 to 604; moved to the background by the harness again; the run ended
  at 12:02:13 and my wait saw it at 12:04:04); the green build 13.38 s.
- Red (`LU-05.2-red.log`, against `func solveL(_:) {}`), 151 issues, all three tests:
  `theLPartInvertsL` (10), `theLPartInvertsLOnTheMatricesOfLU04` (89),
  `theLPartOnZerosOnWhatIsNotFiniteAndTheOrderInsideAnEta` (52). Green
  (`LU-05.2-green.log`): 81 passed.
- Built: `SparseLU.solveL(_ y: inout [Double])`: `precondition(y.count == m)`, then for each
  eta in pivot order `y[k] −= l_k · y[i_t]` (`i_t` is the eta's `pivotRow`), in place, by row.
- **Internal, not `private`** as the row says: the row's own test has to call it, and at
  this kit no `ftran` exists to go through. The type is internal; the doc comment says the
  function is `ftran`'s.
- **No eta is passed over for a zero `y[i_t]`** (the brief's question): it can change a bit.
  Pinned on the example: right-hand side (0, −0, 0, 0): the eta of step 1 (row 0, a zero,
  multiplier −1 for row 1) makes row 1 `−0 − (−1 · 0) = +0`; passing over it leaves −0. It
  would also hide the NaN of 0 · ∞ (not pinned: no multiplier is infinite after `init`).
- Tests: the row's on the example of the proofs (rows 2, 0, 3, 1): (1, 2, 3, 4) gives
  (−2, −12, 3, 6) exactly; dense L (`denseFactors()`) times the result is the right-hand
  side to 1e-14 on ten whole-number right-hand sides (every step exact). On the 76 matrices,
  one dense and one unit right-hand side each: the same to 1e-10 of the right-hand side's
  largest entry; **largest miss seen 2.07e-14**; 58 of 76 have a multiplier. A NaN in row 0
  reaches rows 1 and 3 and not row 2; an infinity gives (−∞, −∞, ∞, ∞), no trap. Every eta
  of every matrix reversed: the result is the same bit for bit (a row is in an eta once).
- **Not yet in this step:** the U part; `ftran`; the result is y by row, not x. The
  wrong length has no test here (the exit test is step 3's, through `ftran`).
- Lint: as before (`LU-05.2-lint.log`). Kit `LU-05.2`: 2 files.

## LU-05.3

- Clock: 12:06:52 to 12:13:48 on the wall (6 min 56 s). The red run's build took 251.10 s
  (slow by the load, 530 to 608; in the background again, the run ended at 12:12:00); the
  green build 19.73 s.
- Red (`LU-05.3-red.log`, against `func ftran(_:) {}`), 315 issues, all five tests:
  `ftranMatchesDenseSolve` (229), `ftranOnZerosOnWhatIsNotFiniteAndTheOrderOfStorage` (78),
  `aZeroPivotIsSkippedByFtran` (4), `ftranSolvesTheExampleOfTheProofs` (3),
  `aRightHandSideOfTheWrongLengthStopsFtran` (1). Green (`LU-05.3-green.log`): 86 passed.
- Built: `SparseLU.ftran(_ rhs: inout [Double])`: `solveL(&rhs)` (y by row, in `rhs`); then
  for t = m…1 `x[j_t] = (y[i_t] − Σ v · x[j]) / u_t` over U row t without the pivot's own
  entry, as a running subtraction from `y[i_t]` in the order the row is stored; then x takes
  the place of `rhs` (`swap`).
- **The permutation: a scratch vector.** y is read by row and x written by position, and
  row k and position k belong to different pivots, so x is a vector of its own: m zeros,
  **allocated by every call** (one allocation and 8 m bytes zeroed; the swap at the end
  copies nothing; the old buffer of `rhs` is freed). The rows themselves write two vectors
  (x and y; c and w), so this is their nearest reading. The other way, no allocation: move
  y from row i_t to position j_t between the two parts by an in-place cycle of the
  permutation i_t → j_t, its cycles listed once in the initializer (m `Int32` more), then
  back-substitute in place. Where a scratch vector would live for LU-18: not in the
  value (the solves are not `mutating`: the protocol's `ftran` is a plain `func`, and a
  reference inside a `Sendable` struct would be shared by two solves at once), so with the
  caller: LU-18.1's `SolveScratch`, which LU-18.7 already passes to `ftran` and `btran`.
- **The zero pivot.** Built as the row says: `if pivot.value == 0 { continue }`; x[j_t]
  stays 0 (the Lean model's value, S8 (a)). **It cannot be reached through `init`**:
  `canBePivot` refuses 0 (and NaN and ∞), pinned on the 76 matrices (no pivot value zero or
  not finite). Tested on factors written by hand through `init(factors:)`: S8 (a) itself
  (x = (1, 0), which does not solve), and the example of the proofs with its second pivot
  set to 0 and to −0 (x = (−2, 2.5, 12, 0)).
- **u_t is `pivots[t].value`**; the entry U row t holds in j_t is passed over by its
  position (pinned: that entry set to 99 changes nothing). LU-10.2 takes it out of the row.
- **Accuracy** (the brief's question): relative to the largest magnitude of the reference
  solution, `max|x − x_ref| / max|x_ref| ≤ 1e-8`, x_ref from `denseSolve(basisMatrix, rhs)`;
  the result must be finite first (`maxDifference` does not see a NaN). 76 matrices × (2
  dense right-hand sides in [−5, 5] and 1 unit vector) = 228 solves. **Largest miss seen
  1.22e-13** (m=160 density=0.02 structural=1.0); largest residual `max|B·x − b| / max|b|`
  2.99e-13 (the test asks 1e-10).
- **Determinism** (the brief's question): the result does not depend on the order inside
  an eta at all (step 2), and on the order inside a U row only in its rounding: with every
  U row and every eta reversed, **62 of 76 results differ in at least one bit**, by at most
  1.43e-13 of the result's largest entry (the test asks 1e-12). Summation order is storage
  order; LU-10 fixes the storage order.
- Special right-hand sides: zeros give zeros; a NaN in row 0 of the example makes all
  four NaN; an infinity gives one ∞ and three NaN; nothing traps. **Wrong length: a
  precondition** (`solveL`'s, "dimension mismatch"), as `DenseLU.solve`; an exit test with
  one entry too many (which no index check would stop).
- The example of the proofs, exactly: (1, 2, 3, 4) by row gives (−2, 14.5, 12, −24) by
  position, and B·x = (1, 2, 3, 4) exactly; through `init(basic:lp:)` on the same B
  (another pivot order) to 1e-12.
- **Not yet in this step:** `btran`. No sparse right-hand side is treated differently
  (§5.8, LU-17 and LU-18). The all-logical basis and m = 0 have no test (step 6).
- Lint: as before (`LU-05.3-lint.log`). Kit `LU-05.3`: 2 files.

## LU-05.4

- Clock: 12:15:00 to 12:19:03 (4 min 03 s; builds 120.70 s and 18.28 s; load 853).
- Red (`LU-05.4-red.log`, against a stub that returns m zeros and leaves c), 237 issues,
  all three tests: `theUTransposePartInvertsUTranspose` (12),
  `theUTransposePartInvertsUTransposeOnTheMatricesOfLU04` (152),
  `theUTransposePartSkipsAZeroPivotAndIgnoresTheOrderInsideAURow` (73). Green
  (`LU-05.4-green.log`): 89 passed.
- Built: `SparseLU.solveUTranspose(_ c: inout [Double]) -> [Double]`:
  `precondition(c.count == m)`; for t = 1…m `v_t = c[j_t] / u_t`, `c[j] −= v · v_t` over U
  row t without the pivot's own entry, `w[i_t] = v_t`; returns w.
- **What is kept where** (the brief's question; the Lean first loop keeps v_t in c[t]):
  v_t goes into the vector returned, by the row of its pivot (m zeros, allocated by each
  call: the scratch of `btran`); `c` is the working vector and is left reduced, `c[j_t]`
  holding the value v_t was divided from. Pinned: for every pivot `c[j_t] / u_t` is the v_t
  returned, bit for bit; on the proofs' c = (1, −1, 2, 0) what is left is (1, −1, 2/3, 1/2).
- **Internal, not `private`**, for the reason of step 2. **A zero pivot is skipped** here
  too (§5.3 says both solves; the row does not): v_t stays 0 and the row takes nothing from
  c; pinned on the example with its second pivot set to zero: v = (0, −1.5, −0.5, 0.5) and
  c = (1.5, −1, 1.5, 0.5), exactly.
- Tests: the row's on the example (positions 1, 3, 0, 2): c = (1, −1, 2, 0) by position
  gives v = (1/2, −2/3, −1/2, 1/3) by row, to 1e-14; the transpose of the dense U
  (`denseFactors()`) times the result is c to 1e-14 for it and the four unit vectors. On the
  76 matrices, a dense and a unit right-hand side each, the same to 1e-10 of c's largest
  entry: **largest miss seen 1.36e-14**. A NaN spreads to all four; an infinity in the
  position pivoted last gives (0, −∞, 0, 0); no trap. Every U row reversed: v and what is
  left in c are the same bit for bit (a position is in a U row once).
- **Not yet in this step:** the Lᵀ part; `btran`. The result is v by row, not w.
- Lint: as before (`LU-05.4-lint.log`). Kit `LU-05.4`: 2 files.

## LU-05.5

- Clock: 12:20:20 to 12:26:03 (5 min 43 s). The red run's build took 198.77 s (slow by the
  load, 648 to 867; in the background again); the green build 16.01 s.
- Red (`LU-05.5-red.log`, against `func btran(_:) {}`), 388 issues, all five tests:
  `btranMatchesDenseSolveOnTheTranspose` (229),
  `btranSkipsAZeroPivotAndFollowsTheOrderOfStorageOnlyInItsRounding` (79),
  `theTwoSolvesAreAdjoint` (76), `btranSolvesTheExampleOfTheProofs` (3),
  `aRightHandSideOfTheWrongLengthStopsBtran` (1). Green (`LU-05.5-green.log`): 94 passed.
- Built: `SparseLU.btran(_ rhs: inout [Double])`: `var w = solveUTranspose(&rhs)` (v by row
  in the new vector; `rhs`, c by position, is the working vector); then for t = m…1
  `w[i_t] −= Σ l_k · w[k]` over eta t, as a running subtraction from `w[i_t]` in the order
  the eta is stored; then w takes the place of `rhs` (`swap`). One allocation per call.
- **Accuracy:** as for `ftran`, against `denseSolve(basisMatrix.transposed(), rhs)`, 228
  solves: **largest miss seen 4.24e-14** (m=160 density=0.15 structural=1.0); largest
  residual `max|Bᵀ·w − c| / max|c|` 9.27e-14 (the test asks 1e-10).
- **Determinism:** the order inside a U row reaches nothing (step 4); the order inside an
  eta reaches the rounding of the second loop: with every U row and eta reversed **45 of
  76 results differ in at least one bit**, by at most 4.62e-14 of the result's largest
  entry (the test asks 1e-12).
- The example of the proofs: c = (1, −1, 2, 0) by position gives w = (−7/6, −2/3, 2, 1) by
  row to 1e-14, and Bᵀ·w = c to 1e-14; through `init(basic:lp:)` to 1e-12. The zero pivot
  (second pivot of the example set to 0): w = (−3.5, −1.5, 6, 2) exactly: the Uᵀ part
  skips it, the second loop runs over every eta. Zeros give zeros; a NaN makes all four
  NaN; an infinity gives (−∞, −∞, ∞, ∞); no trap. Wrong length: the precondition of
  `solveUTranspose`; an exit test with one entry too many.
- **Both solves against each other, no reference solve:** `cᵀ·ftran(b) = btran(c)ᵀ·b` on
  the 76 matrices: largest difference 1.46e-15 of the sum of the magnitudes (asks 1e-10).
- **Not yet in this group's steps 1 to 5:** the all-logical basis and m = 0 (step 6, another
  agent's); which positions and rows a singular basis leaves (LU-06); the product-form etas
  around the base solves (LU-07); flat storage and unsafe loops (LU-10); sparse right-hand
  sides (LU-17, LU-18). No engine calls the type.
- Lint: as before (`LU-05.5-lint.log`). Kit `LU-05.5`: 2 files.

## After step 5

- `swift test --filter ZTronLPNumericsTests` (`numerics-after.log`, before the finding tests
  were written): 231 tests in 18 suites, 10 issues; `numerics-names-after.txt` is byte for
  byte `numerics-names-before.txt`. 212 before + 19 of this group (3, 3, 5, 3, 5).
- Then the one edit to `SparseLUFindingTests.swift` (an import, two bare tests, both red:
  `findings-red.log`). With it (`numerics-final.log`): 233 tests in 18 suites, 12 issues: the
  ten of before and my two (`numerics-names-final.txt`). `SparseLUTests` passes in full
  (94). Lint as before (`final-lint.log`).
- The tree's `SparseLU.swift` and `SparseLUTests.swift` are byte for byte kit `LU-05.5`.
  `Constants.swift` is untouched. `SparseLU` is named in no other source file than before
  (`SparseLU.swift`, `Constants.swift`, a heading string of `ZTronLPBenchmarks/main.swift`).
  No job of this package is left running.

## Open choices

1. **The type copies the factors out of the `Workspace` and lets the workspace go**: stored
   `m`, `pivots`, `etas`, `uRows`, `fillRatio`, all `let` (reasons in LU-05.1). The other
   way: keep the `Workspace` as a stored property and read `lEtas`, `uRows` through it.
2. **A second initializer, `init(factors: Workspace)`**, internal: takes the factors as they
   stand and asks nothing (also short of m pivots). `init(basic:lp:…)` is the workspace,
   `factorize`, the throw, then this. It is what the tests reach the proofs' example and a
   zero pivot through, "without bending the type"; no memberwise initializer is left.
   **`init(m:)` is kept, written out**, for LU-01.1's test: factors of no matrix.
3. **What is thrown:** exactly `NumericalError.singular(positions: [], rows: [])`, whatever
   left the count short (the matrix, the singularity tolerance, a drop, an entry that is not
   finite). `basic.count != m` is `Workspace.init`'s precondition, as `DenseLUBasis`.
4. **`solveL` and `solveUTranspose` are internal, not `private`** (rows 2 and 4 say
   private): their own tests have to call them.
5. **The permutation is a scratch vector allocated by each solve** (x in `ftran`, w in
   `btran`; m zeros; swapped in at the end). §5.7's table says "in place" for the solves'
   space: this is not, by one vector. The other ways: an in-place cycle of i_t → j_t listed
   once in the initializer, or the caller's scratch (LU-18's `SolveScratch`).
6. **The zero pivot is skipped in both solves** (row 3 and §5.3; row 4 does not say it):
   the position (the row) keeps 0. Dead through `init`. **u_t is `pivots[t].value`**; the
   U row's own entry in j_t is passed over by comparing positions, entry by entry.
7. **No eta is passed over for a zero `y[i_t]`**: it would change the sign of a zero.
8. **"1e-8 relative"** is `max|x − x_ref| / max|x_ref|`, after asking that x is finite.
9. **Sums are running subtractions in storage order** (a U row in `ftran`, an eta in
   `btran`): the results depend on the storage order in their last bits (62 and 45 of 76).
10. **Wrong length: a precondition**, as `DenseLU.solve`; exit tests with one entry too many.
11. **`solveUTranspose` returns v in a new vector by row and leaves c reduced** (`c[j_t]`
    holds what v_t was divided from); the Lean model keeps v_t in c[t].
12. **A right-hand side that is not finite is not looked at**: no trap, a NaN spreads.
13. **`Constants.swift` is untouched**: the three constants' comments name the functions
    of LU-02 to LU-04 as their users, not the initializer, which now reads them too.
14. The tests continue in `SparseLUTests.swift` under "Group LU-05" (the brief's word).

## Findings

Each has a bare red test in `Tests/ZTronLPNumericsTests/SparseLUFindingTests.swift`
(`findings-red.log`) unless it says otherwise. None repaired.

- **G1 (F2 of LU-04 through the initializer; the owner's rule on healthy cases applies).**
  `SparseLU(basic:lp:)` throws `.singular(positions: [], rows: [])` for the basis
  1e-15 · [[2, 1], [1, 2]] (condition number 3): its one update, 1.5e-15, is below the
  absolute drop tolerance 1e-14. Measured. `theInitializerFactorsAWellConditionedBasisOfSmallEntries`.
- **G2 (S8 (b) of the proofs through the initializer).** The basis diag(1e12, −1), a
  structural column beside the logical of row 1, is invertible, and the initializer throws
  `.singular`: the −1 is below 1e-11 times the largest entry of B (`canBePivot`'s floor,
  §5.2 "Singularity"). So any basis that holds a logical beside an entry above 1e11 is
  refused (only this one example was run). `DenseLUBasis` has the same rule by its doc comment (`|U_kk| ≤ this · max|U|`):
  read, not run. LU-06's to judge. `theInitializerFactorsALogicalBesideAnEntryOf1e12`.
- **G3 (rows LU-05.2 and LU-05.4, wording, no test).** "A private function" whose own test,
  named in the same row, has to call it: open choice 4.
- **G4 (row LU-05.3 and §5.3, wording, no test of its own).** "A zero pivot value is
  skipped" cannot happen after `init` (pinned in `aZeroPivotIsSkippedByFtran`), and where it
  does it does not solve (S8 (a)). Row LU-05.4 leaves the skip out; §5.3 says both.
- **G5 (row LU-01.1's test, no test).** `aFreshWorkspaceIsEmpty` reads `SparseLU(m: 4).m`:
  the type has to keep an initializer that gives factors of no matrix (open choice 2).
- **G6 (§5.7, wording against what is built, no test).** "in place" for the solves: see
  open choice 5.

## Not checked

- No release build; no test of another target ran (every `swift test` built the whole
  package, so it compiles; only `ZTronLPNumericsTests` ran). No timing of a solve; no order
  above 160; no basis of the corpus.
- The solves on factors short of m pivots and on `SparseLU(m:)` (positions and rows
  without a pivot would keep 0): no test. The all-logical basis and m = 0: step 6's.
- A right-hand side that is too short; a NaN or a negative number as an argument of the
  initializer; a basis that holds a NaN (it would throw `.singular`: not run).
- Factors written by hand that break the shape (a U row with an entry in a position
  pivoted earlier, an eta naming a row twice or its own row): the solves do not ask.
- No comparison of a solve was seen to fail on a wrong implementation other than the
  stubs (no mutation run, by the brief). "The general pivot order is a relabelling" is
  carried by the tests (76 matrices, the example), not by a proof.
- That `DenseLUBasis` refuses diag(1e12, −1) too (G2) is read from its code, not run.
- Step 1's red build made its wall clock 14 min 36 s (679.82 s of it the build): the one
  step over 8 minutes on the wall. Steps 2 to 5: 6 min 59 s, 6 min 56 s, 4 min 03 s,
  5 min 43 s on the wall, each with a red build of 121 to 251 s.
- No review, no mutation run, no Lean, no git command, no sub-agent. Nothing outside
  `pkg/Sources`, `pkg/Tests`, `lu05/logs`, `lu05/authors` was written. Four commands were
  moved to the background by the harness after 180 s (the red runs of steps 1, 2, 3, 5); I
  waited for each; none is left.
