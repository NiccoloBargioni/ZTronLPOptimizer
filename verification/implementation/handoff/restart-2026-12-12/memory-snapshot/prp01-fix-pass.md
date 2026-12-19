---
name: prp01-fix-pass
description: "PRP-01 propagator fix pass (2026-12-03/04): three builds done and verified, paused 2026-12-04 at \"Pausa\" in the closing round; resume from HANDOFF.md lane 1"
metadata:
  node_type: memory
  type: project
  originSessionId: 5594bccc-f512-4196-b074-49394c50d84b
  modified: 2026-12-04T08:54:16.814Z
---

Owner, 2026-12-03: "Esegui e verifica correzione di PRP-01, dimostra ogni cosa che scopri con un caso di test", then "prima di eseguire i fix, scrivi dei casi di test che dimostrano il difetto; devono fallire prima del fix e passare dopo" (see [[defect-tests-before-fixes]]), then "continua con Opus 5.5" ([[agents-on-opus-5-5]]). Ultracode was on: one workflow per phase, findings refuted adversarially.

**State at the pause (2026-12-04, owner: "Pausa"):** three builds of `Sources/ZTronLPCore/Model/Propagation.swift` (decisions D-A to D-U in `verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md`, none yet told to the owner) are verified green: 71 propagator tests, 19 RowActivity tests, the full suite (1,099, 0 failures), fuzz, differential and closing review. The closing round was not run: 61 mutants left, the D-U killers, a stronger `keeps` helper, a last wording amendment, the code docs, a closing review. The list and the never-run script are in `verification/implementation/HANDOFF.md` lane 1 and `handoff/prp01-round3/`. Nothing is committed (the owner has not asked). The review of PRP-01.6 is still unrecorded in the journal (8 of 8 fixed).

**Why:** the run spans sessions, and the scratchpad clones (c1–c3) used for builds may be gone.
**How to apply:** on resume, read HANDOFF lane 1 first, recreate package copies if the scratchpad is empty, and finish the closing round before PRP-01.7. Report D-A…D-U and §13.17 items 9–10 to the owner in Italian, with the costs in numbers ([[defenses-must-not-refuse-healthy-cases]]). Part of [[spec-v02-sections-6-7-run]].
