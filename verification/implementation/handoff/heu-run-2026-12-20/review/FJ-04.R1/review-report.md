# Review of repair FJ-04.R1 (Feasibility Jump: a candidate's objective, the gate's look by work)

I reviewed the repair only: `step.diff` (before → after), `FeasibilityJump.swift` (`Candidate`, `stepWorkLimit`, `run`, `improves`, `searchRecord`, `bumpWeights`), the new constant `feasibilityJumpCheckInterval`, `WorkGate.tick()`/`check()` (`Sources/ZTronLPNumerics/WorkGate.swift`), the two moved tests, and HiGHS `feasibilityjump.hh` (`user_terminate`, lines 783–793; `effortAtLastCallback` and `totalEffort` are members of the one solver, lines 456, 459) and `HighsFeasibilityJump.cpp` (one `solver.solve`, line 129). Everything ran in debug. I ran `FeasibilityJumpTests` (37 green before my files, 38 green with them), three mutants, and my two new tests. **Verdict:** both repairs are correct within a run, and the moved tests are the reviewer's own and each catches its repair being undone. One medium defect is left: the look by work is counted per run, so a chain of restarts can run past a raised stop with no look at all. There is also one misleading sentence and one test gap, which I closed.

## Findings

1. **Medium, defect (liveness across restarts).** `FeasibilityJump.swift` lines 285–295: `checkedAt` is a local of `run(budget:gate:)` that starts at 0 in every run. A run that ends below `checkInterval` work never forces a look. The next run starts counting again, and the `admits` passes and the engine start between the runs are not counted either. After the first candidate this chain is what every search ends with. Each later run starts feasible, cannot lower its unit violation below 0, and stalls after a quarter of what is left. So every run whose remaining budget is below about 4·`checkInterval` passes with the gate's own count alone.
   - **What should hold:** a raised stop ends the search within `checkInterval` work and one step, the aim the doc of `run` states.
   - **What happens:** take 2,000 binaries of cost +1, one row x0 ≤ 1, effort 0.039, a gate with a long count (127 ticks first, stride 64) and its flag raised before the search. The search makes 9 runs of 10012, 8010, 6008, 4006, 4006, 2004, 2004, 2004 and 2004 work, 40,058 in all, against 12,030 allowed. It ends at `.budget`. The gate's `checks` is 7 before and 7 after: not one look.
   - **Test:** `FeasibilityJumpReviewFindingTests5.aRaisedStopEndsTheSearchWithinTheIntervalAndAStepAcrossRestarts`, 1 issue (`finding-1.log`).
   - **Bound:** the miss is bounded, by about 4·`checkInterval` plus a step per run of the chain, and by the gate's 64 ticks. Liveness is not lost, which is why I graded it medium.
   - **HiGHS:** it keeps one effort counter for its single solve (`effortAtLastCallback`) and also calls `user_terminate` at every solution found.
   - **What a repair would have to do:** carry the work since the last forced look across the runs of a search, or force a look at each restart.

2. **Low, sentence.** In the doc of `run`, lines 267–269: "once `checkInterval` work has been done since the gate was last made to look, or since the run's start was built".
   - **What is true:** the count includes the start's own work (`checkedAt = 0` while `work` starts at `lp.nnz`; the code's comment on line 285 says "the start's work counts"). "Since the run's start was built" reads as counting from after the start, which is the mutant of gap 1.
   - **Corrected:** "once `checkInterval` work has been done since the gate was last made to look, or since the run began, the work of building its start included, `gate.check()` makes it look whatever its count."

3. **Gap, closed.** Mutant `var checkedAt = 0` → `var checkedAt = work` (the start's work not counted). All 37 tests of `FeasibilityJumpTests` passed it.
   - **Closing test:** `FeasibilityJumpTests.aStopBeforeTheSearchEndsTheFirstRunAtItsStartWhenTheStartReachesTheInterval`, in `FeasibilityJumpTests+ReviewGaps5.swift`.
   - **Input:** `checkInterval` binaries, each alone in a row; the flag raised before the search; the gate's count long.
   - **Expected:** run 0 is stopped at its start's work, 10,000, with no step and no candidate.
   - **On the mutant:** it failed with 2 issues; run 0 went on to 40,001 work and stored a candidate (`gap-1-mutant.log`; only this test failed of 38). It is green on the restored code (`gap-1-closed.log`, 38 passed).

## The four questions

1. **Repair 1.** The fresh sum is taken over `values` at the moment of the candidate, before any recompute; recomputing does not move a column, so it is the stored point.
   - Every comparison with a candidate's objective now meets another candidate's fresh c·x, or +∞: the run's bar `candidates.last?.objective` (line 306), `improves`, the search's `best` (lines 391, 395, admitted candidates only), and the list order. The next run starts from `candidates.last?.values`, a point, not a sum.
   - Nothing in `Sources` reads the running `objective` any more. Only `refreshTotals`, `move` and tests touch it. No running sum stands in for a fresh one anywhere.
   - **Work:** the new pass is not charged separately. The existing `work += lp.n` now pays for the copy of `values` and the sum together. That stays within the documented count ("by the number of columns for a candidate") and `stepWorkLimit`, so it is a line, not a finding.
   - Mutant 1 (`objective: cost` → `objective: objective`) is killed by `aCandidatesObjectiveIsTheCostOfItsPoint` with 8 issues (`mutant-1.log`). `returnedPointsAreAdmitted` does not see it.

2. **Repair 2.** `check()` resets `countdown` to `stride` and adapts `stride` from the time since `lastCheck`, so calling it in place of `tick()` leaves the gate's count right for the ticks that follow. A forced look only adds looks.
   - **Within a run, the removed sentence is true.** A forced look comes before the first step that begins at `work ≥ checkedAt + checkInterval`, and the step before it began below that. So between two consecutive looks a run does less than `checkInterval` work plus one step (that step, which with repeated row entries may exceed `stepWorkLimit`). Looks driven by ticks only shorten the span. A large jump of `work` in one step is followed by a forced look before the next step.
   - **At the run's start:** with `nnz ≥ checkInterval` the look comes before the first step (gap 1).
   - **Across a restart:** false at the level of the search. `checkedAt` is per run, and the `admits` passes and engine starts pass unseen (finding 1).
   - **Clock:** nothing new depends on it in deterministic use. `check()` reads the clock as the slow path of `tick()` did, and the results depend on the gate only through the moment of a stop. Only the gate's `checks`, `stride` and `yields` change, which is timing for later users of the same gate.

3. **Comments.**
   - The doc of `Candidate`, the doc of `improves`, the doc of `bumpWeights`, the new `searchRecord` sentences on a refused point and on the bound, and `stepWorkLimit` are true of the code. `fromTriplets` sums duplicates, per its doc in `SparseCSC.swift` line 75.
   - The bound in the doc of `run` with the budget above −(samples + n + m + 3·nnz) checks: nnz < budget + stepWorkLimit holds exactly for those budgets.
   - The numbers in the doc of `feasibilityJumpCheckInterval` check: 10,000/250,515 × 10.4 ms = 0.42 ms, and × about 1 s = 40 ms; 500,000 work is 20.8 ms. HiGHS line 787 is `CALLBACK_EFFORT`.
   - The one misleading sentence is finding 2. "64 costly steps then pass" should strictly read "up to 64"; that is style, not reported.

4. **Tests.**
   - Both moved bodies and `reviewFindingModel()` are identical to `before/` (by `diff` of the extracted bodies).
   - Mutant 1 is killed (above).
   - Mutant 2 (`gate.check()` → `gate.tick()`) is killed by `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` with 1 issue: the search returned 29,879 ms after the deadline, 22.8 candidate steps (`mutant-2.log`).
   - The one gap I found is closed (finding 3). Every mutant was restored by `cp` from `after/`, and `Sources` of the copy equals `after/` (`cmp`).

## Not checked

- No release build.
- The Lean claims cited in the comments (`step_le_D`, `dup_counterexample`).
- The rest of group FJ-04.
- Whether HiGHS's inner `solve` restarts.
- The uncounted n + m of an engine start (it charges nnz only), which predates the repair.

## Counts

- 3 findings: 1 defect (medium), 1 sentence (low), 1 gap (closed).
- My own tests settle 2 of them: the defect by a failing test and the gap by a green one. The sentence needs no test.

## Files written

- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-FJ-04.R1/Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpReviewFindingTests5.swift`
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-FJ-04.R1/Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests+ReviewGaps5.swift`
- Copies of both under `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04.R1/delivered/Tests/ZTronLPBranchAndBoundTests/`
- Logs in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04.R1/`: `baseline-FeasibilityJumpTests.log`, `finding-1.log`, `mutant-1.log`, `mutant-2.log`, `gap-1-mutant.log`, `gap-1-closed.log`, and this `review-report.md`.
