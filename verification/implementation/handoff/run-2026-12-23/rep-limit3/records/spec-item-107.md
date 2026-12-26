107. **A certificate of "infeasible" that leaves a column out (§4.1, §4.3; items 99 and 102;
    row 6 of the open high findings): the solve goes on past it. Model 399 of the nearly
    parallel rows, which the primal simplex called infeasible, and 12 of the 29 models that
    the default solve called infeasible have the optimum of exact arithmetic** (repair
    pass of `rep-limit3.md`, Opus 5.6 at max effort, 06:36 to 07:52 UTC on 2026-12-25, while
    the owner was away; its source read line by line, its kit proven and applied by the
    session; kit `REP-3b`, 8 files, 3 of them sources; Lean
    `verification/lean/LeftOutColumns.lean`; papers `handoff/run-2026-12-23/rep-limit3/`).
    (a) **What was wrong.** `CompiledLP.farkasCheck` leaves out the multiplier of a column
    that leans on a bound the column does not have where it is within `farkasNegligible`
    (1e-9) of the largest multiplier times the column's largest entry, however large it is
    beside its own terms. What such a certificate proves is that the columns it left out
    make up its whole value at every point (`left_out_columns_make_up_the_value`). On
    model 399 that is 4.92e-12 · x0 ≥ 2.7e-5: x0 is at least 5,561,109, x0 has no upper
    bound, and the optimum 5566671.762133344 is at x0 = 5561110.65. The driver took
    `certifies` for the proof of "infeasible". Finding tests:
    `WithinTheCheckFamiliesFindingTests/thePrimalSimplexFindsTheOptimumOfModel399` (high:
    the simplex of HiGHS 1.16.1 has that optimum) and
    `InfeasibleWithAPointFindingTests/aModelWithAPointIsNotCalledInfeasible` (models 660,
    1205 and 1368 of the 29 that the default `Simplex()` called infeasible; the 29 are
    graded medium by the session: HiGHS says "Infeasible" on 28 of them).
    (b) **The repair.** `Simplex.pastTheCertificate`
    (`Sources/ZTronLPSimplex/Simplex+LeftOutColumns.swift`), called after `withinTheCheck`
    at both ends of `Simplex.solve`. It looks at an answer that is "infeasible", of a
    problem without scale factors, whose certificate leaves out a multiplier of more than
    `leftOutShare` = 1e-12 of the sizes of its own terms (`leavesOutAColumn`) and is no
    whole proof with the bounds that the rows show (`provesWithNothingLeftOut` on
    `withTheBoundsThatRowsShow`). Then the dual method runs once from the basis of the
    claim, on the problem as given, scaled as the solve is, with feasibility and pivot
    tolerances of `pastCertificateTolerance` = 1e-9, at most 500 iterations, under the same
    deadline. Its answer is taken where it is "optimal" by the solve's own measure at a
    point that the checker accepts and its basis is optimal with no tolerance
    (`holdsWithNoTolerance`: factors of its own, the basic values and the duals by
    corrections whose residuals are summed in twice the working precision; `mostCorrections`
    = 12, `correctionFloor` = 2⁻⁶⁰, `correctionRounding` = 2⁻⁹⁶); where it is "unbounded" by
    a ray in whole numbers from a vertex that holds so; or where it is "infeasible" by a
    certificate that leaves out nothing above that share. In every other case the answer
    is as it was, with a warning that the claim is not proved. No status becomes a failure.
    `Sources/ZTronLPCore`, `farkasCheck` and `farkasNegligible` are untouched: the pass
    before measured that a stricter skip there turns 41 models into failures.
    (c) **Measured** (the pass; every changed answer judged in exact arithmetic on the
    numbers as stored, `exactlp.py`). On the 34,390 LP solves of the families the step
    runs on 150, all of the nearly parallel rows: 50 answers become "optimal", all right
    (to 1.5e-16); 74 stay "infeasible" with a better certificate; 26 are as before, with
    the warning. No "optimal" changed and no failure came or went. Iterations 850,179 →
    850,515. On 80,000 further solves of the family (seeds 1,500 to 21,499): 2,033 runs,
    663 answers (581 optimal, 82 unbounded), all right (to 1.6e-14); iterations 868,870 →
    883,827, 40.3 s → 46.7 s of processor time. Models with a point that the default solve
    calls infeasible, of the first 21,500: 493 → 327; of those with a point nearer than
    1e6: 89 → 22. Ways measured and rejected: the other method once (606 of 610 such claims
    "infeasible" again, none of the three models reached); one dual run at the default
    tolerances (five models without a point "optimal", model 1205 9.5 % off); taking a
    point that holds every row to four units in the last place of its terms (16 of 510
    answers "optimal" without a point on the further models). The session's own check:
    the 13 optima that `LeftOutColumnsFamiliesTests.reached` pins are those of the exact
    list of the pass before (`infeas-judged.txt` of item 102's pass), each to 1e-12. The
    pass's report and its judged lists are in `rep-limit3/pass/`.
    (d) **What it costs, and healthy input.** The step reads no answer but an "infeasible"
    with such a certificate: 150 of 34,390 solves, 336 iterations more. A model without a
    point keeps "infeasible", because no basis of it holds: all bases of ten such models,
    which a run with tolerances calls optimal, are tried one by one
    (`noBasisOfAModelWithoutAPointHolds`, `aModelWithoutAPointIsCalledInfeasible`). Of 2,000 optimal bases of seeded models in whole numbers and
    in 64ths every one holds (`anOptimalBasisOfAHealthyModelHolds`); in hundredths 127 of
    1,000 do not, because a vertex with more sides than it needs can miss one by the last
    place of a typed number: a claim on such a model stays as it was. The error of a
    corrected value is read from its last two corrections, a rule that nothing proves (the
    Lean file says so in its header); it is asked on top of the solve's own measure and of
    the checker, so it can refuse an answer and cannot let one through that those two
    refuse. Each of the 150 answers carries a warning that says which of the three it is.
    (e) **Proof against regression** (`prove-kit.sh` in the second lane, 07:59 to 08:42
    UTC; `rep-limit3/prove/`). With the two calls taken out of `Simplex.solve` both
    finding tests are red, and so are five tests of the kit
    (`theOptimumPastTheCertificateIsFound`, `aModelThatIsUnboundedPastTheCertificate`,
    `aModelWithoutAPointStaysInfeasible`, `noModelThatTheStepReachesIsCalledInfeasible`
    and the pin of (f)). With the kit those seven are green, the finding tests unedited,
    and of the kit's filter only four names are red, all on purpose ((g), and
    `aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered` of item 106). Twelve whole
    lists against those of item 106's proof: Core 121, InteriorPoint 15, Optimizer 14,
    CPSAT 3, the pins 1, Numerics 27, Conditioning 0 and TestSupport 0 are the same names;
    Simplex 93 → 93 (the finding gone, the finding of (g) (1) new); the search 306 → 305
    (gone: the finding and three clock tests that were green this time; new: the two tests
    of (g) (2) and `propagationChangesNoAnswerOnTheReviewsFamily`, whose searches have a
    limit of 20 s each: 97.9 s inside the list at a load average of 25, 0.83 s and green
    alone); Integration 6 → 8 (`miplib3WithCutsDualNodes` and
    `miplib3WithCutsPrimalNodes` at their limit of 240 s, green alone in 63 s and 61 s);
    Liveness 0 → 1 (`aTimerKeepsTickingWhileEveryCoreSolves`, green alone). The Lean file
    compiles with the 4.36.0 binary without a warning or an error. @@APPLY@@
    (f) **Tests read again.** `WithinTheCheckFamiliesTests/anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs`:
    564 of the 1,500 are optimal, not 552 (the old value is in its comment).
    (g) **Found beside it** (bare red tests; both are red with the two calls taken out
    too, so the kit did not bring them). (1) `UnboundedAnswerPointFindingTests`: on models
    330 and 756 the default `Simplex()` says "unbounded" at a point that misses the
    checker's limit 1.09 and 5.95 times, without a warning. Exact arithmetic and HiGHS
    (presolve on and off) say "infeasible"; the checker accepts points of both models, the
    nearest at 0.82 and 0.92 of its allowance. **Graded high by the session**: the same
    defect on an optimum was high (items 99 and 102), and so was an "unbounded" of the
    search by a point that is none (item 105). Its repair is the next pass in this lane
    (`rep-limit3c.md`, piece B). (2) `LeftOutColumnsEnginesFindingTests`: the search and
    the interior point take "infeasible" from certificates of their own runs:
    `BranchAndBound()` calls 1205 and 1368 infeasible and fails on 660, `InteriorPoint()`
    calls 399, 1306 and 1368 infeasible. Graded medium: on 660, 1205, 1306 and 1368 HiGHS
    with presolve says "Infeasible", and on 399 its interior point does.
    (h) **What stays open, and what is offered.** (1) 17 of the 29 are still called
    infeasible (60, 146, 157, 176, 388, 474, 614, 730, 846, 923, 941, 1073, 1211, 1218,
    1287, 1300, 1414): on thirteen the certificate leaves out less than the share, and on
    157, 614, 846 and 1287 the run ends at nothing that holds. Thirteen of the 17 have an
    optimum, at a point with an entry of 1.3e9 or more; 176, 846, 1218 and 1300 are
    unbounded in exact arithmetic, and one of the 17 has a point nearer than 1e6 (the
    pass's count, `rep-limit3/pass/whole.txt`). HiGHS with presolve makes the same call
    on all of them but 474 ("Unbounded"). Medium;
    the bare red test that names them is owed and is part of `rep-limit3c.md`. (2) Where
    the answer stays "infeasible, not proved" the claim is more often wrong than right:
    252 of 366 such solves on the 21,500 models have a point. The kit keeps the claim
    because a new failure was ruled out. Offered and not built: a switch that gives such a
    claim a status of its own, as `SolveContext.beyondTheCheck` does for an optimum. (3)
    The same step after the failure "infeasibility was concluded, but no dual ray proves
    it": measured by the pass outside the kit, 814 of 114,390 solves that fail so become
    answers, all right in exact arithmetic, and the failures on the seeded near multiples
    of item 106 fall from 75 to 10 (dual) and from 72 to 11 (primal). It is piece A of
    `rep-limit3c.md`, built and proven as a kit of its own. (4) Not checked: a release
    build of the tests, and no MIPLIB sweep.
    (i) **For the owner, once.** The grades of (g) are the session's, and so is the order:
    the second part of this pass comes before the forcing-row repair. On model 399 and on
    the twelve models the package now has an optimum where HiGHS with presolve says
    "Infeasible"; each is the optimum of exact arithmetic, at a point that the checker
    accepts.
