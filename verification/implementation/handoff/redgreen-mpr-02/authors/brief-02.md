# Brief: group MPR-02 (branch and bound on the reduced problem), steps 1 to 8

You build the eight steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing)
in a scratch copy. You are the author the specification's rows name (Fable 5.2 at xhigh
effort; step 7 is a test-only step the row gives to Fable 5.2 at high effort: you write it
too). The owner is away and has said to go on without asking: **do not stop to ask.** Where
a row's letter does not hold on the code, take the reading nearest to the row that is safe
(never a wrong answer, never a healthy case refused), build it, and put it first in your
report as an open choice with the other reading named. Stop only where every reading would
build on an unproved mathematical claim, or where a step is not green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr02`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, group MPR-01 in; built, debug and release).
  `S/base` is the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`). Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the
  specification is `SPECIFICATION-v0.2.md` there; design §7.7 "The search on the reduced
  problem", §4.1 for the incumbent rule; the rows in §12 under "MPR-02";
  `verification/implementation/NOTES.md`, the last two sections, for what the presolve does
  since 2026-12-22 and what group MPR-01 decided). No git command that changes anything. No
  downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh MPR-02.k`. Finish a
  step before you start the next; do not go back into an earlier step's code after its kit
  except to build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end. (Step 8's corpus run in a release build is long by itself: its clock is
  the writing of the test, not the run.)
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/MPR-02.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPBranchAndBoundTests/ReducedSearchTests.swift` (suite
  `ReducedSearchTests`). Commands: `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.ReducedSearchTests`;
  at each kit that filter passes in full. After steps 3 and 7 run the whole target
  (`--filter ZTronLPBranchAndBoundTests`, about two minutes; log `S/logs/bb-after-02.k.log`)
  and compare failing names with before:
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` against
  `S/logs/bb-names-before.txt` (names that fail on purpose: findings kept red; two tests of
  Feasibility Jump with a wall-clock deadline come and go with the machine's load).
  `swift build --build-tests` once after step 1 (a new parameter must not break a caller).
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal like `1e-9` may stand only in a file named `Constants.swift`
  (tests are exempt as the existing tests are).
- Build what the rows say. Add nothing they do not ask for (no new option beyond the
  row's, no switch, no statistic). **The default stays `.boundsOnly`: a default run of
  branch and bound must not change by one bit** (a test of yours says so on a few models:
  same `primal`, `nodesProcessed`, `lpIterations` as before the group, with
  `deterministic: true`).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on** (`MILPReduction.lean`, `BoundRulesAsBounds.lean`,
  `SlackColumns.lean` are the presolve's).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPBranchAndBoundTests/ReducedSearchFindingTests.swift`
  (suite `ReducedSearchFindingTests`), its red output in `S/logs`, named in the report, no
  repair. Known and not to be reported again: `ReduceMILPFindingTests` (Core): on one
  constructed model the expanded optimum of a `.reduceMILP` presolve misses a removed row by
  0.05. Step 3's admission on the original is the net under it: **write a test that runs
  that model through the search with `presolve: .reduce`** and says what the search answers
  (it must not return a point that misses the row beyond the incumbent rule's tolerance; if
  it answers something else that is wrong, such as "infeasible" for a feasible model or a
  worse optimum than `.boundsOnly` finds, that is a finding test, not a repair).
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-02.md`, so a stop loses
  nothing. **Your final message is at most 60 lines**: open choices first, then per step one
  or two lines (clock, tests red/green, what was built), findings, names against before,
  what you did not check. Everything longer is in the report file.

## The rows (specification v0.2, §12)

*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `TreeSearch.swift`,
`Tests/ZTronLPBranchAndBoundTests/ReducedSearchTests.swift` (new),
`Tests/ZTronLPIntegrationTests/CorpusTests.swift`. Design: §7.7.

| Step | Do | Done when |
|---|---|---|
| MPR-02.1 | `public enum MILPPresolve: Sendable, Hashable { case boundsOnly, reduce }`; `BranchAndBound.presolve` and the `presolve:` parameter (after `cuts:` when it exists, else after `heuristics:`) in both initializers, default `.boundsOnly`. | `thePresolveModeDefaultsToBoundsOnly` passes; every existing call site compiles unchanged. |
| MPR-02.2 | `search` with `.reduce`: `Presolve.run(problem, mode: .reduceMILP, options: .init(rules: .milp))`; tree, workers and heuristics are built on `pre.reduced`; the answer's `primal` is the incumbent through `expandPrimal`. | `reduceAndBoundsOnlyAgree`: on 50 small MILPs both modes give the same status and objective to 1e-9, and the point has `maxViolation` ≤ 1e-9 on the original. |
| MPR-02.3 | Admission on the original (§4.1): in `TreeSearch.offer`, a candidate is expanded and must pass `IncumbentRule.admits` on the original problem before `SearchTree.offerIncumbent`; a refused point is dropped and counted in one warning. | `everyIncumbentIsAdmittedOnTheOriginal`: on the 50 MILPs every point of `incumbentHistory`, re-expanded, passes `IncumbentRule.admits` on the original; no warning is present. |
| MPR-02.4 | Objectives are the original's: `.newIncumbent`, `incumbentHistory`, `objectiveValue` and `bound` include the constant of the removed columns. | `eventsCarryTheOriginalObjective`: on a model with a fixed column of cost 5 at value 2, every reported objective equals `problem`'s objective at the expanded point to 1e-9. |
| MPR-02.5 | The root analysis for `.reduce`: its point expanded, duals and reduced costs `nil`, one warning "the root analysis describes the presolved relaxation"; `finalBasis` is the reduced basis through `expandBasis`. | `theRootAnalysisDescribesThePresolvedRelaxation`: `root.primal` has `problem.n` values, `root.dual` is `nil`, the warning is present, `finalBasis` has `problem.m` basic columns. |
| MPR-02.6 | Outcomes of the presolve: `.infeasible` answers `.infeasible`; an unbounded column answers `.infeasibleOrUnbounded` with a warning; `.solved` answers `.optimal` with the expanded point after admission. | `presolveOutcomesBecomeStatuses` on three hand-built models, one per outcome. |
| MPR-02.7 | Test only: determinism. | `reducedSearchIsDeterministic`: twenty runs with `deterministic: true` and `presolve: .reduce` on a small MILP give identical `primal`, `nodesProcessed` and `lpIterations`. |
| MPR-02.8 | Corpus test with `presolve: .reduce`, both node engines. | `miplib3OptimaHoldOnTheReducedProblem`: the ten MIPLIB 3 instances reach their published optima in release (`swift test -c release --filter CorpusTests`). |

Things to settle by reading before step 1 (each answer in the report):

1. The search runs `Presolve.run` in two places today (`BranchAndBound.swift` near 267 and
   634, the second for `rootCuts`). With `.reduce` the cuts (§6), the heuristics (§8), the
   pseudocosts and every bound change live in the reduced column space. Which callers of
   the tree read `problem` (the original) by index today: events, `incumbentHistory`,
   warm starts given by the caller, `BranchAndBoundAnalysis.root`, the cut loop, the
   heuristics' rounding? Each must read the reduced problem or go through the presolve's
   maps; a caller's warm start in the original space is the row's business only where a
   row says so (if a start is accepted today, say what `.reduce` does with it: ignoring it
   with a warning is the safe reading).
2. Row 2's test compares with the objective of the original at the expanded point; the
   reduced problem's constant (`c0`) and the removed columns' costs are step 4's. Until
   step 4 the reported objective may be the reduced one: order the tests so that each step's
   test is red before its step and green after, and say how.
3. `expandBasis` on a `.reduceMILP` result: MPR-01's report (run 3,
   `/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/redgreen-mpr-01/authors/report-01.md`)
   says what it does there. `Presolve.hasDualPostsolve` is false in that mode. If
   `expandBasis` cannot give `problem.m` basic columns on a `.reduceMILP` result as row 5
   asks, say so, build the nearest safe reading (`finalBasis` `nil` with the warning, or
   the basis where it is right), and list it first as an open choice.
4. Row 6: what `.infeasible` and an unbounded column give in mode `.boundsOnly` today, so
   that `.reduce` answers the same statuses on the same models.
5. Row 8: `CorpusTests.swift` has `branchAndBoundCases` and "slow" instances; follow the
   pattern of `miplib3WithCutsPrimalNodes` / `…DualNodes` (and their slow twins). The corpus
   is linked at `PKG/.corpora`. Run it in release
   (`swift test -c release --filter miplib3OptimaHoldOnTheReducedProblem`), log
   `S/logs/MPR-02.8-release.log`; report per instance the optimum, nodes and seconds beside
   the same run with `.boundsOnly`, and what the presolve removed. **An instance that does
   not reach its optimum stays a failing case in the test as the row words it** (do not
   drop it, do not loosen it): report it; if the cause is the known finding or a refused
   incumbent, say which.

## Added when the brief was handed over

- `S/logs/bb-names-before.txt` is the list of the branch-and-bound target's failing names
  from a run in the owner's checkout earlier today (175 names; group MPR-01 changed nothing
  in that target since).
- A review of group MPR-01 runs at the same time in a copy of its own; the machine is
  shared, so a build can take longer than usual. That is no reason to skip a run.
- From MPR-01's step 6: `expandDual` and `expandBasis` do not look at the mode; on a
  `.reduceMILP` result where M1 fired they return the reduced duals and basis unchanged
  (shape right: m duals, m basic entries), which are not optimal for the model
  (`ReduceMILPFindingTests`, two tests red on purpose). So for row 5, `finalBasis` through
  `expandBasis` is a start for an engine, not an optimal basis: build the row as worded
  (m basic columns), say so in the doc comment of `finalBasis` for `.reduce`, and list it
  among the open choices.
