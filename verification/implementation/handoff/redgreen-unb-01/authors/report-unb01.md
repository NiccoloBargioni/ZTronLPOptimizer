# Report of the author: group UNB-01, steps 1 to 5 (2026-12-22)

Paths: S = `/private/tmp/claude-501/s/642156962994/scratchpad/unb01`,
PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`. Logs are in `S/logs`,
kits in `S/kits`. The open choices and the findings of the whole group are in the last
section, which is written after step 5.

## Before step 1 (read, measured; no file of the package changed)

- **The whole target before** (`--filter ZTronLPBranchAndBoundTests`, `S/logs/bb-before.log`):
  1171 tests in 119 suites, 317 issues (28 known), 154 s of tests; 198 names fail or record
  an issue (`S/logs/bb-names-before.txt`). `UnboundedRelaxationTests`: 2 of 2 pass.
- **Lint before** (`S/logs/lint-before.txt`): 9 lines, none in the group's three files.
- **A probe** (a scratch test file in the test target, run once and removed before step 1;
  `S/logs/probe-before.log`):
  - *Where the root's ray is.* On the row's first model (x, y binary, z ≥ 0 integer in no
    row, min −z, x + y = 1) the root analysis is `.unbounded` with the ray (0, 0, 1) for
    `Simplex(.primal)` and `Simplex(.dual)` (`root.primalRay`), and for `InteriorPoint`
    (`root.crossover?.primalRay`: its root analysis is then the dual simplex's that solved
    the root). An engine's `.unbounded` leaves the engine only with a ray that passed
    `rayCheck` on the engine's own problem (`SimplexEngine.unboundedIsVerified`), which for
    the search is the problem after the bounds-only presolve. Under `presolve: .reduce` the
    root analysis is rebuilt by `ReducedRoot.expanded` with `primalRay: nil`. An engine that
    is not the package's has an analysis the search cannot read a ray from. The root is
    always solved cold (`solveRoot`: `warmStart: .none`): no hot-started engine solves it.
  - *Today's answers.* First model: `.infeasibleOrUnbounded`, warning "the LP relaxation is
    unbounded", 0 nodes, 0.2 to 1.1 ms (primal, dual, interior point, `presolveRules: []`);
    under `.reduce` the same status by the record of `Presolve.unboundedColumn` (root
    `.optimal`, no ray). **Second model (2x + 2y = 1): `.infeasible` already today**, by the
    root presolve ("bound tightening found the model infeasible: column x2 has lower bound
    1.0 above upper bound 0.0"), in every engine and under `.reduce`; with
    `presolveRules: []` it is `.infeasibleOrUnbounded`. So the row's test on the second
    model cannot be seen red through the default search: the tests of steps 2 and 3 also
    run it with `presolveRules: []`, where the feasibility search decides.
  - *The 20-column knapsack of step 1* (weights 11 + 37j mod 23, values weight + 17j mod 7,
    capacity half the weights, maximize): the search as it is finds 2 incumbents, both at
    the root (rounding 242, diving 263), 44 nodes; without heuristics 1 incumbent, 53 nodes.
  - *The 16 numbers of "does not change by one bit"* (4 models, cuts `.none` and
    `.default`, `.boundsOnly` and `.reduce`, `deterministic: true`), taken twice, equal both
    times: lines `FP0`, `FP1` of the log.
  - *Today's cost* on the larger models (a 30-binary knapsack plus a free integer column
    that improves; the same with the row as an equality): `.infeasibleOrUnbounded`, 0 nodes,
    1.1 to 1.3 ms.
- **A hazard read off the old suite before any code:** its third model (min −x,
  2x − 2y = 1, x, y ≥ 0 integer, no upper bounds) has an unbounded relaxation and no
  integer point, and no branch-and-bound search ends on it (each branch leaves a box
  without an upper bound). Today the answer comes at once. With the rows built, the
  feasibility search runs until a limit of the caller ends it. See the open choices.

## UNB-01.1 — the search can stop at its first incumbent

Clock: 06:12:55 to 06:14:17 UTC (82 s; builds 45 s red, 10 s green, in it). Kit
`S/kits/UNB-01.1` (3 files).

**Tests first** (`UnboundedRelaxationTests`): `theSearchCanStopAtItsFirstIncumbent` (the
row's), `theTreeClosesAtItsFirstIncumbent` (the tree alone). Red against a stub that had the
names and nothing behind them: 13 issues in the 2 tests (`UNB-01.1-red.log`). Green: 3 of 3
(`UNB-01.1-green.log`); the suite 5 of 5 (`UNB-01.1-suite.log`).
**A confirmation, green before the code:** `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`
(the 16 numbers taken before step 1; it stays in the filter of every step).

**Built.**
- `SearchTree`: the configuration `stopAtFirstIncumbent` (an initializer parameter, last,
  default `false`), `CloseReason.firstIncumbent`. In `offerIncumbent`, with the option: the
  first point is taken and the tree closes with that reason (the stop flag is raised, every
  waiter woken); **a point offered after the first is not taken, a better one included**.
  That second clause is not in the row's letter. Without it `incumbents == 1` does not hold:
  the knapsack's two incumbents both come from the root's expansion (rounding, then diving)
  before any worker asks whether to stop, and with several workers a node in flight can
  offer after the close.
- `BranchAndBound.stopAtFirstIncumbent`: `package var`, default `false`, in no initializer;
  handed to the tree. `.firstIncumbent` maps to `.feasible(stoppedBy: .nodeLimit)`.
- Order in `offerIncumbent`: the close comes before the gap test, so a search with the
  option ends `.firstIncumbent` also where its first point closes the gap; a tree that a
  limit closed before the point came keeps the limit's reason (the first reason wins), and
  the status is the same `.feasible(stoppedBy: .nodeLimit)` for a node limit.

**What the tests show.** With the option, one worker and several: `incumbents == 1`, one
history entry, `.feasible(stoppedBy: .nodeLimit)`, a point `IncumbentRule.admits`, its
objective the history's. Without heuristics the search with the option processes fewer
nodes than the one that proves the optimum. The control without the option: 2 incumbents,
`.optimal`.

**Left for the next steps.** Nothing sets the option yet (step 2). A model without integer
columns has no tree: the option does nothing there and the answer is `.optimal` (step 2
reads the point, not the status).

## UNB-01.2 — the feasibility search

Clock: 06:16:49 to 06:18:27 UTC (98 s; builds 38 s, 9 s, 6 s in it). Kit `S/kits/UNB-01.2`
(3 files: the kit holds every file that differs from the base, so step 1's `SearchTree.swift`
is in it unchanged; the step itself changed `BranchAndBound.swift` and the suite).

**Tests first.** `theFeasibilitySearchDecidesSmallModels` (the row's),
`theFeasibilitySearchStopsAtItsFirstIncumbent`, `theFeasibilitySearchIsSilent`,
`aLimitLeavesTheFeasibilitySearchUndecided`. Red against a stub that answers
`(.undecided, nil)`: 26 issues in the 4 tests (`UNB-01.2-red.log`). The first red run
(`UNB-01.2-red-first.log`, 27 issues) showed a premise of my own test to be wrong, not the
stub: an engine without checked bounds still ended at its first incumbent, because the probe
an engine inherits from the protocol hands a child the objective its LP claims as a bound
(as its doc says) and a zero cost closes the gap with it; the test now branches with
`.mostFractional` (no probes) and the premise holds (91 LPs with the option, 225 without).
Green: 6 of 6 (`UNB-01.2-green.log`); the suite 10 of 10 (`UNB-01.2-suite.log`).
**Confirmations, green before the code:** `theFeasibilitySearchsOwnRelaxationIsNeverUnbounded`
(below) and `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`.

**Built.** `package enum FeasibilityOutcome { feasible, infeasible, undecided }` and
`BranchAndBound.feasibilitySearch(_ lp:context:) async throws -> (FeasibilityOutcome, [Double]?)`
(internal): a copy of the strategy with `stopAtFirstIncumbent` set, solved on
`lp.withObjective(zeros)` under `context.silenced()`.
- `.feasible` with the point: the run returned a point, **whatever its status** (the point
  decides, not the status: a run that a limit ended with an incumbent has a point), **and
  `IncumbentRule.admits` it on `lp` as handed in**, at the engine's feasibility tolerance.
  The search with `.boundsOnly` admits its incumbents on the problem after its presolve, so
  the test on `lp` itself is a second one, not a repetition. A point that is not admitted is
  `.undecided`.
- `.infeasible`: the run ended `.infeasible` without a point. `.undecided`: every other end.
- **What is handed on of the caller's limits.** `SolveContext` carries the time limit
  (seconds from the call), threads, memory budget, accelerator, warm start and the listener.
  The function uses the context as it is, less the listener: the time limit counts from the
  call (step 3 hands in what is left of the search's deadline), the memory budget and the
  threads are the caller's. The node limit is not in the context: it is the strategy's
  `nodeLimit`, which the copy keeps whole (the outer search has processed no node of a tree
  when it asks). Cancellation: the run is awaited in the caller's task and sees it.
- **It does not call itself.** No ray passes `rayCheck` on a problem with zero costs (the
  objective test needs cᵀr below zero), at any tolerance; the simplex engines therefore
  never leave a run on it with "unbounded", and step 3 runs the feasibility search only
  behind a ray that passed. Said in the function's doc; the confirmation test checks it on
  6 models (relaxation `.optimal`, the given problem's ray refused at tolerances 0, the
  default and 1, the root of a search on the zero-cost problem not unbounded).

**What the tests show.** First model `.feasible` with an admitted point, second `.infeasible`:
primal, dual, interior point, `.reduce`, cuts on, `presolveRules: []` (there the tree and not
the presolve decides the second model). The 30-binary knapsack with a free improving integer
column, and its subset-sum variant: a point. Silent: 0 events at the caller's listener. Node
limit 1, time limit 0, a cancelled task: `.undecided`, with the same search without the limit
finding a point.

**Left for the next steps.** Nothing calls the function (step 3). The remaining time is the
caller's to hand in (step 3). The outcome carries no node or iteration count of the run.

## UNB-01.3 — behind a ray that passes, the search for a point decides

Clock: 06:20:54 to 06:22:11 UTC (77 s; builds 13 s and 31 s in it). Kit `S/kits/UNB-01.3`.

**Tests first.** `anUnboundedIntegerModelIsAnsweredUnbounded` and
`anUnboundedRelaxationWithoutIntegerPointsIsInfeasible` (the row's two),
`withoutARayThatPassesTheAnswerIsTheOldOne`, `aLimitOfTheCallerLeavesTheOldAnswer`. No stub
was needed: the tests compile against step 2's code, which is the search as it was. Red: 29
issues in the 4 tests (`UNB-01.3-red.log`). Green: 5 of 5 with the confirmation
`aModelWhoseRelaxationIsNotUnboundedDoesNotChange` (`UNB-01.3-green.log`); every test of the
suite but the old one, 13 of 13 (`UNB-01.3-new-tests.log`).
**Confirmation inside a test:** the first assertion of
`anUnboundedRelaxationWithoutIntegerPointsIsInfeasible` (the second model with the default
rules is `.infeasible` by the root presolve, before the group and after).

**Built**, in `search`, case `.unbounded` with integer columns:
1. `unverifiedRootRay(_:on:reduced:)`: the ray is `(root as? SimplexAnalysis)?.primalRay`, or
   for the interior point as node engine `root.crossover?.primalRay` (the dual simplex that
   solved its root). **`problem.rayCheck(ray)`, default tolerance, on the problem as given**
   (the row writes `lp`; in `search` that name is the problem after the presolve, and the
   brief asks for the problem as given). In a search on a reduced problem the ray is not
   read at all.
2. No ray that passes: `.infeasibleOrUnbounded`, the old warning "the LP relaxation is
   unbounded", **and a second warning that says why** and ends "; the model was not searched
   for a feasible point": the root LP is the presolved problem's (`.reduce`); the root
   analysis holds no ray; the ray does not pass (with the excess).
3. A ray that passes: `feasibilitySearch(problem, context:)` with the caller's context whose
   time limit is `deadline.remainingSeconds` (what is left of this search's deadline; `nil`
   without one). Then §9.5's table: a point: `.unbounded` (the answer's point, history and
   warning are step 4's); no point: `.infeasible` **with one warning** ("the LP relaxation is
   unbounded, and a search of the model with every cost set to zero found that it has no
   feasible point"; not in the row: without it the answer `.infeasible` stands beside a root
   analysis that says `.unbounded`); undecided: `.infeasibleOrUnbounded` with the old warning
   alone.
4. `.feasible` counts only with a point in hand (`case (.feasible, .some)`); without one the
   answer is the undecided one.

**What the tests show.** First model `.unbounded`: primal, dual, interior point, plain
(most fractional, no heuristics), cuts on, no presolve rule; the two larger models, the old
suite's two unbounded models, `band`. `.infeasible` through the search for a point: the
second model without presolve rules (three engines) and `parityWithAFreeColumn` with them.
No ray that passes: `.reduce` on `band` (premise checked: no record of a column, integer
columns left), an engine whose root analysis has no ray, one whose root analysis has (0, 1, 0):
the old answer, both warnings, and the engine was handed 1 LP (the root); the same engine
with its ray: `.unbounded` after more than 1. Limits: a node limit of 30 on the model no
search ends on: old answer, old warning alone, more than 1 LP; a time limit of 0.5 s: the
same, back after 0.4 to 10 s.

**The old test of the suite.** `anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded` is red
from this step on, as the brief foresaw, and **without a limit it does not end**: the search
for a point of its third model (2x − 2y = 1, x, y ≥ 0 integer) branches forever. I gave it a
time limit of one minute (`@Test(.timeLimit(.minutes(1)))`, with the `@available` the trait
needs) and changed nothing else of it; that is an edit of an old test before step 5, made so
that a reviewer who runs the suite on this kit gets a red test after a minute and not a
search that spins. Run once after the kit (`UNB-01.3-old-test.log`): 23 issues, "Time limit
was exceeded: 60.000 seconds", 64 s.

**Left for the next steps.** The `.unbounded` answer has no point, no history entry and no
warning (step 4). No test seam for the undecided case (step 5); the old test's expectations
(step 5). Not shown by a test: that the ray is checked on the problem as given and not on
the presolved one (on every model I ran the two agree: a sound bounds-only presolve leaves a
ray of its problem a ray of the given one), and that the time handed on is what is left and
not a fresh limit (they differ by the root's milliseconds here).

## UNB-01.4 — what the answer `.unbounded` carries

Clock: 06:24:39 to 06:26:10 UTC (91 s; builds 9 s and 48 s in it). Kit `S/kits/UNB-01.4`.

**Tests first.** `theUnboundedAnswerCarriesAPointAndARay` (the row's),
`theUnboundedAnswersEventsAreTheOuterSearchs`. No stub: red against step 3's code, 41 issues
in the 2 tests (`UNB-01.4-red.log`). Green: 4 of 4 (`UNB-01.4-green.log`); every test of the
suite but the old one, 16 of 16 (`UNB-01.4-new-tests.log`).
**Confirmations, green before the code:** `theExactRayTestAgreesOnTheSuitesModels` (a
measurement, below) and `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`.

**Built**, in the case `(.feasible, point)` of step 3:
- `primal` is the point of the search for a point (admitted on the problem as given, in
  `feasibilitySearch`); `objectiveValue`, `bound` and `gap` are `nil`; `violation` is
  measured at the point on the problem as given, as for every answer with a point.
- `incumbentHistory` has one entry: the model's objective at the point (its own sense),
  node 0, the seconds of the outer search, source `"feasibility"`; `incumbents == 1`.
- One warning: "the LP relaxation is unbounded and the model has a feasible point: a
  feasible point (the answer's primal) and an improving ray of the relaxation (in the root
  analysis; it passes CompiledLP.rayCheck on the problem as given) prove the model
  unbounded". The old warning is not in this answer.
- `root.primalRay` is the ray that passed (the root analysis is the engine's; for the
  interior point it is `root.crossover?.primalRay`).
- Doc comments of `IncumbentEvent.source`, `lpIterations` and `incumbentHistory` say it.

**Readings where the row is silent** (conventions of the LP engines' `.unbounded`: a point,
a ray, no objective, no bound, `hasSolution` false):
- **An `.newIncumbent` event is sent for the point** (objective, node 0, source
  "feasibility"), before `.finished`: every entry of a history has its event in this
  search (the linear-program path sends one too). The other reading: no event, since the
  status has no solution.
- **`nodesProcessed`, `nodesOpen` and `lpIterations` are 0**, as for every answer given
  before the tree (the doc of `lpIterations` said so for an unbounded root): the nodes and
  iterations of the search for a point are not reported anywhere. `feasibilitySearch`
  returns the outcome and the point only, as the row writes it. The other reading: add them
  (the function would have to return them).

**What the tests show.** All of the above on the first model (primal, dual, interior
point), on the maximized knapsack and subset sum with a free column, on the old suite's two
unbounded models and on `band`. Events on the subset sum, whose search for a point has
nodes and incumbents of its own: `.started` once and first, one `.newIncumbent`
("feasibility", node 0, the objective at the point), `.finished(.unbounded)` once and last,
nothing else.

**The tolerance, measured** (`theExactRayTestAgreesOnTheSuitesModels`): on the suite's 9
models with an unbounded relaxation, 18 root rays (primal and dual simplex): `rayCheck` at
the default tolerance and at tolerance 0 agree on 18 of 18 (all pass both). The two readings
differ on 0 of my models.

**Left for step 5.** The test seam and its test; the old test's expectations (it is still
red, under its one-minute limit).

## UNB-01.5 — the limit case by a test seam; the suite brought up to date

Clock: 06:26:56 to 06:28:42 UTC (106 s; builds 65 s and 12 s in it: the first was slow,
other copies were building). Kit `S/kits/UNB-01.5`.

**Test first.** `aLimitLeavesTheOldAnswer` (the row's). Red against a stub that has the
property and reads it nowhere: 12 issues (`UNB-01.5-red.log`). Green: the whole suite,
`swift test --filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests`, 18 of 18
(`UNB-01.5-green.log`; again after the closing measurements, `UNB-01.5-suite-final.log`).

**Built.**
- `BranchAndBound.feasibilityOutcomeOverride: FeasibilityOutcome?`: `package var`, `nil`, in
  no initializer. In `search`, behind a ray that passed: where it is set, the search for a
  point is not run and the outcome is the override's, **without a point**. `.undecided`:
  `.infeasibleOrUnbounded` with the old warning alone. `.infeasible`: `.infeasible` with its
  warning. **`.feasible`: the undecided answer**, because the seam has no point to show and
  nothing is called unbounded without one (`u5c_point_must_be_integer`). The other reading
  of `.feasible` (run the search and force its outcome) the row does not ask for.
- The override is read only behind a ray that passed: without one the answer is the
  fallback's, whatever the override.

**What the test shows.** First model, override `.undecided`: `.infeasibleOrUnbounded`,
warnings exactly ["the LP relaxation is unbounded"], no point, objective, bound or gap, no
history, the root `.unbounded` with a ray that passes; the listener sees `.finished` once,
last, with that status, and no incumbent; the engine was handed 1 LP (the root). Control:
the same model without the override is `.unbounded`. `.infeasible` and `.feasible` as above.

**The suite's older expectations.** The old test is now
`anUnboundedRelaxationIsDecidedWhereTheSearchForAPointEnds` (renamed: its old name said the
opposite): its two models with a point are `.unbounded` with an admitted point and the
proof's warning, on the four strategies it ran before; its third model keeps
`.infeasibleOrUnbounded` **under a node limit of 50**, which the test now sets (without a
limit no search ends on it). The one-minute time limit of step 3 is gone. The suite's doc
comment says what the search does since the group. `withoutIntegerColumnsOrWithABoundTheAnswerIsDecided`
is unchanged and green.

## After step 5: the whole target, the other targets, the measurements

**The whole target** (`S/logs/bb-after.log`): 1187 tests in 119 suites (16 more: the
suite's), 387 issues (28 known), 126 s. Names: 206 against 198 before
(`bb-names-after.txt`); none left the list; 8 are new, all of them tests of other files
whose expectation the group changes (below). Issues per test and line before and after
(`bb-issues-before.txt`, `bb-issues-after.txt`): the only differences are those 8 names'
70 issues; no other test gained or lost one.

**Tests of other files whose expectation changed** (none edited):
1. `BranchAndBoundTests.infeasibleAndUnboundedModels` (line 112): expected
   `.infeasibleOrUnbounded` on `open` (min −x − y, x − y ≤ 1, integers); gets `.unbounded`.
2. `UnverifiedRootClaimTests.aTrueClaimOfTheRootStands` (line 145; 60 issues = 20 models ×
   3 engines): expected `.infeasibleOrUnbounded` with an integer column; gets `.unbounded`.
3. `ReviewMPR02GroupTests.aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`
   (line 685): expected `.boundsOnly` to answer `.infeasibleOrUnbounded` with the old
   warning; gets `.unbounded` with the proof's warning. (`.reduce` answered `.unbounded`
   there before; the two modes now agree on this model.)
4. `ReviewMPR02Step6Tests.theRecordIsReadInTheOriginalColumnsUnderMaximization` (line 135):
   the same expectation for `.boundsOnly`; gets `.unbounded`. Its `.reduce` assertions
   (the record of `Presolve.unboundedColumn`: `.infeasibleOrUnbounded`) still hold: on this
   model the two modes now differ.
5. Four tests that compare a search with a presolve rule against one without, by status
   and then by the objective at the two points. Before, a model with an unbounded
   relaxation had no point on either side; now both sides answer `.unbounded` with a
   feasible point each, the points differ, and the test counts the model as differing:
   - `BoundTighteningReviewProbeTests.theDefaultSearchAnswersAsWithoutM1OnMixedModels(_:)`
     (line 193): expected `[119, 191]`; gets `[60, 119, 191, 198, 216]` (primal),
     `[28, 119, 120, 191, 216, 295]` (dual).
   - `BoundTighteningToleranceSwitchAnswerTests.theRowsReadingAnswersAsWithoutM1OnMixedModels(_:)`
     (lines 115, 119; dual): expected `[191]` and no point on a differing model; gets
     `[120, 191]`, seed 120 with a point on both sides.
   - `ReviewPRE22SearchConfirmationTests.theDefaultSearchAnswersAsWithoutM2OnMixedModels(_:)`
     (line 71): expected `[20234]`; gets 23 seeds (primal), 24 (dual), 20234 among them.
   - `ReviewPRE22SearchConfirmationTests.maximisedModelsAnswerAsWithoutM2` (line 171):
     expected none; gets 7 seeds.
   In every new line of these four (60 lines of the log) **both sides answer `.unbounded`**:
   no pair of `.unbounded` against `.infeasible` on the tests' 750 random mixed models
   (seeds 10000–10299, 20000–20299, 30000–30149). The violations printed with the points
   are at most 3.0e-8, but for one: seed 20084 without M2, 6.1e-5 on a row (a model of
   large numbers, objective 1.6e6 at the point; the point is one the incumbent rule admits
   on the problem as given, as every incumbent is). The tests need the comparison of
   objectives left out where the status is `.unbounded`.

**The other targets.** `swift build --build-tests`: complete, no warning in the group's
files (`build-tests-after.log`). Grep of `infeasibleOrUnbounded` under `Tests` and
`Scripts/miplib/Sources`: outside the branch-and-bound target no test expects it of a
search on a model with integer columns (the hits are interior-point and simplex tests on
linear programs, `SolveTypesTests`' table of statuses, `PortfolioRankingTests`' ranking of
made-up members, a `switch` of the README example; no hit in `Scripts/miplib/Sources`).
I ran the facade's target all the same (`optimizer-after.log`, 69 tests): 2 fail, neither
by the group: `AutomaticPortfolioFindingTests.cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`
(a finding suite) and `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds`,
which **fails on the base files too** (three runs on `S/base`'s three files, three failures,
with other values each time: `optimizer-large-bounds-base-1..3.log`; `Automatic`, max x over
an integer box, answers bound + 1 or + 2 "optimal"; it is group AUT-01's, not searched here).
`Scripts/miplib/run-panel.py` (not run) reads statuses by prefix and already takes
`unbounded` for a model known unbounded and `infeasibleOrUnbounded` for either.

**Lint** after step 5: the same 9 lines as before, none in the group's files.

**What the answer costs** (`cost-after.log`, a scratch test run once and deleted; today's
numbers from `probe-before.log`; debug build, three runs each):

| model | before | after | the search for a point alone |
|---|---|---|---|
| row's first | `.infeasibleOrUnbounded`, 0 nodes, 0.2–1.1 ms | `.unbounded`, 0.5–2.5 ms | 1 node, 1 LP iteration |
| row's second | `.infeasible` by presolve, 0.11–0.17 ms | the same, 0.09–0.19 ms | not run (the presolve answers first) |
| second, no presolve rules | `.infeasibleOrUnbounded` | `.infeasible`, 0.8–1.4 ms | 2 nodes, 3 iterations |
| parity + free column | `.infeasibleOrUnbounded` | `.infeasible`, 1.3–2.5 ms | 5 nodes, 12 iterations |
| knapsack, 30 binaries + z | `.infeasibleOrUnbounded`, 0 nodes, 1.1–1.2 ms | `.unbounded`, 2.6 ms | 1 node, 0 iterations (root heuristics) |
| subset sum, 30 binaries + z | `.infeasibleOrUnbounded`, 0 nodes, 1.3 ms | `.unbounded`, 58–69 ms | 106–124 nodes, 335–378 iterations (deterministic: 45 nodes, 151 iterations, 31 ms) |
| old suite's third (no integer point, no upper bounds) | `.infeasibleOrUnbounded`, 0.14–0.49 ms | **no end without a limit**; with a time limit of 5 s: the old answer after 5.0 s | runs to the limit |

The last row through the facade (`facade-after.log` against `facade-base.log`, a scratch
test run on the step-5 files and on the base files, then deleted): `Automatic()` on that
model answered in 0.14–0.35 ms before and takes the whole time limit now (5.0 s of 5), as
`BranchAndBound()` does; on the first model `Automatic()` now answers `.unbounded`.

**Cancellation** (same probe): a search cancelled 0.2, 1 and 3 s into the search for a
point of the third model returns 0.1 to 0.2 ms later with `.infeasibleOrUnbounded` and the
old warning; in a task cancelled before the call every engine answers
`.noSolution(stoppedBy: .cancelled)` in under 0.3 ms. So the 4 s between the one-minute
limit and the end of the old test in step 3 were not the search's (the test library's own
handling); no finding there.

## Open choices (each built in the reading named first)

1. **No limit of its own on the search for a point** (the rows give none). On a model with
   an unbounded relaxation, no integer point and integer columns without upper bounds
   (2x − 2y = 1) the search does not end; before the group the answer came at once, and
   `Automatic()` is affected the same way. With a caller's time or node limit, or a
   cancellation, the old answer comes back. Other reading: a budget of the search's own
   (nodes or seconds, a constant), after which the old answer. Not built: the rows ask for
   none, and a budget would refuse models the search can decide.
2. **At a limit the status is `.infeasibleOrUnbounded`** (row 5, §9.5), also for a time
   limit and a cancellation that end the search for a point, with the old warning alone:
   the answer does not say that a search was cut short. Other reading: `.noSolution(stoppedBy:)`,
   or a second warning.
3. **The ray's tolerance:** `rayCheck` at its default (the row, and what the LP engines'
   `.unbounded` rests on); other reading: `tolerance: 0`, which is all the proof covers
   (`u5a_tolerance_proves_nothing`). They differ on 0 of my 9 models (18 rays).
4. **The ray is checked on the problem as given** (the brief; the row's `lp` is, in
   `search`, the presolved problem). No test tells the two apart.
5. **Under `presolve: .reduce` nothing changes:** the old answer plus a warning that says
   why (no proved map of a reduced ray); the `Presolve.unboundedColumn` path is untouched.
   So `.boundsOnly` and `.reduce` can now differ (`.unbounded` against
   `.infeasibleOrUnbounded`), both true. Other reading: decide there too (needs a ray in
   the given columns and a proof).
6. **With the option of row 1 a tree takes one point and no other** (a better one
   included): needed for `incumbents == 1`; not in the row's letter.
7. **A warning on the new `.infeasible`** and **a second warning in the fallback** (why the
   model was not searched): not in the rows; other reading: none.
8. **The answer `.unbounded`:** an `.newIncumbent` event for the point (other: none);
   `nodesProcessed` and `lpIterations` 0, the inner search's counts reported nowhere
   (other: add them; `feasibilitySearch` would return them).
9. **The seam's `.feasible` gives the undecided answer** (no point to show).
10. **Access:** the option, the enumeration and the seam are `package`; `feasibilitySearch`
    is internal. Interior point: the ray is read from `root.crossover?.primalRay`.
11. **Edits of the old test:** a one-minute limit in step 3 (removed in step 5); in step 5
    a new name and a node limit of 50 for its third model.

## Findings

None in code that is not the group's: `UnboundedRelaxationFindingTests.swift` was not
created. Noted, not the group's to repair: the doc comment of
`SolveStatus.infeasibleOrUnbounded` (`Sources/ZTronLPCore/Solve/Status.swift`, "the search
does not decide which") and `README.md` line 584 say what was true before the group; and
`LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds` fails on the base
(above).

## What I did not check

- No review, no mutation run (not mine to run). Debug builds only; no release run.
- Of the other targets only the facade's tests were run; the liveness, CP-SAT, simplex,
  interior-point, core and integration targets were built, not run. The MIPLIB runner and
  the corpus tests were not run (no corpus in the scratch copy).
- "Does not change by one bit" rests on 16 pinned numbers (4 models, cuts on and off, both
  presolve modes) and on the whole target's unchanged issue counts, not on a proof: the new
  code is reached only in `case .unbounded` of the root's outcome with integer columns, and
  the option of row 1 is `false` everywhere but in the search for a point.
- A ray that passes within the tolerance and not exactly: no model of mine has one.
- A search for a point that returns a point the problem as given does not admit
  (`.undecided` by the code): no test reaches it.
- The time handed to the search for a point is what is left of the deadline: read in the
  code, not told apart from a fresh limit by a test.
- An engine that is not the package's: its root analysis holds no ray the search can read,
  so the old answer and the warning (tested with a wrapped engine that strips the ray).
- Between two runs on the base files and back the three files were copied from
  `S/base` and from kit 5; after it they are byte-equal to kit 5 (compared), the suite is
  18 of 18 and `swift build --build-tests` is complete. Both scratch probes are deleted.

## Step 5b — the eight tests of other files brought up to date (the coordinator's package)

Clock: 06:51:50 to 06:52:10 UTC (20 s; the build and the run 15 s in it). Kit
`S/kits/UNB-01.5b` (10 files: the group's 3 and the 7 test files below). Nothing under
`PKG/Sources` changed. The red run of each test before the edit is in `S/logs/bb-after.log`;
after the edit the eight by filter, 8 of 8 (`S/logs/UNB-01.5b-green.log`).

None of the eight is a finding test of another group: each passed before group UNB-01, and
each stands in a suite of confirmations or probes (`BranchAndBoundBasicsTests`,
`UnverifiedRootClaimTests`, "Review MPR-02 (group): confirmations", "Review MPR-02.6:
confirmations", "PRE-21 review: probes …", "Branch and bound: the switch of M1's tolerance",
"PRE-22 review: confirmations and measurements with the search"). No side expectation of a
finding test was touched.

One line per test (all in `Tests/ZTronLPBranchAndBoundTests/`):
1. `BranchAndBoundTests.swift`, `infeasibleAndUnboundedModels`: was `.infeasibleOrUnbounded`
   on `open`; now `.unbounded`. The test lists what the search answers on the infeasible and
   unbounded kinds of model; the other three models' assertions are as they were.
2. `UnverifiedRootClaimTests.swift`, `aTrueClaimOfTheRootStands`: was
   `.infeasibleOrUnbounded` with the appended column integer (20 models, 3 engines); now
   `.unbounded`. The test checks that a true "unbounded" of the root LP stands at the
   search: it now stands in full with an integer column too; the assertions on the linear
   programs and on the root's ray are as they were.
3. `ReviewMPR02GroupTests.swift`, `aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`:
   was, for `.boundsOnly`, `.infeasibleOrUnbounded` with exactly the old warning; now
   `.unbounded` with exactly the proof's warning. The test is about `.reduce` answering
   `.unbounded` on this model, truly; every `.reduce` assertion is as it was, and the
   `.boundsOnly` line is still the other mode's answer pinned beside it (the modes now agree).
4. `ReviewMPR02Step6Tests.swift`, `theRecordIsReadInTheOriginalColumnsUnderMaximization`:
   the same change of the `.boundsOnly` line. The test checks the record's warning in the
   given columns under `.reduce` (unchanged, still `.infeasibleOrUnbounded` there) and that
   the default search has none of step 6's words: the equality with the one warning of the
   proof still says that.
5. `BoundTighteningReviewProbeTests.swift`, `theDefaultSearchAnswersAsWithoutM1OnMixedModels`:
   the objectives of the two answers were compared whenever both had a point; now not where
   the (equal) status is `.unbounded`. Status and, for every other status, objective are
   compared as before; the list is `[119, 191]` again, unedited, primal and dual.
6. `BoundTighteningToleranceSwitchAnswerTests.swift`, `theRowsReadingAnswersAsWithoutM1OnMixedModels`:
   the same edit; the list is `[191]` again, and "neither answers on the one model that
   differs" holds again.
7. `ReviewPRE22SearchConfirmationTests.swift`, `theDefaultSearchAnswersAsWithoutM2OnMixedModels`:
   the reason "objective" is not taken where both answers are `.unbounded`; the reasons
   "status" and "violation" are as before; the list is `[20234]` again, primal and dual.
8. `ReviewPRE22SearchConfirmationTests.swift`, `maximisedModelsAnswerAsWithoutM2`: the same
   edit as 5; the list is empty again.

**Readings of mine in these edits.**
- **The new warning is compared with the source's own text**
  (`BranchAndBound<Simplex>.unboundedProofWarning`, through `@testable`), where the old
  line held the old warning as a literal. The text itself is pinned by its parts in
  `theUnboundedAnswerCarriesAPointAndARay`. Other reading: the literal (about 270
  characters) in both tests.
- **In test 7 the comparison of violations stays for two `.unbounded` answers too.** It
  does not compare the points: it asks that the default's point misses the model by no
  more than the tolerance wherever the other's does, which a point of an `.unbounded`
  answer is still held to. It adds no seed on the 600 models. Other reading: leave it out
  for two `.unbounded` answers.
- Each edited expectation has a comment that names the group and what the answer was.
- Not touched, noted: `UnverifiedRootClaimTests.findingF1BranchAndBoundWithdrawsATrueClaim`
  (a finding test, red for its own reason before and after) holds
  `expected = integer.isEmpty ? .unbounded : .infeasibleOrUnbounded`; when its finding is
  repaired, the second value will be the old answer.

**After the kit of 5b** (checks, nothing edited): lint gives the same 9 lines as before.
The whole target once more (`S/logs/bb-after-5b.log`; 269 s of tests where the run after
step 5 took 126 s: the machine was loaded by other builds): 1187 tests, 319 issues (317
before the group). Names: 200 against the 198 of before (`bb-names-after-5b.txt`); none
left; the eight are gone from the list; two are new, both wall-clock assertions that
failed under the load:
- `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` (Feasibility Jump; known to come and
  go with the load: 6.2 s after its deadline here);
- **`UnboundedRelaxationTests.aLimitOfTheCallerLeavesTheOldAnswer`, a test of mine from
  step 3** (line 583): it asks that a search under a time limit of 0.5 s is back within
  10 s, and in this run it was back after 15.4 s. The status and warning assertions of the
  same test held. Alone the test takes 0.5 s (suite runs), and in the whole-target run
  after step 5 it passed. **The upper bound of 10 s is a wall-clock bound in a test that
  runs beside 1186 others, and that is a flaw of my test, not shown to be one of the
  search:** the cancellation probe measured 0.1 to 0.2 ms, and the package's own latency
  rule is tested in the liveness target under its harness. I did not edit it: package 5b
  says to touch no other test. The repair I would make: drop the upper bound (keep
  `seconds >= 0.4`, which shows the limit and not an earlier end stopped the search), and
  leave latency to the liveness tests.
Issues per test and line against before (`bb-issues-after-5b.txt`): the only differences
are those two tests' one issue each.
