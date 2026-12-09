*Saved by the orchestrating session from the fix agent's final message.*

---

## STB-05.6 fix cycle: done, no source change beyond one doc comment

The kit is in `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.6/`, with `tests.patch` (2 hunks), `sources.patch` (1 hunk), and `records/` (including `mutants.tsv`).
- The kit is cut against the checkout as of my sync. A drift check right before the cut found no difference.
- This report is not on disk.

| Item | What I did | Result |
|---|---|---|
| 1, finding 1 (test gap) | New test `PhaseOneRunTests.theHookIsCountedFromTheCall`: `family[0]`, iterations 7, hook 1, cap 10,000. It asserts `.optimal`, phase 1 at 1 iteration, 1 install, and the warning once. | Mutant H1 (`limit = Swift.max(budget, 0)`) **survives** the old tests (45 of 45 pass, as the review says). The new test **kills** it at :431 (`.optimal`, phase 1 at 0, 1 install). |
| 1, the clamp (review E) | Ran mutant H2, which drops `budget < cap - iterations`. | **Already killed** by `DualPhaseOneTests.aSpentCapDoesNotFallBack` at :740: with hook 5 it stops after 12 iterations, 5 of them in phase 1. So `family[0]`'s phase 1 takes at least 5 pivots and the review's condition holds. The demonstration below also kills it (:465, :468). |
| 2, wording | The doc of `SimplexFaultInjection.phaseOneIterationLimit` now reads: "…counted from the call (`runDualFromAnyStart`): the smaller of it and what is left of the run's cap. If phase 1 stops at a hook below what is left, the ±1e6 boxes take over; at the cap nothing takes over. `nil` is the run's own iteration cap. A test sets 0 to see the fallback." It comes with a green `demonstration_aHookAtOrAboveWhatIsLeftOfTheCapIsTheCap`: the first family LP whose phase 1 needs at least 2 pivots (LP 0), iterations 7, cap 8. Hooks nil, 1 and 5 each give `.iterationLimit`, 8 iterations, 1 in phase 1, no install, no warning, and the same basis and values. | green |
| 3, stale comment | The doc of `onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne` now says: one run that keeps its basis on orders 6–14 was above the larger of the unrefined violation and the floor until STB-05.5, and none is since. It points to `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` in this suite, which has no witness left and nothing proving it. | comment only |
| 4, found sound (B) | New test `aStartEnteredPastTheCapReturnsAtOnce`: `family[0]`, iterations 9, cap 8, hook nil and hook 0. It asserts `.iterationLimit`, iterations still 9, 0 phase-1 iterations, no install, no warning, the true bounds and costs, and a state consistent with its basis to 1e-9 (row residual, and x and d against a fresh factorization). | green |

**Files changed**
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: one doc comment only.
- `Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift`: a new extension with 3 tests, appended at the end.
- `Tests/ZTronLPSimplexTests/RefinementTests.swift`: that one comment.

`tests.patch` alone compiles on base and needs no new declaration: the new tests ran green on the base sources.

**Commands and counts**
- Baseline before any edit, `swift test --filter ZTronLPSimplexTests`: 325 tests in 45 suites, 110 issues (89 known). Fails only in LargeTermRowFinding (8) and CheckedDualBoundFinding (13).
- Mutants against the old tests, `--filter 'DualPhaseOneTests|PhaseOneRunTests'`: H1 passes all 45; H2 gives 1 issue.
- Mutants against the new tests, `--filter PhaseOneRunTests` (19 tests): H1 gives 1 issue; H2 gives 2. Both files were restored with the same sha256.
- `--filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests|ResidualRefinement'`: 85 tests in 4 suites, all pass.
- `--filter ZTronLPSimplexTests`: 328 tests in 45 suites, 110 issues (89 known). Fails only in LargeTermRowFinding and CheckedDualBoundFinding, the same failing tests as the baseline.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: Build complete.
- Dry runs in the checkout (`patch -p1 -E --no-backup-if-mismatch --dry-run`, sources then tests): both clean.

**Lean:** none (no mathematical claim).

**What a healthy run pays:** nothing; there is no code change.

**What no test shows:** the overflow of `cap - iterations` with a negative `maxIterations` near `Int.min` (review B, reachable only through the hook). I did not test it.
