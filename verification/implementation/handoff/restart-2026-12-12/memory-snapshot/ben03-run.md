---
name: ben03-run
description: "Group BEN-03 (memory watchdog, sweep.py, parallel cap) built 2026-12-09, review 14 findings, 0 fixed, put to the owner; BEN-01/02 were already done on 2026-12-03; nothing committed; costs to quote"
metadata:
  node_type: memory
  type: project
  originSessionId: ff0ee49d-33a0-4c34-b868-3ac6a551dede
  modified: 2026-12-09T14:39:14.645Z
---

On 2026-12-09 the owner wrote "From specification, run BEN-01 to BEN-03 and review at the end". BEN-01 and BEN-02 had been built and reviewed on 2026-12-03 (journal), so only BEN-03.1–03.4 were built: by the session on Opus 5.5 (rows name Sonnet 5.5 · medium), each prepared and run in the scratchpad before `step.py start`, journal 40, 73, 30, 79 s, `done --no-build` (no Swift change). **Nothing is committed**: the owner has not asked.

State lives in the repo: rows BEN-03.1–03.4 "Built:" texts, `NOTES.md` section "Memory watchdog and sweep driver (BEN-03…)", `handoff/redgreen-ben03/` (red/green runs, row commands), `handoff/review-ben03/report.md` (+ reviewer's `mutate.py`, `mutants.out`, `pool_model.py`).

**Review (Sonnet 5.5 · medium, the row's): 14 findings, 0 fixed, all open, put to the owner.** The ones that matter most (my judgement): Ctrl-C keeps the queued jobs running and marks in-flight instances done, so a resume skips them (finding 1, inherited from drive.py); the cap is per driver and `sweep.py` has no lock (3); the watchdog fails open when `ps` fails (2); 16 of 18 mutants survive (13).

**Why:** BEN-03 is a stage-1 prerequisite of gate G0 and of PRF-03 (the proof sweep builds on `sweep.py`).

**How to apply:** before building PRF-03 or DEF-10, or running G0, read the owner's answer to this run's closing question. Costs to quote (measured): group review on three new Python files + a 150-line diff, Sonnet 5.5 · medium, 136k tokens, 17 tool calls, 9.2 min (I quoted 150–250k, 8–15 min). `test_watchdog.py` 18 tests in 12–15 s; quick panel 41 s; runner release rebuild 12 s. A measurement script that loads `watchdog.py` from the checkout must set `sys.dont_write_bytecode` or it leaves `Scripts/miplib/__pycache__`. Related: [[io01-run]], [[def14-run]], [[step-budget-is-a-hard-stop]], [[defect-tests-before-fixes]], [[miplib2017-sweep]].
