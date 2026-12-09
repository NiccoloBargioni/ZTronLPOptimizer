# Open for the owner, collected during the run of 2026-12-09 (to go into §13.17 and HANDOFF.md at the end)

*The session's working list, kept as it stood when the run ended. §13.17 items 16 to 22 of the
specification were written from it and are the record; where the two differ, §13.17 holds (the
STB-08 part below was written before that group's fix cycle and does not know that the reference
of `shiftreg5-1` is contradicted). The smaller points that did not become items are only here and
in `NOTES.md`.*


## Group STB-04 (closing review and fix cycle)
- Which residual loop stays: the row's (built), or one that keeps only points a later pass has measured
  (proved in `ResidualRefinementLoop.lean`, not built). Since the fix cycle the built loop is guarded by a
  put-back on the bounds; `ResidualRefinementFindingTests.aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`
  (orders 6 to 14) stays red: the put-back looks at bounds only.
- `LargeTermRowFindingTests` (3 tests, red on purpose), options in `handoff/redgreen-stb04/fix-stb04-group-A/REPORT.md`:
  (1) the status of a model depends on presolve (presolve's rule tol × (1 + t), the engine's tol × max(1, t));
  (2) a warning blames conditioning for a violation nothing can move; (3) a basis with a condition estimate of 1 is
  called ill-conditioned when the tolerance is under 2.2e-15.
- Decisions the session took under "every finding gets a 1 fix cycle ... don't ask permissions", to confirm or undo:
  the put-back guard (finding 1 of the closing review; the notes had left "which way out" to the owner);
  the compensated row measure in `CompiledLP.maxViolation` (finding 2; the alternative was widening the floor);
  the fault hook `skipResidualRefinement`.
- Review of STB-04.7, findings 2 (a row's violation traded for a column's; the infeasible large-term model loses its
  warning) and 8 (runs whose tolerances are at 1e-10 or under get no correction): unchanged.

## Group STB-05
- A huge finite true bound (1e20 and above is the MPS reader's infinity; the DSL accepts 1e300) counts as finite for the
  kind of §4.5: such a column gets the [0, 0] box (demonstration test in `PhaseOneBoundsTests`).
- A boxed column whose reduced cost is inside the dual tolerance takes, on removal of the boxes, the bound the sign asks
  for; the nearest bound would move the primal point less (demonstration test).
- Whether `removePhaseOneBounds` should factor by itself; whether `installPhaseOneBounds` should enforce that no other
  bound change is in place.
- STB-05.3: the order of the function's tail differs from the row's words (duals before the removal); the limit case
  returns `.iterationLimit` also on a basis that is dual feasible; `rowMax` of the dual ratio test counts columns the
  boxes fix; the event label of phase-1 iterations is 2.
- STB-05.3/05.4: without any scaling the values of dual phase 1 on the family reach 323,384 (19 of 20 runs pass 1,000);
  with the default scaling 9,219. §4.5's revised sentence ("far below the 1e6 of the artificial bounds") holds for the
  scaled engine only. The demonstration's comment is to be corrected (given to the next fix cycle of the group).
- STB-05.5/05.6: phase 1's limit is the run's own cap, so in a real run the ±1e6 fallback never happens (it is reached
  only through the test hook `phaseOneIterationLimit`); §4.5's sentence on the fallback describes what only a test
  reaches. A budget for phase 1 would need a named constant and a §4.9 entry. Decided by the author and kept: a run
  whose cap is spent does not fall back and does not warn (the row's letter said it installs the boxes with the warning).
- STB-05.5 review: should a `.feasible(stoppedBy:)` answer have its point checked on the problem as given (§4.1), as
  `.optimal`, `.unbounded` and `.infeasible` are? Should the row's "to 1e-9" be absolute or relative?
- STB-05.5: `SimplexAnalysis.phase1Iterations` now counts, for the dual method, the subproblem's iterations plus the
  primal method's own phase 1; the public doc of the field does not say so. Listeners still see those pivots as phase 2.

## Group STB-04, after part B of the fix cycle
- A root point of the wrong length, from a node engine of the user's, traps in `BranchAndBound`
  (`RootPointLengthFindingTests`, red on purpose; `ZTronLPBranchAndBoundTests` exits 1 since). Options: (a) a numerical
  failure without a point, as the tree path does (recommended); (b) pass it through unmeasured; (c) keep the trap and
  document it. The notes of STB-04.3 had given this to the owner.
- Noticed and not repaired: with presolve on the interior point answers the large-term row from presolve's own record,
  which gets no floor warning; the other warnings of `postsolved` (withdrawn claims) reach the record only; a listener
  hears the crossover's floor warning also when the interior point then returns its own solution;
  `Simplex.roundingFloorWarning` traps on a model with no rows if handed an inconsistent violation.
- STB-05.7: a stall of phase 1 on netlib `israel` (no presolve, no scaling): a regression of the group, repaired by a
  decision of the session to confirm: phase 1 gets a limit of its own, m + n iterations (healthy runs measured need at
  most 0.55 of that), behind which the ±1e6 fallback takes over. Why the subproblem stalls is not established.
- STB-05.7, measured: phase 1 is not cheaper in iterations than the ±1e6 start (netlib 3,291 against 3,129 without the
  stalled run; the family 335 against 326). What it buys is the size of the values.

## Group STB-05, from its closing review (Fable 5.2 · xhigh)
- Should the subproblem's costs be perturbed (at its start under `.always` and `.automatic`, on a short window under
  `.onStall`)? That reverses STB-05.3's "solved on the costs as they are". The reviewer's model: perturbed at the
  start, israel's phase 1 ends dual feasible after 125 pivots (258 in all against 242 for the ±1e6 start), and the
  healthy netlib runs are unchanged. The cause of the stall, in the reviewer's model: an 84-way tie at the first
  pivot (the cost row's logical), then ties at 0 that nothing breaks.
- After a perturbed subproblem: the verdict on the true costs (today) or on the perturbed ones?
- The phase-1 budget: from what is it set (m + n is 1.8 times the largest healthy run of seven, not measured on the
  panel), a stall test in its place or beside it, and its entries in §4.9 (done) and §13.6.
- §4.5's acceptance: the start through phase 1 took more iterations on every corpus measured; the size of the values is
  measured only in two demonstrations.
- A boxed nonbasic whose reduced cost is within the tolerance: back to the bound it was on before the boxes (for warm
  starts)?
- Row STB-05.7's sentence on incremental starts: measured on node LPs solved as branch and bound solves them (being
  redone by the fix cycle).

## Group STB-06 (start perturbation, the clean-up), from its author and its review
- **The default and gate G6**: §3.3 and §12.3 make `.automatic` as the default the decision of gate G6; row STB-06.5 makes
  it now, and it was built as the row says. Which rules?
- **The rule of §4.6 does not see ties** (a finding test, red on purpose): at a cold start the reduced costs are the
  costs, so the rule perturbs only on zero costs; an assignment LP with every cost 1 takes n(n+1)/2 iterations (3,240 at
  order 80, 14 s) against 157 (0.14 s) under `.always`. The review's smallest rule that sees ties: the share of
  perturbable nonbasic columns whose reduced cost equals another's within tol·(1 + |d|).
- **The share's population**: fixed and free nonbasics are counted though they are never perturbed and a fixed column
  never enters (two demonstration tests hold both ways it misleads).
- Under the default branch-and-bound engine (`Simplex(.primal)`, and `Automatic` for integer models) the root is solved
  by the primal method, so the start rule never runs there; CP-SAT's relaxation starts every look as `.incremental` and
  is never perturbed at its start.
- A run with a cutoff is not perturbed at its start (the author's rule; it binds direct engine callers only).
- A clean-up that reaches the run's iteration limit now ends the run as `.iterationLimit` (it could run 500 iterations
  past the limit before): how many node LPs, dives and probes now end at the limit is not measured (one panel count
  before G6).
- (Repaired by the review's fix cycle: a stop of a run perturbed at its start now carries a checked bound; `conclude`
  recomputes the duals on the true costs.)
- The dual loop's first stall rule adds nothing a solve can reach: the window rule fires at the same check with the
  same draws (its `.automatic` mutant survives the whole simplex target). Keep it, or remove it?
- `.always` ignores `suppressPerturbation` at the dual method's start (the dual pass of `refine` is perturbed under
  `.always`); the clean-up's limit ignores the run's cap when the test hook is set. Noticed, not changed.

## Group STB-07 (bound shifting), from its author and its review
- Instance 5069 (real drift): optimal after 396 iterations before the group, after 1,518 with it (18 returns, a dual
  clean-up of 873 iterations). The review: not inherent to shifting (the family needs no clean-up iteration); it comes
  from removing the shifts on a basis a fresh factorization calls singular. A switch "shift only after N returns" would
  keep that run as it was if its old path returned fewer than N times (being measured by the fix cycle). Offered, not built.
- After one shift the primal loop's stall rule no longer perturbs for the rest of that loop (it reads the same flag).
  Keep it, or give shifts a flag of their own?
- The capped variant (shifts measured from the true bound): it gives up the row's "zero returns" on 8 of the 20 family
  members; not built.
- Reduced-cost fixing reads the node's unchecked objective (`TreeSearch.swift`), not the checked bound (known since
  STB-03.5; the review names it again beside a wrong "optimal" on updated factors).
- After the review's fix cycle (decided by the session, to confirm): the primal loop no longer ends optimal (phase 2)
  or unbounded on updated factors without the residual check. Under the injected drift (1e-3 at every iteration) 15 of
  the family's 40 whole runs now end as the numerical failure after 100 returns; before they ended optimal through the
  unchecked exit and the refinement pass. Offered, not built: hand a refused optimal exit with a small violation to the
  refinement pass instead of phase 1. The agent's departure, kept: the check at the optimal exit is limited to phase 2.
- Measured for "shift only after N returns": instance 5069 returns 14 times with shifting off (396 iterations); N of 14
  or more keeps that run; N from 14 to 24 still lets the ten sweep runs shift. Not built.
- The dual loop's exit "no infeasible row, so optimal" has the same shape as the repaired primal exit; no drift hook on
  the dual side, so no test. A hook and a test, or leave it?
- §4.1's sentence on an unbounded point outside the true bounds (and Lean `m10c_the_point_is_outside`) now describes
  less than the code does (the claim is decided again on the true bounds).

## Beside the groups
- The dual loop's first stall rule never sees growth (its reference starts at −∞ and the comparison is with a NaN): it
  fires 1,000 pivots after the call whenever more than 0.3 of the basic variables sit on a bound, also on a run that
  is improving; `.onStall`'s doc says "without progress". Its red test and a measured repair are a cycle of their own.

## Group STB-08 (the MIPLIB stability tests), from its review; decisions taken by the session, to confirm
- `shiftreg5-1`: beside a crossover that did not end optimal, the interior solution stays `.optimal` only if it passes the
  check `crossover: .none` applies (the point holds on the problem as given and the duals prove the objective);
  otherwise the answer is what the crossover ended as, with the bound of the iterate's duals. Row STB-03.4's sentence
  ("an optimal answer keeps its objective as its bound, also beside a stopped crossover") and row STB-08.4 / §4.4
  ("never read off an objective") contradicted each other on this instance.
- `neos-3135526-osun`, `neos-3421095-cinca`: the crossover's vertex gets the measure and the second run of §4.2, as
  `Simplex.solve` has them.
- `neos-3421095-cinca` differs from run to run in one process, already in the interior iterate. Suspected by the review:
  Accelerate's sparse Cholesky on its own threads (the package bounds them only through the process-wide
  `VECLIB_MAXIMUM_THREADS`). Does rule C9 (determinism) bind the interior point? The repair (the variable, or a Cholesky
  of the package's own) is the owner's; the fix cycle measures.
- Should `ab67-40-100`'s test assert the answer and not only "not a numerical failure" (a second test does, beside it)?
