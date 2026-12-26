# Review of group LU-02 (singleton pivots of the sparse LU factorization), the whole group

Reviewer: Opus 5.5 · high. Tree: `REVIEW/tree` (frozen after LU-02.6), debug builds only.
Test file: `tree/Tests/ZTronLPNumericsTests/ReviewLU02Tests.swift` (3 finding tests, red; 6
confirmation tests, green; 2.5 s in debug). Output: `review.log`. `SparseLU.swift` was
replaced by an instrumented copy (mutant switch read from `LU02_MUTANT`, a scratch counter of
entries visited) for the probes and the mutants and put back: `cmp scratch/SparseLU.swift.orig
tree/Sources/ZTronLPNumerics/SparseLU.swift` and `cmp scratch/Constants.swift.orig
tree/Sources/ZTronLPNumerics/Constants.swift` are identical, then rebuilt before the final run.
The probe suite was deleted from the test file before that run.

## Findings

The factors are right on every matrix I built; the findings are a cost and two wordings.

1. **Medium, cost (the author's F1, measured).** `SparseLU.swift:237–240`
   (`pivotRowSingleton`): each multiplier needs `rows[other].firstIndex(where:)` (a search)
   and `rows[other].remove(at:)` (a shift), so removing an entry costs the length of its row.
   §5.2 (spec line 1044–1045) says the phase runs "in O(nonzeros)". Numbers (entries visited,
   from the scratch counter, and exact by formula):
   - dense lower triangle of order m bordered by 3 dense rows (the `rows` border of LU-02.6, so only
     row singletons can take it): m = 200, 400, 800 give 1,415,300, 10,990,600, 86,621,200 visits
     for 20,709, 81,409, 322,809 nonzeros (×7.8 per doubling where the nonzeros grow ×3.9).
     The same triangle with no border, taken by positions, visits 20,100 and 80,200 (= nonzeros).
   - LP-like basis (`reviewBudgetRows`: two dense rows, a budget and a cardinality row, and d
     rows of one entry): 3d + 4 nonzeros, 2(d+2) + … ≈ d² visits: 1.0 M at d = 1,000,
     16 M at 4,000, 64 M at 8,000. Debug time with the positions permuted, so the search walks
     half the row: 0.041 s at d = 1,000, 0.59 s at 4,000 (×14.6 for ×4 nonzeros; 3.5 s at 8,000
     in an earlier run). With the entries found at the front (no permutation) the shift is a
     `memmove` and d = 32,000 took 0.29 s.
   - On short rows it does not show: my 132 matrices (the `mixedBasis` family among them)
     visit 19,316 entries for 58,406 nonzeros.
   Graded medium, not high: it needs a long row of B hit by many row singletons. That is LP-like
   (a budget or cardinality row in a basis whose other rows hold one basic entry), but I did not
   measure it on a real basis or in release.
   Smallest repair: keep the value with each row in the position lists (`positionRows[p]` as
   (row, value), or a parallel list) and read the multiplier there. Then drop the entry from
   `rows[k]` lazily: lower the counts only, and let whoever next reads `rows[k]` filter entries
   in inactive positions (a position pivot moving the row to U, LU-04's `loadPivotRow`). That is
   the other reading of open choice 3: `expectConsistent`, `SparseLUTests.swift:503` and the
   `Workspace` invariant change with it. A swap-remove alone removes the shift, not the search,
   and the group's test at line 503 pins the order anyway (mutant M15). HiGHS: as I recall
   `HFactor::buildSimple`, the singleton phase works on the column copy with counts only and
   builds the row copy for the kernel afterwards. That is from memory: I read no file outside
   the review folder. Test: `ReviewLU02FindingTests.rowSingletonsCostTheSquareOfALongRow`
   (ratio 14.6, bound 8, best of three on each side).
2. **Low, wording of the specification.** Row LU-02.5 (spec line 4031) says "drain both queues
   (positions first, lower index first, …)". The code takes each queue first in, first out
   (open choice 4). On the 4 × 4 of `theQueuesDrainPositionsFirstInTheOrderQueued`, position 3
   goes before position 2 while both wait. The built reading is sound and needs no heap, and
   the set of pivots does not depend on the order (finding none, below), so the row should
   change, not the code. Repair: "(positions first, each queue in the order it was filled,
   seeded ascending, stale entries skipped)". Found by reading; the row's done-when is met.
   Test: `rowLU025SaysLowerIndexFirstWhereTheQueuesAreFirstInFirstOut` (1 issue).
3. **Low, a contract the next row does not state (open choice 5).** `runSingletons()` does not
   seed, and row LU-04.5 (spec line 4054: "alternate `runSingletons()` with `choosePivot` and
   `eliminate`") does not name `seedSingletonQueues()`. Read as written, the first run takes
   nothing (0 of 25 on the all-logical basis, ran it). Every pivot then goes through the
   O(active) pivot search (O(m²) on an all-logical basis instead of O(m)), and row singletons
   meet the threshold. The factors would still be right. Repair, either: LU-04.5 says "seed,
   then alternate", or `runSingletons` seeds itself when no pivot has been taken and both queues
   are empty. Test: `aRunThatWasNotSeededTakesNothingAndRowLU045DoesNotSaySeed` (red while
   neither is done).

## Judge first

1. **The factors are right.** 132 matrices of my own (`reviewMatrices`), ran:
   - kinds: permuted lower triangles; triangles bordered by a 2- or 4-wide dense block, with
     the border partly or fully filled; random sparse matrices; orders 1 to 124; entries of
     magnitude 1, 10^±1 and 10^±8; the 36 `mixedBasis` bases; 6 bases naming a structural column
     three times and a logical column twice; stored zeros of both signs; 1 × 1 (−7, 1e-300,
     empty); m = 0.
   - The run, replayed through the primitives, equals `runSingletons` pivot for pivot.
   - After every pivot (m ≤ 64) and at the end: the active part is B over the active rows and
     positions, entry for entry and bit for bit, with nothing lost, gained or doubled; every U
     row is its row of B over the positions not pivoted before it (so U is triangular in pivot
     order); every eta holds exactly the rows not pivoted before it with an entry in the
     position, each with `B[k][p] / pivot` bit for bit; no pivot is 0, NaN or below the floor.
   - The rows of B come back entry by entry to 1e-12 relative (exact where B is 0).
   `expectConsistent` checks the counts, the flags, no entry in a pivoted row or position, the
   lists naming the rows, and one non-zero own entry per U row. It does not check: any value
   (pivot against B, U entries, multipliers); that no active entry was lost (only that the
   counts agree with what is left); the triangular shape (U entries only in positions pivoted
   later, eta rows only rows pivoted later); that an eta holds every other active row of the
   position and nothing else; duplicate positions in a row; the floor. My
   `reviewProblems` checks all of these.
2. **F1:** finding 1.
3. **Open choices.**
   - 1, sound. A zero, NaN or tiny singleton stays active, out of the queues; counts only fall,
     so it is never re-queued. The floor is relative to the largest entry of B; an absolute
     floor (mutant M8) passes the group's suite, and `theFloorIsRelativeToTheLargestEntryOfB`
     kills it. Strict against `DenseLUBasis`'s `<=`: visible only at exact equality. diag(1,
     1e-11) gives two pivots here and `.singular` from `DenseLUBasis` at the same tolerance
     (pinned in `anEntryAtTheToleranceIsAPivotWhereDenseLUBasisRefusesIt`): harmless, and it
     follows §5.2's "below". A larger difference is §5.2's, not this group's: `DenseLUBasis`
     measures against its largest pivot, §5.2 against the largest entry of B.
     The default tolerance inside `runSingletons()` equals the constant §5.2 names; LU-04.5
     must pass its own only when it differs.
   - 2, sound. With no threshold the multiplier is bounded only by the floor: |a_kp| / (1e-11 ·
     largest) ≤ 1e11, reached by a row singleton of 1e-11 beside an entry of 1 (pinned). On the
     `mixedBasis` family the worst is 0.219 (dominant entries 4 to 9 over entries ≤ 1). A row
     scaled by s gives multipliers up to about 1/(4s). Large multipliers bring no growth here
     (E4: the U row is the pivot alone, nothing else changes). A row with one entry v also makes
     ‖B⁻¹‖ ≥ 1/|v|, so the large multiplier reports B's conditioning; it is not made by the
     choice. Taking these without a threshold is, as I recall, what Suhl-and-Suhl-style codes
     and HiGHS do (memory, not checked). The other reading would send such rows to the nucleus,
     with fill and more search for LU-03/04.
   - 3, sound. It is the cause of finding 1; the lazy reading is its repair, and costs LU-03.2
     and LU-04 a `positionActive` filter when they read rows.
   - 4: sound as built; wording, finding 2.
   - 5: finding 3.
   - 6, sound. The `Workspace` doc states it; LU-05.3 must skip `pivots[t].position` in
     `uRows[t]` (or LU-04 could store the pivot apart).
   - 7, 8, sound.
   - 9 (twins, "a position with two rows of one entry"), and its mirror (two positions whose
     one entry is in one row), sound. The second is left active with count 0. On a singular
     basis, which twin is pivoted depends on the order of entries (shuffles of the column-twice
     bases); the number of pivots does not. LU-03's `sparsestPositions` will meet count-0
     positions first; with four of them `choosePivot` returns nil and LU-04 throws `.singular`.
     That is right for a singular basis; reporting is LU-06's.
4. **Step 6's test and the rows.** Every done-when of LU-02.1 to LU-02.6 is met as worded.
   LU-02.3's "each U row equals the matrix row over the positions still active" is met, though
   only trivially on an upper triangle (the whole row). The author's claim is right:
   - a position pivot lowers `colCount` only along its own row and queues no row; a row pivot
     lowers `rowCount` only in its own position's rows and queues no position. Checked after
     every pivot of the 132 matrices (`neitherKindOfPivotMakesASingletonOfTheOther`).
   - So no matrix makes the alternation matter in a singleton-only phase. Rows first finds the
     same rows and positions, and the pivots equal those of a correct alternation written apart
     (`reviewPeel`) on all 132 matrices.
   - Mutant M16 (drain the positions, then the rows, never return) is equivalent.
   - §5.2's "while a position has one active entry … while a row has one active entry" is met.
     The two kinds start to feed each other only through LU-04's eliminations.
5. **Determinism.** `SparseLU.swift` iterates no set or dictionary (grep). 20 shuffles of
   the entries of every row and of every position's list, on every matrix up to order 64: the
   same set of (row, position, value) and factors that reconstruct B. The sequence can change
   (273 of 2,640 shuffles in the probe): the position queue follows the pivot row's order, as
   the doc says. Same workspace, same pivots.

## Checked and found sound (what I ran)

- `swift test --filter ZTronLPNumericsTests.SparseLUTests`: 30 of 30 before any change.
- `ReviewLU02ConfirmationTests` (green): `theFactorsAreBOnMatricesOfMyOwn`,
  `neitherKindOfPivotMakesASingletonOfTheOther`, `thePivotsDoNotDependOnTheOrderInsideARow`,
  `theFloorIsRelativeToTheLargestEntryOfB` (kills M8),
  `anEntryAtTheToleranceIsAPivotWhereDenseLUBasisRefusesIt`,
  `theWorstMultiplierIsTheReciprocalOfTheTolerance`.
- The whole Numerics target after the restore: 153 tests in 15 suites, 4 issues: my three
  findings and LU-01's `rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros`.
- Doc comments of `SparseLU.swift`, `Constants.swift` and of the group's tests read true
  (the invariant, the queues, the primitives, `runSingletons`, `denseMatrix()`, the LU-02.6
  construction).

## Mutants

One instrumented build; each mutant run on `SparseLUTests` and on my confirmation suite
(`scratch/mutants.txt`, `scratch/mutant-*-{group,review}.log`). Issue counts are from the logs.

| # | Mutant | `SparseLUTests` | Review suite |
|---|---|---|---|
| M1 | multiplier `v / a_kp` | killed (40) | killed |
| M2 | eta's rows keep the entry (counts still lowered) | killed | killed |
| M3a | `rowCount[k]` not lowered (row pivot) | killed | killed |
| M3b | `colCount[p]` not lowered per row (row pivot) | killed | killed |
| M3c | `colCount[q]` not lowered (position pivot) | killed | killed |
| M3d | final `colCount[p] -= 1` dropped (row pivot) | killed | killed |
| M4a | stale test `colCount == 1` dropped (position) | killed | survived |
| M4b | stale test `rowCount == 1` dropped (row) | killed | survived |
| M4c | `positionActive` guard dropped (position) | killed (hand-set flag) | survived |
| M4d | `rowActive` guard dropped (row) | killed (hand-set flag) | survived |
| M5 | floor compared with `>` (refuse at equality) | killed | killed |
| M6 | rows first | killed | killed |
| M7 | U row without its pivot | killed | killed |
| M8 | absolute floor (`tolerance`, not `· largest`) | **survived** | killed |
| M9 | queues not cleared at the end | killed | survived |
| M10 | rows reaching 1 not queued | killed | killed |
| M11 | queue a position without `positionActive` | survived (equivalent) | survived |
| M12 | queue positions at `colCount <= 1` | survived (equivalent: a count-0 twin is skipped as stale) | survived |
| M13 | inactive rows get a multiplier | killed (hand-set flag) | survived (equivalent by the invariant) |
| M14 | the pivot row in its own eta | killed | killed |
| M15 | swap-remove (row order lost) | killed (line 503) | survived |
| M16 | positions drained, then rows, never back | survived (equivalent) | survived |
| M16b | position pivot looks at inactive rows | survived (equivalent: their rows are empty) | survived |
| M17 | `magnitude > 0` dropped (zero pivot) | killed | survived (no stored zero survives `init`) |
| M18 | `positionActive` dropped in the row guard | survived (equivalent by the invariant) | survived |
| M19 | returns `pivots.count` | killed | survived |
| M20 | position pivot's U row is the pivot alone | killed | killed |
| M24 | row queue seeded descending | killed | killed |
| M25 | seeding ignores `positionActive` | killed | survived |

The only non-equivalent survivor of the group's suite, M8, is killed by my suite. M11, M12, M13
(by the invariant), M16, M16b and M18 cannot be told apart from the code on any input of this
group.

## Not checked

- No release build or release run: the times above are debug. The release cost of finding 1
  (the search becomes a tight loop) is not measured.
- HiGHS: what I say of `HFactor` is from memory. I read nothing outside the review folder.
- Not run on a real LP basis with a dense row (MIPLIB, netlib), and not timed above d = 8,000.
  Memory was not measured.
- LU-03 to LU-06 do not exist yet; what I say they will meet is read from their rows.
- The Lean file was not recompiled; I relied on the brief's summary of E1, E3, E4, E6, E8.
- Arguments out of range, infinite entries, and a NaN or negative tolerance (the author lists
  them as not checked; I did not either).
- The lint; other test targets than `ZTronLPNumericsTests`.
