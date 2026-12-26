# CUT-23 (clique cuts), steps 1 to 5: the author's report

Author: Fable 5.2. Package: /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg.
Logs: /private/tmp/claude-501/s/642156962994/scratchpad/cut23/logs. Times are UTC, 2026-12-22
(`logs/clock.txt`). The findings and the open choices are the sections near the end, written
when step 5 was done; "What I did not check" is the last.

## Before step 1 (no clock)

- The package was compared with `base` (`Sources`, `Tests`, `Scripts/miplib/Sources`): no file
  differed.
- Baseline of the target: `logs/bb-before.log` (1149 tests with the probe below, 315 issues,
  28 known; 203 s); failing names `logs/bb-names-before.txt` (196). The runner's cut tests
  before: `logs/runner-before.log` (7 tests, 3 issues; failing: `anUnsetVariableLeavesTheInitializersDefault`,
  `strategiesWithoutCutsCarryNoCutsField`, both in the finding suite). Lint before:
  `logs/lint-before.txt` (9 lines, none in the group's files).
- A probe, `Tests/ZTronLPBranchAndBoundTests/CliqueProbeTmp.swift`, written, run on the code as
  it was (inside the baseline run, and twice before it) and moved out again before step 1 (the
  copy compared with `base` afterwards: no file differs). Its text is
  `authors/scratch/CliqueProbeTmp.swift.txt`, its 20 lines `logs/CUT-23.0-probe-before.log`.
  What it read: the fingerprint (status, nodes, LP iterations, a hash of the bits of the
  point, the cut summary without its seconds) of a deterministic search with the dual simplex
  on four models (K5; a set-packing model of 20 binaries and 36 rows; a knapsack model of 12
  binaries; a mixed model of 10 columns) under five settings (`.none`, `.default`, the three
  families, `mir` alone, `.default` under `presolve: .reduce`); each search run twice in the
  probe gave one fingerprint. These are the numbers of `aSearchWithoutCliqueCutsIsWhatItWas`.
  Seen there and not mine: a mixed model of the same generator (seed 5) ends
  `.numericalFailure` with every cut setting (the cut lane's known item 48); it is not among
  the four.

## CUT-23.1 — clock 05:27:08 to 05:28:49 (1 min 41 s), kit `kits/CUT-23.1` (8 files)

- Red (`logs/CUT-23.1-red.log`; stub: the case and the field exist, `isOn(.clique)` is false,
  the pool ranks `.clique` first, `clean` relaxes it, `orderedLiterals` is empty): 11 issues,
  4 of 5 tests red. **Green before the code, a confirmation:** `aSearchWithoutCliqueCutsIsWhatItWas`.
  Green (`-green.log`): 5 of 5.
- Built: `CutFamily.clique` (the last case); `Cuts.clique` (false; `init(… mir:clique:maxRounds: …)`
  has the parameter after `mir`, defaulted, so every caller compiles; off in `.none`;
  `isOn`); `CutPool.precedes` ranks the family after `.mir`; `Cut.clean` does not relax a
  `.clique` cut (coefficients ±1 and a whole right-hand side, as a cover's);
  `BranchAndBoundConstants.cliqueLiteralFloor` (0.05); `Sources/ZTronLPBranchAndBound/Cuts/CliqueCuts.swift`
  (new): `enum CliqueCuts` with `orderedLiterals(table:x:)`.
- `orderedLiterals`: each literal of the table's cliques once (a flag per literal, no
  dictionary), value `x_j` or `1 − x_j`, kept when the value exceeds 0.05 (exactly 0.05 and a
  NaN are left out), sorted by value descending, then column ascending, plain before
  complemented. A literal on a column the point does not have is left out (no trap).
- Tests: `literalsAreOrderedByValue` (the row's), `complementedLiteralsAreValuedAtOneLessTheColumn`,
  `aLiteralWithoutAValueIsLeftOut`, `cliqueIsAFamilyThatIsOffByDefault`,
  `aSearchWithoutCliqueCutsIsWhatItWas` (20 fingerprints taken before the step).
- **Two existing tests said what the new case changes and were edited** (both in the kit):
  `MIRCutTests.mirIsAFamilyThatIsOffByDefault` compared `CutFamily.allCases` with the three
  families: it now compares the first three; `BranchAndBoundTests.noneHasEveryFamilyOff` said
  the default has every family on but `.mir`: now but `.mir` and `.clique`.
- After the step: `swift build --build-tests` clean (`logs/build-tests-after-23.1.log`); lint
  as before; the whole target, `logs/bb-after-23.1.log` (1153 tests, 318 issues, 28 known):
  the failing names are those of before plus three wall-clock tests of Feasibility Jump
  (`aDeadlineEndsTheRun`, `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`,
  `aDeadlineReturnsTheCandidatesFoundSoFar`: each "late <= allowed" on a deadline). Run alone
  afterwards (`logs/bb-deadline-rerun-23.1.log`) two passed and `aDeadlineEndsTheRun`, a test
  of `FeasibilityJumpFindingTests`, failed again on its latency. None of the three runs a cut
  loop; no other name moved.

## CUT-23.2 — clock 05:31:56 to 05:32:25 (29 s), kit `kits/CUT-23.2` (8 files, cumulative)

- Red (`logs/CUT-23.2-red.log`; stub: the seed and then the whole order): 2 of 2 new tests
  red (15037 issues, nearly all from the 100 tables). Green (`-green.log`): 7 of 7.
- Built: `CliqueCuts.growClique(from:among:table:)`: the seed, then each offered literal that
  is on no column the clique holds and is adjacent to every member. "On no column the clique
  holds" is the row's "not the complement of a member" together with what `adjacent` says of
  a literal and itself (not adjacent): a repeated literal and a member's complement are both
  passed over.
- Tests: `theGreedyCliqueIsAClique` (the row's: K4 less an edge from both vertices of degree
  3; 100 random tables, with cliques that hold x and x̄ and an order with repetitions: seed
  first, pairwise adjacent, one literal a column, members from the order, maximal among what
  was offered; all 100 grew, the largest to 5 members),
  `theCliqueKeepsTheOrderOfferedAndHoldsAColumnOnce`.

## CUT-23.3 — clock 05:32:50 to 05:33:18 (28 s), kit `kits/CUT-23.3` (8 files, cumulative)

- Red (`logs/CUT-23.3-red.log`; stub: the cut `0 ≤ 1` without terms): 3 of 3 new tests red
  (10333 issues, nearly all from the enumeration). Green (`-green.log`): 10 of 10.
- Built: `CliqueCuts.cliqueCut(_:)`: +1 for a plain literal, −1 for a complemented one,
  `Cut(columns:coefficients:atMost: 1 − (number complemented), family: .clique)`; the
  efficacy is not set (the round's cleaning sets it, step 5).
- Tests: `complementedLiteralsMoveToTheRightHandSide` (the row's three, in the stored `≥`
  form), `theCutIsTheSumOfTheLiteralsLessOne` (K1 by enumeration: 200 lists × 64 points, the
  violation is exactly the number of literals at 1, less 1),
  `aLiteralAndItsComplementLeaveAFixingOfTheOthers`.
- Remarks: {x, ȳ} has the right-hand side 0, and `atMost: 0` stores `lower = −0.0` (the
  initializer negates); it compares equal to 0 everywhere it is read. A list with a literal
  twice gives `2x ≤ 1`, which is not valid: the function does not look for it (the table
  stores none, `growClique` returns none); its comment says so.

## CUT-23.4 — clock 05:34:44 to 05:35:50 (1 min 6 s), kit `kits/CUT-23.4` (8 files, cumulative)

- Red (`logs/CUT-23.4-red.log`; stub: no cut): 6 of 6 new tests red (21 issues). Green
  (`-green.log`): 16 of 16. **The first green run had one test red for a miscount of mine in
  the test, not in the code**: `aCliqueWithComplementedLiteralsIsCutAndHoldsByEnumeration`
  expected the cut `x0 − x1 + x2 ≤ 0` tight at two of the four points; it is tight at three
  ((0,0,0), (1,1,0), (0,1,1)). The expectation and its comment were corrected and the run
  repeated; the log of the first run was overwritten by the second.
- Built: `CliqueCuts.cliqueCuts(lp:x:table:limit:)`, `CliqueCuts.isInARowClique(_:of:)`,
  `CliqueCuts.minViolation` (`BranchAndBoundConstants.cliqueMinViolation`, 1e-6). Each
  ordered literal is a seed; the grown clique is sorted (column, plain first) and looked up
  in a `Set<[Literal]>` (asked by key only, never iterated); skipped when seen, when a clique
  of origin `.row` holds all its literals (the id lists intersected), when it has one member,
  when the point misses its cut by 1e-6 or less; at most `limit` cuts, in the order of the
  seeds; none for `limit ≤ 0`. The efficacy is not set here.
- Tests: `theOddCycleWithChordsIsCutOff` (the row's: the simplex gives 2.5 at the half
  point, one cut `Σx ≤ 1` missed by 1.5, the LP with it has the optimum 1),
  `aCliqueInsideARowCliqueIsSkipped`, `eachCliqueIsCutOnceAndTheLimitHolds`,
  `aCutThePointDoesNotMissIsNotKept`, `aCliqueWithComplementedLiteralsIsCutAndHoldsByEnumeration`,
  `aColumnThatIsNotBinaryInTheProblemGivesNoLiteral`.
- Lint after the step: as before.

## CUT-23.5 — clock 05:37:57 to 05:39:42 (1 min 45 s), kit `kits/CUT-23.5` (12 files: 11 by `snap.sh`, and `Scripts/miplib/Sources/Runner/main.swift` copied in by hand and added to `files.txt`)

- Red (`logs/CUT-23.5-red.log`, the suite and the runner's tests in one run; stub: the
  parameter `cliques` exists in `separate` and `runCutLoop` and is not read, the search hands
  nothing in, the runner is the binary of before): 4 of 4 new tests of `CliqueCutTests` red
  (28 issues); of the runner's tests `cliqueIsANameOfTheList` red (4 issues) and
  `aListOfFamiliesIsEchoed` red on its two new values (6 issues); `anUnknownNameIsAnErrorThatNamesIt`
  green with its new unknown name. Green (`-green.log`): 20 of 20 in `CliqueCutTests`.
- Built, in `Cuts/CutLoop.swift`: `separate(… cliques: CliqueTable? = nil)` (both forms, the
  parameter last): when `options.isOn(.clique)` and no stop is pending, fourth after Gomory,
  the covers and MIR, `CliqueCuts.cliqueCuts(lp:x:table:limit: options.maxCutsPerRound)` on
  the table handed in or, with none, on `rowCliques(of: lp)`; each cut through
  `Cut.clean(against: lp, minEfficacy: options.minEfficacy, at: x)`. `rowCliques(of:)`: a new
  table with `addRows(of:)`. `runCutLoop(… gate:, cliques: CliqueTable? = nil)` (after `gate`,
  the last parameter): the table of the rounds is the one handed in or `rowCliques(of: lp)`,
  built once, lazily before the first round that separates.
- **Which problem the loop's own table is built on:** the `lp` handed to `runCutLoop`, the
  root's problem (in the search: the presolved problem, `pre.reduced`), **without any cut
  row**: it is built once per loop before the first round and read unchanged in every round.
  (A direct call of `separate` without a table builds one from the `lp` it is given, cut rows
  included: valid, and only tests call it so.) **With `options.clique` false no table is
  built and none is read**: the block in `separate` and the line in `runCutLoop` are both
  behind `options.isOn(.clique)`, and the search evaluates `pre.cliqueTable` only where
  `cuts.clique` is true.
- `BranchAndBound.search` passes `cliques: cuts.clique ? pre.cliqueTable : nil`. The table is
  there only after a run of mode `.reduceMILP`, and `lp` is then `pre.reduced` (a presolve
  that found the model infeasible returns before the loop; a refused unbounded column runs
  the presolve again in `.boundsOnly`, whose table is `nil`). `rootCuts` (the tests' helper)
  is unchanged: its presolve is `.boundsOnly`.
- The summary counts `.clique` by the loop's own counting (`count(cut.family, …)`); the pool,
  the selection, the rounds and the stalling rule were not touched.
- The runner (`Scripts/miplib/Sources/Runner/main.swift`): `cutsOptions` takes `clique`; the
  comments and the error text name four names.
- Tests: `cliqueCutsCloseTheGapOnK5` (the row's: both simplex methods, both presolves: bound
  2.5 to 1, `applied == [.clique: 1]`, one round; `.none` gives the empty summary; `.default`
  gives the fingerprint of before), `theLoopReadsTheTableItIsGivenOrBuildsOneFromTheRows`,
  `theRoundSeparatesCliqueCutsAfterTheOthers`, `aStoppedGateLeavesTheCliqueFamilyUntried`; in
  `Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift`: `cliqueIsANameOfTheList` (new,
  with `PanelRunner.k5File()`), `aListOfFamiliesIsEchoed` (two values added: `clique`,
  `clique,gomory`).
- **The runner's test `anUnknownNameIsAnErrorThatNamesIt` used `gomory,clique` as its unknown
  name: it now uses `gomory,zerohalf`** (its claim stays; its comment says why).

## After step 5 (no clock)

- `swift build --build-tests`: clean (`logs/build-tests-after-23.5.log`). The switches over
  `CutFamily` are three, all in `Sources` and all in kit CUT-23.1: `Cuts.isOn`,
  `CutPool.precedes` (the rank), `Cut.clean` (the relaxation by family). No test switches
  over it.
- **The runner could not be built as the brief says.** `cd PKG/Scripts/miplib && swift build`
  (and `-c release`) ends with "unknown package 'ZTronLPOptimizer' in dependencies of target
  'Runner'; valid packages are: 'pkg'" (`logs/runner-build-after-23.5.log`): the manifest
  names the solver's package by the folder of the checkout, and the copy's folder is `pkg`.
  The binary that was there (`.build/release/Runner`, 2026-12-20 15:48) was a build of the
  repository's sources, not of the copy's. A symbolic link named `ZTronLPOptimizer` did not
  help (`-link.log`; the link was removed). What I did: wrote
  `.package(name: "ZTronLPOptimizer", path: "../..")` into `Scripts/miplib/Package.swift`,
  built `swift build -c release` (the runner's tests read the release binary; `-named.log`,
  54 s, clean), and put the manifest back (compared with `base`: the same; the original is
  `authors/scratch/runner-Package.swift.orig`). **The release runner in the copy is now a
  build of the copy's sources.** The manifest is a finding (below).
- The runner's cut tests on that binary (`logs/runner-after-23.5.log`, `--filter RunnerCuts`
  with the finding suite): 8 tests; `cliqueIsANameOfTheList`, `aListOfFamiliesIsEchoed`,
  `anUnknownNameIsAnErrorThatNamesIt`, `eachNameTurnsOnItsOwnFamily` (bit for bit against the
  library), `theRootBoundsAreRecorded`, `onIsRecordedForBranchAndBound` green; the two of
  `RunnerCutsFindingTests` red as before. On the old binary, before the build, the two tests
  that name `clique` were red (as in `CUT-23.5-red.log`).
- The whole target (`logs/bb-after-23.5.log`: 1169 tests, 317 issues, 28 known; 100 s):
  failing names are those of before plus `aDeadlineReturnsTheCandidatesFoundSoFar` (the
  wall-clock test of Feasibility Jump again; the other two of the run after step 1 passed)
  and my own finding test of that moment (`theRunnersManifest…`; the second finding test was
  written after this run). Lint: as before, also after the finding suite was written.
- The package now differs from `base` in the 12 files of kit CUT-23.5 and in
  `Tests/ZTronLPBranchAndBoundTests/CliqueCutFindingTests.swift` (**in no kit**: written
  after the last one; a copy is `authors/finding/CliqueCutFindingTests.swift`).

## Findings (failing tests in `CliqueCutFindingTests`, red output `logs/CUT-23-finding-red.log`; nothing repaired)

1. **The group's own separator costs the square of its literals, and no stop reaches into
   it** (`theCliqueSeparatorsCostGrowsWithItsLiteralsNotWithTheirSquare`; mine, row CUT-23.4
   built to its letter, measured after the last kit). Each literal above 0.05 is a seed and
   each seed walks all of them. A probe (`authors/scratch/CliqueProbe2Tmp.swift.txt`, output
   `probe2.log`, debug build), `cliqueCuts` at the point 0.4 with limit 100:
   set-packing models of 500 / 1,000 / 2,000 binaries (3 rows a column): 0.30 / 1.25 / 4.8 s
   a call (59 / 71 / 56 cuts); stars `x0 + x_j ≤ 1` of 1,000 / 2,000 / 4,000 columns: 0.77 /
   2.5 / 9.1 s for no cut. The limit does not bound it where few cuts are kept. A round of
   the loop calls it once, up to 10 rounds. `cliqueCuts` takes no gate (the row's signature
   has none), so a deadline waits for the call, and the comment of `CutLoop.separate(…gate:)`
   ("a stop ends the separation of the family that is running") does not hold for this
   family. What would give the same cuts for the cost of the neighbours: only a literal that
   shares a table clique with the seed can join, so walk those, in the order of
   `orderedLiterals`. Not built: the kits were closed, and it is the owner's to order. On the
   star `CliqueTable.adjacent` is itself linear in the id list of `x0` (PRB-02's known cost),
   so the star stays quadratic until that is a search.
2. **The cost of the table** (the brief's question; PRB-02's known finding, no test of mine):
   `addRows(of:)` on my largest test model (20 binaries, 36 rows) takes 0.24 ms; on the
   set-packing models above 6 / 15 / 24 ms; on the stars, where every clique shares its
   lowest literal, 75 / 252 / 914 ms: four times for twice the rows. A default search with
   `clique` on pays it once, before the first round.
3. **The runner's manifest depends on the name of the checkout's folder**
   (`theRunnersManifestDoesNotDependOnTheNameOfTheCheckoutsFolder`; not the group's code):
   see "After step 5". With the dependency named in the manifest the same sources build in a
   folder of any name.

## What I saw of the presolve's table (the brief's question on `.merged`)

- `Presolve.run(mode: .reduceMILP)` on the four models, rules `.milp`: K5 10 cliques, all
  `.row`; the set-packing model 35, all `.row`, where `addRows` of the reduced problem alone
  gives 36 (`mergeEdges` runs without edges too and removes a row's clique that another
  row's contains: the skip of row CUT-23.4 still covers it, through the larger row); the
  knapsack and the mixed model none.
- With `.probing` added: K5 still its 10 row cliques (probing's edges are the rows' pairs,
  which keep the origin `.row`, so nothing is merged; the clique of five is found by the
  separator all the same); the set-packing model 33 cliques, 16 `.row` and 17 `.merged`: the
  cliques of 20 of its 36 rows are gone into merged ones, and for those rows "contained in a
  clique of origin `.row`" no longer skips. The knapsack model 6 (2 `.probing`, 4 `.merged`).
- **The search cannot switch probing on today**: `.probing` is in neither `Rules.all` nor
  `Rules.milp`, and `rootPresolve` runs `.reduce` under `Rules.milp` less what
  `presolveRules` leaves out of `.all`, so `presolveRules: .all ∪ .probing` changes nothing.
  The table the search hands to the loop is therefore the rows' cliques less the contained
  ones, never a `.probing` or `.merged` one. On the four models the searches with `clique`
  alone were the same under `.boundsOnly` and `.reduce` (set packing: 2 rounds, 8 cuts
  separated and applied, 6 kept, the root bound from 36 to 34, the optimum, 1 node where the
  search without cuts takes 3; K5: 1 round, 1 cut, 2.5 to 1; the other two: no clique, no
  round). A loop reading `.merged` cliques was run only on handmade tables (step 5's test).

## Open choices (each built in the reading named first)

1. **A clique cut is cleaned in the round** (§6.7: "a cut is rejected when … its efficacy is
   below `cuts.minEfficacy`", and the option's own comment): `separate` puts each cut of
   `cliqueCuts` through `Cut.clean(against:minEfficacy:at:)`, which sets its efficacy for the
   pool's order, drops one of more than max(100, n/2) terms and one of efficacy below
   `minEfficacy` (1e-5: a cut of k literals missed by less than 1e-5·√k). The other reading:
   row CUT-23.4's letter alone, "kept when the violation exceeds 1e-6", straight to the pool
   with `setEfficacy`.
2. **`clean` does not relax a `.clique` cut** (±1 and a whole right-hand side, exact, as a
   cover's). The other reading: relaxed by 1e-9·(1 + |lower|) like Gomory and MIR. Neither
   covers a point admitted with a tolerance: five literals at 1e-6 off miss a clique cut by
   more (the covers' known kind, §13.17 item 50 (a) for MIR).
3. **`cliqueCuts` reads a literal only on a column that is an integer column of `lp` with
   bounds inside 0 to 1** (what its parameter `lp` is used for, with the count of `x` and the
   refusal of a scaled problem). The row does not ask for it; K5 of the proofs does ("binary
   in the problem the loop runs on"). A healthy table loses nothing by it (a column fixed
   since the table was built stays). The other reading: no check.
4. **A grown clique of one member is passed over** (its cut is a column's bound). The row
   does not say; the other reading keeps it, and it is then never violated at a point inside
   its bounds.
5. **`limit` counts the cuts `cliqueCuts` returns**, before the round's cleaning, so fewer
   than `maxCutsPerRound` can reach the pool. The other reading: the limit after cleaning.
6. **"Built once"** is once per `runCutLoop`, from the problem handed in, without cut rows,
   lazily before the first round that separates (not at all with a `separator` closure or
   with `clique` off). The other reading: rebuilt from each round's LP, which would also read
   cliques off cut rows.
7. **The search hands in `pre.cliqueTable` only where `cuts.clique` is on**, so nothing of
   the table is read otherwise. An empty table from the presolve is used as it is (no cuts);
   it is not replaced by one of the rows (the presolve's table holds the rows' cliques).
8. **After `mergeEdges` a row's clique can have the origin `.merged`** and is then not
   skipped (the brief's point): built to the row's letter; it costs a cut that the point
   cannot violate where it meets the row. Not reachable through the search today (above).
9. **The functions are static members of `enum CliqueCuts`** (as `MIRCuts.mirCuts`), and the
   new parameter `cliques:` stands after `gate:` in `separate` and `runCutLoop`;
   `Cuts.init` has `clique:` after `mir:`.
10. **Three existing tests were edited** for what the rows change:
    `MIRCutTests.mirIsAFamilyThatIsOffByDefault`, `BranchAndBoundTests.noneHasEveryFamilyOff`
    (step 1), `RunnerCutsTests.anUnknownNameIsAnErrorThatNamesIt` (step 5: `zerohalf`).
11. **The runner was built in release with a manifest changed for the build and put back**
    (above); the brief's `swift build` does not build it in the copy.

## What I did not check

- No release run of `CliqueCutTests` (no row of steps 1 to 5 has a debug count); the release
  build of the sources is that of the runner only.
- The whole package's other targets were built (`--build-tests`) and not run; of the
  integration target only `RunnerCuts`.
- No model larger than 20 binaries went through a search with `clique` on; the costs above
  are of `addRows` and `cliqueCuts` called alone. No MIPLIB model, no panel run.
- Clique cuts together with the other families in a search (the fingerprints are without
  `clique`; with it only `separate` on K5 was compared). `Cuts.afterDropping == .solvedAgain`
  with clique cuts. An engine whose state is not a basis.
- The loop with a presolve table that holds probing or merged cliques, through the search:
  not reachable. Bounds tightened after the table was built: by the guard's test only.
- Whether `aDeadlineEndsTheRun` (Feasibility Jump, finding suite) fails for the machine's
  load alone: it failed in the run after step 1 and alone after it, and passed after step 5.
- Step 6 was not written. No Lean file was compiled or changed. Nothing was committed.
