68. **What group LU-03 leaves open: the author's readings and the review's three findings**
    (the pivot search of the sparse LU factorization, `choosePivot`, built 2026-12-22 by
    Fable 5.2 · high, reviewed by Opus 5.5 · high; the owner was away and had said to go
    on without asking, so each reading below was taken by the author and is told here
    once). Proofs first: `verification/lean/SparseLUElimination.lean` (E5, E6, E8).
    Nothing uses the type yet. The choice equals §5.2's rule on every matrix of the
    review (2,880 cases, 57,600 searches under shuffles): no pivot below the threshold,
    none zero or NaN, no false `nil` for a threshold in [0, 1]; 15 mutants, none
    survives the group's suite. No high finding; **nothing repaired**; three failing
    tests in `ReviewLU03FindingTests`, eight confirmations green.
    (a) **Finding, medium, cost:** the scan walks all m positions, not the active ones:
    O(m) per pivot where §5.2 and §5.14 say O(active) and O(nucleus²); a fixed 6 × 6
    nucleus with m from 1,000 to 64,000 grows the time 70 to 214 times
    (`theScanWalksEveryPositionNotTheActiveOnes`). Repair named: correct the sentences,
    or keep an array of active positions.
    (b) **Finding, medium, cost (the author's F1, measured):** with the floor,
    `columnMax` runs for every position that would enter the list, and each lookup walks
    a row: on Hessenberg nuclei of order 100 to 400 one search reads 179,497 to
    10,838,147 entries for 5,149 to 80,599 nonzeros; not shown on LP-like bases (the 26
    family nuclei read 22,253 entries for 14,223 nonzeros)
    (`theSearchCostsTheCubeOfTheOrderWhenTheCountsFallAlongTheIndex`). Repair named:
    values in `positionRows` (item 67 (a)'s repair) or a cached `columnMax`. LU-20 adds
    count buckets.
    (c) **Finding, medium, wording (the author's F3):** "A usable position always has a
    candidate" and "`nil` says no usable position is left" hold only for a threshold of
    at most 1 (`theCommentSaysAUsablePositionAlwaysHasACandidate`).
    (d) *The four sparsest USABLE positions* (the scan passes over a position whose
    `columnMax` is zero or below `singularityTolerance·largest`), so `nil` means exactly
    "no usable position is left" and not a false "singular"; the review reads row
    LU-03.5 the same way. *An entry below the tolerance is no candidate even in a usable
    position* (LU-02's test on every candidate). *"Below" is strict*, as in LU-02.
    (e) *Other readings, judged sound:* `singularityTolerance` has no default in
    `choosePivot` (LU-04.5 passes one value to both phases); the last tie goes to the
    lower position; `entry(row:position:)` is `nil` for an absent entry and for an
    inactive row or position; a stored zero or a NaN is never chosen; the constants
    `sparseLUPivotThreshold` = 0.1 and `sparseLUSearchPositions` = 4.
    (f) *To know:* kit `LU-03.2` was made on a red tree by the author's error and is
    not the step; the step is kit `LU-03.2b` (applied as step 2). Step 1 took 8 min 29 s
    on the wall, over the hard stop by 29 s (about 40 s of it outside builds and runs).
    *Not run:* a release build; states after a real elimination; a real LP basis.
