# Review of step LU-04.4 (drops), this step alone

Reviewer: Opus 5.6 (`claude-opus-5-6`; the row names Opus 5.5 · high). Tree: `step4/tree` (after step 5), debug builds only.
Test file: `tree/Tests/ZTronLPNumericsTests/ReviewLU04Step4Tests.swift` (11 tests: 1 finding, red with
2 issues; 10 confirmations, green; about 6 s). Output: `review.log`; the whole Numerics target:
`scratch/numerics-all.log` (222 tests, 11 red: the 10 known names and mine; `SparseLUTests` 74 green).

## Finding

1. **Medium: the absolute drop tolerance loses accuracy without reporting it, long before the
   false "singular" of the author's F2.** `SparseLU.swift:632` (`isDropped`), used at `:600` and `:618`.
   The code does what row LU-04.4 and §5.2 say; the rule is what loses. Ran it:
   - B = [[1, 1, 1e-9], [1, 3, 1.000005e-9], [0, 1, 2e-9]] (condition number 10 once the third
     position is multiplied by 1e9). `factorize` at the defaults returns 3 of 3. The update of
     (1, 2), 5e-15, is dropped, and B·x = (3, 5.000005, 3) is solved with a residual of 5.0e-6;
     `primalFeasibility` is 1e-7. Without the drop, and with today's `DenseLU`, it is at most 1e-14.
     The residual a drop leaves is (dropped value) · |x_p|, so it matters where |x_p| reaches about
     1e7, that is in a position of small entries.
   - Nine well conditioned matrices (orders 10, 30, 60) times c, error of the recovered B over its
     largest entry, all with the full count m: rounding (at most 5e-15) at c = 1 to 1e-2; up to 9e-10
     at 1e-6, 1e-7 at 1e-8, 2e-5 at 1e-10, 2.4e-3 at 1e-12, 0.1 at 1e-14, and about 1 for the three
     that still count m at 1e-15. Row LU-04.6 asks for 1e-10.
   - Can a basis arrive like this? The default scaling lifts such a column to about 1 when the
     columns are continuous. Integer columns keep the factor 1, so with three integer columns the
     entries of 1e-9 arrive as they are; so they do with `ScalingMode.none` and in the simplex's
     second run, which is unscaled (`Simplex.secondRun`). `Compile` keeps coefficients down to 1e-14.
     I ran the scaler on this matrix, not a solve: no engine calls the type, and I looked for no
     model of the corpus.
   - Why not high: the factors miss B by the drops and by nothing else, as the comment says; HiGHS
     drops at the same absolute 1e-14 (it also refuses kernel pivots below an absolute 1e-10, and has
     an option that removes small matrix values, 1e-9 by default). It would be high for a user with such a column
     once LU-08 replaces the dense LU, which has no such loss.
   - Repair (not written into the tree). **A tolerance relative to the largest entry of B repairs F2
     and the scaled family but not the small column** (3e-14 drops the same 5e-15; green
     confirmation), and it turns two of the group's tests red
     (`anEntryBelowTheDropToleranceIsRemovedAndOneAtItStays`,
     `factorizeSeedsTheQueuesAndPassesItsArgumentsOn`). A tolerance relative to the entry before the update,
     `dropTolerance · min(1, |a_kp|)`, removes the rounding noise it is there for: tried on updates
     only, the small column is solved, F2's 2 × 2 is factored, and all 74 tests of the group stay green. The
     scaled family still fails, because fill is still tested absolutely; fill cannot cancel, so it
     needs only the test for zero, as HiGHS does, and that would change
     `fillBelowTheDropToleranceIsNotAppended`. I did not run that second half.
   - Two of my green tests pin today's behaviour and turn red with a repair, on purpose:
     `theFalseSingularStartsWhereTheEntriesReachTheDropTolerance` and, for the operand-relative one,
     `aToleranceRelativeToTheLargestEntryStillDropsInASmallColumn`.
   - Test: `ReviewLU04Step4FindingTests.theDropToleranceLosesAccuracyWithoutReportingIt`.

**The author's F2, confirmed, medium.** On c·[[2,1],[1,2]] the false "singular" starts between
c = 2^-47 (7.1e-15, factored) and 2^-48. On the nine matrices none is short down to 1e-14, six are at
1e-15 and eight at 1e-16. It has the same cause as finding 1 and is the rarer half of it: one repair should
serve both.

## Checked and found sound (green tests unless "read")

- **E8 (c) as an account:** 30 integer matrices, up to 6 steps each, tolerance 1.5: B minus the
  recovered rows equals the sum of the drops, place by place and exactly, for updates and for fill,
  also where one place loses twice.
- **Removal:** entries after a dropped one are still updated and keep their order, for drops side by
  side and apart. No slot index lives across a removal (read): `takePivot` finds its slot before,
  in another row, and the walk writes to `kept`, never ahead of `slot`.
- **The queues:** on 16 matrices that cancel all the time, whatever a step newly leaves with one
  entry is queued, no usable singleton is left after `runSingletons`, and no row or position is
  pivoted twice. A stale queue entry (count 0, or named twice) is passed over by the guards on
  activity and count. No fill happens while the queues are read, so a count cannot go from 1 to 2
  there (read).
- **NaN and infinity** are kept at every tolerance (0, 1e-14, 1e300, infinity, NaN), as update and
  as fill, with right counts. A NaN as the tolerance drops exact zeros only.
- **An entry that is not updated** stays, however small, with its counts.
- **The lazy lists** (open choice 4): on rows of consecutive ones and on sign matrices the lists hold
  1.2 to 1.6 names per active entry, and one row is named at most 4 times. No cost finding.
- **Large entries:** at entries of about 1e6 the noise of a cancelled update is above 1e-14 and stays
  as an entry; it is below the relative floor, is never a pivot, and the singular matrix is still
  reported short.
- **Open choices 5 to 7:** strict and absolute is the row's wording and HiGHS's rule (read,
  `HFactor.cpp` 2.4.2). HiGHS inserts fill of any size (2.4.4.2). Each reading is safe apart from
  finding 1.
- **The row's "done when"** is met as worded. The step edits no earlier test and LU-01 to LU-03's
  tests pass. I found no sentence elsewhere that this step makes false.

## Mutants (all ran; `scratch/mutant-*.log`)

| One change | Group's 74 tests | Mine |
|---|---|---|
| the drop test is asked of entries that are not updated | **pass** | killed (`aSmallEntryThatIsNotUpdatedStays`, and the account) |
| the row is reversed when something was dropped | **pass** | killed (`theEntriesAfterADroppedOneAreUpdatedAndKeepTheirOrder`) |
| a NaN is dropped | killed (by step 5's test) | killed |
| an infinity is dropped | killed (by step 5's test) | killed |
| tolerance times the largest entry of B | killed (2 tests) | killed |

The order mutant leaves the factors right; it breaks only what the doc comment promises. The sources
were put back: `cmp` with `scratch/SparseLU.swift` and `scratch/Constants.swift` is identical. The probe
suite is out of the tree (`scratch/probe/`), and the scripts are in `scratch/`.

## Not checked

- No release build, no order above 160, no basis of the corpus, no solve through an engine.
- `tree/verification/lean/SparseLUElimination.lean` is not in the tree although the brief names it; I
  read only the headings of E8 in the copy at `scratchpad/lu/lean/`.
- How much extra fill the kept noise of large entries costs; negative tolerances beyond the author's.
