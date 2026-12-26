# Brief: group HEU-01 — Heuristics before and beside the root LP (steps HEU-01.1 to 01.6, and 01.8)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

**This is a critical group: one step at a time, and you stop after each.** Build the step you
are told to build, snap it, and end with your report for that step. A reviewer on another
model then reads the step. You are resumed with its findings and the word to go on. Do not
start the next step on your own. Step 7 is a test-only step of another agent.

- **Lane:** `heu`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/heu`
  (made from the repository after groups FJ-01 to FJ-04, FPR-01, FPR-02 and SPX-04 were
  applied; built).
- **Design:** §8.5 of `SPECIFICATION-v0.2.md` (and §8.3, §8.4, §8.1; §3.2 for the rules of
  the code; §9.5 for the heuristics that exist).
- **Rows:** `grep -n "^| HEU-01" SPECIFICATION-v0.2.md`, with the group header two lines above.
- **Read first, in full:** the notes of the groups you call, in
  `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/`: `notes-FJ-04.md`,
  `notes-FJ-04.R1.md` and `notes-FPR-02.md` (what `FeasibilityJump.search` and
  `FixPropagateRepair.run` take and return, what bounds their work, what is known to be
  wrong with them); then §13.17 items 54 and 56 of the specification (their open findings:
  you build on code with open findings, so know them).
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` (other sessions edit this file in
    the repository: change as few lines as the step needs, and list the line ranges you
    changed in the report)
  - `Sources/ZTronLPBranchAndBound/Heuristics/PresolveHeuristics.swift` (new)
  - `Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsTests.swift` (new;
    `@Suite struct PresolveHeuristicsTests`)
  - `Tests/ZTronLPLivenessTests/L1CancellationTests.swift` (step 8 only: add a case, change
    none)
  - a section of `Sources/ZTronLPBranchAndBound/Constants.swift` opened by
    `// MARK: - Heuristics before and beside the root LP (§8.5)`, only if you need a constant
  - the findings suite, only for a defect you find:
    `Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsFindingTests.swift`
  - If a step cannot be built without a line in `SearchTree.swift` or `TreeSearch.swift`
    (step 6 calls `applyReducedCostFixing`, which lives there), say which line and why
    before you write it: group HEU-02 changes `TreeSearch.swift` in another lane.
- **The filter:** `swift test --filter PresolveHeuristicsTests`.
- **Snap after the step** (k = 1…6, 8):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh heu HEU-01.k Sources/ZTronLPBranchAndBound/BranchAndBound.swift '?Sources/ZTronLPBranchAndBound/Heuristics/PresolveHeuristics.swift' Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsTests.swift '?Sources/ZTronLPBranchAndBound/Constants.swift' '?Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsFindingTests.swift' '?Tests/ZTronLPLivenessTests/L1CancellationTests.swift'`
  plus any other file the step had to change. Red and green logs go to
  `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/HEU-01.k/`.

## Where the code is

- `Heuristics` (`BranchAndBound.swift` about line 32), its initializer and `.none`.
- `BranchAndBound.search` (about line 240 on): presolve, the creation of `tree`
  (`SearchTree`, an actor; `tree.stopFlag`, `tree.offerIncumbent(objective:x:node:source:reportedObjective:)`
  in `SearchTree.swift` about line 601, which returns the events to emit), the section
  `// MARK: Root LP` with `engine.solveRoot` and its `catch` of a `StopSignal`, the sink
  (`await sink.emit(.newIncumbent(…))`), `deterministic`, `seed`, `context.resolvedThreads`.
- `IncumbentRule.admits(_:on:feasibility:)`: the one test a point must pass.
- `TreeSearch.currentCutoff()` and `applyReducedCostFixing(_:into:cutoff:skipping:)`
  (`TreeSearch.swift` about 101 and 384), for step 6.
- `WorkGate` (deadline, `stopFlag`, `tick()`, `check()`), `StopSignal`.
- `Tests/ZTronLPLivenessTests/L1CancellationTests.swift` and `LatencyBounds`, for step 8.

## What each step must not break

- **Every existing search changes at steps 3 and 4**, because the two new heuristics are on
  by default: an earlier incumbent changes nodes, LP iterations and incumbent histories of
  tests that record them. So, **before step 1**, run `swift test` for the targets
  `ZTronLPBranchAndBoundTests` and `ZTronLPLivenessTests` once in your copy and keep the
  list of failing tests (`before.failures`; the package has findings suites that fail on
  purpose). After steps 3, 4, 5 and 6 run them again and list every test whose result
  changed, with what moved (a recorded number, an answer, a time). You re-record nothing
  that is not yours and repair no other group's test: the list goes into the report. An
  answer that changes (status, optimal objective) is never "a record that moved": it is a
  defect, with its failing test.
- **`.none` is the search before this group**, bit for bit: same nodes, LP iterations,
  incumbent history. Step 7 tests it against numbers recorded before step 1
  (`kit/records-HEU-01-none.md`, written by the session); keep it true at every step.
- **Deterministic mode** stays byte-identical from run to run and does not depend on the
  thread count or on timing: the heuristics there are bounded by work, never by a clock,
  and their events reach the sink in one order.
- **Default mode**: no data race, no new `@unchecked Sendable`, `Scripts/lint.sh` holds; the
  child task is joined on every path out of `search` (an answer, a throw, a cancellation);
  a stop (`tree.stopFlag`, the deadline, a cancelled task) ends the child within the
  latency the package promises (`LatencyBounds`).
- **Nothing is claimed that is not checked**: a point from a heuristic becomes an incumbent
  only through `admits`, on the model the tree searches (say which model that is: the
  presolved `lp` in the original column space, and which objective value goes where:
  `offerIncumbent` takes two).

## Points the rows leave open (settle each as COMMON.md says, and report it)

- **01.1** What `effort` ≤ 0, infinite or NaN means. Whether `.none` also sets `pump` and
  `effort` (the row: "turns every heuristic off").
- **01.2** The order of offers within and between the two heuristics; whether a candidate
  that `admits` refuses is offered (the row's test says each offered point passes it);
  what `offer` returns or whether a stop is read between candidates.
- **01.3** "To its budget": the budget is work, as `FeasibilityJump.budget(lp:effort:)` has
  it; the seed is the search's seed. Where the heuristics' events sit relative to the root
  LP's events.
- **01.4** "On one of the solve's threads": what happens with one thread (the row does not
  say; §8.5 says "one child task while the root LP is solved"). "Awaited after the root
  LP": §8.5 gives the task until its effort budget ends, then it is joined. Say what bounds
  that wait in seconds on a large model and what a deadline does to it.
- **01.5** What the answer's bound and gap are when the root LP never finished; what the
  root analysis is (today: the engine run again under the same stop).
- **01.6** "Within the gap": the tree's own rule for it (`boundWithinGap`), not a new one.
  Reduced-cost fixing at the root needs the root's reduced costs and the incumbent's
  cutoff: say what is fixed where (the root node's changes, the model, the tree's global
  bounds) and why later nodes see it.
- **01.8** Known before you start (§13.17 item 54 (i) and (j)): in a debug build one step of
  Feasibility Jump on a model of 200,000 nonzeros takes longer than the latency bound. If
  the case cannot pass in debug, say so with the measurement; do not widen `LatencyBounds`
  and do not weaken the case.

## The report for a step

As COMMON.md says, for the one step: seconds, snapped or not, the declarations as written
(public ones word for word: they go into the specification's appendix), the tests with red
and green counts, anything beyond the row's letter, the tests of other groups that changed
(see above), and the mutants you ran with what kills them. Add what you read in HiGHS, if
anything (`highs/mip/HighsMipSolver.cpp`, `HighsMipSolverData.cpp`: where it runs
Feasibility Jump relative to the root LP and what it does with the point).
