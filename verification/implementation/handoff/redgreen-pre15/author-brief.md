# Group PRE-15, steps 1 to 4: duplicate columns, detection and domination (rule P8 of specification v0.2 §7.2)

The owner's word (2026-12-14): "Resume PRE from specification-v0.2.md". You are the author
the rows name for steps PRE-15.1 to PRE-15.4 (Fable 5.2 at high effort). Steps 5 and 6 are
test-only steps by another agent; the group's review comes after them. The group builds
the detection of duplicate columns and the **domination** case of rule P8: of two columns
that are multiples of one another and whose costs are not, one is fixed at a bound and
removed. The **merge** of two columns whose costs are proportional is group PRE-16 and is
not asked for now. The rule runs only where `rules` names `.duplicateColumns`
(`Presolve.Options.Rules.duplicateColumns` exists already and is **not** in `.all`: do not
add it): the default presolve must behave exactly as before.

## Where you work

Only in `/private/tmp/claude-501/s/665872153694/scratchpad/pre15`.

- `pkg/` is a full copy of the package at the checkout's state of now, built once
  (`swift test --filter ZTronLPCoreTests.PresolveTests` was run in it: the first build
  compiles only what you change). Never write into `/Users/admin/Documents/ZTronLPOptimizer`.
  No network, no downloads, no sub-agents, no git command that changes anything.
- `brief/spec.md`: rule P8 and, as the model for P8's residual test, the paragraph "When a
  pair is merged" of P7; §7.4, §7.5; the rows of PRE-15 and PRE-16.
- `brief/notes.md`: the notes on `PresolveWorkspace`, on the planted columns of the test
  generator (read "Duplicates" and "After PRE-04's review" there before step 2), on
  dominated columns (P4: this rule records P4's step and fixes a column the way P4 does),
  on the duplicate-row detection and merge (the functions you reuse), and on the constant
  registry.
- `brief/exact-duplicate-columns.py` and `.out.txt`: the exact arithmetic that was run
  before this build. `brief/DuplicateColumns.lean`: the statements proved over the
  rationals (compiled clean by the session), with `brief/lean-report.md`.
- New source file: `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift`
  (an `extension PresolveWorkspace`, internal functions; `PresolveRules+DominatedColumns.swift`
  and `PresolveRules+DuplicateRows.swift` show the house style of a rule file: a header
  that says what the rule is, what it reads, what the tolerances are and why, the proof
  it rests on by theorem name, then the functions with doc comments).
  Tests: `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`, at the end of the suite, under
  one `// MARK: - PRE-15.<k>: …` per step, with the test names the rows give.

## The steps (the rows, with what they leave open settled here)

Do them in order. After each: `swift test --filter ZTronLPCoreTests.PresolveTests` green
in `pkg`, then `bash /private/tmp/claude-501/s/665872153694/scratchpad/pre15/snap.sh PRE-15.<k>`
(once per step, right after it is green), and note the minutes. **A step is a 5-minute
package with an 8-minute stop**: when a step is not green at 8 minutes, stop the whole run
there and report where it stands; do not run past it to finish, and do not start the next
step.

**PRE-15.1 — `columnKey(column:)` and `columnsAreProportional(_:_:)`.** The hashing and
the comparison of PRE-13, on the active entries of a column; continuous columns only.
- An entry of a column is active when its row is active (`rowActive`) and its stored value
  is not 0. Read the column through `lp.a` (the rows' functions read `lp.aT`).
- **Reuse, do not copy:** `Self.normalized(_:)`, `Self.key(of:)`, `Self.ratio(from:to:)`
  and `Self.canPair(_:)` of `PresolveRules+DuplicateRows.swift` work on a list of
  (index, value) entries and do not care whether the index is a column or a row. Give them
  the column's entries with the row index in the tuple's first place (its label says
  `column`: say so in a comment where you call it). A helper
  `normalizedColumn(column:)` beside them is yours to add. **Do not edit
  `PresolveRules+DuplicateRows.swift`.** The tolerance (1e-10), the key's 30 bits and the
  charged rounding of a tiny normalized value are then the rows' own, by construction.
- `columnKey(column:)` returns `UInt64?`: `nil` for an integer column (`isInteger[j]`).
  Say in the doc comment what it returns for a column without an active entry.
- `columnsAreProportional(j, k)` returns λ with `a_k = λ·a_j`, or `nil`: `nil` when either
  column is an integer column, has no active entry, or the rows' test says no. It answers
  for any two columns; only `duplicateColumnPairs()` reads `columnActive`.
- **Known before you build:** the row's claim "a column and its multiples share a key" is
  false in general, exactly as for rows (specification §13.17 item 31; the pinned pair
  `(0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1)` and its multiple by −7). **Build the
  row's reading as it is**; the session files the failing test itself. If your own tests
  meet such a pair, report it; do not tune the data until it passes.
- Test `proportionalColumnsShareAKey`: a column and its multiples by 2 and −7 share a key
  and `columnsAreProportional` returns the factor to 1e-10; an integer column has no key
  (and is proportional to nothing, in both argument places).

**PRE-15.2 — `duplicateColumnPairs()`.** Buckets in ascending column order,
`(kept, removed, ratio)` with the lower index kept.
- As `duplicateRowPairs()`, word for word: the active continuous columns are visited in
  ascending index; a bucket holds its kept columns in ascending order; a column is compared
  with the kept columns of its bucket in that order and is paired with the first it is
  proportional to (`ratio` = λ with `a_removed = λ·a_kept`); a column proportional to none
  becomes a kept column of its bucket. The result is in ascending order of `removed`. A
  column that is not active, is an integer column or has no active entry is skipped.
- The result must not depend on the iteration order of a `Dictionary` or a `Set`.
- Say the cost in the doc comment, with the worst case (the rows' closing review measured
  it for rows: many rows of one key that are not proportional; the same holds here). Build
  no cap.
- Test `everyPlantedDuplicateColumnIsFound`: on 100 planted instances (a helper
  `duplicateColumnInstance(seed)` beside the suite's other `…Instance(seed)` helpers:
  `plantingBase(seed)` with planted columns of the kinds `.duplicateProportional` and
  `.duplicateDominated`) every planted column of either kind is paired, on a fresh
  workspace, with its source, with the planted factor to 1e-10. Assert "every planted
  duplicate is found", never "only the planted ones". Not on nothing: count the planted
  duplicates of each kind from `plantedColumns` (the list can be shorter than what was
  asked for) and assert both counts are positive; print them.

**PRE-15.3 — `classify(pair:)`.** `.proportional` when `c_k = λ·c_j` to 1e-10 relative;
otherwise `.dominated(cheaper:)`. With j the kept column, k the removed one and λ the
pair's ratio, `z = x_j + λ·x_k`, and the cheaper column is the one with the lower cost per
unit of z: `c_j` against `c_k/λ`.
- It reads the **working** costs `c` (P6 changes them), as P4 does.
- Settled here, exactly (Lean statements 7(ii) and 7(iii); exact arithmetic part 5: a
  comparison by the quotient `c_k/λ` in doubles names the wrong column for 31,689 of
  200,000 costs within three units in the last place, so there is no division):
  with `p = fl(λ·c_j)`,
  - `.proportional` when `|c_k − p| ≤ 1e-10·max(|c_k|, |p|)` (both 0: proportional);
  - otherwise k is the cheaper column when `λ > 0 && c_k < p` or `λ < 0 && c_k > p`, and j
    is the cheaper column in the other two cases.
  A cost or a product that is not finite: `nil` (the function returns an optional; the
  pair is left alone). The 1e-10 is a named constant of the registry (below).
- For λ < 0 "the cheaper column" is a name that depends on which column is called j
  (Lean statement 7(iv)): the improving direction moves both columns the same way. The
  rule is sound either way (statement 8); say so in the doc comment in one sentence.
- Test `duplicatePairsAreClassified` on four hand-built pairs: proportional, j cheaper,
  k cheaper, and a negative λ. Add to it or beside it: a cost gap of 5e-11 relative is
  `.proportional` and one of 2e-10 relative is `.dominated` (the tolerance is held from
  both sides); with λ < 0 one pair for each of the two answers.

**PRE-15.4 — the domination.** `duplicateColumns() -> String?` (a reason on failure, as
`dominatedColumns()`): if the cheaper column is unbounded in the direction that grows its
share of z, the other is fixed at the bound it is pushed to, if finite; step
`.dominatedColumn` (PRE-09's), recorded with `rule: .duplicateColumns`. `.proportional`
pairs wait for PRE-16 and are left alone.
- Gate: `removing` (mode `.full`; in `.boundsOnly` the rule does nothing, as P4) and
  `rules.contains(.duplicateColumns)`.
- The four cases, with j the kept column, k the removed one, λ the ratio (Lean statements
  3, 4, 5):

  | cheaper | λ | the cheaper column must have | the other is fixed at |
  |---|---|---|---|
  | k | > 0 | `xu_k = +∞` | `xl_j`, if finite |
  | k | < 0 | `xl_k = −∞` | `xl_j`, if finite |
  | j | > 0 | `xu_j = +∞` | `xl_k`, if finite |
  | j | < 0 | `xu_j = +∞` | `xu_k`, if finite |

  Anything else: the pair is left alone, both columns stay. In particular when the bound
  the other column is pushed to is infinite (the pair improves forever, Lean statement
  11): nothing is recorded, not in `unboundedColumn` either (a ray of two columns is not
  what that record holds); the engine finds it.
- **The bounds are judged before they are read** (`brief/notes.md`, "Dominated columns":
  "Every later rule that removes a column does the same"): `normalizeBounds` on both
  columns of the pair, returning its reason, and `changed = true` where it moved a bound,
  exactly as `dominatedColumns()` does for its column.
- **The residual test (written into the row before this build; Lean statements 9 and 10;
  exact arithmetic part 3).** The detection accepts a pair that is a multiple only to
  1e-10, and fixing a column of such a pair can turn a feasible problem into an infeasible
  one (part 3: by 5e-5, 500 times the feasibility tolerance). So, as the duplicate-row
  merge does (`mergeResiduals`, which is the model: read it), with the residual
  `r_i = fl(a_ik − λ·a_ij)` of every row where the two columns have an active entry (one
  fused product, one rounding), the column is fixed only when
  1. every `|r_i| ≤ 4·2⁻⁵³·|a_ik|` (**a rounded multiple**; the constant is
     `CoreConstants.duplicateRowResidualUnits`), whatever the bounds; or
  2. the fixed column's range `w = xu − xl` is finite and, for every row with `r_i ≠ 0`,
     `|r_i|·w ≤ removalTolerance(row: i)` when the fixed column is k, and
     `|r_i|·w/|λ| ≤ removalTolerance(row: i)` when it is j (**a near multiple inside its
     range**: every point of the problem moves onto one that misses row i by at most that).
  Any other pair is left alone. A pair with an entry below
  `CoreConstants.duplicateRowSmallestEntry` (2⁻⁹⁶⁹) in magnitude, or whose two columns do
  not have the same active rows when you read them again, is left alone. The comparisons
  are in doubles and are not rounded outward: say so in the doc comment (the row merge's
  E is the same: measured, not proved).
- The fixing itself is P4's, line for line (`dominatedColumns()`): `substitute` into every
  active row of the column, `c0 += cost·value` with the working cost, `deactivate`,
  `removedValue`, `record(.dominatedColumn(column:value:atUpper:), rule: .duplicateColumns)`,
  `changed = true`. No arithmetic of your own on a row bound.
- The pairs are computed once per call. A pair is skipped when either of its columns is
  no longer active (a kept column can be the one that an earlier pair of the same call
  fixed).
- **The call.** One line in `runPasses()` of `PresolveWorkspace.swift`, at the end of a
  pass, after `emptyColumns()`:
  `if rules.contains(.duplicateColumns), let reason = duplicateColumns() { return .infeasible(reason) }`,
  with a comment that §7.4 puts P8 last in a pass and that PRE-17.1 sets the final order;
  add P8 to the doc comment of `runPasses` in the same words as the other rules there.
  That line and the constants are the only edits outside the new file.
- Test `plantedDominatedDuplicatesAreFixed`: on the 100 planted instances of step 2, with
  explicit `rules` (run it for `[.duplicateColumns]` alone and for
  `Presolve.Options.Rules.v01.union([.duplicateColumns])`), every `.duplicateDominated`
  column is removed at 0: a step `.dominatedColumn(column: k, value: 0, atUpper: false)`
  for it, and `removedValue`. With `[.duplicateColumns]` alone also assert that no
  `.duplicateProportional` column and no source is removed. Print how many pairs were
  fixed as exact multiples (every residual 0), as rounded multiples, and through the
  range test (the exact arithmetic expects none through the range: the planted copies are
  `fl(λ·a)` with λ of 2, 0.5 and 3).
- Tests to add for what this brief settled (names yours to adjust, one claim each):
  - `eachDominationCaseFixesTheRightColumnAtTheRightBound`: the four rows of the table on
    hand-built pairs, the step's column, value and `atUpper` asserted, and the reduced
    problem's objective constant.
  - `aPairThatImprovesForeverIsLeftAlone`: the pushed bound infinite; both columns stay,
    `unboundedColumn` is `nil`.
  - `aNearMultipleColumnIsFixedOnlyInsideItsRange`: the pair of part 3 (columns `(1, 1)`
    and `(1, 1 + 9e-11)`, costs 0 and 1, x_j free): with x_k in [0, 1e6] both columns stay;
    with x_k in [0, 100] x_k is fixed at 0. And the whole problem of part 3 (rows
    `x_j + x_k = 1` and `x_j + (1 + 9e-11)·x_k ≥ 1 + 5e-5`, x_k in [0, 1e6]) presolved with
    `[.duplicateColumns]` and with `.v01.union([.duplicateColumns])` is not answered
    infeasible.

## Rules for all four steps

- **Constants.** The 1e-10 of the cost comparison is a new named constant in
  `pkg/Sources/ZTronLPCore/Constants.swift` (`CoreConstants`, `static let`, with a
  `/// Protects:` line as the others have; exact arithmetic part 5 gives you the numbers
  for it); the residual units and the smallest entry are the existing
  `duplicateRow…` constants, read by name. No decimal floating literal with a negative
  exponent in the new source file: the repository's lint (rule D14) refuses it. Check with
  `bash Scripts/lint.sh 2>&1 | grep -c "raw tolerance literal"` in `pkg` before and after
  (the lint exits 1 on the tree for known reasons; the count must not grow).
- **Nothing else changes.** No source file is edited except the new file, `Constants.swift`
  and the one call (with its doc comment) in `PresolveWorkspace.swift`. No existing test
  is edited. Other suites are red on purpose and stay as they are (finding tests of
  earlier groups in files of their own). A test of another group that turns red is
  reported with the smallest change you would propose, not edited.
- **Tests state what should hold**, with the measured number in the failure message. No
  locks, no `Thread.sleep`, no `@unchecked Sendable`. A new `Step` case is not needed:
  the rule records P4's.
- **What you find and do not repair**: say it in the report, with the smallest example.
  That includes anything in this brief that the code or the proof contradicts: build the
  brief's reading, and report.

## What to hand back

Your final message is the report (do not write a report file): per step, what you built
(file and function), each test with its result and what it measured, the minutes; every
decision you took that this brief did not; what you found; what you did not check. The
kits are the deliverable: `kits/PRE-15.1` to `kits/PRE-15.4`, each made by `snap.sh` right
after its step was green.
