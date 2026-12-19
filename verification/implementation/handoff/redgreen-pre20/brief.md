# Group PRE-20: interior-point round trips (specification v0.2 §10)

The owner's word (2026-12-14): "Pre-20". The package is a linear and mixed-integer solver in
Swift 6 with Swift Testing. Its presolve removes rows and columns and its postsolve expands
the answer. This group tests that from outside, through the interior point: **tests only,
one new file, no source change.**

The rows (file: `Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift`, new; the
group's note: "tests only, on the family of PRE-19.1 (its builder is copied into this target
if the two targets share none)"):

| Step | Do | Done when |
|---|---|---|
| PRE-20.1 | The family (60 in debug, 300 in release) solved by `InteriorPoint()` with presolve on. | `theInteriorPointSolvesThePlantedFamily`: every status is `.optimal`. |
| PRE-20.2 | Agreement with the simplex on the objective. | `interiorPointAndSimplexAgreeOnTheObjective`: to 1e-7·max(1, abs(objective)) against `Simplex(.dual)` on the family. |
| PRE-20.3 | Agreement on the primal values where the optimum is unique (instances built strictly complementary through `ConstructedOptions`). | `interiorPointAndSimplexAgreeOnUniqueOptima`: values agree to 1e-6 on those instances. |
| PRE-20.4 | Presolve on and off for the interior point. | `presolveKeepsTheInteriorPointAnswer`: objectives agree to 1e-7 relative and the expanded point has `maxViolation` ≤ 1e-6 on the original; filter `ZTronLPInteriorPointTests`. |

All four steps are yours, in order.

## Where you work

Only in `/private/tmp/claude-501/s/665872153694/scratchpad/pre20`. `pkg/` is a full copy of
the package at the checkout's state of now, built with its tests (it is a symbolic link into
another scratch folder: that is intended; write your logs with full paths under
`/private/tmp/claude-501/s/665872153694/scratchpad/pre20/logs`, never with `../`, and keep
any backup copy of your file there by its full path). `base/` is the same Sources and Tests,
untouched, for the kits. **Never write into `/Users/admin/Documents/ZTronLPOptimizer`**; you
may read there. No network, no downloads, no sub-agents, no git command that changes
anything. Wrap every swift command in `caffeinate -i` (the machine sleeps when idle), one
swift command at a time. Per step run only
`swift test --filter InteriorPointPresolveRoundTripTests` from `pkg/`; after step 4, once,
`swift test --filter ZTronLPInteriorPointTests` (about 20 s of tests): the only names that
may be red there are the six in
`/private/tmp/claude-501/s/665872153694/scratchpad/pre20/red-before-interior-point.txt`
(open findings kept as failing tests).

## The rules

- **One new file**, `pkg/Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift`, one
  suite `@Suite struct InteriorPointPresolveRoundTripTests` (the simplex target has a suite
  `PresolveRoundTripTests`; the names differ so that a filter picks one). Nothing under
  `pkg/Sources`. No existing test file is edited.
- **A step is a package of 5 minutes with a hard stop at 8.** Note the clock (`date`) when a
  step starts and when its test is green. At 8 minutes on one step, stop that step and
  report what you have; do not go on to the next.
- **After each step is green, make its kit:**
  `bash /private/tmp/claude-501/s/665872153694/scratchpad/pre20/snap.sh PRE-20.k`
  (k = 1…4; each kit holds the file as it is after that step, and lists that one file).
  Check with `cmp` that the kit's file is your file, with no leftover of a red check. A
  later step adds tests and helpers and does not change what an earlier step asserted.
- **If a claim of a row fails on an instance: stop that step.** Do not loosen the tolerance,
  do not leave the instance out, do not change a source, do not wrap it in
  `withKnownIssue`. Report the instance (seed), and the numbers. The session decides what
  happens then. (Measured by the session before this brief, see below: nothing fails. If
  you see otherwise, that is news.)
- **See each test fail once**, for a reason that shows its assertion bites, in at most a
  minute per test (for example: a shifted objective; a point moved by 1e-3; the family's
  wide instances given to the test of unique optima, which must then fail). Restore the
  test before its kit. Say in the report how each was seen red.
- **Each test prints one line** starting `PRE-20.k` with what it measured, and has a doc
  comment that says what it asserts and what was measured.
- The project's lint must stay clean in your file: no lock of any kind, no `@unchecked
  Sendable`, no `nonisolated(unsafe)`, no `sleep`, no semaphore or dispatch group.
- Plain names; comments in full sentences; no reference to this brief in the code.

## What exists

- **The family of PRE-19.1** is built in
  `pkg/Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`: `familyCount` (60 in a
  debug build, 300 in a release build), `Member`, `everyPlantInstance(_:)`,
  `listsEveryKind(_:)`, `plantedFamily(count:)` (the first `count` seeds from 0 upward whose
  instance lists every row kind and every column kind). The two test targets share no
  code, and this target has no support file: **copy those five into your suite** and say in
  their comment that they must stay the same as the simplex target's (a change there is a
  change here).
- `InteriorPoint()` (presolve on, light crossover by default), `InteriorPoint(presolve:
  false)`; `try await strategy.solve(lp)` → `InteriorPointAnalysis` (`status`,
  `objectiveValue: Double?`, `primal: [Double]?`, `warnings: [String]`).
- `Simplex(.dual)`, `try await Simplex(.dual).solve(lp)` → `status`, `objectiveValue`,
  `primal: [Double]?` (import with `@testable import ZTronLPSimplex` and
  `@testable import ZTronLPInteriorPoint`, as the other tests of this target do).
- `lp.maxViolation(at: x)` → `(bounds: Double, rows: Double)`.
- `Presolve.run(lp)` → `outcome`, `reduced` (`.m`, `.n`).
- `InstanceGenerator.constructedOptimum(rows:columns:seed:options:)` → `ConstructedInstance`
  (`lp`, `primal`, `dual`, `objective`); `ConstructedOptions` (`density`, `degenerate`,
  `freeColumns`, `rangeRows`, `maximize`, `scaleSpread`); `InstanceGenerator.planted(_:rows:
  seed:kinds:)`, `planted(_:columns:seed:kinds:)` → `PlantedInstance` (`lp`, `primal` — the
  known optimal point —, `objective`, `plantedRows`, `plantedColumns`).

## What the session measured before this brief (probes in `pkg/`, since removed)

On the family of 300 (seeds 0 to 311, 12 passed over), debug build:

- `InteriorPoint()` is optimal on every instance, with and without presolve; no "did not
  converge" warning; 12 answers carry a warning of a second solve without presolve.
- Its objective and the dual simplex's differ by at most 2.8e-14 relative.
- Presolve on and off: objectives differ by at most 1.7e-14 relative; the point of the
  solve with presolve violates the model as given by at most 2.3e-13.
- **The primal values do not agree on the family: on 106 of the 300 only.** The optimum is
  not unique there, for two reasons. (1) The generator builds a strictly complementary
  pair whenever `degenerate` is off (every column on a bound has a nonzero reduced cost,
  every active row a nonzero dual), but the optimal point is unique only when the active
  rows determine the columns strictly between their bounds; the family's bases are wide
  (8 to 16 rows, 20 to 32 columns), with more such columns than active rows. (2) A planted
  `duplicateProportional` column of a column strictly between its bounds can trade with
  it.

So step 3 has instances of its own (the session's choice, measured on seeds 0 to 299:
both engines return the known point on all 300, to 6.4e-14; the presolve removes something
on all 300):

- the base: `constructedOptimum(rows: 30 + Int(seed % 9), columns: 14 + Int(seed % 7), seed:
  9_000 + seed, options:)` with `density = 0.5`, `degenerate` off, `freeColumns` when
  `seed % 4 == 1`, `rangeRows` when `seed % 4 == 2`, `maximize` when `seed % 4 == 3`;
- on it `planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)`;
- on that `planted(rows, columns: 12, seed: seed &+ 500, kinds:)` with every kind of
  `PlantedColumnKind.everyKind` **except `.duplicateProportional`**;
- seeds 0 upward, as many as the family has (`familyCount`).

## What each step adds beyond its row

- **20.1** The copied family builder; `InteriorPoint()` on every member; every status
  `.optimal`. Print the count, how many answers carry a warning that contains "did not
  converge", and how many one that contains "without presolve" (a second solve); assert
  nothing about those two.
- **20.2** Both optimal; `abs(ip − simplex) ≤ 1e-7 · max(1, abs(simplex))`. Print the
  largest relative difference.
- **20.3** `uniqueOptimumInstance(_ seed:)` as above. For each: both engines optimal; the
  largest `abs(ip[j] − simplex[j])` over the columns is at most 1e-6 (the row's claim);
  **and each engine's point is within 1e-6 of the known point `planted.primal`** (that is
  what shows the optimum is the unique one, and it is asserted). Print the two largest
  differences and on how many instances the presolve removed a row or a column. The doc
  comment says why these are not the family's instances (the two reasons above, with the
  measured 106 of 300) and what the recipe relies on (tall and dense, so that the active
  rows determine the columns strictly inside).
- **20.4** On the family: `InteriorPoint()` and `InteriorPoint(presolve: false)` both
  optimal; `abs(on − off) ≤ 1e-7 · max(1, abs(off))`; for the point of the solve with
  presolve, `max(violation.bounds, violation.rows) ≤ 1e-6` on the model as given. Print
  the largest difference, the largest violation, on how many instances the presolve
  removed something, and how many answers were second solves. Then the whole target once
  (`--filter ZTronLPInteriorPointTests`): only the six known names red.

## Your report

You cannot write a report file: **your final message is the report.** Per step: the clock
(start, green), what the test asserts, the line it printed, how you saw it red. Then: your
doubts, every decision you took that the brief did not make, and what you did not test.
