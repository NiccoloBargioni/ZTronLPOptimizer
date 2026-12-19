---
name: io01-run
description: "Group IO-01 ($ comments in MPS) built and reviewed 2026-12-09: wairoa now reads; item 24 repaired both ways on the owner's word (\"repair both\"); review 9 of 11 settled, open F1 (item 25) and F3; item 26 found and fixed on the owner's word; nothing committed"
metadata:
  node_type: memory
  type: project
  originSessionId: 89ac0032-4d29-4652-b611-13c24ddb4b88
  modified: 2026-12-09T13:51:29.303Z
---

On 2026-12-09 the owner wrote "From specification, run IO-01 and review at the end". Both steps are `done` (IO-01.1 206 s, IO-01.2 95 s), built by the session on Opus 5.5 (rows name Sonnet 5.5 · medium), each prepared in the scratchpad before `step.py start`. **Nothing is committed**: the owner has not asked.

State lives in the repo: rows IO-01.1/01.2 "Built:" texts, §13.17 item 24, `NOTES.md` section "`$` comments in MPS", `handoff/redgreen-io01/` (runs, corpus scan, runner read records), `handoff/review-io01/report.md`.

**After the review (owner, 2026-12-09, "Yes, do both")** to my offer to correct F6–F9 and close gaps F2, F4, F5 myself with failing tests for F10 and F1, no agent: done in about 15 minutes; 4 green tests, 4 mutants (one `swift test` run each on the whole test file, 37 s for five runs including the old reader: a single run shows both the gap and its closing), 2 new red tests; review recorded 7 fixed of 11. Then I asked "(a) or (b)?" for item 24 and the owner answered **"repair both"**: I read it as both repairs, active together with no switch (the writers rename `$` names, the reader keeps a declared one where a name may stand), not as "both findings" (item 25 stays open). Done without an agent in about 20 minutes: the finding's two tests moved into `MPSFormatTests` with the name expectation changed to the rewriting (said so in the spec), 3 new reader tests, all red first (`handoff/redgreen-io01/repair/`). A new test of mine caught a pre-IO-01 defect (` UP $y 4   $ note` refused): recorded as red item 26 and put to the owner, who answered "Yes, fix item 26": the search now goes on past a `$` field where no comment may start (one line), its test moved into `MPSFormatTests`. Open: item 25 (F1), F3.

**Why it matters:** since the repair a round trip renames `$` names (`_y`; fixed `C0000001`), and an undeclared `$` name in a name position is silently a comment; `MPSDollarNameFindingTests` no longer exists. No MIPLIB 2017 name starts with `$` (scan of the whole collection, 35 s with `xargs -P 6`).

**How to apply:** before building IO-02/IO-03 (which add MPS sections), read the notes section and the owner's answer to the review's closing question. Costs to quote (measured): group review on one 30-line function + 300 test lines, Opus 5.5 · medium: 115k tokens, 7 tool calls, 5.1 min (I had quoted 130k and 6–10 min). MIPLIB runner release rebuild after a Core change: 29 s; reading ivu59 (38.7 M lines): 52 s. Related: [[def14-run]], [[step-budget-is-a-hard-stop]], [[defect-tests-before-fixes]], [[open-choice-gets-a-switch]].
