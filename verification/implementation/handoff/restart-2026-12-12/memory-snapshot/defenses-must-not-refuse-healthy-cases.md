---
name: defenses-must-not-refuse-healthy-cases
description: "User feedback 2026-12-03 during the spec v0.2 run: a numerical-safety fix that makes the solver refuse a healthy case (a correctly factored basis) is not acceptable; look for a way to keep the case"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 52b60b27-4c21-4eac-9d79-ec4ade6f342a
  modified: 2026-12-03T13:57:11.111Z
---

On 2026-12-03, during the run of SPECIFICATION-v0.2 Sections 6–7 ([[spec-v02-sections-6-7-run]]), I reported that the CUT-05 fix (Gomory row error bounded over the columns' bounds instead of at the LP point) refuses tableau rows of a correctly factored basis when a basic column has a large finite bound. The user answered: "Cut 5 fix costs to refuse a correctly fa[c]tor[ed] basis? Not good. Maybe there's a way to tell a priori if the patch is needed on the current instance?"

**Why:** the goal of the project is to prove every provable MIPLIB 2017 problem ([[spec-planning-directives]]); a defense that throws away cuts or reductions on healthy instances works against it.

**How to apply (my interpretation):** when a review finding leads to a guard that refuses, skips or rejects, first state what it costs on healthy input, and prefer a repair that keeps the case: weaken by the measured error instead of refusing (for the Gomory row: relax the cut's right-hand side by error / min(f₀, 1 − f₀) and let the efficacy test decide), or apply the guard only where it is shown to be needed. Report such a cost to the user when it appears, with numbers, rather than only listing it for a later measurement.
