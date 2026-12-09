*Saved by the orchestrating session from the fix agent's hand-back.*

---

# STB-08 fix cycle: four findings repaired; cinca and shiftreg still red; the shiftreg test's reference looks wrong

Findings 1 to 3 are repaired, and every test gap in item 5 is closed and proven by a mutant. Two corpus tests stay red. cinca now fails for a different reason. shiftreg5-1 is red because the test's reference value is contradicted by an independent solver, not because the solver is wrong.

**Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb08-group/`. It holds `tests.patch`, `sources.patch`, `base/`, `records/` and an empty `lean/` (no new Lean was needed). The harness refused a REPORT.md file, so this message is the report.

**Patches:** both dry runs pass in the checkout (`patch -p1 -E --no-backup-if-mismatch --dry-run`, exit 0 each).

**Rules kept:** the checkout was not touched (no `swift`, no git write). I did not edit the spec, NOTES, STEPS or HANDOFF, and started no sub-agents.

**Drift:** while I worked, other cycles changed these files in the checkout:
- Simplex.swift and the four SimplexEngine*.swift files.
- 7 files in Tests/ZTronLPSimplexTests (StallRuleTests.swift added, BoundShiftFindingTests.swift removed).

None of them is mine, and none was touched in the scratch copy. I copied them into `base/` and the scratch copy before the final runs. So the final runs used the checkout's current tree plus this kit, and there was no drift when I cut the kit (`records/drift-1.txt`).

## Decisions for the owner

1. **The shiftreg5-1 test can't pass with a correct bound (STB-08.4).** The test expects a bound no higher than 520.2562364680399, which is MIPLIB's optimum with the integer columns.
   - GLPK 5.0, run on its own against the same file (same 31424 rows, 48736 columns, 157504 nonzeros), puts the LP relaxation's optimum at 520.839888. Its error report gives primal errors of 3e-14 and dual errors of 5.2e-8 (`records/shiftreg-glpk.txt`).
   - Our own duals prove a lower bound of 520.83988788 (via `dualBound`), with about 4.5e-9 of multipliers dropped on infinite sides (the known issue in §13.17 13(b)).
   - The relaxation's optimum can't exceed the integer optimum of the same problem, so the reference and the file disagree.
   - This also means the review's premise for shiftreg in finding 2 ("0.58 above the optimum") does not hold.
   - I added a green test, `theRelaxationOfShiftregHasABoundAboveTheReferenceOfTheRow`, and left the row's test as written. You need to decide which is right.
2. **The finding 2 and 3 repairs are the orchestrator's decisions** and still need your confirmation.
3. **Does the STB-08.3 test cover a `.noSolution` answer?** cinca's bad runs now return `.noSolution(timeLimit)`, and the test's `checkRecord` treats that answer's point (the stopped iterate) as an accepted point and asks for the §4.3 warning. §4.3 asks for the warning only on "a point that passes the relative rule".

## Finding 1: the `worstRow` test helper (repaired first)

| | |
|---|---|
| Red test | `MIPLIB2017StabilityTests.aPointThatHoldsEveryRowWithSlackPassesTheRecordCheck`, the reviewer's case: gt2 with every row moved inward by 1, solved by `Simplex(.dual)`, every row held strictly. Red in release at 7:39 (load 7.42), at :193: the record said 0.0 and the helper returned a negative excess (`records/finding1-red.txt`). |
| Repair | The helper now computes `excess = max(0, rl − activity, activity − ru)`, and its doc says so. |
| Green | Release at 7:46 (load 14.18, `records/finding1-green.txt`), and green in the final run. |

## Finding 2: an unchecked interior solution returned beside a stopped crossover

| | |
|---|---|
| Red test | New suite `ZTronLPInteriorPointTests.StoppedCrossoverAnswerTests`. `anInteriorSolutionBesideAStoppedCrossoverIsOptimalOnlyWithinItsGap` uses three assignment models whose cost sits in a column z with a wide bound (z ≥ −1e9; \|z\| ≤ 1e9; \|z\| ≤ 1e6), each cancelled at the iteration where it converges. Red in debug at 7:38 (load 4.56) with 3 issues at :87: each answer came back `.optimal` above its optimum (the first at 5.576 where the optimum is 2) (`records/finding2-red.txt`). |
| Healthy case | `anInteriorSolutionThatPassesTheCheckStaysOptimalBesideAStoppedCrossover` (assignments of 30, 45 and 60) is green before and after: 3 of 3 runs stop the crossover and stay `.optimal`, with the bound equal to the objective. |
| Repair | In the converged branch of `InteriorPoint.solve`, the interior solution is kept beside a crossover that did not end optimal only if `answerRejection` passes. Otherwise the answer comes from `answer(forCrossover:)` with `stoppedBound`, and a new warning is given: "…is not proven optimal on the problem as given: <reason>; it is not returned". The infeasible and violation branches keep their texts. |
| Green | Debug at 7:48 (load 13.0): 3 of 3 runs answer `.noSolution(.cancelled)` (`records/finding2-green.txt`). |
| Answers changed from `.optimal` to `.noSolution` | Only the three new models. Their gaps: 8.229 (6.6e-8 allowed), 0.1110 (1.03e-8 allowed), 0.00711 (1.0e-8 allowed). An instrumented run of the whole interior point target showed no existing test reached either changed branch (`records/finding2-first-run-after-repair-instrumented.txt`). |
| CheckedBoundTests+Gaps | Line 529 stays green and unchanged. Line 521 stays green, so its text did not change. |
| One correction to my own test | My first assertion was `run.primal == nil`. It failed on the first run after the repair: the stopped crossover's record carries the simplex's iterate as its point. It is now `run.objectiveValue == nil && !run.status.hasSolution`; that run is kept in the instrumented record above. |
| Finding 7 line | Added to `aStoppedRunClaimsNoBoundAboveTheOptimum`: the run must have been stopped by `timeLimit`, in the interior point or its crossover. It passes on every run. |
| shiftreg5-1 | The answer is unchanged, because the check passes: gap 2.48e-7, 5.24e-6 allowed (`records/shiftreg-check.txt`). It is still red; see owner decision 1. |

## Finding 3: the crossover's vertex was not measured before scaling

| | |
|---|---|
| Red test | `StoppedCrossoverAnswerTests.aCrossoverVertexHoldsOnTheProblemBeforeScaling`: one row scaled by 2^-20, planted excess 5e-5. Red in debug at 7:38, at :166 (excess 5e-5) (`records/finding3-red.txt`). The healthy case `aCrossoverVertexThatHoldsIsReturnedWithoutASecondRun` (scale 1) is green before and after. |
| Repair | `runCrossover` now measures an optimal vertex with `Simplex.unscaledViolation` on `reduced` when scaling is on. On a miss it gives the `unscaledWarning`, tells the sink, and calls `strategy.secondRun(…)`, so the §4.2 table chooses the answer. The warning is passed to `postsolvedWithRoundingFloorWarning`. The two statics become `package`, plus a doc line; nothing else changes in Simplex+UnscaledCheck.swift. |
| Green | Debug at 7:48: the planted vertex ends optimal at (−5e-5, 5e-10) after a 1-iteration second run, with the warning (`records/finding3-green.txt`). |
| What the second run did (`records/item3-second-run.txt`) | **osun:** the first run took 93 iterations and missed by 5.375e-5. The second took 1088 iterations and ended optimal, with rows at 4.8e-10. A fresh factorization judged the basis singular, so the answer comes from the updated factors and is flagged in a warning. **cinca, bad runs:** the first run took 112 or 342 iterations and missed by 73.2 to 92.2. The second ran into the 60 s deadline after 59373 to 61818 iterations, and the §4.2 table returns `.noSolution(timeLimit)`. |
| Placement | osun is green, so it moved unchanged into the main suite's `acceptedPointCases`. cinca stays in the finding suite, with its new numbers in the comment. |
| Lean | No new statement. Finding 3 calls the same functions on the same object as `Simplex.solveReduced` (`pre.reduced` in both callers, values in its space); that table is proved in UnscaledResolve.lean (b1, b2, b4, d3). Finding 2's fallback bound rests on DualBound.lean `weak_duality`. |

## The three instances, before and after, with load

| Instance | Before | After |
|---|---|---|
| neos-3135526-osun | Baseline 7:29 (load 5.7): optimal 0.0, row R1288 missed by 5.375e-5, floor 2.7e-20, 0.34 s, no warning. **Red.** | Final 8:15–8:19 (load 12.8 → 4.1): optimal 0.0, rows 4.82e-10 at R1490, floor 8.9e-16, bounds 2.2e-10, 0.89 s. Also green at 7:49 (load 14.3) and 8:03 (load 5.6). **Green.** |
| neos-3421095-cinca | Baseline 7:29 (load 5.7 → 70): 5 of 5 runs `.optimal` with rows missed by 49.4 to 98.6 and no warning. Tests-only state (load about 14): 1 of 5 runs bad. | Bad runs: `.noSolution(timeLimit)` after 60.0 s, the stopped iterate missing R1139 by 9870, no warning. Good runs: optimal 36590350, 1e-11 against a 4.7e-10 floor, 0.12 to 0.8 s. Bad on 2 of 5 at 7:49 (load 14.3), 1 of 6 at 8:03 (load 5.6), 2 of 5 in the final at 8:19 (load 4.1), and 2 of 2 with `VECLIB_MAXIMUM_THREADS=1`. **Red.** |
| shiftreg5-1 | Tests-only state (load about 14): optimal 520.8398881238337, bound the same, 33 iterations, 60.06 s. | Final 8:19 (load 4.1): optimal 520.8398881238338, bound the same, 60.02 s. **Red against 520.2562** (owner decision 1). |

## Finding 4: cinca determinism (measured, not repaired)

**The iterate (item 4a, release, 8:00):**
- Without the variable (load 10.5): 14 runs gave 14 different iterates bit for bit. All stalled at 37 iterations, with objectives from 32.18M to 33.20M (`records/item4-default-threads.txt`).
- With `VECLIB_MAXIMUM_THREADS=1` (load 9.4): the 14 runs were identical bit for bit (objective 33108861.3032454) (`records/item4-veclib1.txt`).

**One fixed matrix (item 4b):** cinca's normal-equations matrix A·Aᵀ + 1e-8·I (m = 1218, 12561 lower nonzeros), factored and solved 50 times.
- Without the variable: 50 different solutions, both when refactoring one solver and with a fresh solver each time, and none in common.
- With the variable at 1: one solution, the same both ways.
- So the run-to-run difference comes from the threads of Accelerate's sparse factorization.

**Demonstration test:** `MIPLIB2017StabilityTests.demonstration_theInteriorIterateOfCincaChangesFromRunToRunUnlessAccelerateRunsOnOneThread` runs the worker 4 times.
- Variable unset: it expects more than one iterate; it got 4 of 4 different at 8:08 and in the final run.
- Variable at 1: it expects exactly one; it got one at 8:09.
- Any other value is only printed.

The package does not set the variable. The cinca test stays in the finding suite.

## Test gaps (item 5) and mutants

`records/mutants.tsv` lists each mutant with its sha256 before, while mutated, and after restore; every restore matched.

| Gap | Test | Mutant and result |
|---|---|---|
| 5(a) | `MIPLIB2017Corpus.instance` gains `temporaryRoot:`. `theTemporaryDirectoryIsRemoved` gives each read its own root folder and expects it empty after a gt2 read and after a failed read. The failed read uses a zip whose only member, `notgzip.mps.gz`, is plain text. | **M1:** drop the `defer` and remove the directory only after a successful read. Killed at :67 (the failed read). |
| 5(b) | The row's test `ab67IsNotANumericalFailure` is unchanged. New test `ab67AnswersAnOptimumAtMostTheIntegerOptimum` requires `.optimal`, no stop reason, and objective ≤ −11186253442·(1 − 1e-9); measured −11552655490.99. | **M3:** `postsolved` turns every optimal answer into `.noSolution(iterationLimit)`. Killed by the new test at :118, :119 and :123; the row's test passes under it, which is the gap. |
| 5(c) | The finding 7 line (under finding 2). | No mutant (optional). |
| 5(d) | `aPointAboveTheFloorPassesByTheWarningNamingItsRow`: the `balance` model through `checkAcceptedPoint`, interior point, no presolve. It misses by 1e-3 against a 2^-10 floor and passes because the warning names the row. | **M2:** `&& false` in the `contains`. Killed at :198. |

## Wording (finding 9)

Both comments of the finding suite are corrected:
- **cinca:** the floors now read "3e-14 to 1.5e-11", and the comment carries the new numbers.
- **shiftreg:** the bound is the interior solution's objective returned beside a stopped crossover; the comment also gets the finding 7 sentence and this cycle's measurement.

## Item 7: `answerCheck`'s global primalScale

Reported only, with no test: the engine's `answerCheck` takes `primalScale` as the largest row-term magnitude across all rows, so a large row may widen the allowance for a small row's miss. Not measured.

## Files changed

**Sources:**
- `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`
- `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` (visibility and one doc line)

**Tests:**
- `Tests/ZTronLPInteriorPointTests/StoppedCrossoverAnswerTests.swift` (new)
- `Tests/ZTronLPIntegrationTests/MIPLIB2017Corpus.swift`
- `Tests/ZTronLPIntegrationTests/MIPLIB2017StabilityTests.swift`
- `Tests/ZTronLPIntegrationTests/MIPLIB2017StabilityFindingTests.swift`

## Final runs, in order (records/final-*.txt)

| Command | Result | Time and load |
|---|---|---|
| `swift test --filter ZTronLPInteriorPointTests` | 90 tests in 25 suites pass, 8 known issues | 18.2 s; 8:12, load 30.6 → 18.0 |
| `swift test --filter ZTronLPBranchAndBoundTests` | 234 tests in 52 suites, 28 known issues, **1 failure**: `RootPointLengthFindingTests.aRootPointOfTheWrongLengthIsAFailureOfThatLPAndNotACrash` (SIGTRAP) | 18.0 s; 8:13, load 18.0 → 15.8 |
| `swift test --filter ZTronLPOptimizerTests` | 55 tests in 16 suites pass | 3.7 s; 8:14, load 15.8 → 13.9 |
| `swift test --filter ZTronLPIntegrationTests` | 23 tests in 7 suites pass, 2 known issues | 60.3 s; 8:14, load 13.9 → 16.3 |
| `swift test -c release --filter MIPLIB2017StabilityTests` | 12 tests pass | 56.5 s; 8:15, load 12.8 → 4.1 |
| `swift test -c release --filter MIPLIB2017StabilityFindingTests` | 2 tests, both red, 3 issues (cinca on 2 of 5 runs, shiftreg) | 181.0 s; 8:19, load 4.1 → 2.8 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` (debug, last) | Build complete | 35.1 s; 8:22, load 2.7 → 5.6 |

The branch and bound failure is an existing test this kit does not touch; its suite says it fails on purpose until you decide it. I did not run that target at baseline.

## Cost to healthy cases

**Interior point target (debug):**
- Baseline: 86 tests in 38.1 s, load not recorded (the release run right after it was at 19.4).
- After the repair: 90 tests in 27.6 s (load 13.0); final run 18.2 s.
- The 80 tests in both runs took 288 s summed before and 214 s after.
- No existing test reached a changed branch.

**Corpus:**
- bley_xs1's answer is bit-identical (2.687e-13); its time went from 5.09 s to 4.95 s.
- neos-585467 is not affected.
- osun went from 0.34 s to 0.89 s, the cost of its 1088-iteration second run.
- A bad cinca run went from 0.3 to 0.7 s, with a wrong `.optimal`, to 60 s with `.noSolution`. `Simplex(.dual)` on its own also stops at 60 s on cinca in the sweep.

## Extras beyond the brief

1. The shiftreg5-1 reference is contradicted (owner decision 1).
2. cinca's red now comes from the row test's wording applied to a `.noSolution` answer (owner decision 3).
3. InteriorPoint's presolve `.solved` branch records a violation but gives no §4.3 rounding-floor warning, unlike Simplex's. Seen, not tested.
4. `InteriorPointCheck` drops small multipliers on infinite sides, the same issue as §13.17 13(b), and finding 2's check inherits it.

## What no test shows

- Determinism is not repaired; the demonstration test only records today's behaviour.
- osun was green on 3 runs after the repair; that is all the evidence that it stays green on every run with threads.
- cinca's 60 s second run is measured, not tested.
- Item 7.
- The multipliers dropped from shiftreg's proven bound are covered only by the GLPK cross-check.
- The checkout's new `.incremental` start in `secondRun` is never reached through the interior point's crossover.

The scratch diagnostics and debug-only experiments are out of the scratch copy, parked in `/private/tmp/claude-501/s/550132051203/scratchpad/stb08-parked/` and not in the kit. The extracted shiftreg file and GLPK's solution file were deleted to save disk.
