---
name: spec-v02-sections-6-7-run
description: "Run of SPECIFICATION-v0.2 Sections 6 (cuts) and 7 (presolve), started 2026-12-03: scope, order, how it is orchestrated, how to resume from the step journal"
metadata:
  node_type: memory
  type: project
  originSessionId: 52b60b27-4c21-4eac-9d79-ec4ade6f342a
  modified: 2026-12-03T16:44:05.534Z
---

On 2026-12-03 the user asked: "Run SPECIFICATION-v0.2 Sections 6 and 7". Nothing of the spec was built before that day.

**Paused on 2026-12-03 at the user's request (usage ran out; another account is to pick it up).** Start from `verification/implementation/HANDOFF.md`: it has the three lanes, their next action, the briefs and reviews (`verification/implementation/handoff/`), and the decisions still to put to the user. All agents were stopped before changing a file. The user then asked for a commit: the state at the pause is commit `c24c04f` on `claude/verification-findings` (2 ahead of the remote, not pushed; the user has not asked for a push).

**State lives in the repo, not here:** `python3 -I Scripts/step.py status` (journal `verification/implementation/STEPS.jsonl`, snapshots under `refs/steps/<id>`). Resume from it; `step.py row <id>` prints a step's row. What finished groups handed to later ones (interfaces, traps, generator guarantees) is in `verification/implementation/NOTES.md`: quote the relevant part in each author brief and keep it current.

**Scope as I read it (my interpretation, not the user's words):** the groups designed by §6 and §7 and the tracks they belong to — PRE-01…25, MPR-01…05, PRB-01/02, CUT-01…23 — plus only the prerequisites their "Needs" name: DEF-12 (journal, first), X-01, X-02, X-06, PRP-01/02 (for PRB-01), BEN-01/02 (for MPR-05, CUT-18, CUT-22). Order: §12.2 stage 6 (presolve) then stage 7 (cuts). Gates G3/G4/G5 need G0, which needs stage-1 groups outside the two sections (BEN-03, DEF-00, DEF-04, DEF-13): not decided with the user yet.

**Decisions taken at the start:**
- Baseline committed as `4f2ca58` "Baseline for SPECIFICATION-v0.2" on `claude/verification-findings`, because spec §3.5 says the tree is committed before any step changes `Sources/`. Nothing after it is committed; the user has not asked for further commits.
- Row DEF-12.8 amended in the spec: snapshots are built on a temporary index so new files are included (`git stash create` leaves them out).
- Baseline suite on `4f2ca58`: 821 tests green, 2 known issues in `IllConditionedTests` (N-1 of [[fix-plan-execution]]).

**How it is orchestrated:** each step is done by the agent and effort its row names (Agent tool with `model` and `effort`), one author agent per group continued across its steps; reviews by a fresh agent on the model the row names, on `step.py diff <id>` (or `--group`); findings go back to the author; I record `step.py review …` myself. One checkout, two build lanes at most (since 2026-12-03): the presolve chain in one, a group on disjoint files (generators PRE-03/04, then the cuts chain CUT-01…) in the other; authors are told that a build failure in the other lane's files means "wait 90 s and retry, never touch". A third lane is allowed only while all lanes are critical groups (authors idle during the per-step reviews) and its files and test file are its own: PRP-01/02 (`Propagation.swift`, `PropagationTests.swift`) started that way beside PRE-08 and CUT-05. Reviewers are read-only (no `swift` commands) and run beside all lanes; they read snapshot copies I place in the scratchpad (`git show refs/steps/<id>:<path>`, plus `diff -u` against the previous step: `git diff <ref> -- path` shows untracked files as deleted). Deviations from a row are written into the row first (`SPECIFICATION-v0.2.md`) and noted in the journal as `"event":"note"` lines.

Critical groups (PRE-08, CUT-05, CUT-06, …): the author does one step and stops; a fresh Opus 5.5 · high reviewer reads that step (`step.py diff <id>`) before the next step starts; the findings and the go-ahead for the next step go back to the author in one message. A fix pass that rewrites a file with new mechanisms gets a second, short review. Reviewer proposals that change the design rather than fix a defect are not adopted: they are listed as "Open" in NOTES.md and left as an open finding in the journal (CUT-03.6 has one), to be decided on the cut measurements of CUT-18/CUT-22.

**Two redesigns decided by me after reviews, both on 2026-12-03 (the user was told of the first; neither is user-approved, both follow [[defenses-must-not-refuse-healthy-cases]]):**
- Cuts: the closing review of CUT-05 found the Gomory row invalid when a basic column has an infinite bound. §6.5 and §6.7 were rewritten ("the row keeps the terms of its basic columns") and steps CUT-05.7…05.16 appended (spec now 952 steps). The Lean file `verification/lean/GomoryRelaxation.lean` and the user's two proof tests (healthy input not refused; the defect fixed) must be redone for it: CUT-05.16 and CUT-06.4 carry them.
- Propagator: the review of PRP-01.6 showed its tolerance rules disagree with each other. §8.2 now says the propagator answers to `IncumbentRule.admits` (§9.5): every implied bound and row test carries the row's allowance, nothing is clamped.

**Why:** the run takes tens of hours of tool time and will span sessions; see [[spec-planning-directives]] (no cuts, time is not a problem, reviews stay).
**How to apply:** in a new session, read `step.py status`, keep to the scope above unless the user widens it, and do not redo the baseline commit.
