113. **One model, one optimum, whichever engine solves its nodes (finding F1 of the closing
    review of group TRE-01, item 75; row 5 of the open high findings): repaired and
    proven. A search keeps the parts that it calls empty by less than its own rule for
    incumbents allows, and an answer that would be `.optimal` has one second search of
    those parts, no further out than 1e-6 beyond the ends that the rows leave each column
    at the root** (pass `rep-tre01f`, briefs `rep-tre01f.md` and `rep-tre01g.md`; Opus 5.6
    at max effort, 16:38 to 18:13 and 18:24 to 19:27 UTC on 2026-12-25; its kit, 9 files,
    5 of them sources, is kept in `rep-tre01f/kit/`; proven by the session 19:31 to 20:14
    UTC, in the checkout since 20:16 UTC; papers `handoff/run-2026-12-23/rep-tre01f/`;
    Lean `verification/lean/ClosedOnTheRule.lean`).
    (a) **What was wrong.** The rule for incumbents takes a point that misses a side by
    1e-7 of the row's unit (`IncumbentRule.admits`). Three places called a part of a model
    empty by the sides as written, and by less than that: rule M1 of the root presolve
    with the rounding of an integer column's end behind it, the certificate of a node's LP
    or of a strong-branching probe's, and the whole solve of a leaf. So one model had two
    optima (seed 778: 10.72 with the primal simplex, which called a node empty by a
    certificate worth 1.1e-8, and 4.69 with the dual one), and −21.42 was `.optimal`
    beside a point worth −25.00 that the same search's rule takes
    (`ReviewTRE01GroupFindingTests/oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`,
    `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits`).
    (b) **What `.optimal` promises now, decided by the session alone and the owner's to
    overrule.** The first brief read it as "the optimum among the points that the rule
    admits". The kit built on that undid item 92: seed 1305 came back with 4.0733 for
    4.25, 218 of its 2,184 siblings below their optimum, and the pins of seeds 29680 and
    62572 moved; it was held out. Measured then, offline, in exact arithmetic on the
    doubles as stored: what the rule allows a row does not tell the two kinds of point
    apart, and how far a point lies beyond the ends that rule M1 shows at the root does:
    at most 6.6e-7 on every model whose answer the repair moves, at least 9.9e-4 on the
    siblings of seed 1305 (to 0.80). HiGHS 1.16.1 at its defaults takes a whole number
    0.99e-6 beyond the end of its column and refuses it at 1.01e-6, at each of 19
    distances to 1e-3. So: **`.optimal` is said of the optimum among the points that the
    rule admits on the problem as given and that lie at most 1e-6, absolute, in the
    column's own units, beyond those ends** (`BranchAndBoundConstants.rootEndsReach`).
    (c) **What was built.** `RootEnds` (new file): rule M1 on the problem as given, run on
    until no end moves, an integer column between its bounds like any other and no end
    rounded to a whole number, every sum kept in two doubles and every end rounded
    outward, so that no point of the problem as written lies beyond one; it ends after 16
    sweeps' worth of entries and does not go on for a step below 1e-9; where two ends
    cross by more than that the column keeps both and a row reads it where the line lets
    it lie. `RuleReading` (new file): the problem with its sides as the rule reads them
    (`CompiledLP.withSidesAsAdmitted`) and its columns no further than the line; at a
    node or a probe that an LP calls infeasible the certificate is asked again on that
    problem, and a part for which it does not hold is kept, as is a leaf whose whole
    solve contradicts its LP's point and every whole number that the root presolve took
    from an integer column and leaves it there. `BranchAndBound.bestAdmitted`: where the
    answer would be `.optimal` and parts were kept, a second search of those parts only,
    as the children of its root, with the answer's objective to beat, a bounds-only
    presolve, at most `widerSearchFactor` times the nodes of the first and what is left
    of the limits; a leaf's point that the rule refuses is asked again a little inside
    the sides (`insideShares` 0.95 and 0.5) in units 128 times finer. A better point is
    the answer, with a warning that says where it came from; a proof that there is none
    leaves the answer `.optimal`; anything else gives `.feasible(stoppedBy:
    .searchExhausted)` with a warning. A search on a reduced problem
    (`MILPPresolve.reduce`), one that keeps cuts as rows, one that looks for any point,
    and one whose engine shows no certificate keep no reading and are as before.
    (d) **Proven by the session.** Every source line read. Four mutants of the kit, each
    built and asked the kit's filter (136 tests in 23 suites; 20 red names with the kit):
    A, the ends taken out, 37 red names, the seven pins of items 92 and 100 among them;
    B, the second search taken out, 28, both finding tests among them; C, "infeasible
    before the first node" read as before the first cycle's correction, 25; D, the run of
    the ends stops where two ends cross, 23; no name that had to be red was green. The
    whole lists against those of item 112: Simplex 93, Core 122, InteriorPoint 15, CPSAT
    3, pins 1, Numerics 27, Conditioning, Liveness and TestSupport 0, the same names.
    Search target 310 → 309: gone are the two finding tests, the limit that item 42 had
    left red (`theAnswerDoesNotDependOnM1BehindASmallCoefficient`: its point lies 4e-7
    beyond the end, within the line) and four names that flip under load; new are the
    four tests of (f) 2, the test of (f) 1, and one that is green alone. Optimizer 14 →
    14: one flipping name gone, the test of (f) 3 new. Integration 2 → 4: the two
    kept-cuts tests on egout, green alone in 76 s. In the checkout the kit's filter has
    the lane's 20 names, the lint its 91 lines, and the integration target one red name
    that the lane's list does not have, the fifth test of (f) 2: it asks the release
    runner, which is built with the kit only there. `ClosedOnTheRule.lean`: 12 theorems,
    compiled by the session with the 4.36.0 binary without a warning or an error.
    (e) **What moved, by the pass's runs** (status, objective to the last digit, nodes and
    iterations; not run again by the session): of 2,600 healthy searches and the 600 of
    the review's own family none; of 2,000 planted ones 58, on 30 models, and 51, on 27,
    without the presolve's rules; every moved point is taken by the rule and by the
    checker of §13.4 and lies at most 6.6e-7 beyond an end. HiGHS at its defaults has the
    new value on 18 of the 30, the old one on 8, none on 4. Model 831 (22.526 → 19.0000005)
    is the one that leaves the reference run's value; the reference is wrong there by its
    own problem. The 2,184 siblings of seed 1305 are answered exactly, with both engines.
    The reading costs a second bounds-only presolve and the ends (egout 23 ms; p0201 17
    ms of 23.5 s) and one check of a certificate for each part that is called empty; the
    engine is now asked for a ray at every infeasible node, with `dualProofs` and
    without.
    (f) **Left open, each with its test.** 1. A strip just beyond the line, medium by the
    session: on small models made for it (a continuous column 1.11e-6 to 1.2e-6 beyond
    its end behind a choice) the node engine has a point within its own 1e-7 that lies
    beyond the line, the second search leaves that leaf open, and the answer keeps its
    right value and comes as `.feasible(stoppedBy: .searchExhausted)` with the warning,
    where it is `.optimal` at 1.09e-6 and from 1.25e-6 on
    (`RootEndsStripFindingTests/anAnswerJustBeyondTheLineIsCalledOptimal`, red on
    purpose; the pass's remedy, about ten lines in `offerFromInside`, is not built). No
    model of the families lies in the strip. 2. Five older tests ask for what the reading
    replaces and are red, the first four beside a green twin of the kit:
    `theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs` (model 52:
    `.feasible` 16.42, now `.optimal` 12.0, 1e-7 beyond; twin
    `AdmittedOptimumTests/theSearchEndsOnTheOptimumOfItsOwnRule`),
    `theRowReadingOfM1IsNotReadByTheReducingRun` (the value without x0 = 1, which is
    admitted and lies 4e-7 beyond; twin `theWholeNumberThatTheRootPresolveTookIsLookedAt`),
    `withoutTheOptionTheEngineIsNotAsked` (the repair has to ask; twin
    `RuleReadingTests/everyCertificateThatIsAskedForHolds`),
    `besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint` (its recorder pairs a probe's
    certificate with the bounds of the last node; every optimum and every kept row of
    that test holds, only its count of refused rays fails; the same twin), and
    `RunnerBoundTighteningToleranceTests/columnIsTheDefaultReading`, found by the session
    at the apply: on the model that the setting `ZTRONLP_M1_TOLERANCE` of item 42 was
    made for (`0.05·x + y ≤ 0.04999998`, x binary, `min −x`) the default reading,
    `column`, answered 0 and answers −1 now, as `row` does, because x = 1 is a whole
    number that rule M1 took, that the rule for incumbents admits (a miss of 2e-8) and
    that lies 4e-7 beyond the end of its column; the limit that item 42 had left red for
    this (`theAnswerDoesNotDependOnM1BehindASmallCoefficient`) is green by the same.
    HiGHS 1.16.1 at its own scale answers 0 on that model with its presolve and −1
    without. The setting is still read and still decides what M1 does; on this model it
    no longer decides the answer. They stay as they are until the owner has had the
    reading of (b): three of them are right again if it is overruled. 3. **A finding older than the kit, found beside it and not repaired
    by it** (row 20 of the open high findings): on the 2,184 siblings of seed 1305 with
    x4's bound asked for by a row only where x0 = 0, so that rule M1 does not see it at
    the root, the default search answers 230 `.optimal` below the optimum, by 0.004 to
    0.19 (4.0633 for 4.25 on the first); the points are those of the first search's own
    leaves, miss the row by up to 7e-7, and are taken by the rule (217) and by the checker
    (all 230). HiGHS 1.16.1 answers 114 of the 230 below at its defaults, all 230 without
    its presolve and none at 1e-9. Confirmed by the session on the checkout without the
    kit, 230, and the same with it
    (`ReviewTRE01GroupLineFindingTests/noSiblingWithItsBoundInARowIsAnsweredBelowItsOptimum`,
    red on purpose). High by the letter of item 92; whether a model on which the
    reference is below at its defaults is one to repair is the owner's. 4. Not checked:
    more than one worker beside a second search, a release build, a MIPLIB answer
    compared before and after (the corpus tests of the lists are as they were), the
    timing test `whatTheRuleCostsOnAModelOfAHundredThousandEntries`, which the pass left
    out.
