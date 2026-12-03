# Handoff: run of SPECIFICATION-v0.2 Sections 6 and 7

Paused on 2026-12-03 at the owner's request ("pause builders … save current progress so
that a different account can pick up … preserve PRP-01 fix"). Everything needed to go on is
in this repository; nothing depends on the session that wrote it.

## Where things stand

- Branch `claude/verification-findings`, two commits ahead of its remote: the baseline
  `4f2ca58` "Baseline for SPECIFICATION-v0.2" and, at the owner's request, the state at the
  pause (the commit that holds this file: `git log -1 -- verification/implementation/HANDOFF.md`).
  **Neither is pushed**: the owner has not asked for a push. Work done after the pause is
  committed only when the owner asks.
- The ref `refs/handoff/2026-12-03` holds the same tree but for this file (taken just before
  the commit; not a branch, not pushed). Every finished step also has its own snapshot
  under `refs/steps/<id>`.
- `python3 -I Scripts/step.py status`: 109 steps done of 952. The spec passes its lint
  (`python3 -I Scripts/spec-lint.py SPECIFICATION-v0.2.md; echo "exit $?"` → 160 groups,
  13 gates, 952 steps, exit 0).
- All three agents that were running were stopped. **None of them had changed a file**: the
  propagator files are byte for byte those of `refs/steps/PRP-01.6`, the cut files those of
  `refs/steps/CUT-05.6`, the presolve files those of `refs/steps/PRE-08.6`. Each of those
  states passed its test filter when its step was closed. CUT-05.7 was not started in the
  journal.
- The agents cannot be resumed from another account. Each lane needs a new author agent,
  briefed from the files named below.

## The three lanes and their next action

### 1. Propagator (PRP-01, PRP-02): the fix pass after the review of PRP-01.6 — not built yet

This is the "PRP-01 fix". It exists as a decision, an amended spec and a brief; no code.

- Done: PRP-01.1 to PRP-01.6. Review of PRP-01.6 received (8 findings, 2 high) and **not
  yet recorded** in the journal (`reviews owed: PRP-01.6`).
- The review: `handoff/review-prp01-6/REVIEW.md` (the reviewer's probes are beside it).
- The decision: the propagator answers to the incumbent rule of §9.5
  (`Sources/ZTronLPBranchAndBound/IncumbentRule.swift`, `admits`). Every implied bound and
  every row test carries the allowance of its row; nothing is clamped; a continuous column
  crossed within the allowances of its two bounds is no finding. Already written into
  §8.2 ("What the propagator promises") and rows PRP-01.4, 01.5, 01.6, 01.8 of the spec
  (script: `handoff/amendments/amend_prp01_review6.py`; journal note of 16:37:21Z).
- The brief the author was given, with the derivation of the allowance and the hand values
  of the rows: `handoff/BRIEF-PRP-01-fix-pass.md`. **Next action: give that brief to a new
  Fable 5.2 · xhigh author** (files: `Sources/ZTronLPCore/Model/Propagation.swift`,
  `RowActivity.swift`, and their two test files). It is a fix pass, not a step: no
  `step.py start`. When it is built: `step.py review PRP-01.6 --by "Opus 5.5" --effort high
  --findings 8 --fixed <n>`.
- Then PRP-01.7 (`lockCounts`), whose Opus 5.5 · high review must also read the fix pass
  (it rewrites the heart of 01.4 to 01.6), PRP-01.8 (closing review Fable 5.2 · xhigh,
  `Scripts/lint.sh`), PRP-02.1 to 02.4.
- The hand values in the rows were worked out by hand and not yet run. A value that does
  not come out is a spec defect to amend, not something to bend the code to.

### 2. Cuts (CUT-05 onward): redesign written into the spec, first step briefed — not built yet

- Done: CUT-01 to CUT-04 and CUT-05.1 to 05.6. The group's closing review (Fable 5.2 ·
  xhigh) is recorded with 9 findings, 0 fixed: `handoff/review-cut05-group/REVIEW.txt`.
  Its first finding is a validity defect (a basic column with an infinite bound).
- The decision: "the row keeps the terms of its basic columns". §6.5 steps 1 to 4 and
  §6.7 are rewritten; steps **CUT-05.7 to CUT-05.16** are appended to the group; rows
  CUT-06.1 to 06.4, CUT-07.2, CUT-12.1, CUT-12.2 and CUT-18.2 follow; CUT-12 now needs
  PRP-01 (scripts: `handoff/amendments/amend_design.py`, `amend_rows.py`; journal note of
  16:28:17Z).
- The numbers in the new rows come from a prototype in exact arithmetic:
  `handoff/cut-redesign/proto2.py` (`python3 -I` runs it).
- The brief for the first new step: `handoff/BRIEF-CUT-05.7.md`. **Next action: give it to
  a new Fable 5.2 · xhigh author** (files: `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`,
  `GomoryCuts.swift`, `Cut.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`). One
  step at a time, an Opus 5.5 · high review after each, the closing review of CUT-05.16 by
  a fresh Fable 5.2 · xhigh agent.
- When CUT-05.14 is done the open finding of CUT-03.6 (the "dynamism band") is closed by
  it: record the review of CUT-03.6 again as 7 of 7. When CUT-05.16 is done, record the
  review of CUT-05.6 again with what was fixed.
- Owed to the owner from this lane (their own requests, see below): the two proof tests
  and the Lean proof, both to be redone for the redesign.

### 3. Presolve (PRE-08 onward): closing review of PRE-08 to be run again

- Done: PRE-01 to PRE-07 and PRE-08.1 to 08.6 (92 tests in `PresolveTests`, full
  `swift test` exit 0 as reported by the author).
- The closing review of the group (Fable 5.2 · xhigh, a fresh agent) was stopped before
  it reported. **Next action: run it again.** What its agent had written so far is in
  `handoff/review-pre08-group/probe/` (probes only, no findings). Give the reviewer the
  diff of the group (`refs/steps/PRE-07.*` end → `refs/steps/PRE-08.6`) and these known
  gaps: P3 fires 0 times on the 60 random problems (21 times on 19 of 120 constructed
  ones); the mutant "E not rounded up" survives; ask for a test that pins the `nextUp` of
  the bound rounding plus the activity sum's allowance.
- Then the fix pass, `step.py review PRE-08.6 --by "Fable 5.2" --effort xhigh …`, the
  rewrite of the stale "Forcing rows (PRE-07, P3)" section of `NOTES.md`, and PRE-09 to
  PRE-25 (row PRE-12.1 is already amended), MPR-01 to 05, PRB-01/02.

## How the run is orchestrated

- Per step: `python3 -I Scripts/step.py start <id>` **before** any work, the work, then
  `python3 -I Scripts/step.py done <id> --filter <test>; echo "exit $?"` (never piped). The
  last step of a group also runs `Scripts/lint.sh`. `step.py row <id>` prints a row.
- Each row names its agent and its review. Critical groups (PRE-08, CUT-05, CUT-06,
  PRP-01, …): Fable 5.2 · xhigh code steps, an Opus 5.5 · high review after every code
  step, a closing review of the group by a fresh Fable 5.2 · xhigh agent.
- Reviewers are read-only and work on snapshot copies outside the repository
  (`git show refs/steps/<id>:<path>` and `diff -u` against the previous step).
- A row that cannot be done as written is a spec defect: amend the row in
  `SPECIFICATION-v0.2.md` (scripts that assert each old string occurs exactly once), run
  the lint, and append a `{"step":…,"event":"note",…}` line to `STEPS.jsonl`.
- One author per lane, lanes on disjoint files; an author that sees a build failure in a
  file that is not its own waits 90 s and retries, and never touches it.
- What finished groups hand to later ones is in `NOTES.md`. Two of its sections are stale
  and marked for rewriting: "Forcing rows (PRE-07, P3)" (after PRE-08 closes) and the
  Tableau section (after CUT-05.15: it still describes the error of the row); a section on
  the propagator is still to be written when PRP-01 closes.

## The owner's standing instructions

- "Run SPECIFICATION-v0.2 Sections 6 and 7." Scope as the previous session read it (an
  interpretation, not the owner's words): PRE-01…25, MPR-01…05, PRB-01/02, CUT-01…23, plus
  the prerequisites their "Needs" name (DEF-12, X-01, X-02, X-06 done; PRP-01/02 in
  progress; BEN-01/02 done).
- Work packages of at most 5 minutes; no cut lists ("time is not a problem"); a built
  defense per risk; reviews stay; the goal is to prove every provable MIPLIB 2017 sweep
  problem.
- A safety fix must not refuse a healthy case: weaken by the measured error instead, and
  report such costs with numbers.
- Commit or push only when the owner asks. Never push.
- Two tests were asked for by name: one proving that healthy input is not rejected, one
  proving that the defect that made the fix necessary is fixed. The pair at tableau level
  exists and passes (`aCorrectlyFactoredBasisKeepsItsRowsWhateverTheBounds`,
  `theRowErrorCoversAMissAtEveryFeasiblePoint`), but it proves the first design. The
  redesign carries the pair in CUT-05.16 and CUT-06.4: run them yourself and show the
  owner the output.
- "Can you prove the exact arithmetic in Lean?": `verification/lean/GomoryRelaxation.lean`
  proves the first design (checked on the public Lean web editor; no Lean is installed
  here, and installing it needs the owner's yes: the question was asked once and not
  answered, do not ask again unless they raise it). For the redesign it needs: a lemma for
  a term dropped against its range or raised to a floor; the general theorem through
  `gomory_relaxed` with `xB = 0` and every column in the sum; the Defect, Healthy and
  unbounded-column scenarios with the numbers of `proto2.py`. Not started.

## Decisions taken without the owner, to put to them

1. The cut redesign (lane 2). The owner was told of it and of the reason; they have not
   answered. Its measured costs: a healthy basis with bounds of 1e9 keeps its cut relaxed
   by 2.2e-7; with 1e15 it keeps it relaxed by 0.20 (the first design gave no row); a
   column with no finite bound that cannot be eliminated still refuses the row, counted by
   reason.
2. The propagator's tolerance rule (lane 1). Not yet told to the owner.
3. Still open from the start: gates G3, G4 and G5 need G0, which needs groups outside
   Sections 6 and 7 (BEN-03, DEF-00, DEF-04, DEF-13). In scope or not?

## Open findings and design items (for the final report)

- Journal: PRP-01.5 (1 of 9 open: contributions above 1e15 counted as unknown), PRE-08.3
  (1 of 11: P3 per-column bound rounding record), CUT-03.6 (1 of 7, closed by CUT-05.14),
  CUT-05.6 (9 of 9, closed by CUT-05.7…05.16).
- Listed as "Open" in `NOTES.md`: P1 and P2 read nearest sums; `normalizeBounds` rounds
  integer bounds without a postsolve step (MPR); the fallback of §7.5 (PRE-18).
- Cuts: a basic column with a range of 1e13 or more costs its cut a visible relaxation
  (the row can truly be off by that much in doubles); refining ρ in double-double would
  remove it and is not specified.
