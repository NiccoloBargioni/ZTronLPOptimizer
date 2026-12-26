# Brief: group PRE-22 (rules P2, P3, P4 as bound changes, "M2" of §7.3), steps 22.1 to 22.3

You build three steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort).
Step 22.4 (a test by enumeration) is another agent's, after you; step 22.5 (the three rules
join the pass) comes after that and may be handed to you again.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`. The package is `S/pkg`
  (its `Sources` and `Tests` are the repository's as of today; it is built). `S/base` is the
  copy `snap.sh` compares with: do not touch `S/base`.
- **Write only under `S/pkg/Sources`, `S/pkg/Tests` and `S/logs`.** Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No git command that changes
  anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh PRE-22.1` (then
  `PRE-22.2`, `PRE-22.3`). A kit is a snapshot of every changed file, so finish a step before
  you start the next and do not go back into an earlier step's code after its kit, except to
  build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop.** If a step is not green 8
  minutes after you started it, stop, make no kit for it, and report where it stands. Note
  the clock (`date +%H:%M:%S`) at the start and the end of each step. Reading the code
  before the first step is not on any step's clock: read first.
- **Test first, seen red, then green.** For each step write its tests first and run them
  against a stub that compiles and does nothing; keep the output
  (`… > S/logs/PRE-22.k-red.log`), say in the report what the red run showed; then the code;
  then green (`S/logs/PRE-22.k-green.log`). Do not use `#require` in a test that has to be
  seen red in full.
- Commands: `cd S/pkg && caffeinate -i swift test --filter ZTronLPCoreTests.PresolveMILPTests 2>&1 | tail -40`
  (the first build after a change in `ZTronLPCore` takes about 50 s). Read the last line
  ("Test run with N tests … passed/failed"), not only the names you look for. At the end
  of 22.3 run the whole Core target once (`--filter ZTronLPCoreTests`, log to
  `S/logs/core-after-22.3.log`). Do not run the whole suite: the session does.
- Lint: `cd S/pkg && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`. Lines about
  `UnscaledResolveTests.swift` are known; nothing new may appear. Rule D14: a numeric
  literal like `1e-9` may stand only in a file named `Constants.swift`. These steps need no
  new constant.
- Build what the rows say, as read below. Where a row or a reading does not hold on the
  code, do not bend a test or a rule to make it pass: stop and report it. Add nothing the
  rows do not ask for (no new options, no switches, no extra rules).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file
  named below is not built on:** stop and report it.
- **An implementation doubt the rows and this brief leave open is settled by reading
  HiGHS**, whose source (v1.16.1) is at `S/HiGHS` (`highs/presolve/HPresolve.cpp`:
  `checkForcingRow` near line 3494, the dominated column near 3755, `checkRowRedundant`,
  the rounding of integer bounds at the start near 3955). Where a row or this brief states
  the behaviour, it wins; say in the report where the package differs from HiGHS.
- **A defect you notice on the way** (in code that is not your step's): finish and snap your
  step, then write one bare failing test for it in a suite of its own,
  `Tests/ZTronLPCoreTests/PresolveM2FindingTests.swift` (suite `PresolveM2FindingTests`,
  which your filter does not match), keep its red output in `S/logs`, name it in the report,
  and repair nothing. That test is written between steps, outside a step's 8 minutes.
- You cannot write a report file: your final message is the report.

## The rows (specification v0.2, §12; design §7.3)

§7.3: "**M2 — P2, P3 and P4 as bound changes.** A forcing row fixes its columns through
their bounds and stays; a redundant row has its bounds set to ±∞ and stays; a dominated
column is fixed through its bounds." This is mode `.boundsOnly`, the mode branch and bound's
root presolve runs: every row and every column stays, no step is recorded, the primal
postsolve is the identity.

Group note: "in mode `.boundsOnly` the rules P2, P3 and P4 change bounds and remove
nothing; they record no step, because the primal postsolve is the identity."

| Step | Do | Done when |
|---|---|---|
| PRE-22.1 | P2 in `.boundsOnly`: a redundant row keeps its place and gets the bounds ±∞; a redundant side alone is set to its infinity. | `aRedundantRowIsFreedNotRemoved`: row and column counts unchanged, the row's bounds are infinite. |
| PRE-22.2 | P3 in `.boundsOnly`: a forcing row fixes its columns through their bounds (`xl_j = xu_j` = the forced bound) and stays. | `aForcingRowFixesThroughBounds`: counts unchanged, the forced columns have equal bounds, integer ones at integers. |
| PRE-22.3 | P4 in `.boundsOnly`: a dominated column is fixed through its bounds; the unbounded case is recorded as in PRE-09.3. | `aDominatedColumnIsFixedThroughItsBounds`: counts unchanged, `xl_j = xu_j` at the dominated bound. |

Files: `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (the three new functions),
`Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (new tests in the suite
`PresolveMILPTests`, under one `// MARK: - PRE-22.k` each). Where sharing a judgement with
the `.full` form needs it: the three rule files (`PresolveRules+RedundantRows.swift`,
`PresolveRules+ForcingRows.swift`, `PresolveRules+DominatedColumns.swift`), without changing
what mode `.full` does. For 22.3 one line of `assemble()` in `PresolveWorkspace.swift` (see
below). Nothing else.

## What exists (read these first)

- `Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift`: `redundantRows()` (mode
  `.full` only, `guard removing`), `lowerSideIsRedundant`, `upperSideIsRedundant`; its header
  says which rows (two or more active columns), which tolerance (`removalTolerance(row:)`)
  and what the redundancy rests on.
- `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`: `forcingRows()` (mode
  `.full`), `forcingSide(row:)` (the test: read the header, it is strict on purpose).
- `Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift`: `dominatedColumns()`
  (mode `.full`), `downLocks(column:)`, `upLocks(column:)`, the record of a column that
  improves forever (`unboundedColumn`, `unboundedDirection`; row PRE-09.3: with `c_j ≠ 0` and
  the bound it would be pushed to infinite the column is recorded, the first recorded wins,
  the record is not a firing: no step, no count, no `changed`; with `c_j = 0` nothing).
- `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`: M1 (`tighten`, `boundTightening()`),
  the one rule that runs in mode `.boundsOnly` only; the model for a rule there
  (`record(nil, rule:, boundsTightened:)`, `changed = true`, no step).
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: `removing` (true in mode `.full`),
  `setBounds(column:lower:upper:)` (the one place a working column bound changes; keeps the
  row activities current), `relax(row:side:)` (the one place a row side is set to its
  infinity), `record(_:rule:boundsTightened:)`, `normalizeBounds(_:)`, `runPasses(stop:)`,
  `assemble()`, `rowActive`, `rowCount`, `columnActive`, `columnCount`, `isInteger`.
- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: the suite, its `workspace(_:rules:)`
  helper (mode `.boundsOnly`); `denseLP(...)` is the tests' model builder; the `.full`
  rules' own tests are in `PresolveTests.swift` and the files named `Presolve…Tests`.
- **Costs are stored for minimisation** (`CompiledLP`: a maximisation model is stored as the
  minimisation of −c). The rules read the workspace's `c`.

## The proofs (exact arithmetic; cite them in doc comments by file and theorem name)

`S/lean/BoundRulesAsBounds.lean` (new for this group, compiled clean; it will be in the
repository as `verification/lean/BoundRulesAsBounds.lean`; read its header and the report
`S/lean/REPORT.md` for the exact theorem names) and
`/Users/admin/Documents/ZTronLPOptimizer/verification/lean/DominatedColumns.lean`. What they
say, in the mixed-integer setting:

- P2: a row every box point satisfies may lose both bounds and the mixed-integer feasible
  points and optima are the same; one side alone likewise; a row redundant over a box is
  redundant over every smaller box (so at every node of the search).
- P3: with L_i = ru_i every feasible point has each column of the row at the bound that
  attains L_i; fixing those columns through their bounds gives the same mixed-integer
  feasible points; in the fixed box the row holds with equality (it is redundant then, and
  P2 may free it in a later pass). **If an integer column's forced bound is not a whole
  number the problem has no mixed-integer point.**
- P4: fixing a column with c_j ≥ 0 and no down-lock at a finite lower bound l (a whole
  number when the column is an integer one, and l ≤ xu_j) keeps the optimum: every optimum
  of the fixed problem is an optimum of the problem, and one has an optimum exactly when the
  other has. It does **not** keep every feasible point. **Fixing an integer column at a
  lower bound that is not whole is wrong** (`fix_at_fractional_l_wrong` in
  `DominatedColumns.lean`). The locks may be read on rows P2 has freed. A column that
  improves forever makes the mixed-integer problem unbounded when it has a point.
- The rules compose in any order.

## The readings (the session's; build exactly these)

**Common to the three.** Three new functions in the extension of `PresolveWorkspace` in
`PresolveRules+MILP.swift`:
`mutating func redundantRowsAsBounds()`, `mutating func forcingRowsAsBounds()`,
`mutating func dominatedColumnsAsBounds() -> String?`. Each is gated by
`guard !removing, rules.contains(<its member>)` (`.redundantRows`, `.forcingRows`,
`.dominatedColumns`): they do nothing in mode `.full` and nothing without their member.
**They are not called from `runPasses` in these steps** (that is 22.5): no answer of the
package changes, the tests call them on a workspace. Each uses the same judgement as its
`.full` form (the same rows or columns, the same tests, the same tolerances): share the
code (move the judgement into a helper both forms call) rather than copy it, and change
nothing of what mode `.full` does. Nothing is removed or substituted: `rowActive`,
`columnActive`, `rowCount`, `columnCount`, `c0`, `removedValue` and the steps stay as they
are. A firing is `record(nil, rule: <member>, boundsTightened: k)` with k the number of
column bounds replaced (0 for P2) and `changed = true`. **A call that changes no bound is not
a firing and does not set `changed`** (the row or column stays in the problem and is met
again in every pass: the passes must end). Each function gets a doc comment in the manner
of `boundTightening()`'s: the rule, the gate, what a firing is, what is not touched, the
proofs by name, the cost.

**22.1 — `redundantRowsAsBounds()`.** Every active row with two or more active columns
(the line `redundantRows()` draws; a row of one column is the singleton-row rule's), judged
as in `.full` (the cheap test with `feasibility`, then `removalTolerance(row:)`).
- Both sides redundant: each side that is still finite is set to its infinity through
  `relax(row:side:)`; the row stays active. One side alone redundant and finite: that side,
  as in `.full`.
- One firing is one row of which at least one finite side was set to its infinity. A row
  whose two sides are infinite already is not touched and is no firing.
  `Statistics.rowsRemoved` stays 0.
- Tests, with `aRedundantRowIsFreedNotRemoved` as the row says (the row and column counts
  of the workspace and of `assemble().reduced` unchanged, the row active, its bounds
  `−∞`, `+∞`, `fired(.redundantRows) == 1`, no step, `rowsRemoved == 0`), and: one side
  alone; a row that can bind stays as it is; a row redundant only within the tolerance (as
  the `.full` rule's test has it) and one just beyond; a row of one column is left alone;
  a second call fires nothing and leaves `changed` alone; the gate (mode `.full`: the
  function does nothing; without the member: nothing); mode `.full`'s `redundantRows()` on
  the same models does what it did (its own tests still pass).

**22.2 — `forcingRowsAsBounds()`.** Every active row with two or more active columns for
which `forcingSide(row:)` gives a side, in index order, with the activity as it is then (a
bound written through `setBounds` is read by the rows that follow).
- Each active column of the row with a nonzero stored coefficient goes to the bound that
  attains the row's activity bound (as `forcingRows()` chooses it) through
  `setBounds(column:lower:upper:)` with both ends at that bound. A stored zero forces
  nothing. The row stays active with its bounds.
- **A row with a column whose working bounds cross (`xl_j > xu_j`) is left alone** (nothing
  is fixed, no firing): fixing there turns a problem without a point into one with a point
  (`forcing_needs_consistent_bounds`; the Lean round refuted the session's first wording of
  the claim on exactly this). In a pass the crossing is judged before this rule is reached
  (`normalizeBounds`, at the start of the pass and by M1), so the guard costs nothing there;
  called by hand it matters. Say in the report whether mode `.full`'s `forcingRows()` can
  meet crossed bounds (it has no such guard): if you find a way it can, that is a defect of
  another step's code and gets its failing test in the findings suite, not a repair.
- **An integer column whose forced bound is not a whole number: the whole row is left
  alone** (nothing is fixed, no firing). The problem then has no mixed-integer point
  (the Lean file), and the search finds that; the rule does not write a fractional fixing
  on an integer column, so "integer ones at integers" holds for whatever it fixes. (HiGHS
  rounds every integer column's bounds once at the start of its presolve and never meets
  the case; with `.integerRounding` among the rules, the default, neither does this
  package: rule 6 rounds at the start of each pass and M1 rounds its own bounds.)
- One firing is one forcing row at which at least one column bound was replaced; k is the
  number of bounds replaced. A forcing row whose columns are all fixed already is no
  firing. `rowsRemoved` and `columnsRemoved` stay 0.
- Tests, with `aForcingRowFixesThroughBounds` as the row says (counts unchanged in the
  workspace and in `assemble().reduced`; each forced column has `xl == xu` at the forced
  bound; an integer column among them at an integer; the row active with its bounds;
  `fired(.forcingRows) == 1`), and: forcing at the lower side; a negative coefficient (the
  column goes to its upper bound); a stored zero is not forced; a second row that shares a
  column with a forcing row is judged with the column fixed; an integer column whose forced
  bound is fractional (built without `.integerRounding`): nothing is fixed; a row with a
  column whose bounds cross: nothing is fixed; a row that is
  not forcing is left alone (take a model from the `.full` rule's tests where the slack is
  small but beyond the rule's measure); a second call fires nothing; the gate, both ways;
  after the fixing the row is redundant on both sides (`redundantRowsAsBounds()` frees it).

**22.3 — `dominatedColumnsAsBounds() -> String?`.** Every active column, the test of
`dominatedColumns()` (signs of the working cost, `downLocks`, `upLocks` on the working row
bounds; the lower-bound case first), and before a column is taken its own bounds judged by
`normalizeBounds(j)` as there (a reason is returned; where it changed the bounds, `changed`).
- A column whose bounds are equal already is skipped (nothing to fix, no firing).
- **An integer column whose bound to be taken is not a whole number after
  `normalizeBounds(j)` is left alone** (that happens only without `.integerRounding`; fixing
  there is wrong: `fix_at_fractional_l_wrong`). No firing.
- Else `setBounds(column: j, lower: value, upper: value)`; one firing with k = 1. The
  column stays active, in its rows; nothing is substituted; `c0` and `removedValue` are not
  touched.
- No finite bound to take: as PRE-09.3. With a cost of the sign that pushes the column to
  an infinite bound the column is recorded in `unboundedColumn`, `unboundedDirection` where
  nothing is recorded yet; not a firing, no `changed`. Without a cost nothing.
- `assemble()` hands the record on where rows and columns are kept too: today its
  `!removing` branch passes `unboundedColumn: nil, unboundedDirection: 0`; pass the
  workspace's two values (they are `nil`, 0 unless this function recorded one: no other
  rule records in this mode; check that, and say in the report if it is not so). Check who
  reads `Presolve.unboundedColumn` of a `.boundsOnly` run (branch and bound runs its root
  presolve in that mode: `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`) and say in
  the report what you found; the function is not in the pass before 22.5, so nothing
  changes yet.
- Tests, with `aDominatedColumnIsFixedThroughItsBounds` as the row says (counts unchanged
  in the workspace and in `assemble().reduced`; `xl == xu` at the dominated bound; the
  column active; `fired(.dominatedColumns) == 1`; `c0` unchanged), and: the mirror at the
  upper bound (a negative cost, no up-lock); a cost of 0 with neither lock takes the lower
  bound; a lock keeps the column; a lock on a row that `redundantRowsAsBounds()` has freed
  no longer keeps it; an integer column with a fractional bound: with `.integerRounding`
  the bound is rounded and taken, without it the column is left alone; the column that
  improves forever is recorded, is not a firing, and the record is in
  `assemble()`'s `Presolve`; a costless unbounded column is left alone; a second
  improving column does not replace the first; bounds that cross beyond the tolerance give
  a reason; a second call fires nothing; the gate, both ways; a maximisation model (the
  stored cost is −c).

Also bring the doc comment of `Statistics.boundsTightened` in `Presolve.swift` up to date
if what you count there is new to it (the bounds P3 and P4 replace in mode `.boundsOnly`),
and say so. The doc comments that say "mode `.full` only" of the three members and of the
three rule files are 22.5's.

## The report (your final message)

Per step: start and end time, the files changed, what the red run showed (counts), what the
green run's last line says, the kit made. Then: the Core target's result line and its
failing names (the session compares them with the list of before the group); the lint's
lines; every place where a row or a reading did not hold on the code and what you did;
decisions of your own (names, signatures, where code was shared); where the package now
differs from HiGHS; defects noticed on the way and the test written for each; what you did
not do or could not check. Plain words, numbers with what they count.
