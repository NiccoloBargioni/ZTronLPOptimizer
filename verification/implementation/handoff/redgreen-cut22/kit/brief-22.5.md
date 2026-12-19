# Brief: step CUT-22.5 (compare two panel runs, write one handbook section)

Repository: `/Users/admin/Documents/ZTronLPOptimizer` (call it REPO). You change exactly one
file, `REPO/HANDBOOK.md`, and only by appending at its end. Do not edit, create or delete any
other file in REPO; do not run `git`; do not start a panel run yourself; do not start
sub-agents. Stop after about 10 minutes whatever the state, and report.

## What is happening

Two runs of the "quick panel" (6 MIPLIB 2017 instances, strategies `dual` 10 s and `bbdual`
15 s) are being made, one after the other, by a background job that is not yours:

- label `cuts-base`: `ZTRONLP_CUTS=gomory,cover` (the default cut families);
- label `cuts-mir`: `ZTRONLP_CUTS=gomory,cover,mir` (the same with mixed-integer rounding cuts).

Their records appear as `REPO/.corpora/miplib2017/panel/cuts-base.jsonl` and
`REPO/.corpora/miplib2017/panel/cuts-mir.jsonl` when each run has ended (while a run is going
its file is `<label>.jsonl.partial`). Both take about five minutes together. The file
`/private/tmp/claude-501/s/642156962994/scratchpad/logs/cut22.5-panels.done` appears when both
have ended. Wait for it: `until [ -e <that file> ]; do sleep 5; done` (with a timeout of 9
minutes on the command). If it has not appeared after 9 minutes, report that and stop.

## What to do then

1. Run, from REPO: `python3 -I Scripts/miplib/compare.py cuts-base cuts-mir` and keep its whole
   output (it exits 1 when it lists a regression: that is a result, not an error).
2. From the two `.jsonl` files (one JSON object a line; the records of a solve have
   `instance`, `short` (the strategy's short name), `status`, `cuts`, `bound`, `objective`,
   `nodes`, `wall`, and, where a round of cuts ran, `rootBoundBefore` and `rootBoundAfter`),
   take the `bbdual` records of `aflow30a` and `a1c1s1` for both labels and compute the **root
   gap closed**: `(rootBoundAfter − rootBoundBefore) / (reference − rootBoundBefore)`. The
   reference is the optimum in `REPO/.corpora/miplib2017/miplib2017-v37.solu` (lines
   `=opt= <name> <value>`). Both instances are minimizations. Use `python3 -I` for the
   arithmetic; do not compute by hand. If a record has no `rootBoundBefore` or
   `rootBoundAfter` (no round of cuts ran, or the run was an error), say exactly that in the
   table cell instead of a number, and quote the record's `status` or `error`.
3. Append to the end of `REPO/HANDBOOK.md` (the file has no section of this name yet; if one
   has appeared meanwhile, append your subsection at the end of the file all the same):

   ```
   ## Gates of v0.2

   ### CUT-22.5: mixed-integer rounding cuts on the quick panel
   ```

   The subsection holds, in this order:
   - one paragraph: what was run (row CUT-22.5 of SPECIFICATION-v0.2.md, the date 2026-12-19,
     the two commands `ZTRONLP_CUTS=gomory,cover python3 -I Scripts/miplib/run-panel.py quick
     --label cuts-base` and the same with `gomory,cover,mir` and `--label cuts-mir`, the release
     runner, 2 threads, limits of 10 s for `dual` and 15 s for `bbdual`, the runs one after the
     other with two runners at a time inside a run), and that `dual` (an LP engine) has no cuts,
     so its rows measure the machine and not the cuts;
   - a table "Root gap closed" with one row per instance (`aflow30a`, `a1c1s1`) and label
     (`cuts-base`, `cuts-mir`): reference, root bound before, root bound after, gap closed as a
     percentage with one decimal, and the record's status, bound at the end and node count;
   - the table of `compare.py` as it printed it (every row, unchanged), and its list of
     regressions if it printed one;
   - two or three plain sentences on what the numbers show and what they cannot show. Rules
     for these sentences: state only what the two files show; two runs of 15 s each on six
     instances decide nothing about a default; a difference in time between runs that both
     hit the limit is not a difference; do not recommend anything.

   Write plain, complete sentences; no bold except none; no em dashes; numbers copied from the
   files, not rounded differently in two places.

## Report (your final message, plain text)

The four gap-closed numbers with their inputs; the exit code of `compare.py` and its
regression list, if any; the line count of HANDBOOK.md before and after; anything you could
not do as written.
