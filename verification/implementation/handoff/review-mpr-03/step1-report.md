# Review of step MPR-03.1 (the column overlay)

Reviewer: claude-opus-5-6. Read and built only in `step1/tree`; the kits, the later trees
and the author's logs were only read.

**No critical and no high finding.** The step does what its row says: with an empty overlay
nothing changes, and every column reader of the rules goes through `entries(ofColumn:)`,
except one that no run can reach with an overlay. The three findings are sentences in doc
comments. F1 and F2 are medium only by the brief's scale ("a false sentence is medium"); no
run gives a wrong answer because of any of them.

## Findings

**F1, medium (sentence). `PresolveWorkspace.swift:347`: "Every reader of a column reads it
here (the rules, `assemble()`, …)" is not so for rule M1 in the reading `.row`.**
`boundTighteningByTheRowsAllowance()` (`PresolveRules+MILP.swift:297`) makes a
`LinearPropagator` over `lp`, which walks `lp.a` and `lp.aT` (`Propagation.swift:981`, `1028`,
`1392` and others). Ran: `2·x0 + x1 ≤ 10` edited to `5·x0 + x1 ≤ 10` gives x0 ≤ 5, where the
working matrix gives x0 ≤ 2. This form runs in mode `.boundsOnly` alone, and the doubleton
rule runs in `.reduceMILP` alone (read: `PresolveRules+Doubleton.swift:527` of the later
trees), so nothing is wrong today. It matters to the next writer of the overlay: M4, if it
writes in `.boundsOnly`. The author's report names the exception; the code does not. The file
header (lines 6 to 8) says the same thing.
Repair: name the exception in both places.
Test: `everyReaderOfAColumnIsSaidToReadTheOverlayAndOneDoesNot`.

**F2, medium (sentence). `RowActivity.swift`: `matrix` is "the matrix whose rows are
measured", and `==` says "whether two values measure the same matrix".** Since this step the
sums can be those of the overlay while `matrix` stays the compiled one. Ran: two workspaces
whose working matrices differ (2 against 7 in a column fixed at 0) have equal activities. The
new comment of `replaceCoefficient` says it; the two older comments, which a reader meets
first, do not. The comment of `PresolveWorkspace.activity` ("The rows of the original
matrix") has the same gap. No code in `Sources` was found that relies on `==` this way.
Repair: one clause in each comment.
Test: `equalActivitiesAreSaidToMeasureTheSameMatrixAndDoNot`.

**F3, low (sentence). `PresolveWorkspace.swift`, comment of `setEntry`: "Nothing else in the
workspace is computed from coefficients and kept".** `probingEdges` is. Ran: after every entry
of the matrix was dropped, the edges found from the rows are still there. This is harmless for
an edit that keeps the feasible set, as a doubleton substitution does: the edges stay true.
The comment gives no such reason and `setEntry` does not ask for it.
Repair: add `probingEdges` to the sentence, with that condition.
Test: `nothingElseIsSaidToBeKeptAndProbingsEdgesAre`.

## Every place that reads the compiled matrix by columns (read, whole presolve)

| Place | Verdict |
|---|---|
| `PresolveWorkspace.init` (199, 200), `RowActivity.init` (116) | before any overlay |
| `entries(ofColumn:)` (353) | the view itself |
| `assemble()` (1488) | hands on `lp.a` in `.boundsOnly` only when the overlay is empty |
| `RowActivity.update(column:…)` (160) | from the workspace only for a column that is not overlaid |
| `PresolveRules+MILP.swift:301`, `workingMatrix` reserves (1459, 1460) | a number of entries, no column |
| `PresolveRules+MILP.swift:297` (M1, `.row`) | reads the original; `.boundsOnly` only: F1 |
| `PresolveRules+Probing.swift:368` | propagator over `assemble()`, so the overlay |
| `CliqueTable` | over the reduced problem |
| `PresolveRules+ForcingRows.swift:842`, `Presolve.swift:1573`, `2297` | dual and basis postsolve, the original on purpose (MPR-04) |

No defect waiting among them. The row readers (`lp.aT`) are step 2's and were not judged.

## Checked and found sound

- **Row as worded.** Met. The author's reading (new entries placed by row; an edit that
  changes nothing leaves the column out) is safe.
- **Nothing changes with an empty overlay.** Read, all 17 sites: same range, order and
  filters; stored zeros and repeated rows are handed over as stored.
  `theViewKeepsOrderDuplicatesAndStoredZeros` pins it.
- **What the row's test compares.** The whole reduced problem bit for bit (matrix, bounds,
  row bounds, costs, constant), transpose, steps, removed values, counts, activity. Two
  limits: the activity is compared with `==`, which leaves the error allowances out, and the
  13 instances are linear programs, so probing, integer rows and the clique table do not
  work on an integer column. `anIdentityOverlayChangesNoNumberOfAMixedRun` closes both (60
  mixed models, 4 runs each; 159 runs with an allowance, 89 probing edges, 762 steps).
- **A missed reader would pass the row's test**, since the overlay there is the identity. The
  author's per-rule tests use edited overlays. Added:
  `anOverlayThatIsNotTheIdentityIsTheModelCompiledSo` (150 models, 3 modes, against the model
  compiled with the edits) and `noRuleReadsTheCompiledColumns` (reads the sources). The first
  covers only fixed, empty, dominated and slack columns and empty rows: the other rules read
  rows, which are stale in this tree. **For the group reviewer: the same comparison under all
  of `.milp` on the last tree.**
- **`assemble()`**: a column emptied by drops stays, empty; an entry in a removed row is not
  written; a new entry is in row order; 0 and −0.0 are written.
- **Cost.** With an empty overlay no key is hashed: one `isEmpty` test per column read.
  Column reads in one run of `runPasses` and `assemble()`, rules `.milp`, counted with a
  temporary counter:

  | Instance | nonzeros | reads, `.full` | reads, `.reduceMILP` |
  |---|---|---|---|
  | degen2 (most nonzeros of the 13) | 3,978 | 3,990 | 6,926 |
  | beaconfd | 3,375 | 2,216 | 2,447 |
  | israel | 2,269 | 1,210 | 2,581 |

  Once one column is overlaid, each such read is one lookup: at most 1.7 per nonzero on
  degen2. The comment states the cost of the empty case only.
- **PRE-24's `valueOverride`**: not in the tree, so there was nothing to move.
- **Edits outside the row's files**: `RowActivity.swift` gains two methods and its existing
  loops are untouched; the rule files change readers only. As the author says.

## Mutants

Five one-line changes, all built at once behind an environment variable and run one at a
time, against step 1's 15 tests (the author's report says 14) and my confirmations. "Survives" means step 1's tests
pass; the tests of steps 2 to 7 were not run against them.

| Mutant (all ran) | Step 1's tests | Killed by |
|---|---|---|
| `update(entries:)` does not keep the error allowance | killed (`anIdentityOverlayChangesNothing`) | also mine |
| `setEntry` changes `columnCount` for a row that has left | survives | `anEditOfWhatHasLeftReachesNoLiveNumber` |
| `setEntry` moves the activity for a column that has left | survives | the same |
| `setEntry` changes `rowCount` for a column that has left | survives | the same |
| `workingMatrix` leaves out stored zeros | survives | `theViewKeepsOrderDuplicatesAndStoredZeros` and two more |

The same build held the read counter and a temporary probe test. The sources were put back
and `cmp` finds all ten files equal to `scratch/`; the probe was deleted; the final run is on
a fresh build of the restored sources.

## For other steps

- Step 5: `setEntry` copies the kept column on every call, so many doubletons sharing one
  partner cost the square of its length; only the rule's work limit bounds that.

## Not checked

- Time: no release build, no timing; the cost above is a count.
- My test file on the state after step 7: names and searched sentences were compared by
  reading, not by building.
- The row readers, the doubleton rule and its postsolve; the corpus; whole test targets.

## Test file

`tree/Tests/ZTronLPCoreTests/ReviewMPR03Step1Tests.swift`: 10 tests, 3 red (one per
finding), 7 green, on the restored sources; output in `review.log`.
