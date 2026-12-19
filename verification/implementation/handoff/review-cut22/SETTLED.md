# Review of group CUT-22: what became of each finding

Review: `report.md` (Opus 5.5 · high, the whole group, 2026-12-19). Settled by the session
(Fable 5.2) the same day, by `handoff/redgreen-cut22/kit/settle-review.py`, first in a scratch
copy of the package and then in the checkout (the four test files compared byte for byte).
**No line under `Sources/` or `Scripts/` was changed after step 5**: every file there has the
bytes of `refs/steps/CUT-22.5`. 6 findings: 4 settled, 2 open. Nothing was repaired: by the
standing rule a finding is a failing test until the owner decides, and the open ones wait for
the sweep.

| # | Grade | What | What became of it |
|---|---|---|---|
| 1 | high | With `gomory` and `mir` on together the search does not end on a lot-sizing model of four binaries (the reviewer's seed 1283). | **Open, not repaired.** Reproduced by the session with the release runner (below). `MIRCutReviewFindingTests.theSearchWithGomoryAndMIREnds` fails on purpose (6 issues: the status, the nodes and the objective, for `gomory, mir` and for all three families). The half that holds is green: `MIRCutTests.theReviewsLotSizingModelsAreSolvedByTheOtherSettings`. §13.17 item 52 (b). |
| 2 | medium | The runner's tests let a wrong mapping of the names pass (`mir` read as `gomory`; `cover` passed over). | **Settled, a test.** `RunnerCutsTests.eachNameTurnsOnItsOwnFamily`: for each of seven lists the runner's `rootBoundBefore` and `rootBoundAfter` equal, bit for bit, those of the library called in the test with those families, on a knapsack of six binaries on which the seven lists leave seven different bounds (checked by the test); `on` equals `gomory,cover`. Both mutants were run in the scratch copy: each passes the four older tests and fails this one (`handoff/redgreen-cut22/cut22-review-mutants.txt`, `mutant-*.log`). The reviewer's other repair, a field of the record that names the families, would change the runner and is not built. The doc comment's "3 less the relaxation of the cut (4e-9)" stands as a description; the window of 1e-8 is what that test checks, and the new test is the exact one. |
| 3 | low | The handbook's `a1c1s1` row most likely measures a cut loop that the limit stopped. | **Settled, a sentence** in `HANDBOOK.md` ("Gates of v0.2", CUT-22.5): both records have one node and the whole 15 s, the relaxation alone takes 2.5 s, the record has no count of rounds, so the two percentages of `a1c1s1` compare how far each run came. Read from the times, not measured; the reviewer's repair (a count of rounds and the loop's seconds in the record) is not built: item 52 (f). |
| 4 | low | `CutSummary.separated` counts a cut once for every start row that leads to it. | **Open.** `MIRCutReviewFindingTests.aCutFoundTwiceIsSeparatedOnce` fails on purpose (on the fixed-charge model one round counts 3 where 1 cut was found). Item 52 (e): count after the pool, or return a cut once, or say in the summary's comment that duplicates are counted. |
| 5 | low | The three models left out by name lose every check with `mir` on. | **Settled, the test.** `mirCutsAreValidInTheLoop` now holds a model that is left out to what was measured on it: the search gives up (`.numericalFailure`), or it ends `.optimal` within 2e-6 of the oracle. Green in a debug build (40 models) and in a release build (200 models: 3 left out). The reviewer's grade of model 94 (low: inside what the search promises with a feasibility tolerance of 1e-7) is the session's too. The point's distance from the rows (the reviewer's "and the point within 1e-7") is not asserted: the search admits no point beyond it by its own rule. |
| 6 | low | A sentence of `mirAloneEntersTheLoop` that nothing asserted. | **Settled, an assertion**: `separated` and `applied` are empty on that model; the sentence holds. |

## Beside the findings

- **Item 48 with `mir` alone on lot-sizing models** (4 of about 490 in the reviewer's probe:
  seeds 50, 695, 779, 977; `scratch/models/`). Reproduced on seed 50 by the session: `mir` ends
  `.numericalFailure` at Y = (1, 0, 1, 0); `off` is optimal at 85.001 in 7 nodes, `on` in 3.
  `MIRCutReviewFindingTests.theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel` fails on
  purpose. §13.17 item 52 (c). The reviewer's 8 models on which all three families give up are
  in `scratch/probe1.txt`; they are item 48 as it stands and have no test of their own.
- **Item 50 (g)** (no gate below a start row, a quadratic complementation pass, now up to 100
  start rows a round): reasoned, not measured; in item 52 (g).

## The session's own run of finding 1

`ZTRONLP_CUTS=<value> Runner scratch/models/m1283.mps m 1 3 512 "BranchAndBound()"` (release, 1
thread, a limit of 3 s):

| `ZTRONLP_CUTS` | Status | Objective | Bound | Nodes | LP iterations | Root bound after |
|---|---|---|---|---|---|---|
| `off` | optimal | 63.9373 | 63.9373 | 5 | 41 | none |
| `on` | optimal | 63.93730133 | 63.93729919 | 1 | 12 | 63.93729919 |
| `gomory` | optimal | 63.93730133 | 63.93729919 | 1 | 12 | 63.93729919 |
| `mir` | optimal | 63.93729999 | 63.93729993 | 3 | 24 | 63.93729964 |
| `cover,mir` | optimal | 63.93729999 | 63.93729993 | 3 | 24 | 63.93729964 |
| `gomory,mir` | feasible, stopped by the time limit | 69.92730463 | 63.93729769 | 195,976 | 26 | 63.93729647 |
| `gomory,cover,mir` | feasible, stopped by the time limit | 69.92730463 | 63.93729769 | 192,086 | 26 | 63.93729647 |

The root bound before is 46.16386957 in every run with a round. Two nodes stay open. A tree over
four binaries has at most 31 nodes, so nodes are processed again and again without an LP being
solved. Which node, and why, is not found: the session did not look for the cause, which is
beyond the settlement of a review.

## The state after the settlement

- `MIRCutTests`: 168 of 168 pass in a debug build of the checkout (`cut22-settled-debug.log`) and
  in a release build of the scratch copy on the same bytes (`cut22-settled-release-scratch.log`:
  200 models, 184 with an optimal relaxation, a cut applied on 104, 332 cuts, the largest
  violation −1e-9, 3 models left out).
- `MIRCutReviewFindingTests`: 33 tests, all failing on purpose, 50 issues in a debug build
  (`cut22-settled-findings-debug.log`); 32 tests and 49 issues in a release build
  (`cut22-settled-findings-release-scratch.log`). Five of them are this group's.
- The runner's tests: `RunnerCutsTests` 5 of 5; the two finding tests of CUT-18 fail on purpose,
  3 issues (`cut22-settled-runner.log`).
