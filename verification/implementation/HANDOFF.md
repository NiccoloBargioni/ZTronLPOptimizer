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
- (2026-12-09: 153 steps done; the run of that day, STB-04.8 to STB-08.4, has its own section
  below, "The run of 2026-12-09": **read it first**.)
- (2026-12-09, afternoon: group DEF-14, the constant registry, the literal lint and the
  sensitivity run, done at the owner's word "From specification, run DEF-14 and review at the
  end": 160 steps done. What later steps must do is in `NOTES.md`, "The constant registry, the
  literal lint, the sensitivity run"; the open question in §13.17 item 23; the sensitivity
  run's six differences in HANDBOOK; the group review in `handoff/review-def14/report.md`: 26 findings, 17 settled (sentences corrected, test gaps closed, A1, B1 and F1 repaired at the
  owner's word), 9 open, each with a test that fails on purpose: A2 to A7, B2 and B3 in
  `Scripts/lint-findings-selftest.sh`, the runner's unknown-strategy record in
  `Scripts/miplib/runner-findings-selftest.sh`; their repair is the owner's call.)
- `python3 -I Scripts/step.py status`: 109 steps done of 952. The spec passes its lint
  (`python3 -I Scripts/spec-lint.py SPECIFICATION-v0.2.md; echo "exit $?"` → 160 groups,
  13 gates, 952 steps, exit 0).
- (2026-12-03; since then lane 1 has built the PRP-01 fix pass, see below.) All three agents
  that were running were stopped. **None of them had changed a file**: the
  propagator files are byte for byte those of `refs/steps/PRP-01.6`, the cut files those of
  `refs/steps/CUT-05.6`, the presolve files those of `refs/steps/PRE-08.6`. Each of those
  states passed its test filter when its step was closed. CUT-05.7 was not started in the
  journal.
- The agents cannot be resumed from another account. Each lane needs a new author agent,
  briefed from the files named below.

## The three lanes and their next action

### 1. Propagator (PRP-01, PRP-02): the fix pass is built and verified; its closing round is paused

Paused again on 2026-12-04 at the owner's word ("Pausa"), during the closing round of the fix
pass. Nothing is committed (the owner has not asked). All agents run on Opus 5.5 at the owner's
request ("continua con Opus 5.5"), not on the Fable 5.2 the rows name; the journal says so.

- Built: three rounds, each with defect tests written first, red before and green after
  (owner: "prima di eseguire i fix, scrivi dei casi di test che dimostrano il difetto").
  Decisions D-A to D-U, all the orchestrator's and **not yet told to the owner**, are in
  `handoff/DECISIONS-PRP-01-fix-pass.md`, written into §8.2 and rows PRP-01.1 to 01.6 and 01.8
  by `handoff/amendments/amend_prp01_*.py` (last: `amend_prp01_round2_fix4.py`; lint exit 0).
  The code: `Propagation.swift` (third build, D-U last) and `PropagationTests.swift`;
  `RowActivity.swift` unchanged. New test files: `PropagationTests+Defects.swift` (17, never
  edited), `+FixFindings.swift` (5), `+SecondFindings.swift` (6), `+Mutants.swift` (23).
- Verified on the third build: `--filter PropagationTests` 71 of 71, `RowActivityTests` 19 of
  19, full suite 1,099 tests with 0 failures and 3 skipped (the slow MIPLIB ones); fuzz of the
  promise 648,000 problems, 8.2 million admitted points, 0 violations; differential against the
  prototype 33,072 problems, bit for bit except E at τ = −∞ or a NaN τ (the prototype's
  one-pass NaN where Swift gives +∞; outside the promise); closing review: 0 blocking, 3 minor
  (CR3-m1 to m3), the 8 findings of the review of PRP-01.6 fixed (**not yet recorded**:
  `python3 -I Scripts/step.py review PRP-01.6 --by "Opus 5.5" --effort high --findings 8
  --fixed 8`). Report: `handoff/prp01-round3/third-round-result.json`.
- Red→green records: `handoff/redgreen-prp01/` (the defect files before the first build, on the
  first and on the second build; each build's `Propagation.swift`; the third build's green runs
  and full suite). Scripts the tests cite: `handoff/evidence-prp01/`.
- After the third round, by the orchestrator, not yet built or run: the doc comments of
  `+SecondFindings.swift` and `+Mutants.swift` now cite `handoff/evidence-prp01/` instead of
  scratch paths (comments only; build and run them before closing).
- **Left, the closing round** (`handoff/prp01-round3/closing-round-workflow.js`, a workflow
  script never run; its paths assume package clones in the session's scratchpad, which may be
  gone: recreate copies with `cp -c -R` or do the steps by hand):
  1. the mutation run on the third build: 61 of 191 mutants left
     (`evidence-prp01/mutation/rest4.at-pause.ids`, results so far `results4.partial.tsv`,
     definitions `mutants2.py`); then spec-only killers of the D-U mutants M282 and
     M286–M288 into `+Mutants.swift` (forms in the script); the scratch killers of M23, M25,
     M26, M28 and M53 (`mutation/PropagationTests+Mut4.scratch-killers.swift.txt`) pin the
     running sums' residue or bit patterns and stay out; check every equivalence claim;
  2. `keeps` in `+FixFindings.swift` and `+SecondFindings.swift` skips any infinite bound:
     make it skip only a missing one (−∞ below, +∞ above), then re-run red (first and second
     build) and green;
  3. a last wording amendment (`fix5`, nine points in the script) with its check, and the code
     docs CR3-m1 and CR3-m2;
  4. a closing review with the full suite; then the review record above, a propagator section
     in `NOTES.md`, and this lane.
- Questions for the owner: §13.17 items 9 and 10 (the blind spots of `admits`; the sides test at
  τ < 0); D-A to D-U themselves.
- Then PRP-01.7 (`lockCounts`), whose Opus 5.5 · high review must also read the fix pass,
  PRP-01.8 (its tests measure a kept continuous point within max(0, τ + r·abs(b)) of each
  finite bound), PRP-02.1 to 02.4.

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

## The run of 2026-12-09: STB-04.8 to STB-08.4 (outside the three lanes)

The owner, away from the keyboard: "Close STB 04.8 up to 08.4. Every math claim gets LEAN
validated, every finding gets a red or green test, and every finding gets a 1 fix cycle on
Opus 5.5 xhigh. I'm AFK so don't ask permissions." **Nothing is committed and nothing is
pushed** (the owner has not asked).

### What is built

- **22 steps, all `done` in the journal**: STB-04.8; STB-05.1 to 05.7 (dual phase 1 by a
  boxed subproblem, §4.5); STB-06.1 to 06.5 (cost perturbation from the start, the clean-up
  without a cap, `.automatic` as the default, §4.6); STB-07.1 to 07.5 (bound shifting in
  the primal method, §4.7); STB-08.1 to 08.4 (the MIPLIB 2017 stability tests).
  `python3 -I Scripts/step.py status`: 153 steps done of 952; the specification passes
  its lint.
- **Reviews, each with its one fix cycle (Opus 5.5 · xhigh)**: the closing review of group
  STB-04 (Fable 5.2 · xhigh; two fix cycles, A and B, for what it confirmed as open); the
  row's review of each of STB-05.1 to 05.6 (Opus 5.5 · high); the closing review of group
  STB-05 (Fable 5.2 · xhigh); the group reviews of STB-06 and STB-07 (Opus 5.5 · high) and
  of STB-08 (Opus 5.5 · medium). Reports: `handoff/review-stb04-group/`,
  `review-stb05-1` … `review-stb05-6`, `review-stb05-group`, `review-stb06-group`,
  `review-stb07-group`, `review-stb08-group` (each `report.md`, some with `models/`).
- **Lean, compiled clean before the code that rests on it** (core Lean 4.36, no Mathlib;
  `verification/lean/`): `DualPhaseOne.lean`, `StartPerturbation.lean`, `BoundShift.lean`,
  `BoundShiftUnbounded.lean`, `ResidualRefinementGuard.lean`, `CompensatedRowActivity.lean`,
  `NodeKeepsItsBounds.lean` (group STB-08 needed no new statement).
- **Records**: red and green runs, kits, fix patches, mutant tables and measurements under
  `handoff/redgreen-stb04/` … `redgreen-stb08/` and `redgreen-stall-rule/`; the texts written
  into the rows, the notes and the journal under `handoff/amendments/amend_stb0*.json` (applied
  with `amend_step.py`). What each group hands on is in `NOTES.md`, from "The crossover vertex
  (STB-04.8)" to the end.
- **Three things repaired beside the rows, each found by a review or a fix agent**: the
  stall of dual phase 1 on netlib `israel` (a regression of STB-05: phase 1 now has a budget of
  m + n iterations and the ±1e6 boxes restart from the entered basis); the first stall rule of
  both simplex loops (it compared with a NaN and fired on runs that were improving; 192
  measured runs identical before and after); an unbounded claim made under perturbed or
  shifted bounds (decided again on the true bounds; this closed finding 1 of the closing
  review of STB-01).

### How it was orchestrated (for whoever goes on)

- Only the orchestrating session changed the checkout. Authors, reviewers and fix agents
  worked in scratch copies of the package and delivered kits or patches (tests patch first,
  run red in the checkout, then the sources patch, run green). Reviewers were read-only on
  frozen copies of `refs/steps/<id>`.
- The scratch copies, the briefs and the tools (`mkreview.py`, `savereport.py`) were in the
  session's scratchpad and are gone with it; everything a later session needs is in the
  repository. Sub-agents cannot write report files: their reports were saved from their
  final messages.

### The state of the tests

All on the final tree, in the checkout (records: `handoff/final-2026-12-09/`):

- **Debug, target by target** (`swift test --filter '^<target>\.'`; 1,708 tests in 13 targets):

  | Target | Tests | Result |
  |---|---|---|
  | `ZTronLPSimplexTests` | 434 | fails only in the three finding suites named below (21 issues beside 85 known ones) |
  | `ZTronLPBranchAndBoundTests` | 234 | fails only in `RootPointLengthFindingTests` (1 issue beside 28 known ones) |
  | `ZTronLPCoreTests` | 516 | fails only in `DualBoundReviewFindingTests` (14 issues, as before the run; §13.17 item 13) |
  | `ZTronLPInteriorPointTests` | 90 | passes (8 known issues) |
  | `ZTronLPIntegrationTests` | 23 | passes (2 known issues) |
  | `ZTronLPCPSATTests`, `ZTronLPOptimizerTests`, `ZTronLPNumericsTests`, `ZTronLPConditioningTests`, `ZTronLPMetalTests`, `ZTronLPTestSupportTests`, `ZTronLPCompileBudgetTests` | 115, 55, 104, 37, 34, 37, 3 | pass |
  | `ZTronLPLivenessTests` | 26 | passes, run alone on a quiet machine (under load one latency test, `aTimerKeepsTickingWhileEveryCoreSolves`, fails) |

  A whole `swift test` in one process stops at the trap of `RootPointLengthFindingTests`: run the
  targets one by one until item 18 is decided.
- **Release**: `swift test -c release --filter MIPLIB2017StabilityTests` 12 of 12;
  `--filter MIPLIB2017StabilityFindingTests` 2 tests failing on purpose (below);
  `--filter NetlibSimplexTests` 4 of 4. Run the two MIPLIB suites one after the other.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: complete, exit 0 (in a scratch copy
  of the final tree). `Scripts/spec-lint.py`: exit 0.
- **The stability instances of §2.3 that the group holds**: `supportcase35` optimal −76,800;
  `ab67-40-100` optimal (a numerical failure before STB-06.4); `neos-585467` and `bley_xs1` at
  the floor (`bley_xs1` a numerical failure before STB-07); `neos-3135526-osun` optimal with its
  rows at 4.8e-10 (it returned a row missed by 5.4e-5 before the review's repair). Not answered
  as the rows ask: `neos-3421095-cinca` and `shiftreg5-1` (below).

### Failing on purpose, for the owner

- `LargeTermRowFindingTests` (3 tests, 8 issues): §13.17 item 17.
- `CheckedDualBoundFindingTests` (4 tests, 12 issues): §13.17 items 13 and 14, as before the
  run (one of its tests turned green with the STB-06 repair and was moved out).
- `StartPerturbationFindingTests.anAssignmentLPWithEqualCostsOfOneIsPerturbedAtOnce`: §13.17
  item 20 (b).
- `RootPointLengthFindingTests` (the branch-and-bound target exits 1): §13.17 item 18.
- `MIPLIB2017StabilityFindingTests` (release only), two tests: `aStoppedRunClaimsNoBoundAboveTheOptimum`
  (`shiftreg5-1`: the row's reference is contradicted, §13.17 item 22 (c)) and
  `acceptedPointsOfCincaAreAtTheFloorOnEveryRun` (item 22 (d) and (e)).
- `MIPLIB2017ExpertCheckFindingTests` (release only, added 2026-12-09 outside the STB plan, on
  an outside expert's advice; 4 tests, 9 issues): the root LP of `neos-3083784-nive` without
  scaling (HiGHS solves it in 504 iterations); the dual simplex's point on that model's node
  `C1792 = 1` misses R1805 by 0.074, 1e4 times the floor; no root point on `10teams`,
  `aflow30a`, `dsbmip`, `acc-tight2`, `neos-3083784-nive` (HiGHS finds one at the root on each),
  nor with a dive of 200,000 iterations. Their green companion `MIPLIB2017ExpertCheckTests`
  (8 of 8) holds the HiGHS agreements and demonstrations. Probe, logs and red/green runs:
  `.corpora/miplib2017/expert-check-2026-12-09/`. Nothing under `Sources/` changed.
- `Scripts/lint.sh` exits 1 on `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift:1632-1633`
  only (rules C3 and C6, the class `Heard`, older than this run).

### Decisions taken without the owner in this run, to confirm or undo

Each is in `SPECIFICATION-v0.2.md` §13.17, items 16 to 22, with the tests that hold it
both ways and what was measured:

- Item 16: the put-back guard of the residual loop; the compensated row measure in
  `CompiledLP.maxViolation`.
- Item 19 (a): the budget of dual phase 1 (m + n) and the restart of the ±1e6 boxes from the
  entered basis.
- Item 20 (a): `.automatic` is the default now, as row STB-06.5 says; §3.3 and §12.3 leave
  that to gate G6.
- Item 21 (b): the primal loop does not end optimal (phase 2) or unbounded on updated
  factors without the residual check; 15 runs under an injected drift now fail.
- Item 22 (a) and (b): beside a crossover that did not end optimal the interior solution stays
  `.optimal` only if it passes the check on the problem as given; the crossover's vertex gets
  the measure and the second run of §4.2.

Found and left to the owner, not decided: the reference of row STB-08.4 (item 22 (c)); what
row STB-08.3 asks of a `.noSolution` answer (item 22 (d)); the determinism of the interior
point, which holds only with `VECLIB_MAXIMUM_THREADS=1` (item 22 (e)); the three large-term
findings (item 17); the root point of the wrong length (item 18).

The working list the items were written from, with the smaller points that did not become
items: `handoff/final-2026-12-09/OPEN-FOR-OWNER-working-list.md`.

Offered and not built (the owner's rule: an open choice gets a switch only when asked):
"shift only after N returns" (item 21 (a)); a rule for the start perturbation that sees ties
(item 20 (b)); handing a refused optimal exit to the refinement pass (item 21 (b)); a
perturbed phase-1 subproblem (item 19 (b)).

### What it cost

Sub-agents only (the orchestrating session's own use is not in these numbers); the lines are in
`handoff/final-2026-12-09/COSTS.md`: 43 agent runs, about 7.1 million tokens, 1,054 agent
minutes (many in parallel).

| Agents | Runs | Tokens | Minutes |
|---|---|---|---|
| Opus 5.5 · xhigh (the fix cycles) | 16 | 2.02 M | 497 |
| Fable 5.2 · xhigh (authors of STB-05, two closing reviews) | 10 | 1.81 M | 223 |
| Opus 5.5 · high (Lean, per-step and group reviews) | 10 | 1.78 M | 78 |
| Fable 5.2 · high (authors of STB-06 and STB-07) | 4 | 1.12 M | 206 |
| Sonnet 5.5 · medium (author of STB-08) | 2 | 0.20 M | 46 |
| Opus 5.5 · medium (review of STB-08) | 1 | 0.19 M | 6 |

Journal: review findings still open after the run, by step: STB-04.2 2 of 9, STB-04.3 2 of 6,
STB-04.4 1 of 12, STB-04.6 3 of 12, STB-04.7 2 of 9 (the owner's, §13.17 items 16 to 18 and
the notes), STB-08.4 1 of 11 (the determinism). STB-01.5 went from 4 open to 3 (its finding 1
is repaired by the STB-07 cycle). Every review of STB-04.8 to STB-07.5 is recorded as fully
fixed.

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
2. The propagator's tolerance rule and the fix pass's decisions D-A to D-U (lane 1;
   `handoff/DECISIONS-PRP-01-fix-pass.md`). Not yet told to the owner.
3. Still open from the start: gates G3, G4 and G5 need G0, which needs groups outside
   Sections 6 and 7 (BEN-03, DEF-00, DEF-04, DEF-13). In scope or not?
4. `rayCheck`'s row test where doubles leave §4.1 (STB-01.2, done on 2026-12-05 at the owner's
   request, outside the three lanes; `handoff/amendments/amend_stb01_rows.py`): a row with a
   bound whose terms have a size that is not finite is refused at every τ above 0, a row with
   no bound is not read, and the row's check says "more than 2τ apart never pass" where it
   said "only multiples of (1,1) pass". Put to the owner on 2026-12-05; their answer: "let's
   document it as a decision for later, I won't decide now". It is §13.17 item 11 of the
   specification, with the cost and what going back takes. Until they decide, the code, §4.1
   and the row stay as amended; do not ask again unless they raise it. Apart from it, and
   left for later as well ("Not now", 2026-12-05): the repair of findings F1 to F3 of the
   rule itself (`NOTES.md`, section `rayCheck`), on which STB-01.3 and STB-01.4 depend.
5. The engine's check (STB-01.3, done on 2026-12-05 at the owner's request, "From
   Specification-v0.2, implement STB-01.3", outside the three lanes; reviewed, 2 of 8 findings
   open). Nothing calls `SimplexEngine.unboundedIsVerified` yet, so no answer of the solver
   changes but one: only an `.unbounded` outcome carries a primal ray. Reported to the owner
   at the end of the step, with the question whether the amendments are accepted; their
   answer: **"Not now"** (2026-12-05). Until they decide, the code, §4.1 and rows STB-01.3 and
   STB-01.4 stay as amended; do not ask again unless they raise it. What waits:
   - the two amendments, `handoff/amendments/amend_stb01_given.py` and
     `amend_stb01_given_fix1.py`: the row said "on `given`, else on `lp`" and now says which
     problem that is (under the bounds the engine holds; the ray taken into the engine's space
     where there is no `given`; a `given` with scale factors of its own counts as none; an
     outcome that is not `.unbounded` is not verified); §4.1 has a paragraph on it; row
     STB-01.4 carries the crossover engine and the test that kills mutants S7 and S8;
   - **finding F4**: the certificate is a feasible point and a ray, and §4.1 checks the ray.
     A problem with no feasible point (rows 0.05 apart as given, 4.8e-8 apart in the engine's
     scaled copy) is answered `.unbounded` and the claim is verified. To decide with F1 to F3;
   - a defect older than the step, found beside the review and not repaired:
     `Simplex.solve` on a problem that arrives scaled, with the presolve off, reports an
     objective of 192.9375 where the optimum is 36 (`ScaledInputTests`).
   STB-01.4 followed (item 6). The fixes of the review of STB-01.3 were made after the step's
   snapshot.
6. The retry (STB-01.4, done on 2026-12-05 at the owner's request, "From Specification-v0.2,
   implement STB-01.4", outside the three lanes; reviewed, 1 of 6 findings open). **Since this
   step answers of the solver change**: an "unbounded" whose ray fails the check of §4.1 twice
   is `numericalFailure("an unbounded ray could not be verified")`, at `Simplex`, at the
   interior point's crossover and at the node LPs of branch and bound. The owner was told at
   the start of the step, before anything was built, that this turns the true `.unbounded`
   answers of the thin-fall models (F1) into that failure; they had left F1's repair for later
   twice ("Not now"), and the row was built as the specification writes it. What waits for
   them:
   - **F1 is now a cost in public answers**: on the four thin-fall models 48 of 48 answers
     that were right are numerical failures (`Simplex` 16, `InteriorPoint` 8, `BranchAndBound`
     24); no other test of the suite changed its answer. In the other direction the step
     withdrew 5 of 5 wrong `.unbounded` answers on a bounded problem under one-pass scaling.
     Numbers, tests and red runs: `NOTES.md`, section `rayCheck`, "The retry". F1 is to be
     decided with F2 to F4;
   - the amendments `handoff/amendments/amend_stb01_retry.py` and `amend_stb01_retry_fix1.py`
     (text only): §4.1 named `Tolerances.refined` for the second pass, which cannot raise a
     tolerance; mutant S8 of STB-01.3 is equivalent; "from the same basis" for the dual method;
     a withdrawn claim leaves presolve's own proof of an improving empty column (a regression
     of the step as first built, found by its review and repaired); two fault hooks;
   - a finding at `BranchAndBound`, older than the step: a root LP that ends as any numerical
     failure is reported as "the root LP did not finish within its iteration limit". Under a
     known issue in `UnverifiedRootClaimTests`; for UNB-01;
   - the open review finding: no test sees the raised pivot tolerance act on a pass (on a
     healthy model the second pass takes no pivot).
   The step was reported to the owner on 2026-12-05 with these four points and the question
   whether F1 is to be repaired now that it turns right answers into failures. Their answer:
   **"Not now"**. F1 stays deferred with F2 to F4, the code, §4.1 and the rows stay as amended,
   and the 48 answers stay under their known issues; do not ask again unless they raise it.
   STB-01.5 followed (item 7).
7. The callers (STB-01.5, done on 2026-12-05 at the owner's request, "From Specification-v0.2,
   implement STB-01.5", outside the three lanes; **the group STB-01 is closed**: its closing
   review is recorded, 9 findings, 5 taken, 4 open). Tests only: no answer of the solver
   changes. Every public caller answers the 20 healthy unbounded models as before: `Simplex`
   80 of 80 with a ray that passes `rayCheck` on the problem as given (also with
   `perturbation: .always`), `InteriorPoint` 40 of 40, `BranchAndBound` 60 of 60; a node LP
   that withdraws its claim is `.limit`, and three such attempts end the search as a failure.
   Measured at the close: on `supportcase35`, the model the group was written for, the wrong
   "unbounded" of the dual simplex is now withdrawn (a numerical failure; the optimum is
   STB-02's). What waits for the owner, each with a red test under `withKnownIssue`
   (`handoff/redgreen-stb01/stb01.5-red-run-findings.txt`: 8 tests, 32 issues):
   - **finding F5** (new): the engine checks its ray on what presolve leaves, and the ray the
     caller receives is not checked on the problem as given. With scaling off, on a model whose
     optimum is −2e12, the answer with presolve on is `.unbounded` with a ray that `rayCheck`
     refuses on the problem as given by 5e-5 (presolve off, or the default scaling: the
     optimum). The option that refuses no healthy answer: check the returned ray on the problem
     as given and, where it fails, solve again without presolve. A change of §4.1;
   - **F4 by another way** (closing review, finding 1; older than the group; default scaling):
     a claim made on perturbed bounds. With `perturbation: .always` a problem with no feasible
     point is answered `.unbounded` at a point 1.5e-6 outside a row; without a perturbation,
     `.infeasible`. To decide with F4 (measuring the point of a claim on the problem as given);
   - **F1 at presolve's own proof** (review finding 5; default settings): `min −1e-9·z` with z
     in no row is `.unbounded` with presolve (right, and its exact ray fails `rayCheck`) and
     `.optimal` without (the engine prices the column out within its dual tolerance);
   - F2 and F3 are now also shown through the engine itself (scaling off; the retry cannot act
     there: the ratio test's floor of 1e-12 does not move with the pivot tolerance);
   - at a node (review finding 4; older than the group): a node LP that ends `.unbounded`
     beside an optimal root is dropped with a warning and the search goes on to an answer it
     calls proven (`.optimal` 0 where the optimum is −0.1, with a stand-in node engine; since
     2026-12-08 `.feasible(stoppedBy: .searchExhausted)` without a bound, the node still
     dropped); and
     the reason of a node LP's failure is lost, as the root's is. For UNB-01;
   - the interior point (review finding 3; not reproduced): where its iterations converged and
     its point violates nothing, it answers `.optimal` also beside a checked "unbounded" of
     its crossover. No model was found that reaches this with a true claim; which of the two
     should win is not said by §4.1;
   - two defects older than the group, found beside it and not repaired: with scaling off, a
     column whose only pivot is between 1e-12 and 1e-11 is set aside and the primal loop
     answers `.optimal` with the objective 0 where the optimum is −2e11
     (`UnenterableColumnTests`; for STB-02, STB-03); a problem that arrives scaled, with the
     presolve off, also gets its "unbounded" ray in another space (`ScaledInputTests`);
   - the amendments `handoff/amendments/amend_stb01_callers.py` and
     `amend_stb01_callers_fix1.py` (text only): §4.1 says what the caller's ray is and that
     neither it nor presolve's own is checked again, what "from a primal feasible vertex" is
     worth, what the tree and the interior point do; row STB-01.5 names the shared family and
     the node suite; the group's files and Appendix A are completed;
   - the model of the agents: the step and the group's closing review ran on Fable 5.2, as the
     rows name and as item 6 planned; the Lean proofs on Opus 5.5 · high, as the owner's rule
     says. The owner's "continua con Opus 5.5" of 2026-12-03 was read as that session's.
   The step was reported to the owner on 2026-12-05 with these points and the question whether
   to build the repair of F5. Their answer: **"Not now"**. F5 stays deferred with F1 to F4, the
   code, §4.1 and the rows stay as amended, and the eight finding tests stay under their known
   issues; do not ask again unless they raise it. The question about the agents' model was put
   once in the same report and was not taken up: follow the rows.
   `NOTES.md`, section `rayCheck`, "The callers", has the numbers, the tests, the red runs and
   the mutation table. **Next for this group: nothing.** STB-02 needs STB-01 and can start; it
   inherits F2, F3 and F5 through "`certified` from `rayCheck`" (NOTES, "For STB-02.3").
8. The table of §4.2 as a function, and the limit (STB-02.1, done on 2026-12-06 at the owner's
   request, "From Specification-v0.2, implement STB-02.1", outside the three lanes; by Fable
   5.2 as the row names; the row asks for no review). `Simplex.resolved`, `Simplex.isNear` and
   `Simplex.nearMissFactor` exist and **nothing calls them**: no answer of the solver changes
   until STB-02.3. Numbers, records and the mutation tables: `NOTES.md`, section
   `Simplex.resolved` and the limit, and `handoff/redgreen-stb02/`.
   - First part, the table as §4.2 had it. Reported to the owner with a finding: a kept answer
     came back `.optimal` whatever its violation (`mixedRowLP(k: 20)`: −10 where the optimum is
     −11), and the question whether that should stay. **The owner's answer: "no, limit it, but
     document this choice as potentially problematic".**
   - Second part, the limit, built on that answer (its form and its number are the
     orchestrator's): an answer that misses the problem as given comes back as `.optimal` only
     if it is near, nothing violated at 10 times the tolerances; otherwise the solve returns
     what its second run ended as, or a numerical failure. The mathematics first
     (`verification/lean/UnscaledResolve.lean`, Opus 5.5 · high, compiled before any test or
     code), then the tests red against stand-ins with no limit, then green.
   - **Documented as potentially problematic**, as the owner asked: `nearMissFactor`'s doc
     comment, §4.2, §4.9 and **§13.17 item 12**, which is the question still open for them
     (keep the limit, change the number, or replace it by a bound on the distance from the
     optimum). The two ways it is wrong are tests: a kept answer 5 tolerances out and 500 above
     the optimum (`theLimitKeepsAnAnswerFarFromTheOptimum`), a refused answer 100 tolerances
     out and 1e-8 above it (`theLimitRefusesAnAnswerCloseToTheOptimum`). `supportcase35`, the
     model the rule was written for, misses by 2.384 tolerances.
   - The amendments, the orchestrator's: `handoff/amendments/amend_stb02_resolved.py` (the
     function takes the first answer's violation; `Simplex.UnscaledViolation` becomes
     `package`) and `amend_stb02_limit.py` (§4.2, §4.9, §13.17 item 12, rows STB-02.1 and
     STB-02.3, the note of DEF-01). Row STB-02.3's check could not hold as worded and now
     names a near miss that is kept and a far one that is not, both measured.
   STB-02.2 followed (item 9).
9. The second run as a function (STB-02.2, done on 2026-12-06 at the owner's request, "From
   Specification-v0.2, implement STB-02.2", outside the three lanes; by Fable 5.2 as the row
   names; the row asks for no review). `Simplex.secondRun(first:on:context:sink:gate:faults:)`
   is the block of `solveReduced` that followed the warning "solved again without scaling",
   moved, with `faults` set on its engine before it runs; `solveReduced` calls it with no
   fault. **No answer of the solver changes**: 120 public solves are identical bit for bit
   before and after (`handoff/redgreen-stb02/stb02.2-before-after.txt`), and the table of §4.2
   is still called by nothing. Tests, records and the mutation table: `NOTES.md`, section
   `Simplex.secondRun`.
   - The row's check was amended (`handoff/amendments/amend_stb02_secondrun.py`, the
     orchestrator's): it names the tests of the hook and of what the move keeps, and the
     filter `SecondRunTests`. Nothing of §4.2 and nothing of what the row builds changes.
   - The gate at the call. The step's report listed one thing as seen by no test: that
     `solveReduced` hands in the gate of its first run and not one of its own (mutant P4),
     because the solve's deadline "cannot be placed between its two runs from outside". The
     owner, 2026-12-06: **"Document this with a test case"**. The test refuted that sentence:
     a listener sits between the runs (the warning "solved again without scaling" reaches it
     before the second run starts), and `theTimeLimitOfASolveHoldsForItsSecondRun` holds the
     solve there until its time limit has passed. Red against a solve that hands in a gate of
     its own, green on the code. The mutation table now has no survivor that is not equivalent.
   STB-02.3 followed (item 10).
10. The table inside the second run (STB-02.3, done on 2026-12-06 at the owner's request,
   "From Specification-v0.2, implement STB-02.3", outside the three lanes; by Fable 5.2 as the
   row names; the row asks for no review). **Since this step the answers of the solver
   differ**, and only where the second run of a solve does not end in an optimum that holds
   or in a claim its certificate proves: `Simplex.secondRun` returns what the table of §4.2
   chooses, through `Simplex.resolved(first:second:on:tolerances:)`, which measures both
   answers and checks a claim's certificate on the problem before scaling. Tests, records,
   the mutation table and the measurements: `NOTES.md`, section "The table inside
   `Simplex.secondRun`", and `handoff/redgreen-stb02/stb02.3-*`.
   - The mathematics first (`verification/lean/UnscaledResolve.lean`, section D, Opus 5.5 ·
     high, compiled before any test or code of the certificates): 14 statements, 13 proved as
     asked, one refuted as asked and proved with the hypothesis it lacked.
   - **Measured: `supportcase35`, the model the groups STB-01 and STB-02 were written for, is
     `optimal`, −76,800, with the dual simplex** (`unbounded ✗` in the first sweep, a
     numerical failure at the close of STB-01). Its test is STB-08.2's.
   - 120 public solves whose second run is healthy are bit for bit what they were.
   - What waits for the owner (reported with the step on 2026-12-06):
     - the amendment `handoff/amendments/amend_stb02_choice.py` (§4.2, row STB-02.3, §13.17
       item 12 (a)): what the row left open and the step decided (the negative of a dual ray
       certifies; an "infeasible" without a ray is certified by the crossed bound; a first
       answer that violates nothing is near; the function that does the measuring);
     - **a problem that arrives scaled, presolve off** (`ScaledInputTests`, a finding older
       than the group, under the "Not now" of 2026-12-05): the step's first build turned its
       solve from `.optimal`, with the wrong objective of the known issue, into a numerical
       failure. The table is not asked for a problem that carries scale factors of its own
       (§4.1: "counts as none"), so that solve answers what it answered before. The finding
       itself is not repaired, and the guard goes when it is;
     - **the bound of a kept answer** (`theAnswerKeptCarriesItsObjectiveAsItsBound`, a green
       demonstration): the answer kept 500 above the optimum reports −10 as a lower bound of
       −510. For STB-03 (§4.4), and for the owner's item 12.
   **Next for this group: STB-02.4** (the public path and the bookkeeping; Sonnet 5.5 · high,
   then the group's closing review, Opus 5.5 · high); `NOTES.md`, "For STB-02.4" in the same
   section.
11. The checked bound (STB-03.1, done on 2026-12-06 at the owner's request, "From
   Specification-v0.2, implement STB-03.1", outside the three lanes; by Fable 5.2 as the row
   names; reviewed by Opus 5.5 · high as the row names, and once more, short, after the fixes).
   `CompiledLP.dualBound(y:tolerance:)` exists (`Sources/ZTronLPCore/Model/DualBound.swift`) and
   **nothing calls it: no answer of the solver changes** until STB-03.3. Tests, records, the
   measurements and the mutation tables: `NOTES.md`, section `CompiledLP.dualBound`;
   `handoff/redgreen-stb03/`, `handoff/evidence-stb03/`.
   - The mathematics first (`verification/lean/DualBound.lean`, Opus 5.5 · high, compiled
     before the tests and the code of each part): weak duality for every y, where the bound is
     the optimum, what a reduced cost that is off does to it.
   - **Built otherwise than the row was worded, the author's decision, to put to the owner**:
     the row said "by Neumaier summation". The additions are compensated by it, the products
     are not, and on the numbers of `e4_rounded_product` that gives 0 where the minimum is −32
     (red on the row as worded, green as built; measured 9.6e-6 above the exact bound on
     columns with bounds of 1e9, 4.65 at 1e15). The sums carry what each product rounds away
     as well. Amendment `handoff/amendments/amend_stb03_products.py`.
   - **The review found a defect of the first build, fixed**: a reduced cost that is not zero
     could sum to exactly 0 in doubles, and on a free column the function answered 4 where the
     formula has no bound and the minimum is 0. Lean first, red, then the fix: the sum of a
     reduced cost keeps what it may be off by, and a reduced cost no larger than that needs
     both bounds of its column. Amendment `amend_stb03_products_fix1.py`, which also corrects
     a sentence of §4.4 that had the node LP's reduced costs "give d" (the function computes d
     again from y: **STB-03.5 passes y, never a reduced cost**) and tells row STB-03.2 what is
     never dropped.
   - The short second review of the fix (Opus 5.5 · high): the mechanism holds on 600,000
     fuzzed problems; its test gaps are closed and two sentences corrected
     (`amend_stb03_products_fix2.py`, text only).
   - **What waits for the owner: §13.17 item 13**, four questions on what a checked bound is
     worth in doubles, to decide before STB-03.2 and STB-03.5 are built on them: (a) finding
     B1, the bound is the nearest double and not a proof (1e16 where the minimum is 10^16 − 1;
     4 where it is 0, beside products of 2^115), three tests under known issues; (b) the drop
     rule of STB-03.2 does not bound what it drops; (c) a y of the wrong length is `nil`, not
     a stop; (d) **finding B2, the cost of the fix**: a reduced cost in doubt is refused also
     where it is exactly zero by cancellation or leans on a bound that is there (two tests
     under known issues; 0 of 12,000 ordinary columns, 157,914 of 200,000 columns built to
     cancel). The repair that refuses nothing, an exact second sum of the reduced costs in
     doubt, is not built: it was put to the owner with the step. **Their answer, 2026-12-06:
     "For the moment document everything you find with a test."** Nothing was repaired, and
     what the step had reported from scripts, recorded runs and notes went into the suite: an
     exact oracle for the formula, the function's two earlier versions as stand-ins, the
     measurements as tests, the open findings and the lint finding under known issues, the
     claims of "no difference" as mutants that survive (`NOTES.md`, "Everything found has a
     test"; `amend_stb03_products_fix3.py`). The four questions of item 13 stay open: do not
     build the repairs unless the owner says so.
   - Beside the step, not repaired: `Scripts/lint.sh` exits 1 on the tree, on the class `Heard`
     of `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (a lock, and `@unchecked
     Sendable` without its comment), which the review fixes of STB-02.4 added after that
     step's snapshot (`handoff/redgreen-stb03/stb03.1-lint.txt`). The last step of a group
     runs the lint: it must be green before STB-03.6 closes.
   **STB-03.6 is built (2026-12-08, 177 s; `NOTES.md`, "STB-03.6, built"; one finding test failing on purpose, `AcceptedBoundFindingTests`; the lint is still red on `Heard`, so the group is not closed on the lint).** **The group's closing review is done (2026-12-08, Fable 5.2 · xhigh: 10 findings, 9 new, none fixed, none with a test; `handoff/review-stb03-group/report.md`). Its fix pass is done (2026-12-08, one Opus 5.5 · xhigh agent at the owner's word): nine findings repaired with red-then-green tests and two Lean files (`verification/lean/AcceptedBound.lean`, `NodeBound.lean`); finding 4 was left red for the owner (spec §13.17 item 14; `OptimalAnswerFindingTests`); `NOTES.md`, "The fix pass of the closing review".** **Finding 4 is repaired (2026-12-08, the owner: "Yes, build (b)"): a tree run empty with its bound outside the gap ends `.feasible(stoppedBy: .searchExhausted)` (`StopReason.searchExhausted`, public); `ZTronLPBranchAndBoundTests` is green, 232 tests, 28 known issues; a node engine must pass its checked bound to get `.optimal`; `NOTES.md`, "Finding 4, repaired". The review stands at 10 findings, 10 fixed; the group is still not closed on the lint (`Heard`), and the build with warnings as errors was not run after this change.** **STB-03.5 is built and reviewed (2026-12-07, 185 s; review 2026-12-08, 7 findings, none fixed, `handoff/review-stb03-5/report.md`; `NOTES.md`, "STB-03.5, built"). The group's steps are all built.** STB-03.4 is built and reviewed (2026-12-07; 7 findings: `handoff/review-stb03-4/report.md`). On 2026-12-08 its two test gaps were closed (`CheckedBoundTests+Gaps.swift`, mutants in `handoff/redgreen-stb03/stb03.4-review-mutants.tsv`) and its four documentation findings corrected; one new finding (the branch that reads the crossover's duals never runs) was decided by the owner the same day: the bound is the iterate's in every case, the row, the comments and a test say so, and the lines that never run are still in the code; open: the rest of the design question (item 6) (`NOTES.md`, "After the review of STB-03.4"). STB-03.3 is built and reviewed (2026-12-07: 7 findings, none fixed, `handoff/review-stb03-3/`; a second reading beside it, `report-second-reader.md`). STB-03.2 is built (2026-12-07, 304 s; its review is owed; `NOTES.md`, "STB-03.2, built"). Before it was: STB-03.2 (the drop rule); `NOTES.md`, "For STB-03.2" in that
   section, and the owner's item 13 (b) first.

## Open findings and design items (for the final report)

- Journal: STB-03.1 (5 of 24 open: the default value of `tolerance` is seen by no test before
  STB-03.2 reads it; the four design questions of its two reviews, §13.17 item 13),
  STB-02.4 (5 of 8: `NOTES.md`, the section on the public path of the choice),
  STB-01.1 (1 of 7 open: an objective whose terms overflow refuses a true ray),
  STB-01.3 (1 of 8: F4, the owner's; the crossover engine's `given` was closed by STB-01.4),
  STB-01.4 (1 of 6: no test sees the raised pivot tolerance act on a pass),
  STB-01.5 (4 of 9, the group's closing review: F4 on perturbed bounds, the interior point
  beside a checked claim, the node that is dropped, F1 at presolve's own ray),
  PRP-01.5 (1 of 9 open: contributions above 1e15 counted as unknown), PRE-08.3
  (1 of 11: P3 per-column bound rounding record), CUT-03.6 (1 of 7, closed by CUT-05.14),
  CUT-05.6 (9 of 9, closed by CUT-05.7…05.16).
- Listed as "Open" in `NOTES.md`: P1 and P2 read nearest sums; `normalizeBounds` rounds
  integer bounds without a postsolve step (MPR); the fallback of §7.5 (PRE-18).
- Cuts: a basic column with a range of 1e13 or more costs its cut a visible relaxation
  (the row can truly be off by that much in doubles); refining ρ in double-double would
  remove it and is not specified.
