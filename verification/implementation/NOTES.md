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
