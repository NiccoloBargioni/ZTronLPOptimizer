# Group CUT-19 (MIR: the base inequality and the bound substitution): the records of 2026-12-18

Kept by the session that built the group. The accounts are in rows CUT-19.1 to CUT-19.6 of
`SPECIFICATION-v0.2.md`, in §13.17 item 49, and in `NOTES.md`, "The base inequalities and the
bound substitution of MIR (CUT-19.1 to CUT-19.6) and their reviews". The reviews are in
`../review-cut19.1/` to `../review-cut19.5/` (one a step) and `../review-cut19/` (the closing
review of the group, with the repair of its finding 1).

| File | What it is |
|---|---|
| `lean-brief.md`, `lean-MIRSubstitution-compile.txt` | the brief of the proof written before the code (32 theorems) and its compile |
| `cut19.N-red.log`, `cut19.N-green.log` | each step in the checkout: its tests against a stub, then built |
| `cut19.N-after-review.log` | steps 1 to 5: the group's two suites in the checkout after the step's review |
| `cut19.N-mutants.txt`, `cut19.N-mutants.json` | steps 1 to 5: the changes each review's new tests were measured against, and what failed |
| `cut19-release-scratch.log`, `cut19-release-checkout.log` | release runs of `MIRCutTests` before the closing review (50 of 50) |
| `cut19-strict-build-scratch.txt` | the build with warnings as errors before the closing review, scratch copy |
| `cut19-regression-testsupport.log`, `cut19-regression-cuttests.log`, `cut19-lint.log` | before the closing review: 42 of 42, 424 of 424, the lint's older lines |
| `lean-brief-W.md`, `lean-MIRSubstitution-compile-W.txt` | section W of the proof (10 theorems), written before the repair, and its compile |
| `cut19-closing-finding1-red.log` | the five tests of the closing review's finding 1 before the repair: 9 issues |
| `cut19-closing-after-review-scratch.log`, `cut19-closing-after-review.log` | the two suites after the repair and the closing review's tests, scratch copy and checkout: `MIRCutTests` 64 of 64, `MIRCutReviewFindingTests` 12 failing on purpose |
| `cut19-closing-mutants.txt`, `cut19-closing-mutants.json` | 23 changes (9 of the repair, 14 of findings 5 and 6) and the second run of the three coefficient changes |
| `cut19-closing-release-checkout.log` | the release run of `MIRCutTests` in the checkout after the repair |
| `cut19-closing-strict-build-scratch.txt` | the build with warnings as errors after the repair, scratch copy with the group's six files identical to the checkout's |
| `cut19-closing-regression-testsupport.log`, `cut19-closing-regression-cuttests.log`, `cut19-closing-lint.log` | after the repair |
| `mutants.py` | the script that ran the mutant tables |
| `kit/` | what the run was made with: `final/` (the source of truth of the six files), `steps/` (each step's files and stubs), the scripts that cut, applied, amended and briefed, the reviewer's prompt |

## To run again

```
swift test --filter "ZTronLPBranchAndBoundTests.MIRCutTests"            # green
swift test --filter "ZTronLPBranchAndBoundTests.MIRCutReviewFindingTests"  # red on purpose
```

A mutant table is run in a scratch copy of the package (`mutants.py` names the copy it uses at
its top): each change is applied to one source file, the suite is run, and the file is put back.

## What the mutants of the closing review showed

- Of the nine changes that undo a part of the repair, eight fail one of the tests written before
  it. The ninth, a coefficient stored without the error of its sum, passed all of them: no test
  had a coefficient whose sum carries an error. `coefficientsWhoseGainsCancelAreNotAboveTheirOwn`
  (200 rows whose gains cancel at sizes 1e12 to 9e15) fails under it.
- Of the fourteen changes of findings 5 and 6, each passes the tests as they were before the
  review and fails a new one. The change that negates the coefficient of a variable-bound term
  on its way through the integer step fails `substitutionPreservesTheSlack` only since the test
  compares the slacks at a second point.
