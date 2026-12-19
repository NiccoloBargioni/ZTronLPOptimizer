# Step PRP-02.4: one test, `nestedMarksUnwindInOrder`

You write one Swift test. Nothing else: no source change, no other file, no helper machinery
beyond what the test needs. Budget: about 5 minutes of work; stop and report at 8 minutes
even if you are not finished.

## Where

Work ONLY in this scratch copy of the package (never in /Users/admin/Documents):

    /private/tmp/claude-501/s/642156962994/scratchpad/pkg

The one file you edit: `Tests/ZTronLPCoreTests/PropagationTests.swift`. Its last section is

    // MARK: - PRP-02: the trail and undo
    extension PropagationTests { … }

Add your test (and any private static helper it needs) at the END of that extension, just
before its closing `}` (the last line of the file). Change no existing line.

## The row (specification v0.2, PRP-02.4)

> Test only: nested marks five deep, undone in reverse order, including one level that ended
> `.infeasible`. `nestedMarksUnwindInOrder`: after each `undo` the bounds equal those recorded
> at that mark, and a new `propagate` gives the bounds of a fresh propagator given the same
> bounds.

## What exists (read it in `Sources/ZTronLPCore/Model/Propagation.swift`)

`LinearPropagator` (a struct): `init(_ lp: CompiledLP)`, `lower`, `upper`, `trail`,
`queue` (`queue.rows`, `queue.isEmpty`), `mutating mark() -> Int`, `mutating undo(to:)`,
`mutating setBounds(column:lower:upper:)`, `mutating fix(column:value:)`,
`mutating propagate(workLimit:) -> Result` with `.consistent`, `.infeasible(row: Int?)`,
`.limit`. Read the doc comments of `mark()` and `undo(to:)` (section "The trail and undo
(PRP-02)") before writing: a mark taken while rows are queued saves the queue, and a
propagation that is `.infeasible` returns at once on later calls while a column is crossed.

Helpers already in the test file that you can call as `Self.…` (they are `private static`
in the same file): `problem(_ rows: [[Double]], rl:ru:xl:xu:integerColumns:)` (line ~910;
builds a `CompiledLP` from dense rows), `sameBits(_:_:)` (two `[Double]` equal bit for bit),
`isAtAFixedPoint(_:)`, `chain()`, `crossingModel()`, `queuedModel()` (models of the other
PRP-02 tests; read them as examples of style). Write the test in the style of its
neighbours: a doc comment that says in plain words what the test shows, `@Test func`,
`#expect(...)`.

## What the test must do

1. A small model of your own (a handful of rows and columns, some integer, built with
   `Self.problem`), on which five successive decisions (a `fix` or a `setBounds` of a
   column, each followed by `propagate(workLimit: .max)`) each really change bounds, and one
   of the five levels ends `.infeasible` (state in a comment which level, and why it is
   infeasible by hand arithmetic). Choose the numbers so that every expected value can be
   checked by hand.
2. Before each decision: `let mark = propagator.mark()` and record `lower` and `upper`
   (five marks, five recorded pairs). Assert that the five marks are strictly increasing
   (each level changed something).
3. Undo in reverse order, level 5 first. After each `undo(to:)`:
   - `lower` and `upper` equal the pair recorded at that mark (`==`, and `Self.sameBits`);
   - `trail.count` equals the mark;
   - then a new `propagate(workLimit: .max)` on a COPY of the propagator (so the unwinding
     itself is not disturbed) gives the same result and bounds, bit for bit, as a fresh
     `LinearPropagator` of the same model that is given the recorded bounds with
     `setBounds(column:lower:upper:)` for every column and then propagated.
4. After the last undo the propagator is back at the state of the first mark.

If a comparison of point 3 fails with `==`, DO NOT loosen it (no tolerance, no skipping of a
level). Leave the assertion as the row words it and report the level and the numbers: that
is a finding for the owner, not something to hide in the test.

## Runs (both, from the scratch package's root)

    swift test --filter ZTronLPCoreTests.PropagationTests 2>&1 | tail -15
    swift test -c release --filter ZTronLPCoreTests.PropagationTests 2>&1 | tail -15

Both builds are warm. 95 tests pass there now; with yours, 96.

## Report back (short)

- the model and the five decisions, with the level that is infeasible;
- the last line of each of the two runs, word for word;
- anything that surprised you or that you could not make pass, with numbers;
- confirm that you changed only that one file, only by adding at the end of the extension.
