The section of NOTES.md that the closing review of PRE-08 found stale (its finding 6), as it stood
before the session rewrote it on 2026-12-12.

## Forcing rows (PRE-07, P3) — for PRE-08 and every later rule
- `forcingRows()` in `PresolveRules+ForcingRows.swift`: mode `.full`, rows with two or more active
  columns, after `redundantRows()` and before `singletonRows()`. `.forcingRows` is not in `.all`
  until PRE-08.6 (`forcingRowsAreNotYetInTheDefaultRules` pins it; PRE-08.6 flips that test).
- `forcingSide(row:) -> RowSide?` (after the review of PRE-07): `.upper` when
  `ru − σ ≤ L ≤ ru + τ` and `rl ≤ L + τ`; `.lower` when `rl − τ ≤ U ≤ rl + σ` and `ru ≥ U − τ`;
  upper wins. τ = `removalTolerance`. σ = `forcingSlackAllowance(row:atMinimum:)` =
  `forcingSlackRatio` (1e-12) × max(|row bound|, Σ|a·bound| at the attaining bounds), no floor, no
  `rowShift`; the cheap test also caps a slack at `feasibility`. P1's verdict
  (`activityViolation(row:)`, per row, in `PresolveRules+Activity.swift`: no gate, no row-count
  filter) is implied by the three conditions and asked only as a guard, after the cheap test.
- **The two sides are not symmetric and must not be merged.** Missed by ≤ τ costs a row violation,
  as in P2. A slack is range of the columns (s/|a_ij| each, times |a_kj| in their other rows) and
  takes rounding only: with τ on the slack side `min −y, x + 1e-6·y ≤ 5e-8` came out as 0 instead
  of −0.05, and `x + y ≤ 5e-8` with `10x − v ≥ 5e-7` came out infeasible. Any later rule that
  fixes columns from an activity bound (M2 in PRE-22, dominated columns by activity) needs the
  same split.
- A row with all magnitudes 0 is tested exactly. After a substitution whose rounding exceeds a
  relative 1e-12 of what remains, a forcing row can be left to the engine: a missed reduction,
  never a wrong one. "Both sides hold" means fixed columns that were not substituted, or row
  bounds crossed by less than τ; nearly fixed columns leave slack and are not forcing.
- Planted family under P3: 100 instances, 340 planted rows, 333 taken by P3 itself (7 lose columns
  to a forcing row of the base first), 359 firings.
- For PRE-08, from the reviewer: (1) `expandedBasis` with duals decides a column on a
  singleton-created bound from its status alone; with the placeholder dual 0 that basis disagrees
  with `expandDual` (c = [−1, 1] in the model of `aForcedColumnOnASingletonRowsBoundIsBasic`). The
  exchange repairs it only if the forcing step writes `full[row]` before the earlier singleton
  step is undone. (2) d⁰_j reads singleton duals that are still 0 at that point of the reverse
  walk: correct, not a bug; if the argmin column is exchanged into the basis, the singleton step
  then sees `.basic` and keeps its own logical basic, so the count stays m. (3) A row with one
  nonzero and one stored zero has `rowCount` 2 and is P3's: do not assume two nonzero columns.
  (4) With rounding-only slack, complementarity can miss by |y_i|·slack: rounding times |y_i|.
  (5) Not P3's: a status at a bound that integer rounding moved names a row bound the point is
  not on.
- Step `.forcingRow(row:atUpper:columns: [ForcedColumn])`; `Presolve.ForcedColumn { column,
  coefficient (a_ij, never 0), value (the bound taken), atLower }`, columns ascending,
  `atLower == ((coefficient > 0) == atUpper)`. One firing is one row plus its columns in
  `Statistics`.
- Postsolve today: the primal comes from `removedValue`; `expandDual` writes the placeholder 0
  (PRE-08.2 puts the dual there); `expandedBasis` makes forced columns `.atLower`/`.atUpper` and
  the logical `.basic` (PRE-08.3 puts the exchange there, and must also write `full[row]` when
  duals are given, as the singleton case does, so earlier singleton steps read the same duals as
  in `expandDual`). `reduceBasis` drops the row and columns.
- Equality rows: with `.redundantRows` on, the row's earlier `.relaxedRowSide` step (undone after
  P3's) turns a logical nonbasic at the kept side into `.fixed`; with it off there is no such
  step, so PRE-08.3 writes `.fixed` itself.
- A forced column on a bound that a singleton row created becomes `.basic` when that earlier
  singleton step is undone, with the singleton's logical nonbasic, in both forms of `expandBasis`.
- Expectations that pin the placeholder and that PRE-08 changes: in
  `forcedColumnsAreAtABoundNotFixed` (`alone.expandDual([100]) == [0, 100]`, the
  `expandBasis(…, duals:)` comparison, "the forcing logical is `.basic`"), in
  `aForcingEquationLosesItsOtherSideToP2First` (`expandDual([]) == [0]`).
- A new step case must be handled in `expandDual`, `expandedBasis`, `reduceBasis` and
  `Statistics.count`. `Presolve.steps` is private: a test that needs the steps runs the workspace
  itself (`runPasses` then `assemble()`, as the helper `forcingRun` does).
- Planting bases carry forcing rows of their own (seed 48: base row 8, five columns), and these
  run before the planted rows. A planted row that loses a column can be left a singleton row; its
  last column then comes back an ulp off its bound through the noise collapse. Attribute to a
  rule only what its own steps list.
- Once P3 fires, cost-free columns can lose all their rows and the empty-column rule moves them to
  a bound: the known point does not return on such instances (4 of 100). A test that compares the
  expanded point with the known one needs this exemption once `.forcingRows` is in `.all`.
- Stored zeros exist (`SparseCSC`'s memberwise init keeps them; `fromTriplets` drops them): a rule
  that fixes the columns of a row skips them.
- Test helpers ("Forcing rows (PRE-07)" in `PresolveTests`): `withForcingRows`,
  `forcingWorkspace(_:)`, `forcingInstances` (static, 100), `columnsOnABound(_:at:)`,
  `columns(ofRow:in:)`, `forcingRun(_:) -> (pre, steps)?`.

