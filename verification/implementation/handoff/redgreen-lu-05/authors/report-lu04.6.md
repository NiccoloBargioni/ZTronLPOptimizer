# Report of step LU-04.6 (its author's final message, saved by the session)

- `denseFactors()` (fileprivate in `SparseLUTests.swift`, on the workspace): dense L (m × T, unit
  diagonal, the multipliers of eta t in column t) and U (T × m) in the pivot order, with `rowOf` and
  `positionOf` (the pivots' rows and positions in the order taken, then what has no pivot, ascending).
- `denseProduct()`: multiplies them (L·U = P·B·Q in the pivot order) and returns the result in B's own
  order: `denseProduct()[i][p]` is row i, basis position p. It does not call `recoveredRows`.
- `randomSparseFamily()`: 40 bases, one per order m = 4, 8, …, 160, built as
  `randomBasesMatchDenseSolve` builds its own (`matrixLP`, then `mixedBasis`), seeds 46000 to 46039.
- `theFactorsReconstructTheBasis`: all 40 factor with m pivots; largest relative miss 5.29e-15;
  `fillRatio` from 1.0 to 4.238 (≥ 1 on this family; F1 says it is not a property of the type).
- Suite `SparseLUTests`: 75 tests green. Not checked: `denseProduct()` short of m pivots; no mutation run.
