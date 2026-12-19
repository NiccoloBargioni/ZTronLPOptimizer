---
name: kept-answer-limit-decision
description: "Owner 2026-12-06 on spec §4.2: an answer kept after a failed re-solve must not stay `.optimal` at any size of violation — \"limit it, but document this choice as potentially problematic\""
metadata:
  node_type: memory
  type: feedback
  originSessionId: 4f4b3309-21e3-4f80-a416-6ae1b15bed04
  modified: 2026-12-06T11:21:49.326Z
---

On 2026-12-06, at the end of STB-02.1, I asked the owner whether an answer kept after a failed second run should stay `.optimal` whatever the size of its violation, as SPECIFICATION-v0.2 §4.2 then said (measured: `.optimal` at −10 where the optimum is −11). Their answer, verbatim: "no, limit it, but document this choice as potentially problematic".

What I had recommended, and built on that answer: keep `.optimal` only while the answer misses the problem as given by at most a small multiple of the tolerances (10, `Simplex.nearMissFactor`; `supportcase35` measured at 2.384), otherwise return what the second run concluded. Written up as the owner asked in spec §13.17 item 12, still open for them: the limit bounds the violation, not the distance from the optimum (a kept answer 5 tolerances out was 500 above the optimum; a refused one 100 tolerances out was within 1e-8).

**Why:** the owner gave no reason. My reading: a status the solver has itself measured to be false is worse than a failure, even though a threshold can refuse an answer that was right, which [[defenses-must-not-refuse-healthy-cases]] warns against; hence the order to document the limit as a choice that may be wrong, not as settled.

**How to apply:** when a defense would return a claim that the solver has measured to be false, bound it rather than keep it unconditionally, and write the bound into the spec's open questions (§13.17) as potentially problematic, with the cases it gets wrong in each direction, each shown by a test (a kept answer far from the optimum; a refused answer that was right). Do not present a threshold as settled. The math of the threshold goes through [[lean-proof-before-math]], the cases through [[defect-tests-before-fixes]].
