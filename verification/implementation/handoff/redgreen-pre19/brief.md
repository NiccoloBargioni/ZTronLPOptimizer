# Group PRE-19: simplex round trips and the zero-pivot basis (specification v0.2 §10)

The owner's word (2026-12-14): "Go PRE-19". The package is a linear and mixed-integer solver
in Swift 6 with Swift Testing. Its presolve removes rows and columns and its postsolve
expands the answer, the basis included. This group tests that from outside, through the
simplex: **tests only, one new file, no source change.**

The design's table (§10):

> | Presolve on and off | same objective to 1e-9, expanded primal feasible, expanded duals feasible and complementary |
> | Zero-pivot basis | the postsolved basis, given to a solve without presolve, is optimal in 0 iterations |

The rows (file: `Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`, new):

| Step | Do | Done when |
|---|---|---|
| PRE-19.1 | The suite and its family: `plantedFamily(count:)` builds instances with every planted row and column kind; 60 in debug, 300 in release. | `theFamilyIsPlanted`: every instance lists at least one plant of each kind. |
| PRE-19.2 | Presolve on and off, dual method. | `presolveKeepsTheObjectiveDual`: `Simplex(.dual)` with and without presolve agree to 1e-9·max(1, abs(objective)) on the family. |
| PRE-19.3 | Presolve on and off, primal method. | `presolveKeepsTheObjectivePrimal`: the same for `Simplex(.primal)`. |
| PRE-19.4 | The zero-pivot oracle (§10): the basis of the presolved solve, given as `WarmStart.basis` to `Simplex(method, presolve: false)`. | `thePostsolvedBasisIsOptimalInZeroIterations`: status `.optimal` and `iterations == 0` for both methods on the family. |
| PRE-19.5 | The 13 netlib instances, both methods. | `netlibRoundTrips`: objective agreement to 1e-9 relative with presolve on and off, and the zero-pivot oracle holds. |
| PRE-19.6 | The Hilbert family (`InstanceGenerator.hilbert`, orders 3 to 6, every `HilbertForm`). | `hilbertRoundTrips`: presolve on and off agree to 1e-6 relative for both methods; filter `PresolveRoundTripTests`. |

All six steps are yours, in order.

## Where you work

Only in `/private/tmp/claude-501/s/665872153694/scratchpad/pre19`. `pkg/` is a full copy of
the package at the checkout's state of now, built with its tests (it is a symbolic link into
another scratch folder: that is intended; write your logs with full paths under
`/private/tmp/claude-501/s/665872153694/scratchpad/pre19/logs`, never with `../`). `base/` is
the same Sources and Tests, untouched, for the kits. **Never write into
`/Users/admin/Documents/ZTronLPOptimizer`**; you may read there. No network, no downloads,
no sub-agents, no git command that changes anything. Wrap every swift command in
`caffeinate -i` (the machine sleeps when idle), one swift command at a time, and run only
`swift test --filter PresolveRoundTripTests` from `pkg/` (not the whole suite, not the whole
target).

## The rules

- **One new file**, `pkg/Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`, one suite
  `@Suite struct PresolveRoundTripTests`. Nothing under `pkg/Sources`. No existing test file
  is edited.
- **A step is a package of 5 minutes with a hard stop at 8.** Note the clock (`date`) when a
  step starts and when its test is green. At 8 minutes on one step, stop that step and
  report what you have; do not go on to the next.
- **After each step is green, make its kit:**
  `bash /private/tmp/claude-501/s/665872153694/scratchpad/pre19/snap.sh PRE-19.k`
  (k = 1…6; each kit holds the file as it is after that step). Steps build on each other in
  the same file: a later step adds tests and helpers, and does not change what an earlier
  step asserted.
- **If a claim of a row fails on an instance: stop that step.** Do not loosen the tolerance,
  do not leave the instance out, do not change a source, do not wrap it in
  `withKnownIssue`. Report the instance (seed or name), the method and the numbers. The
  session decides what happens then. (Measured by the session before this brief, see
  below: nothing fails. If you see otherwise, that is news.)
- **See each test fail once**, for a reason that shows its assertion bites, in at most a
  minute per test (for example: compare against a shifted objective; ask the oracle of a
  cold start, which must need iterations; ask a family built from a kind list without one
  kind). Restore the test before its kit. Say in the report how each was seen red.
- **Each test prints one line** starting `PRE-19.k` with what it measured (counts, the
  largest relative difference, and the counts named under each step below), and has a doc
  comment that says what it asserts and what was measured.
- The project's lint must stay clean in your file: no lock of any kind, no `@unchecked
  Sendable`, no `nonisolated(unsafe)`, no `sleep`, no semaphore or dispatch group.
- Plain names; comments in full sentences; no reference to this brief in the code.

## What exists

- `InstanceGenerator.constructedOptimum(rows:columns:seed:options:)` → `ConstructedInstance`
  (`lp`, `primal`, `dual`, `objective`, `seed`); `ConstructedOptions` (`degenerate`,
  `freeColumns`, `rangeRows`, `maximize`, …).
- `InstanceGenerator.planted(_:rows:seed:kinds:)` and `planted(_:columns:seed:kinds:)` →
  `PlantedInstance` (`lp`, `objective`, `plantedRows: [PlantedRow]`, `plantedColumns:
  [PlantedColumn]`, each with `.kind`). Row kinds: `PlantedRowKind.allCases` (duplicate,
  redundant, forcing). Column kinds: **`PlantedColumnKind.everyKind`** (seven; `allCases`
  has only the first five).
- **The instance with every plant at once** is built in
  `pkg/Tests/ZTronLPSimplexTests/EveryPlantAtOnceEngineTests.swift`
  (`everyPlantInstance(_ seed:)`, private there): a base of 8 to 16 rows and 20 to 32
  columns with options by `seed % 5`, six planted rows of every kind, fourteen planted
  columns of `everyKind`. **Use the same recipe** for the family's instances (copy it into
  your suite; say in its comment that the two must stay the same).
- `Simplex(.dual)` / `Simplex(.primal)` (presolve on by default), `Simplex(method, presolve:
  false)`; `try await strategy.solve(lp)` and `solve(lp, context:)` → `SimplexAnalysis`
  (`status`, `objectiveValue: Double?`, `basis: Basis`, `iterations: Int`, `warnings:
  [String]`).
- A starting basis: `var context = SolveContext(); context.warmStart = .basis(answer.basis)`.
- `Presolve.run(lp)` → `outcome` (`.reduced`, `.solved`, `.infeasible`), `reduced`
  (`.m`, `.n`), `statistics`.
- `NetlibFixtures.names` (13 names), `try NetlibFixtures.load(name)` → `CompiledLP`.
- `InstanceGenerator.hilbert(order:form:)` → `ConstructedInstance`; `HilbertForm.allCases`
  (equality, equalityFree, covering, packing).
- `#if DEBUG … #else … #endif` tells a debug build from a release build.

## What the session measured before this brief (a probe in `pkg/`, since removed)

- **The family.** Over seeds 0..<300 of that recipe, 14 instances lack a kind (1 lacks
  `dominated`, 8 `duplicateDominated`, 5 `duplicateProportional`: the base could not carry
  it). So `plantedFamily(count:)` cannot be "seeds 0..<count": **take the seeds from 0
  upward and keep the first `count` whose instance lists every row kind of
  `PlantedRowKind.allCases` and every column kind of `PlantedColumnKind.everyKind`**; the
  family keeps each instance's seed, and `theFamilyIsPlanted` prints the seeds passed over.
  `static func plantedFamily(count:)` in the suite; 60 in debug, 300 in release, as one
  static constant of the suite.
- On seeds 0..<300, both methods: presolve on and off give the same status (optimal), the
  objectives differ by at most 4.3e-14 relative to max(1, |objective|), and the basis of the
  solve with presolve starts a solve without presolve that is optimal in 0 iterations, on
  every instance. 11 of the 300 answers carry a warning that the model was solved again
  without presolve.
- The 13 netlib instances, both methods: same status, objectives equal to 8e-16 relative,
  the oracle holds on all 26.
- Hilbert, orders 3 to 6, four forms, both methods: the difference between presolve on and
  off is exactly 0 on all 32.

## What each step adds beyond its row

- **19.1** The family as above. The test asserts the count, every kind in every instance,
  and distinct seeds.
- **19.2, 19.3** Both solves optimal; `abs(on − off) ≤ 1e-9 · max(1, abs(off))`. Print the
  largest relative difference, **the number of instances on which the presolve removed at
  least one row or column** (`Presolve.run(lp)`: the reduced problem smaller than the model,
  or the outcome `.solved`), and **the number of answers that carry a warning of a second
  solve without presolve** (a warning text that contains "without presolve"). Do not assert
  on the last two; they say what the test covers.
- **19.4** For both methods: the answer of the solve with presolve; its `basis` as the start
  of `Simplex(method, presolve: false)`; status `.optimal` and `iterations == 0`. Where the
  answer came from a second solve without presolve, the basis is that run's and the oracle
  holds trivially: count those and print the count; **assert that the oracle was asked of
  at least one answer without such a warning per method** (so that the test cannot pass on
  second solves alone).
- **19.5** The 13 instances, both methods: both optimal, `abs(on − off) ≤ 1e-9 · max(1,
  abs(off))`, and the oracle of 19.4. Print per instance nothing; one line with the largest
  difference, how many presolves removed something, how many second solves.
- **19.6** The 16 instances (orders 3 to 6 × every form), both methods: both optimal and
  `abs(on − off) ≤ 1e-6 · max(1, abs(off))`. Print the largest difference and **on how many
  of the 16 the presolve removed anything at all** (if it is none, the test says little
  about the presolve: say so in the doc comment, as a fact measured, and do not change the
  family). Then the whole filter once more, green.

## Your report

You cannot write a report file: **your final message is the report.** Per step: the clock
(start, green), what the test asserts, the line it printed, how you saw it red. Then: your
doubts, every decision you took that the brief did not make, and what you did not test.
