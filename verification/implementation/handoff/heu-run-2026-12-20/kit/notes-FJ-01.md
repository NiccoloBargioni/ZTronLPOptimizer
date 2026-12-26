# What group FJ-01 left for the next author (from its author's report, 2026-12-20)

`struct FeasibilityJump` in `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`;
tests in `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (6 green).

**Row FJ-01.2 was amended after it was built** (§13.17 item 54 (c)): `violation(row:)` is the
plain `max(rl − act, act − ru, 0)`; nothing is zeroed inside the tolerance; a row is in the
list of violated rows when its violation is above `tolerances.primalFeasibility`. That is
HiGHS's rule, and it is what makes the function of FJ-02 convex.

## Layout
- By column: `values`, `isInteger`.
- By row: `activity`, `weights`, `violatedPosition`.
- The list `violatedRows`.
- Scalars: `work`, `weightedViolation`, `objective`, `objectiveWeight` (0), `increment` (1),
  `generator` (`SplitMix64`: `next()`, `nextUniform()`, `nextIndex(below:)`).
- Column entries are `lp.a.range(ofColumn:)` with `lp.a.rowIndex` and `lp.a.values`. Row i is
  column i of `lp.aT`, columns ascending.

## Invariants after `init` and every `move`
- `activity[i]` is the incrementally updated a_i·x. Nothing recomputes it, so it drifts with
  rounding.
- `violation(row:)` is the plain value: convex and piecewise linear in one column's value.
- Row i is in `violatedRows` exactly when `violation(row: i) > tolerances.primalFeasibility`.
  `violatedPosition[i]` is its index there, or −1.
- `weightedViolation` is Σ w_i·violation_i over **every** row, up to rounding. `objective` is
  c·x, up to rounding.

## Traps
- Read "no row violated" from `violatedRows.isEmpty`, never from `weightedViolation == 0`.
  The total is above 0 for a feasible point with any row inside the tolerance, and the
  running total carries rounding residue on top (an open finding, a failing test in
  `FeasibilityJumpFindingTests`; do not repair it).
- Whoever writes `weights` must update `weightedViolation` or call `refreshTotals()` (m + n
  work, not counted in `work`).
- `violatedRows` is in history order (swap-remove): deterministic, not sorted.
- `work` starts at `lp.nnz` (HiGHS's pick); `move` adds the column length only.
- `objective` is in minimization form without `c0`; `lp.internalObjective(at:)` includes it.
- A ranged or equality row has one weight for both sides. HiGHS has one constraint and one
  weight per side.
- The rounded integer bounds are not stored. "The bounds" of an integer column are `ceil(xl)`
  and `floor(xu)`, strict, as `init` uses them. HiGHS widens them by the feasibility tolerance.
- A column with no integer between its bounds starts at `floor(xu)`, below xl.
- `move` takes its value as given: no clamp, no rounding, no finiteness check.
- `tolerances.integrality` is unused so far.
- With seed 0, run r + 1 draws run r's numbers one draw later (an open finding, a failing
  test; do not repair it).

## Access
- The `private(set)` properties are writable from inside the struct in the same file.
- `weights`, `objectiveWeight`, `increment` and `generator` are plain `var`s. Copy
  `generator` to record a draw sequence.

## Test file
- File-private helpers: `randomModel(seed:)` (an `lp` plus dense `rows`, with every bound and
  row kind, integer and continuous), `directActivities`, `directViolation` (plain value, no
  tolerance), `randomStart`, `randomValue`, `expectViolatedRows`, `boundNearerZero`.
- `denseMIP` comes from `BranchAndBoundTests.swift`.
- The last section of the test file, "Settled findings", is an `extension FeasibilityJumpTests`
  with one test; append your tests to the suite itself, above it.
