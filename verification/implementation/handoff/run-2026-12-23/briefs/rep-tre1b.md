# Brief: second repair pass in the search (two high findings the first pass met)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief.

- PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (the search lane,
  brought to the repository's state of now: the first pass's repairs `REP-final` merged
  with group DEF-00, which made the closure `finished(…)` in `BranchAndBound.search`
  `async` and gave `SearchTree` a `defenseLog`; a debug build that needs one rebuild of the
  branch-and-bound target), S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1b`
  (`base` is that state).
- Read: the first pass's report
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1/authors/report.md` (sections
  "75 (c)", "75 (b)" and "Found beside the brief"), its probe
  `…/rep-tre1/authors/scratch/RepairProbe.swift` and records in `…/rep-tre1/logs/`, its
  exact-arithmetic script `…/rep-tre1/authors/scratch/exact.py`;
  `R/verification/lean/NodePropagation.lean` (`N4_rule_fractional_bound`,
  `N4_fractional_bound_cuts_a_point`) and `R/verification/lean/BranchSplit.lean`;
  `Tests/ZTronLPBranchAndBoundTests/SearchRepairFindingTests.swift` in PKG (the red tests
  are there).
- Whole targets before and after: `--filter ZTronLPBranchAndBoundTests` (about 240 names
  fail on purpose; the first pass's list after its work is
  `…/rep-tre1/logs/` names-after) and `--filter ZTronLPOptimizerTests`.
- Your files: `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `BranchAndBound.swift`,
  `SearchTree.swift`, `NodeLPStrategy.swift`, the target's `Constants.swift`. **Another
  agent edits `BranchAndBound.swift` today (a final check inside `finished(…)` and in the
  function that ends the search): keep your change there to as few contiguous blocks as
  the repair allows and list the line ranges per file in the report.** Not yours:
  `DualProofPool.swift`, `Sources/ZTronLPCore/Model/Propagation.swift`, anything outside
  the branch-and-bound target. New finding tests go into the same
  `SearchRepairFindingTests.swift`.

## The findings, in this order (kits `REP-leaf`, `REP-notwhole`, then `REP-final2` holding both)

1. **High, the DEFAULT search: one refused leaf ends the whole search in a failure.** Test
   `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure(seed:optimum:)` (red; seeds 52, 183
   with the default engine, 155 too with the dual one, of the 250 models built at 0.9 of
   the tolerance). After the first pass a leaf whose LP point, rounded, is not admitted,
   with nothing to branch on, gets one whole solve; when that leads nowhere again the
   search throws `SearchFailure.unresolvedPoint` although the tree holds an exact optimum
   elsewhere. **Decided for the absent owner (the session's decision): such a leaf is
   closed as unresolved and its bound is kept; the search goes on.** What must hold:
   - The leaf's bound (the larger of the node LP's and the whole solve's checked bound,
     as `expandSolvedWhole` computes it; the parent's where there is none) stays in the
     bound the search proves: the proved bound at the end is the smaller of what the tree
     proves otherwise and the least bound of an unresolved leaf. This is the ordinary
     bookkeeping of a branch-and-bound tree (the proved bound is the least bound over the
     leaves not closed by a proof); no new theorem is needed for it. If you find you need
     a claim beyond that, the rules' stop applies (Lean first).
   - At the end: with an incumbent whose value the proved bound reaches within the gap
     rule the search already applies, the answer is `.optimal` as for any other search
     (the leaf cannot hold a point better than the incumbent by more than the gap). With
     an incumbent that the bound does NOT reach, the answer must not say `.optimal`: it is
     the status the package already gives for "a point and a bound that have not met"
     when a search ends early, with the bound and gap reported honestly and one warning
     that names the unresolved leaves (their number and the least of their bounds). Use an
     existing status; if none fits without a false reason, say which you took and why, as
     the first open choice in the report; do not add a public case unless nothing else is
     true. With NO incumbent at the end and at least one unresolved leaf: the failure as
     today (`.infeasible` would be a false answer: the leaf may hold a point).
   - A leaf closed by the cutoff before or after its whole solve is not unresolved. An
     unresolved leaf whose bound a later incumbent reaches no longer weakens the proof:
     the bookkeeping must see a falling cutoff.
   - Parallel workers and the deterministic mode: the bookkeeping lives where the tree's
     other bounds live; twenty deterministic runs agree; a 2-thread run reaches the same
     status and objective.
   - **The measured cost and the answers:** rerun the first pass's probe on its 9,730
     recorded searches and on the 250 edge models (both engines): every status or
     objective that moves is listed and checked (HiGHS at `/opt/homebrew/bin/highs`, or
     `exact.py` at the tolerance's edge); no `.optimal` worse than the exact optimum, no
     `.infeasible` on a model with an exact point, before and after. Count how many
     searches end with an unresolved leaf at all, and how many of them still end
     `.optimal`.
   - Guard tests (green confirmations, in your file): a planted unresolved leaf (use or
     add a `package` test seam; no public API) with a bound below the incumbent: not
     `.optimal`, bound honest, the warning once; the same with a bound the incumbent
     covers: `.optimal`; no incumbent: the failure. A healthy search (the families the
     first pass used, 300 models): bit-identical statuses, objectives, nodes and LP
     iterations to the state before you.
2. **High, behind an option, older code: the node rule fixes from a bound that is not
   whole.** Test `theNodeRuleDoesNotFixFromABoundThatIsNotWhole(method:)` (red: `.optimal`
   1.2 for an optimum of 1.1625, both engines, with presolve rules that leave out
   `.integerRounding`). Build the proved form: `N4_rule_fractional_bound` (read the
   statement: the floor of the sum, not the bound plus the floor of the room) in
   `applyReducedCostFixing`, for the lower and the upper side; `rootFixings` skips such a
   bound today: bring it to the same proved form only if the theorem covers it as it
   stands there, and say what you did. **Do not weaken the rule for whole bounds:** on
   models whose integer bounds are whole (every default search) the fixings must be
   bit-identical to before: show it on the 300 models (nodes, LP iterations, statuses,
   objectives).

The medium finding `theUnscaledPrimalSimplexFinishesTheNodesOfTheseModels` is not in this
pass (the engine's lane); leave it red. The red tests of item 75 (e) and
`aModelWithAnAdmittedPointIsNotInfeasibleWithPropagation` stay red.
