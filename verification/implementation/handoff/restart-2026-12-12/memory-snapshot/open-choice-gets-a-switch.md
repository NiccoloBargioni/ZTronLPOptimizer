---
name: open-choice-gets-a-switch
description: "Owner 2026-12-08 on STB-04.2: when a spec row can be read two ways, build both behind an enumeration parameter, the row's reading as default, and decide later by measurement"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 7ab71800-682d-4053-8d26-5fd0dd32134b
  modified: 2026-12-08T13:08:16.291Z
---

On 2026-12-08, at the close of STB-04.2, I reported that the row's two sentences disagreed (set `violation` "whenever a point is returned" against "an infeasible LP has `nil`": the simplex returns a point with an infeasible answer), that I had built what the row's test says, and that the other reading would change the row's test. The owner's whole reply: "Can we build both, adding an enumeration parameter that switches between them, and then pick the row as default, and we will test what works best later".

What I built: `enum Simplex.InfeasiblePointViolation { omitted, measured }`, the last parameter of `Simplex.init` and of `postsolved`, default `.omitted`; tests for both settings written first; the open choice kept in spec §13.17 item 15 with the owner's words; the new public names in Appendix A.

**Why:** the owner's words give only "we will test what works best later". My reading: an open behaviour question is settled by measurement, not by argument, and a switch keeps both sides runnable until then. It goes with [[kept-answer-limit-decision]] (a choice documented as potentially problematic, with tests both ways).

**How to apply (my reading, not confirmed as a standing rule):** when a step meets two defensible behaviours and the choice is the owner's, build the one the row's test names, report the other in a line, and offer the switch as the closing question; do not build the switch unasked ([[step-budget-is-a-hard-stop]]). When it is asked for: the spec row's reading is the default, existing call sites compile unchanged (new parameter last, with a default), each setting gets its test ([[defect-tests-before-fixes]]), and the notes say that the deciding measurement is not designed yet. Cost measured: 241 s in the journal, by reopening the step with `step.py start <id> --again` so that the step's snapshot and its owed review cover both passes.
