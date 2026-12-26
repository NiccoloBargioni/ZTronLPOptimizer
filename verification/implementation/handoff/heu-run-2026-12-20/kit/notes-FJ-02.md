# What group FJ-02 left for the next author (from its author's report, 2026-12-20)

Read `notes-FJ-01.md` first; this adds to it. Tests: 12 green in `FeasibilityJumpTests`, plus
the reviewer's 3 in `FeasibilityJumpTests+ReviewGaps.swift` (do not edit that file).

## Layout added to `struct FeasibilityJump`
- `jumpValue: [Double]` and `score: [Double]`, by column, `private(set)`. Only
  `recompute(column:)` writes them.
- `breakpointBuffer: [Breakpoint]` and `baseSlope: Double`: scratch for one column,
  overwritten by every `breakpoints`, `jumpValue(continuous:)`, `jumpValue(integer:)` and
  `recompute` call. Never read them across calls.
- `Breakpoint` is a file-level struct (`value`, `slope`).
- The property `jumpValue` and the methods `jumpValue(continuous:)` and `jumpValue(integer:)`
  share a base name. `engine.jumpValue[j]` is the stored one.
- `rowInterval(row:entry:)` takes a place in `lp.aT`, not in `lp.a`. For a row walk, the
  columns of row i are `lp.aT.rowIndex[p]` for `p` in `lp.aT.colStart[i]..<lp.aT.colStart[i + 1]`.
- `private func change(column:to:)` is F(value) − F(current), term by term as `move` computes
  it; the score is `0 − change`.

## Invariants
- After `recompute(column: j)`, `jumpValue[j]` is `jumpValue(integer: j)` for an integer
  column and `jumpValue(continuous: j)` otherwise, at the current values, weights and
  `objectiveWeight`.
- `score[j]` is the fall of `weightedViolation + objectiveWeight·objective` that
  `move(column: j, to: jumpValue[j])` would cause, to rounding.
- `score[j]` is exactly `+0.0` when the jump value is the current value.
- A jump value is finite, inside `[xl, xu]`, and integral inside `[ceil(xl), floor(xu)]` on
  an integer column, provided those bounds are in order.
- `recompute` adds the column length to `work` and nothing else (it makes 2 to 3 passes over
  the column and sorts its breakpoints with an in-place heap sort; none of that is counted).
- The buffer never reallocates: its capacity is 2 × the longest column from `init`.

## Traps
- **Nothing is current after `init`.** `jumpValue` equals `values` and `score` is all 0 until
  you recompute. Recompute every column before the first `sampleMove`. That costs `nnz` work
  through `recompute`, and FJ-01's test expects `work == lp.nnz` right after `init`, so do it
  outside `init` or that test breaks.
- **`move` does not recompute.** A column is stale once a column sharing a row with it has
  moved, one of its rows' weights has changed, or `objectiveWeight` has changed. FJ-03.3,
  FJ-03.4 and FJ-03.5 are those three events.
- **`recompute`, the jump values and `breakpoints` are `mutating`.** To compare against a
  fresh computation in a test, work on a copy (`var copy = engine`), as
  `scoresPredictTheMove` does.
- **Scores can be negative or carry rounding residue.** `good` is `score > 0` by the row. A
  column sitting at a minimizer has exactly 0. A column whose function has no minimum
  (infinite bound, objective weight above 0) or with a crossed row can score below 0.
- **The tie rule holds only when the summed slope is exactly 0** (an open finding, a failing
  test). After `bumpWeights` the weights are not dyadic, so a column inside its feasible
  stretch may store the far end as its jump value, with score 0. Do not assert
  `jumpValue[j] == values[j]` for such columns; assert on the score.
- **Equal breakpoints are in no stable order** after the sort. It is deterministic, but not
  the column's order.
- **Weights are assumed ≥ 0.** With a negative weight the walk's stopping test means nothing.
- **A weight of 0 gives a breakpoint with slope change 0.** The walk handles it.
- **The findings suite has four failing tests** (two from FJ-01, two from FJ-02: a crossed
  row's jump value; a stretch whose slope is 0 only up to rounding). They are meant to fail;
  do not repair them. `FeasibilityJumpReviewFindingTests` (the reviewer of FJ-01) has three
  more, also meant to fail.

## Test helpers (file-private in `FeasibilityJumpTests.swift`)
- `columnFunction(model, engine, column:) -> (Double) -> Double`: the function a jump value
  minimizes, from the dense rows. Build it before moving the column.
- `directEnds(model, engine, column:)`: the finite interval ends of a column, computed directly.
- `randomIntegerModel(seed:)`: 5 integer columns with 1 to 50 values each, rows of every kind.
- FJ-01's helpers are unchanged: `randomModel`, `directActivities`, `directViolation`,
  `randomStart`, `randomValue`, `expectViolatedRows`.
- Append new tests to the suite above the `// MARK: - Settled findings` extension.
- For "equals a full recomputation" (FJ-03.3), recompute every column on a copy and compare
  `jumpValue` and `score` with the engine's.
