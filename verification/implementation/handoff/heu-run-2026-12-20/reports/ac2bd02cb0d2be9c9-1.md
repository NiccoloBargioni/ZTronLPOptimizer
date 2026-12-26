[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
## SPX-04.5: snapped, but neither half of "Done when" holds as the row is written

Three things need your decision before this step can be called done.

**1. The row's inequality is false when summed over the plunge.**
- Every hot child that pivots builds exactly one factorization, at its end and never at its start.
- Dual: 12 factorizations over the root and ten children in 64 iterations; the row allows 1 + 64/100 = 1.
- Primal: 12 in 111 iterations; the row allows 2.
- The root alone builds 2. So the 1 cannot be "the root's".
- Cause: both loops refactor before concluding whenever the factorization carries updates (`SimplexEngine+Dual.swift` 469–474; `SimplexEngine+Primal.swift` 793–796 and 844–847). That code predates this group.
- The probe showed the same on 36 models (12×24, 20×40, 30×60; seeds 1–12) with both methods: 1 per hot child, 2 for the cold one.
- HiGHS does not pay this by default: `HEkk::rebuildRefactor` (`highs/simplex/HEkk.cpp` 1991) skips the refactor on a possibly-optimal rebuild because `no_unnecessary_rebuild_refactor` defaults to true (`HighsOptions.h` 1672).
- As it stands, §11.1's measure for X-01 (fewer than 0.2 refactorizations per node) cannot be met either.

**What I asserted instead.** Per child run: `outcome.refactorizations <= 1 + outcome.iterations / interval`. That holds, and a cold child fails it (2 > 1). The summed reading is a bare failing test in the findings suite. If you want the summed reading in the row's test, the row or the engine has to change first.

**2. `ZTronLPBranchAndBoundTests` is not the same before and after the hot path.**
Two tests outside any findings suite newly fail, in `BranchAndBoundCutWiringTests` (`BranchAndBoundTests+Cuts.swift`, not my file, untouched):
- `theTreeStartsFromTheNumbersOfTheLoopsLastReSolve`, 1 issue: seed 7003, primal, 54 LP iterations against a recorded 56.
- `aSearchWithoutCutsIsWhatItWasBeforeTheLoop`, 2 issues: random 10×40, primal, 3241 against a recorded 3190, with cuts left out and written out.

Status, objective and node counts are unchanged, and every dual row is unchanged. Only primal iteration totals moved. That fits step 3's note that `devex` now restarts at every hot start; I did not verify the cause. The first test's own comment calls its numbers "records, not laws". Whether to re-record or treat as a regression is yours.

**3. The 8-minute budget.** The first snap came 305 s after the step began, reading included. Everything after that was mutants, the finding and suite runs.

---

### The step
- **Id:** SPX-04.5. Snapped twice (the second time with the findings file).
- **Sources:** none changed. All five engine files compare equal to the step-4 snap.
- **Changed:** `Tests/ZTronLPSimplexTests/HotStartTests.swift` (lines 1–717 untouched, 215 appended) and `HotStartFindingTests.swift` (one test appended).
- **Red:** none; the code existed and I did not manufacture one. The first run failed only on the summed inequality (2 issues, in `probe.log`).
- **Green:** 21 tests in `HotStartTests` (18 before), 0 issues, no warnings.

### Tests added to `HotStartTests` (each for `.primal` and `.dual`)
Model: `randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)`. The plunge branches the first fractional column down at each level; children pivot 1 to 13 times.

- **`aPlungeOfDepth10RefactorsNothingAtNodeStarts`**
  - Each child's parent is the previous outcome's basis, and each child has one more change.
  - Counters at the end of depth 10: `hotStarts == 10`, `coldStarts == 0`.
  - `prepare` alone builds no factorization and leaves `hasFactor` and the update count as they were.
  - The child's run stopped at iteration 0 has `refactorizations == 0`.
  - Every child is optimal with `iterations > 0`.
  - Each child equals the same child on a fresh engine, which is counted cold and builds more factorizations than the hot one.
  - The per-run inequality above.
- **`aNodeAfterBacktrackingStartsColdAndEqualsTheNodeSolvedAlone`**
  - After depth 10, the up-child of depth 5 from depth 5's basis: not held, the factorization is dropped by `prepare`, exactly one factorization before the first iteration.
  - `hotStarts == 10`, `coldStarts == 1`; answer equals a fresh engine's.
  - The next start from its own basis is hot again (11 and 1).
- **`twoEnginesWithTheSamePlungeEndWithTheSameBits`**
  - Twelve outcomes (root, ten children, the backtracking node) and the engines' end state, compared bit for bit.

**Interval:** read from the engine's factorization (`DenseLUBasis.refactorInterval` or `SparseQRBasis.refactorInterval`, here 100). It is not in the `BasisFactorization` protocol, hence the cast. No number is written in the test.

**"Refactorizations"** is the engine's per-run counter, reset by `run`; it counts each `refactorize()` call plus the fresh factoring in `refineResidual`.

**Beside the row's letter:** `SimplexEngine` is noncopyable, so the start is observed on engines that replay the same history. That rests on the engine's determinism, which the third test asserts. The main engine's counters therefore see each node once.

### Mutants
Each was put back from `steps/SPX-04.4/files` and checked with `cmp` (all 0). Logs are `mutant-N.log` and `mutant-N.diff`.

| Mutant | Kills among my tests | Survives among my tests |
|---|---|---|
| 1. Hot start drops the factorization | row's test (80 issues) | backtrack, bits |
| 2. Hot start counted in `coldStarts` | row's test (4), backtrack (8) | bits |
| 3. Cold start counted in `hotStarts` | row's test (20), backtrack (10) | bits |
| 4. Hot start sets `dse` to 1 by a coin | bits, dual case only | row's test, backtrack, bits primal case |

### Finding
`aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations` in `HotStartFindingTests`: red with 2 issues (dual and primal), not repaired. Its log was taken before a comment-only edit, so its line number is off by one.

### The branch-and-bound target
- **Before** (seven files of `review/SPX-04.3/before`): 969 tests, 265 issues (28 known), 167 failure lines.
- **After** (step-4 files, then mine, `cmp` and sha256 OK): 267 issues in the first run, 266 in the second.
- **Time:** a run is 45 to 67 s of tests, about 110 s with the build.
- **Determinism:** `DeterminismAcrossThreadsTests` (2 tests) and `BranchAndBoundDeterminismTests` pass before and in both after runs. So do `theDeterministicRestartMovesNoBound`, `theGomorySeparatorIsDeterministic` and `twentyDeterministicRunsWithCutsAreIdentical`.
- **Other differences, in findings suites:**
  - `cutsLoseNoAnswerOnAMixedModel` goes from 6 to 4 issues (seed 7017 loses two), in both after runs.
  - `theSearchWithGomoryAndMIREnds` shows 4 before, then 5 and 4 in the two after runs of the same state. It varies from run to run, so I do not attribute it to the hot path.
- I have one before run only.

### Share of hot node starts
No number. The counters are not reachable from a branch-and-bound run: the engine is the search's worker, made in `BranchAndBound.swift` and `TreeSearch.swift` and dropped with it, and no result field carries `hotStarts`. A wrapping `NodeLPStrategy` in a test could reach them, but that is new test machinery and I did not build it.

### For the reviewer of the whole group
**Tested**
- A hot start refactors nothing in `prepare` or before iteration 0, for both methods.
- The counters over a plunge and after a backtrack.
- Hot answers against fresh engines at all ten depths and at the backtracking node.
- Bit identity of two engines over thirteen runs.

**Not tested**
- The summed bound of the row (false; see the finding).
- A plunge long enough to reach the interval: the longest run of updates here is 13 against 100, so the `iterations / interval` term is always 0.
- Children that end infeasible, cut off or at a limit inside a plunge: all ten are optimal.
- The sparse QR factorization: the model takes the dense LU.
- Up-branches inside the plunge; only the backtracking node branches up.
- Hot share in a real search.

**Surviving mutants**
- Mutant 4 survives the primal case of the bits test. Primal children leave the dual weights stale, so they are reset anyway.
- Mutant 1 survives the backtrack and bits tests, by design.
- No mutant was run on `holdsBasicSet` itself.

**Open for the group**
- The two `BranchAndBoundCutWiringTests` records moved by the primal hot path.
- The finding above.

Everything is in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.5`:
- `files/`
- `sha256`
- `green.log`
- `probe.log`
- `mutant-1.log` to `mutant-4.log` (with `.diff`)
- `finding-aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations.log`
- `bnb-before.log`
- `bnb-after.log`
- `bnb-after-2.log`
- `bnb-failures.diff`
