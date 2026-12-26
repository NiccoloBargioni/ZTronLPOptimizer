# The repair of §13.17 item 57 (a) and (b) (group PRE-22's review), 2026-12-22

The owner, 2026-12-20, to the session that built PRE-22: **"Repair both now"**; paused that
evening before any code changed. Taken up on 2026-12-22 by the session that built PRP-02, on
the owner's "Yes, continue" to its question about going on down the chain to CUT-23 (the
repair lies on that chain: MPR-01 builds on this presolve).

## Order of work

1. **Lean first** (`lean/`): sections E and F of `verification/lean/BoundRulesAsBounds.lean`,
   by an Opus 5.5 · high agent (194,042 tokens, 29 tool uses, 8.9 min). Compiled by the
   session with the 4.36.0 binary: exit 0, no `sorry`, axioms propext / Classical.choice /
   Quot.sound only. Committed alone (e4263273). Two statements of the Lean brief were
   refuted and proved with one more hypothesis each (`lean/REPORT-repair.md`): E3 needs the
   fixed value within the column's own bounds, F2 needs xl_j ≤ u_j. Both guards are in the
   code already and each has a green test.
2. **The author** (Fable 5.2 · high; 239,095 tokens, 52 tool uses, 21.9 min) from
   `authors/brief-repair.md` and `authors/brief-repair-addendum.md`, in a scratch copy
   brought up to the checkout; tests first, seen red. Its report: `authors/report-repair.md`.
3. **Applied** to the checkout as checked copies (each of the 9 files it replaces was the
   file the author started from; 1 new file): `kit/` with `files.txt`.
4. **Records**: `kit/records.py` (7 edits of the specification: §7.3, rows PRE-22.1 and
   22.2, item 57 head, (a), (b), (h)); NOTES "The repair of PRE-22's review"; journal
   `review PRE-22.5 --findings 4 --fixed 2`; the runner rebuilt (release).

## What was built

- **(a), critical.** An integer column of a forcing row is fixed only where
  `|a_ij| > |d| + E`, strictly (`forcingFixes(_:reach:)`, `forcingReach(row:atMinimum:)` in
  `PresolveRules+ForcingRows.swift`). Mode `.boundsOnly`: such a column keeps its bounds,
  the other columns are fixed as before. Mode `.full`: the row is left alone (asked only
  where the problem has an integer column).
- **(b), high.** `redundantRowsAsBounds()` remembers each side it frees; at the end of a
  `.boundsOnly` run `rowsWithAFreedSideThatNoLongerHolds()` judges them again over the final
  bounds; `Presolve.run` then makes the passes again with those rows kept, and a third time
  freeing nothing if the second fails too. Not the repair item 57 (b) proposed (give the
  side back): Lean F3 shows that leaves no point.
- **(h)**: eight stale sentences corrected, wording only (`authors/part-c-changes.json`).

## The checks, and what each showed

| Run | Result |
|---|---|
| `PresolveM2RepairTests` before the repair (scratch, debug) | 16 tests, 9 failed, 21 issues (`logs/A-red.log`); 5 red + 5 confirmations for (a), 4 red + 2 confirmations for (b), 1 written after the repair |
| the same after (scratch, debug) | 17 of 17 (`logs/B-green.log`) |
| the reviewer's `p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits`, `aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox` | red before, green after, unchanged |
| Core target, the checkout, debug | 1028 tests; failing names 69 before, the same 69 after (`logs/checkout-core-after.log`) |
| Branch-and-bound target, the checkout, debug | 1073 tests; of 176 names the reviewer's two are gone; one new, `aDeadlineReturnsTheCandidatesFoundSoFar`, a wall-clock test of Feasibility Jump that ran while a release build held the machine; alone it passes (`logs/checkout-bb-deadline-alone.log`) |
| Simplex target, scratch, debug (uses mode `.full`) | 37 names before, the same 37 after |
| the repair's and the review's suites, release, scratch | the repair's 17 pass; failing: only the two findings left open, (c) and (d) (`logs/release-repair.log`); 200 planted models: 3 ran a second time, 0 with a freed side not implied; 600 family instances: 0 ran a second time |

**Not run:** a review of the repair; a mutant; the integration, liveness and interior-point
targets; the whole suite in one run; any MIPLIB model; the cost of the end check and of a
second and third run on a large model.

**Open of item 57 after this:** (c) medium (the incumbent rule reads the presolved
problem), (d) low, (e) test gap, (g) the author's finding on `forcingRows()` by hand; each
with its failing test, waiting for the sweep.
