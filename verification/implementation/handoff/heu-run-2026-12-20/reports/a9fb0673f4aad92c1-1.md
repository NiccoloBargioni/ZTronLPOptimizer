[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
Report: FJ-04.4 and FJ-04.5 (test-only; no file under Sources/ changed)

Both steps are snapped. FJ-04.4 is green. FJ-04.5's own sentence ("returns within LatencyBounds") is not met in a debug build, so it is a finding. It is met in a release build. Details follow.

Seconds (wall clock, tests, mutants and the release relink included): FJ-04.4 166 s; FJ-04.5 about 180 s of my own work, plus a release relink and run of roughly 8 min of machine time outside it.

Files (all in the copy at /private/tmp/claude-501/s/225754098142/scratchpad/heu/fj):
- Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift (two tests appended above "Settled findings")
- Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift (imports ZTronLPNumerics and ZTronLPTestSupport added; one test appended)
- Snaps: /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.4 and /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.5. Each holds the two test files above. The FJ-04.5 snap is the later state of both files.
- FeasibilityJump.swift is unchanged and verified with `cmp` against steps/FJ-04.3. It was mutated twice and restored.

## FJ-04.4: `equalSeedsGiveEqualPoints`

**What it checks.** For 50 instances it runs `searchRecord` twice with one seed and once with another seed.
- The instances use the recipe of `returnedPointsAreAdmitted`, at effort 0.05.
- The two candidate lists must agree on `bitPattern` of every value and of every objective, and on count.
- `runs` (index, work, end) must be equal.
- It prints the counts that show its strength.

**Measurements (identical in debug and release):**
- Instances that returned a point: 50 of 50.
- Instances that returned more than one point: 50 of 50.
- Instances where a restart happened: 50 of 50.
- Instances where another seed gave another list: 38 of 50. The runs differed on 50 of 50.

**Assertions.** These are the measured counts, loosened a little, with the measurement in a comment: returned ≥ 45, several ≥ 45, restarted ≥ 45, differ ≥ 30.

**Effort.** I chose 0.05 for test time. At 0.1 the test took 28 s in debug, with an extra `search` call. At 0.05 it takes 11–13 s in debug and 0.3–0.5 s in release.

**There was no red run.** The code already existed, so the test was green at once.

**Mutants** (restored and checked with `cmp`; logs are mutant-seed.log and mutant-uniform.log in steps/FJ-04.4):
- `nextUniform` taking `Double.random(in: 0..<1)` is killed, with 22 issues.
- **Survivor:** the run index left out of the generator seed (state = `seed` alone) survives. Equal seeds still give equal lists, and the other-seed count stays at 38. A determinism test cannot see that runs share a stream. That property is already covered by the open finding `twoRunsOfOneSeedDoNotShareTheirDraws` for seed 0, but not as "the index is used". Nothing in my files asserts that two runs of one seed draw differently.

Green run: 32 tests, all passing (31 before, plus this one).

## FJ-04.5: `LatencyBounds`, the model, the finding, the green test

**`LatencyBounds` is not reachable.** It is an internal enum in the `ZTronLPLivenessTests` target. `ZTronLPBranchAndBoundTests` does not depend on that target.
- I copied its `max` numbers: 0.8 s in debug and 0.2 s in release, each times `LivenessHarness.instrumentationScale`. That scale is public in `ZTronLPTestSupport`.
- The copy is a local `latencyBound`, with a comment saying where it comes from.

**Model.** `InstanceGenerator.randomMILP(rows: 500, columns: 900, seed: 20, integerFraction: 1, upper: 1)` has 225,317 nonzeros (asserted `>= 200_000`). The effort is 100, so the deadline is what ends the search.

**Gate.** `WorkGate(deadline: Deadline.after(seconds: 0.050))`. Latency is measured from the deadline's `uptimeNanoseconds` to the return of the call, 5 attempts per run.

**The row's test, `aDeadlineEndsTheRun`, is in `FeasibilityJumpFindingTests` and is bare.** It uses the bound as the row states it.
- In debug it fails with 5 issues (the 5 attempts). The numbers are in its comment.
  - A first run measured 1584.6, 1737.8, 1762.4, 1859.0 and 1726.0 ms after the deadline.
  - Three later runs measured about 940–965 ms each; the log saved in the step folder reads 963.2, 958.9, 939.0, 964.6 and 957.1.
  - The bound is 800 ms.
- In release it passes: 10.2, 2.6, 9.5, 10.1 and 3.2 ms against 200 ms. The log is finding-aDeadlineEndsTheRun-release.log.

**Cause (measured with a throwaway probe, since deleted).** A step is not cut short.
- In debug, the engine's start takes 34 ms and the first step 1.3 s. Every later step costs 0.5–0.67 s, because a move recomputes every column of each of the moved column's rows, and these rows are dense.
- So the search returns when the step it is in is over: one step is about 0.6 s in debug, up to 1.3 s for the first.
- The release latency is 3–10 ms. The one release sample at 35 ms is from the green test.

**Judgement call for the session.** The debug failure is a property of the build kind: a debug step here costs 0.6–1.3 s against a debug bound of 0.8 s. I wrote it as a finding because the brief says not to tune the model or the bound to pass. The session decides whether the row should state a release-only size, a smaller model in debug, or a repair that ticks the gate inside a long step.

**The green test, `aDeadlineReturnsTheCandidatesFoundSoFar`, is in the main suite.**
- The model, deadline, attempts and gate are the same as the row's test.
- Each attempt asserts that the last run ended `.stopped`, that the search returned at or after the deadline, and that every returned point passes `IncumbentRule.admits` and the list is strictly ordered. It does not assert latency against `LatencyBounds`.
- Latency is asserted against a bound derived in the test: 2 × the time of an engine's start plus first step, measured by hand on the same model, plus 50 ms. This is "within one uncuttable stretch", stated as measured.
  - Debug: about 1.5 s by hand, allowed about 3.0 s, measured 1.03–1.19 s.
  - Release: about 24–30 ms by hand, allowed 98–110 ms, measured 2.6–35.2 ms. The one 35 ms sample is a third of the allowance, so a loaded machine could flake it. The slack is a constant `0.050`.
- A deadline already passed (`Deadline(uptimeNanoseconds: 0)`) returns with an empty list and `runs == [RunRecord(index 0, work 225317, .stopped)]`. The gate is asked before the first step, so only the start is paid.
  - That took 25–29 ms in debug and 0.17–0.32 ms in release.
  - It is asserted within the same derived allowance.
- I did not assert a prefix relation between a stopped list and an unstopped one. The stop's position is not known, and the unstopped search on this model is too costly. The honest statement is the empty list above.

**Totals.** Green run, debug: 33 tests, all passing (13.6 s). Release: 33 tests passing, the whole filter in 1.4 s after the relink. The finding fails in debug with 5 issues and passes in release.

## For the reviewer of the whole group

**What the two tests check, and what they cannot see:**
- The determinism test compares bit patterns and runs on 50 small models with several points and restarts each. It cannot see a seed that is ignored by the run index alone (the survivor above).
- It cannot see nondeterminism that appears only through a gate stop. A stop is the one place where the gate enters the result.
- The latency tests do not cover the other stretches named in the notes: `admits` per improving candidate, `bestPoint()`, and a candidate step. Only the engine's start and first step are measured by hand.
- The deadline is placed in the first or a later step of run 0 only. No test puts a stop in a restart, where a new engine's start is paid again.
- Latency numbers depend on the machine's load, because the Swift Testing filter runs tests in parallel. The finding's debug numbers moved between 0.94 s and 1.86 s on the same code.

**Surviving mutant.** Leaving the run index out of the generator's seeding survives `equalSeedsGiveEqualPoints`. The killed mutant is `Double.random` in `nextUniform`.

**Measured latencies.** All numbers are above. Debug is 0.94–1.86 s against 0.8 s, so the row's test fails. Release is 2.6–10.2 ms against 200 ms, so it passes.

**One more thing for the group review.** In a debug build, one step of a run on a model of 225,000 nonzeros costs 0.6 s, so a debug run of `search` on such a model is hard to stop. The gate is asked once per step.

Nothing else was noticed. Logs for FJ-04.4 (first.log, second.log, green.log, mutant-seed.log, mutant-uniform.log) are in steps/FJ-04.4; for FJ-04.5 (debug-first.log, debug.log, green.log, release.log, the three finding logs, release-time.log) in steps/FJ-04.5.
