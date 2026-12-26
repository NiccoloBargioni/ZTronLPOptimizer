# Report: group MPR-02 (branch and bound on the reduced problem), author run of 2026-12-22

Package: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`. Logs: `S/logs`
(S = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr02`). Kits: `S/kits/MPR-02.k`.
Clocks are UTC, from the first file written into the package for the step to its kit. Before
each clock: reading, the plan, and the wording of the step's tests as a draft in
`S/authors/scratch/` (the convention of MPR-01's run 3). Open choices are collected at the
end of this file ("Open choices"), in the order the final message gives them.

## Before step 1

**The scratch probe** (`authors/scratch/MPR02ScratchProbeTests.swift`, copied into the
package for one run on the code as it was, and removed; `logs/scratch-probe-1.log`):

- The family of 50 small models of the tests (`ReducedSearchModels.small(seed)`): the
  bounds-only search ends `.optimal` on all 50; `Presolve.run(mode: .reduceMILP, rules:
  .milp)` ends `.reduced` on 34 (one of them with no integer column left) and `.solved` on
  16, never infeasible, no unbounded column; 195 rows and 307 columns removed in all. A
  search on `pre.reduced`, its point expanded: admitted on the original on 50, the
  bounds-only objective to 1e-9 on 50; the root basis through `expandBasis(_:duals:primal:)`
  has m basic columns on 34 of 34.
- The numbers of the default search before the group, for the test that says the default
  does not move: `small(7)` 1 node, 6 iterations; `small(12)` 3 nodes, 21 iterations;
  `randomMILP(6, 20, 5, 0.7, 3)` 15 nodes, 107 iterations; `randomMILP(6, 20, 9, 0.7, 3)`
  5 nodes, 51 iterations; the points as bit patterns are in the test.
- The model of the known finding (`ReviewPRE22Models.freedThenLoosened`): `.boundsOnly`
  answers `.optimal`, 0.5499999998 at (1.00000005, 0.95, 1, 0.5). `.reduceMILP` keeps
  columns 2, 3 and row 2; the optimum of the reduced problem expands to (1.00000005, 1, 1,
  0.5), objective 0.5, which misses row 0 by 0.05 and is not admitted by the incumbent rule.
- An empty problem (0 rows, 0 columns) is solved by `Simplex` and by `BranchAndBound`
  today (`.optimal`, the constant, an empty point, an empty basis): a `.solved` presolve
  needs no path of its own for the root LP.
- The three hand models of row 6 in mode `.boundsOnly` today: `x + y ≥ 5` over integers in
  [0, 2]² gives `.infeasible` with the warning "bound tightening found the model
  infeasible: …" (root status `.infeasible`, 0 nodes); a column without rows whose cost
  improves forever gives `.infeasibleOrUnbounded` with "the LP relaxation is unbounded"
  (`.reduceMILP` there: outcome `.reduced`, `unboundedColumn == 0`, the column removed);
  a model the presolve solves (`.solved`, expansion (2, 3, 0)) gives `.optimal`, 13.

**The five things to settle**

1. *Who reads the problem by index.* `search` runs one `Presolve.run` (line 267 before the
   group) and everything after it reads `lp`, its result: the tree's pseudocost table
   (`columns: lp.n`), `objectiveStep(of: lp)`, the workers (`makeWorker(lp:)`), the root
   point and reduced costs, the cut loop (`CutLoop.runCutLoop(lp: lp, …)`, whose
   `loop.lp` adds rows and no column), `TreeSearch` (branching, bound changes, rounding,
   diving, reduced-cost fixing, `IncumbentRule.admits(…, on: lp)`), the kernel evaluator.
   With `.reduce` all of these get the reduced problem and need no map. What reads
   `problem` (the original): `.started` (rows, columns, nonzeros of the problem as given,
   unchanged), the record's `violation` (`Violation(of: primal, on: problem)`: the point
   must be the expanded one), and the answer's `primal`, `objectiveValue`, `bound`. What
   goes through the presolve's maps: the answer's point (`expandPrimal`), every candidate in
   `TreeSearch.offer` (step 3), the root analysis's point and basis (step 5).
   `incumbentHistory` and the events carry objectives and node numbers, no point and no
   index. The second `Presolve.run` (line 634, `rootCuts`, a static function for tests with
   no `presolve` parameter) stays `.boundsOnly`: no row asks for it.
   *A caller's warm start:* the search accepts none today (`solveRoot` runs
   `warmStart: .none`; the interior point clears it for its own solve). The context that
   holds it is handed on to `makeWorker` and, when the root LP is stopped, to
   `engine.solve(lp, context:)`. Probe (`logs/scratch-probe-2c.log`): `Simplex.solve` on the
   reduced problem with a basis of the original's shape ignores it ("the warm-start basis
   does not fit the problem and was ignored") and, under a time limit of 0, returns
   `.noSolution(stoppedBy: .timeLimit)` without reading it. So nothing is built for a start:
   none is accepted in either mode, and the engines of the package do not take one of the
   wrong shape. (An engine of a third party that reads `context.warmStart` in `makeWorker`
   gets, with `.reduce`, a start that is not of the problem it is handed: not guarded, said
   here.)
2. *The constant.* The reduced problem carries it: `PresolveWorkspace.c0` takes `c_j·value`
   of every removed column and `assemble()` gives it to `reduced` (`c0: c0`), and the
   engines' objectives and bounds include `c0`. So from step 2 on the reported objective is
   the original's up to rounding, and row 4's test to 1e-9 cannot be red before step 4. What
   step 4 builds is the letter of §7.7 ("its objective is the original one"): the
   incumbent's objective is computed on the original at the expanded point, so that
   `objectiveValue == problem.objective(at: primal)` to the last bit, as in `.boundsOnly`.
   Order of the tests: step 2's test is red through the seam `rootPresolve` (the stub
   returns the bounds-only presolve); step 4 gets a second test of the exact equality, red
   before; the row's test of step 4 is then a confirmation and named as one.
3. *`expandBasis` on a `.reduceMILP` result* returns a basis of the original's shape (m
   basic entries) whatever the mode (MPR-01, run 3; my probe: 34 of 34 with a real root
   basis); where M1 fired it is a start for an engine, not an optimal basis. Built as the
   row words it, with that sentence in the doc comment; listed among the open choices.
4. *Row 6 in `.boundsOnly` today:* see the probe above. `.reduce` answers the same
   statuses on those models.
5. *Row 8:* see step 8.

## Step MPR-02.1 — the parameter (built, kit made)

- **Clock:** 02:35:09 to 02:36:06 (57 s). Kit `MPR-02.1`, 2 files.
- **Tests** (`ReducedSearchTests.swift`, new): `thePresolveModeDefaultsToBoundsOnly` (the
  row: both initializers, the position after `cuts:`, `Hashable`, `Sendable`) and
  `theDefaultSearchIsWhatItWasBeforeTheGroup` (the four recorded runs, with no mode named
  and with `.boundsOnly` named: nodes, LP iterations and the point bit for bit).
  **Red** (`logs/MPR-02.1-red.log`): against a stub whose initializer stores `.reduce`
  whatever it is given, `thePresolveModeDefaultsToBoundsOnly` failed with 4 issues.
  **Green before the code, a confirmation:** `theDefaultSearchIsWhatItWasBeforeTheGroup`
  (it is the guard of every later step, not a test of this one).
  **Green** (`logs/MPR-02.1-green.log`): 2 tests passed.
- **Built:** `public enum MILPPresolve: Sendable, Hashable { case boundsOnly, reduce }`;
  `BranchAndBound.presolve` (public, after `cuts`); the parameter `presolve:` after `cuts:`
  in both initializers, default `.boundsOnly`. `search` does not read it yet; the doc
  comment of `.reduce` says so.
- **Every call site compiles unchanged:** `swift build --build-tests`
  (`logs/MPR-02.1-build-all.log`). **Lint:** the same 7 lines as before
  (`logs/lint-before.txt`, `logs/lint-after-02.1.txt`).

## Step MPR-02.2 — the search on the reduced problem (built, kit made)

- **Clock:** 02:40:16 to 02:41:25 (1 min 9 s). Kit `MPR-02.2`, 2 files. Before the clock:
  two more scratch probes (`logs/scratch-probe-2b.log`, `-2c.log`, `-3.log`; models for
  step 4 and the warm start of the wrong shape), copied in, run once, removed.
- **Tests** (extension "MPR-02.2"): `reduceAndBoundsOnlyAgree` (the row: the 50 models of
  `ReducedSearchModels.small`, gap 1e-9, deterministic; same status, objective to 1e-9, the
  point has the model's column count, whole integer columns, `maxViolation` ≤ 1e-9, the
  record's `violation` is the point's on the model; and the seam: `rootPresolve` with
  `.reduce` is the run of `.reduceMILP` under `Rules.milp` at the engine's tolerances, with
  `.boundsOnly` it keeps every row and column) and
  `aRuleTheCallerSwitchedOffStaysOffInReduce` (see the open choice on `presolveRules`).
  **Red** (`logs/MPR-02.2-red.log`): against a stub of `rootPresolve` that makes the
  bounds-only run whatever the mode, both failed (101 and 51 issues): every expectation on
  the seam, and "something removed on 0 models". The comparisons of the two searches were
  green there, since the stub's `.reduce` is the bounds-only search: without the seam the
  row's test cannot be seen red on a code that ignores the mode.
  **Green** (`logs/MPR-02.2-green.log`): 4 tests passed; "50 models, something removed on
  50, solved by the presolve 16, 195 rows and 307 columns removed in all".
- **Built** (`BranchAndBound.swift`): `rootPresolve(_:tolerances:)` (internal), which
  `search` calls: `.boundsOnly` is the call that stood there, unchanged; `.reduce` is
  `Presolve.run(problem, tolerances:, mode: .reduceMILP, options: .init(rules: …))`. In
  `search`, `reduction: Presolve?` (the presolve of `.reduce` unless it found the model
  infeasible); `lp` was already what tree, workers, cut loop and heuristics are built on.
  The answer's `primal` is the incumbent through `expandPrimal` (the tree's incumbent, and
  the root point where the reduced problem has no integer column, which is also the path of
  a `.solved` presolve: the engines solve a problem of 0 rows and 0 columns).
  The objective is still the reduced problem's (it carries the constant); the admission on
  the original is step 3.
- **Two readings taken** (open choices 4 and 5): the tolerances are the engine's (the row's
  call names none, which would be `Tolerances.default` whatever the engine); the rules are
  `Rules.milp` less what the caller took out of `presolveRules` (the row's `Rules.milp` for
  the default `presolveRules`).
- **Lint:** the same 7 lines.

## Step MPR-02.3 — admission on the original (built, kit made)

- **Clock:** 02:44:34 to 02:45:55 (1 min 21 s). Kit `MPR-02.3`, 3 files. Before the clock:
  scratch probe 4 (`logs/scratch-probe-4.log`: what kit 2 answers on the model of the known
  finding and on the same data as a linear program).
- **Tests** (extension "MPR-02.3"):
  - `everyIncumbentIsAdmittedOnTheOriginal` (the row). `incumbentHistory` holds objectives,
    not points, so the points are read from a search run by hand on the reduced problem
    (`heldIncumbents`: `TreeSearch` with `reduction`, one worker, the order of `search`): the
    incumbent the tree holds after the root and after every node. Each, expanded again,
    passes `IncumbentRule.admits` on the model; no candidate is dropped; the answer of
    `BranchAndBound(presolve: .reduce)` has no warning of a dropped candidate and a point the
    model admits. "50 models, 55 incumbents read after a node of 60 the trees accepted, 0
    candidates dropped" (5 incumbents were replaced within the node that found them and are
    not read).
  - `aCandidateTheOriginalDoesNotAdmitIsDropped`: on `freedThenLoosened`, the reduced
    optimum (1, 0.5) offered to `TreeSearch.offer`: the tree stays empty, the count is 1.
  - `thePointOfTheKnownFindingIsNotReturned` (the test the brief asks for): the same model
    through `BranchAndBound(presolve: .reduce)`: no point, no objective, a numerical
    failure, exactly one warning ("… dropped 4 candidate points that the problem as given
    does not admit"); `.boundsOnly` ends optimal at 0.55.
  - `aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned`: the same data as a linear
    program, which the presolve solves (`.solved`): the expanded point is dropped at the
    root, one warning, a numerical failure.
  - **Red** (`logs/MPR-02.3-red.log`, against a stub in which `TreeSearch` has `reduction`
    and the counter and `offer` reads neither): the last three failed (3, 4 and 3 issues):
    the tree held the point; the search returned `.optimal`, 0.5, at (1.00000005, 1, 1, 0.5)
    and at (1.00000005, 1, 1.5, 0), both 0.05 outside the first row.
    **Green before the code, a confirmation:** `everyIncumbentIsAdmittedOnTheOriginal`: on
    the 50 models no candidate of the reduced search is refused by the model, so the
    admission has nothing to drop there.
  - **Green** (`logs/MPR-02.3-green.log`): 8 tests passed.
- **Built:**
  - `TreeSearch.reduction: Presolve?` (a `var` with the default `nil`, so that the seven
    memberwise calls in other tests compile unchanged) and a lock-free counter
    (`ManagedAtomic<Int>`, read through `refusedCount`). `TreeSearch.offer`: with a
    reduction the candidate is expanded and must pass `IncumbentRule.admits` on
    `reduction.original` at the search's feasibility tolerance before
    `SearchTree.offerIncumbent`; otherwise it is counted and dropped. `SearchTree.swift` is
    not touched (it is not among the row's files).
  - `BranchAndBound.search`: hands `reduction` to `TreeSearch`; one warning with the count
    after the workers (`droppedCandidatesWarning`); where the reduced problem has no integer
    column (the path of `.solved` too) the root's point is expanded and admitted the same
    way.
  - **What a dropped candidate does to the answer** (open choice 1). The node that found it
    is closed as before, and hands over its bound (not the incumbent's number), so nothing
    is claimed below a dropped point. A tree run empty without a point after a drop used to
    mean `.infeasible`; that would be false for the problem as given, so the answer is
    `.numericalFailure(…)`, as for a node point that cannot be resolved
    (`SearchFailure.unresolvedPoint`). The same at the root.
- **The finding seen through the search** (after the kit):
  `ReducedSearchFindingTests.theSearchOnTheReducedProblemAnswersTheModelOfItem57b`, one bare
  failing test, red in `logs/MPR-02.3-finding-red.log`: `.boundsOnly` optimal 0.55,
  `.reduce` a numerical failure after 4 dropped candidates. The cause is the presolve's
  known finding (`ReduceMILPFindingTests`, P2 then P4 through the removed row); not repaired.
- **The whole branch-and-bound target** (`logs/bb-after-02.3.log`): 178 failing names
  against 175 before (`logs/bb-names-after-02.3.txt`): three added, none gone: the finding
  test above, and `aDeadlineEndsTheRun`, `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`
  (the two Feasibility Jump tests with a wall-clock deadline that the brief names).
- **Lint:** the same 7 lines.

## Step MPR-02.4 — objectives are the original's (built, kit made)

- **Clock:** 02:52:00 to 02:53:02 (1 min 02 s). Kit `MPR-02.4`, 4 files (the finding test's
  file of after step 3 is in it).
- **Tests** (extension "MPR-02.4"; models `ReducedSearchModels.fixedColumnOfCostFive`, the
  decimal-cost family of probe 3, and `solvedWithDecimalCosts`):
  - `eventsCarryTheOriginalObjective` (the row): a model with an integer column fixed at 2
    with the cost 5, which the presolve removes (constant 10). `objectiveValue`, every
    `.newIncumbent` event (equal to `incumbentHistory`, entry for entry) and, on the search
    by hand, the number each incumbent was announced with are the model's objective at the
    expanded point to 1e-9; `bound` and every `.boundImproved` event lie between the optimum
    of the model's LP relaxation (above 0, so the constant is in them) and the objective;
    both are the numbers of `.boundsOnly`.
    **Green before the code, a confirmation:** the reduced problem's `c0` already carries
    the constant (`PresolveWorkspace`), and every engine number includes `c0`. To 1e-9 the
    row held at kit 2.
  - `aReportedObjectiveIsTheModelsAtTheExpandedPoint`: the same to the last bit
    (`objectiveValue == problem.objective(at: primal)`, the last history entry, every
    incumbent of the search by hand), `bound <= objective`, and the same for a model the
    presolve solves. **Red** (`logs/MPR-02.4-red.log`, 5 issues): reported 4.4 where the
    model's objective at the point is 4.3999999999999995; two of three incumbents of the
    search by hand; the solved model reported 12.799999999999999 (the reduced constant)
    where the model's objective at the point is 12.8.
  - `aZeroGapClosesWithReduceWhereItClosesWithBoundsOnly`: four models of the family with
    `Gap(relative: 0, absolute: 0)`: the same status and optimum as `.boundsOnly`, no "the
    bound was not used" warning. **Green before the code, a confirmation**, and a guard on
    what the step must not break (see below).
  - **Green** (`logs/MPR-02.4-green.log`): 11 tests passed.
- **Built:**
  - `TreeSearch.offer`: with a reduction, the number of the event and of the history is
    `reduction.original.objective(at: expanded)`. The tree's own objective for the point
    stays the reduced problem's (the number it compares with node bounds), so pruning, the
    gap test and the node counts are what they were at kit 3.
  - `BranchAndBound.search`: `objectiveValue` is `problem.objective(at: point)` with a
    reduction (tree path and the path without integer columns). The reported `bound` is the
    tree's, lowered to the reported objective where rounding left it above (it can only be
    lowered, which claims nothing more); the relative gap stays the tree's.
  - Nothing is built for `.boundImproved`: the tree's bound already includes the constant.
- **Open choice 5** (the row's wording): "include the constant of removed columns" held
  before the step; what the step adds is the exact objective on the model. The other
  reading (leave the reduced problem's sums, equal to 1e-9) needs no code.
- **Lint:** the same 7 lines.

## Step MPR-02.5 — the root analysis (built, kit made)

- **Clock:** 02:56:49 to 02:59:09 (2 min 20 s). Kit `MPR-02.5`, 4 files. Before the clock: scratch probe 5
  (`logs/scratch-probe-5.log`: the roots of the family at kit 4 for three engines).
- **Tests** (extension "MPR-02.5"):
  - `theRootAnalysisDescribesThePresolvedRelaxation` (the row): on the 50 models with
    `Simplex(.primal)` and `Simplex(.dual)` and on the first 12 with `InteriorPoint()`:
    `root.primal` has `problem.n` values, `root.dual` and `root.reducedCosts` are nil, the
    warning is in the answer's warnings exactly once, `finalBasis` has `n + m` statuses with
    `m` basic (and `m` in its list); the root's point is a point of the model's rows and
    bounds with the root's objective (1e-9), and a violation the engine measured is the
    point's on the model. "112 roots, 109 expanded bases with m basic columns, 3
    interior-point roots without a basis" (the three are models the presolve solves: the
    interior point has no crossover on an empty problem, so no basis under either reading).
  - `theExpandedRootBasisIsAStartForAnEngine`: the simplex takes `finalBasis` as the warm
    start of the model's relaxation on 50 of 50 (not ignored) and ends at its optimum: 39
    iterations in all from it, 141 cold. It is not tested to be optimal, and it is not.
  - `aRootStoppedBeforeItEndedIsLeftAsItIs`: time limit 0: `.noSolution`, no root point, no
    duals, the warning once.
  - **Red** (`logs/MPR-02.5-red.log`, against kit 4): 716 + 41 + 1 issues: the root had the
    reduced problem's columns, its duals, no warning; a basis of the reduced shape, which
    the simplex ignored on 41 of 50.
  - **A correction to a test, said plainly.** The first green run
    (`logs/MPR-02.5-green-first.log`) had 50 issues left, all on one line: my guard that
    `.boundsOnly` keeps its root's duals asked for `reducedCosts?.count == lp.n`, which is
    not so under `.boundsOnly` either (it failed 50 of 50 in the red run too, before any
    code). The guard now asks for `dual?.count == lp.m` and reduced costs present. That is
    my wrong reading of the default's shape, not a change of the default.
  - **Green** (`logs/MPR-02.5-green.log`): 14 tests passed.
- **Built** (`BranchAndBound.swift`): `enum ReducedRoot` and its use in `search` (at the
  root, and for a root stopped before it ended). With a reduction: the record's point is
  expanded; a measured violation is measured again on the model; `dual`, `reducedCosts`
  and the rays of a simplex analysis are nil; the basis goes through
  `Presolve.expandBasis(_:duals:primal:)` when it has the reduced problem's shape; the
  crossover analysis of an interior point likewise; one warning, word for word the row's.
  Doc comments on `root` and `finalBasis` say that the basis is a start for an engine and
  not an optimal basis.
- **Open choice 3** stands as written before step 1: the basis is a start only; the rays
  are dropped (the row names duals and reduced costs); an engine that is not the package's
  simplex or interior point keeps an analysis in the reduced shape, with the warning.
  Status, objective, bound and counts of `root` stay those of the presolved relaxation.
- **Lint:** the same 7 lines.

## Step MPR-02.6 — the outcomes of the presolve (built, kit made)

- **Clock:** 03:02:32 to 03:04:14 (1 min 42 s; one build error on the way: a static stored
  property in a generic type, made a computed one). Kit `MPR-02.6`, 4 files. Before the
  clock: scratch probe 6 (`logs/scratch-probe-6.log`: seven hand-built models at kit 5).
- **Tests** (extension "MPR-02.6"; the models are in `ReducedSearchModels`):
  - `presolveOutcomesBecomeStatuses` (the row, three hand-built models): a presolve that
    ends `.infeasible` → `.infeasible`, no point; an empty column that improves forever,
    removed and recorded → `.infeasibleOrUnbounded`, no point, one warning; a presolve that
    ends `.solved` → `.optimal`, 13 at (2, 3, 0), bound 13, admitted on the model.
    **Red** (`logs/MPR-02.6-red.log`, 3 issues, all on the second model): kit 5 answered
    `.optimal`, 1.0 at (0, 1, 0), for a model that is unbounded. **Green before the code,
    confirmations:** the first and the third model (the infeasible presolve leaves the
    search on the problem as given, as before the group; the solved one comes through the
    path of step 3).
  - `anUnboundedColumnInItsOtherShapes`: a recorded column the reduced problem keeps → the
    same status and the same one warning (red: kit 5 said "the LP relaxation is unbounded"
    and not the record's warning); a recorded column where the rest has no point (three
    free columns in a cycle of rows that the presolve does not see through) → `.infeasible`
    (green before: the root LP answered already); the model without integer columns →
    `.infeasibleOrUnbounded` (red: kit 5 answered `.optimal`), where `.boundsOnly` answers
    `.unbounded`. 4 issues red.
  - `aRecordWhoseRayDoesNotPassIsNotTheAnswer`: the empty column with the cost −1e-12: the
    presolve records it, `Simplex.presolveRayHolds` refuses its ray; the search answers
    what `.boundsOnly` answers (status, objective, point, nodes, iterations), with one
    warning, and its root is not said to be the presolved relaxation's. 2 issues red (no
    warning; the root was the presolved one).
  - **Green** (`logs/MPR-02.6-green.log`): 17 tests passed.
- **Built** (`BranchAndBound.search`):
  - After the root LP, under `.reduce`: a recorded `Presolve.unboundedColumn` →
    `.infeasibleOrUnbounded` with the warning "presolve found that column j improves the
    objective forever and that no row holds it: the model is unbounded if it has a feasible
    point and infeasible otherwise"; `.infeasible` where the reduced root LP is infeasible.
  - **Open choice 2, with one thing the row does not name:** the record is checked before
    it is the answer, as §4.1 (revised 2026-12-12) asks of every engine that reads it
    ("presolve's own claim of unbounded is checked like every other"):
    `Simplex.presolveRayHolds` on the problem as given. Where the ray does not pass, the
    search runs with the presolve of `.boundsOnly` (`rootPresolve(_:tolerances:as:)`) and
    says so in a warning. The row's letter alone (no check) would answer
    `.infeasibleOrUnbounded` from an unchecked record; the check costs a second presolve in
    that case and gives the thin-fall model the answer of `.boundsOnly` (`.optimal`), which
    is finding F1 of STB-01 again, not a new one.
  - The model without integer columns gets `.infeasibleOrUnbounded` as the row words it;
    `.unbounded`, which `.boundsOnly` answers there, would need the feasibility of the rest
    read from the reduced root LP (the simplex does that for its own presolve). Not built.
  - `.infeasible` and `.solved` needed no code.
- **Lint:** the same 7 lines.

## Step MPR-02.7 — determinism (test only, kit made)

- **Clock:** 03:04:49 to 03:05:01 (12 s). Kit `MPR-02.7`, 4 files.
- **Test** `reducedSearchIsDeterministic` (the row): 20 runs, each a search of its own, with
  `deterministic: true` and `presolve: .reduce`, on six models: `primal` bit for bit,
  `nodesProcessed`, `lpIterations`, and beside the row's three the status, objective,
  bound, incumbent history (objective bits, node, source) and warnings.
  **Green at once, a confirmation** (the row is a test and asks for no code): "small(7): 1
  nodes, 6 iterations; small(12): 3 nodes, 20 iterations; randomMILP(6, 20, 5): 15 nodes,
  107 iterations; randomMILP(6, 20, 9): 5 nodes, 51 iterations; fixedColumnOfCostFive(7): 8
  nodes, 45 iterations; fixedColumnOfCostFive(9): 9 nodes, 37 iterations"
  (`logs/MPR-02.7-green.log`, 18 tests passed). It was not seen red: no code of the group
  was taken out to see it fail, and no mutation run was made (the brief forbids one). The
  largest tree is 15 nodes; the row asks for no size.
- **The whole branch-and-bound target after step 7** (`logs/bb-after-02.7.log`, 1092 tests):
  178 failing names against 175 before (`logs/bb-names-after-02.7.txt`), the same three as
  after step 3 and none gone: `theSearchOnTheReducedProblemAnswersTheModelOfItem57b` (the
  finding test of this group) and the two Feasibility Jump deadline tests
  (`aDeadlineEndsTheRun`, `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`).
- **Lint:** the same 7 lines.
- The two deadline tests run alone afterwards (`logs/bb-deadline-two-alone.log`):
  `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` passes; `aDeadlineEndsTheRun` fails
  (1213 ms after its deadline against a bound of 800 ms). It calls `FeasibilityJump.search`
  directly, no code of this group, and its own comment says that the debug build fails it.
  The machine's load average was about 7 at the time (other sessions).

## Step MPR-02.8 — the corpus (test written, release run made, kit made)

- **Clock:** the test written and built 03:08:58 to 03:09:06 (8 s; not counted: the debug
  run 03:09:10 to 03:09:54, the release chain 03:10:05 to 03:17:19 of which the build took
  215 s, the kit at 03:18:46). Kit `MPR-02.8`, 5 files.
- **Test** (`Tests/ZTronLPIntegrationTests/CorpusTests.swift`, section "On the reduced
  problem", after the pattern of `miplib3WithCutsPrimalNodes` and its slow twin):
  `miplib3OptimaHoldOnTheReducedProblem` (the six instances of every build) and
  `miplib3OptimaHoldOnTheReducedProblemOnTheSlowInstances` (stein45, lseu, enigma, mod008;
  an optimized build or `ZTRONLP_SLOW_TESTS=1`), each with `Simplex(.primal)` and
  `Simplex(.dual)` as the node engine through `checkOnTheReducedProblem`: status
  `.optimal`, the published optimum to 1e-4 relative (the default gap), a point of the
  model's column count, whole integer columns, the model's rows and bounds, the reported
  objective the model's at the point, the root no worse than the objective. One line per
  run says what the presolve removed, the nodes and the seconds. The limit is the suite's
  `generousLimit`. No instance is left out, for either engine.
- **Release** (`swift test -c release --filter miplib3OptimaHoldOnTheReducedProblem`,
  `logs/MPR-02.8-release.log`): 2 tests passed, **20 of 20 runs `.optimal` at the published
  optimum** (ten instances, two engines), 28 s side by side. No candidate was dropped on
  any instance (the only warning is the root analysis's). **Debug**
  (`logs/MPR-02.8-debug.log`): the six every-build instances, both engines, 12 of 12, 41 s;
  the slow twin is reported as skipped. Green at once: the row asks for a test and no code.
- **Beside `.boundsOnly`** (`logs/scratch-probe-8-release.log`: a scratch probe in the
  integration target, release, run once and removed; one search after the other with
  nothing beside it, so the seconds can be compared; the seconds of the test's own lines
  cannot, its cases share the machine). Every run of both modes ends `.optimal` at the
  published optimum. "det." is `deterministic: true` with the primal engine; the other two
  columns are the default search (as many workers as cores), whose node counts vary from
  run to run. Each cell: nodes / seconds, `.boundsOnly` → `.reduce`.

  | instance | presolve removed (rows, columns) | primal, default | dual, default | primal, det. |
  |---|---|---|---|---|
  | p0033 | 2 of 16, 1 of 33 | 878 / 0.011 → 823 / 0.010 | 466 / 0.005 → 695 / 0.007 | 1566 / 0.038 → 2605 / 0.059 |
  | stein27 | 0, 0 | 4495 / 0.154 → 4255 / 0.149 | 4411 / 0.129 → 4377 / 0.129 | 3710 / 0.553 → 3710 / 0.553 |
  | stein45 | 0, 0 | 51189 / 14.57 → 56750 / 16.85 | 56294 / 13.24 → 55138 / 13.35 | 45575 / 54.11 → 45575 / 53.96 |
  | enigma | 0, 0 | 3578 / 0.108 → 5608 / 0.160 | 5985 / 0.199 → 1360 / 0.053 | 14457 / 0.979 → 14457 / 0.981 |
  | lseu | 1 of 28, 1 of 89 | 37343 / 0.525 → 35016 / 0.419 | 28090 / 0.318 → 28408 / 0.320 | 27046 / 1.202 → 27468 / 1.240 |
  | mod008 | 0, 0 | 3108 / 0.070 → 5660 / 0.126 | 7413 / 0.146 → 6525 / 0.127 | 3286 / 0.289 → 3286 / 0.287 |
  | flugpl | 2 of 18, 2 of 18 | 4678 / 0.038 → 3356 / 0.027 | 5449 / 0.044 → 5149 / 0.041 | 10275 / 0.190 → 11243 / 0.205 |
  | egout | 39 of 98, 70 of 141 | 5102 / 0.147 → 4815 / 0.099 | 5389 / 0.140 → 5235 / 0.096 | 8450 / 1.084 → 8547 / 0.602 |
  | misc03 | 1 of 96, 7 of 160 | 780 / 0.182 → 482 / 0.142 | 725 / 0.167 → 574 / 0.131 | 538 / 0.380 → 627 / 0.412 |
  | p0201 | 20 of 133, 6 of 201 | 676 / 0.177 → 464 / 0.113 | 763 / 0.145 → 556 / 0.113 | 303 / 0.327 → 391 / 0.334 |

  What the table shows and no more: where the presolve removes nothing (stein27, stein45,
  enigma, mod008) the deterministic search is the same search, node for node and iteration
  for iteration. Where it removes much (egout) the deterministic search takes 0.60 s
  against 1.08 s with nearly the same nodes. Elsewhere the two modes are within the spread
  of one run each; one run each is no measurement of a speed-up.
- **The group's suite in release** (`logs/reduced-search-release.log`):
  `ReducedSearchTests` 18 of 18, the debug-recorded numbers of
  `theDefaultSearchIsWhatItWasBeforeTheGroup` included; `ReducedSearchFindingTests` red as
  in debug (the finding).
- **Lint:** the same 7 lines. Nothing of the scratch probes is left in the package.

## Open choices

The rows' letters did not decide these. Each is built in the reading named first; the other
readings are named after it. None is behind a switch (no row asks for one, and the brief
says to offer a switch, not to build it unasked).

1. **A candidate the problem as given does not admit (row 3).** Built: it is dropped and
   counted, one warning gives the count; the node that found it hands over its bound, so no
   claim is made below the dropped point. A search that ends without any point after a drop
   answers `.numericalFailure`, not `.infeasible`; the same for a model the presolve solves
   (or one without integer columns) whose expanded point is refused. Other readings: answer
   `.noSolution(stoppedBy: .searchExhausted)`; or run the search again with `.boundsOnly`
   when a candidate was dropped, which would give `freedThenLoosened` its optimum 0.55 (the
   model of the presolve's known finding, on which `.reduce` now has no answer:
   `ReducedSearchFindingTests`, one failing test).
2. **The record of an unbounded column is checked before it is the answer (row 6).** Built:
   `Simplex.presolveRayHolds` on the problem as given (§4.1 as revised on 2026-12-12 asks it
   of the engines that answer `unbounded` from the record); where the ray does not pass, the
   search runs with the presolve of `.boundsOnly` and a warning says so. The row's letter
   has no check. With a checked record the answer is `.infeasibleOrUnbounded` with a
   warning, also for a model without integer columns (`.boundsOnly` answers `.unbounded`
   there), and `.infeasible` where the reduced root LP is infeasible.
3. **`finalBasis` and the root analysis (row 5).** Built as worded: the reduced basis
   through `expandBasis(_:duals:primal:)`, n + m statuses with m basic. It is a start for an
   engine (taken by the simplex on 50 of 50 models, 39 iterations against 141 cold), not an
   optimal basis; the doc comment says so. The rays of a simplex root analysis are set to
   nil beside the duals and reduced costs (the row names only those two). An engine that is
   not the package's simplex or interior point keeps its analysis in the reduced problem's
   shape (it cannot be rebuilt through the protocol), with the warning. An interior point
   whose root has no crossover (a presolve that left nothing) has no `finalBasis`. The
   warning is in the answer's warnings, not in `root.warnings`, and is there for every
   search that ran on a reduction, also one that removed nothing.
4. **`incumbentHistory` holds no points (row 3's test).** The row's test reads the points
   of a search run by hand over `TreeSearch` (the incumbent the tree holds after each node)
   and checks the answer of the public search beside it. An incumbent replaced within the
   node that found it is not read (5 of 60 on the family).
5. **The objective (row 4).** "Include the constant of removed columns" held from step 2 on
   (the reduced problem's constant carries it). Built on top: every reported objective is
   computed on the problem as given at the expanded point (bit-equal to
   `problem.objective(at: primal)`), the tree keeps the reduced problem's number for its
   own comparisons, and the reported `bound` is lowered to the reported objective where
   rounding left it above. `.boundImproved` events carry the tree's bound unchanged.
6. **Rules and tolerances of the run (row 2).** The row writes
   `Presolve.run(problem, mode: .reduceMILP, options: .init(rules: .milp))`. Built: that
   run at the engine's tolerances (`engine.searchTolerances`, as the bounds-only run of the
   search), with `Rules.milp` less the rules the caller took out of `presolveRules`, and
   with the caller's `boundTighteningTolerance`. With the defaults it is the row's call but
   for the tolerances.
7. **A caller's warm start.** Nothing is built: the search accepts none in either mode. An
   engine of a third party that reads `context.warmStart` in `makeWorker` is handed, with
   `.reduce`, a start that is not of the reduced problem; not guarded.
8. **The warning of an infeasible presolve** keeps today's words ("bound tightening found
   the model infeasible: …") under `.reduce` too, where the reducing presolve found it.

## Findings

- `ReducedSearchFindingTests.theSearchOnTheReducedProblemAnswersTheModelOfItem57b` (one
  bare failing test, red in `logs/MPR-02.3-finding-red.log`, debug and release): on
  `ReviewPRE22Models.freedThenLoosened`, `.boundsOnly` ends `.optimal` at 0.55 and
  `.reduce` ends in a numerical failure after dropping 4 candidates. The cause is the
  presolve's known finding (`ReduceMILPFindingTests`, §13.17 item 57 (b)): every point of
  the reduced problem expands to one that misses the model's first row by 0.05. Before step
  3 the search returned that point as `.optimal` at 0.5. Not repaired.
- Nothing else was found in code that is not the group's.

## Not checked

- A search that drops a candidate and keeps another incumbent: that it then claims nothing
  below the dropped point is read in `TreeSearch.expand` (the leaf hands over its bound),
  not shown by a test; no model was built on which `.reduce` drops one candidate and admits
  another.
- `.reduce` with cuts switched on (`cuts: .default`), with more than one worker beyond the
  corpus runs, with `InteriorPoint` beyond the 12 roots of step 5, and with an engine of a
  third party (its root analysis stays in the reduced shape; no such engine was run).
- The cost of expanding and admitting every candidate in `offer` (it runs before the tree's
  own test of the objective) was not measured apart from the corpus seconds.
- `reducedSearchIsDeterministic` was not seen red; its largest tree has 15 nodes.
- The whole package's other test targets were not run (Core, Simplex, Integration beyond the
  new corpus test, Liveness); the group changes two files of the branch-and-bound module.
  The whole branch-and-bound target was run after steps 3 and 7 (178 failing names against
  175: the finding test and the two Feasibility Jump deadline tests).
- No Lean, no review, no mutation run, no git command, nothing written outside the package's
  `Sources` and `Tests` and `S/logs`, `S/authors` (the kits by `snap.sh`).
