---
name: def14-run
description: "Group DEF-14 (constant registry, literal lint, tolerance sensitivity run) built and reviewed on 2026-12-09; after the review 17 of 26 settled (A1, B1, F1 repaired), 9 open with failing tests; nothing committed; what it cost"
metadata:
  node_type: memory
  type: project
  originSessionId: 29a7bd68-5314-4098-8299-8db2ccafa276
  modified: 2026-12-09T12:51:55.851Z
---

On 2026-12-09 the owner wrote "From specification, run DEF-14 and review at the end". All seven steps are `done` in the journal (160 of 952). The row's group review (Opus 5.5 · medium) found 26. Asked whether to correct the sentences myself and have one Opus 5.5 · xhigh sub-agent write failing tests for A1, B1, F1 and close the gaps, the owner answered "Yes, do both": now 14 fixed, 12 open, each open one with a test that fails on purpose (`Scripts/lint-findings-selftest.sh`, `ScaledSearchToleranceFindingTests`, `Scripts/miplib/runner-findings-selftest.sh`); then, asked "Should I repair A1, B1 and F1 now?", the owner answered "Yes, repair them": repaired by the session without an agent in about 25 minutes (A1 and B1 in `lint.sh`, F1 by an internal `NodeLPStrategy.searchTolerances`, no public API change), now 17 fixed, 9 open (A2–A7, B2, B3, the runner's unknown-strategy record). The `cinca` `bbdual` failure at scale 10 turned out not to be F1 (measured on the repaired tree). **Nothing is committed**: the owner has not asked.

State lives in the repo: rows DEF-14.1–14.7 "Built:" texts, §13.17 item 23 (Automatic/CPSAT take no tolerances), `NOTES.md` section "The constant registry, the literal lint, the sensitivity run", `handoff/review-def14/report.md`, `handoff/redgreen-def14/`.

**Why:** the review found three defects (now repaired) that later steps rely on: the lint's `Tolerances` exclusion swallows a file after a one-line `extension Tolerances … {}` (A1); "the allowlist only shrinks" is not enforced (B1); `BranchAndBound` scales only its node LPs (F1). The sensitivity run is not clean (6 of 24 differ; `control20-5-10-5` dual at 0.1 claims optimal on a point missing rows by 0.196).

**How to apply:** before building on DEF-14 or running G6/G12, read the review's findings and the owner's answer to the closing question of that session. Costs to quote next time (my measurements): the session did the steps itself, preparing each in the scratchpad before `step.py start`; about 1h45 wall for the group, of which machine time: Simplex target test 3.5 min ×2, warnings-as-errors build 1.5 min, runner release build 1.2 min, two stability-class panel runs 5.5 min each. Group review on 7 Swift files plus shell, Python and a corpus run, briefed with questions A–H and "the mutant that survives": 236k tokens, 54 tool calls, 9.8 min. The follow-up sub-agent (Opus 5.5 · xhigh: 11 red lint cases, 1 red Swift suite, 1 red runner case, 12+6 mutants): 224k tokens, 83 tool calls, 16.6 min; I had quoted about 300k and 20–30 min. A shell script's findings fit a findings script beside the selftest, so `lint-selftest.sh` stays green. Related: [[step-budget-is-a-hard-stop]], [[defect-tests-before-fixes]], [[stb-04-8-to-08-4-run]].
