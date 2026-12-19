# Group PRE-13, steps 1 to 4: duplicate rows, detection (rule P7 of specification v0.2 §7.2)

The owner's word (2026-12-13): "Yes PRE-13". You are the author the rows name for steps
PRE-13.1 to PRE-13.4 (Fable 5.2 at high effort). Step 5 is a test-only step by another
agent; the group's review comes after it. The group builds the **detection only**: four
functions on `PresolveWorkspace` that find rows which are multiples of one another. Nothing
is removed, no rule joins `runPasses`, no member is added to `Presolve.Options.Rules`
(group PRE-14 does the merge, the postsolve and the option; it is not asked for now). The
default presolve must behave exactly as before.

## Where you work

Only in `/private/tmp/claude-501/s/917492272677/scratchpad/pre13`.

- `pkg/` is a full copy of the package at the checkout's state of now, with a build folder
  (the first build compiles what changed). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer`. No network, no downloads, no sub-agents, no
  git command that changes anything.
- `brief/spec.md`: rule P7 (and P8, which a later group builds on the same detection),
  §7.4, the rows of PRE-13 and, for what the detection is for, of PRE-14.
- `brief/notes.md`: the notes on `PresolveWorkspace`, on the planted rows of the test
  generator (read "Duplicates" there before step 4), and on the constant registry.
- `brief/exact-duplicate-rows.py` and `.out.txt`: the exact arithmetic that was run before
  this build. `brief/DuplicateRows.lean`: the statements proved over the rationals
  (compiled clean by the session), with `lean-report.md`.
- New source file: `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift`
  (an `extension PresolveWorkspace`, internal functions; read one of the other
  `PresolveRules+…` files for the house style of a rule file: a header that says what the
  rule is, what the tolerance is and why, then the functions with doc comments).
  Tests: `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`, at the end of the suite, under
  one `// MARK:` per step, with the test names the rows give.

## The steps (the rows, with what they leave open settled here)

Do them in order. After each: `swift test --filter ZTronLPCoreTests.PresolveTests` green,
then `bash /private/tmp/claude-501/s/917492272677/scratchpad/pre13/snap.sh PRE-13.<k>`
(once per step), and note the minutes. **A step is a 5-minute package with an 8-minute
stop**: when a step is not green at 8 minutes, stop the whole run there and report where
it stands; do not run past it to finish, and do not start the next step.

**PRE-13.1 — `normalizedRow(row:)`.** The active entries of the row sorted by column, the
values divided by the first one; returns the columns, the normalized values and the
divisor.
- An entry is active when its column is active and its stored value is not 0 (check how
  the workspace's own `rowCount` counts and do as it does; say which).
- "The first one" is the entry with the lowest column index; its normalized value is 1
  exactly. Do not assume the storage is sorted unless the type guarantees it; say which.
- Say in the doc comment what comes back for a row without an active entry and for a row
  with an entry that is not finite, and make `rowKey` and `rowsAreProportional` safe for
  both (no pair for either).
- Test `normalizationIgnoresEntryOrderAndScale`: a row, a permutation of its entries and
  its multiples by 2, 3 and −7 normalize to the same columns and to values equal to 1e-12
  relative. What "a permutation of its entries" can be in this code is for you to find
  (triplets given in another order; if the storage sorts them, say so and give the
  function's own sort an input that is not sorted, if it has a seam for one).

**PRE-13.2 — `rowKey(row:)`.** A 64-bit hash of the column indices and of each normalized
value rounded to 30 significant bits.
- Deterministic across processes: no `Hasher` (it is seeded per process), a fixed mixing
  function of your choice (say which and why it is enough).
- The rounding: the significand of the double to 30 bits; say how ties go.
- **Known before you build (exact arithmetic, `brief/exact-duplicate-rows.out.txt`):** the
  row's claim "proportional rows share a key" is false in general. The normalized values of
  a row and of its multiple by 3 or −7 differ in the last place in about one entry in
  seven, and where a value sits at a midpoint of the 30-bit grid the two round apart: the
  row (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its multiple by −7 get different
  rounded values (part 2b; statement 9 of the Lean file says no rounding avoids this). On
  random data: 0 of 320,000 pairs. **Build the row's reading as it is.** Do not widen the
  key, add a second key or change the bucketing: that is an open choice the session puts to
  the owner, with a failing test it files itself. If your own tests meet such a pair, report
  it; do not tune the data until it passes.
- Test `proportionalRowsShareAKey`: equal keys for the four rows of PRE-13.1; different
  keys for two rows with different patterns.

**PRE-13.3 — `rowsAreProportional(_:_:)`.** Same pattern and a ratio constant to 1e-10
relative across the entries; returns λ with `a_k = λ·a_i` for the call `(i, k)`, `nil`
otherwise.
- Write the test of "constant to 1e-10 relative" down exactly in the doc comment, in a
  form that is symmetric in the two rows (`(i, k)` answers λ exactly when `(k, i)` answers,
  with the reciprocal up to rounding), and test that.
- `nil` for different patterns, for a row without an active entry, for an entry or a ratio
  that is not finite or is 0.
- The tolerant relation is not transitive (statement 8 of the Lean file; the script's A, B,
  C): say so where `duplicateRowPairs()` depends on it.
- Test `theRatioIsReturned`: λ = 3 and λ = −7 on built pairs; `nil` for rows that differ in
  one coefficient by 1e-6.

**PRE-13.4 — `duplicateRowPairs()`.** Bucket the active rows by key in ascending row order,
compare inside a bucket, return `(kept, removed, ratio)` with the lower index kept.
- Settled here: rows are visited in ascending index; a bucket holds its kept rows in
  ascending order; a row is compared with the kept rows of its bucket in that order and is
  paired with the first it is proportional to (`ratio` = λ with `a_removed = λ·a_kept`);
  a row proportional to none becomes a kept row of its bucket. The result is in ascending
  order of `removed`. A row without an active entry is skipped.
- The result must not depend on the iteration order of a `Dictionary` or a `Set`.
- Say the cost in the doc comment, with the worst case (many rows of one key that are not
  proportional). Build no cap; if you think one is owed, say so in the report.
- Test `everyPlantedDuplicateRowIsFound`: on 100 planted instances (a helper
  `duplicateInstance(seed)` beside the suite's other `…Instance(seed)` helpers: the
  planting base with planted rows of kind `.duplicate`) each `.duplicate` row is paired, on
  a fresh workspace, with its source, with the planted factor to 1e-10. Where the source is
  itself the `removed` of a pair (the base can carry proportional rows of its own, and two
  planted rows can share a source), the planted row is paired with the row its source is
  paired to, with the product of the two ratios: assert that, and count how often it
  happens. Assert "every planted duplicate is found", never "only the planted ones". Not
  on nothing: count the planted duplicates from `plantedRows` and assert the count.

## Rules for all four steps

- **Constants.** The 1e-10 and the 30 are named constants in
  `pkg/Sources/ZTronLPCore/Constants.swift` (`CoreConstants`, `static let`, each with a
  `/// Protects:` line as the others have); the rule file reads them by name. No decimal
  floating literal with a negative exponent in the new source file: the repository's lint
  (rule D14) refuses it. Check with
  `bash Scripts/lint.sh 2>&1 | grep -c "raw tolerance literal"` in `pkg` before and after
  (the lint exits 1 on the tree for known reasons; the count must not grow).
- **Nothing else changes.** No other source file is edited except `Constants.swift`. No
  existing test is edited. The suites that are red on purpose stay as they are
  (`PRE12FindingTests` 2 issues, `ReviewPRE12GroupCoreFindingTests` 3,
  `PresolveReviewFindingTests` 39). A test of another group that turns red is reported
  with the smallest change you would propose, not edited.
- **Tests state what should hold**, with the measured number in the failure message. No
  locks, no `Thread.sleep`, no `@unchecked Sendable`.
- **What you find and do not repair**: say it in the report, with the smallest example.

## What to hand back

Your final message is the report: per step, what you built (file and function), each test
with its result and what it measured, the minutes; every decision you took that this
brief did not; what you found; what you did not check. The kits are the deliverable:
`kits/PRE-13.1` to `kits/PRE-13.4`, each made by `snap.sh` right after its step was green.
