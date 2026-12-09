# Review of STB-03.3 (`SimplexEngine.makeOutcome`, the checked bound)

Opus 5.5 · high, as the row names; 2026-12-07; read-only (nothing built or run). Seven findings,
none fixed. The reviewer traced every caller of `makeOutcome` and every reader of
`SimplexOutcome.dualBound`. Condensed from its report; the numbering is its own.

1. **DEFECT of this step (a regression). A crossover stopped during its face pass proves its
   bound on the face problem.** `SimplexEngine.swift` (`makeOutcome`) through `problemAsGiven()`
   (`SimplexEngine+Driver.swift`, "any row a face holds while it is in place"); `run`: `applyFace`,
   then `drive`; a `StopSignal` or `EngineFailure` thrown there reaches `conclude` before
   `resetBoundsToProblem()`, so the bound is computed with the face's columns fixed. It is valid
   for the face's minimum only. Example (not executed): min −x, 0 ≤ x ≤ 1, a face that wrongly
   holds x at 0: the face problem's bound is 0 for any y, the true minimum is −1; a deadline in
   the face pass gives `.stopped` with `dualBound = 0`. `Simplex.postsolved` reports it as
   `bound`, and `InteriorPoint.answer(forCrossover:)` keeps it (the stalled or not-converged
   path returns it as the public bound). Before the step this path gave `nil` (the crossover
   runs `.primal`, so `dualFeasible` was false). It is the scenario §4.4 opens with. Path
   confirmed by reading end to end.
2. **TEST GAP, and wording that claims too much.** `theAnswerKeptCarriesACheckedBound` said
   "repaired by STB-03.3", but no production reader reads `dualBound` at `.optimal`:
   `Simplex.postsolved` and `SimplexEngine.analysis` set `bound = objective`; `nodeResult` and
   `simplexProbe` use `outcome.objective`. The same kept answer through `solve` still reports a
   bound of about −10 for an optimum of −510. The −5010 is visible on the internal outcome only.
3. **NOTE (asked for): the cause of the 24 of 25 under `.always`.** `conclude` calls
   `restoreTrueData()`, which sets `cost = trueCost` and recomputes neither `y` nor `d`. `y`
   stays that of the perturbed basic costs; against the true costs the reduced costs are off by
   the perturbation, 1e-6·(1 + |c_j|)·[0.5, 1], at least five times the drop limit. Any nonbasic
   column whose other bound is infinite then gives `nil`. `dualFeasible` is judged by
   `dualInfeasibility()` on that stale `d`: it is said of the perturbed costs.
4. **TEST GAP. The row's test checks soundness only.** By weak duality every y gives a valid
   bound on the problem it is computed on, so "bound ≤ optimum" cannot see a wrong multiplier
   space, a stale y or ignored bound changes; it can see only a wrong problem, and never builds
   one: only `makeEngine` (unscaled `given`, no presolve), no bound changes, no face, no `given`
   with scale factors, dual method only, c0 = 0. It passes with defect 1 in place and would pass
   with `ys` and `y` swapped. The `.always` arm sees one bound. The sense of the comparison for
   maximization is right.
5. **NOTE. Comments that no longer match.** `Simplex.swift` (the `.failure` case: "the outcome
   claims nothing"; the doc near line 483, "no bound"): `conclude(.numericalFailure)` now
   carries a bound. `SimplexEngine+Driver.swift`, "Leaves the engine on true data": `y` and `d`
   stay those of the perturbed costs. `CheckedDualBoundTests.swift`, "on the engine's own scaled
   copy": `makeEngine` sets `given`, so the bound is computed on the unscaled problem.
6. **DESIGN QUESTION (plausible only, not constructed).** In a whole solve the bound is proven
   on the presolved problem and reported for the original: it holds as far as presolve keeps the
   minimum exactly. `postsolved` has `pre.expandDual(outcome.y)` and `original`.
7. **NOTE. Cost.** One more pass over the matrix per `conclude`, and with bound changes (every
   node, every probe) four bound arrays copied and two `CompiledLP` values built. Wasted: the
   unbounded check calls `makeOutcome` and discards the bound; at `.optimal` nothing reads it.

Checked and found right: the multiplier space matches the problem in each configuration
(scaled or not, a `given` with factors of its own, node and probe bound changes, a different
shape gives `nil`); signs, the minimization form, c0, maximization at every reader; a stale or
odd y is never unsound (any finite y of length m gives a valid bound or `nil`): the only risk is
the problem, as in 1; no reader relies on `dualBound == objective` or on non-nil; the tolerance
is the strategy's at every call; true costs and true bounds are what is read.

## After the review

- 2026-12-07: findings 1, 2 and 4 got tests ("Tests first"); see `NOTES.md`, "Tests of the
  review's findings".
- 2026-12-07: finding 1 fixed ("Yes, fix 1"): `SimplexEngine.run` takes the face off before a
  stopped or failed run concludes. `aRunStoppedOnAFaceCarriesNoBoundOfTheFace` red before,
  green after, unchanged. Findings 2 to 7 are open.
