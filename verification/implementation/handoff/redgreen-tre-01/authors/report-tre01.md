# Report: group TRE-01, steps 1 to 6 (author: claude-fable-5-2)

Package: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`. Kits: `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/kits/TRE-01.k`.
Logs: `/private/tmp/claude-501/s/149215044765/scratchpad/tre01/logs` (`TRE-01.k-red.log`, `-green.log`, `-lint.txt`, `clock.txt`).

**The machine.** Load average 545 to 600 during the run (`uptime`, 13:00 and 13:05). One
`swift test --filter ZTronLPBranchAndBoundTests.NodePropagationTests` after a change of a source
file of the module takes 170 to 200 s of wall time for a test run of under 1 s (user time 125
to 205 s: the build has about one core). Every step has two of them (red, green). Each step's
clock is given three ways: wall time from the first file written to the kit, the seconds of its
builds, and the difference.

**Before the group** (12:48 to 12:55): `--filter ZTronLPBranchAndBoundTests` 360 s, 1242 tests,
223 failing names (`logs/ZTronLPBranchAndBoundTests-names-before.txt`); `--filter
ZTronLPOptimizerTests` 51 s, 82 tests, 8 failing names (`logs/ZTronLPOptimizerTests-names-before.txt`).
Neither of the two tests the brief names as unsteady failed in the run before. Lint before: 13
lines (`logs/lint-before.txt`), none in the group's files.

## TRE-01.1: `SearchOptions`

Clock: 13:00:26 to 13:09:43, 557 s on the wall; builds and runs 202 s (red) + 174 s (green) =
376 s; without them 181 s.

- **Built** (`BranchAndBound.swift` only): `public struct SearchOptions: Sendable, Hashable`
  with `nodePropagation`, `dualProofs`, `restarts`, `symmetry` (all `var`, all `false` by
  default in `init`), `static let none`; `public let search: SearchOptions` on `BranchAndBound`;
  `search: SearchOptions = .none` just before `gap:` in both initializers; the private method
  `search(_:context:sink:started:)` is now `runSearch` (one call site, and the word in the
  comment of `rootCuts`). Inside `runSearch` the local `search` is still the `TreeSearch`; the
  options are read as `self.search`.
- **Tests** (suite `NodePropagationTests`, new file): `searchOptionsDefaultToOff` red with 4
  issues against a stub whose `search` was a computed property with every flag set and whose
  initializers dropped the parameter, then green. `theFlagsWithoutCodeBehindThemChangeNothing`
  was green before the code: **a confirmation** (a deterministic search with `dualProofs`,
  `restarts` or `symmetry` set has the fingerprint of `.none`: status, objective, bound, gap,
  nodes, LP iterations, point, history, events).
- **What I touched outside the rows' files:** nothing. `BranchAndBound` has no `Hashable`,
  `Equatable` or description of its own (`engineName` is unchanged). `Automatic()`
  (`Sources/ZTronLPOptimizer/Automatic.swift:110`) and the benchmark runner
  (`Sources/ZTronLPBenchmarks/main.swift`) build their searches without the parameter and so
  with `.none`: neither can switch the option on. The package built whole (every test target
  compiled), so every existing call site compiles unchanged.
- **UNB-01:** `feasibilitySearch` copies the strategy (`var strategy = self`), so the search
  for a point behind an unbounded root inherits `search`. Not tested by a test of its own.
- **Not yet:** no flag does anything at this kit.
- Lint: the same 13 lines as before.

## TRE-01.2: the global bounds of the tree

Clock: 13:10:39 to 13:19:42, 543 s on the wall; builds and runs 237 s (red) + 18 s (green) =
255 s; about 198 s more I slept beside a green run that had ended (a fixed `sleep` where the
run took 18 s: my mistake, counted); the writing itself about 90 s.

- **Built** (`SearchTree.swift`; one argument in `BranchAndBound.swift`): `globalLower`,
  `globalUpper`, `globalVersion` (`private(set)`); `tightenGlobal(column:lower:upper:) -> Bool`
  (`@discardableResult`); `globalBounds(ifNewerThan:) -> GlobalBounds?`; the struct
  `GlobalBounds` (`lower`, `upper`, `version`; `Sendable`, `Equatable`). The tree's initializer
  takes `lower:` and `upper:` last, both optional: left out (every call site before the group)
  or of another length than `columns`, each column starts at −∞ and +∞. `runSearch` hands in
  `lp.xl` and `lp.xu`: the problem after the root presolve, which under `presolve: .reduce` is
  the reduced problem, in its columns; the cut loop adds rows and leaves the columns.
- **Tests:** `globalBoundsOnlyTighten` red with 15 issues, `globalBoundsThatPassEachOtherAreKept`
  red with 5, against a stub whose `tightenGlobal` returned `false` and whose `globalBounds`
  returned `nil`; both green with the code. `aTreeMadeWithoutBoundsHasNone` was green before
  the code (the initializer was real in the stub): **a confirmation**.
- **The readings (open choices 2a to 2d):**
  - *A change* is a bound tighter by any amount: no threshold. One call that moves both sides
    raises the version by 1, not by 2.
  - *No rounding*: the tree does not know which columns are integer. Root propagation writes
    whole bounds for an integer column (the propagator's are whole), and step 4 skips a column
    whose bound is not whole.
  - *Crossed bounds are kept as they are* and the version rises; `tightenGlobal` ends nothing.
    At this kit nobody ends the search for them; from step 5 on every node is closed by its
    propagation.
  - *A snapshot* is two array references (copy on write): the tree pays one copy of the array
    it writes at its first tightening after a snapshot, n doubles for each side written.
  - `ifNewerThan` is read literally: a snapshot when `globalVersion > version`; a caller
    without one hands in −1.
- **Not yet:** nothing writes into the bounds and nothing reads them. **Not checked by a test:**
  that `runSearch` hands the tree `lp.xl` and `lp.xu` (no seam shows the tree of a whole search).
- Lint: the same 13 lines as before.

## TRE-01.3: propagation at the root

Clock: 13:19:56 to 13:24:10, 254 s on the wall; builds and runs 125 s (red) + 54 s (green) =
179 s; without them 75 s.

- **Built** (`BranchAndBound.swift`, `Constants.swift`): `static func propagateRoot(_:tolerances:into:)
  async -> LinearPropagator.Result` (one `LinearPropagator` over the searched problem at the
  engine's tolerances, `propagate(workLimit: 10·nnz)`, every column with a tighter bound to
  `tightenGlobal`, in column order); the call in `runSearch` between the cut loop and the tree,
  when `self.search.nodePropagation`; `rootPropagationWarning(row:)`;
  `BranchAndBoundConstants.nodePropagationWorkFactor = 10` (the factor stands nowhere else).
- **Tests:** red against a stub that returned `.consistent` and wrote nothing, 10 issues:
  `rootPropagationTightensGlobalBounds` (2), `aModelInfeasibleByActivityIsAnsweredBeforeTheTree`
  (4), `aRootPropagationEndedByItsWorkLimitKeepsWhatItFound` (4); all green with the code.
- **The readings (open choices 3a to 3d):**
  - *Which rows:* `searchLP`, the problem the tree searches: the model's rows after the root
    presolve and the rows of the cuts the root's loop left. It is the problem the tree admits
    its incumbents on (`TreeSearch.lp`). The other reading is `lp` without the cut rows.
  - *`.infeasible` is answered as the row says, unconfirmed.* It is the propagator's claim
    within its tolerances: the incumbent rule admits no point. A false one needs a point outside
    the propagator's promise (a row met only through terms larger than its sides, an overflowing
    row sum, a NaN tolerance) or a defect of the propagator. The confirmation of §13.16 (one
    such answer in 64 given to the LP) is group DEF-16's and is not built.
  - *What that answer reports:* status `.infeasible`; 0 nodes, 0 open, 0 LP iterations of the
    search, no incumbent; `root` is the root LP's analysis, which is optimal; `cuts` is the
    loop's summary; the events are `.started`, the bound events of the cut rounds, `.finished`;
    one warning, "propagation at the root found the model infeasible: row k …". An infeasible
    root LP reports the same shape with an infeasible `root` and no warning.
  - *`.limit`:* the bounds found so far go to the tree and the search goes on.
- **The test's model:** x + y = 1.5 over two binaries, with `presolveRules: []`: under the
  default rules M1 and M3 decide it in the presolve and the search never meets it.
- **Not yet:** nothing reads the global bounds: on a model with a point, the search with the
  option on is still the search without it. **Not checked:** the propagation over a problem
  with cut rows (`cuts: .default`) and over a reduced problem (`presolve: .reduce`): no test.
- Lint: the same 13 lines as before.

## TRE-01.4: reduced-cost fixing into the global bounds

Clock: 13:26:16 to 13:29:54, 218 s on the wall; builds and runs 85 s (red) + 33 s (green) =
118 s; without them 100 s.

- **Built:**
  - `NodeState.checkedBound: Double?` (`SearchTree.swift`; a fifth initializer argument with
    the default `nil`; not counted in `approximateBytes`, so the memory budget of a search
    without the option decides as before). `runSearch` sets it for the root's state only:
    `rootResult.dualBound.map { min(rootObjective, $0) }`.
  - `TreeSearch.options: SearchOptions` (a `var` with the default `.none`, after `reduction`,
    so every memberwise call site compiles), handed in by `runSearch`.
  - `TreeSearch.rootFixings(below:)`: `applyReducedCostFixing` on a copy of the root's state
    whose objective is the checked bound, with no changes (so at the root LP's own bounds),
    less the fixings measured from a bound that is not whole.
  - In `TreeSearch.offer`, after the tree took the point, when `options.nodePropagation`:
    `rootFixings(below: cutoff(for: objective))` to `SearchTree.tightenGlobal(_:below:)`.
  - `SearchTree.tightenGlobal(_:below:) -> Int`: each fixing through
    `tightenGlobal(column:lower:upper:)`; when one changed a bound, `globalCutoff` (new,
    `+∞` at the start) and `prunedBound` fall to the cutoff at most. `GlobalBounds.cutoff`
    (new field, default `+∞` in its initializer) carries `globalCutoff` with a snapshot.
- **Tests:** red against a stub (`rootFixings` returned `[]`, `tightenGlobal(_:below:)` did
  nothing), 9 issues: `aBetterIncumbentTightensGlobalBounds` (5),
  `theTreeClaimsNoMoreThanTheCutoffOfTheFixing` (2), the control of
  `theGlobalFixingStartsFromTheCheckedBound` (1), the control of
  `aBoundThatIsNotWholeIsNotFixedFrom` (1); all green with the code. **Green before the code,
  confirmations:** `withTheOptionOffAnIncumbentTightensNothing`,
  `withoutACheckedBoundNothingIsFixed`, `theSearchReturnsAnIncumbentOutsideTheGlobalBounds`,
  and the main half of `theGlobalFixingStartsFromTheCheckedBound` (z stays free; its premises,
  a reported objective of 0 and a checked bound of −0.1, held).
- **Where the row's wording is not what is proved (open choices 4a to 4c):**
  - *4a, the room is measured from the checked bound, not from the root's objective*
    (`N5_reported_rule_cuts_the_optimum` refutes the row as worded). On the model of §13.17
    item 45 (c) the rule from the reported objective fixes z at 0 and loses the point with 0.9
    under a cutoff of 0.9999; from the checked bound it fixes nothing (test). The cost on
    healthy problems is not measured: the rule fixes less wherever the checked bound lies
    below the objective, which is by rounding for a root whose columns all have bounds, and
    by the reach of `dualBound(y:near:missing:)` for a column without one.
  - *4b, with `cuts` on and a round finished the rule is skipped* for an engine whose state is
    a `Basis`: the root's reduced costs are then the loop's last re-solve's, and the loop hands
    out the largest bound of its rounds, which is no bound of those multipliers
    (`N5_bound_of_other_multipliers_cuts_the_optimum`). `CutLoopResult` could carry that
    solve's own checked bound; `CutLoop.swift` is not one of the rows' files. Not tested.
  - *4c, a bound that is not whole is skipped* (`N4_fractional_bound_cuts_a_point`); the other
    way is the floor of the sum. The root presolve rounds, so it takes `presolveRules` without
    `integerRounding`.
- **The other readings (open choices 4d to 4h):**
  - *4d, which bound the rule is applied at:* the root LP's own (the problem's), and the tree
    intersects. That is the rule exactly, valid whatever the global bounds are, and never at a
    bound looser than the LP's (`N4_looser_bound_cuts_a_point`).
  - *4e, the new cutoff* is `cutoff(for: objective)` of the point just taken: the number the
    nodes prune with (the incumbent less the objective step, or less the gap's slack).
  - *4f, the incumbent is kept apart* from the global bounds: the tree stores it, nothing
    tests it against them, and it is admitted on the problem as given, as before. In the
    row's test the incumbent has one of the 30 fixed columns at 1 and stays the incumbent;
    the whole search returns it.
  - *4g, the claim (N6c):* the tree records the cutoff itself in `prunedBound` at every write
    that changed a bound, not `handedOver(cutoff)`, which is `+∞` under an objective step by
    an argument the proofs do not cover. Under a step `partsBound` reads a part at or above
    the cutoff as `+∞` anyway, and a recorded cutoff is never below a later one, so no search
    loses its proof by it: on the knapsack the answer is `.optimal` with the bound −31.
  - *4h, the version* rises by one for each column fixed (30 on the row's knapsack), one
    actor call for the batch.
- **The root's state:** it was kept already (`TreeSearch.rootState`, the state of a cold
  start); it has one optional number more. Its columns are the n structural columns of the
  searched problem; it is the state after the cut loop.
- **The rule at the nodes** (`applyReducedCostFixing` with `parent.objective`) is unchanged.
- **Not yet:** nothing reads the global bounds; a search with the option on differs from the
  search without it only in what its tree claims below the cutoff. **Not checked:** several
  workers offering at once; a search with `presolve: .reduce`, a maximisation, `cuts` on, or
  an engine whose state is not a `Basis` (the branch that sets the checked bound from the
  engine's second root solve has no test).
- Lint: the same 13 lines as before.

## TRE-01.5: propagation at a node before its LP

Clock: 13:32:50 to 13:37:58, 308 s on the wall; builds and runs 137 s (red) + 22 s (green) =
159 s; without them 149 s. Of those about 100 s went to reading `TreeSearch.swift`,
`SearchTree.swift` and the propagator's contracts after the clock had started (the tests were
the first file written): reading that belonged before the clock.

- **Built:**
  - `WorkerScratch.propagator: LinearPropagator?`, `boundsVersion` (−1), `boundsCutoff` (+∞).
  - `TreeSearch.propagationCloses(_:scratch:) async -> Bool`, called at the top of
    `solveAndExpand` when `options.nodePropagation`: the propagator is made at the first
    node (`engine.searchTolerances`); when `tree.globalBounds(ifNewerThan:)` returns a
    snapshot every column is set from it and the version and the cutoff are noted; the base
    level is propagated (two tests when nothing is queued); then `mark()`, the node's
    changes by `setBounds`, `propagate(workLimit: 10 · nnz)`, and `undo(to:)` whatever the
    result. `.infeasible` at either level closes the node.
  - A closed node is `Expansion(children: [], iterations: 0, pruned: boundsCutoff,
    closedByPropagation: true)`: **it hands over the cutoff of the global bounds, not +∞**
    (`N6c_hand_over`); `+∞` (nothing) only while the global bounds hold for every point.
    `process` still takes the minimum with what the node's own reduced-cost fixing handed
    over.
  - `Expansion.closedByPropagation` → `SearchTree.finish(..., closedByPropagation:)` →
    `SearchTree.nodesClosedByPropagation` → `TreeSummary.nodesClosedByPropagation` →
    **`BranchAndBoundAnalysis.nodesClosedByPropagation`** (public, the last initializer
    argument, default 0). These nodes are in `nodesProcessed` too.
- **Tests:** red against a stub (`propagationCloses` returned `false` and touched nothing):
  45 issues in 5 tests (`aNodeInfeasibleByPropagationNeedsNoLP` 3,
  `aNodeClosedByPropagationHandsOverTheCutoffOfTheGlobalBounds` 5,
  `aWorkerRefreshesItsBoundsFromTheTree` 6, `theWorkersPropagatorIsReusableAfterANode` 27,
  `crossedGlobalBoundsCloseEveryNode` 4); green with the code. **Green before the code,
  confirmations:** `twentyRunsWithPropagationAreOneSearch` and
  `propagationKeepsTheOptimumOnSmallModels` (the stub's search is the search without the
  option; they say that nothing breaks, and their content is in the numbers below).
- **Measured (the two prints of the suite):** 12 small models (8 pure integer 6 × 18, 4 mixed
  with fractional data): the same status and objective on and off, the bound on the right
  side of the optimum; 738 nodes off and 738 on, 3,156 LP iterations off and 3,069 on, 113
  nodes closed by propagation. The determinism model (8 × 24, seed 11): 268 nodes, 874 LP
  iterations, 56 closed by propagation, twenty runs over 1, 2, 4, 8 threads identical to the
  bit and to the event. A deterministic search has one worker (`workerCount`), and every
  write to the global bounds is awaited in that worker's task before its next node.
- **Open choices (5a to 5f):**
  - *5a, where the counter lives:* `BranchAndBoundAnalysis.nodesClosedByPropagation`, beside
    `nodesProcessed` (the row names no place). No event carries it.
  - *5b, unconfirmed infeasibility:* a node the propagator calls infeasible is closed without
    an LP; that is the row. The propagator decides to its tolerances (group PRP), and DEF-16
    (the confirmation in exact arithmetic) is not built.
  - *5c, the base level keeps what it derives* from the global bounds (a bound a row gives
    from them is valid where they are: `N3`), and the worker's bounds are therefore tighter
    than the tree's. Nothing of it is written back into the tree.
  - *5d, crossed global bounds* end the search this way: every node of every worker is closed
    by its propagation, each handing over the cutoff (test). Nobody closes the tree at once.
  - *5e, a `.limit`* at the base level leaves rows queued; the mark saves them and every
    node's undo queues them again, so a node's limit is partly spent on them, and the next
    node's base call goes on. Not measured on a model where it happens.
  - *5f, one actor call per node* (`globalBounds(ifNewerThan:)`), also when nothing is new.
- **Not built by this step:** nothing the propagation derives reaches the node's LP or its
  children (step 6); dives, probes of strong branching and the root's own expansion do not
  propagate; `Automatic.adding` (facade, `Automatic.swift:100`) rebuilds the analysis without
  the new field, so an answer that passes through it reports 0: the facade was not edited,
  since it compiles (the brief's rule).
- **Not checked:** several workers (the non-deterministic search) with the option on; a
  model where the base level ends by its limit; time: no measurement of what the propagation
  costs per node.
- Lint: the same 13 lines as before.

## TRE-01.6: what the propagation tightened goes to the LP and to the children

Clock: 13:42:06 to 13:50:25, 499 s on the wall; builds and runs 204 s (red, slow by the
machine's load) + 66 s + 35 s + 35 s (three runs until green) = 340 s; without them 159 s.
The first run with the code was not green: three expectations of mine were wrong (below), no
line of the code changed between that run and the green one.

- **Built:**
  - `NodeTightenings` (`integer`, `continuous`: two lists of `BoundChange`).
  - `TreeSearch.propagateNode(_:scratch:) async -> NodeTightenings?`: the propagation of
    step 5 (`nil` closes the node), which before its undo reads the columns of the trail
    above the mark, each once, in the order they first moved. A column is handed back when
    the propagator's bounds for it are inside the node's own (its change, or the problem's
    bounds) and do not pass each other. `propagationCloses` is now `propagateNode(...) == nil`.
  - `solveAndExpand`: the integer ones are merged into the node's `changes` with
    `merge(_:into:)`; the continuous ones into a second list, `lpChanges`, which only
    `engine.solveNode` gets. `expand` (probes, dives, the children) gets `changes`.
  - Nothing goes into the tree's global bounds (N7).
- **How the LP takes bounds that are not in `changes`:** `solveNode(changes:)` takes any
  list; the simplex's `.incremental(parent:changes:)` puts every bound back to the problem's
  and applies the list, for any columns (read in `SimplexEngine+Driver.swift`, `prepare`). A
  hot start from the parent's basis with more bounds moved than the branching column is the
  dual simplex's ordinary case there; nothing in that path assumes which columns moved.
- **Tests:** red against a stub (`propagateNode` handed back nothing): 14 issues in 5 tests
  (`integerTighteningsReachTheChildren` 6, `theTighteningsOfANodeAreSortedByKind` 2,
  `aNodesTighteningsStayOutOfTheGlobalBounds` 1, `theNodesLPTakesTheContinuousBounds` 4,
  `continuousBoundsThatPassEachOtherAreNotGivenToTheLP` 1); green with the code, after the
  corrections below. Green before the code, confirmations: the halves of those tests that
  say what must not happen (no continuous column in a child, the global bounds untouched,
  the sibling's y free, bounds passing each other within the tolerance not given).
  `theNodesLPTakesTheContinuousBounds` uses a recording engine (the dual simplex with an
  actor that keeps the change list of each node LP): the LP call got x, y and s; without
  the option it got x alone.
- **Three expectations of mine that the first run refuted:**
  1. *The propagator writes a continuous bound outward by its tolerance:* s ≤ 0.2 is
     handed back as 0.20000010000088833. Two tests asked for 0.2 within 1e-12; they now ask
     for [0.2, 0.2 + 2e-7]. The row's "the node's LP point respects it to 1e-9" holds
     because the LP has the row and y ≤ 0, not because of the bound it is given: **a
     continuous bound handed to the LP is, in exact arithmetic, never tighter than what the
     LP's rows give from the integer bounds it also gets** (it is the same derivation,
     relaxed by 1e-7). It can bind only where the work limit cut the order short or where a
     global bound stands behind it. Open choice 6c.
  2. *Two searches inside one gap:* the step-5 test `propagationKeepsTheOptimumOnSmallModels`
     asked for equal objectives to 1e-9; that held while the trees were the same. On "mixed
     22" the searches now keep 531.6284533262129 (off) and 531.6464903610723 (on), 3.4e-5
     apart, under the default gap of 1e-4. The test now asks: the same status; objectives
     within 1e-9 on the pure integer models and within the gap on the mixed ones; the bound
     of the search with the option not past the better of the two incumbents.
  3. *A gap of zero is no way round it* (tried for one run): on "mixed 21" the search without
     the option ends `.feasible(stoppedBy: .searchExhausted)`, and **the search with it ends
     `.numericalFailure`** ("a node LP solution is integral within the integrality tolerance,
     but its integral point violates the problem as given and no integer column is left to
     branch on"). Finding F1 below, with its failing test.
- **Measured (the suite's prints, default gap):** the 12 small models: 738 nodes off and 474
  on (−36%), 3,156 LP iterations off and 2,605 on (−17%), 44 nodes closed by propagation
  (113 at step 5: the tightened bounds close by the LP or by branching what the propagation
  closed before). The determinism model: 208 nodes (268 at step 5), 954 LP iterations (874
  at step 5: more), 18 closed by propagation; twenty runs over four thread counts identical.
- **Open choices (6a to 6e):**
  - *6a, which columns:* those that moved at the node's level (the trail above the mark).
    A column that only the base level holds tighter (a global bound, or what the rows give
    from the global bounds) reaches the node's LP only when the node touches it. The other
    reading, every column where the worker's bounds are inside the node's, would give each
    node's LP all the global fixings and make every node's `changes` as long as the number
    of globally tightened columns. Not measured.
  - *6b, the bounds handed back include the base level's* for the columns handed back, so a
    child can inherit a bound that holds only below the cutoff of the global bounds. Sound
    by step 4's record in the pruned bound (`N6_node_bound_with_G`, `N6c_final_claim`).
  - *6c, continuous bounds as the propagator has them,* 1e-7 outward. See 1 above: they add
    nothing an exact LP would not know, and they are a second bound 1e-7 beside a row.
    Whether they help or hurt the simplex is not measured; F1 is where to look first.
  - *6d, bounds of a continuous column that pass each other within the tolerance* are left
    out (the LP would call the node infeasible); the other way is to hand over one point.
  - *6e, the cost of a node's changes:* a merged bound is carried by every descendant
    (24 bytes each), and `bounds(of:in:)` is a linear scan, so a node costs
    O(columns moved × changes). Not measured.
- **Not built by this step:** a probe of strong branching, a dive and the heuristics get the
  node's merged `changes` and not the continuous bounds; the retry of a node whose LP ended
  by its limit starts from the node's own changes and propagates again.
- **Not checked:** `presolve: .reduce`, `cuts: .default`, a maximisation by hand (the
  generator's models have both senses; not looked at which), an engine whose state is not a
  `Basis`, the search behind an unbounded root with the option on, several workers.
- Lint: the same 13 lines as before.

## After step 6: the two targets again

- `--filter ZTronLPBranchAndBoundTests` (`logs/bb-after.log`, 349 s): 1,269 tests in 137 suites
  (1,242 in 136 before: the 27 of `NodePropagationTests`, all green), 351 issues (352 before).
  Failing names: the 223 of before and one more,
  `noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline` (`ReviewCUT23Tests.swift:587`). It
  compares wall-clock seconds of three cut loops on a star of 3,000 binaries and builds no
  search: "off 25.09 s, on 7.39 s, table 2.88 s" in this run, at a load average above 700.
  Alone on the same tree it passes in 4.7 s (`logs/bb-after-noTable-alone.log`). Unsteady by
  time; nothing of the group is in its path.
- `--filter ZTronLPOptimizerTests` (`logs/optimizer-after.log`, 39 s): 82 tests, 13 issues,
  the same 8 failing names.
- The two tests known to be unsteady (`twentyDeterministicRunsOverFourThreadCountsAreOneSearch`,
  `theObservedEngineIsTheSearchOfSimplexItself(.dual)`) did not fail, before or after.
- The comparison is by names, as the brief asks. "Not by one bit" with the option off rests
  on the code: every new branch is behind `options.nodePropagation` or `self.search.nodePropagation`,
  the new stored properties are written and not read when the option is off (the one new
  write to `prunedBound` is in `tightenGlobal(_:below:)`, which only the option calls), and
  `NodeState.approximateBytes` is unchanged. No bit-for-bit run against the base was made
  beyond the deterministic tests of the target, which passed as before.
- The tree after the last kit equals kit TRE-01.6 in its five files (compared byte for byte);
  the finding suite is one file more.

## Findings

- **F1, high, in my own step 6, not repaired:** with the option on, **4 of 40 small mixed
  models end in `.numericalFailure` at the default settings** (6 rows × 18 columns, 60%
  integer, fractional data, seeds 21 to 60: seeds 27, 35, 37, 57); the search without the
  option is `.optimal` on all 40. With a gap of zero it is 5 of 40 (21 too). The cause is
  the continuous half of the row: with the bounds of continuous columns taken out of the
  node LP's change list at the engine (a wrapper around the primal simplex, everything else
  as built) **0 of 40 fail**, at both gaps (`logs/TRE-01-findings-probe2.log`, the source in
  `authors/scratch/NodePropagationFindingTests.probe2.swift`). The message is "a node LP
  solution is integral within the integrality tolerance, but its integral point violates
  the problem as given and no integer column is left to branch on". What I think happens,
  not shown: the propagator's bound is 1e-7 outside the row that gives it, the simplex ends
  on the bound with the row missed by about that much, and `IncumbentRule.admits` at 1e-7
  refuses the point. Failing test:
  `NodePropagationFindingTests/noMixedModelEndsInANumericalFailureWithPropagation`
  (`logs/TRE-01-findings-red.log`: `failed → [27, 35, 37, 57]`). The suite's own mixed models
  (seeds 21 to 24, default gap) did not show it. Kits 1 to 5 hand nothing to the LP; they
  were not measured on these 40.
- **The N5 gap of the node rule in a whole search: not shown.** Tried: min −ε·x − 1.5w + z − p·v
  with x in [0, 1e9] continuous, w, z, v binary, rows 2w − z ≤ 1, v + 1.2w ≤ 1.2,
  x ≤ 1e9·w, x ≥ 1e9·(w + z − 1), p = 0.5 + ε·1e9/2: the child w = 0 gives the incumbent −p,
  and the rule from a root objective that leaves x at 0 would fix z = 0 in the child w = 1,
  which holds the optimum −0.5 − ε·1e9. At ε = 1e-10, 1e-11, 1e-12, 4e-13 and three searches
  (the default, most fractional without heuristics, the same with the dual simplex) the
  root LP is exact (−1.13 at ε = 1e-10, where x left at 0 gives −1.08): with rows of that
  size the engine moves the wide column, no reduced cost of the wrong sign is left, and
  every search returns the optimum (`logs/TRE-01-findings-probe2.log`). Without such rows
  (the model of item 45 (c), where the engine does leave x at 0) I found no model in which
  the engine's own LPs then find the point the rule cuts off: x moves only where a row
  forces it, and the other nodes' checked bounds, 0.1 below their objectives, keep the
  final claim true. The one-step test `reducedCostFixingKeepsAPointBelowTheCutoff` stays the
  evidence for that rule.
- **Probed once, not kept as tests** (`logs/TRE-01-findings-probe1.log`; models 1, 2 pure
  integer and 21, 22 mixed, default gap): `presolve: .reduce`, `cuts: .default`, the dual
  simplex, and four workers without `deterministic`, each with the option on and off: the
  same status everywhere, the same objective on the integer models, objectives within the
  gap on the mixed ones (model 22: 531.6465 on, 531.6285 off, as in the suite).
- With a gap of zero the status also differs on seed 33 without a numerical failure; not
  looked at.
- `Automatic.adding` (`Sources/ZTronLPOptimizer/Automatic.swift:100`) rebuilds the analysis
  without `nodesClosedByPropagation`. Nothing shows it today: the facade has no way to
  switch the option on.

## Open choices, in the order I would put them to the owner

1. F1: drop the continuous half of row 6 (0 of 40 failures; the row's "tightened bounds of
   continuous columns go to this node's LP call" is then not built, and by 6c it adds
   nothing an exact LP lacks), or keep it and repair the simplex's end on a bound beside a
   row. An enumeration switch can carry both.
2. 4a: the global fixing starts from min(objective, checked bound of the root LP), not from
   the root's objective as the row says (N5 refutes the row's wording).
3. 4b: with `cuts` on and a finished round the global fixing is skipped.
4. 4g and step 5: the tree records the cutoff itself in the pruned bound when the fixing
   writes; a node closed by propagation hands over the cutoff of the global bounds.
5. 6a: only the columns a node's propagation moved go to its LP and its children.
6. 5b and 3b: a model or a node that the propagator calls infeasible is closed without
   confirmation (DEF-16 not built).
7. 5a: the counter is `BranchAndBoundAnalysis.nodesClosedByPropagation`.
8. The rest, as listed in each step's section: 2a to 2d, 3a, 3c, 3d, 4c to 4f, 4h, 5c to
   5f, 6b, 6d, 6e.
- The search behind an unbounded root is a copy of the strategy (`var strategy = self`), so
  it inherits `search`; with a zero cost the fixing rule fixes nothing there. Not run.

## Not checked

- A release build; the time the propagation costs per node; anything on the MIPLIB corpus.
- A time limit or a cancellation during a propagation: `propagateNode` does not look at the
  gate. One call does at most two propagations of 10·nnz work each between two ticks of
  `process`.
- An engine whose state is not a `Basis` with the option on; the non-`Basis` branch of the
  cut loop that sets the root's checked bound.
- The search behind an unbounded root with the option on; a node limit reached while nodes
  are being closed by propagation.
- Step 7's hundred models, TRE-02, TRE-04, SYM: not built, as asked.
