# The review of group CUT-11 (2026-12-17; Opus 5.5 · high). The reviewer's report, as received and saved by the session; its scratch files are beside this one

CUT-11 review (scratch copy: /private/tmp/claude-501/s/191039533918/scratchpad/pkgr)

VERDICT
- `extended`, `augmented` and `resolveBudget` match their rows and the Lean model. Probing 679 wide-scale re-solves turned up no wrong status and no false `.infeasible`.
- What CUT-12 gets back is weaker than the docs suggest. The point is unrefined (rows missed by up to 0.198 absolute). `dualBound` is missing on about 2% of optimal re-solves and once lies above the LP optimum. One re-solve hits its budget where a cold solve takes 37 pivots.
- Four mutants survive the 335 tests and change behaviour. I wrote a killing test for three of them and ran it.

FINDINGS (most severe first)
1. MEDIUM (high once CUT-12 prunes on it). `outcome.dualBound` can be above the LP optimum. Ran.
   - Instance: probe case t=43 with 8 cuts and cut spread 1e±3. The LP is `constructedOptimum(rows: 7, columns: 27, seed: 12445420129777051793)` with scaleSpread 6 and rangeRows. The cut bits are in `/private/tmp/claude-501/s/191039533918/scratchpad/review/work/probe.log` on the line "CUTS t=43 … k=8 cs=3.0".
   - Numbers: the re-solve is `.optimal` with dualBound 682316.0640. The primal simplex finds a point feasible to 1.2e-10 with objective 682315.4848. The bound is 0.579 too high (8.5e-7 relative).
   - Cause: `CompiledLP.dualBound` drops multipliers of 1.5e-9 or less that lean on an infinite bound. Here such a multiplier times an activity of about 4e8 contributes −0.579, exactly the excess. That is the known §13.17 item 13(b).
   - What CUT-11 adds: `SimplexEngine.makeOutcome` (SimplexEngine.swift:878) keeps only `.bound` and discards `droppedMultipliers`, so CUT-12 cannot tell a sound bound from an unsound one.
   - Failing test: `reviewDualBoundAboveTheOptimum`. Seen in 2 of 486 optimal re-solves.
2. MEDIUM. A re-solve can end `.iterationLimit` at 4,000 where a cold dual solve takes 37 pivots. Ran.
   - Instance: case t=87, seed 7043957764947059877, m=18, n=21, scaleSpread 6, freeColumns, 8 cuts.
   - The dual simplex goes into a primal clean-up after cost perturbation that never ends. With a limit of 1e5 it stops at the engine cap of 50,000 (49,988 clean-up iterations).
   - It is not the start's fault: an `.incremental` start (no perturbation) and `Perturbation.onStall` do the same. It is an engine defect that the extended basis exposes.
   - The outcome at the limit has objective 182044274.56, above the optimum 181785830.52, and no dualBound. CUT-12.3 would end the loop on it.
   - 1 of 679 cases.
3. MEDIUM. Without the refine and unscaled check, the point and objective are much looser than a whole solve's. Ran.
   - 11 of 648 optimal re-solves miss a row or bound of the LP as given by more than 1e-9 relative. Worst: 0.198 absolute and 4.6e-7 relative (case t=58, 8 cuts: 0.153 absolute, while the cold solve's point misses by 1.8e-12).
   - The objective is off by up to 8.5e-9 relative (0.025 absolute, below the optimum).
   - Cold dual solves: worst 3.6e-8 relative, 3 above 1e-9.
   - The 1e-9 objective check of `theResolveEqualsAColdSolve` only holds on the narrow-scale suite.
4. MEDIUM. `outcome.dualBound` is nil on 10 of 486 optimal re-solves (about 2%), case t=58 with 8 cuts among them. Ran. CUT-12's round bound and its stall rule need an answer for "no bound".
5. LOW. Mutants that survive the 335 tests and change behaviour. Ran.
   - M10: `iterationLimit: iterationLimit` (with nil the budget is lost: the engine cap of 50,000 applies and the refine runs). Killed by `reviewKillDefaultLimitIsTheBudget`: the t=87 case must end `.iterationLimit` at `resolveBudget`.
   - M13: an `.incremental` start in place of `.basis`. Killed by `reviewKillTheStartIsBasis`: on the t=43 case `resolve` takes the pivots of a `.basis` run (26), where `.incremental` takes 24.
   - M19: precondition changed to `appended > 0`. No test calls `resolve` with k = 0. Killed by `reviewKillNoRowsAppended` (the mutant traps).
   - M11: the budget computed from the LP before the rows. Differs only when m + n > 100 and the run reaches the budget. Not killed; no test built.
   - M15 (`Simplex(.primal).makeEngine` with `run(method: .dual)`) is equivalent: `strategy.method` is read only at init (SimplexEngine.swift:342).
   - Tests are in `/private/tmp/claude-501/s/191039533918/scratchpad/pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewKills.swift`. They read the cut bits from probe.log, so a durable version must embed them.
6. LOW. Doc claim at CutLoop.swift:61, "The start is `basis.extended(byRows:)`, dual feasible when `basis` is", is false in the engine's scaled space. Ran.
   - 27 of 679 extended starts (4.0%) are not dual feasible after bound flips. The same bases in their own LP's engine: 0.
   - Cause: `makeEngine` rescales the augmented LP, so E3's "same δ" does not carry over.
   - All 27 went through dual phase 1, and every answer was right.
7. LOW. The perturbed `.basis` start can cost pivots on wide-scale data: t=43 with 8 cuts takes 26 pivots, against 24 from `.incremental` or `.onStall`. Ran, one instance. "Costs no pivots" was measured on netlib only.
8. LOW. CutLoop.swift:66–72 lists the endings as optimal, infeasible, iterationLimit and numericalFailure, and omits `.unbounded`. It cannot be reached from a bounded root. Read. A thrown stop also discards the outcome, so the iterations of a stopped re-solve are lost to CUT-12.2's count. Read.
9. LOW. The precondition (CutLoop.swift:88) accepts silently a basis of another LP with fewer statuses. Ran: 4 of 4 tried, no warning, right objective, more pivots (3/2, 10/3, 9/3, 6/2). A negative k in `extended` is not checked and traps in `Array(repeating:count:)`. Read.

ANSWERS
1. Ran and read.
   - `extended`: old statuses, then k times `.basic`; the basic list gets n+m … n+m+k−1 appended. This matches the row and Lean's `Basis.extend`.
   - Gap: the Lean statuses have no `.fixed`, which optimal outcome bases carry (`cleanedStatuses`). Harmless, because `loadBasis` maps it.
   - `augmented`: the row is (columns, coefficients, lower, +∞), names cut<firstName…>. This matches CUT-11.2. The precondition is enforced by `appendingRows`.
   - `resolveBudget` = 4·max(1,000, 10(m+n)), with the augmented m. It matches CUT-11.3 and the node limit at BranchAndBound.swift:319.
   - Doc claims: the false one is 6. The exact-arithmetic claims (E1–E4) hold as stated. "Within the engine's tolerances on its scaled copy" is true but reads as tight; the unscaled numbers are in 3.
2. Ran.
   - `.stopped` is the only ending turned into a throw (M17 and M18 are killed). `SolverError.internalInconsistency` is the only other error.
   - `.cutoff` cannot happen (cutoff is nil). `.unbounded` cannot happen from a bounded root.
   - No ending is lost or mislabelled.
   - `.numericalFailure` is reachable from outside: case t=47 (seed 1597198932836863942, m=19, n=22, scaleSpread 6, 3 cuts with coefficients scaled 1e±3) returns `.numericalFailure("primal feasibility could not be maintained")` after 410 iterations, as an outcome. The cold dual and primal solves fail too. A test can reach it: `reviewNumericalFailureIsAnOutcome`.
   - Extreme cuts: coefficients 1e15 → optimal and right. 1e300 → `.infeasible`, which agrees with the cold solve.
3. Ran: 120 LPs (m 4–30, n 4–45, scaleSpread 2/3/4/6, every variant), 1, 3 or 8 cuts each, cut columns scaled 1 or 1e±3, 679 cases.
   - Extended start not dual feasible in the engine's space: 27 (4.0%). All 27 went through phase 1, all answers right.
   - Statuses: 648 optimal, 27 infeasible (all agreeing with the cold dual solve, none contradicted by an optimal primal), 3 numerical failures (the cold dual failed too), 1 iteration limit (finding 2).
   - No false `.infeasible`.
   - Objective against the cold solve: 2 cases off by more than 1e-9 relative (up to 8.5e-9), none by more than 1e-6.
4. Ran.
   - The point misses rows by up to 0.198 absolute / 4.6e-7 relative.
   - CUT-12 must not use `objective` as a bound; it is the basis's objective, measured 8.5e-9 below the optimum here and allowed to be above it.
   - It must not use `x` as a feasible or incumbent point without checking it on the LP as given. As the point to separate, it only skews efficacy; the validity of a Gomory cut does not depend on it.
   - `dualBound`: present on 476 of 486 optimal re-solves. It is sound only when nothing is dropped, and the outcome hides whether anything was (finding 1).
5. Ran.
   - Foreign basis with fewer statuses: silently extended, right answer, more pivots.
   - Singular basis (two equal columns): repaired, optimal 1.5 as the cold solve.
   - `basic` list and statuses disagreeing: the statuses win, optimal.
   - k = 0: 40 of 40 re-solves take 0 pivots. A basis of the augmented LP itself: 0 pivots.
   - More statuses than the LP has: the precondition traps (read).
6. Threads nil against 1: 0 of 679 differ bit for bit (status, iterations, objective, x, basis).
   - By reading, `makeEngine` never sets `engine.budget`, so the parallel paths (`budget != nil`) are never taken. The re-solve is serial whatever the threads, and nobody has to ask for a serial run.
   - Not checked with `context.accelerator` set (the primal's GPU scanner).
7. 21 mutants, run against the 335 tests:
   - Killed:
     - M01 numbering+1, M03 basic list not extended: `anExtendedBasisHasTheNewLogicalsBasic`.
     - M02 new logicals `.atLower`: 5 tests.
     - M04 cut order reversed, M05 name offset: `cutsBecomeRows`, `aSecondRoundsRowsGoUnderTheFirsts`.
     - M06 upper 1e30: `cutsBecomeRows`.
     - M07 floor 999, M08 node budgets 3: `theResolveBudgetIsFourNodeBudgets`.
     - M09 limit ignored: `aContradictoryRowMakesTheResolveInfeasible`.
     - M12 cold start, M22 start without the k rows: 4 tests each.
     - M14 primal method: 3 tests.
     - M17 no throw on stop, M18 always `.cancelled`: `aStopLeavesTheResolveAsItsSignal`.
     - M20 cutoff 0, M21 lower bound as upper: 5 and 7 tests.
   - Survived: M10, M11, M13, M19 (finding 5); M15 is equivalent.

NOT CHECKED
- Lean was not recompiled.
- Real Gomory or cover cuts (only synthetic violated rows).
- LPs with m + n above 100, and a kill test for M11.
- The accelerator/Metal path.
- How often the perturbed start costs pivots beyond the one instance.
- Out of the precondition: a cut with coefficients 1e-300 (x0+x2 ≥ 10) gives "optimal" objective 1.0 in both the re-solve and the cold solve, where the right answer is 20. `Cut.clean` is supposed to stop such cuts before they get there.

Files are in /private/tmp/claude-501/s/191039533918/scratchpad:
- Probe tests: pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewProbe.swift, ReviewProbe2.swift, ReviewProbe3.swift and ReviewKills.swift.
- Logs: review/work/probe.log, probe2.log, probe3.log and kills.log.
- Mutant results: review/work/mutants.txt, with per-mutant logs in review/work/mut/.

The scratch package sources are restored to their unmutated state.
