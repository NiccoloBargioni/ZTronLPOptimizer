# Repair of the critical finding of PRE-12's closing review: the promise of an implied free column is checked at the end

The owner's word (2026-12-13): "Yes" to "repair the critical finding next, with its failing
test as the target and test attempts for the two neighbouring paths first". It covers this
one finding. It covers no other finding of the review (the medium one on the last place,
`allCases`, the two on wording) and nothing else: leave those as they are.

## What is wrong, as measured by the session

Rule P6 takes a column with bounds when `isImpliedFree` says its row implies them over the
working bounds of the row's other columns, and drops the bounds with the column. The
theorem behind it (`ImpliedFreeColumns.lean`, `expanded_within_bounds_of_box_pos`, `_neg`)
assumes that the other columns end **inside the box the test read**. One place in the
presolve moves a column outside every box that was read before: `normalizeBounds`
collapses bounds that cross by at most `feasibility·(1 + |xl|)` to their midpoint, half the
gap outside. The value the postsolve gives the removed column is then outside its bound by
the ratio of the two entries times half the gap, and nothing limits the ratio.

Two models, both red in the checkout and in `pkg` (`brief/red-before.log`, 12 issues):

1. The reviewer's (`Tests/ZTronLPSimplexTests/ReviewPRE12GroupSimplexFindingTests.swift`):
   `min x0 + 2r·x1`, `x0 + r·x1 = r`, a row `x1 ≥ 1 + eps`, x0 in [0, r], x1 in [0, 1],
   r = 1e6, eps = 1e-7. The singleton row crosses the bounds of x1 **in the same pass,
   before P6 reads them**; P6 takes x0 over the crossed bounds; x1 is collapsed to
   1 + eps/2. Both simplex methods: "optimal", x = [−0.05000000016, 1.00000005], no
   warning. Without presolve: "infeasible".
2. The session's (`Tests/ZTronLPSimplexTests/ImpliedFreeRowMateTests.swift`,
   `aRowMateWhoseBoundsCrossInALaterPass`): the same with the bound of x1 arriving one
   pass later (`x1 + x2 ≥ 6 + eps`, `x2 = 5`): P6 reads x1 in [0, 1], sound at that
   moment, and takes x0; in the next pass the bounds of x1 cross and collapse. "optimal"
   with x0 = −0.05 (eps 1e-7) and −0.095 (eps 1.9e-7); without presolve "infeasible".

With the rule as it was before PRE-12.3 (the guard `free` only) both tests pass: the
presolve ends "infeasible" by itself (run by the session with the reviewer's mutant M0).

A third attempt in the same file (`aRowMateLeftOutsideItsBoundWithinTheTolerance`: no
crossed bound anywhere, the engine might leave the row-mate basic outside its bound within
the tolerance) **passes** on the code as it stands. It is no target; it must stay green.

Refusing a column in `isImpliedFree` while another column of the row has crossed bounds
would answer model 1 and not model 2. The repair below answers both with one mechanism.
Do not add that guard as well unless the mechanism below cannot answer model 1; say so.

## The repair to build

**The promise is checked once, after the passes, over the final working bounds; where it
does not hold, the presolve runs again without implied free columns.**

1. `PresolveWorkspace`: a function (name yours, e.g. `impliedFreePromisesHold()`) that
   walks the recorded P6 steps. For each step whose column had a finite bound when it was
   taken, it computes the range of `(rhs − Σ_{k≠j} a_ik·x_k) / a` over the **final**
   working bounds `[xl[k], xu[k]]` of every other column with an entry in the row, whether
   that column is still active or was removed since (check, kind by kind, that the
   workspace's `xl`/`xu` of a removed column still contain the value it was removed with:
   a fixed column, a column a forcing row or P4 fixed at a bound, an empty column, a slack
   of P5, a column of P6; after a collapse they are the midpoint twice). The row is no
   longer active, so `impliedBounds` and the row activity do not apply: walk the row
   itself (the transpose), with the sums rounded outward as the activity rounds them, the
   difference and the quotient as `impliedBounds` has them. Then the same comparison as
   `isImpliedFree`, with the same `impliedFreeTolerance(coefficient:)`. A NaN or an
   infinite side where the column has a finite bound: the promise does not hold.
   This is the theorem again, with the final boxes for the boxes: no new mathematics. If
   you find you need a statement the Lean file does not have, stop and say which.
2. `Presolve.run(_:tolerances:mode:options:stop:)`: after `runPasses` ended without a
   halt, ask. Where a promise does not hold, run the passes again on a fresh workspace
   that takes no implied free column (an internal switch of the workspace that
   `freeSingletonEntry` reads: `free || (switch && isImpliedFree(…))`); that run's result
   is the result. The second run takes only free columns, so nothing is asked of it: at
   most two runs. `stop` is asked as before; a stop in the second run returns `nil` as
   everywhere. A first run that halts "infeasible" is returned as it is.
3. Nothing else changes: not `normalizeBounds` (its value is pinned bit for bit), not the
   tolerance, not `isImpliedFree`, not the postsolve, **no engine file**
   (`Sources/ZTronLPSimplex`, `Sources/ZTronLPInteriorPoint`, branch and bound). The whole
   repair lives in `Sources/ZTronLPCore/Model/` (`Presolve.swift`, `PresolveWorkspace.swift`,
   `PresolveRules+FreeColumnSingletons.swift`, `PresolveRules+Activity.swift` as needed).
4. Whether a caller can see that the first run was withdrawn: build the smallest thing
   your own tests need (the steps of the result already show it: no P6 step with a bounded
   column). If you think a field in the statistics or a warning is owed, do not build it:
   say so in the report.
5. The comments: the header section "Implied free columns (PRE-12.3)" of
   `PresolveRules+FreeColumnSingletons.swift` says what holds. Add what the check is, why
   the collapse is the one place that breaks the box, and that the second run is the rule
   as it was before PRE-12.3. Do not rewrite sentences you do not change (one of them
   names a mode `.reduceMILP` that does not exist: an open finding with its own failing
   test, not yours to repair).

## Tests

- **Targets, to go green unchanged:** `ReviewPRE12GroupSimplexFindingTests` (4 issues now)
  and `ImpliedFreeRowMateTests.aRowMateWhoseBoundsCrossInALaterPass` (8 issues now). Do
  not edit either file.
- **To stay as they are:** `ZTronLPCoreTests.PresolveTests`, `PresolveActivityTests`,
  `FixtureTests` green (among them `impliedFreeSingletonsAreRemoved`, which asserts that
  P6 alone takes every planted implied column: it is the test that no healthy column is
  withdrawn on the family, and `impliedFreeSingletonsPostsolveInsideTheirBounds`);
  `ImpliedFreeRowMateTests.aRowMateLeftOutsideItsBoundWithinTheTolerance` green. Suites
  that are red on purpose stay as red as they are, with the same issue counts:
  `PRE12FindingTests` (2), `ReviewPRE12GroupCoreFindingTests` (3),
  `PresolveReviewFindingTests` (39), `SlackColumnsReviewFindingTests` (12).
- **Yours, new, in `Tests/ZTronLPCoreTests/PresolveTests.swift` under a `// MARK:` of
  their own:** (a) the two models through `Presolve.run` with the default options: the
  outcome is "infeasible", as with the rule before PRE-12.3; (b) the check itself on a
  workspace after its passes: false on the two models, true on a model where the bounds of
  a row-mate shrink after the column was taken and stay inside what was read (the column
  stays removed, the P6 step is in the result); (c) a model where the first run is
  withdrawn and the problem is feasible: the second run's result has no P6 step with a
  bounded column and postsolves a point inside every bound; (d) the count: over the 100
  instances of `impliedInstance` and under the three rule sets of the PRE-12.4 test, how
  many first runs are withdrawn. Assert the number you measure and report it (0 is
  expected; any other number is a result to report, not to tune away).
- No locks, no `Thread.sleep`, no `@unchecked Sendable` in a test.

## How you work

- Only in `/private/tmp/claude-501/s/917492272677/scratchpad/pre12r`. `pkg` there is your
  package of PRE-12, brought to the checkout's state of now (your three kits and the step-4
  test applied, the review's finding tests and the session's attempts added). Never write
  into `/Users/admin/Documents/ZTronLPOptimizer`. No network, no sub-agents, no git command
  that changes anything.
- When your tests are green: `bash /private/tmp/claude-501/s/917492272677/scratchpad/pre12r/snap.sh REPAIR`
  (once), and keep the tails of your runs in `kits/REPAIR/` (`green.log` for the targets
  and the suites above).
- `brief/review-report.md` is the review; `brief/ImpliedFreeColumns.lean` the proof.
- **Budget: 8 minutes.** At 8 minutes stop and report what you have, built or not; do not
  run past it to finish.
- Your final message is the report: what you built (file and function), each test with its
  result and the number it measured, what the red-on-purpose suites show, every decision
  you took that this brief did not, what you did not check, and the minutes spent.
