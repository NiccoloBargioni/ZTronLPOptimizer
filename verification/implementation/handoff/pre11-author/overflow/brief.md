# PRE-11: the overflow case (brief for the group's author, 2026-12-13)

You built PRE-11 and its two repairs (the rounding cost; the ray check). The owner was told
that since step 6 the default engines answer "optimal" with an infinite objective on
`min x + 1e-300·t`, `x + 1e-300·t = 1e9` (finding F1 of the step review of PRE-11.3), was
asked whether that should be repaired next, and answered:

> "Yes, repair the overflow case, then PRE-12"

That word covers this one repair. It covers no other finding (not the time limit of the
interior point's second solve, not the switch the engines cannot set, no wording finding,
nothing of PRE-12): do not repair anything else you see; report it.

## Where you work

- Your scratch package, as before: `/private/tmp/claude-501/s/917492272677/scratchpad/pre11/pkg`.
  **Its `Sources` and `Tests` were replaced by the checkout's as they stand now** (both
  repairs and step 6 applied; the closing review's tests filed; four new test files of the
  session, below).
- The base you build on: `/private/tmp/claude-501/s/917492272677/scratchpad/pre11o/base-Sources`
  and `base-Tests` (equal to the package now). Do not change them.
- Your kit goes to `/private/tmp/claude-501/s/917492272677/scratchpad/pre11o/kits/OVERFLOW/`:
  `files/` with the **complete** Swift files that differ from the base (the repository's
  relative paths), `red.log`, `green.log`. As before.
- Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No commits.
- Your report is your final message (a `report.md` you write may not survive).

## The rule (already in the specification, §7.5, written before this build)

> The postsolve of P5 and of P6 gives a removed column its value by a division by the
> column's entry. Beside a tiny entry the quotient is no double. Presolve cannot tell when
> it removes the column: the value depends on the point the engine ends on. **So the engine
> reads the postsolved point. Where the point of the reduced problem is finite and the
> postsolved point has a coordinate that is not, presolve's map says nothing about the
> problem as given: the engine solves the problem as given without presolve, and that
> run's answer is the answer, with one warning.** A postsolved point with only finite
> coordinates is never refused, so no answer that had such a point changes.
> `Simplex.postsolved`, for a caller that did not ask, gives a numerical failure that says
> so, without a point. The second solve is the one of §4.1's ray check in both engines.
> Not built: a rule of presolve that leaves such a column in the problem.

Read "not finite" as: an infinity or a NaN. Read the full text in the checkout's
`SPECIFICATION-v0.2.md`, §7.5 and §13.17 item 29.

## What to build

It mirrors your repair B (the ray check), so use its shapes.

1. **A question the engines ask**, one static function for both (in `Simplex`, beside
   `presolveRecordIsRefused`): given the engine's outcome (or its point) and the presolve,
   is the reduced point finite and the postsolved one not? A reduced point that is itself
   not finite is not presolve's doing: the answer is "no".
2. **`Simplex.solve`**: at both places a postsolved point is made (the `.solved` branch,
   where presolve left nothing; `solveReduced`, after the unscaled second run and beside
   the ray check), ask, and where the answer is yes add one warning
   (`Simplex.unwrittenPresolvePoint`, one text for both engines, plain words: presolve's
   point has a coordinate that is no number of the machine; solved again without presolve)
   and solve again through `solveReduced(original:pre: .identity(original)…)` with the
   **same deadline**, as the ray check does. The identity presolve changes no point, so it
   happens at most once. Every status whose record would carry the point is covered, not
   only "optimal".
3. **`Simplex.postsolved` / `postsolvedWithRoundingFloorWarning`**, for a caller that did
   not ask: `.numericalFailure(Simplex.unwrittenPresolvePoint)`, no point, no objective,
   no bound, and for the rest what your `unverifiedPresolveRay` branch does. The warning
   once.
4. **`InteriorPoint.solve`**: no record it returns carries a postsolved point with a
   coordinate that is not finite: the `.solved` branch, the "unbounded" records, the
   converged interior point, the crossover's vertex. Where it would, solve again without
   presolve through the private path the ray check uses. (That path starts a new time
   limit: finding 1 of the closing review, open, **not yours to repair here**; say in the
   report where your new calls inherit it.) If the crossover's vertex cannot be written
   and the interior point can, decide what is right and say why; the simple uniform
   answer is the second solve.
5. No rule of presolve changes. `Presolve.expandPrimal` still returns what it computes.

## The tests that are the target (do not edit them)

Red now (`pre11o/brief/red.log`: Simplex 15 issues, InteriorPoint 12):

- `Tests/ZTronLPSimplexTests/PresolvePointFiniteEngineTests.swift` (2 tests, 3 models on
  the row `x + 1e-300·t = 1e9`: P6 takes t in the first, **P5** in the other two).
- `Tests/ZTronLPInteriorPointTests/PresolvePointFiniteInteriorPointTests.swift` (1 test).
- `ReviewPRE11GroupSimplexFindingTests.anOptimalAnswerThroughAFreeSingletonHasAFinitePoint`
  and the same name in `ReviewPRE11GroupInteriorPointFindingTests`.

Measured without presolve (simplex): model 1: dual → numerical failure, primal → optimal
(1e9, 0); model 2: both → numerical failure; model 3: both → optimal (1e9, 0).

**Stays red, on purpose, do not touch:**
`PresolveReviewFindingTests.aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint` (it
asks `expandPrimal` itself for a finite point; no double satisfies its row).

## Tests to add (new files, names of your choice beside the ones above)

Keep it small. Each states in its comment what should hold.

- A model whose reduced problem is **not** empty, so that `solveReduced`'s question is
  reached (the three models above all end in `.solved`): both simplex methods and the
  interior point; no point that is not finite; the warning once in the record and once to
  a progress listener (use `EventRecorder` of `ZTronLPTestSupport`; no locks, no
  `Thread.sleep`, no `@unchecked Sendable`: the lint refuses them).
- `Simplex.postsolved` for a caller that did not ask: the failure, no point.
- A healthy case is not touched: on the 100 planted problems of PRE-11 (the family
  `PresolveRayCheckMeasurementTests` uses) no record of either engine carries the new
  warning.
- If you can build it in the time: a model where the interior point's own point can be
  written and the crossover's vertex cannot.

## Run before you report

`swift test --filter PresolvePointFinite --filter ReviewPRE11Group --filter PresolveRayCheck
--filter FreeColumnSingletons --filter ZTronLPCoreTests.PresolveTests --filter StoppedCrossover
--filter UnboundedClaim` plus your new tests; then the whole `ZTronLPSimplexTests` and
`ZTronLPInteriorPointTests` targets once, and compare the red names with
`/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/redgreen-pre11/repair/whole-final.red.txt`
(150 names red before this repair, on purpose): say which names changed. `bash Scripts/lint.sh`:
its output must stay as in `…/handoff/redgreen-pre11/repair/lint-final.log`.

## Budget

8 minutes of work is the owner's budget for a package. If you pass it, finish the smallest
whole that turns the target tests green, stop there, and say what you left out and how
long it took. No extra agents, no mutation runs, no new test machinery.

## Report (final message)

What you built and where (file:line); each target test before and after; your new tests;
what the second solve answers on each model; every answer that changed and its cost; what
you saw and did not repair; what you did not check; minutes spent.
