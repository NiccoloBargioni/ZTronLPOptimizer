[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
## Review of group FJ-04 (Feasibility Jump: the run under a budget, the restarts, acceptance, determinism, a deadline)

**Scope and verdict.** I read the rows, §3.2, §8.1, §8.3, the diff, `FeasibilityJump.swift` and `IncumbentRule.swift` in full, `WorkGate`, the Lean cost model, and HiGHS's `HighsFeasibilityJump.cpp` and `feasibilityjump.hh`. I ran the filter in debug and in release, plus my two suites, six mutants and timing probes (the probes are now deleted). Each returned point passes `admits`, every run and search ends, and the arithmetic does not overflow. The group still has two defects that matter for HEU-01:
- A candidate's objective is not c·x of its point.
- After a stretch of cheap steps, the gate is read only many expensive steps late. In release this breaks `LatencyBounds` on a model of 200,257 nonzeros.

Source files were restored after every mutant and checked with `cmp` against `after/`. Nothing was repaired.

## Findings, most severe first

**1. Critical by the brief's rule ("an objective that is not the point's"). Defect.**
- **Where:** `FeasibilityJump.swift`, line 505 stores the running `objective`, which `move` keeps with `objective += c·delta` (line 414).
- **What happens:** a column that goes out to a large value and comes back leaves rounding in that sum. The model is x + 2e15·z ≥ 1e15, with x in [0.3, ∞) at cost 1 and z binary. x jumps to 1e15 and back to 0.3, then z repairs the row. The returned candidate (0.3, 1) is admitted with objective 0.25, but c·x is 0.3.
- **Further effects:** the list order and the 1e-4 rule also use the running value. The `Candidate` doc says "c·x there". HiGHS does not trust its running value: `trySolution` recomputes the objective.
- **Test:** `aCandidatesObjectiveIsTheCostOfItsPoint` fails with 8 issues (8 of 10 seeds), in debug and in release (`finding-1.log`).
- **Repair:** store c·x computed anew from the values when a candidate is stored (the n work for that is already charged), and order and filter on it.

**2. High. Defect (liveness, §3.2).**
- **Where:** `run` ticks once per step (line 273). `WorkGate` reads the clock only every `stride` ticks, a stride that doubles up to 64 while intervals are short and shrinks only at the next check.
- **What happens:** steps in one run differ in cost by four orders of magnitude. A move of a one-entry column costs 28 work; a candidate step recomputes every column (n + nnz + 1). After a stretch of cheap moves, a whole stride of candidate steps runs before the clock is read.
- **Model:** 257 cheap binaries, each alone in a row s ≥ 1, plus 50,000 binaries of cost +1 in 25,000 packing rows; 200,257 nonzeros. The deadline is placed 3.5 candidate steps after the first candidate step.
- **Measured:**

  | Build | Returned after the deadline | Candidate steps | Bound |
  |---|---|---|---|
  | Release | 492 ms | 47.4 (10.4 ms each) | `LatencyBounds.max` 200 ms |
  | Debug | 12.4 s and 27.5 s | 10.9 and 29.4 (0.93–1.13 s each) | 0.8 s |

- **Test:** `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` fails with 1 issue in debug and release (`finding-2.log`, `release.log`). It asserts the authors' own allowance: twice the uncuttable stretch plus 50 ms.
- **A first release attempt passed:** in `release-1.log` the deadline was half a step after the transition, and it fell inside the first step, because the cheap phase lasts about 1 ms, less than the noise of the first step. I moved it to 3.5 steps.
- **Repair:** tick, or force a `check()`, in proportion to the work done (inside the recompute-every-column loops and the row walk), not once per step.

**3. The authors' `aDeadlineEndsTheRun`: medium on its own (debug only). Confirmed, with a correction.**
- **Measured:** debug 1.6–1.75 s (green test under load). Release 0.8–44.8 ms, so it passes there.
- **Cause, confirmed:** a move on the dense model costs about 330,000 work (0.84–1.1 s debug, 9–24 ms release). It recomputes every column of the moved column's rows.
- **Correction:** the dense model is feasible at the start, so its first step is a candidate step. It recomputes every column twice: 451,535 work, 1.66 s debug, 16.9 ms release.
- **Longest stretches where the gate is not asked:**
  - the first step of a run from a feasible start: 2.9 s debug on a sparse 200,000-nonzero model;
  - between runs: the ended run's last step, then `admits` once per kept candidate (55–112 ms debug each, 0.25 ms release), `bestPoint()` (under 0.05 ms), and the new engine's start (26–177 ms debug, 0.17 ms release);
  - above all, the stride of finding 2: up to 64 steps.
- **A stop still pays the `admits` loop** for every candidate of the stopped run before the search returns.
- **What HEU-01.8 will meet:**
  - In debug, every model of at least 200,000 nonzeros has a first step of 1.2–2.9 s, and L1 cancels within the first 0.6 s, so it will fail.
  - In release, dense models pass, but cheap-then-costly models fail through finding 2.

**4. Medium. Defect.**
- **Where:** `run` keeps a candidate on objective alone, admitted or not (lines 282–286); `searchRecord` asks `admits` only afterwards (lines 364–370); each restart starts from that run's last candidate (line 373).
- **What happens:** a refused first candidate raises the run's bar. Every restart starts from it and finds it again first. A later admissible candidate that is not better by 1e-4 is lost. The root cause is that the run calls a row satisfied within 1e-7 absolute (line 830), while `admits` measures a row in its own units, here 1000 times tighter.
- **Test:** `anAdmissiblePointARunStoresIsNotLostBehindARefusedOne`. After 19 runs the search returns no point, although run 0 stored an admitted point of objective −1.00000000005 (1 issue, `finding-3.log`). The same mechanism can return a worse point instead of none.
- **Repair:** only admitted candidates raise a run's bar, and the restart starts from the best admitted point.

**5. Low. Defect, plus a sentence, plus the Lean check.**
- **What happens:** `stepWorkLimit` is false when a column has repeated entries in one row.
- **Test:** `oneStepAddsNoMoreThanItsLimitWhenAColumnRepeatsARow` builds the 1×1 matrix with 7 entries through the public `SparseCSC.init`. The first step adds 71 against a limit of 55, and a run of budget 8 ends at 78, above 63 (2 issues, `finding-4.log`).
- **Lean cost model:** checked line by line against the code (the `work +=` lines 220, 425, 501, 508, 531, 546, 739, 763; the pass stamps; the early return after a move). No line differs from the code. The one hypothesis outside the code is a correct transpose (`CompiledLP.init(transpose:)` does not check it).
- **Three comments state the bound without its hypothesis.** Corrected sentences:
  - Line 176: "The most that one `step()` adds to `work` when no column of `lp.a` has two stored entries in one row (true of every matrix built by `SparseCSC.fromTriplets` or `compile`): …; with D the most stored entries a column has in one row, the bound is samples + n + m + (3 + D)·nnz."
  - Line 255: "…so `work` at return is below `budget + stepWorkLimit` when no column has two stored entries in one row and the budget is above −(samples + n + m + 3·nnz);…"
  - Line 336: "…and below the budget plus `stepWorkLimit` when no column of `lp.a` has two stored entries in one row."
- **Repair:** use D in the limit, or merge or forbid repeats.

**6. Medium. Sentence.**
- Lines 342–343 of `searchRecord` say "a point the rule refuses is dropped and does not stand in the way of a later one". That is false within a run (finding 4).
- Corrected sentence: "a point the rule refuses is dropped and does not raise the bar of later runs; within its own run it does, and the next run starts from it when it was its run's last kept candidate."

**7. Low. Gap, closed.**
- **Mutant:** `feasibilityJumpMinimumImprovement` changed from 1e-4 to 1e-2 passes all 34 tests (`gap-1-mutant.log`).
- **Closed by:** `aCandidateIsKeptWhenItImprovesByTheRelativeMargin` (3 issues on the mutant, `gap-1-mutant-killed.log`; 35 green on the code, `gap-1-closed.log`).

**8. Confirmation: the author of step 4 reported a surviving mutant that does not survive the filter.**
- Leaving the run index out of the generator's seed is killed by `theGeneratorIsSeeded` (5 issues, `mutant-seeding-killed.log`).
- The same omission at the search's call site (`run: 0` at line 361) is killed by `restartsShareOneBudget` (5 issues, `mutant-search-index.log`).
- It survives `equalSeedsGiveEqualPoints` alone. My green test `twoRunsOfOneSeedStartTheirGeneratorsApart` also kills it (12 issues).

**9. Confirmation: the strict `>` of the stall rule is what makes the search end.**
- With `>=`, the model with no row and no column hangs `restartsShareOneBudget`. Patience is 0 once less than 4 is left, so a run stalls before any step at work 0 (`mutant-stall-at-or-above-hangs.log`; I killed the process).
- Clearing the journal behind `bestPoint()` is a mutant that is killed (`mutant-journal-not-cleared.log`).

**10. Low. Suspected, not shown.**
- Nothing is charged to the memory ledger: not a restart's new engine, and not the run's list of candidates (one copy of n values per kept candidate). §3.2 asks for it. The API has no ledger to test against.

## Not looked at, and found sound

**Not looked at:** I did not compile the Lean file (the rules allow no Lean). HEU-01 and FPR-02 do not exist yet. I did not test models with NaN data, crossed bounds or no feasible point inside `search`.

**Sound:**
- Every returned point is filtered by `admits`.
- `objective` excludes `c0`, as the doc says. A caller must use `lp.internalObjective(at:)` and then `reportedObjective`.
- `budget` handles 0, negative, NaN and +∞ (→ `Int.max`), with no overflow anywhere. At +∞ a search ends only on a stop or after about 2⁶¹ work, as documented.
- Models with no row and no column terminate.
- Under a feasible default start, the unit-violation drift (the authors' open finding) can only reset the stall clock spuriously, within the budget, or move `bestPoint()` by rounding.

**The tail of runs, measured on a sparse 200,000-nonzero model at effort 1:**
- The budget is 41,000,000. The search made 13 runs: 10.45M, 7.88M, 6.10M, 4.34M, 3.26M, 2.55M, 1.81M, 1.35M, 1.01M, 0.76M, 650,001, 650,001 and 200,000 work. It took 201 s in debug.
- Each restart pays 650,001 work (start plus a first step that recomputes everything twice). That is about 8.0M, or 19.5% of the budget.
- The last three runs (1.5M, 3.7%) do no search at all.
- **Against HiGHS:** HiGHS allows 1024·nnz in total and 256·nnz since the last improvement, and also counts an objective improvement as progress. Ours counts only unit-violation progress, so a feasible start always cuts each run at a quarter of what is left.

**Release run:** the filter is 35 green (33 authors' tests plus my 2). FJ-04.3 gives 200 of 200 where the row asks 150; FJ-04.4's counts are unchanged.

## Files I wrote
In the review copy, `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-FJ-04`:
- `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpReviewFindingTests4.swift`: 4 failing tests.
- `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests+ReviewGaps4.swift`: 2 green tests. A temporary probe was added and removed; `release-1.log` was run with it.

Both are copied under `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04/written/Tests/ZTronLPBranchAndBoundTests/`.

Logs, all in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/FJ-04/`:
- `baseline.log`
- `finding-1.log` to `finding-4.log`, `findings-suite-debug.log`
- `gap-1-mutant.log`, `gap-1-mutant-killed.log`, `gap-1-closed.log`
- `mutant-seeding-killed.log`, `mutant-search-index.log`, `mutant-stall-at-or-above-hangs.log`, `mutant-journal-not-cleared.log`
- `release-1.log`, `release.log`
