# Brief: group TRE-01 (propagation at the nodes of branch and bound), steps 1 to 6

You are the author of six steps (TRE-01.1 to TRE-01.6, all "Fable 5.2 · xhigh") of a Swift 6
LP/MILP solver package. The search (`ZTronLPBranchAndBound`) has the propagator of §8.2
(`LinearPropagator`, groups PRP-01 and PRP-02) in its heuristics only; this group brings
it into the tree (design §8.8): global bounds kept by the tree, root propagation,
reduced-cost fixing into the global bounds after an improving incumbent, propagation at
each node before its LP, all behind a new option that is OFF by default. Step 7 (a test
of 100 models with the option on against off) is another agent's: build none of it.
TRE-02 (dual proofs), TRE-04 (restarts) and SYM read what you build: read their rows,
build none of them. **State your exact model id in the first line of your final message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, plus the kit `UNB-01.owed` (two review test
  files of group UNB-01 given their models back, by the agent before you: leave those
  files alone); built in debug; other agents build other copies and an iOS Simulator of
  the owner's is running: a build that is slow by the machine's load is noted with its
  seconds and does not count against a step's clock). `S/base` is the copy the kit
  script compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §8.2, §8.8, §8.9, §8.11, §13.16; the rows in §12 under "##### TRE-01", also in
  `S/rows.md` with TRE-02 and TRE-04; `verification/implementation/NOTES.md`: the
  sections "The propagator (PRP-01.1 to PRP-01.8) and its closing review", "The bound of
  a node leaves nothing out (STB-03.5 amended …)", "The cut loop in the search (CUT-14 …)",
  "The search on the reduced problem (MPR-02 …)", "Group UNB-01: the search behind an
  unbounded root"; and §13.17 items 53 (PRP-02), 59 (MPR-02), 69 (UNB-01) for the open
  findings of the code you touch: do not repair them). No git command that changes
  anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/tre01 /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg TRE-01.k`.
  Finish a step before you start the next. A kit is made only on a green tree (do not
  chain the kit command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test
  runs count unless slow by the machine's load: then say the seconds). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/TRE-01.k-red.log`), then the
  code, then green (`-green.log`). A test green before the code is a confirmation: say so
  by name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`,
  `SearchTree.swift`, `TreeSearch.swift`,
  `Tests/ZTronLPBranchAndBoundTests/NodePropagationTests.swift` (new; suite
  `NodePropagationTests`); a tuning constant (the factor 10 of `10·nnz`) stands only in
  `Sources/ZTronLPBranchAndBound/Constants.swift` (lint rule D14). If the facade
  (`Sources/ZTronLPOptimizer/`) or the benchmark runner must pass the new parameter on
  to compile, the smallest edit, named in the report; nothing else outside the rows'
  files. Command: `cd PKG && swift test --filter
  ZTronLPBranchAndBoundTests.NodePropagationTests`; at each kit that filter passes in
  full.
- **With the option off nothing may change by one bit**: every search with
  `SearchOptions.none` (the default) gives the answer, the events, the node and
  iteration counts it gave before the group. **Before step 1** run `--filter
  ZTronLPBranchAndBoundTests` and `--filter ZTronLPOptimizerTests` once each (logs
  `S/logs/bb-before.log`, `optimizer-before.log`; they take minutes and do not count
  against a step's clock) and list the failing names with
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/<target>-names-before.txt` (many names fail on purpose: findings of earlier
  groups kept red); run both again after step 6 (`-after`) and compare: the same names.
  The target has determinism tests and suites that pin node and iteration counts: they
  are your check that "off" is untouched. (Two tests are known to differ in one
  cut-round bound when ten other searches run beside:
  `twentyDeterministicRunsOverFourThreadCountsAreOneSearch`,
  `theObservedEngineIsTheSearchOfSimplexItself(.dual)`: an older finding, not yours; say
  if you see it.)
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The proofs for this group are in
  `S/lean/NodePropagation.lean` (compiled; report `S/lean/REPORT.md`; summary at the end
  of this brief): where they refute a row's wording, build what is proved and list the
  difference as an open choice.
- **The owner's rule on defenses: a safety measure must not refuse a healthy case; weaken
  by the measured error instead, and say the cost with numbers.**
- Each of your steps is reviewed alone afterwards ("Opus 5.5 · high, this step") from its
  kit, and the group by a fresh reviewer: make each kit a state that stands by itself
  (compiles, the suite green, "off" untouched), and say in the report what each step does
  NOT yet do.
- **A defect you notice in code that is not your step's, or a finding about your own
  steps that you do not repair** (a row's claim that is false, a limit): finish and snap
  your step, then one bare failing test in
  `Tests/ZTronLPBranchAndBoundTests/NodePropagationFindingTests.swift` (suite
  `NodePropagationFindingTests`; after the last kit), its red output in `S/logs`, named in
  the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-tre01.md`, so a stop loses
  nothing. **Your final message is at most 50 lines**: model id, open choices first, then
  per step one or two lines (clock, tests red/green, what was built), findings, the
  names against before, what you did not check. Everything longer is in the report file.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Row 1: `public struct SearchOptions: Sendable, Hashable` with `nodePropagation`,
  `dualProofs`, `restarts`, `symmetry`, all `false`, `static let none`;
  `BranchAndBound.search` and a `search:` parameter just before `gap:` in both
  initializers. The note of the group: the stored property `search` collides with the
  private method `search(_:context:sink:started:)`: rename the method `runSearch`
  (rows that say "in `search`" mean that method). The three other flags have no code
  behind them: a search with one of them set does exactly what `.none` does (test it),
  and the doc comment says so. Does `BranchAndBound`'s `Hashable`/`Equatable`/description
  (if it has them), the facade's `Automatic()` portfolio and the benchmark runner see
  the new property? Say what you touched.
- Row 2: `SearchTree`: `globalLower`, `globalUpper` (the SEARCH problem's bounds: under
  `presolve: .reduce` that is the reduced problem, in its columns), `globalVersion`;
  `tightenGlobal(column:lower:upper:)` intersects and raises the version on a change;
  `globalBounds(ifNewerThan:)` returns a snapshot or `nil`. `SearchTree` is an actor (or
  what it is: read it): what does a snapshot cost (two arrays of n per refresh: say),
  and what is a "change" (a tighter bound by any amount, or by more than a tolerance?
  an integer column's bound rounded inward? crossed global bounds: the problem has no
  point worth having: what does `tightenGlobal` do then, and who ends the search?).
  A NaN or a looser bound changes nothing.
- Row 3: in the search method, after the root LP and the cut loop, when
  `search.nodePropagation`: a `LinearPropagator` on the search problem,
  `propagate(workLimit: 10·nnz)`; `.infeasible` answers `.infeasible`; every changed
  bound goes to `tightenGlobal`. Which rows does the propagator see: the search
  problem's own rows, or also the cuts the root loop left in the LP (the row says "on
  the search problem")? `.infeasible` from the propagator is a claim within its
  tolerances (PRP-01's review: read the notes for what it tolerates): the design says
  "subject to the confirmation of §13.16" (DEF-16, a later group): say what you do
  today (answer `.infeasible` as the row says) and what a false one would need. The
  answer `.infeasible` "with 0 nodes": which status, events and analysis does a search
  that ends there report (compare with how the search ends when the root LP is
  infeasible)? `.limit` (the work limit hit): the bounds found so far are valid; go on.
- Row 4: after an improving incumbent, in `TreeSearch.offer`: the fixing rule of
  `applyReducedCostFixing` with the ROOT's `NodeState` and the new cutoff; its fixings go
  to `tightenGlobal` instead of a node's changes. **Read the proofs' N4 and N5 before
  you build this one** (which bound the rule may be applied at when the global bounds
  have moved since the root LP; what the reported objective and reduced costs of a
  root that is not exactly optimal can do; that the global bounds are then valid only
  for points BETTER than the cutoff, so nothing may judge the feasibility of a point by
  them: an incumbent is admitted on the problem as given, as today). Is the root's
  `NodeState` kept (memory: two arrays of n), in which columns (after cuts: the cut
  rows' slacks are not columns of the search problem), and is it the state AFTER the cut
  loop? What is "the new cutoff" (the incumbent's objective, less the objective step or
  the gap the search already uses for its node cutoff: use the same number the nodes
  use, read where `cut` comes from in `solveAndExpand`)? The incumbent itself must stay
  inside the global bounds or be kept apart from them: say which, and test that the
  search still returns it.
- Row 5: `WorkerScratch` gains a `LinearPropagator` and a bounds version. In
  `solveAndExpand`, before the LP: refresh from `globalBounds(ifNewerThan:)`, `mark`,
  `setBounds` per change of the node, `propagate(workLimit: 10·nnz)`; `.infeasible`
  closes the node (counted in `nodesClosedByPropagation`; `lpIterations` unchanged);
  then `undo` to the mark so the scratch is reusable (PRP-02's review: `undo` takes only
  a live mark; the queue is saved with the mark: read §13.17 item 53). Design §8.8
  step 1 says "the propagator is reset to the global bounds, and the node's bound
  changes are applied": the node's changes are a path from the root (accumulated, or
  only the last branch? read how `changes` is kept). A node closed by propagation: what
  does the tree record for its bound (the proofs' N6 (c): with global bounds valid only
  below the cutoff, a node closed by propagation proves "no point better than the
  cutoff here", like a node cut off by its LP bound: the search's final bound claim must
  stay true: read `NodeBound.lean`'s `cutoff_hand_over_rule` and how a node pruned by
  cutoff is handed over today, and do the same). In a parallel search each worker has
  its own propagator and snapshot (an older snapshot is safe: N2); a deterministic
  search must stay deterministic with the option on (which snapshot a worker sees must
  not depend on timing: say how you made it so, and test twenty runs at several thread
  counts).
- Row 6: §8.8 step 4: bounds of INTEGER columns that propagation tightened are merged
  into the node's `changes` with `merge(_:into:)` so its children inherit them;
  tightened bounds of CONTINUOUS columns go to this node's LP call only (N6 (d), (e);
  N7: a bound derived at a node never goes into the GLOBAL bounds). How does the LP call
  take bounds that are not in `changes` (read how the node LP is given its bounds)?
  Hot starts (SPX-04: a child solved from its parent's basis) with bounds that changed
  beyond the branching column: is the basis still usable (the dual simplex after bound
  changes: yes in principle; check what the engine's hot path assumes about WHICH bounds
  moved)? The row's test: "both children's `changes` hold the implied integer bound; an
  implied continuous bound is in neither, and the node's LP point respects it to 1e-9".
- Everywhere: the search under `presolve: .reduce` (the reduced problem's columns), the
  search behind an unbounded root (UNB-01: the zero-objective inner search builds its
  own `BranchAndBound`: does it inherit `search`? say), cuts (`cuts: .default`), dives
  and heuristics (they have their own propagator: untouched), maximisation (the tree
  works on the minimised problem), a time or node limit hit during propagation.

## What the proofs settle (`S/lean/NodePropagation.lean`, compiled; also `verification/lean/NodePropagation.lean` of the repository; read `S/lean/REPORT.md` in full before step 4)

Words: a box T is *valid for F* when every feasible point is in T, *valid below c* when
every feasible point with value below c is in T.

- **N1.** A box valid for F keeps F; a box valid below c keeps every point better than c,
  and with the incumbent x* (value c) kept apart the minimum is `min(c, minimum over
  F ∧ T)`. With a cutoff BELOW the incumbent's value the incumbent is optimal only
  within the difference (`N1_cutoff_below_incumbent`).
- **N2.** Intersections keep validity; a box valid below c is valid below any c' ≤ c; two
  cutoffs: valid below the smaller; a LOOSER box is valid (an old snapshot is safe).
  **Mixed: a box valid for F intersected with one valid below c is valid below c ONLY:
  the global bounds, once the fixing rule has written into them, are NO feasibility
  test** (`N2_global_bounds_are_no_feasibility_test`; with an inexact z even a BETTER
  point can be outside, `N8d_better_point_outside_G`): admit an incumbent on the problem
  as given, never by the global bounds.
- **N3.** A bound a row implies on a valid box is valid, with the floor for an integer
  column; the rows' example `2x + 3y ≤ 6`, integers in [0, 10]: upper bounds 3 and 2.
- **N4, the fixing rule.** For ANY multipliers y, `d = c − Aᵀy`, `z = dualBound(y)` (the
  weak-duality bound over the LP's box): `f x ≥ z + d_j·(x_j − l_j)`; so the rule
  `x_j ≤ l_j + floor((cutoff − z)/d_j)` is valid below the cutoff and keeps the edge
  point; the 1e-9 only loosens. **Bounds moved since the LP:** applied at a bound moved
  INWARD (l' ≥ l) it is valid, only looser; at a bound LOOSER than the LP's it loses a
  point (`N4_looser_bound_cuts_a_point`). Every point worth having must lie in the box
  of the LP that gave z (`N4_point_outside_lp_box_is_cut`): true when that box is valid
  below the cutoff used. **A fractional l_j:** `l + floor(room)` cuts a good point; the
  true form is the floor of the sum (`N4_rule_fractional_bound`): round first or skip a
  column whose bound is not whole. Root cuts among the rows change nothing.
- **N5, REFUTED: the rule with the REPORTED objective.** If one other column has a
  reduced cost of the wrong sign by ε and a box of width w, the reported objective is
  above the safe bound by up to ε·w, and the rule cuts off the optimum
  (`N5_reported_rule_cuts_the_optimum`: min x − w/10⁷, w up to 3·10⁷: reported 0, safe
  −3; the incumbent has value 1; the rule says x ≤ 1 and loses x = 2 with value −1).
  True: the rule with `z ≤ dualBound(y)` for the SAME y that gave d
  (`N5_safe_rule`); a better valid bound from OTHER multipliers cuts the optimum too
  (`N5_bound_of_other_multipliers_cuts_the_optimum`): so neither the reported objective
  nor a node bound that is a maximum over several LPs is a z. **Step 4 is built on the
  safe form: z = min(reported objective, the checked dual bound of the root LP that gave
  the reduced costs)** (read how `nodeBound(objective:parent:)` and STB-03.5 compute a
  checked bound, and whether the root's `NodeState` can carry it; if no checked bound
  exists for the root LP (a missing column side: `dualBound` gives no number), the rule
  is skipped). **The EXISTING rule at the nodes (`applyReducedCostFixing` with
  `parent.objective`) has the same gap: it is older code, not yours: do not change what
  it does at the nodes; write one bare failing test for it in the finding suite if you
  can show it with the engine (a parent LP that ends with a reduced cost of the wrong
  sign inside the dual tolerance on a column with a wide box, where the search then
  loses the optimum), and if you cannot, say what you tried** (the owner's rule: a claim
  that something cannot be tested gets its attempt).
- **N6, a node.** A bound derived on the node's box is valid for the node's points;
  merging it into the changes keeps them; children stay inside. **A node closed by
  propagation, when the global bounds are valid only below c, proves "no point better
  than c here", NOT +∞** (`N6c_infinity_overclaims`): it hands over the cutoff as a node
  cut off by its LP bound does (`N6c_hand_over`, through `cutoff_hand_over_rule` of
  `NodeBound.lean`), and at most the SMALLEST cutoff the global bounds were tightened
  with (`N6c_claim_smaller_cutoff`). The same holds for a node whose LP runs on global
  bounds ∩ changes: it proves `min(LP bound, c)`, also when the LP is `.infeasible`
  (`N6_node_bound_with_G`): today an infeasible node hands over +∞: with the option on
  and the fixing rule having written into the global bounds, that overclaims. The
  reader's simplest repair: when the fixing rule writes into the global bounds, record
  `handedOver(cutoff)` in the tree's pruned bound once (`N6c_final_claim`). Build that
  (or what you find sounder), test that the search's final bound is never above the
  true optimum on your models, and list it as an open choice. Tightened continuous
  bounds for this node's LP only: its minimum is not below the node's and still a bound.
- **N7.** A bound derived at a node is not valid globally (a child with `x ≥ 1` derives
  `y ≤ 0`; written into the global bounds it cuts off a point of the sibling).
- **N8.** A propagation stopped by its work limit has derived fewer bounds, each valid.
  The 5% of row 7 is a measurement.
- Not proved: doubles; that the propagator computes implied bounds correctly (PRP-01's
  proofs and review cover it within its tolerances); that reported reduced costs equal
  `c − Aᵀy`.
