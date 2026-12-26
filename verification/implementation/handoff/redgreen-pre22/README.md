# PRE-22: P2, P3 and P4 as bound changes (2026-12-20)

The owner: "Implement PRE-22 from specification-v0.2.md. Under typical rules (red tests,
mathematical claims LEAN proven, HiGHS expert with its source code, agent and efforts
specified in .md)".

State: the five steps are built, applied to the checkout and closed in the journal; the
group's review is recorded (4 findings, 0 fixed). Only the Lean file is committed
(`1e1b66cd`, `verification/lean/BoundRulesAsBounds.lean`). What is open: specification
§13.17 item 57. What a later step has to know: `NOTES.md`, the section on PRE-22.

| Folder or file | What it holds |
|---|---|
| `lean/` | the Lean agent's report and the compile output (4.36.0 binary, exit 0) |
| `highs/` | four small models, the runs with and without presolve, the reading of `HPresolve.cpp` |
| `authors/` | the briefs of the three author runs and of the review, the authors' reports |
| `kits/` | the files of each step as they were applied (`PRE-22.1` … `PRE-22.5-final`) |
| `logs/` | red and green logs of each step, the lists of failing names before and after, the whole-suite runs in the scratch copy, the release run |
| `filter-checkout-*.log`, `core-…`, `bb-…`, `integration-…` | the runs on the checkout after applying |
| `runner-rebuild-and-integration.txt` | the runner rebuilt on the checkout, then the Integration target |
| `review/REPORT.md` | the reviewer's report, as handed back |
| `review/logs-scratch/` | the reviewer's own logs, mutants included |
| `review/logs-checkout/` | my runs of the reviewer's tests on the checkout: findings red (4 tests, 7 issues), confirmations green (12 tests) |
| `review/scripts/`, `review/highs/` | the reviewer's arithmetic script, mutant scripts, models and HiGHS runs |
| `snap.sh`, `apply_step.sh`, `names.sh` | the tools of the run (snapshot of a step, checked copy onto the checkout, failing names of a log) |

Test files of the group: `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (61 tests),
`PresolveM2FindingTests.swift` (the author's finding, red),
`Tests/ZTronLPBranchAndBoundTests/PresolveM2AnswerTests.swift` (the changed answer, green),
`ReviewPRE22SearchFindingTests.swift` and `Tests/ZTronLPCoreTests/ReviewPRE22FindingTests.swift`
(the review's findings, red), `ReviewPRE22SearchConfirmationTests.swift` and
`ReviewPRE22ConfirmationTests.swift` (green).

Not run: the whole suite on the checkout after step 5 (in the scratch copy only); the
reviewer's tests in a release build; lint on the reviewer's files.
