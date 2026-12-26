# Brief: step LU-02.6 (test only, and a repair if the test finds a defect): a dense block stops the singleton phase

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu02`,
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built; steps LU-02.1
  to 02.5 are in it: `SparseLU.Workspace` in `Sources/ZTronLPNumerics/SparseLU.swift`
  with `pivots`, `rowActive`, `positionActive`, `lEtas`, `uRows`, the queues,
  `seedSingletonQueues()`, `pivotPositionSingleton`, `pivotRowSingleton`,
  `runSingletons()`).
- **Write only** in `PKG/Tests/ZTronLPNumericsTests/SparseLUTests.swift` (add an extension
  at the end, `// MARK: - LU-02.6: a dense block stops the singleton phase`), in `S/logs`
  and `S/authors`; and in `PKG/Sources/ZTronLPNumerics/SparseLU.swift` ONLY for the repair
  the row allows (below). Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No
  git command that changes anything, no download, no sub-agent, no background job,
  nothing in `/tmp`.
- The row: "**Test only: a triangular matrix bordering a 3 × 3 dense block; fix what it
  finds in steps 3 to 5.** Done when `aDenseBlockStopsTheSingletonPhase`:
  `runSingletons()` returns m − 3; exactly 3 rows and 3 positions stay active, each with
  count 3."
- Read first: the author's report `S/authors/report-lu02.md` (its open choices: the
  invariant of the workspace, the queue order, that `runSingletons()` does not seed the
  queues, that a tiny or zero singleton is not a pivot; its finding F2: with positions
  first a triangular matrix is taken by position pivots alone), the tests already in
  `SparseLUTests.swift` and their helpers (how a workspace is built from a dense matrix
  or a basis, `expectConsistent`), and design §5.2 in
  `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read only).
- The matrices (build several, the row's claim on each): a matrix of order m whose rows
  and positions can be permuted to a triangular part of order m − 3 bordering a dense
  3 × 3 block that no singleton reaches: (a) upper triangular border (the block is
  reached by position singletons only), (b) lower triangular border (row singletons
  only: empty the position queue's advantage by construction, not by hand), (c) a mix,
  where both kinds of pivot are needed and one kind creates the other, (d) the same
  under a random symmetric-free permutation of rows and of positions (seeded), for
  m in {4, 5, 12, 60}. The block's entries are nonzero and of ordinary size. For each:
  `runSingletons()` returns m − 3; exactly 3 rows and 3 positions are active; each has
  count 3 (`rowCount`, `colCount`); the active matrix (`denseMatrix()` over the active
  part) is the Schur complement of the block after the pivots taken (compare with a
  dense elimination of your own in the test, to 1e-12); the workspace's invariant holds
  (`expectConsistent`); and each row of the original matrix is recovered from the etas
  and U rows for the pivoted part (if the suite has a helper for that, use it).
- **Do not bend the test to pass.** If a model fails, find out whether the defect is in
  steps 3 to 5 (`pivotPositionSingleton`, `pivotRowSingleton`, `runSingletons`). If it
  is, the row lets you repair it: first keep the red output (`S/logs/LU-02.6-red.log`),
  then make the smallest repair in `SparseLU.swift`, say exactly what you changed and
  why in the report, and run the whole suite again. If the defect is elsewhere or the
  repair is not small and clear, do not repair: leave the test as the row words it, red,
  and report the matrix and the numbers.
- If nothing fails: see the test fail once for the right reason by a deliberately wrong
  expectation of yours in a scratch edit (for instance asking m − 2), keep that output
  as `S/logs/LU-02.6-red.log`, restore.
- Then `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests > S/logs/LU-02.6-green.log 2>&1`;
  read its last line ("Test run with N tests …"; 29 tests before yours).
- Clock: 5 minutes is the package, 8 a hard stop: if the test is not written and run by
  then, stop and report where it stands. Builds are slow today (other agents build other
  copies): note it, it does not count.
- When done: `zsh S/snap.sh LU-02.6`.
- **Your final message: at most 30 lines** (the clock, the matrices and what each showed,
  the test counts, any repair with its lines, what you did not check). Put anything
  longer in `S/authors/report-lu02.6.md`.
