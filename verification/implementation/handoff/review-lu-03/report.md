# Review of group LU-03 (the pivot search with a threshold of the sparse LU factorization), the whole group

Reviewer: Opus 5.5 · high. Tree: `REVIEW/tree` (frozen after LU-03.5), debug builds only, at a
machine load of 30 to 117. Test file: `tree/Tests/ZTronLPNumericsTests/ReviewLU03Tests.swift`
(577 lines; 3 finding tests, red, 1 issue each; 8 confirmation tests, green; 5.4 s in debug).
Output: `review.log` (the two suites, then the whole `ZTronLPNumericsTests` target: 182 tests,
7 red = my 3 + LU-01's 1 + LU-02's review's 3; `SparseLUTests` 48 green).

`SparseLU.swift` was replaced by an instrumented copy (`scratch/SparseLU.swift.instrumented`,
made by `scratch/tools/instrument.py`: a mutant switch read from `LU03_MUTANT`, scratch
counters of entries read in `entry`, of `columnMax` calls and of positions scanned) for the
probes and the mutants, with a probe suite (`scratch/probe/ReviewLU03ProbeTests.swift`, output
`scratch/probe/probe.log`) in the test folder. Both were taken out again:
`cmp scratch/SparseLU.swift.orig tree/Sources/ZTronLPNumerics/SparseLU.swift` and
`cmp scratch/Constants.swift.orig tree/Sources/ZTronLPNumerics/Constants.swift` are
identical, the probe file is deleted, the tree was rebuilt before the final run.

## Findings

The choice is right on every matrix I built (judge-first 1); the findings are two costs and a
sentence.

1. **Medium, cost: the scan walks all m positions, not the active ones.**
   `SparseLU.swift:321` (`for p in 0..<m where positionActive[p] && colCount[p] > 0`). §5.2
   (spec line 1064) says "scans the active positions for the four sparsest: O(active) per
   pivot, O(nucleus²) in all", and §5.14 (line 1339) builds LU-20 on that claim. The loop is
   O(m) per search whatever the singletons left: O(m · nucleus) in all. Ran it: a diagonal
   bordered by a 6 × 6 block (`r3SmallNucleus`), after `runSingletons()` 6 active positions of
   m; m from 1,000 to 64,000 makes 200 searches go from 0.05 s to 3.6 s in debug (× 70 at load
   30; × 105 and × 95 in two later runs of 50 searches, the last at load 117; an O(active) search does not grow).
   On an LP basis of m = 50,000 with a nucleus of 500 that is 25 M position tests per
   factorization against about 10⁵ entries for the whole singleton phase. I did not measure a
   release build or a real basis. Smallest repair: either the sentence of §5.2 (and §5.14) says
   "O(m) per pivot, O(m · nucleus) in all, until LU-20", or the workspace keeps an array of the
   active positions (swap-remove when a position is pivoted, O(1)) and the scan walks it; the
   ties stay by index if the scan keeps the "lower index" comparison it has. Test:
   `ReviewLU03FindingTests.theScanWalksEveryPositionNotTheActiveOnes` (bound 8, best of three
   on each side, 50 searches).

2. **Medium, cost (the author's F1, measured): with the floor one search can read Σ rowCount²
   entries.** `SparseLU.swift:324` (`columnMax` in the scan for every position that would enter
   by its count) with `:342` (`entry` walks the row to find the position). When the counts fall
   along the index every active position enters; each `columnMax(p)` costs, over its rows, the
   place of p in the row. Counted (scratch counter): lower Hessenberg nuclei (`r3Hessenberg`,
   no singleton) of order 50, 100, 200, 400 read 24,722, 179,497, 1,379,047, 10,838,147 entries
   for 1,324, 5,149, 20,299, 80,599 nonzeros (n + 4 `columnMax` calls), × 60 for × 15.7, about
   n³/6. The same matrix with its positions shuffled: 20 to 35 `columnMax` calls and 4,295 to
   47,547 entries (the number of times a running top-4 changes, about 4 ln n); mirrored (counts
   rising): 8 calls, 90 entries. On the 26 nuclei of the `mixedBasis` family: 325 calls (12.5 a
   search, 4 of them `choosePivot`'s own), 22,253 entries read for 14,223 active nonzeros. So
   the cube needs a numbering that follows the counts downward: I did not show it on an LP-like
   basis; graded medium by the brief's rule (a cost that is not what §5.2 says). Smallest
   repair: the repair of LU-02's review finding 1 (the value beside the row in
   `positionRows[p]`) makes `columnMax(p)` cost the length of p's list, so the worst search is
   O(active entries); a lighter one is a cache of `columnMax` by position, cleared when a count
   of the position changes. Test:
   `ReviewLU03FindingTests.theSearchCostsTheCubeOfTheOrderWhenTheCountsFallAlongTheIndex`
   (time n = 100 to 400, × 60 measured, bound 32 = twice the growth of the nonzeros, best of
   three).

3. **Medium, wording (the author's F3, confirmed).** `SparseLU.swift:381–382`: "A usable
   position always has a candidate: its largest entry", and with it `:377–379` "so `nil` says
   that no usable position is left". True only for `pivotThreshold` ≤ 1 (and not NaN):
   `pivotThreshold` is a parameter with no check, and the identity of order 2 gives `nil` at a
   threshold of 1.5 or 2 with both positions usable (ran it: `aThresholdAboveOneReturnsNil`,
   and in the finding test); a NaN threshold gives `nil` on every matrix
   (`aNaNIsNeverChosenAndHidesNothing`). The default 0.1 is safe; LU-04.5's
   `factorize(pivotThreshold:…)` will pass the value through. Smallest repair: "for a threshold
   of at most 1" in both sentences, or `precondition((0...1).contains(pivotThreshold))` in
   `choosePivot` (the sentences then stand). Test:
   `ReviewLU03FindingTests.theCommentSaysAUsablePositionAlwaysHasACandidate` (reads the file; red
   while the sentence stands as written).

No finding of mine is high: no pivot below the threshold, no zero or NaN pivot, no `nil` on a
matrix the rule calls nonsingular (thresholds 0 to 1), no dependence on the order of entries.

## Judge first

1. **The choice is the rule's.** `r3Rule` writes §5.2's phase 2 and "Singularity" again from
   `denseMatrix()`, the activity flags and B's pattern (stored zeros and NaNs are entries and
   count; `largest` of B fixed at the build), by a sort of the candidates, not a scan. On 144
   matrices (`r3Matrices`: 90 random ones of order 1 to 24 with entries 10^−3 to 10^3, integer
   ones with ties of magnitude and count, positions of entries 10^−16 to 10^−8, stored zeros and
   NaNs, a column named twice; dense blocks of ones and of integers, orders 1 to 7; 1 × 1 −7,
   1e-300, a stored zero, a NaN; m = 0; a 3 × 3 with no entry; 8 bordered triangles; the 26
   nuclei of the family; half after `runSingletons()`, up to 22 with one entry dropped as
   LU-04.4 will), thresholds 0, 0.01, 0.1, 0.5, 1 and tolerances 0, 1e-11, 1e-3, 0.5: `choosePivot`
   equals the rule in all 2,880 cases (2,660 pivots, 220 `nil`), and again on 20 shuffles of
   each (rows' entries and positions' lists): 57,600 more searches, no difference. The active
   matrix equals B restricted to the active part in every case.
   (`theChoiceIsTheRuleOnMatricesOfMyOwn`.) The scan against a sort, limits 1 to 7, with and
   without floors: equal (`theScanEqualsASortOnTheReviewMatrices`).
2. **Stability (E6).** In the same 2,660 choices the pivot is at least u times every other
   active entry of its position, and 8,952 multipliers formed from it are at most 1/u (the
   largest u·|multiplier| is 1, at u = 1 on equal entries). Stale entries are skipped: after a
   position singleton on [[1, 100, 0], [0, 2, 3], [0, 4, 5]] the list of position 1 still names
   the pivoted row whose 100 (now in U) is the largest of that list; `columnMax(1)` is 4 and the
   choice at u = 0.5 and 1 is (2, 2). For a drop (LU-04.4's kind: out of the row, still in the
   list) of a 1000, `columnMax` gives 3 and the 3 of count 0 is chosen
   (`aStaleEntryThatWasTheLargestIsNotSeen`). Both skips hold by two guards: `rowActive` and the
   row's own list (a pivoted row is emptied by LU-02).
3. **The open choices.**
   1. Four sparsest USABLE positions: sound. With it `nil` means exactly "no usable position"
      for 0 ≤ u ≤ 1: checked as `(pivot == nil) == usable.isEmpty` in all 2,880 cases. The
      other reading costs a false "singular" (the author's `unusablePattern`), which §5.2 sends
      to a repair. HiGHS: from memory only (I read no file outside the review folder),
      `HFactor::buildKernel` walks count lists of columns and rows with a search limit and
      declares rank deficiency when the search finds nothing or takes a pivot below its
      absolute pivot tolerance, which is nearer "choose, then refuse": not checked against its
      source or a run. The cost of the built reading is finding 2.
   2. An entry below the floor is no candidate even in a usable position: sound, and it cannot
      empty a usable position for u ≤ 1. Proof: the largest entry of a usable position has
      magnitude `columnMax` > 0 and ≥ floor, and u·`columnMax` ≤ `columnMax` in doubles for
      0 ≤ u ≤ 1 (rounding is monotone, 1·x = x); `columnMax` and the candidate loop read the
      same entries. Refuted for u > 1 or NaN: finding 3.
   3. Strict "below": sound, the same as `canBePivot` of LU-02 (LU-02's review already noted
      that `DenseLUBasis` refuses at the tolerance).
   4. `>=` for the threshold: sound; E6 needs it, and a tenth exactly passes.
   5. No default for `singularityTolerance`: sound as the row writes it; the other reading (a
      default) would let LU-04.5 pass none to one phase. It goes into LU-04's brief:
      `runSingletons` has a default and `choosePivot` none, so `factorize` must pass the same
      value to both.
   6. The last tie to the lower position: sound; the author's "cannot be seen" is right for
      "lower position" against "first seen", not for a mutant: "higher position" (M11) is seen
      on [[0, 4, 4], [1, 1, 0], [1, 0, 1]] at u = 0.5 (`theLastTieGoesToTheLowerPosition`), and the
      group's `aTieInOneRowGoesToTheLowerPosition` kills it too.
   7. to 8. Sound (an active position with count 0 never returned; `entry` by the flags).
   9. A NaN is never chosen and hides nothing: confirmed (`aNaNIsNeverChosenAndHidesNothing`,
      and the 15 random matrices with stored zeros and NaNs in judge-first 1); a position of NaNs alone is not
      usable.
   10. to 11. Sound. Counting stored zeros only over-estimates fill.
4. **The author's findings.** F1: measured, finding 2 (and finding 1, which the author did not
   name: the scan is O(m) even without the floor). F2: the built reading is right and row LU-03.5
   ("not a candidate; return `nil` when none is left") already reads that way with "none" the
   positions; no finding. F3: confirmed, finding 3.
5. **The rows.** LU-03.1 "in one scan": met (the loop body runs once per active position with
   an entry: 200 of 200 on the Hessenberg of order 200, counted); LU-03.2 to LU-03.4: met as
   worded; LU-03.5: `noUsablePositionGivesNil` and `theChoiceDoesNotDependOnInsertionOrder`
   (20 shuffles of 7 patterns) exist and pass; "the choice does not depend on insertion order"
   holds (judge-first 1). Kit `LU-03.2` was made on a red tree (one wrong expected list, the
   author's error), `LU-03.2b` is the step's.
6. **What LU-04 inherits** (for LU-04's brief). For `choosePivot` (and `columnMax`,
   `sparsestPositions`) to stay right after `eliminate` with fill and drops:
   - `rows[k]` holds the active entries of row k and nothing else, at most one entry per
     position (fill through the scatter updates in place; `entry` returns the first of two);
     a dropped entry leaves `rows[k]` at once; the pivot row is emptied.
   - `rowCount[k] == rows[k].count` and `colCount[p]` = the number of active rows holding an
     entry in p, after every fill and drop (the Markowitz count and the scan read them, and
     `others = colCount[p] − 1`).
   - `positionRows[p]` names every active row with an entry in p: fill must append the row
     unless the list already names it (a stale name from an earlier drop); a duplicate name is
     harmless to `choosePivot` (the same candidate twice) but an eta built by walking the list
     must not take the row twice (LU-02's pattern, which removes the entry when it takes it,
     is safe).
   - `largest` stays B's (the floor is fixed at the build), not the growth after fill.
   - Flags: the pivot's row and position false; `choosePivot` is not mutating, so nothing may
     change between the choice and `eliminate` (the threshold holds against the `columnMax`
     the choice read).
   - The same `singularityTolerance` for `runSingletons` and `choosePivot`; the queues seeded
     before the first run (LU-02's review, finding 3); `pivotThreshold` in [0, 1] (finding 3).

## Checked and found sound (what I ran)

- All of judge-first 1 and 2 (`theChoiceIsTheRuleOnMatricesOfMyOwn`, 5.4 s with the rest).
- The floor is `tolerance × largest of B`, not the tolerance alone
  (`theFloorIsTheToleranceTimesTheLargestOfB`: a position of one 0.5 is refused at floor 1, the
  1000 of (1, 2) wins; at floor 0.1 the 0.5 wins).
- The fourth sparsest position is looked at (`theFourthSparsestPositionIsLookedAt`).
- The probes of the instrumented copy (`scratch/probe/probe.log`): the counts of finding 2;
  one scan of the positions per search.

## Mutants

Run on the instrumented copy against `SparseLUTests` (48 tests) and my confirmation suite
(`scratch/mutants.log`). None survives the group's suite.

| # | One-line change | Killed by the group's tests | Killed by mine |
|---|---|---|---|
| M1 | threshold `>` for `>=` | yes (3 tests) | yes |
| M2 | `entry` without the `rowActive` guard (columnMax over all rows) | yes (2: a row deactivated by hand) | no: after LU-02 a pivoted row is empty, so the mutant is equivalent on reachable states |
| M3 | Markowitz `rowCount·colCount` (no −1s) | yes (the family) | yes |
| M4 | tie to the smaller magnitude | yes (7) | yes |
| M5 | limit 3 instead of 4 | yes (3) | yes |
| M6 | floor dropped from the scan | yes (3) | yes |
| M7 | floor dropped from the candidates | yes (2) | yes |
| M8 | higher row instead of lower | yes (3) | yes |
| M9 | scan skip `>` for `>=` (tie at the cut to the higher index) | yes (5) | yes |
| M10 | insertion `>=` (ties ordered by higher index) | yes (12) | yes |
| M11 | higher position on the last tie | yes (2) | yes |
| M12 | NaN replaces the held maximum in `columnMax` | yes (1) | yes |
| M14 | count-0 positions not filtered from the scan | yes (1) | yes |
| M17 | floor = tolerance (without `largest`) | yes (the family only) | yes |
| M18 | usable by `> floor` (strict) in the scan | yes (`noUsablePositionGivesNil` only) | no |

## Not checked

- A release build; any time of a real LP basis; m above 64,000 (finding 1) or n above 400
  (finding 2); HiGHS's source or runs (choice 1 is from memory).
- Any state after a real elimination (LU-04 is not built): drops are simulated by hand, fill
  not at all; a row named twice in a list and two entries of a row in one position were read,
  not run.
- An infinite entry in B (then the floor is infinite, or NaN at tolerance 0, and `nil` comes
  back); a negative or NaN tolerance; an argument out of range.
- The lint; any target but `ZTronLPNumericsTests`.
