# Row 11, "a fall thinner than the optimality measure sees": report of the repair pass `thin` (claude-opus-5-6)

## Finding 1: `withoutPresolveAFallNoEngineSeesIsNoOptimum` (solve without presolve)

- Cause: on `UnboundedPresolveRecordTests.pair` (c = −19.5, 19.5 − 3·2⁻²², 1; x1 = x2; 1e8·x2 + x3 >= 0) the ray (1, 1, 0) falls by
  7.15e-7 a unit, beside cost terms of 39, for which the measure of an optimum allows 3.9e-6. The refinement pass of the
  engine does not run there (the scaled copy hides the reduced cost under 1e-10); on the loop it does find the ray and
  drops the verdict.
- HiGHS 1.16.1: Unbounded in all 6 runs (presolve on and off, dual, primal, ipm).
- Repair: `Simplex.unlessItFallsForEver`, last step of every solve (`Simplex.swift`, case `.solved` and the end of
  `solveReduced`). `Simplex.mayFall` first bounds, from the reduced costs of the answer, what any ray can fall by
  (`FallBound.lean`, B3 and C2); only past the dual tolerance a run of at most 25 pivots looks for a ray among the rays
  (every finite bound and side at 0), and its ray counts only in whole numbers.
- What the plain reading of the brief loses (columns outside the basis alone, without a pivot): it finds the ray of 7 of 34, 12 of 37,
  8 of 31 and 11 of 32 wrong optima, 38 of 134, on 300 thin models; with pivots, on the 200 of the suite, 126 of 141.

## Finding 2: `aModelThatFallsForEverIsNotGivenABound` (search)

- Cause: the root guard solves the relaxation of the problem as given once more where the root's bound rests on how far out
  a column is read, and that solve ends "optimal" (fall 4.47e-8 a unit, under the dual tolerance): the search answers optimal
  -4.47e-8 with the bound -4.47e-5, and a point has less.
- HiGHS 1.16.1: for entry 1 Optimal -4.47e-8 in all 6 runs (LP and MIP); Unbounded for 8 and 16 (LP), for the MIP "primal
  infeasible or unbounded" with presolve and Optimal without. So the brief's "HiGHS says unbounded on both models" does
  not hold for the one case that is still red.
- Repair: at that guard, `whole` is given to the same look with no floor (`BranchAndBound.swift`).
- What else it moves: a mixed model with a free-running column of cost -1e-9 or -5e-8 (`beside`), before "optimal 0" with the
  bound -1e-6 and -5e-5, is now "unbounded" with a point and a ray (logs probe6-base.log, probe6-new.log); at -1e-12 the
  guard is not entered and the answer stays optimal 0. HiGHS: Optimal 0 in all 6.

- The conflict: `SearchRepair4Tests.withoutAProvedRayNothingIsCalledUnbounded` (green before) asks for `.optimal` on the same model at
  entry 1, "as HiGHS answers"; the finding's test asks for no `.optimal` there. One of the two is red whatever the search does. The
  numbers are against the first: bound -4.47e-5, and the whole point (65537, 65537, 65537, 65537, 65536) meets every row exactly and has -2.93e-3.
  Twin: `ThinFallSearchRepairTests.nothingIsCalledUnboundedWithoutARayThatHolds`. To take finding 1 alone, leave out of REP-final
  `BranchAndBound.swift`, `ThinFallSearchRepairTests.swift` and `ThinFallLeftSearchFindingTests.swift`: by a runner on modules of that
  combination (probe6-solve-only.log) the 19 searches of the probe answer as before; its search target was not run.

## The two constants, settled by measurement (probe10-left.log, probe10-healthy.log, probe9-final.log)

- `fallRounding` 8 instead of 64: on 200 thin models by four configurations 141 answers were optimal beside a fall past the tolerance; with 64
  the look finds the ray of 116, with 8 of 126 (15 left: seeds 2, 11, 52, 61 / 11, 29, 57, 105 / 11, 52, 101, 177 / 11, 69, 86). Looks behind 665
  healthy LPs 45 -> 54 (dual) and 37 -> 44 (primal).
- Tolerance of the look 1e-10 (the refinement's); 1e-12 finds seeds 61 and 105 and loses 69 in three configurations: no gain, not taken.
- `rayIterations` 25: every ray of 123 came within 23 pivots.

## What must not move (final sources, build 5)

- 2,000 planted LPs (seeds k in 10000..<13340 with (k/5)%5 >= 2: 4, 6 and 8 decades), both methods, with presolve and without, one by one
  against the list of before: statuses and objectives moved on 0 of 8,000 solves (objectives to the last bit); none unbounded. Optimal 1988,
  1997, 1963, 1986 (dual, primal, dual and primal without presolve), before and after. Logs planted-before-{a,b,c}.txt, planted-final-{a,b,c}.log.
- Cost there (debug, process time, load averages 6 to 18): the bound on the fall 0.28 s, 462 looks 1.14 s, of 711 s of solves: 0.04 % and 0.16 %;
  by configuration 0.32, 0.69, 0.07, 0.37 %. 4 to 5 columns with a wrong sign per solve (19 at most); a ray looked for behind 462 of 8,000, found behind none.
- 300 built LPs with an optimum and a loop that ends far out, at the vertex, or whose costs cancel but for a rounding: optimal 300, 299, 298,
  300; none unbounded; a wrong sign on the loop on 152, 158, 178, 209; a ray looked for behind 17, 18, 13, 27.
- netlib (13 files, both methods, with presolve and without): all optimal; the bound on the fall under 1e-11, so no ray looked for.
- Whole simplex target: 93 red names before, 93 after; gone `withoutPresolveAFallNoEngineSeesIsNoOptimum`, new `aFallPastTheToleranceIsNoOptimum` (mine,
  red on purpose). whole-Simplex-final.log.
- The two pins of the search (runner on the lines of both, pins-{small,large}-{base,final}.log, loads 9 to 14): 2,640 small searches, 15,838 nodes,
  125,150 iterations, digest 0x4fc94300b9afbdf7, the literals of the pin; 48 ill-conditioned searches: every line the same before and after.
- supportcase35 (6,334 rows, 12,941 columns), its relaxation without presolve, optimized modules: primal before optimal -76799.99999999997
  (31.2 s, 14,487 iterations), now unbounded, a whole ray of 5 entries that falls 7.15e-7 a unit (29.5 s, 14,487 iterations); dual unbounded before
  and now (16.6 s, 5,721 iterations). Loads 5 to 14. probe7-base.log, probe7-final.log.
- Cost with optimized modules (first 665 of the planted list, loads 5 to 7, cost-O-final.log), bound + looks: dual 0.22 + 0.52 %, primal 0.67 + 1.40 %, dual
  without presolve 0.04 + 0.06 %, primal without presolve 0.35 + 0.88 %; all four together 0.35 %. The primal method alone is above 1 % on these
  small LPs (0.3 ms a solve); nothing on netlib but the bound (0.03 to 0.065 %).

## Proof

1. Red on S/base: red-before.log (`withoutPresolveAFallNoEngineSeesIsNoOptimum` dual and primal, `aModelThatFallsForEverIsNotGivenABound` entry 1).
   Green with the kit: whole-Simplex-final.log, filter-final.log.
2. The repair taken out (proof-red.log, proof-red-names.txt; `Simplex.swift` and `BranchAndBound.swift` as S/base has them, the two others kept, since my tests
   name what they add and nothing calls it then): red the two findings, `theFallOfThePairIsFoundBehindTheOptimalEnd`,
   `aMaximizationThatRisesForEverIsNoOptimumEither`, `mostThinFallsAreFound` (36, 37, 34, 34 wrong optima instead of 4, 4, 4, 3), `theLoopIsUnboundedWithAPointAndARay`,
   `nothingIsCalledUnboundedWithoutARayThatHolds`; and the two that are red with the kit too. Green there, and with the kit: the nine tests that guard the other side, a
   look that claims too much. `withoutAProvedRayNothingIsCalledUnbounded` is green there. Every kit file compared afterwards: the same.
3. Names: see above for the simplex target; the brief's filter of the search and integration targets (250 tests, 39 red): new
   `aSearchWithInteriorPointNodesGivesNoBoundEither` (mine, on purpose) and `withoutAProvedRayNothingIsCalledUnbounded` (the conflict).
   A wider filter (758 tests; wide-before.log on the build of point 2, wide-final.log with the kit, loads 4 to 20): 91 red before, 90 with the kit, no
   name red with the kit only; `propagationChangesNoAnswerOnTheReviewsFamily` red before only (a time limit). Four names are not in the session's lists of before, none of the kit: `theReviewersTwoModelsUnderEachRepair` (a limit of 5 s, 5.1 s
   under load; alone green in 2.2 s), `aDeterministicSearchIsTheSameEachTimeInOneProcess` and `thePrimalSearchHoldsNoIncumbentBelowTheOptimum` (item 77 (i)),
   `theLargerIllConditionedSearchesHoldNoFalseCutoff`: a pinned digest that an earlier item moved after 2026-12-24 10:16 UTC (0x1f5da5914ef1bcc1 on S/base too; 0 false cutoffs).

## Left, each with a red test or a line here

- `aFallPastTheToleranceIsNoOptimum` (medium): 15 of 141 thin wrong optima keep their "optimal": the run among the rays ends by its own tolerance or its 25 pivots.
- `aSearchWithInteriorPointNodesGivesNoBoundEither` (medium): interior point nodes give no reduced costs that the look can read.
- Falls under the dual tolerance in a plain LP stay "optimal", as HiGHS has them; coefficients typed in decimals whose rows cancel only up to a rounding have no whole ray.
- The interior point alone: `pair` unbounded with presolve and optimal 0 without; `loop1` optimal -4.47e-8 both ways (probe8.log). Not part of this pass.

## A lapse

- The runner probe10 went on for about 35 s after the hold it was started in was released (23:47:03 UTC).
