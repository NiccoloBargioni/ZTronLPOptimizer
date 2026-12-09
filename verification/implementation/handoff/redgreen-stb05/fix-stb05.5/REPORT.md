*Saved by the orchestrating session from the fix agent's final message.*

---

## STB-05.5 fix cycle: report

The kit is in `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.5/`:
- `tests.patch` (5 hunks)
- `sources.patch` (3 hunks)
- `records/`
- `mutants.tsv`

The kit is cut against the checkout as of the last sync. The checkout changed twice during the cycle (STB-05.6 landing, then other kits), so I synced again and made a new base each time. The last drift check before the cut found no difference. This report is not on disk.

**What changed in the brief.** Both coordinator corrections are applied:
- No test asserts "objective ≥ 1": the model is unbounded.
- The no-hook public scenario is kept as a green test named for what it returns.
- The red tests of the repair go through the hook at 0.

### Finding 1 (defect): repaired

| Test (PhaseOneRunTests) | Before the repair | After |
|---|---|---|
| `aCapSpentInsidePhaseOneReturnsThePointPhaseOneLeft`: public solve, `maxIterations: 1`, no hook. Asserts `.feasible(stoppedBy: .iterationLimit)`, x == [1, 0], objective == 1, violation ≤ 1e-9 | green on the synced tree (STB-05.6 returns at the spent cap). With STB-05.6's `return` taken out (mutant W6) it is red: x (−1999999, 0), violation 2e6, which is the review's scenario | green, also under W6 |
| `aLimitInsideTheBigBoxesReturnsAConsistentPoint`: whole run, hook 0, `maxIterations: 1`. Asserts the status, `installs == 1`, no box left behind, violation ≤ 1e-9 | **red** at :343: x (0, 500000.5), violation 1e6 | green |
| `aStartStoppedAtTheLimitLeavesTheValuesOfItsBasis`: engine, cap 1, hook nil and hook 0. Asserts B·x_B + N·x_N = 0, and x and d match a fresh factorization, all to 1e-9 | hook nil green; hook 0 **red** at :361: rows 1e6, values 5e5 | green |
| `aStartStoppedInsideTheBigBoxesLeavesTheReducedCostsOfTheTrueCosts`: `.always`, hook 0, cap 1. A hand-made control first checks that the run inside the boxes perturbs the costs | **red** at :385: duals 1.29e-6 (rows 1e6, values 5e5) | green |

The repair has three parts:
- **`removeArtificialBounds`** now ends with `if hasFactor { computePrimals() }`.
- **The fallback** in `runDualFromAnyStart`, after the cost restoration, now runs `if !hasFactor { try refactorize(); computePrimals() }` and then `await computeDualsAsync()`.
- **Untouched:** the `switch` on phase 1's result, the function's doc, and the file header.

Mutants:
- R1 (removal recomputes nothing): killed by :343, :361 and :385.
- R2 (no duals recomputed): killed by :385 only.
- W6 after the repair: only the `installs == 0` expectation fails (:358). Every value test passes, so the repair also covers the wiring before STB-05.6.

### Finding 2 (test gap): measured, and the gap is not there

| Mutant D1 (`.dualInfeasible` → `runDual`) | Result |
|---|---|
| Base tests, `--filter 'DualPhaseOneTests\|PhaseOneRunTests'` (39 tests) | **killed** by `DualPhaseOneTests.anUnboundedLPGoesThroughPhaseOneToThePrimalMethod`: :703 `.optimal` on the first model, :704 empty ray. The review said it "very likely passes"; its trace holds for the second model only. |
| New `theHandOverToThePrimalMethodAddsItsOwnPhaseOne` | killed: :406 first model `.optimal`; :410 second model counted 1 = the subproblem's 1. It asserts counted > the subproblem's count on the second model, and counted == the subproblem's count on the first. |

### Finding 3 (wording, my part)

`installArtificialBounds`' doc now begins: "The fallback of dual phase 1 when the subproblem stops at its own iteration limit with iterations of the run's cap left (`runDualFromAnyStart`): …".

### Items 4 and 5

| Item | Change | Result |
|---|---|---|
| 4a | `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` moved into a `ResidualRefinementTests` extension, body unchanged. Its comment says: what it asserted while red; the witness run (order 13, free columns, dual, 1 ulp above); that since STB-05.5 no run of orders 6–14 fails it; that it passes because its only witness is gone and nothing was repaired; and that the put-back of `refineResidual` compares bound excess, not row violation, so the property is not proved. `ResidualRefinementFindingTests` removed. | green |
| 4b | `demonstration_readAsASumTheRowsWordsHoldOnOrders6To14` renamed `demonstration_onOrders6To14NoRunIsAboveEitherReading`. It asserts `kept == 16` (of 72 runs) and 0 runs above the maximum or the sum; the comment keeps what it shows about the two readings. | green (measured: 16 kept, 0 above) |
| 5 | The comment of `demonstration_basicValuesPassTheFreeBoxDuringTheRun` now says the 1e5 ceiling holds only because the spread-out LPs run scaled. New `demonstration_withoutScalingBasicValuesPass1e5` asserts `above == 19`, largest > 1e5 and < 1e6. | green |

### Files changed

- `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`: the doc of `installArtificialBounds`; the body of `removeArtificialBounds` (one comment and one line).
- `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`: the fallback, after the cost restoration (a comment and 5 lines).
- `Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift`: one demonstration comment, 1 new demonstration, and a new extension with 2 private helpers and 5 tests.
- `Tests/ZTronLPSimplexTests/RefinementTests.swift`: only the two tests named in the brief, their comments, and the finding suite.

`tests.patch` alone compiles on base: no new declaration is needed. The red run was tests-only on the base sources.

### Commands and counts

- **Baseline** (synced after STB-05.6, before any edit), `swift test --filter ZTronLPSimplexTests`: 310 tests in 46 suites, 111 issues (89 known). Fails in LargeTermRowFinding (8), CheckedDualBoundFinding (13) and `ResidualRefinementTests` :848.
- **Red**, `--filter 'PhaseOneRunTests|ResidualRefinement'`: 41 tests, 3 issues (:343, :361, :385).
- **Green, final tree**, `--filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests|ResidualRefinement'`: 82 tests in 4 suites, pass.
- **`--filter ZTronLPSimplexTests`**: 325 tests in 45 suites, 110 issues (89 known). Fails only in LargeTermRowFinding (8) and CheckedDualBoundFinding (13).
- **`--filter ZTronLPBranchAndBoundTests`**: 234 tests in 52 suites, 29 issues (28 known). One suite fails: `RootPointLengthFindingTests` (`IncumbentViolationTests.swift`). It is new in the checkout from another kit, red on purpose ("fails on purpose until it is"), and does not involve the simplex engine. It passed on the first base, where the file did not exist.
- **`--filter ZTronLPInteriorPointTests`**: 86 tests in 24 suites, pass (8 known).
- **`--filter ZTronLPIntegrationTests`**: 23 tests in 7 suites, pass (14 known).
- **`swift build --build-tests -Xswiftc -warnings-as-errors`**: Build complete.
- **Dry runs** in the checkout (`patch -p1 -E --no-backup-if-mismatch --dry-run`, sources then tests): clean, no `.orig` or `.rej`.
- **Mutants** (D1, W6, R1, R2): every file restored, sha256 the same.

### Lean

None: there was no mathematical claim.

### What a healthy run pays

Nothing:
- `removeArtificialBounds` has one caller, the fallback.
- The fallback is reached only when `faults.phaseOneIterationLimit` leaves phase 1 less than the cap. With the hook nil, a spent cap returns before it.

Under the hook, each fallback pays one FTRAN and one BTRAN, plus a refactorization only if the boxed run lost its factor.

### Beyond the brief (list only)

- The doc of `ResidualRefinementTests.onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne` still says "on orders 6 to 14 it fails once" and cites the removed `ResidualRefinementFindingTests…`. It is outside my two tests, so I did not change it.
- Under D1, the first unbounded model answers `.optimal`: mutant behaviour, no code path.
- The hook-nil case of `aStartStoppedAtTheLimitLeavesTheValuesOfItsBasis` overlaps the consistency check another kit added to `aSpentCapDoesNotFallBack`.

### What no test shows

- No test makes the boxed run end without a factor, so the fallback's `if !hasFactor { refactorize; computePrimals }` branch is never reached.
- The stale point is reachable in tests only through the hook.
- The property of 4a is not proved, only without a witness on orders 6–14.
- The objective after the hook-0 repair, (0, 0.5) per the coordinator, is not asserted; only the violation is.
