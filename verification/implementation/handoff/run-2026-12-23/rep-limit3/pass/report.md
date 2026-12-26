# rep-limit3: no "infeasible" from a certificate that leans on a bound the column does not have (claude-opus-5-6)

Finished 07:50 UTC, 2026-12-25. Kit: `S/kits/REP-3b` (8 files; REP-3 has the same three sources and is superseded).
S = /private/tmp/claude-501/s/149215044765/scratchpad/rep-limit3

## What is repaired

- `Simplex.pastTheCertificate` (new file `Sources/ZTronLPSimplex/Simplex+LeftOutColumns.swift`, called at both ends of
  `Simplex.solve`, after `withinTheCheck`). An "infeasible" whose certificate leaves out a multiplier of more than 1e-12 of its
  own terms (`leavesOutAColumn`), and that is no proof with the bounds that the rows show, is gone on from: ONE run of the dual
  method from the basis of the claim, feasibility tolerances and smallest pivot 1e-9, at most 500 iterations, the same deadline.
- What the run ends at is taken only
  - "optimal" or "unbounded" where its basis holds with no tolerance (`holdsWithNoTolerance`: factors of its own, basic values
    and duals corrected in twice the working precision, `corrected`), a ray only as whole numbers (`wholeRay`);
  - "infeasible" where the run's certificate leaves out nothing but rounding (the ray of the answer is then that one).
  Otherwise the answer is as it was, with a warning that it is not proved. No status becomes a failure, by construction.
- Five constants in `Constants.swift`: `leftOutShare`, `pastCertificateTolerance`, `mostCorrections`, `correctionFloor`,
  `correctionRounding`. `Simplex.swift`: the two calls. `Sources/ZTronLPCore` untouched.

## Measured and rejected (32,790 LP solves of the families, and the 1,600 of the near multiples)

- Claims: 4,931 "infeasible"; 610 are no proof with nothing left out, all in the nearly parallel family. 458 of them leave
  out no more than 1e-14 of the terms, 150 more than 1e-12. Exact: 492 infeasible, 102 optimal, 16 unbounded.
- Way 1 of the brief (the other method once): 606 of 610 "infeasible" again; 4 "optimal": 399 twice, 1.4e-6 off, and 1120 twice,
  which has no point. Reaches none of the three models of the finding test.
- One dual run at the default tolerances: 18 right; 252, 342, 1120, 1018, 1476 "optimal" without a point; 1205 is 9.5 % off.
- Zero costs first, then the true ones, at 1e-9: the same models as one run at 1e-9 (chosen).
- Taking a point that holds every row to 4 units in the last place of its terms: right on the 1,500, but on 20,000 further models
  16 of 510 answers "optimal" without a point, 2 "optimal" where unbounded, 2 with an objective 1.3e-6 off.
- The first version of the check with no tolerance refused 185 of 2,000 healthy bases (a solution that is a double never stopped
  being corrected): found by `anOptimalBasisOfAHealthyModelHolds`, repaired before the kit (`S/logs/mine-1.log`).

## Numbers of the kit

- 32,790 solves: only the nearly parallel family has runs of the step: 150 of its 6,000 solves (claims before: 841 dual, 842
  primal, 850 and 851 without presolve). 50 answers become "optimal" (12 dual, 13 primal, the same without presolve), all right in
  exact arithmetic (to 1.5e-16); 74 keep "infeasible" with a better certificate; 26 stay as they were, "not proved". No "optimal"
  changed, no failure more or less. Iterations 850,179 -> 850,515 (all families), 9,036 -> 9,372 (this one).
- 20,000 further models of the family (seeds 1,500 to 21,499; 80,000 solves): 2,033 runs, 663 answers (581 optimal, 82 unbounded),
  all right in exact arithmetic (to 1.6e-14); iterations 868,870 -> 883,827.
- Models with a point that the default solve calls infeasible, of the 21,500 (exact arithmetic, `S/logs/whole.txt`): 493 -> 327;
  with a point nearer than 1e6: 89 -> 22.
- Reached of the 29: 56, 137, 164, 301, 660, 729, 1205, 1265, 1306, 1324, 1368, 1370; and 399 by the primal method.
- Not reached: 60, 146, 157, 176, 388, 474, 614, 730, 846, 923, 941, 1073, 1211, 1218, 1287, 1300, 1414. On thirteen the
  certificate leaves out less than 1e-12 of its terms (optima from 1.3e9 out); on 157, 614, 846, 1287 the run ends at nothing that
  holds.
- Where the answer stays "not proved" the claim is more often wrong than right: 252 of 366 solves have a point.
- Time: 80,000 solves took 40.3 s of CPU before and 46.7 s with the kit (60.8 s and 61.2 s in two busier runs of earlier
  versions of the check); whole lists at loads of 15 to 46: simplex 300 s -> 337 s, search filter 178 s -> 275 s.
- Near multiples: 75 dual (73 "no dual ray proves it", 2 "only pivots below"), 72 primal (69, 2, and 1 "no stable pivot"), 21
  interior point (16, 1, 1, and 3 "neither the scaled run nor …"): unchanged, the step looks at no failure.

## Findings met beside it (bare tests, red)

- `UnboundedAnswerPointFindingTests/anUnboundedAnswerHasAPointThatTheCheckerAccepts` (330, 756): "unbounded" at a point that
  misses the checker's limit 1.09 and 5.95 times; no point in exact arithmetic, HiGHS (presolve on and off) says infeasible.
  Critical by the letter of the rules (a wrong status in the default). My grade is medium: other points within the limit exist
  (from 0.82 and 0.92 of it), so the status is what the tolerance allows and the point given with it is what is wrong. It is red
  with the repair taken out too (`proof-run.log`), so the repair did not bring it.
- `LeftOutColumnsEnginesFindingTests/theSearchFindsTheOptimumThatTheSimplexFinds` (1205, 1368 infeasible, 660 a failure) and
  `theInteriorPointFindsTheOptimumThatTheSimplexFinds` (399, 1306, 1368): the same defect in the engines that do not go through
  `Simplex.solve`. Critical by the letter, medium by the session's grading of the 29. Red with the repair taken out too.

## A next piece, measured, not in the kit: `S/authors/unproven-claims.diff`

The same step after the failure "infeasibility was concluded, but no dual ray proves it", with "infeasible" taken by a whole proof
only. It needs a build, both pins read again and its own proof; the builds were used up. Measured with the module compiled apart
(`S/logs/ext-2.log`, `ext-judged.txt`, `ext-more-judged.txt`): 814 failures become answers, all right in exact arithmetic, no other
status moves; near multiples 75 -> 10 dual and 72 -> 11 primal; the 1,500: 14 -> 3 and 13 -> 2;
`aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered` would be answered by both methods.

## Proof

1. `thePrimalSimplexFindsTheOptimumOfModel399` red `S/logs/search-before.log`, green `search-after.log`;
   `aModelWithAPointIsNotCalledInfeasible` (all three) red `simplex-before.log`, green `simplex-after.log`; both `final-run.log`.
2. The two calls taken out (Simplex.swift of S/base; the new file and the constants have to stay for the tests to compile):
   `proof-build.log`, `proof-run.log`, `proof-run-names.txt`. Back, 8 files `cmp` equal to the kit, built again, `final-run.log`.
3. Lists: simplex 93 -> 93 names (the finding gone, one new finding), interior point 15 -> 15 the same, search filter 18 -> 17 (the
   finding gone), netlib 0 -> 0. `oneFewer()` ran in the simplex list of before only: it was in the build handed over and is in no
   source file.
4. None known.
5. `LeftOutColumnsFamiliesTests/noModelThatTheStepReachesIsCalledInfeasible` (1,500 models, both methods).

Lean: `S/lean/LeftOutColumns.lean`, not compiled here.
