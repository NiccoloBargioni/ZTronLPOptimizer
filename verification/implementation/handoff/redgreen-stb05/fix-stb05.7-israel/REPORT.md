*Saved by the orchestrating session from the fix agent's final message.*

---

## STB-05.7 (israel): option A built — phase 1 has its own budget, and the fallback restarts from the start's basis

**What a reader of STB-05.6's record must now read differently:**
- When the fallback is reached through phase 1's budget, it no longer takes over "from where phase 1 left". It restarts from the basis the start was entered with, so it is exactly the start before phase 1 existed.
- A real run can now reach it: phase 1 has a budget of its own, m + n iterations. Before, only a test's hook could reach it.

The kit is in `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.7-israel/`: `tests.patch` (5 hunks), `sources.patch` (7 hunks), `mutants.tsv` and `records/`. It is cut against the checkout as of my sync; a drift check right before the cut found no difference. **`tests.patch` alone does not compile on base**: it needs the new declaration `SimplexEngine.phaseOneBudgetFactor` from `sources.patch`. This report is not on disk.

### The measured table, for the specification (66 runs: netlib 13 × 2, the family 20 × 2, default `.onStall`)

| Phase 1 budget | Runs that fall back | Total iterations, no restart (fallback from where phase 1 stopped) | Total iterations with the restart (as built) | Iterations in phase 1 | All optimal |
|---|---|---|---|---|---|
| none (before) | 0 | 5,125 | — | 2,281 | yes |
| 1 × (m + n) (built) | israel without presolve | 5,267 (israel 1,641) | **4,170 (israel 544)** | 1,272 | yes |
| 2 × (m + n) | israel without presolve | 5,621 (israel 1,995) | 4,486 (israel 860) | 1,588 | yes |

- The other 65 runs are identical in every row: together 3,626 iterations.
- The largest phase-1 share of m + n in a run other than israel is 0.548 (stocfor1 without presolve, 125 of 228). Next are family 18 (0.50) and share2b (0.47). The count includes the primal method's own phase 1 after a hand-over.
- **Israel, phase 1 stopped at 316, with the restart:** 544 iterations in both `.onStall` and `.off`. Without the restart the run takes 1,641 under `.onStall` and 4,994 under `.off`, and under a cap of 600 it ends `noSolution(stoppedBy: .iterationLimit)`.

### The change

| Item | Done |
|---|---|
| Budget | `static var phaseOneBudgetFactor: Int { 1 }` sits beside `phase1FreeBox`. Its doc says what it protects (a stalled subproblem taking the whole cap, israel), where the number comes from (the table above, 0.548), and that it is a choice the owner can revisit. In `runDualFromAnyStart`, `budget = faults.phaseOneIterationLimit ?? phaseOneBudgetFactor × (m + n)`, counted from the call, and the cap rules when less of it is left. |
| Restart | Before `runDualPhaseOne`, the start is kept as `refine` keeps an answer: the existing `Answer` tuple, with no second mechanism. On `.iterationLimit` with `iterations < cap`, the code calls `reinstate(entered)`, then `hasFactor = false`, `try refactorize()`, `computePrimals()`, `computeDualsAsync()`, and the start's flips. Then come the warning (once per run) and the ±1e6 lines, unchanged. At a spent cap nothing changes. |
| Refused factorization at the restart | `refactorize` does what it does at the start: it repairs the basis with logicals, falls back to the all-logical basis after 4 attempts, and throws a numerical failure after 6. Tested with the existing `StagedBasis` hook. |
| Beyond the brief: overflow guard | The comparison is now `iterations < cap, budget < cap − iterations`. Without the hook guard, `cap − iterations` was formed in every run, so a negative `maxIterations` with iterations behind it would trap. Mutant G0 confirms the trap (signal 5). |
| Docs corrected | The hook's doc (`nil` is now phase 1's own budget; at a stop below the cap the start falls back from its entered basis); the doc of `runDualFromAnyStart`; the header of `SimplexEngine+Dual.swift`; the doc of `installArtificialBounds` ("on the basis the start was entered with"). |
| `DualPhaseOneTests.netlibAgreesThroughPhaseOneAndThroughTheFallback` (in place) | Old: `run.installs == 0`. New: `run.installs == (israel && !presolve ? 1 : 0)`. Its doc sentence "installs … in no run" now says one run, israel without presolve, by design. |
| Finding test | `phaseOneEndsOnIsrael` was red on the synced tree (both cases: `noSolution` after 600, all in phase 1). It is moved into `PhaseOneRunTests` with its body unchanged, and is now green. Its doc is rewritten in the past tense. `PhaseOneStallFindingTests.swift` is deleted. |

### New tests in `PhaseOneRunTests` (green; red before the repair where marked)

- `israelFallsBackAtTheBudgetFromItsStart` (red): `.off` and `.onStall`, cap 600. Asserts 1 install, the warning once, phase 1 at 316 = budget, and a total equal to 316 plus the fallback alone (228), so 544 ≤ 600, optimal.
- `theBudgetIsCountedFromTheCall` (red): israel entered with 100 iterations behind it. Phase 1 makes 316 pivots and the total is 100 + 316 + the fallback alone.
- `theFallbackAfterABudgetStopIsTheOldStart` (red): the family with hooks 1 and 2 against hook 0. Status, basis and x are identical (x moves by 0), and iterations minus k are equal, over at least 20 runs that fell back. `theFallbackStillSolves` asserts nothing about iterations and stays green.
- `aCapUnderTheBudgetRules`: cap 200 on israel gives 200 iterations in phase 1, no install, no warning.
- `theHookReplacesTheBudget`: hook 0 falls back at once; hook 10,000 runs past the budget (1,325) with no install.
- `demonstration_aPhaseOneThatNeedsExactlyItsBudgetFallsBack`: shown through the hook, because no small LP needs exactly m + n pivots. A phase 1 that needs exactly k pivots falls back when given k (the limit is tested before optimality) and ends when given k + 1.
- `aRefusedFactorizationOfTheStartsBasisIsRepairedAsTheStartRepairsIt`, for naming true and false.
- `aStartPastANegativeCapDoesNotOverflow`.

`aSpentCapDoesNotFallBack` stays green unchanged. With 7 iterations behind it and a cap of 8, 1 iteration is left, which is less than the budget, so the limit is the cap and nothing falls back. `aStartEnteredPastTheCapReturnsAtOnce` also stays green.

### Mutants (`mutants.tsv`; all files restored with the same sha256)

| Mutant | Killed by |
|---|---|
| F0: factor read as 0 | 15 tests (95 issues) |
| F1: budget counted from 0 | `theBudgetIsCountedFromTheCall`, `theHookIsCountedFromTheCall` |
| F2: budget ignored | `phaseOneEndsOnIsrael` ×2, `israelFallsBack…`, `theBudgetIsCounted…`, `netlibAgrees…` |
| R0: restart dropped | `phaseOneEndsOnIsrael` ×2, `israelFallsBack…`, `theBudgetIsCounted…`, `theFallbackAfterABudgetStopIsTheOldStart` |
| R1: restart also at a spent cap | only `aCapSpentInsidePhaseOneReturnsThePointPhaseOneLeft` |
| G0: guard dropped | `aStartPastANegativeCapDoesNotOverflow` (trap) |

### Five targets: baseline before any edit → with the repair

| Target | Baseline | With the repair |
|---|---|---|
| ZTronLPSimplexTests | 331 tests / 46 suites, 112 issues (89 known) | 339 / 45, 110 (89 known) |
| ZTronLPBranchAndBoundTests | 234 / 52, fails only RootPointLengthFinding | same |
| ZTronLPInteriorPointTests | 86 / 24, pass | same |
| ZTronLPIntegrationTests | 23 / 7, pass | same |
| ZTronLPOptimizerTests | 55 / 16, pass | same |

- **Tests whose result differs from the baseline:** only `phaseOneEndsOnIsrael`, now passing, plus the 8 new tests, which pass. The simplex target fails only in LargeTermRowFinding and CheckedDualBoundFinding. The other four targets have the same test lists and results.
- **Target filter** `DualPhaseOneTests|PhaseOneRunTests`: 59 of 59 pass.
- **`swift build --build-tests -Xswiftc -warnings-as-errors`:** Build complete.
- **Dry runs** (`patch -p1 -E --no-backup-if-mismatch --dry-run`, sources then tests): clean, including the deletion of the finding file.

### What a healthy run pays

Each start that reaches phase 1 keeps one copy of itself: four arrays of m + n entries (status, pos, x, d) and two of m (head, y). The copy is copy-on-write, so the arrays are actually copied when phase 1 first writes them. Nothing else. Only a run that falls back pays one refactorization, one FTRAN, one BTRAN and the flips.

**Lean:** none needed; no mathematical claim came up.

### What no test shows

- A restart whose reinstated basis the repair actually changes. On the family's all-logical start, the refused factorization is only retried.
- A warm start (`.basis` / `.incremental`) falling back through the budget. The DSE and pricing weights are reset to 1 by `reinstate`, as at a cold start.
- Models beyond netlib's 13 and the family. The factor is measured on those alone.
