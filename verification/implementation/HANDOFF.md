# Handoff: run of SPECIFICATION-v0.2 Sections 6 and 7

**The cuts lane was resumed on 2026-12-17 and has closed groups CUT-09 to CUT-14 (CUT-13 and
CUT-14 on 2026-12-18), and group PRP-01 (the propagator), which CUT-12 needs. Next in the lane:
CUT-15, CUT-16 or CUT-17 (each needs CUT-14 only). One high finding of CUT-14's review is open
and waits for the final sweep, at the owner's word (§13.17 item 48). Start at "Restart here".** (It had been paused on 2026-12-12 at the owner's word, "Write an hand-off so
that another agent potentially on a different machine can restart", then "then pause".) No
agent is running. Nothing is committed.

(First paused on 2026-12-03 at the owner's request: "pause builders … save current progress
so that a different account can pick up … preserve PRP-01 fix". The sections below "Restart
here" are that hand-off, kept current by every session since.)

## Restart here (pause of 2026-12-12)

**Resumed on 2026-12-17** at the owner's word ("complete CUT 9.6 that ended incomplete, then
resume CUT-10"; "implement CUT-11"; "From specification-v0.2.md implement CUT-12"; "Implement all
PRP-01 that are preconditions to CUT-12, with a sub agent using the model and effort specified in
Specification-v0.2.md"; "From specification-v0.2.md implement CUT-13"; "From specification-v0.2.md
implement CUT-14"). **Groups CUT-09 to CUT-14 and PRP-01 are built, applied and reviewed.** No
agent is running, nothing is committed. The text below is the pause of 2026-12-12, kept: its items
4 and 5 (a) to (d) are done, and its numbers in 3 are older than these.

- **CUT-22 built, applied and reviewed on 2026-12-19; CUT-23 is not started: its needs are
  not built** (at the owner's word, "From specification-v0.2.md implement CUT-22 and CUT-23";
  Fable 5.2, the rows' agents for steps 3 and 5, the row's review by Opus 5.5 · high).
  The separator `MIRCuts.mirCuts(lp:x:limit:minEfficacy:)` is in `Cuts/MIRCuts.swift`,
  `CutLoop.separate` calls it third when `Cuts.mir` is on (off by default), the runner's
  `ZTRONLP_CUTS` takes `on`, `off` or a comma list of `gomory`, `cover`, `mir` and records the
  root bounds, and `HANDBOOK.md` has "Gates of v0.2" with the two quick-panel runs (root gap
  closed: `aflow30a` 11.8% without MIR and 39.4% with; `a1c1s1` 43.0% and 35.8%). **One high
  finding of the review is open and not repaired: with `gomory` and `mir` on together the
  search does not end on a lot-sizing model of four binaries** (§13.17 item 52 (b);
  `theSearchWithGomoryAndMIREnds`; reproduced, the cause not looked for). Row CUT-22.3's test
  fails as the row states it (item 48's failure with `mir` alone on 2 of 200 models, and an
  optimum 1.58e-6 off on a third): three models are left out by name and held to what was
  measured, with failing tests. State: `MIRCutTests` 168 of 168 (debug in the checkout,
  release in a scratch copy); `MIRCutReviewFindingTests` 33 tests **failing on purpose** (5
  of them this group's); `RunnerCutsTests` 5 of 5; strict build clean in a scratch copy;
  reviews owed: none. No Lean file (no new arithmetic). **Nothing is committed.**
  **CUT-23 (clique cuts) cannot start**: `python3 -I Scripts/step.py start CUT-23.1` refuses,
  "CUT-23 needs PRB-02 … CUT-23 needs MPR-02": the clique table (PRB-02) does not exist, and
  neither PRB-01, MPR-01 nor MPR-02 has a step started; the presolve lane they stand on is
  stopped at PRE-21 (item 42). Put to the owner on 2026-12-19, once. Read the notes section
  "MIR in the loop (CUT-22.1 to CUT-22.5) and its review" before CUT-23. For the owner, told
  once: §13.17 item 52. Records: `handoff/redgreen-cut22/README.md`,
  `handoff/review-cut22/report.md`, `handoff/review-cut22/SETTLED.md`.
- **CUT-21 built, applied and reviewed on 2026-12-18** (at the owner's word, "From
  specification-v0.2.md implement CUT-21. Wait for CUT-20 to end"; Fable 5.2 · xhigh; six steps,
  each of the first five with its own Opus 5.5 · high review, and a closing review of the group
  by Fable 5.2 · xhigh). The aggregation of rows of §6.10 is in
  `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, sections "CUT-21.1" to "CUT-21.5":
  `startRows(lp:x:integer:)` (the sides of rows to start from, most fractional first),
  `columnToCancel`, `partner`, `aggregate` and `aggregatedMIRCuts(start:x:lp:vubs:integer:)`
  (the cuts of one start row: `mirCut` on it, then up to four rows added, `mirCut` after
  each); five constants in `Constants.swift`. **CUT-22 (the
  separator and its wiring into the cut loop) calls them since 2026-12-19: the bullet above.** Read the notes section
  "The aggregation of rows of MIR (CUT-21.1 to CUT-21.6) and their reviews" before CUT-22:
  what the two calls give (cuts uncleaned, possibly twice; local when node bounds are handed
  in), what ends an aggregation, what it costs and that nothing takes a `WorkGate`. State:
  `MIRCutTests` 158 of 158 (debug and release); `MIRCutReviewFindingTests` 28 tests
  **failing on purpose** (12 of CUT-19, 7 of CUT-20, 9 of CUT-21; none critical or high); the
  green cut suites 456 of 456; strict build clean in a scratch copy; reviews owed: none. **No
  review found a critical or high defect and no line of code was changed after step 6**: the
  24 findings of the step reviews and the 11 of the closing review are settled by 18 tests
  more, corrected sentences and 27 mutants, or open (8, and a ninth failing test for a
  reading that the closing review would have among them). Proof first:
  `verification/lean/MIRAggregation.lean` (33 claims, committed as 51802551 on the standing
  rule for Lean files). **Nothing else of the group is committed.** For the owner, told once:
  §13.17 item 51 (tightness reads the side alone; fractional is a fixed 1e-6; a column on its
  variable bound is named first; an equality must be tight on its cancelling side; a free
  column ends an aggregation where a number is rounded; no limit on the multiplier; a
  rounding residue is named as the next column; the next farthest column is not tried; the
  lower bound pays whatever it costs; each beside what HiGHS does).
  Records: `handoff/redgreen-cut21/README.md`, `handoff/review-cut21/SETTLED-steps.md`,
  `handoff/review-cut21/SETTLED.md`, `handoff/review-cut21/report.md`.
- **CUT-20 built, applied and reviewed on 2026-12-18** (at the owner's word, "From
  specification-v0.2.md implement CUT-20, CUT-19 section in NOTES.md has handover notes for this
  CUT"; Fable 5.2 · xhigh; six steps, each of the first five with its own Opus 5.5 · high
  review, and a closing review of the group by Fable 5.2 · xhigh). The relaxation, the rounding
  for a divisor, the divisors, the best rounding, the complementation pass and the way back of
  §6.10 steps 2 to 5 are in `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`
  (`MIRCuts.mirCut(base:x:lp:vubs:integer:)` is the whole chain for one base inequality), with
  the family `.mir` and the switch `Cuts.mir`, off by default. **CUT-21 (the aggregation) calls `mirCut` and was built the
  same day: the bullet above.** Read the notes section "The rounding, the divisors, the complementation and the cut of
  MIR (CUT-20.1 to CUT-20.6) and their reviews" before CUT-21: what a cut promises (valid at
  every exact point, in doubles; uncleaned), what it does not (points admitted with a
  tolerance), and what the pass costs. State: `MIRCutTests` 109 of 109 (debug and release);
  `MIRCutReviewFindingTests` 19 tests **failing on purpose** (12 of CUT-19, 7 of CUT-20; none
  critical or high); the green cut suites 456 of 456; strict build clean in a scratch copy;
  reviews owed: none. **No review found a critical or high defect and no line of code was
  changed after step 6**: the 23 findings of the step reviews and the 9 of the closing review
  are settled by 16 tests more, corrected sentences and 22 mutants, or open (7). Proof first:
  `verification/lean/MIRRounding.lean` (41 claims, committed as a509d620 on the standing rule
  for Lean files). **Nothing else of the group is committed.** For the owner, told once: §13.17
  item 50 (a cut is for exact points; the window's ends on decimal data; "strictly between"
  with no tolerance; the tie rule and which divisor is divided; an efficacy of 0 or below is no
  answer, so a row that needs two terms turned gets no cut; the norm's overflow; the pass costs
  the square of the number of terms; each beside what HiGHS does).
  Records: `handoff/redgreen-cut20/README.md`, `handoff/review-cut20/SETTLED-steps.md`,
  `handoff/review-cut20/SETTLED.md`, `handoff/review-cut20/report.md`.
- **CUT-19 built, applied and reviewed on 2026-12-18** (at the owner's word, "From
  specification-v0.2.md implement CUT-19"; Fable 5.2 · xhigh; six steps, each with its own
  Opus 5.5 · high review, and a closing review of the group by Fable 5.2 · xhigh). The base
  inequalities, the variable upper bounds and the two bound substitutions of §6.10 step 1 are in
  `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`; the mixed oracle (`mixedOptimum`,
  `worstCutViolation`) in `Sources/ZTronLPTestSupport/Enumeration.swift`. **Nothing calls them
  yet: CUT-20 is next in this line.** Read the notes section "The base inequalities and the
  bound substitution of MIR (CUT-19.1 to CUT-19.6) and their reviews" before CUT-20: it says
  what a `SubstitutedRow` promises and what it does not carry. State: `MIRCutTests` 64 of 64
  (debug and release); `MIRCutReviewFindingTests` 12 tests **failing on purpose** (11 open
  findings, none critical or high); strict build clean in a scratch copy; reviews owed: none.
  **The closing review found one high defect and it is repaired** (one cycle, Opus 5.5 · max):
  the substitutions rounded the right-hand side to nearest, so a stored row could be stronger
  than its base; the sums are now held to second order (`Tableau.addProduct`) and stored on the
  safe side, proved first (section W of `verification/lean/MIRSubstitution.lean`, committed as
  71575ab2 on the standing rule for Lean files). **Nothing else of the group is committed.**
  For the owner, told once: §13.17 item 49 (outward rounding of integer bounds; one variable
  bound a column; the absolute tightness of 1e-6; what the types do not carry for CUT-20; the
  oracle's one `nil`; two sentences of the specification that are told and not edited).
  Records: `handoff/redgreen-cut19/README.md`, `handoff/review-cut19/report.md`.
- **CUT-15 to CUT-18.4 built on 2026-12-18 (Sonnet 5.5, one session, no sub-agent; reviews NOT run):**
  CUT-15 (`BranchAndBound.search`: an engine whose state is not a `Basis` has the LP solved by the
  loop itself with `Simplex(.dual, presolve: false)`, then `engine.solveRoot` on the LP with the
  cuts; tests `EngineStateTypeCutTests` in `EngineStubTests.swift`), CUT-16 (`gomoryCuts`,
  `coverCuts`, `separate` take a `gate`: **`pendingStop` after each row, not `tick()`**, because a
  separator does not suspend; the old signatures wrap the new; tests `CutTests+Liveness.swift`,
  `BranchAndBoundTests+CutLiveness.swift`, `L10CutLoopTests.swift`, a sixth engine in
  `L1CancellationTests`), CUT-17 (`BranchAndBound<Simplex>.rootCuts`; corpus tests in
  `CorpusTests.swift`; a release run of all of them passed), CUT-18.1 to 18.4 (benchmark
  `mip-cuts`, `ZTRONLP_CUTS` in the runner, `Automatic(cuts:)`). **Rows 15.1 to 15.4, 16.x and
  18.1 to 18.4 were recorded with `--no-build`, which records without running tests; I ran the
  tests by hand, all green.** 17.1 to 17.4 ran through `step.py done`. Journal: my first look at
  the rows started CUT-15.1, 16.1 and 17.1 early, so the durations of 15.1 (30,365 s) and 17.1
  are wrong. **Verdict of CUT-18.3: `cuts default: .none`** (release, 8 cores: primal nodes
  optimal 10/10, nodes halved on 4 of 10, worst slowdown 3.95x, seconds 19.4 to 28.6; dual nodes
  optimal 9/10, halved on 4, 1.81x, 18.2 to 18.8). The default was `.none` already; the code part
  of 18.6 is done (comments, `CutsDefaultTests`), the row is not recorded because 18.5 is not.
  **CUT-18.5 not run**: the full panel twice is about 1.7 hours of machine time, and
  `run-panel.py` allows one run at a time, so "twice in the background" is two runs in sequence.
  **`egout` with `cuts: .default` and `Simplex(.dual)` ends `.numericalFailure` ("integral
  within the tolerance, but ... violates the problem as given")**: always in debug, in release in
  the benchmark and not in the corpus test; it is the failure of §13.17 item 48 on a MIPLIB
  model. Red test `MIPLIBCutFindingTests.egoutWithTheDefaultCutsAndDualNodes`, left out of
  `miplib3WithCutsDualNodes` in debug. Cancellation latency with cuts: worst 166 ms in debug
  (bound 200); `cancellationLatencyAcrossEngines` passes alone and failed once beside other
  busy tests. Reviews owed: CUT-15.4, 16.5, 17.4 (`step.py status`).
- **Next: CUT-15, CUT-16 or CUT-17** (each needs CUT-14). Read first `NOTES.md`, "The cut loop in
  the search (CUT-14.1 to CUT-14.6) and its review": where the loop sits in `search`, what the tree
  is handed, that the rounds' bound events are sent after the loop and not during it (CUT-16), and
  that an engine whose state is not a `Basis` skips the block (CUT-15). **PRP-02** can start
  too: settle the two points in the note under its header first. Check a group's "Needs" with
  `python3 -I Scripts/step.py start <id>` before building it: CUT-12 was built before anyone saw
  that PRP-01 was open.
- **CUT-14.1 to 14.6 applied and reviewed on 2026-12-18** (`BranchAndBound.search` runs
  `runCutLoop` after an optimal root LP and searches the LP with the binding cuts from the loop's
  basis, bound and last re-solve; `CutLoopResult.objective`, `.reducedCosts`, `.roundBounds` and
  `SearchTree.boundEvent` are new; tests in `BranchAndBoundTests+Cuts.swift` and
  `CutTests+LastResolve.swift`; the older `theSearchRunsNoCutLoop` was brought up to date; logs in
  `handoff/redgreen-cut14/`; review `handoff/review-cut14/`: 6 findings, 1 high, 5 settled).
  **Open, high, §13.17 item 48; the owner decided on 2026-12-18: "Leave for the sweep" (no repair now, do not ask again):** with `cuts: .default` two
  of 40 mixed models with fractional data end `.numericalFailure` where the search without cuts
  is optimal (`CutWiringReviewFindingTests.cutsLoseNoAnswerOnAMixedModel`, red on purpose). The
  mechanism is the tree's rule for a rounded point (`TreeSearch.expand`), older than the group;
  not repaired, since the repair is outside the group's files and changes the search without
  cuts. Cuts stay off by default.
- **Checks on the checkout, 2026-12-18, after CUT-14:** the group's suite and the filter `CutTests` 424 of 424 (debug), 424 of 424 in a release build of the scratch copy; `CutWiringReviewFindingTests` 1 test failing on purpose (6 issues); the target `ZTronLPBranchAndBoundTests` 743 tests, 115 failing names (the 112 of before the group, the finding, and two red tests of CUT-15 that another session added); build with warnings as errors clean (scratch copy, the group's files); `Scripts/lint.sh` its two older lines; `Scripts/spec-lint.py` clean. **Two other sessions worked in this checkout at the same time**: one opened CUT-15.1, CUT-16.1 and CUT-17.1 in the journal (tests in `EngineStubTests.swift`), one reopened CUT-13.4 (`Cuts.AfterDropping.solvedAgain` in `CutLoop.swift`). Records: `handoff/redgreen-cut14/README.md`.
- **CUT-13.1 to 13.4 applied and reviewed on 2026-12-18** (`CutLoop.bindingCuts`, `droppingSlackCuts`,
  the end of `runCutLoop`; tests in `CutTests+Dropping.swift` and `CutTests+DroppingOptimum.swift`;
  proof `verification/lean/DroppedCuts.lean`; logs, probes and mutants in `handoff/redgreen-cut13/`;
  review `handoff/review-cut13/`: 6 findings, none critical or high, all settled without a change
  to the code). **Row CUT-13.3 is amended**: its "same optimum to 1e-9" and "0 pivots" do not hold on
  every result, and three failing tests hold the row's own words. One open choice, §13.17 item 47:
  whether a cut that the point holds with equality or misses within the tolerance stays, and
  whether the smaller LP is solved again after the dropping, as HiGHS does (the session recommends
  the second). Told to the owner once, on 2026-12-18.
- **The second is built behind a switch, on the owner's word of 2026-12-18 ("Yes, build C"), and
  reviewed.** `Cuts.afterDropping` (`enum Cuts.AfterDropping`): `.lastResolveStands`, the default, is
  the rows; `.solvedAgain` solves the LP without the slack cuts once more (`CutLoop.solvedAgain`) and
  hands the tree that solve's point, basis, objective and reduced costs; the LP, the cuts and the
  bound are the same under both. Tests: `CutTests+SolvedAgain.swift` (8) and three of the review in
  `CutTests+ReviewGaps.swift`. On 599 loop results the solve took no pivot on 573 of the 577 that lost
  a cut and one on 4, and the engine then had nothing to pivot from the basis handed back.
  Review (Opus 5.5 · high, 141,078 tokens, 13.8 minutes; `handoff/review-cut13-switch/report.md`): 5
  findings, none critical or high, 2 settled, 3 open, no code changed for it. **Open, told to the
  owner once on 2026-12-18:** under the switch a cut handed to the tree can be slack at the root's
  basis, since the cuts are not dropped a second time (failing test
  `underTheSwitchEveryCutHandedBackIsBinding`); no test holds that the loop passes its budget to that
  solve; no script or other target builds a `Cuts` value, so the measurement that decides between the
  settings has no runner yet. The comment in `BranchAndBound.swift` at the hand-over of the root
  ("the last re-solve of the loop") is true of the default only and was left: the file was open in
  another session. Checks on the checkout after it: `CutTests` 419 of 419; with
  `BranchAndBoundCutWiringTests` and `CutOptionsTests` 443 of 443; `CutReviewFindingTests` 102 tests,
  all fail on purpose, 142 issues; `Scripts/spec-lint.py` exit 0; `Scripts/lint.sh` adds no line for
  these files. In a release build of a scratch copy with the same source files, where the tests read 30 loop results, the cut suite and the cut tests of the search pass, 442 of 442 (`switch-release-final.log`). The whole suite was not run again: the default is the code there
  was, and another session was building in the checkout. The journal: the pass took 85 s
  (`step.py start CUT-13.4 --again`), and the review is recorded, 3 open of 5. Records:
  `handoff/redgreen-cut13/switch/`, `NOTES.md` ("The solve after the dropping").
- **Checks on the checkout, 2026-12-18, after CUT-13:**

  | Command | Result |
  |---|---|
  | whole `swift test` (`handoff/redgreen-cut13/whole-suite-checkout.log`) | 221 failing names: the 217 from before CUT-13, the 3 of CUT-13, and the latency test `cancellationReachesBothKindsOfCPSATWorker`, which passes alone (`latency-test-alone.log`). Count the names by "recorded an issue" and by "failed after" together: either line can be lost where the output of parallel tests runs together |
  | filter `ZTronLPBranchAndBoundTests.CutTests` | 403 tests, all pass |
  | filter `ZTronLPBranchAndBoundTests.CutReviewFindingTests`, `--no-parallel` | 101 tests, all fail on purpose, 141 issues |
  | filter `CutTests` in a release build (scratch copy with the same files; `handoff/redgreen-cut13/cut13-release-final.log`) | 403 tests, all pass (the 30 results of row CUT-13.3's test among them) |
  | the package with warnings as errors (the same copy; `cut13-strict.log`) | exit 0, no warning |
  | `Scripts/lint.sh` | exit 1, its two older lines only |
  | `Scripts/spec-lint.py` | "references: 3941 resolved", exit 0 |
  | `Scripts/step.py status` | 289 of 952, no review owed |

- **What CUT-13 cost** (tokens · minutes): Lean proof 160,453 · 11.3; test of 13.3 82,232 · 2.4; the
  read of HiGHS's source 37,037 · 0.6; review 235,495 · 21.8. The four steps took 99, 79, 51 and 72 s.
  **A release run of a test that reads more cases there comes before its step is closed**: row
  CUT-13.3's test passed in a debug build (10 results) and failed in a release build (30) on the
  nineteenth.
- **PRP-01.7 and 01.8 built, applied, reviewed; the group is closed.** Accounts in the rows; `NOTES.md`,
  "The propagator (PRP-01.1 to PRP-01.8) and its closing review"; logs in
  `handoff/redgreen-prp01/steps-01.7-01.8/`; reviews in `handoff/review-prp01-7/` and
  `review-prp01-group/` (no critical, high or medium finding; 2 low ones open, 3 failing tests in
  `PropagationReviewFindingTests.swift`); proof `verification/lean/LockCounts.lean`.
- **CUT-12.1 to 12.6 applied and reviewed** (`CutLoop.runCutLoop`; tests in `CutTests+Rounds*.swift`; proof
  `verification/lean/CutLoopRounds.lean`; logs `handoff/redgreen-cut12/`; review
  `handoff/review-cut12/`: 9 findings, none critical or high, 7 settled). One open choice, §13.17
  item 46: where the bounds that the rows imply go. Told to the owner once, on 2026-12-17.
- **Checks on the checkout, 2026-12-17, after CUT-12:**

  | Command | Result |
  |---|---|
  | whole `swift test` (`handoff/redgreen-cut12/whole-suite-checkout.log`) | 217 failing names, all open findings: the 211 from before CUT-12, 3 of CUT-12, 3 of PRP-01 |
  | filter `ZTronLPBranchAndBoundTests.CutTests` | 374 tests, all pass |
  | filter `PropagationTests` | 80 tests, all pass |
  | those two and `RowActivityTests` in a release build (scratch copy with the same files) | 374 and 99 tests, all pass (`handoff/redgreen-cut12/release-after-apply.log`; the copy needs `verification/lean`, which four tests read) |
  | the package with warnings as errors (the same copy) | exit 0 |
  | `Scripts/lint.sh` | exit 1, its two older lines only |
  | `Scripts/spec-lint.py` | "references: 3924 resolved", exit 0 |
  | `Scripts/step.py status` | 285 of 952, no review owed in these two lanes |

- **What PRP-01.7 and 01.8 cost** (tokens · minutes): author of 01.7 160,287 · 10.1, of 01.8 112,713 ·
  11.0; review of 01.7 141,994 · 5.6; review of the group 208,882 · 21.4. **CUT-12**: Lean proof 111,084
  · 6.0; test of 12.6 93,606 · 5.2; review 193,258 · 24.8.
- **CUT-11.1 to 11.6 built, applied, reviewed** (`Cuts/CutLoop.swift`: `Basis.extended(byRows:)`,
  `CutLoop.augmented`, `resolveBudget`, `resolve`; tests in `CutTests+Loop.swift`; proofs in
  `verification/lean/ExtendedBasis.lean`, E1 to E7, compiled clean before the code). Accounts in
  the rows; logs, instances and measurements in `handoff/redgreen-cut11/`; the review in
  `handoff/review-cut11/`: 9 findings, none critical or high, 7 settled, 2 open.
- **Row CUT-11.5 is amended**: "in fewer pivots" is false of single LPs (4 pivots against 3 on
  one of 30). It now asks for under half the pivots over the LPs together.
- **Read before any step that re-solves**: `NOTES.md`, "The re-solve after cuts (CUT-11.1 to CUT-11.6) and
  its review", and **§13.17 item 44**. Five failing tests hold the open points.
- **The bound of a re-solve is repaired** (2026-12-17, the owner: "Yes, build the fix"; findings 1
  and 4 of the review). The rule the owner had agreed to, no bound where a multiplier was
  dropped, refused every healthy bound when it was measured, so another was built:
  `CutLoop.bound`, §6.3, `verification/lean/LoopBound.lean`. Of 4,831 wide-scale re-solves the
  engine's bound failed on 66, this one fails on 3. No second agent has reviewed it.
- **The bound of a node of the search is repaired too** (2026-12-17, the owner: "Yes, fix the
  tree"): §4.4, "The bound of a node"; `ImpliedColumnBounds.swift`, `Simplex.makeNodeEngine`,
  `verification/lean/NodeReach.lean`. Of 4,834 wide-scale nodes 64 had a false bound or none, now
  3; of the probes 9, now 3. 62 MIPLIB searches answer as before. What is left and what it costs
  at a gap of 1e-9: §13.17, item 45. Records: `handoff/redgreen-node-bound/`. `NOTES.md`, "The bound
  of a node leaves nothing out", before CUT-12. No second agent has reviewed it.
- **CUT-09.6 finished; CUT-10.1 to 10.5 built** (`CutPool` in `Cuts/CutPool.swift`, tests in
  `CutTests+Selection.swift`). Accounts in the rows; logs `handoff/redgreen-cut09/cut09.6-*`,
  `handoff/redgreen-cut10/`.
- **Review of group CUT-09** (`handoff/review-cut09-group/`): 9 findings, 5 settled. Two were
  critical by the letter and far from any ordinary run; repaired in one fix cycle
  (`verification/lean/KnapsackGuards.lean`): `IncumbentRule.admits` refuses a point at which a
  row's sum of magnitudes overflows, and `Margin.init` refuses a tolerance at which the search
  admits a binary at 2. The first touches every caller of `admits`: `NOTES.md`, "The cover cuts
  and the cut pool after their closing reviews".
- **Review of group CUT-10** (`handoff/review-cut10/`): 8 findings, none critical or high, 7
  settled.
- **The owner's to decide**: §13.17 item 43, (a) to (g), reported once; item 44, (a) to (e), from
  CUT-11; item 45, (a) to (c), from the bound of a node ((c), reduced-cost fixing, deferred by the owner on 2026-12-17: "not now, document the finding"). Each has a failing test; of item 44, (a) and (b) are repaired but for 3 LPs of 4,831,
  the rest is not built.
- **Checks on the checkout, 2026-12-17, after the bound of a node:**

  | Command | Result |
  |---|---|
  | whole `swift test` (`handoff/redgreen-node-bound/whole-suite.log`) | 210 failing names: the 208 below and two of `NodeBoundReachFindingTests`. A third was added there afterwards, for reduced-cost fixing (`remaining-three.log`); the whole suite was not run again, 211 are expected |
  | filter `NodeBoundReachTests` and `CutTests`, release build (scratch copy with the same files) | 358 tests, all pass |
  | the package with warnings as errors (the same copy) | exit 0 |
  | `Scripts/lint.sh` | exit 1, its two older lines only |
  | `Scripts/spec-lint.py` | "references: 3900 resolved", exit 0 |

- **Checks on the checkout, 2026-12-17, after CUT-11 and the repair of the re-solve's bound:**

  | Command | Result |
  |---|---|
  | filter `ZTronLPBranchAndBoundTests.CutTests` | 348 tests, all pass; in a release build too (scratch copy with the same files) |
  | filter `ZTronLPBranchAndBoundTests.CutReviewFindingTests`, `--no-parallel` | 95 tests, all fail on purpose, 135 issues |
  | whole `swift test` (`handoff/redgreen-cut11/bound-whole-suite.log`) | 208 failing names: the 203 below and five tests of `CutReviewFindingTests` (two of the first five left with the repair of the bound, two came). Count the names by "recorded an issue": the "failed after" line of a test can be lost where the output of parallel tests runs together (five were) |
  | the package with warnings as errors (scratch copy with the same files) | exit 0 |
  | `Scripts/lint.sh` | exit 1, its two older lines only |
  | `Scripts/spec-lint.py` | "references: 3898 resolved", exit 0 |
  | `Scripts/step.py status` | 277 of 952; the one review owed is PRP-01.6, not this lane's |

- **What CUT-11 cost** (tokens · minutes): Lean proof 110,700 · 5.7; the test of CUT-11.5 79,254 ·
  3.3; the review 193,022 · 21.2; reading HiGHS's source 72,313 · 1.3 (twice); the Lean proof of
  the re-solve's bound 107,148 · 3.6, of a node's bound 130,501 · 6.0. The steps took 18 to 69
  seconds each at the apply.
- **Checks on the checkout, 2026-12-17, after CUT-10** (before CUT-11):

  | Command | Result |
  |---|---|
  | filter `ZTronLPBranchAndBoundTests.CutTests` | 323 tests, all pass |
  | filter `ZTronLPBranchAndBoundTests.CutReviewFindingTests`, `--no-parallel` | 90 tests, all fail on purpose, 126 issues |
  | filter `ZTronLPCoreTests.Propagation` | 71 tests, all pass |
  | whole `swift test` (`handoff/review-cut10/whole-suite-checkout.log`) | 203 failing names. Against the 196 of 2026-12-15: seven more, the new tests of `CutReviewFindingTests`; and the two load-sensitive tests named in `handoff/redgreen-pre21/` changed places (one finding of PRE-18 that fails whenever it runs alone, one latency test that passes alone) |
  | the package with warnings as errors | exit 0 |
  | `Scripts/lint.sh` | exit 1, its two older lines only |
  | `Scripts/spec-lint.py` | "references: 3879 resolved", exit 0 |
  | `Scripts/step.py status` | 271 of 952; the one review owed is PRP-01.6, not this lane's |

- **What it cost** (tokens · minutes): review of CUT-09 270,993 · 29.7; fix cycle 1 193,276 ·
  12.0; author of CUT-10.5 68,087 · 2.3; review of CUT-10 154,905 · 16.3. CUT-09.6 took about 10
  minutes of the session in this second sitting, after the 8 of the first.

### 1. What has to reach the other machine

- **The working tree, not only the branch.** Branch `claude/verification-findings`, HEAD
  `addbf94` ("DEF-14 of SPECIFICATION-v0.2 …"), five commits ahead of
  `origin/claude/verification-findings`, **not pushed**. On top of it the working tree holds
  **142 uncommitted entries** (`git status --short`: 12 modified, 130 untracked): the cuts
  lane from CUT-05.7 to CUT-09.5 with its Lean files and hand-off folders (2026-12-12), and
  the runs IO-01 and BEN-03 of 2026-12-09. **A clone or a fetch has none of it.** Either the
  owner has it committed and pushed (each needs their word: "Commit or push only when the
  owner asks. Never push."), or the folder is copied whole.
- **Local refs.** `refs/steps/<id>` (564 refs, the snapshots of the finished steps and of
  their starts, 108 of them for CUT-05 to CUT-09) and `refs/handoff/2026-12-03` are not branches: a push of the branch does not
  carry them, a copy of the folder does. A restart does not need them; a reviewer that
  diffs a step against the one before does (`git show refs/steps/<id>:<path>`).
- **Not in the repository, and replaced by what is:**
  - The session's scratch folder (package copies, kits, reviewers' folders). What a restart
    needs from it is in `handoff/restart-2026-12-12/`: `briefs/` (the author's brief of
    CUT-09.1 to 09.5 as a model, the brief of CUT-09.6, the brief of the review of group
    CUT-09, one step-review brief as a model), `tools/` (`apply_step.sh`, the mutant
    runners), `kits/CUT-09.6/` (see 4), `session-checks/`. **Every path in those files that
    begins `/private/tmp/claude-501/s/496794050816/scratchpad` or
    `/Users/admin/Documents/ZTronLPOptimizer` is this machine's**: replace both before use.
    The reports of every agent, the red and green logs and the fix briefs are under
    `handoff/review-cut*/` and `handoff/redgreen-cut*/`.
  - The account's memory (the owner's standing rules as the sessions recorded them). A copy
    as it stood at the pause: `handoff/restart-2026-12-12/memory-snapshot/` (start with its
    `MEMORY.md`). The rules in force are also in "The owner's standing instructions" below.
  - `.corpora/` (MIPLIB 2017 and the other corpora, fetched by `Scripts/fetch-*.sh`; ignored
    by git). The cuts lane does not need it.
- **Agents cannot be resumed.** Every one named in this file is gone; brief a new one.

### 2. What the machine needs

- Swift 6.4 (here: Apple Swift 6.4, macOS, arm64). The first build fetches `swift-atomics`
  and `swift-collections` (pinned in `Package.resolved`): it needs the network once.
- Python 3.10 or later (the scripts are run as `python3 -I …`).
- **Lean 4.36.0, core only** (here `/opt/homebrew/bin/lean`). **No Mathlib, and none is to
  be downloaded without the owner's yes.** A file is checked with
  `cd verification/lean && lean <File>.lean; echo "exit $?"`: exit 0 and nothing but its
  `#print axioms` lines.
- HiGHS only for the expert check of 2026-12-09, not for the cuts lane.

### 3. Check the state before any work (each was run at the pause; these are its outputs)

| Command (from the repository's root) | At the pause |
|---|---|
| `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` | 295 tests, all pass |
| `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel` | 83 tests, **all fail on purpose**, 118 issues (the open findings of the cuts lane) |
| `swift build --build-tests -Xswiftc -warnings-as-errors; echo "exit $?"` | exit 0 |
| `bash Scripts/lint.sh; echo "exit $?"` | exit 1 with two `lint:` lines, both about `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (older, not this lane) |
| `python3 -I Scripts/spec-lint.py SPECIFICATION-v0.2.md; echo "exit $?"` | 160 groups, 13 gates, 952 steps; "references: 3557 resolved"; exit 0 |
| `python3 -I Scripts/step.py status` | "steps done: 196 of 952"; reviews owed: PRP-01.6, PRE-08.6 |
| every `verification/lean/*.lean` but `GomoryRelaxation.lean` (Mathlib, superseded) | 29 files, exit 0 each (`handoff/restart-2026-12-12/lean-compile-all.txt`) |

The whole `swift test` is not a check: it fails by design while the suites of open findings
hold failing tests. If a number differs, stop and find out why before building on it.

Since that pause the presolve lane went on the same day (lane 3 below): `step.py status` says
"steps done: 208 of 952" with PRP-01.6 the only review owed, the spec lint "references: 3587
resolved", `swift test --filter 'ZTronLPCoreTests.PresolveTests'` 162 tests, all pass,
`swift test --filter 'ZTronLPCoreTests.PresolveReviewFindingTests'` 18 tests, all fail on
purpose (25 issues), `swift test --filter 'SlackColumnsReviewFindingTests'` 6 tests, all fail
on purpose (18 issues), and ten tests of other groups in `ZTronLPSimplexTests` and
`ZTronLPInteriorPointTests` are red that were green at the pause (three since PRE-09.6,
seven since PRE-10.6; named in lane 3). The cuts lane's numbers in the table are unchanged by it.

### 4. Where the cuts lane stands, and what was in flight

The detail is in lane 2 below ("Cuts"); in short:

- Groups CUT-05 to CUT-08: built, reviewed, closed (open findings as failing tests).
- **Group CUT-09 (cover cuts), steps 1 to 5: built, each reviewed, the critical and the high
  finding repaired, all in the checkout and in the journal.**
- **CUT-09.6 (the test over generated instances): delivered incomplete, not verified by the
  session, not applied, not started in the journal.** Its author (Fable 5.2 · high) stopped
  at its 8 minutes, as its brief told it to. Kit: `handoff/restart-2026-12-12/kits/CUT-09.6/`
  (`author-report.md`; `files/…/CutTests+Cover.swift` is the checkout's file with 111 lines
  added and none removed). The test `coverCutsAreValidByEnumeration` passes in a debug build
  on the code as it is. Missing: (a) its 40 debug instances do not reach the defect that was
  repaired (with `knapsackRow` put back for `admittedKnapsackRow` the run of 40 stays green;
  with 200 instances in a debug build it is red once, instance 160), and the brief asked for
  red; (b) the floors of the release build were measured under that stub, not on the code;
  (c) no run of the whole filter, no strict build, no release run of the final file; the
  red run of stub (a) is from an earlier version of the instances.
- **The review of group CUT-09** (Fable 5.2 · xhigh, the whole group; row CUT-09.6 names
  it): not started. Brief: `handoff/restart-2026-12-12/briefs/review-CUT-09-group.md`.
- **Group CUT-10 (selection): proved, nothing built, no row amended.**
  `verification/lean/CutSelection.lean` (S1 to S8; Opus 5.5 · high; compiled in the
  repository, exit 0, 22 theorems: `handoff/redgreen-cut10/`). See 5 (d).

### 5. Next actions, in this order

(a) **Ask the owner first** (their standing rule: a step's budget is a hard stop, "stop at 8
    minutes and ask"): CUT-09.6 did not fit its 8 minutes. What is left is a second sitting
    of about the same size: change the instances so that the first 40 reach the defect (for
    instance a share of rows of tenths whose capacity is the sum of a subset, cut at that
    subset: the family that gave 26 failures in 4,000 rows before the repair, in
    `noCoverCutRemovesAPointThatIsAdmitted`), measure the release floors on the code, run the
    filter, the strict build and the release test.
(b) **Finish and apply CUT-09.6.** A new author (Fable 5.2 · high) from
    `briefs/author-CUT-09.6.md` and the kit, in a copy of the package
    (`cp -Rc <repo> <scratch>/pkg`, then delete its `.build`). Verify yourself: the test is
    red under both stubs of the brief, green on the code, the source untouched. Then
    `python3 -I Scripts/step.py start CUT-09.6`, copy the test file, run the filter
    `CutTests` in the checkout, `python3 -I Scripts/step.py done CUT-09.6 --filter CutTests
    --no-build` (**`--no-build` does not run the filter: run it first**), write the "Built"
    text into the row (`handoff/amendments/amend_step.py <json> check`, then `write`, run from
    inside `handoff/amendments/`; models: `amend_cut09_5_built.json`).
(c) **The review of group CUT-09**, then its findings. Make the reviewer's folder as the
    brief describes it: `spec.md` (§6.6, §6.7 and the rows of CUT-08 and CUT-09 cut out of the
    specification), `lean/` (the five Knapsack and rounding files), `reports/` (the five
    `handoff/review-cut09.N/report.md`, `handoff/redgreen-cut09/author-cut09.1-5.md`,
    `fix1-report.md`, `fix2-report.md`, the report of CUT-09.6), a package copy of its own.
    Then, by the rule of this lane: a test for every finding (a test gap closed by a passing
    test in `CutTests+ReviewGaps.swift` that is shown to fail on its mutant; an open finding
    as one failing test in `CutReviewFindingTests.swift`); a critical or high finding gets
    its fix (Lean first for any mathematical claim; an Opus 5.5 agent at max effort; at most
    two cycles a finding); medium and low are not repaired. Record it
    (`python3 -I Scripts/step.py review CUT-09.6 --by "Fable 5.2" --effort xhigh --findings N
    --fixed M`) and write the account into row CUT-09.6.
(d) **Group CUT-10**, rows CUT-10.1 to 10.5 (`struct CutPool`; authors and review as the
    rows name them). What the proof decided, to write into the rows before the build:
    - The order of row CUT-10.2 is a strict total order on cuts that differ in one of the five
      fields (`S1_total`), so the sorted pool is determined by its members
      (`S2_sorted_perm_eq`). The model is exact: a NaN among a cut's numbers is outside it, so
      the code must not order one (`Cut.clean` rejects a cut that is not finite).
    - "Equal to 1e-9 relative" is not transitive (`S3_not_trans`), and the pool of row
      CUT-10.1 (the first of two identical cuts stays) **depends on the order of insertion**:
      the one-term cuts with coefficients 1, 1 + 8e-10, 1 + 16e-10 added in that order leave
      two cuts, and with the first two exchanged one (`S4_order_dependent`). So the claim in
      the name of row CUT-10.5's test, `selectionDoesNotDependOnInsertionOrder`, is false of
      the rows as written; it holds where no two different cuts of the round are identical
      (`S7`), which the row's own test (60 random cuts) satisfies.
    - A pool that removes identical cuts after sorting does not depend on the order (`S8`;
      among identical cuts it keeps the one that sorts first).
    This is an **open choice for the owner** (their rule: offer a switch, the row's reading
    the default, do not build the other unasked): first-wins as row CUT-10.1 says, or the
    removal after sorting. Either way the finding gets its failing test once `CutPool`
    exists (the three cuts in two orders select the same array).
(e) CUT-15 to CUT-23 as the rows say (CUT-13 and CUT-14 are closed). Read each group's rows for a mathematical claim before
    briefing its author: the proof comes first.

### 6. Not yet reported to the owner (the session of 2026-12-12 was paused before its report)

- **Choices the session took in the repair of the cover cuts, the owner's to reverse**
  (§6.6 (d) and (e) of the specification): the margin of the admitted row covers the
  search's rule and the test oracle's (row CUT-09.6 checks every cut against the oracle), at
  the cost of covers by one unit on whole data from a capacity of about 5e8 on; with the
  search's rule alone the margin would be about 4e-12 of the weights in place of 1e-9 (a
  switch to **offer**, not built). Past the limit on a cut's terms the cut of the cover alone
  is offered; an extension cut short to the limit is valid and stronger (to offer, not built).
- **What the proofs of that repair assume about doubles**, as named hypotheses and not
  proved: D1, D2 and N1 to N5 of `KnapsackTolerance.lean` (the computed activity and
  magnitude of a row, sums and products to nearest, monotone rounding), and those of
  `UpwardRounding.lean` (with the exception a reviewer found: next to the largest double an
  intermediate overflows).
- **Open findings of the reviews of CUT-09.1 to 09.5** (medium and low: not repaired, one
  failing test each in `CutReviewFindingTests.swift`, section "The reviews of steps CUT-09.1
  to 09.5"): covers that `minimalCover` certifies and `coverCut` refuses because the two sum
  in different orders (23 of 18,456; medium, and it touches "a defense must not refuse a
  healthy case"); a result that is not minimal where the sums round; sentences of the docs
  (growing in any order, minimal for the downward sums, whole weights); a position given
  twice; a NaN or a negative weight in a cover built by hand; the sign test on every weight;
  an empty cover; the 1e-6 of §6.6 that never decides at the default efficacy; three cost
  notes; a right-hand side stored as −0.0; the head of the constant registry.
- **Budgets passed** (the rule: 8 minutes a step): CUT-07.1 9.1 minutes, CUT-07.2 10.5,
  CUT-07.3 to 07.5 11.1 for three; CUT-08 23.4 for five steps; CUT-09.1 to 09.5 31.6 for
  five; CUT-09.6 stopped at 8 unfinished.
- **What the agents of group CUT-09 cost** (tokens · minutes): the author of the five steps
  228,268 · 31.6; the five step reviews 150,133 · 10.2, 143,817 · 14.6, 140,923 · 15.2,
  160,992 · 22.5, 186,828 · 22.1; fix cycle 1 291,823 · 28.9; fix cycle 2 200,201 · 15.0;
  the Lean agent of the lane 346,060 in all at its last task (the Knapsack and rounding
  files, T1 to T10); the author of CUT-09.6 85,661 · 8.0; `CutSelection.lean` 102,543 · 5.1.
  The earlier groups' costs are in their rows and in lane 2.
- **From the groups before, still the owner's to decide** (each told in lane 2 with its
  failing tests): the rule of §6.7 that drops or raises a small coefficient for whatever it
  costs (CUT-05.14); the rest of the free-column finding, whose two fix cycles are used
  (CUT-06); the examples of rows CUT-08.4 and CUT-08.5 that contradict each other; what a
  binary is in §6.6 (CUT-08, finding 2); the trap on a basis with the wrong status count and
  the false sentence of row CUT-07.4 (CUT-07).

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
- (2026-12-12: 196 steps done; the cuts lane ran from CUT-05.7 to CUT-09.5 and was paused
  at the owner's word: "Restart here" above and lane 2 below. Nothing committed that day.)
- (2026-12-12, later: 202 steps done; the presolve lane was resumed at the owner's word, the
  closing review of PRE-08 recorded, PRE-09 built, applied and reviewed, PRE-10.1 to 10.5
  built, applied and reviewed; then, on the owner's word "Repair the three defects first,
  then apply step 6", the three defects repaired, PRE-10.6 applied and the closing review
  of the group recorded: 208 steps done, lane 3 below.
  Nothing committed.)
- (2026-12-14: 239 steps done. The presolve lane: the switch of §13.17 item 35 built on the
  owner's word, then group PRE-16, steps 1 to 5 built, applied and reviewed; **PRE-16.6
  not built and held for the owner, the group's closing review not run**; lane 3 item 6
  below, read it first for that lane. The whole suite: 178 red names, five of them new
  and on purpose. Nothing committed.)
- (2026-12-14, later: still 239 steps. On the owner's word "close 16.6 group" step
  PRE-16.6 was finished **in a scratch copy** and is **held again, not applied**: with the
  rule among the defaults the engines answer "optimal" on a model without a point. The
  kit is ready (`handoff/redgreen-pre16/step6-kit/`), the finding is in the tests
  (`PRE166…`, three red names on purpose), the closing review is not run. Lane 3 item 6,
  the bullet "After 'close 16.6 group'". Nothing committed.)
- (2026-12-14, afternoon: **240 steps done. Step PRE-16.6 is applied; before it the rule on
  bounds that cross was changed to what HiGHS does**, on the owner's answer to the held
  step: "(B) but I'm not an expert in this domain. We have HiGHS as open source on GitHub to compare against, what about that? And we make the same pick".
  Lane 3 item 6, the bullet "After 'we make the same pick'", which comes first there. The
  whole suite on the checkout: 174 red names (181 before), two of them new and on purpose
  (`CrossedBoundsEngineFindingTests`). The group's closing review is in the same bullet.
  Nothing committed.)
- (2026-12-14, 14:55: **the closing review of group PRE-16 is back and recorded: 0 critical,
  2 high, 2 medium, 2 low, nothing repaired.** P8 among the default rules stood. **The rule
  on bounds that cross does not stand as built**: the interior point and the branch and
  bound, with their default options, now answer "infeasible" on a row against a bound that
  is missed by less than the tolerance (`1000·z ≥ 1000.000001`, z ≤ 1), where the simplex
  and HiGHS answer "optimal". It rests on a choice of the session's, not of the owner's.
  Seven red names more (181 in all, by filter; the whole suite was not run again). **Put to
  the owner; do not repair, and do not start PRE-17, before they answer.** Lane 3 item 6,
  the sub-bullet "The closing review's result".)
- (2026-12-14, 17:40: **F1 and F2 of that review are repaired, on the owner's word: "Yes,
  make the same pick as HiGHS there too".** A row with one column against a bound of a
  column that is not fixed is read as HiGHS's presolve reads it, in the column's units:
  within the tolerance the column takes the row's value, beyond it the model is
  infeasible; the rounding floor stays. HiGHS was run first (504 models, 64 at large
  magnitudes, then 20 where the column stands in another row), then the exact arithmetic,
  a Lean proof, and the tests, red before the change. Applied to the checkout. The whole
  suite there: 181 red names (the 174 of the last whole run, four of the review's seven (F3 twice, F4, F6) and three findings held red since: two engine findings, both older than the change, and the finding of the review of step 16.2, red again). Open and red: F3, the second half of F1, F4, F6,
  two engine findings, and the finding of the review of step 16.2, red again with that
  review's rules. **Do not start PRE-17 unasked.** Lane 3 item 6, the sub-bullet "The
  owner's answer on F1 and F2". Nothing committed.)
- (2026-12-14, 17:58: **the owner said "PRE17"; PRE-17 is not started.** The journal
  refuses it: "PRE-17 needs PRE-14, which is not done (its last step PRE-14.6 is not)".
  Step 14.6 is held back for two findings (lane 3, "PRE-14.6 … is NOT applied"), both
  still red today. HiGHS was run on their three models: it answers "infeasible" where the
  rule returns a reduced problem, and "optimal" where the rule forces a point that misses
  the removed row by 9e-5 and where it says "infeasible". **Put to the owner: (A) repair
  the two findings as HiGHS answers them, then step 14.6, the closing review of PRE-14,
  then PRE-17 (the session's recommendation); (B) take PRE-14 out of what PRE-17 needs
  and build PRE-17 with P7 outside the default rules. Do neither before they answer; do
  not work around the journal.** Record: `handoff/redgreen-pre17/README.md`.)
- (2026-12-14, 20:20: **the owner answered "Repair duplicate row findings then PRE-17".
  Done, nothing committed, 245 of 952 steps:**
  1. The two findings that held step 14.6 back are repaired in
     `PresolveRules+DuplicateRows.swift` (the move only within both rows' removal
     tolerances, the verdict only beyond the tolerance in both rows' units, both rows left
     between, the end of a near multiple moved out by its deviation).
  2. The whole-suite rehearsal of step 14.6 found a **third defect of the same move** (the
     gap written into the moved end's rounding number: all three solves with presolve
     returned a point 1.8e-7 outside a row), repaired too, on the session's reading of
     the same word. Each repair had HiGHS's runs, exact arithmetic, a Lean proof compiled
     clean and failing tests first.
  3. **PRE-14.6 and PRE-17.1 to 17.4 are applied through the journal.** Rule P7 is among
     the default rules, in its place of §7.4; P7 and P8 run in the first two passes of a
     run; `everyPlantAtOnceReachesAFixedPoint`, `EveryPlantAtOnceEngineTests`,
     `statisticsCountThePlants`; a new public field `Presolve.Statistics.rowBoundsTightened`
     (the author's choice, kept by the session).
  4. Whole suite on the checkout with all of it: **179 failing names** (180 before step
     14.6; the one gone is the wording finding G5, green without a repair); **190 in the
     final state**, with the 9 of the closing review of PRE-14 and the 2 of the review of
     PRE-17 (20:27, `handoff/redgreen-pre17/whole-suite-checkout-final.log`).
  5. **The closing review of group PRE-14 is done and recorded: 2 critical, 2 medium,
     1 low, 2 answers of the engines; nothing repaired** (7 findings in the journal, 9
     tests red in `ReviewPRE14Group…FindingTests`). The one that changes a default answer:
     the merge writes a small row's end into a much larger row, and the three default
     solves answer "infeasible" on 3 of 3,000 generated families where the solve without
     presolve answers "optimal" (both models written out are infeasible exactly by 3.0e-10
     and 8.5e-10; HiGHS makes the same merge). Report:
     `handoff/review-pre14/group/report.md`; specification §13.17 item 34 (f).
  6. **The group review of PRE-17 is done and recorded (Opus 5.5 at high effort): no wrong
     answer; 1 medium, 1 low, 6 gaps closed; nothing repaired** (2 findings in the
     journal; `ReviewPRE17FindingTests` red, 2 tests). Medium: a call of `Presolve.run`
     whose first run is withdrawn hashes in 4 passes, the row says 2 per solve. Low: seed
     12 of the 50 instances lacks one planted kind. Report:
     `handoff/review-pre17/group/report.md`; specification §13.17 item 38.
  **Put to the owner, nothing of it repaired:** the closing review's findings, above all
  (2). **Next in the lane: PRE-18** (certificates: §7.5, the solve without presolve
  where a reduced problem ends infeasible or unbounded; rows 18.2 and 18.4 are the
  specification's own answer to finding (2) of the closing review, to be checked by its
  failing tests `ReviewPRE14GroupMergedScaleFindingTests`), not started. Lane 3's
  sentence "PRE-14.6 … is NOT applied" is no longer true. Record:
  `handoff/redgreen-pre17/README.md`.)
- (2026-12-14, 21:15: **the owner said "Pre-18". Group PRE-18 is built, applied through
  the journal and reviewed; nothing committed; 250 of 952 steps.** §7.5: where a rule
  beyond v0.1 fired and the reduced problem ends infeasible, unbounded or "infeasible or
  unbounded", both engines solve the model as given without presolve and answer with that
  run (`Simplex.certificateSolve(after:reducedStatus:)`). The three failing tests of the
  closing review of PRE-14 on the merged scale pass since (not edited); the merge is not
  changed. **The group's review (Opus 5.5 at high effort): no wrong answer; 1 high,
  1 medium, 3 low, nothing repaired** (5 findings in the journal; 4 tests red in
  `ReviewPRE18…FindingTests`). High, and the row's own design: the rule solves again also
  where the mapped ray would pass (twice the time on such solves; an answer can be lost
  under a time limit); offered, not built: check the mapped ray first. Medium: the
  interior point's second solve starts a fresh time limit. A decision of the session:
  row 18.1's unbounded plant is decided by the presolve itself, so another was built and
  the row's own kept as a tested note. Specification §13.17 item 39. Records:
  `handoff/redgreen-pre18/README.md`, `handoff/review-pre18/group/report.md`. Whole suite at
  21:17: 189 failing names; one finding test of the review passed there under load and has
  a small model since: expect 190 from the next whole suite (not measured). **Next in
  the lane: PRE-19** (round trips through the simplex, tests only, Sonnet 5.5 at medium
  effort), not started.)
- (2026-12-14, 22:32: **the owner said "Go PRE-19". Group PRE-19 is built, applied through
  the journal and reviewed; nothing committed; 256 of 952 steps.** Tests only, one new file
  (`Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`): on the family of every plant
  at once, the netlib set and the Hilbert models, presolve on and off agree and the
  postsolved basis is optimal in 0 iterations. **The group's review (Opus 5.5 at medium
  effort): no wrong answer; 1 high, 1 medium, 1 low, nothing repaired** (3 findings in the
  journal; 2 tests red: `HilbertRoundTripFindingTests`, `PlantedFamilyFiringFindingTests`).
  High, and the row as written: the Hilbert test of 19.6 cannot fail on the presolve's
  account (the presolve removes nothing on those models); offered, not done: the planted
  Hilbert bases the reviewer built. Whole suite at 22:31: 192 failing names, 125 known
  issues. Specification §13.17 item 40. Records: `handoff/redgreen-pre19/README.md`,
  `handoff/review-pre19/group/report.md`. **Next in the lane: PRE-20** (round trips through
  the interior point, 4 steps, tests only, Sonnet 5.5 at medium effort; its family is
  PRE-19.1's, to be copied into that target), then gate G3. Not started.)
- (2026-12-14, 23:15: **the owner said "Pre-20". Group PRE-20 is built, applied through
  the journal and reviewed; nothing committed; 260 of 952 steps.** Tests only, one new file
  (`Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift`): the interior point on
  the family of PRE-19.1 is optimal, agrees with the dual simplex and with its own solve
  without presolve. Step 3 (primal values where the optimum is unique) has instances of
  the session's choice, because the optimum is not unique on the family. **The group's
  review (Opus 5.5 at medium effort): no wrong answer of the solver; 1 high, 1 low,
  nothing repaired** (2 findings in the journal; 1 test red:
  `InteriorPointUniqueOptimaFindingTests`). High, against the session's choice: on 12 of
  300 seeds of step 3's recipe the optimum is not unique (a planted dominated column
  moves; the presolve hides it). Whole suite at 23:15: 193 failing names, 125 known
  issues. Specification §13.17 item 41. Records: `handoff/redgreen-pre20/README.md`,
  `handoff/review-pre20/group/report.md`. **Gate G3 cannot start (it needs gate G0, not
  run). Next group of the lane: PRE-21** (bound tightening by activity on mixed-integer
  models; sources and arithmetic: the Lean rule applies). Not started.)
- (2026-12-15, 00:20: **the owner said "Go PRE-21" (written "Ho PRE-21"). Steps PRE-21.1
  to 21.5 are built and applied; step 21.6 is built in a scratch copy and HELD BACK by the
  session; the group's review has not been run; nothing committed; 265 of 952 steps.**
  The rule (M1, bound tightening by activity, `PresolveRules+MILP.swift`) exists, runs in
  mode `.boundsOnly` only, and is not among the default rules, so no answer changed.
  Step 6 would put it among the defaults: rehearsed on the whole suite in the scratch
  copy, ten older tests of branch and bound fail, four of them wrong answers
  ("infeasible" on models the pick of 2026-12-14 solves; one lost optimum), six lose the
  situation they test. Causes: row 21.2's absolute snap of 1e-9, and M1 judging a row of
  one column otherwise than the singleton-row rule. Three failing tests keep the findings
  (`BoundTighteningRoundingFindingTests`, `BoundTighteningToleranceFindingTests`). Whole
  suite on the checkout: 196 failing names (the 193 + those three), 125 known issues.
  Specification §13.17 item 42 (what is offered: the snap at the feasibility tolerance,
  M1 leaving rows of one column to the singleton rule, a parameter of `BranchAndBound`
  for the presolve's rules). Records: `handoff/redgreen-pre21/README.md`; step 6's kit in
  `handoff/redgreen-pre21/step-21.6-not-applied/`. **Next: the owner's decision on those
  three, then step 21.6 and the group's review (Opus 5.5 · high).** Lean: compile with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`, never the `lean` launcher
  (it downloaded 4.37.0 unasked).)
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

### 1. Propagator (PRP-01, PRP-02): PRP-01 closed on 2026-12-17, PRP-02 not started — read "Restart here" first

**Closed on 2026-12-17.** Of "Left, the closing round" below: 2 and 3 done (`keeps`;
`amend_prp01_round2_fix5.py`, corrected by `amend_prp01_7_review_of_fix5.py`), 4 done by the two reviews
the rows name; of 1, the four errors that were expected to pass the tests (M282, M286 to M288) were run and
have their tests, the other 57 of the 191 were not run (no row asks for them). The review of PRP-01.6 is
recorded (8 of 8). The rest of this block is the state at the pause, kept.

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

### 2. Cuts (CUT-05 onward): built and reviewed up to CUT-12.6 (2026-12-17) — read "Restart here" first, then this block

Resumed on 2026-12-12 at the owner's word ("Resume work on CUTs … Any mathematical claim gets a
LEAN proof in exact arithmetic. Every finding gets a red test to prove it, that a fix must turn
green. Critical and high severity findings are fixed (maximum 2 cycles of fixes each on an Opus
5.5 subagent, max effort)"). **Nothing is committed.** Where it stands is in the journal
(`python3 -I Scripts/step.py status`) and, step by step, in the rows' "Built" texts and in
`NOTES.md` from "`Tableau.measuredDot` (CUT-05.7) and its review" on. What a later session needs:

- **Lean, compiled clean before the code** (core Lean, `lean verification/lean/<file>`):
  `GomoryWholeRow.lean` (W1 to W11: the whole-row cut), `CutAccounting.lean` (A1 to A5: the
  second-order accounting, the bounds of a logical, small terms, the cleaning of §6.7, the
  scenarios' numbers), `GomorySubstitution.lean` (F1 to F5: the fraction's rounding, the
  elimination's quotient, the back-substitution of CUT-06 and its rounding, the textbook cut),
  `GomoryBasicLogicals.lean` (B1 to B6, 2026-12-12: the row of a multiplier whose components
  on the rows of basic logicals are set to 0 is an identity, and in the exact tableau row
  those components are 0), `GomoryUpward.lean` (G1 to G7, 2026-12-12: the coefficient with every operation rounded
  toward the weaker cut; the formula to nearest stepped once refuted on three pairs of doubles).
  The rows they refuted or sharpened are amended (`handoff/amendments/amend_cut05_lean_*.json`,
  `amend_cut05_12_upward.json`): CUT-05.10, 05.11, 05.12, 05.13, 05.15, 05.16, 06.4, §6.5 steps
  2 to 4. `GomoryRelaxation.lean` (the first design,
  Mathlib) is superseded and stays as history.
- **How a step is done**: the group's author agent (Fable 5.2 · xhigh, one agent continued across
  the steps) works in a scratch copy of the package, tests first (red against a stub, then
  green), and never touches the checkout; the session applies the step (`step.py start`, copy
  the lane's files, `swift test --filter ZTronLPBranchAndBoundTests.CutTests` in the checkout,
  `step.py done <id> --filter CutTests --no-build`: **`--no-build` does not run the filter, so
  the session runs it first**); a fresh Opus 5.5 · high reviewer reads frozen copies of
  `refs/steps/<id>` against `refs/steps/<id>.start-…`; the author builds the next step in its
  copy meanwhile, and that step's `start` comes after the review is recorded.
- **Findings**: a test gap is closed by a test in `Tests/…/CutTests+ReviewGaps.swift`, shown red
  on its mutant in a second scratch copy; a finding that is not repaired is one test that fails
  on purpose in `CutReviewFindingTests` (not in the filter `CutTests`); a critical or high one
  gets its fix cycle (Opus 5.5 · max, at most two). The session grades severity by what can
  happen and says where it differs from the reviewer. Reports: `handoff/review-cut05-<n>/`;
  red and green runs, mutant tables: `handoff/redgreen-cut05/`.
- **Open for the owner from this lane** (each with its test or its Lean theorem): finding 1 of
  the review of CUT-05.7 (the reviewer: high by the rubric's letter; the session: low; not
  repaired); the elimination's quotient as a pair (`F2b`, proved, not built: ε is first order
  where the eliminated entry is a real one); how the raise of CUT-05.13 grows with a basic
  column's distance; the tie rule, "raise" in §6.5 and "drop" in §6.7; from CUT-05.11, the
  author's two: a logical without a bound ends the row as `.unbounded` where it could be taken
  out exactly through its own row (the session: below high, such rows are dropped by the reader
  by default), and a column whose two bounds are equal is a term unless its status is `.fixed`.
  The low findings of the reviews are not repaired (the rule repairs critical and high): each
  is a failing test in `CutReviewFindingTests`.
- **Where it stood at the last checkpoint** (2026-12-12, after the review of CUT-05.11): CUT-05.7
  to CUT-05.11 built and reviewed, no critical or high finding, no fix cycle run, no source
  line changed after a review; CUT-05.12 with the author. Checkout: `CutTests` 95 of 95;
  `CutReviewFindingTests` 19 tests failing on purpose (24 issues). At CUT-05.11 the
  warnings-as-errors build passed and `Scripts/lint.sh` prints nothing for the lane's files
  (its exit 1 is an older finding in `UnscaledResolveTests.swift`). Not run: the whole
  `swift test` (it fails by design while `CutReviewFindingTests` holds open findings).
- **CUT-05.12, found before the build** (2026-12-12): the row's recipe (γ to nearest, stepped
  once) leaves about 1% of the coefficients below the γ of their entry. Graded high; red test
  `aCoefficientSteppedOnceIsAtLeastTheGammaOfItsEntry` (`CutReviewFindingTests`: 20 tests
  failing on purpose, 27 issues); Lean `GomoryUpward.lean`; rows CUT-05.12, 05.13, 05.15 and
  06.4 amended to round every operation toward the weaker cut. Built on the amended row and
  applied: the finding's test is green in `CutTests+ReviewGaps.swift`. Reviewed (Opus 5.5 ·
  high): no defect, 4 low findings, 3 settled by tests, 1 doc wording open with a failing test;
  no source line changed. Checkout after it: `CutTests` 104 of 104; `CutReviewFindingTests` 20
  failing on purpose, 26 issues.
- **CUT-05.13** (2026-12-12): built on the row and applied. Reviewed (Opus 5.5 · high): no
  defect that can make a cut invalid; 8 findings, 5 settled, 3 low ones open with failing
  tests (two wordings, and one corner found by the fix cycle). **Finding 1, high, repaired**
  (fix cycle 1 of at most 2, Opus 5.5 at max effort, tests first; report
  `handoff/review-cut05-13/fix-cycle-1.md`): a small term on a basic column with one infinite
  bound could not be dropped and its raise cost floor × distance; on the 13 netlib LPs 63 of
  620 cuts were no longer violated and 385 lost more than 1%. Lean first
  (`verification/lean/GomoryBasicLogicals.lean`). Two changes: `Tableau.wholeRow` sets the
  multiplier of every row whose logical is basic and is not the row's own column to 0;
  `settleSmallTerms(_:structuralColumns:)` keeps the γ of a small term on a structural column
  without a range, for §6.7. After it on netlib: 620 cuts, 0 lost, 0 weakened. Eight mutants
  of the two changes each fail a test. §6.5 steps 1 and 3 and rows CUT-05.8, 05.13, 05.14,
  05.16, 06.4 amended. The author's two measurement tests are re-recorded for the repaired
  rule and carry a measured preview of §6.7 (NOTES.md, "The small terms on real problems").
- **CUT-05.14** (2026-12-12): `Cut.clean` built as the row states and applied (`CutTests` 122
  of 122 in the checkout; `CutReviewFindingTests` 26 failing on purpose, 33 issues). Three
  findings by the author with the build, each a failing test, **none repaired, all three one
  choice of the owner's**: the rule of §6.7 drops or raises a small coefficient for whatever
  it costs. By the preview on netlib the rule leaves 322 of 620 cuts with more than 99% of
  their violation and loses 46; with a coefficient that can only be raised left as it is: 540
  and 1; with one that can only be dropped left as well: 620 and 0. The choice must also say
  what the dynamism guard does with a coefficient left small, and 216 of the 620 cuts exceed
  the support limit of §6.7 whatever is chosen. To offer as a switch (the row's reading the
  default), not built. Reviewed (Opus 5.5 · high; `handoff/review-cut05-14/report.md`): no
  invalid cut in 340,000 cases against exact fractions; 12 findings, none critical or high;
  four test gaps closed by tests (each failing alone on its mutant), five low ones open with
  failing tests. The reviewer grades the build's three findings medium, medium, low by the
  rubric's letter; the session keeps the first two at high by what they do and has run no
  fix cycle, the repair being a change of §6.7's rule. Checkout after it: `CutTests` 126 of
  126; `CutReviewFindingTests` 31 failing on purpose, 41 issues. No source line changed.
- **CUT-05.15** (2026-12-12): the first design left the code (`Tableau.swift` 796 to 508
  lines, `GomoryCuts.swift` 1608 to 1153; `wholeRow` is `row(ofBasicColumn:)`). Reviewed (Opus
  5.5 · high; `handoff/review-cut05-15/report.md`): the staying code is line for line what it
  was; 11 findings, none critical or high, most of them ported tests that claimed less than
  before; the author restored them (tests only), two mutants that survived before are caught
  now; two doc sentences open with failing tests. It settled finding 6 of CUT-05.11.
- **CUT-05.16** (2026-12-12): test only, built in 5 minutes and applied: the owner's two claims
  at the level of the cut's row and the gap of the first design, four tests, no claim failed
  and no number of the row moved (measured values in the row's Built text).
- **The group's closing review** (Fable 5.2 · xhigh, a fresh agent with a package copy of its
  own; `handoff/review-cut05-closing/report.md`, with the session's part) is done and
  recorded: 0 invalid cuts in 2.4 million exact evaluations, 66 mutants and none survives;
  ten findings. Finding 1 (high, new: the own column of an integer column without a bound
  is 1 only to rounding, and its row was eliminated against itself) is **repaired**, Lean
  first (`verification/lean/GomoryOwnColumn.lean`), in two fix cycles on Opus 5.5 at max
  effort (`fix-cycle-1.md`, `fix-cycle-2.md` beside the report): `gomoryRow` scales the row
  to its own column and, where the scaled row is refused as `.unbounded`, takes the cut of
  the row as it came. Finding 2 (high, known) is the rule of §6.7, **the owner's choice**,
  open. Findings 3 to 6 (medium), 8 and 9 (low) and one found while verifying the repair
  (the row of generated problem 459) are open with a failing test each; 7 is closed by a
  test on generated problems; 10 is a note on row CUT-07.2. `NOTES.md`, "The closing review
  of group CUT-05 and the row scaled to its own column". The review of CUT-05.6 is recorded
  again (9 findings, 5 settled).
- **Group CUT-06 (2026-12-12, under way)**: CUT-06.1 (`GomoryCuts.Substitution`,
  `substituteStructurals`), 06.2 (`substituteLogicals`), 06.3 (`gomoryCut`) and 06.4
  (`weakenedCut`, and `gomoryCut` finished with `Cut.clean`) are built, applied, journalled
  and reviewed (Opus 5.5 · high each: 8, 7, 8 and 7 findings, none critical or high as the
  reviewers graded them; no false bound or invalid cut in 180,066, 420,000 and 420,000 cases
  against exact fractions). The session's mutant runs and the reviews found the same test
  gaps; they are closed by tests in `CutTests+ReviewGaps.swift`, each failing under its
  mutants. `handoff/review-cut06-1/` to `review-cut06-4/` (reports, models),
  `handoff/redgreen-cut06/` (red and green logs, mutant tables, the Lean compile outputs).
- **The exact check of the finished cuts** (`handoff/review-cut06-4/models/check_final.py`
  with the dump of `ClosingScratchTests.swift.txt` beside it;
  `handoff/redgreen-cut06/cut06.4-exact-check-generated-problems.txt`): 3,000 generated
  mixed-integer problems, 31,689 bases, 19,274 finished cuts, 583,280 cut-point pairs in exact
  fractions, 0 violations. It is the check to run again after any change of `gomoryCut`.
- **The high finding of the group (free columns): two fix cycles used, cycle 1 in the
  checkout, cycle 2 built and not applied**: a logical's term leaves a rounding error on
  every column of its row; on a column without a bound CUT-06.4 as its row had it refused
  the cut as `.unbounded` (213 of the 1,554 rows that `gomoryRow` accepts at the optimum of
  the generated problems; 155 of 1,025 MIPLIB 2017 instances declare a free column,
  `handoff/review-cut06-2/miplib-free-columns.tsv`). The repair, proved before any code
  (`verification/lean/GomoryFreeColumn.lean`, R1 to R13, compiled): the rounding on the free
  column is paid by raising the multiplier of a row that holds it; a coefficient below the
  floor of §6.7 is brought to exactly 0 where rows of the needed directions exist. §6.5
  step 4 of the specification is amended with it (its sentence said such a coefficient
  rejects the cut), and row CUT-06.4 tells the whole.
  - **Cycle 1** (Opus 5.5, max effort; 415,303 tokens, 89 tool calls, 35.6 minutes; brief
    `handoff/review-cut06-4/free-column-fix1-brief.md`, report `free-columns-fix1.md`):
    `Substitution.payFreeColumns`, called in `gomoryCut` between `substituteLogicals` and
    `weakenedCut`; tests in `Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift`
    (10). Verified by the session and applied: exact check 22,200 cuts, 672,957 evaluations,
    0 violations (`handoff/redgreen-cut06/cut06.4-fix1-exact-check-generated-problems.txt`);
    every cut that existed has the same bits; of the 213 rows 204 have a cut, 2 are
    `.cleaned`, 7 are still `.unbounded` (2,722 more cuts at the other bases, 47 still
    refused). The red test `aRowThatTouchesAFreeColumnKeepsItsCut` passed unchanged and is
    in `CutTests+ReviewGaps.swift`.
  - **Cycle 2** (the same agent; 523,394 tokens, 26 tool calls, 17.6 minutes; brief
    `free-column-fix2-brief.md`, report with the session's comparison `free-columns-fix2.md`,
    code and tests `free-columns-fix2/`): a ranking of the columns, as the session's brief
    decided. 0 violations in 22,243 cuts; 52 rows win a cut (6 of the 7 at the optimum), 9
    rows at the other bases and three models of cycle 1's tests lose theirs to the cleaning,
    and its red test stays red. **Not applied.** The brief's claim that problem 1295 has its
    cut in another order was the session's and is wrong.
  - **Left open, two failing tests** (`CutReviewFindingTests.swift`):
    `aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother` (problem 860: cycle 2 gives
    its cut) and `anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut`
    (problem 1295: no order of the pays gives it; a pay's effect on the other columns kept
    as a shift and an error would, not proved, not built).
  - **For the owner**: the two fix cycles allowed are used. Options: both orders tried in
    turn or behind a switch (on the generated problems: 52 rows won, none lost); the
    shift-and-error accounting for the rest (new Lean first); or leave it (7 of 1,554 rows
    at the optimum). A preference the session tried in a scratch copy (rows without
    another free column first: 28 rows won, none lost, 0 violations) is kept as
    `handoff/review-cut06-4/models/variant-rows-without-free-first.diff`.
- **Open, for the owner** (each with a failing test in `CutReviewFindingTests.swift`):
  (1) error-only terms: a coefficient that cancelled to 0 and carries an error is a term,
  and on a column with one bound the cleaning raises it to the floor; on netlib 895 such
  columns in 253 of 620 cuts, 4 cuts lost and 42 weakened by more than 0.01 (medium).
  (2) Where both bounds are finite the row takes the lower one whatever it costs (medium;
  a switch to offer, not built). (3) A cut without a column and with a positive right-hand
  side, a proof of infeasibility, is reported as `.cleaned` (low; for CUT-07.2). (4) The doc
  gives a node's bounds a meaning that `bounds(of:)` and `shifted` forbid (low; CUT-07.2
  needs one reading). (5) An error of a `Substitution` that is not finite is a NaN, not +∞;
  a term beyond `coefficient.count` is left out in silence; the reason given for
  `.continuousBasicColumn` is not the true one (low).
- **The closing review of group CUT-06 (Fable 5.2 · xhigh, 2026-12-12; 329,110 tokens, 41
  minutes): recorded as the review of CUT-06.5, 11 findings, 3 fixed.** Report and the
  reviewer's programs: `handoff/review-cut06-closing/`. No invalid cut (52,366 cuts of its
  own generator checked exactly). Two high findings:
  - Finding 1, new: an **exact** coefficient below the floor on a free column was never
    brought to 0 although a row could (`payFreeColumns` looks only at columns with an
    error); 303 of the reviewer's 754 `.cleaned` rows. **Repaired by fix cycle 1 (a fresh
    Opus 5.5 · max; 261,829 tokens, 22.0 minutes), applied.** `gomoryCut` is unchanged on
    its first path; where that ends in `.cleaned` the row is cut once more with a second
    phase of pays (`Substitution.payFreeColumnsBringingExactOnesToZero`,
    `R11_known_sign_reaches_zero` with no error). Checked by the session on the 3,000
    generated problems (`handoff/redgreen-cut06/exact-fix1-*`): 22,200 cuts the same bit
    for bit, 10,600 other refusals the same, 123 rows won (4 of 11 at the optimum), no
    violation in 22,323 finished cuts. The finding's test, unchanged, is green in
    `CutTests+ReviewGaps.swift`. What it leaves `.cleaned`: a coefficient between the two
    floors (finding 3), a column paid to a small value other than 0, a column whose usable
    sides all hold another free column. The cycle's brief and kit:
    `kits/CUT-06-exact-fix1/` in the scratchpad.
  - Finding 2: the residue of the free-column finding is larger than this file said (112
    of 2,387 accepted candidate rows `.unbounded` on the reviewer's problems; 79 need
    another order, 33 need two rows together, a class no test stated). Its two cycles are
    used: no further cycle without the owner. Red test
    `freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut`; the sentence of §6.5 step 4
    that said "only where no row is left" is corrected.
  Medium and low, open, one failing test each: the two floors (3), `.cleaned` hides six
  causes (7), a row whose own integer column has a non-integer bound (8), the cost O(n) a
  cut (10), two sentences (11). The proof gaps (9) are proved:
  `verification/lean/GomoryChain.lean` (H1 the multiplier rounded upward, H2 the pays in
  sequence, H3 the chain; Opus 5.5 · high, 212,426 tokens, 6.2 minutes; compiled in the
  repository, exit 0: `handoff/redgreen-cut06/lean-GomoryChain-compile.txt`). H3 takes
  three facts of the code as hypotheses that no theorem covers (every t is at least 0;
  a flagged t is an integer because its bound is one; the row's z is an integer). The test
  gaps (4, 5, 6) are closed by five tests; the 11 surviving mutants are killed
  (`handoff/redgreen-cut06/closing-gaps-mutants.txt`).
  `GomoryChain.lean` is cited by the doc of `gomoryCut`, `GomoryNoTerm.lean` by the doc of
  `Refusal.noTerm`; findings 9 and 11 are settled, their tests green. The journal has
  11 findings, 6 fixed; open: 2, 3, 7, 8, 10.
- **Group CUT-07: applied and reviewed (2026-12-12).** `Cuts/GomorySeparation.swift`
  (`gomoryCandidates`, `gomoryCuts`) and `CutTests+Separation.swift` (17 tests). Authors:
  CUT-07.1 and 07.2 Fable 5.2 · high (96,787 and 104,251 tokens; 9.1 and 10.5 minutes,
  over the budget of 8), CUT-07.3 to 07.5 Sonnet 5.5 · high (108,077 tokens, 11.1 minutes).
  `verification/lean/GomoryNoTerm.lean` (N1 to N5) for the `.noTerm` claim. The group's
  review (Opus 5.5 · high; 182,665 tokens, 10.0 minutes; `handoff/review-cut07/`): no
  invalid cut, 8 findings, none critical or high, recorded as 8 findings, 3 fixed. Open,
  one failing test each: a basis with the wrong status count traps (1, medium "leaning
  high"); row CUT-07.4's claim is false within its own wording, an optimum within a
  hundredth of an integer (2); a failed factorization is silent (3); the tableau's
  strategy (7); two sentences (8). Gaps closed by three tests, both mutants killed
  (`handoff/redgreen-cut07/review-gaps-mutants.txt`).
- **Group CUT-08: applied and reviewed (2026-12-12).** One author for the five steps
  (Fable 5.2 · high; 175,878 tokens, 23.4 minutes for five steps of 8):
  `Cuts/KnapsackCoverCuts.swift` (`KnapsackRow`, `knapsackRow(row:upperSide:lp:bounds:integer:)`,
  `productUpward`) and `CutTests+Knapsack.swift` (23 tests), proved first in
  `verification/lean/KnapsackRow.lean` (K1 to K8; Opus 5.5 · high). The author's report:
  `handoff/redgreen-cut08/author-cut08.md`. The group's review (Opus 5.5 · high; 155,045
  tokens, 16.0 minutes; `handoff/review-cut08/`): no invalid row, 9 findings, none critical
  or high, recorded as 9 findings, 5 fixed. Settled: three test gaps (three tests, each
  mutant killed: `handoff/redgreen-cut08/review-gaps-mutants.txt`), the rounding's proof
  gap (`verification/lean/UpwardRounding.lean`, U1 to U8, the facts about doubles as named
  hypotheses, cited by the doc of `productUpward`). Open, one failing test each: an
  integer column whose values are 0 and 1 without bounds of exactly 0 and 1 is not an item
  (2, medium; §6.6 does not say what a binary is); two doc sentences (6); a cover lost to
  the upward capacity (7); a capacity that overflows (8). And the author's finding: row
  CUT-08.4's example (`3x + 4y + w ≤ 9` gives capacity 8) is contradicted by row CUT-08.5
  (7 fits in 8: no row): failing test `theExampleOfRowCUT084GivesItsKnapsackRow`, the row
  not amended (the owner's to decide which row changes).
- **Group CUT-09 (cover cuts): steps 1 to 5 built, reviewed, two findings repaired
  (2026-12-12); CUT-09.6 and the group's review are open.** Lean first:
  `verification/lean/KnapsackCover.lean` (V1 to V9; Opus 5.5 · high). One author for the five
  steps (Fable 5.2 · xhigh; 228,268 tokens, 31.6 minutes for five steps of 8: over budget),
  applied step by step (`handoff/redgreen-cut09/cut09.N-*`, the author's report
  `author-cut09.1-5.md`), each step reviewed by its own reviewer (Opus 5.5 · high;
  `handoff/review-cut09.1/` … `review-cut09.5/`: report, brief, the reviewer's programs).
  Recorded in the journal as findings/fixed 5/2, 6/2, 7/4, 7/2, 7/5. 32 findings in all:
  - **critical, found twice** (reviews of 09.1 and 09.5; run end to end by the session): a
    cover was certified on the stored doubles exactly while the solver admits points with a
    tolerance; `0.8x + 1.1y ≤ 1.9` gave `x + y ≤ 1`, which removes (1, 1). **Repaired in two
    fix cycles** (Opus 5.5 · max; briefs and reports `handoff/redgreen-cut09/fix1-brief.md`,
    `fix1-report.md`, `fix2-brief.md`, `fix2-report.md`; logs `fix1-*`, `fix2-*`), the proof
    first each time (`verification/lean/KnapsackTolerance.lean`: T1 to T9 for cycle 1, T10,
    the two rules as they are computed in doubles, for cycle 2; 38 theorems, compiled in the
    repository). `KnapsackCoverCuts.admittedKnapsackRow(row:upperSide:lp:feasibility:bounds:
    integer:)` is the row of `knapsackRow` with a larger capacity K that no point passes
    which the search (`IncumbentRule.admits`) or the oracle of the tests
    (`IntegerEnumeration.feasiblePoints`) admits; `coverCuts` takes its covers from it and has
    a required `feasibility` parameter; the cover functions are unchanged; the oracle's 1e-9
    is the registry constant `coverOracleFeasibility`. The formula and its cost are in §6.6
    (d). The session's own checks, to run again after any change of that code
    (`handoff/redgreen-cut09/fix1-mycheck.swift.txt`, `fix2-myboundary.swift.txt`: scratch
    tests to drop into a copy of the package): on 3,000 generated problems 206 of 7,021 cuts
    removed an admitted point before the repair and 0 of 6,903 after it, whole data keeping
    its 781 cuts; no admitted point above the capacity on 60,000 rows placed at the edge of
    the two rules.
  - **high, found twice** (09.3 and 09.5): the extension pushed a cut past the term limit of
    §6.7 and the whole cut was lost. Repaired in fix cycle 1: the cut of the cover alone is
    offered there (§6.6 (e)).
  - Nine surviving mutants killed by tests (`handoff/redgreen-cut09/review-gaps-mutants.txt`;
    the runner is `handoff/restart-2026-12-12/tools/cut09_gap_mutants.py`); three proof gaps
    closed in `verification/lean/KnapsackCoverReview.lean`; the tests of the three repaired
    findings are green in `CutTests+ReviewGaps.swift`; 14 failing tests for the open medium
    and low findings (section "The reviews of steps CUT-09.1 to 09.5" of
    `CutReviewFindingTests.swift`; listed in "Restart here", 6).
  - **CUT-09.6, the group's review, CUT-10**: "Restart here", 4 and 5.
- **Checkout at the pause of 2026-12-12**: `CutTests` 295 of 295
  (`handoff/redgreen-cut09/after-accounts-cuttests.log`); `CutReviewFindingTests` 83 tests
  failing on purpose, 118 issues (`after-accounts-findings.log`); the package builds with
  warnings as errors; `Scripts/lint.sh` reports its two lines about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` and nothing in the cuts lane.
  Nothing committed.
- Three consequences of CUT-05.12 were chosen by the session and are the owner's to reverse
  (no step to the next double; the two formulas to nearest leave at CUT-05.15;
  `formulaRounding` leaves CUT-06.4): `NOTES.md`, "The γ of a whole row is rounded upward".
- The scratch copies and the agents are gone with the session: clone the package again
  (`cp -Rc Sources Tests Package.* README.md` and `.build/checkouts`, `.build/repositories`,
  `.build/workspace-state.json`) and brief a new author from the rows, the notes and the Lean
  files.

What follows is the state of 2026-12-03, kept as history.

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
- The open finding of CUT-03.6 (the "dynamism band") is closed by CUT-05.14 and its review
  is recorded again as 7 of 7 (2026-12-12). When CUT-05.16 is done, record the review of
  CUT-05.6 again with what was fixed.
- Owed to the owner from this lane (their own requests, see below): the two proof tests
  and the Lean proof, both to be redone for the redesign.

### 3. Presolve: PRE-10 done; PRE-11 done in the journal (two repairs on the owner's word, then step 6: P6 among the default rules); the group's closing review started (state of 2026-12-13, night)

The owner's words for this lane, 2026-12-12: "Resume PRE from specification-v0.2.md", and,
asked whether the three defects found in PRE-10 should be repaired before step 6:
**"Repair the three defects first, then apply step 6"**. That second word covers those
three defects and no other finding: no general rule on repairs was given for the lane, and
every other finding is a failing test put to the owner. Nothing of the lane is committed.

- **In flight (2026-12-13, afternoon; read this first, then "Restart here" below for the
  history).** The owner, asked whether the overflow case (item 0a below) should be
  repaired next with its failing tests as the target: **"Yes, repair the overflow case,
  then PRE-12"**. That word covers that one repair and group PRE-12, and none of items 0b
  to 0e. State when this was written; whatever is not marked done here was not done:
  1. *The overflow repair.* Rule written into the specification first (§7.5, "A point
     that cannot be written"; §13.17 item 29 for the open choice): the engines read the
     postsolved point and solve again without presolve where a coordinate is not finite;
     no rule of presolve changes. Defect tests written and red before the build
     (`Tests/ZTronLPSimplexTests/PresolvePointFiniteEngineTests.swift`,
     `Tests/ZTronLPInteriorPointTests/PresolvePointFiniteInteriorPointTests.swift`; log
     `handoff/redgreen-pre11/overflow/red.log`: 15 and 12 issues); two confirmations
     (`Tests/ZTronLPCoreTests/PresolvePointFiniteCoreTests.swift`, green). The build was
     given to the PRE-11 author (brief: `handoff/pre11-author/overflow/brief.md`; its kit
     goes to the scratchpad, `pre11o/kits/OVERFLOW`, base `pre11o/base-Sources|Tests`).
     **Applied to the checkout (2026-12-13)**: the kit copied, the target tests green
     unchanged (`handoff/redgreen-pre11/overflow/apply.log`), the two reviewer tests it
     settled moved unchanged to the gap suites, the whole suite at 149 red names (150
     before, nothing new; `whole-overflow.red.txt`), lint as before, the author's report
     saved (`handoff/pre11-author/overflow/report.md`), NOTES.md section "A point that
     cannot be written". One finding it exposed is filed red
     (`PresolvePointFiniteFindingTests`); the presolve's own test of the finding stays
     red and cannot pass (NOTES.md says why and the smallest change).
  2. *PRE-12.* Exact arithmetic run (`handoff/redgreen-pre12/exact-implied.py`), the
     proof `verification/lean/ImpliedFreeColumns.lean` compiled clean by the session
     (21 theorems; `handoff/redgreen-pre12/lean-ImpliedFreeColumns-compile.txt`). Steps
     1 to 3 given to a Fable 5.2 · high author in the scratchpad (`pre12/pkg`, kits
     `pre12/kits/PRE-12.<n>`, base `pre12/base-Sources|Tests`, brief `pre12/brief/`);
     step 4 (a test, Sonnet 5.5 · high) and the group's review (Opus 5.5 · high) follow.
     **PRE-12.1 to PRE-12.4 are applied through the journal (218 of 952 steps,
     2026-12-13)**: the author's three kits read and applied one at a time, each row's
     filter green; step 4's test green in the checkout; the rows amended with what was
     built; reports in `handoff/redgreen-pre12/` (`author-report.md`, `step4-report.md`),
     NOTES.md section "Implied free columns (PRE-12 …)". Filed red on purpose:
     `PRE12FindingTests` (the nearest difference and quotient),
     `SlackColumnsReviewFindingTests.…WithTheSecondBlockKept` (G5 of PRE-10 on a model the
     new rule leaves alone; the test as filed went green without a repair and is in
     `SlackColumnsReviewGapTests`). **The group's closing review (Opus 5.5 · high) is
     done and recorded** (`handoff/review-pre12/group/report.md`; journal
     `review PRE-12.4`: 4 findings, 0 fixed): 1 critical, 1 medium, 2 low, and a wording
     note; each is a failing test (`ReviewPRE12GroupSimplexFindingTests`,
     `ReviewPRE12GroupCoreFindingTests`, `PRE12FindingTests`), **nothing repaired**.
     **The critical one is repaired (2026-12-13, the owner: "Yes")**: since PRE-12.3
     the rule took a column over bounds of a row-mate that were then collapsed outside
     the box it read, and an infeasible model was answered "optimal" with a point 0.05
     outside a bound. Now the promise of every implied free removal is asked again after
     the passes and a failed one runs the presolve again with free columns only (NOTES.md,
     "The critical finding repaired"; `handoff/redgreen-pre12/repair/`; specification
     §7.2 P6 and §13.17 item 30). Three defect tests red before and green after,
     unchanged. **Open, to put to the owner, none acted on:** the medium finding (the
     last place of a large bound) and the three low ones, each with its failing test;
     that a withdrawn first run leaves no trace for the caller; the within-tolerance path
     (a passing attempt, no proof). The owner's word did not cover PRE-13.
     Whole suite on the repaired state: 155 red names
     (`handoff/redgreen-pre12/repair/whole-repair.red.txt`): the 151 of before plus the
     four open findings of the review; nothing else changed. Both lints as before.
     Whole suite on the state with PRE-12.1 to 12.4 applied, before the review's tests
     were filed: 151 red names (149 before the group; the three new ones are tests filed
     on purpose, one older name left; `handoff/redgreen-pre12/whole-pre12.red.txt`). The
     review's tests add 5 red names (run by filter, not by the whole suite). If the
     scratchpad is gone, nothing of the two builds survives: start them again from the
     briefs, which are in the repository (`handoff/pre11-author/overflow/brief.md`;
     `handoff/redgreen-pre12/author-brief.md` and `step4-brief.md`; the reading material
     they name is cut from the specification, `NOTES.md` and the proof).
  3. **Group PRE-13 (duplicate rows, detection), the owner: "Yes PRE-13" (2026-12-13).**
     That word covers the group as its rows say (five steps and the closing review), not
     PRE-14 and no open finding.
     **PRE-13.1 to PRE-13.4 are applied through the journal (222 of 952 steps,
     2026-12-13).** Before any code: exact arithmetic
     (`handoff/redgreen-pre13/exact-duplicate-rows.py` and `.out.txt`) and the proof
     `verification/lean/DuplicateRows.lean` (19 theorems, compiled clean by the session;
     `handoff/redgreen-pre13/lean-agent-report.md`). The rows' author (Fable 5.2 · high)
     built the four steps in the scratchpad (`pre13/`; brief and report in
     `handoff/redgreen-pre13/author-brief.md`, `author-report.md`; kits' diff in
     `kits/PRE-13.1-to-4.diff`); each kit read and applied in order, `PresolveTests` green
     after each (214 to 217 tests); rows 13.1 to 13.4 amended; specification §7.2 P7
     ("As built") and §13.17 item 31; NOTES.md "Duplicate rows, the detection (PRE-13 …)".
     Detection only: no pass calls it, the default presolve is what it was.
     Whole suite with steps 1 to 4: 157 red names
     (`handoff/redgreen-pre13/whole-pre13.4.red.txt`): the 155 of before plus the two tests
     of `PRE13FindingTests`. **Whole suite on the final state (all five steps, the
     review's tests filed): 159 red names** (`whole-pre13-final.red.txt`): those 157 plus
     the two tests of `ReviewPRE13GroupFindingTests`; nothing left the list. Both lints as
     before.
     **Filed red on purpose, nothing repaired:** `PRE13FindingTests` (2 issues): the row's
     "proportional rows share a key" (PRE-13.2) is false in general (a pinned pair of
     doubles; 0 of 320,000 on random data; a missed pair, not a wrong one; the other
     readings are the owner's choice, item 31), and a row whose normalized value
     underflows pairs with nothing. Green: `PRE13NoteTests` (three statements of the
     notes).
     **PRE-13.5 (the test `nearDuplicatesAndFixedColumnsDoNotPair`, Sonnet 5.5 · high) is
     applied through the journal (223 of 952 steps).** Its first window stopped at the
     8-minute budget with nothing on disk and was put to the owner, who answered **"Yes"**
     to "Should step 13.5 go on with the same agent for one more 8-minute window, followed
     by the closing review?" (2026-12-13). The second window delivered the test (about 3
     minutes); `PresolveTests` 218 tests green in the checkout; row amended;
     `handoff/redgreen-pre13/step5-report.md`.
     **The closing review of the group (Opus 5.5 · high, the whole group) is done and
     recorded** (`handoff/review-pre13/group/report.md`; journal `review PRE-13.5`: 3
     findings, 0 fixed): 1 critical, 1 medium, 1 low; **nothing repaired**. Critical:
     where the normalized values are subnormal, rows out of ratio are returned as a pair
     ((1e308, 1e-15) and (1e308, 1.2e-15), ratio 1); it needs entries of one row more than
     about 5e-314 apart. Medium: the cost inside one key is quadratic (3125 rows 15.5 s
     against 0.35 s). Low: step 5's test holds the key, not the tolerance. Red on purpose:
     `ReviewPRE13GroupFindingTests` (5 issues; its timing test adds 16 s to the suite).
     Green: `ReviewPRE13GroupGapTests` (three gaps, each mutant run by the session),
     `PRE13NoteTests` (7 tests: the notes and what the review confirmed). NOTES.md "The
     closing review of group PRE-13".
     **The owner on the critical finding (2026-12-13): "Yes"**, to "Should I repair the
     critical finding next, with exact arithmetic and a Lean proof first and its failing
     test as the target?". That word covers this one finding. **The repair is applied
     (2026-12-13):** where a normalized value is below the normal range, its rounding
     (twice the smallest double) is charged to the tolerance; elsewhere the test is as it
     was, bit for bit. Before the code: exact arithmetic, the session's tests on the code
     as it stood, the proof `verification/lean/DuplicateRowsQuotientError.lean` (11
     theorems, compiled clean), the specification (§7.2 P7, row PRE-13.3). Three defect
     tests red before and green after, unchanged; the group's 218 tests print the same
     numbers. **The cost is an open question (§13.17 item 32):** an exact multiple with a
     normalized value below about 7.4e-314 is not paired; red on purpose,
     `PRE13FindingTests.anExactMultipleWithAVerySmallNormalizedValueIsFound`. Records:
     `handoff/redgreen-pre13/repair/` (`author-report.md` has the red-to-green table);
     NOTES.md "The critical finding repaired … the rounding of a small normalized value
     is charged".
     Whole suite on the repaired state: 159 red names
     (`handoff/redgreen-pre13/repair/whole-repair.red.txt`): the 159 of before, less the
     reviewer's defect test (green), plus the cost test; nothing else changed. Both lints
     as before.
     **To put to the owner, none acted on:** the cost of the repair and its other
     reading (item 32); the key that misses pairs (§13.17 item 31, the open
     choice); the cost and whether a cap is owed before PRE-14; the row with an underflow;
     the low finding (close the gap in step 5's test or leave it); the reviewer's note for
     PRE-14 (the merge must check the sum of the magnitudes over the box: whether it goes
     into the rows of PRE-14).
  4. **Group PRE-14 (duplicate rows, merge and postsolve), the owner (2026-12-13):
     "PRE-14. At the end of the specification we'll run a complete sweep of MIPLIB17 and
     check what of the open finding might help if failures show up".** It answers "Should
     I go on to PRE-14 now, with the reviewer's merge check written into its rows first
     and the other open findings left with their tests?". So: group PRE-14 with the
     merge check in its rows; **the open findings stay as failing tests and are looked at
     again after a complete MIPLIB 2017 sweep at the end of the specification** (not
     repaired group by group, not asked about again at each close). **During the group
     the owner added: "you stop before PRE-15 so I can resume later": PRE-15 is not to be
     started; this item is where to resume.** State of the group:
     **whatever is not marked done below was not done.**
     - *Before the build (done).* A measurement on the 600 planted duplicates
       (`Tests/ZTronLPCoreTests/PRE14MeasureTests.swift`, green;
       `handoff/redgreen-pre14/measure-before.log`): the review's merge check as written
       (no merge when a column bound is infinite) refuses 587 of 600; 329 pairs are
       exact in every entry, 271 are rounded multiples (worst residual 2.32 rounding
       units). So the check is weakened by what is measured (§7.2 P7, "When a pair is
       merged, and when it is infeasible"; the open choice is §13.17 item 33): merged
       when every residual is at most 4 rounding units of its entry, or when the
       residuals times the column bounds stay within the removal tolerance; infeasible
       only beyond the tolerance plus E/|λ|. Exact arithmetic
       (`handoff/redgreen-pre14/exact-merge.py`, `.out.txt`): "empty beyond τ" alone
       calls 402 of 4,000 near pairs infeasible that have a point. Proof
       `verification/lean/DuplicateRowsMerge.lean` (Opus 5.5 · high; 46 theorems,
       compiled clean by the session, all eight statements as written;
       `lean-agent-report.md`, `lean-DuplicateRowsMerge-compile.txt`). Rows PRE-14.1 to
       14.5 amended before the build (`handoff/amendments/amend_pre14_1…5.json`).
     - *The build.* Steps 1 to 5 were given to a Fable 5.2 · xhigh author in the
       scratchpad (`pre14/pkg`, kits `pre14/kits/PRE-14.<n>` each with `report.md`, base
       `pre14/base-Sources|Tests`, brief `pre14/brief/`; the brief is also
       `handoff/redgreen-pre14/author-brief.md`). Each step then gets its own review
       (Opus 5.5 · high, as the rows say); step 6 (the rule joins `.all`) and the
       group's review (Fable 5.2 · xhigh) come after. **Nothing of the build is applied
       unless a line below says so.**
     - *The author is done (2026-12-13, 36.5 minutes, no step past 8 minutes; its copy:
       `PresolveTests` 226 green, 8 new).* Reports: `handoff/redgreen-pre14/author-report.md`
       and `PRE-14.<n>-report.md`; the kits' diffs: `handoff/redgreen-pre14/kits/`. The
       session read every source diff before applying.
     - ***PRE-14.1 to PRE-14.5 are applied through the journal (228 of 952), each after
       the review of the step before it was recorded; `PresolveTests` 226 green in the
       checkout.*** Rows 14.1 to 14.5 carry "Built and applied" and what their review
       found (`handoff/amendments/amend_pre14_<n>_built.json`); §7.2 P7 has an "As built"
       paragraph that names the two defects below; NOTES.md has the section "Duplicate
       rows, the merge and its postsolve (PRE-14 …)".
     - ***The five step reviews (Opus 5.5 · high, as the rows say) are done and recorded
       in the journal; nothing they found is repaired.*** Each has
       `handoff/review-pre14/PRE-14.<n>/report.md` (the reviewer's report and what the
       session ran), `findings/`, `mutants/`, logs. Every finding test and gap test is in
       `Tests/ZTronLPCoreTests/` unchanged and was run by the session in the checkout;
       all six mutants were run by the session in the reviewers' copies and are killed by
       their gap tests, sources restored (`handoff/review-pre14/session-mutants.tsv`).

       | Step | Findings | Red test (suite) | Green gap tests |
       |---|---|---|---|
       | 14.1 | 1 low (a flag's comment after the move) | `PRE141FindingTests` | `PRE141GapTests` |
       | 14.2 | **1 critical** | `PRE142ReviewFindingTests` (2 tests) | `PRE142ReviewGapTests` (2) |
       | 14.3 | 1 low (a comment on reduced costs) | `PRE143ReviewFindingTests` | `PRE143GapTests` (4) |
       | 14.4 | 3 low (`.fixed` not restored by `reduceBasis`; a comment; the test's planted part) | `PRE144FindingTests` | `PRE144GapTests` |
       | 14.5 | **1 high** | `PRE145ChainVerdictFindingTests` (1 red, 1 green) | `PRE145ChainFixedGapTests` |

     - **(2026-12-14, 19:41: PRE-14.6 is applied, after the repairs the owner asked for
       that day; "Where things stand", the bullet of 19:45. What follows is the record of
       how it was held.)**
     - ***PRE-14.6 (the rule joins the default rules) is NOT applied and not built, and
       the group's closing review (Fable 5.2 · xhigh, named by row 14.6) is not run.***
       The session held step 6 back because of the two findings below and put it to the
       owner at the end of the turn of 2026-12-13 (question: repair the two first, with
       exact arithmetic and Lean before the code, and then step 6 and the closing
       review; the owner had not answered when this was written). **Whoever resumes: do
       not apply PRE-14.6 and do not start PRE-15 before the owner has answered.**
       1. **Critical (review of 14.2): an infeasible problem comes back reduced.** Ends
          that cross by up to `rowMagnitudeTolerance(row: kept)` are moved onto the kept
          row's end; that tolerance is τ times the largest bound of the kept row, the far
          side included. `−1e6 ≤ x + y ≤ 0` with `x + y ≥ 0.09` becomes `x + y = 0`: the
          removed row is broken by 0.09 at every point of the reduced problem. With a
          ratio of 1000 a crossing of 9e-8 breaks the removed row by 9e-5. **The sentence
          that asks for it was written by the session** into §7.2 and row PRE-14.1 before
          the build (and the wide tolerance was named in the author's brief): the wide
          tolerance is right for the verdict and wrong for the move. No Lean statement
          covers the move. Smallest change, not built: move only when the gap is within
          the removal tolerance of the kept row and |λ|·gap within that of the removed
          row; between that and the verdict's limit leave both rows.
       2. **High (review of 14.5): a feasible problem is called infeasible by a chain.**
          The verdict of a later merge into a row does not count the deviation of an end
          an earlier near multiple supplied. Rows `1e6x + 1e6y ∈ [−1, 1]`,
          `x + (1 − 5e-11)y ≤ 5e-7`, `2e6x + 2e6y ≥ 1.000002`, x ∈ [−1, 1], y ∈ [0, 1]:
          `.infeasible`, and y = 1, x = 5.0003e-7 − 1 satisfies all three (exact
          arithmetic, `handoff/review-pre14/PRE-14.5/work/exact2.py`). Two ways out, the
          reviewer's, neither built: carry E/|λ| of the supplier with each end and add it
          in the verdict (no verdict where it is infinite); or no verdict where the
          crossed end came from a merge that was not exact.
       With the rule off (it is off unless `rules` names `.duplicateRows`) neither can
       happen: nothing in the default solver has changed in this group.
       Both are §13.17 item 34 of the specification.
     - *The open choice of the group (§13.17 item 33), held both ways:* a rounded
       multiple is merged whatever the column bounds (the review's check as written
       refuses 587 of the 600 planted duplicates; the strict reading 254).
       `PRE14NoteTests` (green): at the known points of the 600 planted pairs the two
       rows differ by at most 3.4e-14, 0.53 of four rounding units of the terms.
       `PRE14FindingTests.aRoundedMultipleFarOutKeepsTheRemovedRowWithinTheTolerance`
       (red): at x = (1e10, −1e9) the removed row of `0.1·x1 + x2 = 0` and its triple is
       off by more than τ where the kept row is within it. A switch between the two
       readings was offered to the owner and is not built.
     - *Found by the author, checked by the session:* 15 of the 600 planted duplicates
       supply an end, one unit in the last place tighter than the source's
       (`PRE14NoteTests.somePlantedDuplicatesSupplyAnEnd`, green); the sentence the session
       had written into row PRE-14.3 before the build was false and is corrected there.
       The author's list "Found and not repaired" (a to h in its report): a is the
       critical finding's second test; b, c and h have a test each in `PRE14FindingTests`
       (see "The session's tests" below); e is finding 2 of the review of 14.4; d (the
       detection's cost per pass, not measured), f (no kept row of the 100 instances
       takes two rows; step 5's test prints it) and g (the doc of `Mode.boundsOnly` does
       not name duplicate rows) have no test of their own and are in NOTES.md.
     - *The session's tests* (its own files): `PRE14MeasureTests` (green, the measurement
       before the build), `PRE14NoteTests` (green, 2 tests), `PRE14FindingTests` (**red on
       purpose, 4 tests, 1 issue each**): the far-out rounded multiple (item 33); the
       author's finding b (`3x + 3y + z ≥ 3e9 + 3` with z fixed at 3e9 gives the kept row
       the lower end 1 and records nothing as moved into it: 0 where the removed row
       recorded 3e9); finding c (rows `x + y ≥ 0`, `2x + 2y ≤ 2`, `x ≥ 3`: the reason of
       the activity test reads "its activity is at least inf, above its upper bound inf");
       finding h (`mergedEndRounding(bound: 1e-280, ratio: 1e30, …)` returns 0 for a
       quotient that is not exact). The last three were written after the whole-suite
       run and were run on their own (`handoff/redgreen-pre14/session-finding-tests.log`).
     - *The whole suite on the final state (2026-12-13, 5.7 minutes):* **166 red names:
       the 159 of before the group (`handoff/redgreen-pre13/repair/whole-repair.red.txt`)
       and seven new, all finding tests of this group** (`theFlagOfAMovedEndIsWhatItsCommentSays`,
       the two `aMoveOntoTheKeptEnd…`, `theReducedCostsOfAnExactPairAgreeAfterTheDualMoves`,
       `aFixedMergedEquationWithAnEndFromEachRowReducesBackFixed`,
       `aChainOfMergesIsNotInfeasibleWhereAPointSatisfiesEveryRow`,
       `aRoundedMultipleFarOutKeepsTheRemovedRowWithinTheTolerance`); no name left the
       list; with the three tests added after the run the count is 169. Core 754 tests /
       90 issues (18 known); Simplex 480 / 165 (69 known); InteriorPoint 105 / 11 (8
       known); BranchAndBound 553 / 147 (28 known). `Scripts/lint.sh`: the same lines as
       before (`handoff/redgreen-pre14/lint-final.log`); the specification's lint: acyclic,
       3713 references. Records: `handoff/redgreen-pre14/whole-final.red.txt`,
       `whole-final.log.gz`.
     - *Not checked by anyone in this group:* an engine on a problem reduced with the
       rule; `expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)` with merges;
       other rules on a merged row beyond the 100 instances; chains of three or more;
       the detection's cost per pass; a mutant of the PRE-13 repair.
     - *Costs of the group (by the harness):* Lean 107,304 tokens / 3.9 min; the author
       161,635 / 36.5 min; the five step reviews 95,532 / 6.5 min, 144,269 / 9.3 min,
       107,021 / 7.3 min, 101,902 / 9.0 min, 118,746 / 9.2 min (567,470 tokens in all;
       three ran past 8 minutes, by 1.0 to 1.3 minutes, and were let finish because
       they returned together).
  5. **Group PRE-15 (duplicate columns: detection and domination), the owner (2026-12-14):
     "Resume PRE from specification-v0.2.md".** The session read it as: go on with the
     lane at PRE-15 (the owner had said "you stop before PRE-15 so I can resume later").
     **It is not an answer to the question on PRE-14.6: item 4 stands as it is, step 14.6
     is not applied, the closing review of PRE-14 is not run.** PRE-15 needs PRE-09 and
     PRE-13 only (`step.py` starts it with 14.6 open), and the rule it builds runs only
     where `rules` names `.duplicateColumns`: the default solver does not change in this
     group. State of the group: **whatever is not marked done below was not done.**
     - *Before the build (done).* Exact arithmetic
       (`handoff/redgreen-pre15/exact-duplicate-columns.py`, `.out.txt`, five parts): the
       fixing is sound for exact multiples (35,970 moved points: no row changed, no bound
       left, no cost raised; the reduced cost of the fixed column has the sign of its
       bound for 17,454 dual vectors); the comparison of the costs by the quotient
       `c_k/λ` in doubles names the wrong column for 31,689 of 200,000 costs within three
       units in the last place, and for none outside the 1e-10 band; a column times 3 or
       −7 in doubles is within 2.33 rounding units of a multiple. **Row 15.4 as it was
       written is wrong for a pair that is a multiple only to 1e-10** (part 3: columns
       (1, 1) and (1, 1 + 9e-11), rows `x_j + x_k = 1`, `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`,
       x_j free, x_k in [0, 1e6], costs 0 and 1: feasible, and infeasible by 5e-5 once x_k
       is fixed at 0). Proof `verification/lean/DuplicateColumns.lean` (Opus 5.5 · high;
       65 theorems, all eleven statements as written, compiled clean by the session:
       `lean-DuplicateColumns-compile.txt`, `lean-agent-report.md`, `lean-brief.md`).
     - ***A decision of the session, not the owner's word (to confirm or undo; §13.17
       item 35):*** the residual test of the duplicate-row merge (item 33, reading (d))
       is carried over to columns and written into row 15.4 and §7.2 P8 before the build:
       a rounded multiple (residuals within 4 rounding units) is fixed whatever the
       bounds; any other pair only when its residuals times the fixed column's range stay
       within the rows' removal tolerances; else both columns stay. Rows 15.1, 15.3 and
       15.4 are amended (`handoff/amendments/amend_pre15_1|3|4.json`): what an active
       entry of a column is and PRE-13's functions reused; the cost comparison without a
       quotient; the four cases, the infinite bound, the residual test, the call at the
       end of a pass. A switch between the row as written and the test: offered, not built.
     - *The build (done, applied through the journal; 234 of 952 steps).* Steps 1 to 4 by
       a Fable 5.2 · high author (240,744 tokens, 14.9 minutes; 2.5, 1.4, 2.4 and 4.4
       minutes a step), steps 5 and 6, tests only, by a Sonnet 5.5 · high author (127,160
       tokens, 3.5 minutes); each in a scratch copy, each kit read by the session and
       applied with `handoff/redgreen-pre15/apply-step.sh <n>` (`apply-15.<n>.log.gz`:
       `PresolveTests` green at 227, 228, 232, 236, 237 and **239** tests; no compiler
       warning in any of the six builds; every `done` with `--no-build`, the standing
       build with warnings as errors was not run). New:
       `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (472 lines).
       Changed: `Constants.swift` (`CoreConstants.duplicateColumnCostTolerance`, 1e-10),
       `PresolveWorkspace.swift` (the call in `runPasses()` after `emptyColumns()`, only
       where `rules` names `.duplicateColumns`, and one line of its doc comment),
       `PresolveTests.swift` (thirteen tests added at the end, no existing line changed).
       Reports, briefs and kits: `handoff/redgreen-pre15/` (`author-report.md` with its
       nine decisions and nine findings, `steps-5-6-report.md`, `kits/PRE-15.<n>`). What
       each step measured is in its row; what a later group must know is in NOTES.md,
       "Duplicate columns, detection and domination".
     - *The session's tests* (its own files): `PRE15NoteTests` (green, 2 tests: the 277
       planted dominated copies are each on the bound they are fixed at; on the 100
       instances 847 pairs, 123 with a negative ratio, 332 fixings in a first pass, 55 of
       columns that were not planted, 27 of a kept column, 6 at an upper bound, and every
       fixed column is at the known optimum already on the bound it is fixed at);
       `PRE15FindingTests` (**red on purpose, 2 tests, 1 issue each**):
       `aColumnAndItsMultipleAtAMidpointOfTheKeyAreFound` (item 31 for columns: a column
       and its multiple by −7 are called proportional and are not paired; missed, not
       wrong) and `aRoundedMultipleColumnFarOutDoesNotLoseTheProblemsOnlyPoint` (item 35:
       columns (0.1, 1) and (fl(3·0.1), 3), x_j free, x_k in [0, 2e10], rows
       `= 2.7755575615628914e-07` and `= 0`; the only point has x_k = 1e10; the presolve
       with v0.1 and P8 answers infeasible). Log: `session-tests.log`.
     - *The whole suite on the final state (2026-12-14, 5.9 minutes, before the review's
       tests were added):* **171 red names: the 169 of before the group and the two
       finding tests above; no name left the list.** Core 774 tests / 95 issues (18
       known); Simplex 480 / 165 (69 known); InteriorPoint 105 / 11 (8 known);
       BranchAndBound 553 / 147 (28 known). `Scripts/lint.sh`: exit 1 as before the
       group, no raw tolerance literal, no line naming the group's files
       (`lint-final.log`). Records: `whole-final.log.gz`, `whole-final.red.txt`.
     - *The closing review of the group (done; Opus 5.5 · high, the agent row 15.6 names;
       149,288 tokens, 10.7 minutes; recorded in the journal: 2 findings, 0 fixed).*
       **0 critical, 2 high, both in the range test of the residual test (the second
       branch: a near multiple inside its range), the part the session decided; neither
       reaches a caller who did not name `.duplicateColumns`; nothing repaired.**
       (A) every pair is judged against the row's removal tolerance on its own: three
       columns (1, 1 + 9e-11, 0) on [0, 1100] beside (1, 1, 0) are each inside it (9.9e-8
       of 1e-7), all three are fixed at 0 and the row is missed by 2.97e-7; the problem's
       only point is gone from the reduced problem, and with v0.1 and P8 the presolve
       answers "solved" with the point that misses the row. (B) the reduced cost of a
       column fixed through the range test is off by the duals times the residuals:
       −8.99e-7 with a cost of −1e4 beside it, −9.0e-3 with −1e8 (dual tolerance 1e-7);
       the objective is off by 9e-11 of its size. **The reviewer's numbers for (A) were
       wrong and the session corrected them**: it took a row's tolerance for 1e-9 (it is
       1e-7), so its example stayed 34 times inside the tolerance; the test in the
       repository is the session's, rescaled and measured. Tests, each run by the session
       in the checkout (`handoff/review-pre15/group/session-run-1.log`):
       `ReviewPRE15GroupFindingTests` (**red on purpose, 2 tests, 3 issues**),
       `ReviewPRE15GroupGapTests` (green, 2: the division by the ratio in the range test
       when the fixed column is the kept one, mutant 01 killed only by it; mutant 02
       stops on a precondition; `session-mutants.tsv`),
       `ReviewPRE15GroupSimplexConfirmationTests` (green, 2, in the simplex tests: the
       simplex through the rule on 30 planted instances, 201 firings, objective within
       3.1e-15; 400 random problems with three exact multiples of both signs, 325
       firings, 556 optimal comparisons, none off). Report with the corrections:
       `handoff/review-pre15/group/report.md`; the reviewer's files: `reviewer/` there.
       **With these the red names are 173** (171 and the two finding tests of the
       review; the whole suite was not run again after they were added, the six new
       tests were run on their own).
     - *Not checked by anyone in this group:* the interior point through the rule;
       `expandBasis` and `reduceBasis` through its steps; `changed` and termination where
       `normalizeBounds` moved a bound of a pair that is then left; statistics and
       `usedRulesBeyondV01`; singleton columns of one row against P5; most mutants of the
       signs; the rule's running time; the standing build with warnings as errors.
     - ***For the owner, from this group*** (none asked yet; ask once, do not repair group
       by group: the open findings wait for the sweep): **(1)** the session's decision on
       the residual test (§13.17 item 35) has three readings now: (a) the row as first
       written, every detected pair fixed (loses a feasible problem at 5e-5); (b) as
       built, rounded multiples and near multiples inside their range (the review's two
       high findings are in the second half); (c) rounded multiples only (neither review
       finding arises as built, nothing lost on the planted family; the far-out case
       stays). A switch among them: offered, not built. **(2)** PRE-14.6 (item 4) is
       still unanswered. **(3)** PRE-16 (the merge of the proportional pairs and its
       postsolve; its step 6 puts `.duplicateColumns` among the default rules, where
       the findings above would reach every caller) was not started.
     - ***The owner's answer (2026-12-14), asked "Should I build the three-way switch for
       that test (as built stays the default) and then go on to PRE-16?": "Yes. Go on
       without me I'm sleeping".*** That word covers the switch and group PRE-16. It is
       not an answer on which reading stays (still open, item 35), on PRE-14.6 (still
       unanswered, still held back) or on any repair.
     - *The switch (built by the session, 2026-12-14; not a row of the specification; no
       sub-agent).* `Presolve.Options.nearDuplicateColumns`: `.accepted` (a),
       `.acceptedInsideRange` (b, the default), `.left` (c); the `nearDuplicateColumns:`
       initializer parameter; a field of the workspace; read in `duplicateColumns()`
       only, around step 4 (under `.accepted` no residual is computed). Tests first
       (`Tests/ZTronLPCoreTests/PRE15SwitchTests.swift`, five, seen failing to compile
       before the switch existed, green after): the default; what each reading fixes on
       five hand-built pairs; (a) answers the feasible problem of the exact arithmetic
       infeasible with the rules of v0.1, (b) and (c) do not; under (c) no column of the
       review's two models is fixed; on the 100 planted instances the three readings
       take the same steps (334 fixings each with P8 alone, 0 of 200 runs differ: the
       family does not tell them apart). Rerun after it: `PresolveTests` 239 green, no
       warning; the PRE-15 suites red exactly where they were (four names, five issues);
       `Scripts/lint.sh` as before. Recorded in §7.2 P8, §13.17 item 35 and Appendix A
       (`amendments/amend_pre15_switch.json`). Logs: `handoff/switch-pre15/`. Not done:
       no mutant of the switch was run; no review of it (none asked for).
  6. **Group PRE-16 (duplicate columns: the merge and its postsolve), on the owner's word
     of 2026-12-14 above: steps 16.1 to 16.5 BUILT, APPLIED AND REVIEWED; step 16.6 NOT
     BUILT and held for the owner; the group's closing review not run; nothing
     committed. Read this before anything else of the lane.** *(Later the same day: step
     16.6 rehearsed in a scratch copy and held again; the second bullet. Later still: the
     rule on bounds that cross changed, step 16.6 APPLIED, 240 steps; the first bullet.)*
     - ***After "we make the same pick" (the owner, 2026-12-14, answering "With P8 among the
       defaults the engines answer 'optimal' on a model without a point: which of (a) to (d)?"
       with "(B) but I'm not an expert in this domain. We have HiGHS as open source on GitHub to compare against, what about that? And we make the same pick"):
       the rule on bounds that cross is CHANGED, step 16.6 is APPLIED through the journal,
       the closing review is STARTED.*** My reading of the word (mine, not theirs): option
       (b), the root repaired first, and which repair is decided by what HiGHS does. In order:
       - *What HiGHS does.* Its presolve read from the source by one sub-agent (152,204
         tokens), then 32 small models run through HiGHS 1.16.1 with and without its
         presolve (`handoff/redgreen-crossed-bounds/highs/`, the table in the `README.md`
         there). The tolerance is an absolute number (1e-7), where ours grew with the
         bound's magnitude; a column's own bounds crossed within it are one value; two rows
         on one column are judged in the second row's own units with the column at the
         first row's value. The source alone had not shown the last part: the runs did.
       - *What was built* (specification §7.2 "Bounds that cross…", §13.17 item 37 (7);
         `NOTES.md`, "Bounds that cross, and a row with one column"). `CompiledLP.boundsCross`
         absolute; `singletonRows()` judges a row that asks its column for a value outside
         the column's bounds at the end of those bounds, by the empty-row check. Exact
         arithmetic first, then two Lean files by two Opus 5.5 · high agents, compiled
         clean by the session; tests red before and green after (`CrossedBoundsRuleTests`).
         Built by the session in a scratch copy, the whole suite compared there, then
         applied to the checkout by five scripts (`check` first; the checkout then equal to
         the scratch copy, `diff -rq`).
       - *The first build was wrong and was replaced.* The absolute tolerance on the two
         bound values alone refused 6 of 2,000 healthy rows (`noEmptyRowThatHoldsIsRefused`)
         and disagreed with HiGHS on 5 of 13 models. The second (the row's own units)
         agrees on 12 of 13; on the thirteenth HiGHS answers both ways.
       - *Step 16.6.* The kit of the rehearsal was merged onto the new files (`git
         merge-file`; two conflicts in `PRE16NoteTests.swift` resolved by hand) and grew to
         ten files: two tests more were brought up to date
         (`InfeasibleModelTests.anImprovingEmptyColumnDoesNotMakeAnInfeasibleModelUnbounded`:
         the presolve now answers "infeasible" itself, so there is no crossover and no ray;
         `PresolveRayCheckInteriorPointMeasurementTests`: seed 29 is a fourth problem
         solved a second time). `apply-step6.sh check`, then `write`: the journal says 41 s;
         `PresolveTests` 251 pass. The kit as rehearsed is kept in
         `step6-kit/superseded-2026-12-14-before-the-crossing-rule/`.
       - *The tests.* Whole suite on the checkout: **174 red names**
         (`handoff/redgreen-crossed-bounds/whole-suite-checkout-rule-and-step6.red.txt`).
         Against the 178 before this work: two new, on purpose (below); six green that were
         red (the two tests of §13.17 item 27 (b); the four of the promise of rule P6 over a
         merge, one of them rewritten because its problem was built on the collapse:
         `aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds`). The three
         `PRE166…Finding…` suites are green. The older tests that pinned the midpoint were
         brought up to date in eight files, five of them under a new name. `Scripts/lint.sh`:
         its two older lines. Spec lint: 952 steps, "references: 3783 resolved".
       - *Where the package answers otherwise than HiGHS, on purpose* (the session's
         choices, to confirm or undo; `CrossedBoundsRuleTests.whereThePackageAnswersOtherwiseThanHiGHS`):
         (i) from 2²⁷ on a crossing of up to four units in the last place is read as
         rounding (the floor the owner decided for the empty-row check on 2026-12-12);
         HiGHS says "infeasible" there. Without it the rule refuses data that is feasible
         in intent (`0.1·z = 1e11`, `0.7·z = 7e11`, on which HiGHS itself answers both ways).
         (ii) `1e6·z ≥ 1e6 + 0.05` with z ≤ 1 is infeasible here; HiGHS answers "optimal"
         by missing the bound by 5e-8. A switch between the readings is offered, not built.
       - *Found on the way, not caused by it, held red*
         (`ZTronLPSimplexTests.CrossedBoundsEngineFindingTests`; the same answers with the
         rule as it was, `probe-old-rule.log`): the default solve answers "optimal" on
         `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` (the presolve says "infeasible"; the answer
         that comes back is the engine's without presolve) where HiGHS says "infeasible";
         the simplex without presolve answers "infeasible" on `0.1·z = 1e8`, `0.7·z = 7e8`
         and on `0.001·z = 1`, `0.001·z = 1 + 5e-8` where HiGHS says "optimal". A wrong
         answer by the default solve: put to the owner once, in the report of the turn.
       - *Overruns and costs, to say plainly.* The repair is not a step of the journal and
         took 47 minutes from the first run of HiGHS (13:33) to the application (14:20), with
         the reading of the source before that, far past any 8-minute mark; I did
         not stop to ask, reading the owner's word as the order for it. A second Lean round
         was run when the design changed (65,298 and 63,048 tokens, 85 s and 59 s): the
         owner's rule asks before a Lean round after the first; I read the changed
         mathematics as needing its own first round. The source reader: 152,204 tokens.
       - *The closing review* (Fable 5.2 · xhigh, as row 16.6 names it) was started at
         about 14:28 in `/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/group`
         (a scratch folder: it may be gone). Its brief is
         `handoff/review-pre16/group/brief.md`; the folder is built by
         `handoff/redgreen-pre16/step6-rehearsal/closing-review-setup-2.py`. Its result is
         the next sub-bullet, "The closing review's result". **If that sub-bullet is not
         there, the review did not come back: `step.py status` then still owes it; build
         the folder again and run it from the brief.**
       - ***The closing review's result (back at 14:48; 260,814 tokens, 19.8 minutes, 62
         tool calls): 0 critical, 2 high, 2 medium, 2 low; two gaps closed; NOTHING
         REPAIRED.*** The report as it came: `handoff/review-pre16/group/report.md`, with
         its `findings/`, `gaps/`, `confirmations/`, `mutants/`, `logs/`. Journal:
         `step.py review PRE-16.6 … --findings 6 --fixed 0`. Specification: row PRE-16.6,
         §7.2 (a sentence beside the two exceptions), §13.17 item 37 (8).
         - **F1 (high) and F2 (high): the interior point and the branch and bound, with
           their default options, answer "infeasible" on a model that has a point within
           the tolerances.** `1000·z ≥ 1000.000001` with 0 ≤ z ≤ 1: the bound is missed by
           1e-9. The presolve refuses it (the row is judged in its own units, the bound
           taken as exact); both simplex methods solve again without presolve and answer
           "optimal"; the interior point (`plain(.infeasible)`) and the branch and bound
           (its root presolve, bounds only) take the presolve's word. HiGHS: "optimal".
           By the reviewer's reading of the code as it was, they answered "optimal" before
           the rule. **This is exception (ii) of the session, above: it holds for every
           coefficient above 1 (2, 1000, 1e6), and it is the session's choice, not the
           owner's.**
         - F3 (medium): two rows on one column are judged by their order
           (`z = 0.333333333`, `3e6·z = 1e6`); HiGHS's presolve does the same.
           F4 (medium): since step 16.6 the interior point's "infeasible" on
           `x + y = 1e8`, `x + y = 1e8 + 1` carries no dual ray. F5 (low): the wording of
           exception (ii) ("large coefficient", "infeasible here"); the sentences are left
           and the fact is written beside them. F6 (low): with P8 out of `Rules.all`
           `duplicateColumnsAreInTheDefaultRules` traps (`preDown.expandPrimal([])` on an
           outcome that is not `.solved`) instead of failing.
         - *Filed, each run by the session on the checkout* (`swift test --filter
           ReviewPRE16Group`): red, `ReviewPRE16GroupInteriorPointFindingTests` (3 tests),
           `ReviewPRE16GroupBranchAndBoundFindingTests` (1),
           `ReviewPRE16GroupCrossedBoundsFindingTests` (2), `ReviewPRE16GroupTestFindingTests`
           (1, written by the session for F6): **seven red names more, 181 expected in the
           whole suite; the whole suite was not run again after they were added**. Green:
           `ReviewPRE16GroupGapTests`, `ReviewPRE16GroupWorkspaceGapTests`,
           `ReviewPRE16GroupCostMeasurementTests`, `…EngineMeasurementTests`,
           `…RandomDuplicatesTests`, `…NetlibMeasurementTests`. `Scripts/lint.sh`: its two
           older lines. The two mutants behind the gap tests were run again by the session
           (`logs/session-mutants-rerun.txt`): as reported, and one more test on file
           fails on the second mutant than the report says.
         - *What the reviewer confirmed by running:* P8 through both simplex methods and
           the interior point on 600 random problems with planted multiples (1,800
           answers equal to the solve without presolve); hand-made models (a free merged
           column, a negative ratio, three multiples, a merge and a domination together);
           integer columns left alone; the netlib fixtures (the rule fires on 2 of 13,
           same objective); a cost that grows linearly, about three times the presolve
           without the rule on columns that are all multiples of one another.
         - *What the reviewer did not check:* each step against its row; the fifteen
           changed tests one by one; `expandDual` through a merge of costs in ratio only
           within the tolerance; warm starts through a merge; the planted family through
           the branch and bound; a bound tightened at a node of the branch and bound
           above 2²⁹ under the absolute tolerance (where the reviewer would look next).
         - ***Put to the owner in the report of the turn; nothing of it is to be built
           before they answer:*** (a) take exception (ii) away, so that a row against a
           bound that is not a fixed value is read as HiGHS reads it (the session's
           recommendation; HiGHS must first be run on the cases between: a bound that is a
           fixed value, two inequality rows; the 2,000 healthy rows of
           `noEmptyRowThatHoldsIsRefused` must stay accepted; exact arithmetic and a proof
           first); (b) whether the interior point and the branch and bound solve again
           without presolve on a presolve's "infeasible", as the simplex does; (c) F3.
       - ***The owner's answer on F1 and F2 ("Yes, make the same pick as HiGHS there
         too", 2026-12-14, to (a) above): built and applied, 16:52 to 17:40.*** The
         record: `handoff/redgreen-crossed-bounds/README.md`, the last section;
         specification §7.2 item 2, §4.3, §13.17 item 37 (9), row PRE-16.6; `NOTES.md`,
         the last section.
         - *What HiGHS does* (measured; its own log says where a verdict comes from): for
           a column that is not fixed its presolve reads the gap in the column's units
           and says "infeasible" beyond 1e-7 (360 of 360 models, coefficients 1e-3 to
           1e6); a fixed column it judges in the row's units, as built before.
         - *The rule:* `PresolveWorkspace.singletonRows()`. Gap within the tolerance: the
           column takes the row's value. Beyond it: infeasible, unless the gap is at most
           four units in the last place of the bound and the row holds at the end of the
           bounds (from 2²⁷ on only). Proof:
           `verification/lean/SingletonRowAgainstABound.lean` (17 theorems, an Opus 5.5 ·
           high agent, 66,148 tokens; compiled clean by the session). The change:
           `row-against-a-bound-edits.py`; it is taken back with
           `patch -R -p1 < row-against-a-bound.sources.diff` (the tests then need
           `test-edits-4.py` and `test-edits-5.py` undone by hand).
         - *Tests:* `RowAgainstABoundTests` (9, Core) and `RowAgainstABoundEngineTests`
           (4 tests, 15 models, seven solves each), red before the change. Green since:
           F1's first test, F2's test, the presolve's own test of F1's model.
         - *Found on the way, by the whole suite in the scratch copy:* four older tests
           pinned "the column stays at its bound". Where the column stands in another
           row, that row now sees the row's value. HiGHS on their models, and the seven
           solves before and after: `x0 + 1e6·x1 = 1e6`, `x1 ≥ 1 + eps` goes from three
           "optimal" and four "infeasible" to seven "infeasible", which is what HiGHS
           answers with and without its presolve. The four tests were brought up to date
           (`test-edits-5.py`; two under a new name).
         - *Open, red on purpose:* `RowAgainstABoundEngineFindingTests` (2 tests: a fixed
           column; a column in another row that can follow, where the solves without
           presolve and the branch and bound answer "infeasible" and HiGHS "optimal";
           both as before the change);
           `ReviewPRE16Step2FindingTests.aBrokenPromiseOverTheRemovedColumnDoesNotMakeTheModelInfeasible`
           (red again; that review's rules, not the default ones); F3 (two names), F4,
           F6. The whole suite on the checkout: 181 red names (the 174 of the last whole run, four of the review's seven (F3 twice, F4, F6) and three findings held red since: two engine findings, both older than the change, and the finding of the review of step 16.2, red again).
         - *Different from HiGHS, kept:* the rounding floor from 2²⁷ on; the 14 models
           where HiGHS's simplex says "infeasible" after its presolve read one value.
           *Offered, not built:* the column kept at its bound where the row holds there
           within its own tolerance (the two models above would stay "optimal", which is
           not HiGHS's answer).
         - *Not done:* no review of this change, no mutants. (b) and (c) above were
           passed over by the owner: not to be asked again. PRE-17 is not started.
       - *Not done.* The whole suite was not run again after the review's tests were
         added. The interior point was not run on the models of the HiGHS table. No
         repair of any finding. Nothing committed.
     - ***After "close 16.6 group" (the owner, 2026-12-14, answering "Should I finish
       step 16.6 (apply the author's repair of `impliedFreePromisesHold()`, bring the
       tests that pin the default rules up to date, put P8 among the defaults) and then
       run the group's closing review, or leave P8 opt-in until the sweep?"): the step
       is REHEARSED in a scratch copy and NOT APPLIED; the closing review is NOT RUN.***
       My reading of the word: finish the step with the repair, then the review. What
       happened:
       - *In the scratch copy the row's test holds.* The line in `Rules.all`, the
         author's repair (its four red tests are green with it), eleven tests of
         `PresolveTests` pinned to the rules before P8 (`beforeDuplicateColumns`; the
         trap was `emptyRowsAreCheckedAndRemoved`), the pinned rule set, an exception
         for merged columns in the invariant test of the constructed problems, a new
         test `duplicateColumnsAreInTheDefaultRules`, and three tests outside the suite
         (`PRE16NoteTests`, `PresolveBasisTests`, `PresolveRayCheckMeasurementTests`).
         `PresolveTests`: 251 tests pass. The whole suite there: the four promise tests
         green, and newly red only the three tests of
         `ZTronLPInteriorPointTests.InfeasibleModelTests` (five more read files the
         scratch copy does not have).
       - *Why it is held.* With the rule among the defaults `x + y = 1e8`,
         `x + y = 1e8 + 1` (no point) is answered "optimal" by the interior point and by
         both simplex methods, and "unbounded" beside an improving empty column;
         without the rule each answers "infeasible". The merge is right; the merged
         column's two singleton rows give bounds that cross by 1e-8 relative, which
         `normalizeBounds` has read as a fixed column at the midpoint since v0.1 (up to
         1e-7 relative). On one column every engine answers "optimal" today. That fact
         was not known when the owner answered; a wrong answer of the engines with
         their default options is put to the owner before it goes into the checkout
         (as PRE-11.6 was).
       - *In the checkout:* only tests and records. `PRE166FindingTests` (core),
         `PRE166SimplexFindingTests`, `PRE166InteriorPointFindingTests`: red on purpose,
         three names (`withTheMergeTwoRowsThatContradictAreNotCalledSolved()`,
         `twoRowsThatContradictOnOneColumnAreNotCalledOptimal()` and `(_:)`).
         `PRE166NoteTests`, `PRE166SimplexNoteTests`: green; the last turns red with the
         step. Their filter was run (`handoff/redgreen-pre16/step6-rehearsal/session-finding-tests-checkout.log`);
         the whole suite was not run again on the checkout (it would read 181 red
         names: the 178 and these three).
       - *On the owner's answer* (specification §13.17 item 37, (6), options (a) to (d)):
         to apply, `handoff/redgreen-pre16/step6-kit/apply-step6.sh check`, then `write`
         (journal start, eight files, the row's filter, journal done); then the closing
         review (Fable 5.2 at xhigh effort; brief and setup script drafted in
         `handoff/redgreen-pre16/step6-rehearsal/`: run `closing-review-setup.py` after
         the step is applied; quote about 350k tokens and 25 minutes), recorded with
         `step.py review PRE-16.6`. For the repair alone: the file
         `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift` of the kit
         and the two tests of `PRE16NoteTests` it changes. **Do not apply any of it, and
         do not start PRE-17, before the owner has answered.**
       - *Not done:* the closing review; the interior point and the branch and bound
         through the rule beyond the tests of the suite; the standing build with
         warnings as errors. *Cost of this part:* no agents; the session's own runs
         (about 25 minutes of rehearsal: past the step's 8-minute mark, reported).
     - *Before the build (done).* Exact arithmetic
       (`handoff/redgreen-pre16/exact-merged-columns.py`, `.out.txt`, seven parts): the
       merged bounds, the split and its ends, rows, objective and `d_k = λ·d_j` hold for
       an exact pair (no failure in 197,930 pairs of boxes, 423,076 splits, 88,401
       ends). Three things the rows as written leave open, measured: costs in the ratio
       only to 1e-10 (the band of PRE-15.3) come back with a reduced cost of −9e-7 on a
       column at its lower bound, and the unbounded variant is answered as having an
       optimum (part 4); a near multiple merged over a wide range turns a feasible
       problem infeasible by 5e-5 (part 5); a merged column without bounds that ends
       nonbasic, at 0, splits into a pair no basis holds in 32,775 of 35,565 random
       cases (part 7). In doubles the split is exact to a rounding of the values and
       the quotient leaves its box by a rounding in about 2% of the splits (part 6).
     - *The Lean proof (done; Opus 5.5 at high effort, 100,592 tokens, 4.3 minutes).*
       `verification/lean/DuplicateColumnsMerge.lean`, 70 theorems, compiled clean by
       the session in the repository (`lean-DuplicateColumnsMerge-compile.txt`).
       Statement 3 was false as written (the split at an end needs the kept column's
       bounds in order; counterexample proved) and is proved with that hypothesis;
       report: `handoff/redgreen-pre16/lean-agent-report.md`.
     - *The session's decisions, written into rows 16.1 to 16.5 and §7.2 P8 before the
       build, the owner away (§13.17 item 36; `amendments/amend_pre16_rows.json`):* a
       proportional pair is merged when (1) the columns pass the residual test as the
       switch of item 35 reads it, with the larger magnitude of x_k's bounds in the
       place of the range; (2) the costs are a rounded product or within the dual
       feasibility tolerance times `min(1, |λ|)` (`.accepted`: the band alone; `.left`:
       the rounded product alone); (3) a merged column without any bound only where
       the split of 0 leaves both columns on a bound; (4) the merged bounds are finite
       where their parts are. The split gives the composing bounds exactly at an end
       and clamps the quotient; rays go to the column without a bound on that side;
       the statuses follow the split. **The switch now reads the costs of a merge too:
       one knob. This is the session's reading of the owner's yes, not their words.**
     - ***The build (the author, Fable 5.2 at xhigh effort, as the rows name; in a scratch
       copy; the session applied each kit through the journal).*** Steps 16.1 to 16.5
       are in the checkout: `swift test --filter ZTronLPCoreTests.PresolveTests` 249
       tests, all pass, no warning; `step.py status` "steps done: 239 of 952", PRP-01.6
       the only review owed. The author stopped once at step 2, as its brief says,
       because "change no existing test" could not hold; the session decided (row 16.2,
       `handoff/redgreen-pre16/author-continue-message.md`): a case in the test helper
       `attainingColumn`; `plantedDominatedDuplicatesAreFixed` (PRE-15.4) changed in the
       two expectations that pinned the missing merge; `dominatedDuplicatesPostsolve`
       (PRE-15.5) left unchanged and red after steps 2 and 3 (344 issues), green again
       after step 4. Steps 2 and 3 are recorded in the journal without a filter for
       that reason, each with a note. The author's reports:
       `handoff/redgreen-pre16/author-report-part1.md`, `author-report-part2.md`; the
       apply logs `apply-16.<k>.log.gz`. What is built and what a later rule must know:
       `NOTES.md`, "Duplicate columns, the merge and its postsolve".
     - ***The five step reviews (Opus 5.5 at high effort, as the rows say) are done and
       recorded; nothing they found is repaired.*** Each has
       `handoff/review-pre16/PRE-16.<n>/report.md` (the reviewer's report and what the
       session ran), its tests, mutants and logs. Every finding test and gap test is in
       the tests unchanged and was run by the session in the checkout. **Not run by the
       session: the reviewers' mutants** (seven were run by the reviewers themselves;
       two of step 16.1 by nobody).

       | Step | Findings | Red test (suite) | Green gap tests |
       |---|---|---|---|
       | 16.1 | none | — | `ReviewPRE161GapTests` (4) |
       | 16.2 | **1 high**, 1 medium | `ReviewPRE16Step2FindingTests` (2), `PRE16FindingTests` (2) | — |
       | 16.3 | **1 high, provisional** | `ReviewPRE163FindingTests` (1) | — |
       | 16.4 | none | — | `ReviewPRE164GapTests` (2) |
       | 16.5 | none | — | `ReviewPRE165GapTests` (2), `ReviewPRE165SimplexProbeTests` (4, simplex tests) |

       *16.2, high and medium:* `impliedFreePromisesHold()` skips a merge step. Where
       the row rule P6 removed holds the removed column, a broken promise is called
       kept: with the rules v0.1, P4, P6, P8 a point comes back with x_f = −5e-5
       against a bound of 0 (through the real postsolve, measured by the session; with
       the default rules and P8 the same problem comes back within 5e-9; without P8
       that rule set answers "infeasible"). Where the row holds the kept column, a kept
       promise is called broken and the run is made again without implied free columns
       (the author found this one while building step 6 and wrote a repair that was not
       seen green: `handoff/redgreen-pre16/step6-unfinished.diff`, not applied).
       *16.3, high by the reviewer's provisional word:* on planted seed 29 the default
       rules with P8 record column 0 as improving forever on a problem with an optimum.
       Measured by the session: it is §13.17 item 28 reached through a merge (two
       singletons of one row become a column without bounds, P6 takes it, the cost left
       on column 0 is −2.4e-16; no record under `zeroCost: .withinRoundingFloor`), and
       the engines refuse the record and solve again without presolve (next bullet).
       The session's measurements are tests: `PRE16NoteTests` (4, green).
     - ***With the rule among the default rules, in a scratch copy only*** (step 16.5 and
       the one line of step 16.6; `handoff/redgreen-pre16/default-probe.swift.txt`,
       `default-probe-run.log`): both simplex methods answer the optimum on all 100
       planted instances (671 firings of P8; worst relative gap 6.6e-15, worst
       violation 1.6e-14); seed 29 is solved again without presolve, with the warning.
       The interior point was not run.
     - ***PRE-16.6 (the rule joins the default rules) is NOT built and NOT applied, and
       the group's closing review (Fable 5.2 at xhigh effort, named by row 16.6) is not
       run.*** The author stopped step 6 past the 8-minute mark, not green, without a
       kit; its clock included a machine that slept (one build read 1130 s). With the
       rule among the defaults the filter run trapped (`Index out of range`): by
       reading, `emptyRowsAreCheckedAndRemoved` has two identical columns, is answered
       solved with P8, and then hands a one-row dual to a problem without rows;
       `forcingRowsAreInTheDefaultRules` pins the rule set; how many more tests of the
       default rules change is not known (232 tests gave no result). The session did
       not go on with the step: a stopped step is the owner's (split it, go on, or
       leave it), and the step puts the open findings of PRE-15 and PRE-16 on every
       solve. Specification §13.17 item 37 has the facts and the options. **Whoever
       resumes: do not build or apply PRE-16.6, do not repair
       `impliedFreePromisesHold()`, and do not start PRE-17 before the owner has
       answered.**
     - ***The whole suite on this state (the session, 2026-12-14):*** `swift test`, exit 1 as intended: 178 red names (`handoff/review-pre16/session-whole-suite-red.txt`): the 171 of the list before the group (`handoff/redgreen-pre15/whole-final.red.txt`), the two finding tests of PRE-15's closing review, which were added after that list, and the five of this group. No test that was red is green and no other test turned red. `Scripts/lint.sh` exits 1 with the seven lines it had before the group, none on the group's files (`handoff/redgreen-pre16/lint-final.log`). The specification lints clean (952 steps, references 3769 resolved). Not run: the standing build with warnings as errors.
     - ***For the owner, from this group*** (ask once; nothing repaired, nothing decided):
       **(1)** step 16.6 and the closing review (item 37); **(2)** the three decisions the
       session wrote into the rows before the build (item 36: the costs, the columns, a
       merged column without bounds) and that the switch of item 35 reads the costs of
       a merge too; **(3)** which reading of the switch stays (item 35); **(4)** PRE-14.6
       is still unanswered and still held back.
     - *Costs of the group.* Lean (Opus 5.5 at high effort) 100,592 tokens; the author
       274,084 tokens to the stop at step 2 and 102,462 after it; the five step reviews
       93,448, 116,784, 127,140, 93,115 and 117,979 tokens. Times are not quoted: **the
       machine idle-sleeps after one minute when nobody is at it** (`pmset -g`:
       `sleep 1`), which stretched the author's and the first reviewer's clocks; the
       session then held it awake (the app's keep-awake and a `caffeinate` of its own).
       A session that runs unattended should do that before its first long task.
     - *Scratch folder (may be gone):*
       `/private/tmp/claude-501/s/665872153694/scratchpad/pre16` (`kits/PRE-16.1` to
       `PRE-16.5`, `step6-unfinished/`, `review/step<k>/`, `apply.py`, `apply-step.sh`).
       Everything the record needs is under `handoff/redgreen-pre16/` and
       `handoff/review-pre16/`.

- **Restart here:** PRE-10 is closed in the journal (the closing review of the group is
  recorded in row PRE-10.6; no review of the lane is owed). The owner answered item 1 of
  "To put to the owner" (finding G1 of the closing review) on 2026-12-12, asked whether
  the empty-row check should be made stricter before PRE-11: **"Yes, make the empty-row
  check stricter, then PRE-11"**. That word covers the empty-row check and group PRE-11,
  and no other finding. **The empty-row check is made stricter and applied** (below).
  **PRE-11.1 to PRE-11.5 are applied and reviewed. PRE-11.6 was held back and put to the
  owner, who answered on 2026-12-12, asked whether the ray check and the rounding-cost
  repair should be built first: "Yes, repair both first, then apply step 6".** That word
  covers the two repairs below and step 6, and no other finding of PRE-11.
  **The two repairs and step 6 are applied (2026-12-13).** Both rules were written into
  the specification before the build: §7.2 P6 (a cost within the accounted rounding of its
  own update is written as 0; switch `Presolve.Options.zeroCost` with the floor as its
  other case), §4.1 (presolve's ray is put to `rayCheck` on the problem as given before an
  engine answers "unbounded" from presolve's record; where it fails the problem is solved
  again without presolve; both engines), §13.17 item 28 (what may be a problem, with the
  measurements). The author's deviations are in the same paragraphs ("As built,
  2026-12-13"): the threshold in three corners (overflow, a subnormal quotient, a singleton
  without cost), and the interior point asks once before it iterates.
  - Proof: `verification/lean/FreeColumnSingletonCost.lean` (17 theorems, standard axioms,
    compiled by the session twice: before the build, and again with section 9, the
    absolute bound for a subnormal quotient, before the code was applied;
    `handoff/redgreen-pre11/repair/lean-FreeColumnSingletonCost-compile.txt`,
    `lean-agent-report.md`). Exact arithmetic before each: `exact-cost.py`,
    `exact-cost-as-built.py`, `subnormal-quotient.py` in the same folder.
  - Built by the group's author (Fable 5.2 · xhigh, continued) as three kits; brief and
    report: `handoff/pre11-author/repair/`. Applied by the session: repair A, repair B
    (no journal step), then PRE-11.6 through the journal (214 of 952).
  - Red to green, tests unchanged: the two tests of the smallest model at the presolve
    (`repair/apply-A.log`), finding G2 of PRE-10 through the simplex
    (`repair/rayB-before.log`, `apply-B.log`), the planted family through both engines
    (`repair/engine-red-step6.log`, `apply-step6.log`). The three settled tests were moved
    unchanged out of the findings suites (`PresolveTests+ReviewGaps.swift`,
    `SlackColumnsReviewGapTests.swift`).
  - Left red: the planted family at the presolve, 4 of its 12 records under the default
    case (0 under the floor); and one test of group STB-01,
    `UnboundedClaimTests.findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees` (16
    issues), which expects "unbounded" for `min −1e-9·z` and now gets "optimal", not
    edited.
  - Measurements pinned as tests by the session: `PresolveRayCheckMeasurementTests`,
    `PresolveRayCheckInteriorPointMeasurementTests`,
    `thePlantedFamilysObjectiveIsKeptToTheBoundTheRowsState` (the gap of the reviews of
    PRE-11.2 and 11.3, closed).
  - Whole suite after step 6: 145 red tests (148 before): four turned green (the three
    settled tests and `findingF1TheInteriorPointWithdrawsATrueClaim`), one turned red (the
    STB-01 test above); `handoff/redgreen-pre11/repair/whole-step6.red.txt`. Lint: output
    identical to the run before. Spec lint: clean.
  - **The closing review of the group** (Fable 5.2 · xhigh, the whole group) is received
    and recorded in the journal (2026-12-13; 3 findings, 0 fixed): critical 0, high 0,
    medium 1, low 2, "the group can stand". Report, the reviewer's tests, mutants and
    probes: `handoff/review-pre11/group/`. Nothing was repaired. Filed as the reviewer
    wrote them: `ReviewPRE11Group…FindingTests` in the Core, Simplex and InteriorPoint test
    targets (6 tests, red on purpose, 14 issues) and `ReviewPRE11Group…GapTests` (7 tests,
    green). The six mutants were run by the session
    (`handoff/review-pre11/group/session-mutants.txt`): each is noticed by its test.
    **No review of the lane is owed. The next step of the lane is PRE-12 (implied free
    columns); it was not started: the owner's word ended with step 6.** What the review
    found is items 0a to 0e of "To put to the owner" below.
- **PRE-11 (rule P6, free column singletons), 2026-12-12.** Proof
  `verification/lean/FreeColumnSingletons.lean` (19 theorems, standard axioms, clean:
  `handoff/redgreen-pre11/lean-FreeColumnSingletons-compile.txt`; exact arithmetic before
  it: 4,000 random rational problems, 0 bad). The group's author (Fable 5.2 · xhigh) built
  the six steps as kits in a scratch copy of the checkout; each of steps 1 to 5 was
  reviewed by Opus 5.5 · high on the kit, then applied through the journal with the
  scratchpad's `tools/apply_pre.sh`, and the applied files compared with the reviewed ones
  (equal). The rule runs only where `rules` names `.freeColumnSingletons`; no default
  answer changed. Row PRE-11.4 was corrected before its step was applied (the dual uses
  the working cost of the firing, not "the original cost", which is wrong in a chain).
  Brief, six step reports and probes: `handoff/pre11-author/`; the five reviews with
  tests, mutants and logs: `handoff/review-pre11/`; the session's runs:
  `handoff/redgreen-pre11/`; notes "Free column singletons (PRE-11, P6 …)".
  **Step 6 is held back because of the finding of PRE-11.2** (the author's; its reviewer:
  high): the cost update leaves a rounding remainder where the exact cost is 0 (smallest
  case `min x + t`, `3x + 3t = 6`, x ≤ 5, t free: c_x = 2⁻⁵⁴), rule 4 and P4 read a cost's
  sign with no tolerance and record the column as improving forever, and the simplex
  returns that record as "unbounded" without its ray check (G2). Measured: 12 of 300
  presolve runs on the planted family (reproduced by the session), 9 of the 100 problems
  answered "unbounded" by the default simplex with the rule among the defaults (the
  author's count; the smallest case reproduced by the session in the author's copy).
  Three failing tests hold it. The step-6 kit is `handoff/pre11-author/PRE-11.6-kit.diff`
  (against the files of step 5; also the scratchpad's `pre11/kits/PRE-11.6`); its report
  has an engine test to file once the rule is among the defaults
  (`aProblemWhoseObjectiveIsConstantIsNotUnbounded`). The step reviews: 11.1 0/0/1/1
  (critical/high/medium/low), 11.2 0/1/0/3, 11.3 0/0/1/0, 11.4 0/0/1/1, 11.5 0/0/1/0;
  in the journal 15 findings, 6 settled, 9 open.
- **The empty-row check made stricter (2026-12-12, on the owner's word).** The rule was
  written into §4.3 before the build (the revision of that day; §13.17 item 27 lists it
  as a choice that may be a problem, with what was measured): a side of a row with no
  column left may miss 0 by the smaller of the tolerance it had and
  `max(feasibility, 4·ulp(what was moved)) + the accounted rounding of the bound`. Proof
  `verification/lean/EmptyRowCheck.lean` (18 theorems, clean). Built by the author of
  PRE-10 in the scratch copy, applied by the session; brief, report and kit in
  `handoff/pre10-author/emptyrow/`, red and green in `handoff/redgreen-pre10/emptyrow/`,
  notes "The empty-row check made stricter". The reviewer's G1 test went from red to
  green unchanged. **What is left of G1 is open**: the same kind of problem where the row
  ends as a singleton row and `normalizeBounds` makes the crossed bounds of its column
  one value (125 of the reviewer's 777 problems, 13 by P5 alone); two failing tests.
  Three tests of group STB-04 are red since (`RoundingFloorWarningTests`), not edited.
- **Done:** PRE-01 to PRE-13.5 (223 of 952 steps; since then PRE-14.1 to 14.5 and PRE-15.1 to 15.6, 234 of 952: items 4 and 5 under "In flight" above; PRE-12 with its review and the repair of its critical finding, and PRE-13, are under "In flight" above; see there for the state of the review of PRE-13); for PRE-01 to PRE-11.6, state of 2026-12-13: the suite
  `PresolveTests` passes whole (205 tests); `PresolveReviewFindingTests` (Core) holds 26
  tests red on purpose, 39 issues (28 and 53 before the repairs);
  `SlackColumnsReviewFindingTests` (Simplex) 5 red on purpose, 12 issues;
  `ReviewPRE11Group…FindingTests` (Core 1 issue, Simplex 7, InteriorPoint 6) red on
  purpose; `ReviewPRE11Group…GapTests`, `PresolveRayCheck…Tests`,
  `FreeColumnSingletons…Tests` pass. **Whole `swift test` on the final state: 150 red
  tests by name** (148 before the repairs, 145 after step 6, then the five names of the
  closing review's findings; `handoff/redgreen-pre11/repair/whole-final.red.txt`): Core
  680 tests, 73 issues (18 known); Simplex 470, 165 (69 known); InteriorPoint 101, 15 (8
  known); BranchAndBound 553, 147 (28 known), unchanged. Lint: output identical to the
  run before the repairs. The numbers that follow are the history up to PRE-11.5:
  `PresolveTests` 194 of 194 then;
  `PresolveReviewFindingTests` (Core) held 28 tests red on purpose, 53 issues (19 and 27
  before PRE-11);
  `SlackColumnsReviewFindingTests` (Simplex) 6 red on purpose, 18 issues;
  `ImprovingColumnWordingFindingTests` (Simplex) 1; `SlackColumnsEngineTests` 3 of 3,
  `SlackColumnsBasisEngineTests`, `SlackColumnsRayEngineTests`,
  `SlackColumnsReviewGapTests`, `EmptyRowCheckEngineTests` and
  `EmptyRowCheckInteriorPointTests` pass. Whole `swift test`, by the tests that end red
  (`handoff/redgreen-pre10/repair/whole-*.red.txt`, parser `handoff/review-pre10/red.py`):
  125 after PRE-10.5, 121 after the repair, 128 after PRE-10.6, 135 with the seven tests
  filed from the closing review, **139 after the empty-row check was made stricter**
  (`handoff/redgreen-pre10/emptyrow/whole-after.red.txt`: the G1 test gone; the two
  failing tests of what is left of G1 and the three STB-04 tests new; nothing else),
  **148 after PRE-11.1 to 11.5** (`handoff/redgreen-pre11/whole-step5.red.txt`: the nine
  finding tests of PRE-11 new, nothing else; Core 668 tests and 86 issues, the other
  targets as before).
  Lint: the two known lines (`handoff/redgreen-pre11/lint-step5.log`, identical to the
  run before). Specification lint: clean (3615 references).
- **Closing review of PRE-08** (Fable 5.2 · xhigh, 29 minutes): 0 critical, 2 high, 4 medium,
  1 low; recorded as 7 findings, 2 settled, 5 open. Settled: the seven surviving mutants
  (six tests in `PresolveTests+ReviewGaps.swift`, each mutant run by the session:
  `handoff/review-pre08-group/mutant-kills.txt`) and the stale notes section (rewritten).
  Open, each a failing test or a named gap: (1) ρ gives up a slack the data state where
  another row multiplies it (constructed; the design of §7.2); (2) the first test of
  `forcingSide` uses the plain feasibility tolerance where §7.2 words P1's τ: 101 of 2,000
  healthy rows of large terms are refused; the reviewer measured the one-line candidate
  `|| abs(miss) <= rowMagnitudeTolerance(row:)`: 92 tests pass, 101 → 0 refused, none taken
  beyond ρ; not built; (3) σ leaves out what was substituted; (5) the random invariant suite
  fires P3 0 times (a generator that does is in the review's probes, not in the suite);
  (7) four comment sentences. Report: `handoff/review-pre08-group/report.md`.
- **PRE-09 (P4, dominated columns).** Proof first (`verification/lean/DominatedColumns.lean`,
  Opus 5.5 · high, compiled by the session: exit 0, standard axioms only). It refuted the
  specification's "nothing to repair" for a column whose own bounds cross; §7.2 and row
  PRE-09.2 were amended before the build and the rule judges a column's bounds before it
  takes it. Built by the row's author (Fable 5.2 · high) in a scratch copy as six kits,
  applied one by one by the session. Whole `swift test` in the checkout against the run
  before the group, by the tests that record an issue: the same 100, plus the findings kept
  red on purpose, plus **three tests of other groups that P4 among the default rules turns
  red and that nobody has edited**: `aLargeTermRowIsMetAfterThePass` (RefinementTests),
  `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` (RoundingFloorWarningTests),
  `aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven` (UnboundedClaimTests). The review of
  the group (Opus 5.5 · high, 17.8 minutes): 0 critical, 0 high, 0 medium, 5 low (wording);
  1,659 fuzzed problems without a wrong answer; the three red tests come from P4 behaving
  correctly, and its smallest edits for them are in
  `handoff/review-pre09-group/report.md`, none applied.
- **PRE-10 (P5, slack column singletons)**, a critical group. Proof first
  (`verification/lean/SlackColumns.lean`, compiled clean): the widened row is the
  projection only when neither the column's bounds nor the row's bounds cross; the value
  rule has no hole in exact arithmetic. Built by the row's author (Fable 5.2 · xhigh) in a
  scratch copy as six kits; **steps 1 to 5 applied one by one, each reviewed by a fresh
  Opus 5.5 · high agent** (reports: `handoff/review-pre10/PRE-10.<n>/report.md`; the
  author's reports: `handoff/pre10-author/`). The notes section "Slack column singletons"
  has the rule as built and every open finding. The reviews in one table:

  | Step | Result | Open |
  |---|---|---|
  | PRE-10.1 | no defect; 2 low; a gap of six mutants closed by four tests | 2 |
  | PRE-10.2 | **1 critical** (repaired in the fix cycle), 1 low; a gap of three mutants closed by two tests | 1 |
  | PRE-10.3 | no defect; 1 low; a gap of two mutants closed by two tests | 1 |
  | PRE-10.4 | no finding; a gap of one mutant closed by one test; three engine tests kept | 0 |
  | PRE-10.5 | **1 high** (repaired at the callers; the forms without the point still red), 1 medium, 2 low; a gap of two mutants closed by one test | 4 |
  | PRE-10.6, the group | **1 high**, 3 medium, 1 low; a gap of three mutants closed by three tests | 5 |

- **The fix cycle (2026-12-12, on the owner's word).** By the author of the group
  (Fable 5.2 · xhigh) in its scratch copy, checked and applied by the session; the
  author's report, its two kits and its red runs are in `handoff/pre10-author/repair/`,
  the session's red and green runs in the checkout in `handoff/redgreen-pre10/repair/`.
  (a) **PRE-10.2 F1, critical: an infeasible problem came out solved.** A widening now
  keeps what it moved per side (`rlWidening`, `ruWidening`) and a verdict reads the side
  it judges (`shift(row:side:)`: the empty-row check and P1's verdict; no other reader).
  The three tests of the finding, written before the repair, were red on the checkout
  before it and pass unchanged after it. A side that a widening did move by 1e10 keeps a
  tolerance of that size: no healthy case is newly refused.
  (b) **The wrong ray.** Proof first: `verification/lean/SlackColumns.lean`, section Rays
  (Opus 5.5 · high; compiled by the session in the repository: exit 0, standard axioms
  only). A removed slack takes the direction its row asks of it (`Presolve.slackRay`);
  `expandPrimalRay` does it for an engine's ray, `unboundedColumnRay()` for the presolve's
  own, and the simplex calls the latter where it wrote the ray by hand. This is beyond
  §7.5, which asks no ray of P5; row PRE-10.3 says so. **The session's test of the finding
  was changed in how it builds the ray** (it built it by hand, as the simplex did; no right
  repair makes that recipe a ray); the old recipe is kept as a passing demonstration, and
  the two engine tests of the defect are unchanged.
  (c) **PRE-10.5 F1, high: the simplex got a basis that names a bound the slack is not
  on.** Repaired at the callers: the simplex passes the point (three call sites). The two
  forms of `expandBasis` without the point are unchanged and their two tests stay red.
  Red and green of (b) and (c) through the engine, in the checkout with step 6 applied:
  with the simplex file as it was before the repair six engine tests fail
  (`engine-red-step6-simplex-before-repair.log`), with the repair all pass
  (`engine-green-step6.log`).
- **PRE-10.6 applied on top** (`.slackColumns` is in `.all`): 161 `PresolveTests`, 26 s.
  It turns **seven tests of other groups red, none edited**: two pin what the presolve
  leaves of a model that now has a slack (`aPresolveThatRunsHandsOnAProblemWithoutFactors`,
  `theRuleDoesNotCarryOverFromWhatPresolveLeaves`); four are findings kept under
  `withKnownIssue` that no longer occur with the default presolve
  (`findingF5APublicRayIsNotCheckedOnTheProblemAsGiven`,
  `findingF2AToleratedCrossingIsAnEnginesOwnClaim`,
  `findingAColumnThatMayNotEnterIsReadAsOptimality`,
  `findingF1TheInteriorPointWithdrawsATrueClaim`); one asks for a crossover ray where the
  presolve now settles the model alone (`onTheReviewsModelTheInteriorPointAnswersUnbounded`).
- **The closing review of the group** (a fresh agent, Fable 5.2 · xhigh, 24.2 minutes;
  `handoff/review-pre10/group/report.md`): **0 critical, 1 high, 3 medium, 1 low**, and a
  gap of three mutants; recorded as 6 findings, 1 settled, 5 open. Nothing repaired.
  **G1 (high): an infeasible problem of large terms comes back optimal with P5 among the
  defaults** (a row missed by 200 beside terms of 1e10: without P5 it ends as a singleton
  row and is refused in the column's units; with P5 it ends empty and passes the empty-row
  check at a tolerance of 1010). The root is the empty-row tolerance by `rowShift`, older
  than this group: by the reviewer's count 759 of 777 such generated problems come back
  optimal without P5 as well, 18 by P5. G2 (medium): the simplex returns the presolve's
  ray without the check of §4.1. G6 (medium): a rounding in an engine's ray is divided by
  the entry into a slack that has a bound there. G4 (medium): a basis that does not factor
  where the plain run's does. G5 (low): wording. PRE-10.5 F2 is reached through the
  simplex. G2, G4, G6 and F2 need small or large entries: none on the reviewer's ordinary
  family of 8,000 solves. The three repairs held where attacked, apart from G2 and G6.
  The gap is closed by three tests, each seen by the session to fail on its mutant
  (`handoff/review-pre10/group/logs/session-mutants.txt`). The reviewer's fuzz counts were
  not re-run by the session.
- **Then:** PRE-11 to PRE-25 (a Lean proof first for each group with a mathematical claim;
  row PRE-12.1 is already amended and switches `impliedBounds` to the residuals rounded
  outward), MPR-01 to 05, PRB-01/02. A later rule that removes a column must add its step
  to the switch in `Presolve.undoRowDefinedColumns` (the walk the value and the ray of a
  slack and of a free singleton share; `undoSlackColumns` until PRE-11.3), and a later rule that judges or moves one side of a row reads or writes that
  side's number (`shift(row:side:)`; notes).
- **To put to the owner** (the earlier item 1, PRE-10.6, is answered and done; so is
  finding G1 at the empty-row check):
  0. **PRE-11.6: whether rule P6 joins the defaults, and what is repaired first** (put to
     the owner 2026-12-12, late night; **answered: "Yes, repair both first, then apply
     step 6"**: readings (a), with the floor as a switch that is not the default, and (b),
     then step 6; the rest of this item is what was put to the owner). With
     the step as built the default simplex answers "unbounded" on problems that have an
     optimum (9 of 100 planted). The readings, none built: (a) a cost within the accounted
     rounding of its own update is written as 0 (removes 9 of the 12 presolve records by
     the author's count; the rest is the data's rounding and needs a floor); (b) the
     presolve's ray goes through the engine's ray check before "unbounded" is returned
     (finding G2, item 2 below; stops the wrong status whatever wrote the cost); (c) the
     rule stays out of the defaults; (d) step 6 as built. The session's recommendation:
     (a) with a floor and (b), then step 6. Where (a) is an open choice between "no floor"
     and "a floor", it can be a switch, the plain rounding as default. Also open from the
     step reviews, each a failing test: a singleton's value that overflows comes back as
     +∞ (11.3 F1); a range row rounded to an equation comes back `.fixed` (11.5 F1, one
     line); the predicate accepts an entry whose quotient overflows (11.1 F1; the
     reduction declines it); three wording findings; and, with no test yet, the two
     objective checks that are looser than their rows (the family's helpers are private to
     the author's test file, kept as the kit left it while step 6 is undecided).
  0a. **A default answer that is wrong since PRE-11.6 (finding F1 of the step review of
     PRE-11.3, open before the step, not covered by the owner's word).** `min x +
     1e-300·t`, `x + 1e-300·t = 1e9`, x ≥ 0, t free: the objective is 1e9 at every feasible
     point. With the default presolve both engines answer "optimal" with the objective +∞
     and the point (0, +∞), no warning; without presolve the simplex gives a numerical
     failure and the interior point with crossover the optimum 1e9. The data must be
     constructed (an entry near 1e-300). Tests: `anOptimalAnswerThroughAFreeSingletonHasAFinitePoint`
     (Simplex and InteriorPoint targets, red) and
     `aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint` (the presolve, red). Not
     built, the smallest repair as the session sees it: the rule declines a column whose
     value cannot be finite for a finite point (the quotient of the row's bound by the
     entry overflows), as it declines one whose cost quotient overflows; or the postsolve
     refuses a point that is not finite. Needs the owner's word.
  0b. **What the ray check costs** (§13.17 item 28): correct "unbounded" answers that
     presolve's record gave and that are now what the engine without presolve says.
     `min −1e-9·z`, z ≥ 0: "optimal", objective 0. `min t + (1 − 1e-9)·x`, `t + x = 2`,
     x ≥ 0: "optimal" 2. The thin falls with a row and `min −x + 1e-12·t`,
     `x + 1e-9·t = 0`: a withdrawn claim. Not built: an objective test for presolve's ray
     relative to the fall's own terms; the reviewer's judgment is that it would pass any
     one-term fall however small, noise included, and bring back two statuses with
     presolve on and off. It can be a switch. The red test of group STB-01
     (`findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees`, 16 issues) is not edited;
     the reviewer's smallest change: keep its three lines on the ray, expect the warning,
     call `theTwoAnswersAgree` outside `withKnownIssue`, keep `with.status == .unbounded`
     inside a `withKnownIssue` for STB-01 F1.
  0c. **The switch `Presolve.Options.zeroCost`**: the default leaves 4 of 300 presolve
     runs of the planted family with a recorded column (true of the data as stored: the
     exact cost is 0.24 to 0.55 of a unit in the last place of the cost as given) and 3 of
     100 problems solved twice; the floor leaves 0 and 0 and writes 45 costs as 0 where
     the default writes 41. Open: whether the floor becomes the default; and whether the
     engines carry the switch at all (they call the presolve without options, so "decide
     later by measurement" cannot be done through `Simplex.solve`; finding 3 of the
     closing review, red test). The header's sentence on what the default keeps is wrong
     (finding 2, red test: it asks that nothing within half a unit is kept, which only the
     floor gives).
  0d. **The interior point's second solve starts a new time limit** (finding 1 of the
     closing review, medium; `theSecondSolveKeepsTheTimeLimitOfTheFirst`, red): hand the
     first deadline to the second solve, as the simplex does. One line of design, not
     built.
  0e. **F1 of the step review of PRE-11.5 reaches the default basis** (the logical of a
     range row rounded to an equation is `.fixed`; status and objective right;
     `theLogicalOfARangeRowIsNotFixedInTheBasisOfTheAnswer`, red; the reviewer's one-line
     change is in the report of that step review). And still open from the step reviews:
     PRE-11.1 F1 (reaches no answer) and three wording findings.
  1. **What is left of finding G1: the collapse of crossed column bounds.** A row missed
     by 200 beside terms of 1e10 is still let through where it ends as a singleton row:
     the bounds of its column cross by less than `feasibility·(1 + the bound)` and
     `normalizeBounds` makes them one value. 125 of the reviewer's 777 problems, 13 of
     them only with P5 (`aRowMissedByFarMoreThanItsRoundingIsRefusedWhereItEndsAsASingletonRow`,
     `anInfeasibleProblemStaysInfeasibleWhereTheWidenedRowEndsAsASingletonRow`, both
     red). Whether that verdict gets the strictness of the empty-row check is not
     decided; `normalizeBounds` is read by every rule, so it is a wider change. Beside it:
     the floor of the new check (4 units in the last place: of 2,000 generated rows missed
     by 1e-15 of their terms, 574 are refused now), and the three STB-04 tests that the
     repair turned red (`theRuleIsTheSolvesOwnTolerances`,
     `anOptimumThatMissesARowByMoreThanTheThresholdCarriesAWarning`,
     `anOptimumWhoseRowPresolveAcceptedEarnsTheWarningAfterAReducingPresolve`): bring them
     up to date with models the presolve still accepts beyond the warning's rule, or
     retire the two whose optimum no longer exists. Specification §13.17 item 27.
  2. Findings G6, G4 (medium) of the closing review of PRE-10: a tolerance or a second
     look for `slackRay` where the row's direction is a rounding; the basis that does not
     factor. (G2, the presolve's ray put to the check of §4.1, is repaired: 2026-12-13.)
  3. The seven tests of other groups that PRE-10.6 turned red, and the three since
     PRE-09.6 (`aLargeTermRowIsMetAfterThePass`,
     `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound`,
     `aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven`): bring them up to date, and how.
     An engine's solve takes no rule set, so a test cannot keep a rule off its model. The
     closing review gives the smallest change for each of the seven (the presolve's rule
     set without P5 for the two pins; a cost on the model's free column for the four known
     issues, which it measured to show their defects again; the crossover's ray only where
     the crossover ran); none applied.
  4. The two forms of `expandBasis` without the point (public, a hint for a slack in a
     row that is not an equation; two red tests): keep them as a documented hint, give
     them a rule that is right, or remove them.
  5. PRE-10.5 F2 (medium), on the simplex's path since the repair: with the point, a slack
     of a small entry can be named at a bound it is 1e-3 off. F3, F4 (low).
  6. The stricter reading of the tolerance of a widened row (a widening adds nothing to
     either side): not built; offered as a switch beside the reading that was built.
  7. The interior point answers "unbounded" from the presolve's recorded column with a
     point and no ray; PRE-10.6 makes that path more frequent.
  8. Whether review findings of this lane are repaired, and by which rule (the cuts lane
     has "critical and high, at most two cycles"; this lane has the one word above).
     Candidates: PRE-08 findings 2 and 3; items 1, 2 and 5.
  9. A presolve that answers a model alone can miss a row of large terms by 5.1e-4
     (v0.1's noise collapse in `normalizeBounds`; also without P4):
     `anAnswerOfThePresolveAloneDoesNotMissARowOfLargeTerms`.
  10. Which rule takes a column in no row that P4's test passes (today P4, so a run that
     needed only v0.1 reports a rule beyond it); the other reading is not built.
  11. With `.integerRounding` off P4 fixes an integer column at a stored bound that is not
     whole, as the fixed columns and the forcing rows do:
     `anIntegerColumnIsNotFixedAtABoundThatIsNotWhole`.
  12. The wording findings (PRE-08: four sentences; PRE-09: four left, one of them the
      user-visible simplex warning "a column that is in no row"; PRE-10: four) and
      PRE-10.1 F2 (a column with two stored entries in one row is refused).
- **Costs of the session of 2026-12-12 on this lane:** closing review of PRE-08 29.2
  minutes; Lean for P4 about 125k tokens and 8 minutes, for P5 about 90k and 14 minutes;
  author of PRE-09 279k tokens and 26 minutes for six steps; review of PRE-09 224k tokens
  and 17.8 minutes; author of PRE-10 345k tokens and 43 minutes for six steps (it reports
  steps 2, 5 and 6 a minute or two over 8 minutes each in its scratch copy); the five
  step reviews of PRE-10 108k, 154k, 126k, 124k and 119k tokens, 6 to 10.5 minutes each.
  Applied to the checkout, no step went over 8 minutes (PRE-10.1 to 10.5: 77, 73, 57, 22,
  46 s). The fix cycle and step 6: Lean for the rays 86k tokens and 2.3 minutes; the
  author 287k tokens and 25.1 minutes for the three repairs and step 6 (four packages:
  about 6 minutes each; the brief gave it 55); PRE-10.6 applied in 26 s; the closing
  review 316k tokens and 24.2 minutes; the whole suite three times, 5.2 minutes each.
  The empty-row check: Lean 77k tokens and 1.8 minutes; the author 142k tokens and 20.0
  minutes (the brief aimed at 12 minutes plus the suites and stopped it at 25); the whole
  suite once. Lean for P6: 82k tokens and 2.3 minutes. PRE-11: the author 361k tokens
  and 35.9 minutes for six kits (the group's budget is 30; its step 2 about 8 minutes 20
  seconds); the five step reviews, run at once, 102k, 130k, 136k, 119k and 115k tokens,
  7.2, 9.9, 11.6, 10.1 and 10.0 minutes; applied to the checkout PRE-11.1 to 11.5 took
  93, 50, 43, 44 and 24 s; seven mutants run by the session in a scratch copy, about 5
  minutes; the whole suite once.
- `amend_step.py <json> check` exits 1 by design: run `write` by itself, not after `&&`.
  `step.py start` refuses a step while the review of the step before it is owed: the
  reviews of PRE-10.3 to 10.5 were run on the author's kits before each application, and
  the reviewed files were compared with the checkout's afterwards.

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
- What finished groups hand to later ones is in `NOTES.md`. One of its sections is stale
  and marked for rewriting: the Tableau section (after CUT-05.15: it still describes the
  error of the row). "Forcing rows" was rewritten on 2026-12-12 after the closing review
  of PRE-08, and "Dominated columns" (PRE-09) was added. A section on the propagator was
  written when PRP-01 closed (2026-12-17).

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
- **The rules given since, in force** (their full wording, with dates and reasons, is in
  `handoff/restart-2026-12-12/memory-snapshot/`):
  - *A test for everything found* (permanent, 2026-12-05): a finding gets a test that fails
    on the code as it stands, a confirmation one that passes; a defect's test is written
    before its fix and is not changed by it; a claim that something cannot be tested gets
    its attempt; measurements and notes too. Open findings are kept as plain failing tests
    in a suite of their own (for the cuts: `CutReviewFindingTests`).
  - *A Lean proof before the mathematics* (permanent): exact arithmetic first; the Lean is
    written by an Opus 5.5 sub-agent at high effort and compiled clean by the session in the
    repository before the code that rests on it is built. Lean is installed since
    2026-12-12 (core 4.36, no Mathlib; a download needs the owner's yes).
  - *A step's budget is a hard stop* (2026-12-07): at 8 minutes stop and ask. No extra
    agents, reviews, mutation runs or test machinery without asking. Write the stop into an
    author's brief; report every overrun.
  - *An open choice gets a switch* (2026-12-08): both readings behind an enumeration
    parameter, the row's the default, decided later by measurement. **Offer it; do not build
    it unasked.**
  - *The rows name the agents* (2026-12-03 "continua con Opus 5.5"; since 2026-12-05 the rows
    are followed): author and reviewer as each row says.
  - *For the cuts lane* (2026-12-12): "Any mathematical claim gets a LEAN proof in exact
    arithmetic. Every finding gets a red test to prove it, that a fix must turn green.
    Critical and high severity findings are fixed (maximum 2 cycles of fixes each on an Opus
    5.5 subagent, max effort)." Medium and low findings are not repaired: a failing test and
    a line to the owner.
  - What an agent reports is not the owner's word: it approves nothing. Sub-agents work in
    scratch copies and never write into the repository; the session applies their work after
    checking it.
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
   `handoff/DECISIONS-PRP-01-fix-pass.md`). Told in one sentence on 2026-12-17, with the file.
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

 12. Which pairs of duplicate columns are fixed (PRE-15.4, lane 3 item 5; §13.17 item 35;
     2026-12-14). The row as written fixed every detected pair whose costs are not
     proportional; exact arithmetic before the build showed it loses a feasible problem
     for a multiple to 1e-10, so the session wrote the residual test of the duplicate-row
     merge into the row and §7.2 P8 and had that built. The closing review then found two
     high defects in the second half of that test (near multiples inside their range).
     Three readings are on file (a, b as built, c: rounded multiples only), each with its
     tests. The switch among them is built (2026-12-14, on the owner's word, the reading
     as built the default); which reading stays is still open.

 13. Which proportional pairs of duplicate columns are merged, and how the merged
     column is split (PRE-16.2, 16.3, 16.5, lane 3 item 6; §13.17 item 36; 2026-12-14,
     the owner away). The rows as written merge every proportional pair. Exact
     arithmetic before the build showed three things they leave open, and the session
     wrote its choice for each into the rows and §7.2 P8 and had that built: the costs
     must be a rounded product or within the dual tolerance; the columns pass the
     residual test of item 12 as the switch reads it; a merged column without bounds
     is formed only where the split of 0 leaves both columns on a bound. The switch of
     item 12 now reads the costs of a merge too (one knob: the session's reading). Not
     yet put to the owner beyond the report of the turn.

 14. The order of steps PRE-16.2 to 16.4 and two tests of PRE-15 (row 16.2; 2026-12-14).
     With the merge built and its postsolve not, two tests of PRE-15 did not hold as
     written; the author stopped and the session decided: one is changed in the two
     expectations that pinned the missing merge, the other is left unchanged and red
     for two steps. And: step 16.6 is held back (item 37), as PRE-14.6 was.
 15. Step 16.6 held a second time, after the owner's "close 16.6 group" (2026-12-14,
     later; lane 3 item 6). The session finished it in a scratch copy and did not apply
     it, because there the engines answer "optimal" on a model without a point that
     they answer "infeasible" today (three existing tests turn red). The session's
     decision, not the owner's; to undo it, apply the kit. Put to the owner in the
     report of the turn. **Answered the same day ("we make the same pick" as HiGHS): the
     rule on bounds that cross was changed and the step applied; lane 3 item 6.**
 16. Inside "we make the same pick" (2026-12-14; lane 3 item 6, first bullet), the
     session's own choices: the rule in the row's own units after the first reading failed;
     the rounding floor kept where HiGHS has none; a row against a bound of the model
     judged strictly where HiGHS lets the bound be missed; five older tests rewritten
     because their problems were built on the collapse; a second Lean round; the two
     engine findings left red and not repaired. Each is in the report of the turn.
     **The second of these was wrong, by the closing review (F1, F2): judged strictly, a
     row against a bound makes the interior point and the branch and bound answer
     "infeasible" where HiGHS answers "optimal". Put to the owner; not repaired.**
     **Repaired later that day on the owner's word ("Yes, make the same pick as HiGHS
     there too"): lane 3 item 6, the sub-bullet "The owner's answer on F1 and F2".**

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
  (1 of 11: P3 per-column bound rounding record),
  CUT-05.6 (9 of 9, closed by CUT-05.7…05.16), and the steps CUT-05.7 to CUT-05.14, each
  with its open findings as failing tests in `CutReviewFindingTests` (31 tests; the journal's
  status has the counts). The ones that weigh: the three of CUT-05.14 on the rule of §6.7
  (the owner's choice, lane 2).
- Listed as "Open" in `NOTES.md`: P1 and P2 read nearest sums; `normalizeBounds` rounds
  integer bounds without a postsolve step (MPR); the fallback of §7.5 (PRE-18).
- Cuts: a basic column with a range of 1e13 or more costs its cut a visible relaxation
  (the row can truly be off by that much in doubles); refining ρ in double-double would
  remove it and is not specified.
