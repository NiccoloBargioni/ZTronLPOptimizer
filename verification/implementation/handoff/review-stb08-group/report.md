# Review of group STB-08 (stability corpus tests, STB-08.1 to STB-08.4)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · medium, as the row of STB-08.4 names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-08.4` (its paths are that snapshot's). Its three scripts are in `models/` beside this file.*

---

**Counts:** 3 defects (2 traced, 1 suspected), 1 unsound claim (in the test helper), 5 test gaps, 2 wording. **Verdict:** the group does what its four rows say. The helper, the skip, `#if !DEBUG` and the 7 tests of the main suite are right as they stand. The 3 red tests point at real solver defects. One test line (finding 1) would keep a correctly repaired instance red, so it should be fixed before osun or cinca moves to the main suite.

Read-only review. Nothing was run. Scratch scripts are in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-08-4-group/work/`:
- `sizes.py`, `aat.py`, `coef.py`: they read the corpus zip to get instance sizes, the density of the normal equations and the coefficient ranges.

Line numbers refer to the frozen tree `tree/`. Paths below are short:
- Test files: `Tests/ZTronLPIntegrationTests/…`
- Source files: `Sources/…`

## Findings, most severe first

**1. Unsound claim (test helper): line 132 fails on a point that satisfies every row.**
- *Where:* `MIPLIB2017StabilityTests.swift:101` and `:132`.
- *What the code does:* `worstRow` returns the raw `max(rl−a, a−ru)`, which is negative when every row holds with slack. `CompiledLP.maxViolation` starts from 0 (`CompiledLP.swift:226-229`). So `violation.rows == worst.excess` compares 0 with a negative number. *Traced.*
- *Scenario:* a repaired osun vertex whose tight rows round to activity −1e-17 inside their bounds. `violation.rows` is 0, `worst.excess` is −1e-17, and the test fails although no row is missed. The green cases pass today only because their worst excesses are positive (5.8e-11, 2.7e-13).
- *Test that would show it:* run `checkAcceptedPoint`'s comparison on `gt2` at a strictly interior feasible point. It records an issue.
- *Repair:* line 101 becomes `max(0, lp.rl[i] - activity[i], activity[i] - lp.ru[i])`. No cost.

**2. Defect: `shiftreg5-1` comes back `.optimal`, with `bound` equal to its objective, although the interior point is 0.584 above an optimum it cannot beat.**
- *Where:* `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, lines 289-293, 305, 310-311 and 330-334. *Traced.*
- *Path:* the worker converges (33 iterations), so the code passes `case .converged` (line 203). `crossover == .lite` skips the answer check at line 265. Line 290 builds `interior` with `bound: interiorObjective`. The crossover ends with `noSolution(stoppedBy: timeLimit)`. That is not `.optimal`, and `unexplainedViolation(interiorX)` is 0, so the code takes the `else` at 330. The text at line 331 matches the measured warning word for word. The status stays `.optimal`, and the bound is the interior objective.
- *Why the bound is the objective:* row STB-03.4 decided "An answer of `.optimal` keeps its objective as its bound, also where the interior solution is returned beside a stopped crossover". `CheckedBoundTests+Gaps.swift:529` pins that (`bound == objectiveValue`). §4.4 and §4.1 say the opposite: "a bound is computed from the duals, never read off an objective", and `optimal` (LP) is checked by `InteriorPoint+AnswerCheck`. STB-03.4 itself says a stopped run's bound is `dualBound` of the iterate's duals (`stoppedBound`, line 154).
- *Is `.optimal` right?* No. 520.2562364680399 is the optimum of the integer problem, so the LP relaxation optimum is at most that. The returned point is at least 0.5837 above it, a relative gap of 1.1e-3 against `ipmResidual` = 1e-8. "Converged" here is only the worker's relative test on the shifted, scaled standard form (`IPMWorker.swift:731`, `:739`). The check that would refuse the point, `answerRejection` with its `InteriorPointCheck` gap test, runs only for `crossover == .none` (line 265).
- *Repair:* add `|| answerRejection(of: outcome, presolve: pre, original: original) != nil` to the condition at 310-311. The run then goes through `answer(forCrossover:)` and gets `stoppedBound`, which is ≤ the optimum by weak duality, subject to the open `dualBound` findings. The text at line 320 needs a variant for a gap failure.
- *Will the gap test refuse shiftreg?* Suspected yes. Its allowance is (n+m+2)·ε·Σ|terms| ≈ 1.8e-11·Σ|terms|. It hides 0.58 only if the dual terms sum past 3.3e10 (computed inline).
- *Cost to a healthy case:* an interior point whose gap on the problem as given exceeds 1e-8·(1+|obj|), beside a stopped or failed crossover, becomes `.noSolution` instead of `.optimal`. `CheckedBoundTests+Gaps.swift:521` asserts the text "violates the problem as given" on that branch and would need the new text.
- *Test that would show it with no corpus:* the stall model of `StoppedCrossoverTests` with column bounds of ±1e9, cancelled at the converging iteration. Assert that `status == .optimal` implies `objectiveValue ≤ optimum + 1e-6·(1+|optimum|)`.

**3. Defect: the crossover's vertex is returned `.optimal` without the §4.1/§4.2 check on the problem before scaling (`neos-3135526-osun` always, `neos-3421095-cinca` on its bad runs).**
- *Where:* `InteriorPoint.swift:302-309` and `runCrossover` at `:410-421`. *Traced* that the check is absent; *suspected* that adding it repairs both instances.
- *What the code does:* `runCrossover` runs the engine on the IPM's scaled copy (`given: reduced`) and goes straight to `postsolvedWithRoundingFloorWarning`. `Simplex.solveReduced` (`Simplex.swift:344-352`) has the measure and the second run in between. Line 306 then takes any `.optimal` crossover as the answer.
- *osun:* R1288 has a single term, so t = 5.4e-5 and the allowance is 1e-7·max(1, t) = 1e-7. The miss of 5.375e-5 is 537 times that.
- *cinca:* the bad rows have floors of 3e-14 to 1.5e-11, so t is about 30 to 2e4 and the allowance is at most 2e-3, against misses of 47 to 107. Both would be flagged if the rows survive presolve as they are.
- *Repair:* between 413 and 418:
  - `if outcome.status == .optimal, let v = Simplex.unscaledViolation(of: outcome, on: reduced, tolerances: tolerances) { …warn(Simplex.unscaledWarning(v)); outcome = try await strategy.secondRun(first: outcome, on: reduced, context: context, sink: sink, gate: &gate, faults: SimplexFaultInjection()) }`
  - `outcome` becomes `var`.
  - `unscaledViolation` and `unscaledWarning` (`Simplex+UnscaledCheck.swift:33`, `:119`) must become `package`. `secondRun` already is.
- *Cost to a healthy case:* one O(nnz) measure. A near-miss vertex keeps its answer with a warning (the §4.2 table).
- *Second suspect for cinca, in the engine:* `answerCheck` (`SimplexEngine+Driver.swift:1089`, `:1096`) takes `primalScale` as the largest row-magnitude sum over all rows, times 1e4·ε. cinca has 96 rows with coefficients of −1e17 (R0169…), so one big-M row widens every row's allowance. That check is what lets `standOnUpdatedAnswer` (`:1024-1040`) return an "optimal" answer on the bad runs that carry the "refinement could not repair it" warning.
- *Test that would show it:* the osun test as it stands. Also a crossover-level test with a planted row of one term 1e-4 and a column scale of 1e-4, asserting that `violation.rows ≤ 1e-7·max(1, t)` or that the status is not `.optimal`.

**4. Defect, suspected: cinca's interior iterate differs from run to run inside Accelerate, not in package code.**
- *Ruled out, traced:*
  - `normalMatrixValues` (`IPMWorker.swift:369`) uses 1 block when m < 2000. cinca has 1,218 rows.
  - Where there are several blocks, each block owns its accumulator (`:372`), and entry (i, j) is summed in a fixed p/q order.
  - `parallelBlocks` (`Sources/ZTronLPNumerics/Concurrency.swift:79-104`) assigns blocks in a fixed pattern and returns results by block index, not completion order.
  - `blocks` comes from `threads` = `activeProcessorCount` (`Strategy.swift:175`), not from free cores. The budget's grant only changes which task runs which block.
  - The matvecs (`Sparse.swift:16-60`) are in-tree loops below 1e5 nonzeros.
- *What is left:* the normal equations are sparse (lower triangle 1.7% dense, `aat.py`), so `useDense` is false. Every factor and solve goes through Accelerate's `SparseFactor`/`SparseRefactor`/`SparseSolve` (`Sparse.swift:273`, `:276`, `:312`, called from `IPMWorker.swift:454`, `:500`). These run on Accelerate's own threads, whose summation order can follow timing. `Strategy.swift:153-156` already says the package does not bound them and that only the process-wide `VECLIB_MAXIMUM_THREADS` does.
- *Test that would show it:*
  - Factor and solve one fixed 1,218-row pattern matrix 50 times in a process while other tasks load the CPU, and compare the solutions bit for bit.
  - Run the cinca test 14 times under `VECLIB_MAXIMUM_THREADS=1`. If every run is the same, Accelerate's threads are the cause.
- *Repair:* none local. Either the environment variable, set before the first Accelerate call and process-wide, or a Cholesky written in the package. Repair 3 makes the answer correct whichever iterate arrives.

**5. Test gap: `theTemporaryDirectoryIsRemoved` is flaky when the finding suite runs at the same time.**
- *Where:* `MIPLIB2017StabilityTests.swift:36-44`, and the claim at `:9-10`.
- *What happens:* `.serialized` orders tests within one suite only. With both filters, or a whole-target `swift test -c release`, a `miplib2017-*` directory from a read in `MIPLIB2017StabilityFindingTests` can appear between `before` and `after`.
- *Also:* only the success path is exercised. The test named `aNameThatIsNotAMemberThrows` throws before the directory exists. Two-line mutant that passes: drop the `defer` at `MIPLIB2017Corpus.swift:52`, and remove the directory explicitly after a successful `MPSFormat.read`.
- *Repair:* a `temporaryRoot: URL` parameter on `instance`. The test passes a fresh folder and expects it empty, also after a read that fails (for example, a member that is not gzip). No cost.

**6. Test gap: `ab67IsNotANumericalFailure` passes on a wrong claim or an iteration-limit stop.**
- *Where:* `MIPLIB2017StabilityTests.swift:78-80`.
- *Mutant that passes:* the engine answers `.unbounded`, `.infeasible` or `.noSolution(stoppedBy: .iterationLimit)`.
- *Context:* §10 asks for "the answer it must give". The MIP optimum is −11186253442 and the measured relaxation is −11552655490.99, which is consistent.
- *Suggested assertion:* `result.status == .optimal`, `objectiveValue ≤ −11186253442·(1 − 1e-9)`, and at least `stopReason == nil` instead of `!= .timeLimit`.

**7. Test gap: `aStoppedRunClaimsNoBoundAboveTheOptimum` does not check that the run stopped.**
- *Where:* `MIPLIB2017StabilityFindingTests.swift:43-54`.
- *Scenario:* on a machine where the crossover finishes in 60 s, line 330 is never reached. The test is green with defect 2 still in the code.
- *Repair:* add `#expect(result.crossover?.status.stopReason == .timeLimit || result.status.stopReason == .timeLimit)`, or hold the branch with the corpus-free test of finding 2.

**8. Test gap: the "or the warning naming that row" alternative has never been seen green, and the five-run cinca test is probabilistic.**
- *Warning alternative:* no case of the main suite enters lines 133-136. Mutant that passes all 7 green tests and keeps the 3 red: append `&& false` inside the `contains` at line 135.
- *Five runs (`:31-35`):* as a guard after the repair it is sound, because any bad run fails it. As evidence of the defect it is weak.
  - With p = 0.5 bad, it misses 1 in 32.
  - The author's 9-run diagnostic at load 95 had 0 bad.
  - A green run of it is not proof of a repair. Ten runs, or the `VECLIB_MAXIMUM_THREADS` diagnostic of finding 4, would be firmer.

**9. Wording.**
- `MIPLIB2017StabilityFindingTests.swift:39-40` says the bound comes "from a crossover simplex that was stopped". It is the interior objective, returned beside that stopped simplex (line 290).
- `:28` gives floors "6e-14 to 3e-11". The second report measured 3e-14 to 1.5e-11.

## Found sound
- The helper runs `/usr/bin/unzip` and `/usr/bin/gunzip` by absolute path with no shell. The parent closes both pipe ends (`:75-76`). Both exit statuses are checked after both waits.
- `-Z1` reads to end of file before `waitUntilExit`, so there is no deadlock.
- The member is picked by basename. Pattern characters are escaped.
- The two `defer`s run in the right order: the file handle is closed, then the directory is removed.
- A missing zip gives `nil`. A missing member gives `.notAMember`, not `nil`.
- Both suites carry `.enabled(if: isAvailable, …)` as a suite trait, so a missing corpus reads as skipped, never as an early `return`.
- `#if !DEBUG` wraps all three files.
- `supportcase35IsBounded`: a stop at 120 s fails it, and a missing objective becomes NaN and fails.
- `checkAcceptedPoint`: a run with no point fails, and so does a record without `violation`. The threshold reads `Violation.reportThreshold`, not a literal. The named-row substring ends in " is exceeded by ", so "R12" cannot match "R128". A NaN activity fails at line 132.
- `aStoppedRunClaimsNoBoundAboveTheOptimum` asserts `.minimize` and lets `nil` pass, as the row says.

## For later steps of the group
- Fix line 101 (finding 1) before moving osun or cinca into the main suite. Otherwise a correct repair can stay red.
- Repair 2 changes the text that `CheckedBoundTests+Gaps.swift:521` asserts, and contradicts `:529`'s pinned `bound == objective` only where the gap fails.
- Repair 3 needs `package` on two `Simplex` statics. Its second run inherits `crossoverSimplex`'s `.primal` method and the solve's gate.

## For the owner
- Row STB-03.4 ("`.optimal` keeps its objective as its bound, also beside a stopped crossover") and row STB-08.4 / §4.4 ("never read off an objective") contradict each other on `shiftreg5-1`. Which stands?
- When the crossover stops, should an interior point that fails the as-given gap test be refused (`.noSolution` with the iterate's checked bound)? Or kept `.optimal` with bound = min(objective, checked bound)? The second refuses nothing healthy but keeps a false `.optimal`.
- Should the crossover's vertex get §4.2's measure and second run, as `Simplex.solve` does? Or should a vertex that fails fall back to the interior point when that point passes `answerRejection`?
- Does rule C9 bind the interior point, whose sparse Cholesky runs on Accelerate threads the package cannot control except through the process-wide `VECLIB_MAXIMUM_THREADS`?
- Should STB-08.2's `ab67-40-100` test assert the answer (`.optimal`, objective at or below the MIP optimum), as §10's "the answer it must give" reads, rather than only "not a numerical failure"?
