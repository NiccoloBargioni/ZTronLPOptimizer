# Group CUT-21, the run of 2026-12-18: records

The owner's message: "From specification-v0.2.md implement CUT-21. Wait for CUT-20 to end". Six
steps (MIR, the aggregation of rows: the start rows, the column to cancel, the partner row, the
aggregate, the cuts of an aggregation, validity by enumeration), each with its row's review;
the group's closing review at step 6. No review found a critical or high defect; no line of code was
changed after step 6. Nothing is committed but the Lean file.

## The order of the work

1. **Waited for CUT-20.** Its session's closing review was in the journal at 17:46Z and the
   session idle from 17:58Z; the scratch copy of the package was brought to the checkout's
   state after that (CUT-20's last eight tests among them) before a step was applied.
2. **Exact model first** (`model/aggregate.py`): `partner` and `aggregate` in fractions, each
   stored number with the rounding the code gives it (an addition or a product to nearest, a
   fused multiply-add), and what the result implies. 200,000 random pairs: 135,432 aggregated
   (4,928 with the exact side), 64,568 refused, every one of them with a free column, none
   not implied; with the multiplier to nearest 91,559 have no base that is implied. (With
   30,000 cases, the figures the rows quote: 20,240, 9,760 and 13,795.)
3. **Lean before the code**: `verification/lean/MIRAggregation.lean`, 33 claims in sections A
   (the aggregate), S (the stored base) and E (the lot-sizing example), written by an
   Opus 5.5 · high sub-agent from `lean-brief.md`, compiled by the session with the 4.36.0
   binary (`lean-MIRAggregation-compile.txt`: no axiom beyond `propext`, `Classical.choice`,
   `Quot.sound`), the statements read against the brief, committed by path (51802551).
4. **The six steps written in a scratch copy** of the package, tests first, as blocks
   (`kit/blocks/src1…5.swift`, `test1…6.swift`, the constants `const1.swift`, `const2.swift`,
   `const5.swift`, and a stub a step, `stub1…5.swift`, with the step's interface and empty
   answers; step 6 is a test alone, and its red run is step 4's aggregate without the row's
   right-hand side). `kit/make_steps.py` cuts each step's own files from the blocks;
   `kit/rehearse.sh` ran every step there, stub then final (`rehearsal-summary.txt`). The
   final state in the scratch copy: 140 of 140 in a debug build
   (`cut21-final-debug-scratch.log`) and in a release build (`cut21-release-scratch.log`).
5. **Applied step by step** in the checkout by `kit/apply_step.sh` (it refuses unless each file
   is what the step before left; `step.py start`, the stub and the red run, the files and the
   green run, `step.py done --no-build`), steps 2 to 6 by `kit/drive.sh`, which records the
   review of the step before, once its report is in, so that the next may start:

   | Step | Red run (stub) | Green run | Journal's clock |
   |---|---|---|---|
   | CUT-21.1 | 17 issues in 6 tests of 115 | 115 of 115 | 312 s |
   | CUT-21.2 | 15 issues in 6 tests of 121 | 121 of 121 | 81 s |
   | CUT-21.3 | 6 issues in 4 tests of 125 | 125 of 125 | 64 s |
   | CUT-21.4 | 735 issues in 8 tests of 133 | 133 of 133 | 110 s |
   | CUT-21.5 | 23 issues in 5 tests of 139 | 139 of 139 | 141 s |
   | CUT-21.6 | 522 issues in 8 tests of 140 | 140 of 140 | 75 s |

   Logs: `cut21.k-red.log`, `cut21.k-green.log`. Step 1's clock holds a build of 250 s (the
   first of the checkout in this run). The rows with "N (debug M)" (steps 5 and 6) were
   checked by the release run in the scratch copy, on the same bytes, before `done`; the
   release run in the checkout is of the settled state (point 8).
6. **The step reviews** (Opus 5.5 · high, one a step) ran on the step's own cut of the files
   (the same bytes as `refs/steps/CUT-21.k`, compared by the driver before the record) while
   the steps were being applied: `kit/make_review.py k` froze the files, the diff and the
   brief. Reports: `handoff/review-cut21.1/` to `review-cut21.5/` (report, brief, diff, the
   reviewer's own models under `scratch/`). 24 findings, none critical or high.
7. **What HiGHS does** at the six points where the group had to choose, read from its public
   source by a web-fetch agent before the findings were settled: `highs-source.md`.
8. **Settlement** of the 24 findings, after step 6 was in, with no code line changed:
   `kit/settle.py` (ten passages of comments; it refuses if a code line would change),
   `kit/settle_tests.py` (`kit/gaps.swift`, 11 tests, into `MIRCutTests+ReviewGaps.swift`;
   `kit/findings.swift`, 7 tests, into `MIRCutReviewFindingTests.swift`). What became of each
   finding: `handoff/review-cut21/SETTLED-steps.md`. **Mutants** for the closed test gaps, in
   the scratch copy only (`cut21-review-mutants.py`): `cut21-review-mutants.tsv`, 16 mutants;
   13 killed by their new test, 12 of them passing every test there was before (the
   thirteenth was killed by a test of the step already, so that finding was no gap); 3
   cannot be told from the code by any test (guards of `partner` that the tests on the
   multiplier repeat). Checks: `cut21-settled-steps.log` (debug) and
   `cut21-settled-release.log` (release): `MIRCutTests` green with 151 tests,
   `MIRCutReviewFindingTests` red on purpose (26 tests in a debug build, 25 in a release
   build, where one test of CUT-19 is not compiled); the counted tests of the release run:
   a cut that needs an aggregation on 100 of 100 lot-sizing models (291 cuts, each given by
   no row alone); 100 of 100 mixed models solved, 184 start rows, 180 cuts, 106 of them of
   aggregated bases on 36 models, 151 tight at a point of the model, the largest violation
   2.2e-16.
9. **The closing review of the group** (Fable 5.2 · xhigh, read-only, on the checkout after
   that settlement; `kit/make_review.py 6` froze the files, and the settled ones were put in
   their place): `handoff/review-cut21/report.md`, with its brief, the diff it read and the
   reviewer's port of `partner` and `aggregate` to Python under `scratch/`. 295,124 tokens,
   13.2 minutes. 11 findings, none critical or high; what became of each:
   `handoff/review-cut21/SETTLED.md`. Settled with no code line changed by
   `kit/settle_group.py`: eight passages of comments, three failing tests stated anew, 7 tests
   (`kit/group-gaps.swift`) appended to `MIRCutTests+ReviewGaps.swift` and 2 failing ones
   (`kit/group-findings.swift`) to `MIRCutReviewFindingTests.swift`; the reviewer's cases
   measured first by two throwaway probes (`kit/probe1.log`, `kit/probe2.log`); 11 mutants in
   the scratch copy (`cut21-group-mutants.py`, `cut21-group-mutants.tsv`): 10 killed, each
   passing every test there was before; 1 that cannot be told from the code. Item 51 of
   §13.17 got its letter (j) and three sentences (`kit/item51_edits.py`).
10. **Checks at the end**: `cut21-settled-group.log` and `cut21-settled-group-release.log`
   (`MIRCutTests` 158 of 158 in a debug and in a release build; `MIRCutReviewFindingTests` red
   on purpose: 28 tests in a debug build, 27 in a release build, where one test of CUT-19 is
   not compiled); `cut21-regress-cuts.log` (`CutTests`, `CutOptionsTests`,
   `BranchAndBoundCutWiringTests`, `EngineStateTypeCutTests`, `ClosedAtTheCutoffTests`: 456 of
   456, run after the step reviews were settled; what came after changed comments and tests
   of this group alone); `cut21-strict-build-scratch.log` (the build with warnings as errors,
   in the scratch copy, whose sources and tests are the checkout's byte for byte: clean);
   `cut21-lint.log` (`Scripts/lint.sh` fails as before on other files, rules C3 and C6; no
   line of it names a file of this group). The whole test suite was not run.

## What is where

- `kit/`: the blocks of the six steps and the scripts named above. They hold the paths of the
  session's scratch folder and are kept as the record of what was run, not to be run again
  as they are.
- `model/aggregate.py`: the exact model. `lean-brief.md`, `lean-MIRAggregation-compile.txt`:
  the proof's brief and its compile log.
- `highs-source.md`: what HiGHS does, with the quoted lines.
- `cut21.k-red.log`, `cut21.k-green.log`, `rehearsal-summary.txt`, `cut21-*.log`,
  `cut21-review-mutants.tsv`, `cut21-group-mutants.tsv`: the runs.

## To run again

- The group's filter: `swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests` (and with
  `-c release` for the rows with "N (debug M)", about ten minutes after any change to the
  sources).
- The open findings: `swift test --filter ZTronLPBranchAndBoundTests.MIRCutReviewFindingTests`
  fails on purpose.
- The Lean file: `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean
  verification/lean/MIRAggregation.lean` (never the `lean` launcher: it downloads).
- The model: `python3 -I model/aggregate.py` (200,000 cases, half a minute; a count as its
  argument).
