# Repair of findings 1 to 4 of the review of DEF-04.9 (rep-def04b) — claude-opus-5-6

2026-12-23, 12:19 to about 14:00 UTC. All four review findings are green. Three new findings are left red, one of them high.

## For the owner, first
1. **New, high, in the default search, not repaired (it belongs in `TreeSearch.swift`, which this run may not touch).** The tree has
   the same absolute tolerance at a guard of its own: a node point with whole integer columns becomes the incumbent by
   `IncumbentRule.admits` alone, and one refused again after the node's whole solve ends the search as a numerical failure. 4 of
   1,000 random mixed models over many decades end so (50 and 782 at the root with both engines, 136 with the dual and 489 with the
   primal at a node); HiGHS solves all four. In 50 and 782 the refused point is one the checker of §13.4 accepts by far, in fractions
   (`S/logs/leaf-exact.log`): 2.5e-7 on a side of 33,448, where `admits` allows 1.8e-7 and the checker 0.033; 6.7e-5 on a side of
   7,708,348 (1.7e-5 and 7.7). The points of 136 and 489 were not judged. The failure itself is known (§13.17 item 48, with cuts, left for the sweep; the rest of 75 (c), the open test
   `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure`, where the refused leaf is a wrong assignment). New is that in 50 and 782 the refused point is
   the optimum itself and one the checker accepts, in the default search. The way that follows from the decision of this repair: before
   the tree gives up, take the point the final check accepts. Its price: a wrong assignment that misses a row by less than 1e-6 of its
   side (the models of 75 (c)) would become an answer too, an optimum within the tolerances and not the exact one. Not tried. By its
   numbers item 48's seed 7020 (misses up to 6.1e-7) would be settled by the same step; not tried either.
   Test: `aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch` (red).
2. **The rule in the code is wider than the letter of row DEF-04.9** (the session's decision). The specification's text is not edited.
3. **Two confirmations of the review are red by design** and left unedited: `theToleranceIsTheRulesOnTheProblemAsGiven`,
   `aRowThePresolveFreedIsCheckedAsGiven`. They pin the edge the decision moved. Corrected twins are in `FinalCheckAcceptanceTests`.
4. **The reported objective stays a plain sum** (medium, new). With costs of 1e10 and more that cancel it is further from its own
   point's objective than the checker accepts (1.07e-6 at 1e10, 4.9e-6 at 1e12, limit 1e-6). Reporting `FinalCheck.objective(of:at:)`
   would end that. Test: `theReportedObjectiveIsOneTheCheckerAccepts` (red).
5. **`presolve: .reduce` has an older guard in front of the check** (medium, new): `admits` alone on the expanded point of a pure LP. It
   refuses 16 of 2,000 LPs, 14 of them accepted by the checker. Test: `aPureLPSearchedReducedIsNotRefusedByTheOlderGuard` (red).
6. `S/lean/FinalCheckAcceptance.lean` has to be copied to `verification/lean/`: the code cites it there.

## Mathematics (before the code)
`S/lean/FinalCheckAcceptance.lean`, compiled clean with the 4.36.0 binary, axioms propext, Classical.choice, Quot.sound
(`S/logs/lean-acceptance.log`). P1 the margin of a row, ((t+1)·2⁻⁵²)²·Σ|a_ij·x_j|, is at least 4/3 of what the compensated
activity can be wrong by (t ≤ 2²⁵ entries): `margin_covers_the_sum`. P2 a side accepted in doubles at 0.999999e-6 is one the checker
accepts: `accepted_lower/upper`, `accepted_column_lower/upper`. P3 the price: a side the checker accepts with two margins and 2 ppm
of its limit to spare is accepted: `room_is_enough_lower/upper`. P4 a plain sum and the compensated one are at most
(n+4)·2⁻⁵³·size apart: `plain_sum_is_never_refused`. Refuted, with numbers: 1e-6 itself in doubles, the plain sum as a row's measure,
the compensated sum without a margin. A first margin (the row's rounding floor, 4·ulp(size)) was dropped before any code: with terms
of 1e12 it is 1e-3 and would have refused healthy points.
The rounding bound of a plain sum (Higham, §3.1 and §4.2, u = 2⁻⁵³) in exact rational arithmetic on the review's M = 1e7, 1e9, 1e12
and on 60,000 cancelling sums: `S/logs/exact-objective.log` (largest share of γ_(n+1): 0.875).

## REP-accept: findings 1, 2, 3 repaired
Red to green: `aPureLPThatTheEngineAloneSolvesIsNotAFailureOfTheSearch`, `aCandidateTheProblemAsGivenDoesNotAdmitDoesNotEndTheSearch`,
`anObjectiveWhoseTermsCancelIsNotAFailure(_:)`. Files: `Sources/ZTronLPBranchAndBound/FinalCheck.swift`, `Constants.swift`
(`finalCheckAcceptance`, `finalCheckObjectiveUnits`); doc only in `BranchAndBound.swift` (`finalChecks`) and
`Sources/ZTronLPOptimizer/Portfolio.swift`.
The point passes when `admits` admits it **or** the checker's rule does; the objective when it is within 1e-9·max(1,|v|) **or** the
rounding of a plain sum. The two tests by name: healthy `aHealthyAnswerIsNotRefused`; defect `aWrongPointAndAWrongObjectiveAreStillCaught`.
`theAcceptanceIsNeverWiderThanTheCheckers`: 6,000 edge cases against exact arithmetic. `aWrongPointOfARealEngineIsNotReturned` stays green.
What the first half still lets through and the checker can reject (not changed, now said in the doc comment): `admits` allows
2.2e-12 of the size of a row's terms, 0.02 beside terms of 1e10.

### Refused answers, before and after (verdicts: the checker's own `evaluate`, in fractions)
| set | engine | answers | refused before | checker accepts / rejects | refused, acceptance alone | refused, final |
|---|---|---|---|---|---|---|
| lpwide 2,000 | Simplex(.primal) | 1,999 | 32 | 31 / 1 | 1 | 0 (1 solved whole) |
| lpwide 2,000 | Simplex(.dual) | 1,999 | 50 | 48 / 2 | 2 | 0 (2 solved whole) |
| lpwide 1,000 | InteriorPoint() | 999 | 14 | 14 / 0 | 0 | 0 |
| third 2,000 | Simplex(.primal) | 2,000 | 0 | | 0 | 0 |
| third 2,000 | Simplex(.dual) | 2,000 | 14 | 14 / 0 | 0 | 0 |
| 300 small MILPs | both | 600 | 0 | | | 0 |
| mipwide 1,000 | both | 1,988 | 2 (one pure LP) | 2 / 0 | | 0 |

The three the checker rejects are the root points of 1628 (both engines, 1.56 of its limit) and 1482 (dual, 52.9): still refused
by the check; the answer is now the engine's whole solve. The checker accepts every returned answer.
**Answers returned that `admits` alone would refuse:** 107 of 8,997 on the sets, 0 of 600 on the small MILPs. The largest violation among
them is 7.5e-7 of its side (0.75 of the checker's limit, model 1653).
**Are they optima?** The check does not see that, so it was asked apart, in fractions (`S/logs/interval-new.log`, `interval-all.log`): each of the
107, and each of the 4,997 LP answers of the set, lies between the exact optimum and the optimum with every side relaxed by the
checker's tolerance. (248 of the 1,999 LPs with an answer have no exact point: their equality sides are rounded; the first of the relaxations
1e-17 to 1e-15 that has one stands for it.) HiGHS is no reference here: it calls 3 of the newly returned LPs infeasible for that reason, and
on `third`, built on the tolerance's edge, it lands on other optima in both directions (`S/logs/reference-highs.log`).
**Time of the check per answer** (debug build, loaded machine): median 10.5 to 11.9 µs before, 11.3 to 12.8 after; 95 % under 25 µs in both.
A pure LP is now measured twice (once before a whole solve is considered).

## REP-root: reproduces, repaired
Red to green: `FinalCheckRootTests.aRefusedRootPointIsSolvedOnceMoreWhole` (red in `S/logs/root-red.log`: all three models end "the returned
point failed its final check"; a premise line of mine was wrong in that run as well, computed on the problem as given and not on the
presolve's copy, and is corrected). One block of 17 lines of code in the pure-LP path of `BranchAndBound.swift`, one warning text, `lpIterations` with the second solve's. HiGHS gives the same optima
(1482: 172.20079223; 1628: -6264.3939203).
Healthy: also `aWholeSolveThatFindsNoPointIsTheAnswer`. An "infeasible" of the whole solve is taken as the answer, as the tree takes it for a node;
without that, 14 of 2,400 solves of LPs built to miss a side by 5e-7 to 1e-4 ended as numerical failures while the engine alone
proves them infeasible with a certificate; now 0 (`probe-narrow-accept.log`, `-final.log`; the failure before was seen with the probe on
the test's own model, the test itself was written with the repair). Defect still caught: `aWholeSolveThatIsNoBetterLeavesTheFailure` (11 records).
Once and only after a refused point: `theWholeSolveIsOneAndOnlyAfterARefusedPoint`.

## REP-readme: finding 4 repaired
Red to green: `theReadmeNamesTheFinalCheckAmongTheNumericalFailures`. `PKG/README.md`, the row `BranchAndBound`; the kits do not hold it.
Diff against `R/README.md`: `S/logs/readme.diff`:
"… its iteration cap, ~~or~~ a node LP that fails three times**, or an answer that the final check refuses (its point misses a bound or a
row of the model as given by more than the tolerances, or its objective is not the point's)** ends the solve …".

## The two older tests, and the portfolio
- `aPointTheProblemAsGivenDoesNotAdmitIsRefused`: green again. The nudged point is 9e-7 over a side of 10, within the checker's 1e-5, so the
  inner run returns it as its premise asks; the search for a point still refuses it by its own `admits`.
- `theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy`: still red, rightly. Its engine answers x = 1.6 where 2x <= 3: 0.2 outside, no
  answer under any rule. The test wants that point returned; it needs a twin with a point inside the tolerance (not in the brief, not written).
- `Portfolio` uses the same function: a winner within the checker's rule is returned now, a relaxation's point within 1e-6 of
  whole numbers among them. Its five tests are green; the stub's infeasible point still loses.

## Pins re-read, twins written
- `FinalCheckTests.theObjectiveIsSummedWithItsRoundingKept`: reported 0 for 1 on costs 1e16, 1, -1e16 was refused, is accepted (rounding explains
  15.5); old value kept in the comment; 17 and -15 added, refused.
- Twins: `theToleranceIsTheCheckersOnTheProblemAsGiven`, `aRowThePresolveFreedIsCheckedAsGivenByTheCheckersRule`.

## Names, after against before (`S/logs/*-names-*.txt`)
`ZTronLPBranchAndBoundTests` (the brief's filter): 137 tests, 23 red; now 154 tests, 22 red. Gone 6: the four findings,
`aPointTheProblemAsGivenDoesNotAdmitIsRefused` (above), `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers` (a clock: six searches under 30 s;
alone 1 s, green twice). New 5: the two confirmations by design, the three new findings.
`ZTronLPOptimizerTests`: 91 tests, 11 red; now 9 red. Gone 2: `ordinaryIntegerBoundsAreUnaffected`, `anOptimalPointStaysInsideLargeIntegerBounds`: a race
in `Automatic` between branch and bound and CP-SAT, which stops within its gap; alone on this tree they fail 3 and 7 of 8 runs. Not mine.
Lint: the same output as before my work (`lint-before.log`, `lint-after.log`).

## Kits
`REP-accept` was built and tested on a tree without the root block (`build-3-accept-only.log`, `accept-2.log`); two comments were completed after that run.
The whole targets ran on build 5; build 6 differs from it by two comments in `FinalCheckRootTests.swift`, and the final check's suites ran again on it (`final.log`).
`REP-root` and `REP-readme` hold the same files (the README is in no kit). `REP-final` holds all. Changed or new: 4 sources, 4 test files.

## Not checked
A release build. The merge with the other copies' `BranchAndBound.swift` and `Portfolio.swift`. The rest of the branch and bound target outside the
brief's filter. Cancellation or a memory limit during the whole solve. No mutation run of the new tests.

## Evidence
Scripts in `S/authors/scratch/`: `probe.swift` (+`probe.sh`, `measure.sh`) writes the models and points, `exact.py` judges them with the checker's `evaluate`,
`interval.py` brackets the optima in fractions, `reference.py` runs HiGHS, `leaf.py` the refused rows of finding 1 above.
