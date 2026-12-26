[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
# Review of repair FJ-04.R1 (Feasibility Jump: a candidate's objective, the gate's look by work)

I reviewed the repair only: the diff, the repaired parts of `FeasibilityJump.swift`, the new constant, `WorkGate.tick()`/`check()` in `Sources/ZTronLPNumerics/WorkGate.swift`, the two moved tests, and HiGHS `feasibilityjump.hh` (`user_terminate`, lines 783–793; `effortAtLastCallback` and `totalEffort` are members of the one solver, lines 456, 459) and `HighsFeasibilityJump.cpp` (one `solver.solve`, line 129). Everything ran in debug. `FeasibilityJumpTests` is 37 green before my files and 38 green with them; I also ran three mutants and my two new tests.

**Verdict:** both repairs are correct within a run, and each moved test catches its repair being undone. One medium defect is left: the look by work is counted per run, so a chain of restarts can run past a raised stop without a single look. There is also one misleading sentence and one test gap, which I closed.

## Findings

1. **Medium, defect (liveness across restarts).** `FeasibilityJump.swift` lines 285–295: `checkedAt` is a local of `run(budget:gate:)` that starts at 0 in every run.
   - A run that ends below `checkInterval` work never forces a look, and the next run starts counting again. The `admits` passes and the engine start between runs are not counted either.
   - This chain is how every search ends once a candidate is found. Each later run starts feasible, cannot lower its unit violation below 0, and stalls after a quarter of what is left. So every run with less than about 4·`checkInterval` budget left relies on the gate's own count alone.
   - **Input:** 2,000 binaries of cost +1, one row x0 ≤ 1, effort 0.039. The gate is given a long count first (127 ticks, stride 64) and its flag is raised before the search.
   - **What happens:** the search makes 9 runs (10012, 8010, 6008, 4006, 4006, 2004, 2004, 2004, 2004 work), 40,058 in all, against 12,030 allowed. It ends at `.budget`, and the gate's `checks` count is 7 before and 7 after.
   - **Test:** `FeasibilityJumpReviewFindingTests5.aRaisedStopEndsTheSearchWithinTheIntervalAndAStepAcrossRestarts`, 1 issue (`finding-1.log`).
   - **Why medium:** the miss is bounded, by about 4·`checkInterval` plus a step per run of the chain, and by the gate's 64 ticks.
   - **HiGHS:** it keeps one effort counter for its single solve, and also calls `user_terminate` at every solution found.
   - **What a repair would have to do:** carry the work since the last forced look across the runs of a search, or force a look at each restart.

2. **Low, sentence.** The doc of `run`, lines 267–269, says "or since the run's start was built".
   - The code counts the start's own work: `checkedAt` is 0 while `work` starts at `lp.nnz`, and line 285 says "the start's work counts". The sentence reads as counting from after the start, which is exactly the mutant of finding 3.
   - **Corrected sentence:** "once `checkInterval` work has been done since the gate was last made to look, or since the run began, the work of building its start included, `gate.check()` makes it look whatever its count."

3. **Gap, closed.** The mutant `var checkedAt = 0` → `var checkedAt = work` passed all 37 tests.
   - **Closing test:** `FeasibilityJumpTests.aStopBeforeTheSearchEndsTheFirstRunAtItsStartWhenTheStartReachesTheInterval` (green). It uses `checkInterval` binaries, each alone in a row, with the flag raised before the search; run 0 must stop at its start's work of 10,000, with no step and no candidate.
   - On the mutant it fails with 2 issues: run 0 reaches 40,001 work and stores a candidate. It is the only one of 38 tests that fails (`gap-1-mutant.log`); green on the restored code (`gap-1-closed.log`).

## The four questions

1. **Repair 1.**
   - The fresh sum is taken over `values` when the candidate is stored, before any recompute. Recomputing moves no column, so this is the stored point.
   - Every comparison now uses candidates' fresh c·x (or +∞): the run's bar (line 306), `improves`, the search's `best` (lines 391 and 395, admitted candidates only), and the list order. The next run starts from a point, not a sum.
   - Nothing in `Sources` still reads the running `objective`.
   - **Work:** the new pass is not charged on its own. The existing `work += lp.n` now covers the copy of the point and the sum together. That stays within the documented count and `stepWorkLimit`, so I note it but do not count it as a finding.

2. **Repair 2.**
   - `check()` resets `countdown` to `stride` and adapts `stride` to the time since the last look, so calling it in place of `tick()` leaves the gate's count right for the ticks that follow.
   - **The removed sentence:** within a run I believe it, by the loop argument. A forced look comes before the first step that begins at `work ≥ checkedAt + checkInterval`, and the step before it began below that. So between two looks a run does less than `checkInterval` work plus one step. With repeated row entries that one step may exceed `stepWorkLimit`. Looks driven by ticks only shorten the span, and a large jump of `work` is followed by a look before the next step.
   - **At the run's start:** with nnz ≥ `checkInterval` the look comes before the first step (finding 3).
   - **Across a restart:** the sentence is false for the search as a whole (finding 1).
   - **Clock:** nothing new depends on it in deterministic use. Only the gate's `checks`, `stride` and `yields` change.

3. **Comments.**
   - True of the code as it stands: the docs of `Candidate`, `improves` and `bumpWeights`; the new sentences in `searchRecord`; and `stepWorkLimit`. `fromTriplets` sums duplicates, as `SparseCSC.swift` line 75 says.
   - The budget bound in the doc of `run` checks.
   - The constant's numbers check: 10,000 work is 0.42 ms optimized and 40 ms unoptimized, 500,000 work is 20.8 ms, and HiGHS line 787 is `CALLBACK_EFFORT`.
   - The only misleading sentence is finding 2.

4. **Tests.**
   - Both moved test bodies and `reviewFindingModel()` are identical to `before/`.
   - Mutant 1 (`objective: cost` → `objective: objective`) is killed by `aCandidatesObjectiveIsTheCostOfItsPoint` with 8 issues. `returnedPointsAreAdmitted` does not catch it.
   - Mutant 2 (`gate.check()` → `gate.tick()`) is killed by `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` with 1 issue: the search returned 29,879 ms late, 22.8 candidate steps.
   - Every mutant was restored with `cp`, and the copy's `Sources` equals `after/` (`cmp`).

## Not checked

- A release build.
- The Lean claims the comments cite (`step_le_D`, `dup_counterexample`).
- The rest of group FJ-04.
- Whether HiGHS's inner `solve` restarts.
- An engine start does n + m work beyond the nnz it charges; that predates the repair.

## Counts

- 3 findings: 1 defect (medium), 1 sentence (low), 1 gap (closed).
- My own tests settle 2 of them: the defect by a failing test, the gap by a green one.

## Files written

- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-FJ-04.R1/Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpReviewFindingTests5.swift`
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-FJ-04.R1/Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests+ReviewGaps5.swift`
- Copies of both in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04.R1/delivered/Tests/ZTronLPBranchAndBoundTests/`
- The report: `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04.R1/review-report.md`
- The logs, in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04.R1/`: `baseline-FeasibilityJumpTests.log`, `finding-1.log`, `mutant-1.log`, `mutant-2.log`, `gap-1-mutant.log`, `gap-1-closed.log`
