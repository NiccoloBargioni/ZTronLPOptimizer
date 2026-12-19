# Review of group CUT-22 (MIR in the loop), the whole group

Reviewer: Opus 5.5 · high (the row's reviewer), 2026-12-19; 156,039 tokens, 27 tool uses, 7.3 minutes.
Brief: `brief.md` beside this file. What it read: `spec-rows.md`, `notes-cut21.md`, `group.diff`, the
logs of `handoff/redgreen-cut22/`, and a copy of the package after step 5 outside the checkout. Its
own files: `scratch/` (the probe, its output, the models it names). The text below is the
reviewer's report as it came back, unchanged; what became of each finding is in `SETTLED.md`.

---

Review of group CUT-22 (MIR in the loop): Opus 5.5 · high, about 15 minutes of work.

Method. I did not change the frozen tree and ran no `swift test` or mutant build. All runs used the release Runner already built at REVIEW/tree/Scripts/miplib/.build/release/Runner (built after the source it uses). The script is /private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/probe.py. It generates 1,470 small MIPs as MPS files of three kinds: fixed charge with variable upper bounds, general mixed models with negative bounds and equalities, and lot sizing. It runs each model with `ZTRONLP_CUTS=off`, `mir` and `gomory,cover,mir`, on both simplex engines, and compares the answers with HiGHS 1.x (`/opt/homebrew/bin/highs`, gap 0, tolerances 1e-9). The output is /private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/probe1.txt and the models are in /private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/models/.

FINDINGS

1. HIGH: gomory together with mir makes the search run on with no end on a 4-binary lot-sizing model that every other setting solves at once.
   - Where: the wiring in `CutLoop.separate` (CutLoop.swift, the `options.isOn(.mir)` block). The loop that never ends is in the tree after the root.
   - Model: /private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/models/m1283.mps.
     - 4 periods, production P_t ≤ 11.5·Y_t, balance equalities with demands 5.7, 5.92, 1.85, 5.12, minimized.
     - Optimum 63.9373 (HiGHS).
   - Evidence, all run (`BranchAndBound()`, 1 thread):
     - `off`, `on`, `gomory`, `cover`, `mir` and `cover,mir` are each optimal at 63.9373, in under 1 ms and at most 5 nodes.
     - `gomory,mir` and `gomory,cover,mir` end `feasible(stoppedBy: timeLimit)` after 30 s and 1,925,518 / 1,857,417 nodes.
     - The incumbent stays at 69.9273; the bound ends at 63.93729769, below the optimum, so the bound is still valid.
     - With the dual engine over 2 s: 124,638 nodes, only 21 LP iterations in total, `nodesOpen` 2.
     - So with only 4 binaries (31 nodes at most needed), the tree keeps processing nodes that do no LP work. That points to a node re-created with unchanged bounds.
   - What I did not settle: the cause. Each family alone is fine, which suggests MIR cuts aggregated from Gomory cut rows.
   - Frequency: 1 of 1,470 models in the probe. It is the panel's setting `cuts-mir`, and a likely default after G11.
   - Repair / test: add a failing test in `MIRCutReviewFindingTests` with this model and `Cuts(mir: true)`. It should end `.optimal` at 63.9373 within a small node limit. Then diagnose the node that the tree re-creates unchanged.

2. MEDIUM: the runner's tests let a wrong mapping of family names pass (Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift).
   - `aListOfFamiliesIsEchoed` runs on afiro, an LP with no integer column, so it checks only the echo of the value.
   - `theRootBoundsAreRecorded` accepts `after > 3 − 1e-8 && after <= 3`.
   - Mutant `case "mir": cuts.gomory = true` in `cutsOptions` passes every runner test. I ran the equivalent rather than the mutant: on the test's fixed-charge MPS, `ZTRONLP_CUTS=gomory` gives before 2.5, after 2.9999999965 and objective 3. All of that is inside the test's window; the true `mir` gives 2.999999996.
   - Mutant `case "cover": break` passes as well. `cover` alone runs no round on this model, so `on` and the mutant's `gomory,cover` give identical records.
   - The claim "gomory,cover is .default" is therefore untested where it matters. A mislabelled panel would decide G11 on the wrong family.
   - The doc comment's "3 less the relaxation of the cut (4e-9)" says more than the 1e-8 window checks.
   - Repair: have the runner echo the parsed families in the record (for example `cutFamilies: ["mir"]`) and assert that field, or use a model on which Gomory and MIR give different root bounds.

3. LOW: the a1c1s1 row of the handbook measures a cut loop that the time limit probably stopped, not "after the last round" (HANDBOOK.md, "CUT-22.5").
   - What the records show: both records have nodes = 1, `rootBoundAfter` equal to the final bound, and 15.35 s / 15.14 s; the root LP alone takes 2.5 s with `dual`.
   - So 43.0% against 35.8% likely measures how many rounds fit in 15 s (MIR rounds cost more), not how strong the bounds are.
   - The records carry no round count, so this is reasoned, not proven.
   - The four percentages are right: recomputed in fractions as 11.83, 39.36, 42.96 and 35.79, with the right reference, sign and minimization.
   - Repair: record the number of rounds and the loop's seconds in the runner, and say in the handbook when the loop ended by the limit.

4. LOW: `CutSummary.separated` counts duplicate MIR cuts (CutLoop.swift line 378: `for cut in found.cuts { result.summary.count(cut.family, separated: 1) }`, counted before the pool's deduplication).
   - Example: on the fixed-charge model each of the three start rows returns the same cover. `theMIRSeparatorRespectsItsLimit` asserts at least 3 identical covers, so `separated[.mir]` is at least 3 for one distinct cut.
   - The Built text (5) is true ("the pool drops the second"), but the summary and the panel's "separated" overstate. Reasoned from the code and the test, not run.
   - Repair: count after `pool.add`, or document `separated` as "returned, duplicates included".

5. LOW, on whether the settlement is honest: leaving `mixed 4`, `mixed 20` and `mixed 94` out by name removes every check with mir on for those three models (`continue` before the status test).
   - If a regression made, say, model 94 report a grossly wrong optimum, `mirCutsAreValidInTheLoop` would stay green. Only the finding tests, already red, would change their message.
   - The `leftOut ==` count does stop the list from growing silently, and the test can fail: the group's own mutant gave 148 issues, which I did not rerun.
   - Repair: on the three, assert what was measured (status `.optimal` or `.numericalFailure`; if optimal, the objective within 2e-6 of the oracle and the point within 1e-7).
   - Grade of model 94: low is right. The point misses a row by 6.8e-8, inside the 1e-7 by which the search admits points, so the answer is within what the search promises. It is not a wrong optimum by the rubric.
   - In my probe, wherever mir alone ended optimal, it matched HiGHS to about 3e-8 relative.

6. LOW, a sentence: the doc comment of `mirAloneEntersTheLoop` (MIRCutTests+ReviewGaps.swift) says "On this model the point of the root gives no cut", but nothing asserts it. The `allSatisfy` checks are trivially true on empty dictionaries.

WHERE THIS GROUP MAKES A KNOWN ITEM MATTER MORE

- Item 48 (run): MIR alone gives `.numericalFailure` on 4 of about 490 random lot-sizing models (seeds 50, 695, 779 and 977 in the probe; models in the scratch `models/` folder). With `on` and with `off` they are optimal (I reran `on` on all four).
  - Lot sizing is the family MIR exists for, so the failure is not confined to the fractional-data `mixedModel`.
  - `gomory,cover,mir` also failed with `numericalFailure` on 8 models of the probe.
- Item 50 (g) (reasoned): `mirCut` has no gate and its complementation pass is quadratic. It is now called up to 100 start rows × 5 bases per round under a deadline, with the gate read only between start rows. Not measured on a MIPLIB-sized row.

CHECKED AND SOUND

- Validity in the loop, by construction and by probe. Cut rows of earlier rounds are implied by the problem and integrality, and the loop's LP keeps the problem's own bounds (`propagated` goes to Gomory alone). In 1,470 models × 2 engines (2,940 runs) with mir alone, no answer was reported optimal more than 1e-6 relative away from HiGHS, and no infeasibility was wrong. I found no counterexample of a cut that removes the optimum.
- `separate`: the family order, the stop before MIR, and `limit` and `minEfficacy` passed through. Mutants that drop the gate check, move it, reorder the families, or hard-code the limit or the efficacy are each caught by `aStoppedGateLeavesTheMIRFamilyUntried`, `aStopEndsTheMIRSeparationAfterAStartRow` or `theRoundSeparatesMIRCutsAfterTheOthers`. This is reasoned from the tests' expectations; I ran none of these mutants.
- The runner exits 2 before reading the file (top-level order in main.swift). `run-panel.py` then writes one error record per strategy with stderr, as its docstring says. The changed needle of `anUnsetVariableLeavesTheInitializersDefault` matches the new line, so it still fails for the reason it states.
- The handbook numbers equal the records.

NOT CHECKED

- No Swift test run and no Sources mutant run.
- The cost of a round on a MIPLIB-sized model.
- The interplay with `CutPool.select` (rank of `.mir`), `droppingSlackCuts` and `.solvedAgain`.
- The release build of MIRCutTests and the debug minimums against a run.
- The root cause of finding 1.
- Seed 1256 of the probe: `off` ends 0.0126 above the optimum (148.8359 against 148.8233), most likely inside the default relative gap. It is not this group's code.

The frozen tree is untouched; scratch files are only under /private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/.
