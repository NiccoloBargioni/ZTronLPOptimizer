# The HEU run of 2026-12-20: handoff

Written at the owner's word ("at 95% of session usage, pause and write an handoff.md to restart
later"). The section "State at the pause" at the end is the last thing written; read it first.

## What was asked, and how it was read

- Owner, 2026-12-20: "Implement from Specification-v0.2.md the HEU checkpoints, using agents and
  efforts as specified in the .md file", then "Build SPX-04".
- Read as: groups HEU-01, HEU-02, HEU-03 of `SPECIFICATION-v0.2.md` with what they stand on:
  FJ-01 to FJ-04 and FPR-01, FPR-02 (HEU-01 needs FJ-04 and FPR-02), SPX-04 (HEU-02 needs it and
  PRP-02, done). Left out unless the owner says otherwise (told once): PMP-01, PMP-02, gate G9.
- Two corrections of the owner during the run, now standing rules (in memory and in
  `kit/COMMON.md`): a defect noticed on the way gets a bare failing test in a findings suite of its
  own, no repair; a mathematical claim that is an assumption (not a standard theorem) gets a Lean
  proof first, and an implementation doubt is settled by reading the HiGHS source.

## The order of work, with the rows' agents

| Group | Steps | Author | Review | State |
|---|---|---|---|---|
| FJ-01 | 5 | Fable 5.2 · high | Opus 5.5 · high, group | done, reviewed |
| FPR-01 | 6 (01.6 Sonnet 5.5 · high) | Fable 5.2 · high | Opus 5.5 · high, group | done, reviewed |
| FJ-02 | 6 | Fable 5.2 · high | Opus 5.5 · high, group | done; review: see the end |
| FJ-03 | 6 | Fable 5.2 · high | Opus 5.5 · high, group | see the end |
| FJ-04 | 5 (04.4, 04.5 Sonnet 5.5 · high) | Fable 5.2 · high | Opus 5.5 · high, group | not started; brief ready |
| SPX-04 | 5 | 04.1–04.4 Fable 5.2 · xhigh, 04.5 Fable · high | Opus 5.5 · high after each of 1–4; Fable 5.2 · xhigh, group, after 5 | 04.1, 04.2 done, reviewed; 04.3: see the end |
| FPR-02 | 5 (02.5 Sonnet 5.5 · high) | Fable 5.2 · high | Opus 5.5 · high, group | not started (needs FJ-04); brief ready |
| HEU-01 | 8 | 1–6, 8 Fable 5.2 · xhigh; 7 Fable · high | Opus 5.5 · high after each of 1–6; Fable 5.2 · xhigh, group, after 8 | not started (needs FJ-04, FPR-02); no brief yet |
| HEU-02 | see its rows | Fable 5.2 · high | Opus 5.5 · high, group | not started (needs SPX-04); no brief yet |
| HEU-03 | see its rows | Sonnet 5.5 · medium | Opus 5.5 · medium, group | not started (needs HEU-01); no brief yet |

`python3 -I Scripts/step.py status` gives the journal's view; `step.py start` refuses a step whose
predecessor's review is owed.

## How the run is orchestrated

- **Authors and reviewers are sub-agents; they never write into the repository.** Each works in a
  scratch copy (a "lane"); the session checks what they did and applies it.
- **The kit** (copied here as `kit/`; the live one was in the session's scratchpad,
  `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit`, which a reboot clears):
  - `COMMON.md`: the rules for every author (test first, red, green, snap; 8-minute stop; named
    constants; Lean for assumptions; HiGHS for doubts; findings as failing tests; the report).
  - `REVIEW.md`: the rules for every reviewer (own copy; a failing test per defect; a mutant and a
    green test per gap; grades; repair nothing; the report).
  - `brief-<group>.md`: one per group built or prepared (FJ-01 to FJ-04, FPR-01, FPR-01.6, FPR-02,
    SPX-04, the two Lean briefs). `notes-FJ-01.md`, `notes-FJ-02.md`, `notes-FPR-01.md`: what each
    author left for the next (the next brief names them).
  - `snap.sh <lane> <step> <paths…>`: an author saves a finished step's files to
    `steps/<step>/files` with checksums (`cd files && shasum -a 256 -c ../sha256`).
  - `apply.py <step> <filter> [--marker "<// MARK line>"] [--from <snapshot>] [--again]`
    (run as `python3 -I`): refuses to overwrite a checkout file it did not last write, runs
    `step.py start`, copies the files (`Constants.swift` only by the lane's `// MARK:` section),
    runs the filter in the checkout, runs `step.py done … --no-build --filter`.
    `apply-many.sh <filter> <marker> <steps…>` loops it.
  - `mkreview.sh <lane> <name> <rows-pattern> <snapshot> [<before-dir>]`: a review copy and a
    review folder (`before/`, `after/`, `step.diff`).
  - Every script and brief holds the scratchpad path of this session. **In a new session:**
    replace it everywhere (`grep -rl "225754098142/scratchpad/heu" kit | xargs sed -i '' …`),
    make `kit/applied/` again by copying, for every file a lane owns, the checkout's file to the
    same relative path (the script compares against it), and make `kit/base/Constants.swift`
    from the checkout's `Sources/ZTronLPBranchAndBound/Constants.swift` (no lane has added a
    section to it yet) and `kit/base/spx/` from the three simplex files.
- **A lane** is a clone of `Sources Tests Package.swift Package.resolved Scripts
  SPECIFICATION-v0.2.md .build/checkouts .build/repositories .build/workspace-state.json` with a
  link to `.corpora` (`cp -Rc`; a cold `swift build --build-tests` takes about 90 s). Lanes of this
  run: `fj` (Feasibility Jump; FPR-02 is to run there too, after the FPR-01 files are copied in),
  `fpr` (FPR-01; idle), `spx` (SPX-04). **A lane equals the checkout plus the step in progress**,
  so a lost lane is made again from the checkout.
- **A review:** `step.py review <last step> --by "Opus 5.5" --effort high --findings n --fixed m`
  after the reviewer's two test files are in the checkout (and in the lane): the gap suite
  (`…Tests+ReviewGaps*.swift`, green) and the findings suite (`…ReviewFindingTests*.swift`, each
  test fails on purpose). **Policy of this run** (the session's reading, told to the owner, not
  contradicted): critical and high findings go back to the author to repair (none so far);
  medium and low stay as failing tests for the sweep; a false sentence is corrected; a settled
  finding's test turns green and leaves the findings suite.
- **Lean:** written by an Opus 5.5 · high sub-agent, compiled by the session with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` (never `lean`, `lake`, `elan`),
  then committed by explicit path. HiGHS v1.16.1 was cloned (read only) to
  `/private/tmp/claude-501/s/225754098142/scratchpad/highs-src/HiGHS` (scratch: clone again with the
  owner's yes if it is gone).
- **Rows that count differently in debug** (FJ-04.3, FPR-02.2, FPR-02.5, HEU-02.5; FPR-01.4 done):
  the filter is also run with `-c release` in the lane before the step is closed.
- The machine sleeps after a minute idle: hold it awake before an unattended run (the session's
  own `caffeinate`, pid in `kit/caffeinate.pid`, is stopped at the pause).

## What is in the repository now

- **Committed** (only the Lean files, the owner's permanent rule): `verification/lean/FeasibilityJump.lean`
  (447bc6b2) and `verification/lean/FixPropagateCovering.lean` (23f5c183). Nothing else is
  committed; nothing is pushed.
- **Uncommitted, in the checkout:**
  - `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` (FJ-01, FJ-02),
    `FixPropagateRepair.swift` (FPR-01); `Sources/ZTronLPSimplex/SimplexEngine.swift` and
    `SimplexEngine+Driver.swift` (SPX-04.1, 04.2).
  - Tests: `FeasibilityJumpTests.swift`, `FixPropagateRepairTests.swift`, `HotStartTests.swift`;
    the reviewers' gap suites `FeasibilityJumpTests+ReviewGaps.swift`,
    `FixPropagateRepairTests+ReviewGaps.swift`, `HotStartTests+ReviewGaps.swift`,
    `HotStartTests+ReviewGaps2.swift`.
  - Suites that fail on purpose (open findings): `FeasibilityJumpFindingTests` (4),
    `FeasibilityJumpReviewFindingTests` (3), `FixPropagateRepairFindingTests` (1),
    `FixPropagateRepairReviewFindingTests` (3), `HotStartFindingTests` (1).
  - `SPECIFICATION-v0.2.md`: rows FJ-01.2, FJ-02.4, SPX-04.3 amended; §8.3 and §5.11 corrected;
    §13.17 items 54 (Feasibility Jump: the integer jump value, the differences from HiGHS, the
    amended violation, the open findings, the review of FJ-01), 55 (the review of SPX-04.1: the
    premise of §5.11 was half true), 56 (FPR-01).
  - `verification/implementation/STEPS.jsonl`: starts, dones, reviews and notes of every step.
  - This folder: `kit/`, `steps/` (each step's files, `red.log`, `green.log`), `review/` (each
    review's `before/`, `after/`, `written/`, logs), `reports/` (every agent's report, by agent
    id), `logs/`.

## Not yet done of the records (owed at the end of the run)

- The rows' "Built" text, `NOTES.md` sections for the new groups, Appendix A (no public
  declaration so far: everything is internal or `package`), a bullet in the main `HANDOFF.md`
  beyond the pointer, the memory note's final state.
- The findings of group FJ-02 (its author's two failing tests, and its review) are not yet in
  §13.17: add them to item 54.
- To tell the owner in the final report: every open finding by name; the differences from HiGHS
  (item 54 (a), (b)); the review policy used; the agents' costs; that only Lean files are committed.

## The agents' costs so far (tokens, minutes)

Lean for FJ (Opus · high) 126,801, 7.8 · FJ-01 author (Fable · high) 179,335, 15.8 with the redo ·
FPR-01 author (Fable · high) 188,769, 16.0 · FPR-01.6 (Sonnet · high) 86,460, 1.7 · Lean for FPR
(Opus · high) 108,298, 6.4 · SPX-04.1 and 04.2 author (Fable · xhigh) 214,332, 11.9 · review
SPX-04.1 (Opus · high) 206,019, 11.8 · review FJ-01 (Opus · high) 137,726, 9.4 · review FPR-01
(Opus · high) 156,134, 10.9 · review SPX-04.2 (Opus · high) 108,697, 5.0 · FJ-02 author
(Fable · high) 218,880, 18.7.

## State at the pause

**Note of 2026-12-22, later (the unattended run's simplex lane):** SPX-04.7 is closed and SPX-04.8 built, as kits in `verification/implementation/handoff/redgreen-spx-04.7-8/kits` (not applied, not in the journal); one HIGH finding with the new default (`infeasible` where the old conclusion says `optimal`, at 1e9 and 1e12; red tests in the kit `SPX-04.8-findings`); read the newest addenda of `verification/implementation/HANDOFF.md` first.

**Note of 2026-12-22 (another run, unattended; read before applying `steps/SPX-04.7-open`):** the checkout has moved under this lane's saved files. `Sources/ZTronLPSimplex/Constants.swift` gained five constants of group CRA-01 (the penalty crash; appended at the end), and `Sources/ZTronLPSimplex/PenaltyCrash.swift` with `Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift` are new. The saved `files/Sources/ZTronLPSimplex/Constants.swift` of SPX-04.7-open does not have them: **merge, do not copy the whole file**. The other saved files differ from the checkout only by the step's own edits as far as was checked (line counts of the differences on 2026-12-22: `SimplexEngine.swift` 10, `Simplex.swift` 34, `SimplexEngine+Dual.swift` 35, `SimplexEngine+Driver.swift` 6, `HotStartTests+KeptFactors.swift` 295; `SimplexEngine+Primal.swift` and `HotStartFindingTests.swift` equal). No session was live in this folder when this was written.

**THIRD PAUSE, 2026-12-20 22:23 UTC: the weekly Fable limit stood at 91 % (weekly all models 80 %, both reset 2026-12-21 18:00 UTC; the 5-hour limit 38 %, reset 02:50 UTC). Nothing is running. Restart from this paragraph; "SECOND PAUSE" below is history.** The owner's rule (pause at 95 %) is applied to every limit: above 93 % of weekly Fable nothing is started. Resuming an agent whose cache has gone cold costs about a point and a half of weekly Fable before it does anything; a Fable step of 250,000 to 300,000 tokens costs about one point.

*The owner, 2026-12-20 21:55 UTC: "Resume. HiGHS as default."* The open choice of §13.17 item 55 (g) is closed: the engine concludes on kept factors after a check of their solve error, as HiGHS does. Read as a switch with HiGHS's way as the default and the old way selectable bit for bit. Rows **SPX-04.6 to SPX-04.9** were added for it (item 55 (i)); brief `kit/brief-SPX-04.6.md`.

*Done in this leg (applied to the checkout, closed in the journal, nothing committed):*
- **FJ-04 repaired** (snapshot `FJ-04.R1`; §13.17 item 54 (k)): a candidate's objective is c·x summed anew; a run makes its gate look every 10,000 work. Re-reviewed by Opus 5.5 · high (item 54 (l); review recorded 3 findings, 2 fixed): one medium defect open as a failing test (`FeasibilityJumpReviewFindingTests5`: the look is counted per run, not per search). `FeasibilityJumpTests` 38 green. Notes for later authors: `kit/notes-FJ-04.R1.md`.
- **SPX-04 closing review recorded** (9 findings, 7 fixed; item 55 (j)): no defect; its four test files are in the checkout (one failing test left: rule L5's third attempt); report `reports/ac60246882e08207f-final.md`.
- **SPX-04.6 applied and closed** (`factorSolveError`; `HotStartTests` 37 green).

*Open in a lane, not applied:* **SPX-04.7** (the switch and the dual loop) is built in lane `spx` and saved as `steps/SPX-04.7-open`; report and the knowledge for steps 7 and 8 in `kit/notes-SPX-04.7-open.md` and `kit/notes-SPX-04.6.md`. **Do not apply it alone**: it changes every dual run, and step 9's before-and-after is not made.

*What to do first, in this order:*
1. **Close SPX-04.7, build SPX-04.8**: a message to agent `ab915f2c73cb10efc` (Fable 5.2 · xhigh; lane `spx` as it left it). For step 7: restate line 861 of `HotStartTests.swift` (step 5's test of this group: the cold child builds at least as many factorizations as the hot one, and more where the hot one built none), run the four mutants of the brief, the whole `ZTronLPSimplexTests` and `Scripts/lint.sh`, snap as `SPX-04.7`. Then step 8 (the primal loop; its records are already in the test file), snap. Then **SPX-04.9** (test only, Fable 5.2 · high, a new agent; no brief yet: the row, `kit/notes-SPX-04.7-open.md`, and: restate `NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` with the switch, which also prints the table of item 55 (j) for before and after; netlib in release), then one Opus 5.5 · high review of steps 6 to 9. Apply 7, 8 and 9 together (`apply.py`; seed `kit/applied` for a file it has no copy of after checking it against the checkout).
2. **FPR-02.1–02.4** (Fable 5.2 · high; `kit/brief-FPR-02.md`; lane `fj`, which holds FJ-04.R1 and every reviewer's file; give the author `kit/notes-FJ-04.R1.md`), FPR-02.5 (Sonnet 5.5 · high; release run), review (Opus 5.5 · high).
3. **HEU-01** in a new lane `heu` made from the checkout **after 1 and 2 are applied** (so the `.none` numbers for HEU-01.7 are taken on the simplex the group ends on: write them to `kit/records-HEU-01-none.md` before step 1; brief `kit/brief-HEU-01.md`), **HEU-02** in a new lane `dive` (brief `kit/brief-HEU-02.md`), **HEU-03** (no brief yet).
4. Small things owed: a Lean statement (Opus 5.5 · high) for "between two looks a run does less than `checkInterval` work and one step more" (true within a run by the re-reviewer's argument, false across restarts; taken out of the comments meanwhile); `step.py status` should show no review owed.

*In the checkout, failing on purpose:* 16 tests in 6 Feasibility Jump suites, 6 in 4 hot-start suites (`HotStartFindingTests` 3, `HotStartReviewFindingTests3` 1, `…4` 1, `NodeHotStartReviewFindingTests` 1), 4 in 2 fix-propagate suites. Regular suites green at their last run: `FeasibilityJumpTests` 38, `HotStartTests` 37, `NodeHotStartReviewTests` 6, `FixPropagateRepairTests` 9, `BranchAndBoundCutWiringTests` 18.

**SECOND PAUSE, 2026-12-20 18:45 UTC: the 5-hour limit stood at 96 % (it resets at 21:40 UTC; weekly 75 %, Fable 81 %, reset 2026-12-21 18:00 UTC). Nothing is running: no agent, no build, the keep-awake process is stopped. Restart from this paragraph.**

*Done since the resume of 16:58 (all applied to the checkout, closed in the journal, nothing
committed but Lean):* FJ-03.1–03.6, FJ-04.1–04.5, SPX-04.3, SPX-04.4, SPX-04.5. Reviews
recorded: FJ-02.6 (3 findings, 1 fixed), FJ-03.6 (4, 2), FJ-04.5 (7, 1), SPX-04.3 (6, 3),
SPX-04.4 (3, 2). Lean: `verification/lean/FeasibilityJumpWork.lean` committed (296e4b8b).
§13.17: item 54 (f) to (j), item 55 (e) to (h). Rows amended: SPX-04.4, SPX-04.5, FJ-04.5.

*What to do first, in this order:*

1. **Repair the critical and the high finding of the FJ-04 review** (§13.17 item 54 (j);
   report `reports/a9a3daec78725835d-1.md`; failing tests in
   `FeasibilityJumpReviewFindingTests4`, which is in the checkout and in the lane `fj`).
   Send them back to the FJ-04 author: a message to agent `adbfd79e637cb1701` (Fable 5.2 ·
   high; lane `fj`, which equals the checkout in its files), or a new author with
   `kit/brief-FJ-04.md`, `kit/notes-FJ-04.md` and the review report. The job: (a) a
   candidate's objective is c·x computed anew when it is stored, and order and the 1e-4
   rule use it (`aCandidatesObjectiveIsTheCostOfItsPoint` turns green); (b) the gate is
   asked in proportion to the work done, HiGHS's way (`user_terminate` every 500,000 effort:
   bring its source), so that `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` turns green,
   and say what it does to `aDeadlineEndsTheRun` (debug); (c) comments only: the three
   comments that state `stepWorkLimit` without its hypothesis and the false sentence of
   `searchRecord` (the corrected sentences are in the review report, findings 5 and 6).
   Tests that turn green leave the findings suite (the session moves them). The medium
   finding (a refused candidate raises its run's bar) stays a failing test unless the owner
   says otherwise. Then a re-review of the repair by Opus 5.5 · high (the diff only), and
   `step.py review FJ-04.5 …` again with the new counts.
2. **Finish the closing review of group SPX-04** (Fable 5.2 · xhigh): it was stopped after
   136 tool calls, before it wrote its report. **Resume it by a message to agent
   `ac60246882e08207f`** ("go on from where you stopped; your copy `rev-SPX-04` and your
   folder `review/SPX-04` are as you left them; check first that the copy's sources equal
   `after/`"); do not start a new reviewer while this session can reach it. What it left is
   copied to `review/SPX-04/` here (logs: `finding-1.log`, `gap-1-*.log`, `gaps5-run-*.log`,
   `l5-run-1.log`, `node-review-*.log`, `records-variant-A/B-*.log`, three release logs, its
   folders `delivered/`, `saved/`, `scratch/`, `work/`), its transcript is
   `transcripts/ac60246882e08207f.jsonl`, its tool calls in order
   `reports/ac60246882e08207f-partial.md`. Its brief is in the transcript and in this
   session's (search "You are the closing reviewer of one finished group, SPX-04"); its
   seven points: the consumers of `.incremental`, whole searches hot against cold, determinism
   across thread counts, the factorization per node (§13.17 item 55 (g)), what step 5 did
   not test, a release build, the comments. When it returns: its test files into the
   checkout, run, `step.py review SPX-04.5 --by "Fable 5.2" --effort xhigh …`, §13.17 item 55.
3. **FPR-02.1–02.4** (Fable 5.2 · high; `kit/brief-FPR-02.md`; lane `fj`, which holds the
   FPR-01 files, every reviewer's test file and FJ-04's state; give it `kit/notes-FJ-04.md`;
   **after 1**, since it changes `search`), FPR-02.5 (Sonnet 5.5 · high; release run), its
   review (Opus 5.5 · high).
4. **HEU-01** in a new lane made from the checkout (record the `.none` numbers of 3 models
   first: HEU-01.7 compares with them; HEU-01.8 will meet the latency findings of §13.17
   item 54 (i) and (j)), **HEU-02** (needs SPX-04 closed: after 2), **HEU-03** (its step 4
   runs the full panel twice). Briefs for these three are not written.

*Open choice put to the owner, asked three times in status messages, not answered: do not
ask again; it waits as a failing test.* Whether the engine concludes on kept factors after a
check of their solve error, as HiGHS does by default, or
`aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations` waits for the sweep (§13.17
item 55 (g): the hot start saves one of a node's two factorizations; X-01's measure cannot
be met as the engine stands).

*In the checkout, failing on purpose:* 17 tests in 5 Feasibility Jump suites (one critical,
one high: point 1), 4 in 3 hot-start suites, 4 in 2 fix-propagate suites. Regular suites
checked green at their last run: `FeasibilityJumpTests` 35, `HotStartTests` 28,
`FixPropagateRepairTests` 9, `BranchAndBoundCutWiringTests` 18 (two records written anew,
§13.17 item 55 (h)). The whole package's suites were not run together since the pause.

*Usage, for planning:* this window went from 5 % to 96 % in 1 h 45 min with two to five
agents at a time; the last 24 points went in 45 minutes with one Fable · xhigh review, one
Opus · high review and the session. The session's own context stood at 80 %.

**Resumed 2026-12-20 16:58 UTC at the owner's word ("resume now"), in the same session.** The
scratch lanes were still there. The three stopped agents were resumed by message with their
context (the FJ-02 review, the FJ-03 author from step 2, the SPX-04 author on step 3). The text
below is the pause as it was; what came after is in the journal (`step.py status`) and, if the
run pauses again, in a new paragraph here. Since the pause another session built and reviewed
PRE-22 in the same checkout (presolve files and `BranchAndBound.swift` changed there): the lanes
`fj`, `fpr`, `spx` are stale in those files, which their groups do not call; **make a new lane
from the checkout before HEU-01**, which changes `BranchAndBound.swift`.

Paused 2026-12-20 about 12:25 UTC, at 92% of the plan's 5-hour limit (it rose from 88% to 92% in
three minutes with three agents working, so they were stopped before 95%; the limit resets at
15:50 UTC). **No agent is running. No build is running. The session's `caffeinate` is stopped.**

**The journal:** 25 steps of this run are done (FJ-01.1–01.5, FJ-02.1–02.6, FPR-01.1–01.6,
SPX-04.1, SPX-04.2). Reviews recorded: FJ-01.5, FPR-01.6, SPX-04.1, SPX-04.2. **Review owed:
FJ-02.6** (Opus 5.5 · high, the whole group); `step.py start FJ-03.1` is refused until it is
recorded.

**The three pieces that were stopped, and what each left:**

1. **Review of FJ-02** (Opus 5.5 · high; agent `aa67bdcd76b51b061`): stopped after 24 tool
   calls, all of them reading (the reviewers' rules, the rows, the diff, the code, the tests,
   the Lean file's statements, the crossed-bounds code) and one green run of the filter in its
   copy; it had written no finding and no test yet (its one line of text: "Now the code.").
   **Its progress is kept:** the whole transcript is `transcripts/aa67bdcd76b51b061.jsonl`
   (the live one is under `~/.claude/projects/-Users-admin-Documents-ZTronLPOptimizer/e89f9ce6-1dc0-4817-b880-a6481549d1ea/`,
   which a reboot does not clear), and `reports/aa67bdcd76b51b061-partial.md` lists what it read
   and ran, in order. **To go on, do not start a new reviewer if this session is resumed:** a
   message to that agent id resumes it with everything it read in its context ("go on with the
   review of FJ-02 from where you stopped; your copy `…/rev-FJ-01` is as you left it"). Its copy
   is untouched since the stop and is at the state of FJ-02.6 (the lane `fj` is ahead: see 2).
   Only in a session that cannot reach that agent is a new reviewer started: then the review
   copy must be at the state of FJ-02.6, the folder `review/FJ-02` (`before/`, `after/`,
   `step.diff`) is ready, the partial file saves it nothing but tells which files matter, and the
   prompt is in the transcript (search "You are the reviewer of one finished group, FJ-02"); in
   short: `kit/REVIEW.md`; first reading, does the code compute what the Lean
   theorems are about (hypotheses: weights ≥ 0, a ranged row's sides in order, floating point,
   infinite bounds, `ceil(xl)`/`floor(xu)`); its own suites
   `FeasibilityJumpReviewFindingTests2.swift` and `FeasibilityJumpTests+ReviewGaps2.swift`; the
   author's two open findings to grade (a crossed row's jump value; a stretch whose slope is 0
   only up to rounding). When its report is in: copy its files into the checkout and the lane, run
   both suites, `step.py review FJ-02.6 --by "Opus 5.5" --effort high --findings n --fixed m`, a
   journal note with the costs (FJ-02 author: 218,880 tokens, 18.7 min; its steps 60, 116, 127,
   99, 88, 83 s), and the group's findings into §13.17 item 54. The author's report is
   `reports/a3584061907db731c-1.md`.
2. **Author of FJ-03** (Fable 5.2 · high; agent `a9f8f1fa71fa5a2f2`): **step FJ-03.1 is built
   and snapped** (`steps/FJ-03.1/`: `files`, `red.log`, `green.log`), not applied. The lane `fj`
   holds it and perhaps a started FJ-03.2. To go on: record the review of FJ-02.6, apply
   `FJ-03.1` (`apply.py FJ-03.1 FeasibilityJumpTests --marker "// MARK: - Feasibility Jump (§8.3)"`),
   put the lane's three files back from `steps/FJ-03.1/files` if no agent of this session is
   resumed, and give steps FJ-03.2 to FJ-03.6 to an author with `kit/brief-FJ-03.md` (say that
   step 1 is done and read its code). It left no report; its transcript is
   `transcripts/a9f8f1fa71fa5a2f2.jsonl`, its tool calls in order
   `reports/a9f8f1fa71fa5a2f2-partial.md`, and in this session a message to that agent id
   resumes it (ask it first what state its copy is in).
3. **Author of SPX-04, step 3** (Fable 5.2 · xhigh; agent `ab915f2c73cb10efc`): stopped before
   it wrote code; the lane `spx` equals the checkout. Its transcript (steps 1 and 2, and the
   reading for step 3) is `transcripts/ab915f2c73cb10efc.jsonl`, its tool calls in order
   `reports/ab915f2c73cb10efc-partial.md`. Give step 3 to it again (if this session is
   resumed, a message to that agent resumes it with its context) or to a new Fable 5.2 · xhigh
   author with `kit/brief-SPX-04.md`, its two reports (`reports/ab915f2c73cb10efc-1.md`, `-2.md`),
   the two reviews (`reports/a5663e76192c0c432-1.md`, `reports/a482f8b8f576f5369-1.md`) and the
   instructions for step 3, which are in the transcript (search "please build step SPX-04.3 now")
   and in short: row SPX-04.3 as amended (step 2's test and the second reviewer's
   `aNodeStartIsCountedHoweverItsRunEnds` are stated anew: hot on a held basic set, cold
   elsewhere); before the code, list everything the cold path establishes between
   `prepare(.incremental)` and the first pivot and what the hot path does with each (keeps,
   recomputes, resets) after every way a run can end; everything indexed by basis position is
   the engine's order, never the parent's; decide the DSE weights after primal pivots as HiGHS
   does (`has_dual_steepest_edge_weights`), with a test; correct the counters' comments (they
   count starts from `.incremental`: node LPs, retries, dive LPs, probes; not nodes); tests
   beyond the row's 30 nodes (a parent held in another order, a child after a limit or a cutoff,
   an infeasible hot child, basis and x compared, determinism); run the whole
   `ZTronLPSimplexTests` after green. Then the Opus 5.5 · high review of the step.

**After those:** FJ-03's group review, FJ-04 (`kit/brief-FJ-04.md`), SPX-04.4 and 04.5 with
their reviews, FPR-02 (`kit/brief-FPR-02.md`, in the lane `fj` after the FPR-01 files and the
reviewers' files are copied in from the checkout), then HEU-01 (before its first step, record
nodes and LP iterations of 3 models with `heuristics: .none` on the code as it stands: step
HEU-01.7 compares against them), HEU-02, HEU-03 (briefs not written), then the records listed
above.

**Told to the owner so far:** what is left out (PMP, G9); the review policy; the corrected
counterexample of row FJ-02.4 and the difference from HiGHS; that the premise of §5.11 was half
true (SPX-04 adds little over what the engine already did for a child solved right after its
parent); the reviews' results. **Not yet told in full:** the list of every open finding by name
(§13.17 items 54 to 56 hold them).
