    (j) *Findings of the review of the whole group (Fable 5.2 · xhigh; tests in
    `Tests/ZTronLPBranchAndBoundTests/ReviewMPR02GroupTests.swift` and
    `Tests/ZTronLPSimplexTests/ReviewMPR02LPFindingTests.swift`; none repaired):*
    **critical, in the default path of a linear program, older than the group and found
    through step 4's high finding:** rule P6's cost update `c_k ← c_k − (c_z / a_iz)·a_ik`
    loses a cost that is below the unit in the last place of the product. On
    `min big·z + 0.30·x1 + c2·x2`, `z + x1 + x2 = 1`, `x1 + x2 ≤ 1`, z free, x1, x2 in
    [0, 1], the two costs become one number, the presolve ends `.solved` with x1 = 1, and
    the default `Simplex(.dual)`, `Simplex(.primal)` and `InteriorPoint()` answer
    `.optimal` 0.30 with no warning where the optimum is c2: big 1e14 with c2 0.29 (off by
    1e-2), 1e13 with 0.2995, 1e12 with 0.29995, 1e11 with 0.29999, 1e10 with 0.299999 (off
    by 1e-6). With `presolve: false` the answer is right; HiGHS 1.16.1 answers c2 on these
    linear programs, presolve on and off (its mixed-integer presolve makes the mistake of
    step 4's finding to the digit). With the costs apart by more than that unit the
    default is right. The answer is checked on the presolved problem only, and on the model
    the reduced costs come out 0 in doubles. The default mixed-integer search is not
    exposed (`.boundsOnly` has no P6, node LPs run without presolve). The reviewer's
    smallest repair, for the owner: P6 refuses a column whose update loses the cost it is
    added to, by the measured error, or the expanded answer's objective order is checked
    on the model. `ReviewMPR02LPFindingTests/theDefaultSolveAnswersTheOptimumOfAFreeSingletonWithALargeCost`
    (red, 10 issues).
    **high, under `.reduce`, wider than (a):** where the root LP's point is integral and is
    the one reduced point of ten that the model refuses, the search drops it and ends
    `.numericalFailure` (bound −4.0, 1 node) although nine reduced points are admissible
    (best −3.5); `.boundsOnly` answers `.optimal` −3.95; every engine, with cuts, with 4
    workers (`aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched`).
    low (the status stays honest): `splitMergedColumn` clamps both parts of a merged
    duplicate column, so a point the reduced problem admits (a column at −1.19e-8) expands
    to a model row 2.63e-7 over and is dropped; on one of 160 models with Gomory cuts
    `.reduce` drops the optimum 342.9610 and ends `.feasible(searchExhausted)` 341.7468
    (0.35 % worse) with the drop warning; HiGHS keeps the sum
    (`theExpansionOfAPointTheReducedProblemAdmitsIsAdmittedByTheModel`,
    `withGomoryCutsTheReducedSearchKeepsTheOptimumOfAHealthyModel`);
    low: a `.reduce` search sends no `.presolved` event and its answer has no count of what
    was removed (`aSearchOnTheReducedProblemSaysWhatThePresolveRemoved`);
@STOP@
    *What that review judged of the readings:* (a) sound as a claim, but it loses answers
    (the high finding, the model of item 57 (b)), and drops occur on a healthy model with
    cuts; `.noSolution` would only rename it; the fallback to `.boundsOnly` costs a second
    presolve and a second search in what is left of the deadline (at worst twice the
    time), and a second run would inherit the event stream, the warnings (one of which
    becomes false), the limits and counts. (b) sound; `.reduce` says `.unbounded` where
    `.boundsOnly` says `.infeasibleOrUnbounded` when every integer column is removed
    (pinned by a test). (c) sound; the warning on a reduction that removed nothing is
    noise (4 of the 10 corpus instances). (d) to (g) sound. A candidate dropped while
    another is kept: `.feasible(stoppedBy: .searchExhausted)`, the bound does not pass the
    model's optimum, no "optimal" is claimed (run on a model built for it). Steps 7 and 8
    read answers only: step 8 would not notice a search that ignores `.reduce` (nothing is
    removed on 4 of 10 instances); the review's two determinism tests compare events, gap,
    root and basis at 1, 4 and 8 threads on trees of 140 and 168 nodes. Three more mutants
    that the group's tests and the six step files let pass are killed by its tests.
