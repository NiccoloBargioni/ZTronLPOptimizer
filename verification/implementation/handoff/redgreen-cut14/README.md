# Group CUT-14 (the cut loop in the search): the records of 2026-12-18

Kept by the session that built the group. The accounts are in rows CUT-14.1 to CUT-14.6 of
`SPECIFICATION-v0.2.md`, in §13.17 item 48, and in `NOTES.md`, "The cut loop in the search
(CUT-14.1 to CUT-14.6) and its review". The review is in `../review-cut14/`.

| File | What it is |
|---|---|
| `target-before-the-group.log`, `target-failing-names-before.txt` | the target `ZTronLPBranchAndBoundTests` before the group: 718 tests, 112 failing names (the open findings) |
| `search-without-cuts-before-the-group.txt` | deterministic searches without cuts recorded before the group; ten of them are the table of `aSearchWithoutCutsIsWhatItWasBeforeTheLoop` |
| `cut14.N-red.log`, `cut14.N-green.log` | each step in the checkout: its tests against the code before the step, then built |
| `cut14.4-red-search-reports-nothing.log` | step 4 again, in the scratch copy, against a search that sends no event for a round (18 issues) |
| `cut14.5-before.log` | the row's test of step 5 before the step: green (the step is documentation) |
| `cut14.6-target-checkout.log` | the target after the six steps: 737 tests, the same 112 failing names |
| `cut14-stages.py.txt` | how the rehearsed files were cut into the six steps |
| `whole-suite-checkout.log` | the whole suite after the six steps: 223 failing names, 221 after CUT-13 |
| `time-limit-tests-alone.log` | the three CP-SAT tests that differ from the whole suite of CUT-13, alone: green |
| `cut14-lint.log` | `Scripts/lint.sh`: exit 1 with its two older lines |
| `cut14-after-review-checkout-green.log` | the checkout after the review's first test and doc corrections (424 of 424) |
| `cut14-findings-checkout.log` | `CutWiringReviewFindingTests` in the checkout: 1 test, 6 issues, red on purpose |
| `cut14-target-after-review.log` | the target after the review: 743 tests, 115 failing names (the 112, the finding, two red tests of CUT-15 from another session) |
| `cut14-release-final.log`, `cut14-strict.log` | the release run and the build with warnings as errors, scratch copy with the group's files |
| `mutants/probe-*.rows` | 280 searches with cuts under the code as built (`base`) and under the review's mutants M2, M3, M4 |
| `mutants/gap2-*.log`, `gap3-M4.txt` | the two gap tests under the mutants |
| `probes/` | the throwaway probe that printed the 280 searches |

## After the review

- Finding 2 (no test held the root's objective or reduced costs). M2 keeps the root LP's reduced
  costs, M3 its objective. Of 280 searches with cuts that took more than one node, 146 differ
  under M2 and 195 under M3 in nodes or LP iterations; no optimum moved. Four of them are the
  table of `theTreeStartsFromTheNumbersOfTheLoopsLastReSolve`: green as built, 6 issues under M2,
  6 under M3.
- Finding 3 (the loop's iterations). M4 adds them to `lpIterations`:
  `theLoopsIterationsAreInTheSummaryAlone` is green as built and has 2 issues under M4.
- Seven of the 280 searches end `.numericalFailure` (seeds 7017 and 7020): finding 1.

The probes are not in the test target. To run one again, copy it into
`Tests/ZTronLPBranchAndBoundTests/` of a scratch copy of the package.
