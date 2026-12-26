[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
# Repair report: FJ-04.R1 (findings 1, 2, 5, 6 of the FJ-04 review)

Both repairs are in, the two reviewer tests are green in debug and release and moved unchanged into the regular suite, and the state is snapped as `FJ-04.R1` (4 files). Only the lane was touched; nothing went into the repository. `WorkGate` is unchanged.

## What changed

File `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` unless said otherwise.

**Repair 1 (critical, finding 1) — `bumpWeights()`, lines 533–535.**
- A candidate's `objective` is now c·x summed anew over the columns when the candidate is stored. It no longer reads the running `objective`.
- The n work for that pass was already charged (`work += lp.n`), so the work count is unchanged.
- **What the bars compare now:** the run's bar (`candidates.last?.objective` in `run`), the search's bar and the list order (`searchRecord`) all read `Candidate.objective`, so all three use the fresh c·x. The stall rule (`unitViolation`) is untouched.
- **Who else read the running sum:** nobody in `Sources`. It is now written by `move` and `refreshTotals` and read only by tests (`totalsStayCurrent` and others).
- Comments corrected to match: the `Candidate` doc (104–111), the `bumpWeights` doc, the `improves` doc, and the `feasibilityJumpMinimumImprovement` doc in `Constants.swift`, which claimed protection from "the rounding of a running objective".

**Repair 2 (high, finding 2) — `run`, lines 283–296.**
- Before each step the run now calls `gate.check()` instead of `gate.tick()` once `checkInterval` work has been done since the last forced look. The count starts at 0, so the start's own work counts.
- Between two looks the run does less than `checkInterval` work plus one step, whatever the steps cost. A step is still not cut short.
- New `static var checkInterval` (176–177) and new constant `feasibilityJumpCheckInterval = 10_000` in the §8.3 section of `Constants.swift` (336–348), with where the value comes from.
- The doc of `run` (265–271) describes the rule.

**Comments only (findings 5 and 6).**
- `stepWorkLimit` (179–187), `run` (261–264) and `searchRecord` (359–360) now carry the hypothesis "no column has two stored entries in one row". They also give the bound with D and cite `verification/lean/FeasibilityJumpWork.lean`, `step_le_D` and `dup_counterexample`. The wording is the reviewer's, lightly fitted.
- `searchRecord` (366–368) now has the reviewer's sentence about a refused point.

**Tests.**
- New file `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests+Repair4.swift`: an extension of `FeasibilityJumpTests` holding `aCandidatesObjectiveIsTheCostOfItsPoint` and `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`, plus the private helper `reviewFindingModel()`, which only the second test uses. The bodies were checked with `diff` against the reviewer's written copy: identical.
- `FeasibilityJumpReviewFindingTests4.swift` keeps exactly its two other tests.
- I added no new test: the two red tests pin both repairs, and the order of the list under the new objective is already pinned by `returnedPointsAreAdmitted`.

## HiGHS lines followed

- **Repair 1:** `HighsFeasibilityJump.cpp` 134–135 hands the point to `trySolution`. `HighsMipSolverData.cpp` 222–246 (`trySolution`) sums `colCost(i) * solution[i]` anew and passes that objective on.
- **Repair 2:** `feasibilityjump.hh` 523 asks `user_terminate` at the top of every step. Lines 787–792 call the callback only when `totalEffort - effortAtLastCallback > CALLBACK_EFFORT` (500,000). I followed the mechanism (space the check by work since the last check).
- **Where I did not follow HiGHS:** its number. 500,000 work is about 20 ms in release but about 2 s in a debug build here, above the 0.8 s debug latency bound. 10,000 is under 0.5 ms in release and about 40 ms in debug. These timings come from the reviewer's measurements on this machine; that the value suits another machine is an inference.

## Red before, green after

Logs are in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.R1/`.

- **Red before** (`red-before.log`, debug, all five findings suites, 17 tests, 35 issues):
  - `aCandidatesObjectiveIsTheCostOfItsPoint() failed … with 8 issues`: "seed 0, candidate 0 at [0.3, 1.0]: the objective is 0.25, c·x is 0.3".
  - `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps() failed … with 1 issue`: "the search returned 11887.97 ms after its deadline, 10.9 candidate steps of 1086 ms; allowed 2222 ms".
- **Green after, debug** (`green-debug.log`): `Test run with 37 tests in 1 suite passed`, no warnings. The deadline test returned 484 ms after the deadline, 0.48 of a candidate step.
- **Green after, release** (`release.log`): `Test run with 37 tests in 1 suite passed`, no warnings. The deadline test returned 12.6 ms after the deadline (0.95 of a 13.3 ms candidate step), against 492 ms before and a bound of 200 ms. `returnedPointsAreAdmitted` is still 200 of 200.

## The two mutants

Both were run in debug and the source restored afterwards (`cmp` against the repaired copy: identical).

- **Mutant 1:** `objective: cost` back to `objective: objective`. Killed by `aCandidatesObjectiveIsTheCostOfItsPoint` with 8 issues (`mutant-1.log`).
- **Mutant 2:** `try await gate.check()` back to `try await gate.tick()`. Killed by `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` with 1 issue: returned 29,744 ms after the deadline, 24.4 candidate steps, allowed 2,485 ms (`mutant-2.log`).

## The findings suites after the repair

- **Debug** (`findings-after.log`): 15 tests red in 5 suites, 26 issues. This is the same set, with the same issue counts, as before minus the two moved tests: `FeasibilityJumpFindingTests` 6, `…ReviewFindingTests` 3, `…Tests2` 2, `…Tests3` 2, `…Tests4` 2.
- **`FeasibilityJumpReviewFindingTests4`:** `oneStepAddsNoMoreThanItsLimitWhenAColumnRepeatsARow` (2 issues) and `anAdmissiblePointARunStoresIsNotLostBehindARefusedOne` (1 issue) are both still red, not repaired and not weakened.
- **`aDeadlineEndsTheRun` (debug): still red**, 1092–1200 ms against 800 ms. Its lateness is one uncuttable step: the first step of a run from a feasible start recomputes every column twice (451,535 work). The repair looks between steps, not inside one. Cutting inside a step would need `step()` to consult the gate and leave a half-updated state, which is beyond this job.
- **Release** (`release-findings.log`): `aDeadlineEndsTheRun` passes there as before (2.4–11.6 ms against 200 ms). The other 14 are red, 21 issues.

## Noticed on the way

- **Needs Lean, not asserted as proved:** the sentence in the doc of `run` and of the constant that "between two looks the run does less than `checkInterval` work and one step more". It is a loop argument, shown only by the test.
- A stopped search still pays `admits` for the stopped run's candidates, and each restart's start, before or after the gate looks. That is the reviewer's finding 3, unchanged.
- Every run on a model of at least 10,000 nonzeros now forces a look before its first step, since the start's work already reaches the interval.
- No new defect found, so no new findings test was written.

## Cost

- Wall clock: about 8 minutes from the first repair command to the snap, of which 272 s was the release build and about 3 minutes debug builds and test runs. Both repairs were edited in one pass of about half a minute after the reading.
- I cannot see a token count.

## Snap

`steps/FJ-04.R1/files/` holds:
- `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`
- `Sources/ZTronLPBranchAndBound/Constants.swift`
- `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests+Repair4.swift`
- `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpReviewFindingTests4.swift`

