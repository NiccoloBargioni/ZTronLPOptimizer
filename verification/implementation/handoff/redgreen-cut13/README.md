# Group CUT-13 (dropping slack cuts): the records of 2026-12-17 and 2026-12-18

Kept by the session that built the group. The accounts are in rows CUT-13.1 to CUT-13.4 of
`SPECIFICATION-v0.2.md`, in §6.4 ("As built") and §13.17 item 47, and in `NOTES.md`, "Dropping
slack cuts (CUT-13.1 to CUT-13.4) and its review".

| File | What it is |
|---|---|
| `lean-DroppedCuts-compile.txt` | the session's compile of `verification/lean/DroppedCuts.lean` (exit 0) |
| `cut13.N-red.log`, `cut13.N-green.log` | each step in the scratch copy: against its stub, then built |
| `cut13.N-checkout-green.log` | the filter `CutTests` in the checkout after the step was applied |
| `cut13.3-release-red.log` | the release run that found result 18 (2 pivots from the reduced basis) |
| `cut13.3-release-green.log` | the release run after the third sentence of the test was corrected |
| `cut13-measured-checkout-green.log` | the checkout with the tests of the measurements (395 of 395) |
| `cut13-findings-checkout.log` | `CutReviewFindingTests` in the checkout (101 tests, all fail on purpose) |
| `cut13-after-review-checkout-green.log` | the checkout after the review's gap tests and doc corrections (403 of 403) |
| `cut13-release-final.log`, `cut13-strict.log` | the last release run and the build with warnings as errors, scratch copy with the checkout's files |
| `whole-suite-checkout.log`, `latency-test-alone.log` | the whole suite (221 failing names) and the one latency test that fails only under its load |
| `cut13-lint.log` | `Scripts/lint.sh` at the end |
| `cut13.4-edit.py` | the edits of step 4 as they were applied |
| `cut13-doc-edits.py.txt` | the eight doc passages of `CutLoop.swift` corrected after the review |
| `cut13-handoff-edit.py.txt` | the edit of `HANDOFF.md` |
| `probes/` | the throwaway probe tests and their output: 599 loop results and LPs of wide scale (1 to 3), the 30 results of row CUT-13.3's test one by one (4, 5) |
| `mutants/mutants.txt`, `mutant-h.txt`, `mutants*.py` | the eight planted defects of the steps and what each test recorded |
| `mutants/mutant-d-again.txt` | defect d again after `theRoundsSeeEveryCut` was rewritten without a lock |
| `mutants/review-mutants.py.txt`, `review-mutants.jsonl` | the review's mutants run by the session with the gap tests in place |

The probes are not in the test target. To run one again, copy it into
`Tests/ZTronLPBranchAndBoundTests/` of a scratch copy of the package.
