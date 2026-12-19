# PRE-11, the overflow case — the author's report, as received (2026-12-13)

Agent: the author of group PRE-11 (Fable 5.2 at xhigh effort), continued. By the harness
for this round: 14 tool uses, 508 seconds; its own count: 7 minutes 40 seconds, inside the
8-minute budget. (The harness's token figure for the agent is cumulative over all its
rounds: 335,360; the round before ended at 284,663, so this round is about 50,700.)
The brief is `brief.md` beside this file; the kit's diff and logs are in `kit/`.
What the agent reports is its own word, not the owner's. The session's checks are in
`../../redgreen-pre11/overflow/` and in NOTES.md.

## Not as the brief asks

1. One change beyond the four places the brief lists for the interior point. Without
   crossover the worker asks, before it stops, whether its iterate holds on the problem as
   given. An iterate that presolve cannot write back is no longer refused there
   (`InteriorPoint.swift:246`). Without this, the test of a reduced problem that is not
   empty was red for crossover `.none`: the run ended on a failure of its own, with no
   warning and not the status of the run without presolve.
2. The lint output differs from `lint-final.log` by one line ("SPECIFICATION-v0.2.md is
   missing"): the scratch package has no specification file.
3. The red run is not a run on the base: the new tests do not compile there, so the kit's
   `red.log` was taken with the repair switched off by two temporary lines, removed after.
4. The probe's source was not kept; its output is `kit/probe.log`.
5. Not built: the optional model where the interior point's own point can be written and
   the crossover's vertex cannot.

## What was built

`Sources/ZTronLPSimplex/Simplex.swift`: `Simplex.unwrittenPresolvePoint` (one text, the
warning of both engines and the failure's reason in `postsolved`);
`presolvePointIsUnwritten(_:presolve:)` (the reduced point is finite and `expandPrimal` of
it has a coordinate that is not; "no" for a reduced point that is itself not finite and
for one of the wrong length) and the same question for an engine's outcome, whatever its
status; the `.solved` branch (warning, then `solveReduced` with the identity presolve and
the same deadline); `solveReduced` (asked after the unscaled second run, just before the
ray check); `postsolvedWithRoundingFloorWarning` for a caller that did not ask
(`.numericalFailure(Simplex.unwrittenPresolvePoint)`, the warning once, no point,
objective, bound, duals or rays).

`Sources/ZTronLPInteriorPoint/InteriorPoint.swift`: `againWithoutPresolve()` (the warning
to the record and the listener, then the private `solve` with `withoutPresolve: true`, the
path of the ray check); the `.solved` branch; the converged interior point, asked before
it is judged, with or without crossover; each crossover run whose vertex comes back as the
failure above. Where the two points differ: the second solve, in both directions.

No rule of presolve changed. All four interior-point calls inherit the new time limit of
the second solve (finding 1 of the closing review, not repaired); the simplex calls keep
the first solve's deadline.

## Tests

Targets, red before and green after: `PresolvePointFiniteEngineTests` (2 tests, both
methods), `PresolvePointFiniteInteriorPointTests` (1 test, both crossovers),
`anOptimalAnswerThroughAFreeSingletonHasAFinitePoint` in both review suites.

New: `PresolvePointFiniteReducedEngineTests` (a reduced problem that is not empty:
`min x + 3u + 2v`, `x + 1e-300·s = 1e9`, `x + u + v ≥ 2`, `u − v ≤ 0.5`; the warning once
in the record and once to a listener; `postsolved` for a caller that did not ask; 100
planted problems without the warning) and `PresolvePointFiniteReducedInteriorPointTests`
(the first and the third, both crossovers). With the repair switched off the first two
are red and the healthy-family test green.

## What the second solve answers (each is the answer of the run without presolve)

| model | simplex dual | simplex primal | interior point, lite | interior point, none |
|---|---|---|---|---|
| a free singleton with a cost | numerical failure | optimal (1e9, 0) | optimal (1e9, 0) | numerical failure (did not converge) |
| a free column without cost | numerical failure | numerical failure | numerical failure | numerical failure (did not converge) |
| a slack | optimal (1e9, 0) | optimal (1e9, 0) | optimal (1e9, 0) | numerical failure (did not converge) |
| the model with a rest | optimal (1e9, 0, 0, 0) | the same | the same | numerical failure (did not converge) |

## Costs

One more solve on such a model; one more postsolve of the point on every other solve
(without crossover one more for each iterate the worker asks about); not measured in
time. Healthy family: 100 planted problems, four engine settings, no warning and no
changed answer. Red names against `whole-final.red.txt` in the author's copy: no new red
name in `ZTronLPSimplexTests` or `ZTronLPInteriorPointTests`; one name of the 150 green.

## Seen and not repaired

- The run without presolve answers "optimal" with 1e9 where the exact optimum is lower
  (0 on "a slack", 2 on the model with a rest). Nothing in the answer says it.
- `theSecondSolveKeepsTheTimeLimitOfTheFirst` is red in the interior point (finding 1).
- An infeasible answer with a certified dual ray and a point that cannot be written also
  becomes a second solve (a failure in `postsolved`); no test exercises it.

## Not checked by the author

No test reaches the two crossover places (a vertex that cannot be written beside an
interior point that can); the whole `swift test`; the Core, Optimizer, BranchAndBound and
Integration targets; a warm start or a time limit through the new second solve; no Lean
and no mutation runs (the repair has no arithmetic of its own).
