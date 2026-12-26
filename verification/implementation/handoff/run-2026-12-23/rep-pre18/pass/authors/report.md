# Repair of row PRE-18: a mapped certificate that passes its check is solved again

Model: claude-opus-5-6. PKG = /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg,
S = /private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18, logs in S/logs.

## The cause

`Simplex.certificateSolve(after:reducedStatus:)` reads `usedRulesBeyondV01` and the status and never the ray, and
its two callers (`Simplex.solveReduced`, `InteriorPoint.certifiedOnTheOriginal`) solved again whenever it answered.
Measured on S/base: 162 of the finding's 1,200 random solves (81 dual, 81 primal) and 81 of 600 interior-point
solves are made twice, and every solve of the group's plants (1,000 of 1,000 dual, 1,000 of 1,000 primal).

## The candidates, measured before one was built

Second solves, "optimal" moved: see the table in "Numbers". A change that moves an optimum is not in the kit.

1. The brief's literal check (a ray that passes `farkasCheck`, or `rayCheck` and a point, is the answer). NOT IN THE
   KIT: it moves right optima. Both models of `ReviewPRE14GroupMergedScaleFindingTests` go from "optimal" to
   "infeasible" with each engine. On 6,000 models with nearly parallel rows, "optimal" to "infeasible": 9 dual
   (seeds 699, 738, 809, 1431, 2645, 3038, 4776, 4812, 5079), 14 primal, 14 interior; and 147 interior "optimal" to
   "unbounded". The certificate holds on the stored numbers by 3e-10, and an optimal answer may miss a side by more.
   Logs: probe1-*.log, probe3-*.log, probe4-*.log.
2. A ray with no tolerance and a fall beyond 1e-6 of the costs. NOT IN THE KIT: 10 interior-point answers go from
   "optimal" to "unbounded" (thinx1024 161, 809, 950; thinx32768 138; thinx1048576 114, 138, 163, 271, 274, 322).
   All ten are wrong optima today (the models fall for ever along a whole-number ray by construction), but the
   session's rule is that no "optimal" moves. Logs: compare-2.log, compare-3.log, show-1.log.
3. Sides moved out by the checker's allowance only. NOT IN THE KIT: 10 of 6,000 optima that the checker refuses, and
   that the owner decided on 2026-12-24 to keep as "optimal" with a warning, go to "infeasible" with each engine
   (seeds 29, 519, 795, 2086, 4307, 4407, 4655, 4794, 4856, 5864 of the family "wholly"). Log: compare-7.log.
4. What is in the kit: no "optimal" moved in any family with any engine. Logs: compare-4.log, compare-8.log,
   compare-9.log.

## The repair

Two source files, no other: `Sources/ZTronLPSimplex/Simplex.swift` (lines 463-495, 554, 958-1009, 1011-1143) and
`Sources/ZTronLPInteriorPoint/InteriorPoint.swift` (196-231, 362-382, 452-468, 512). No public declaration added,
renamed or removed (new `package` names: `MappedCertificate`, `mappedCertificate(of:by:presolve:on:)`,
`mappedClaimStandsWarning(secondSolveEnded:)`). `certificateSolve(after:reducedStatus:)` keeps signature and result.

A claim of the reduced problem is mapped back and measured on the problem as given:

- `fails`: no ray, or one that does not pass the engine's own checks of a claim. Solved again, as before.
- `passes`: `CompiledLP.farkasCheck` certifies the ray and `reducedClaimIsWithinRounding` does not refuse it; for
  "unbounded" `rayCheck` at the dual feasibility tolerance, from a point within the checker's 1e-6 and the engine's
  relative rule. These are the functions and tolerances that the second solve's own claim gets. Solved again, but a
  second solve that ends `noSolution` no longer takes the claim away: it is the answer, with a warning.
- `proves`: beyond that, nothing within the tolerances contradicts it. Not solved again.
  "infeasible": the certificate still holds with every side and bound moved out by as much as an optimal answer may miss
  them (10 times the feasibility tolerance or the checker's 1e-6, of the largest of 1, the bound and the terms at the
  run's point), and leaves out nothing but rounding.
  "unbounded": a ray with no tolerance (`wholeRay(near:)`, `hasRayWithNoTolerance`), and a fall of more than 1e-6 of the
  costs and entries along it.

So the check that skips the second solve is STRICTER than the engine's own, never weaker. Why the brief's literal check is
not enough is candidate 1 above.

Where presolve recorded a column that improves forever and that column's ray is not proved, the run's own ray is tried
and is the answer's where it is proved (88, 71 and 95 of 758 claims of the family "decimals" were still solved again
without this; 6, 4 and 6 are).

`unlessItFallsForEver` (item 115) is kept and every claim still goes through it. It acts on "optimal" only. A claim that is
proved or that stands is never "optimal", and no solve that ended "optimal" ends otherwise on any family measured: it
sees the same answers as before.

No new mathematics; no Lean file. The comments cite `moved_certificate_proves` (SideRounding.lean) and `the_fall_is_at_most`
(FallBound.lean), both found by grep.

## Numbers

Base against kit, answer by answer, 237,206 solves of the kit, 100,916 answers "optimal": none moved. Second solves:

| family, seeds | dual | primal | interior |
|---|---|---|---|
| the finding's random models, 0-600 | 81 -> 0 | 81 -> 0 | 81 -> 0 |
| random, 600-3600 | 420 -> 0 | 420 -> 0 | 420 -> 0 |
| plants, 500 seeds (interior 200) | 1000 -> 0 | 1000 -> 0 | 400 -> 0 |
| merged scales (2 models) | 2 -> 2 | 2 -> 2 | 2 -> 2 |
| typed in decimals, 0-3000 | 2273 -> 12 | 2273 -> 10 | 2273 -> 12 |
| gap, 0-10000 | 706 -> 329 | 706 -> 325 | 709 -> 331 |
| nearly parallel, 0-20000 | 3019 -> 1793 | 3029 -> 1747 | 2995 -> 1787 |
| handed on, 3200 | 67 -> 19 | 65 -> 17 | 66 -> 18 |

The second solves that remain are of claims that hold within a tolerance only.

Statuses that did change: 24 of 237,206 solves, none from "optimal". All checked in exact rational arithmetic on the numbers
as stored (authors/scratch/exact.py; logs exact-12.log, exact-thin.log):

- Interior, nearly parallel rows, "infeasible" to "unbounded" (5130, 11599, 14481, 19303, 19915): all five models are
  unbounded as stored. The old answer was wrong, the new one is right. (On 11599 both simplex methods still say
  "infeasible", with the word that it is not proved, before and after: older, not touched.)
- Interior, numerical failure to "infeasible" (12701: no point even with the sides out by 1e-6) and to "unbounded"
  (18897: unbounded as stored). Right.
- Interior, `noSolution` to "infeasible" by a claim that stands (4445, 15347, 15704, 16886, 19695): none has a point as
  stored. 16886 and 19695 have none with the sides out by 1e-6 either. 4445, 15347 and 15704 have an optimum once the sides
  are moved by 1e-7, and on 15347 both simplex methods say "optimal": the answer's warning says that the claim is not shown to
  hold beyond the tolerances.
- "Thin" models, `noSolution` or numerical failure to "unbounded" (12 solves of 11 models): 3 are unbounded as stored, the other
  8 miss a point by at most 4e-12 and are unbounded once the sides are moved by 1e-7.

Time, debug build, best and median of 8 alternating rounds, one program at a time, load average 9.52 at the start and 4.33
at the end (logs/timing8; the first three rounds, logs/timing, spread by a factor of two and are not used):

| | dual | primal | interior |
|---|---|---|---|
| random models, 600 solves, median | 0.181 -> 0.171 s | 0.147 -> 0.140 s | 0.371 -> 0.228 s |
| plants, 300 solves, median | 1.170 -> 0.812 s | 0.989 -> 0.721 s | 3.115 -> 1.714 s |

What the check costs (cost-base.log, cost-kit.log, load 2.6): 0.4 to 0.6 ms at 463 entries, 1.2 to 1.8 ms at 1,854, 3.6 to
6.1 ms at 6,925, that is 0.3 to 5 % of the one solve; the solve goes from 2.396 to 1.211 s on the largest (123 x 290, dual).
Where a claim only passes, the check is paid beside the second solve.

## Tests

Red to green: `ReviewPRE18MappedCertificateFindingTests/aMappedCertificateThatPassesIsNotSolvedAgain`.

### Green before and red with the kit (12). None is edited; each has a twin that is green.

They expect the second solve, its warning or its counters on models that are proved now.

| test | why | twin |
|---|---|---|
| PresolveCertificateTests/anInfeasibleReducedProblemIsCertifiedOnTheOriginal | wants the warning once and the ray of the solve without presolve | anInfeasiblePlantIsCertifiedByItsMappedRay(_:) |
| PresolveCertificateTests/anUnboundedReducedProblemIsCertifiedOnTheOriginal | the same | anUnboundedPlantIsCertifiedByItsMappedRay(_:) |
| ReviewPRE18SimplexConfirmationTests/theDefaultSolveAgreesWithTheSolveWithoutPresolve | wants 162 second solves; there are 0 | theFindingsRandomModelsKeepTheirAnswersWithoutASecondSolve |
| ReviewPRE18SimplexConfirmationTests/theSecondSolveAndItsCaller(_:) | wants the warning | aProvedClaimIsOneSolveForItsCaller(_:), aThinFallStillGetsTheSecondSolve(_:) |
| ReviewPRE18SimplexGapTests/theCertificateSolveKeepsTheDeadline(_:) | wants `noSolution(.timeLimit)`, the very loss of the finding | aProvedClaimIsNotLostToATimeLimit(_:) |
| ReviewDEF00GroupConfirmationTests/theSolveWithoutPresolveReportsAnEventOnce | wants the warning | anEventIsReportedOnceWithAndWithoutASecondSolve(_:) |
| InteriorPointPresolveCertificateTests/theInteriorPointCertifiesOnTheOriginal | wants the warning on 40 plants | thePlantsAreCertifiedByTheirMappedRays |
| UnboundedByAToleranceRayFamiliesTests/modelsTypedInDecimalsAreProvedUnbounded(_:_:) | pins 274 and 286 whole rays, 3,826 and 3,134 iterations; now 374 and 375, 3,187 and 2,201 | modelsTypedInDecimalsAreProvedUnboundedInOneSolve(_:) |
| UnboundedByAToleranceRayFamiliesTests/largerModelsTypedInDecimalsAreProvedUnboundedToo(_:_:) | wants at most 3 whole rays; now 6 | largerModelsTypedInDecimalsAreProvedUnboundedInOneSolve(_:) |
| UnboundedByAToleranceRayFamiliesTests/noUnboundedAnswerIsWithoutAProofAndWithoutAWord(_:_:) | pins how the primal claims are proved, [40, 14, 1]; now [42, 13, 0] | theNearlyParallelModelsKeepTheirAnswersAndProofs(_:) |
| LeftOutColumnsFamiliesTests/noModelThatTheStepReachesIsCalledInfeasible(_:) | pins how often a later step runs, [13, 25, 6]; now [13, 24, 6] (908) | the same twin |
| UnboundedPointFamiliesTests/theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone(_:_:) | pins the same, [7, 9, 0, 3, 16] and [.., 15]; now [6, 9, 0, 3, 15] (17846, 9557) | the test of the same name in MappedCertificateFamiliesTests |

For the last five the default solves were compared one by one with S/base (5,124 solves, steps-base.log and steps-kit.log):
no status and no objective moved, no claim lost its proof, and 9557 (dual), which said that it was not proved, is.

### Turned green without being repaired (2), and kept alive

`ReviewPRE18WarmStartWarningFindingTests/aWarmStartThatDoesNotFitIsWarnedOnce` and
`ReviewPRE18InteriorPointWarningsFindingTests/theSecondSolvesRecordHoldsEachWarningOnce` are green only because their models are
solved once now. The defects are open wherever a second solve is still made. Two more findings stay red but can no longer reach
the second solve on their own models. Four bare failing tests hold the four on a model that is still solved again, red on purpose:

- MappedCertificateOpenFindingTests/aWarmStartThatDoesNotFitIsWarnedOnceInASecondSolve(_:) (low)
- MappedCertificateOpenFindingTests/aStopInTheSetUpOfASecondSolveKeepsTheEventsOfTheFirst (low)
- InteriorPointMappedCertificateOpenFindingTests/aSecondSolveKeepsTheTimeLimitOfTheFirst (medium): the interior point's second
  solve starts a time limit of its own; measured, an answer after 1.13 s under a limit of 1 s
- InteriorPointMappedCertificateOpenFindingTests/aSecondSolvesRecordHoldsEachWarningOnce (low)

## What must not move

| run | before | with the kit | new red | gone |
|---|---|---|---|---|
| whole simplex target, 1,058 tests, 253.5 s | 93 red | 99 | the six above, two open-finding twins | the finding; aWarmStartThatDoesNotFitIsWarnedOnce |
| the brief's filter on core, interior point, integration | 15 | 17 | theInteriorPointCertifiesOnTheOriginal, two open-finding twins | theSecondSolvesRecordHoldsEachWarningOnce |
| search target, 62 related tests | in the list of before | 15 red | the five above | - |
| 924 further tests (interior point, optimizer, integration, CP-SAT, search) | in the lists of before | 194 red | none beyond the names above | not compared |

Logs: whole-Simplex.log, filter-before.log, filter-after.log, bb-after.log, wide-after.log, each with a -names.txt.

## PROOF

1. The finding's test: red on S/base (red-before.log), green on the kit (green-after-3.log).
2. The two sources as S/base has them, the kit's tests kept, one extra build (build-proof.log, proof-base.log,
   proof-base-names.txt). A stub of 15 lines gave the three names that the tests use and the base sources lack
   (authors/scratch/proof/ProofStub.swift, `.fails` for every claim; nothing in the sources calls it; removed). Red there and not
   on the kit: the finding's test and 17 of the repair's tests, by name in proof-base-names.txt. The sources were put
   back; `cmp` of all five files against the kit: the same.
   Three tests stay green there: `aCertificateWithinTheTolerancesTakesNoOptimum` (both targets) and
   `aStoppedSecondSolveWithAPointKeepsItsAnswer`. They guard against the opposite error, a repair that trusts too much. Shown
   by a mutant compiled apart in which every claim that passes is the answer (answers/mut-*.log against fin-*.log): both
   merged-scale models and "wholly 29", which are those tests' models, go from "optimal" to "infeasible" with all three
   engines, and of 6,000 nearly parallel models 9, 14 and 14 optima do. The tests themselves were not run on the mutant.
3. Nothing else moved: the table above.
4. No high finding of my own is left that I know of.
5. The seeded tests stay: 600 random models x 2 methods, 500 + 500 plants x 2 methods, 100 + 100 in the interior point, 1,500 + 42
   nearly parallel models, 1,000 + 20 typed in decimals.

## ONE LINE OF THE KIT HAS NOT RUN GREEN IN A BUILD

In MappedCertificateFamiliesTests/theNearlyParallelModelsKeepTheirAnswersAndProofs(_:) I had pinned 133 second solves, from a
log reader of mine that lost a status with spaces in it. On build 5 the test was red on that line alone and printed "twice -> 134"
for both methods. The literal is 134 now, compiled in the proof build, where the test is red as it should be. My builds were
used up: please ask this test by name.

## Not checked

- The whole search target, and the whole core, CP-SAT, interior-point and other targets: filters only, as the brief says.
- Release builds. Models beyond 291 columns with a claim: a debug probe at 500 x 1100 was stopped after three minutes in the
  base program, before it had an answer.
- MIPLIB models. The merged corpora were not run for this repair.
- The margin of "infeasible" is taken at the point where the run ended. That no optimum lies farther out, where the rule allows
  larger misses, is measured (0 of 100,916) and not proved.

## Decisions taken alone

1. A stricter check than the engine's own before the second solve is skipped, against the brief's words, because the literal
   check moves right optima.
2. A claim that passes stands where the second solve ends `noSolution`, by any stop. So the three models above that hold an
   optimum within the tolerances answer "infeasible" with a warning when they are stopped in the second solve, and "optimal" when
   they are not. That is what the brief's second sentence asks; it is pinned in
   `anInfeasibleThatPassesStandsWhereTheSecondSolveIsStopped`.
3. A second solve stopped with a point in hand (`feasible(stoppedBy:)`) keeps its answer, also over an "unbounded" that
   passes. A numerical failure of the second solve stays the answer too.
4. The answer of a claim that stands counts the iterations of both runs, with one new warning
   (`mappedClaimStandsWarning`). The text of `certificateSolveWarning` changed after the words that tests look for.

## For the specification and one comment

§7.5 says that the problem is solved again whenever a rule beyond v0.1 fired and the reduced problem ended with a claim. It is now:
where the mapped claim is not proved on the problem as given beyond the tolerances. The comment in
`Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift`, lines 65-67 ("would send every such problem to that second
solve"), is dated by this; I may not change that file.

## State of the package folder

Sources and tests are the kit's, byte for byte. `.build` is from the proof run, so the next build compiles the two sources again.
Builds used: 5 and the proof run; build 2 failed on a wrong case name in a test of mine (`InteriorPoint.Crossover.full`).
