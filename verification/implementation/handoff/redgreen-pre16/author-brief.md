# Group PRE-16: duplicate columns, the merge and its postsolve (rule P8 of specification v0.2 §7.2)

The owner's word (2026-12-14), asked "Should I build the three-way switch for that test (as
built stays the default) and then go on to PRE-16?": "Yes. Go on without me I'm sleeping".
You are the author the rows name for steps PRE-16.1 to PRE-16.6 (Fable 5.2 at xhigh effort).
The group builds the **merge** of two duplicate columns whose costs are in the columns'
ratio: the two become one column, `z = x_j + λ·x_k`, kept as column j, and the postsolve
splits z again (the point, the basis, a ray). The detection, the classification and the
**domination** case are built (group PRE-15) and are not to be changed, except where this
brief says so.

The rule runs only where `rules` names `.duplicateColumns`
(`Presolve.Options.Rules.duplicateColumns`), which is **not** in `.all` until step 6. Steps
1 to 5 must leave the default presolve exactly as it is.

## Where you work

Only in `/private/tmp/claude-501/s/665872153694/scratchpad/pre16`.

- `pkg/` is a full copy of the package at the checkout's state of now, built once (the
  first build compiles only what you change). **Never write into
  `/Users/admin/Documents/ZTronLPOptimizer`**; you may read there:
  `SPECIFICATION-v0.2.md` (§7.2 "P8 — Duplicate columns" with the paragraph "Which pairs
  are merged, and how the merged column is split"; §7.4 to §7.6; the rows of PRE-16 under
  "##### PRE-16", as amended today; §13.17 items 35 and 36) and
  `verification/implementation/NOTES.md` (sections "`PresolveWorkspace`", "Planted
  columns", "Dominated columns", "Slack column singletons" for the reverse walk of the
  postsolve and the status of a value, "Duplicate columns, detection and domination" with
  the switch). No network, no downloads, no sub-agents, no git command that changes
  anything.
- `brief/exact-merged-columns.py` and `.out.txt`: the exact arithmetic that was run before
  this build (parts 1 to 7). `brief/DuplicateColumnsMerge.lean`: the statements proved
  over the rationals (compiled clean by the session), with `brief/lean-report.md`.
- Source: `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (the rule;
  its header and the doc of `duplicateColumns()` are to be kept true: they say "PRE-16
  merges it" today), `pkg/Sources/ZTronLPCore/Model/Presolve.swift` (the step, the
  postsolve, the switch's doc), `PresolveWorkspace.swift` only where a field is needed
  (the dual feasibility tolerance). Do not edit `PresolveRules+DuplicateRows.swift`.
  Tests: `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`, at the end of the suite, under
  one `// MARK: - PRE-16.<k>: …` per step, with the test names the rows give. Change no
  existing test (if one must change, stop and say why).
- House style: doc comments say what a function is, what it reads, the tolerances and why,
  and the proof it rests on by theorem name; no raw tolerance literal in `Sources`
  (`Scripts/lint.sh` counts them; a constant goes into `CoreConstants` in
  `Sources/ZTronLPCore/Constants.swift` — reuse `duplicateResidualUnits` for the "4", add
  nothing unless you must and say so). No compiler warning.

## How a step is done

In order. After each step: `swift test --filter ZTronLPCoreTests.PresolveTests` green in
`pkg` (239 tests pass before you start), then
`bash /private/tmp/claude-501/s/665872153694/scratchpad/pre16/snap.sh PRE-16.<k>` (once per
step, right after it is green), and note the minutes. **A step is a 5-minute package with
an 8-minute stop**: when a step is not green at 8 minutes, stop the whole run there and
report where it stands; do not run past it to finish, and do not start the next step. See
each new test fail once before it passes where that costs nothing (say which you saw red).
`PRE15SwitchTests`, `PRE15NoteTests`, `ReviewPRE15GroupGapTests` must stay green and
`PRE15FindingTests`, `ReviewPRE15GroupFindingTests` red exactly as they are (four names,
five issues): `swift test --filter "PRE15|ReviewPRE15"` once at the end of step 2 and once
at the end.

## What is settled (the rows as amended; do not reopen, but report what you find false)

j is the kept column (the lower index), k the removed one, λ the pair's ratio
(`a_k = λ·a_j`), `z = x_j + λ·x_k`.

**PRE-16.1 — `mergedBounds(_:_:ratio:)`.** `[xl_j + λ·xl_k, xu_j + λ·xu_k]` for λ > 0, x_k's
ends swapped for λ < 0. An end is infinite exactly when one of the two bounds that compose
it is; a finite end is computed in doubles as written, not rounded outward; where an end
made of two finite bounds does not come out finite, the function returns `nil` and the pair
is left. Reads the working bounds. Test `mergedBoundsMatchHandComputation` on four pairs:
λ > 0, λ < 0, one infinite bound, both columns free; add the overflow.

**PRE-16.2 — the merge, in `duplicateColumns()`.** Pair by pair in the order of the
detection, as today; a `.dominated` pair is PRE-15.4's, untouched. A `.proportional` pair is
merged when all four tests hold, and left (both columns stay, nothing recorded) otherwise:

1. *The columns*, by the switch `nearDuplicateColumns`: `.accepted`: every pair, no residual
   computed. `.acceptedInsideRange` (default): `dominationResiduals` says `rounded`, or both
   bounds of x_k are finite and for every row with a residual
   `|r_i|·max(|xl_k|, |xu_k|) ≤ removalTolerance(row: i)`. `.left`: `rounded` only. (A pair
   `dominationResiduals` cannot judge is left under the last two.)
2. *The costs*, with `p = fl(λ·c_j)` and `δ = |c_k − p|` (working costs, as `classify`):
   `.accepted`: nothing more than the class. `.acceptedInsideRange`:
   `δ ≤ duplicateResidualUnits·2⁻⁵³·max(|c_k|, |p|)` (a rounded product) or
   `δ ≤ dualFeasibility·min(1, |λ|)` (the run's `Tolerances.dualFeasibility`; the workspace
   keeps only the primal one today: add the field). `.left`: the rounded product only.
3. *A merged column without any bound* (both merged ends infinite) is taken only where the
   split of z = 0 (step 3's function, the same code) leaves each of the two columns on a
   bound of its own, or at 0 where it has no bound at all. Under every reading of the switch.
4. `mergedBounds` returns bounds.

Both columns' bounds go through `normalizeBounds` before they are read (as the domination
does; a reason ends the call). The merge: `setBounds(column: j, …)` to the merged bounds;
column k leaves the activity and the counts of its rows **without a substitution** (no row
bound changes, the cost of j and `c0` stay): look at how `deactivate(column:)`, `rowCount`,
`columnCount` are kept by the rules that remove a column, and keep every count the
workspace keeps; `removedValue[k] = 0` (the postsolve writes the value); one step
`.mergedColumn(kept:removed:ratio:keptLower:keptUpper:removedLower:removedUpper:)` with the
working bounds of that moment (after `normalizeBounds`); `record(…, rule: .duplicateColumns)`;
`changed = true`. `Presolve.Statistics.count` must count the step as one column removed.
A column merged into j earlier in the same call makes j's bounds the merged ones for the
next pair of j (a pair with a column that has left is skipped, as today). Mode `.full` only.
Update the doc of the enum `Presolve.Options.NearDuplicateColumns`: it now reads the
columns and the costs of a merge too (one knob).
Test `plantedProportionalDuplicatesAreMerged`: the 100 planted instances
(`duplicateColumnInstance`), explicit `rules` (P8 alone, and v0.1 with P8); every
`.duplicateProportional` column is removed by a `.mergedColumn` step whose kept column is
its source (or the column its source was merged into); count and print how each planted
pair passed tests 1 and 2 (exact, rounded, through the bounds; rounded product, through the
dual tolerance) and how many pairs test 3 left. Add by hand: each of the four tests refusing
a pair (the near pair (1, 1), (1, 1 + 9e-11) with x_k in [0, 1e6] and in [0, 100]; costs 1e4
and 1e4·(1 − 9e-11); `x_j ≥ 1`, `x_k ≤ 5`, λ = 1 against `x_j ≥ 0`, `x_k ≥ 0`, λ = −1; an
overflowing end), each under the three readings of the switch where the reading matters;
three proportional columns merged into one; the rule off and mode `.boundsOnly`.

**PRE-16.3 — `expandPrimal`: the split.** One static function (name it; e.g.
`Presolve.splitMergedColumn(z:keptLower:keptUpper:removedLower:removedUpper:ratio:)`
returning the two values and which branch), shared by the point, the basis and test 3 of
step 2. With the merged range recomputed from the step's four bounds exactly as
`mergedBounds` computes it (share the code): z at or below a finite lower end gives the two
bounds that compose that end, exactly; z at or above a finite upper end likewise; any other
z: x_k at its finite bound nearest zero (0 when it has none; of two equally near, the
lower), `x_j = z − λ·x_k`; if x_j leaves its bounds, x_j takes the bound it left through
and `x_k = (z − x_j)/λ`, clamped into the bounds of x_k. A z that is not a number gives
NaN for both (say what you do, and test it). The step is undone **in the reverse walk**
that `expandPrimal` already makes for P5 and P6 (`undoRowDefinedColumns`): the kept column
can have left later with a value of its own; a slack or free column singleton taken before
the merge sums its row over both columns, one taken after it over the merged one. Make the
walk run when a merge step exists, and keep it allocation-free when none does.
**Rays** (`expandPrimalRay`, and `unboundedColumnRay()` through it): a direction of z goes
to x_j where x_j has no bound on that side, and otherwise to x_k, divided by λ (the Lean
file's statement 8); where neither can carry it, it is no recession direction: give x_j the
direction and say so in the doc. Test the improving merged column (`x_j` in [0, 10], `x_k`
≥ 0, λ = 1, a negative cost, nothing keeping z: the presolve's ray must be a ray of the
problem as given, judged by `CompiledLP.rayCheck`).
Test `aMergedColumnSplitsInsideBothBounds`: on the 100 instances, the known optimal point
reduced and expanded, and the reduced problem's bounds' ends: both values within bounds to
1e-9 (they are inside exactly, with the clamp: assert that) and `x_j + λ·x_k = z` to 1e-12;
print the worst of each and how often each branch ran. Add by hand: the three branches for
λ of both signs, the ends, a merge inside a merge (three columns), a slack taken before and
one taken after a merge of a column of its row.

**PRE-16.4 — `reducePrimal`.** The merge steps in the order they were recorded, each adding
`λ·x_k` to the value of its kept column, before the columns are dropped; not clamped. Test
`aPointOfTheOriginalMapsToTheMergedColumn`: reduce then expand the known point on the 100
instances; objective and `maxViolation` unchanged to 1e-9.

**PRE-16.5 — statuses.** `expandBasis` (all four forms) and `reduceBasis`:
- z basic, with a point: the split decides. x_k stayed on its bound: x_k nonbasic there
  (`.atLower`, `.atUpper`; `.fixed` where its bounds are equal; `.free` at 0 without bounds),
  x_j basic. x_j took the bound it left through: x_j nonbasic there, x_k basic.
- z nonbasic at an end of its range (`.atLower`, `.atUpper`, `.fixed`): both nonbasic at the
  bounds that compose the end (for λ < 0, x_k on the opposite side); `.fixed` where a
  column's own bounds are equal.
- z `.free`: both nonbasic where the split of 0 puts them (test 3 of step 2 made sure).
- Without a point: a basic z gives x_j basic and x_k nonbasic at its bound nearest zero (a
  hint, as for a slack; say so in the doc).
- `reduceBasis`: z basic if x_j or x_k is; otherwise nonbasic at the end the two statuses
  compose where there is one, else at the merged column's bound nearest zero (a hint, §7.6).
- `expandDual` is untouched: a merge changes no row. No reduced cost is written.
The number of basic columns must be `original.m` whenever the reduced basis has
`reduced.m`. Test `mergedColumnsPostsolveTheBasis`: on the 100 instances, from the known
optimal basis and duals reduced and expanded (as `dominatedDuplicatesPostsolve` and
`duplicateRowsPostsolveTheBasis` do it): duals feasible and complementary to 1e-9, m basic
columns, every nonbasic column on the bound its status names. Count how often z was basic,
at an end, free; and each branch.

**PRE-16.6 — `.duplicateColumns` joins `.all`.** One line in `Presolve.Options.Rules.all`
and the doc comments that say the rule is not among the default rules (the rule file, the
option, `runPasses`). "The two invariant suites pass with the rule on" (the invariant tests
of `PresolveTests`); filter `PresolveTests`. Tests of this suite that pin the default rules'
behaviour and now see P8 fire: do not edit them; list each with what changed, and stop the
step there if any fails (the session decides). Snap the kit as `PRE-16.6` only if the suite
is green. **The session, not you, decides whether step 6 is applied.**

## Known before you build (do not tune data until a test passes; report instead)

- Under `.acceptedInsideRange` several near multiples merged into one kept column add up
  past a row's tolerance, as the fixings of PRE-15 do (specification §13.17 items 35, 36).
  Build the per-pair test as written. If you can show it with numbers, give the model in
  your report (the session files the failing test).
- A rounded multiple far out moves a row by rounding units of a huge term (item 35).
- The split is exact to a rounding of the values: 1e-12 holds for values up to about 1e3
  (exact arithmetic part 6). If the planted instances exceed that, report the measured
  worst and do not loosen the row's number yourself.

## Your report (your final message; you cannot hand over a file)

Per step: what you built (functions, where), the tests and what each asserts, what you saw
red, the minutes, the kit's file list. Then: every decision you took that this brief did
not settle; everything you found false or doubtful in the brief, the rows or the proofs;
what you did not test; numbers the tests printed (copy the lines). If you stopped at a
budget, say exactly where the code stands.
