*The STB-07 author's report for its second delivery, saved by the orchestrating session from its final message.*

---

# STB-07, second delivery (r2): re-based on the checkout with STB-06 landed

The five kits apply unchanged to the checkout as it is now, and the red test of the first delivery is gone: with the clean-up cap lifted, `RefinementBasisSwapTests` passes again and every step's simplex target has exactly the baseline's failures. The one new red is the finding test kept on purpose in `BoundShiftFindingTests`.

Kit folders (complete kits; the first delivery's folders are untouched):
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.1-r2`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.2-r2`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.3-r2`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.4-r2`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.5-r2`

`pkg4` was re-synced from the checkout at 06:28 and now holds that tree with the five r2 kits applied. The checkout had not changed when I compared again at 06:47.

## What changed against the first delivery

| Kit | `edit.py` | Tests |
|---|---|---|
| STB-07.1-r2 | identical | identical |
| STB-07.2-r2 | identical | identical |
| STB-07.3-r2 | identical | identical |
| STB-07.4-r2 | identical | two doc comments reworded for the lifted cap; no test body changed |
| STB-07.5-r2 | identical | see below |

Kit 5:
- `aRunSolvedBeforeBoundShiftingIsStillSolved` is green on the new tree, so it moved from the finding suite into `BoundShiftTests`, body unchanged; its comment now says what holds.
- `aRealDriftIsSolvedOnceTheCleanUpHasRoom` (which set a cap of 5,000) is replaced by `demonstration_aRealDriftIsSolvedAtTheCostOfALongCleanUp`. With no budget the run is optimal at the planted optimum and reports its long clean-up; with a budget of 500 it is the old failure.
- `BoundShiftFindingTests` keeps only `anOptimalReachedUnderLargeDriftHoldsOnTheProblem`, which still fails.

All source anchors were found exactly once on the new tree, beside STB-06's new properties and flags.

## Counts

Baseline as measured on the synced tree: 373 tests in 47 suites, 114 issues, failing only in `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests` and `StartPerturbationFindingTests`.

| Final state of | `BoundShiftTests` | `ZTronLPSimplexTests` | New failures |
|---|---|---|---|
| STB-07.1 | 7 pass | 380 tests, 48 suites, 114 issues | none |
| STB-07.2 | 10 pass | 383, 48 suites, 114 | none |
| STB-07.3 | 17 pass | 390, 48 suites, 114 | none |
| STB-07.4 | 21 pass | 394, 48 suites, 114 | none |
| STB-07.5 | 26 pass | 400, 49 suites, 116 | `anOptimalReachedUnderLargeDriftHoldsOnTheProblem` (2 issues, on purpose) |

- **Other targets, final state:** `ZTronLPBranchAndBoundTests` has 234 tests and fails only in `RootPointLengthFindingTests` (its baseline); `ZTronLPInteriorPointTests` has 86 tests and passes.
- **Standing build:** `swift build --build-tests -Xswiftc -warnings-as-errors` completes on every step's final state. Every `swift` command of this rehearsal carried the flag.
- **`check`:** each kit's `check` was run in order as part of the sequence and passed; kit 1 also passes on the checkout itself.
- **Kits reproduce the tested tree:** the five kits applied afresh to the synced tree give exactly the tree that was built and tested.
- **`Scripts/lint.sh`:** exit 1 with identical output on the synced tree and on the final tree (`UnscaledResolveTests.swift:1632-1633`, not this group's file).

Red rehearsals, as before:
- Kits 1 to 3 against their stubs: 6 of 7, 2 of 3 and 6 of 7 tests red; the others are guards.
- Kit 3's clean-up condition, red first without it (`red-cleanup.txt`).
- Kits 4 and 5 have no code, so their tests are shown red on the tree with STB-07.3's stub (`red.txt` in each). Guards there: `whatAShiftLeavesOutsideTheTrueBoundsIsCleanedUpByTheDualMethod` and `aRunSolvedBeforeBoundShiftingIsStillSolved`.

## Numbers re-measured on the new tree

**The family under `(every: 5, amount: 5e-6)`, 40 runs (20 LPs, as given and scaled).**
- Returns to phase 1: 0.
- Pushes per run: 1 to 5.
- Dual clean-up iterations: 0 in all 40 runs.
- Members whose working bound ends more than one limit from its true bound: 8 as given (farthest 2.0 limits) and 6 scaled (farthest 1.5 limits). These are the runs on which the capped variant would return.
- The two passed-over instances (seeds 1307, 1907) still return once each, with 3 and 8 pushes.
- Under `(every: 1, amount: 5e-6)`: 9 of 40 runs have a return, at most 2; all end optimal at the optimum.

**Instance 5069 (real drift, no hook).**

| | Without shifting (base tree) | With shifting (final tree) |
|---|---|---|
| Status | optimal | optimal at the planted optimum (rows hold to 3e-9) |
| Iterations | 396 | 1,518, which is 3.8 times as many |
| Returns to phase 1 | not counted on the base tree | 18 |
| Clean-up | none | 873 dual iterations, reported by STB-06's warning |

- The primal loop alone ends after 234 iterations, with 3 returns and 10 bounds moved (the farthest by 0.08 limits); the removal leaves an infeasibility of 9.6e-6.
- With `faults.cleanupIterationLimit = 500` the run is still `numericalFailure("the clean-up after bound perturbation exceeded 500 iterations")`.
- The cost is unchanged from the first delivery; lifting the cap turned the failure into a solve, not a cheaper one.

**Large drift, `(every: 1, amount: 1e-3)`.** All unchanged from the first delivery:
- Assignment problems, 20 whole runs: 2 fail with "primal feasibility could not be maintained" after exactly 100 returns and 101 pushes (5 × 5 seed 4, 6 × 6 seed 2), 3 end optimal by the primal method, 15 end optimal through the dual method's second opinion.
- The family, 40 whole runs: 37 optimal at the optimum, 3 `infeasible` with a ray that passes `farkasCheck` (values 4e-19 and 7e-17).
- The family with an iteration budget (no refinement pass): 21 of 40 end "optimal" on a point that violates a row by 2.6e-3 to 4.0e-3. The finding test's run has 14 returns, a violation of 3.3e-3, and is 1.6e-3 from the optimum. Traced again: 8 verifications spent, residual check failing but not due.

**Not re-measured:** the phase-1 iteration counts of STB-07.2's state before STB-07.3 (6 to 9, 7 to 12 in the first report).

**Still untested:** `runPrimal`'s stall rule still requires `!boundsPerturbed`, now beside `config.perturbation.waitsForAStall`, so after one shift the primal method no longer perturbs on a stall.

## Commands (all in `pkg4`)

- Baseline: `swift test -Xswiftc -warnings-as-errors --filter ZTronLPSimplexTests`
- Per kit: `python3 -I edit.py <root> check`, then `tests`, `stub`, `final`
- Red and green: `swift test -Xswiftc -warnings-as-errors --filter BoundShiftTests`
- Both suites: `swift test -Xswiftc -warnings-as-errors --filter BoundShift`
- Standing build: `swift build --build-tests -Xswiftc -warnings-as-errors`
- Targets: `swift test -Xswiftc -warnings-as-errors --filter ZTronLPSimplexTests`, `--filter ZTronLPBranchAndBoundTests`, `--filter ZTronLPInteriorPointTests`
- Lint: `bash Scripts/lint.sh <root>` (the checkout's script, read-only)

No release build was run. Times: baseline 187 s with the rebuild; filters 7 to 78 s; each simplex target 43 to 66 s; branch and bound 39 s; interior point 24 s.

One tool note: the exit codes in `stb07-r2/sequence.log` are a logging mistake of mine and all read 0. The results above are read from the output files in each kit's `logs/`.
