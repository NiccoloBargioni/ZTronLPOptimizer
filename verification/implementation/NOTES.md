# Notes handed from finished groups to later ones

Run of SPECIFICATION-v0.2 §6 and §7. State is in `STEPS.jsonl` (`python3 -I Scripts/step.py status`).
These are the things authors and reviewers of finished groups said the next groups must know.
Each brief for a later group quotes the part that concerns it.

## `RowActivity` (X-06) — for PRE-05…, PRP-01/02
- `init(lp:lower:upper:)`, `update(column:from:to:)`, `minActivity(_:)`, `maxActivity(_:)`, residuals
  `minActivity(_:withoutEntry:lower:upper:)` / `maxActivity(…)`.
- Double-double sums. A contribution with `abs(a·bound) > 1e15`, infinite or NaN is counted, not
  summed; the side reads ∓∞ while a count is nonzero. Treat ∓∞ as "unknown".
- `update` trusts `from` (must be the bounds last given); misuse is caught only when a count would
  go below zero.
- PRP-02.3 (undo) must save and restore the low parts too. A long-lived propagator should rebuild
  from the bounds now and then (≈3e-17 relative lost per add at 1e15). `==` is O(nnz).
- Tolerances on activities scale with the row's magnitude; never compare with `==`.
- **A residual that a bound is derived from must be rounded outward** (review of PRP-01.2): the
  residuals above round to nearest, which moves `(ru − L′)/a` inward by up to ½ulp(L′)/|a| (in
  `0.05x + y + z ≤ 1e15 + 0.125`, y = 1e15, z ≥ 0.0749999, the upper bound of x came out 0 instead
  of 1.000002). PRP-01's fix pass adds `minActivityBelow(_:withoutEntry:lower:upper:)` and
  `maxActivityAbove(…)`; the nearest ones stay for tests of size.
  **Queued for the presolve lane:** `impliedBounds(column:row:)` (PRE-05.3,
  `PresolveRules+Activity.swift:76, 81`) still reads the nearest residuals. No rule uses it yet;
  switch it, with a test on the row above, at the start of PRE-09 (before PRE-12 and PRE-21 use it).
- **The sums carry an error allowance** (review of PRP-01.3): the double-double loses about
  2⁻¹⁰⁴ of the largest magnitude per add, and after a contribution of 1e15 leaves a row that loss
  is 7e-18 on what remains: over a coefficient of 2⁻³⁸ it cut off the integer point x = 1.
  `minFiniteError[row]` / `maxFiniteError[row]` accumulate the exact remainders of the low-part
  additions (0 for exact data, never shrinking); the outward residuals move by them; `==` leaves
  them out; PRP-02.3 saves and restores them. **Queued for the presolve lane, with the switch
  above:** P3's `forcingSide` reads L_i with its low part and must add the allowance of that side
  to E (`abs(d) + E + allowance ≤ ρ`).

## `IntegerEnumeration` (X-02) — for PRE-21…24, MPR, PRB, CUT-07, CUT-09
- `boxSize(of:)`, `feasiblePoints(of:limit: = 200_000)`, `optimum(of:limit:)`; `feasibilityTolerance` 1e-9.
- Points are in the model's own column space; a continuous column gives `nil`; `nil` is not
  "infeasible" (ask `feasiblePoints`); 12 columns with upper ≥ 3 exceed the default limit.
- Row test is relative: `1e-9 · max(1, Σ|a·x|, |bound|)`; at row magnitude 1e9 it reaches 1.

## `PresolveWorkspace` (PRE-01, PRE-02, PRE-05) — for every rule group
- `rl[i]`, `ru[i]` are already shifted by removed columns; `rowShift[i]` is only the summed magnitude
  `|a·value|`, used for tolerances.
- Bounds change only through `setBounds(column:lower:upper:)` (`xl`/`xu` are `private(set)`); it
  updates the activity, counts nothing and does not set `changed`. A column leaves only through
  `deactivate(column:)`, after its value went into `rl`/`ru`/`rowShift`.
- `record(_ step: Presolve.Step?, rule:, boundsTightened:)` is the only place that touches `steps`
  and `statistics`; exactly one rule bit; a rule sets `changed = true` itself. In `.boundsOnly` no
  step is recorded (`isIdentityMapping` stays true) but firings are counted.
- Counts: a rule that removes a row must decrement `columnCount` of every active column in it; one
  that removes or substitutes a column must decrement `rowCount`. Otherwise the singleton search and
  the empty-row/column rules misfire.
- `removing = mode == .full`; a new mode (`.reduceMILP`, MPR-01) must redefine it.
- The `.boundsOnly` branch of `assemble()` reads `lp.c`, `lp.c0`; `expandDual`/`expandedBasis`
  compute reduced costs from `original.c`. A rule that changes costs (free column singletons,
  doubleton equations) must stay out of `.boundsOnly` or switch that branch, and its postsolve must
  say which costs it uses.
- Step order: since PRE-01 all singleton rows of a pass come before its empty rows. Each new rule
  that records steps in the same pass must argue that the postsolve does not depend on v0.1's order.
- Always running, not rules (mode `.full`): the final bound check and the final empty-row check.
- P1's infeasibility test (`activityInfeasibility()`) runs only when a rule beyond `.v01` is
  requested, after `fixedColumns()` and before `singletonRows()`, on rows with two or more active
  columns. P2 and P3 belong between it and `singletonRows()`. Its reasons contain "cannot hold".
- Two tolerances, and they are not interchangeable (changed after the review of PRE-06).
  **`removalTolerance(row:)`** is the one for every rule that removes a row or fixes a column
  because of activity bounds (P2 redundant, P3 forcing, later ones): feasibility × min(1, largest
  |a_ij| over the row's active columns). Absolute, one value for both sides, never grown by the
  row's bounds, `rowShift` or the contributions: a τ that grows with the bounds lets the far side
  of `1 ≤ x + y ≤ 1e9` remove the near one (and would call `−1e9 ≤ x + y ≤ 50` forcing), and the
  interior point's own row test is absolute; the factor below 1 keeps `1e-8·x + 1e-8·y ≥ 1e-8`.
  It walks the row (O(row length)): test with `feasibility`, its upper limit, first and compute
  it only for a row that passes (as `redundantRows()` does).
  **`rowMagnitudeTolerance(row:)`** (feasibility × max(1, finite bound magnitudes, as given and as
  shifted); the former `activityTolerance`) is P1's cheap first test and the first term of
  `activityVerdictTolerance(row:atMinimum:)`, which adds `rowShift` and the contribution sizes;
  wide is safe for a verdict and unsafe for a removal. `forcingSide` must ask P1 first ("a row P1
  calls infeasible is never forcing") and then use `removalTolerance`.
- Working column bounds tighten, with one exception: `normalizeBounds` collapses bounds a
  singleton row made cross by noise (gap g ≤ feasibility·(1 + |bound|)) to their midpoint, g/2
  outside the box earlier rules judged (v0.1's value, pinned). L_i/U_i read now are always those
  of the bounds now (`setBounds` keeps the activity current). But an earlier removal, relaxed side
  or forced fixing holds after a collapse of column j only up to |a_ij|·g/2, which is relative to
  the bound's size and not within `removalTolerance`. Do not build on "every point of the final
  box satisfies the removed rows within τ"; a rule that loosens a bound in any other way must
  argue why earlier removals stay valid.
- Tests that want only P1's gate open use `.v01.union(.doubletonEquations)`: that rule runs only in
  mode `.reduceMILP`.
- Read L_i/U_i through `minActivity(row:)`/`maxActivity(row:)` (active rows only; preconditions) and
  compare with `rl`/`ru` as stored (already shifted in `.full`; never shift again). A side reading
  ∓∞ is "unknown". In `.boundsOnly` fixed columns stay in the activity, `rowCount` is never
  decremented and `rowShift` stays 0.
- Removing a column fixed by a rule, in `.full`: for every other active row shift `rl`/`ru` by
  a·value, add |a·value| to `rowShift`, decrement `rowCount`; add `c[j]·value` to `c0`;
  `deactivate(column:)`; set `removedValue[j] = value` (what `expandPrimal` reads). No `setBounds`
  to the value is needed first: nothing reads a removed column's working bounds.
  `forcingRows()` is the worked example. Removing a row: decrement `columnCount` of its active columns; its activity
  goes stale and must not be read. `setBounds` on an inactive column traps: re-check `columnActive`
  inside loops that remove. `setBounds` accepts crossed or NaN bounds silently: the caller checks.
  `columnActive` is a plain `var`: never set it directly.
- Walking a row, use `impliedBounds(column:row:coefficient:)` (O(1)); the form without the
  coefficient is O(column length). Relaxing a row side to ±∞ needs no activity update.
- Rules are ordered in `runPasses`; gate each with `rules.contains`. `Presolve.init` defaults
  `statistics`/`usedRulesBeyondV01`: a new construction site must pass them.
- The stop closure is asked only between passes.
- Pins: `theReducedProblemOfTheNetlibSetIsPinned`, `theReducedValuesOfTheNetlibSetArePinned` run with
  `rules: .v01`; a literal never changes.

## Planted rows (PRE-03) — for PRE-06, PRE-07, PRE-08, PRE-13, PRE-14
- `InstanceGenerator.planted(_ base: ConstructedInstance, rows:seed:kinds:) -> PlantedInstance`;
  `PlantedRow { index, kind, source, factor }`; `dual` has 0 for every planted row.
- Assert "every planted row of kind K is removed/paired", never "only the planted rows": the base
  can carry redundant or forcing rows of its own, and fixing columns creates more.
- Compare with τ > 0: `RowActivity`'s L/U can differ from the planted bound by an ulp.
- Forcing rows: 2–4 columns, pairwise disjoint, never a fixed column; with `kinds: [.forcing]` alone
  ask for at most (columns on a bound)/4 rows. At the known duals every planted forcing row's P3
  dual is 0; the `y_i ≠ 0` basis exchange needs the hand-built tests.
- Duplicates: λ ∈ {2, 0.5, 3, −7}; a kept end may be one ulp looser for 3 and −7, never tighter
  after division; a loosened end is ≥ 0.25·|λ| inside the activity range. Sources are distinct only
  while rows with two or more entries remain. Run `duplicateRowPairs()` on a fresh workspace: after
  passes with P2/P3 a duplicate or its source can be gone. Do not assert which row supplied an end
  when both were kept.
- After columns are planted, free-singleton rows come after the planted rows: use the indices in
  the list, not `base.lp.m ..< lp.m`.

## Planted columns (PRE-04) — for PRE-09, PRE-10, PRE-11, PRE-12, PRE-15, PRE-16
- `planted(_:columns:seed:kinds:)` on a constructed or planted instance (rows first, then columns);
  `PlantedColumn { index, kind, row, source, factor }`; `primal` is extended, `objective` unchanged.
- Dominated: found by P4's lower-bound case alone (cost ≥ 0, `xl = 0`, value 0); some have cost 0,
  always with a finite lower bound; never in a planted row, a duplicate source row or a slack row.
- Slack: coefficient −1, row `= 0`, bounds are the old row bounds (often one infinite end); many sit
  on a bound with reduced cost equal to the row's dual. No base has a row free on both sides: that
  case needs a hand-built test. A slack's row can hold a proportional pair planted later (activity
  0 only to rounding).
- Free singleton: its row is appended; expected postsolved dual `γ/a`; P6's cost update undoes the
  compensation up to rounding; a free-singleton row can contain both columns of a duplicate pair.
- After PRE-04's review: a duplicate's source has at least two entries and no other column of the
  instance is proportional to it (1e-10); P4 fixes neither source nor copy; a dominated duplicate's
  source has no upper bound and a down-lock; with one eligible source only the dominated duplicate
  is planted, with one row for slack and dominated only the dominated column. Every slack has a
  finite bound. Column planting no longer traps for want of room: `plantedColumns.count` can be
  below the count asked for (unless `.freeSingleton` is among the kinds) — check the list. Row
  planting still traps when nothing can be planted. Adding a kind to `PlantedColumnKind` (PRE-12)
  changes `allCases` and so every default instance.
- Duplicates: λ ∈ {2, 0.5, 3}; proportional — `primal[source] + λ·primal[copy]` is the base value,
  the source's upper bound differs from the base's; dominated — source unchanged, copy at 0 with a
  strictly positive reduced cost. Each source has one copy; a copy is never a source.

## `CompiledLP.appendingRows` (CUT-01) — for CUT-11, CUT-12, CUT-13
- `appendingRows(_ rows: [(columns:coefficients:lower:upper:)], names: [String]? = nil)`: a new
  value, `scaling` is `nil`, names stay lazy. A column listed twice is summed; exact zeros are not
  stored; a row may be empty.
- Default names restart at `cut1` on every call: always pass `names:`.
- Non-finite coefficients, a NaN bound, `lower == +∞` or `upper == −∞` trap: cleaning (CUT-03)
  must reject such cuts first. A cut whose coefficients all cancel becomes an empty row
  `lower ≤ 0 ≤ upper`: filter empty cuts before appending.
- Row `m + i` is cut `i`; its logical is the one to add as `.basic`.
- Each call is O(nnz + m + n + new) and rebuilds the transpose: append a round's cuts in one call.
  Append to the problem as compiled, not to a scaled working copy. `CompiledLP ==` compares names by
  content: do not use it on large LPs in the loop.
- Nothing removes rows yet (CUT-13 needs its own function; it too should leave `scaling` `nil` and
  keep names lazy). Row `i`'s entries are `aT.range(ofColumn: i)`, ascending, no explicit zeros.
- From CUT-01's review: the checks are `precondition`s (they stop the process). Before appending,
  the loop itself guarantees finite coefficients, `lower` not NaN and not +∞, columns in `0..<n`,
  one name per cut. §6.7's cleaning checks ratios, not that `lower` is finite: filter `isFinite`
  on a cut first (a Gomory back-substitution with huge bounds can overflow). `lower > upper` is
  accepted (engines answer `.infeasible`). Appended row i's logical is variable `n + m + i`.
  Rows are in the internal minimization form (`c` already negated for a maximize model): an
  objective-cutoff row (DEF-05.5, SYM-04) is written against the internal `c`. Default and given
  names may repeat a user's row name; nothing looks rows up by name.
- P1's reason text assumes `lp.ru[i] − ru[i]` is what substitution moved: a rule that changes a row
  bound another way (P5's widening) must keep that true or change the text.

## Cut options and summary (CUT-02) — for CUT-03, CUT-12, CUT-14, CUT-16, CUT-20…23
- `Cuts` (`gomory`, `knapsackCover`, `maxRounds` 10, `maxCutsPerRound` 100, `minEfficacy` 1e-5,
  `maxParallelism` 0.9, `.default`, `.none`), `CutFamily` (`Hashable`, `CaseIterable`),
  `CutSummary`, `BranchAndBound.cuts` (default `.none`), `BranchAndBoundAnalysis.cuts`.
- Ask `cuts.anyFamilyOn` / `cuts.isOn(family)`, never `== .none`. Read limits through
  `cuts.normalized` (negative counts read as 0, NaN or negative `minEfficacy` as 0,
  `maxParallelism` ≥ 1 switches the filter off). Switch over `CutFamily` exhaustively, no `default`.
- `CutSummary`: count through `count(_:separated:applied:)` (a zero is never stored; `separated`
  and `applied` are `private(set)`); `seconds` is part of `==`, so determinism and "unchanged"
  comparisons use `withoutTime`.
- A new family (MIR, clique): a case in `CutFamily`, a switch in `Cuts` and its `init` (defaulted),
  `isOn`, and `.none` with the new family off (`noneHasEveryFamilyOff` checks it).
- CUT-14: `finished(...)` in `search` is the only place that builds the analysis; it passes
  `.empty`. Thread the loop's summary through a defaulted parameter so early exits keep `.empty`.

## Redundant rows (PRE-06, P2) — for PRE-07, PRE-08 and every later rule
- `redundantRows()` in `PresolveRules+RedundantRows.swift`: mode `.full` only, rows with two or
  more active columns, `removalTolerance(row:)` after a cheap test with `feasibility`; reuse
  `lowerSideIsRedundant(row:tolerance:)` and
  `upperSideIsRedundant(row:tolerance:)`. Steps `.redundantRow(row:)`, `.relaxedRowSide(row:upper:)`.
- P2 runs before P3. Every forcing row has a redundant opposite side, so a forcing row with a
  finite opposite side (an equality in particular) gets a `.relaxedRowSide` step first. A row with
  `U − L ≤ τ` is taken whole by P2 and never reaches P3.
- `expandDual`, `expandedBasis`, `reduceBasis` and `Statistics.count` are exhaustive switches: a new
  step case does not compile until handled in all of them. No `default`.
- P2's removals and relaxations hold only while column bounds tighten (see the midpoint collapse
  under `PresolveWorkspace`): a rule that loosens a working bound must argue why removed rows stay
  redundant.
- A forcing row with a finite opposite side has already lost that side to P2 (a `.relaxedRowSide`
  step) before P3 sees it. When P3 removes such a row the reverse walk undoes P3's step first;
  `expandedBasis` for the relaxed side then leaves any status that is not the kept side alone. If
  PRE-08 makes the logical nonbasic at the forced bound, that bound must be the kept side, and on
  an original equality it must be written `.fixed`.
- With `.all` holding `.redundantRows`, P1's verdict runs by default. `InteriorPoint` returns
  `.infeasible` from it with no re-solve and no certificate; `BranchAndBound` (`.boundsOnly`)
  returns `.infeasible` after the root LP; only `Simplex` re-solves without presolve. PRE-18 is
  the group that settles this.
- Test helper `basisOfColumns(for:)` in `PresolveTests`: a reduced basis with exactly m basics,
  structural columns first, so kept logicals are nonbasic where columns exist. Use it (not
  `Basis.allLogical`) to judge what a removed row's logical comes back as.
- The known duals of a constructed instance are not always the reduced problem's duals: a base row
  tight at its extreme activity with a nonzero dual loses that side (or the row). A test that
  feeds known duals to the reduced problem zeroes them there first (see
  `postsolvedDualsAreOptimalOnConstructedProblems`).
- Test helpers in `PresolveTests`: `withRedundantRows`, `plantingBase(_:)`, `plantedInstance(_:)`.
  To assert a logical's status judge only planted rows with two or more unfixed columns.
- v0.1 mechanics tests pre-empted by a new rule get `rules: .v01` in the step that adds the rule
  to `.all` (so far: the ray test, `statisticsCountTheV01Rules`, the helper of
  `IntegerBoundRoundingTests`). After a rule joins `.all`, run the whole suite once.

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

## `Cut` (CUT-03) — for CUT-05…CUT-13
- `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`, internal. Fields as §6.2 (`var`, but build cuts
  through `init(columns:coefficients:atLeast:family:)` / `…atMost:…`: they sort, merge and negate;
  `clean` and `cosine` assert strictly ascending columns). `violation(at:)`, `norm`,
  `setEfficacy(at:)`, `cosine(with:)` (0 for a cut without a nonzero coefficient, never NaN for
  finite cuts; norms are computed with the largest magnitude divided out).
- `clean(against:minEfficacy:at:) -> Cut?` is §6.7 for every family, and the only place that
  stores the efficacy selection orders by: `nil` for a right-hand side or coefficient that is not
  finite (a back-substitution can overflow `lower` to +∞), for a dropped term on an unbounded
  column, dynamism above 1e6 (over the terms left after dropping), more than max(100, n/2) terms,
  efficacy below `minEfficacy`; a `.gomory` cut is then relaxed by 1e-9·(1 + |lower|) and tested
  for efficacy once more. What it returns can go to `appendingRows` as
  `(columns, coefficients, lower, +∞)`. Cover cuts go through it too (row CUT-09.5 was amended).
- `Cut.loweredBound(_:dropping:at:)` never rounds the right-hand side up (fused multiply-add,
  `nextDown` when the product is not exact).
- Clean against the same `CompiledLP` whose bounds the shift and back-substitution used, and those
  must be global bounds (root, after presolve): valid at every integer-feasible point of the
  problem the rows go into, not node bounds. Bounds tightened by an incumbent's cutoff make a cut
  valid for optimality only.
- CUT-10: `cosine` assumes ascending, duplicate-free supports. The efficacy of every cut `clean`
  returns is finite and at least `minEfficacy`.
- Open (review of CUT-03, finding 3, not adopted): terms between 1e-12 and 1e-6 of the largest
  reject the whole cut for dynamism; the reviewer proposes to drop them at their bound instead.
  Decide on the counts of CUT-18/CUT-22 (how many Gomory cuts are lost to dynamism).

## `Tableau` (CUT-04, after its review) — for CUT-05, CUT-06, CUT-07
- `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, internal, `Sendable`.
  `init(lp:basis:x:strategy: Simplex = Simplex()) throws(NumericalError)`: `.factorizationFailed`
  for a status array of the wrong length or with a number of `.basic` entries that is not m;
  `.singular` rethrown; preconditions `lp.scaling == nil`, `x.count == n`. The cut loop answers a
  throw by separating nothing. A second `init(lp:basis:x:scaled:factorization:)` takes a ready
  factorization (tests).
- The basis is factored from the scaled copy (`Scaler.scale(lp.relaxed(), mode: strategy.scaling)`,
  what an engine factors) and every solve is unscaled by the tableau: B_s = R·B·D with D = c_j for
  a basic structural and 1/r_i for a basic logical, so row r of B⁻¹ is ρ_i = d_r·(B_s⁻ᵀe_r)_i·r_i.
  The scaled copy is gone when `init` returns; `basicValue` (one per basic position: `x[k]`, or
  the row activity for a logical) is kept for `value` and for the row error.
- `basic: [Int32]` is ascending by column of `[A −I]` (structural j, logical n+i), built from
  `basis.status` alone; `position[j]` is the index into it or −1. This is NOT the engine's
  `basis.basic` order.
- `row(ofBasicColumn j: Int) -> (structural: [(column: Int32, entry: Double, error: Double)],
  logical: [(row: Int32, entry: Double)], value: Double, rowError: Double)?`: the row reads
  `x_j + Σ ᾱ_k·x_k + Σ ᾱ_{n+i}·s_i = 0`, `s_i = a_i·x`. `nil` only when
  `rowError(ofBasicColumn:)` is not finite or reaches `Tableau.hopelessRowError` (0.5, a
  short-cut: the relaxed cut would be trivial): skip that row. `logical` entries carry the ROW i, not n+i. Both lists ascending; every
  nonbasic column (`.atLower`, `.atUpper`, `.fixed`, `.free`: read `basis.status`) appears once
  unless none of its products is other than zero or its sum is certified exact and 0.
- **The row error bounds what the derivation drops over the box** (after the review of CUT-05.3):
  `rowError = Σ_k (|d_k| + e_k)·w_k` over the basic columns, d_k = (ρᵀ·B − e_r)_k with the
  unscaled ρ and B, e_k the rounding bound of that dot product, w_k = max(1, |v_k|, the column's
  finite bounds in magnitude) (`Tableau.weight`; `rl`/`ru` of row i for a basic logical, whose hit
  −ρ_i is exact), everything summed upward. The derivation drops Σ d_k·x_k at EVERY feasible
  point: measured at the LP point only, a basic column at 0 with a bound of 1e6 and d = 1e-12
  passed and the cut was off by 2e-6 there. A basic column with an infinite bound is weighed by
  what is finite: the one gap left, to count in CUT-18. A NaN bound gives NaN and no row. It is
  handed out as `rowError` and `shifted` adds it to `valueError`.
- **A row's error relaxes the cut; it never refuses the row** (user, 2026-12-03: refusing a
  correctly factored basis is not acceptable; a miss of 2⁻⁴⁰ times a row bound of 1e4 is 9e-9
  and was refused by the old 1e-9 filter). With V = `valueError` (rounding of x̄'s sum, Σ e_j·|bound_j|,
  `rowError`, and from CUT-05.6 the rounding of f₀ itself: 2⁻⁵⁴ for x̄ in (−0.5, 0)) and
  m = min(f₀, 1 − f₀) of the computed f₀: Σ γ̂_j·t_j ≥ 1 − V/m − 3u holds at every feasible integer
  point for ANY size of V (each γ is a quotient by f or 1 − f, so γ(f₀) ≥ (1 − |η|/m)·γ(f*)
  exactly; a wrap of the fraction needs |η| ≥ m, where the relaxed cut is trivial). Checked in
  exact arithmetic on 1.15 million cases by the reviewer of CUT-05.4. So: CUT-05.6 gives `nil`
  when V ≥ m; CUT-06.4 takes `V/m + formulaRounding` (8·ulp(1)) off `lower`, rounded toward the
  weaker cut, beside §6.7's fixed 1e-9·(1 + |lower|); the efficacy test decides. An error of 9e-9
  costs between 1.8e-8 and 9.1e-7 of the cut's violation. Do not reintroduce a refusal by the
  size of the error; if CUT-18 shows the infinite-bound gap matters, the defense is a limit on
  Σ(|d_k| + e_k) over basic columns with an infinite bound (or a bound implied by row
  activities for them), not a cap on the relaxation.
- **Every structural entry carries `error`**, the rounding bound of its own dot product:
  (products that are not zero) × `ulpOfOne` × Σ|ρ_i·a_ik|. It bounds fl(ρᵀa_k) against the exact
  ρᵀa_k for the ρ that was computed (checked against a compensated dot product on every real row
  in `expectRowsMatchDense`); it says nothing about the error of ρ. **A sum certified exact has
  `error` 0** (`Tableau.dot(_:column:of:) -> (value, error, exact)`: every product at least
  `smallestCertifiedProduct` = 2⁻⁹⁶⁸ in magnitude with FMA remainder 0, every addition with
  two-sum remainder 0), and an exact 0 is left out: a proof, not a threshold (74 of 568 entries on
  the 30 small LPs, most entries of a 0/±1 model). A sum that cancelled to 0 through rounding is
  still handed out as (0, error > 0). Nothing else is judged in the tableau: "within its bound" is
  not "small" (on an ill-conditioned basis `error` reached 9e-6 and hid a real entry of 6e-6).
- **How the bounds are used (settled after three rounds; do not reintroduce a leave-out rule or a
  zero threshold):** `GomoryCuts.shifted` keeps every entry handed out; `ShiftedRow.Entry.error`
  carries e_j (0 for a logical); a free column, or a status naming an infinite or NaN bound, with
  ANY entry handed out gives `nil`; `valueError` = rounding of the sum + Σ e_j·|bound_j| +
  `rowError`. CUT-05.6 raises each γ_j by `error / min(f₀, 1 − f₀)` and takes `.nextUp`: γ is
  continuous in a′ with that slope at most, and t_j ≥ 0, so the raised cut is valid for the exact
  entry whatever the column's bounds. CUT-05.4 computes the complement as `ceil(a′) − a′`
  (`gamma(integer:f0:) -> Double?`, `nil` for an `a` that is not finite or an f₀ outside (0, 1):
  no cut from that row; its downward error is relative, 3·2⁻⁵³, which CUT-06.4's
  `formulaRounding` covers). CUT-06.4 refuses a cut when `valueError / min(f₀, 1 − f₀)` (plus
  `formulaRounding`) exceeds `1e-9·(1 + |lower|)`, and again against the cleaned cut's `lower`.
- **Integer flags of logicals** (`integerFlags(of:)`, `logicalIsInteger`): every column of the row
  integer with an integral coefficient, tested exactly; the row bounds are NOT part of the flag.
  `shifted` tests the bound the status names, so read `ShiftedRow.Entry.isInteger`, never the
  flag alone. The flags hold only for the unscaled `lp` they were built from: rebuild them once
  per round (CUT-07.2 passes them in; computing them is O(n + m + nonzeros)).
- **CUT-06 carries the rounding of the back-substitution** (rows amended before the group, §6.5
  step 4): `coefficientError[k]` and `constantError` are the exact remainders (FMA, two-sum) of
  every product and addition; CUT-06.4 moves a rounded coefficient outward about a finite bound of
  its column (`c + E` at a finite `xl`, costing `2·E·max(0, −xl)` of `lower`; else `c − E` at a
  finite `xu`; `nil` on a free column) and takes `constantError` off `lower`.
- **`value` is the point's coordinate** (`x[j]`, or the row activity for a basic logical): good
  for choosing the most fractional row, NOT the right-hand side of the shifted row. A cut's f₀
  comes from x̄ = −Σ ᾱ_k·bound_k, which CUT-05.2 computes into `ShiftedRow.value` (an engine's
  1e-7 miss on a row times an entry of 100 gave a cut violated by 2e-5 at a feasible integer
  point when f₀ came from the point).
- Logical bounds are [rl_i, ru_i] on s_i = a_i·x. Check that the bound a status names is finite.
  `row` already calls `rho`: calling `rho` again for the same row doubles the solve.
  `integerColumns` is a list: build a bitmap once per round. Guard against entries that are not
  finite before the γ formulas.
- Cost: init = scaling + one scaled copy + the factorization (⅔·m³ flops and about 16·m² bytes
  transient with the dense LU up to 1,500 rows; the sparse QR above). Per `row`: one `btran`
  (O(m²) dense), a pass over the basic columns of the scaled matrix and one over the nonbasic
  columns of A. Nothing is cached. MEM-02.3 will replace the `makeFactorization` call.
- Test helpers in `CutTests`: `denseTableau(lp:basis:)` (independent Gauss–Jordan reference, rows
  in ascending basic-column order), `solvedLPs(_:seed:)` (continuous), `solvedRelaxations(_:seed:)`
  (relaxed `randomMILP`, integer columns kept in `lp`, at least one fractional basic integer
  column across 10), `extendedPoint(_:)`, `relativelyClose`, `badlyScaledBasis`.
- Open for the cut measurements (CUT-18/CUT-22), with the dynamism proposal under `Cut`: the small
  entries of real rows (at most 2e-15 on 1,622 rows of small LPs; 611 of 9,878 entries) are errors
  of ρ, eleven orders above their own `error`. They reach the cut as small coefficients, which
  `clean` drops against the column's far bound or, without one, rejects the cut for; a cancelled
  zero on a free column loses its row. Count both losses before deciding anything. A per-entry
  bound for the error of ρ exists on paper (E_j = Σ over basic k of the row-equation miss d_k
  times the tableau column's entry, one `ftran` per screened entry; it covered 667 of 667 noise
  entries and 0 of 10,373 real ones) and is not built; treating a true nonzero as zero is the
  unsafe direction.

## Panel runner (BEN-01, BEN-02, after their reviews) — for MPR-05, PRE-25, CUT-18, CUT-22

- Commands: `python3 -I Scripts/miplib/run-panel.py [quick|full] [--only NAME…] [--strategy SHORT…] [--limit S] [--label NAME] [--dry-run] [--parallel N (capped at 2)] [--summary-only] [--collection PATH]` and `python3 -I Scripts/miplib/compare.py <labelA> <labelB>` (exit 0 no regressions, 1 regressions, 2 bad arguments, a missing run or a bad label). Without `quick`/`full` the panel is `full`. Short strategy names: `primal`, `dual`, `ipm`, `bb`, `bbdual`, `cpsat`, `cpsat-nolp`, `auto`. A label matches `[A-Za-z0-9._-]+`.
- The runner is built apart from the package: `swift build -c release --package-path Scripts/miplib` (binary `Scripts/miplib/.build/release/Runner`, `Package.resolved` tracked). It compiles the main sources of the working tree, so a panel run measures the tree as it is at that moment: rebuild before a measurement, and do not measure while another lane has the sources half edited.
- One run at a time: the script holds `.corpora/miplib2017/panel/.lock` for its whole run; a second run exits 2 naming the first. Under the lock it also refuses while a `Runner` of this build is alive (after any manual runner test: `pkill Runner`).
- Records go to `.corpora/miplib2017/panel/<label>.jsonl.partial` and are renamed to `<label>.jsonl` when the run ends by itself; a stopped run (exit 143) leaves the partial file and the earlier results of the label untouched. Per instance: one `read` record (`rows`, `columns`, `nonzeros`, `integers`, `sense`, `readSeconds`), one record per strategy (`status`, `wall`, `seconds`, `objective`, `bound`, violations, `peakRSSBytes`, and the counters below) or an `error` record (killed, crashed, "extract failed: …", "could not start the runner: …"; paths scrubbed to `<repo>`, `<tmp>`, `~`), and one `phase: "presolve"` record (`presolveRowsRemoved`, `presolveColumnsRemoved`, `presolveSeconds`, or `presolveStopped`). `load_records(path)` returns `(meta, runs, order)`; the presolve record is under `meta[instance]["presolve"]`.
- Counters (record field ← property): simplex runs `iterations`, `phase1Iterations`, `refactorizations`, `iterationsPerSecond`; interior point `iterations`, `crossoverIterations`, `crossoverPhase1Iterations`, `crossoverRefactorizations`, `rateKind: "ipm"` (its rate is not comparable with a simplex rate); search runs `nodes` ← `nodesProcessed`, `nodesOpen`, `lpIterations`, `nodesPerSecond`, `incumbentsBySource` (keys `lp`, `rounding`, `diving`); `auto` is unwrapped from `AnySolutionAnalysis` and carries `engine`. The presolve counts are those of `Presolve.run(lp)` in its default mode (the LP engines' presolve), run after the strategy and stopped at its limit, only in the first runner of an instance (the script sets `ZTRONLP_PANEL_PRESOLVE=1` for it; a runner started by hand without it writes no presolve record): a search presolves in its own mode (`.boundsOnly` today), so for `bbdual` rows they are not what the search solved. MPR-05 adds the `ZTRONLP_MILP_PRESOLVE` switch to the runner.
- Summary: the instance table, a second table of counters (instance, strategy, iterations/s, nodes/s, incumbents by source, peak RSS MB), then class counts in five buckets: solved, bound, point, nothing, wrong. An LP engine's `optimal` on a model with integer columns is a relaxation: `bound`, never `solved`. A ✗ is `wrong` only. `compare.py` lists a regression when A is solved or bound and B is neither, a ✗ in B once, and a slowdown over 1.5× (both above 1 s) only between two runs that both ended with an answer; it prints both labels' rates side by side.
- Safety built in: two runners at most; each in its own session, killed at limit + 60 s; SIGINT/SIGTERM/SIGHUP (where not ignored at start) are noted by the handler and acted on by the main thread: live runners killed, temp parent removed, summary of the partial file, exit 143; stale `panel-<pid>-…` temp directories of dead runs are removed at start. No memory watchdog yet (BEN-03, outside this run's scope).
- `base-quick` on the tree of 2026-12-03 (presolve rules up to P2 in `.all`): `bbdual` proves `gt2` (21166) and `22433` (21477); it finds no incumbent in 15 s on `aflow30a` (bound about 1067, 245 nodes/s), `10teams` (bound 917, 10 nodes/s), `a1c1s1` (bound about 1715, 4 nodes/s) and `trento1` (no node finished); `dual` solves five relaxations and stops at 10 s on `trento1` (739 iterations/s; `a1c1s1` 753/s). `10teams`: presolve removes 15 rows and 225 columns.

## Proofs and open items added on 2026-12-03 (to be folded into the sections above)
- **The relaxation of a Gomory cut by its row error is proved in Lean** (exact arithmetic, Lean 4
  with Mathlib): `verification/lean/GomoryRelaxation.lean`. `gomory_relaxed_by_rowError`: a row
  computed with an inexact solve gives a cut that holds at every point within the bounds once
  its right-hand side is lowered by (row error over the bounds) / min(f₀, 1 − f₀), whatever the
  size of the error. Two models are worked through at every feasible point: `Defect` (a solve off
  by 1e-12: the formula's cut fails by 1e-6 at a feasible integer point, the relaxed one holds)
  and `Healthy` (a basis exact up to 1/3 as a double, bounds of 1e9: row error 5.6e-8, relaxed
  cut valid and still worth 0.99 at the vertex). Checked on the public Lean web editor (Lean
  v4.37.0-rc2 and v4.36.0), not on this machine: Lean is not installed here. It proves the
  mathematics, not the Swift code's rounding terms.
- **The same two models are tests** (the user asked for them): `CutTests`
  `aCorrectlyFactoredBasisKeepsItsRowsWhateverTheBounds` and
  `theRowErrorCoversAMissAtEveryFeasiblePoint` (tableau level, rows of CUT-04.4), and with
  CUT-06.4 `aCorrectlyFactoredBasisWithLargeBoundsYieldsItsCut` and
  `theCutOfARowWithAMissHoldsAtEveryFeasiblePoint`. Measured on the first: 140 rows of correct
  bases with bounds of 1e9, none refused, 127 with a row error above the former 1e-9 limit.
  In doubles the miss of a row is covered by `rowError` plus the entries' own bounds
  Σ e_j·|x_j|, not by `rowError` alone.
- **Open (forcing rows, review of PRE-08.3):** the 1e-10 that the singleton-row gate and P3's ρ
  give up sits in a column bound, where a later forcing row cannot see it (E is recorded in row
  bounds only) and multiplies it by its coefficient ratio: `0.7·z + 1e-5·x ≥ fl(2.1)` with z
  fixed at 3 leaves x ≥ 0 where the data allow x ≥ −2.2e-11, and `x + 1e-12·w ≤ 0` then fixes w
  at 0 where w = 22.2 is feasible for the data. Proposed repair: a rounding record per column
  bound (E/|a|), added to P3's test as Σ |a_ij|·e_j. It changes the design; not built.
- **Open (propagator, review of PRP-01.4):** `propagate` tests a row with the absolute τ. The
  activities are rounded outward, so a row is reported only when the data as given fail by more
  than τ, but for |ru| above 2³⁴ one unit in the last place of ru is already above τ.
- **Open, for the MILP presolve (MPR; seen by the review of PRE-08.4):** `normalizeBounds`
  rounds an integer column's bounds inward without recording a step (`record(nil, …)`,
  `PresolveWorkspace.swift`). In mode `.full` on a model with integer columns a forced column
  (P3) on such a bound comes back `.atLower` or `.atUpper` at a value that is not a bound of
  the original problem (xl = 0.3 rounded to 1: status at lower, value 1). The branch and
  bound uses `.boundsOnly` today, so nothing reaches it yet; the group that first removes
  rows on a MILP (§7.7) has to decide what status such a column takes.
- **Open (row activities, review of PRP-01.5):** a finite contribution above 1e15 is counted
  like an infinite one, so a row test cannot conclude from it: `1e16x + 1e16y ≤ 1` with x and
  y in [1, 2] ends `.consistent` (and P1 does not call it infeasible). Proposed: count such
  contributions by sign, so that a side made only of them still has a verdict. It changes
  `RowActivity` (X-06); not built.
- **In the rows now (was queued for the presolve lane):** `RowActivity` has outward residuals
  with an error allowance and an underflow guard (propagator lane). Row PRE-08.6: P3 adds the
  allowance of the tested side to E (in `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹` the sum reads
  2⁴⁹, the slack is 2⁻⁶⁰, and without the allowance z is fixed at 1 where [0, 1] is feasible; a
  sum that has lost less than ρ stays forcing). Row PRE-12.1: `impliedBounds(column:row:)` in
  `PresolveRules+Activity.swift` reads the outward residuals before its first user is built
  (with the nearest ones `0.05x + y + z ≤ 1e15 + 0.125` gives x ≤ 0 and cuts off x = 1).
- **Open (P1 and P2):** the infeasibility test and the redundant-row test read the nearest
  sums. What a sum has lost is at most 2⁻¹⁰⁵ of its magnitude per addition, and a summed
  contribution is at most 1e15: 2.5e-17 for each addition into a row whose terms reach 1e15,
  against τ = 1e-9 × min(1, largest coefficient). It takes a row of terms near 1e15 with all
  coefficients below 1e-7 (τ under 1e-16, a few additions), or some 4e7 lossy updates of one
  row of such terms with a coefficient of 1 or more, for the two to meet. Not
  built; the outward whole-row readings (`minActivityBelow(_:)`, `maxActivityAbove(_:)`,
  PRP-01.5) would close it at four call sites.

## `rayCheck` and the engine's check (STB-01.1 to STB-01.5) — for STB-02.3, STB-08.2, UNB-01
- `CompiledLP.rayCheck(_:tolerance:) -> Double?` (`Model/RayCheck.swift`), `nil` when the ray holds.
  It reads the column bounds, the rows and the objective in one pass over the matrix
  (O(n + m + nonzeros), two arrays of m doubles); the rule is whole since STB-01.2.
- The excess (§4.1, amended before the step by `handoff/amendments/amend_stb01_excess.py`): the
  amount itself on the scaled ray, not net of the tolerance; the objective's is cᵀr and never
  below 0, so a ray that fails only the objective test returns 0, **not `nil`**: never test the
  result with `> 0`. Zero, non-finite or wrong-length rays return +∞. A bound other than the
  missing one counts as present. A tolerance below 0 or NaN is taken as 0.
- **The exact mathematics is in Lean** (owner's rule of 2026-12-05: exact arithmetic and a
  compiled Lean proof before any code that rests on math): `verification/lean/RayCheck.lean`,
  core Lean 4.36 over `Rat`, **no Mathlib** (it is not on this machine and nothing was
  downloaded); check with `lean verification/lean/RayCheck.lean` (exit 0, about 5 s; axioms
  `propext`, `Classical.choice`, `Quot.sound` only). `unbounded_of_ray_rows`: a feasible point
  and a direction meeting the exact column and row conditions with cᵀr < 0 give, for every M, a
  feasible point below M. `passes_zero_iff`, `rowPasses_zero_iff`: at τ = 0 the tests of §4.1
  are those conditions. `recedes_scale_iff`, `dot_scale_neg_iff`: scaling the ray changes
  nothing.
- **Three findings on the rule as §4.1 writes it, each proved in Lean and red as a test**
  (`RayCheckTests`, under `withKnownIssue`, which fails once the assertion passes; the run
  without it: `handoff/redgreen-stb01/red-run.txt`). Not decided: a repair changes §4.1 and
  rows STB-01.1 and STB-01.2, and is the owner's to approve. Put to the owner on 2026-12-05
  with a recommendation (clamp the tolerated entries to 0 before the objective is read; the
  objective must fall beyond the rounding of its own sum, as `farkasCheck` judges its value;
  the row tolerance chosen at STB-01.2 from measured residuals of the engine's rays). The
  owner's answer: "Not now". Nothing of it is built, and the rule stays as §4.1 writes it
  until the owner says otherwise; STB-01.3 and STB-01.4 depend on that decision.
  - F1, a true ray refused (`c3_incomplete`): `min −1e-5·x`, x, y ≥ 0, ray (1, 1000). Exact
    ray, the objective falls by 1e-5 per unit of x (100 τ); scaled to ‖r‖∞ = 1 the fall is 1e-8
    and the test asks for more than τ·max(1, Σ|c_j·r_j|) = 1e-7. The floor of 1 is absolute
    while the ray is scaled by its largest entry, so the check is stricter than the engine's
    own dual tolerance by ‖r‖∞ / |r_q|. Once STB-01.3 and 01.4 wire the check in, such an
    `.unbounded` becomes `numericalFailure("an unbounded ray could not be verified")`.
  - F2, a false ray passed (`c2_unsound`): `min 1e8·y`, y ≥ 0, x free (optimum 0), direction
    (1, −1e-7): y crosses its bound within τ and that crossing is the whole gain, −10.
    Clamping the tolerated entries to 0 before the objective is read refuses it and changes no
    exact ray (`clamp_recedes`, `unbounded_of_clamp`, `clamp_of_recedes`, `d5_examples`).
  - F3, a false ray passed through a row (`e1_row_unsound`): `min −x + 1e8·y`, `y ≥ 5e-8·x`,
    x, y ≥ 0 (optimum 0), direction (1, 0): the row falls by 5e-8, inside τ·max(1, Σ|a_ij·r_j|)
    = 1e-7, the objective by 1. Clamping does not repair it. Red with the rows read as well
    (STB-01.2: the known issue in `handoff/redgreen-stb01/stb01.2-green-run.txt`); with no
    tolerance the row refuses it, by 5e-8 (`withoutAToleranceARowIsItsExactCondition`).
- **F1 bites the engine's own answers** (`UnboundedClaimTests`, `Tests/ZTronLPSimplexTests/`; the
  file STB-01.3 names as new exists since this step, with two tests): on four models of the
  family `min −c·x`, `y = k·x` (or `y ≥ k·x`), x, y ≥ 0, with (c, k) = (1e-5, 1e3), (1e-3, 1e5),
  (0.05, 1e6), both methods, presolve on and off, the engine answers `.unbounded` with a true ray
  and `rayCheck` refuses all 16 answers (excess 0); at (1, 10) the ray holds. Red run:
  `handoff/redgreen-stb01/red-run-engine.txt`. STB-01.3's `aTrueRayIsVerified` (20 generated
  unbounded LPs) and STB-01.4's retry must be read against this: as §4.1 is written, such an
  answer would end as a numerical failure.
- The test helper `isImprovingRay` (`SimplexTests.swift`) has the same blind spot: its limit is
  1e-7·(1 + ‖r‖∞) on the unscaled slope, and it calls those 16 true rays not improving (seen in
  the first red run of the engine test). `UnboundedClaimTests.isATrueRay` judges with no
  tolerance but the rounding of a row's own sum; use it for tests of true rays.
- After the review of STB-01.1 (Opus 5.5 · high: 1 blocking, 6 minor, all taken, each with a test:
  `handoff/redgreen-stb01/review-red-run.txt`, `review-green-run.txt`, `mutants.tsv`):
  the column tests compared an entry as given with τ × the largest entry (the scaled entry can
  underflow and lose its sign: beside 1e10, −1e-320 passed at τ = 0), which the review of
  STB-01.2 found wrong for rays of the smallest doubles and replaced (below); at τ = 0 the objective's
  limit is 0 without multiplying (−0·∞ was NaN and refused a ray of costs −1e308). Left as limits
  of doubles, stated in the doc comment and demonstrated by
  `theSumsOfTheObjectiveHaveTheLimitsOfDoubles`: the objective is a plain sum, so at τ = 0 a
  product that underflows reads as no fall and a sum that rounds can change sign (costs
  (1e16, 1, −1e16, −0.5) along (1, 1, 1, 1): −0.5 where cᵀr is 0.5); where Σ|c_j·r_j| overflows a
  ray is refused at every τ above 0. No caller uses τ = 0.
- **The rows (STB-01.2).** `(A·r)_i ≥ −τ·s_i` where the row has a lower bound, `≤ τ·s_i` where it
  has an upper one, s_i = max(1, Σ|a_ij·r_j|) on the scaled ray; the excess of a failed side is
  ∓(A·r)_i, always above τ (`row_excess_lower`, `row_excess_upper`). Proved first in Lean
  (sections F and G of `RayCheck.lean`, 11 statements as asked, none refuted):
  - a row never refuses an exact ray, at any τ ≥ 0 (`rowPasses_of_rowRecedes`): of the three
    tests only the objective's can refuse a true ray (F1). In doubles this holds as far as the
    sums can be read: 0.1 + 0.2 − 0.3 along (1, 1, 1) is 5.6e-17 and passes at the default τ,
    which is what s_i is for, and is refused at τ = 0 (`theSumsOfARowHaveTheLimitsOfDoubles`);
  - a row the ray violates is left for some step (`row_leaves_of_lower`, `row_leaves_of_upper`);
    scaling changes nothing (`rowRecedes_scale_iff`);
  - the step's problem (`g1_diagonal_ray`, `g2_row_stops`, `g3_equality_rays`).
- **Two things the spec did not say, decided by the orchestrator and written into §4.1 and the
  row** (`handoff/amendments/amend_stb01_rows.py`, text only). Put to the owner on 2026-12-05,
  who left the decision for later ("let's document it as a decision for later, I won't decide
  now"): it is §13.17 item 11 of the specification and item 4 of HANDOFF.md's decisions. Until
  then they stay as built:
  - a row with no bound is not read (a NaN or an overflow in it refuses nothing);
  - a row with a bound whose s_i is not finite in doubles (terms beyond 1.8e308) fails with +∞
    at every τ above 0. As the formula is written `∞ ≤ τ·∞` would pass whatever the row does,
    e.g. `1e308·x + 1e308·y ≤ 1` along (1, 1). The cost: `1e308·x + 1e308·y ≥ 0` along (1, 1),
    a true ray's row, is refused too at τ > 0 (it passes at τ = 0). The objective already
    behaves so. No model of the sweep has such numbers.
- **A finding on the row's wording, not on the check**: "with the row an equality only multiples
  of (1,1) pass" is so at τ = 0 (`g3_equality_rays`). With the tolerance, (1, 1 − 1e-8) passes
  (`g5_near_diagonal_passes`; the problem is unbounded all the same); what holds is that scaled
  entries more than 2τ apart never pass (`g4_equality_within_tolerance`). The row now says
  that; the demonstration is `withinTheToleranceADirectionBesideTheRayPasses`.
- **Review of STB-01.2** (Opus 5.5 · high, on the snapshot: 1 blocking, 8 minor, all taken; each
  proved before its fix: `handoff/redgreen-stb01/stb01.2-review-red-run.txt`,
  `stb01.2-review-mutants.before.tsv` (the five mutants the review named survive the step's
  tests), `stb01.2-review-green-run.txt`, `stb01.2-review-mutants.after.tsv`,
  `stb01.2-review-evidence.txt` for the arithmetic):
  - (1, blocking, in the column test as the review of STB-01.1 had left it) τ × the largest
    entry is rounded to a whole number of 2⁻¹⁰⁷⁴ where the ray is of the smallest doubles: in
    those units (6e6, −1) passed where (6e6, −1) itself is refused by 1.67e-7. Now, with a
    tolerance, the scaled entry is compared with τ (`-r > tau`); with none, the entry as given is
    read for its sign. `aRayOfTheSmallestDoublesIsReadAsAnyOther`.
  - (2) every limit could be loosened by 40% to 90% unseen: the next double beyond τ now fails a
    row and a column on either side and is the least fall that counts
    (`theNextDoubleBeyondTheToleranceIsBeyondIt`). (3) the guard is on the size of the terms,
    not on the sum (`aRowIsMeasuredByTheSizeOfItsTermsNotByItsSum`). (4) a NaN sum fails on
    either side (`aSumThatIsNotANumberFailsOnEitherSide`).
  - (5) my own comment was false: the doubles 0.1, 0.2, −0.3 sum to 2.8e-17 over the
    rationals, not 0; the demonstration now uses 1, 2⁻⁶⁰, −1, −2⁻⁶⁰, which cancel exactly.
  - Limits that stay, now stated in the doc comment and demonstrated: (6) at τ = 0 a scaled
    entry that underflows reads as nothing in a row (1e308·y ≤ 0 along (1e300, 1e-30) passes),
    and a column that is refused for such an entry has the excess 0, so **a result of 0 is not
    always the objective's**; (9) the sums assume one stored entry for each position, as
    `fromTriplets` leaves it: a position stored twice counts twice in s_i
    (`aPositionStoredTwiceCountsTwiceInTheSizeOfItsRow`). (7), (8): wording.
  - The review also confirmed: m = 0, n = 0, empty columns; no product can overflow (|r_j| ≤ 1),
    only sums; signed zeros give no excess; τ = +∞ passes rows and columns and refuses on the
    objective.
- For STB-01.3: `rayCheck` allocates two arrays of m doubles per call and walks every nonzero
  once; it is called once per `.unbounded` outcome, so that is no cost. The engine's rays on
  the tied family pass the row tests (`UnboundedClaimTests.theRayOfAnOrdinaryModelHolds` has an
  equality row); the 16 refusals of F1 are the objective's, unchanged.
- **The engine's check (STB-01.3, after its review).** `SimplexEngine.given: CompiledLP?`
  (package) is the problem before scaling, in the space an outcome's values are reported in; in
  a whole solve it is the presolved problem. `Simplex.makeEngine` sets it to `lp.relaxed()`;
  `Simplex.engine(on:given:context:sink:)` (new, package) makes both engines of `solveReduced`.
  **A problem that carries scale factors of its own is not one before scaling and counts as
  none**, in both functions and in the engine (`problemBeforeScaling`): the engine's copy
  composes the factors and its values come back in the space before all of them. An engine made
  by the public initializer has no `given`: tests, and **the crossover engine of
  `InteriorPoint.runCrossover`, which row STB-01.4 now changes**.
  - `problemAsGiven()` (internal): the problem before scaling under the bounds the engine holds
    now, the columns of `applyBoundChanges` and any row of `applyFace` (`modifiedColumns`; the
    true bounds differ from the problem's nowhere else), unscaled exactly; without one, `lp`
    under them, in the engine's space. `resetBoundsToProblem()` puts it back.
  - `unboundedIsVerified(_ outcome:) -> Bool` (package, `mutating` for the hook): `rayCheck` of
    the outcome's ray on `problemAsGiven()` at `config.tolerances.dualFeasibility` (the
    strategy's, not the engine's working `tol`); without a problem before scaling the ray is
    first divided by the column factors (`scalePrimal`). False for an outcome that is not
    `.unbounded` or has no ray, and for a `given` of another shape.
    `faults.rejectedRays = k` makes the next k calls answer false, before anything is read.
    **It reads the ray's half of the certificate alone** (F4, below). Nothing calls it yet:
    STB-01.4 does, in `run`.
  - **Only an `.unbounded` outcome carries a primal ray** (`makeOutcome`, since the review): a
    pass on a face that ended unbounded used to leave its ray in the optimal outcome and in the
    analysis. A `numericalFailure` outcome therefore has none, which is what STB-01.4's check
    asks for.
  - The mathematics (sections H, I and J of `RayCheck.lean`, 14 statements, proved as asked;
    1,532 lines, exit 0): an exact ray is one in both spaces (`exactRay_unscale_iff`; the
    feasible point too, `within_unscale_iff`), which is why the unscaled ray is the right object
    on `given` and the divided one on `lp`. The toleranced rule is not the same in both
    (`h7a_passes_scaled_fails_given`, `h7b_fails_scaled_passes_given`): with x ≥ 0, y free,
    min −y, the direction (−10, 1) is refused as given and passes on a copy whose first column
    is scaled by 2³⁰; (−1e-8, 1) the other way with 2⁻³⁰
    (`theClaimIsCheckedOnTheProblemAsGiven`). A ray of the root's problem need not be one of a
    node's (`i2_ray_of_the_root_not_of_the_node`, `aNodesBoundsArePartOfTheProblem`). A ray
    without a feasible point proves nothing (`j3_the_ray_alone_proves_nothing`).
  - **Three findings on the row as it was worded** ("on `given`, else on `lp`"), each red on
    the row built so (`handoff/redgreen-stb01/stb01.3-as-worded.swift.txt`,
    `stb01.3-red-run.txt`: 5 tests, 11 issues) and green after
    `handoff/amendments/amend_stb01_given.py` (row and one paragraph of §4.1; the
    orchestrator's; put to the owner on 2026-12-05 with `amend_stb01_given_fix1.py`, their
    answer "Not now": both stay as amended until they decide): the unscaled ray read on the
    scaled copy (the true
    ray (1, 1024) of min −x, y = 1024·x broke the row by 0.999); a node's bound changes ignored
    (after x ≤ 5 the root's ray of min −x − y, x − y ≤ 1, −x + y ≤ 2 was verified, where the
    optimum is −12); a `given` of another shape read as the engine's problem.
  - **F1 at the engine** (`findingF1TheEngineDoesNotVerifyItsOwnTrueRays`, under
    `withKnownIssue`; red without it in `stb01.3-red-run-f1-engine.txt`, 8 of 8): on the four
    thin-fall models, both methods, the engine ends `.unbounded` with a true ray, its scaled
    copy accepts that ray (`h7c_true_ray_passes_scaled`) and the check as given refuses it.
    **For STB-01.4:** as §4.1 stands, wiring the check into `run` turns these answers into
    `numericalFailure("an unbounded ray could not be verified")`; the repair of F1 is still the
    owner's ("Not now", 2026-12-05).
  - **F4, a fourth finding on the rule of §4.1** (review finding 3;
    `findingF4AnUnboundedClaimIsVerifiedWithoutItsPoint`, under `withKnownIssue`; red without it
    in `stb01.3-review-red-run-findings.txt`): the certificate is a feasible point and a ray,
    and §4.1 checks the ray. `UnboundedClaimTests.rowsThatCross` (x free, z ≥ 0, min −z, rows
    `1e6·x ≥ 1e6` and `1e6·x ≤ 1e6 − 0.05`) has no feasible point; scaled by the engine's 2⁻²⁰
    the rows are 4.8e-8 apart, inside the primal tolerance. Both methods end `.unbounded` on a
    point that leaves a row of the problem as given by 0.05, the ray is a true one, the claim
    is verified, and `Simplex.solve` answers `.unbounded`, presolve on and off. The public
    answer is as it was before STB-01; the check does not catch it. Not decided: measuring the
    point on `problemAsGiven()` (as `Simplex.unscaledViolation` measures an optimum) changes
    §4.1 and is the owner's. Reported to the owner on 2026-12-05; not decided.
  - **Review of STB-01.3** (Opus 5.5 · high, on the snapshot: 8 findings, 6 taken, 2 open: the
    crossover engine, carried by row STB-01.4, and F4; each shown first:
    `stb01.3-review-red-run.txt`, `stb01.3-review-mutants.before.tsv`,
    `stb01.3-review-green-run.txt`; `handoff/amendments/amend_stb01_given_fix1.py`). It checked
    and found right: the true bounds are written only by the initializer, `setTrueBounds` and
    `resetBoundsToProblem`, so `modifiedColumns` names every column that differs; perturbation
    and the artificial bounds of dual phase 1 touch the working bounds alone; the refactor of
    `Simplex.swift` is field for field what it replaced; `given` shares storage with the
    caller's problem; the family of 20 is unbounded by construction.
  - **Open, older than the step, found beside the review** (`ScaledInputTests`, under
    `withKnownIssue`): `Simplex.solve` on a problem that arrives scaled, with the presolve off
    (only then: a presolve that runs hands on a problem without factors, also when it removes
    nothing; closing review of the group, finding 2), reports the point in the space before the first scaling and reads
    the objective on the problem that arrived: 192.9375 where the optimum is 36; with the
    presolve on, 36 at the scaled point. Not repaired (outside the row); the unbounded check is
    right on that path all the same, on the engine's copy.
  - **For STB-01.4 and 01.5, the tests' tools** (`UnboundedClaimTests`): `family`, the 20
    generated unbounded models (the oracle-1 mix, seed 1301, up to 30 rows and 61 columns),
    each with a feasible point and, by construction, the exact ray e_last
    (`theFamilyIsUnboundedByConstruction`); on all 20, both methods, the engine ends
    `.unbounded` and its ray is verified. `isARayUpToRounding` judges an engine's ray (1e-12 of
    its largest entry): **`isATrueRay` allows no rounding and calls about half of the family's
    rays false**, their zeros come out as 1e-16; keep it for the two-column models.
    `run(_:_:from:)` and `engineAlone(on:_:)` are the helpers. `SimplexEngine` is not copyable:
    call its mutating check outside `#expect` and assert the `Bool`.
  - **Mutation run** on the final code (`stb01.3-mutants.py`, `.tsv`): 50 mutants, 48 killed.
    **S7 and S8 survive and are STB-01.4's to kill** (its row says so): `solveReduced` handing
    an engine its scaled copy as `given`. Since such a `given` counts as none, the mutants
    differ from the code only where the tolerance decides: as §4.1 stands, the thin-fall models
    through `Simplex.solve` tell them apart (refused as given, accepted on the scaled copy).
    The fixes of the review were made after the step's snapshot: the diff of STB-01.4 holds
    them.
- **The retry (STB-01.4, after its review).** `SimplexEngine.run` checks every "unbounded" it is
  about to return, whichever pass made it, in one loop with the older handling of an unproved
  "infeasible": each claim gets one more pass, and the loop turns three times at most. The check
  is `unboundedIsVerified` of an outcome built by `makeOutcome`, which changes nothing. A ray
  that fails → `repeatUnbounded(method:cutoff:cap:gate:)`: `restoreTrueData()`, the safeguards'
  counters afresh, `tol.pivot` × `unverifiedRayPivotFactor` (10) for that pass alone (`defer` puts
  it back however the pass ends), a warning that names the method and the tolerance,
  `refactorize()`, `drive(method:)` under the run's cutoff, cap and gate. A second failed ray →
  outcome `numericalFailure(Simplex.unverifiedRay)` ("an unbounded ray could not be verified"),
  no ray, `primalFeasible` false, `hasPrimalPoint` false. The method that repeats is the one
  whose pass made the claim: the run's, or the other one after a second opinion.
  - **The mathematics first** (sections K and L of `verification/lean/RayCheck.lean`, 18
    statements, all proved as asked, none restated; 2,584 lines, exit 0, the three allowed
    axioms): the four models of the step's second check in both spaces (`k1a` to `k4c`), a copy
    with factors of 1 is the problem itself (`k5_unit_factors`), an empty column that improves
    forever makes a feasible problem unbounded (`unbounded_of_empty_falling_column`,
    `…_rising_column`, and the test's instance `l2a` to `l2c`).
  - **Two wrong answers of the code before the step are gone**, each red before
    (`handoff/redgreen-stb01/stb01.4-red-run.txt`, `stb01.4-red-run-callers-before.txt`). On
    `UnboundedClaimTests.k2` (min −y, x + y/1000 + 2⁴⁰·w = 1, y ≥ −5: optimum −1000) with one
    equilibration pass the engine's copy hides the fall of x and the engine claims "unbounded"
    along (0, 1, 0): `Simplex` (both methods), `BranchAndBound` (both simplex engines) and
    `InteriorPoint` answered `.unbounded`, 5 of 5; now the claim is withdrawn. With the default
    scaling the answer is −1000, before and after. The crossover on a copy scaled by 2⁴⁴ claimed
    "unbounded" along (−10, 1) for a problem whose optimum is −2⁴³; withdrawn as well.
  - **The crossover's engine** is made by `Simplex.engine(on:given:context:sink:)` with the
    presolved problem (`InteriorPoint.runCrossover`); a problem that arrived scaled counts as
    none there too. `InteriorPoint.runCrossover` takes the scaled copy as a parameter, so a test
    can choose its factors (`CrossoverUnboundedClaimTests`, in the interior point's tests; the
    filter `UnboundedClaimTests` runs both suites).
  - **A finding on the wording of §4.1**, amended (`handoff/amendments/amend_stb01_retry.py`):
    "with `Tolerances.refined` (pivot tolerance × 10)" cannot be done with that function, which
    only lowers, nor through `consistent`, which keeps the pivot tolerance at or below the
    feasibility tolerances (`tolerancesRefinedCannotRaiseThePivotTolerance`). The pass sets
    `tol.pivot` beside both. **On a healthy model the raised tolerance changes nothing**: the
    second pass starts on a fresh factorization of the same basis, finds the same column
    unblocked and makes the claim again without a pivot
    (`theRetryStartsWhereTheClaimWasMadeWithTheSameMethod`); a larger tolerance can only pass
    over more entries. It can matter where the second pass pivots (a claim made on perturbed
    bounds: `aClaimMadeOnPerturbedBoundsIsRepeatedToo`, 40 of 40 runs still end `.unbounded`).
  - **Mutant S8 of STB-01.3 is equivalent** (the second engine of `solveReduced` handed its own
    copy): that copy is made with no scaling, has factors of 1, counts as none, and the check on
    it is the check on the problem (`aCopyWithFactorsOfOneIsTheProblemItself`). S7, the
    crossover's mutants and "the original problem as given" (S10, C3: another shape wherever
    presolve removes something, so every claim would be withdrawn) are killed.
  - **F1's cost, measured** (the owner was told before the step was built; the repair of F1 is
    theirs, "Not now" on 2026-12-05). On the four thin-fall models every public answer was right
    before the step and is a numerical failure after it, 48 of 48: `Simplex` 16 (both methods,
    presolve on and off), `InteriorPoint` with crossover 8, `BranchAndBound` 24 (three node
    engines, with and without an integer column: `.unbounded` or `.infeasibleOrUnbounded`
    before). Known issues in `UnboundedClaimTests`, `CrossoverUnboundedClaimTests` and
    `UnverifiedRootClaimTests`; without their wrappers: `stb01.4-red-run-f1.txt` (48 issues),
    `stb01.4-red-run-callers.txt` (8 and 24). No other test of the suite changed its answer.
  - **A withdrawn claim leaves presolve's own proof** (review finding 2, a regression of the
    step as first built, red in `stb01.4-review-red-run.txt`): where presolve removed an empty
    column that improves forever, `Simplex.postsolved` answers `.unbounded` along it also for a
    run that ended as `Simplex.unverifiedRay`, with the vertex the run ended on as the point,
    and a warning. Any other numerical failure stays the answer. This gives back the right
    answer on a thin-fall model that has such a column, F1 notwithstanding.
  - **Two hooks** (`SimplexFaultInjection`): `unboundedReadAsInfeasible = k` reads the next k
    "unbounded" passes as an "infeasible" with no ray, which is the only way a test reaches an
    "unbounded" after a second opinion (`anUnboundedThatFollowsASecondOpinionIsCheckedToo`);
    `stopInsideUnboundedRetry` raises a cancellation at the start of the second pass
    (`aSecondPassThatIsStoppedLeavesTheTolerancesAsTheyWere`).
  - **A finding at `BranchAndBound`, older than the step and now reached by a new cause**
    (`UnverifiedRootClaimTests.findingTheReasonOfTheRootsFailureIsLost`, under
    `withKnownIssue`): a root LP that ends as any numerical failure is answered
    `numericalFailure("the root LP did not finish within its iteration limit")`, with no
    warning; the root's own status has the reason. Not repaired: `Sources/ZTronLPBranchAndBound`
    is not this group's, and UNB-01 rewrites that place.
  - **Review of STB-01.4** (Opus 5.5 · high, on the snapshot: no blocking defect, 6 findings, 5
    taken, 1 open; each shown first: `stb01.4-review-mutants.before.tsv`, the seven mutants it
    named survive the step's tests; `stb01.4-review-red-run.txt`; then
    `stb01.4-review-green-run.txt`, `stb01.4-review-full-suite.txt`;
    `handoff/amendments/amend_stb01_retry_fix1.py`). Open (finding 3a): no test sees the raised
    pivot tolerance act on a pass; it is read from the warning, which is written from the
    engine's own tolerance after it is raised (mutant T1 survives). It checked and found right:
    an "unbounded" leaves `run` only through the loop; the loop ends; the "infeasible" branch
    makes the same certificate checks, warning and throw as before; `makeOutcome` in the middle
    of a run is safe; `engine(on:given:context:sink:)` sets every resource the crossover's old
    lines set; `nodeResult` maps the failure to `.limit`. The fixes were made after the step's
    snapshot.
  - **For STB-01.5**: its caller test on "the unbounded family" (`UnboundedClaimTests.family`,
    20 models) holds today for both methods at the engine (`aTrueRayIsVerified`,
    `anUnverifiedRayIsRetriedOnce`); the thin-fall models must stay out of it or under their
    known issue. A node LP that ends in the new failure: `nodeResult` already gives `.limit`.
    **For STB-02.3**: the second engine's "unbounded" is already checked inside its `run`; a
    `certified` flag for it can read the outcome's status. **For UNB-01**: the root's reason
    (above), and F1's 24 answers at the search.
- **The callers (STB-01.5, after the group's closing review).** Tests, and no engine code. The
  one new file under `Sources/` is the test support's `UnboundedFamily.swift`
  (`InstanceGenerator.unbounded(from:)`, `unboundedSuite(count:seed:maxSize:)`): the
  construction of `UnboundedClaimTests.family`, moved there so that every caller of the engine
  is tested on the same 20 models (`unboundedSuite(count: 20, seed: 1301, maxSize: (30, 60))`;
  compared model by model with the old construction before the old one was removed: equal).
  One comment in `Simplex.swift` was corrected (below).
  - **The mathematics first** (section M of `verification/lean/RayCheck.lean`, written by an
    Opus 5.5 · high agent in three rounds, each compiled by it and again by the orchestrator
    before any test that rests on it: 35 statements, all proved as asked, none refuted or
    restated, 62 theorems with their helpers; 3,704 lines, exit 0 in about 5 s, the three allowed axioms; the 2,470 lines of
    sections A to L unchanged):
    - an exact ray of what presolve leaves, with 0 in every removed column, is an exact ray of
      the problem as given (`exactRay_of_reduced`): a column bound of the problem as given is
      still there or its column is removed, and a row side is still there or the bounds that
      are left imply it for directions (`ImpliedLower`, `ImpliedUpper`,
      `dot_nonneg_of_implied_lower`, `dot_nonpos_of_implied_upper`). One lemma for each rule:
      `implied_of_empty_row`, `impliedLower_of_singleton_row`, `impliedUpper_of_singleton_row`,
      `impliedLower_of_finite_least_activity`, `impliedUpper_of_finite_greatest_activity` (P2),
      `implied_of_removed_columns` (what is left of a forcing row);
    - a forcing row carries no ray (`forcing_upper_no_ray`, `forcing_lower_no_ray`): no exact
      ray moves a column of it, whatever the distance between the row's bound and its least
      activity, so fixing the columns loses none;
    - **the toleranced rule does not carry over** (`m5e_toleranced_rule_does_not_carry_over`;
      for any coefficients `m7a_optimum` to `m7d_not_a_ray`, `m7g_reduced_optimum`; instances
      `m7e`, `m7f`, `m7h_instance_below_the_floor`): min −x with x, y ≥ 0, `K·y ≥ 0` and
      `ε·x + y = 1` has the optimum −1/ε; the direction (1, −ε) passes on what presolve leaves
      wherever ε ≤ τ and is refused on the problem as given, by the removed row, wherever
      K·ε > τ;
    - the family is unbounded by construction (`unbounded_of_appended_column`,
      `familyEntry_fits`), which until now was an assertion of a doc comment and a test of each
      model;
    - the models of the closing review: a problem with no feasible point, a point 1.5e-6
      outside it and a ray the rule passes (`m10a` to `m10d`); an empty column whose fall is
      within τ, an exact ray the rule refuses (`thin_empty_column_is_refused`,
      `m11_thin_empty_column`); a four-column model that is unbounded with a ray the rule
      passes (`m12_unbounded_and_verified`).
  - **Confirmed, green: a true claim stands at every caller.** On the 20 models:
    `Simplex.solve` 80 of 80 `.unbounded` (both methods, presolve on and off), each with a ray
    that passes `rayCheck` on the problem as given and is a ray up to rounding, a point within
    1e-7 of that problem's bounds and rows, and no objective, bound or dual ray
    (`publicUnboundedAnswersCarryACheckedRay`, the row's check), and the same 80 of 80 with
    `perturbation: .always` (`withAPerturbationTheFamilysAnswersKeepTheirPoint`);
    `InteriorPoint.solve` 40 of 40 (`theInteriorPointAnswersTheUnboundedFamily`: the
    crossover's ray passes in 39; in one, presolve leaves nothing and no simplex runs, and
    **`InteriorPointAnalysis` has no ray of its own**); `BranchAndBound` 60 of 60 with its
    three node engines, the simplex engines' root ray passing as given, and
    `.infeasibleOrUnbounded` 60 of 60 with the appended column integer
    (`aTrueClaimOfTheRootStands`). Presolve changes 4 of the 20 models (0, 3, 7, 14) and
    leaves nothing of model 3, where the answer's ray is presolve's own
    (`presolveChangesSomeOfTheFamily`, which asks only that both kinds are there). Nine
    models, one or two for each rule of presolve (fixed column, also as the first column;
    singleton row, also one that makes the bound; empty row; empty column; redundant row;
    redundant side; forcing row): the rule fires, the exact ray restricted and put back is
    itself, the answer is `.unbounded` with a true ray of the model as given, removed columns
    do not move (`aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven`,
    `aForcingRowCarriesNoRay`).
  - **A node LP that withdraws its claim is `.limit`** (`UnverifiedNodeClaimTests`, in the
    tests of branch and bound; nothing in `Sources/ZTronLPBranchAndBound` changed): for both
    simplex methods and the interior point's node engine, a root LP and a node LP whose ray is
    rejected once are still `.unbounded` and, rejected twice, `.limit` with the outcome's basis
    and iterations; the next node on the same worker is solved; a probe of such a child gives
    no bound (the interior point's probes too). Through the tree
    (`aNodeLPThatKeepsWithdrawingItsClaimEndsTheSearchAsAFailure`, with `ClaimingNodes`, a
    node engine whose node LPs are those of an unbounded problem): three attempts (rule L5),
    then the search ends as a numerical failure and calls nothing proven.
  - **F5, a fifth finding on §4.1, found by this step**
    (`findingF5APublicRayIsNotCheckedOnTheProblemAsGiven`, under `withKnownIssue`; red without
    it in `handoff/redgreen-stb01/stb01.5-red-run-findings.txt`): the engine checks its ray on
    what presolve leaves, and the ray the caller receives, put back, is not checked on the
    problem as given. On `UnboundedClaimTests.behindASingletonRow(5e-13, 1e8)` (optimum −2e12)
    with **scaling off** and presolve on, both methods answer `.unbounded` with the ray
    (1, −5e-13), which `rayCheck` refuses on the problem as given by 5e-5; with presolve off the
    engine holds the row and finds the optimum, and with the default scaling it finds it either
    way. The answer was `.unbounded` before the group too; the check does not catch it. The
    rule itself, with no engine: `theRuleDoesNotCarryOverFromWhatPresolveLeaves` (green, P6 of
    section M5). Not decided: checking the returned ray on the problem as given, and what to do
    when it fails (the option that refuses no healthy answer: solve again without presolve, as
    is done when presolve says "infeasible"; on the 20 models all 80 returned rays pass as
    given, so nothing there would change), is a change of §4.1 and the owner's. Put to the
    owner on 2026-12-05 with that recommendation; their answer: "Not now". Nothing of it is
    built, and F5 stays with F1 to F4. §4.1 says what is built
    (`handoff/amendments/amend_stb01_callers.py`, text only).
  - **F2 and F3 at the engine** (`findingF2AToleratedCrossingIsAnEnginesOwnClaim`, under
    `withKnownIssue`, 4 issues in the same red run): until this step they were shown on
    directions handed to `rayCheck`. min −x with x, y ≥ 0 and `5e-13·x + y = 1` (optimum
    −2e12), scaling off: the entry is below the floor of 1e-12 under which the primal ratio
    test reads no entry (`max(pivot·‖α‖∞, 1e-12)`), the engine claims "unbounded" along
    (1, −5e-13), the check passes it, the answer is `.unbounded`, presolve on and off. With
    the default scaling the answer is the optimum. **The retry of §4.1 cannot act here**: ten
    times the pivot tolerance does not move that floor.
  - **Open, older than the group, found beside the step** (`UnenterableColumnTests`, under
    `withKnownIssue`; the same 8 issues on the tree before the group:
    `stb01.5-red-run-before-the-group.txt`): on the same model with ε between 1e-12 and 1e-11
    and scaling off, the pivot step of the primal loop refuses the only pivot (`|α_r| < 1e-11`
    makes the entering column taboo), no other candidate is left, and after three resets the
    loop returns "optimal": the answer is `.optimal` with the objective 0 at (0, 1), no
    warning, where the optimum is −2e11 (ε = 5e-12) or −5e11 (ε = 2e-12); the reduced cost of
    x there is −1. Both methods, presolve on and off. Not repaired: it is an "optimal" claim
    (§4.2, §4.3: STB-02, STB-03), in `SimplexEngine+Primal.swift`, which no step of the group
    touches; `Simplex.unscaledViolation` is not asked with scaling off.
  - **The closing review of the group** (a fresh Fable 5.2 · xhigh agent, read-only, on
    snapshot copies of `refs/steps/STB-01.5`: 9 findings, nothing confirmed by a run of its
    own). Each was run before anything was written; a finding that reproduced has a red test,
    one that did not a green one. 5 taken (2, 6, 7, 8, 9), 4 open with their tests (1, 3, 4, 5:
    older than the group or the owner's to decide):
    - (1, open, **confirmed**: F4 by another way, with the default scaling) a claim made on
      perturbed bounds. The primal method relaxes the bounds of its basic variables by up to
      1e-6·(1 + |bound|) when the strategy asks for a perturbation (or after a stall); a claim
      of "unbounded" leaves the run without the clean-up an "optimal" gets, and the run's end
      puts the true bounds back and calls the point feasible. On
      `UnboundedClaimTests.rowsThatCrossByLittle` (x free, z ≥ 0, min −z, rows x ≥ 1 and
      x ≤ 1 − 1.5e-6: no feasible point) the answer with `perturbation: .always` is
      `.unbounded` at (1, 0), 1.5e-6 outside a row, both methods, presolve on and off; with
      `.off` and `.onStall` it is `.infeasible`
      (`findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint`, 4 issues). §4.1's "from a
      primal feasible vertex" was false of such a run and now says what holds
      (`amend_stb01_callers_fix1.py`). Not repaired: with F4.
    - (2, taken) a statement in a comment of `Simplex.swift`, in a test comment and in this
      file was false: a problem that arrives scaled reaches the engine with its factors only
      with the presolve **off** (or where presolve finds it infeasible). A presolve that runs
      hands on a problem without factors also when it removes nothing
      (`aPresolveThatRunsHandsOnAProblemWithoutFactors`), and then the problem that arrived is
      the problem. So the defect of `ScaledInputTests` is the presolve-off path alone, and it
      has a second face: there the ray of an "unbounded" answer is of the space before the
      first scaling and none of the problem the caller handed in
      (`findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace`, under `withKnownIssue`).
    - (3, open, **not reproduced**) where its iterations converged and its point violates
      nothing, `InteriorPoint` returns the interior point as `.optimal` also beside an
      "unbounded" of its crossover, which now comes with a checked ray. On the model the review
      proposed and eleven more the iterations do not converge, the simplex decides, and the
      answer is `.unbounded` (`onTheReviewsModelTheInteriorPointAnswersUnbounded`, green); no
      model was found that reaches that place with a true claim. §4.1 now says what is built;
      which of the two should win is a question for the owner.
    - (4, open, confirmed; older than the group) at a node the tree treats a claim with a
      checked ray worse than a withdrawn one: a node LP that ends `.unbounded` beside an
      optimal root is dropped with a warning and the search goes on to an answer it calls
      proven (since 2026-12-08, finding 4 of the closing review of STB-03, the answer is
      `.feasible(stoppedBy: .searchExhausted)` without a bound: no longer called proven; the
      node is still dropped). With `ClaimingNodes` on `min −x − 0.1·y, 2x + y ≤ 1` (optimum −0.1) the search
      answers `.optimal` with the objective 0
      (`findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`); and the reason of a node
      LP's failure is lost as the root's is ("a node LP hit its iteration limit three times":
      the known issue inside `aNodeLPThatKeepsWithdrawingItsClaimEndsTheSearchAsAFailure`).
      Not repaired: `Sources/ZTronLPBranchAndBound` is not this group's; for UNB-01.
    - (5, open, confirmed, with the default settings) F1 at presolve's own proof. On
      `min −1e-9·z`, z ≥ 0 in no row, alone or beside a feasible rest, presolve answers
      `.unbounded` along z, which is right, and its exact ray fails `rayCheck` (excess 0: the
      objective test asks for a fall beyond τ): a public "unbounded" whose ray does not pass,
      since presolve's proof does not go through the check. Without presolve the engine prices
      the column out (its reduced cost is within the dual tolerance) and answers `.optimal`
      with the objective 0: two statuses for one problem
      (`findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees`, 8 issues). So "since
      STB-01.4 such an answer is the numerical failure" (F1) holds of the engine's claims and
      not of presolve's, and the principle "no engine returns `unbounded` … that has not
      passed its check on the problem as given" (§3) has three exceptions: presolve's own
      proofs, the interior point's answers on them (no ray at all), and F5.
    - (6, taken) the instances of F5 and of F2 sat on the ratio test's floor itself (1e-12,
      a strict comparison) and their comments named the pivot tolerance: they are at 5e-13
      now and say "the floor"; `UnenterableColumnTests` is off its two thresholds as well.
    - (7, taken but for one part) test gaps: `isATrueRay` had no length guard (a mutant
      crashed the test process instead of failing a test); the mutant "a ray's entries are not
      put back in their own columns" (P2) survived every test, the removed columns of every
      model being its last ones (`stb01.5-mutants.before.tsv`; killed now by the model whose
      fixed column comes first); the interior point's probes had no test; the mutation list
      had no mutant of the interior point, the search or the tree (I1, I2, B1, B2, T1 added);
      the tests' own measures accepted a point or a ray that is no number
      (`theTestsOwnMeasuresRefuseWhatIsNoNumber`). The part that stays: deleting
      `restoreTrueData()` in `repeatUnbounded` fails no test; it is mutant P7 of STB-01.4's
      own list, recorded there with its reason (the only strategy that perturbs before a
      stall perturbs the second pass again).
    - (8, taken) doc comments that said more than their assertions (`UnverifiedNodeClaimTests`:
      "the pivots of both passes", "the worker is whole"; `aForcingRowCarriesNoRay`); no model
      had a singleton row that makes the bound a ray is then judged by (added).
    - (9, taken) Lean and evidence: the one-row model cited a theorem of the two-row one
      (`m7g_reduced_optimum` added and cited); no lemma for rule P2 (added); a docstring of
      `m7a_optimum` said more than its statement (corrected, the statement unchanged); "about
      1 s" for the Lean check (about 5 s now); the recorded runs were made before a comment
      was edited (all re-recorded on the final tree).
    - It checked and found right: `rayCheck` against §4.1 line by line (its own port
      reproduces the pinned numbers); every `.unbounded` of `run` comes from the primal method
      with a fresh ray, the loop turns three times at most, `tol` is put back on every exit;
      `given` at all six engine constructions; the scale conventions of `applyBoundChanges`,
      `applyFace`, `problemAsGiven` and `Scaler.apply`; the search's bounds-only presolve keeps
      every row, so there is no F5 at the search; `nodeResult` and `simplexProbe`; the
      CP-SAT relaxation's `case .unbounded, .numericalFailure: relaxationFailed()` (with
      finite domains every column is boxed, so an "unbounded" there is now always withdrawn);
      each known-issue wrapper asserts the property its message states.
  - **The claim the group was written for is withdrawn** (measured at the close, not a test of
    the suite: `handoff/redgreen-stb01/stb01.5-supportcase35.txt`). `supportcase35`
    (6,334 × 12,941; optimum −76,800), dual simplex: the first sweep's `unbounded ✗` comes
    from the unscaled second engine of `solveReduced`. On the working tree its ray fails the
    check, the claim is repeated once and withdrawn:
    `numericalFailure("an unbounded ray could not be verified")` after 5,304 iterations, in a
    debug build (a scratch test on the extracted file) and in a release build (the panel
    runner, 14.3 s, label `stb01-close`). **`run-panel.py` does not rebuild its runner**: the
    binary found was of Dec 3, before the group, and still answered `unbounded ✗`; it was
    rebuilt for this measurement (`swift build -c release --package-path Scripts/miplib`).
    The optimum itself is STB-02's (the first answer is kept) and its test STB-08.2's
    (`supportcase35IsBounded`).
  - **Mutation run** on the final code and tests, in a clone (`stb01.5-mutants.py`, `.tsv`): 16
    mutants of the places where a caller reads a claim or its withdrawal (`nodeResult`, the
    probe, the ray and the point of `Simplex`'s answer, the postsolve of a ray, the interior
    point's two "unbounded" answers, the root and the node of the search), 16 killed, 7 of
    them by this step's tests alone (N3, N4: a probe that calls the child infeasible; S12:
    presolve's own ray the other way; S14, S15: an unbounded answer without its point; P2;
    I1: presolve's own answer at the interior point). Before the review 11 mutants, P2
    surviving (`stb01.5-mutants.before.tsv`).
  - **The suite at the close of the group** (`stb01.5-full-suite.txt`): 1,200 tests, 0
    failures, 3 skipped (the slow MIPLIB ones), 128 known issues (96 at the end of STB-01.4,
    and the 32 of this step's and its review's eight finding tests); build with warnings as
    errors, `Scripts/lint.sh` and the spec lint exit 0; the row's two filters: 136 and 143
    tests (`stb01.5-row-filters.txt`).
  - **For STB-02.3**: "`certified` from `rayCheck`" inherits F2, F3 and F5: a second engine,
    which runs without scaling, is where a false ray passes (the floor of 1e-12 of the ratio
    test; a crossing within τ). On `supportcase35` its ray does fail. **For STB-08.2**: rebuild
    the panel runner before any panel run. **For UNB-01**: the root's and the node's lost
    reasons, the node that is dropped on a claim, F1's answers at the search, and presolve's
    own thin ray (review finding 5), which UNB-01.3 will meet.

## `Simplex.resolved` and the limit (STB-02.1) — for STB-02.2, STB-02.3, STB-02.4, DEF-01.4
- **Nothing calls any of this yet**: `solveReduced` still returns whatever its second run
  concludes, and no answer of the solver changes in this step. Done on 2026-12-06 by Fable 5.2
  as the row names, at the owner's request ("From Specification-v0.2, implement STB-02.1"), in
  two parts: the table as §4.2 first had it, then, on the owner's answer to the step's report,
  the limit. The row asks for no review.
- **The owner's decision (2026-12-06).** The first part showed that §4.2 returned a kept answer
  as `.optimal` whatever its violation (`mixedRowLP(k: 20)`: `.optimal`, −10, where the optimum
  is −11). Asked whether that should stay, the owner answered: **"no, limit it, but document
  this choice as potentially problematic"**. The limit, its number and its form are the
  orchestrator's (what had been recommended with the question: a small multiple of the
  tolerances, the number from a measurement on `supportcase35`).
- **What is built** (`Simplex.swift`, `Simplex+UnscaledCheck.swift`; all package):
  - `Simplex.nearMissFactor = 10` and `Simplex.isNear(_:on:tolerances:) -> Bool`: an optimal
    answer is near when `unscaledViolation` finds nothing at 10 times the two feasibility
    tolerances. It is the same measure asked again, so the allowance stays relative
    (tolerance × max(1, the size of the terms)). A clean answer is near; one with a value that
    is not finite is not; an outcome whose arrays do not fit the problem is not measured, as in
    `unscaledViolation`, and counts as near.
  - `Simplex.resolved(first:firstViolation:firstIsNear:second:secondViolation:secondIsNear:certified:)
    -> (outcome:, warning:)`, pure: the table of §4.2. With a near first answer it is the table
    from before the limit. With a first answer that is not near: a clean optimum or a certified
    claim is taken as before; an optimal second answer with a violation is taken if it is near
    (warning naming its violation and the first's), else the solve is
    `numericalFailure(Simplex.noAnswerHolds)`; a limit or a failure of the second run is
    returned as it ended, with a warning naming what the first answer missed by; an unverified
    claim is `numericalFailure(Simplex.uncertifiedInfeasibility)` or `(Simplex.unverifiedRay)`,
    the engine's own reasons, so that `postsolved` and the tree read it as they read the
    engine's withdrawal.
  - It reads `second.status`; `secondViolation` and `secondIsNear` only beside an optimal
    `second`; `certified` only beside a claim. A limit is `.iterationLimit`, `.stopped(_)` or
    `.cutoff`. That `first` is optimal is the caller's word.
  - Whatever comes back carries the sums of `iterations`, `phase1Iterations` and
    `refactorizations` and the warnings of both engines, the first run's first. A failure made
    by the table is the second run's outcome with nothing claimed, as `SimplexEngine.conclude`
    reports a failure: not primal feasible, not dual feasible, no bound, no ray.
- **The mathematics first** (owner's rule): `verification/lean/UnscaledResolve.lean`, written by
  an Opus 5.5 · high agent in two rounds and compiled by it and again by the orchestrator before
  any test or code of the limit (581 lines, exit 0, core Lean, no Mathlib; axioms `propext`,
  `Classical.choice`, `Quot.sound`; 22 statements asked, all proved as stated, none refuted or
  restated). A: near at τ is clean at 10·τ (`a3_near_iff_clean_scaled`), which is how `isNear`
  is built; a clean answer is near. B: the table, with a near first answer the old one
  (`b1_…`), no answer returned as optimal beyond the limit (`b2_…`), a first answer beyond it
  never returned (`b3_…`), healthy second runs untouched (`b4_…`), a claim only with its
  certificate (`b5_…`). C: the one-row model N(a, c, R, U), `mixedRowLP` with a row bound R:
  the optimum is −10 − c·(R − 10a) and (10, 0) is c·(R − 10a) above it (`c9_N_optimum`); a miss
  of 5 tolerances with a gap above any bound (`c10_gap_unbounded`); a miss beyond the limit
  with a gap below any bound (`c11_far_miss_small_gap`). The agent's notes: C3's "not clean,
  near" needs the weight 1, so ε ≤ 1 (`c3_near_miss_measured` adds 2τ ≤ 1); the measurements of
  C8 to C11 list the two reduced-cost signs only, the bounds and the row holding exactly at
  (10, 0). The first part of the step had no Lean file (a case split and three integer sums).
- **The measurements** (`handoff/redgreen-stb02/`, debug build, both methods agree):
  - `stb02.1-supportcase35-miss.txt`: the first run as `solveReduced` makes it (relaxation,
    presolved to 5,182 × 12,940, geometric scaling, dual) ends `.optimal`, −76,799.99999999994,
    in 5,303 iterations; `unscaledViolation` (primal 0, dual 2.384186e-07, which is 2⁻²²); the
    answer holds from **2.384 times the tolerances** on. The limit of 10 leaves a factor 4.2.
  - `stb02.1-limit-measurements.txt`: `min −x0 − c·x1`, `1e-20·x0 + x1 ≤ R`, `0 ≤ x0 ≤ 10`,
    `0 ≤ x1 ≤ U`. The scaled run always ends `.optimal` at (10, 0), −10, with (primal 0,
    dual c). c = 5e-7 and 9e-7 are near, 1.5e-6, 1e-5, 1e-4 and 1 are not. The run without
    scaling reaches the optimum clean in 1 iteration; with `faults.failingResidualChecks = 3`
    it ends `numericalFailure("the basis residual check failed three times in a row")` (with 1
    it still ends clean). The public solve answers the optimum with one warning in every case.
- **The limit is a choice, potentially a problematic one, and is written down as one**:
  `nearMissFactor`'s doc comment, §4.2 (a paragraph and a table of four models), §4.9, and
  §13.17 item 12 (the question for the owner: keep the limit, change the number, or replace it
  by a bound on the distance from the optimum, which is neither stated nor proved for the
  general problem). Both ways, each a green demonstration test in `KeptAnswerTests`, both
  methods, after a failed second run:
  - **kept, and far from the optimum** (`theLimitKeepsAnAnswerFarFromTheOptimum`): c = 5e-7,
    R = 1e9: 5 tolerances out, `.optimal`, −10, where the optimum is −510. The limit is on the
    violation; the distance is the violation times how far the column can still move.
  - **refused, and as good as the optimum** (`theLimitRefusesAnAnswerCloseToTheOptimum`):
    c = 1e-5, R = 1e-3: 100 tolerances out and 1e-8 above the optimum; the answer is the second
    run's failure. This is what the owner's rule of 2026-12-03 warns of. It costs only where
    the second run stops or fails: a healthy one is taken whatever the first answer missed by
    (`aHealthySecondRunIsTaken`).
- **Red before green, twice** (`handoff/redgreen-stb02/`).
  - The table: tests first, against a stand-in that chooses as `solveReduced` does today
    (`stb02.1-stand-in.swift.txt`): red on the 8 lines that keep the first answer, green on the
    3 that take the second, 25 issues (`stb02.1-red-run.txt`); green on the table as first
    built (`stb02.1-green-run.txt`); 29 mutants, 29 killed (`stb02.1-mutants.py`, `.tsv`).
  - The limit: the tests rewritten first, against stand-ins with no limit (the table as first
    built with the two flags not read, `isNear` answering true:
    `stb02.1-limit-stand-ins.swift.txt`): 14 tests, 91 issues, red wherever the first answer
    is beyond the limit, green where it is near and for the demonstration of a kept answer far
    from the optimum (`stb02.1-limit-red-run.txt`). On the code as built: 14 tests in 3 suites
    (`UnscaledResolveTests` 5, `NearMissTests` 5, `KeptAnswerTests` 4; the table is 24 cases),
    0 issues (`stb02.1-limit-green-run.txt`).
  - **Mutation run on the final code**, in two clones (`stb02.1-limit-mutants.py`, `.tsv`): 54
    mutants, one place each: 15 of which answer comes back, 6 of what a failure made by the
    table still claims, 6 of the counters and the engines' warnings, 19 of what the warnings
    say, 8 of the limit itself (the factor at 1, 9, 11 and 100; a tolerance that is not
    relaxed; the measure at the tolerances themselves; the answer read the wrong way round).
    54 killed, 41 of them by `theTableOfOutcomes`, the row's check. A limit of 9 was first
    killed by the test of the constant alone: two lines were added to
    `aReducedCostWithinTenAllowancesIsNear` (9.5 allowances are near, 10.5 are not), and it
    and a limit of 11 were run again.
  - The simplex target on the final tree: 150 tests in 31 suites, 0 failures, 84 known issues
    as before the step (`stb02.1-limit-simplex-target.txt`; 136 tests at the close of STB-01).
    The full suite was not run: nothing calls the new functions.
- **Amendments, the orchestrator's** (spec lint exit 0 after each):
  `handoff/amendments/amend_stb02_resolved.py` (the first part: the function needs the first
  answer's violation to name "the violation that remains"; `Simplex.UnscaledViolation` becomes
  `package`; the group's files) and `amend_stb02_limit.py` (the limit: §4.2, §4.9, §13.17 item
  12, rows STB-02.1 and STB-02.3, the note of DEF-01).
- **For STB-02.2**: `secondRun(first:on:…)` holds `first` and the problem before scaling, so
  the first violation and `isNear` are two calls of the measure (O(nonzeros) each), or the
  caller's values handed in. The block of `solveReduced` sums the counters and joins the
  warnings itself today; `resolved` does both: do not do it twice.
- **For STB-02.3**: its row is amended. The check that could not hold ("on `mixedRowLP` the
  answer is `.optimal`, its objective the optimum to 1e-6", where the kept answer is 1 above
  the optimum) now names two models, both measured here at the engines
  (`aFailedSecondRunKeepsANearMissAndNotAFarOne`): `mixedRowLP(k: 20, c1: 5e-7)` is kept
  (5 tolerances, 5e-7 above the optimum), `mixedRowLP(k: 20)` is not (the second run's
  failure). The public path was only measured healthy (the optimum, one warning); the hook has
  to reach the second engine first (STB-02.2). `secondIsNear` is `isNear` of an optimal second
  outcome with a violation. The second engine already withdraws an "unbounded" whose ray fails
  twice and an "infeasible" without a proof: those arrive as a numerical failure, row 2, with
  that reason in the warning; row 4 is reached only where `secondRun`'s own check on the
  problem before scaling disagrees with the engine's. An `.infeasible` outcome with no dual ray
  is a crossed bound (`CompiledLP.firstCrossedBound`): what `certified` is for it has to be
  said there. See also "For STB-02.3" in the section on `rayCheck` (F2, F3, F5).
- **For STB-02.4**: "nothing changes when the second run ends clean" holds by construction
  (`b4_healthy_untouched`, `aHealthySecondRunIsTaken`).
- **For STB-08.2** (`supportcase35IsBounded`): the first answer is near (2.384, measured). At
  the close of STB-01 its second run ended in the engine's withdrawn "unbounded", a numerical
  failure; by the table that keeps the first answer, `.optimal`, −76,800, with the warning.
  Expected, not run: nothing calls the table yet.
- **For DEF-01.4**: the labels are
  `first:firstViolation:firstIsNear:second:secondViolation:secondIsNear:certified:`; its own
  measure (`OptimalityViolation`) can be asked at 10 times the tolerances in the same way.

## `Simplex.secondRun` (STB-02.2) — for STB-02.3, STB-02.4
- **No answer of the solver changes**: the step moves the run without scaling out of
  `solveReduced` and adds the hook. Done on 2026-12-06 by Fable 5.2 as the row names, at the
  owner's request ("From Specification-v0.2, implement STB-02.2"). The row asks for no review.
  No Lean file: the step has no mathematical claim (code is moved; the one optimum the tests
  use is `mixedRowLP`'s, `c9_N_optimum`).
- **What is built** (`Simplex.swift`):
  `package func secondRun(first:on:context:sink:gate:faults:) async throws -> SimplexOutcome`,
  an instance method. `first` is the scaled run's answer, `on` the problem before scaling
  (`pre.reduced`), `gate` is `inout`, the gate of the scaled run. It makes the engine with
  `engine(on: Scaler.scale(reduced, mode: .none), given: reduced, context:sink:)`, sets
  `engine.faults = faults`, runs `method` from `.basis(first.basis)`, and returns that run's
  outcome with the three counters of `first` added and `first.warnings` in front. `solveReduced`
  keeps the trigger (scaling on, the first answer optimal, `unscaledViolation` not `nil`) and
  the warning "solved again without scaling", then calls it with
  `faults: SimplexFaultInjection()`. Nothing else calls it: **the hook is reached by calling
  `secondRun` from a test**, there is no way to it through `Simplex.solve`.
- **Behaviour unchanged, measured** (`handoff/redgreen-stb02/stb02.2-before-after.txt`): 120
  public solves (30 models, both methods, presolve on and off; 88 make a second run, 32 are
  controls), every field of the analysis but the time, bit for bit: identical before and after
  the move (one SHA-256). `ScalingOptimalityTests` is untouched and passes.
- **The tests** (`UnscaledResolveTests.swift`, suite `SecondRunTests`, 11 tests, all but the
  two of the context for both methods). Helpers for the next steps:
  `SecondRunTests.scaledRun(lp, method)` gives the strategy, the first answer as `solveReduced`
  makes it and its violation; `blockBeforeTheMove(strategy, lp, from:)` is the old block, an
  engine without scaling run from a basis; `manyRowLP(rows:)` is `mixedRowLP(k: 20)` with that
  many rows, whose run without scaling has one pivot to make for each (200 rows: a second run
  of 200 iterations or more, where `mixedRowLP`'s has one).
  - `theSecondRunIsStillReached` (the row's check): `mixedRowLP`, k in 16, 20, 30, 60, c1 in
    1, 3: the solve warns "without scaling" and reaches the optimum to 1e-9; the scaled run
    alone stops c1 short of it and the function handed that answer reaches it, clean.
  - `theFaultsAreSetOnTheSecondEngineBeforeItRuns`: `failingResidualChecks = 3` on
    `mixedRowLP(k: 20)` gives the engine's numerical failure, no fault the optimum.
  - `whatComesBackIsTheRunWithoutScalingFromTheBasisReached`: the answer is the old block's;
    the counters are the sums (the first answer is marked: +100, +10, +1,000); handed the
    basis of the optimum the run makes no pivot.
  - `theWarningsOfTheFirstRunComeFirst`: the second engine is made to warn by a first answer
    whose basis does not fit (the only warning an engine gives on this model).
  - `theSecondRunStopsWithTheSolve`: with the flag of the gate raised the run ends
    `.stopped(.cancelled)` and that gate was asked.
  - `theSecondEngineReportsToTheSinkOfTheSolve`, `theListenerOfASolveHearsItsSecondRun`: an
    iteration event reaches the sink handed in; through the solve, one arrives after the
    warning "without scaling" (k = 20) and no such warning where one run is enough (k = 4).
  - `theSecondEngineHasTheResourcesOfTheContext`, `bothEnginesOfASolveHaveItsResources`
    (primal only): with `metal = .forced` and the stub provider of `KernelSeamTests`, the
    second engine asks for its scanner once; a solve with two runs asks twice, with one, once.
  - `onlyTheDeadlineTellsTheGateOfTheSolveFromAnother` and
    `theTimeLimitOfASolveHoldsForItsSecondRun`: the gate at the call, below.
- **Red before green** (`handoff/redgreen-stb02/`): the tests first, against a stand-in that is
  the block as it was under the row's name, `faults` not read (`stb02.2-stand-in.swift.txt`):
  5 tests, the hook's red for both methods, the four of what the move keeps green
  (`stb02.2-red-run.txt`); green on the code as built (`stb02.2-green-run.txt`). The four tests
  of the sink and of the context were written after the red run; each is proven by the mutants
  it kills (R8, P5; R9, P6).
- **Mutation run on the final code and tests**, in a clone (`stb02.2-mutants.py`, `.tsv`): 23
  mutants, one place each: 10 of the function (which engine, from which basis, under which
  gate, with which hook, sink and context), 7 of the counters and the engines' warnings, 6 of
  what the solve hands in. 21 killed, 2 survived, both also against the whole simplex target:
  R10, the engine's `given` is its own copy, which is equivalent (the copy has factors of 1:
  mutant S8 of STB-01.3, `aCopyWithFactorsOfOneIsTheProblemItself`), and P4, the solve hands
  in a gate of its own instead of its first run's.
- **The gate at the call (P4): reported as something no test can see, and that was wrong.**
  The step's report said: only the solve's deadline tells the two gates apart, "and it cannot
  be placed between the two runs from outside". The owner, 2026-12-06: **"Document this with a
  test case"**. Doing so refuted the second half. Each part of the claim now has its test:
  - *Only the deadline tells the two apart*: true
    (`onlyTheDeadlineTellsTheGateOfTheSolveFromAnother`, both methods, at the function). Under
    a gate whose deadline has passed the second run ends `.stopped(.deadline)`; under one with
    no deadline it reaches the optimum; in a cancelled task it ends `.stopped(.cancelled)`
    under either, since every gate asks the task. So no test of a cancelled solve can see P4.
  - *It cannot be placed between the two runs from outside*: **false**. A listener can: the
    warning "solved again without scaling" is sent to the sink before `secondRun` is called,
    and the solve waits for the listener to return. `theTimeLimitOfASolveHoldsForItsSecondRun`
    (both methods, through `Simplex.solve`, presolve off) holds the solve there until its time
    limit has passed; the status is then a stop by the time limit, where the control without a
    limit ends optimal.
  - What had made it look impossible is real and is why the model is not `mixedRowLP`: the
    engine asks its gate once per iteration and a gate that has lengthened its stride can go
    64 ticks without asking the clock, so a second run of one iteration may end unstopped
    whatever gate it has. `manyRowLP(rows: 200)` has a second run of 200 pivots or more (the
    test checks 100), so the gate asks within it whatever stride the first run left.
  - The limit has to outlast the scaled run, which a test cannot promise of a clock: a limit
    the scaled run does not end in gives no such warning, and the test tries the next (0.05 s,
    0.5 s, 5 s). The hold is a busy wait of the limit's length inside the listener: 0.05 s where
    the first limit is enough. 25 runs in a row, 0 failures; inside the full suite, under its
    load, the test took 2.1 s (a longer limit was needed) and passed.
  - Red and green: against a solve that hands in `WorkGate(deadline: .none)` the test fails
    for both methods, the solve comes back optimal (`stb02.2-deadline-red-run.txt`, mutant P4);
    on the code as built it passes. A new gate made with the solve's deadline (mutant P7) is
    not seen and is equivalent: the deadline is what the run needs of the gate.
- **The mutation table as it stands** (`stb02.2-mutants.tsv`, run again on the 11 tests): 24
  mutants, **22 killed, 2 survive, both equivalent** (R10 and P7), also against the whole
  simplex target. Nothing the step moved is left unseen by a test.
- The simplex target on the final tree: 161 tests in 32 suites, 0 failures, 84 known issues as
  before the step (`stb02.2-simplex-target.txt`; 150 tests in 31 suites at the close of
  STB-02.1). The full suite, run because the step changes a line every simplex solve passes:
  1,225 tests in 13 targets, 0 failures, 128 known issues, 3 skipped (the slow MIPLIB ones)
  (`stb02.2-full-suite.txt`; run again with the two tests of the gate, the sources being as
  they were). Build with warnings as errors, `Scripts/lint.sh` and the spec lint exit 0.
- **Amendments, the orchestrator's** (spec lint exit 0 after each; nothing of §4.2 and nothing
  of what the row builds changes): `handoff/amendments/amend_stb02_secondrun.py` (the check of
  row STB-02.2 names the tests of the hook and of what the move keeps, and the filter
  `SecondRunTests`) and `amend_stb02_secondrun_fix1.py` (it names the test of the solve's time
  limit and the context).
- **For STB-02.3**:
  - `first` and the problem before scaling are in `secondRun`: the two measures of `first`
    (`unscaledViolation`, `isNear`) are made there. The function returns one outcome, so the
    table's warning has two ways out: the outcome's `warnings` (which `postsolved` puts after
    the solve's own, so after "solved again without scaling") and the sink
    (`await sink?.warn(…)`, as `solveReduced` does for its warning, so that a listener hears it).
  - The three sums and the join are lines of `secondRun` today and `resolved` does both: take
    the lines out, or `whatComesBackIsTheRunWithoutScalingFromTheBasisReached` goes red
    (mutant C4, counted twice).
  - The hook of the row's check is reached at the function: `SecondRunTests.scaledRun(lp,
    method)`, then `secondRun(… faults:)`. `Simplex.solve` has no way to it.
    `KeptAnswerTests.solved` makes both engines by hand and calls `resolved` itself.
  - The eleven tests of this step should stay green as they are. Each second run in them is
    healthy (taken whatever the first answer is, `b4_healthy_untouched`) or stands beside a
    first answer 1e7 tolerances out (`mixedRowLP(k: 20)`, `manyRowLP`), where a failure or a
    stop of the second run is what comes back (`theFaultsAreSetOnTheSecondEngineBeforeItRuns`,
    `theSecondRunStopsWithTheSolve`, `onlyTheDeadlineTellsTheGateOfTheSolveFromAnother`,
    `theTimeLimitOfASolveHoldsForItsSecondRun`: they read the status only, so the table's
    warning beside it does not touch them).
  - The table's warning is sent to the sink after the second run; a listener that is slow
    there delays the return of the solve and nothing else.
  - One input is not a solve's: `theWarningsOfTheFirstRunComeFirst` hands in a first answer
    whose basis does not fit, which `unscaledViolation` does not measure (`nil`) and `isNear`
    counts as near. Its second run ends clean, so the table returns the second answer whatever
    is said of the first. If `secondRun` is made to refuse a first answer that has no
    violation, that test needs another second-engine warning; none was found on a one-row
    model (the engine's others need an ill-conditioned basis or a kernel that disagrees), and
    `resolved`'s own tests already hold the order (`theTableOfOutcomes`, mutants C5 and C6 of
    STB-02.1).
- **For STB-02.4**: at the function the sums and the order are tested (above). Through the
  solve the first basis always fits and the second engine gives no warning on `mixedRowLP`:
  a second warning on the public path is the table's own (a kept first answer, STB-02.3) or
  needs a model whose run without scaling warns (`warnIfIllConditioned`: a condition estimate
  above about 4.5e7).

## The table inside `Simplex.secondRun` (STB-02.3) — for STB-02.4, STB-03, STB-08.2, DEF-01.4
- **The answers of the solver change with this step**, and only where the second run of a solve
  does not end in an optimum that holds or in a claim its certificate proves: there the solve
  now returns what the table of §4.2 chooses, where it returned whatever the second run
  concluded. Done on 2026-12-06 by Fable 5.2 as the row names, at the owner's request ("From
  Specification-v0.2, implement STB-02.3"). The row asks for no review.
- **What is built** (`Simplex.swift`):
  - `package static func resolved(first:second:on:tolerances:) -> (outcome:, warning:)`, pure:
    the inputs of the table measured on `reduced`, the problem before scaling, then the table
    (`resolved(first:firstViolation:firstIsNear:second:secondViolation:secondIsNear:certified:)`,
    untouched). Both answers by `unscaledViolation` and `isNear`, the second only where it
    ended optimal. `certified`: an "infeasible" by `farkasCheck` of the dual ray or of its
    negative, and the ray that comes back is the one that proves it; an "infeasible" without a
    ray by `firstCrossedBound` at the primal tolerance; an "unbounded" by `rayCheck` of the
    primal ray at the dual tolerance, the point not measured (§4.1; F4 is as it was).
  - `secondRun` runs the engine as before and returns that function's outcome; the lines that
    summed the counters and joined the warnings are gone (the table does both). The table's
    warning is appended after the warnings of both engines and sent to the sink
    (`await sink?.warn`), so `postsolved` puts it last and a listener hears it last.
  - `solveReduced` is as it was but for a comment: it calls `secondRun` with no fault.
- **The mathematics first** (owner's rule): section D of `verification/lean/UnscaledResolve.lean`,
  written by an Opus 5.5 · high agent in one round and compiled by it and again by the
  orchestrator before any test or code of the certificates (952 lines, 371 added, exit 0, core
  Lean, no Mathlib; axioms `propext`, `Classical.choice`, `Quot.sound`; sections A to C
  byte for byte as they were but for one line of the header). 14 statements: 13 proved as
  asked, **1 refuted as asked and proved with the hypothesis it lacked**. D1: a crossed column
  or row has no feasible point; the toleranced rule of `boundsCross` implies an exact crossing
  and misses some (`d1_toleranced_cross_not_complete`: sound, not complete). D2: the Farkas
  test in the leaning of `farkasCheck` proves infeasibility, for the multipliers and for their
  negative, by the exchange of sums; with the opposite leaning it "proves" a feasible problem
  infeasible (`d2_sign_matters`). D3: the table fed with measured flags returns an optimal
  answer only if it holds or is near, a claim only with its certificate, and a certified claim
  always; a far first beside a failed second gives the second. **Refuted**: "a first answer
  that holds is never failed" as first asked, without a sign on the weights
  (`d3_clean_first_is_never_failed_refuted`: K = 2, τ = 1, one quantity with excess −1 and
  weight −1 is clean and not near). With weights that are not negative, which the measure has
  (max(1, the size of the terms)), it holds (`d3_clean_first_is_never_failed`).
- **What the row left open, decided here (the orchestrator's; in §4.2 and the row by
  `handoff/amendments/amend_stb02_choice.py`; to be put to the owner)**:
  - The negative of a dual ray certifies too, as in `SimplexEngine.certifyInfeasibility` and
    `Simplex.postsolved`, and is then the ray returned. No engine hands in the wrong sign today
    (its outcome carries the sign that certified); a strict check would refuse a true claim
    for its sign.
  - An "infeasible" without a ray is the engine's answer to a crossed bound: certified by
    `CompiledLP.firstCrossedBound` on the problem, by nothing where no bound is crossed.
  - A first answer that violates nothing (or is not measured: arrays that do not fit) is no
    reason for a second run and a solve hands in none. Handed in by a test, it has a violation
    of zero and is near, so it is kept unless the second run ends in a clean optimum or a
    certified claim; its warning then names "0.0", which is true and reads oddly.
  - **A problem that carries scale factors of its own is not measured**: the second run's
    outcome comes back as before the step. See the next point.
- **A solve the step's first build broke, and the guard** (owner's rules: a finding is a red
  test). Measuring on a `reduced` with factors of its own compares values of one space with
  numbers of another. A solve reaches that with a problem that arrives scaled and the presolve
  off, the finding of `ScaledInputTests` (older than the group; the owner's "Not now" of
  2026-12-05 covers it). There the first build found both answers "far" and the solve went
  from `.optimal` (with the wrong objective of the known issue) to
  `numericalFailure(noAnswerHolds)`: `findingAScaledInputWithoutPresolveReportsAnotherObjective`
  failed outside its known issue, and the new `aProblemThatCarriesFactorsIsNotMeasured` was red
  (`handoff/redgreen-stb02/stb02.3-scaled-input-red-run.txt`). §4.1 already says such a problem
  "is not one before scaling and counts as none"; the function now returns the second run's
  outcome for it, with the sums and no warning. The solve of `ScaledInputTests` answers what
  it answered before the step, known issues and all (mutant G1 puts the failure back).
  **Not repaired: the scaled-input finding itself.** Whoever repairs it (factors stripped at
  the entry of the solve, or the answer mapped) removes this guard with it. Measuring in the
  right space here was not done: it would build half of that repair on what the outcome's
  space is today.
- **The tests** (`UnscaledResolveTests.swift`, suite `ChosenAnswerTests`, 15 tests; helpers
  `runAlone(strategy, lp, from:faults:)`, the second run by itself; `secondRun(strategy,
  first:on:faults:)`, which returns the outcome and every warning the sink was sent;
  `outcome(…)`, `first(wrongBy:)`, `claim(…)`, made-up outcomes of a 2 × 1 problem):
  - `aFailedSecondRunKeepsANearFirstAnswer` (the row's check, both methods): with
    `failingResidualChecks = 3`, `mixedRowLP(k: 20, c1: 5e-7)` is `.optimal`, −10, 5e-7 from
    the optimum, the first answer value for value, and the last warning names (0.0, 5e-07) and
    the residual failure; `mixedRowLP(k: 20)` is the second run's failure, and the last
    warning names (0.0, 1.0).
  - `whatComesBackIsTheTableOnWhatIsMeasured`: the outcome is the table's for the measured
    flags, the counters are the sums once (the first answer is marked), the warnings are the
    first engine's, the second's, then the table's, and the sink hears the second engine's and
    then the table's, not the first's again. `aHealthySecondRunIsTakenWithoutAWord`.
  - On made-up outcomes, through the measuring function:
    `anOptimalSecondAnswerIsMeasuredOnTheProblem` (six pairs of answers on
    `NearMissTests.slack`), `theRayOfAnUnboundedClaimIsCheckedOnTheProblem` (min −x − y,
    x − y ≤ 1: (1, 1) passes; (1, 0), a ray of the wrong length and none do not),
    `theProofOfAnInfeasibleClaimIsCheckedOnTheProblem` (x + y ≥ 5 with x, y ≤ 1: the
    multiplier 1 and −1; with x, y ≤ 10 neither), `anInfeasibleClaimWithoutARayIsProvedByACrossedBound`,
    `aFirstAnswerThatViolatesNothingIsKept`, `aProblemThatCarriesFactorsIsNotMeasured`, and
    the tolerances (`theAnswersAreMeasuredAtTheTolerancesHandedIn`,
    `theRayIsCheckedAtTheTolerancesOfTheStrategy`, `theLimitIsInTheTolerancesOfTheStrategy`).
  - Through the engine: `aCertifiedClaimOfTheSecondRunIsReturned` (an unbounded model, an
    infeasible one, one with a crossed bound; made-up first answers, since no scaled run of
    these ends "optimal"), `aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer`
    (`faults.rejectedRays = 2`: `supportcase35` in small).
  - `theAnswerKeptCarriesItsObjectiveAsItsBound`: below, for STB-03.
- **Red before green** (`handoff/redgreen-stb02/`): the 12 tests first written, against the
  code as STB-02.2 left it, with a stand-in for the one function that did not exist
  (`stb02.3-stand-in.swift.txt`: the second run's outcome with the sums, nothing measured): 10
  red, 81 issues; green for the two confirmations of what already held, a healthy second run
  and a certified claim (`stb02.3-red-run.txt`). The test of the scaled input was red on the
  first build (above). The two tests of the tolerances and the lines on a bound crossed within
  the tolerance were written after the red run; each is proven by the mutants it alone kills
  (M5, M7, M8; R4; C8). On the code as built: 50 tests in 8 suites (`ChosenAnswerTests` 15,
  the three suites of STB-02.1, `SecondRunTests`, `ScalingOptimalityTests`,
  `ScaledInputTests`), 0 failures, the 4 known issues of `ScaledInputTests`
  (`stb02.3-green-run.txt`).
- **Mutation run on the final code and tests**, in a clone (`stb02.3-mutants.py`, `.tsv`): 53
  mutants, one place each: 14 of what is measured and at which tolerances (M), 13 of what
  certifies a claim (C), 7 of the problem that carries factors (G), 10 of what `secondRun`
  does with the choice (R: the warning in the outcome, to the sink and in its place, the
  tolerances, the sums made twice, the answers the wrong way round), and 9 of the run itself,
  the mutants of STB-02.2's table that are lines of `secondRun`, run again (K). **51 killed, 2
  survive, both equivalent**, also against the whole simplex target: M4 (the nearness of a
  first answer that violates nothing is asked instead of taken as true: `a2_clean_near`,
  `NearMissTests.aCleanAnswerIsNearAndOneThatIsNoNumberIsNot`) and K10 (the engine's `given`
  is its own copy, which has factors of 1: mutant S8 of STB-01.3). 18 mutants are killed by
  one test alone, 5 of them by `aProblemThatCarriesFactorsIsNotMeasured`, 4 by
  `theProofOfAnInfeasibleClaimIsCheckedOnTheProblem`, 3 by
  `theAnswersAreMeasuredAtTheTolerancesHandedIn`. G1, the guard taken out, is also seen by
  the solve of `ScaledInputTests`. R7, the answers measured on the engine's copy, is killed
  because that copy carries factors, of 1, and so is not measured at all.
- **What does not change, measured**: the 120 public solves of STB-02.2's comparison (30
  models, both methods, presolve on and off; 88 with a second run), every field of the
  analysis but the time, are bit for bit what they were before the step (SHA-256 0fec1071…,
  the one recorded in `stb02.2-before-after.txt`; the scratch test is at the end of that
  file). Every second run among them is healthy.
- **What the group was written for, measured** (`stb02.3-supportcase35.txt`; a measurement,
  the test is STB-08.2's). `supportcase35`, dual simplex: **`optimal`, −76,799.99999999994**
  (the optimum is −76,800), 5,304 iterations, 12.1 s in a release build (panel label
  `stb02.3`); `unbounded ✗` in the first sweep, a numerical failure at the close of STB-01. The
  warnings show the row taken: the scaled answer misses by 2.384e-7 (near), the run without
  scaling withdraws its "unbounded", the first answer is kept with the warning that names the
  violation left and the withdrawn claim.
- **Suites on the final tree**: the simplex target, 176 tests in 33 suites, 0 failures, 84
  known issues as before the step (`stb02.3-simplex-target.txt`; 161 tests in 32 suites at the
  close of STB-02.2); the full suite, 1,240 tests in 13 targets, 0 failures, 128 known issues
  as before, 3 skipped (`stb02.3-full-suite.txt`; 1,225 tests at the close of STB-02.2).
  Build with warnings as errors, `Scripts/lint.sh` and the spec lint exit 0.
- **Finding, for STB-03 and for the owner's item 12 of §13.17** (a demonstration test, green:
  `theAnswerKeptCarriesItsObjectiveAsItsBound`): the answer that is kept is the scaled run's
  as it is, and an optimal outcome carries its objective as its dual bound
  (`postsolved`: `bound = objective`). On the model of `theLimitKeepsAnAnswerFarFromTheOptimum`
  the solve would report −10 as a lower bound of an optimum of −510. The limit bounds the
  violation, and the bound of a kept answer is exactly as wrong as its objective. §4.4's
  checked bound (`CompiledLP.dualBound(y:)`) is where a bound is made to hold; a kept answer
  should get its bound from there, or none. Written into item 12 (a).
- **For STB-02.4**: the bookkeeping is tested at the function
  (`whatComesBackIsTheTableOnWhatIsMeasured`, mutants R1 to R10). Through `Simplex.solve`
  there is still no hook: a kept answer is reached there only by a model whose second run
  fails by itself (`supportcase35` does, in 12 s; nothing small was found), so
  `countersAndWarningsSurviveTheChoice` on the public path can show the healthy case, where
  nothing changes (the 120 solves above), and the order "the solve's warnings, then the
  outcome's" in `postsolved`.
- **For STB-08.2** (`supportcase35IsBounded`): expect `.optimal`, −76,800 to 1e-6, with the
  warning that contains "could not be verified". Rebuild the panel runner before a panel run.
- **For DEF-01.4**: `resolved(first:second:on:tolerances:)` is the measured form for the
  problem before scaling; its own repair measures on `original` with `OptimalityViolation` and
  calls the table directly.

## The public path of the choice and the review of group STB-02 (STB-02.4) — for STB-03, DEF-01.4, the owner

- **Built (STB-02.4)**: `ChoiceBookkeepingTests` in `UnscaledResolveTests.swift`; tests only, no
  file of `Sources` changed. Mutants M1 to M10 and the record: `handoff/redgreen-stb02/stb02.4-mutants.txt`.
  Correction to the note "For STB-02.4" above: a solve does reach the table's rows from outside,
  by an iteration limit (`Simplex(.dual, maxIterations: 1)` on `mixedRowLP(k: 20, c1: 5e-7)`
  keeps the first answer; on `mixedRowLP(k: 20)` it ends at the limit), so the table's warning is
  tested as heard by a solve's listener (`aSolveStoppedInItsSecondRunIsHeardOnce`, dual only: the
  primal method's scaled run takes the one iteration the limit allows and ends at it). A second
  run that fails by itself still has no hook through `solve`.
- **Review of the group (Opus 5.5 · high, 8 findings, none blocking; recorded 8 found, 3 fixed)**:
  1 to 3 fixed by tests; 4, 5 and 6 are open and have a test under `withKnownIssue` each (the
  owner, 2026-12-06: "document all finding with withKnownIssue tests and do not change it yet"):
  - 4: the record lists the solve's own warnings (the one that says it solved again without
    scaling) before the engines', which is not the order they were made in nor the order the
    listener hears; no real scaled run warns, so the two agree today. `theRecordListsTheWarningsInTheOrderTheyWereMade`.
  - 5 (older than the group): the second run is handed `iterationLimit: nil` and has the whole cap
    again; `maxIterations: 150` makes 151 iterations. `theSecondRunSharesTheIterationCapOfTheSolve`.
  - 6 (older than the group; touches the owner's rule that a defense must not refuse a healthy
    case): a scaled answer that breaks no bound is dropped, with the whole point, when the second
    run stops at its limit, because the table returns "what the second run ended as":
    `Simplex(.dual, maxIterations: 10, presolve: false)` on `manyRowLP(rows: 200)` has no solution.
    A repair would return it as `.feasible(stoppedBy: .iterationLimit)`.
    `aFeasiblePointIsNotDroppedAtAnIterationLimit`.
- **Findings with no test, to be read here** (nothing wrong to pin, nothing changed):
  - **7, the demonstrations of §13.17 item 12 do not go through the code they describe.**
    `KeptAnswerTests.solved` makes the two runs by hand, measures both answers itself
    (`unscaledViolation`, `isNear`) and calls the pure table `resolved(first:firstViolation:…)`; the
    four models of §4.2's second table therefore never go through `secondRun` or through
    `resolved(first:second:on:tolerances:)`. Today nothing escapes: `ChosenAnswerTests` runs the
    kept and refused rows of `mixedRowLP` through `secondRun` with `faults.failingResidualChecks = 3`
    and kills the mutants of the measuring and of the tolerances. Where it would show: a change to
    `resolved(first:second:…)` that the pure table's tests cannot see and that only the other two
    models (`R = 1e9`, `c = 1e-5`) would feel. The repair is to run those two through `secondRun`
    with the same hook, `ChosenAnswerTests.secondRun(_:first:on:faults:)`, and compare with the
    expectation of the table; no code of `Sources` changes.
  - **8, the sentence on when a problem with factors reaches the table.** §4.2 and the doc of
    `resolved(first:second:on:tolerances:)` say it happens "only when the problem arrives scaled
    and the presolve is off". `solve` also calls `solveReduced` with `.identity(original)` when
    presolve finds the model infeasible (`Simplex.swift`, the `case .infeasible` of `pre.outcome`),
    and the comment in `engine(on:given:context:sink:)` names that case. No input was built that
    reaches the table that way: presolve calls the model infeasible, and the second run follows only
    an optimal scaled answer, so the two would have to disagree on a problem that arrives scaled.
    If one is found it is the same defect as `ScaledInputTests` (a problem with factors of its own
    gives an answer in another space) and its test belongs there. The repair is the sentence: say "the
    presolve is off, or finds the model infeasible".

## `CompiledLP.dualBound` (STB-03.1) — for STB-03.2 to STB-03.6, STB-08, the owner

- **Nothing calls the function: no answer of the solver changes with this step.** Done on
  2026-12-06 by Fable 5.2 as the row names, at the owner's request ("From Specification-v0.2,
  implement STB-03.1"), outside the three lanes; reviewed by Opus 5.5 · high as the row names,
  and a second time, short, after the fixes (below).
- **What is built** (`Sources/ZTronLPCore/Model/DualBound.swift`, new):
  `public func dualBound(y:tolerance:) -> (bound: Double, droppedMultipliers: Double)?`, the
  formula of §4.4 in minimization form. y in the convention of the row duals (`d = c − Aᵀy`, as
  `ConstructedInstance.dual`): a positive multiplier leans on the lower bound of its row or
  column, a negative one on the upper bound, a zero one on none. `nil`: a multiplier on a bound
  that is not a finite number (missing, on the wrong side, a NaN); a y that has not one entry
  per row; any sum that is not finite (a NaN or ±∞ in y, costs, bounds or matrix, an overflow:
  never +∞, which would read as "no feasible point"). `droppedMultipliers` is 0 and `tolerance`
  is not read: both are STB-03.2's. For a model that maximizes the bound is of the stored
  minimization: `reportedObjective(bound)` is an upper bound on the maximum. One pass over the
  matrix, O(m + n + nonzeros), nothing allocated.
- **How it adds** (private `NeumaierSum`: `sum`, `lost`, `slack`): Neumaier's summation, plus
  what each product rounds away (the error of a product from a fused multiply-add), plus, in
  `slack`, what the low part itself rounded away and an allowance (the smallest double) for a
  product below 2^-968 with no zero factor, whose rounding need not be a double; `slack` is
  added upwards (`nextUp`), so the exact sum is within `slack` of `sum + lost` and equal to it
  where `slack` is 0. A reduced cost meets its bound with both parts. A reduced cost no larger
  than its `slack` needs both bounds of its column (else `nil`); one that is exactly zero with a
  `slack` of 0 needs none. **That rule refuses more than it must (finding B2 below).**
- **The mathematics first** (owner's rule): `verification/lean/DualBound.lean`, core Lean 4.36
  over `Rat`, no Mathlib, written by an Opus 5.5 · high agent in seven rounds and compiled by it
  and again by the author before the tests and the code that rest on each part (1,966 lines,
  43 theorems on the `#print axioms` list, exit 0 in about 1 s, axioms `propext`,
  `Classical.choice`, `Quot.sound`; 42 statements asked, all proved as stated, none restated;
  the one claim expected to be false is refuted, as asked, inside `boundWith_unsound`). A:
  `weak_duality` (for every y),
  `gap_identity`, `dualBound_formula` (with every bound present there is a bound for every y),
  `dualBound_none_iff`. B: `tight_of_cs`, `optimal_of_cs`, `cs_of_tight` (the bound is the
  objective of a feasible point exactly where the two are in complementary slackness). C:
  `cs_extends`, `tight_after_closing` (what the test helper `closed` does). D: `boundWith_le`,
  `boundWith_unsound` (a bound from a reduced cost that is off: §4.4's own numbers, 0.1 above
  the minimum). E: `e1` to `e11` and `e13` to `e19`, the numbers of the tests. F:
  `sign_of_slack`, `term_slack_le`, `boundWith_slack_le` (reduced costs known to within S_j,
  signs trusted beyond S_j, both bounds otherwise: the bound is above the minimum by
  Σ S_j·W_j at most), `uncertain_zero_unsound` and its variants (`second_order_excess`,
  `uncertain_zero_one_side`, `uncertain_zero_mirror`, `uz_rows_exchanged`,
  `refused_one_bound`), `certain_beside_slack`. Last round: `scaling_invariance` (a problem
  scaled by positive row and column factors, its multipliers divided by the row factors, has
  the same bound), `row_limit_is_the_tolerance` (the limit that §4.4 writes for a row is the
  tolerance itself, below 1).
- **Finding with the step, on the row as it was worded** ("by Neumaier summation"): the
  additions are compensated, the products are not, and a reduced cost is a sum of products.
  Red→green, the tests unchanged across it:

  | Test | the row as worded | as built |
  |---|---|---|
  | `aRoundedProductInAReducedCostDoesNotMoveTheBound` (`e4_rounded_product`) | 0 where the minimum is −32 | −32 |
  | `aRoundedProductInATermDoesNotMoveTheBound` (`e6`, `e7`) | 0 and 0 where the minimum is −2^-55 | −2^-55, twice |
  | `aReducedCostIsUsedWithAllItCarries` (`e5_low_part`) | 1 where the minimum is 0 | 0 |

  Records: `handoff/redgreen-stb03/stb03.1-as-worded.swift.txt`, `stb03.1-red-run.txt` (3
  tests, 4 issues; **the row's own check, `weakDualityHolds`, passes on the row as worded**),
  `stb03.1-green-run.txt`. Measured against the bound summed over the rationals
  (`handoff/evidence-stb03/stb03.1-exact-prototype.py`, `.txt`; 200 problems per line, the
  columns with a zero reduced cost having the bounds named, the exact bound of size 10 to 100):

  | bounds of those columns | plain sums | Neumaier, rounded products | as built |
  |---|---|---|---|
  | 1e6 | 6.0e-9 | 5.9e-9 | 5.5e-15 |
  | 1e9 | 9.6e-6 | 9.6e-6 | 5.5e-15 |
  | 1e12 | 7.8e-3 | 5.0e-3 | 6.7e-15 |
  | 1e15 | 4.87 | 4.65 | 7.4e-15 |

  (largest amount above the exact bound). The function itself, on the same 1,400 problems
  (`stb03.1-differential.py`, `.txt`): the prototype's double bit for bit; within half a unit of
  the last place of the exact bound up to bounds of 1e12, 0.62 above and 0.67 below at 1e15, 42
  above (2.3e-12) and 2.8 below at 1e18. Amendment: `handoff/amendments/amend_stb03_products.py`.
- **The review (Opus 5.5 · high, on snapshot copies, no `swift`): 14 findings, 7 defects, 4
  test gaps, 3 design proposals.** Its report is in the session; what became of each:
  - 1, **a defect of the code as first built, fixed.** A reduced cost that is not zero can
    sum to exactly 0 in doubles (the low part is itself added with rounding), and on a column
    whose needed bound is missing the column was passed over: 4 returned where the formula has
    no bound and the minimum is 0 (`uncertain_zero_unsound`). Lean first (section F), then red
    (`stb03.1-review-red-run.txt` on `stb03.1-before-the-review.swift.txt`:
    `aReducedCostThatSumsToZeroOnlyInDoublesStillNeedsItsBound`, 3 issues, free, with one bound
    and mirrored; `aProductTooSmallForADoubleIsNotZero`, 2 issues), then the `slack` above,
    green (`stb03.1-review-green-run.txt`). A reduced cost beyond its `slack` still needs one
    bound only (`aReducedCostBeyondWhatItMayBeOffByNeedsOneBound`); an exact zero none
    (`aReducedCostWhosePartsCancelExactlyNeedsNoBound`, review 8); the `slack` is never short
    (`whatMayBeOffIsNeverCountedForLessThanItIs`).
  - 2, §4.4 said the node LP's reduced costs "give d" at O(m + n) per node: fixed in §4.4 (d is
    computed again from y, O(z + m + n) per node; a returned reduced cost is the e of
    `boundWith_unsound`; `aReducedCostThatIsOffMovesTheBound`). **STB-03.5 must not pass a
    reduced cost.**
  - 3, row STB-03.2's limit for a row, tolerance·max(1, |y_i|), is met by y_i = ±∞: §4.4 and
    row STB-03.2 now say that a multiplier that is not finite is never dropped
    (`whatIsNoMultiplierVectorGivesNoBound`: green now, red on the row as it was worded).
  - 4, 5, 6, 7: sentences that said more than the code or the numbers (the doc comment's
    "rounded once" and "half a unit"; the comment of `closed`, whose implication was reversed;
    the test header; "of size 10", "at the optimal multipliers", "`tight_of_cs` for a y that is
    optimal"): rewritten; 5 has its demonstration (`aFeasiblePointAloneBoundsTheMinimumFromAboveOnly`).
  - 8, 9, 11: test gaps closed (`aReducedCostWhosePartsCancelExactlyNeedsNoBound`,
    `theLowPartOfAReducedCostCarriesWhatItsProductRoundsAway`, a sum that overflows where no
    product does).
  - 10, open by its nature: no test sees the default value of `tolerance`, and none can before
    the tolerance is read. **STB-03.2's `anInfiniteBoundNeedsAZeroMultiplier` must call without
    `tolerance:`.**
  - 12, 13, 14, design proposals, not adopted, written into **§13.17 item 13** for the owner:
    (b) the drop rule of STB-03.2 does not bound what it drops; (a) the bound as a proof; (c) a
    wrong length as a precondition and `tolerance` without a default.
  Amendment: `handoff/amendments/amend_stb03_products_fix1.py` (§4.4, rows STB-03.1 and
  STB-03.2, §13.17 item 13; spec lint exit 0).
- **The second review (Opus 5.5 · high, short, on the fixes; a port of the function with exact
  rational checks, 600,000 fuzzed problems): the mechanism holds**, no number where a needed
  bound is missing and no excess beyond `slack`·W plus the last rounding. 10 findings: 2
  sentences that were false (the "second order" is the first for a product too small for a
  double, `e18_tiny_product`; "a multiplier of zero needs no bound" is not true of a reduced
  cost with rounding beside it), rewritten; 7 test gaps, closed (four ways of breaking `slack`
  that passed the suite, now `whatTheLowPartLosesIsKeptWhicheverAddendLosesIt`,
  `whatAProductsErrorLosesInTheLowPartIsKept`, `whatMayBeOffAddsUpEveryLoss`,
  `aProductAboveTheFloorIsTakenAsItIs`; two expectations that STB-03.2 would break, now
  "`nil` or dropped"; one known-issue test per case, the bound asked for outside the wrapper;
  a demonstration that did not call the function); 1 design proposal, not adopted (B2 below).
  Amendment `handoff/amendments/amend_stb03_products_fix2.py` (text only).
- **Finding B1, for the owner (§13.17 item 13 (a))**: the bound is the double nearest to the
  sum the function carries, not a proof. Three tests under `withKnownIssue`, red without it in
  `stb03.1-review2-red-run-findings.txt`: `findingB1TheLastPlaceOfTheBoundIsRoundedToTheNearest`
  (1e16 where the minimum is 10^16 − 1, `e8_last_place`),
  `findingB1AReducedCostInDoubtMovesTheBoundByItsDoubt` (4 where the minimum is 0, a reduced
  cost of −2^-60 reading zero on a column with bounds of ±2^62, `second_order_excess`; the
  excess is exactly the S·W of `boundWith_slack_le`),
  `findingB1AProductTooSmallForADoubleLeavesItsTermOut` (2^-100 where the minimum is 0,
  `e18_tiny_product`). The function already holds what a repair needs (the `slack` of every
  reduced cost and of its own sum): take Σ slack_j·|b_j| and its own slack off and give the
  double below. Not built: it changes what §4.4 returns.
- **Finding B2, for the owner (§13.17 item 13 (d)): what the fix of review 1 costs.** A reduced
  cost in doubt needs both bounds, and that refuses cases the formula has no quarrel with. Two
  tests under `withKnownIssue`, red without it in the same file:
  `findingB2AReducedCostThatCancelsExactlyIsRefused` (terms that cancel in pairs on a free
  column, `e17_cancelling_pairs`: `nil` where the formula gives 7; the first build gave 7),
  `findingB2AReducedCostInDoubtIsRefusedBesideTheBoundItNeeds` (`refused_one_bound`: `nil`
  where the formula gives 0, the minimum; the first build answered 4 here, above the
  minimum). Measured by the second review on its port: 0 of 12,000 ordinary columns in
  doubt; 157,914 of 200,000 free columns whose reduced cost is zero by cancelling pairs of
  decimal products refused. The repair that refuses nothing (the review's proposal, not
  built: it is a new mechanism and the owner's to order): sum a reduced cost in doubt again,
  exactly, as a list of doubles that keeps every rounding; its sign and value are then known,
  and B1's second case goes with it. A product below 2^-968 would stay in doubt.
- **Everything found has a test** (the owner, 2026-12-06, to the report of the step and its
  question whether to build the repair of B2: "For the moment document everything you find
  with a test"). Nothing was repaired; what the step had reported from scripts, recorded runs
  and notes went into the suite (2026-12-07):
  - `DualBoundTests+Oracle.swift`: `ExactSum`, sums and products of doubles with no rounding
    (Shewchuk's expansions), and `DualBoundOracle.exactBound`, the formula of §4.4 as the
    rationals have it, checked on the numbers of the proofs
    (`theOracleReadsTheNumbersOfTheProofs`); and two stand-ins, the function at two earlier
    moments: `asFirstWorded` (the row as first worded) and `asFirstBuilt` (before the review).
    `DualBoundTests+Problems.swift`: seeded generators (shaped like a basis; ordinary numbers
    with missing bounds; columns built to cancel; numbers across eighty binary orders).
  - `DualBoundTests+Measured.swift`, confirmations: the bound is the double nearest to the
    exact one on 1,000 problems with bounds up to 1e12 (`theBoundIsTheDoubleNearestToTheExactOne`,
    the differential as a test); a number exactly where the formula has one, and the nearest
    double, on 20,000 problems across eighty binary orders
    (`theFunctionGivesANumberExactlyWhereTheFormulaHasOne`); the repair of the review changes
    no answer on some 27,000 ordinary columns in 6,000 problems
    (`theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers`); scaling by powers of two leaves
    the bound bit for bit as it is on 600 problems (`scalingByPowersOfTwoLeavesTheBoundAsItIs`,
    for STB-03.3). What was found, kept as tests of the stand-ins: the row as first worded is
    more than half a unit off in 198 or 199 of 200 problems from bounds of 1e3 on, by 4.4e-12
    at 1e3, 4.4e-6 at 1e9, 4.4 at 1e15 (`theRowAsFirstWordedIsOffByARoundingTimesTheBound`),
    and gives 0, 0, 0 and 1 on the numbers of the proofs
    (`theRowAsFirstWordedOnTheNumbersOfTheProofs`, the red run of the step); the function as
    first built answers 4 on the five problems of `uncertain_zero_unsound`
    (`theFunctionAsFirstBuiltReadsAReducedCostInDoubtAsItStands`).
  - Findings under known issues, red without their wrappers in
    `stb03.1-measured-red-run-findings.txt` (13 issues in 10 tests): B1 measured
    (`findingB1TheSecondOrderShowsOnTheLargestBounds`: more than half a unit off in 5 of 200
    problems at bounds of 1e15, 49 of 200 at 1e18); B2 measured
    (`findingB2ColumnsBuiltToCancelAreRefused`: 1,195 of 2,000, 386 of them already as first
    built); what waits for STB-03.2 (`findingTheOptimalMultipliersOfAnOpenProblemGiveNoBoundYet`:
    0 of 50; `findingTheDefaultToleranceIsNotReadYet`, which is the test the first review's
    finding 10 said could not be written: it will see the default once the tolerance is read);
    the lint (`Tests/ZTronLPSimplexTests/LintFindingTests.swift`, the two rules read from the
    file that breaks them).
  - Guards and demonstrations, green: `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum`
    (§13.17 item 13 (b): red on the drop rule as row STB-03.2 words it),
    `theLimitOfARowAsWrittenIsTheToleranceItself`, `aYWithoutTheMultipliersOfAppendedRowsGivesNoBound`
    (item 13 (c)).
  - The four changes the reviews held to make no difference are in the mutation table as E1 to
    E4, each run: all four survive. The reviewers' own scripts are kept in
    `handoff/evidence-stb03/review1/` and `review2/`.
  - Amendment `handoff/amendments/amend_stb03_products_fix3.py` (text only: the tests named
    where the specification states what they show).
- **Tests** (`Tests/ZTronLPCoreTests/DualBoundTests.swift` and its three companion files: 50
  as the runner counts them, 11 known issues, B1's five, B2's three, two that wait for
  STB-03.2, one of them with two expectations; `LintFindingTests`, 1 test, 2 known issues):
  the row's check `weakDualityHolds` (50 constructed problems, their missing bounds closed
  around the known point; the optimal y to 1e-9, measured 2.3e-13 at an optimum of at most 428;
  20 draws each, ten anywhere and ten at 1e-1 to 1e-10 from the optimal y, the closest 4.6e-11
  relative below the optimum, none above); `onWholeNumbersTheBoundIsTheFormula` (400 problems
  against the formula written densely, bounds missing or not); the rest by name above.
- **Mutation** (`handoff/redgreen-stb03/`): `stb03.1-mutants.py`, `.tsv`, the step as first
  built, 23 of 23 killed; `stb03.1-review-mutants.py`, `.tsv`, the code as it is, the 23 again,
  11 that the first review and its fixes add and 6 of the second review: 40 of 40 killed. Four
  changes the reviews hold to make no difference, E1 to E4 of the same table, were run and
  survive: `!(abs > slack)` as `abs < slack`; the allowance of a small product as
  `widen(by: 0)` (the step upwards alone adds the smallest double); each of the two tests on a
  bound that is not finite removed (the last test catches the sum).
- **Suites, before the measured tests were added (the full suite was not run again after them: stopped on 2026-12-07 at the owner's word about the cost of the step; `DualBoundTests` and `LintFindingTests` pass on the last tree, `stb03.1-measured-green-run.txt`)**: `DualBoundTests`, 35 tests, 5 known issues
  (`stb03.1-review2-green-run.txt`); the full suite, 1,283 tests in 13 targets, 0 failures, 136
  known issues (the 131 from before the step and these 5), 3 skipped
  (`stb03.1-review2-full-suite.txt`; 1,248 tests and 131 known issues before the step). Build
  with warnings as errors and the spec lint exit 0; `Scripts/lint.sh` exits 1, on a file that
  is not this step's (last point of this section).
- **For STB-03.2.** (1) Measured: on the 50 problems of `weakDualityHolds` as generated, bounds
  open, **the optimal y gives a bound on 0 of 50** without the drop rule (a reduced cost that
  is zero but for rounding sits on a missing bound in every one). (2) A reduced cost within its
  `slack` on a missing bound is a candidate for dropping with `abs(value) + slack` as its
  magnitude (row STB-03.2, amended); `aReducedCostThatSumsToZeroOnlyInDoublesStillNeedsItsBound`
  and `whatMayBeOffIsNeverCountedForLessThanItIs` accept `nil` or `droppedMultipliers > 0`.
  (3) Finite first: a y with an entry that is not finite is `nil` at every tolerance (tested
  with tolerances 1e-7, 0, 1, ∞). (4) Call the row's test without `tolerance:` (review 10).
  (5) The row limit `tolerance·max(1, |y_i|)` is `|y_i| ≤ tolerance` for a tolerance below 1.
  (6) The owner's item 13 (b) and (d) are about this row: ask before building it if they are
  still open. (7) With the drop rule `findingB2AReducedCostThatCancelsExactlyIsRefused` passes
  (bound 7, something tiny reported as dropped) and its wrapper then fails: take the wrapper
  off. `findingB2AReducedCostInDoubtIsRefusedBesideTheBoundItNeeds` stays an issue: the drop
  gives 4 there, above the minimum 0, which is item 13 (b).
- **STB-03.2, built (2026-12-07, at the owner's request by id; 304 s; by Fable 5.2 as the row
  names; review owed, Opus 5.5 · high).** The drop rule as the row words it, with §13.17 item
  13 (b) and (d) still open: a row's multiplier or a reduced cost on a missing bound is left
  out up to `tolerance·max(1, |y_i|)` or `tolerance·max(1, |c_j|)` and its magnitude added to
  `droppedMultipliers`; one that is not finite is never dropped; a reduced cost in doubt on a
  column with a bound missing is dropped with `abs(value) + slack`, whichever bound it reads
  as leaning on. **A bound with `droppedMultipliers > 0` is not a proof**: STB-03.3 to STB-03.5
  read `.bound` alone. `DualBoundTests`: 51 tests, 14 known issues
  (`handoff/redgreen-stb03/stb03.2-green-run.txt`; before the wrappers `stb03.2-red-run.txt`).
  The row's check and the three tests whose wrappers came off are green (50 of 50 optimal
  multipliers give the optimum). Red as the row says, under a known issue with its assertions
  as they were: `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum`, 4 of 4 cases. **Found
  with the step, not named by the row** (the row now names them): the function gives a number
  where the formula has none on 3,365 of 20,000 wide problems and 235 of 3,000 in decimals
  (`theFunctionGivesANumberExactlyWhereTheFormulaHasOne`,
  `theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers`), and **what is dropped depends on the
  scale**: 11 of 600 problems scaled by powers of two give a bound in one scale and none, or
  another, in the other (`scalingByPowersOfTwoLeavesTheBoundAsItIs`; STB-03.3 asks in the
  engine's scaled space). All three under known issues, assertions kept.
  `findingB2ColumnsBuiltToCancelAreRefused` lost its wrapper (0 of 2,000 refused, 1,195
  before). Not run: the build with warnings as errors, the full suite, a mutation table. No
  Lean was added: the rule's statements were already there (`e19_drop_grows_with_cost`,
  `row_limit_is_the_tolerance`, `uncertain_zero_unsound`).
- **The review of STB-03.2 (Opus 5.5 · high, 2026-12-07; 12 findings, all open, none fixed at
  the owner's word: "do not fix now, document all that's undocumented with a failing test").**
  No defect of the code against the row; 5 test gaps, 6 sentences, 1 design proposal (the
  journal has the list). `Tests/ZTronLPCoreTests/DualBoundReviewFindingTests.swift` holds the
  failing tests, bare, in a suite of their own: **the full suite fails by them until the
  findings are decided** (`--filter DualBoundTests` still runs the step's suite alone; red run
  `handoff/redgreen-stb03/stb03.2-review-findings-red-run.txt`, 14 issues). Findings 6, 7, 8,
  9 (with the branch of 5c), 10 with 4, 11 and 12 each have one. Two of them are new about
  the rule: at a tolerance of 1 or more every finite multiplier of a row on a missing bound is
  dropped (1e300 gives a bound), and a row's multiplier that is dropped stays in `Aᵀy`, which
  puts the bound at 0 where the minimum is −50,000; taken as zero there too it gives the
  minimum (the review's proposal, not adopted, for the owner with item 13 (b)). Findings 1,
  2, 3, 5a, 5b, 5d have no failing test: only a changed function shows them. **The mutation
  run for them (at the owner's word, "Yes, run them"; `handoff/redgreen-stb03/stb03.2-review-mutants.py`
  and `.tsv`, eight changed functions against `--filter ZTronLPCoreTests.DualBoundTests`,
  about 6 s each, the source restored): seven pass the suite, one is caught.** Passing: a
  negative reduced cost dropped without being reported (1); a column's limit half as wide
  again, with 3,388, 236 and 11 where the comments say 3,365, 235 and 11 (3); a column's limit
  as the tolerance alone, the wrapper of `whatIsPassedOver…` recording 3 of its 4 cases (4);
  `<=` as `<` at the three limits at once (5a); `dropped = magnitude` at the three places at
  once (5b); a row's limit as the tolerance alone (5c); the test on a sum of dropped
  magnitudes that is not finite removed (5d). Caught: a row's multiplier below 2^-41 taken as
  zero (2), by two direct examples with a multiplier of 2^-60; the scaling test itself let it
  through with 12 of 600 moved, so the gap is shown for that test and not for the suite with
  this change. No test was added for any of them. Sentences that the review found false are still in the comments and in the
  paragraph above ("or another"; "before the wrappers" is not true of
  `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum`).
- **For STB-03.3.** `makeOutcome` holds y in the engine's scaled space and `lp` is the scaled
  copy: call `lp.dualBound(y:)` with the engine's own y before unscaling, on the problem with
  the true costs and the bounds the engine holds (`problemAsGiven()`), not on perturbed costs.
  Powers of two as scale factors leave the bound bit for bit the same (`scaling_invariance`,
  `scalingByPowersOfTwoLeavesTheBoundAsItIs`). The
  bound of a kept answer (§13.17 item 12 (a), `theAnswerKeptCarriesItsObjectiveAsItsBound`) is
  this step's to replace.
- **STB-03.3, built (2026-12-07, at the owner's request by id; by Fable 5.2 as the row names;
  review owed, Opus 5.5 · high).** `SimplexEngine.makeOutcome` reports
  `problemAsGiven().dualBound(y:tolerance:)?.bound` at the strategy's dual feasibility
  tolerance: the unscaled multipliers beside a problem before scaling, the engine's own beside
  its scaled copy. The test on `dualFeasible`, `costsPerturbed` and `artificialBounds` is
  gone, and the bound is computed for every status (it was `nil` unless `dualFeasible`).
  `Tests/ZTronLPSimplexTests/CheckedDualBoundTests.swift` (new): the row's check, with
  `.onStall` and `.always`. It was green before the change too
  (`handoff/redgreen-stb03/stb03.3-before-run.txt`): the row's check shows no defect of the
  old rule on these 30 problems. `theAnswerKeptCarriesItsObjectiveAsItsBound` turned red as
  planned (`stb03.3-after-run.txt`: bound −5010, optimum −510) and is now
  `theAnswerKeptCarriesACheckedBound`. `swift test --filter ZTronLPSimplexTests`: 186 tests,
  89 known issues, none failed; `--filter ZTronLPBranchAndBoundTests`: 143 tests, 30 known
  issues, none failed (both before the finding tests below were added). Not run: the build
  with warnings as errors, the full suite, the lint, the interior point's tests, a mutation
  table.
  - **Found with the step, each with a test (owner, 2026-12-07: "Tests first"; nothing is
    repaired).** Failing, bare, in a suite of their own (`CheckedDualBoundFindingTests`, 3
    tests, 7 issues; `handoff/redgreen-stb03/stb03.3-findings-red-run.txt`), as the review
    findings of STB-03.2 are kept: **the simplex test target now fails by them.**
    (1) `aDualFeasibleStopCarriesABoundUnderPerturbedCosts`: with `.always`, 24 of the 25
    stops the engine calls dual feasible carry no bound (each carried its objective before);
    of all stops, 1 of 66 has a bound (25 before), with `.onStall` 29 of 68 (28 before). The
    cause is not looked into; for STB-03.5 and STB-08. (2) `anInfeasibleOutcomeCarriesNoBound`:
    the outcome of an infeasible problem carries the bound 1 and the public analysis reports
    it beside `.infeasible` (through `SimplexEngine.swift:344` and `Simplex.swift:679`); no
    false claim, but it was `nil`: to decide. (3) `aFailureOfTheEngineCarriesNoBound`: a
    numerical failure of the engine (its certificate refused on demand) carries the bound 1.
  - **Confirmed, green (`CheckedDualBoundTests`):**
    `aDualFeasibleStopCarriesABoundWhenCostsAreNotPerturbed` (with `.onStall` no dual feasible
    stop is left without a bound); `anUnboundedOutcomeCarriesNoBound` (20 unbounded problems,
    both methods: none ends with a bound).
  - **For STB-03.5:** `NodeLPStrategy.swift:160` (the strong-branching probe) reads this
    bound at `.iterationLimit` and `.cutoff`; at a cutoff it used to be the objective and can
    now be `nil` or below the cutoff. Read in the code, not shown by a test.
  - **Review of STB-03.3 (Opus 5.5 · high, 2026-12-07; `handoff/review-stb03-3/report.md`): 7
    findings, none fixed; their tests are in the next item.** (1) **A defect of the step, a regression**: a
    crossover stopped during its face pass (`run`: a stop thrown by `drive` reaches `conclude`
    before `resetBoundsToProblem()`) proves its bound on the face problem; it is reported by
    `Simplex.postsolved` and kept by the interior point; before the step it was `nil`. The
    scenario §4.4 opens with. Read end to end, not executed. (2) No reader reads `dualBound`
    at `.optimal`: the kept answer's public bound is still its objective; "repaired" was taken
    out of the test's comment and of §13.17 item 12. (3) The cause of the 24 of 25:
    `restoreTrueData()` recomputes neither `y` nor `d`; `dualFeasible` is said of the perturbed
    costs. (4) The row's test checks soundness only and builds no wrong problem (no face, no
    bound changes, no presolve, c0 = 0). (5) Three comments no longer match. (6) To decide: in
    a whole solve the bound is proven on the presolved problem. (7) Cost: one pass more per
    `conclude`, some of it discarded.
- **STB-03.4, built (2026-12-07, at the owner's request by id; by Fable 5.2 as the row names;
  248 s; review owed, Opus 5.5 · high).** `InteriorPoint.solve`: an answer of `.noSolution`
  carries `original.dualBound(y:tolerance:)?.bound` (reported in the model's sense) of the
  duals the run holds, mapped back to the problem as given: at the iteration limit and at a
  stop the interior iterate's (`pre.expandDual(outcome.y)`; it carried no bound before);
  through a simplex that finishes the run and is stopped, the crossover's public duals when it
  has them and they give a bound, else the iterate's (`stoppedBound`,
  `checkedBound(ofDuals:on:)`). Computed on the problem as given, the answer's bound does not
  depend on the problem the stopped engine held (item 1 of the review of STB-03.3: a face);
  `analysis.crossover` still carries the simplex's own bound, which that item is about.
  `answer(forCrossover:)` is as it was. **Not changed:** an `.optimal` answer keeps its
  objective as its bound, also the interior solution returned beside a stopped crossover
  ("returning the interior solution"): whether §4.4 asks for the checked bound there is the
  same question as item 2 of that review.
  `Tests/ZTronLPInteriorPointTests/CheckedBoundTests.swift` (new):
  `aStoppedInteriorPointBoundIsValid`, the row's check with counts (43 of 60 runs stop at their
  limit, 31 with a bound; red before the change on the count, 0 of 43:
  `handoff/redgreen-stb03/stb03.4-before-run.txt`, `stb03.4-after-run.txt`);
  `aBoundThroughAStoppedCrossoverIsValid` (time limits over a stalled run, as
  `StoppedCrossoverTests`, whose `stallPlusAssignment` lost its `private`): green before and
  after; before, 2 of 34 runs stopped in the simplex carried a bound, after, all of them. Its
  count follows the clock (34 of 60 alone, 12 of 60 beside the other suites) and it expects at
  least one: on a loaded machine it could find none. Which duals gave each bound (the
  crossover's or the iterate's) is not counted. `swift test --filter ZTronLPInteriorPointTests`:
  69 tests, 8 known issues, none failed; the specification's lint exits 0. Not run: the build
  with warnings as errors, the full suite, `Scripts/lint.sh`, a mutation table. These notes
  and the line in `HANDOFF.md` were written after the step's snapshot.
  - **Tests of the review's findings (owner, 2026-12-07: "Tests first"; nothing repaired;
    `handoff/redgreen-stb03/stb03.3-review-findings-run.txt`).** Failing, in
    `CheckedDualBoundFindingTests` (6 tests, 15 issues, before the fix of finding 1 below):
    `aRunStoppedOnAFaceCarriesNoBoundOfTheFace` (finding 1, **shown by a run**: min −x1 − x2,
    x1 + x2 ≤ 1.5, 0 ≤ x ≤ 1, a face holding x1 at 0, the primal method stopped at its first
    iteration: the outcome and `Simplex.postsolved` carry the bound −1 where the minimum is
    −1.5; the same stop without a face raises nothing);
    `theAnalysisOfAKeptAnswerCarriesABoundAtMostTheOptimum` (finding 2: the analysis reports
    −10 where the optimum is −510, both methods);
    `aProblemUnboundedInsideTheDropLimitCarriesNoBound` (the second reader's case,
    `report-second-reader.md`: costs −1000 and 1000 − 1e-5 on x1 − x2 = 0, x ≥ 0, unbounded:
    the outcome and the analysis carry the bound 0, both methods; **a false bound, §13.17 item
    13 (b) reached through the engine**; the run ends as a numerical failure, its ray refused,
    not `.unbounded`). Green, in `CheckedDualBoundTests`, the cases finding 4 says the row's
    test lacks: `anOptimalRunsBoundIsItsObjective` (30 of 30 optimal runs on a scaled engine,
    both methods: the bound is the objective to 1e-7), `anOptimalNodesBoundIsItsObjective` (25
    nodes after a bound change that cuts the optimum off: the same). **Not shown:** that these
    two fail on multipliers read in the wrong space or on bounds of a node left out (no mutant
    was run); findings 5, 6 and 7 have no test; the face case through the interior point's
    public path was not run (the engine and `postsolved` only).
  - **Finding 1 of the review, fixed (owner, 2026-12-07: "Yes, fix 1").**
    `SimplexEngine.run` (`SimplexEngine+Driver.swift`) keeps `faceInPlace` while a face's bounds
    are in place; a `StopSignal` or a numerical `EngineFailure` caught while it is true calls
    `leaveFace()` (`resetBoundsToProblem()`, then `computePrimals()` when there is a factor)
    before `conclude`. The bound of such a run is then the checked bound of its multipliers on
    the problem, not on the face; a column the face held on one of its own bounds stays where
    it is (`nonbasicStatus` takes the nearest bound). `makeOutcome` is unchanged.
    `aRunStoppedOnAFaceCarriesNoBoundOfTheFace`: red before
    (`handoff/redgreen-stb03/stb03.3-review-findings-run.txt`, bound −1, minimum −1.5), green
    after with its assertions unchanged (`stb03.3-finding1-after-fix-run.txt`), now in
    `CheckedDualBoundTests`. After the fix: the simplex target, 196 tests, fails only by the
    five findings still open (`CheckedDualBoundFindingTests`, 5 tests, 13 issues; 89 known
    issues as before); the interior point's target, 69 tests, 8 known issues, none failed
    (with the files of the session building STB-03.4 as they stood). **Not shown by a test:**
    the failure path (an `EngineFailure` during the face pass), and a face that holds a column
    away from its own bounds (the point then moves and the basic values are computed again).
    Not run: branch and bound's target, the full suite, the build with warnings as errors, the
    lint. No Lean statement was added: the fix changes which problem the checked bound is
    computed on and adds no formula.
  - **Review of STB-03.4 (Opus 5.5 · high, 2026-12-07; `handoff/review-stb03-4/report.md`): 7
    findings, none fixed, none with a test.** No path found on which the bound passes the
    optimum beyond what STB-03.1 and STB-03.2 record. (1) The tests cannot see the three
    errors that could make the bound invalid (the sign of the result, the problem, c0): c0 is
    always 0, 2 of 20 instances maximize, nothing counts the bounds of those or the instances
    presolve changed. (2) Half of the changed paths never run (`.stopped`, the converged run
    with a stopped crossover and a violating point, a stop before the first iterate, presolve
    off, `crossover: .none`, the fall-back to the iterate's duals). (3) A stop during presolve
    or scaling still answers with no bound, against the row's "Built" text. (4), (5), (7)
    three sentences of the step are false: "holds y = 0" (a stop at the loop's first check
    holds the starting point's y), "A bound the simplex proved stays"
    (`InteriorPoint+StoppedCrossover.swift`), "any y gives a valid bound or none" (not beside
    the findings of STB-03.1 and STB-03.2). (6) To decide: the simplex's bound on the presolved
    problem is replaced, so a bound can be lost where the expanded duals meet an infinite bound
    of the original; the first source wins, not the larger bound.
  - **After the review of STB-03.4 (2026-12-08, at the owner's word: "close test gaps on Opus
    5.5 extra effort sub-agent, and correct documentation findings"): 6 of its 7 findings
    closed, 1 new finding, no line of the solver's code changed.**
    Documentation (3, 4, 5, 7), corrected: the comment above `stoppedBound` (y = 0 only until
    the starting point is computed; a stop in presolve or scaling holds no multipliers and has
    no bound), the doc comment of `checkedBound` ("valid or none" in exact arithmetic; the open
    findings of STB-03.1 and STB-03.2 hold for this bound too),
    `InteriorPoint+StoppedCrossover.swift` (the bound is not touched there, `solve` replaces
    it), the row's "Built" text. Item 3 was taken as documentation; the other reading, the
    bound of y = 0 for a stop in set-up, is a change of code and was not made.
    Test gaps (1, 2), closed by an Opus 5.5 · xhigh sub-agent (29 minutes, 294 tool calls):
    `Tests/ZTronLPInteriorPointTests/CheckedBoundTests+Gaps.swift`, eight tests in the suite
    `CheckedBoundTests`, all green on the code as it stands, none red, so no finding suite. No
    new count follows the clock: the stops are a cancellation raised from a progress event,
    `maxIterations`, a time limit of 0. They cover constants of both signs in both senses,
    models presolve changes (12 of 12), a model presolve shows unbounded (no bound at a stop),
    a stop during the iterations (default, `presolve: false`, `crossover: .none`), before the
    first iterate (the bound of y = 0 before the starting point, another valid bound after
    it), in presolve or scaling (no bound), a converged run whose crossover is stopped and
    whose point violates the problem, a stop in the finishing simplex. The two tests of the
    step gained counts only: 2 of their 31 bounds are of a maximizing model, none with a
    positive maximum; presolve changes 5 of their 20 models.
    Mutation runs, in a copy of the package because the session of STB-03.5 was building in
    this checkout (`handoff/redgreen-stb03/stb03.4-review-mutants.py`, which refuses the
    checkout, and `.tsv`; 25 to 28 s a run): the bound on the presolved problem (M1), the flip
    dropped (M2), c0 twice (M3), c0 not counted (M4), c0 with the wrong sign after the flip
    (M6), the presolved constant on top (M7) each pass the step's two tests (the gap, until
    now only suspected) and each fail the new ones. M5, the un-flip of the crossover's duals
    dropped, passes both.
    **New finding (8), open, no failing test yet: the branch of `stoppedBound` that reads the
    crossover's duals never runs.** `SimplexOutcome.hasDualPoint` is true at `.optimal` alone
    and `Simplex.postsolved` sets `dual` only then, so the record of a stopped simplex has
    none: through a stopped crossover the bound is the iterate's in every case, where the row
    says "the crossover's y, else the interior iterate's". Shown by M5, by
    `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals` (0 of 9 stops carry the
    crossover's duals; the bound equals that of a run stopped at `maxIterations` equal to the
    stall's iterations) and by the count added to `aBoundThroughAStoppedCrossoverIsValid` (0).
    The step's design and its review both read the branch as live. To decide with item 6.
    Not reachable by a seam, only by the clock: a stop inside the worker's init (the stop at
    the dense-column warning holds the same y = 0 and is tested) and the loop's very first
    check (the stop at the event of iteration 0 holds the same y).
    Met by the sub-agent, not established and not investigated: free runs answered
    `.infeasible` on constructed LPs whose bounds were scaled by 1e9 to 1e11
    (`constructedSuite`, seed 77: model 13 at 1e9, model 11 at 1e10); the scaled row bounds
    are rounded, so those models may no longer be feasible.
    Run by this session: `swift test --filter ZTronLPInteriorPointTests`, 77 tests in 22
    suites passed, 8 known issues. Not run: the whole suite, the build with warnings as
    errors. `Scripts/lint.sh` exits 1 by the file named in the next entry alone.
    **Finding 8, decided by the owner (2026-12-08; asked "the crossover's own y as the row
    says, or the iterate's as built?"): "Keep the iterate's".** The row now says the interior
    iterate's duals, with the decision beside it; the comments above `stoppedBound` and in
    `InteriorPoint+StoppedCrossover.swift` and the comments of the tests say the same.
    `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals` now asserts the iterate's bound at
    every stop in the finishing simplex, whether or not the crossover carries duals (9 of 9);
    before, it expected the bound of the crossover's duals wherever there were any, which was
    nowhere. Green before and after: `swift test --filter
    ZTronLPInteriorPointTests.CheckedBoundTests`, 10 tests passed. In the solver comments
    only: the code lines of `InteriorPoint.swift` are still the step's, so the lines of
    `stoppedBound` that would take a crossover's duals first are still there and never run.
    Asked whether to remove them, the owner answered "Leave them" (2026-12-08): they stay, and
    M5 passes every test by that decision. Should a stopped simplex ever report duals, the
    test above turns red. The mutant table and the recorded green run are of the tests before this
    change, and the copy of the package they ran in is stale by the comment. Item 6 is
    narrowed by the decision: there is one source now, so "the first source wins" is settled;
    what stays open is that the simplex's bound on the presolved problem is replaced and that
    a bound can be lost where the expanded duals meet an infinite bound of the original.
- **Beside the step, not repaired**: `Scripts/lint.sh` exits 1 on the tree
  (`handoff/redgreen-stb03/stb03.1-lint.txt`): `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift`,
  class `Heard` (an `NSLock`, rule C6, and `@unchecked Sendable` without `// INVARIANT:`, rule
  C3), added by the review fixes of STB-02.4 after that step's snapshot. No file of STB-03.1 is
  named. `EventRecorder` of the test support collects a listener's events without a lock.

- **STB-03.5, built (2026-12-07, at the owner's request by id; by Opus 5.5, this session's
  model, where the row names Fable 5.2 · xhigh; 185 s; review owed, Opus 5.5 · high).**
  `NodeLPResult.dualBound` (default `nil`) and `nodeBound(objective:parent:)`: an optimal
  node's bound is `min(objective, dualBound)`, the parent's bound without a checked one; the
  root's parent is −∞. `nodeResult` passes `SimplexOutcome.dualBound`, which is checked on
  `problemAsGiven()` and so holds the node's bound changes. In `TreeSearch` the node's bound is
  what the cutoff tests read, what a closed subtree hands over and what the children carry
  (`max(bound, probe)`). **For STB-03.6 and the review:** probes (`simplexProbe`: an optimal
  probe's objective), pseudocosts, estimates, the strong-branching objective and reduced-cost
  fixing (`NodeState.objective`) still read the unchecked objective; a pure LP's answer keeps
  its objective as its bound. An engine of the user's that gives no checked bound now proves
  only its root's −∞ and its probes' bounds: its gap stays open until the tree is exhausted.
  `CheckedNodeBoundTests.boundEventsNeverPassTheOptimum` was green before the change as well.
  - **Review (2026-12-08, Opus 5.5 · high, read-only; 7 findings, none fixed:
    `handoff/review-stb03-5/report.md`).** Defects: a `.cutoff` outcome closes the node at
    `cut`, decided by the unchecked objective (`TreeSearch.swift:195`); the `solution == x`
    leaf hands over `pointObjective` in place of the checked bound (`:258`); the pseudocost gain
    reads the inherited bound (`:215`). Deferred by the row: an optimal probe's objective becomes
    a child's bound. Not measured: the cost on healthy cases (an engine with no checked bound
    loses bound pruning; big-M columns). The row's check is green under five named mutations.
  - **Tests of the review's findings (owner, 2026-12-08: "Tests first"; nothing repaired;
    `handoff/redgreen-stb03/stb03.5-review-findings-run.txt`).** `ScriptedNodeEngine` and
    `ScriptedSearch` in `CheckedNodeBoundTests.swift`. Failing, in `CheckedNodeBoundFindingTests`
    (3 tests, 5 issues): item 1 hands over 1.9 where the checked bound is 1; item 2 hands over
    2.0 where it is 1; item 4 records the gain 1.5 where it is 0.5, and none under −∞. Green
    for item 6, in `CheckedNodeBoundRuleTests` (6 tests); no mutation run shows what they kill.
    `ZTronLPBranchAndBoundTests` fails by the three until items 1, 2 and 4 are repaired.
  - **Items 1, 2 and 4 fixed (owner, 2026-12-08: "Yes, fix them").** A `.cutoff` answer and
    an integral leaf hand over their checked bound, at most the cutoff; only a checked bound
    that reaches the cutoff goes through `closed`/`handedOver` (∞ under an objective step).
    The pseudocost gain is measured from `BranchRecord.parentObjective` (new), else the
    parent's state, else not recorded. Two more cases found while repairing, both under an
    objective step, each red then green. `ZTronLPBranchAndBoundTests`: 155 tests, 30 known
    issues, none failed. Open: items 3, 5, 6 (no mutation run), 7 (three sentences).
  - **Item 6, mutation run (owner, 2026-12-08: "Yes, run them";
    `stb03.5-review-mutants.py`, `.tsv`).** The five changes the review names, against the
    `CheckedNode…` suites: all killed (M1 by 7 tests, M2 by the root test, M3 by the
    no-checked-bound test, M4 by 3 tests, M5 by the simplex result test); the row's own check
    failed under none. About 7 s a run. Open: items 3, 5, 7.
  - **Item 7 rewritten (owner, 2026-12-08: "Yes, rewrite them").** Three comments
    (`BranchAndBound.swift`, the root stopped before its expansion; `TreeSearch.expand`'s
    `bound`; `NodeLPResult.dualBound`'s caveats), with two demonstrations green before and after
    (`CheckedNodeBoundWordingTests`). Open: items 3 (probes) and 5 (cost on healthy input, to
    measure).

- **STB-03.6, built (2026-12-08, at the owner's request by id; by Fable 5.2, as the row names;
  177 s; the group's closing review, Fable 5.2 · xhigh, run the same day).**
  `SearchTree.acceptedBound(_:incumbent:)`: `nil` and one warning for the search when a bound
  is above the incumbent's objective by more than `gap.slack(for:)`. The tree stores no proven
  bound: `partsBound` is the smallest bound of every part (open, in flight, closed unexplored),
  `provenBound` is `min(heldBound ?? partsBound, incumbent)`. `checkBound()` runs in `absorb`
  and in `offerIncumbent`, before the gap test; a refused bound leaves the proven bound where
  it was last accepted, at −∞ when the incumbent has come below that too. **Limits, for
  whoever builds on it:** slack cutoff only (`objectiveStep == 0`): under an objective step
  what is closed hands over `+∞`, so the parts left say nothing of the incumbent's own part;
  nothing is tested before the root is recorded. A search that ends while a bound is held
  reports that bound, which can be −∞ beside `.optimal` (the tree was exhausted). Not measured:
  how often it fires on real instances; an incumbent admitted within the feasibility or
  integrality tolerance can lie below a valid bound by more than the slack (big costs).
  Tests: `AcceptedBoundTests` (7, five red before the step); failing on purpose,
  `AcceptedBoundFindingTests.underAnObjectiveStepAnIncumbentBelowEveryPartIsWarnedAbout`.
  `ZTronLPBranchAndBoundTests`: 165 tests, 30 known issues, failing only by that one. Records:
  `handoff/redgreen-stb03/stb03.6-*.txt`. `Scripts/lint.sh` still exits 1 on `Heard`
  (`UnscaledResolveTests.swift`), not a file of this group, not repaired.
  - **The group's closing review (2026-12-08, Fable 5.2 · xhigh, read-only; 10 findings, 9
    new, none fixed, none with a test yet: `handoff/review-stb03-group/report.md`).** New
    defects, all where the layers meet in branch and bound: (1) under an objective step a tree
    run empty reports the incumbent's objective as its bound (`BranchAndBound.swift`, under
    `.complete`), whatever finite checked bound a `.cutoff` node or a leaf handed over; (3)
    `nodeBound` lets a weak checked bound replace a better bound the node came with, so the
    proven bound is not monotone; (4) a tree run empty is `.optimal` whatever its gap, and an
    engine with no checked bound ends every solved model with no bound under the slack cutoff;
    (8) with a best bound of −∞ `shouldDive` compares against NaN and no worker dives; (9) a
    probe stopped at its limit can record a pseudocost gain of zero. Of STB-03.6 itself: (2)
    the bound held after a refusal is not proven (the sound value is −∞); (5) seven changes the
    step's tests let through; (10) the warning's numbers are in the minimization form. **For
    whoever builds on STB-03: do not read the final `bound` of a search as proven under an
    objective step until (1) is decided.**
  - **The fix pass of the closing review (owner, 2026-12-08: a sub-agent on Opus 5.5 · xhigh
    that writes a red test for each finding, fixes each, a green test for what was found sound,
    a Lean proof for what was not sure; about 307k tokens, 54 minutes).** Nine of ten findings
    repaired, each red before and green after with its assertions unchanged
    (`GroupReviewFindingTests.swift`; records `handoff/redgreen-stb03/group-review-*`).
    **What changed, for whoever builds on the tree:**
    - `SearchTree.provenBound` is −∞ from the first refused bound to the end of the search
      (`boundRefused`; no bound is held, none is released: `verification/lean/AcceptedBound.lean`,
      `held_bound_is_no_bound`, `accepted_after_refusal_is_no_bound`).
    - Under an objective step `partsBound` is +∞ when every part is at or above the step
      cutoff, so the tree's own prunes and the workers' closes agree; the override of
      `BranchAndBound` under `.complete` is gone and the answer's bound is the tree's. Such a
      search now closes by `.gapReached` with its overtaken nodes still open, where it ran to
      `.complete` (two assertions of `SearchTreeTests` and `NodeLimitBoundaryTests` changed
      with it). The check runs under a step where an incumbent arrives
      (`check_at_an_arriving_incumbent_is_sound`), not where a node finishes
      (`absorb_check_unsound_under_step`).
    - `NodeLPResult.nodeBound` is `max(parent, min(objective, dualBound))`; a `.cutoff` node
      hands over `min(cut, max(node.bound, dualBound ?? node.bound))`
      (`verification/lean/NodeBound.lean`). The proven bound is monotone again.
    - `shouldDive` dives at a best bound of −∞. A probe's bound below the node's objective
      records no pseudocost. The warning reads in the model's sense (`SearchTree.init(flip:)`).
    **Open, the owner's (spec §13.17 item 14):** finding 4, not repaired: a tree run empty is
    `.optimal` whatever its gap (`OptimalAnswerFindingTests`, four tests failing on purpose; 47
    of 50 small random instances with an engine that gives no checked bound, none with the
    package's simplex); the cost of the −∞ after a tolerance trip; the pseudocost rule's cost.
    Not measured: node counts, real instances. `ZTronLPBranchAndBoundTests`: 219 tests in 49
    suites, 30 known issues, failing only by finding 4's four. (Finding 4 was repaired the
    same day: next entry.)
  - **Finding 4, repaired (owner, 2026-12-08: "Yes, build (b)").** A tree run empty with an
    incumbent is `.optimal` when its proven bound is within the gap and
    `.feasible(stoppedBy: .searchExhausted)` when it is not (`StopReason.searchExhausted`, new
    and public, in `Sources/ZTronLPCore/Solve/Status.swift`; the name is the session's choice).
    **For whoever builds on the tree:**
    - "Within the gap" is one function, `SearchTree.boundWithinGap`, used by `checkGap` and
      read at the end through `TreeSummary.boundWithinGap`: under the slack cutoff it is
      `bound ≥ cutoff`, not a second subtraction (for the incumbent 1.5 the two differ by a
      rounding: `aBoundHandedOverExactlyAtTheCutoffIsWithinTheGap`). It is false without an
      incumbent.
    - Only `.complete` with an incumbent changed. A search closed by its gap, by a limit, by a
      failure, or without an incumbent reports what it did before.
    - A node engine must pass its checked bound (`NodeLPResult.dualBound`) or its searches end
      `.feasible(stoppedBy: .searchExhausted)`: a wrapper that rebuilds a `NodeLPResult` and
      leaves the bound out is such an engine (`HeavyStateEngine` of the liveness tests was
      one; it now passes the simplex's bound).
    - After a refused bound the search cannot close by its gap: it runs its tree to the end
      and answers `.feasible`.
    - A `Portfolio` ranks the answer as any `.feasible`: not conclusive.
    **Tests:** `SearchExhaustedTests` (13: 9 red before, 4 green before and after),
    `OptimalAnswerFindingTests` green; three tests that asserted the old status follow, named
    in the journal; the older finding at a node (finding 4 of the closing review of group
    STB-01, still counted open there) is half gone: the answer is no longer called proven
    (`.feasible(stoppedBy: .searchExhausted)` without a bound), the node is still dropped. `ZTronLPBranchAndBoundTests`: 232 tests in 50 suites, 28 known issues,
    none failing; the facade, integration, test-support and liveness targets pass (the
    liveness target after its engine passed the bound through). Records:
    `handoff/redgreen-stb03/finding-4-*`.
    **Not run or measured:** the build with warnings as errors; the core, simplex, interior
    point and CP-SAT test targets; real instances (how often the package's checked bounds
    leave a gap there); node counts. No Lean (no new claim) and no mutation run.
    **Still open (spec §13.17 item 14):** the cost of the −∞ after a tolerance trip, which now
    also costs the `.optimal`; the pseudocost rule's cost.

## `Violation` and `SolveRecord.violation` (STB-04.1) — for STB-04.2, STB-04.3, STB-04.4, the owner

- `Violation` (`Sources/ZTronLPCore/Model/Violation.swift`): `bounds`, `rows` (both `var`),
  `init(bounds:rows:)`, `Sendable`, `Hashable` (synthesized), and the static constant
  `Violation.reportThreshold` (1e-6). Nothing reads the constant yet: STB-04.4's warning should
  read it and not a literal.
- `SolveRecord.violation: Violation?` is stored, the last parameter of the init, default `nil`.
  `violation` is a requirement of `SolutionAnalysis` with a default of `nil` in an extension;
  the extension of `AnalysisDecorator` forwards `base.violation`; `AnySolutionAnalysis` forwards
  `wrapped.violation`. So a decorator (also a generic one, also one of the user's) reports its
  base's violation through a concrete type, a generic parameter and an existential.
- The trap of the default: an analysis that conforms to `SolutionAnalysis` directly and wraps
  another one reports `nil` unless it forwards `violation` itself. In `Sources/` only
  `SolveRecord` and `AnySolutionAnalysis` conform directly.
- No engine fills the value at this step. Where a record is built or copied
  (`grep -n "SolveRecord(" -r Sources`; lines of the tree of `refs/steps/STB-04.1`):
  - with a point, and not through `Simplex.postsolved`: `Simplex.swift:217` (unbounded, with
    `primal: x`) and `:225` (a model presolve solves completely). Row STB-04.2 names
    `postsolved` only (`:708`); built as written, these two answers carry a point and no
    violation (review finding 2).
  - copied whole, the point then removed: `InteriorPoint.answer(forCrossover:)`
    (`InteriorPoint+StoppedCrossover.swift:23`) sets `primal`, `objectiveValue`, `dual` and
    `reducedCosts` to `nil` and would keep the simplex's `violation` once STB-04.2 fills it: an
    answer of `.noSolution` with no point and a violation (review finding 1; no row of the
    group names the function).
  - copied whole, the point kept: `InteriorPoint.swift:305` (`base = crossed.base`),
    `NodeLPStrategy.swift:319` (`record = simplex.base`).
  - the others, to be read by the step that fills them: `Simplex.swift:246`,
    `SimplexEngine.swift:348` (on the problem the engine holds), `InteriorPoint.swift:120`,
    `:171`, `:177`, `:275`, `:286`, `BranchAndBound.swift:238`, `CPSAT.swift:322`.
  - No place copies a record field by field; nothing reads a record by reflection.
- `CompiledLP.maxViolation(at:)` measures column and row bounds only: not integrality, and a
  coordinate of `+∞` under an upper bound of `+∞` counts 0 (the difference is NaN and `max`
  drops it). Comments that say more than that are review findings 3 and 5.
- Review (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-1/report.md`): 9 findings, none in
  the step's code. 1: above. 2: above. 3 to 7: sentences in the comments of `Analysis.swift`,
  `Violation.swift` and `ViolationTests.swift` that were too wide or would go stale at
  STB-04.2. 4 also: no row made STB-04.4 read the constant, and its warning is the simplex's
  alone. 8: four of the nine tests were green against the stub too. 9: the build with warnings
  as errors was not run.
- What became of it, at the owner's word (2026-12-08, asked "Should I correct the five comments
  and amend rows STB-04.2 to 04.4 now?": "Yes, do both"):
  - The comments of findings 3 to 7 are corrected, and no line of code changed. Two
    demonstration tests in `ViolationTests` (11 tests now) show what the corrected sentences
    say about `maxViolation`: a fractional value of an integer column counts nothing; a NaN
    coordinate counts `+∞` and an infinite one at its infinite bound nothing.
  - Rows amended (`handoff/amendments/amend_stb04_rows_review1.py`): STB-04.2 fills the two
    records of `case .solved` too, with a test on a model presolve solves (finding 2);
    STB-04.3 makes `answer(forCrossover:)` remove the violation with the point, its test
    written first and red (finding 1); STB-04.4 reads `Violation.reportThreshold` (finding 4).
  - Recorded as 4 fixed of 9 (3, 5, 6, 7). Findings 1, 2 and 4 stay open until their steps are
    built: when STB-04.2, 04.3 and 04.4 are done, record the review of STB-04.1 again. 8 and 9
    are open: one more run each (the stub with the threshold and the defaults changed; the
    build with warnings as errors), not run.
  - Between STB-04.2 and STB-04.3 a stopped crossover answers `.noSolution` with the simplex's
    violation and no point: the sentence "`nil` without a primal solution" of the protocol is
    false for that one step.
  - Open, for the owner: §4.3 says that a point which passes the relative rule with an absolute
    row violation above 1e-6 adds a warning; the rows build that warning in `Simplex` only
    (STB-04.4). An interior point answer without crossover, an incumbent of branch and bound
    and a CP-SAT answer get the record's `violation` and no warning.
- Runs: `handoff/redgreen-stb04/` (the stub, the red run, the green run, the Core target).
  `Scripts/lint.sh` exits 1 on the `NSLock` of `UnscaledResolveTests.swift:1633`, known (see
  the section of STB-03.1, "Beside the step, not repaired"); nothing of this step.

## The simplex fills `violation` (STB-04.2) — for STB-04.3, STB-04.4, the owner

- `Simplex.absoluteViolation(of:on:)` (internal, static, `Simplex.swift`) turns
  `CompiledLP.maxViolation(at:)` into a `Violation`. Three records carry it: the one
  `postsolved` builds, measured last (the block of the empty improving column can replace the
  point), and the two of `case .solved` in `solve`. STB-04.3's engines need the same two lines:
  lift the function into Core or repeat it there.
- **One departure from the row's first sentence, settled by the row's own test.** The simplex
  returns a point with an answer of `.infeasible` (where its run ended;
  `SimplexOutcome.hasPrimalPoint` is true except after a numerical failure). "Whenever a point
  is returned" and "an infeasible LP has `nil`" disagree there. Built as the test says: an
  answer of `.infeasible` has `primal` and no `violation`. Open, for the owner: spec §13.17
  item 15, shown by `demonstration_anInfeasibleAnswerReturnsAPointAndNoViolation`.
- Every other record of `postsolved` with a point has its violation, whatever the status: an
  unbounded answer, the iterate of a run stopped at a limit (which can exceed its bounds by
  much; `aPointThatIsNotAnOptimumCarriesItsViolationToo`).
- Not touched, because the row does not name it: `SimplexEngine.analysis(from:seconds:)`
  (`SimplexEngine.swift:348`) builds a record on the problem the engine holds, with a point
  and no violation. For STB-04.3 to read with branch and bound.
- As the notes of STB-04.1 foresaw, and not run here: `InteriorPoint` and `NodeLPStrategy` copy
  the simplex's record whole and now carry its violation; until STB-04.3 a stopped crossover
  answers `.noSolution` with that violation and no point.
- Runs (`handoff/redgreen-stb04/`): `stb04.2-red.txt` (10 expectations in the 3 tests written
  first), `stb04.2-green.txt` (4 of 4), `stb04.2-simplex-and-interior-targets.txt`
  (`ZTronLPSimplexTests` 200 tests, failing only in `CheckedDualBoundFindingTests`, 13 issues
  on `dualBound` and `bound`; `ZTronLPInteriorPointTests` 77 pass). No Lean (no new claim), no
  mutation run, no other target run, no build with warnings as errors, no lint run.
- Owed: the row's review (Opus 5.5 · high). Finding 2 of the review of STB-04.1 is built by
  this step; that review is recorded again when STB-04.3 and 04.4 are done.
- **The switch (the owner, 2026-12-08, on the departure above: "Can we build both, adding an
  enumeration parameter that switches between them, and then pick the row as default, and we
  will test what works best later").** `enum Simplex.InfeasiblePointViolation`: `.omitted` (the
  default, as built before: a point and no violation) and `.measured` (the violation of the
  point the run ended on). `Simplex.infeasiblePointViolation`, the last parameter of
  `Simplex.init`; `Simplex.postsolved` takes it as its last parameter, default `.omitted`, so
  `InteriorPoint.swift:411` and the tests that call `postsolved` are unchanged and get the
  default. Only `postsolved` reads it, and only for a status of `.infeasible`: an infeasible
  answer of a crossed bound (`Simplex.swift`, before presolve) has no point with either
  setting. For STB-04.3: an engine that builds its own `Simplex` (`NodeLPStrategy.swift:260`,
  `Tableau.swift:123`, `Automatic`) gets the default; nothing passes the setting on.
  Tests, written first: `onRequestAnInfeasibleAnswerCarriesTheViolationOfItsPoint` (red
  against the interface with its body missing: `stb04.2-switch-red.txt`),
  `theSwitchDefaultsToTheRowAndLeavesTheOtherAnswersAlone` (a control, green before and
  after). `stb04.2-switch-green.txt`: 6 of 6. `stb04.2-switch-simplex-and-interior-targets.txt`:
  202 and 77 tests, failing only in `CheckedDualBoundFindingTests` as before. Spec: the row,
  §13.17 item 15, Appendix A (`handoff/amendments/amend_stb04_2_switch.py`). Not designed: the
  measurement that decides which setting stays.

## The review of STB-04.2, and the other engines fill `violation` (STB-04.3) — for STB-04.4, STB-04.8, STB-08, the owner

- **The review of STB-04.2** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-2/report.md`;
  144k tokens, 4.3 minutes; run by the session asked for STB-04.3, because `step.py start`
  refused while it was owed and the owner chose "Review 04.2, then build"). 9 findings, no
  defect in the step's logic, recorded as 0 fixed; nothing repaired, no test added:
  - 1: with a scaled input and presolve off the violation is measured between two spaces, as
    the objective is (the known finding of `ScaledInputTests`); the value was not run.
  - 2 to 5, test gaps: "measured last" (only the withdrawn claim depends on the order, and no
    test reads its violation); "a record without a point holds none" is asserted nowhere; the
    records of `case .solved` are checked only where the value is (0, 0); the switch's control
    covers three kinds of answer, not a stop.
  - 6, 7, sentences: the protocol's "`nil` without a primal solution" can be read as the
    `primal` field or as a status with a solution, and item 15 of §13.17 says it would change
    only under `.measured`; the enum's doc comment says more than is checked ("which has no
    feasible point") and does not say that a crossed bound returns no point.
  - 8: because a `#require` ends a test at its first failure, parts of the tests were never
    seen red (the unbounded record of `case .solved`, 9 of 10 instances, `presolve: false` of
    the switch).
  - 9, a design question: under an incremental warm start the violation is measured on the
    problem with the bound changes applied; the doc sentences say "as it was given to `solve`".
- **Built by STB-04.3** (159 s in the journal, tests first):
  - `Violation.init(of:on:)`, `package`, in `Violation.swift`: the two measures of
    `maxViolation`. `Simplex.absoluteViolation(of:on:)` does the same and was left (the row
    does not name the simplex): two copies of two lines.
  - `InteriorPoint`: the four records it builds with a point carry the violation, measured on
    `original` (`problem.relaxed()`: the same bounds and rows): the two of `case .solved`, the
    "unbounded" of an improving empty column after the iterations, and `interior`. A record
    copied from the crossover's simplex keeps the simplex's value, measured on the same
    `original` (`runCrossover` passes it to `postsolved`).
  - `InteriorPoint.answer(forCrossover:)` sets `violation` to `nil` when it turns
    `.feasible(stoppedBy:)` into `.noSolution`: finding 1 of the review of STB-04.1 is built.
    That review is recorded again when STB-04.4 is done too.
  - `BranchAndBound`: `finished` measures the incumbent on `problem`, the one handed to
    `solve`, not on `lp` (the copy with bounds tightened by the bound-only presolve).
  - `CPSAT`: the record's point, on the problem as given.
- **What the row leaves, shown as it is.** `BranchAndBoundAnalysis.root` is the node engine's
  analysis. With the simplex as node engine it is built by
  `SimplexEngine.analysis(from:seconds:)` on the problem the engine holds: a point and no
  violation (`demonstration_theRootAnalysisOfBranchAndBoundHasAPointAndNoViolation`, green).
  With the interior point as node engine and a root that engine solves, it is the interior
  point's own analysis of `lp`, the copy with tightened bounds (`NodeLPStrategy.swift:313`),
  and carries a violation measured on that copy; when the dual simplex solved the root
  instead, it is again the record of `SimplexEngine.analysis(from:seconds:)`, without one
  (`record = simplex.base`). Whether a root carries one, and measured on which problem, is
  open, for the owner. (Corrected after the review of the step, finding 2: this bullet said
  "a point and no violation" of every root.)
- **Two test gaps of this step, not closed.** (a) Every engine answer of `ViolationRecordTests`
  measures (0, 0): printed once by a throwaway test, removed (the interior point without
  crossover returns (3.0000000002927165, 3.25e-09) on the small model, inside its bounds). So
  the tests tell a measured value from `nil`, not from a constant (0, 0), as finding 4 of the
  review of STB-04.2 says of the simplex's; only `aStoppedCrossoverHasNoViolation` holds a
  non-zero value. (b) No test sees which problem branch and bound measures on: a feasible
  incumbent measures the same on both.
- **For STB-04.8 and STB-08.3**: an interior point answer without crossover now has
  `violation`; the warning of §4.3 is still the simplex's alone (STB-04.4), as the notes of
  STB-04.1 say.
- Runs (`handoff/redgreen-stb04/`): `stb04.3-red.txt` (23 expectations in 3 tests; the tests
  compile against the tree before the step, so no stub), `stb04.3-green.txt` (6 of 6),
  `stb04.3-interior-optimizer-cpsat-targets.txt` (78 with 8 known issues, 52, 115 tests, all
  pass), `stb04.3-branch-and-bound-target.txt` (232 tests with 28 known issues, pass). Not
  run: `ZTronLPSimplexTests`, `ZTronLPCoreTests` (their sources changed only by the new
  initializer), the build with warnings as errors, the lint, any mutation. No Lean: no new
  mathematical claim.
- Owed: the row's review (Opus 5.5 · high).
- **The review of STB-04.3** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-3/report.md`;
  210k tokens, 6.8 minutes; at the owner's word, "Yes, run it"). 6 findings, no defect in the
  logic of the step, recorded as 0 fixed; nothing repaired, no test added:
  - 1, a test gap: no test asserts `violation == nil` on an answer without a point of branch
    and bound, CP-SAT or the interior point end to end (only `primal.map` keeps them `nil`).
  - 2, **a sentence of mine that is too wide**, above and in the row: "`root` has a point and
    no violation" holds for the simplex engine only. With `BranchAndBound(engine:
    InteriorPoint())` and a root the interior point solves, `root` is that engine's own
    analysis of `lp` (`NodeLPStrategy.swift:313`) and carries a violation measured on `lp`, the
    copy with tightened bounds, beside `base.violation` measured on `problem`. Not corrected
    here; the demonstration test runs the simplex engine only.
  - 3, test reach: `case .solved` returns before `crossover` is read, so the loop over
    `[.lite, .none]` repeats one path, and `alone` and `beside` reach the same line; the
    branch that returns the interior solution after a crossover that did not end optimal
    (`InteriorPoint.swift:330-334`) is reached by no test.
  - 4, in the step's code, low: on the pure-LP path `finished` now reads `rootX`; a root point
    of the wrong length, from a user's `NodeLPStrategy` that breaks its contract, traps in
    `maxViolation` where it was passed on unread. The tree path is guarded
    (`IncumbentRule.admits`). Crash or refuse: the owner's decision.
  - 5: `README.md:264-266` still names eight fields of a record (stale since STB-04.1).
  - 6: `InteriorPoint+StoppedCrossover.swift:17` is 161 characters long (my edit).
  - Known items as they carry over, read and not run: the mixing of two spaces on a scaled
    input reaches the interior point whenever presolve removes nothing, and branch and bound
    always; an "infeasible" from the crossover gives the interior point's public answer a
    point and no violation, and `InteriorPoint` has no switch to ask for `.measured`; with
    every value (0, 0), a swap of `bounds` and `rows` in `Violation.init(of:on:)` would pass.
- No review is owed in the group now: STB-04.4 can start.
- **After the review of STB-04.3, at the owner's word** (asked "Should I correct the three
  sentences (2, 5, 6) and close the test gaps (1, 2, 3) with an Opus 5.5 · xhigh sub-agent?":
  "Yes, do both"). Recorded as 4 fixed of 6 (1, 3, 5, 6).
  - Sentences, by the session, no line of code changed: the bullet above and the row's
    sentence about `root` (finding 2); `README.md`, the rows of `SolutionAnalysis`,
    `SolveRecord` and `AnalysisDecorator` name nine fields, `violation` among them (5); the
    comment of `answer(forCrossover:)` re-wrapped (6).
  - Test gaps, by one Opus 5.5 · xhigh sub-agent, tests only (205k tokens, 13.5 minutes):
    `ViolationRecordTests` has 6 tests, `StoppedCrossoverTests` 2. New:
    `anAnswerWithoutAPointHasNoViolation`,
    `demonstration_withTheInteriorPointEngineTheRootAnalysisCarriesAViolation`,
    `theInteriorSolutionKeptAfterAStoppedCrossoverCarriesItsViolation`,
    `aCrossoverStoppedAtAFeasibleVertexIsAnsweredWithoutAPointOrViolation`; the scan of time
    limits asserts "no point, no violation" for every answer and prints how many answers were
    a stopped crossover (30 to 35 of 60 on my three runs, 10 or 11 at a feasible vertex);
    `theInteriorPointsOwnRecordsCarryTheirViolation` lost its loop over crossover settings.
  - Mutants, in a copy of the package (`handoff/redgreen-stb04/stb04.3-review-mutants.py`,
    `.tsv`): M1 (branch and bound) and M2 (CP-SAT) measure the zero point when there is none,
    M4 drops the violation of the interior solution kept after a stopped crossover: all three
    pass the step's tests and are killed by the new ones. M3 (`answer.violation = nil`
    removed) was killed by the step's unit test and is now killed end to end without a clock.
  - Checked by the session afterwards: `Sources/` equals the step's snapshot except the
    re-wrapped comment; the two suites green on three runs
    (`stb04.3-review-gaps-run.txt` is the sub-agent's); `ZTronLPOptimizerTests` 55 tests and
    `ZTronLPInteriorPointTests` 79 (8 known issues) pass
    (`stb04.3-review-gaps-interior-optimizer-targets.txt`). The mutants were not re-run by
    the session; the table is the sub-agent's.
  - **A way to stop a solve at a chosen place without a clock**, for later tests: a
    cancellation raised inside `SolveContext.progress` at a chosen event
    (`withUnsafeCurrentTask { $0?.cancel() }`), the solve run in a `Task` of its own so that
    the test is not cancelled. The run sees it at its next check, within 64 ticks (the longest
    stride of `WorkGate`), so the stage that follows must be at least that long.
  - Still open. 2: whether a root analysis carries a violation and on which problem (the
    owner's); which problem the interior engine's root is measured on is shown by no test
    (both measures are (0, 0) on the test's model; by reading only). 4: a root point of the
    wrong length from a user's node engine traps (crash or refuse: the owner's).
    The two gaps of the step itself are as they were, except that one test now holds a
    non-zero value (about 8.9e-16 on the rows, in
    `theInteriorSolutionKeptAfterAStoppedCrossoverCarriesItsViolation`): the engine answers of
    the row's test still measure (0, 0), and no test sees which problem branch and bound
    measures on.
  - **Found in the pass, not chased, no test:** in the scan of time limits some answers of
    `InteriorPoint` are `.noSolution` and carry a point (on two of my three runs the stopped
    crossovers outnumber the answers without a point: 35 against 32, 34 against 33). The
    sub-agent's reading, not checked: the finishing simplex's own record of
    `.noSolution(stoppedBy:)` holds the iterate it stopped on, and `answer(forCrossover:)`
    passes every record but `.feasible` on unchanged. It depends on the clock. Whether an
    answer of `.noSolution` may hold a point is for the owner (README §2.5).

## The warning of an accepted point above the threshold (STB-04.4) — for STB-04.5 to 04.8, STB-08, the owner

- **Built** (124 s in the journal, tests first; asked for by the owner by id):
  - `CompiledLP.roundingFloors(at:)` (public): per row `4·ulp` of the sum of the magnitudes of
    the row's terms. The sum itself is `CompiledLP.rowTermMagnitudes(at:)` (`package`, new;
    read by the warning's test of the relative rule, not by `unscaledViolation`, which has its
    own loop: the rule is written twice, review finding 10):
    STB-04.6 and 04.7 ("under `4·ulp` of the row's terms", "the largest rounding floor") can
    read either. A row with no term, or at the origin, has `4 * Double.leastNonzeroMagnitude`,
    not 0. A sum that is not finite gives NaN (`ulp` of an infinity; printed once by a probe,
    asserted by no test).
  - `Simplex.roundingFloorWarning(for:violation:on:tolerances:)` (internal, static): `nil`
    unless the record has a violation, both its measures are finite, `rows` is above
    `Violation.reportThreshold`, and the point is inside the relative rule on the problem as
    given (every column bound and every row bound within `primalFeasibility` × max(1, t), the
    primal measure of `unscaledViolation`). The early exit on `rows` makes it cost nothing for
    an answer under the threshold. The text names the row with the largest excess, the
    excess (the record's `violation.rows`) and that row's floor, and contains "rounding floor".
  - Where it is added: the two records of `case .solved` in `Simplex.solve` (through `warn`:
    record and listener), and `postsolved`, through the new last parameter
    `relativeRule: Tolerances? = nil` (record only, last of the warnings). `solveReduced`
    hands `tolerances`. A caller that hands nothing gets the record as before.
- **The test model**, for STB-04.7 and STB-08: x and y fixed at 1, the row 1e12·x − 1e12·y ≥ b.
  The activity is exactly 0, so the point (1, 1) misses the row by exactly b, and the floor is
  2⁻¹⁰. For b = 1e-3 presolve solves the model completely and answers "optimal"; without
  presolve the engine answers "optimal" in 0 iterations; the interior point answers "optimal"
  too (a probe before the step, removed). In exact arithmetic the model is infeasible: the
  relative rule (2e5 for this row) is what lets it pass, and the warning is now what says so.
- **How the row was read** (in the row too): "inside the relative rule" is the whole point's
  primal side, so a point outside the rule at any bound has no warning whatever its violation;
  a record without a violation has none. A point inside the rule gets it whatever the status:
  a run stopped at a primal feasible point does, and a kept near miss can, beside its own
  warning, when it is inside the rule on the problem as given (review finding 9: the row gave
  both as examples of points outside the rule).
- **Open, for the owner** (no code for it): the interior point's crossover calls `postsolved`
  without `relativeRule`, so `InteriorPoint()`'s record, which is the simplex's, has the
  violation and no warning; one argument at `InteriorPoint.swift:414` would add it. With the
  interior point without crossover, branch and bound and CP-SAT this is the open item of the
  notes of STB-04.1. And: the warning `postsolved` adds does not reach a progress listener
  (as its two other warnings), the one of `case .solved` does.
- **Shown by no test:** which warning reaches a listener; that the source reads the constant
  (a literal 1e-6 passes the tests); the unbounded record of `case .solved` with the warning;
  the expectations that pass against the stub were never red: those of "no warning", and
  also the status, point and violation of the row's test, the presolve outcome,
  `warnings.first == "before"`, the absent names and `rows == 2e-3` of the test of several
  rows, the count, the cancelled activity and the two sign lines of the Core test (corrected
  after the review, finding 11: this named only the first).
- Runs (`handoff/redgreen-stb04/`): `stb04.4-red.txt` (a compile stub with the interface:
  29 expectations in 5 tests, 8 in the Core test), `stb04.4-green.txt` (5 of 5, 12 of 12),
  `stb04.4-simplex-core-interior-targets.txt` (207 tests failing only in
  `CheckedDualBoundFindingTests`, 512 failing only in `DualBoundReviewFindingTests`, 79 pass).
  Not run: the build with warnings as errors, the lint, any mutation. No Lean: a definition
  and a comparison, no new claim.
- The review of STB-04.1 is recorded again, as its notes planned: findings 1, 2 and 4 are built
  by STB-04.3, 04.2 and this step, so 7 fixed of 9; 8 and 9 stay open.
- **The review of STB-04.4** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-4/report.md`;
  157k tokens, 30 tool calls, 6.5 minutes; at the owner's word, "Yes, run it"; no other session
  was running it). 12 findings, recorded as 0 fixed; nothing repaired, no test added:
  - 1, **at an edge of the step's reading, for STB-04.7 and STB-08 too**: presolve accepts a row
    with no active column left within `feasibility * (1 + rowShift[i])`
    (`PresolveWorkspace.swift:554`), wider than the warning's `tolerance * max(1, t)`. A model
    presolve solves completely with a row missed by an amount between the two is returned
    optimal with `violation.rows` above the threshold and no warning: x fixed at 1 and
    10·x ≥ 10.00000105 (the excess is 1.05e-6, at most 1.1e-6, above 1e-6). Without presolve
    the same model goes to the second run and a kept near miss with its own warning. Read and
    computed, not run. The comment at `case .solved` says the relative rule let the row pass.
  - 2 to 7, test gaps, each with a mutant that would pass (none was run): the floor of row 0
    printed for every row; the largest relative excess named instead of the largest absolute
    one; the column allowance without max(1, |x_j|); the row allowance from Σ|a_ij| (every
    warned point is (1, 1)); `Tolerances()` at either call site; the reduced problem and
    `outcome.x` handed to the function in `postsolved` (only an identity presolve is run); the
    unmasked violation of an infeasible answer; `worst + floor` printed (a substring match).
  - 8, at an edge, not shown reachable: an infinite coordinate at an infinite upper bound
    passes the warning's column test, where `unscaledViolation` counts any value that is not
    finite as violating everything; at an infinite lower bound the function returns `nil`.
  - 9, 10, 11, **sentences of mine in the row**: the examples of reading (1) are too wide (a
    run stopped at a primal feasible point gets the warning; a kept near miss can be inside
    the rule on the problem as given); "which the relative rule reads too" is false of
    `unscaledViolation`, which has its own loop, so the rule exists in two copies; other
    expectations than those of "no warning" were never red.
  - 12, cost on the warning path only: `roundingFloors(at:)` recomputes the sums that
    `rowTermMagnitudes(at:)` just made, and `names.row` materialises every name.
  - Also: a row whose sum of magnitudes is not finite has a floor of NaN, and the text would
    print it.
  - Found sound by the reviewer, by reading: the literals of the tests, `worst` equal to the
    record's `violation.rows` for finite input, one warning per record at every return with a
    point, `postsolved` unchanged without `relativeRule`, no literal 1e-6 in the source.
- No review is owed in the group now: STB-04.5 can start.
- **After the review of STB-04.4, at the owner's word** (asked "Should I correct the three
  sentences and have one Opus 5.5 · xhigh sub-agent close the six test gaps and write failing
  tests for findings 1 and 8?": "Yes, do both"). Recorded as 9 fixed of 12 (2 to 7, 9 to 11).
  - Sentences, by the session, no line of code changed: the row's three sentences and three
    places above (`handoff/amendments/amend_stb04_4_review_sentences.py`).
  - Tests, by one Opus 5.5 · xhigh sub-agent, tests only (279k tokens, 95 tool calls,
    17.8 minutes; quoted 250k and 20): `RoundingFloorWarningTests` has 17 tests, `ViolationTests`
    13. New helpers there for later steps: `named(columns:rows:)`, `sized(_:value:)`,
    `warning(at:on:)`, and `numbers(in:)`, which reads the numbers of a text whole.
  - Mutants M1 to M9, in a copy of the package (`handoff/redgreen-stb04/
    stb04.4-review-mutants.py`, `.tsv`): each passes the step's five tests and the Core test,
    each is killed by the new tests. Not run again by the session.
  - **Findings 1 and 8 are failing tests**, bare, in `RoundingFloorWarningFindingTests`
    (`Tests/ZTronLPSimplexTests/`, 2 tests, 3 failing expectations;
    `stb04.4-review-findings-red.txt`): `ZTronLPSimplexTests` now fails by them too. Their
    repair is the owner's.
  - **Finding 1, as run, is wider than the review said.** x fixed at 1, 10·x ≥ 10.00000105:
    with presolve "optimal", `violation.rows` 1.0499999998359044e-06, no warning; without
    presolve "infeasible", with a dual ray that passes `farkasCheck`, no violation, no warning
    (`demonstration_withoutPresolveTheModelOfFinding1IsAnsweredInfeasible`). The two settings
    disagree on the status, not only on a warning: presolve's empty-row tolerance,
    `feasibility * (1 + rowShift[i])`, against the engine's. For STB-08 and the owner.
  - What the review's brief got wrong, found by running: presolve keeps the names of the rows it
    keeps, so a warning measured on the reduced problem names the right row unless another row
    is the worst there (the test adds the row `echo` for that); at a tolerance of 1e-16 the
    large-term model is "infeasible" without presolve, so the review's test for finding 4
    would have killed nothing (1e-5 is used).
  - Shown by no test: a kept near miss that is inside the rule on the problem as given (no
    model at hand: the kept answers of `KeptAnswerTests` are dual near misses whose row holds).
  - **Noticed by the sub-agent, not chased, no test** (its probes, deleted): (a) at a
    tolerance of 1e-16 the large-term row with a bound of 1.5e-4 is "optimal" with the warning
    under presolve and "infeasible" without it (the test of finding 6 shows the second half
    only); (b) at 1e-5 without presolve the answer of the one-row model also carries a warning
    "a violation of 9.09e-07 remains … ill-conditioned"; (c) at 1e-16, a bound of 5e-5, no
    presolve: "the optimal basis is ill-conditioned (condition estimate 1.0)"; (d) on x in
    [0, 1], y in [1, 2], 1e12·x − 1e12·y ≥ 1e-3 the dual method returned
    x = 1.0000000000000009, above its upper bound of 1. Put to the owner.
  - Checked by the session: the 101 files of `Sources/` in `refs/steps/STB-04.4` are
    byte-identical in the checkout (two `.DS_Store` files besides); `ZTronLPSimplexTests` 221
    tests, failing only in `RoundingFloorWarningFindingTests` (3 issues) and
    `CheckedDualBoundFindingTests` (13); `ZTronLPCoreTests` 513, failing only in
    `DualBoundReviewFindingTests` (14) (`stb04.4-review-gaps-simplex-core-targets.txt`); the new
    tests and the finding tests read.
- **The four things noticed, as tests** (the owner, 2026-12-08: "Yes, write them"; by the
  session, no agent, no line of code changed; all four reproduced first by a probe, removed).
  They are not review findings: the review stays at 9 fixed of 12.
  - Three findings, bare failing tests in `LargeTermRowFindingTests`
    (`Tests/ZTronLPSimplexTests/`, new; 8 failing expectations, their other expectations pass;
    `handoff/redgreen-stb04/stb04.4-noticed-red.txt`). `ZTronLPSimplexTests` fails by them too.
    - `theStatusOfAModelDoesNotDependOnPresolve`: x fixed at 1 with 10·x ≥ 10.00000105 at the
      default tolerances, and the large-term row missed by 1.5e-4 at a tolerance of 1e-16, are
      "optimal" with presolve and "infeasible" without, with both methods. Presolve's rule for
      an emptied row is `feasibility * (1 + rowShift[i])`; why the engine refuses the row was
      not traced. **For STB-08 and for the presolve groups.**
    - `aViolationThatNothingCanMoveIsNotBlamedOnConditioning`: two fixed columns, the basis is
      the row's logical column, 0 iterations; at a tolerance of 1e-5 without presolve
      `refine` adds "a violation of 9.09e-07 remains that pivoting at tighter tolerances
      could not remove: the problem is ill-conditioned" (`SimplexEngine+Driver.swift:768`).
    - `aBasisWithAConditionEstimateOfOneIsNotCalledIllConditioned`: at a tolerance of 1e-16
      `warnIfIllConditioned` (`SimplexEngine+Driver.swift:936`) tests κ·ε·10 against the
      tolerance, so every basis is warned of, this one with "condition estimate 1.0".
  - One demonstration, green, in `RoundingFloorWarningTests` (18 tests now):
    `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound`. x in [0, 1], y in [1, 2],
    1e12·x − 1e12·y ≥ 1e-3, costs (1, 1): "optimal" with x = 1.0000000000000009 with both
    methods, with and without presolve; `violation.bounds` is that excess (8.9e-16, inside the
    tolerance) and the row has the warning. Not only the dual method, as the sub-agent's line
    said. With other costs the probe saw (1, 1) and (1, 0.999999999999999) too; not in the test.
  - Run: `ZTronLPSimplexTests` 225 tests, failing only in `LargeTermRowFindingTests` (8
    issues), `RoundingFloorWarningFindingTests` (3) and `CheckedDualBoundFindingTests` (13)
    (`stb04.4-noticed-simplex-target.txt`); the 101 source files still equal
    `refs/steps/STB-04.4`.

## Error-free sums and products (STB-04.5) — for STB-04.6 to 04.8

- **Built** (81 s in the journal, tests first; asked for by the owner by id):
  `Sources/ZTronLPNumerics/DoubleDouble.swift`, all three `package`:
  `twoSum(_:_:) -> (sum:, error:)`, `twoProduct(_:_:) -> (product:, error:)`, and
  `struct CompensatedSum: Sendable` with `init()`, `add(_:)`, `addProduct(_:_:)`, `value`.
  A file that imports `ZTronLPNumerics` writes `var r = CompensatedSum()`, `r.addProduct(a, x)`
  per term, `r.value`. The private `CompensatedSum` of `FarkasCertificate.swift` is the same
  sum under `add(_:times:)` and is not replaced; `DualBound.swift` keeps its `NeumaierSum`.
- **Traps for STB-04.6 and 04.7:**
  - A term that is not finite, or a sum or product that overflows, leaves `value` not a
    number, where a plain loop has an infinity or no number either (a NaN term, the two
    infinities together; corrected after the review, finding 5). A residual read through
    `max`, or compared with
    `<`, passes a NaN over: `‖r‖∞` and "falls by a factor of 4" must say what they do with it.
  - `value` is not exact: `low` is a plain sum. On a row whose terms cancel to the last digit
    it is the sum as if in about twice the precision, not the rounding of the exact sum.
    That is Ogita, Rump and Oishi's bound for their Sum2, which `add` is; `addProduct` is
    their Dot2 but for the order of the two errors of a step, so their bound is cited for
    the kind of accuracy and is not this file's to the letter; nothing of it is tested here
    (corrected after the review, finding 6).
  - Nothing is `@inlinable`: from `ZTronLPSimplex` each term is a call into another module.
    Not measured.
  - `twoSum` at the very top of the range has a finite sum and an error that is not a number
    (−3·2^970 and the largest double, in that order), and a `CompensatedSum` that is handed
    the two in that order has no number, though the plain sum is finite (added after the
    review, finding 5). No solver number is near it; it is a test because the file says
    where exactness ends.
- **Tests** (`Tests/ZTronLPNumericsTests/DoubleDoubleTests.swift`, new, 9): the row's
  `errorFreeSums`; `twoSum` and `twoProduct` on 2,000 pairs of whole numbers each, compared in
  `Int`; `aSumOfProductsKeepsWhatEachProductRoundedAway`; `anEmptySumIsZero`; four tests of
  where exactness ends.
- **Shown by no test:** no mutation was run. Never red, because they pass against the stub:
  `anEmptySumIsZero`, the lines on the plain loops, the rounded sums and products themselves,
  `below.error == 0`, the two counts, the line that adds the terms in cancelling pairs.
- Runs (`handoff/redgreen-stb04/`): `stb04.5-red.txt` (18 expectations in 8 tests),
  `stb04.5-green.txt` (9 of 9), `stb04.5-numerics-target.txt` (97 tests in 10 suites pass).
  Before the step, in the scratchpad only: the tests and the file compiled together as a
  script, 38 checks, none failing. That run is what showed the sentence first drafted for
  `twoSum` ("exact whenever the sum is finite") to be false at the top of the range.
- Not run: the build with warnings as errors, any mutation. `Scripts/lint.sh` fails as before
  the step, on `UnscaledResolveTests.swift` (rules C3 and C6), and names neither new file.
  No Lean: no claim over the rationals.
- **The review of STB-04.5** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-5/report.md`;
  129k tokens, 14 tool calls, 8.1 minutes, quoted 130k and 5; at the owner's word, "Yes, run
  it"; no other session was running it). 8 findings, none a defect of the code; recorded as
  0 fixed; nothing repaired, no test added. The reviewer ran no Swift: its numbers are from a
  model of the file and the nine tests in Python, in exact fractions, which reproduced the
  counts 361 and 145 and the first failing pairs of the red run.
  - 1 and 3, test gaps, each with a surviving mutant (computed, not run): every rounding
    error that reaches `CompensatedSum` in the tests is positive, zero or not a number, so
    `low += error.magnitude` passes at line 52 and at line 58; below the floor of `twoProduct`
    only a rounded amount of zero is tested, so an error forced to 0 below 2^-968 passes.
  - 2: "or with a factor of zero" has no test; the row's "each with its test" is false of it.
  - 4 to 6, **sentences of the file, the row and the list of traps above**: the floor 2^-968
    is sufficient and not necessary (2^-969 would do; a product of 2^-1000 can be exact),
    "exactly when" reads in both directions, a factor of zero beside an infinite one gives no
    number; "where a plain loop has an infinity" is false for a term that is not a number and
    for the two infinities together; a `CompensatedSum` can be not a number over finite terms
    whose plain sum is finite (−3·2^970, then the largest double; it needs a term of exactly
    the largest magnitude, by the reviewer's argument); the sum is not the paper's Dot2 to the
    letter (the product's error and the sum's error go to `low` one after the other), so the
    bound cited above is the paper's for its own order, not this file's. The same sentence
    stands in `FarkasCertificate.swift:28`, written before this step.
  - 7 and 8, comments of the test file: "Counted on the numbers, not on the function" is
    false (lines 69 and 91 read the function's own sum and product, and `Int(_:)` of a NaN
    would trap); the header's "compared in `Int`" is not true of the row's own test.
  - **For STB-04.6 and 04.7 the reviewer found nothing beyond the traps above** and finding 5.
  - Read again by the session, by reading: all eight hold; the reviewer's counts and its
    example for finding 6 were not recomputed. `Sources/` (102 files) and the test file still
    equal `refs/steps/STB-04.5`.
- **After the review of STB-04.5, at the owner's word** (asked "Should I correct the sentences
  and close the three test gaps myself, with no agent (about 10 minutes)?": "Yes, do both").
  By the session, no agent. Recorded as 8 fixed of 8.
  - Sentences: the comments of `DoubleDouble.swift` (the floor, the factor of zero, what a
    plain loop has, the order of Dot2, "double-double"), the header and one count of the test
    file, the row and three traps above (`handoff/amendments/amend_stb04_5_review_pass.py`).
    No line of code changed in `Sources/`: the file differs from `refs/steps/STB-04.5` in
    comment lines only, and the other 101 source files equal it. In the test file the two
    counts now read `a + b` and `a * b`, as their comment said, where they read the
    function's own sum and product.
  - Tests, 7 new, green (`DoubleDoubleTests` has 16): `aNegativeRoundingErrorKeepsItsSign`
    (finding 1), `aFactorOfZeroLeavesNothingOut` (2), `belowTheFloorTheErrorIsTheAmountRounded`
    (3), `theFloorIsOnTheSafeSide` (4), `aSumCanBeNoNumberWhereAPlainLoopHasOne` and
    `whereAPlainLoopHasNoNumberTheSumHasNoneEither` (5),
    `theSumOfProductsIsNotThePapersDot2ToTheLetter` (6: the paper's order written out in the
    test, on the reviewer's three products; the two results are one last digit apart).
  - Mutants M1 to M5 (`handoff/redgreen-stb04/stb04.5-review-mutants.py`, `.tsv`): the sign of
    an addition's error lost, the sign of a product's error lost, an error of 1 for a factor
    of zero, an error of 0 below the floor, the paper's order. Each passes the step's nine
    tests and is killed by the new ones. Run in a package made of the file alone in the
    scratchpad (the file imports nothing): about 4 s a mutant, nothing mutated in the checkout.
  - Runs: `stb04.5-review-gaps-run.txt` (16 of 16), `stb04.5-review-gaps-numerics-target.txt`
    (104 tests in 10 suites pass). Not run: the build with warnings as errors, the other
    targets (no line of code changed).
  - **Left as it is:** `FarkasCertificate.swift:28` says of its own private sum, the same one,
    "Sum2 and Dot2"; it is not this step's file. Not taken up: the reviewer's proposal to
    match the paper's order (M5 is that order; it passes the step's nine tests).
- No review is owed in the group now: STB-04.6 can start.

## The residual correction (STB-04.6) — for STB-04.7, STB-04.8, the owner

- **Built** (68 s in the journal, tests first; asked for by the owner by id, with "Run reviews
  without asking I'm afk"): `SimplexEngine.residualCorrection() -> Double`, internal and
  mutating, in `SimplexEngine+Driver.swift` before `refine`. Nothing calls it yet.
  - Row i of the residual is the sum of a_ij·x_j over every structural column, basic or not,
    less `x[n + i]`, in one `CompensatedSum` per row; a column with x_j = 0 is skipped.
    `work` (the engine's scratch) takes −r, `factor.ftran(&work)` solves, and
    `x[head[k]] += work[k]`. Returns the largest magnitude of r as it was before.
  - Only basic values move. `y`, `d`, the statuses, `head` and the factorization are not
    touched.
  - Without a factorization of the current basis (`hasFactor` false): nothing is corrected,
    the residual is still returned.
  - A residual that is not finite (an iterate that is not, or a row sum that overflows:
    `CompensatedSum` has no number there, the trap the notes of STB-04.5 name): returns
    `.infinity`, nothing is corrected.
  - Not guarded: a δ that is not finite (as `computePrimals` is not).
  - Cost, not measured: one pass over the nonzeros with a call into `ZTronLPNumerics` per
    nonzero (nothing there is `@inlinable`), an array of m `CompensatedSum` per call, one
    `ftran`.
- **Lean before the code** (`verification/lean/ResidualCorrection.lean`, core Lean, compiled
  by the session too: clean, axioms `propext`, `Classical.choice`, `Quot.sound`; one Opus 5.5 ·
  high round, 73k tokens, 95 s, no statement weakened): `correction_is_exact`;
  `spec_form_is_the_same_step` and `spec_form_at_zero` (§4.3 writes r = b − B·x_B − N·x_N and
  B·δ = r; the row writes the other sign; with b = 0 the two equations are the same);
  `corrected_point_is_the_basic_solution`, `corrected_point_does_not_depend_on_the_start`,
  `second_correction_is_zero` (each needs an injective B);
  `without_injectivity_the_correction_is_not_unique`;
  `inexact_solve_leaves_the_difference_of_the_matrices` and
  `a_wrong_factor_can_raise_the_residual` (B = 1, B′ = −1: a residual of 1 becomes 2), which
  is why nothing is corrected without `hasFactor`; `residual_sums_every_column`.
- **Measured before the step, by a probe removed before `start`** (`handoff/redgreen-stb04/
  stb04.6-probe-family.txt`, `stb04.6-probe-disturbed.txt`; the first by a compensated sum):
  - On the Hilbert family (orders 6 to 10, four forms, both methods, 40 runs, each prepared
    as `Simplex.solve` prepares it, `faults.skipRefinement`) **every row of the engine's
    residual is already under its floor before any call**: 3.2e-16 to 2.6e-15 against floors
    of 1.8e-15 to 7.1e-15. Every run ends on a fresh factorization (`updatesSinceRefactor`
    0), and `refactorize` with `computePrimals` leaves the same numbers.
  - One call lowers the residual by a factor of 4 or more in 15 of the 40 runs (1.03 to 12.7).
    The first call raised it in none. A second call raised it in 3 (1.19e-16 to 1.60e-16,
    1.61e-16 to 3.56e-16, 2.66e-16 to 3.25e-16), all far under the floor.
  - A plain sum in place of the compensated one returns another number in all 40 runs (in
    35 by more than a tenth; once 0 against 6.7e-16).
  - On a vertex whose basic values are moved by a millionth of their size: 7.3e-7 to 1.4e-5
    before, at most 9.2e-16 after one call (a factor of 4.4e9 or more, at most 0.13 of the
    largest floor). These are 39 of the probe's 40 lines: the line of order 9, packing, primal
    was cut short by the runner's own output. The test holds all 40 to a factor of a million.
- **What follows for the row's test, and for STB-04.7's**: on this family the row's "or"
  holds through its second half in all 40 runs, so `oneCorrectionReducesTheResidual` passes
  on a function that corrects nothing as long as it returns the residual (against the stub
  its only failing line is the returned value). The correction is tested on the disturbed
  vertex. STB-04.7's row test ("on the Hilbert family `violation.rows ≤ max(1e-6, the
  largest rounding floor)` and never above the value under `skipRefinement`") reads the same
  family: its first half will hold without the correction too, and its second half
  compares two numbers at rounding level, where a call can move the residual either way
  (the three runs above). For that step to decide, not built here.
- **Traps for STB-04.7:**
  - The function returns the residual as it was **before** its correction. A loop learns
    what a call achieved only from the next call, which has corrected again; what the last
    call left is never measured by the function.
  - `.infinity` is returned for a residual that is not finite: `next <= previous / 4` is true
    of two infinities, so a loop written that way goes on to its third call (each corrects
    nothing).
  - `refine` has paths that end with `hasFactor = false` (after `reinstate`, after a stop
    inside the pass): a call there corrects nothing.
  - The function works on the engine's scaled problem; the record's `violation.rows` is
    measured on the problem as given, after unscaling and postsolve. "Under the floor" here
    is not that number.
- **For STB-04.8**: the function is internal; `ZTronLPInteriorPoint` reaches it through
  `refine`, as its row says ("call the engine's pass").
- **How the row was read** (in the row too): "under `4·ulp` of the row's terms" is every row
  under its own floor, the floor of §4.3 over the structural terms
  (`CompiledLP.roundingFloors(at:)` on the engine's problem and iterates), the strictest of
  three readings; the logical's value is not among the terms.
- **Tests** (`ResidualCorrectionTests`, 7, in `Tests/ZTronLPSimplexTests/RefinementTests.swift`,
  with private helpers there that STB-04.7 can read: `withUnrefinedVertex`,
  `onTheHilbertFamily`, `residual(of:)`, `floors(of:)`, `sumRoundedAtTheEnd`,
  `disturbBasicValues(of:)`): the row's `oneCorrectionReducesTheResidual`;
  `demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor`;
  `aResidualUnderTheFloorStaysUnderIt`; `aDisturbedVertexIsCorrectedInOneCall`;
  `aSecondCallReturnsWhatTheFirstLeft`; `withoutAFactorizationOfTheBasisNothingIsCorrected`;
  `aResidualThatIsNotFiniteCorrectsNothing` (infinity, −infinity, NaN in one basic value;
  every structural value the largest double).
- **Shown by no test:** the counts 15 of 40 and 3 of 40 (the demonstration asks only that
  not all 40 runs fall by 4); that the sums are compensated, except through the returned
  value held against the tests' own sum; a factorization with updates since its refactor (no
  run of the family ends on one); cost. No mutation was run. Never red,
  because they pass against the stub: the demonstration, `aResidualUnderTheFloorStaysUnderIt`,
  the "lowered or already under" line of the row's test, the status line, the lines on the
  nonbasic values, the basis and the unchanged iterates, `before > 1000 * floor`.
- Runs (`handoff/redgreen-stb04/`): `stb04.6-red.txt` (205 expectations in 5 of 7 tests),
  `stb04.6-green.txt` (7 of 7), `stb04.6-simplex-target.txt` (232 tests, failing only in
  `RoundingFloorWarningFindingTests`, `LargeTermRowFindingTests` and
  `CheckedDualBoundFindingTests`).
- Not run: the build with warnings as errors, the other targets (nothing calls the
  function), any mutation. `Scripts/lint.sh` names neither file of the step.
- The session "STB-04.5 implementation" was working in the checkout while this step was
  prepared (the review gaps of STB-04.5). Its two files have the same sha256 before this
  step's `start` and after its `done`; the step's diff is `SimplexEngine+Driver.swift` and
  `RefinementTests.swift` alone.

## The review of STB-04.6 — for STB-04.7, STB-04.8, the owner

- **The review** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-6/report.md`, saved by the
  session from the reviewer's last message; its Python models are under
  `handoff/review-stb04-6/models/`; 219k tokens, 50 tool calls, 15.1 minutes; started without
  asking, at the owner's word "Run reviews without asking I'm afk"; no other session was
  running it). Read-only, no Swift. 12 findings, **recorded as 0 fixed: nothing repaired, no
  test added, no sentence corrected.** `Sources/` and the test file are as in
  `refs/steps/STB-04.6`.
- **1, the row's claim is false in general for doubles** ("one call lowers the residual by a
  factor of 4 or more, or it was already under the floor"), and the loop of STB-04.7 rests
  on it:
  - (a) B = [[1, 1], [1, 1 + 2⁻⁵²]], x_B = 0, logicals (1, 3.5): the residual goes from
    (−1, −3.5) to (−1, −1), a factor of 3.5, and nothing was under a floor. Reproduced by the
    session with the reviewer's `models/claimE2.py`. `DenseLU`'s singularity tolerance
    (1e-11) refuses this basis.
  - (b) A basis the factorization accepts: unit upper triangular with −1 above the diagonal
    (every pivot 1, condition about 2^m). In the reviewer's model of the solve the ratio of
    the residual after to before is 0.18 at order 53, 0.83 at 54, and 2.5 to 27 at 57 to 60:
    **the correction raises the residual**. From the computed vertex at order 60 every row is
    under its floor and one call still raises the norm from 0.587 to 0.631. Not rerun by the
    session (`models/tri.py` takes a seed).
  - (c) Under this step's per-row reading only: B = diag(3, 1), logicals (1, 2⁻²⁰⁰),
    x = (the double of 1/3, 2⁻²⁰⁰·(1 + 2⁻⁴⁰)). Row 1 is under its floor and too small to move
    x₁; row 2 is above its floor and is corrected to 0; the norm stays at 5.55e-17. Redone by
    the session in exact fractions, independently: the same numbers. Under the readings
    "the row that attains the norm" and "the largest floor" this case counts as already
    under: **the strictest reading, which the step built, is the one under which the row's
    sentence is false at a condition number of 3.** The built test is not wrong by it (the
    family is under the floor in every row); the choice of reading is open again.
  - What the claim needs, in the reviewer's words: roughly c·m·ρ·κ(B)·ε < 1/4. On the family
    κ ≤ 1.6e13.
- **2, the interface.** Call k measures r_k and then applies δ_k: a loop "while it falls by a
  factor of 4, at most 3 times" always applies a correction it never measures, and when it
  learns that the last one raised the residual it has already applied the next. Measured in
  the probe files: a second call raised the residual in 3 of the 40 family runs and in 25 of
  the 39 readable disturbed runs (counted again by the session), at rounding level there;
  with 1 (b) the raise can be large. `refine`'s rule "the pass can only replace an optimal
  answer by a better one" is not kept by this interface alone. The reviewer's ways out, none
  built: STB-04.7 keeps a copy of x_B and the best measured residual and restores it (it
  needs a measurement without a correction, which does not exist); or the function is split
  into a norm and a correction; or it returns the residual before and after. **The owner's
  decision, before STB-04.7.**
- **3, a δ that is not finite, from a finite residual, is written into x_B**
  (`SimplexEngine+Driver.swift`, the last three lines of the function). The step left it
  unguarded on purpose, as `computePrimals` is, and says so; the reviewer counts it a defect
  here, because the function's own comment gives that reason for the guard on r. Its
  example, by reasoning and not run: the triangular basis of 1 (b) at order 1075 or more. A
  guard is one loop over δ; its test needs a basis with a solve that overflows.
- **4, test gaps. Five mutants pass all 7 tests** (read by the reviewer, none run):
  - (a) the nonbasic structural columns left out of the sum: on the family every one of them
    is exactly 0 (bounds 0 or infinite, free columns placed at 0), and the disturbance moves
    basic values only. "Basic or not" is exercised by no test. Needs a vertex with a nonbasic
    structural column at a bound that is not 0.
  - (b) δ built from a plain sum, the compensated one kept for the returned value: on the
    family and on the disturbed vertex a plain-sum correction already lands under the floor
    (`plainAfter` in the probe file). **No test shows what the compensated sum buys the
    correction; only the returned value shows it.**
  - (c) corrections under 1e-12 relative left out: the family's residuals are near 1e-16 and
    the disturbed ones near 1e-6; nothing is tested between. Needs a disturbance near 1e-12.
  - (d) the skip of x_j = 0 widened to magnitudes under 1e-30.
  - (e) a guard on `factor.updatesSinceRefactor == 0` added: no run ends on updated factors.
  - **The row's own expectation ("lowered or already under", `RefinementTests.swift:306`)
    cannot fail on the family**, whatever the function does to x: "already under" is
    computed before the call and is true in all 40 runs. The step said so of a function that
    corrects nothing; it holds of one that wrecks x too.
  - Killed, by the reviewer's reading: a plain sum everywhere, the logical term left out or
    with the other sign, δ with the other sign or written by position, the norm returned
    after, either guard removed, the last row left out, the high part alone.
  - The tolerance `1e-9 * before` is tight on the family (about 1e-24) and loose on the
    disturbed and no-factor tests (about 1e-15): there a plain sum passes.
- **5 to 8, for STB-04.7 and 04.8** (checked by the session by reading):
  - 5: `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` (`RefinementTests.swift:82`)
    expects `stopped.primal == plain.primal` bit for bit. A correction made in `refine`
    before the copy `start` is taken survives the stop and breaks it; one made after is
    thrown away by every pass that is rejected or stopped. On two of the three paths that
    end in `standOnUpdatedAnswer` (a basis the fresh factorization refuses; a pass that
    leaves without an optimal basis) `hasFactor` is false: a call there corrects nothing
    and its return does not say so.
  - 6: a return of `.infinity` passes `r <= previous / 4` against an infinite start. The
    loop should test `isFinite`, and stop at the floor, which the function does not know.
  - 7: a factorization with updates since its refactor passes `hasFactor`. The eta file
    drops entries at or under 1e-14 (`BasisFactorization.swift:135`), so the solve is with
    another matrix (`inexact_solve_leaves_the_difference_of_the_matrices`); the reviewer
    estimates that what is left fails the factor of 4 near a condition number of 2.5e13
    (order 10 has 1.6e13). After `refine`'s own pass is accepted the factors have updates.
    The reviewer found no healthy case that the `hasFactor` guard refuses; the guard on
    values that are not finite refuses a residual whose exact value is finite only near
    1e307.
  - 8: `runCrossover` ends in `engine.run` (`InteriorPoint.swift:411`), which calls `refine`:
    what STB-04.7 adds there already reaches the crossover vertex, so STB-04.8 may have
    nothing to add or would correct twice. The function is internal; another module needs
    `package`.
- **9 and 10, sentences that are too wide** (the step's doc comment and test comments; not
  corrected):
  - "keeps what the products and the additions round away": the low part's own additions
    round (`DoubleDouble.swift` says so of itself).
  - "a plain sum returns its own rounding": it returns the residual with an error of its
    size or more, and can return 0.
  - "In exact arithmetic one step lands on the basic solution wherever x_B started": the
    Lean theorem needs an injective B and a δ that solves, for the nonbasic values at hand.
  - "(an iterate that is not, or a row sum that overflows)": one product that overflows does
    it too; in the reviewer's model of the scaling 17 of the 64 entries of the scaled order-8
    matrix are above 1, so the test's fourth value overflows in the products of some rows
    and in the sums of others. The test's comment "whose products are finite" is false of
    those rows. Not run.
  - "would put a value that is not a number into every basic column": through a dense
    solve; a sparse one spreads it along its nonzeros only (the reviewer's belief, not run).
  - The tests' sum is the partials with a plain last sum, not `math.fsum`, which rounds the
    last sum correctly; "right to a unit in the last place" held in 1.6 million cases of the
    reviewer's model (worst 0.72) and is not proved. `largest` drops a NaN.
  - "by a millionth of its size": 1e-6·(1 + the magnitude); a basic value at 0 moves by 1e-6.
  - "has little to add" (`aSecondCallReturnsWhatTheFirstLeft`): nothing checks it, and the
    second call raises the residual in 25 of 39 disturbed runs.
  - The 40 runs are 31 distinct states (the two methods end alike on the packing form).
- **11**: `before > 1000 * floor` is sound as "above rounding" and does not by itself make
  `after <= 1e-6 * before` attainable; it holds because the measured ratio is 1.4e8 or more.
- **12, the Lean file**: its statements say what they are cited for, apart from the
  hypothesis the doc comment leaves out; it takes δ as given (existence is not proved), does
  not model which column `head[k]` is, and its `residual_sums_every_column` is over the
  structural columns only.
- **Found sound by the reviewer, by reading:** the signs and the position of `head[k]`
  (against `computePrimals`, `ftranColumn` and `DenseLU.refactor`); the scratch `work` (every
  reader writes it whole first); nothing the engine keeps goes stale; the step's finding
  about the family; the reading of the row as defensible.
- **Open, for the owner** (none started): the decision of 2 and 1 before STB-04.7 (what the
  loop may rely on, and whether a correction that does not help is undone); the guard of 3
  with its red test first; the tests for 4 (a) to (c), which need new models; the sentences
  of 9 and 10; the reading of the row, now that 1 (c) speaks against the strictest one.

## The residual refinement loop (STB-04.7) — for STB-04.8, STB-08, the owner

- **Built** (72 s in the journal, tests first; asked for by the owner by id, with "Run reviews
  without asking I'm afk"): `SimplexEngine.residualRefinementPasses` (3) and
  `SimplexEngine.refineResidual()`, internal and mutating, in `SimplexEngine+Driver.swift`
  between `residualCorrection` and `refine`; three calls of it in `refine`; a paragraph in
  `refine`'s doc comment.
  - The loop is the row's letter. `residualCorrection` is called; unless the residual it
    returns is not finite, it is called again; it is called a third time when the second
    call returned at most a quarter of what the first returned. No call without `hasFactor`.
  - **What the letter means with the function as STB-04.6 built it** (it returns the residual
    before its own correction): every call corrects; the correction of the last call is
    never measured; the second correction is applied whatever the first one left. So the
    number of corrections is 2 or 3, not "1, and another while it fell by 4" as §4.3 reads.
    This is finding 2 of the review of STB-04.6, which the notes there give to the owner. The
    row was built; the other loop (keep a point only once a later call has measured it as a
    fall by 4, so at most 2 of the 3 calls' corrections stay and the start is put back
    otherwise) is proved in the Lean file and not built.
  - **Where `refine` calls it**, and how "before the answer is measured" was read: on the
    answer `refine` leaves, before the run measures it (`conclude`, then the record's
    violation on the problem as given), as row STB-04.8 says of the crossover vertex. Not
    before the pass looks at the vertex: a correction there is thrown away by every pass that
    pivots, and survives a stop, where `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing`
    compares bit for bit (trap 5 of the review of STB-04.6). The three exits: rounding at the
    level of the tolerances with the vertex standing; optimal at the tighter tolerances (the
    usual case); the end (the pass accepted, or given up and the basis refactored).
  - **Where it is not called**: after `standOnUpdatedAnswer` (three exits; the answer is the
    method's iterates because the fresh vertex was judged not optimal); after a stop signal
    (`hasFactor` is false); for tolerances already at `refinedTolerance` (the first guard);
    under `faults.skipRefinement`, a cutoff or an iteration limit (`run` does not call
    `refine`: node LPs, probes and CP-SAT's looks are not refined).
- **Lean before the code** (`verification/lean/ResidualRefinementLoop.lean`, core Lean, 486
  lines, compiled by the session too: exit 0, 26 theorems, axioms `propext`,
  `Classical.choice`, `Quot.sound`; one Opus 5.5 · high round, 91k tokens, 4 minutes). The
  model: points, a correction c, a residual ρ, a flag for "finite"; one call returns ρ of
  the point and moves it by c, or returns infinity and moves nothing.
  `three_passes_make_one_to_three_calls`; `three_passes_unrolled`; `three_calls_iff`;
  `second_correction_is_applied`; `exact_correction_loop` (ends on c p0, residual 0);
  `contracting_correction_loop` (ρ ≤ ρ0 / 64); `loop_can_end_above_its_start` (c p = 2p, the
  wrong-factor step of `ResidualCorrection.lean`: from 1, two calls, it leaves 4);
  `result_residual_not_determined_by_measurements` (two systems whose calls return 16, 1,
  1/8 and that end on 0 and on 100); and for the loop that is not built, `keepRun`:
  `keep_result_residual_bound` (the result is the point after k ≤ 2 corrections with
  ρ ≤ ρ0 / 4^k), `keep_result_not_above_start`, `keep_on_the_doubling_system` (it returns the
  start), `keep_exact_correction` (residual 0). Two sentences of the brief were false as
  worded, and the file says so: "the result is never p1" (`result_can_equal_p1`: a correction
  that sends everything to one point) and "never p3" for the kept loop (points can coincide).
- **Measured before the step, in a copy of the package in the scratchpad** (the checkout was
  not touched; `handoff/redgreen-stb04/stb04.7-probe-placements.txt`,
  `stb04.7-probe-orders-6-to-14.txt`, `stb04.7-probe-counts.txt`, with the patches that
  made them):
  - On the family (40 runs) `refine` leaves through "optimal at the tighter tolerances" in
    12 runs and through an accepted pass in 28. In all 40 the factorization at the exit has
    no update since its refactor.
  - **The row's "never above the value under `skipRefinement`" is false before the step**: in
    8 of the 40 runs the violation with the pass (no loop) is above the one without it, by
    rounding (0 against 1.1e-16, 4.4e-16 against 6.7e-16, …), every one under the largest
    floor of 1.8e-15. With the loop it is 8 runs too (not the same eight; 4.4e-16 at most).
  - **Where the violation is above the floor it is not a residual.** In 7 runs (order 9:
    equality primal and dual, free columns primal; order 10: equality primal and dual, free
    columns primal and dual) the record reports 2.9e-13 to 9.4e-12 after the pass (3.4e-10 to
    3.6e-9 without it, except order 10 free dual, which keeps its basis). The engine's
    residual is under its floor in every row there; a basic value is outside a bound by that
    amount, inside the tolerance. The loop moves such a value by about κ·‖r‖ in either
    direction: on orders 6 to 14 the reported violation of these runs changes by a factor
    of 1 ± 3e-3 at most.
  - The loop moved the iterates by up to 3.3e-6 (relative) on the family and 7.4e-6 on orders
    11 to 14. The engine's residual went from 2.3e-16–2.5e-15 to 5.6e-17–7.7e-16 on the family
    and from 1.2e-15–5.9e-15 to 2.1e-16–1.2e-15 on orders 11 to 14; it rose in none of the 72
    runs. No basic value left its bounds by more than the tolerance in any of them.
  - A placement before the vertex is measured (not built) and two loops that keep only
    measured points (not built) were measured beside the built one: none changes a reported
    violation that is above the floor by more than that factor either.
- **The one model where the loop shows in a record** (found by the whole suite in the scratch
  copy: an older demonstration turned red): x in [0, 1], y in [1, 2], the row
  1e12·x − 1e12·y ≥ 1e-3, the large-term row of STB-04.4's notes with bounds that are not
  fixed. One unit in the last place of x is 2.2e-4 in the row. Without the pass:
  x = 1 + 4 ulp, `violation` (8.9e-16, 1.5e-4). With it: x = 1 + 5 ulp, (1.1e-15, 0), and the
  rounding floor warning is gone. The row's violation moved into the column's, 1.5e-4 into
  one more unit in the last place. `aLargeTermRowIsMetAfterThePass`; the demonstration
  `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` of `RoundingFloorWarningTests`
  now says so (two expectations and its comment changed: the only change outside the row's
  test file). The model is infeasible in exact arithmetic, as before.
- **The finding, a failing test** (`ResidualRefinementFindingTests`, kept bare):
  `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`, Hilbert orders 6 to 14.
  Order 13, free columns, dual method: 6.4904e-13 without the pass, 6.4926e-13 with it, floor
  1.8e-15. The run keeps its basis, so the loop is the only difference. It is the effect of
  the third bullet above, in the direction the row's sentence forbids. Neither loop that
  keeps only measured points avoids it (measured: 6.4915e-13): the engine's residual did
  fall by 4. Only a test of the basic values' bounds would, and the row has none.
- **For STB-04.8**: `runCrossover` ends in `engine.run` (`InteriorPoint.swift`, the notes of
  the review of STB-04.6, finding 8), which calls `refine`, which now ends in the loop. The
  crossover vertex is refined by this step already; check that before adding a call.
- **For STB-08.3** (`acceptedPointsAreAtTheFloor`): on the family the loop does not lower a
  violation that is above the floor; the one model where it lowers a row's violation has a
  row whose terms are 1e12. What the four instances of §4.3 show is to be measured, not
  assumed.
- **Tests** (`ResidualRefinementTests`, 10, appended to `RefinementTests.swift`, with private
  helpers `withVertex`, `onHilbertRuns`, `unrefined`, `refined`, `abandoned`, `largestFloor`):
  the row's `theResidualIsRefinedToTheFloor` (read to the floor);
  `demonstration_underTheFloorTheRefinedViolationIsSometimesAboveTheUnrefinedOne`;
  `demonstration_whereTheViolationStaysAboveTheFloorTheResidualIsUnderIt`;
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour` (25 runs with two calls, 15 with three;
  all 40 disturbed ones with three); `aDisturbedVertexIsRefinedByTheLoop`;
  `onTheFamilyTheLastCorrectionLeavesNoMoreThanTheLastResidualReturned` (drafted as a
  finding; it passes on 80 runs, and on orders 6 to 14 too, so it is a confirmation);
  `aRunThatKeepsItsBasisEndsOnTheRefinedVertex` (12 runs, the loop moved all 12);
  `aPassThatGivesUpEndsOnTheRefinedVertex` (40 runs, moved in all 40);
  `aLargeTermRowIsMetAfterThePass` (both methods); `whereACallCorrectsNothingTheLoopChangesNothing`.
- **Shown by no test:** the call at the exit "rounding at the level of the tolerances" (no
  run of these tests leaves there: removing that call passes every test); that no call is
  made without a factorization or after a residual that is not finite (a call there
  corrects nothing, so the iterates cannot tell); the constant's value except through the
  bit-for-bit comparisons (a fourth call would show only where the third returned a quarter
  of the second); cost; a factorization with updates at an exit. Never red, because they
  pass against the stub: the row's test, the two demonstrations,
  `whereACallCorrectsNothingTheLoopChangesNothing`, and of the two tests of `refine`'s calls
  the bit-for-bit lines (their red line is "the loop moved them"). No mutation was run.
- **Cost, not measured**: on every run without a cutoff or an iteration limit, two or three
  passes over the nonzeros in compensated sums (a call into `ZTronLPNumerics` per nonzero),
  as many solves, and an array of m sums per call.
- Runs (`handoff/redgreen-stb04/`): `stb04.7-red.txt` (133 expectations: 125 in 6 of the 10
  tests, 8 in the demonstration brought up to date; the finding passes there, the two runs
  being the same without the loop), `stb04.7-green.txt` (10 of 10, the demonstration, the
  finding red), `stb04.7-simplex-target.txt` (243 tests, failing only in
  `RoundingFloorWarningFindingTests` (3), `LargeTermRowFindingTests` (8),
  `CheckedDualBoundFindingTests` (13), `ResidualRefinementFindingTests` (1);
  `ReadmeHilbertTableTests` passes), `stb04.7-full-suite-scratch-copy.txt` (every target, in
  the scratch copy, on the step's sources and the tests as they were before the last test
  and the demonstration's update: beside the known finding suites only the README test,
  whose file the copy did not have, and that demonstration). The build with warnings as
  errors, in the scratch copy on the step's files: no error and no warning (`stb04.7-warnings-as-errors-scratch-copy.txt`). `Scripts/lint.sh` names none of
  the step's three files. The step's diff is `SimplexEngine+Driver.swift`,
  `RefinementTests.swift` and `RoundingFloorWarningTests.swift`; the Lean file was written
  before `start`.
- No other session was working in the checkout (`list_sessions`, before `start`).
- **Open, for the owner** (none started): which loop stays, the row's or the one that keeps
  only measured points (both proved; a switch as for STB-04.2 would hold both); whether an
  answer may trade a row's violation for a column's, as the large-term row now does; the
  finding above (a test of the basic values' bounds before a correction is kept); the row's
  second half, which no loop makes true as written.

## The review of STB-04.7 — for STB-04.8, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb04-7/report.md`, saved by the
  session from the reviewer's last message; its two Python models are under
  `handoff/review-stb04-7/models/`; 226k tokens, 47 tool calls, 11.0 minutes; started without
  asking, at the owner's word "Run reviews without asking I'm afk"; no other session was
  running it). Read-only, no Swift. 9 findings, **recorded as 0 fixed: nothing repaired, no
  test added, no sentence corrected.** `Sources/` and the test files are as in
  `refs/steps/STB-04.7`.
- **1, the loop moves basic values after `refine` has measured the vertex, and nothing
  measures them again.** At the exit "optimal at the tighter tolerances" the vertex is judged,
  then the loop runs, and what follows (`warnIfIllConditioned`, `conclude`, `makeOutcome`)
  reads no value against a bound; `conclude` takes "optimal" as primal feasible. A basic
  value that sits on a bound (a degenerate vertex) can so leave the answer outside it by more
  than the tolerance.
  - The reviewer's example, in a Python model of a 2 × 2 solve with partial pivoting, not in
    the engine: B = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454,
    0.7682044167338918]], condition number 9.2e8, right-hand side (4.023735783078056,
    4.0387238659979525). The computed solution has a residual of 5.7e-16 and its second
    value is 1.283e-7 above the exact one. With that value's lower bound set to the computed
    value, the calls return 5.7e-16 and 1.8e-16 (two calls) and the value ends 1.283e-7 under
    its bound: outside a tolerance of 1e-7. **Rerun by the session** (`models/c_kappa.py`: the
    same numbers; `models/c_example.py`, a worse basis: 4.8e-4).
  - What the caller would get: `unscaledViolation` allows 1e-7·max(1, the value) = 1.9e-7, so
    the answer stays "optimal" with `violation.bounds` 1.28e-7 where it was 0, and no warning
    names a column bound. With the larger move the unscaled second run starts, which ends in
    the loop again (the reviewer's reading of `Simplex.swift:318`; not run).
  - On the probe's 72 runs the loop moved a value by more than 1e-7 in 40 (counted by the
    reviewer from the probe file); none crossed a bound.
  - When it cannot happen, in the reviewer's words: a value crosses only if its correction
    exceeds the room it has, and the correction is at most a row of B⁻¹ times ‖r‖∞; roughly a
    condition number under 4.5e8 at unit scale.
  - **Not built as an engine test**: the bound has to equal the value the engine's own solve
    computes, which a first run must find, and the method may then end on another basis. Not
    attempted.
  - The session had measured this risk before the step (the probe's `pinf` and `boundExcess`
    columns: nothing on 72 runs) and built no guard: the choice between the row's loop and
    one that measures was the owner's since the review of STB-04.6. The reviewer's two ways
    out: the placement before the vertex is measured (`p1m0` in the probe files: the pass
    then judges the corrected vertex; a correction survives a stop there and
    `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` compares bit for bit), or a
    measurement of the bounds after the loop with the iterates put back when it fails.
- **2, the large-term row.** `violation` goes from (8.9e-16, 1.5e-4) to (1.1e-15, 0): better by
  the larger number, one unit in the last place worse on the column's bound; and the model,
  which no point satisfies, was "optimal" with one warning and is "optimal" with none. The
  step's notes say the first; the second is the reviewer's.
- **3, the step's failing test is one unit in the last place.** 6.492584248007915e-13 −
  6.490363801958665e-13 = 2⁻⁵², an eighth of the floor (checked by the session). The test
  reads the floor as the row's test does, `max(unrefined, floor)`; read as
  `unrefined + floor` it passes. It stays as it is. Its comment "the two runs differ by the
  loop alone" holds for the run measured (no refactorization at the entry of `refine`), not
  by construction.
- **4, a factorization with updates.** After an accepted pass the factorization is fresh only
  while the method's count of verifications is under 8 (`SimplexEngine+Dual.swift:214`,
  `SimplexEngine+Primal.swift:686`: read by the session, as said); after that "optimal" can
  come back on updated factors, and the loop asks only for `hasFactor` where
  `warnIfIllConditioned` asks for no update too. The other two exits are always fresh.
  Reached by no test; it is trap 7 of the review of STB-04.6.
- **5, mutants, read and not run.** Killed, by the bit-for-bit line of
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour`: 2 passes, 4 passes, the factor 2
  (order 6, equality, primal has a ratio of 3.55), the factor 8 (order 8, equality, primal:
  4.32), `previous` never updated, 1 pass; the two calls of `refine` removed, by their tests.
  **Pass every test**: (a) the call at the exit "rounding at the level of the tolerances"
  removed; (b) the end call kept only where the pass gave up (the accepted branch has no
  test: its tests would need a run without the loop to compare with); (c) the loop moved
  before the pass's warning of how far it moved the solution (the number in the warning
  changes, and can cross its 1e-6). Equivalent on the iterates: `<=` to `<`, the `isFinite`
  guard removed, the `hasFactor` guard removed, the loop before `tol = entry`. And
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour` writes out the code's own logic: it
  holds the code to the row's sentence as the author read it, not to §4.3.
- **6, a correction that is not finite, from a finite residual**, is written into x; the next
  call returns infinity and the loop ends. Finding 3 of the review of STB-04.6, which every
  run without a limit now reaches. With scaling off the answer would be "optimal" with an
  infinite violation (the reviewer's reading; not run).
- **7, sentences** (not corrected). In `refineResidual`'s comment: "The first call corrects"
  and "Every call that is made corrects" (not a call that returns infinity). In `refine`'s:
  "The pass can only replace an optimal answer by a better one" (older; true of the pivots,
  not of the loop); "whose factorization the engine holds" (it may carry updates, 4);
  "before the run measures the answer" (`run` measures nothing; `Simplex.solve` and
  `postsolved` do); "already at `refinedTolerance`" (both tolerances at 1e-10 or under, or no
  row). In the tests: "the rounding of different sums" (in the failing run a basic value
  moved by one unit in the last place); "the rounding floor apart" (a maximum, not a sum);
  "as the runs leave them" (the runs without the pass); "no more than" (to 1e-6 relative);
  "x is moved until the row is met" and the demonstration's "moves x until the row is met"
  (at most three calls aimed at the residual: the row being met is what follows), and
  neither says that the model has no feasible point and now no warning.
- **8, tolerances at the target**: a run whose two tolerances are 1e-10 or under gets no
  correction (the first guard of `refine`). The step's notes say so; whether it should is the
  owner's.
- **9**: the reviewer had the green run of three suites, not the target's.
  `stb04.7-simplex-target.txt` has `RefinementTests`, `ResidualCorrectionTests`,
  `ResidualRefinementTests` and `RoundingFloorWarningTests` passing (checked again).
- **For STB-04.8, traced by the reviewer**: the callers of `engine.run` without a cutoff or
  an iteration limit, which now end in the loop, are `Simplex.solve`, the unscaled second
  run, the last pass of `runCrossover` (`InteriorPoint.swift:411`), and the root of branch
  and bound with either engine (with the interior point the root is refined twice, on two
  engines). Nodes, probes and CP-SAT's LP have a limit and are not. A later warm or hot start
  of the same engine recomputes the basic values. `conclude` does not recompute them at the
  three sites: no perturbation flag is set there.
- **Found sound by the reviewer:** the loop against the row (two calls unless the first
  residual is not finite, three when the second is at most a quarter of the first, a
  residual of 0 takes three); no call at the exits that stand on the method's iterates or
  after a stop; the duals and the checked dual bound do not depend on the basic values; the
  red and green runs match the step's counts; the Lean file's definitions are the Swift
  loop, and its theorems say what the comments cite them for.
- **Open, for the owner** (none started): 1, which of the two ways out, with the 2 × 2 as a
  failing test in the engine first; the tests for 4 and 5 (b), which need a run that ends an
  accepted pass on updated factors, or a switch that leaves the loop out; the guard of 6;
  the sentences of 7; 2 and 8 as choices; and the three items the step's notes already give.

## After the review of STB-04.7: failing tests for 1, 4 and 6, the sentences of 7

- **At the owner's word** (2026-12-09; asked "Should I write the failing tests for findings 1, 4
  and 6 and correct the sentences of finding 7 myself, with no agent (about 25 minutes)?": "Yes,
  do both"). By the session, no agent. Nothing repaired. In `Sources/` only doc comment lines
  of `SimplexEngine+Driver.swift` differ from `refs/steps/STB-04.7` (compared with the comment
  lines taken out). The step was not reopened in the journal.
- **Finding 1 is reproduced in the engine**:
  `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds`
  (`ResidualRefinementFindingTests`, both methods, no presolve, no scaling).
  - The model: the rows (1.3113825612459489, 0.7653535352582266) and (1.3162673499331454,
    0.7682044123410995), both equal to their right-hand sides 4.153472193008351 and
    4.16894352454849, costs (1, 1), columns in [0, 10]. Condition number 2.7e10, second pivot
    1.5e-10 (computed in exact fractions): the factorization accepts the basis of both columns.
  - The run starts on that basis (`WarmStart.basis`) and is optimal on it. On the wide
    bounds the pass moves the second column by more than twice the tolerance (the test
    asserts it, and takes the side from the sign). With that column's bound set on the value
    the run without the pass computes: without the pass "optimal", nothing outside a bound and
    the rows met to 1e-12; with the pass "optimal", **the column 2.5544e-6 outside its bound** at a tolerance of 1e-7,
    `violation` (2.55e-6, 0), `primalInfeasibility().max` 2.55e-6. The LP with that bound has
    no feasible point in exact arithmetic: the computed vertex is a point that meets every row
    and bound within the tolerances, and the loop moves the answer off it onto the basis's
    exact vertex, which does not.
  - What was tried first, in the scratch copy (`stb04.7-review-probe.txt`): from a cold start
    the engine does not reach the basis of both columns on the reviewer's models: it ends on
    one column and one logical, a point that meets both rows to 1.9e-12, and the pass has
    nothing to do. Started on the basis of both columns, the run does not keep the reviewer's
    second basis (condition number 9e12, second pivot 3.7e-12): it ends on one column and one
    logical after one pivot; that the factorization's singularity test refuses it is the
    session's reading, not checked. Its first (9.2e8) gives 1.097e-7 in the
    engine, where its Python model has 1.283e-7: outside the tolerance by a tenth of it, which
    another machine's arithmetic could turn; hence the basis above, 30 times worse.
  - So the defect needs a run that ends, or starts, on a badly conditioned basis with a basic
    value on its bound; a caller's warm start is one way to get there.
- **Finding 4**, `theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates`: no run of the tests
  ends an accepted pass on updated factors, so the state is made by hand on the vertex of
  order 8: the column of position 0 enters in its own place (its transformed column is exactly
  the unit vector), which leaves one update and the same basis. The loop moves the iterates
  there. What should hold is written so that either repair passes: the iterates are left as
  they are, or the factorization is made afresh first. **In this state the loop does not raise
  the residual** (5.3e-16 to 3.9e-16 in the probe): the test shows that the loop solves on
  updated factors, not a harm; a harm needs an update that drops entries.
- **Finding 6**, `aFiniteResidualLeavesEveryValueFinite`: on the vertex of order 8 the logical
  of the first row whose logical is nonbasic is moved to 1e305. The residual is then 1e305,
  finite; after the loop the values of 7 of the 16 columns are not finite (0, 2, 3, 4, 6, 7
  and 13 in the run recorded).
- **Finding 3**, a demonstration in `ResidualRefinementTests`:
  `demonstration_readAsASumTheRowsWordsHoldOnOrders6To14` (every run that keeps its basis is at
  most the unrefined violation plus the largest floor; at least one is above their maximum).
  The failing test of the step stays, with its comment saying that it is one unit in the last
  place and which reading it takes.
- **The sentences of finding 7, corrected** (each old sentence is in
  `handoff/redgreen-stb04/stb04.7-review-edit.py`):
  - `refineResidual`: a call whose residual is not finite corrects nothing and ends the loop;
    each call that returns a finite residual corrects, the last one too.
  - `refine`: "The pivots of the pass can only replace an optimal answer by a better one",
    with a sentence that the refinement which comes last is not held to that; the step's
    paragraph now says "a basis that the engine holds a factorization of", "before the outcome
    is made and `Simplex` measures the answer", that the factorization is fresh except after
    an accepted pass, that the values the refinement moves are not compared with their bounds
    again, and that the first guard leaves when both feasibility tolerances are at
    `refinedTolerance` or under or the problem has no row.
  - Tests: under the floor a difference is rounding, of another vertex or of values the loop
    moved (the row's test); "the runs without the pass" (two tests); "to a millionth of it";
    that `theCorrectionIsRepeatedWhileTheResidualFallsByFour` holds the loop to the step's
    reading of the row and not to §4.3's count; that the large-term model has no feasible
    point, that x ends 5 units in the last place above its bound where it was 4, and that
    the loop's part is seen in the run against the stub; the finding test's reading (a
    maximum) and when "the loop alone" holds; in `RoundingFloorWarningTests.swift`, that the
    model is answered "optimal" with no rounding floor warning.
  - Not changed: no comment says more about findings 2 and 8 than before; they are choices.
- **Recorded as 3 fixed of 9**: 3, 7, 9 (9 needed nothing: the target's run holds
  `RefinementTests`, passing). Open: 1, 4, 6 (each a failing test now), 2, 5, 8.
- Runs (`handoff/redgreen-stb04/`): `stb04.7-review-simplex-target.txt` (247 tests, failing
  only in `RoundingFloorWarningFindingTests` (3), `LargeTermRowFindingTests` (8),
  `CheckedDualBoundFindingTests` (13) and `ResidualRefinementFindingTests` (7 expectations in 4
  tests); `ReadmeHilbertTableTests` passes), `stb04.7-review-findings-red.txt` (the failing
  lines of the four finding tests), `stb04.7-review-probe.txt` (the reviewer's two models in
  the engine), `stb04.7-review-edit.py` with `stb04.7-review-tests.swift.txt`. The build with
  warnings as errors, in the scratch copy on these files: no error and no warning (`stb04.7-review-warnings-as-errors-scratch-copy.txt`). Not run: the other
  targets (no line of code changed), any mutation. `Scripts/lint.sh` names none of the three
  files.
- **Open, for the owner**: the repair of finding 1 (the placement before the vertex is judged,
  or a measurement of the bounds after the loop with the iterates put back; the Lean file
  has the loop that keeps only measured points, which by itself does not see a bound); then
  4 and 6, which either a guard or a refactorization closes; 5 (three mutants that pass,
  not run); 2 and 8 as choices.

## The crossover vertex (STB-04.8) — for STB-08.3, the owner

- **Built** (39 s in the journal, tests first; asked for by the owner on 2026-12-09 with the
  steps up to STB-08.4: "Close STB 04.8 up to 08.4. Every math claim gets LEAN validated, every
  finding gets a red or green test, and every finding gets a 1 fix cycle on Opus 5.5 xhigh. I'm
  AFK so don't ask permissions."): **no source line.** `InteriorPoint.runCrossover` ends in
  `SimplexEngine.run` with no cutoff and no iteration limit; that call ends in `refine`, which
  ends in `refineResidual` (STB-04.7). The row's "call the engine's pass if the crossover path
  leaves it out" found nothing left out.
- **No new mathematics**: the correction and its loop are those of `ResidualCorrection.lean`
  and `ResidualRefinementLoop.lean`; the step adds no claim to them.
- **Measured** (a probe test in a scratch copy, removed; its numbers are the tests'): on the
  Hilbert family, orders 6 to 10 in the four forms, the interior point stalls on 20 of 20 and
  the simplex finishes, so the answer is the crossover's vertex. Row violations with the
  pass: 0 to 4.4e-16 on 18 models, 3.0e-13 on order 10 in the two equality forms (largest
  floor 1.8e-15). Under `faults.skipRefinement`: up to 1.4e-8 (order 7, equality), 9.0e-10,
  3.0e-9 and 6.1e-9 on the equality forms of orders 8 to 10. The pass moved the vertex in 20
  of 20.
- **Tests** (`CrossoverRefinementTests`, new file, 4): the row's
  `theCrossoverVertexIsRefined` (green before the step and against the stub: a guard);
  `theCrossoverEndsInTheEnginesRefinementPass` (the vertex of `runCrossover` equals, bit for
  bit, the one of an engine run by the same steps with the pass, differs from the one without
  it, and is the public solve's answer); the two demonstrations with the numbers above. The
  stub of the red run is one line in `runCrossover` that sets `faults.skipRefinement` on the
  crossover's engine (`handoff/redgreen-stb04/stb04.8-edit.py`); after the red run the file is
  byte for byte what it was (same sha256).
- **Shown by no test:** the residual loop alone on this path. No fault hook leaves the loop
  out while keeping the pass's pivots, so the comparison is "with the pass" against "without
  the pass". The answer of `crossover: .none` gets no correction (there is no vertex and no
  factorization); the root of branch and bound with the interior point is refined on two
  engines (the review of STB-04.7); neither is tested here.
- Runs (`handoff/redgreen-stb04/`): `stb04.8-red.txt` (28 expectations in 3 tests; the row's
  test passes), `stb04.8-green.txt` (4 of 4), `stb04.8-interior-target.txt` (83 tests, 8
  known issues, none failed), `stb04.8-lint.txt` (`Scripts/lint.sh` exits 1 on the class
  `Heard` of `UnscaledResolveTests.swift`, rules C3 and C6, as since STB-02.4; it names no
  file of the group), the build with warnings as errors in a scratch copy on the step's tree
  (`stb04.8-warnings-as-errors-scratch-copy.txt`).
- Another session ("STB-04.7 run reviews without AFK prompt") was working in the checkout
  until 01:16Z (the failing tests and the sentences of the review of STB-04.7); the step was
  started after its last journal line. The step's diff holds only the new test file.
- **Next:** the group's closing review (Fable 5.2 · xhigh, a fresh agent, on a frozen copy of
  `refs/steps/STB-04.8`), then one fix cycle for its findings (Opus 5.5 · xhigh), at the
  owner's word above.

## Dual phase 1, the boxes (STB-05.1) — for STB-05.2 to 05.7, the owner

- **How the group is built** (the owner, 2026-12-09: "Close STB 04.8 up to 08.4. Every math claim gets LEAN
  validated, every finding gets a red or green test, and every finding gets a 1 fix cycle on Opus 5.5
  xhigh. I'm AFK so don't ask permissions."): the mathematics first in Lean (Opus 5.5 · high); each step
  prepared as a kit by one Fable 5.2 · xhigh author agent in a scratch copy of the package (tests, a
  compile stub, the final code, each rehearsed red and green), applied to the checkout by the
  session between `step.py start` and `done`; the row's review by a fresh Opus 5.5 · high agent on a
  frozen copy of `refs/steps/<id>`; one fix cycle by an Opus 5.5 · xhigh agent, also in a scratch copy,
  whose patches the session applies (tests first, red in the checkout, then the sources, green).
- **Lean** (`verification/lean/DualPhaseOne.lean`, 909 lines, 62 theorems, axioms `propext`,
  `Classical.choice`, `Quot.sound`; 131k tokens, 6.1 minutes). Model: the homogeneous logical form
  M·x = 0, kinds free / lower only / upper only / boxed, the boxes of §4.5 with a free box F, the
  placement rule of the row, reduced costs d = c − Mᵀy. Proved as worded: S1
  `objective_is_reduced_cost_sum`; `placement_value`, `placement_minimizes_over_box`;
  `phase_one_objective_formula`, `phase_one_objective_nonpositive`,
  `phase_one_objective_zero_iff_dual_feasible` (F > 0); `placement_is_dual_feasible_in_the_box`;
  `box_inside_recession_cone`; `negative_value_refutes_dual_feasibility`;
  `improving_recession_direction`; `removal_keeps_dual_feasibility`; the two worked instances
  `spec_example_*` (row STB-05.4's model: subproblem minimum −1 at (1, 1, 0), no dual feasible
  multipliers, unbounded along (1, 1)) and `finite_example_*` (min −x + 2y, x − y ≤ 1: optimum −1 at
  (1, 0), slack basis d = (−1, 2, 0), subproblem minimum 0, y₁ = −1 dual feasible). **Refuted and
  proved in their true form**: the values of the subproblem are not bounded by the free box while it
  is primal infeasible (M = [2000 −1]: a basic value of 2000); on removal a boxed variable must take
  the bound the sign of d asks for.
  - What follows for the rows: §4.5's "the dual method runs on values of size 1 to 1,000" holds for
    nonbasic values and for the solved subproblem only; STB-05.3's "no value above 1,000 in magnitude
    during the run" is a measurement on its 20 LPs. A negative phase-1 value proves dual infeasibility
    only at a point inside the boxes, that is when the subproblem's dual loop ended optimal.
  - Signs: d of the logical of row i is +y_i; a free column weighs `phase1FreeBox` in the subproblem's
    objective, a one-sided one 1.
- **Built** (51 s in the journal): see the row. `installPhaseOneBounds` in `SimplexEngine+Dual.swift`
  after `removeArtificialBounds`; the flag beside `artificialBounds`. Nothing calls the install
  outside tests until STB-05.3.
- **The flag's readers, from this step**: `runDual`'s cutoff test, `restoreTrueData` (called by
  `prepare`, `secondOpinion`, `repeatUnbounded`, `refine`'s fallback, `reinstate`), `conclude`. Each has
  a test that fails without it (`kit-stb05.1/red-readers.txt`).
- **Finding, failing on purpose** (`PhaseOneBoundsFindingTests.pushingDualsStartsFromTheTrueBounds`):
  `SimplexEngine+Crossover.swift:58` reads `if costsPerturbed || boundsPerturbed || artificialBounds {
  restoreTrueData() }` and not the new flag. The file is not in the group's header, so the author did
  not repair it; it goes to the step's fix cycle.
- **Shown by no test** (the author's list): a stop or a failure inside a real phase-1 run (STB-05.3);
  scaled engines (the boxes are in the scaled space, as the ±1e6 ones are); a reduced cost that is
  not a number (it goes `.atUpper`); crossed true bounds; a problem without rows; the
  branch-and-bound and interior point targets were not run for this step (the flag is never up
  outside the new tests).
- Runs (`handoff/redgreen-stb05/`): `stb05.1-red.txt`, `stb05.1-green.txt`,
  `stb05.1-simplex-target.txt`; the kit as applied in `kit-stb05.1/` (`edit.py`, the author's report,
  its baseline, its run on the tree without the readers, its build with warnings as errors in the
  scratch copy: no error and no warning). Costs: the author 296k tokens, 61 tool calls, 26.2 minutes.

## Dual phase 1, the removal (STB-05.2) — for STB-05.3 to 05.7

- **Built** (45 s in the journal, tests first; the kit of the group's author agent, applied by the
  session with `kit-stb05.2/edit.py`): `removePhaseOneBounds()`. See the row for the rule and its
  Lean statements.
- **For STB-05.3**: the function reads `d` as it is and recomputes x_B only with a factorization.
  `runDual` can return `.iterationLimit` right after an update failed (`exchange` lowers `hasFactor`
  and the limit is checked before the refactorization), so the caller factors before it recomputes
  the duals. `restoreTrueData` is not this removal: it puts a boxed column on the bound nearest its
  value and recomputes nothing.
- **Shown by no test** (the author's list): no run calls the function yet (the states are made by
  hand: install, then `d` set as pivots would leave it); the guard test and the hash line were not
  seen red; reduced costs that are not numbers; scaled engines; only `ZTronLPSimplexTests` was run.
- Runs (`handoff/redgreen-stb05/`): `stb05.2-red.txt`, `stb05.2-green.txt`,
  `stb05.2-simplex-target.txt`; the kit in `kit-stb05.2/` (its build with warnings as errors in the
  scratch copy: no error and no warning). Cost of the author for this step: about 61k tokens, 17
  tool calls, 10.1 minutes (357k in all with STB-05.1).
- Applied before the fix cycle of STB-05.1 had landed (it runs in a scratch copy of its own and
  touches other lines: `pushDuals`, a doc comment, a new test file); the review of STB-05.1 was
  recorded first, as the journal asks.

## The review of STB-05.1 and its fix cycle — for STB-05.3 to 05.7, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-1/report.md`, saved by the session
  from the reviewer's last message; its script under `models/`; 192k tokens, 33 tool calls, 6.8
  minutes; read-only, on a frozen copy of `refs/steps/STB-05.1`): **0 defects, 0 unsound claims, 0
  test gaps, 1 wording finding** (the doc sentence of the working bounds). It confirmed the
  author's finding as the only reader of its kind that misses the flag (`pushDuals`), redid the
  objectives −3007 and −3020 exactly, traced every one-line mutant of the install and of the four
  reader edits to a test that fails, and listed the readers and writers of the working bounds
  with the reason each needs no change.
- **The fix cycle** (one Opus 5.5 · xhigh agent, in a scratch copy of its own; 132k tokens, 47 tool
  calls, 11.2 minutes; kit kept in `handoff/redgreen-stb05/fix-stb05.1/`). Applied by the session:
  the tests patch first, `swift test --filter PhaseOneBoundsTests` red in the checkout (1 issue,
  `stb05.1-fix-red.txt`), then the sources patch, green 5 of 5 (`stb05.1-fix-green.txt`);
  `ZTronLPSimplexTests` 264 tests failing only in the four older finding suites
  (`stb05.1-fix-simplex-target.txt`); `ZTronLPInteriorPointTests` 83 tests, 8 known issues, none
  failed (`stb05.1-fix-interior-target.txt`: `pushDuals` is the crossover's). The agent's build
  with warnings as errors in its scratch copy: no error and no warning. Recorded as 1 of 1 fixed.
  - Repaired: `SimplexEngine+Crossover.swift:58` reads `phaseOneBounds`.
  - Corrected: the sentence of `lower`/`upper` in `SimplexEngine.swift`.
  - New: `PhaseOneBoundsTests` (5 tests). Mutants run, each killed: `restoreTrueData`'s condition
    (4 tests fail), its lowering of the flag (2), `conclude`'s condition (1), `runDual`'s cutoff test
    (1), the repair itself (1). Each suite alone lets some of them through; both together kill
    all five.
- **Traps the review lists for the later rows** (its section "For later steps of the group", given
  to the author): `runDual` perturbs on `.always` and on a stall and shifts costs after a
  refactorization, so the verdict of phase 1 is taken by the flips on the true costs, not by the
  objective (which also includes the constant); an `.infeasible` from the subproblem's run is a
  numerical artifact (the point 0 is always inside the boxes) and its ray would be judged on the
  true bounds; `runDual` labels its iterations phase 2 and does not count `phase1Iterations`; the
  boxes must be off before every normal return; `installArtificialBounds` on top of the boxes
  changes no bound and leaves `phaseOneBounds` up after its own removal (STB-05.6: remove the
  boxes first); no test covers a scaled engine.
- **Open, for the owner** (none started): the huge finite bound (above); whether
  `installPhaseOneBounds` should state or enforce that `boundsPerturbed` and `artificialBounds` are
  down when it is called (nothing reaches it with either up).
- **Shown by no test**: no production path reaches `pushDuals` under the boxes; the NaN and the
  huge-bound tests are demonstrations of what the code does, not claims that it is right.

## The review of STB-05.2 and its fix cycle — for STB-05.3 to 05.7, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-2/report.md`; its script under
  `models/`; 130k tokens, 22 tool calls, 5.3 minutes; read-only, on a frozen copy of
  `refs/steps/STB-05.2`): **0 defects, 0 unsound claims, 0 test gaps, 2 wording findings**. It
  checked the author's branching on the kind against the row's "sat at 0" for every kind (they
  agree on every state the boxes allow), that the nearest-bound branch of `nonbasicStatus` cannot be
  reached from the removal, the hash rule for all 16 pairs, and redid the tests' numbers exactly.
- **The fix cycle** (the Opus 5.5 · xhigh agent of STB-05.1's cycle, continued; about 70k tokens, 34
  tool calls, 11.8 minutes; kit kept in `handoff/redgreen-stb05/fix-stb05.2/`). No defect, so no red
  run. Applied by the session: `PhaseOneBoundsTests` 11 of 11 (`stb05.2-fix-green.txt`);
  `ZTronLPSimplexTests` 270 tests failing only in the four older finding suites
  (`stb05.2-fix-simplex-target.txt`); the source patch holds doc-comment lines only (checked by the
  session). The agent's build with warnings as errors in its scratch copy: no error and no
  warning. Recorded as 2 of 2 fixed.
- **For STB-05.3** (the review's section "For later steps of the group", given to the author while it
  worked on that step): after the removal, factor if there is no factorization, then
  `computePrimals()`, then the duals; true costs back and `costsPerturbed` down before the duals;
  after the flips x_B is stale again; the phase-1 boxes off before anything installs the ±1e6
  ones; a scaled engine in the family. The reviewer's test for the first point:
  `phaseOneRecomputesDualsOnAFactoredBasis`.
- **Open, for the owner** (none started): a boxed column with |d| inside the dual tolerance on
  removal (a demonstration test holds today's behaviour); whether `removePhaseOneBounds` should
  factor by itself (it would have to throw, and a refactorization may repair the basis).
- **Shown by no test**: the engine path of the second sentence (a run that ends at its iteration
  limit right after a refused update, then the removal) is STB-05.3's; that after a stall
  perturbation `d` belongs to the perturbed costs; a scaled engine.

## Dual phase 1, the run and the verdict (STB-05.3) — for STB-05.4 to 05.7, STB-08, the owner

- **Built** (49 s in the journal, tests first; the kit of the group's author agent, applied by the
  session with `kit-stb05.3/edit.py`; 26 lines of code): `SimplexEngine.PhaseOneResult`,
  `runDualPhaseOne(iterationLimit:gate:)`, and `!phaseOneBounds` in the `.always` line of `runDual`.
  The row has the order of the function's tail and what each end of the subproblem's run maps to.
- **Where the row was not followed, and why**: the duals are recomputed before the boxes come off,
  not after. `removePhaseOneBounds` reads `d`; with the duals of the true costs already in `d` it
  places a boxed nonbasic on the bound the verdict's own d asks for, so no flip follows and x_B
  is computed once. The `computePrimals` after a flip is kept and no test reaches it.
- **The row's last clause was false** ("no value above 1,000 in magnitude during the run"): see the
  row and §4.5, both amended (`amend_stb05_3_built.json`). The measuring seam is `runDual`'s
  iteration limit, no production code: a second engine installs the boxes and takes one pivot at
  a time. On 19 of the 20 LPs it takes the same number of pivots and ends on the same basis as the
  function's own run; on one (seed 519, scaled) 14 pivots where the function takes 12 (each call
  recomputes x and d). `kit-stb05.3/stepped-beside-the-run.txt` has the values per LP.
- **Not built** (the author's list): the event label of the subproblem's iterations (`phase: 2`
  today; `phaseOneBounds ? 1 : 2` would be one token; the row names the counter only).
- **Shown by no test** (the author's list): nothing in `Sources` calls the function yet (STB-05.5);
  a stall's perturbation in a real run (the perturbed costs are planted at entry); `.iterationLimit`
  on a basis that happens to be dual feasible; a `refactorize` in the tail that repairs the basis;
  the values inside the function's own run on the one LP where the stepped run differs; cost
  shifts under the boxes (the review of STB-05.2 says they cannot occur; not tested); only
  `ZTronLPSimplexTests` was run.
- Runs (`handoff/redgreen-stb05/`): `stb05.3-red.txt`, `stb05.3-green.txt`,
  `stb05.3-simplex-target.txt`; the kit in `kit-stb05.3/` (its build with warnings as errors in the
  scratch copy: no error and no warning). Cost of the author for this step: about 145k tokens, 29
  tool calls, 20.8 minutes (502k in all so far).

## Dual phase 1 on an unbounded problem (STB-05.4) — for STB-05.5

- **Built** (32 s in the journal): tests only, see the row. The numbers behind them, for both
  engines, are in `handoff/redgreen-stb05/kit-stb05.4/numbers.txt`.
- **For STB-05.5** (the author's note): `SimplexEngine+Driver.swift`, `runDualFromAnyStart`: a start
  that is primal feasible goes to the primal method before the line where the boxes go on. The
  row's model (min −x, x − y ≤ 1, x, y ≥ 0) has such a start. The same model with the extra row
  x + y ≥ 1 should not (proposed by the author, not built; the review of this step is asked to
  check it exactly).
- **Shown by no test**: the wired path (nothing in `Sources` calls `runDualPhaseOne` yet); an
  unbounded LP whose all-logical basis is primal infeasible; only `ZTronLPSimplexTests` was run.
- Cost of the author for this step: about 35k tokens, 15 tool calls, 6.6 minutes (537k in all so
  far).

## The closing review of group STB-04 and its fix cycle, part A — for STB-08, the owner

- **The review** (Fable 5.2 · xhigh, a fresh agent, 2026-12-09; `handoff/review-stb04-group/report.md`,
  saved by the session from the reviewer's last message; its four scripts under `models/`; 467k
  tokens, 77 tool calls, 24.4 minutes; read-only, on a frozen copy of `refs/steps/STB-04.8` and the
  group's diff of `Sources` and `Tests`, 20 files, 3,351 lines). **6 findings: 2 defects, 1 unsound
  claim, 1 test gap, 2 wording; 4 new.** Of the 34 findings the journal counted as open from the
  per-step reviews it confirmed 30 as standing and 4 as no longer standing.
  1. Known (review of STB-04.7, finding 1), a defect: the loop moves basic values after `refine`
     has judged the vertex, and on three of the four kinds of caller (the crossover, the root of
     branch and bound, `Simplex(scaling: .none)`) nothing compares them with a bound afterwards.
  2. New, an unsound claim: the record's row measure and the warning's "exceeded by" are a plain
     sum whose own rounding can exceed both the row's floor and 1e-6 (47 columns fixed at 1, one
     row with two terms of 1e12 and 45 of 0.1: a row that holds is reported as missed by
     1.0986e-3 with a warning; its mirror, missed by 1e-3, is reported as 0; the warning can name
     the wrong row).
  3. New, a low defect: the number in `refine`'s warning is measured before the loop moves the
     answer.
  4. Known (review of STB-04.7, finding 5; the notes of STB-04.8), a test gap: no test tells the
     residual loop from the rest of the pass.
  5. New, wording: row STB-04.8's "before `InteriorPoint+AnswerCheck` measures it".
  6. New, wording: two tolerances are literals (the fall by 4; the 4 of the floor).
- **The fix cycle, part A: the code defects** (one Opus 5.5 · xhigh agent in a scratch copy; 286k
  tokens, 194 tool calls, about 50 minutes in two parts; the session decided what to repair,
  under the owner's order of 2026-12-09 that every finding gets one fix cycle and that no
  permission is asked: the earlier notes had left "which way out" of finding 1 to the owner).
  Its kit and records: `handoff/redgreen-stb04/fix-stb04-group-A/` (report in two parts, the two
  patches, red and green runs per item, `mutants.tsv`, timings).
  - **A1** (finding 1, and finding 6 of the review of STB-04.7): `refineResidual` keeps its start
    and puts it back unless the corrected values are finite and their largest excess is at most
    max(the primal tolerance, the start's excess); `SimplexEngine.basicExcess()` tests finiteness
    explicitly (`primalInfeasibility()` lets a NaN pass). Lean first:
    `verification/lean/ResidualRefinementGuard.lean` (17 theorems, among them
    `guarded_stays_within_tolerance`, `guarded_keeps_an_acceptable_correction`,
    `unguarded_loop_can_leave_the_tolerance`, `finiteness_must_be_tested`). The two failing tests
    of the review of STB-04.7 turned green unchanged and moved into `ResidualRefinementTests`;
    new: `onTheHilbertFamilyEveryCorrectionIsKept` (the put-back fires in 0 of 80 runs),
    `aCorrectionThatLeavesABoundIsPutBackBitForBit`, `aCorrectionThatIsNotFiniteIsPutBackBitForBit`.
  - **A2** (review of STB-04.7, finding 4): where the factors carry updates the loop factors the
    same basis afresh (`factor.refactor(basic:lp:)`, not `refactorize()`, which can swap
    columns); if that throws nothing is corrected and the answer stands. No run of the Hilbert
    family (orders 6 to 14, 72 runs) reaches it.
  - **A3** (finding 2): `CompiledLP.compensatedRowActivity(at:)` (package), on Core's own
    compensated sum (the one of `FarkasCertificate.swift`, now internal: no third copy);
    `maxViolation(at:)` and `Simplex.roundingFloorWarning` read it. Lean:
    `verification/lean/CompensatedRowActivity.lean` (9 theorems: the accumulation is exact; what
    the measure is then off by; `plain_sum_can_miss_the_exact_value`). The rounding of the final
    conversion to a double is an assumption, measured against an exact sum on 400 seeded rows
    (`theRowMeasureIsTheExactExcessToHalfTheFloor`). Cost of `maxViolation`, optimized: 0.94 times
    on 1M sparse nonzeros, 2.32 times on 4M dense ones.
  - **A4** (finding 3): `refine` runs the loop first, then words its two warnings from the answer
    as it is returned.
  - **A5** (finding 4): fault hook `SimplexFaultInjection.skipResidualRefinement`; tests at each
    of the loop's three call sites (`whereRoundingLeavesNothingToRefineTheAnswerEndsOnTheLoop`,
    `anAcceptedPassEndsOnTheLoop`) and on the crossover path
    (`CrossoverRefinementTests.aCrossoverThatKeepsItsBasisEndsOnTheRefinedVertex`); the review's
    two mutants run and killed.
  - **A6** (finding 6): `SimplexEngine.residualRefinementFall` and `CompiledLP.roundingFloorUnits`,
    neither public; §4.9 has their rows.
  - **A7** (review of STB-04.4, findings 1 and 8): a point presolve accepted under its own rule
    earns the warning on both of presolve's paths; a coordinate that is not finite is treated the
    same on both sides. `RoundingFloorWarningFindingTests.swift` is gone, its tests moved
    unchanged into `RoundingFloorWarningTests`.
- **Three older tests turned red through the repairs; settled by the session, changed by the same
  agent**: `RefinementBasisSwapTests.aBasisTheFactorizationAcceptsIsLookedAtAsBefore` expects one
  factorization more (its test double never reports a fresh one, A2);
  `demonstration_underTheFloorTheRefinedViolationIsSometimesAboveTheUnrefinedOne` is now
  `demonstration_onlyThePlainSumPutsTheRefinedViolationAboveTheUnrefinedOne` (**the 8 of 40 runs
  were the plain sum's rounding**: measured with `maxViolation` the refined violation is above the
  unrefined one in none), and `onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne` confirms
  the row's own words on its family, without the floor; `NonConvergenceTests.theModelsAreFeasible`
  compares with the rows' rounding floors (the generator's right-hand side is a plain sum: exactly,
  x = 1 misses a row by up to 3.1e-16).
- **Applied by the session** (both patches at once: the tests need four declarations of the
  sources; the red runs are the agent's, per item, in its scratch copy): `ZTronLPCoreTests` 516
  tests failing only in `DualBoundReviewFindingTests`; `ZTronLPSimplexTests` 293 tests failing only
  in `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests`, one test of
  `ResidualRefinementFindingTests` and STB-05's `PhaseOneValuesFindingTests`;
  `ZTronLPInteriorPointTests` 84, `ZTronLPBranchAndBoundTests` 232, `ZTronLPOptimizerTests` 55,
  `ZTronLPIntegrationTests` 23, `ZTronLPCPSATTests` 115, none failing
  (`handoff/redgreen-stb04/stb04-group-fixA-*.txt`). The two Lean files compiled again by the
  session: clean. The agent's build with warnings as errors in its scratch copy: no error and no
  warning.
- **Left failing on purpose, for the owner** (options and costs in the kit's report):
  `LargeTermRowFindingTests`, 3 tests (the status of a model depends on presolve, whose rule is
  tol × (1 + t) where the engine's is tol × max(1, t); a warning that blames conditioning for a
  violation nothing can move; a basis with a condition estimate of 1 called ill-conditioned when
  the tolerance is under 2.2e-15), and
  `ResidualRefinementFindingTests.aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`
  (orders 6 to 14: the owner's choice of loop; the put-back looks at bounds only, so a correction
  that stays within bounds and raises a violation by one unit in the last place is kept).
- **Shown by no test** (the agent's list): that the code reads the two named constants and not a
  literal 4; A2's branch where the fresh factorization throws, and A2 through `Simplex.solve`; the
  fallback of the measure to the plain sum where a value is not finite (the older tests pass); a
  presolve that keeps a row but changes it. Its Lean model of A1 compares excesses exactly; the
  engine compares rounded ones.
- **Part B** (the test gaps, the wording and three small defects the review confirmed as still
  open from the per-step reviews; a second Opus 5.5 · xhigh agent) follows in its own section.

## The review of STB-05.3 and its fix cycle — for STB-05.5 to 05.7, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-3/report.md`; its two scripts
  under `models/`; 187k tokens, 22 tool calls, 9.6 minutes; read-only, on a frozen copy of
  `refs/steps/STB-05.3`): **1 low defect, 0 unsound claims, 2 test gaps, 1 wording.** "No path leaves
  the boxes on after a normal return, leaks a ray, or reads a stale factor." It traced every way
  out of `runDualPhaseOne` and the state each leaves; confirmed that the author's order and the
  row's give the same verdict (statuses and x can differ only for a boxed nonbasic whose fresh
  |d| is inside the dual tolerance and whose d in the run had the other sign; both are valid
  starts of phase 2; the row's order would read stale factors after a refused update); that the
  `computePrimals` after a flip is dead code in the author's order; that the steepest-edge weights
  depend on the basis only; that no cost shift can happen under the boxes.
- **The fix cycle** (the Opus 5.5 · xhigh agent of this group's cycles, continued; about 96k tokens,
  51 tool calls, 15.2 minutes; kit in `handoff/redgreen-stb05/fix-stb05.3/`). Applied by the session,
  both patches at once (the rewritten test needs the new hook; the red run is the agent's:
  `fix-stb05.3/item1-callers-perturbation-red.txt`): the three phase-1 suites 39 of 39
  (`stb05.3-fix-green.txt`), `ZTronLPSimplexTests` 299 tests failing only in the three suites kept
  red on purpose (`stb05.3-fix-simplex-target.txt`). Its build with warnings as errors in the
  scratch copy: no error and no warning. Recorded as 4 of 4 fixed. The row has what was repaired
  and the tests.
- **Traps the review lists for the later rows** (given to the author with STB-05.5): pass an
  absolute limit; call the function only with `artificialBounds` and `boundsPerturbed` down;
  `.dualInfeasible` is no claim (after a stall's perturbation or an infeasible end of the
  subproblem it is usually residue): route it to the primal method only; a reduced cost that is
  not a number reads as dual feasible in `restoreDualFeasibilityByFlipping` (every comparison is
  false); a stopped outcome's `dualFeasible` after a throw under the boxes is read from the
  subproblem's d; at `.iterationLimit` the engine holds true bounds, factors and fresh d, so the
  ±1e6 boxes of STB-05.6 can follow directly.
- **Open, for the owner** (demonstration tests hold today's behaviour; none started): the limit
  case returns `.iterationLimit` also on a basis that is dual feasible, because the limit is tested
  before optimality, so such a basis goes to the ±1e6 fallback; `rowMax` of the dual ratio test
  counts the columns the boxes fix at [0, 0], which makes an "infeasible" of the subproblem more
  likely (the step's own test `anInfeasibleSubproblemIsNotAVerdict` is that case: the exact
  verdict there would be dual feasible, the test pins the tolerance's answer); the event label of
  the subproblem's iterations is 2.
- **Shown by no test**: a real stall's perturbation inside phase 1 (the hook plants one); a
  caller's perturbation reaching the function through a real path (STB-05.5); the tail's
  refactorization repairing the basis after a refused update; the function on an engine without
  factors.

## The review of STB-05.4 and its fix cycle — for STB-05.5 to 05.7, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-4/report.md`; its script under
  `models/`; 124k tokens, 20 tool calls, 5.2 minutes): **0 defects, 2 test gaps, 1 wording.** It
  confirmed the author's note (on the row's model `Simplex(.dual)` does not pass through
  `runDualPhaseOne`) and checked exactly the model that does: min −x, x − y ≤ 1, x + y ≥ 1, x, y ≥ 0
  (all-logical basis primal infeasible by 1 and dual infeasible by 1; subproblem minimum −1/2 at
  (1/2, 1/2, 0, 1); handed on (1, 0, 1, 1), primal feasible, d = (0, 0, −1/2, −1/2);
  `.dualInfeasible`; the primal method is unbounded along (1/2, 1/2, 0, 1)). Given to the author
  for STB-05.5, with: assert that phase 1 ran and that no ±1e6 box was installed, and run without
  presolve (presolve has an unbounded-column path of its own).
- **The fix cycle** (the group's Opus 5.5 · xhigh fix agent, continued; about 50k tokens, about 10
  minutes; kit in `handoff/redgreen-stb05/fix-stb05.4/`): tests only, see the row. Applied by the
  session: the three phase-1 suites 42 of 42 (`stb05.4-fix-green.txt`), `ZTronLPSimplexTests` 302
  tests failing only in the three suites kept red on purpose (`stb05.4-fix-simplex-target.txt`).
  Recorded as 3 of 3 fixed.
- **Noticed by the fix agent, not repaired** (a comment to correct, and a number for the owner):
  `PhaseOneRunTests.demonstration_basicValuesPassTheFreeBoxDuringTheRun` holds its ceiling of 1e5
  only because the family's LPs with a spread of four decades run on an engine that scales. With
  no scaling anywhere 19 of 20 runs pass 1,000 and **the largest value is 323,384**. So the
  values of dual phase 1 are not far below the 1e6 of the artificial bounds on an unscaled,
  badly scaled model; §4.5's revised sentence is about the scaled engine.

## Dual phase 1, wired into the dual start (STB-05.5) — for STB-05.6, 05.7, STB-06, STB-08, the owner

- **Since this step answers' paths differ**: every run of the dual method whose start is neither
  dual feasible after flips nor primal feasible goes through `runDualPhaseOne` and not through the
  ±1e6 boxes (72 s in the journal; the kit of the group's author agent, applied by the session with
  `kit-stb05.5/edit.py`). The row has the wiring and the tests.
- **Measured** (`handoff/redgreen-stb05/kit-stb05.5/`: `optima.txt`, `hilbert-old-wiring.txt`,
  `hilbert-final.txt`): on the family of 20 LPs the optima agree to 9.9e-16 relative; 99 of 163
  iterations with presolve and 107 of 172 without are phase-1 iterations. Of the 16 Hilbert runs
  that keep their basis in `ResidualRefinementTests`, 15 have the same iterations, objective and
  violations to the last digit; the sixteenth (order 13, free columns, dual) takes one iteration
  less and ends 1.8e-11 lower in objective with a row violation of 1.0e-11 where it had 6.5e-13.
- **In the checkout after the step** (the session's runs): `DualPhaseOneTests` 26 of 26;
  `ZTronLPSimplexTests` 307 tests failing in the two finding suites kept red on purpose and in
  the demonstration that lost its witness; the branch-and-bound, interior point, integration and
  optimizer targets as before the step (`stb05.5-ZTronLP*Tests.txt`).
- **For STB-05.6** (the author's note): the hook should enter as `min(cap, iterations + hook)`; with
  a spent cap the fallback installs the boxes for nothing and the row's warning would sit on a
  run that cannot continue.
- **Shown by no test** (the author's list): a cap spent inside phase 1 in a whole `Simplex` solve
  (the test presets `iterations` and calls the start); a face pass that really leaves a bound
  perturbation (the state is planted); a stall inside phase 1; `.incremental` starts and the
  release corpus (STB-05.7).
- Cost of the author for this step: about 141k tokens, 56 tool calls, 38.7 minutes (679k in all so
  far). The checkout changed three times while it worked (the fix cycles); it synced each time.

## Dual phase 1, the fallback and its hook (STB-05.6) — for STB-05.7, STB-06, the owner

- **Built** (88 s in the journal; the kit of the group's author agent, applied by the session with
  `kit-stb05.6/edit.py`): see the row. `runDualFromAnyStart` now reads, at the limit of phase 1:
  `if iterations >= cap { return .iterationLimit }`, then the warning unless the run has already
  installed the ±1e6 boxes once, then the old lines.
- **The decision that differs from the row's letter**: no fallback and no warning at a spent cap.
  It makes the warning true wherever it appears and returns the consistent state phase 1 leaves
  (true bounds and costs, a factored basis, x_B and d recomputed) where the old lines left a stale
  point (finding 1 of the review of STB-05.5, whose repair of `removeArtificialBounds` was still
  being built by the fix cycle when this step was applied: it lands after it).
- **What follows from the cap as phase 1's limit** (the author's point, for the owner): in a real
  run the fallback never happens. Before the group a start that stalled inside the ±1e6 boxes
  also had the whole cap; what is gone is the second try by another construction. A budget for
  phase 1 would bring it back and needs a named constant and an entry in §4.9.
- **Measured**: on the family's 40 runs 326 iterations with the old start, 335 through phase 1.
- **Shown by no test** (the author's list): a fallback in a real run (none can happen with the hook
  at `nil`); a hook limit that ends phase 1 after a stall's perturbation; two fallbacks inside
  one `run` (the once-per-run test calls the start twice directly).
- Cost of the author for this step: about 47k tokens, 15 tool calls, 11.4 minutes (725k in all so
  far).

## STB-05.6, what was applied, exactly — a correction of the record

- **A mix-up in the application of STB-05.6, found by the author and reported at once.** After the
  session had told the author of the review of STB-05.5, the author amended its kit folder
  `kits/STB-05.6/` in place (04:32 local) while the session was applying it. The session's `tests`
  step took the first version of the tests; its `final` step took the amended `edit.py`. So the
  step's snapshot (`refs/steps/STB-05.6`) holds: **the code and the tests of the first version**
  (the code is the same in both versions), and **two comments in the amended wording** (the doc of
  `runDualFromAnyStart` and the header of `SimplexEngine+Dual.swift`, which say what the code does
  in the two cases: a hook limit with iterations left, a spent cap). The file kept as
  `handoff/redgreen-stb05/kit-stb05.6/edit.py` is the amended script, not the one whose tests
  were installed. The red and green runs of the step (`stb05.6-red.txt`, `stb05.6-green.txt`) are
  of what the checkout held.
- **The amendment, applied after the step** (`kit-stb05.6-amend/`, tests only): `aSpentCapDoesNotFallBack`
  now also asserts that a start ending at a spent cap returns the consistent state phase 1 left
  (every row's activity equals its logical's value to 1e-9; d equals the reduced costs of a fresh
  factorization to 1e-9). The author's rehearsal: red with STB-05.6's wiring taken out (6 issues,
  among them a residual of 3,978,112 on the first LP of the family: the stale x_B of finding 1 of
  the review of STB-05.5), green on the source as it is. In the checkout: `DualPhaseOneTests` 29
  of 29 (`stb05.6-amend-green.txt`).
- The old and the new assertion of the test STB-05.6 replaced: `theIterationLimitKeepsTheBigBoxes`
  had `capped == .iterationLimit`, 1 install, 8 iterations, 1 phase-1 iteration;
  `aSpentCapDoesNotFallBack` has `.iterationLimit`, 8 iterations, 1 phase-1 iteration, 0 installs,
  no warning, and with the amendment the two consistency lines.
- For the rest of the run: a kit that has been handed over is not changed in place; a change goes
  into a new folder (the author's own rule since).

## The closing review of group STB-04, its fix cycle, part B — for STB-08, the owner

- **Part B: what the closing review confirmed as still open from the per-step reviews of STB-04.1
  to 04.7** (a second Opus 5.5 · xhigh agent in a scratch copy; 195k tokens, 192 tool calls, 50.3
  minutes; kit and records in `handoff/redgreen-stb04/fix-stb04-group-B/`: its report, the two
  patches, `mutants.tsv`, the red runs of B1 to B3).
  - **B1, repaired**: the interior point's record never carried the warning of §4.3
    (`InteriorPoint.runCrossover` handed `Simplex.postsolved` no rule to judge by). It now does
    (`relativeRule: tolerances`). `CrossoverRoundingFloorWarningTests`
    (`Tests/ZTronLPInteriorPointTests/`, new). **This is what row STB-08.3 needs**: three of its
    four instances run `InteriorPoint()`, and its "or the record carries the warning" could not
    hold there before.
  - **B2, repaired**: the warning of `Simplex.postsolved` was in the record only; a listener now
    receives it once, from a simplex solve and from an interior point solve whose answer is the
    crossover's vertex (`Simplex.postsolvedWithRoundingFloorWarning`; `postsolved` keeps its
    signature). No lock and no `@unchecked Sendable` in the tests.
  - **B3, left failing on purpose, for the owner** (the notes of STB-04.3 gave it to them): a root
    point of the wrong length, from a node engine of the user's, traps in `BranchAndBound`
    (`RootPointLengthFindingTests`, in `IncumbentViolationTests.swift`; an exit test: SIGTRAP).
    Options: (a) on the pure-LP path such a point, or one that is not finite, gives
    `.numericalFailure` without a point, as `IncumbentRule` does on the tree path (one comparison;
    the session's recommendation); (b) pass it through with `violation` nil; (c) keep the trap and
    document it in `NodeLPStrategy`. **Since this test `ZTronLPBranchAndBoundTests` exits 1.**
  - **Test gaps closed, each with its mutant run** (14 mutants, `mutants.tsv`): the four tests of
    STB-04.1 never seen red (each killed by its test); "measured last"
    (`theWithdrawnClaimsPointCarriesItsViolation`); a record without a point has no violation
    (`aRecordWithoutAPointHasNoViolation`); the switch leaves a stopped answer alone
    (`theSwitchLeavesAStoppedAnswerAlone`); the three mutants of `residualCorrection` the review of
    STB-04.6 read as passing (`aRowWhosePlainSumMissesByMoreThanItsFloorIsUnderItAfterOneCall`;
    measured: one of the three was already killed by an older test, another by STB-04.7's loop
    tests); the guard of the disturbed test (1e7 floors where it asked 1,000); which problem
    branch and bound measures on
    (`IncumbentViolationTests.theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy`); the
    put-back made unconditional is killed by `onTheHilbertFamilyEveryCorrectionIsKept` (80 issues).
  - **Sentences corrected**: the doc of `SolveRecord.violation` and of
    `Simplex.InfeasiblePointViolation`; the doc of `residualCorrection` (the compensated sum is
    not exact; a plain sum can be off by the whole residual; the exact-arithmetic claim names its
    conditions and what the Lean file takes as given); three test comments.
  - **The owner's choices, each now held by a named test** (no repair): a scaled input without
    presolve is measured across two spaces (a new demonstration beside `ScaledInputTests`); under
    an incremental warm start the changed problem is measured (new demonstration); with the
    interior engine the root analysis is measured on the tightened copy (existing demonstration);
    one call of the correction can fail to lower the residual (new demonstration, Hilbert orders
    56 to 60: after/before up to 4.5); the second correction is applied whatever the first left
    (existing tests); a row's violation traded for a column's (existing tests); at the refined
    tolerance the answer gets no correction (new demonstration); the cost on the warning path
    (named, no test).
- **Applied by the session**: the tests patch first: `CrossoverRoundingFloorWarningTests` and the
  listener test red in the checkout (7 issues, `stb04-group-fixB-red.txt`); then the sources
  patch: green (`stb04-group-fixB-green.txt`); then the seven targets
  (`stb04-group-fixB-ZTronLP*Tests.txt`).
- **Noticed by the agent, not repaired** (each for a later decision): with presolve on, the
  interior point answers the large-term row from presolve's own record, which gets no floor
  warning; the other warnings of `postsolved` (the withdrawn claims) still reach the record only;
  a listener hears the crossover's floor warning also when the interior point then returns its
  own solution; `Simplex.roundingFloorWarning` traps on a model with no rows if handed a row
  violation above the threshold (only an inconsistent violation can do that).
- **The journal's counts after both parts**: STB-04.1 9 of 9; STB-04.2 7 of 9 (open: 1 and 9, the
  owner's); STB-04.3 4 of 6 (open: 2, the owner's, and 4, B3 above); STB-04.4 11 of 12 (open: 12,
  cost); STB-04.6 9 of 12 (open: 1 and 2, the owner's choice of loop, and 6 in part); STB-04.7 7
  of 9 (open: 2 and 8, the owner's); STB-04.8 (the closing review) 6 of 6.

## The review of STB-05.5 and its fix cycle — for STB-05.7, STB-06, STB-08, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-5/report.md`; its script under
  `models/`; 209k tokens, 44 tool calls, 9.6 minutes; read-only, on a frozen copy of
  `refs/steps/STB-05.5`): **1 defect, 0 unsound claims, 1 test gap (suspected), 1 wording.** The
  wiring is found sound path by path: `runDualFromAnyStart`'s only caller is `drive`; phase 1 is
  reached from `run`'s main pass with every flag down, and from `secondOpinion` and
  `repeatUnbounded` after `restoreTrueData`; nothing of the subproblem reaches the claim checks of
  §4.1; the cutoff is handled rightly.
  - **"An `.incremental` start never enters phase 1" (row STB-05.7) is not a property of the code**:
    the start does not look at the kind of warm start. A node can enter phase 1 when
    `refactorize` repairs a singular parent basis and leaves a free or one-sided column with a
    reduced cost of the wrong sign, or when a fresh factorization pushes a reduced cost that was
    inside the tolerance at the parent just past it while the branching has made x_B infeasible.
    Given to the author for STB-05.7, as a measurement to make.
  - What the step changed that its tests do not look at: an infeasible model can now be concluded
    by the dual method in phase 2 (its `dualRay` and `method` then differ from before, and a ray
    that fails adds `secondOpinion`'s warning, which the old path never showed);
    `SimplexAnalysis.phase1Iterations` for the dual method now counts the subproblem's iterations
    plus the primal method's own phase 1, which the public doc of the field does not say.
- **The fix cycle** (the group's Opus 5.5 · xhigh fix agent, continued; about 60 tool calls, 27.6
  minutes, most of it re-syncing: the checkout moved twice under it; kit in
  `handoff/redgreen-stb05/fix-stb05.5/`). Applied by the session: the tests patch first, red in
  the checkout (3 issues), then the sources patch: the four suites 82 of 82
  (`stb05.5-fix-green.txt`); the four targets after it (`stb05.5-fix-ZTronLP*Tests.txt`). The row
  has the repair and the tests. Recorded as 3 of 3 (the defect repaired; the gap measured as not
  there, with a test added all the same; the wording: `installArtificialBounds`' doc by the cycle,
  the doc of `runDualFromAnyStart` and the file header by STB-05.6).
- **A slip of the review, corrected by the review of STB-05.6**: its model (min x + y, x + 2y = 1,
  x free, y ≥ 0) is unbounded (x = 1 − 2y gives 1 − y); "the optimum is 1" is the value of a
  feasible point. No test asserts an objective on it.
- **What a healthy run pays for the repair**: nothing. `removeArtificialBounds` has one caller, the
  fallback, which a run reaches only through the hook `phaseOneIterationLimit`.
- **Shown by no test**: the fallback's branch that factors when the boxed run left no factors;
  the stale point is reachable in tests only through the hook; the property of the moved finding
  test (a run that keeps its basis reports no larger violation than the unrefined run) is
  without a witness on orders 6 to 14, not proved: the put-back of `refineResidual` compares the
  excess over bounds, not the row violation.

## The review of STB-05.6 and its fix cycle — for STB-05.7, the owner

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb05-6/report.md`; its script under
  `models/`; 161k tokens, 27 tool calls, 6.7 minutes): **0 defects, 1 test gap, 1 wording.** It traced
  the state the start returns at a spent cap (true bounds and costs, a factored basis, x and d of
  that basis) and what a run makes of it on the model of the review of STB-05.5:
  `.feasible(stoppedBy: .iterationLimit)`, objective 1, the point (1, 0), violation 0, no bound,
  no warning. "Decision 2 loses nothing": the old lines plus the repair would return the same
  point after an install, a removal and a warning that says "continuing". It also corrected a slip
  of the review of STB-05.5 (that model is unbounded).
- **The fix cycle** (the group's Opus 5.5 · xhigh fix agent, continued; about 19 tool calls, 11
  minutes; kit in `handoff/redgreen-stb05/fix-stb05.6/`): tests and one doc sentence, see the row.
  Applied by the session: the four suites 85 of 85 (`stb05.6-fix-green.txt`);
  `ZTronLPSimplexTests` 328 tests failing only in the two finding suites kept red on purpose
  (`stb05.6-fix-simplex-target.txt`). Two mutants run. Recorded as 2 of 2 fixed.
- **Open, for the owner** (both reviews of the fallback say the same): accept that a spent cap does
  not install the ±1e6 boxes (the row's letter says it does)? And should phase 1 get a budget of
  its own (a named constant with a §4.9 entry), so that the fallback can fire in a real run, as
  §3.2's "a mechanism that catches the feature's failure and falls back" asks; or should §4.5's
  last sentence say that the boxes are reached only through a test's hook?
- **Shown by no test**: the overflow of `cap - iterations` with a negative `maxIterations` near
  `Int.min` (reachable only through the hook).

## Dual phase 1 on the corpus (STB-05.7) — for the group's closing review, STB-06, STB-08, the owner

- **Built** (124 s in the journal; the kit of the group's author agent, tests only, applied by the
  session with `kit-stb05.7/edit.py`): see the row. The measurements are in
  `handoff/redgreen-stb05/kit-stb05.7/measurements.txt` (one line per netlib run and the node
  count) and `netlib-perturbation-off.txt`.
- **The finding: a stall of phase 1 on `israel` without presolve and scaling.** Numbers in the row.
  It bears on two decisions of the group: with the run's cap as phase 1's only limit (STB-05.5)
  and no fallback at a spent cap (STB-05.6), a stalled subproblem takes the whole run with it;
  the fallback, which needs 228 iterations there, is never reached. Why the subproblem stalls
  where the ±1e6 run did not is not established (the author measured the stall, not its cause;
  the group's closing review is asked).
- **The repair, decided by the session under the owner's order of 2026-12-09** (every finding gets
  one fix cycle; no permission is asked) **and to be confirmed by the owner**: phase 1 gets an
  iteration limit of its own, `m + n` iterations counted from the call (a named constant; §4.5
  ends "the ±1e6 boxes stay as the fallback when the subproblem hits its iteration limit", and
  §3.2 asks every feature for a limit in work units and a mechanism that falls back; the rows had
  given phase 1 no limit, so the fallback was reached only through a test's hook). The number
  comes from the author's measurements: the healthy netlib runs need at most 0.55 × (m + n)
  iterations in phase 1 (`stocfor1` without presolve: 125 of 228), the stalled run 4.2 × (m + n).
  On `israel` that is 316 iterations in phase 1 and then the fallback's 228. Being built by the
  group's Opus 5.5 · xhigh fix agent; its record follows in its own section.
- **Measured, for the owner**: phase 1 is not cheaper than the ±1e6 start on netlib: 3,291
  iterations against 3,129 on the 25 runs without the stalled one (more in 9 runs, fewer in 1);
  on the family of STB-05.3, 335 against 326. What the group buys is the size of the values
  (9,219 on the scaled family where the boxes were at 1e6), not iterations.
- **Shown by no test** (the author's list): why the subproblem stalls on `israel`; node LPs of a real
  search (the walk branches without bounding, with one engine); a node whose parent basis the
  factorization repairs (none occurred); models beyond the 13 of netlib.
- Cost of the author for this step: about 82k tokens, 37 tool calls, 34.8 minutes, two release
  builds in its scratch copy (846k tokens in all for the group's seven steps).

## The stall of phase 1 on `israel`, repaired (after STB-05.7) — for STB-06, STB-08, the owner

- **The repair of the finding of STB-05.7**, by the group's Opus 5.5 · xhigh fix agent in a scratch
  copy (kit and records in `handoff/redgreen-stb05/fix-stb05.7-israel/`: its report, the two
  patches, `mutants.tsv`, `measure-totals.txt`, `measure-israel.txt`). **Decided by the session,
  twice, under the owner's order that no permission is asked; to be confirmed by the owner.**
  - *First decision, wrong in its premise*: a limit of phase 1's own (m + n iterations) behind which
    the fallback of STB-05.6 takes over from where phase 1 left. The agent measured before it
    built and stopped: on `israel` the ±1e6 run from the basis phase 1 leaves stalls as well
    (1,325 iterations under `.onStall`, 4,678 under `.off`), so under the finding test's cap of 600
    the run would still end at the limit.
  - *Second decision, built*: the same limit, and **the fallback restarts from the basis the start
    was entered with** (kept as `refine` keeps an answer, put back with `reinstate`, factored
    afresh, x_B and d recomputed, the start's flips; then the warning and the ±1e6 lines as they
    were). It is then exactly the start before phase 1: on `israel` 316 + 228 = 544 iterations
    with and without perturbation. At a spent cap nothing changes (STB-05.6's decision stands).
- **The number** (`SimplexEngine.phaseOneBudgetFactor`, 1; §4.9; a choice): measured on 66 runs
  (netlib 13 × 2, the family 20 × 2, the default perturbation):

  | Phase 1's limit | Runs that fall back | Iterations, fallback from where phase 1 stopped | Iterations, fallback from the start's basis (built) | In phase 1 |
  |---|---|---|---|---|
  | none (before) | 0 | 5,125 | — | 2,281 |
  | 1 × (m + n) | `israel` without presolve | 5,267 | 4,170 | 1,272 |
  | 2 × (m + n) | `israel` without presolve | 5,621 | 4,486 | 1,588 |

  The other 65 runs are identical in every row (3,626 iterations together). The largest share of
  m + n a run other than `israel` spends in phase 1 is 0.548 (`stocfor1` without presolve, 125 of
  228), then 0.50 and 0.47.
- **Tests**: the finding test `phaseOneEndsOnIsrael` (red in the checkout before the repair,
  `stb05.7-finding-red.txt`: 2 issues) is green unchanged and moved into `PhaseOneRunTests`;
  `PhaseOneStallFindingTests.swift` is gone. New in `PhaseOneRunTests`:
  `israelFallsBackAtTheBudgetFromItsStart` (one install, the warning once, 316 iterations in phase
  1, the total 316 plus the fallback alone), `theBudgetIsCountedFromTheCall`,
  `theFallbackAfterABudgetStopIsTheOldStart` (the family with the hook at 1 and 2 against 0: same
  status, basis and values; iterations minus the hook equal), `aCapUnderTheBudgetRules`,
  `theHookReplacesTheBudget`, `aRefusedFactorizationOfTheStartsBasisIsRepairedAsTheStartRepairsIt`,
  `aStartPastANegativeCapDoesNotOverflow` (a guard the agent added: without the hook the
  difference cap − iterations was formed in every run and a negative `maxIterations` trapped), and
  `demonstration_aPhaseOneThatNeedsExactlyItsBudgetFallsBack` (the limit is tested before
  optimality: a phase 1 that needs exactly k pivots falls back when given k). One expectation of
  the author's `netlibAgreesThroughPhaseOneAndThroughTheFallback` changed with the repair: 0
  installs on every run became 0 on every run but `israel` without presolve, which has 1. Six
  mutants run, each killed (`mutants.tsv`).
- **What a healthy run pays**: one copy of the start per start that reaches phase 1 (four arrays
  of m + n entries and two of m, copied on first write). A run that falls back pays one
  refactorization and one solve each way.
- **For a reader of the record of STB-05.6**: the fallback, when it is reached through phase 1's
  own limit, no longer takes over from where phase 1 left; and a real run can now reach it.
- **Shown by no test**: a restart whose reinstated basis the repair of the factorization actually
  changes; a warm start falling back through the budget (the steepest-edge and pricing weights
  are reset to 1 by `reinstate`, as at a cold start); models beyond netlib's 13 and the family
  (the factor is measured on those alone); why the subproblem stalls on `israel`.

## Start perturbation and the clean-up (STB-06.1 to STB-06.5) — for STB-07, STB-08, the group's review, the owner

- **Built** (2026-12-09; 65, 40, 28, 56 and 58 s in the journal; the owner's order of that day: "Close
  STB 04.8 up to 08.4 …"): the five steps prepared in one go as kits by one Fable 5.2 · high
  author agent in a scratch copy (the rows name no review between the steps), delivered twice:
  the first delivery (468k tokens, 74.5 minutes; `handoff/redgreen-stb06/REPORT-first-delivery.md`)
  was rehearsed before the repair of the stall of dual phase 1 landed; the second
  (`REPORT-second-delivery.md`, 66k tokens more) is re-based on the tree with phase 1's budget and
  is what the session applied, kit by kit, each red against its stub and green after
  (`stb06.N-red.txt`, `stb06.N-green.txt`; the scripts in `kit-stb06.N/`).
- **Lean first** (`verification/lean/StartPerturbation.lean`, 567 lines, 34 theorems, one Opus 5.5 ·
  high round for this group and STB-07 together: 151k tokens, 8.5 minutes; compiled by the session
  too, clean). One statement of the brief refuted in general and proved with the hypothesis it
  lacked (see row STB-06.2).
- **Eight decisions of the author that go beyond the rows or change a row's wording**, each built
  and tested, each in its row, each put to the group's review:
  1. one line in `SimplexEngine+Primal.swift`, outside the group's file list (06.1);
  2. "before its first iteration" is once per run, at the first entry of `runDual` that is not
     under the boxes of dual phase 1 (06.2);
  3. a run with a cutoff is not perturbed at its start (06.2);
  4. the row's test of 06.2 is true only for costs of 0 (the other reading is a finding test);
  5. `Simplex.solve` keeps an `.incremental` start as one (06.3);
  6. a clean-up that reaches the run's iteration limit ends the run as `.iterationLimit` (06.4);
  7. the warning of a long clean-up is given when it has returned, with its count (06.4);
  8. a second test file for the findings, and a constant `longCleanUpIterations` that §4.9 did not
     list (amended).
- **The two findings, failing on purpose** (`StartPerturbationFindingTests`):
  - *The rule of §4.6 does not see ties.* At a cold start from the all-logical basis the reduced
    costs are the costs, so "more than 30% of the nonbasic reduced costs are zero" measures the
    share of zero cost coefficients. An assignment LP with every cost 1 is degenerate in ties,
    not in zeros: it is not perturbed (order 80: 3,240 iterations, 14 s; 157 and 0.14 s under
    `.always`). A set-partitioning relaxation with positive costs is in the same case.
  - *A stop of a run perturbed at its start carries no bound.* beaconfd, afiro, kb2, share2b.
    Node LPs and probes are not touched (`.incremental`); a root LP stopped by a limit is.
- **With the budget of dual phase 1** (the second delivery's report): a stall inside phase 1 no
  longer exists to test; the planted LP of finding B2-03 (seed 1356, dense LU, equilibration) now
  stalls in the dual run inside the ±1e6 fallback, where `.off` is still pivoting at 8,000
  iterations and `.onStall` and `.automatic` take 1,749 (`.always` 197). The fallback's dual entry
  is the run's start: israel without presolve and scaling is perturbed once there and takes 539
  iterations (544 under `.onStall`).
- **Shown by no test** (the author's list): the primal stall rule under `.automatic` (no model in
  the package makes the primal method stall); which of the two dual stall rules answers the
  planted LP's stall; a bound clean-up of more than 500 iterations, and the warning for it; a
  clean-up stopped by the gate. No mutation run was made.
- **For the record steps**: README line 173 ("The clean-up after a perturbation … may each add up to
  500") and line 308 (three cases of `Perturbation`) are no longer true; §4.6 names
  `SimplexEngine.cleanupIterationLimit` where the hook is `SimplexFaultInjection.cleanupIterationLimit`.
- **In the checkout after the group** (the session's runs, `handoff/redgreen-stb06/stb06.5-*.txt`):
  `StartPerturbationTests` 32 of 32; `ZTronLPSimplexTests` 373 tests in 47 suites, failing only in
  `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests` and the group's own
  `StartPerturbationFindingTests` (4 issues, on purpose); `ZTronLPBranchAndBoundTests` 234 tests,
  failing only in `RootPointLengthFindingTests` (STB-04's, on purpose); `ZTronLPInteriorPointTests`
  86, `ZTronLPOptimizerTests` 55, `ZTronLPIntegrationTests` 23 and `ZTronLPCPSATTests` 115, none
  failing; `swift test -c release --filter NetlibSimplexTests` passes (4 tests, 52 cases: the same
  optima). **`ZTronLPLivenessTests`: 26 tests, 1 failing**, a latency test
  (`L8PoolStarvationTests.aTimerKeepsTickingWhileEveryCoreSolves`: the 99th percentile of a
  timer's lateness above its 50 ms bound), run while four other builds were going on (load
  average 10 to 40); the author's three runs in its scratch copy failed other latency tests
  under load and passed 26 of 26 at a load of 34. To be run again on a quiet machine before the
  failure is called load. `Scripts/lint.sh` exits 1 on `UnscaledResolveTests.swift:1632-1633`
  (rules C3 and C6), as before the group; it names no file of the group (`stb06.5-lint.txt`).
  The build with warnings as errors: the author's, in its scratch copy, after every step: no
  error and no warning.

## Bound shifting (STB-07.1 to STB-07.5) — for STB-08, the group's review, the owner

- **Built** (2026-12-09; 47, 29, 35, 17 and 18 s in the journal): the five steps prepared in one go as
  kits by one Fable 5.2 · high author agent in a scratch copy (535k tokens, 81 minutes for the
  first delivery; `handoff/redgreen-stb07/REPORT-first-delivery.md`), re-based after STB-06 had
  landed (`REPORT-second-delivery.md`; the scripts unchanged, two tests of kit 5 changed places)
  and applied by the session, kit by kit (`stb07.N-red.txt`, `stb07.N-green.txt`; `kit-stb07.N/`).
- **Lean first** (`verification/lean/BoundShift.lean`, 577 lines, 24 theorems; compiled by the
  session too, clean). Two statements of the brief refuted and proved in their true form (the
  accumulation of shifts; the fixed variable): see row STB-07.1.
- **The group needs STB-06.4**, measured: see row STB-07.3. With the cap lifted, instance 5069 is
  solved again, at 3.8 times the iterations.
- **Decisions of the author**: the condition that keeps shifts out of clean-up passes and the
  refinement pass (beyond the row's letter, with its test); the hook's choice of variable; the
  family's seeds. **Offered, not built**: a switch for the rule capped from the true bound; a
  switch for "shift only once the old path has returned N times" (every run the old code solved
  would then run as before, but the row's "zero returns" test could not hold under it).
- **The finding outside the rows** (red on purpose): an "optimal" on updated factors under large
  drift, in a run with an iteration budget: see row STB-07.5. A whole solve is right, because its
  refinement pass recomputes the vertex.
- **Shown by no test** (the author's list): the stall perturbation after a shift (the flag that
  says "bounds are shifted" is the one `runPrimal` reads as "do not perturb on a stall": after one
  shift `.onStall` and `.automatic` no longer perturb for the rest of that loop; no LP in the
  package makes the primal method stall for 1,000 iterations); real drift beyond instance 5069
  (the rest is the hook); a run that ends `unbounded` with a basic variable between a shifted and a
  true bound.
- **Numbers on the final tree** (the second delivery): the family under `(every: 5, amount: 5e-6)`:
  0 returns, 1 to 5 pushes a run, 0 clean-up iterations; under `(every: 1, amount: 5e-6)` 9 of 40
  runs return, at most twice, all optimal at the optimum; with an iteration budget under
  `(1, 1e-3)` 21 of 40 end "optimal" on a point that violates a row by 2.6e-3 to 4.0e-3.
- **In the checkout after the group** (the session's runs, `handoff/redgreen-stb07/stb07.5-*.txt`):
  `BoundShiftTests` 26 of 26; `ZTronLPSimplexTests` 400 tests in 49 suites, failing only in the
  finding suites kept red on purpose (`BoundShiftFindingTests`, 2 issues, the group's own;
  `StartPerturbationFindingTests`; `LargeTermRowFindingTests`; `CheckedDualBoundFindingTests`);
  `ZTronLPBranchAndBoundTests` 234 tests, failing only in `RootPointLengthFindingTests`;
  `ZTronLPInteriorPointTests` 86, `ZTronLPOptimizerTests` 55, `ZTronLPIntegrationTests` 23 and
  `ZTronLPCPSATTests` 115, none failing. `Scripts/lint.sh` exits 1 on
  `UnscaledResolveTests.swift:1632-1633`, as before the group; it names no file of the group.
  The build with warnings as errors: the author's, in its scratch copy, on every step's final
  state: no error and no warning.

## The closing review of group STB-05 and its fix cycle — for STB-06, STB-08, the owner

- **The review** (Fable 5.2 · xhigh, a fresh agent, 2026-12-09; `handoff/review-stb05-group/report.md`;
  its 14 scripts under `models/`, among them a Python re-implementation of the dual loop and of
  phase 1 with numpy, which reproduced four of the author's measurements on netlib; 494k tokens,
  78 tool calls, 39.6 minutes; read-only, on a frozen copy of `refs/steps/STB-05.7`, that is before
  the repair of the stall on `israel`). **7 findings: 3 defects, 1 unsound claim, 2 test gaps, 1
  wording; 6 new.** Rows STB-05.1 to 05.6 found built as they and §4.5 say.
  1. A defect: the ±1e6 fallback started from the basis phase 1 stopped on, which after a stalled
     phase 1 is the stalled basis. **Repaired before the report arrived** (the fallback restarts
     from the entered basis; "The stall of phase 1 on `israel`, repaired").
  2. A defect, and the cause of the stall: under the boxes `.always` behaves as `.off`. In the
     reviewer's model the stall is a plateau the first pivot enters: row B174 of `israel` is the
     cost row but for five columns; under the boxes its logical is the most violated row and is
     taken first; its ratio test is an 84-way tie; after it every ratio test ties at 0 and nothing
     breaks the ties. With Bland's row choice from the first pivot the subproblem ends dual
     feasible after 5 pivots. Ruled out: `rowMax`, the [0, 0] boxes, the steepest-edge weights.
  3. A test gap: nothing took a node's bounds through the removal.
  4. An unsound claim: the walk of STB-05.7's measurement solved its node LPs as whole solves
     (with the refinement pass), where branch and bound always passes an iteration limit.
  5. A low defect: after a phase 1 that stopped, `installArtificialBounds` moved 72 nonbasics
     onto ±1e6 where 1 was dual infeasible. It no longer occurs: since the restart the install
     always follows the entered basis.
  6. A test gap: nothing showed that phase 2 and the primal hand-over run under the run's cap
     and not under phase 1's limit.
  7. Wording: the doc of `.always`; a test comment; a sentence of row STB-05.3.
- **The fix cycle** (the group's Opus 5.5 · xhigh fix agent, continued; about 90 tool calls, 52
  minutes, three re-syncs while STB-06 and STB-07 landed; kit and records in
  `handoff/redgreen-stb05/fix-stb05-group/`). **No code line changed**: tests and doc comments.
  Applied by the session: the three phase-1 suites 79 of 79 (`stb05-group-fix-green.txt`; the
  suites now take about 160 s: the `israel` runs with a cap of 5,000 are in them);
  `ZTronLPSimplexTests` 409 tests failing only in the four finding suites kept red on purpose
  (`stb05-group-fix-simplex-target.txt`). Nine tests added to `PhaseOneRunTests`:
  - `theFallbackSolvesIsraelFromWherePhaseOneStopped` (finding 1: the hook at 1 and at 316 under
    `.off`: 229 and 544 iterations, one install; without the restart the run ends at the cap or
    after 4,994);
  - `.always` added to the two `israel` tests (finding 2: 539 = 316 + 223 iterations; the dual
    run inside the boxes is perturbed at its start), and
    `demonstration_israelsSubproblemIsAtMinusOneAtPivots100And300` (on the engine the subproblem
    starts at −3,593 and is −1 at pivots 100 and 300);
  - `aNodeThatEntersPhaseOneKeepsItsBounds` (finding 3; Lean:
    `verification/lean/NodeKeepsItsBounds.lean`, `node_optimum`, `root_optimum`,
    `root_point_is_not_a_node_point`, compiled by the session too; the mutant that restores the
    problem's bounds is killed by this test alone);
  - `noNodeLPSolvedAsBranchAndBoundSolvesItEntersPhaseOne` (finding 4: with an iteration limit of
    max(1,000, 10·(m + n)) and a cutoff at the incumbent less the gap's slack: **2,214 node LPs,
    none enters phase 1**, 186 stopped at the cutoff, none at the limit, 56 incumbents);
  - `theFallbackMovesOnlyWhatIsDualInfeasible` (finding 5: on `israel` 24 nonbasics moved, the 24
    that are dual infeasible);
  - `phaseTwoRunsUnderTheRunsCap` (finding 6: before it both mutants died only by accident of the
    budget's size; with the factor at 10 one survived every test);
  - three demonstrations: the primal method alone shows the same two numbers the comment had
    read as "phase 1 ran"; on `israel` the stall perturbation of `.onStall` comes after pivot
    1,100 (with m + n under 1,000 the budget always ends phase 1 first; above 1,000 the stall
    perturbation comes first if the subproblem goes 1,000 pivots without growth); the arithmetic
    of the dual loop's first stall rule (below).
- **Found by the fix agent beside its brief, a defect older than the group**: the first stall rule
  of `runDual` never sees growth: its reference starts at −∞, the comparison is with a NaN, so
  the rule fires 1,000 pivots after the call whenever more than 0.3 of the basic variables sit
  on a bound, also on a run that is still improving (the primal loop's rule has the same
  pattern). `Simplex.Perturbation.onStall`'s doc says "without progress". No engine witness on
  netlib; its red test and a measured repair are a cycle of their own (its section follows).
- **Recorded as 7 of 7** once the doc of `.always` (finding 7, in `Simplex.swift`) has landed with
  the fix cycle of group STB-06's review: until then 6 of 7.
- **Open, for the owner** (the review's list, none started): whether the subproblem's costs are
  perturbed (in the reviewer's model, perturbed at its start `israel`'s phase 1 ends dual
  feasible after 125 pivots, 258 in all against 242 for the ±1e6 start, and the healthy netlib
  runs are unchanged); the verdict on true or perturbed costs after that; from what the budget
  is set (a stall test beside it); §4.5's acceptance (phase 1 took more iterations on every
  corpus measured); a boxed nonbasic within the tolerance going back to the bound it was on.
- **Shown by no test**: the cause of the stall on the engine (only the plateau's values); node LPs
  of a real tree search (no node selection, no retries, no cutoff by objective step); finding 5 on
  a node's warm start.

## The MIPLIB stability tests (STB-08.1 to STB-08.4) — for G6, the group's review, the owner

- **Built** (2026-12-09; four test-only steps, 3, 2, 3 and 3 s in the journal: the files went in;
  the release runs are machine time and ran afterwards): prepared in one go as kits by one Sonnet
  5.5 · medium author agent in a scratch copy with the corpus linked in (174k tokens, 30 minutes,
  one cold release build of 4 minutes), re-measured and re-delivered on the final tree after
  STB-06 and STB-07 had landed (30k tokens more), and applied by the session. Reports:
  `handoff/redgreen-stb08/REPORT-first-delivery*.md`, `REPORT-second-delivery*.md`; the scripts in
  `kit-stb08.N/`.
- **What the named instances do on the final tree** (release, in the checkout, load average 34 to
  94; `stb08-release-stability-checkout.txt`, `stb08-release-findings-checkout.txt`):

  | Instance | Engine | Answer | The row's test |
  |---|---|---|---|
  | `supportcase35` | dual simplex | optimal, −76,800 to 4e-16 relative, 12 s | passes |
  | `ab67-40-100` | dual simplex | optimal, −11552655490.99, 43 s (a numerical failure before STB-06.4) | passes |
  | `neos-585467` | dual simplex | optimal; rows to 5.8e-11, floor 1.9e-9 | passes |
  | `bley_xs1` | interior point | optimal; rows to 2.7e-13, floor 3.6e-12 (a numerical failure before STB-07) | passes |
  | `neos-3135526-osun` | interior point | optimal with a row missed by 5.4e-5, no warning | **fails** |
  | `neos-3421095-cinca` | interior point | differs from run to run; 4 of 5 runs miss a row by 47 to 107 | **fails** |
  | `shiftreg5-1` | interior point, 60 s | optimal with a bound 0.58 above the optimum | **fails** |

  So of the stability findings of §2.3 that the group holds, four are answered as the
  specification asks and three are not; the three are in the interior point's path, which
  groups STB-01 to STB-07 did not change (the crossover's vertex has no check on the problem
  before scaling; a stopped crossover leaves the interior solution as optimal; the interior
  iterate is not deterministic). They go to the group's review and its fix cycle.
- **How to run them**: `swift test -c release --filter MIPLIB2017StabilityTests`, then
  `swift test -c release --filter MIPLIB2017StabilityFindingTests`, one after the other (with
  the whole integration target running beside them `ab67` once ran five times slower and
  stopped at its limit).
- **Shown by no test** (the author's list): a member of the zip under a folder prefix (the zip has
  none); a row above its floor that is not the worst row.

## The first stall rule of each simplex loop, repaired (found beside STB-05) — for STB-06, the owner

- **The finding** (by the group's fix agent, beside its brief for the closing review of STB-05; older
  than the groups of this run): the first stall rule of the dual loop started its reference at −∞,
  so its threshold `best + 1e-9·(1 + |best|)` was a NaN and `progress > threshold` never held: the
  rule never saw growth and fired 1,000 pivots after the call whenever more than 0.3 of the basic
  variables sat on a bound, also on a run that was still improving. The primal loop's rule had the
  same pattern with +∞. `Simplex.Perturbation.onStall`'s doc says "without progress".
- **Red first** (`Tests/ZTronLPSimplexTests/StallRuleTests.swift`, new; in the checkout before the
  repair: 4 failures of 4 cases, `handoff/redgreen-stall-rule/stall-rule-red.txt`): two constructed
  LPs of 2,000 rows and 2,000 columns, on which 0.4 of the basic variables sit on a bound at
  every vertex and the objective moves by at least 100 at every check: the dual loop had
  perturbed its costs by pivot 1,100 (`theDualLoopDoesNotPerturbARunThatKeepsGrowing`), the primal
  loop its bounds (`thePrimalLoopDoesNotPerturbARunThatKeepsFalling`), under `.onStall` and under
  `.automatic`. No Lean: the fact is the arithmetic of doubles (∓∞ ± 1e-9·(1 + ∞) is a NaN), held
  by `demonstration_aReferenceAtInfinityGivesANaNThreshold`.
- **Measured before the repair, by the session's rule** (build it only if no measured run changes
  its status or optimum and none takes more than twice its iterations): 192 runs (netlib 13 models
  × both methods × with and without presolve and scaling × `.onStall` and `.automatic`; the family
  of STB-05.3; the planted LP of seed 1356 two ways; the two witnesses): **all 192 identical before
  and after**: status, objective to the last printed digit, iterations
  (`measurement-table.tsv`). The defect showed only as the perturbation flag.
- **The repair** (one line in each loop): the comparison is written so that the first check, with
  no reference yet, counts as progress (`!(progress <= …)`, `!(progress >= …)`), as the dual
  loop's second stall rule already was. Applied by the session: tests first, red (4 issues), then
  the sources: `StallRuleTests` 5 of 5; `ZTronLPSimplexTests` 413 tests failing only in the four
  finding suites kept red on purpose. Two mutants (each repair reverted), each killed by its test
  alone. No existing test changed its result; the doc of `.onStall` is now true as written.
- **Noticed, not changed**: the dual loop's first rule has no `!suppressPerturbation` guard (the
  second rule and the primal rule have one); with the repair it cannot fire before 1,001 pivots,
  and the refinement pass's budget is at most 500.
- **Shown by no test**: a run whose answer the old rule changed (none among the 192); the primal
  rule's reset at the start of phase 2.
- The liveness target, run by the agent in its scratch copy before and after: one latency test
  (`L8PoolStarvationTests.aTimerKeepsTickingWhileEveryCoreSolves`, a timer's lateness at the 99th
  percentile: 55 and 60 ms against 50) fails in the whole run under load and passes when run
  alone.

## The review of group STB-07 and its fix cycle — for STB-08, the owner

- **The review** (Opus 5.5 · high, a fresh agent, read-only, on a frozen copy of
  `refs/steps/STB-07.5`; 236k tokens, 44 tool calls, 9.4 minutes;
  `handoff/review-stb07-group/report.md`): 6 findings: 1 unsound claim, 2 defects, 2 test gaps,
  1 wording. It found the shift itself, its limit, the count of returns and the removal sound.
- **The fix cycle** (one, Opus 5.5 · xhigh, in a scratch copy; 209k tokens, 166 tool calls, 48.6
  minutes; its report, patches, mutants and measurements under
  `handoff/redgreen-stb07/fix-stb07-group/`). It re-based its work on the checkout after the
  STB-06 kit and the stall-rule repair had landed. Applied by the session: the Lean file
  compiled first (exit 0, no `sorry`, axioms within propext, Classical.choice, Quot.sound), then
  the tests patch (`swift test --filter 'BoundShift|UnboundedClaimTests'`: 81 tests, 7 failing
  with 14 issues beside the 68 known ones; `stb07-fix-red.txt`), then the sources patch (the
  same filter with `RefinementBasisSwapTests` and `UnboundedObjectiveTests`: 90 tests in 5 suites
  passed; `stb07-fix-green.txt`).
- **1, the unsound claim, repaired.** A run that ended `unbounded` with shifted bounds kept its
  shifts: `conclude` put the true bounds back, recomputed, and called the point primal feasible
  without measuring it. On the review's model (minimize −w, x + y = 1, x ≥ 1 + 2.5e-6, y ≥ 0,
  with y's working bound planted at −5e-6) an infeasible problem was called unbounded. Now, in
  `drive`: when the status is `.unbounded` and `boundsPerturbed` is set, the shifts are removed;
  if the point is then infeasible, the ray is dropped and `runPrimalCleanup` decides on the true
  bounds (it honours `cleanupIterationLimit` and warns when long); an `.infeasible` from it still
  has to pass `certifyInfeasibility`. Lean before the code
  (`verification/lean/BoundShiftUnbounded.lean`, 33 theorems, 16 of them the named results whose axioms are printed: a shift keeps every ray; a ray
  under shifted bounds proves unboundedness of the true problem exactly when the true problem
  has a point; an unbounded relaxation proves nothing about the problem). Tests:
  `anUnboundedEndUnderAShiftHoldsOnTheTrueBounds`,
  `anUnboundedEndUnderAShiftOnAPointOutsideIsDecidedAgainOnTheTrueBounds`,
  `anUnboundedEndUnderAShiftThatLeavesAFeasiblePointStandsAsItIs` (the healthy case: same
  iterations, same ray), `aWholeRunOnTheModelOfFindingOneAnswersInfeasible`. A whole run makes
  no shift on that model; the shifted state is reached only by planting it. Not shown: a run
  without a planted state that reaches it.
- **The same repair turned STB-01's finding F4 green**
  (`UnboundedClaimTests.findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint`, a claim made on
  the stall rule's perturbed bounds): its `withKnownIssue` wrapper is removed, the assertion is
  unchanged. The simplex target's known issues fall from 89 to 85.
- **2, the defect in the primal loop, repaired; one departure from the brief.** Once its 8
  verifications were spent the loop returned `optimal` or `unbounded` on updated factors without
  the residual check. Now the optimal exit of phase 2 and the unbounded exit refactorize and go
  on when `residualIsAcceptable()` refuses. The agent limited the optimal exit's condition to
  phase 2: with the condition in both phases `largeDriftElsewhereEndsAtTheOptimumOrFails` went
  from 2 failures of 20 to 14 and the family to 17 failures; phase 1's exit claims nothing
  unchecked (an `infeasible` goes through `certifyInfeasibility`, a "feasible" leads to phase 2).
  The finding test `anOptimalReachedUnderLargeDriftHoldsOnTheProblem` is green with its body
  unchanged and moved into `BoundShiftTests`; `BoundShiftFindingTests.swift` is deleted.
- **What that repair costs, measured** (`measurements-before-after.txt`; taken on the tree before
  the STB-06 kit, not repeated after it): netlib, 26 primal runs, the family without the hook and
  with the small hook (80 runs), six branch-and-bound searches: identical iterations and
  refactorizations. Instance 5069: one more residual pass, 1,518 iterations as before. Under the
  hook `(every: 1, amount: 1e-3)` with an iteration budget (as a node LP), 40 runs: before, 21
  answers of `optimal` that violate the problem; after, none: 6 are correct optima at more
  iterations (92 → 124, 49 → 80, 182 → 504, 188 → 400, 293 → 694, 87 → 192) and 15 are the
  numerical failure.
- **An existing test changed its result through that repair, and was changed (to confirm).** The
  family's 40 whole runs under the hook ended 37 optimal and 3 infeasible; now 22 optimal, 3
  infeasible, 15 `numericalFailure("primal feasibility could not be maintained")` after exactly
  100 returns. Each of the 15 had ended optimal only through the exit without the check; the
  refinement pass of a whole run then repaired the vertex. `largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays`
  now asserts the 15 failures and their message. These are runs under an injected drift of 1e-3
  at every iteration, not runs of a real model; whether they should keep ending at the optimum
  (for example by handing a refused optimal exit with a small violation to the refinement pass
  instead of phase 1) is the owner's: offered, not built.
- **3, the fixed column, repaired.** `removeBoundPerturbation` now gives every nonbasic column
  the status its true bounds call for (`nonbasicStatus`) before placing it, and rebuilds the
  hash of the basis. `aShiftedFixedVariableIsNotFixedUntilTheTrueBoundsAreBack` asserts the
  status (its comment said the opposite), `aFixedVariableShiftedUpwardIsFixedAgainWithTheHashOfItsBasis`,
  `removingTheOlderBoundPerturbationKeepsEveryStatus`.
- **4 and 5, the test gaps, closed.** `manyAbsorbedShiftsDoNotEndTheRun` (an assignment problem
  of size 35: 172 pushes, 2 returns); the set-up of
  `eachExcessIsJudgedOnItsOwnAndTheLargestLeftIsReturned` no longer has the largest excess last.
  Mutants (`mutants.tsv`): three survived the old tests and are killed by the new ones (the
  count of returns moved above the shift; the last excess for the largest; the hash not
  rebuilt); the fourth (the residual check also in phase 1) is killed by both.
- **6, the sentence.** The doc of `shiftLimitFactor`: "An excess beyond it is not absorbed; phase
  1 repairs it.", with `demonstration_anExcessBeyondTheLimitIsNotAbsorbedAndPhaseOneRepairsIt`.
- **Measured for the open question on instance 5069** (`item7a-5069-returns.txt`): with shifting
  off it returns to phase 1 14 times and ends optimal after 396 iterations; with shifting on, 3
  returns in the main loop and 15 in a suppressed pass, 1,518 iterations. A rule "shift only
  after N returns" leaves that run as it was for N of 14 or more; N from 14 to 24 also lets the
  ten sweep runs that failed at 25 returns shift. Not built: it needs the owner's word.
- **The six targets in the checkout after the kit** (`stb07-fix-<target>.txt`):
  `ZTronLPSimplexTests` 433 tests in 49 suites, 108 issues of which 85 known: failing only in the
  three finding suites kept red on purpose (`CheckedDualBoundFindingTests` 12 issues,
  `LargeTermRowFindingTests` 8, `StartPerturbationFindingTests` 1) and in two stall witnesses of
  STB-06's review that the stall-rule repair turned red and that wait for a kit of their own
  (`theFirstDualStallRuleAnswersUnderAutomatic`, `thePrimalStallRuleAnswersUnderAutomatic`).
  `ZTronLPBranchAndBoundTests` 234 tests, 29 issues of which 28 known: only
  `RootPointLengthFindingTests`, on purpose. `ZTronLPInteriorPointTests` 86 tests passed (8
  known issues), `ZTronLPOptimizerTests` 55 passed, `ZTronLPIntegrationTests` 23 passed (2 known
  issues; the release-only MIPLIB suites are STB-08's), `ZTronLPCPSATTests` 115 passed.
- **Noticed beyond the brief, not changed**: the dual loop's exit "no infeasible row, so
  optimal" has the same shape as finding 2 (no test can show it: there is no drift hook on the
  dual side); the sentence of §4.1 on an unbounded point outside the true bounds and the Lean
  statement `m10c_the_point_is_outside` now describe less than the code does; reduced-cost fixing
  reads the node's unchecked objective (`TreeSearch.swift`, known since STB-03.5).
- **Shown by no test**: the count of 14 returns (it needs a source edit or a switch); the dual
  side of finding 2; the time the status reset of repair 3 costs; the healthy-case measurements
  on the tree after the STB-06 kit; the warnings-as-errors build of this kit alone (one build on
  the run's final tree instead).

## The review of group STB-06 and its fix cycle — for STB-08, the owner

- **The review** (Opus 5.5 · high, a fresh agent, read-only, on a frozen copy of
  `refs/steps/STB-06.5`; 256k tokens, 50 tool calls, 10.3 minutes;
  `handoff/review-stb06-group/report.md`): 5 findings: 1 defect (low), 2 test gaps, 2 wording.
  It traced every entry of `runDual` and found "once per run" and the clean-up's bound sound.
- **The fix cycle** (one, Opus 5.5 · xhigh, in a scratch copy, in two rounds because the
  stall-rule repair landed between them: 158k tokens, 154 tool calls, 50.9 minutes; then about
  116k tokens, 46 tool calls, 29.3 minutes; reports, patches and mutant tables under
  `handoff/redgreen-stb06/fix-stb06-group/` and `fix-stb06-group-r2/`). Applied by the session:
  the tests patch (`stb06-fix-red.txt`: 56 tests, 16 issues), then the sources patch
  (`stb06-fix-green.txt`), then the second round's tests patch (`stb06-fix-r2-green.txt`: 73 tests
  in 6 suites, failing only in the two finding suites kept red on purpose).
- **Finding 2, the defect, repaired; the review's reading refuted in part.** The review said a
  stop of a run perturbed at its start is wrongly called dual feasible. Measured at six stops
  (beaconfd after 5, 20 and 50 iterations, afiro 20, kb2 5, share2b 50): each is dual feasible
  for the true costs too (largest infeasibility 4.4e-16). The defect was another: `conclude` put
  the true costs back and left `y` and `d` as those of the perturbed costs, and the checked
  bound refused them. Now `conclude` recomputes both on the true costs when the costs were left
  perturbed and factors exist; without factors the stop is not called dual feasible. Each of the
  six stops carries a bound at most the optimum (beaconfd 0, 12,739.30 and 23,566.87 against
  33,592.49; afiro −468.07 against −464.75; kb2 −3,300 against −1,749.90; share2b −589.07 against
  −415.73). No new Lean: the repair rests on `removal_restores_true_costs` and
  `perturbed_optimum_need_not_be_true_optimum` (`StartPerturbation.lean`) and `weak_duality`
  (`DualBound.lean`). Tests: `aStopOfAPerturbedRunIsConcludedOnTheTrueCosts`,
  `aStopOnPerturbedCostsIsJudgedOnTheTrueCosts`,
  `aStopOfARunPerturbedAtItsStartCarriesABoundAtMostTheOptimum`, and the group's finding test
  `aStopOfARunPerturbedAtItsStartCarriesABound`, green and moved into `StartPerturbationTests`.
  Cost to a healthy run: one recomputation of the duals per run concluded with costs perturbed
  (counted, not timed); nothing for a run that ends optimal.
- **An older finding turned green with it** (STB-03.3):
  `aDualFeasibleStopCarriesABoundUnderPerturbedCosts`: under `.always` 29 of 90 runs stop on a
  basis called dual feasible and each carries a bound (25 of the 29 had none). Moved, body
  unchanged, into `CheckedDualBoundTests`; `CheckedDualBoundFindingTests` now fails with 12
  issues (it had 13).
- **Finding 4, repaired.** A solve started `.incremental` starts its second run as
  `.incremental(parent: first.basis, changes: [])`, so the second run of a node's solve is not
  perturbed at its start (`theSecondRunOfANodesSolveIsNotPerturbedAtItsStart`: 14 iterations
  where the perturbed run took 13). A solve not started `.incremental` is as it was.
- **Finding 1, the warning's tests.** `aLongCleanUpIsNotAFailure` asserts the count (590),
  `theLongCleanUpThresholdReadsTheEnginesRows` (no warning at 600 of 6,000 rows, one at 601),
  `aLongBoundCleanUpWarns`. Seven mutants, all killed; six survived the older tests.
- **Finding 5, the stall use sites and the suppression clause.** The first round's witnesses for
  the two stall rules leaned on the rules' own defect (they fired on runs that were improving),
  and the stall-rule repair turned both red in the checkout; the second round replaced them by
  constructed true stalls. `thePrimalStallRuleAnswersUnderAutomatic` (a chain of 1,200
  degenerate pivots: the objective stays 0, every basic variable on a bound),
  `theDualStallWindowRuleAnswersUnderAutomatic` (1,200 rows x_i ≥ 1 with costs 0: the objective
  stays 0, no basic variable on a bound, so only the window rule can answer): under `.automatic`
  the run is that of `.onStall`, costs, bounds, basis, values and random stream; each kills the
  mutant that reads its rule as `== .onStall`. `theRefinementPassOfAPrimalRunIsNotTheDualMethodsStart`
  kills the dropped suppression clause. **The dual loop's first rule is without a witness**: its
  mutant survives the whole simplex target. The window rule follows growth with the same
  reference, the same 1e-9 and the same 1,000 pivots, so where the first rule fires the second
  fires at the same check with the same draws; the two part only under `suppressPerturbation`,
  which a solve sets around the dual loop only for the refinement pass, whose budget of 500
  iterations ends before either can fire. `theFirstDualStallRuleTakesTheRunOfOnStallWithoutAWitness`
  says this and asserts what holds. The planted LPs of seeds 1356, 354 and 478 are all answered
  by the window rule. For the owner: the first rule adds nothing a solve can reach; keep it,
  or remove it.
- **Finding 3, the sentences.** The docs of `.always` (not under the boxes of dual phase 1; this
  was also the last open item of the closing review of STB-05, now 7 of 7), of `.automatic`
  (the start is the entry of phase 2, or the fallback's entered basis; the second run of a
  node's solve) and of `dualStartPending`; README lines 173 and 308, by the session.
- **Left to the owner, with two demonstrations** (`demonstration_fixedColumnsOfCostZeroMakeTheStartPerturbedForNothing`,
  `demonstration_movableColumnsOfCostZeroAmongFixedOnesLeaveTheStartUnperturbed`): what the share
  of §4.6 counts. `StartPerturbationFindingTests.anAssignmentLPWithEqualCostsOfOneIsPerturbedAtOnce`
  stays red (the rule does not see ties).
- **Noticed beyond the brief, not changed**: `.always` ignores `suppressPerturbation` at the dual
  method's start, so the dual pass of `refine` is perturbed under `.always`; the clean-up's limit
  ignores the run's cap when the test hook is set.
- **Shown by no test**: `conclude` with costs perturbed and no factors on a real run (only on
  hand-built pieces); `conclude` with costs perturbed under phase-1 pricing; the stop-signal path
  of `conclude` (only the iteration limit is tested); finding 4 through a whole branch-and-bound
  solve; the first dual rule on anything the window rule does not answer.
- **The targets**: the first round's kit in its scratch copy: simplex 420 tests failing only in
  finding suites, branch and bound only `RootPointLengthFindingTests`, the other four passing,
  and a warnings-as-errors build of the whole package (exit 0). In the checkout after the second
  round: the filter above; the whole targets were run after STB-07's kit (the notes, "The review
  of group STB-07") and are run again on the run's final tree.

## The review of group STB-08 and its fix cycle — for G6, the owner

- **The review** (Opus 5.5 · medium, a fresh agent, read-only, on a frozen copy of
  `refs/steps/STB-08.4`; 192k tokens, 38 tool calls, 6.3 minutes;
  `handoff/review-stb08-group/report.md`): 11 findings: 3 defects of the solver behind the three
  failing corpus tests (2 traced, 1 suspected), 1 unsound line of the test helper, 5 test gaps,
  2 wording.
- **Decided by the session before the cycle, to confirm** (the review put them to the owner):
  beside a crossover that did not end optimal the interior solution stays `.optimal` only if it
  passes the check `crossover: .none` applies, and otherwise the answer is what the crossover
  ended as, with the checked bound of the iterate's duals; the crossover's vertex gets the
  measure and the second run of §4.2, as `Simplex.solve` has them; the determinism of cinca is
  measured and not repaired.
- **The fix cycle** (one, Opus 5.5 · xhigh, in a scratch copy with the corpus linked in; 232k
  tokens, 174 tool calls, 69.1 minutes; report, patches, mutants and measurements under
  `handoff/redgreen-stb08/fix-stb08-group/`). Applied by the session: the tests patch
  (`stb08-fix-red.txt`: `StoppedCrossoverAnswerTests`, 2 tests failing with 4 issues, its 2
  healthy cases passing), then the sources patch (`stb08-fix-green-ZTronLPInteriorPointTests.txt`:
  90 tests in 25 suites passed).
- **Finding 1, the helper** (`worstRow` returned a negative excess for a point that holds every
  row with slack, and the record says 0): repaired, with
  `aPointThatHoldsEveryRowWithSlackPassesTheRecordCheck` (gt2 with every row moved inward by 1),
  red before in release.
- **Finding 2, the unchecked interior solution, repaired.** In the converged branch of
  `InteriorPoint.solve` the interior solution is kept beside a crossover that did not end
  optimal only if `answerRejection` passes; otherwise the answer comes from
  `answer(forCrossover:)` with `stoppedBound`, and a warning says the point "is not proven
  optimal on the problem as given" and why. Tests without a corpus
  (`StoppedCrossoverAnswerTests`): `anInteriorSolutionBesideAStoppedCrossoverIsOptimalOnlyWithinItsGap`
  (three assignment models whose cost sits in a column with a wide bound, cancelled where the
  worker converges: each came back `.optimal` above its optimum, by 8.229, 0.1110 and 0.00711
  where about 1e-8 is allowed; now `.noSolution(.cancelled)`) and the healthy case
  `anInteriorSolutionThatPassesTheCheckStaysOptimalBesideAStoppedCrossover` (3 of 3 stay
  `.optimal` with the bound equal to the objective, before and after). No existing test reached
  the changed branch. No new Lean: the bound of a refused answer rests on `weak_duality`
  (`DualBound.lean`).
- **`shiftreg5-1` passes that check and its answer is unchanged** (gap 2.48e-7, 5.24e-6
  allowed): optimal, 520.8398881238, the bound the same. **The row's test stays red, and its
  reference is contradicted.** The row calls 520.2562364680399 the optimum (MIPLIB's, with the
  integer columns). GLPK 5.0, apart from the package, reads the same 31,424 rows, 48,736 columns
  and 157,504 nonzeros and puts the relaxation's optimum at 520.839888 (primal errors 3e-14, dual
  errors up to 5.2e-8; `shiftreg-glpk.txt`); the package's interior point without crossover
  converges and its duals prove 520.83988788 by `CompiledLP.dualBound`, with multipliers of
  4.8e-9 in all dropped on infinite sides. A relaxation's optimum cannot exceed the integer
  optimum of the same problem, so the reference and the file as read disagree; the review's
  premise for this instance ("0.58 above the optimum") does not hold.
  `MIPLIB2017StabilityTests.theRelaxationOfShiftregHasABoundAboveTheReferenceOfTheRow` (green)
  holds the measurement; `aStoppedRunClaimsNoBoundAboveTheOptimum` is left as the row states it
  and now also asserts that the run was stopped by its limit (the review's finding 7). Which is
  right is the owner's.
- **Finding 3, the crossover's vertex, repaired.** `runCrossover` measures an optimal vertex with
  `Simplex.unscaledViolation` on the presolved problem when scaling is on; on a miss it gives the
  warning of that check and calls `secondRun`, so the table of §4.2 chooses the answer
  (`UnscaledResolve.lean`, as for `Simplex.solveReduced`; the two functions became `package`).
  Tests: `aCrossoverVertexHoldsOnTheProblemBeforeScaling` (a row scaled by 2^-20, a planted excess
  of 5e-5: optimal after a second run of one iteration, with the warning) and the healthy case
  `aCrossoverVertexThatHoldsIsReturnedWithoutASecondRun`. **`neos-3135526-osun`**: the first run
  (93 iterations) missed by 5.375e-5; the second (1,088 iterations) ends optimal with its rows at
  4.8e-10; 0.34 s became 0.89 s. Its test is green and moved, unchanged, into the main suite.
- **`neos-3421095-cinca` stays red, for another reason.** On its bad runs the vertex misses rows
  by 73 to 92 before scaling; the second run reaches the limit of 60 s after about 60,000
  iterations, and the answer is `.noSolution(stoppedBy: .timeLimit)` where it was a wrong
  `.optimal` in under a second. The row's test reads the stopped iterate of that answer as an
  accepted point (it misses a row by 9,870, with no warning naming it) and fails. §4.3 asks the
  warning of "a point that passes the relative rule"; whether the row's test covers an answer
  of `.noSolution` is the owner's. Bad on 2 of 5, 1 of 6 and 2 of 5 runs, and on every run with
  `VECLIB_MAXIMUM_THREADS=1`.
- **Finding 4, the determinism of the interior point: measured, confirmed, not repaired.** On
  cinca the worker stops after 37 iterations every time and its iterate differs bit for bit:
  14 runs, 14 iterates (`item4-default-threads.txt`); with `VECLIB_MAXIMUM_THREADS=1`, one
  (`item4-veclib1.txt`). One normal-equations matrix of the problem, factored and solved by
  Accelerate 50 times: 50 solutions; with the variable at 1, one. So the difference comes from
  the threads of Accelerate's sparse factorization; the package does not set the variable.
  `demonstration_theInteriorIterateOfCincaChangesFromRunToRunUnlessAccelerateRunsOnOneThread`
  holds it both ways. Does rule C9 bind the interior point? The repair (the variable, set
  before the first Accelerate call, or a Cholesky of the package's own) is the owner's.
- **The test gaps, closed, each with a mutant** (`mutants.tsv`): the temporary folder is removed
  also after a failed read (`instance` takes a `temporaryRoot:`; M1); `ab67AnswersAnOptimumAtMostTheIntegerOptimum`
  beside the row's test, which passes on any answer that is not a numerical failure (M3; measured
  −11552655490.99 against the integer optimum −11186253442); the warning's alternative of the
  row's check, seen green (`aPointAboveTheFloorPassesByTheWarningNamingItsRow`; M2); the stopped
  run of shiftreg asserted. Two comments of the finding suite corrected.
- **In the checkout after the cycle** (release, the two suites one after the other):
  `swift test -c release --filter MIPLIB2017StabilityTests` 12 of 12 (56 s, load average 9 falling to
  4; `supportcase35` optimal −76,800 in 12 s, `ab67-40-100` optimal −11552655490.99 in 18 s,
  `neos-585467` 5.8e-11, `bley_xs1` 2.7e-13, `neos-3135526-osun` optimal with its rows at 4.8e-10
  in 0.89 s; four iterates of cinca in four runs; shiftreg without crossover: optimal
  520.8398881238 in 0.8 s, proved bound 520.8398878752, 4.6e-9 dropped);
  `--filter MIPLIB2017StabilityFindingTests` 2 tests failing with 2 issues, on purpose (121 s):
  cinca, 1 run of 5 `.noSolution(stoppedBy: .timeLimit)` after 60.0 s with row R1139 of its
  stopped iterate missed by 9,870, the other 4 optimal 36,590,350 with rows to 2.6e-11 under a
  floor of 4.7e-10; shiftreg5-1 optimal 520.8398881238 with the bound the same, after 33
  iterations and 60.0 s. `--filter NetlibSimplexTests` 4 of 4. Records:
  `handoff/final-2026-12-09/release-*.txt`. The debug targets on the same tree: the notes,
  "The final tree of the run of 2026-12-09".
- **Noticed, not changed**: the engine's `answerCheck` takes its primal scale as the largest
  row-term magnitude over all rows, so one row with terms of 1e17 (cinca has 96) widens the
  allowance of every row (not measured); the interior point's presolve `.solved` branch records
  a violation and gives no rounding-floor warning, unlike the simplex's; `InteriorPointCheck`
  drops small multipliers on infinite sides (§13.17 item 13 (b)), and finding 2's check inherits
  it.
- **Shown by no test**: that osun stays green on every run with threads (green on 3 runs after
  the repair and in the checkout); cinca's second run of 60 s (measured); the new `.incremental`
  start of `secondRun` reached through the crossover.

## The final tree of the run of 2026-12-09 (STB-04.8 to STB-08.4) — for whoever goes on, the owner

- **Where to read first**: `HANDOFF.md`, "The run of 2026-12-09"; `SPECIFICATION-v0.2.md` §13.17
  items 16 to 22 (what was decided without the owner, what was offered and not built, what is
  left to them). Nothing is committed.
- **Debug, target by target, in the checkout** (`handoff/final-2026-12-09/debug-<target>.txt`;
  1,708 tests in 13 targets): `ZTronLPSimplexTests` 434 tests, failing only in
  `CheckedDualBoundFindingTests` (12 issues), `LargeTermRowFindingTests` (8) and
  `StartPerturbationFindingTests` (1); `ZTronLPBranchAndBoundTests` 234, failing only in
  `RootPointLengthFindingTests` (a trap: a whole `swift test` in one process stops there);
  `ZTronLPCoreTests` 516, failing only in `DualBoundReviewFindingTests` (14 issues, as before the
  run); `ZTronLPInteriorPointTests` 90, `ZTronLPIntegrationTests` 23, `ZTronLPCPSATTests` 115,
  `ZTronLPOptimizerTests` 55, `ZTronLPNumericsTests` 104, `ZTronLPConditioningTests` 37,
  `ZTronLPMetalTests` 34, `ZTronLPTestSupportTests` 37, `ZTronLPCompileBudgetTests` 3: passing;
  `ZTronLPLivenessTests` 26, passing when run alone on a quiet machine (under the load of other
  builds `L8PoolStarvationTests.aTimerKeepsTickingWhileEveryCoreSolves` is late by 55 to 60 ms
  against 50 and fails).
- **Release** (`release-*.txt`): `MIPLIB2017StabilityTests` 12 of 12; `MIPLIB2017StabilityFindingTests`
  2 tests failing on purpose; `NetlibSimplexTests` 4 of 4.
- **The build with warnings as errors** of the whole package, in a scratch copy of the final
  tree: complete, exit 0. `Scripts/spec-lint.py` exit 0. `Scripts/lint.sh` exits 1 on
  `UnscaledResolveTests.swift:1632-1633` only (rules C3 and C6, older than the run).
- **For a later step**: the two stall rules now see progress (a run that keeps improving is no
  longer perturbed after 1,000 pivots); a test that leaned on the old firing needs a true stall
  (`zeroCostCovering`, `degenerateChain` in `StartPerturbationTests`). The interior point's
  answers on the corpus can differ from run to run (Accelerate's threads): a corpus test of it
  either runs several times or sets `VECLIB_MAXIMUM_THREADS=1` in the environment of the test
  process, and says which.
- **The costs of the run's sub-agents**: `handoff/final-2026-12-09/COSTS.md` (43 runs, about 7.1
  million tokens).

## The constant registry, the literal lint, the sensitivity run (DEF-14.1 to DEF-14.7) — for every later step, G6, G12, the owner

Built on 2026-12-09 by the session (Opus 5.5), not by the Sonnet 5.5 · medium the rows name; the journal says so.

**What a later step must do.**
- A named constant goes into its target's `Constants.swift` (`enum <Target>Constants`, internal, `static let`, a `/// Protects:` line), and the name the code uses reads it from there (`static var stallWindow: Int { SimplexConstants.stallWindow }`). Seven targets have the file: Simplex, Core, Numerics, InteriorPoint, BranchAndBound, CPSAT, Optimizer. Conditioning, TestSupport, Metal and Benchmarks have none yet (the rows did not name them); their literals are on the allowlist.
- `Scripts/lint.sh` (rule D14) fails on a decimal floating literal with a negative exponent (`1e-9`, `2.5E-12`) in the code of `Sources/` beyond what `Scripts/tolerance-allowlist.txt` allows per (file, literal), outside files named `Constants.swift` and outside `struct Tolerances` / `extension Tolerances` at file scope. Comments, strings and hex floats (`0x1p-968`) are not counted. A step that removes a literal gets a note, not a failure: run `Scripts/lint.sh --write-tolerance-allowlist` and commit the shorter file. Never add a line to the allowlist by hand: the allowlist only shrinks. The write mode refuses to grow it (since the repair of B1: a new pair, or a higher count, makes it exit 1 and write nothing); a line added by hand is seen only in the file's diff.
- `Scripts/lint.sh` still exits 1 on the tree, for the two findings in `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (C3, C6) known since STB-04.5; grep its output for `raw tolerance literal` rather than reading its exit code.
- `Tolerances.scaled(by:)` multiplies `primalFeasibility`, `dualFeasibility` and `harris`; the runner reads `ZTRONLP_TOLERANCE_SCALE`; `run-panel.py --tolerance-scale S` sets it (and strips it from the environment otherwise); `compare.py --same-answers A B` is the check of G6 and G12.

**Traps.**
- `Automatic()` and `CPSAT()` take no tolerances: under a scale they run unscaled, and their records carry `toleranceScaleApplied: false`. The `auto` column of the sensitivity run therefore measures run-to-run variation, not sensitivity. §13.17 item 23 holds the question this leaves to the owner.
- The simplex lowers `pivot` to the smaller feasibility tolerance (`Tolerances.consistent`): at a scale of 0.1 its pivot tolerance falls to 1e-8 with the other three, although `scaled(by:)` leaves `pivot` alone.
- A literal with no name stays where it is even when a named constant has the same meaning: the 1e-9 of the dual method's own stall check in `SimplexEngine+Dual.swift` is `stallProgress` in all but name (and the 1,000 next to it is `stallWindow`). Naming it is a code change no row asked for.

**The sensitivity run (DEF-14.7) is not clean.** 6 of 24 answers differ between 0.1 and 10 (HANDBOOK, "Tolerance sensitivity of the stability class"): in three the dual simplex takes another, longer pivot path at 0.1 and meets the 30-second limit; three others differ with the scale on `control20-5-10-5` and `neos-3421095-cinca`, the cause not shown (no run at the default tolerances), one of them an `optimal` claim on a point that misses its rows by 0.196 (`control20-5-10-5`, `dual`, at 0.1). G6 and G12 want the list empty. None of the three has a test yet; whether to write them is the owner's call. Records: `handoff/redgreen-def14/tol-0.1.jsonl`, `tol-10.jsonl`, `def14.7-same-answers.txt`.

**The group's review (Opus 5.5 · medium, 2026-12-09): 26 findings, none fixed** (`handoff/review-def14/report.md`). The three that matter for later steps: a one-line `extension Tolerances … {}` hides every literal after it from the lint (A1); write mode lets a new literal into the allowlist, so "only shrinks" rests on reading the diff (B1); `BranchAndBound` builds its search's feasibility test from `Tolerances.default`, so `bb`/`bbdual` are only partly scaled although their records say `toleranceScaleApplied: true` (F1). The HANDBOOK's "the same solve slower" for the three time-limit rows was not what the records show (more pivots, at a higher rate; H1).

**After the review, on the owner's word ("Yes, do both", 2026-12-09):** the sentences were corrected by the session, with no code line changed: the HANDBOOK section (H1 to H3: another pivot path, the Kind column as what the records show, F1 named in the introduction and on the `cinca` `bbdual` row, the comparison's parenthesis rule), rows DEF-14.1, 14.2, 14.5, 14.6 and 14.7 (A1, B1, the four numbers left out, the inferred `Protects:` lines, F1, the order at underflow), §13.17 item 23 (F1), the seven `Constants.swift` headers (the numbers left out; the allowlist's "only shrinks" not enforced), the `Protects:` lines the review named (now "(an inference)" or corrected), the doc of `scaled(by:)` (the order is strict only above a factor of 2.47e-317), and the doc comments of `lint.sh` (B4, B1), `compare.py` (stop reasons, `error` records, NaN) and `run-panel.py` (its own records carry no `toleranceScaleApplied`). The failing tests and the gap tests were written by one Opus 5.5 · xhigh sub-agent; see the journal's note on the review.

**A1, B1 and F1 repaired, on the owner's word ("Yes, repair them", 2026-12-09).** A1: the `Tolerances` exclusion of `tolerance_literals` ends at the brace that brings the depth back to 0, on the declaration's own first line too. B1: the write mode refuses to grow an allowlist that exists (above). F1: `BranchAndBound` takes its bound presolve's and its search's tolerances from the engine (`NodeLPStrategy.searchTolerances`, internal: a `Simplex`'s or an `InteriorPoint`'s own; an engine of another type gets the defaults, so a custom `NodeLPStrategy` is still judged at 1e-7). Their tests turned green unchanged; the B&B target fails only where it did before. The `neos-3421095-cinca` `bbdual` failure at scale 10 is not F1: on the repaired tree it ends the same way (`handoff/redgreen-def14/tol-10-f1.jsonl`). Still open, with failing tests: A2 to A7, B2, B3, the runner's unknown-strategy record.
