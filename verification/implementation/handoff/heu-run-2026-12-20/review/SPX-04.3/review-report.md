[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
## Review of SPX-04.3 (node hot start, `keepFactorization(takingStatusesOf:)`)

**Summary.** I reviewed the row as amended, §5.11, §13.17 item 55, the diff and the touched files in full (`prepare`, `keepFactorization`, `loadBasis`, `restoreTrueData`, `resetBoundsToProblem`, `runDualFromAnyStart`, `runDual`, `runPrimal`, `conclude`/`makeOutcome`, `refine`/`reinstate`, `pushDuals`, `exchange`, `repairBasis`, `refactorize`, `checkResidual`). I checked the author's section 1 line by line and compared with HiGHS (`HEkk.cpp` 302–330 and 1991–2019, `HEkkDual.cpp` 132–183 and 1036–1060, `HEkkPrimal.cpp` 395–421 and 1500–1510, `HighsOptions.h` 1665–1682). I ran 12 mutants against `HotStartTests` and the whole `ZTronLPSimplexTests` target once on the step's state. **Verdict:** the hot path is correct. No sequence of runs I built makes a hot child differ from a cold one in status or objective, with either method. Its tests missed most of the placement and ordering promises; two gap tests now close that.

### Findings, most severe first

1. **Medium. Gap, closed.** The row's promise "nonbasic statuses from `parent` (`basisHash` kept right)" had no test.
   - Every hot start in the step's tests takes a parent whose statuses the engine already holds.
   - Four mutants pass all 12 tests:
     - A: skip the placement loop (`SimplexEngine+Driver.swift` 95–98).
     - B: skip `rebuildHash` (104).
     - H: `resetBoundsToProblem` after `keepFactorization` on the hot path.
     - I: the engine's own status as `preferred`.
   - A, H and I start the child on the wrong vertex. The optimum is unchanged, but the basis, point and bound of a run stopped at an iteration limit (a probe) change.
   - Mutant logs: `gap-1-mutant-{A-skip-placement,B-skip-rebuildHash,H-resetBounds-after-hot,I-engine-status-preferred}.log`.
   - Closed by `HotStartTests.aHotStartTakesEveryNonbasicStatusOfTheParentAsAColdStartDoes`. The engine holds the root's basic set with column c fixed by a no-pivot run, and the parent has a boxed column flipped. It kills A with 5 issues, B with 1, H with 4, I with 5 (`gap-1-closed-on-mutant-*.log`); green on the step's code (`gap-1-closed.log`).

2. **Low. Gap, closed.** Mutant C (DSE weights put into the parent's listed order) passes every test. Weights are indexed by basis position, and the step's reversed-order test only looks at the answer. Speed only. Mutant log `gap-2-mutant.log`. Closed by `aHotStartKeepsTheWeightsInTheEnginesOrderForAParentListedInAnotherOrder` (1 issue on the mutant, `gap-2-closed-on-mutant.log`; green, `gap-2-closed.log`).

3. **Low. Defect (brief point 4), shown.** When the parent's status does not fit the column's working bounds, `nonbasicStatus` (`SimplexEngine.swift` 473) picks the bound nearest the engine's leftover `x[j]`.
   - Both paths call it before `applyBoundChanges` (`Driver.swift` 96 hot, 159 cold).
   - Input: parent marks column 0 `.fixed`, and the child (`changes: []`) leaves it in [0, 3]. The engine that ran puts it `.atUpper`; a fresh engine puts it `.atLower`.
   - A primal run stopped at once then returns a different basis and point. The dual method hides it when d_c ≠ 0, because its start flips c to that bound on both engines.
   - It predates this step, so it is not a §3.2 break: every engine's history is deterministic, and `theSameRunsOnTwoEnginesAreTheSameToTheLastBit` holds. Branch and bound cannot reach it because children keep their parents' bounds; CP-SAT's `LPRelaxation`, whose domains widen again, can.
   - Test `HotStartReviewFindingTests3.aStartFromTheSameParentPlacesEveryColumnAlikeOnEveryEngine`: 3 issues (`finding-1.log`).
   - A repair would choose the bound for a status that does not fit by a rule that reads nothing of the engine's history, on both paths.

4. **Low. Sentence, shown.** The doc comment of `keepFactorization` (`Driver.swift` 90–91) says "They are the squared norms of the rows of B⁻¹ in the engine's order".
   - That is false after any cold start: `loadBasis` sets 1 for a non-logical basis (line 163) and the dual loop updates from there.
   - Test `theWeightsAHotStartKeepsAreTheSquaredRowNormsOfTheInverse`: 1 issue, a kept weight misses its norm by 0.9999 relative; a control on the root's weights passes (`finding-2.log`).
   - Corrected sentence: "They are the dual loop's running values for the squared row norms of B⁻¹, exact only when they began at the all-logical basis, position by position in the engine's order; they read no bound, cost or nonbasic status, so the parent's serve the child."

5. **Low. Sentence, in the author's report, no test.** Section 1 says of crossed bounds on a hot start: "nothing reads it before the next method start".
   - In fact `conclude` → `makeOutcome` reads x and y. The crossed outcome's objective, x and `dualBound` are the parent's values on the hot path, and the engine's previous ones on the cold path.
   - Harmless: the status is infeasible, branch and bound returns no children, a probe's bound is +∞, and any bound of an infeasible LP is valid.

6. **Low. Sentence, no test.** The `dualWeightsStale` doc (`SimplexEngine.swift` 126–131) says the flag is "True when basic columns were exchanged without `dse` since the weights were last set to 1".
   - After crossover's reset (`SimplexEngine+Crossover.swift` 232) the weights are 1 and the flag stays up. The author already noted this.
   - Corrected sentence: "True when basic columns may have been exchanged without `dse` since the weights were last set to 1 (it can stay true after a reset to 1, which costs one more reset)."

7. **Low. Gap, not closed.** Mutant K (no flag before `pushDuals`, `Driver.swift` 540) survives.
   - It is equivalent for answers: `pushDuals` sets the weights to 1 at its end. The flag only matters when a stop interrupts the push, and no hook reaches that point.
   - Speed only, so I wrote no test.

8. **Confirmation (brief point 2), green.** `aHotChildAfterEveryEndingEqualsTheChildSolvedCold`, run with both methods.
   - Endings covered: optimal after refinement, iteration limit, cutoff (dual), crossed bounds on a hot start, a stop, a numerical failure, a cost perturbation left by a limit, primal pivots, a second opinion. On a small model where the all-logical basis is neither primal nor dual feasible: dual phase 1 at budget 0 (the ±1e6 boxes ran) and a stop inside phase 1 with its boxes up.
   - After each ending, the child solved on the engine matches the child on a fresh engine in status and objective (1e-9). The returned basis is optimal when loaded fresh, and each start counts once.
   - Every child (11 dual, 10 primal) started hot.

### Brief points checked and found sound

- **(1) Recomputation before reading.** `runDual` (Dual 379–383) and `runDualFromAnyStart` (Driver 1274–1279) recompute x_B, y and d before reading them. `runPrimal` (Primal 712–715) recomputes x_B, and d in phase 2; in phase 1 it computes its duals at the loop top (774) before pricing. Between `prepare` and those lines only `crossedTrueBound` (true bounds) and the crossed return (finding 5) read anything. The cutoff test (Dual 444) comes after the recomputation.
- **(1) Kept state.** `head`, `pos` and the factorization agree after every ending: every throw or stop leaves them consistent or sets `hasFactor = false`. That covers the paths through `refine`/`reinstate`, `repairBasis`, the phase-1 fallback and `pushDuals`. `parent.basic` is never read on the hot path.
- **(3) DSE weights.** `dse` is read only at Dual 460, to choose the leaving row. Optimal, infeasible and cutoff verdicts never read it, and the clip at 655–656 keeps every weight finite and at least 1e-4. So wrong weights are a speed matter only. A NaN weight would hide its row, but only non-finite α or ρ could produce one. Every exchange site is covered: dual (updates the weights), primal (flags them, 889), crossover (flags them), `repairBasis` / `installSlackBasis` / `loadBasis` / crashes / `refine` / `reinstate` (reset and clear).
- **(5) Counters.** Every `.incremental` start is counted once, before the crossed-bound return; `prepare` has only the one caller.
- **The author's change to `aNodeStartIsCountedHoweverItsRunEnds`** keeps what it was for: a count taken after the crossed-bound check would give 0 on both engines.
- **Other mutants.** D (keep stale weights), E (skip `resetPricingWeights`), F (wrong counter), G (drop `resetBoundsToProblem`), J (no primal flag) and L (`head` in the parent's order) are killed by the existing tests.
- **Whole simplex target:** 541 tests, 197 issues (69 known). The failing names are the author's 33 plus my finding 1. I did not re-run the state before the step myself; I rely on the author's log, which has the same 33 names.

### HiGHS comparison

- **Kept factors with updates at a hot start.** HiGHS checks their solve error (`rebuildRefactor`: `no_unnecessary_rebuild_refactor` on, tolerance 1e-8) and refactors if it is larger. This engine does not check at the start.
  - Optimal and infeasible are re-verified on fresh factors (Dual 470, 534); the first-pass cutoff is not.
  - That does not reach the answer: `TreeSearch.swift` 193–201 hands over only the checked bound.
- **Primal pivots.** HiGHS's primal maintains the dual weights; this engine restarts them from 1. Speed only.
- **New bounds.** HiGHS keeps both the factorization and the weights on new bounds (`kNewBounds`), as this engine does.

### Not examined, and noted on the way

- **Not examined:** `.primal` node engines in branch and bound beyond my confirmation test (that is step 4), the SPX-05 probes, release builds, and the branch-and-bound targets.
- **Noted on the way:** rule L5's third attempt, "cold from the root state" (`TreeSearch.swift` 182), now starts hot if the engine happens to hold the root's basic set.

### Files I wrote

- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04.3/Tests/ZTronLPSimplexTests/HotStartReviewFindingTests3.swift`
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04.3/Tests/ZTronLPSimplexTests/HotStartTests+ReviewGaps3.swift`
- Copies of both under `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04.3/written/Tests/ZTronLPSimplexTests/`
- In `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04.3/`:
  - Findings: `finding-1.log`, `finding-2.log`, `findings.log`
  - Gap 1: `gap-1-mutant-{A-skip-placement,B-skip-rebuildHash,H-resetBounds-after-hot,I-engine-status-preferred}.log`, `gap-1-closed-on-mutant-{same four}.log`, `gap-1-closed.log`
  - Gap 2: `gap-2-mutant.log`, `gap-2-closed-on-mutant.log`, `gap-2-closed.log`
  - Other runs: `gaps-closed.log`, `baseline.log`, `first-run.log`, `simplex-target-after.log`
  - `mutants/` (`summary.txt`, `summary-with-gaps.txt`, per-mutant logs, `before-gaps/`)
  - `scripts/mutate.py`, `scripts/after-fail.txt`, `scripts/author-fail.txt`

Every source file in the copy was put back after each mutant and checked equal to `after/` with `cmp`. The author's test files are untouched.
