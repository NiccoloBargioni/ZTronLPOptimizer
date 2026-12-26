[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
SPX-04.6 is built and snapped; step 7 is not begun (no file changed after the snap, all 8 snapped files equal the lane). One thing needs your decision: the row's second test cannot hold as its parenthesis reads.

**Decision for you: row SPX-04.6's sentence "above 1e-8 when `head` names a column the factors were not built from" is false for one column.**
- The measure is a sample, as in HiGHS. With one wrong column, 3 of 60 trials stay at rounding level (basis 1 position 6; basis 2 positions 0 and 7; 1.1e-16 and 2.2e-16).
- I restated the row's test on the reading its name gives: `head` naming the all-logical basis over the factors of a solved basis. That is seen on 20 of 20.
- The one-column reading is a bare failing test in `HotStartFindingTests`, `theSolveErrorSeesOneColumnTheFactorsWereNotBuiltFrom`, red with 3 issues.
- Steps 7 and 8 do not rest on the sentence. If you want the row amended instead, it is a test-only change.

**SPX-04.6 — 186 s, snapped** (again after the finding). Folder: /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.6

Declarations, in `SimplexEngine.swift` before `// MARK: - Measures`:
- `static var solveErrorEntries: Int { SimplexConstants.solveErrorEntries }`
- `static var solveErrorSeed: UInt64 { SimplexConstants.solveErrorSeed }`
- `func factorSolveError() -> Double` (internal, not mutating)

In `Constants.swift`, new section `// MARK: - Conclusion on kept factors (§5.11)`:
- `static let solveErrorEntries = 50`
- `static let solveErrorSeed: UInt64 = 1`

Tests, in the new `HotStartTests+KeptFactors.swift`:
- `theSolveErrorOfAFreshFactorizationIsSmall`: 20 bases (6 to 23 rows, two of 122 and 123 so the 50 entries are reached), at most 1e-10.
- `theSolveErrorSeesFactorsOfAnotherBasis`: as restated above, and small again with `head` put back.
- `measuringTheSolveErrorLeavesTheEngineAsItWas` (both methods): every array an iteration reads is the same bit for bit, two calls give the same bits, and a child after a measure equals the child without it.
- Red on a stub returning NaN: 102 issues in 3 tests. Green: 31 tests in `HotStartTests` pass, no warnings.
- Lint in the lane: 24 lines, none in my files. No mutants run for this step.

Beside the row's letter:
- The indices come from a partial shuffle, not HiGHS's rejection loop, so the loop is bounded.
- Values are in (0, 1], never 0.
- A solve that returns a non-finite value gives `.infinity`. Swift's `max` would drop a NaN and report 0.
- The backward right-hand side is formed from `head` alone, column by column (cost: the nonzeros of the basis). HiGHS goes through its row-wise matrix.

**For steps 7 and 8, so it is not read twice**

HiGHS lines:
- `HEkk::rebuildRefactor`, `HEkk.cpp` 1991–2019. With a tolerance of 0 or less HiGHS does not measure and keeps the factors. Row 7's test "tolerance 0 gives the counts of `.afterRefactoring`" is the opposite, so the row wins there. An error of exactly 0.0 would still keep the factors under "at or below".
- A rebuild without reinversion recomputes the same things as one with it. Dual (`HEkkDual::rebuild`, 1036–1148): duals, correction of dual infeasibilities, primals, the infeasibility list, the objective. Primal (`HEkkPrimal::rebuild`, 716–805): primals, then phase-1 or phase-2 duals according to the infeasibilities found.
- What ends the loop: `finished = has_fresh_rebuild && !rebuildRefactor(reason)` (`HEkkDual.cpp` 684 and 950); the primal adds `num_flip_since_rebuild == 0` (`HEkkPrimal.cpp` 467 and 563). A pivot clears the flag (`HEkk::updatePivots`, 3158). "Infeasible" in the dual is accepted only on a fresh rebuild (`assessPossiblyDualUnbounded`, 3009). HiGHS measures twice per conclusion; once is enough here because the measure is deterministic.

Our sites:
- Dual 469–474 (nothing to pivot on) and 534–538 (no usable entry).
- Primal 793–796 (nothing prices out, both phases) and 844–847 (unbounded).
- The rejected-rows refactor (Dual 475–483) and the taboo reset (Primal 798–803) answer numerical trouble, not a conclusion; I would leave them alone.

The design I was about to build (untested):
- A loop-local `keptAt`, the iteration count at the last recomputation on kept factors. A site skips its verification when `keptAt == iterations`. Pivots and primal flips both raise `iterations`, which matches HiGHS's flag plus its flip count.
- Otherwise the site does `verifications += 1` as today. If the switch is `.onKeptFactors`, `keptAt != iterations` and `factorSolveError() <= tolerance`, it requests a recomputation; else `forceRefactor`.
- The recomputation is a new `else if` branch at the loop top: today's refactor branch without `refactorize()`. `checkResidual()` stays in it, so the residual rule of §6.3 still refactors a bad iterate.
- In the primal the residual disjunct stays as written: `(verifications < 8 && keptAt != iterations) || (phase == 2 && !residualIsAcceptable())`.
- Why the loop ends: at one iteration count there is at most one kept recomputation; any further verification there is a refactorization, which sets the updates to 0. The cap of 8 is shared.
- Under `.afterRefactoring`, `keptAt` stays −1 and no measure is made, so the path is today's.

Traps:
- A public init cannot default to an internal constant, so the tolerance needs a public static beside it, as `Simplex.denseBasisLimit` has. The row does not name one.
- The records for `afterRefactoringIsTheEngineBeforeTheStep` must be taken before the loops change.
- Step 5's plunge helpers are private to `HotStartTests.swift`; the new file needs its own.
- For "no check is dropped": `faults.failingResidualChecks = 1` on the first hot child after a refined root should give exactly 1 factorization and leave the fault consumed.

I cannot see my token or minute counts.
