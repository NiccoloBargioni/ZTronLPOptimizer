# Repair pass rep-limit3, second part (model claude-opus-5-6)

## Piece A: the step after a claim that nothing proves (kit REP-3c)

What changed. `Simplex.pastTheCertificate` looks at one more answer: a solve that ended in the failure
`Simplex.uncertifiedInfeasibility`. The run is the one of REP-3b, from the basis that the claim ended on.
"Optimal" and "unbounded" are taken as there (the basis holds with no tolerance, the checker accepts the point, a ray in
whole numbers). "Infeasible" is taken only where `farkasCheck` passes the ray and `provesWithNothingLeftOut` proves it on
the bounds that the rows show. In every other case the answer is the failure, its status text word for word, with one more
warning that says how the run ended.

**Say first: one test that was green is red with this kit, and it is left as it was.**
`RowSideRoundingTests.thePassDoesNotProveWhatNeitherMethodCould` asks for no "infeasible" on a model of three rows, because a
point misses each row by 4.5e-8. The run past the claim now finds a certificate that proves it with nothing left out, and the
answer is "infeasible" by the brief's rule. It is true: rows 2 and 3 together ask 4.5e-11 x = -9e-8 with x >= 0 (exact
arithmetic: infeasible), and HiGHS 1.16.1 says "Infeasible" by default ("Optimal" without its presolve). The corrected twin is
`UnprovenClaimTests.aProofThatNeitherMethodHadIsFoundPastTheClaim`. The session decides which of the two stays. What speaks for
the old one: of the 59 models that this step calls infeasible, 57 have a point that the checker accepts (39 within the
engine's own tolerance). What speaks for the new one: so have 271 of the 829 claims with a proof that stood on the 1,500
nearly parallel models before this step (`logs/A-infeasible-nearest.txt`, `A-old-claims-nearest.txt`). To go back to the old reading: take
the case `.hasNoCertificate` of `.infeasible` out of `pastTheCertificate`; the 226 solves are failures again, and the tests
`aClaimThatTheRunPastItProvesIsInfeasible` and the twin go with it.

Files: `Sources/ZTronLPSimplex/Simplex+LeftOutColumns.swift`, `Simplex.swift` (comments), `Constants.swift` (one doc
comment); tests `UnprovenClaimTests.swift` (new), `StillCalledInfeasibleFindingTests.swift` (new, bare, red on purpose), and
pins read again with the old values kept in comments: `DefaultLeavesNearMultiplesTests` (75, 72 -> 10, 11 failures and the
counts beside them), `LeftOutColumnsFamiliesTests` ([564, 829, 93, 14] -> [569, 835, 93, 3]; [566, 829, 92, 13] -> [571, 835, 92, 2]),
`WithinTheCheckTests` and `BeyondTheCheckSwitchSimplexTests` (498, 497 -> 499, 498 optimal of 500), `WithinTheCheckFamiliesTests`
(564 -> 569 optimal of 1,500).

Lean: none needed, nothing of the mathematics is new. A whole proof is `certificate_proves` (SideRounding.lean).

Measured with the kit built, inside the lock (`logs/A-measure.log`, `A-lp-after.txt`, `A-more-after.txt`), against the
same solves of REP-3b (`A-lp-before.txt`; `rep-limit3/logs/lp-more-after-4.txt`). Every status that moved was judged in
exact arithmetic (`A-judged.txt`, `A-more-judged.txt`).

| solves | failure -> optimal | -> unbounded | -> infeasible | right in exact arithmetic |
|---|---|---|---|---|
| 34,390 of the families (healthy, near multiples, nearly parallel) | 276 | 0 | 26 | 302 of 302 |
| 80,000 further nearly parallel ones | 306 | 6 | 200 | 512 of 512 |

Largest relative error of an optimum that is new: 4.7e-13. No other status, objective or point moved in the 114,390 solves.

Failures before -> after, default / without presolve:

| family | dual | dual.off | primal | primal.off |
|---|---|---|---|---|
| near multiples (400) | 75 -> 10 | 75 -> 10 | 72 -> 11 | 72 -> 11 |
| nearly parallel (1,500) | 14 -> 3 | 14 -> 3 | 13 -> 2 | 13 -> 2 |
| cancel (500) | 2 -> 1 | 1 -> 0 | 3 -> 2 | 3 -> 2 |
| moved6 (400) | 1 -> 0 | 1 -> 0 | 0 | 0 |
| further nearly parallel (20,000) | 159 -> 27 | 155 -> 27 | 152 -> 24 | 148 -> 24 |

The interior point's pins did not move ([21, 6, 21] of 400 near multiples).

Cost: iterations 850,515 -> 852,303 (+0.21 %) on the families and 883,827 -> 885,543 (+0.19 %) on the further models. The
step runs only where the solve had ended in that failure.

### Proof

1. Red before, green after, unedited: `RepairPRE15SimplexFindingTests.aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`
   (both methods): red in `logs/mine-before.log` (S/base), green in `logs/A-mine-4.log`.
2. The fix taken out: my tests name the new warnings, which S/base does not have, so the one line that makes the step look at
   the failure was taken out (first line of `openClaim`) and the rest kept. `logs/A-proof-run.log`, red: the finding's
   test; `theOptimumPastAClaimThatNothingProves`, `aClaimThatTheRunPastItProvesIsInfeasible`,
   `aProofThatNeitherMethodHadIsFoundPastTheClaim`, `aFailureStaysWordForWord`, `aFailureThatTheStepDoesNotSettleStands`,
   `theFailureStandsWhereTheStepCannotRun`, `noModelThatTheStepReachesIsCalledInfeasible`; and the five counts that were read
   again. `noHealthyModelGoesOnFromAClaim` stays green there: it guards healthy input, not the defect.
   Sources put back; `cmp` of every file against the kit: equal.
3. Before and after, by name. Whole simplex target against the session's list: gone
   `aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered` (repaired); new `thePassDoesNotProveWhatNeitherMethodCould` (above),
   `onlyTheWordDiffersAndOnlyBeyondTheCheck` and `theModelsWhoseTermsCancelKeepTheirOptima` (counts, read again, green in
   `A-mine-4.log`). Whole interior-point target: the same names. Search filter: new
   `anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs` (a count, 564 -> 569, read again after the last build
   of this piece). Netlib: 2 tests green before and after. New and red on purpose: `aModelLeftByTheStepIsNotCalledInfeasible`.
4. No high finding of its own.
5. Pinned: `LeftOutColumnsFamiliesTests` (1,500 models, both methods, seeds of every answer that the step gives and of the
   failures left) and `DefaultLeavesNearMultiplesTests` (400 near multiples).

Builds: 5 of 5 (the first did not compile: an import was missing).

What was left: piece A reaches none of the 17 models of the first part; they are in `StillCalledInfeasibleFindingTests`. Failures
left on the families: near multiples 10 and 11, nearly parallel models 48 and 510, and 1316 by the dual method, whose failure is
another one (only pivots below the pivot tolerance) and is not looked at here.


## Piece B: the point that comes with "unbounded" (kit REP-3d, on top of REP-3c)

What changed. `Simplex.withinTheCheck` hands an "unbounded" to a new step, `Simplex.unboundedWithinTheCheck`
(`Simplex+UnboundedPoint.swift`), and presolve's own "unbounded" goes through it too. The trigger is the brief's: the checker of
§13.4 refuses the answer's point (`missByTheCheck` above 1) and nothing else. The brief's first way, the loop of an optimum
with its costs, was measured first: it reaches 330 and 756, and leaves 42 of the 131 solves whose model has an accepted point
(`logs/B-ways.txt`). A ray does not depend on the point (`unbounded_of_ray_rows` asks which bounds there are, not where), so
only the point is looked for, and the runs that look for it have no costs: the dual method can start from any basis.
At most 4 runs (`checkedRuns`) of at most 500 iterations, at 1e-9, with the caller's scaling and then without, on the bounds as
given and then with every side and every bound moved out by twice the share that undoes the certificate. No tolerance is
widened: the point is taken by the checker's own measure on the problem as given, however the run ended.

- "Unbounded" at a point that the checker accepts, with the first answer's ray, where one is found.
- "Infeasible" where a certificate still proves that there is no point with every side and bound moved out by all that the checker allows
  (`proofThatNonePasses`). That proof was out of reach here: an unbounded problem has columns without a bound along its ray, a
  certificate weighs them with exactly 0, and the proof knew a multiplier only up to its rounding. For this step alone it
  leaves out a column whose terms cancel exactly (`cancelsExactly`: a sum whose every step loses nothing, so `true` is a
  proof) and tries the multipliers in whole numbers too (`wholeMultipliers`, by the core's `wholeRay(near:)`). The
  other callers of the proof do not ask for it, so that no "optimal" becomes something else.
- Otherwise the answer as it was, status, point and ray, with one warning that names the miss and how the last run ended.

Files: `Sources/ZTronLPSimplex/Simplex+UnboundedPoint.swift` (new), `Simplex+UnscaledCheck.swift` (the entry at the top of
`withinTheCheck`; the proof's new argument, `false` for its other callers), `Simplex.swift` (presolve's own "unbounded" goes through
the check), `Constants.swift` (`unboundedPointTolerance`, `exactProductFloor`); tests `UnboundedPointTests.swift` (new, 8),
`UnboundedPointFamiliesTests.swift` (new, 2, seeded), `LeftOutColumnsFamiliesTests.swift` (330 and 756 are no exception any more),
`UnboundedAnswerPointInteriorFindingTests.swift` (new, bare, red on purpose: the finding below).

Lean: none needed. The proofs of "infeasible" are `certificate_proves` and `moved_certificate_proves` (SideRounding.lean), what the checker
accepts is `accepted_iff_a_point_of_the_widened` and `wider_sides_keep` (WiderRule.lean), the ray is `unbounded_of_ray_rows`.

Measured on the kit's final sources, inside the lock (`logs/B-last.log`, 10:02 to 10:05 UTC, load 3 to 9; `B-lp-after.txt`,
`B-more-after.txt`), against the same solves of REP-3c:

| solves | refused points before | now at an accepted point | "infeasible" by proof | as it was, with the warning | iterations |
|---|---|---|---|---|---|
| 34,390 of the families | 8 (models 330, 756) | 8 | 0 | 0 | 852,303 -> 852,307 |
| 80,000 further nearly parallel ones | 143 (41 models) | 119 (35 models) | 12 (3502, 3767, 9719) | 12 (18944, 20661, 21180) | 885,543 -> 887,950 (+0.27 %) |
| 228 of 57 planted models (`B-check-A.txt`, `B-check-B.txt`) | 190 | 66 | 124 | 0 | not counted |

No "optimal", no failure, no healthy "unbounded" (38 of the planted solves among them) and no ray moved. The largest miss that was accepted is 0.999. No "infeasible"
is against exact arithmetic (`B-exact.txt`, `B-planted-exact.txt`): the nearest points of the three models are at 1.05, 2.98 and
1.09 of the limit. The three models that are left: 18944 (nearest point at 1.00002) and 20661 (1.589) have no accepted point
and no certificate that proves it; 21180 has some, with entries of the size of 2e11.

The finding test's comment says that 756 is unbounded over the points that the checker accepts. It is not (it has an optimum
there, exact arithmetic); its nearest accepted point is at 0.92. The test asks only for the point, and is left as it is.

### Proof

1. `UnboundedAnswerPointFindingTests.anUnboundedAnswerHasAPointThatTheCheckerAccepts`, unedited: red in `logs/mine-before.log` (S/base) and
   `simplex-after-A.log`, green in `mine-B-3.log` and `simplex-after-B.log`.
2. The entry in `withinTheCheck` taken out, everything else kept (`logs/build-B4-proof.log`, `mine-B-proof.log`, `B-proof-seeded.log`).
   Red: the finding's test, `anUnboundedAnswerComesWithAnAcceptedPoint`, `thePointOfPresolvesOwnClaimIsHeldToTheLimitToo`,
   `theBoundOfAColumnGivesWayToo`, `rowsThatContradictEachOtherAreJudgedByTheLimit`, `noUnboundedAnswerHasAPointThatTheCheckerRefuses`,
   `noModelThatTheStepReachesIsCalledInfeasible`, `theFurtherModelsHaveAnAcceptedPointOrTheirProof`. Green there, so they guard nothing of
   the defect: `aHealthyUnboundedAnswerIsNotSolvedAgain` and `theAnswerStandsWhereTheStepCannotRun` (healthy input),
   `onlyASumThatIsZeroCancels` and `multipliersInWholeNumbersProveWhatRoundedOnesDoNot` (the two helpers by themselves).
   Sources put back; `cmp` of all 15 files against the kit: equal.
   **A fault of the last red test**: without the step it records its failures and then stops the test process (signal 5), because
   it hands the empty certificate of an "unbounded" to `proofThatNonePasses`. So the tests of that target after it did not
   report (`theSearchFindsTheOptimumThatTheSimplexFinds` and `theInteriorPointFindsTheOptimumThatTheSimplexFinds` among them, known and
   red), and the four that matter here were run by themselves on the same build. On the kit it is green. The correction is
   `authors/further-models-test.diff` (5 lines for 1, type-checked with the build's flags, NOT built: the 4 builds were used).
   The step itself always passes one entry per row.
3. Names, whole lists before (REP-3c) and after. Simplex target: none new; gone `anUnboundedAnswerHasAPointThatTheCheckerAccepts` (repaired),
   `onlyTheWordDiffersAndOnlyBeyondTheCheck`, `theModelsWhoseTermsCancelKeepTheirOptima` (counts that piece A read again). Interior-point target: new
   `anUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerAccepts` (the finding below, on purpose); none gone. Search filter: none new; gone
   `anOptimumOfANearlyParallelModelIsBeyondTheLimitOnlyWhereEveryPointIs` (a count of piece A). Netlib: 2 green, as before.
   `branchAndBoundKeepsATrueClaimOfItsRoot` is red in my own filter: an old failure (`rep-pre15/logs/others-names-before.txt`), red
   with the step taken out too.
4. No high finding of its own in the kit.
5. Pinned: `UnboundedPointFamiliesTests` (1,500 models and the 41 further ones, both methods, with and without presolve).

Builds: 4 of 4 (B1 did not compile, one line of a test). Measurement runners and type checks were compiled apart with swiftc, inside
the lock, and are not in that count. `Scripts/lint.sh` names no file of the kit. PKG's sources are the kit's, but its `.build` is
still the proof build's: build before testing there.

### New finding, not repaired: the interior point's "unbounded" has the same defect, and it reaches the default

`UnboundedAnswerPointInteriorFindingTests.anUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerAccepts`, red in `logs/mine-B-3.log`: model 1254 at 60
times the limit (with presolve and without), 330 at 3.27 and 1205 at 2.14 (without). In exact arithmetic 1205 and 1254 have an
optimum (`B-ipm-exact.txt`). It is older than the kit. `Automatic()` takes this engine for an LP of more than 4,000 rows: of 9
planted models beside 4,001 healthy rows it called 8 "unbounded" at a point 1.5 to 100 times beyond the limit, and 5 of the 8 have no
accepted point at all (`logs/B-auto-B.txt`, probe `authors/scratch/auto.swift`). Its warnings do not name the miss. My grade:
critical by the letter of the scale (a wrong answer in the default); the session graded the same defect in the simplex high.
The planted models show it by a probe, the bare test shows it on the engine and not through `Automatic()`.

Offered, not in the kit (the target is not on the brief's list): `authors/unbounded-interior-point.diff`, 57 lines, one file, which sends
the answer through `Simplex.withinTheCheck`. Tried apart from the package: of 4,608 solves the 62 at a refused point moved (28 to an
accepted point, 34 to "infeasible", all above the 2e-6 that two sides allow) and none of the other 4,546
(`logs/B-ipmall-before.txt`, `B-ipmall-after.txt`); the 8 of the default are right too (`B-auto-I.txt`). No test was run on it, and
its cost on a large LP was not measured.
