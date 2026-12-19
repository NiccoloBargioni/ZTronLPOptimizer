---
name: agents-on-opus-5-5
description: "User 2026-12-03: \"continua con Opus 5.5\" while the PRP-01 fix-pass agents ran on Fable 5.2; I took it to mean every agent, not only the main session"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 5594bccc-f512-4196-b074-49394c50d84b
  modified: 2026-12-06T01:52:40.355Z
---

On 2026-12-03, during the PRP-01 fix pass of [[spec-v02-sections-6-7-run]], the user switched the session with `/model claude-opus-5-5` and wrote "continua con Opus 5.5" while the workflow agents were running on Fable 5.2 (the model the spec rows name for authors and closing reviews). I stopped those agents and relaunched them on Opus 5.5.

**Why:** the user asked for it explicitly. My interpretation, not their words: it covers the subagents too, since `/model` alone already set the main session.

**Since then (2026-12-05, my reading, not the owner's words):** the owner ran the STB-01 sessions on Fable 5.2 again, and those sessions followed the rows: steps by Fable 5.2, per-step reviews and the Lean proofs on Opus 5.5 · high, the group's closing review (STB-01.5) on Fable 5.2 · xhigh, as `HANDOFF.md` item 6 planned. I asked the owner once, in the report of STB-01.5, whether agents should be on Opus 5.5; they did not take the question up (their reply, "Not now", was to another question). Do not ask again: follow the row unless they say otherwise.

**How to apply (the 2026-12-03 instruction, where it still holds):** run authors, reviewers and checkers on Opus 5.5 (the effort the row names: xhigh for authors and closing reviews, high for per-step reviews) until the user says otherwise; record reviews with `--by "Opus 5.5"`, and note in `STEPS.jsonl` that a step whose row names Fable 5.2 was done on Opus 5.5 at the owner's request. If unsure whether this still holds in a new session, ask once.
