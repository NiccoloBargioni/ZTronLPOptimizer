# Brief: group HEU-02 — Dives with propagation (steps HEU-02.1 to HEU-02.5)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `dive`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/dive`
  (made from the repository after group SPX-04 with its steps 6 to 9 was applied; built).
- **Design:** §8.6 of `SPECIFICATION-v0.2.md` (and §5.11 for the hot start the dive's LPs
  run through, §9.5 for the dive that exists, §3.2).
- **Rows:** `grep -n "^| HEU-02" SPECIFICATION-v0.2.md`, with the group header and its
  *Note* above the table: read the note twice, it is about your step 1. **You build
  HEU-02.1 to HEU-02.5 in that order, one at a time, snapping each, and report once at the
  end**; each step is a work package of 5 minutes of your own work with a hard stop at 8.
- **Read first:** §13.17 item 53 of the specification (what group PRP-02's review left open
  in `mark()` and `undo(to:)`: you call both in every dive, so know what `undo` does not
  check), and `Sources/ZTronLPCore/Model/Propagation.swift` (`LinearPropagator`: `mark()`,
  `undo(to:)`, `setBounds`, `fix`, `propagate(workLimit:)`, `lockCounts()`, the outcomes of
  a propagation).
- **Files (yours alone):** `Sources/ZTronLPBranchAndBound/TreeSearch.swift` (group HEU-01
  works on `BranchAndBound.swift` in another lane and may ask for one call site in your
  file: change as few lines as a step needs and list the line ranges in the report);
  `Tests/ZTronLPBranchAndBoundTests/DiveTests.swift` (new; `@Suite struct DiveTests`); a
  section of `Sources/ZTronLPBranchAndBound/Constants.swift` opened by
  `// MARK: - Dives with propagation (§8.6)` (the 10 of 10·nnz is a named constant there,
  with a `/// Protects:` line); the findings suite, only for a defect you find:
  `Tests/ZTronLPBranchAndBoundTests/DiveFindingTests.swift`.
- **The filter:** `swift test --filter DiveTests`.
- **Snap after each step** (k = 1…5):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh dive HEU-02.k Sources/ZTronLPBranchAndBound/TreeSearch.swift Tests/ZTronLPBranchAndBoundTests/DiveTests.swift '?Sources/ZTronLPBranchAndBound/Constants.swift' '?Tests/ZTronLPBranchAndBoundTests/DiveFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/HEU-02.k/`.
- **Step 5 counts differently in a debug build** ("50 generated set-partitioning models
  (debug 10)"): the test reads the build kind as other tests of the package do, and you run
  the filter in a release build as well before you snap that step
  (`swift test -c release --filter DiveTests`, kept as `release.log`). If the new dive
  offers fewer admitted points than the old one, report the two counts and stop: the row's
  claim is then false and is not to be made true by choosing models.

## Where the code is

- `TreeSearch.dive` (`TreeSearch.swift` about line 512) and its one caller (about 293);
  `WorkerScratch` (about line 38) and where a worker makes one (about 126; the root's is
  made in `BranchAndBound.swift` about 463: if the propagator has to be built there too,
  say which line and why before you write it).
- `merge(_:into:)`, `bounds(of:in:)`, `currentCutoff()`, `isFeasible`, `offer` in the same
  file; `engine.solveNode(&worker, changes:parent:cutoff:iterationLimit:gate:)`.
- How other code builds and drives a `LinearPropagator`:
  `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift` (the dive of group
  FPR-01, with a mark per level), `Cuts/CutLoop.swift` about 217.

## What must hold

1. **The old dive is kept bit for bit** as `diveWithoutPropagation` (step 5): with
   `divePropagates` false every search is what it is today. Record before step 1 what a
   test of yours will compare (nodes, LP iterations, incumbent history of three small
   searches with diving on).
2. **With the flag true, every existing search with diving changes**: before step 1 run the
   targets `ZTronLPBranchAndBoundTests` and `ZTronLPLivenessTests` once in your copy and keep
   the list of failing tests (`before.failures`; findings suites fail on purpose); after
   step 5 run them again and list every test whose result changed, with what moved. You
   re-record nothing that is not yours. An answer that changes (status, optimal objective)
   is a defect, with its failing test.
3. **A dive leaves no trace**: after it, the worker's propagator holds the bounds it held
   before (step 1's test; mind the group's note about what "equal the LP's" means for a
   fractional bound of an integer column), on every way out of the dive: its normal end, a
   thrown `StopSignal`, a failed second fixing.
4. **A dive claims nothing**: a propagation that says `.infeasible` ends a level of the
   dive, never a node of the tree; a point is offered only through `isFeasible` and the
   tree's `offer`. Propagated fixings are valid only below the dive's own fixings: none of
   them may reach the node's `changes`, the tree, or a later dive.
5. **Limits**: `divingMaxDepth` and `divingIterationLimit` bound the dive as today; the
   propagation's work is bounded by `10·nnz` per call and by the number of levels; a retry
   at the other integer happens once per level. Say what bounds a dive's total work, and
   that nothing in it reads a clock.
6. **Determinism**: the dive counter that picks even or odd is per worker; say why a
   deterministic run (one worker) is byte-identical from run to run with it, and what
   happens with several workers.

## Points the rows leave open (settle each as COMMON.md says, and report it)

- **02.1** Whether the propagator is built from the presolved `lp` with the search's
  tolerances, and what "propagated to `.consistent` once before its first `mark()`" costs
  per worker. What the dive does when loading the node's `changes` with `setBounds`
  already makes the propagator infeasible.
- **02.2** "Every column whose working bounds changed since the level's mark": read from the
  trail or by comparing bounds; continuous columns too, or integer ones only (§8.6: "every
  column the propagation fixes is fixed in the LP as well": fixed, or tightened?). HiGHS:
  `highs/mip/HighsPrimalHeuristics.cpp` (its dives use the domain's propagation and the
  LP's bounds: say what it passes to the LP).
- **02.3** "Its other neighbouring integer": for a value v, floor and ceil; what happens
  when the other neighbour is outside the bounds. Whether the retry's LP counts in
  `divingIterationLimit`.
- **02.4** "The fewest locks in its rounding direction": `lockCounts()` gives two counts per
  column; the rounding direction of a column is the one the even rule would round it to
  (nearest integer), or the direction with fewer locks? HiGHS has no such rule by that
  name; SCIP's "coefficient diving" rounds in the direction with fewer locks. Take the
  row's letter where it is clear, say where it is not, and make the test state the reading.

## The report (once, after step 5)

Per step: seconds, snapped or not, declarations as written, tests with red and green
counts. Then: the two counts of step 5 in debug and release; the tests of other groups that
changed; the HiGHS lines you read; mutants with what kills them (at least: the undo left
out, the propagated fixings not handed to the LP, the retry made twice, the odd rule made
the even one); what you noticed on the way with its test.
