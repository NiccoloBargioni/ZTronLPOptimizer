# Repair pass rep-limit3, third part (model claude-opus-5-6)
## Say first
1. **Both findings are repaired**: `anUnboundedAnswerHasAPointThatTheCheckerAccepts` (kit REP-3e) and its interior-point twin (kit
   REP-3f, on REP-3e) are green, unedited. 330 is "unbounded" with the ray (1, -1000) (R1), **756 is "optimal"**,
   -916.224987031267, by R2 with every bound moved out by 0.999 of the limit; it has no point as given. One sentence of the simplex
   test's comment is corrected (comment only). The interior point's file still says "red on purpose" at its top: not edited.
2. **A new finding, critical by the letter, not repaired**: 33 of the 92 "unbounded" of the default `Simplex()` on the 1,500 models are
   unbounded in neither reading, at points that the checker accepts and without a word. HiGHS says "Unbounded" on 24 of them.
   What the same step would do there is measured below; it is a choice for the owner.
3. **What stays "not proved"**: 41 of the 151 simplex solves (12 models) and 4 models of the interior point keep a status that is
   wrong in both readings. The checker refuses their point, as before, and the answer says that it is not proved. Bare red
   file `UnboundedNotProvedFindingTests` (medium; high by the letter, 9 of the 12 and all 4 in the default).

## Second cycle of piece B: kit REP-3e (on REP-3c; REP-3d is withdrawn)
`Simplex.unboundedWithinTheCheck`, entered as before from `withinTheCheck` where an "unbounded" has a point that the
checker refuses (`missByTheCheck` above 1), and only there.
1. Runs without the costs look for an accepted point or a proof that there is none (as in REP-3d, at most 4 runs).
2. R1: beside the found point the answer is "unbounded" only with `CompiledLP.wholeRay(near:)` of the answer's ray, and it
   carries that ray.
3. No such ray: the primal method goes on from the point with the costs, pivots down to 1e-11 (`behindTheRayPivot`, new), on the
   bounds as given, then with every bound moved out by the share that the point needed, then by 0.999. "Optimal" by R2, or
   "unbounded" by a whole ray of that run (R1). New against the brief's wording, inside its rules: where such a run ends at
   a basis that holds with no tolerance and only the rounding of its point misses the limit, half and a quarter of 0.999 are
   tried too (at most 5 runs with the costs, each at most 500 iterations). It is what 7470 needs, and 1254 in piece C.
4. R3 as built. R4 in every other case: status, refused point, ray and basis as they were, one warning that ends "the answer is
   as it was, and is not proved". R5 holds by construction: the record of a taken run keeps the run's status (the certificate
   is checked first, an accepted point is finite), and `withinTheCheck` sends nothing but "unbounded" here.

### The 151 answers of 114,390 solves (43 models), judged in exact arithmetic (`logs/C-check.txt`, `C-judged.txt`)

| the answer now | solves | models | exact, as given | exact, over the accepted points |
|---|---|---|---|---|
| unbounded, whole ray (R1) | 34 | 9 | 18 unbounded, 16 no point | unbounded |
| optimal (R2) | 40 | 11 | 10 the optimum, 30 no point | optimum |
| infeasible (R3) | 12 | 3 | no point | no point |
| as it was, "not proved" (R4) | 65 | 20 | below | below |

Each of the 86 answers of the step is right over the points that the checker accepts, so none is wrong in both readings (46 are of
models without a point as given). Largest accepted miss 0.99920 of the limit; largest relative error of an optimum against the
exact one at its share 2.6e-10. Shares: 0 (10 solves), the point's own (20), 0.999 (8), half (2). A later run's ray was whole on
none of the 151; a test plants one.

Left "not proved":

| exact, over the accepted points | solves | models | status |
|---|---|---|---|
| unbounded, the ray is not found in whole numbers | 24 | 2947, 7216, 8621, 9205, 9557, 17161, 19489, 21180 | right |
| an optimum with entries of 1e9 to 1e15 | 33 | 2238, 7038, 7830, 9417, 9804, 10431, 13004, 14089, 20726, 20888 | wrong in both |
| no accepted point (nearest at 1.00002 and 1.589) | 8 | 18944, 20661 | wrong in both |

The brief counts 20 models with an optimum over the accepted points. It is 21: 10431 is one too (only the primal method without
presolve ends at a refused point). The 336 planted solves end as in REP-3d, which was judged: whole ray or proof on all.
Every other of the 114,390 solves is as with REP-3c digit for digit; no "optimal" moved and no failure is new.
Iterations: 852,303 -> 852,311 on the 34,390, 885,543 -> 892,513 (+0.79 %) on the 80,000.

## The measurement beside it: "unbounded" at an accepted point, default `Simplex()` on the 1,500 models
`logs/C-rays-judged.txt`, `C-rays-highs.txt`, `C-rays-table.txt`. 756 is the 93rd and 92nd of the old pins. Largest miss 0.90825.

| exact, as given | over the accepted points | whole ray near | dual | primal | HiGHS 1.16.1, default |
|---|---|---|---|---|---|
| unbounded | unbounded | yes | 37 | 35 | Unbounded 36, Infeasible 1 |
| unbounded | unbounded | no | 15 | 17 | Unbounded 14, "infeasible or unbounded" 1 |
| no point | unbounded | yes | 5 | 5 | Infeasible 5 |
| no point | unbounded | no | 2 | 2 | Unbounded 1, Infeasible 1 |
| an optimum | an optimum | no | 28 | 27 | Unbounded 24, Infeasible 2, "infeasible or unbounded" 1, Unknown 1 |
| no point | an optimum | no | 5 | 5 | Infeasible 5 |

(HiGHS is counted on the 92 models of the dual method.) **The last two rows are 33 models that are unbounded in neither reading**: 40 147 233
242 272 318 357 494 504 559 624 685 687 695 739 861 889 895 896 914 918 981 1089 1101 1169 1254 1263 1277 1291 1298 1302 1305
1416. The rays cross a row by at most 3.6e-10 of their size. Bare red file `UnboundedByAToleranceRayFindingTests` (33 of 33 red).
No "unbounded" with a whole ray near has an optimum in either reading.

The healthy families: none of the 34,390 solves outside the nearly parallel family ends "unbounded", so they give no number. On 1,000
generated unbounded models (seed 20261225) a whole ray is near 919 (dual), 934 (primal), 628 and 691 (without presolve).

A choice, measured on a copy and **not built**: the same step wherever no whole ray is near, accepted point or not. By the dual
method 14 of the 33 get their optimum, the other 19 say "not proved", and so do 17 right answers; by the primal 13, 19 and 18.
No status that it gives is against exact arithmetic. All generated models stay "unbounded"; the step runs on 81, 66, 372
and 309 of each 1,000 and the iterations grow by 0.7, 0.8, 4.0 and 3.8 %.

## Piece C: kit REP-3f (REP-3e + the interior point's "unbounded")
One source file: `InteriorPoint.swift`. Its three ways to "unbounded" (presolve alone, presolve's record before the iterations, the
vertex of the crossover) go through `Simplex.withinTheCheck`, with the dual simplex, this solve's scaling and tolerances
and no presolve. So R1 to R5 hold as in the simplex. The run that gives a new answer is the answer's `crossover` and has its
ray; an answer that stands keeps its own ray. `BranchAndBound` reads the ray in either place already.
- The start: the crossover's basis, or for a claim of presolve's the basis that its postsolve knows. My first draft took the
  logical basis; beside 4,001 rows it needs an iteration for each row and ended at the limit of 500, 9.5 s and "not proved" on
  every planted model (`logs/D-more-run.log`). From presolve's basis the same are proved in 0.2 to 0.3 s.
- 4,608 solves (1,500 seeds and 36 planted models, each by three engines): 62 answers moved, all of them "unbounded" at a refused point
  before: 34 infeasible, 25 unbounded at an accepted point with a whole ray, 3 optimal (1205, and 1254 twice). None is left.
  The other 4,546 lines are the same digit for digit, 199 accepted "unbounded" among them. No failure is new.
- 30,000 further solves (seeds 1500 to 11499): 23 refused, now 3 infeasible, 3 unbounded with a whole ray, 17 left "not proved" (nine
  models: 7245 8621 9087 9707 9786 are unbounded in both readings; 2238 2996 9417 9804 have an optimum over the accepted points).
- Exact arithmetic, both readings, on all 85 answers that moved or are left (`logs/D-judged.txt`): none of the 68 that the step gives is
  against it. The three optima are the exact ones to 1e-9 (1254 with the bounds moved out by a quarter of 0.999).
- Simplex iterations 102,720 -> 102,754 on the 4,608, 658,272 -> 661,508 on the further ones; interior iterations the same.
- Cost where the point is accepted: one pass over the matrix and nothing else: 3.0 ms beside 80 with 4,003 rows, 30 ms beside 900 with
  40,003 (debug objects, load 3 to 11). On 300 generated unbounded models iterations, warnings and answers are the same and the
  time is within its spread (3.6 to 3.8 s with presolve, 2.8 to 2.9 s without).
- Through `Automatic()`: 0.2 to 0.3 s for a planted model beside 4,001 rows, so it is a test (`UnboundedPointAutomaticTests`, 0.44 s). Model 1254
  beside those rows took 54 s before the change and 38 s after, and is "unbounded" at an accepted point both times: R5, and one of the 33.
- At accepted points it has the wrong status too, on 20 of the 33; its other 58 "unbounded" (default, the 1,500 models) are right there.

## Proof

| | red without the repair | green with it |
|---|---|---|
| `anUnboundedAnswerHasAPointThatTheCheckerAccepts` | `logs/mine-before.log` (S/base), `mine-C-proof.log` (entry out) | `mine-C2.log`, `mine-D3.log` |
| `anUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerAccepts` | `mine-C2.log`, `mine-D-proof.log` (piece C out) | `mine-D3.log` |

Entry into the step taken out (build C3-proof): 12 names go red, the finding's test and anUnboundedAnswerComesWithAnAcceptedPoint,
anOptimumIsFoundBehindARayThatProvesNothing, theRayOfALaterRunProvesTheClaim, whatIsNotProvedKeepsItsRefusedPoint,
rowsThatContradictEachOtherAreJudgedByTheLimit, theBoundOfAColumnGivesWayToo, thePointOfPresolvesOwnClaimIsHeldToTheLimitToo,
noUnboundedAnswerHasAPointThatTheCheckerRefuses, theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone,
noModelThatTheStepReachesIsCalledInfeasible, anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs.
Piece C taken out (build D1-proof): 6 red, the finding's test and aClaimOverRowsThatContradictEachOtherIsJudgedByTheLimit,
anOptimumIsFoundBehindTheRayOfTheInteriorPointToo, noUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerRefuses,
theInteriorPointKeepsWhatIsNotProvedToo, anUnboundedAnswerOfTheDefaultFacadeIsHeldToTheLimit.
Green in both, so no guard of the repair: aVertexThatItsRoundingKeepsBeyondTheLimitIsLookedForAtAnotherShare,
theAnswerStandsWhereTheStepCannotRun, onlyASumThatIsZeroCancels, multipliersInWholeNumbersProveWhatRoundedOnesDoNot (they call
the step or its parts directly), and the healthy guards aHealthyUnboundedAnswerIsNotSolvedAgain and
aHealthyUnboundedOfTheInteriorPointIsNotSolvedAgain. Written after build D1-proof:
aClaimThatIsNotProvedKeepsItsPointAndItsRay. A probe on the sources without piece C shows none of its nine answers with the
warning that it asks for (`D-edge-before.log`), so it would be red there; the test itself was not run there.

## Names, pins, builds
- Against the lists of REP-3c. **Simplex** (1,011 tests): new aModelWithAnOptimumIsNotCalledUnbounded (bare, item 2) and
  theCertificateSolveKeepsTheDeadline (a 0.3 s clock under load; alone green, `D-deadline-alone.log`); gone the finding,
  thePassDoesNotProveWhatNeitherMethodCould (read again as the brief says), and onlyTheWordDiffersAndOnlyBeyondTheCheck and
  theModelsWhoseTermsCancelKeepTheirOptima, two counts that piece A read again after its list. **Interior point**: the same names.
  **Search filter**: gone anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs, a count read again; against S/base
  the same names. **Netlib**: no red name before or after.
- Pins read again, the old value kept in a comment: LeftOutColumnsFamiliesTests [570, 835, 92, 3] and [572, 835, 91, 2] (569, 835, 93, 3 and
  571, 835, 92, 2); WithinTheCheckFamiliesTests 570 (569) for the simplex, 557 (556) for the interior point (1254);
  UnboundedPointFamiliesTests 92 and 91 (93, 92), its further models by class, and 78 and 81 for the interior point (79, 83).
- Builds: second cycle 3 of 4 (C1, C2, C3-proof), piece C 3 of 3 (D1-proof, D2, D3), the proof builds counted in. Runs outside the package's build
  were compiled apart, inside the lock. Lint names no file of mine.
- Lean: no new file. `unbounded_of_ray_rows` (RayCheck), `certificate_proves` and `moved_certificate_proves` (SideRounding),
  `accepted_iff_a_point_of_the_widened` (WiderRule). That an optimum over moved bounds from an optimal basis proves one over
  the accepted points is LP duality: reduced costs do not depend on where a bound is.
- Beside the brief's lists, on the last build: the search's suites on an unbounded root (`E-unbounded.log`, 186 tests, 31 red names) and
  those that can meet an "unbounded" of the interior point or `Automatic()`, with the ill-conditioned models (`E-engines.log`, 42 red
  names). Each name is in the red list of an earlier pass. The fingerprint of the 48 ill-conditioned searches (status, value, nodes,
  iterations) is the one of 24 December to the bit.

## Not checked
- The "unbounded" at accepted points on seeds from 1500 on, of either engine.
- Release builds. Mixed-integer models: a root LP that is "infeasible" or "optimal" now where it was "unbounded" reaches the search as
  such; the suites above show no change, and no corpus of mixed models was run. Times on a quiet machine (load 3 to 12 here).
- 625 of the 4,608 interior solves end in a numerical failure, before and after (594 without crossover, 14 by the default): older.
