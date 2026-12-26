# Review of step LU-04.3 (`eliminate`, second half: the update through the scatter, fill)

Reviewer: `claude-opus-5-6` (the row names Opus 5.5 · high). Tree: `MINE/tree`, debug only,
machine load 30 to 1000. Test file: `tree/Tests/ZTronLPNumericsTests/ReviewLU04Step3Tests.swift`:
4 tests, 1 red (the finding), 3 green. Output: `review.log`; the whole Numerics target:
`scratch/numerics.log` (215 tests, 11 red: this finding and the 10 known ones; `SparseLUTests` green).

## Finding

1. **Medium, cost (open choice 4): a position's list grows without bound against m.**
   `SparseLU.swift`, `subtractPivotRow` (`positionRows[p].append(Int32(k))`, no search) with
   the drop above it, which leaves the naming. Each time a row loses its entry in p and is
   filled there again, it is named once more: not "twice", as the invariant on `Workspace`
   says, but as often as it happens. `columnMax` and `choosePivot` walk every naming, and each
   naming of an active row costs up to the row's length (`entry`). So the sentence of
   `sparsestPositions` ("at worst ... every active position once, each at the cost of its rows'
   lengths") is no longer the worst case either.
   - Ran, a matrix built for it (`s3Alternating`: n pivot rows with ±1 in position 0, signs
     alternating, over r rows with a 1 in each pivot position), factored by `factorize`: order
     153, nonsingular, the list of position 0 ends at **1,351 namings (8.8 m)**. Order 252
     (n = 200, r = 50): 3,950 (15.7 m). The growth is about r·n/2.
   - Time in debug, one run each on a loaded machine, against the same pattern with all signs
     equal (no cancellation, list at most m): 1.18 s against 0.51 s at m = 152, 15.8 s against
     2.1 s at m = 252, 22.3 s against 5.0 s at m = 302. The n of these runs is even, so the
     alternating matrix is singular by one (the last pivot is not taken).
   - **On the family it does not matter**: order 160, longest list 144 (0.9 m; it was 38 at the
     build), 44 repeated namings in all lists together in the worst case, 0 to 3 in most. On
     random ±1 matrices of order 160 with about 5 further entries a row: longest 98, 862 of
     4,334 namings repeated. I have no LP basis where it is large. The grade is the brief's
     rule for a cost that §5.2 does not state (it has lists of "the rows that hold an entry").
   - The factors are right all the same (below).
   - Smallest repair: at a drop, take the row out of the position's list; or compact a list
     when it has doubled. A search before the append (mutant M1, ran) turns the finding test
     green and keeps the factors, at the cost of the list's length per fill. Any of these
     changes the exact lists pinned by `fillIntoAPositionThatStillNamesTheRowListsItTwice`
     and `aDroppedEntryCanComeBackAsFill`. If it is left: the invariant should say "named
     again each time" and "a list can be longer than m".
   - Test: `ReviewLU04Step3FindingTests.aPositionsListStaysWithinTwiceTheOrder`.

No critical or high finding: no wrong value, no second multiplier, no trap seen.

Remark, no test: the doc of `eliminate` says the rows of B are the reduced row plus the
multipliers times the U rows (E1), and "only up to the drops". In doubles it is also up to
rounding.

## Checked and found sound (ran)

- **The step against one written a second time**, compared after every step of a full
  elimination, value for value and not to a tolerance: 300 matrices of order 2 to 18
  (uniform; ±1; magnitudes 1e-6 to 1e6; stored zeros; a column twice), rows and lists
  shuffled, 0 to 4 extra namings per list; pivots of the search and arbitrary ones; drop
  tolerance 0, 1e-14, 1e-3. 2,751 steps, 6,574 entries gained, 783 lost (net per row).
  Pattern, both counts, one entry per place, every entry's row in its list, scatter cleared.
  Rows outside the eta keep entries and order, positions outside the pivot row keep list and
  count (E5). `everyStepIsTheStepWrittenASecondTime`.
- **A repeated naming gives one multiplier**: 1,306 of those steps had the pivot position's
  list name a row holding an entry more than once; each eta had each row once.
- **Readers of the lists**: `factorize` with 8m random extra namings per list against clean
  lists, 100 matrices: same number of pivots; where complete, the same pivots, multipliers and
  U rows. `repeatedAndStaleNamingsDoNotChangeTheFactors`. `sparsestPositions` reads counts.
- **The marks**: the second row of an eta sees what the first saw (mutant M2 is caught). Read:
  the pivot's own mark stays on; in a row k that held a position twice (no code makes one)
  only the first entry changes, which is right for the sum. A pivot row with a position twice
  loads the sum: read, not run.
- **E6**: with the search's pivots at 0.1 the largest multiplier was 9.65, none above 10. By
  hand, not in Lean: the rounding of `0.1 · columnMax` cannot push the computed quotient
  above 10.
- **E1 in doubles**: after every step the rows of B come back within 4(t+1)·2⁻⁵²·(sum of
  magnitudes), 60 matrices. `everyRowComesBackWithinTheRoundingOfTheUpdates`.
- **Stored zeros in this step's kit**: emulated by a drop test that is always false (M20), not
  by building the kit. 200 matrices (±1, a column twice): the same number of pivots as with
  exact zeros dropped. Read: a position or row whose one entry is a zero is refused by
  `canBePivot` and stays active; a zero beside a nonzero only delays a singleton to the search.
- **The row's "done when"** is met: `oneEliminationLeavesTheSchurComplement`, 3 × 3, exact.
- **LU-01 to LU-03**: `group.diff` removes no line of `SparseLUTests.swift`; the suite passes.

## Mutants (all ran, one instrumented source, switch `LU43`)

| # | Change | Group's 74 tests | Mine |
|---|---|---|---|
| M1 | search the list before appending | killed (exact lists) | passes; it is a repair |
| M2 | marks not put back | killed | killed |
| M3 | pivot position not skipped | killed | killed |
| M4 | eta stops at a naming with no entry | killed | killed |
| M5 | `columnMax` stops at an active row with no entry | killed | killed |
| **M6** | **`choosePivot` stops at an active row with no entry** | **survives** | killed by `repeatedAndStaleNamings...` |
| M7 | list not appended on fill | killed | killed |
| M8 | scatter not cleared at the end | killed | killed |
| M11 | `colCount` not raised when the row is already named | killed | killed |
| M13 | fill put first in the row | killed (slots pinned) | passes: no value changes |
| M14 | position singleton looks at the first active naming only | killed | killed |
| M17 | update by fused multiply-add | killed (1e-14) | killed |
| M18 | rows with a multiplier below 1e-9 skipped | killed | killed |
| M19 | fill from a pivot-row value below 1e-9 skipped | killed | killed |
| M20 | nothing dropped (this step's kit) | killed | killed |

M6 is a line of LU-03, but only a drop makes the state it fails on (an active row still named).
None of the mutants of this step's own code survives. The new tests were run against M1, M6,
M13 and M14 only; "killed" by mine elsewhere is by `everyStepIsTheStepWrittenASecondTime`.

The source was put back: `cmp` of `scratch/SparseLU.swift` and `scratch/Constants.swift` with
the tree's files is clean, and the final run was built from them.

## Not checked

- A release build; a real LP basis; an order above 302; the step's kit built by itself.
- `verification/lean/SparseLUElimination.lean` is **not in my tree** (no such file), so I took
  E1 to E8 from the brief and did not read the proofs. The doc comments name that file.
- Non-finite values through the update; a pivot row that holds a position twice.
- F1 to F3 of the author (not this step's); HiGHS's source.
