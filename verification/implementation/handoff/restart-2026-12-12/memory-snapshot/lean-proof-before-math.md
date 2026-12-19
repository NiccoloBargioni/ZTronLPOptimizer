---
name: lean-proof-before-math
description: "Permanent owner rule (2026-12-05) — math is reasoned in exact arithmetic first, with a Lean proof written by an Opus 5.5 · high sub-agent; wait for a clean compile before going on. Lean 4.36 is local, Mathlib is not"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 5715b139-c1a6-4751-b303-63c98d65062f
  modified: 2026-12-05T13:22:37.606Z
---

**Permanent rule (owner, 2026-12-05, "Make it a permanent rule"):** when reasoning on math, do it in exact arithmetic first, with a LEAN proof: spin an Opus 5.5 High sub-agent that writes the LEAN, and wait for it to compile successfully before going on.

**Why:** the owner's words give no reason. My reading: floating-point and tolerance arguments in this solver have been wrong before (the Gomory row, the propagator's allowances), and an exact, machine-checked statement fixes what the code is supposed to approximate. First use (STB-01.1, `rayCheck`) bore it out: the Lean file proved two counterexamples to the spec's own formula before any code existed.

**How to apply:** before writing or changing code that rests on a mathematical claim (a certificate, a bound, a cut formula, a tolerance rule), state the claim over the rationals with no tolerances, start an Agent with `model: opus`, `effort: high` to write the file under `verification/lean/`, and do not start the dependent work until it compiles. Re-run the compile myself and read the definitions; the agent's report is not the check. Ask for "prove or refute" on anything I only suspect, and forbid silent weakening of a statement. Each proved or refuted claim also gets its test per [[defect-tests-before-fixes]].

Environment (2026-12-05): Lean 4.36.0 is installed (`/opt/homebrew/bin/lean`, elan). **Mathlib is not on this machine**; I did not download it (a download needs the owner's yes). Core Lean is enough for linear arithmetic: `Rat`, `grind`, `Rat.mul_nonneg`, vectors as `Fin n → Rat` with a recursive sum. Compile with `lean verification/lean/<File>.lean` (about 1 s), end the file with `#print axioms`, accept only `propext`, `Classical.choice`, `Quot.sound`. Model: `verification/lean/RayCheck.lean`. The older `GomoryRelaxation.lean` imports Mathlib and was only ever checked on the public web editor.
