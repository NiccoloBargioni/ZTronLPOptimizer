# PRE-13.5 — test only: what must not pair

You write one test. The row of the specification:

> PRE-13.5 | Test only: what must not pair. | `nearDuplicatesAndFixedColumnsDoNotPair`: no
> pair for rows differing by 1e-6 in one coefficient; rows that differ only in a removed
> column do pair; the result does not depend on entry order.

Group PRE-13 builds the detection of duplicate rows for a presolve rule of a linear
programming solver (Swift 6, Swift Testing): rows of the constraint matrix that are
multiples of one another. Steps 1 to 4 are built. Nothing is removed by this group: the
functions only find the pairs.

## Where you work

Only in `/private/tmp/claude-501/s/917492272677/scratchpad/pre13`. `pkg/` is a full copy
of the package with steps 1 to 4 applied and a build folder. Never write into
`/Users/admin/Documents/ZTronLPOptimizer`. No network, no downloads, no sub-agents, no git
command that changes anything.

**You change one file: `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`.** Add your test at
the end of the suite, after the tests of PRE-13.4, under `// MARK: - PRE-13.5: duplicate
rows, what must not pair`. No source file changes. No existing test changes.

## What is there

`pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift` (read its header and the
doc comments): on `PresolveWorkspace`,

- `normalizedRow(row:)`: the active entries of a row (column active, stored value not 0)
  sorted by column, divided by the first;
- `rowKey(row:)`: a 64-bit key of the columns and of the normalized values rounded to 30
  significant bits;
- `rowsAreProportional(_:_:)`: λ with `a_k = λ·a_i` when the patterns are equal and the
  normalized values agree to 1e-10 relative, `nil` otherwise;
- `duplicateRowPairs()`: every `(kept, removed, ratio)`, rows visited in ascending order,
  a row paired with the first kept row of its key it is proportional to.

The tests of steps 1 to 4 are at the end of `PresolveTests.swift` (the four `// MARK: -
PRE-13.x` sections): read them first. They have helpers you can use
(`proportionalRows()`, `withDescendingRows(_:)`, `duplicateInstance(_:)`, the suite's
`denseLP`) and hand-built checks of single cases (one coefficient off by 1e-6 on a built
pair, a deactivated column, an inactive row). Your test is about the result of
`duplicateRowPairs()` on whole problems; repeat no single case for its own sake.

`brief/notes.md` has the notes on the workspace and on the planted rows of the test
generator ("Duplicates": λ in {2, 0.5, 3, −7}; run the detection on a fresh workspace).

## The test `nearDuplicatesAndFixedColumnsDoNotPair`

Three claims, each on the 100 instances of `duplicateInstance(seed)` (seeds 0 to 99, six
planted duplicates each) and, where it says more, on a problem built by hand.

1. **No pair for rows differing by 1e-6 in one coefficient.** From each instance build the
   problem in which every planted duplicate has one of its coefficients multiplied by
   1 + 1e-6 (which one: say how you choose it, and cover a first entry and a later one over
   the family). On a fresh workspace no planted row is the `removed` of a pair with its
   source any more. Also the other way round: with the coefficient of the source changed
   and the duplicate left alone. Say what you assert about pairs among the rows you did not
   touch (they must be the pairs of the unchanged instance).
2. **Rows that differ only in a removed column do pair.** Two rows that are multiples of
   one another on every column but one, where their coefficients are not in the ratio: no
   pair while that column is in the problem; once the column is removed (fix it, so that
   the presolve's own fixed-column rule takes it out: find in the suite how other tests
   run the passes or one rule on a workspace, and do it that way, not by writing the
   workspace's arrays yourself) the two rows pair with the ratio of the remaining entries.
   By hand, and on the family: give each planted duplicate a different coefficient in a
   column that is fixed (add a fixed column to the instance, or fix one the rows share:
   say which and why the problem stays what the test needs), and assert every planted
   duplicate is found after the column left and not before.
3. **The result does not depend on entry order.** For each instance, `duplicateRowPairs()`
   of the instance and of the same problem with its rows stored in another order of
   entries (`withDescendingRows`, and a shuffle if the helpers allow one) are the same
   list: same `kept`, same `removed`, the same `ratio` bit for bit.

Rules:

- **Not on nothing.** Count what the test judged (planted duplicates, perturbed rows,
  pairs before and after) and assert the counts; put the measured numbers into the failure
  messages and print one summary line (`print("PRE-13.5: …")`).
- **A red test is a result.** If a claim does not hold, do not weaken the assertion, do
  not tune the data until it passes and do not touch the sources: leave the test red,
  and report the smallest case with its numbers.
- No locks, no `Thread.sleep`, no `@unchecked Sendable`.

## How you finish

- `swift test --filter ZTronLPCoreTests.PresolveTests` in `pkg` (217 tests pass before
  yours).
- Then `bash /private/tmp/claude-501/s/917492272677/scratchpad/pre13/snap.sh PRE-13.5`
  (once).
- **Budget: 8 minutes.** At 8 minutes stop and report what you have.
- Your final message is the report: what each of the three parts asserts and on how many
  cases, every number you measured, anything that was red and why, what you did not check,
  the minutes spent.
