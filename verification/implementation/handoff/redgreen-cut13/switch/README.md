# The switch `Cuts.afterDropping` (§13.17 item 47, way C), 2026-12-18

Built on the owner's word ("Yes, build C"), after the review of group CUT-13. The account is in row
CUT-13.4 of `SPECIFICATION-v0.2.md`, in §13.17 item 47, and in `NOTES.md` ("The solve after the
dropping"). The review of the switch is in `../../review-cut13-switch/`.

| File | What it is |
|---|---|
| `switch.diff` | the two source files as applied the first time (before the comment corrections of the review) |
| `edit.py.txt` | the script that made that change; its `stub` mode adds the names and a solve that does nothing, for the red run |
| `docs.py.txt`, `docs2.py.txt` | the comment-only edits: at the apply, and after the review |
| `review_tests.py.txt` | the script that added the review's three tests and the failing test of its open finding |
| `switch-red.log` | the 8 tests against the stub, scratch copy: 8 issues in 2 of the 8 |
| `switch-green-scratch.log` | the 8 tests against the solve, scratch copy |
| `switch-checkout-green.log` | the checkout at the apply: `CutTests`, `BranchAndBoundCutWiringTests`, `CutOptionsTests`, 440 of 440 |
| `switch-cuttests-checkout.log` | `CutTests` alone at the apply: 416 of 416 |
| `switch-release.log` | release build of the scratch copy at the apply (the tests read 30 results there): all pass |
| `switch-after-review-checkout-green.log` | the checkout after the review's tests and comment corrections: 443 of 443, `CutTests` 419 of 419 |
| `switch-findings-checkout.log` | `CutReviewFindingTests`, `--no-parallel`: 102 tests, all fail on purpose, 142 issues |
| `switch-release-final.log` | release build of the scratch copy with the checkout's final files |
| `switch-lint.log` | `Scripts/lint.sh` at the apply: the lines it adds to the earlier run are of `EngineStubTests.swift`, another session's file |
| `ProbeSolvedAgain.swift.txt` | the throwaway probe: 599 loop results under both settings |
| `probe-debug.log`, `probe-release.log` | its two runs |
| `probe-slack-after.log` | the run that counts the results with a cut that is slack after the solve (1 of 577), with the review's tests |
| `review-mutants.py.txt`, `review-mutants.jsonl` | the five mutants that the review found alive, run again by the session against the review's three tests |

The mutants of the review itself (17, one line each) are in `../../review-cut13-switch/reviewer-files/runs.txt`.
