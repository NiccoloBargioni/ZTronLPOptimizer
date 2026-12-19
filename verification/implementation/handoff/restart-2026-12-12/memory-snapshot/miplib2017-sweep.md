---
name: miplib2017-sweep
description: MIPLIB 2017 sweep (current vs HEAD, 60 s) STOPPED for good at 934/1065 (87.7%) on 2026-11-28 after a memory crash; tables final
metadata:
  type: project
---
User asked (2026-11-26) for every MIPLIB 2017 collection instance x every strategy, current tree vs HEAD 3130157, with two markdown tables (found value + check vs miplib2017-v37.solu + time). Scope chosen by the user: whole Collection Set, 60 s per run.

State: `.corpora/miplib2017/sweep/` (gitignored): drive.py (resumable; rerun to continue), results-current.jsonl / results-head.jsonl, `python3 -I tables.py > MIPLIB2017-SWEEP.md` builds the tables, README-sweep.md. Ran 2026-11-26 13:25 to 2026-11-28 09:42. The Mac then crashed (kernel watchdog panic: runner processes at 37-66 GB on a 24 GB machine, though every solve got a 4 GB memoryBudget). The user chose to stop at 87.7% (current 934, HEAD 931 problems); do not resume it. MIPLIB2017-SWEEP.md was regenerated from the final data. Findings it produced: N-9 (InteriorPoint ignores the time limit on models above ~130k rows, in README/PROGRESS), the supportcase35 dual-simplex unbounded regression, and the unconfirmed memory-budget defect. A post-fix sweep should use `--only` with the same set of problems. The baseline is still uncommitted, so it should be committed before any change to Sources/ (the user said "not yet" on 2026-11-28).

**Why:** a run longer than any session. **How to apply:** treat the jsonl files as the final baseline data; regenerate tables from the jsonl files. Related: [[fix-plan-execution]].
