59. **What group MPR-02 leaves open: the author's readings, and the reviews' findings**
    (`BranchAndBound(presolve: .reduce)`, built 2026-12-22 by Fable 5.2 · xhigh in a
    scratch copy, applied step by step and reviewed: six step reviews by Opus 5.5 · high,
    one of the whole group by Fable 5.2 · xhigh; the owner was away and had said to go on
    without asking, so every reading below was taken by the author or the session and is
    told here once; no finding is repaired). No new mathematics, so no Lean file: the
    search stands on `MILPReduction.lean` and on the incumbent rule of §4.1. The mode is no
    default: **the default search is unchanged to the bit** (the author's fingerprint test,
    and each of the seven reviews). The step reviews ran after all eight steps were built
    in the scratch copy, each in a copy of its own, because the journal starts a step only
    when the review of the step before is recorded. Papers:
    `verification/implementation/handoff/redgreen-mpr-02` (brief, report, logs, kits),
    `handoff/review-mpr-02` (seven reports).
    (a) *Reading, row 3: a candidate the problem as given refuses is dropped and counted*
    (one warning), and its node hands its bound up. A search left without any point after a
    drop answers `.numericalFailure` when the tree runs empty (a limit gives
    `.noSolution`), and so does a `.solved` presolve whose expanded point is refused. Other
    readings: `.noSolution(.searchExhausted)`, or run again with `.boundsOnly`. On the
    model of item 57 (b) `.reduce` ends that way after 4 drops where `.boundsOnly` finds
    0.55 (`ReducedSearchFindingTests/theSearchOnTheReducedProblemAnswersTheModelOfItem57b`,
    red; before step 3 the search returned the wrong point as optimal at 0.5).
    (b) *Reading, row 6: the unbounded column is checked before it is believed.* The row
    names no check; built: the ray check of §4.1 on the problem as given
    (`Simplex.presolveRayHolds`); where it fails the search runs with the `.boundsOnly`
    presolve and a warning; with a checked record the answer is `.infeasibleOrUnbounded`
    with a warning, for a model without integer columns too (`.boundsOnly` says
    `.unbounded` there: true but weaker). The record is read before `.solved` (step 6's
    review: the presolve can end `.solved` and still hold such a record).
    (c) *Reading, row 5: `finalBasis` through `expandBasis` is a start for an engine, not
    an optimal basis* (the simplex takes it on 50 of 50, 39 iterations against 141 cold);
    the rays of the root analysis are `nil`; a third-party engine's root analysis stays in
    the reduced shape.
    (d) *Reading, row 3's test:* `incumbentHistory` holds no points, so the test reads them
    from a search run by hand over `TreeSearch` (step 3's review: that search gives the
    reported history entry for entry on 33 models).
    (e) *Reading, row 4:* reported objectives are computed on the problem as given at the
    expanded point; the reported bound is lowered to the objective where rounding left it
    above.
    (f) *Reading, row 2:* the reducing run uses the engine's tolerances (the row's literal
    call uses the default ones: with a scaled engine that answers −0.001 where
    `.boundsOnly` answers −1, step 2's review), `Rules.milp` less what the caller removed
    from `presolveRules`, and the caller's `boundTighteningTolerance` (which mode
    `.reduceMILP` does not read: item 58 (a)).
    (g) *Not built:* a warm start under `.reduce` (none is accepted in either mode; a
    third-party engine reading `context.warmStart` is not guarded). An infeasible presolve
    keeps today's warning words.
    (h) *Step 8, measured (release, one run each, deterministic primal, nodes and seconds,
    `.boundsOnly` → `.reduce`):* all ten MIPLIB 3 instances optimal at the published
    optimum under both engines, no candidate dropped. p0033 1566, 0.038 → 2605, 0.059;
    stein27, stein45, enigma, mod008: nothing removed, node for node the same; lseu 27046,
    1.20 → 27468, 1.24; flugpl 10275, 0.19 → 11243, 0.21; egout (39 of 98 rows, 70 of 141
    columns removed) 8450, 1.08 → 8547, 0.60; misc03 538, 0.38 → 627, 0.41; p0201 303,
    0.33 → 391, 0.33. One run each is no measurement of a speed-up; only egout is clearly
    faster.
    (i) *Findings of the step reviews, each a failing test in
    `Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step<k>Tests.swift`, suite
    `ReviewMPR02Step<k>FindingTests`:*
    **step 4, high:** with a free column singleton of cost 1e14 beside binaries of cost
    0.30 and 0.29, the reduced costs of the two are the same number after P6's cost
    update; `.reduce` answers "optimal" 0.30, bound 0.296875, gap 0, where the optimum is
    0.29 (`theReducedSearchFindsTheOptimumOfAModelWithAFreeSingletonOfLargeCost`);
    step 4, medium: a `.boundImproved` event 7.6e-7 past the model's optimum with a cost of
    1e10 (`noBoundEventPassesTheModelsOptimum`); comments that say the reduced sum and the
    model's objective differ "by rounding only" (`theReducedSumIsTheModelsObjectiveToARounding`);
    step 4, low: the last bound event 4.4 above the answer's bound 4.3999999999999995
    (`theLastBoundEventIsNotAboveTheAnswersBound`); with `Gap(0, 0)` the reported gap is
    the tree's own, not that of the reported objective and bound
    (`theReportedGapIsTheGapOfTheReportedObjectiveAndBound`);
    step 5, medium: an engine whose analysis is the package's `SolveRecord` keeps its root
    in the reduced shape (2 values for 3 columns) although `expandedRecord` could rebuild
    it (`aRecordEnginesRootIsLeftInTheReducedShape`); low: the doc of `hasDualPostsolve`
    still says the search "will" read it;
    step 6, medium: the row and two doc comments say `.solved` answers `.optimal`, while a
    `.solved` presolve can hold a record of a column that improves forever (the code reads
    the record first and is right; `aSolvedOutcomeCarriesNoRecordOfAColumnThatImprovesForever`);
    steps 1, 2, 3, wording (7 tests that read the source and fail while the sentence
    stands): the node engine is said to get the problem "in the original column space",
    "every row and column is there", a point the rule admits on the search's problem "becomes
    the incumbent", `.numericalFailure` after a drop said without the limits, the docs of
    `boundTighteningTolerance`, `rootPresolve` and `presolveRules` under `.reduce`;
    step 2, low, dormant: `.doubletonEquations` is in `Rules.milp` and not in `.all`, so no
    `presolveRules` value switches it off under `.reduce` (nothing until MPR-03).
    The reviewers' green tests add what the group's tests did not pin: maximisation, a
    column removed in the middle, four workers, cuts, the interior point, both tolerance
    ends of the admission (1e-7 kept, 1.5e-7 dropped), 13 netlib programs through the root
    check; and they kill nine one-line mutants the group's 18 tests let pass.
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
    medium, in the default search too and older than the group (rule L1): the root
    presolve of a search is called without `stop:`, in both modes; with a time limit of 0
    the node engine is still handed the presolved problem. Clock, debug, time limit 0: on
    0.3 M nonzeros `Simplex(.dual)` returns in 0.10 s, the search in 1.02 to 1.07 s
    (`.boundsOnly`) and 1.31 to 1.34 s (`.reduce`); on 3.0 M nonzeros 12.2 s and 14.9 s
    (rule L1 allows 0.8 s in debug)
    (`theRootPresolveOfASearchAsksWhetherToStop`, red in both modes, no clock in it).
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
    *Not checked:* `.reduce` under MIPLIB 2017; a model that drops one candidate and keeps
    another beyond what (j) says; the whole test suite after the group (the
    branch-and-bound target: 178 failing names against 175 before, the three new ones the
    finding test above and two wall-clock tests of Feasibility Jump that come and go with
    the machine's load).
