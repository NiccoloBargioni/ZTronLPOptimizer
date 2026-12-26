[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
## Review of SPX-04.4: a `.primal` node engine on the kept factorization

**What I reviewed and ran.** I read the row, §3.2, §5.11 and the step diff (which changes only `HotStartTests.swift`). In the engine I read `runPrimal` (`SimplexEngine+Primal.swift` 710–929), and in `SimplexEngine+Driver.swift` I read `prepare`, `keepFactorization`, `run`, `drive`, `refine`, `secondOpinion`, `repeatUnbounded` and `conclude`. I also read their consumers: `NodeLPStrategy.swift`, `TreeSearch.swift` 178–237, `L5LimitRetryTests` and `DeterminismAcrossThreadsTests`. On the HiGHS side I read `HEkkPrimal::solve` and `initialiseSolve`.

I ran `HotStartTests`: 18 tests green, then 21 green with my gap suite. I reran the author's mutant 1 on the final test file and ran four mutants of my own (A to D). `DeterminismAcrossThreadsTests` and `L5LimitRetryTests` both pass (2 tests each).

**Verdict:** "nothing to change in the engine" is true. A hot primal child gives the cold child's answer, and its limit and cutoff paths claim nothing false. But one mutant that gives a wrong optimum passed every test of the step; that gap is now closed. Two sentences are false or misleading.

### Findings

**1. High: gap, now closed.**
- **Where:** `SimplexEngine+Primal.swift` 712–713, the `computePrimals()` that `runPrimal` makes on a kept factorization.
- **Mutant** (`gap-1-mutant.diff`): `if !hasFactor { try refactorize(); computePrimals() }`, so the basic values are recomputed only when the run refactors.
- **All 18 tests pass on it** (`gap-1-mutant.log`). The reason: in every test either the bound change hits a basic column, so the old basic values are still right, or the start is not optimal, so the run pivots and the check before an optimum (line 793) refactors and recomputes everything.
- **It changes an answer.** The case is a child that moves a nonbasic column while the factorization has no updates (the parent ended on fresh factors). Take min x1 + 2·x2, x1 + x2 ≥ 1, x in [0, 5], child x2 in [0.5, 5]. On the mutant the hot child returns "optimal" at x = (1, 0.5), objective 2. The true optimum is 1.5, so this is a claimed optimum above the optimum.
- **Closed by** two tests in `HotStartTests+ReviewGaps4.swift`:
  - `aPrimalChildWhoseNonbasicColumnMovesIsSolvedAtTheMovedVertex`: 3 issues on the mutant.
  - `aPrimalChildAtLimitZeroReturnsThePointOfItsStart`: 8 issues on the mutant. Over 4 seeds, the parent's boxed nonbasic columns are put on their other bound, and the hot point at limit 0 must equal the cold one to 1e-9.
  - Both are green on the step's code (`gap-1-closed.log`).

**2. Low: false sentence, with a failing test.**
- **Where:** the doc comment of `keepFactorization` (`SimplexEngine+Driver.swift` 85–87).
- **It says:** "The basic values, the duals and the reduced costs are not touched: each method computes them at its start, from the nonbasic values and the costs as they are then."
- **What is true:** `runPrimal` computes the duals at its start only in phase 2 (line 715). It computes the phase-1 duals at line 774, which comes after the limit test of line 729. So a primal run stopped at limit 0 on a primal-infeasible start returns the `y` and `d` the engine's earlier run left, and builds its checked bound from them.
- **Test:** `HotStartReviewFindingTests4.aPrimalChildStoppedAtItsStartReturnsTheMultipliersOfItsStart`, 2 issues (`finding-1.log`). On seed 11 the hot child carries the root's `y` bit for bit. Its bound is −350.82; the cold child's is −682.0.
- **Impact:** both bounds are valid, because `dualBound` holds for any multipliers, and branch and bound never runs a node at limit 0.
- **Corrected sentence:** "The basic values, the duals and the reduced costs are not touched here. The dual method computes all three at its start. The primal method computes the basic values, and the duals only when its start is primal feasible; its phase-1 duals come at its first pass, after the limit test. So a primal run stopped at a limit of 0 on an infeasible start returns the multipliers the engine held."

**3. Low: misleading sentence in the row.**
- **Where:** SPX-04.4's done-when, "`L5LimitRetryTests` passes unchanged".
- **What is true:** that suite runs a stub `AlwaysLimitEngine` and never builds a `SimplexEngine`. It checks the tree's retry rule and cannot see the hot primal limit path, so its passing is no evidence for this step.
- **Corrected sentence:** "`L5LimitRetryTests` passes unchanged (a stub engine: it checks the tree's retry rule only); the limit path of a hot primal child is checked by `theLimitAndTheCutoffOfAHotChildClaimNothingAboveItsOptimum`."

**4. Mutant 1 rerun on the final file (observation, no gap).**
- It is still killed only by the prepare-state lines of `aHotStartPreparesWhatAColdStartPrepares`: 8 issues, at lines 556, 557, 559 and 566, for both methods (`mutant-1-rerun.log`).
- The full-solve lines added afterwards (575–581) do not fail on it, so mutant 1 changes no answer on that model.

**5. My other mutants.**
- **B, phase decided from the kept `phase1Pricing`** (`var phase = phase1Pricing ? 1 : 2`): survives all 18 tests but changes no answer. Line 746 sends an infeasible phase-2 start back to phase 1, using one of the 100 allowed returns, or a bound shift absorbs it and the clean-up in `drive` removes it. Not closed.
- **C, primal weights kept** (the reset of the primal pricing weights dropped from the hot start): killed by 2 tests.
- **D, limit test `>` instead of `>=`, i.e. after the first pivot:** killed by 3 tests, 4 issues.
- Logs are `mutant-A…`, `mutant-B…`, `mutant-C…` and `mutant-D….log` in the review folder.

### Looked at and found sound

- **Read before recompute in `runPrimal`.**
  - Basic values are recomputed at line 713, and the phase is decided from them.
  - In phase 2 the duals are computed at line 715; in phase 1 they are computed before `chooseEntering`, and `phase1Pricing` is written before it is read.
  - The primal weights are reset in `keepFactorization`.
  - Taboo marks, Bland mode, the fragile-pivot count, the cycle history and the stall references are reset by `run` and `runPrimal`.
  - `factor.needsRefactor` is the kept factor's own flag.
  - A failed update clears `hasFactor` (Primal 540), so a factorization that does not match `head` is never taken hot.
- **No conclusion without a refactorization.** Line 793 covers optimal in both phases and infeasible in phase 1; line 844 covers unbounded. This holds for the first 8 verifications, and that count is local to the run, so each hot child starts with all 8. After them, optimal in phase 2 and unbounded need an acceptable residual, and infeasible in phase 1 goes to the Farkas check, the same for hot and cold.
- **Kept `iterationsSinceResidualCheck`.** It is reset only by `refactorize` (`SimplexEngine.swift` 596) and `checkResidual` (756). A kept count c puts the child's first residual check after 50 − c pivots, on freshly computed basic values. When a parent stops at its limit right after a small pivot (line 896 sets the count to 50), the child checks at its first pass. The parent's local `forceRefactor` is lost at a limit, but for fragile pivots (|α| < 1e-7) the carried check covers it.
- **Limit path.** At limit 0, 1 or k the run returns `.iterationLimit` with:
  - the current point, primal feasibility as measured, and dual feasibility false (Driver 1538);
  - a checked bound that is valid for any `y`;
  - the basis the engine holds.

  The tree reads nothing from `.limit` (TreeSearch 207–215).
- **Cutoff path.** `runPrimal` takes no cutoff. The clean-up runs `runDual(cutoff: nil)`, `refine` is skipped when there is a cutoff, and `NodeLPStrategy` line 259 passes nil for `.primal`. Only `secondOpinion` (Driver 1365) hands the cutoff to the dual method, and it starts from the all-logical basis, not a kept state.
- **A parent whose status does not fit the child's bounds.** `nonbasicStatus` (`SimplexEngine.swift` 471–473) reads the engine's current x[j], so hot and cold can start from different vertices and, with alternate optima, return different points. This is not a §3.2 defect: whether a start is hot or cold is a function of the engine's history, which `deterministic: true` fixes, and `DeterminismAcrossThreadsTests` passes. An unbounded child is unbounded hot as cold, with a verified ray (green confirmation `aPrimalChildThatIsUnboundedIsUnboundedHotAsCold`).
- **HiGHS differences.** `initialiseSolve` starts the primal weights afresh at each solve, as here. Two differences no row asks for, both answer-neutral:
  - Under steepest edge, HiGHS computes the exact weights of the basis it holds. This engine sets 1 + ‖a_j‖², which is exact only for the all-logical basis (`SimplexEngine.swift` 509–522). Its cold path does the same.
  - `HEkk::initialiseForSolve` recomputes the duals at every start, which this engine's primal method does not do in phase 1 (finding 2).

### Not looked at

Step 3's dual path (the other reviewer has it), the branch-and-bound suites under mutant A, a release build, the `.always` perturbation and steepest-edge pricing on a hot primal child, partial pricing and the reduced-cost scanner, and crossover.

### Files written

In the review copy `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04.4`:
- `Tests/ZTronLPSimplexTests/HotStartTests+ReviewGaps4.swift`
- `Tests/ZTronLPSimplexTests/HotStartReviewFindingTests4.swift`

In the review folder `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04.4`:
- `written/Tests/ZTronLPSimplexTests/HotStartTests+ReviewGaps4.swift`
- `written/Tests/ZTronLPSimplexTests/HotStartReviewFindingTests4.swift`
- `finding-1.log`
- `gap-1-mutant.diff`, `gap-1-mutant.log`, `gap-1-closed.log`
- `mutant-1-rerun.log`
- `mutant-A-primal-values-not-recomputed.log`
- `mutant-B-phase-from-kept-phase1Pricing.log`
- `mutant-C-primal-weights-kept.log`
- `mutant-D-limit-after-first-pivot.log`

After each mutant, every source file in the copy was put back and checked with `cmp` against `after/`.
