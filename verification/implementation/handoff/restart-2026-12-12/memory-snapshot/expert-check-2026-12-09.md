---
name: expert-check-2026-12-09
description: "2026-12-09 check of an outside expert's advice (neos-3083784 LP vs HiGHS, heuristics); HiGHS 1.16.1 installed via brew; probe + logs in .corpora/miplib2017/expert-check-2026-12-09"
metadata:
  node_type: memory
  type: project
  originSessionId: 1b666c00-b466-4e9d-a5cc-83e31af87a41
  modified: 2026-12-09T10:47:22.558Z
---

User asked (2026-12-09) to try an expert's two suggestions: run neos-3083784-nive's root LP alone vs HiGHS, and test root heuristics. HiGHS 1.16.1 is installed (`brew install highs`, `/opt/homebrew/bin/highs`) at the user's request: use it as the reference solver.

Probe package (path dependency on the repo), MPS parser and every log: `.corpora/miplib2017/expert-check-2026-12-09/` (gitignored). Tests written on the owner's "Yes, write the tests" (per [[defect-tests-before-fixes]]), release only, uncommitted: `MIPLIB2017ExpertCheckTests` (8 green: HiGHS agreements, warm node 2 iterations, demonstrations) and `MIPLIB2017ExpertCheckFindingTests` (4 tests, 9 issues, red on purpose: unscaled root LP, R1805 above the floor, no root point on five instances, long dive). Listed in HANDOFF.md "Failing on purpose". Nothing under Sources/ changed.

**Why:** reference results for the B&B weakness of [[miplib2017-sweep]]. **How to apply:** reuse the probe and HiGHS before re-measuring; do not re-derive the reference-0 artefact of neos-3083784 (opt 0 holds only with binaries at ~1e-9 times 1e10 big-M).
