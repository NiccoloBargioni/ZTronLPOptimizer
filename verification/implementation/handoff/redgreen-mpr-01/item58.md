58. **What group MPR-01 leaves open: the choices made while the owner was away, and four
    findings** (mode `.reduceMILP`, built, applied and reviewed 2026-12-22; the owner had
    said on that day to go on without asking, so each choice below was made by the session
    and is told here once; review by Opus 5.5 · high: 3 findings, none repaired). Proofs
    first: `verification/lean/MILPReduction.lean` (compiled, committed 69b750c2). Papers:
    `verification/implementation/handoff/redgreen-mpr-01` (the author's brief, the
    session's decisions, the author's report, logs, kits) and `handoff/review-mpr-01` (the
    review's report). The mode is no default: nothing a user runs today reads it.
    (a) *Choice: in a removing mode M1 takes the `.column` reading whatever
    `Options.boundTighteningTolerance` says.* The `.row` reading feeds a propagator over
    the problem as given; after P8 has merged two columns it counts the merged one twice
    (`min xj + xk + y`, two rows: optimum 2.0 for 1.5, seen red). The other way: build the
    propagator over the working problem. The review agrees and adds: with tolerance-sized
    noise M1 in `.reduceMILP` gives 24 more false "infeasible" and 10 more lost optima on
    15,000 models, every case examined of the known class "the snap is read in the column's
    units" (`BoundTighteningToleranceFindingTests`), for which this mode has no remedy.
    (b) *Choice: M1 runs in `.reduceMILP` on a linear program too* (the row makes no
    exception), and stays out of `.full`. So row MPR-01.1's "same reduced dimensions as
    `.full`" holds for the rules the two modes share and not under each mode's default: 41
    of the 50 planted LPs differ (1682 rows and columns removed against 1738). The row's
    test was brought up to date in step 3. The other way: keep M1 out of a problem without
    integer columns.
    (c) *Choice: M1 in front of P6 in one pass is built on the exact proof alone*
    (`p6_expands_implied_box`: the bounds M1 writes are bounds of the reduced problem).
    With the tolerances nothing is proved; the guard is the implied-free promise check at
    the end of a run. The review could not break it (P6 fired on 402 of 3,000 exact models,
    no disagreement; worst miss after expansion on noisy models 3e-8). HiGHS keeps implied
    bounds apart from the column bounds, each with its source row, and writes one into a
    continuous column's bounds in a MIP only for a cut row; the package writes every bound
    M1 finds into the working box.
    (d) *Choice: row MPR-01.4 is not built as worded.* The row: every fixing path "snaps
    with `integerSnap` and answers `.infeasible` when the value is not integral within
    `Tolerances.integrality`". Built: the judgement is `integerSnap`'s (1e-9 relative), the
    one the integer rounding uses, so that a model is judged alike with the rounding on and
    off (with it on, a column fixed at 2 + 5e-7 is infeasible today; a search that reads
    integrality at 1e-6 would take it for 2). `.infeasible` only for a fixed column, where
    it is proved; for P4 it is false (the whole value next to the bound exists:
    `fix_at_fractional_l_loses_optimum`), so P4 and rule 4 leave the column in the problem
    and P3 leaves the row alone. Open: which of the two tolerances is meant.
    (e) *Finding, high, older than the group in mode `.full`: nothing judges a removed row
    again.* The model of item 57 (b) through `.full` (with its integer mark) and through
    `.reduceMILP`: the expanded optimum misses the row P2 removed by 0.05. The repair of
    item 57 (b) covers mode `.boundsOnly` only. The search on the reduced problem admits
    every incumbent on the original problem (MPR-02.3), which is the net under it.
    `ReduceMILPFindingTests/theExpandedOptimumHoldsTheFreedRowInModeFull`,
    `…InModeReduceMILP`.
    (f) *Finding, high as a claim: the postsolve of duals and bases after M1.*
    `expandDual` and `expandBasis` do not read the mode; where M1 tightened a bound (no
    step is recorded) they return the reduced duals and basis unchanged: optimality on the
    model missed by 1/3, a basis whose vertex lies outside a bound by 2.5, on a model of
    two rows. `hasDualPostsolve` is false in `.reduceMILP` and nothing enforces it; the
    review (R2): it is true in mode `.boundsOnly`, where M1 tightens with no step as well.
    `ReduceMILPFindingTests/theExpandedDualsOfAReduceMILPResultAreDualsOfTheModel`,
    `theExpandedBasisOfAReduceMILPResultNamesAPointOfTheModel`;
    `ReviewMPR01FindingTests/aResultThatSaysItHasADualPostsolveExpandsOptimalDualsToDualsOfTheModel`.
    (g) *Finding, high, in the default search, older than the group (the review's R1 and
    the test it could not write).* `min −x1 + y + z`, `1e6·x0 + x1 ≤ 1e6 + 1`,
    `x0 + y ≥ 1 + 5e-8`, `z ≥ 0.5`, x0, x1 in [0, 1], y in [−1, 0], z integer in [0, 3]: no
    point in exact arithmetic, two kinds within the tolerance. M1 settles the crossing by
    giving x0 the row's value 1.00000005, and the large coefficient then caps x1 at 0.95.
    `.reduceMILP`: 0.05. **The default search (`.boundsOnly`, M1 a default rule since
    PRE-21.6): "optimal", 0.05; the search without M1: "infeasible"; HiGHS: optimal, 0.**
    Three answers on one model; the family of item 57 (f).
    `ReviewMPR01FindingTests/m1sCrossingSettlementKeepsTheOptimumInModeReduceMILP`,
    `ReviewMPR01SearchFindingTests/theDefaultSearchOnTheModelOfR1` (written by the session;
    red with 2 issues).
    (h) *Finding (the review's R3): five comments still say M1 runs "in mode `.boundsOnly`
    only"* or that its postsolve is the identity (`Presolve.swift:228, 392`,
    `PresolveWorkspace.swift:222, 1171`, `PresolveRules+MILP.swift:3-4`).
    `ReviewMPR01FindingTests/noDocCommentSaysM1RunsInModeBoundsOnlyOnly`. Wording only; to be
    corrected when no author is at work on the package copy.
    (i) *Confirmed by the review (green tests, `ReviewMPR01ConfirmationTests`):* modes
    `.full` and `.boundsOnly` under the default rules give identical results before and
    after the group on 3,440 models; 300 seeded mixed models agree with brute force to
    1e-9 through `.reduceMILP`; no integer column leaves at a fraction on 18,000 models;
    of 14 mutants the group's tests caught 12, the review's tests catch the other two. The
    only caller of mode `.full` on a problem with integer columns is the panel runner,
    which counts.
    *Not checked:* a release run of the review's tests; the whole suite; any MIPLIB model
    through `.reduceMILP` (MPR-02.8 does that); the cost of the mode on a large model.
