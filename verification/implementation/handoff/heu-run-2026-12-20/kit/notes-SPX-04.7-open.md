[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
Step SPX-04.7 is built but not closed: I stopped at its 8 minutes with the filter `HotStartTests` red on one earlier test that is not in my files. Step 8 is not begun. The work is saved as `SPX-04.7-open`, not `SPX-04.7`: /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.7-open (logs in /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.7).

**Decision for you: one line of step 5's test and one sentence of row 7 cannot hold under the new default.**
- `aPlungeOfDepth10RefactorsNothingAtNodeStarts`, `.dual`, depth 7 (`HotStartTests.swift` 861): `cold.outcome.refactorizations > child.outcome.refactorizations` reads 1 > 1.
- Cause: the factorization's own fill rule (`etas.nnz > m * m`, `BasisFactorization.swift` 192). On 20 rows it asks after 22 carried updates, so the hot child at depth 7 builds one factorization mid-run (updates 20 → 4 in 6 iterations). The cold child builds the one of its start and then concludes on kept factors.
- The solve error is not the cause: it stays between 3e-16 and 8e-15 over the whole plunge.
- Row 7's "a hot child builds 0 factorizations with the default" is false for that child for the same reason. My test asserts 0 unless the run ended with fewer updates than it began with plus its pivots, then exactly 1, and at most one such child.
- Suggested amendment of line 861: `>=`, or `>` only where the hot child built none. I did not touch the file.

**SPX-04.7 — about 440 s, reading your two messages and one probe included.** 44 tests in `HotStartTests`, 1 issue (the line above); no warnings. The primal loop is untouched, so `Simplex(.primal)` still concludes the old way.

Public declarations in `Simplex`, word for word:
- `public enum Conclusion: Sendable, Hashable { case onKeptFactors; case afterRefactoring }`
- `public let conclusion: Conclusion`
- `public let rebuildSolveErrorTolerance: Double`
- `public static let defaultRebuildSolveErrorTolerance = SimplexConstants.rebuildSolveErrorTolerance`
- two new last parameters of `init`: `conclusion: Conclusion = .onKeptFactors, rebuildSolveErrorTolerance: Double = Simplex.defaultRebuildSolveErrorTolerance`

The tolerance's doc comment says HiGHS reads 0 or less as "do not measure, keep" and that this code compares as given.

Internal:
- `SimplexConstants.rebuildSolveErrorTolerance = 1e-8`.
- `func keepsFactorsToConclude() -> Bool` in `SimplexEngine.swift`: the switch is `.onKeptFactors` and `factorSolveError() <= config.rebuildSolveErrorTolerance`. With `.afterRefactoring` nothing is measured.
- `runDual`: locals `recomputeOnKeptFactors` and `keptAt`, a new `else if` branch at the loop top, and the two sites.

What the dual loop does now:
- Sites 1 (nothing to pivot on) and 2 (no usable entry): the old condition plus `keptAt != iterations`; `verifications += 1` as before; then a recomputation on kept factors if `keepsFactorsToConclude()`, else `forceRefactor`.
- The recomputation is the refactor branch without `refactorize()`: values, `checkResidual()`, duals, flips, shifts, then `keptAt = iterations`. A failing residual check builds the factorization afresh inside `checkResidual()`.
- If the factorization itself asks (`needsRefactor`) while a recomputation is pending, the refactor branch runs instead.
- Under `.afterRefactoring`, `keptAt` stays −1 and the path is the old one.
- The rejected-rows refactor is unchanged.

Tests in `HotStartTests+KeptFactors.swift`. The red run was made before any loop change: 28 issues in 4 tests.
- `aDualChildThatPivotsConcludesOnKeptFactors`: red 21, now green.
- `afterRefactoringIsTheEngineBeforeTheStep` (`.dual`): green at once by its nature. The 12 records per method (status, iterations, factorizations, objective bits, a digest of x, y, d and the basis) were taken with the four engine files equal to the step-6 snap. The primal records are in the file for step 8.
- `aSolveErrorAboveTheToleranceRefactors` (tolerance −1): green at once on the stub; it needs its mutant.
- `theDefaultConclusionIsOnKeptFactors`: green at once.
- `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors`: red 2, now green. One planted failure gives exactly one factorization and is used up.
- `aConclusionOnKeptFactorsIsTakenOnRecomputedValues`: red 2, now green.
- `theUpdatesCarriedOverAPlungeStopAtTheInterval` (interval 8): red 3, now green.

Your four points:
- Review files: both copied in. `theResidualCheckComesDueAcrossHotStarts` is green; the recomputation resets the count only through `checkResidual()`, which runs the check.
- The `loadBasis` comment is corrected as you wrote it.
- What stands between an error in B⁻ᵀ and "optimal": only the backward solve of the measure, at most 50 sampled entries at 1e-8. The residual check reads B·x_B only. I did not read the driver's checks after the loop for this question.
- For step 9: `aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` and line 861 above must be restated.

Brief points 3 and 4:
- The loop ends: at one iteration count there is at most one recomputation on kept factors; any further verification there refactors, and the cap of 8 is shared. No test pins this by itself.
- Updates over a plunge are bounded by the factorization's interval and fill rule, read at every pass of a loop in whichever run. The interval test shows no run ends above 8 updates and at most one factorization per 8 child iterations.

Numbers on step 5's plunge:
- Before the step, 12 runs: dual 14 factorizations in 65 iterations, primal 14 in 114.
- Dual on kept factors: 1 factorization in the ten children (was 10). The 12-run total was not printed.

Owed:
- The four mutants of the brief for step 7; none was run.
- Step 8.
- The whole `ZTronLPSimplexTests` and lint on this state.

Do not apply `SPX-04.7-open` to the checkout alone: it changes the default of every dual run, and step 9's before-and-after is not made.
