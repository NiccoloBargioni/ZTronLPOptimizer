---
name: fix-design-run-recovered
description: "Fix-design run (75 issues) died at weekly limit 2026-11-22, was recovered and completed design-only on 2026-11-25; deliverable VERIFICATION-FIXES.md"
metadata:
  node_type: memory
  type: project
  originSessionId: f7364583-1c7d-416d-9a9c-a67372510b2f
  modified: 2026-11-24T23:04:38.333Z
---

The fix-design run (session 86d7a3ac, "Fix design and test planning", 2026-11-22/23) hit the weekly limit before any agent reported. Its scratchpad in /tmp was wiped; on 2026-11-25 the files were rebuilt from transcripts into `verification/design-recovered/` (untracked).

Recovered: `plan/BRIEF.md`, `plan/COORDINATOR-STATE.md` (issue map, 110 findings -> 75 issues), `plancheck.py`, `assemble.py`, finished sections CM-01, BB-12, BB-14, RT-04, RT-05, RT-06; drafts BB-13, IP-01, PI-03/04/09/11; prototype tests under `proto/`. Target deliverable was `VERIFICATION-FIXES.md` at repo root.

**Why:** scratchpad lives in /tmp and gets cleared; long multi-agent runs lose output if they stop.
**How to apply:** when resuming, skip the finished issues, and point agents' workspace at a durable folder, not /tmp. Related: [[skeptical-verification-run]].

Resumed 2026-11-25 under owner's rules (design only: no build/test/run, no clones, "fix cycles MUST not run"; one agent at a time; usage gate before each launch; Fable allowed up to the limit) and **completed the same day**: `VERIFICATION-FIXES.md` at the repo root (untracked, not committed; 76 sections = 75 issues + PI-12 measurement gates, 232 packages, text check 0 errors). Nothing in it was compiled or run. Sources of the document: `verification/design-recovered/plan/<TRACK>/<ISSUE>.md`, `front.md`, `back.md`; rebuild with `FIRST_TRACK_SECTION=6 python3 -I assemble.py <out>`; text check `./check.sh all`; history and per-batch notes in `RUN-LOG.md`. Open for the owner: the decisions of §5.3 (notably IP-03 vs IP-04 and IP-09), whether to commit, and when an independent agent executes the plan.
