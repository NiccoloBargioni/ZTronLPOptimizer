# PRB-02 (the clique table), steps 1 to 5: the author's report

Author: Fable 5.2. Package: /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg.
Logs: /private/tmp/claude-501/s/642156962994/scratchpad/prb02/logs. Times are UTC, 2026-12-22
(`logs/clock.txt`). The open choices are the last section, written when step 5 was done.

## Before step 1 (no clock)

- Baseline of the Core target: `logs/core-before.log` (1103 tests, 122 issues, 18 known);
  failing names `logs/core-names-before.txt` (75). Lint before: `logs/lint-before.txt` (9
  lines, none in the group's files). The package was compared with `base`: no file differs.
- A scratch test file, `Tests/ZTronLPCoreTests/CliqueTableScratchTests.swift`, written, run on
  the code as it was and removed again before step 1 (the copy compared with `base`
  afterwards: no file differs). Its text is `authors/scratch/CliqueTableScratchTests.swift.txt`,
  its output `authors/scratch/scratch-1.log`. What it read:
  - the fingerprint of 1600 runs (200 small binary models of a generator that step 5's test
    repeats, the families `fingerprintFamilies(lps: 10, mixed: 60)`; five runs each: mode
    `.reduceMILP` under `[.fixedColumns, .probing]`, `.milp ∪ .probing` and `.milp`, modes
    `.full` and `.boundsOnly` under `.milp ∪ .probing`): hash 10678624405203931432, the number
    of step 5's test that the rest of a result is what it was;
  - the three models of step 5 (which columns leave, which edges probing finds, in which
    indices), and that an infeasible run of mode `.reduceMILP` is reached.

## PRB-02.1 — clock 04:42:16 to 04:43:58 (1 min 42 s), kit `kits/PRB-02.1` (2 files)

- Red (`logs/PRB-02.1-red.log`; stub: `add` appends what it is given, `cliquesOf` is empty,
  `precedes` is false): 21 issues, 4 of 4 tests red. Green (`-green.log`): 4 of 4.
- Built, in `Sources/ZTronLPCore/Model/CliqueTable.swift` (new): `public struct CliqueTable:
  Sendable` with `Origin` (`.row`, `.probing`, `.merged`), `public private(set) var cliques:
  [[Literal]]`, `origins: [Origin]` (by id), a private list of ids per literal,
  `add(_:origin:)`, `cliquesOf(_:) -> [Int]` (a function of the literal: ascending ids, empty
  for a literal no clique holds).
- The order of literals (brief point 1) is in the type's doc comment: by column, plain
  before complemented, the order of `2·column + (complemented ? 1 : 0)`; internal
  `index(of:)` and `precedes(_:_:)`. `Literal` is not made `Comparable`.
- `add`: sorts; **a repeated literal is taken once** (C2 (b)), so `[x, x]` is skipped as a
  clique of one literal; skips fewer than two literals and a clique already stored (the
  stored one keeps its origin); **a clique with x and x̄ is stored as it is** (valid,
  `clique_with_both`); a clique with a literal on a column below 0 is skipped (not a trap).
- Tests: `cliquesAreStoredSortedAndOnce` (the row's), `literalsAreOrderedByColumnAndThePlainOneFirst`,
  `aCliqueOfFewerThanTwoLiteralsIsSkippedAndARepeatedLiteralIsHeldOnce`,
  `eachLiteralListsItsCliquesInAscendingOrder`.

## PRB-02.2 — clock 04:44:38 to 04:45:10 (32 s), kit `kits/PRB-02.2` (2 files)

- Red (`logs/PRB-02.2-red.log`; stub: `adjacent` answers `a == b`): 19 issues, the 3 new
  tests red. Green: 7 of 7.
- Built: `adjacent(_:_:)`: for two literals of one column, true when one is the complement
  of the other and false for a literal with itself (C3), whatever the table holds, also
  for a column no clique names; otherwise one merge walk over the two ascending id lists.
  A stored clique that holds x and x̄ agrees with the rule.
- Tests: `adjacencyFollowsTheCliques` (the row's, both orders of each pair, w in no clique
  and w in another clique), `adjacencyIsReadFromTheTwoIdLists` (ids 0, 2, 4 against 1, 3, 4
  and against 1, 3), `complementsAreAdjacentWhateverTheTableHolds` (the empty table, a
  column beyond the table, x̄ and y not adjacent where {x, y} is stored).

## PRB-02.3 — clock 04:46:16 to 04:46:57 (41 s), kit `kits/PRB-02.3` (2 files)

- Red (`logs/PRB-02.3-red.log`; the stub is wrong on purpose: every row's columns as plain
  literals, so that the tests that ask for no clique are seen red too): 27 issues, the 5
  new tests red. Green: 12 of 12.
- Built: `addRows(of:)`, one scan over `lp.aT` in row order, origin `.row`. A row counts
  with at least two stored entries, each exactly +1 or −1, every column binary in `lp`
  (integer, bounds exactly 0 and 1). ≤ side: `ru == Double(1 − |N|)`, literals of P and
  complemented literals of N; ≥ side: `rl == Double(|P| − 1)`, complemented literals of P
  and literals of N; the ≤ side first, each side by itself (an equality row can give two).
- **The count is compared as a whole number, not as the row's sum in doubles:** `ru + |N|
  == 1` in doubles is true for `x − y ≤ 1e-17` (1e-17 + 1 rounds to 1), a row C1 does not
  cover as written; `ru == Double(1 − |N|)` is the same test without the rounding (brief
  point 2, "compare exactly"). The clique of that row would be valid all the same; it is
  left out.
- A row with a stored zero entry gives no clique (the entry is not ±1): nothing false,
  possibly a clique missed. `fromTriplets` keeps exact zeros out, so compiled problems have
  none.
- Tests: `packingRowsBecomeCliques` (the row's six cases), `eachSideOfARowIsReadByItself`,
  `theCountTestIsOnEntriesThatAreExactlyPlusOrMinusOne` (the two Lean counterexamples of the
  sign test, `2x + y ≤ 1`, an entry one unit above 1, sides 1e-17, 1.5, the double below 1),
  `everyColumnOfARowCliqueIsBinary` (continuous, [0, 2], [−1, 1], fixed at 0, fixed at 1, the
  −1 entry on [−1, 2]), `rowsAreScannedInOrderAndACliqueIsStoredOnce`.

## PRB-02.4 — clock 04:49:33 to 04:50:35 (1 min 2 s), kit `kits/PRB-02.4` (3 files)

- Red (`logs/PRB-02.4-red.log`; the stub is wrong on purpose: edges stored as `.merged`,
  `mergeEdges` puts every literal of the table into one clique, `mergeLimit` 0): 2033
  issues (2009 of them in the property test), the 7 new tests red. Green: 19 of 19.
- Built:
  - `CoreConstants.cliqueMergeLimit = 32` in `Sources/ZTronLPCore/Constants.swift` (rule
    D14), read as `CliqueTable.mergeLimit`.
  - `add(edges:)`: each pair through `add` as a clique of two, origin `.probing` (a pair in
    either order or given twice is stored once; a pair of a literal with itself is skipped).
  - `mergeEdges()`. An edge is a stored clique of two with the origin `.probing`. Each is
    grown by itself on the table as it stands at the call (adjacency is read on that table
    and never on a clique grown in the same call). The literals tried: those that share a
    stored clique with the edge's lowest member, ascending (any literal adjacent to all
    members is among them); a literal of a column the clique holds is passed over without
    counting; every other one counts as a try, at most 32. Then the new table: the cliques
    that were no edges in their order, the grown cliques (`.merged`) in the order of their
    edges (sorted by lowest member, then the other), the edges that did not grow
    (`.probing`); equal cliques once; then every clique that another clique contains is
    removed, whatever its origin (the id lists of its literals, intersected, hold another
    id). The ids are those of the new order.
- Order of work (brief point 3): the edges are sorted before anything is grown, adjacency
  is read on the table before the call, and the output order is a function of the sorted
  edges: the result depends on the cliques that were no edges, in their order, and on the
  set of edges. Not on the order of `add(edges:)` calls among themselves. It does depend on
  whether a pair was first stored as a row clique or as an edge (the first origin stays).
- Tests: `edgesAreStoredAsCliquesOfTwo`; `aTriangleOfEdgesBecomesOneClique` (the row's:
  all 6 orders of the triangle and each with the pairs turned, both orders of the path);
  `anEdgeGrowsByEveryLiteralAdjacentToAllItsMembers` (K4 with a complemented literal and a
  fifth literal adjacent to three: two cliques of four); `aCliqueNeverGrowsByALiteralOfAColumnItHolds`;
  `atMostThirtyTwoLiteralsAreTriedOnAnEdge` (31 lower neighbours: the triangle is found at
  the 32nd try; 32: it stays three edges); `aCliqueContainedInAnotherIsRemoved` (an edge
  inside a row clique; row cliques inside a larger row clique);
  `mergingKeepsTheAdjacencyAndDoesNotDependOnTheOrderOfTheEdges` (60 seeded graphs beside
  a row clique: the adjacent pairs are exactly those of before; no clique in another; five
  shuffles give the same table; a second call changes nothing; more than 60 grown cliques
  in all).

## PRB-02.5 — clock 04:53:05 to 04:55:47 (2 min 42 s), kit `kits/PRB-02.5` (5 files)

- Red (`logs/PRB-02.5-red.log`; stub: the property, the initializer's argument and
  `assemble(withCliqueTable:)` are there and no table is ever built): 985 issues, the 5 new
  tests red. On that red run the fingerprint already matched (only the table was missing).
  Green: 24 of 24.
- Built:
  - `Presolve.swift`: `public let cliqueTable: CliqueTable?` (doc comment says when it is
    there); the initializer's last argument `cliqueTable: CliqueTable? = nil`; `run` ends
    with `workspace.assemble(withCliqueTable: true)`; the infeasible result of mode
    `.reduceMILP` carries the empty table, of every other mode `nil`; `identity` `nil`.
  - `PresolveWorkspace.swift`: `assemble(withCliqueTable: Bool = false)`: in the removing
    branch, `withCliqueTable && tightensWhereItRemoves` (mode `.reduceMILP` alone) builds
    the table. Probing's own `assemble()` does not ask for one and is what it was.
  - `CliqueTable.swift`: `PresolveWorkspace.cliqueTable(of:columnOrigin:)`: `addRows(of:
    reduced)`; then the edges of `probingEdges` whose two columns are both in the reduced
    problem and binary there (integer, bounds exactly 0 and 1), each literal on its reduced
    index; then `mergeEdges()` (always, also without edges).
- Tests: `theTableUsesReducedColumnIndices` (the row's; also `.boundsOnly`, `.off`,
  `identity`, three rule sets); `aRunOfModeReduceMILPHasATable` (five rule sets on a problem
  without cliques; an infeasible run: empty table, `.full`: none);
  `theProbingEdgesEnterInReducedColumnIndicesAndAreMerged` (a triangle of implications that
  no ±1 row shows, column 0 gone: one `.merged` clique of reduced 0, 1, 2; `2·x1 − 2·x2 ≤ 1`:
  {x1, x̄2} with its complement kept); `anEdgeOnAColumnThatLeftOrIsNoLongerBinaryIsDropped`
  (probing finds (x, y), (x, v), (v, x), then fixes y: with `.fixedColumns` y leaves and the
  table is {x, v} at reduced 0 and 3; with `.probing` alone y stays fixed and the table is
  {x, v}; a plain `assemble()` has no table); `theRestOfAResultIsWhatItWasBeforeTheGroup`
  (1600 runs hash to the number of the scratch test of before step 1; a table exactly in
  mode `.reduceMILP`).

## After step 5

- `ProbingTests` 37 of 37 (`logs/probing-after-02.5.log`), `PresolveMILPTests` 86 of 86
  (`logs/milp-after-02.5.log`).
- The Core target: 1127 tests, 122 issues, 18 known (`logs/core-after-02.5.log`): the same
  75 failing names as before (`logs/core-names-after-02.5.txt`, `diff` empty).
- `swift build --build-tests`: complete, 0 warnings (`logs/build-tests-after-02.5.log`);
  0 warnings in every green log. Lint: the same 9 lines as before (`logs/lint-after.txt`).
- A second scratch test (written, run, removed; the tree compared with kit 5 afterwards;
  text and output in `authors/scratch/`, `scratch-2.log`): 3000 models of `binaryModel` under
  five rule sets in mode `.reduceMILP`; 9548 reduced problems enumerated with
  `IntegerEnumeration.feasiblePoints` (2524 not enumerable, 2928 infeasible): 9741 cliques
  (7727 row, 1770 probing, 244 merged), 65,772 adjacent pairs, **no clique above 1 and no
  adjacent pair both at 1 at any feasible point**; every pair inside a row that `addRows`
  reads as a clique is adjacent in the run's table. This is not row PRB-02.6's test and
  nothing of it is in the package.

## Finding (one failing test, no repair)

**The table is quadratic in the number of cliques that share their lowest literal.** Code
of steps 1 and 4, noticed after the kit of step 5 on reading the costs: `add` looks for a
clique already stored among all cliques of the new clique's lowest literal, `mergeEdges()`
rebuilds the table through `add` twice and starts each containment test from the id list
of the clique's lowest literal. Rows `x_i − y ≤ 0` with y in a low column give such a table
(every clique {ȳ, x_i} has ȳ lowest). Measured in a debug build (`authors/scratch/scratch-3.log`):

| cliques | `add`, shared lowest | `mergeEdges`, shared | `add`, none shared | `mergeEdges`, none shared |
|---|---|---|---|---|
| 5,000 | 1.36 s | 3.17 s | 0.011 s | 0.022 s |
| 10,000 | 5.46 s | 12.6 s | 0.021 s | 0.043 s |
| 20,000 | 22.1 s | 74.3 s | 0.073 s | 0.119 s |

Not a wrong answer: time. It is on the path of every run of mode `.reduceMILP` (the
search's `presolve: .reduce`; its default `.boundsOnly` builds no table), whether or not
anything reads the table, and it stands after the last `stop` question of `Presolve.run`
(the doc of `run` says "at most about three sweeps" between two questions: the table's
building is not interrupted). Failing test, in no kit (written after the last one):
`Tests/ZTronLPCoreTests/CliqueTableFindingTests.swift`, suite `CliqueTableFindingTests`,
`manyCliquesWithOneLowestLiteralCostAboutWhatAsManyApartCost` (4,000 cliques: `add` 0.98 s
against 0.0094 s, `mergeEdges` 2.29 s against 0.020 s; it asks for at most 20 times); red
output `logs/CliqueTableFindingTests-red.log`; a copy of the file is in `authors/findings/`.
With it in the tree the Core target has 1128 tests, 124 issues, the 75 names of before and
this one (`logs/core-after-finding.log`, `core-names-after-finding.txt`). The test compares
times (a ratio of 100 against a limit of 20 today); a repair would look for the stored
clique in the shortest id list of the new clique's literals and start the containment test
there. No separate test was written for the `stop` question.

Not a finding, the row's design: `adjacent` is one merge walk, O(the two id lists); for a
literal in k cliques every question about it costs up to k.

## The clock

The clock of a step runs from the moment its first file was on disk to its kit. The text of
that first file (the step's tests) was composed before the write, and the report's section
after the kit: from one kit to the next, which is the widest way to count a step, the times
are 1 min 12 s (step 2), 1 min 47 s (step 3), 3 min 38 s (step 4) and 5 min 12 s (step 5).

## Not checked

- No release build or run. No other test target than Core was run (`swift build
  --build-tests` built them all); the tests of the search that presolve with `.reduce` now
  build a table at each root presolve: their results rest on the fingerprint test, their
  times were not measured.
- No large model (MIPLIB) was read: the costs of `addRows` and `mergeEdges` on one are not
  measured, beyond the table of the finding.
- The expansion property that keeps a probing edge valid in the reduced problem is cited
  (`MILPReduction.lean`), as in the Lean report; the code relies on rule P8 not merging
  integer columns (`key(of:)` is `nil` for one), read in the source, not tested here.
- `PRB-02.6` (the enumeration test of the row) is not written, as told.
- Order independence is tested for the order of the edges, not for the order of `addRows`
  against `add(edges:)` (the result depends on it by design: the first origin stays).

## Open choices (each built in its nearest safe reading; the other reading named)

1. **`cliquesOf` is a function.** The row: "`cliquesOf` holds each literal's clique ids".
   Built: `cliquesOf(_:) -> [Int]` over a private array indexed by `2·column +
   complemented`; a literal no clique holds lists none. Other reading: a public stored
   list per literal (then the index rule is public too).
2. **What `add` does with a repetition and with x beside x̄** (the brief asked): a repeated
   literal is taken once and the clique stored (not refused); a clique with x and x̄ is
   stored as it is (valid; it says its other literals are 0), so a reader of the table (the
   separator of CUT-23) can meet one where a caller adds it; `mergeEdges` never makes one,
   and `addRows` cannot (a row has a column once). A literal on a column below 0: the
   clique is skipped. Other readings: refuse a clique with a repetition; skip or shrink a
   clique with x and x̄.
3. **The count test is compared as a whole number**: `ru == Double(1 − |N|)` and `rl ==
   Double(|P| − 1)`, not `ru + |N| == 1` in doubles. They differ only for a side within a
   rounding of the count (`x − y ≤ 1e-17`), which the row's letter takes and C1 does not
   cover as written. Other reading: the row's letter.
4. **"At most 32 tried"**: the literals tried on an edge are those that share a clique with
   its lowest member, ascending; one of a column the clique holds is passed over and does
   not count. Other reading: every literal of the table, ascending, counts: then only the
   32 lowest literals of the whole table are ever tried.
5. **A clique never grows by the complement of a member** (the brief left it to me). Other
   reading: it does ({a, b, b̄} is valid and says a = 0).
6. **`mergeEdges` removes contained cliques of every origin** (a row clique inside a
   larger clique goes, and ids change with the call), grows only cliques of two with the
   origin `.probing` (a row clique of two is not grown), reads adjacency on the table as
   it was at the call, and orders the result: no-edges, grown, not grown. Other readings:
   only cliques that came from edges are removed; row cliques keep their ids.
7. **An infeasible run of mode `.reduceMILP` has the empty table**, not `nil` (the brief:
   "present, possibly empty, after a `.reduceMILP` run"). Other reading: `nil`.
8. **The table is built in `assemble(withCliqueTable: true)`**, asked by `Presolve.run`
   alone, so that the `assemble()` probing calls for its own problem builds none. Two files
   beyond the row's list are touched, both named by the brief: `PresolveWorkspace.swift`
   (the flag and one argument) and `Constants.swift` (the constant).
9. **The finding's test is in no kit** (it was written after the kit of step 5, as the
   brief's rule orders it): `Tests/ZTronLPCoreTests/CliqueTableFindingTests.swift` in the
   package, a copy in `authors/findings/`.
