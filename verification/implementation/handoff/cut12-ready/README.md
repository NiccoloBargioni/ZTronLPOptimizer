# Group CUT-12, the kit it was applied from (2026-12-17)

**Applied on 2026-12-17**, all six steps, the review's tests and the records, after the owner had PRP-01
finished first (way 2 below). Nothing here is to be applied again. The text below is from before.

All six steps, the tests that the review left and the records are here. Nothing of it is in
`Sources/`, `Tests/`, the specification, `NOTES.md` or the journal.

**Why it waits.** `Scripts/step.py start CUT-12.1` refuses: "CUT-12 needs PRP-01, which is not done
(its last step PRP-01.8 is not)". §12.1 says that the groups a row needs must be done first. The
owner paused PRP-01 on 2026-12-04; open there are the closing round of its fix pass, step 01.7
(`lockCounts`) and step 01.8 (a test), each with its review. The loop uses `LinearPropagator.init` and
`propagate(workLimit:)`, steps 01.1 to 01.6, which are built. The session did not go around the
refusal: the order of the groups is the owner's rule.

**The two ways, for the owner**

1. Apply CUT-12 now. The "Needs" of CUT-12 in the specification loses PRP-01 (its group header and
   the table of §12.1), with a note that names the reason, and PRP-01 stays on the list.
2. Close PRP-01 first (`HANDOFF.md`, lane 1), then apply.

**How to apply, once `step.py start CUT-12.1` is allowed** (from any folder)

1. `handoff/cut12-ready/apply.sh 1 2 3 4 5 6`: for each step `step.py start`, the step's files,
   the filter `CutTests`, `step.py done`. It writes nothing if the files it starts from have changed.
2. Fill `@DATE@` and `@G1@` to `@G6@` ("N of N", from `handoff/redgreen-cut12/cut12.k-checkout-green.log`;
   expected 354, 357, 361, 367, 369, 370) in `records/amend_cut12_1_built.json` to `_6_built.json`,
   then `handoff/amendments/amend_step.py <json> check` and `write`, in that order.
3. `python3 -I Scripts/step.py review CUT-12.6 --by "Opus 5.5" --effort high --findings 9 --fixed 7`
4. `apply.sh review` (4 tests in `CutTests+ReviewGaps.swift`, 3 failing ones in
   `CutReviewFindingTests.swift`); expected 374 in `CutTests`. Fill `@G7@`, write
   `records/amend_cut12_group_review.json`.
5. The whole `swift test`, `Scripts/spec-lint.py`, `HANDOFF.md`.

The kit was rehearsed on a copy: the files it writes are those that were tested, and the records
fit the specification as it is (`spec-lint`: 3926 references, exit 0).

**Checked on the scratch copy with these files** (logs in `handoff/redgreen-cut12/`)

| Command | Result |
|---|---|
| filter `CutTests`, debug | 374 tests, all pass |
| filter `CutTests`, release, before the review's 4 tests | all pass |
| filter `CutReviewFindingTests` | 98 tests, all fail on purpose: 95 from before, 3 of this group |
| whole `swift test` | the 211 failing names expected before the group, the 3 of this group, and `cancellationLatencyAcrossEngines`, which passes alone (79 s) |
| the package with warnings as errors | exit 0 |
| `Scripts/lint.sh` | exit 1, its two older lines only |
| 159 MIPLIB problems, release | 157 roots solved; no bound above the known optimum |

**What it cost** (tokens · minutes): Lean proof 111,084 · 6.0; the test of CUT-12.6 93,606 · 5.2; the
review 193,258 · 24.8.
