# Review of step MPR-03.2 (the row view over the overlay)

Reviewer: claude-opus-5-6. Tree: `step2/tree` (the 13 files of kit MPR-03.2 compared
byte for byte with the tree before starting). Test file:
`Tests/ZTronLPCoreTests/ReviewMPR03Step2Tests.swift`, 11 tests in 2 suites: 3 red (the
findings, 6 issues), 8 green. Final run in `step2/review.log`, 2.5 s of tests in debug.

No wrong view, no stale cache and no changed bit found. No critical or high finding.

## Findings

### 1. Medium: reading an edited row costs a walk of every overlaid column it meets

`PresolveWorkspace.swift:523-562`, the loops at 544 and 556. For each entry of an edited
row in an overlaid column, `entries(ofRow:)` searches that column's overlay list from its
start. The read therefore grows with the length of the columns, not of the row. The doc
comment says so ("a walk of that column"); the report's section on step 2 gives no
measurement of it, and the "O(row length)" of the callers (`removalTolerance`,
`forcedColumns`, `forcingAllowances`, `boundTightening`, `normalizedRow`) no longer holds
for an edited row.

Ran, debug build, loaded machine:

- 40 edited rows of 30 entries: 0.0055 s with columns of 100 rows, 0.212 s with columns
  of 3,200 rows, ratio 38 (95 in an earlier run). The walk is 32 times longer.
- One pass of a rule over a dense block of 60 columns, every row edited once, against the
  same workspace without the edits (least of 3; scratch test, removed):

  | rows | M1 (`boundTightening`) | P7 (`duplicateRowPairs`) |
  |---|---|---|
  | 200 | 0.100 s to 0.683 s, ×6.8 | 0.056 s to 0.714 s, ×12.8 |
  | 1,000 | 0.652 s to 6.805 s, ×10.4 | 0.204 s to 6.332 s, ×31 |

Read, not run: with step 5 a model gets there when a dense block has one doubleton per row
(`t_r + a·x = b`, t_r also in row r). Each substitution edits one row and puts one block
column into the overlay. Step 5's work limit does not see the cost: it adds
`stored.count` for the row, not the columns walked to build it. Sparse models with short
columns pay little. No release build was timed.

Smallest repair: search the overlaid column by halves when it is ascending (`setEntry`
keeps an ascending column ascending) and fall back to the walk otherwise; or keep the
edited values by row beside `rowFill`. Not built.

Test: `readingAnEditedRowDoesNotCostTheLengthOfItsColumns` (red while the ratio is above 4).

### 2. Medium (a false sentence): a forcing row with fill does not record its columns in ascending order

`PresolveRules+ForcingRows.swift:325` (`forcedColumns`). The step's documentation in
`Presolve.swift:543-544` promises that `columns` "lists them in ascending order", and
`PresolveRules+ForcingRows.swift:864` repeats it ("the rule records them in ascending
order"). The list now follows the row view, which puts fill last. Ran: the row
x1 + x2 >= 15 that gained x0 is recorded as [1, 2, 0].

No wrong number follows today: `forcingDual` breaks ties by the lowest index whatever the
order, and says it does not rely on it; the primal postsolve writes each column alone.
The view's own comment (`PresolveWorkspace.swift:515`, "the others do not ask") misses this
reader.

Smallest repair: sort the list in `forcedColumns` when the row has fill, or correct the
two sentences.

Test: `aForcingRowWithFillRecordsItsColumnsInAscendingOrder`.

### 3. Medium by the brief's scale, small in effect: four "no allocation" sentences are false for an edited row

`forcingAllowances` (`+ForcingRows.swift:396`), `forcingSide` (`:506`), `rowDivisor`
(`+MILP.swift:732`), `integerRows` (`:881`). Each now reads `entries(ofRow:)`, which
allocates a list for an edited row, and the table `met` once the row meets an overlaid
column. The author corrected the same sentence at `integerScale` only. The comment of
`entries(ofRow:)` names the list and not the table. Read; the test reads the comments.
The four sentences still stand in kit MPR-03.7.

Smallest repair: the clause `integerScale` has, at the four places, and "one list and one
table" at `entries(ofRow:)`.

Test: `whatTheRowReadersSayOfAllocationHoldsForAnEditedRow` (4 issues).

## The questions of the brief

**The row as worded.** Met. `rowAndColumnViewsAgree` edits through `setEntry`, the call
step 5 uses (read in kit 7), and compares after each of the 50 edits, on 20 matrices,
against a table of its own. The author's addition `editedRows` is safe: `setEntry` alone
writes it, in the call that writes the overlay.

**The two views.** Agree in my own test, 40 matrices with 80 rounds of edits each, checked
after every round by bits. It covers what the step's random test leaves out: a row stored
twice in a column, columns not stored ascending, a new entry that is a stored 0 or -0, a
drop followed at once by a return, edits in rows and columns that have left, a column
nobody edits. An entry that returns is once in the row view, at its old place, and not in
the fill. A stored zero is an entry in both views.

**Remaining direct reads of a compiled row in the presolve** (read):

| where | can it go stale |
|---|---|
| `entries(ofRow:)` itself | no |
| `impliedFreePromisesHold` (+FreeColumnSingletons:323) and the primal postsolve of P5 and P6 (`Presolve.swift:993-1027`) | yes once a rule edits; the author says so, and step 6 handles both (`rowsAsRecorded`) |
| `boundTighteningByTheRowsAllowance` (propagator on `lp`) | no: mode `.boundsOnly`, where no rule edits |
| `assemble()` handing on `lp.aT` | no: only with an empty overlay |
| `CliqueTable`, probing's propagator | no: they stand on an assembled problem |
| `RowActivity.matrix` | read by `update(column:…)`, which `moveInActivity` calls only for a column outside the overlay |

**Cached activities and counts.** Told by `setEntry` in the same call (built in step 1), so
they are not left to step 5. In my random test `rowCount`, `columnCount` and `rowFill` are
right after every round, and the activity equals one computed afresh at the end, on whole
data. No other cache of coefficients found in the workspace's stored properties.

**Order.** The duplicate-row readers sort; two rows with fill in different places are found
and merged as when compiled (the step's own test has fill only in the last column, where
no sort is needed). M1 takes a row's columns in the row's order, so one M1 pass on a row
with fill can give other, equally valid, bounds than on the same row compiled (read, no
test). In mode `.full`, 150 edited matrices gave the same reduced problem and statistics as
the same matrices compiled, bit for bit.

**Nothing changes with an empty overlay.** The view is the compiled row by bits on the 13
netlib instances, also with every column in the overlay unchanged. 60 whole-data models
with every row edited and put back gave the same steps and reduced problem, in the three
modes. Cost per row read with the rule off, by reading: one `isEmpty` test per row, one
branch per entry, no allocation, no hashing. Once any row is edited, each other row pays
one lookup in the set.

**Edits outside the row's files.** Six rule files, all of them reader swaps and the removal
of an unused `let aT`, plus one doc sentence at `integerScale`. Each is what the author
says. The two reads of `freeColumnSingletons` share one snapshot; nothing edits between.

## Mutants

Two source mutants, both **ran** in one build with the whole suite `PresolveMILPTests` (133
tests). All 133 stayed green; each is killed by a test of mine.

| mutant | killed by |
|---|---|
| `freeColumnSingletons`: the finite test reads the compiled value | `theFiniteTestOfAFreeSingletonReadsTheRowView` |
| `forcingRowsAsBounds`: the crossed-bounds test walks the compiled row | `theCrossedBoundsTestOfP3ReadsTheRowView` |

**Read**, not run, and killed by the step's tests: fill appended instead of inserted in
order, an empty fill list kept as a key, the first instead of the n-th entry of a row
stored twice.

Both files were put back; all 12 originals in `step2/scratch/` compare equal (`cmp`), and
the final build and run are on the restored sources. The scratch test was removed.

## For other steps (no test)

- For step 5: `work += stored.count` in `substitute(doubleton:)` leaves out the column
  walks of finding 1, so the work limit does not bound the time of the pass.
- For MPR-04: the dual and basis postsolve still read the original matrix.

## Not checked

- My test file was not compiled or run on the state after step 7; I compared the names of
  the workspace members it uses with kit MPR-03.7 by reading.
- No release build, no MIPLIB model, no search, and no whole presolve with the rule on: the
  effect of finding 1 on a real model is an inference from the rule passes above.
- The repairs were not built, so "near ratio 1" for finding 1 is an expectation.
- The activity after edits on data that is not whole (rounding left in the sums).
- The author's full target runs were not repeated.
