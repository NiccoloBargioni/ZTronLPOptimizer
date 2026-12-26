# Review of step UNB-01.2 (the feasibility search), 2026-12-22

Tree: `step2/tree` (after the whole group). Test file:
`step2/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step2Tests.swift` (1 finding test, red;
5 confirmations, green). Run: `step2/review.log` (the file with the group's suite, 24 tests: the
group's 18 and my 5 confirmations pass, my finding test fails with 2 issues, 4.0 s in all).

## Findings

### 1. High: the search for a point can wander off on a model that has a point

`Sources/ZTronLPBranchAndBound/BranchAndBound.swift:886-896` (`feasibilitySearch`), the zero
objective.

With every cost zero, every node's bound is 0. Best-bound selection becomes one big tie and the
plunge keeps going out along the integer columns that have no upper bound. On a feasible model
the search can then run without end. `Step2Models.wandering` is a model that a seeded random
search found: it has 5 integer columns ≥ 0 with no upper bounds and 3 equality rows with
coefficients in −9…9. The point (4, 8, 5, 5, 9) satisfies the rows, and z ≥ 0 sits in no row
with min −z. So the integer problem is unbounded, and §9.5 answers `.unbounded`. Measured
(ran it):

- `BranchAndBound(deterministic: true)` with the option set, on the zero-cost problem, under a
  10 s limit: `.noSolution(stoppedBy: .timeLimit)`, 24,856 nodes, 4 open, no point.
- The outer default search (`BranchAndBound()`, 10 s limit): `.infeasibleOrUnbounded` after
  10.0 s. One other parallel run found (200, 253, 285, 299, 2) at node 4,714. The search walks
  outward, and luck decides whether it finds a point.
- The same rows with an objective that is bounded below on the box (min Σ xⱼ, z fixed at 0):
  `.optimal` in 59 nodes, 10 ms.
- In the random sample (150 feasible models, 5 columns, 3 rows), the default search for a point
  hit its limit (3,000 nodes or 0.5 s) on 2 models. With `heuristics: .none` it hit the limit on
  3. In the smaller sample (4 columns, 2 rows, coefficients in −3…3) it hit the limit on none.

Without a limit from the caller, the deterministic search does not return on this model. Before
the group, `.infeasibleOrUnbounded` came back in about a millisecond. This is the feasible-model
side of the author's open choice 1, which only covers models with no integer point. The cause
here is this step's choice of the zero objective, and a budget would not decide this model
either.

Smallest repair, not built: give the search an objective that is bounded below on the box,
instead of zeros. Use +1 on a column with a finite lower bound and no upper bound, −1 on the
mirror case, and 0 elsewhere. The relaxation then stays bounded, so no ray passes and the
search still does not call itself. The feasible set is the same (`u3_same_set` holds for any
c′). The search then has a best bound to follow. I measured this on one model only (above), so
it is a direction, not a proof of termination. Free integer columns would still have cost 0. A
budget of its own (open choice 1's other reading) is the alternative.

Test: `ReviewUNB01Step2FindingTests.theSearchForAPointFindsThePointOfAFeasibleModel`. It fails
in two ways, each under a 2 s limit of its own: the search gives `.undecided`, and the answer is
`.infeasibleOrUnbounded` instead of `.unbounded`.

No other findings.

## Checked and found sound

- **The row, as worded.** `feasibilitySearch(_:context:) async throws -> (FeasibilityOutcome, [Double]?)`
  and `FeasibilityOutcome { feasible, infeasible, undecided }` are as written. The function runs
  this strategy on `lp.withObjective(zeros)` with `stopAtFirstIncumbent`, under
  `context.silenced()`. The done-when test meets the row: `.feasible` with an admitted point on
  the first model and `.infeasible` on the second, under 6 configurations.
- **Same feasible set.** `withObjective` changes only `c` and `c0`. The matrix, bounds, row
  sides, integer columns, sense and names are kept. Zero costs stay +0 under maximisation. Test:
  `theZeroCostProblemHasTheSameFeasibleSet`.
- **Silenced.** `SolveContext` has no channel besides `progress` that reaches the caller. Its
  fields are time limit, threads, memory, metal, warm start, progress and accelerator. The inner
  answer's warnings and history are discarded. The group's `theFeasibilitySearchIsSilent` pins
  the events.
- **Limits.** The time limit counts from the call. The node limit is the strategy's. A
  cancellation is seen. A limit, cancellation, memory stop or failure gives `.undecided`.
  `.infeasible` comes only from the status `.infeasible`. Under `.reduce`, a run that dropped
  candidates is a `.numericalFailure`, so it gives `.undecided` (read). The group's tests pin
  the node limit, time limit 0 and cancellation.
- **The point.** It is admitted on `lp` as handed in, at the engine's feasibility tolerance. The
  second test is real: a point that the tree admits on its presolved problem but the problem as
  given does not is refused. This is the open finding 3 of PRE-22: a side freed by P2, with a
  column 0.9e-7 over its bound. The outer search then keeps the old answer and shows no point.
  Tests: `aPointTheProblemAsGivenDoesNotAdmitIsRefused`, and `aPointWithinTheToleranceIsTaken`
  for a point 0.5e-7 over its bound.
- **The search does not call itself.** On c = 0, `rayCheck`'s objective test cᵀr < −τ·max(1, …)
  fails at every τ ≥ 0. The interior point's node worker is a dual simplex engine. Read; the
  group's own confirmation measures it.
- **More models and settings.** Mixed and maximised models (`continuousUnbounded`): primal,
  dual and `.reduce`. The subset sum with 2 and 8 workers, not deterministic: default, no
  heuristics, `.reduce`. Parity models made feasible (2x − 2y − w = 1, 3x − 3y − w = 1) with the
  default search, plain search, interior point with no presolve rule, cuts and `.reduce`. Every
  one gives an admitted point. Tests: `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`
  and `theSearchForAPointFindsThePointOfParityModels`.
- **Doc comments** of `feasibilitySearch` and `FeasibilityOutcome`: read, true as worded. The
  Lean name `u3_same_set` exists in `verification/lean/UnboundedInteger.lean`, and that file is
  the same as `REVIEW/lean`.

## Mutants

Each was run against the group's suite and my confirmations. The source was restored byte for
byte (`cmp` against `scratch/BranchAndBound.swift.orig`).

1. `return admitted ? (.feasible, point) : (.undecided, nil)` replaced by `return (.feasible, point)`
   (no admission check). All 18 of the group's tests passed. Killed by
   `aPointTheProblemAsGivenDoesNotAdmitIsRefused` (2 issues). Log: `scratch/mutant-admit.log`.
2. The admission at `feasibility: 0` instead of the engine's tolerance. All 18 of the group's
   tests passed. Killed by `aPointWithinTheToleranceIsTaken`. Log:
   `scratch/mutant-tolerance.log`.

Read, not run, and killed by the group's tests: dropping `stopAtFirstIncumbent = true` (the LP
count test); dropping `.silenced()` (the silent test); a fresh `SolveContext()` instead of the
caller's (time limit 0); every end without a point mapped to `.infeasible` (the limit test); not
zeroing the costs (the search would call itself without end).

## Not checked

- Release build, the whole target, and the 8 tests of other files the brief names (not run).
- A memory-budget end and NaN costs (read only).
- With `presolveRules` lacking `.integerRounding`, a zero cost lets P4 fix more columns at a
  fractional bound (`fix_at_fractional_l_wrong`). That could become a false `.infeasible`. This
  is not the default rule set and the problem predates the group. Read, not run.
- Whether finding 1's search ever ends on its own: I only measured 10 s.
