---
name: stb-04-8-to-08-4-run
description: "Run of 2026-12-09 with the owner away: STB-04.8 to STB-08.4 built, reviewed, one fix cycle each; nothing committed; what waits for the owner is §13.17 items 16–22 and HANDOFF.md's section on the run"
metadata:
  node_type: memory
  type: project
  originSessionId: 612470e1-1b10-44cc-a781-055c8c0e7eb8
  modified: 2026-12-09T07:32:46.878Z
---

On 2026-12-09 the owner wrote: "Close STB 04.8 up to 08.4. Every math claim gets LEAN validated, every finding gets a red or green test, and every finding gets a 1 fix cycle on Opus 5.5 xhigh. I'm AFK so don't ask permissions."

The 22 steps are `done` in the journal (153 of 952) and every review the rows name is recorded with its one fix cycle. **Nothing is committed or pushed**: the owner has not asked.

**Where a next session starts:** `verification/implementation/HANDOFF.md`, section "The run of 2026-12-09", then `SPECIFICATION-v0.2.md` §13.17 items 16 to 22. Those items hold every decision I took without the owner (to confirm or undo), every switch I offered and did not build ([[open-choice-gets-a-switch]]), and the tests that fail on purpose. Put them to the owner before building on them. Final test records: `verification/implementation/handoff/final-2026-12-09/`.

**Why:** the owner was away and said not to ask; by their standing rules such decisions are documented as open, with tests both ways ([[kept-answer-limit-decision]], [[defenses-must-not-refuse-healthy-cases]]).

**How to apply:**
- My reading, not the owner's words: "don't ask permissions" covered this run's reviews and fix cycles only. [[step-budget-is-a-hard-stop]] stands for any other step.
- Three things the owner will want first (my judgement): the reference of row STB-08.4 for `shiftreg5-1` is contradicted by GLPK and by the package's own duals (item 22 c); the interior point is not deterministic unless `VECLIB_MAXIMUM_THREADS=1` (item 22 e); `.automatic` is the default now although §3.3 leaves that to gate G6 (item 20 a).

**How the run was orchestrated (practice that worked, for a later run of this size):**
- Only the orchestrating session changed the checkout. Authors and fix agents worked in scratch copies of the package and delivered kits or patches (tests patch first, run red in the checkout; then the sources patch, run green). Reviewers were read-only on frozen copies of `refs/steps/<id>`.
- A sub-agent cannot write a report `.md` file: ask for the report as its final message and save it from the transcript.
- A kit is applied only after its author has reported; a change to a delivered kit goes into a new folder (an author once amended a kit in place while it was being applied).
- When the checkout moves under a running agent (another kit landed), ask for a re-based delivery before applying.
- Two `swift` commands in one package folder wait for each other's build lock; release corpus runs (`MIPLIB2017Stability*`) go one after the other on a quiet machine.
- Disk was at 6 to 11 GB free all run: delete a scratch copy's `.build` as soon as its agent is done.
