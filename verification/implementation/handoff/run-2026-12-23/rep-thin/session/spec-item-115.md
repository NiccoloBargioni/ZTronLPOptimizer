115. **A fall thinner than the measure of an optimum sees (row 11 of the open high
    findings): repaired and proven. Behind an optimal answer whose reduced costs leave room
    for a fall a ray is looked for, and "unbounded" is said only with a ray that holds with
    no tolerance** (pass `rep-thin`, brief `rep-thin.md`; Opus 5.6 at max effort, 22:48 UTC
    on 2026-12-25 to 00:24 UTC on 2026-12-26; its kit, 8 files, 4 of them sources, is kept
    in `rep-thin/pass/kit/`; proven by the session 00:27 to 01:09 UTC, in the checkout since
    01:11 UTC on 2026-12-26; papers `handoff/run-2026-12-23/rep-thin/`; Lean
    `verification/lean/FallBound.lean`, commit 90884ddf).
    (a) **What was wrong.** An answer is optimal where no reduced cost has the wrong sign by
    more than a tolerance that grows with the terms of the cost. min −19.5·x1 + (19.5 −
    3·2⁻²²)·x2 + x3 with x1 = x2, 1e8·x2 + x3 >= 0 and x >= 0 falls by 7.15e-7 for each unit
    along (1, 1, 0), beside terms of 39, for which the measure allows 3.9e-6: the solve
    without presolve answered "optimal" 0, where HiGHS 1.16.1 answers "unbounded"
    (`CertifiedPostsolveRepairFindingTests/withoutPresolveAFallNoEngineSeesIsNoOptimum`,
    both methods). The default search gave a whole model that falls by 4.47e-8 for each unit
    "optimal" with the bound −4.47e-5, beside the whole point (65537, 65537, 65537, 65537,
    65536), which meets every row exactly and has −2.9e-3
    (`ThinFallSearchFindingTests/aModelThatFallsForEverIsNotGivenABound`, entry 1; entries 8
    and 16 were green).
    (b) **What was built.** `Simplex.unlessItFallsForEver`
    (`Simplex+UnboundedClaims.swift`), the last step of both ends of a simplex solve
    (`Simplex.swift`). Where the answer is optimal, the problem arrived without scale
    factors, the checker accepts its point and the reduced costs leave room for a fall past
    the floor (`Simplex.mayFall`: the sum of what the wrong signs on sides that nothing
    stops can take off, taken up to 3 times, each time with the one before, and once more
    without 8 units of roundoff on a column's terms), the primal method runs from the
    answer's basis on the problem of the rays (every bound and side that is there at 0), not
    scaled, for at most 25 pivots. The answer becomes "unbounded", with its own point, the
    ray and a warning, only where that run ends unbounded and its ray holds in whole numbers
    with no tolerance (`CompiledLP.wholeRay(near:)`) and falls by more than the floor for
    each unit of its largest entry. In every other case the answer is as it was, with the
    iterations of the run counted. The floor of a solve is the dual tolerance: a fall within
    it stays an optimum, as HiGHS has it. At the root of the search
    (`BranchAndBound.swift`), where the whole relaxation was solved again as given and ended
    optimal, the same look runs with no floor; an unbounded root with integer columns goes
    to the search for one point, as before (§9.5). Three constants in `SimplexConstants`:
    `fallBoundPasses` 3, `fallRounding` 8, `rayIterations` 25. No public declaration is new.
    (c) **Proven by the session.** Every changed source line read. Three mutants, each built
    and asked the kit's filter. The look taken out of the solves: the first finding,
    `theFallOfThePairIsFoundBehindTheOptimalEnd`,
    `aMaximizationThatRisesForEverIsNoOptimumEither` and `mostThinFallsAreFound` red again.
    The look taken out of the search's root: the second finding,
    `theLoopIsUnboundedWithAPointAndARay` and `nothingIsCalledUnboundedWithoutARayThatHolds`
    red again. The floor of a solve at 0: `aFallWithinTheToleranceIsStillAnOptimum` and
    `aSolveKeepsTheAnswerThatTheSearchDoesNot` red. No name that had to be red was green.
    The whole lists against those of item 114: Core 123, InteriorPoint 15, CPSAT 3,
    Integration 2, pins 1, Numerics 27, the same names; Simplex 93 → 93 (gone: the finding;
    new: the test of (e) 1); search target 311 → 313 (gone: the finding and a name that
    flips; new: the tests of (d) and (e) 2, `theObservedEngineIsTheSearchOfSimplexItself`,
    green alone, and the name of (g) 1); Optimizer 16 → 17 (the session's test of item 114,
    added after those lists). At the apply: 8 files, the checkout and the release runner
    built, the filter's red names those of the lane, the integration list new only by
    `columnIsTheDefaultReading` (item 113), lint 91 lines as before. `FallBound.lean`
    compiled by the session with the 4.36.0 binary without a warning or an error.
    (d) **A test that was green is red, and is left as it is.**
    `SearchRepair4Tests/withoutAProvedRayNothingIsCalledUnbounded` ends by asking "optimal"
    of the loop with entry 1, the model of the second finding, whose test forbids it: one of
    the two is red whatever is built. The pass left it unedited and wrote the corrected twin
    `ThinFallSearchRepairTests/nothingIsCalledUnboundedWithoutARayThatHolds`. The old one
    stays red until the owner has had this.
    (e) **Left open, each medium by the pass's grade.** 1.
    `ThinFallLeftFindingTests/aFallPastTheToleranceIsNoOptimum`, red: of 141 answers that
    were optimal beside a fall past the tolerance (200 seeded models, both methods, with
    presolve and without) 15 keep their "optimal", because the run among the rays ends by
    its own tolerance or its 25 pivots; the family test `mostThinFallsAreFound` pins 4, 4, 4
    and 3 wrong optima where there were 36, 37, 34 and 34. 2.
    `ThinFallLeftSearchFindingTests/aSearchWithInteriorPointNodesGivesNoBoundEither`, red: a
    search whose nodes the interior point solves still gives the bound; its answers carry no
    reduced costs for the look. 3. Without a test: the interior point alone answers the
    first model unbounded with presolve and "optimal" 0 without, and the second "optimal"
    −4.47e-8 both ways (the pass's `probe8.log`).
    (f) **For the owner.** 1. The repair of the second finding goes beyond HiGHS. HiGHS
    1.16.1 answers that model "Optimal −4.47e-8", as an LP and as a MIP, in all 6 runs of
    the pass, so the brief's "unbounded on both models" was wrong for it. The search now
    answers "unbounded" with a point and a ray, and a solve of the same numbers as an LP
    keeps "optimal" (`aSolveKeepsTheAnswerThatTheSearchDoesNot`). Mixed models with a column
    that nothing stops and a cost of −1e-9 or −5e-8 move the same way: "optimal" 0 before,
    "unbounded" now, HiGHS "Optimal 0". The search's floor is one argument (`byMoreThan: 0`
    in `BranchAndBound.swift`); with the dual tolerance there the second finding is red
    again and the answers are HiGHS's. Taken as built by the session, by the brief and by
    the rule that a high finding is repaired; the owner's to overrule. 2. Cost, the pass's
    measurement, not taken again by the session: 0.20 % of the solve time on 2,000 seeded
    LPs by four configurations in debug; 0.35 % on 665 of them with optimized modules, where
    the primal method alone is over the brief's 1 % (2.1 % with presolve, 1.2 % without, on
    solves of 0.3 to 0.7 ms); netlib at most 0.065 %, with no ray looked for. 3. The pass's
    runs, not taken again: the statuses and objectives of 8,000 seeded solves with an
    optimum are the same to the last bit; two pinned lists of searches (2,640 and 48) are
    the same line for line; `supportcase35` without presolve by the primal method was
    "optimal" −76,800 and is "unbounded" with a whole ray of 5 entries.
    (g) **Names outside the kit.** 1. `SearchRepairTests/searchesWithAnUnresolvedLeafAgree`
    is new in the search target's list and red alone, with the kit in the lane and without
    it in the checkout (twice, 20 issues each: the runs with two threads do not give the
    status and objective of the deterministic run). It was green in the lists of item 114,
    taken on the same sources. It is not this kit's. It is in the session's list of names
    that flip with the load; today it was red alone four times of four, so it may no longer
    flip: not traced. 2. The pass
    names `theLargerIllConditionedSearchesHoldNoFalseCutoff` as red on its base too (a
    pinned digest that an item applied after 2026-12-24 10:16 UTC moved; 0 false cutoffs):
    it is in none of the session's whole lists, of before or of now, so the lists do not run
    it. It names three more that flip under load (`theReviewersTwoModelsUnderEachRepair`,
    `aDeterministicSearchIsTheSameEachTimeInOneProcess`,
    `thePrimalSearchHoldsNoIncumbentBelowTheOptimum`). 3. A lapse that the pass reports: a
    measurement of its own ran for about 35 s after it had released the build lock at
    23:47:03 UTC.
