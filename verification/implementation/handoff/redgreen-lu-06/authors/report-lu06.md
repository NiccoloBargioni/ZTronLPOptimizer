# Report: group LU-06 (singular bases of the sparse LU factorization)

One file for the three agents; each appends. Package:
`/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (debug). Logs:
`/private/tmp/claude-501/s/642156962994/scratchpad/lu06/logs`. Times are UTC, 2026-12-22.

## Steps LU-06.1 and LU-06.2 (author; model `claude-fable-5-2`)

### Before step 1

- `swift test --filter ZTronLPNumericsTests` (`numerics-before.log`; build 26.30 s, the whole
  command 92 s): 235 tests in 18 suites, 12 issues. `numerics-names-before.txt` holds the
  twelve names that are red on purpose (one of `ReviewLU01Tests`, three of `ReviewLU02Tests`,
  three of `ReviewLU03Tests`, five of `SparseLUFindingTests`). `SparseLUTests`: 96 passed.
- Lint before: 9 lines, none in a file of this group (`lint-before.log`); each step's lint
  log is compared with it byte for byte before its kit.
- **The clock.** A step's clock starts when its first file is written (the tests) and ends
  at its kit's `time.txt`; the text of the tests is composed before it is written.
- **The machine.** Load average 157 to 993 while I worked. A change to `SparseLU.swift`
  rebuilds every test product of the package.

### LU-06.1

- Clock: 13:44:13 to 13:52:35 on the wall (8 min 22 s). **The red run's build alone took
  368.22 s** (`LU-06.1-red.log`, "Build complete"; load 570 to 990; the harness moved the
  command to the background after 180 s and I waited, editing nothing); the green build took
  14.48 s. Outside the red build: 2 min 14 s. **By the wall the step is 22 s past the 8-minute
  stop; by the brief's rule (a build slow by the machine's load does not count) it is not.**
  I kept the kit; say if it should not count.
- Red (`LU-06.1-red.log`, against the stub `unpivoted() { ([], []) }`), 180 issues, all three
  tests: `aZeroColumnIsReportedWithAnActiveRow` (20),
  `asManyRowsAsPositionsAreLeftAtEveryExit` (159), `listsThatCannotBePairedStopUnpivoted` (1).
  Green (`LU-06.1-green.log`): 99 passed.
- Built, in `SparseLU.Workspace` (a new section "Singular bases" after `factorize`):
  `func unpivoted() -> (positions: [Int32], rows: [Int32])`: the p with `positionActive[p]`
  and the i with `rowActive[i]`, each ascending; then
  `precondition(positions.count == rows.count)`. O(m), changes nothing. One sentence of
  `factorize`'s doc changed with it ("Saying which positions and rows are left is group
  LU-06's" now names `unpivoted()`). No constant; `Constants.swift` untouched.
- **What "without a pivot" reads (the brief's question): the flags.** Read in LU-02 to
  LU-04: `positionActive[p]` and `rowActive[i]` are written in two places only,
  `pivotPositionSingleton` and `takePivot` (which `pivotRowSingleton` and `eliminate` go
  through); each appends one pivot and clears one flag of each kind, and each is reached only
  behind a guard that both flags were set. So a position cannot be inactive without a pivot,
  nor a row; "active" and "named by no pivot" are the same sets, each of `m − pivots.count`
  entries, at every moment and not only after `factorize` (S6 (a) of the proofs is the
  count; the flags are its two distinct lists). The tests check the function against the
  other reading: the positions and rows that `pivots` does not name (`leftByThePivots`).
- **The equal length: a precondition** (the brief's three ways). By construction it holds on
  every workspace the pivot functions made; the precondition is for flags written by hand
  (the fields are `var`, and tests of earlier groups write them). Why not an `assert`: its
  exit test would pass in debug and fail in release. Why not nothing: lists of two lengths
  would be paired wrongly, or trap later in the engine's `repairBasis` (`rows[k]`), far from
  the cause. It cannot refuse a healthy case: it reads no number. The function does NOT
  check that the lists have `m − pivots.count` entries (pivots appended by hand without
  their flags would pass).
- Tests. The row's: the zero column in each of the three positions of a 3 × 3 matrix (the
  two other columns are those of the proofs' example), by hand and through
  `Workspace(basic:lp:)`: 2 pivots, the position is the zero column's, one row, which is
  active; for the proofs' own matrix the pivots (2, 2) and (0, 0) and the row 1 are followed
  by hand. S6 (a) at every exit, on `singularKinds()`: a zero column, a zero row, two equal
  columns, rank m − 3 (a 6 × 6 of exact arithmetic: A of determinant 2 laid out four times),
  the zero matrix, 1 × 1 zero, a run cut short by the singularity tolerance, by a drop, by a
  NaN, by an overflow: the pivot count, both lists of `m − count` entries, equal to what the
  pivots leave, every entry flagged active, the lists themselves where the pivots can be
  followed by hand (all but rank m − 3), `expectConsistent`, and a second call. Before
  `factorize`: everything (the ten kinds and the 76 matrices of LU-04). After a complete
  one: nothing (the 76). Between the pivots, one step of the search at a time, on the 12
  smallest bases (112 steps): both lists follow the pivots. m = 0. The precondition: an
  exit test on a workspace with one row flag cleared by hand.
- **Not yet in this step:** nothing calls the function; the initializer still throws the
  empty pair (step 2).
- Lint: as before (`LU-06.1-lint.log`). Kit `LU-06.1`: 2 files.

### LU-06.2

- Clock: 13:54:36 to 13:57:46 (3 min 10 s; builds 24.43 s, 12.13 s and 20.68 s; load about 800).
- Red (`LU-06.2-red.log`, against the placeholder as LU-05.1 left it, which is the stub: no
  source change was needed to see red), 92 issues in five tests:
  `aRepeatedColumnIsReportedBySparseLU` (24), `theInitializerThrowsWhatFactorizeLeaves` (41),
  `everyPairingOfTheReportedPositionsWithTheReportedRowsRepairs` (15),
  `aReportOnAnInvertibleBasisPairsActiveRowsToo` (6), and the test of LU-05.1 with its
  changed expectation, `theInitializerPassesItsArgumentsOnAndThrowsAnEmptySingularWhenShort` (6).
- **The first green run had one issue, in a test of mine, not in the code**
  (`LU-06.2-green.log`): the dense judge of my tests (`denseSolves`) refused a solution above
  1e9, and the big-M basis's own solution is 1e12 − 1. The bound is now 1e9 times the largest
  entry of B. Second run (`LU-06.2-green2.log`): 103 passed.
- Built: in `init(basic:lp:…)`, the placeholder `throw .singular(positions: [], rows: [])`
  is `let left = workspace.unpivoted(); throw .singular(positions: left.positions, rows:
  left.rows)`; its doc; three lines of the file's header comment. Nothing else.
- **The one exception to "nothing existing changes": the test of LU-05.1**
  `theInitializerPassesItsArgumentsOnAndThrowsAnEmptySingularWhenShort`. Each changed line
  (`logs/LU-06.2-lu05-test-change.diff` is the diff):
  1. Its doc comment, three lines: "with both lists empty (the placeholder until LU-06.2
     names the positions and the rows)" now reads "with the positions and the rows that are
     left (since LU-06.2; both lists were empty until then, and the test's name is of that
     time)".
  2. `let empty = NumericalError.singular(positions: [], rows: [])`: removed.
  3. `#expect(throws: empty)` for [[4, 1], [4, 1.25]] at drop tolerance 0.5: now
     `throws: NumericalError.singular(positions: [1], rows: [1])`.
  4. The same for diag(1, 0.25) at singularity tolerance 0.5: `positions: [1], rows: [1]`.
  5. The same for the column named twice (m = 12, column 3 in positions 3 and 7): now two
     expectations through `thrownReport`: one position and one row; the position is 3 or 7.
  6. The same for the proofs' repeated column: `positions: [2], rows: [0]`.
  7. The same for the proofs' zero column: `positions: [1], rows: [1]`.
  The test's name is unchanged (open choice 3). No other test of LU-01 to LU-05 changed.
- **The pairing (the brief's question): every pairing of the two lists is a repair on
  everything I ran; the ascending one is reported because it reads nothing but the two
  sets.** What I rely on: S6 (a) (as many rows as positions) and S6 (b) as proved, for ONE
  replaced position: the logical of an active row in a position without a pivot keeps
  every pivot and adds one. For several positions I rely on that theorem applied once per
  position (the matrix with one position replaced is again a matrix the theorem speaks of;
  each replaced column is zero in every pivot row, so no pivot touches it; what is left
  active is then −1 at the paired places, a permutation whichever way the pairs are made).
  **That step is on paper, not in Lean**; the tests carry it: rank m − 3 in all six
  pairings; the row's case data (one to three positions, 8 seeds with more than one) in
  order and in reverse; the judge is `dgesv`, not the sparse code. What a pairing must NOT
  do is name a pivoted row: on S8 (c)'s matrix the report names the active row 1, its
  logical repairs, the logical of the pivoted row 0 leaves the basis singular (tested).
  Nothing is built on the paper step: the code returns the row's two ascending lists.
- **Which of two equal columns is reported, and where the dense path differs** (measured on
  the row's 12 bases, printed by the row's test, `LU-06.2-green2.log`):
  - The row says "one of the two repeats", but its case data has 2 repeats on only 4 seeds
    (1, 7, 10, 11), 3 on five and 4 on three (position 2 often holds column 2 already;
    every third seed adds position 12). The test asks: k repeats give exactly k − 1
    positions, each one of the repeats.
  - Positions: the same as `DenseLUBasis` on 11 of 12 seeds. Both kept the LOWEST repeat
    and reported the later ones every time (the dense path by its column order; the sparse
    one, as I read it and did not trace, because of two equal candidates the lower position
    wins the search's last tie).
    That is not promised: it is the pivot order's choice.
  - **Seed 1: the dense path reports two positions, 9 and 11, for a basis one short of full
    rank; the sparse one reports 9.** Finding H1.
  - Rows: different on all 12 seeds, as lists and as sets (seed 0: sparse [7, 12], dense
    [9, 3]). The dense rows are not ascending; they are the rows its row exchanges left
    in the deficient places. So the REPAIRED basis differs between the two paths on every
    one of the 12: other logicals enter.
- **How the simplex uses the report** (read: `SimplexEngine.refactorize` and `repairBasis`,
  `SimplexEngine.swift` 577 to 624): a `.singular` with positions that are not empty is
  repaired, at most four times, then the all-logical basis; with empty lists (the
  placeholder until now) it went to the all-logical basis at once. `repairBasis` puts the
  logical of `rows[k]` into `positions[k]`; **if that logical is already basic it takes the
  first nonbasic logical instead**, whatever its row (note H3).
- **A report on an invertible basis** (the added section of the brief). While the floor of
  §5.2 refuses such a basis, the report names columns of an invertible basis; the pairing
  is still one S6 allows (the rows are active, the repaired basis is invertible by `dgesv`:
  `aReportOnAnInvertibleBasisPairsActiveRowsToo`, which asks nothing once the basis
  factors). Ran:
  - G2, diag(1e12, −1): `positions [1], rows [1]`. Position 1 already holds the logical of
    row 1, so **the repair is the same basis again** (note H2).
  - The big-M basis [[−1, 1e12], [0, 1]]: `positions [0], rows [1]`: the logical of row 0 is
    put out for the logical of row 1; the structural column stays. The repaired basis
    [[0, 1e12], [−1, 1]] is invertible. By hand, not run: the sparse factorization refuses
    it again for the same reason (the −1 below the floor of 10), with the same report.
- **Not yet in these two steps:** the repair as a test through `SparseLU` (step 3); the
  other singular cases and the measurements (step 4); no false alarm (step 5); no engine
  calls the type.
- Lint: as before (`LU-06.2-lint.log`). Kit `LU-06.2`: 2 files.

### After step 2

- `SparseLUTests` passes in full: 103 (96 before, 3 of step 1, 4 of step 2). The tree's
  `SparseLU.swift` and `SparseLUTests.swift` are byte for byte kit `LU-06.2`;
  `Constants.swift` is untouched; three files differ from `base`: those two and
  `SparseLUFindingTests.swift`.
- Then the one edit to `SparseLUFindingTests.swift`: one bare test appended (H1), red
  (`LU-06.2-finding-red.log`: that suite, 6 tests, 6 red: the five of before and mine).
  **For the agent of step 5: the whole Numerics target now has thirteen names red on
  purpose, the twelve of `numerics-names-before.txt` and
  `theDenseReportOfOneRepeatedColumnNamesOnePosition()`.** I did not run the whole target
  again.
- No job of this package is left running.

### Open choices (steps 1 and 2)

1. **`unpivoted()` reads the flags and stops on lists of two lengths (a precondition).**
   The other ways: an `assert` (gone in release); no check; reading `pivots`. It does not
   check that each list has `m − pivots.count` entries.
2. **The pairing is by rank in the two ascending lists**, the row's words. Any other
   pairing of the same lists repaired every case I ran. The dense path pairs otherwise
   (its rows come from its row exchanges), so LU-08's swap changes which logicals enter
   after a repair. If one pairing is wanted for both paths, that is a switch to offer;
   none is built.
3. **The test of LU-05.1 keeps its name**, `…ThrowsAnEmptySingularWhenShort`, which is now
   false as a name (its doc says so). The brief allowed the expectation and nothing else;
   renaming it is one line.
4. **The doc of the throw names its causes** (singular; drops; an entry that is not
   finite; no entry passing `pivotThreshold`; the floor refusing an invertible basis). I
   rewrote the sentence that finding 2 of the review of LU-05.1 is about; that review's red
   test is not in this tree, so I did not run it against the new wording.
5. **A basis the floor refuses though it is invertible is reported like any other**:
   nothing is repaired here and no rule is added (the brief). The report then names
   columns of an invertible basis.
6. **The 12 report lines the row's test prints** (sparse beside dense) are a measurement,
   not an assertion: the dense report is not pinned.

### Findings (steps 1 and 2)

- **H1 (low; in the dense path, existing code; red test).** On the row's case data, seed 1
  (column 2 in positions 3 and 9 only: one short of full rank), `DenseLUBasis` throws
  `.singular(positions: [9, 11], rows: [12, 3])`. Position 11 holds a column that depends
  on no other: with position 9 alone replaced the basis is invertible (the sparse report
  names 9 alone; `dgesv` solves the repaired basis). So today's repair puts a healthy
  structural column out of the basis there. No wrong answer follows; the basis is poorer
  by one column. `SparseLUFindingTests.theDenseReportOfOneRepeatedColumnNamesOnePosition`.
- **H2 (a consequence of G2 and of finding 1 of the review of LU-05.1; no new test, by the
  brief).** On diag(1e12, −1) the report pairs position 1 with row 1, whose logical is
  already in position 1. Replacing it is no change, so a repair loop makes no progress
  (the engine would use its four repairs and go to the all-logical basis; read, not run).
- **H3 (a note for LU-08; read, not run, no test: the engine is not reachable from this
  target).** `repairBasis` takes "any nonbasic logical" when the reported row's logical is
  already basic; that can be the logical of a pivoted row, which S8 (c) shows can leave
  the basis singular. With the sparse report this branch is reached only when the largest
  entry of B is above 1e11: otherwise the −1 of a basic logical of an active row is a
  usable singleton and the run cannot end with it (argued on paper from `factorize` and
  `choosePivot`, not tested, not in Lean).
- **H4 (row LU-06.2, wording, no test).** "The reported position is one of the two
  repeats": on 8 of its 12 seeds the case data has three or four repeats and two or three
  positions are reported.

### Not checked (steps 1 and 2)

- No release build. No test of another target ran; the whole Numerics target ran before
  step 1 only. No timing (`unpivoted()` is O(m) and runs only on the throw).
- Not in Lean, and said where used: flags and pivots name the same sets (read from the
  code; tested against `pivots`); S6 (b) for several positions; "exactly k − 1 of k equal
  columns are reported" (at least k − 1 is plain; exactly needs the rest to be
  independent, true on the 12 seeds); the paper argument of H3.
- That the sparse factorization refuses the repaired big-M basis again: by hand.
- `unpivoted()` on a workspace whose `pivots` were appended by hand; a NaN or a negative
  tolerance as an argument of the initializer (what it then reports).
- Rows of LU-07 and LU-08 were read: `SparseLUBasis.refactor` can pass the thrown error
  on as it is; nothing of them is built. HiGHS was not consulted.
- No review, no mutation run, no Lean, no git command, no sub-agent. Written only under
  `pkg/Sources`, `pkg/Tests`, `lu06/logs`, `lu06/authors` (and the kits by the kit
  command). Three commands were moved to the background by the harness (the Numerics run
  before step 1, the red run of step 1 and my wait for it); I waited for each; none is left.
- Lint after the finding test: as before (`final-lint.log`).

## Step LU-06.3 (author; model `claude-sonnet-5-6`), test only

- Clock: 14:03:20 to 14:10:07 (6 min 47 s), of which three builds slowed by the load: 126.28 s,
  53.58 s, 80.21 s. Test runs 35 s, 35 s, 27 s.
- Added at the end of `SparseLUTests.swift` (no existing line changed, no source change): the
  private helper `repairBySparseLU` (the `repair` of `BasisFactorizationTests` on `SparseLU`;
  as many rounds as the reports ask for; `nil` on another error, lists that cannot be used, a
  report that changes nothing, or more than m rounds) and the row's test
  `aRepeatedColumnIsReportedAndRepairedBySparseLU` (same 12 seeds; thrown, repaired, at least
  one round; `ftran` against `denseSolve` of the repaired basis, and `btran` against the
  transpose as the dense test does; 3 right-hand sides each; 1e-8 times 1 + the reference
  solution's largest entry, which is stricter than the dense twin's scale).
- Red, twice, both against something wrong in the TEST: `LU-06.3-red.log` (a stub repair that
  replaces nothing: 12 issues, "the repair did not converge" on every seed);
  `LU-06.3-red2.log` (the real repair, `ftran` compared with the TRANSPOSED solution: 36
  issues, all 36 comparisons). The repair and `ftran` needed no change in the source, so the
  green is a confirmation of steps 1, 2 and LU-05.
- Green (`LU-06.3-green.log`): `SparseLUTests` 104 passed. **Every one of the 12 seeds needed
  exactly one round of repair**; no second round here.
- Lint: as before (`LU-06.3-lint.log`). Kit `LU-06.3`: 3 files (the third is the finding file
  edited after kit 2).
- Findings: none. Open choices: none new.
- Not checked: no release build; no other test target and not the whole Numerics target; no
  review, no mutation run.

## Step LU-06.4 (author; model `claude-fable-5-2`), tests and the measurement

- Clock: 14:20:22 to 14:22:58 (kit `LU-06.4`, 2 min 36 s), then one wording correction in a
  test of mine and a second kit, `LU-06.4b`, at 14:24:45 (4 min 23 s from the start). **Kit
  `LU-06.4b` is the step; `LU-06.4` is superseded.** The correction: the table's last count
  was worded "ended all-logical" and counts only the engine's fall back
  (`installSlackBasis`); it now reads "fell back to all-logical", in the lines and in the doc.
  No number changed. The brief asks for one kit a step: say if the second should not count.
  Builds 17.04 s, 15.97 s, 19.17 s; nothing slow enough to take off the clock.
- Added at the end of `SparseLUTests.swift` (no existing line changed, no source change, no
  constant): seven private helpers (`denseReport`, `worstSolveError`, `columnName`,
  `columnNames`, `scalingColumn`, `engineRepair`, `engineRefactorize`), the struct
  `PathTally`, and four tests.
- Red (`LU-06.4-red.log`), 21 issues in the four tests, against stubs in the TEST:
  `linearlyDependentColumnsAreReportedAndRepairedBySparseLU` 7 (two positions expected where
  one is thrown; the six solves compared with the transposed solution);
  `aNearlySingularBasisIsTreatedAsSingularBySparseLU` 11 (the default report taken with the
  tolerance switched off: 3; the two floors around the smallest pivot swapped: 2; six solves);
  `howOftenABasisWithOneScaledColumnIsCalledSingular` 1 and
  `whatEachFactorizationSaysOfTheBasesOfTheReviews` 1 (an empty expected table), **and one
  issue that was a wrong claim of mine**: I asserted that `dgesv` solves each of the four
  bases of the reviews; the judge of step 2 (`denseSolves`, residual at most 1e-6) does not
  pass the transposed big-M basis. The assertion became a word in that basis's line.
- Green (`LU-06.4-green.log`, and `-green2.log` after the wording): `SparseLUTests` 108
  passed. No source change was needed, so the green is a confirmation of steps 1, 2 and
  LU-05, by name: both row tests.
- **`linearlyDependentColumnsAreReportedAndRepairedBySparseLU`** (the dense twin's data:
  9 × 9, column 2 = column 0 + column 1). Thrown: positions [1], rows [0]. Asserted: one
  position, one of 0, 1, 2 (the eight pivoted columns are independent, so they cannot hold
  all three; argued, not in Lean), one row; the repair converges, one logical a round;
  `ftran` and `btran` against `denseSolve` of the repaired basis's OWN matrix, 3 right-hand
  sides, 1e-8 of 1 + the solution's largest entry. **One round**; worst error 9.9e-16.
  The dense path reports positions [2], rows [7] on the same basis: another column out
  (x2 for s7, where the sparse path puts x1 out for s0), so the repaired bases differ.
- **`aNearlySingularBasisIsTreatedAsSingularBySparseLU`** (the dense twin's data: positions 0
  and 1 differ by 1e-13 in row 2; the largest entry of B is 3, asserted). Thrown at the
  default: positions [1], rows [2] (asserted: one position, 0 or 1; one row). With the
  tolerance 0 the basis factors, as in the dense twin, and its smallest pivot is
  9.9976e-14 (asserted between 0.5e-13 and 2e-13, and below 1e-11 × 3). **The rule of the
  row, "1e-11 times the largest entry of B":** a tolerance of half that pivot over 3 factors,
  one of twice it throws. The largest PIVOT is 3 here too: this case cannot tell the
  largest entry from the largest pivot (the difference between the two paths), and no test
  of mine does.
- **Point (ii).** On the nearly singular case the two paths report the same thing,
  `positions [1], rows [2]`, and the repaired basis is the same, [x0, s2, x2, x3, x4, x5]
  (invertible by `dgesv`); the sparse path factors it in one round, worst solve error
  4.1e-16. Printed, not asserted (as step 2 left the dense report).
- **Point (i).** Ran `DenseLUBasis().refactor` on G2's basis diag(1e12, −1) (structural
  column x0 in position 0, the logical of row 1 in position 1), in
  `whatEachFactorizationSaysOfTheBasesOfTheReviews`: **it throws too,
  `.singular(positions: [1], rows: [1])`, the same report as `SparseLU`.** Finding I1.

### The table (point (iii)), `howOftenABasisWithOneScaledColumnIsCalledSingular`

The 40 bases of `randomSparseFamily()`; in each, one structural column of the basis (the
first structural position from `seed mod m` on, around the end; all 40 have one) is
multiplied in the problem's matrix. Unscaled, `dgesv` solves all 40 (asserted). "Singular":
the factorization throws `.singular`. "Positions": positions reported, summed over the 40
(the 40 bases have 3,280 positions and 1,690 structural columns). The last three columns are
what `SimplexEngine.refactorize` would do with the report: **a copy of the engine's loop in
the test (`engineRefactorize`, `engineRepair`: read from `SimplexEngine.swift`, not called;
the engine is not reachable from this target)**: up to four repairs, then the all-logical
basis.

| factor | dense singular | sparse singular | positions, dense / sparse | structural columns lost, dense / sparse (of 1,690) | scaled column put out, dense / sparse | fell back to all-logical, dense / sparse |
|---|---|---|---|---|---|---|
| unscaled | 0 | 0 | | | | |
| 1e+6, 1e−6 | 0 | 0 | | | | |
| 1e+9, 1e−9 | 0 | 0 | | | | |
| 1e+12 | 40 | 40 | 3,240 / 3,238 | 1,689 / 1,690 | 39 / 40 | 33 / 40 |
| 1e+15 | 40 | 40 | 3,240 / 3,240 | 1,690 / 1,690 | 40 / 40 | 34 / 40 |
| 1e−12 | 40 | 40 | 40 / 40 | 40 / 40 | 40 / 40 | 0 / 0 |
| 1e−15 | 40 | 40 | 40 / 40 | 40 / 40 | 40 / 40 | 0 / 0 |

- **On this family the two paths never disagree on "singular"** (dense alone 0, sparse alone
  0 at every factor): the scaled column's dominant entry is its pivot, so "the largest
  entry" and "the largest pivot" are the same number. Both false alarms begin between 1e9
  and 1e12 (the rule's 1e11); k = 10 and 11 were not run.
- A column times 1e−12 or less: that column alone is reported and put out for a logical;
  one repair; the basis loses the scaled column, on both paths.
- A column times 1e+12 or more: every OTHER position is reported (m − 1 of m), since every
  other pivot is below the floor. The repairs do not converge on the sparse path (40 of 40
  fall back to the all-logical basis after four repairs); on the dense path 33 or 34 fall
  back and the others end with no structural column, or with the scaled one alone (one basis
  at 1e+12), by repairs. A healthy basis is lost whole on both paths.
- So the added column "what the repair does with the sparse report on a basis the dense
  path solves" is empty on the row's family: there is no such basis in it. It is in the
  rows below.

The rows the brief adds, `whatEachFactorizationSaysOfTheBasesOfTheReviews` (x: structural
column, s: logical of that row; "repaired to" is one `engineRepair`, "in the end" the loop):

| basis | `dgesv` (the judge of step 2) | dense | sparse | the engine's repair with the sparse report |
|---|---|---|---|---|
| G2 diag(1e12, −1), [x0, s1] | solves | singular, positions [1] rows [1] | the same | s1 is basic already, so "any nonbasic logical" s0 is taken: [x0, s0], which is singular; then back; 4 repairs, fall back to [s0, s1]: x0 lost. The same on the dense path today |
| big-M [[−1, 1e12], [0, 1]], [s0, x0] | solves | factors | singular, positions [0] rows [1] | s0 put out for s1: [s1, x0], refused again, s1 put out for s0, and so on: 4 repairs, fall back to [s0, s1]: **the big-M column x0 is lost** |
| its transpose [[−1, 0], [1e12, 1]], [x0, x1] | does not solve to 1e-6 | singular, positions [1] rows [0] | the same | x1 put out for s0: [x0, s0], refused again; 4 repairs, fall back: both columns lost, on both paths |
| [[1, 2e6], [2e-6, 1]], [x0, x1] | solves | factors | singular, positions [0] rows [1] | **x0 put out for s1**: [s1, x1] factors; one repair |
| 210 LP-like bases, magnitudes 1e-6 to 1e6 (review of group LU-04) | | factors 8 of the 10 | 10 end short | quoted from that review, not run again |

Both tables are pinned as strings in the two tests: a record of 2026-12-22 under today's
rules, not a requirement (open choice 1).

### After the kit

- One bare failing test appended to `SparseLUFindingTests.swift` (I1), red
  (`LU-06.4-finding-red.log`: that suite, 7 tests, 7 red). **For the agent of step 5: the
  whole Numerics target now has fourteen names red on purpose: the thirteen of before and
  `theDenseFactorizationFactorsALogicalBesideAnEntryOf1e12()`.** The tree's `SparseLUTests.swift`
  is byte for byte kit `LU-06.4b`; `SparseLU.swift` is as kit `LU-06.3` had it; the finding
  file differs from every kit by that one test. Lint as before (`LU-06.4-final-lint.log`).
  I did not run the whole target. No job of this package is left running.

### Open choices (step 4)

1. **The two tables are pinned** (the lines compared with strings), so the measurement is a
   test that goes red when a rule changes, and has to be rewritten then. The other way:
   printed only, as step 2 left its dense reports. Points (ii) and the dense report on the
   dependent case are printed only.
2. **The scaled column is a structural column of the basis, scaled in the problem's matrix**
   (so positions keep their meaning for the repair). A logical is never scaled; rows are
   never scaled.
3. **The solves are held to 1e-8** (the brief's number for step 3); the dense twin of the
   dependent case allows 1e-6. Both cases are at 1e-15.
4. **Two kits** (above).
5. **Offered, not built** (the owner's rule on an open choice): a switch for the floor,
   relative to the largest entry of B (today's §5.2), to the largest pivot (the dense
   path), or to the largest entry of the pivot's own position (named by the review of group
   LU-04). What the table says to that choice: the first two refuse a column times 1e±12
   alike, 40 of 40; only the third kind could pass it, and it is not measured.

### Findings (step 4)

- **I1 (high by the owner's rule on healthy cases; in the dense path, existing code, the
  default today; red test).** `DenseLUBasis` throws `.singular` on diag(1e12, −1), and on
  each of the 40 bases of LU-04 with one column times 1e12, 1e15, 1e-12 or 1e-15: bases
  that are the unscaled, well-conditioned ones after a column scaling. With the engine's
  loop (my copy) the basis then loses the scaled column (down) or everything (up). It needs
  a column 1e11 away from the others after the problem's scaling, so it is rare; the
  review of LU-04.4 names where an unscaled basis can arrive (integer columns, the
  simplex's second run: not checked by me).
  `SparseLUFindingTests.theDenseFactorizationFactorsALogicalBesideAnEntryOf1e12`.
- **I2 (a note for LU-08, with H2 and H3 of step 2; seen in my copy of the engine's loop,
  not run through the engine, no test: the engine is not reachable from this target).** On
  G2 the report pairs position 1 with row 1, whose logical is already there;
  `repairBasis` then takes "any nonbasic logical", s0, and makes the basis [x0, s0], which
  is singular (row 1 is empty): the repair turns an invertible basis into a singular one,
  goes back and forth four times and falls back. On the big-M basis the sparse report makes
  the same loop out of a basis the dense path factors. H2's "replacing it is no change" is
  not what the engine's code does there.
- **I3 (row LU-06.4 and the brief, wording, no test).** "An invertible, badly scaled basis"
  holds for the row's family and for three of the four added bases by the judge used here;
  the transposed big-M basis is not solved by `dgesv` to a residual of 1e-6 (I did not print
  the residual), and both paths refuse it.

### Not checked (step 4)

- No release build. Not the whole Numerics target, no other target. No timing.
- The engine's loop is a copy in the test: nothing ran through `SimplexEngine`. The copy
  leaves out everything but `head` (statuses, the hash, the weights).
- k = 10 and 11; a row scaled; more than one column scaled; a logical scaled; the 210 bases
  of the review of group LU-04 (quoted). Whether a per-position floor passes these cases.
- That the reported position of the dependent case is among the dependent columns: argued
  from the rank, tested on this one matrix, not in Lean. Nothing is built on it.
- HiGHS was not consulted on what it calls singular.
- No review, no mutation run, no Lean, no git command, no sub-agent, no scratch probe (the
  table was finished inside the step). Written only under `pkg/Tests`, `lu06/logs`,
  `lu06/authors` (and the two kits by the kit command).

## Step LU-06.5 (author; model `claude-sonnet-5-6`), test only

- Clock: 14:28:41 to 14:30:35 (1 min 54 s), builds 38.84 s and 17.22 s; nothing taken off.
- Added at the end of `SparseLUTests.swift` (no existing line changed, no source change, no
  constant): the private helper `diagonallyDominant(order:density:seed:)` and the row's test
  `aWellConditionedBasisNeverThrows`: the 40 bases of `randomSparseFamily()` and 20 of order 50
  (seeds 6500 to 6519, densities 0.02, 0.05, 0.1, 0.3, 1.0 in turn), default threshold and
  tolerances; a throw is recorded with seed, m and the error.
- Red (`LU-06.5-red.log`), against a break in the TEST, then removed: the column of position 0
  put into position 1 too in all 60 members. 60 issues, one for each, each naming seed, m and
  `.singular(positions: [1], rows: [i])`.
- Green (`LU-06.5-green.log`): `SparseLUTests` 109 passed. **None of the 60 throws**; no source
  change, so this is a confirmation of LU-05 and steps 1 and 2. The family was not bent.
- Lint as before (`LU-06.5-lint.log`). Kit `LU-06.5`: 3 files.
- After the kit, the whole Numerics target (`numerics-after.log`): 250 tests in 18 suites, 14
  issues. `numerics-names-after.txt` against `numerics-names-before.txt`: the only new names are
  H1 (`theDenseReportOfOneRepeatedColumnNamesOnePosition`) and I1
  (`theDenseFactorizationFactorsALogicalBesideAnEntryOf1e12`), both red on purpose. Nothing else.
- Findings: none.
- Open choice: "diagonally dominant" is strictly BY COLUMNS with margin 1 (so nonsingular, and
  the 1-norm of the inverse is at most 1), every column structural, the diagonal in place. By
  rows, or with logicals mixed in, would be other readings.
- What this green does not say: the 60 bases have no entry far from the others, so none comes
  near the floor. The known refusals of healthy bases (G2, the big-M basis, the LU-04 group's
  [[1, 2e6], [2e-6, 1]]) are outside both families and stay as they are. The 40 bases of
  LU-04 are not all diagonally dominant and their conditioning is not measured.
- Not checked: no release build; no test target but Numerics; the solves on the 20 new bases
  (the row asks for factoring only); no review, no mutation run, no Lean, no git command.
  Nothing left running.
