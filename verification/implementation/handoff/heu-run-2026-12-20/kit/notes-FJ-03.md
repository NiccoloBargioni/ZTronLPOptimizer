# What group FJ-03 left for the next author (the last section of its author's report, 2026-12-20)

Read `notes-FJ-01.md` and `notes-FJ-02.md` first; this adds to them. Tests: 23 green in `FeasibilityJumpTests` (15 before the group, 8 of it). Open findings are failing tests in `FeasibilityJumpFindingTests` (4) and `FeasibilityJumpReviewFindingTests` (3): do not repair them. Noticed by the author, not shown by a test: `step()` only bumps at a plateau (no forced move, as the rows say), so where no single-column move ever gains it returns `.bumped` until the budget ends; a column on a stretch whose slope is 0 only up to rounding may carry a positive residue and be moved back and forth; the candidate's objective is the running sum.

## The hand-over

### Layout added to `struct FeasibilityJump`
- `good: [Int]`, `goodPosition: [Int]` (`private(set)`): the columns with stored `score > 0`, in history order. Only `recompute(column:)` writes them.
- `candidate: Candidate?` (`private(set)`): the latest point of a local minimum with no violated row. `Candidate` has `values` and `objective`, and is `Equatable`.
- `enum Step` (`moved`, `bumped`, `candidate`; `Hashable`).
- Private: `started`, `recomputedInPass`, `pass`.
- Statics that read `BranchAndBoundConstants`: `samples`, `randomMoveProbability`, `incrementGrowth`, `weightLimit`, `weightRescale`. Add yours to the same `// MARK: - Feasibility Jump (§8.3)` section of `Constants.swift`.
- Methods: `sampleMove()`, `jump(column:to:)`, `bumpWeights()`, `step()`; private `noteScore`, `recomputeColumns(ofRow:)`, `rescaleWeights()`.

### Invariants
- From the first `step()` on, every stored `jumpValue` and `score` is current, bit for bit equal to a recomputation, and `good` is exactly `score > 0`. This holds as long as columns move and weights change only through `step()`, `jump(column:to:)` and `bumpWeights()`.
- Every `step()` adds at least 1 to `work`, so a loop that ends on `work` ends.
  - A move costs the draws (1 to 25), the column, its rows and the recomputed columns.
  - A bump costs 1, the violated rows' lengths and the recomputed columns.
  - A candidate costs 1 + n + nnz.
  - A rescale adds m + nnz.
  - The first step adds nnz on top.
- `step()` returns `.candidate` exactly when it stored a new `candidate`. The point has not moved in that step, so `candidate.values == values` right after it.
- Generator draws per step: a move takes one uniform, then 1 or `min(25, good.count)` indices. A bump or a candidate takes none.

### Traps
- **`move(column:to:)` still recomputes nothing.** Use `jump(column:to:)`, or the scores go stale. If you write `weights` or `objectiveWeight` by hand, recompute the columns concerned and call `refreshTotals()`.
- **Restarts.** A restart with unit weights from the best point (FJ-04.2) is a new `FeasibilityJump(… run: r, start: best)`: `started` is false there and the first step recomputes everything. Resetting the weights on a live engine has no helper.
- **One step can cost much more than 1**: a candidate costs 1 + n + nnz, the first step nnz more. "At most the budget plus one step's work" (FJ-04.1) has to allow for that.
- **Collect candidates yourself.** `candidate` holds only the latest; copy it when `step()` returns `.candidate`. On a problem with all costs 0, every step after the first feasible minimum is a candidate with the same point.
- **`candidate.objective`** is in minimization form without `c0`; `lp.internalObjective(at:)` includes it. `admits` is not consulted here: "no violated row" is `violatedRows.isEmpty`, at the feasibility tolerance, with integer columns integral by construction.
- **"Best `weightedViolation` at unit weights" (FJ-04.1) is not the stored `weightedViolation`**, which uses the current weights and is scaled by 1e-20 at a rescale. Nothing stores the unit-weight total; you have to keep it yourself.
- **Never test `weightedViolation == 0`**; read `violatedRows.isEmpty` (FJ-01's trap, still true).
- **After a rescale** the weights and `increment` are near 1e-20 to 1; do not compare weights across a rescale.
- **`step()` looks at no gate, budget or deadline**; that is yours.
- **`bumpWeights()` away from a local minimum** is legal and keeps the scores current, but it is then not what the rows mean.

### Test helpers (file-private in `FeasibilityJumpTests.swift`)
- New: `expectGood(engine, label)` checks `good` and `goodPosition` against `score > 0`.
- Unchanged: `randomModel`, `randomIntegerModel`, `randomStart`, `randomValue`, `directActivities`, `directViolation`, `columnFunction`, `directEnds`, `expectViolatedRows`.
- The "current scores" check: `var fresh = engine; for k in 0..<lp.n { fresh.recompute(column: k) }`, then compare `jumpValue` and `score`.
- `denseMIP` drops zero entries, so `rows: [[0], [1]]` gives an empty first row. `c: []` with `rows: [[]]` or `rows: []` builds a problem with no column, and the engine runs on it.
- Append tests above `// MARK: - Settled findings`.

