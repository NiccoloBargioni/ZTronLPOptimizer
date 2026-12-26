# rep-tre1b: two high findings in the search (kits REP-leaf, REP-notwhole, REP-final2) — running report

Model: claude-opus-5-6. PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`,
S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1b`.

## State before (nothing changed)

- PKG equal to `S/base` and to the repository (diff -rq, 11:14 UTC). Baseline build 759 s (load 400 to 1,000), exit 0.
- Red before (`S/logs/red-before.log`): `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure` (seeds 52 and 183, both
  methods), `theNodeRuleDoesNotFixFromABoundThatIsNotWhole` (both methods), and the two that stay red.
- `--filter ZTronLPBranchAndBoundTests`: 1,377 tests, 237 red names, 760 s (`…-before.log`, `…-names-before.txt`).
- `--filter ZTronLPOptimizerTests`: 82 tests, 70 s (`…-before.log`, `…-names-before.txt`).

## Lean

- Finding 1: no claim beyond the tree's bookkeeping.
- Finding 2: `N4_rule_fractional_bound` covers the lower side only, with the exact bound and reduced cost. New:
  `S/lean/FractionalFixing.lean`, compiled clean with the 4.36.0 binary (`S/logs/lean-fractional.log`; axioms propext,
  Classical.choice, Quot.sound): `F1_rule_lower`, `F1_rule_upper`, `F1_rule_lower_below`, `F1_rule_upper_below`,
  `F2_whole_lower`, `F2_whole_upper`, `F3_nothing_left_lower`, `F3_nothing_left_upper`, `F5_the_finding`; refuted:
  `F4_upper_bound_less_the_floor_cuts_a_point`. To be copied to `verification/lean/`: the code cites it there.

## Finding 1: a leaf that stays unresolved is closed with its bound kept (kit REP-leaf)

**Built as decided. The finding's own test stays red, because it asks for `.optimal`, which the decision forbids here.**

- Code: `TreeSearch.leftUnresolved` (at the cutoff: closed as any leaf; else the tree keeps it and the node hands over its
  bound), called where the search threw before (`expand` after a whole solve, `expandSolvedWhole` without an answer);
  `SearchTree.leaveUnresolved`, `unresolvedBounds`, `leastUnresolved`, `summary()` (counts the leaves the last
  incumbent does not answer for, one warning; without a point the reason is the failure as before),
  `unresolvedWarning`. `boundWithinGap` split into `isWithinGap(_:)`, same arithmetic. Nothing in `BranchAndBound.swift`.
- Status: `.feasible(stoppedBy: .searchExhausted)`, which exists for exactly this ("ran out of nodes with its bound
  outside the gap"). No false reason, no new case. `StopReason.searchExhausted` (Status.swift, not my file) lists the
  causes: one is missing now ("and after a leaf was left unresolved (one warning then names the leaves)").
- The test `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure`: seeds 52 and 183 now return the exact optimum
  (22.81584222540127, -5.803822008420003), both engines, as `.feasible`, bounds 16.42127 and -9.32418. `.optimal` would be
  wrong by the package's own rule: `IncumbentRule` admits the planted point of that leaf at 1e-7 (it misses rows by 9e-8),
  worth 12.0 and -9.324. HiGHS 1.16.1: 12 and -9.32419 at its default tolerances, 22.8158 and -5.8038 at 1e-9.
  Twin: `theSearchGoesOnPastARefusedLeaf` (52, 183 default; 155 dual without presolve rules).
- The first pass's guard `aLeafRefusedAfterItsWholeSolveIsStillAFailure` (green before) asserts the throw that the decision
  removes: red now, left as it is; twin `aLeafRefusedAfterItsWholeSolveIsClosedWithItsBoundKept`.
- Guards (green): `anUnresolvedLeafBelowTheIncumbentLeavesTheAnswerUnproven`,
  `anUnresolvedLeafTheIncumbentCoversLeavesTheProof`, `aSearchWithAnUnresolvedLeafAndNoPointIsAFailure`,
  `aLeafTheCutoffClosesIsNotUnresolved`, `aWholeSolveWithoutAnAnswerKeepsTheBoundOfTheNode`,
  `theTreeCountsTheUnresolvedLeavesByItsLastIncumbent`, `searchesWithAnUnresolvedLeafAgree` (20 runs; 2 threads),
  `theSearchesOfHealthyModelsAreUnchanged` (300 models, both engines, bit-identical).
- Probe, 9,730 searches (`logs/probe-before-all.txt`, equal to the first pass's after-record; `logs/probe-leaf-all.txt`,
  `logs/compare-leaf.txt`): 104 moved in some number, all of them failures before; 22 statuses, each
  `.numericalFailure` -> `.feasible(.searchExhausted)`; 15 have an exact optimum and return it; 7 (models 85 and 143) have
  no exact point and return an admitted one (`leaves.py`). No answer contradicts HiGHS or exact arithmetic, before or after.
- 109 searches end with an unresolved leaf (112 leaves, all of the family built at 0.9 of the tolerance): 22 `.feasible`,
  87 the failure, 0 `.optimal`. None of the 87 has a point in exact arithmetic.
- Cost: nodes 150,861 -> 151,046, LP iterations 764,626 -> 766,213, whole solves 369 -> 372, all in searches that ended early.
- 2 threads, 100 runs each on seeds 52, 155, 183 with both engines: always the status and objective of one thread.

## Finding 2: the node rule from a bound that is not whole (kit REP-notwhole)

- Code (`TreeSearch.swift` only): `applyReducedCostFixing` takes the floor of the SUM at a lower bound that is not whole
  (`highest(from:room:tolerance:)`) and the ceiling of the difference at an upper one (`lowest(...)`), rounded outward by one
  ulp before the floor; from a whole bound it computes the old expression, bit for bit. It returns `false` when a column has no
  value left under the cutoff, and `process` closes the node at the cutoff before any LP.
- **Two cycles.** Version 1 (green on the finding and its guards) refused a healthy case, found by re-reading it: a bound a hair
  ABOVE a whole number (0.1*3*10 = 3.0000000000000004) left "no whole value" and closed the node, although `IncumbentRule`
  admits 3 there (tolerance 1e-7) and the old form kept it. Red first (`logs/hair-red.log`: 4.2 returned as `.optimal` for an
  optimum of 4, both engines, hairs from one ulp to 5e-8), then version 2: the bound itself is kept when the whole value
  beside it is within `IncumbentRule`'s tolerance; the node is closed only beyond that. Guards:
  `aBoundAHairOffAWholeNumberKeepsThatValue`, `aSearchKeepsTheWholeValueAHairBelowItsBound`,
  `boundsAHairOffWholeNumbersGiveTheAnswerOfTheWholeOnes` (200 enumerated models).
- `rootFixings`: left as it is. It skips a bound that is not whole, which is always valid; `F1_*_below` would cover the new
  form there too, but two green tests of TRE-01.4 pin the skip (`aBoundThatIsNotWholeIsNotFixedFrom`,
  `theRuleAtAnUpperBound`) and no wrong answer comes from it. Only its doc comment changed.
- Re-read pin: the node part of `aBoundThatIsNotWholeIsNotFixedFrom` (NodePropagationTests) asked for the wrong fixing
  [0.5, 0.5]; now [0.5, 1], the old value in a comment.
- Other guards: `theRuleAtTheNodesTakesTheFloorOfTheSum`, `theNewBoundIsWhatItWasFromAWholeBoundAndExactFromAnyOther`
  (100,000 draws), `noBetterPointIsFixedAwayFromABoundThatIsNotWhole` (200 enumerated models),
  `aNodeLeftWithoutAWholeValueIsClosedAtTheCutoff`, `theSearchesOfHealthyModelsAreUnchanged`.
- Measured with version 1 (`logs/probe-new-*`, `logs/compare-new.txt`; HiGHS 1.16.1 in `logs/highs-fractional.txt`), five
  configurations each: `fracinteger` (300 models, quarter bounds, no presolve rules) 75 wrong optima of 1,500 before, 0 after;
  `fracmixed` (300 mixed models, all rules but `.integerRounding`) 127 of 1,500 before, 0 after; every moved answer is HiGHS's
  optimum. `edge*` (default rules, 1,000 searches): only finding 1's five answers move. To repeat with version 2.

- One answer of the hair test was NOT my rule and is no finding: model 148 with hairs of 1e-8 and 9e-8 ends one objective step
  above a point that is admitted but outside the exact bounds, with the old rule too (`logs/hair-old-rule.log`). Exact optimum
  of the model as given: 20.0, which the default rules return; without rules 12.75. A hair of that size moves the LP values by
  more than the step cutoff forgives (1e-9 relative). The test keeps hairs up to 1e-10 and says so.
- Kit filter on the clean build (`logs/notwhole-kit-run-v2.log`, 155 tests, 19 red names): new red only
  `aLeafRefusedAfterItsWholeSolveIsStillAFailure` (the decision) and `theStopReasonNamesTheUnresolvedLeaf` (my new low finding).
  Kit REP-notwhole taken: TreeSearch, SearchTree, SearchRepairFindingTests, NodePropagationTests.
- Switch binary of version 2: state `before` reproduces the first pass's record of the 9,730 searches exactly, state `leaf`
  that of kit REP-leaf exactly (`logs/probe-v2-*-all.txt`).

## New finding (medium, older code): `aNodeDroppedAsUnboundedLeavesTheAnswerUnproven`

A node LP that claims `.unbounded` beside an optimal root is dropped with a warning (`TreeSearch.solveAndExpand`, `case .unbounded`)
and hands over no bound (`pruned` stays +inf). When another node hands over a finite bound nothing shows that a part is
missing: scripted engine, dropped leaf worth 0.75, answer `.optimal` with 1 (`logs/new-findings-red.log`). Same code in
`S/base`. The older `findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn` sees only the case where every node is dropped
(+inf is refused then). Medium and not higher because a real engine must first verify a false ray at a node beside an optimal
root; not seen, and not searched for. Repair to offer, one line: hand over `node.bound` there. Not built.

## New finding (low): `theStopReasonNamesTheUnresolvedLeaf`

`StopReason.searchExhausted` (ZTronLPCore/Solve/Status.swift, not my file) lists its causes and not the unresolved leaf.
Sentence to add: "and after a leaf was left unresolved (one warning then names the leaves)".

## Finding 2, measured with version 2

- 9,730 searches (`logs/probe-v2-{leaf,both}-all.txt`), whole bounds, all configurations: state `both` equal to state `leaf`
  in every number (status, objective, bound, nodes, LP iterations, whole solves, node LPs, unresolved leaves). The 300 mixed
  models are in it; `theSearchesOfHealthyModelsAreUnchanged` pins them (300 models, both engines, all defaults).
- New families (`logs/compare-new-v2.txt`): the same numbers as with version 1: 202 answers `.optimal` with a worse point
  before (75 `fracinteger`, 127 `fracmixed` of 3,000), 0 after; 9 more searches that stopped unproven are `.optimal` now;
  no answer contradicts HiGHS or exact arithmetic. Nodes `fracmixed` most-fractional 69,029 -> 41,648 (wrong fixings cost nodes
  too), the default configurations +1.5 to +3 %.

## Whole targets on the final build (`logs/*-after.log`, `*-names-after.txt`)

- `ZTronLPBranchAndBoundTests`: 1,395 tests, 706 s, 237 -> 238 red names.
  New: `aLeafRefusedAfterItsWholeSolveIsStillAFailure` (the decision); `theStopReasonNamesTheUnresolvedLeaf` (my finding);
  `theSearchWithGomoryAndMIREnds` (its 2 s limit after 1 node under load; alone 3 of 3 green in both states);
  `withCutsAPointNear1e15...Unbounded` (alone 3 of 3 red in both states; green in the before run because its 10 s limit ended it).
  Gone: `theNodeRuleDoesNotFixFromABoundThatIsNotWhole` (repaired); `aLimitOfTheCallerLeavesTheOldAnswer` (0.5 s limit measured at
  92 s in the before run; alone 3 of 3 green in both states); `theObservedEngineIsTheSearchOfSimplexItself` (alone 2 of 3 red
  in both states).
- `ZTronLPOptimizerTests`: 82 tests, 45 s, 8 -> 10. New: `anOptimalPointStaysInsideLargeIntegerBounds`,
  `ordinaryIntegerBoundsAreUnaffected`: the race in `Automatic()` (item 62 (a2)). Interleaved with a build without my changes
  (`logs/alone-optimizer.txt`, 15 runs each): 14 and 7 red there, 14 and 6 red here; never `BranchAndBound`'s own answer.
- Lint (`logs/lint-after.log`): identical to the first pass's final lint, no line of my files.
- The checkout has moved since `S/base`: `TreeSearch.swift` changed there (dual-proof part). My changes merge without a conflict
  (`diff3`; result in `authors/scratch/merge/merged.swift`, not built). Do not copy my `TreeSearch.swift` over it.

## Option for the owner, measured, not built: prove the unresolved leaf empty

`logs/tight-leaf-v2.txt`, per leaf, `plantedmixed`, 7 configurations: 112 leaves left unresolved, 109 of them refused twice; one
more solve at 1e-9 ends `infeasible` with a certified Farkas ray in 102 (dual and primal alike), with a point that is refused
again in 7. Such leaves would be closed by a proof (seeds 52 and 183 `.optimal`). Against it: `IncumbentRule` admits a point in
those leaves at the package's own tolerance.

## The last whole run (after the last change, a failing test only) and what else was run

- `ZTronLPBranchAndBoundTests` again (`logs/green-after.log`, `*-names-final.txt`): 1,396 tests, 675 s, 237 -> 242 red names. New
  beside those above: `aNodeDroppedAsUnboundedLeavesTheAnswerUnproven` (my finding) and three that read a clock under load:
  `anUnboundedIntegerModelIsAnsweredUnbounded`, `theUnboundedAnswerCarriesAPointAndARay` (a 60 s limit in a test that took 158 s),
  `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`: alone 3 of 3 green in both states, and green in the whole run before this
  one on the same sources. `theSearchWithGomoryAndMIREnds` is green again.
- `ZTronLPIntegrationTests` (not asked for; both saved bundles, 392 and 399 s): the same 10 red names. Issues 41 -> 46: every failing
  answer in both states ended at the 240 s limit; no wrong answer called optimal.
- MIPLIB 3, nine models, one thread, default configuration with the primal and the dual engine, 60 s or 3,000 nodes
  (`compare-miplib.py`, against the first pass's record): the 5 of 18 searches that no clock ended (`p0033` optimal 3089, `flugpl`,
  `lseu`) are identical; the other 13 ended at the clock in one of the two states; none wrong. The two propagation
  configurations were stopped before they finished.
- CPU side by side (`logs/interleaved-integer.txt`, 150 pure integer models, 7 configurations, 3 rounds in turn): 56.33 s
  before, 56.06 s after (sums of minima; each configuration between -1.4 and +0.8 %). 300 mixed models, 2 rounds
  (`logs/interleaved-mixed.txt`): 47.80 -> 48.73 s, +1.9 %, configurations between -4.5 and +7.2 % with identical nodes and
  iterations: noise, no measurable cost.
- Kit REP-final2: REP-notwhole plus the failing test above. Lint unchanged.

## Beside the repairs

- `catch let failure as SearchFailure` around the root's expansion (`BranchAndBound.swift`, line 851 of `S/base`) can no longer be
  reached: only `solveAndExpand` still throws one. Left: not my block.
- An unresolved leaf is a warning, not an entry of the defense record: no `DefenseEvent.Kind` fits.

## Not checked

Release build; the merge with today's checkout built and run (it merges without a conflict); MIPLIB beyond the above; whether a real
engine can claim `.unbounded` at a node beside an optimal root.
