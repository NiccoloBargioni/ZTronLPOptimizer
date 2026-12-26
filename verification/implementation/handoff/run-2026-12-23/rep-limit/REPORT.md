# rep-limit, piece 1 (model: claude-opus-5-6), 2026-12-24

## Cause (model 294, moved, 5 decades)
The engine and the measure an answer holds by (`ownViolation`) allow a row 1e-7 * max(1, sum of |terms|); the checker allows 1e-6 * max(1, |side|).
Row 2 has terms of 31.8 and a side of 0.0999: a miss of 1.049e-6 is within 3.3e-6 of the first and beyond 1e-6 of the second. In exact arithmetic
the model has no point; every side has to move out by 0.01856 of the checker's allowance (1.86e-8) before one exists. HiGHS 1.16.1: Infeasible, with
presolve and without (its last point misses the same 1.049e-6).

## Repair
`Simplex.withinTheCheck` (after `certifiedAfterPostsolve` at both of its call sites): an optimal answer beyond the checker's limit is solved again
without scaling from its basis; where that run ends in a Farkas certificate, `shareThatUndoes` says how far the sides must move before it proves
nothing (`moved_certificate_value`, `moved_certificate_proves` in verification/lean/SideRounding.lean), and the next run has them moved by twice that
(294: 0.0371 of the limit; objective -2.522445013765137, exact optimum of the moved rows -2.522445013765135). Taken only if nearer and worth as much,
or if a floor from the duals with nothing left out (`CompiledLP.dualBound(y:near:missing:)`) shows that the first value is out of reach.

## The two limits, measured (constants file)
- `checkedRuns = 4`: with 3 the four configurations of parallel 944 stay beyond the limit (1.93), with 4 they are at 0.9 (logs/variants.log, lp-three.txt).
- `checkedRunIterations = 500`: with 50...500 by rows (the rule of the pass at tighter tolerances) 23 of the 1,203 answers beyond the limit stay farther
  out, 5 of them beyond the limit (lp-long.txt against lp-after2.txt); the runs then take 0.18 of the iterations.

## Tests
- `ZTronLPSimplexTests/WithinTheCheckTests.swift` (10 tests with cases), `ZTronLPBranchAndBoundTests/WithinTheCheckFamiliesTests.swift` (3,200 + 1,500 models).
- Findings, bare and red on purpose: `ZTronLPSimplexTests/WithinTheCheckFindingTests.swift` (holdsByTheCheck, medium),
  `ZTronLPBranchAndBoundTests/WithinTheCheckFamiliesFindingTests.swift` (five models without a point within the limit called optimal; the primal simplex on
  model 399), `ZTronLPInteriorPointTests/WithinTheCheckFindingTests.swift` (the interior point on model 294).
- `theMaximisedTwinHasTheSameAnswer` was wrong when build 5 was made (it negated `c`, which the compiled problem holds in the minimization form): corrected
  after that build and run green by a standalone runner (logs/green-final.log).

## Builds
1 (base lists), 2 (stopped on a line of a test file of mine after 12 s), 3, 4 (the same after 20 s), 5 (final code); then the proof build. Beside them, each inside
the lock: standalone `swiftc` compiles of probes, of the simplex module (variants of the two limits; the final text) and of my test files.

## Two existing tests re-read (both green before, red after the repair, because an answer got better)
- `SearchRepair6Tests/aModelThatLostItsPointAnswersAsWithoutTheOption`, case edge cycle 51, primal: pin -15.7 -> -15.9. In exact arithmetic no point holds
  the model; -15.9 is the best value of a point the checker accepts (64 sets enumerated); HiGHS -15.9 with presolve and without (Infeasible at 1e-9).
- `RoundingFloorWarningTests/afterAPresolveThatReducesTheWarningIsMeasuredOnTheProblemAsGiven`, case dual: the answer missed `balance` by 1e-3 (1,000
  limits) and now misses `tie` by 1.8e-15: the warning the test reads is not there. The solve is now asked at a tolerance of 1e-6, where the step leaves
  the answer alone; every expectation is as it was.
- Both edits came after build 5; green on the final sources by the standalone runner (logs/runners.log, runners3.log).

## The edge-cycle family of TRE-02 (because of the moved pin)
1,400 models x 2 methods x 4 option sets x 2 searches = 22,400 searches, base and final, each point judged in fractions (scratch/edge/judge.py,
logs/edge-judge.txt): 22,319 the same; 81 moved: 64 to a lower value, 13 from a failure to a point, 4 from feasible to optimal at the same value; no point
lost, no value higher, no point the checker refuses. All 25 new `.optimal` are at the best value of a point the checker accepts.

## Final measurement (final text, logs/lp-final.txt, lp-compare-final.txt, search-final.txt, search-final2.txt, netlib-final.txt)
- 32,790 LP solves (9,195 models, 16 families): optimal 27,419 -> 27,419; status changed 0; larger miss 0; 31,587 the same bit for bit, iterations included.
  1,203 were beyond the limit: 255 are nearer, 149 of them within it; 948 are as they were.
- Exact judge (logs/changed-final.txt): 117 changed answers on models with an exact optimum; 91 as near to it or nearer, 26 farther by at most 9.7e-7 relative.
- Search on the 1,500 models: 13, 175, 766, 883, 927, 944 failure -> optimal; 42 feasible 2498 -> optimal -4985.0000043; nothing else. 826 and 1272 read the
  clock: run to the end they take 8,583 and 1,905 nodes with either binary (logs/clock.log).
- netlib, 13 files x 4: 52 lines the same, iterations included.
- CPU time (logs/cost.log): 6,400 edge searches 34.6 s base, 34.3 s final; 4,400 LP solves with no answer beyond the limit 7.9 s and 7.9 s. The 1,203 beyond the limit: iterations 14,645 ->
  147,963, 1.6 -> 14 ms a solve.

## Lint
Scripts/lint.sh on the final text names no file of this kit (logs/lint.log; its other lines stand in logs/lint-base.log too).

## Not checked
The whole lists of the other targets (pins like the two above can move there); no release build; no mutant of `mayReplace` on the final text; the final tree
was not built as a whole by `swift build` after the edits that followed build 5; the healthy family was not judged in exact arithmetic.
