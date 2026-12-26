# Brief: a node engine hands the search a bound above the optimum of its node's LP (high, in the default search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  **The cause established with its evidence, and a failing test that isolates it without
  a search, is a good hand-back even without a repair.**
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## The finding (red in the checkout since 06:09 UTC, 2026-12-24)

`Tests/ZTronLPBranchAndBoundTests/ReviewDEF01GroupTests.swift`, suite
`ReviewDEF01GroupFindingTests`, test `noBoundOfAnOptimalNodeIsAboveTheNodesOptimum` (0.7 s;
do not edit it). Found by the group review of DEF-01 (its report, section "Critical", item
N1: `R/verification/implementation/handoff/run-2026-12-23/grp-def01/report.md`; the exact
solves in `…/grp-def01/exact/`: `par35node.mps`, `par35node.bas`, `par35.opt`, `node35.*`,
`certify.py`).

`hard_parallel_35` (a seeded model of the review, ill-conditioned by construction), node
engine `Simplex(.primal)`, **no cuts, one worker, deterministic, 60 nodes**: at one node
that ends `.optimal` the engine's optimum is 185.508605542464 and the bound it hands over
(`NodeLPResult.dualBound`) is 185.50860271530678. The same LP (the worker's LP with the
node's bound changes, as the test's wrapper builds it and as it was written to
`par35node.mps`) solved alone is worth **185.3278381**: by both solves of the package
without presolve (185.32783814839317), by GLPK's exact rational simplex, and by HiGHS,
whose final basis is exactly dual feasible with multipliers below 0.48. So the bound is
0.18 above what a point of the node costs (1e-3 relative), on an LP that is not
ill-conditioned at its optimum. With `Simplex(.dual)` as node engine the optimum at that
node is 185.50863145676846 (above as well). A second node, `hard_both8Parallel_35` with
the dual engine: bound 222.2917979351312, exact optimum 222.2763766. **No wrong final
answer was seen** (the 8 searches on the model end optimal at 186.58446717, HiGHS
186.58446705), but a bound above its node's optimum can close a node that holds the
optimum, and then the answer is a wrong optimum called `.optimal`.

## Establish the cause first, with evidence

Nothing is known beyond the numbers above. Questions the session would ask, in order:
1. Is it the engine's answer or the bound made from it? Reproduce the node outside the
   search: the worker's LP, the node's bound changes, the parent's basis, the cutoff and
   the iteration limit that the search passed (record them from the test's wrapper), and
   call `solveNode` alone. Does it end `.optimal` at 185.5086 again? From a cold start?
   With the other engine?
2. If the engine ends on a basis that is not optimal: which reduced costs have the wrong
   sign at that basis on the LP as given (unscaled), by how much, and how far can their
   columns move (so that 0.18 is explained)? Is the engine's test in the scaled problem
   within its tolerance there, and is that what the dual tolerance is meant to allow?
3. The bound the node hands over is said to be a checked one (rows STB-03.5 and the group
   DEF-04: `min(objective, dualBound)`, the multipliers checked on the problem as given,
   §13.17 items 80 to 82 and 86). A bound from multipliers is valid for any multipliers if
   every reduced cost is charged with its column's bound (weak duality). Which term is
   left out or taken as 0 here, so that the "checked" bound is 0.18 too high? Read where
   `dualBound` is made for a node (`Sources/ZTronLPSimplex`, grep `dualBound`,
   `checkedBound`, `checkedReducedCosts` in `Sources/ZTronLPCore`).
4. How often: over the review's seeded sets (`ReviewDEF01GroupSearches` in the same test
   file builds them: kinds, seeds, `hard`), count the optimal nodes whose bound is above
   the node's LP alone by more than 1e-6 relative, with the reference checked by HiGHS on
   the written file wherever the two solves without presolve are apart.

## What the repair must reach

**A bound handed to the tree is a lower bound of every point of the node** (in the
minimization form), whatever basis the engine stopped on: charge what the multipliers
leave (the owner's rule on defenses applies the other way too: weaken by the measured
error, do not throw the node's answer away; a bound that is lower by what the reduced
costs can cost is still a bound, and the node is still solved). Where the engine's
"optimal" is not optimal by more than its tolerances allow, say whether that is a second
defect and give it its own failing test; repair it only if the bound's repair is in a kit
and time is left.

Mathematics that is not a standard theorem gets its Lean proof first
(`S/lean/NodeBoundCharged.lean`, exact arithmetic over Rat, with a header that says what
is proven, what is refuted and where the claims stop). `R/verification/lean/DualBound.lean`
and `NodeBound.lean` hold what the bound's builders proved (read their headers, "where the
claims stop": the answer to question 3 is likely a hypothesis there that the code does
not meet): build on them.

## What must not move

- **Do not change `Sources/ZTronLPBranchAndBound`**: another pass's kit is being applied
  there tonight. If the cause is in how the tree reads the bound, hand back the cause, the
  isolating test and the change you would make, as text.
- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'ReviewDEF01GroupFindingTests|CheckedDualBound|CheckedNodeBound|NodeBoundReach|DualProofCutoff|ScalingOptimality|ReviewDEF01Step1|HotStart|SimplexOlderFinding'`.
  Every name new or gone is yours to explain; a test that reads a clock is rerun alone
  before it is counted.
- The review's audit stays sound: `ReviewDEF01GroupSearches` (in the same file; long: one
  chunk per hold) counts node LPs cut off below their cutoff: none before, none after.
- The corpus once at the end, each alone in its own hold: `ZTronLPIntegrationTests`
  filters `miplib3WithCutsPrimalNodes`, `miplib3WithCutsDualNodes` (1.5 to 4 minutes
  each), and say how the node counts moved (a lower bound closes fewer nodes).
- No public declaration added, renamed or removed.

## Final message (at most 40 lines)

Your exact model id first; the cause with its numbers (questions 1 to 4); the repair with
file and line ranges, or why there is none; red to green by test name; the count of
question 4 before and after; what it costs in nodes on the corpus tests; the kit
(`S/kits/REP-final`, made with `snap.sh`); every test red now that was green before; the
Lean file and its theorems; what you did not check; decisions taken alone.
