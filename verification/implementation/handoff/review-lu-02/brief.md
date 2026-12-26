# Brief: code review of group LU-02 (singleton pivots of the sparse LU factorization), the whole group

You are the reviewer the specification names for this group (row LU-02.6: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu02/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 6, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`. Read and
  build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; put every
  source file back byte for byte (originals in `REVIEW/scratch/`, `cmp` at the end; say
  so in the report). One build at a time; other agents build other copies.
- `REVIEW/group.diff`: the group's whole diff (three files).
- `REVIEW/spec.md`: the rows of LU-01 to LU-04 and design §5.2.
- `REVIEW/authors/`: the briefs and reports of steps 1 to 5 (`report-lu02.md`: 9 open
  choices, 3 findings of its own) and of step 6 (`report-lu02.6.md` if there, else its
  result is in the last section below); the report and the review of group LU-01
  (`report-lu01.md`, `review-lu01.md`: do not report its points again).
- `REVIEW/tree/verification/lean/SparseLUElimination.lean` (compiled): E3 (a position
  singleton changes nothing), E4 (a row singleton clears its column and nothing else;
  the multipliers are the column divided by the pivot), E1 (a row of B is recovered from
  the reduced row, its multiplier and the U row), E8 (d) (a pivot of value 0 eliminates
  nothing: never pivot on one), E6 (the threshold bounds a multiplier by 10: a row
  singleton has NO threshold here, the author's open choice 2).

## What was built

In `SparseLU.Workspace`: `Pivot`, `Eta`, `pivots`, `rowActive`, `positionActive`, `lEtas`,
`uRows`, the two queues and `seedSingletonQueues()`, `pivotPositionSingleton`,
`pivotRowSingleton`, `runSingletons(singularityTolerance:)`, and a constant
`NumericsConstants.sparseLUSingularityTolerance = 1e-11`. Nothing uses the type yet.

## Judge first

1. **The factors are right.** On matrices of your own (seeded; triangular under hidden
   permutations, bordered by a dense block, the `mixedBasis` family, with entries of
   mixed size, with a column named twice, with stored zeros, 1 × 1, m = 0): after
   `seedSingletonQueues()` and `runSingletons()`, every row of the original matrix is
   recovered from the etas, the U rows and the active remainder (E1), exactly or to
   1e-12; the active remainder is the matrix with the pivoted rows and positions
   removed and the eliminated entries cleared; no pivot has value 0 or below the floor;
   the invariant the author wrote on `Workspace` holds after every pivot (their
   `expectConsistent`: read it, and say what it does not check).
2. **The author's finding F1, with its test** (the owner's rule: a finding that "cannot
   be tested" gets its test attempt): design §5.2 says the singleton phase runs "in
   O(nonzeros)"; with values stored in the rows only, each multiplier of a row
   singleton costs a search and a shift of its row. Measure it (a dense lower triangle
   of order 200, 400, 800 pivoted by rows: time, or better a count of entries visited
   taken by a scratch counter that you remove again) and write the bare failing test in
   your finding suite (for instance: doubling the order of a dense lower triangle must
   not multiply the time by more than 5 where the nonzeros grow by 4; make it robust to
   a loaded machine by comparing ratios, best of three). Grade it by what LP bases look
   like (§5.2: "on LP bases this phase usually takes most pivots").
3. **The open choices** (1 to 9), each in a line, sound or not, and what the other
   reading costs LU-03 to LU-06. Above all: 1 (a zero, NaN or tiny singleton is not a
   pivot and stays active, out of the queues; "below" is strict where `DenseLUBasis`
   refuses at equality: is that difference visible?; the default tolerance inside
   `runSingletons()`), 2 (a row singleton has no threshold: a multiplier of 1024 is
   pinned; is that what HiGHS-like codes do? what does it mean for stability on a basis
   with a tiny singleton entry just above the floor: give the worst multiplier a basis
   of the `mixedBasis` family or a scaled one can produce), 3 and 8 (a row left active
   with count 0; a position with two rows of one entry), 4 and 5 (queue order;
   `runSingletons()` does not seed: what does a caller that forgets to seed get?), 6
   (`uRows[t]` holds the pivot's own entry: the later solve must skip it).
4. **Step 6's test and the rows:** each row's "done when" met as worded? Step 6's
   reviewer-free test passed on the first run and its author says what it cannot catch
   (no fill in a singleton-only phase; one kind of pivot never creates the other in
   this code: is THAT right? after a row pivot clears a column's entries, can a position
   become a singleton, and is it then queued? row 4 says "rows reaching count 1 are
   queued", row 3 "positions that reach 1": read whether a row pivot lowers `colCount`
   and a position pivot `rowCount`, as §5.2's phase 1 needs for "while a position has
   one active entry … while a row has one active entry", and show a matrix where the
   answer matters: the number of singleton pivots found against the number a correct
   alternation finds).
5. **Determinism and cost:** no dictionary or set iteration; the same pivots for the
   same input whatever the order of entries inside a row (20 shuffles).

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user once the
later groups call this code: factors that do not reconstruct the basis on a healthy
basis, or a crash, is high; a singleton phase that misses pivots it should take (more
work for the nucleus, more fill) or a cost that is not linear is medium unless you show
it is large on LP-like bases; a false sentence in a doc comment or a row not met as
worded is medium; the rest low.

Mutants: name the one-line changes the group's tests let pass and run those you can (the
multiplier as `v / a_kp` instead of `a_kp / v`; the eta's rows not removed from their
rows; a count not decremented; the stale test of the queue dropped; the floor compared
with `<=`; positions-first swapped to rows-first; the U row without its pivot).

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPNumericsTests/ReviewLU02Tests.swift` with two suites:
   `ReviewLU02FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewLU02ConfirmationTests` (a green test for each thing you checked and found sound
   that the group's tests do not already pin, and for each surviving mutant a test that
   kills it). Run both; keep the output in `REVIEW/review.log`. Under a minute in debug in
   all.
2. **`REVIEW/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then the judge-first points;
   then what you checked and found sound, with what you ran; then the mutants table; then
   plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per judge-first point, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.



## Added when the brief was handed over (this holds where it differs from the text above)

- Step 6 (Sonnet 5.5 · high): `aDenseBlockStopsTheSingletonPhase` on 36 matrices (three
  kinds of border, m in {4, 5, 12, 60}, three permutations each) passed on the first
  run; no repair; `SparseLU.swift` untouched. Its author's notes: in this code a position
  pivot only lowers `colCount` and a row pivot only lowers `rowCount`, so neither kind
  creates singletons of the other kind (judge-first 4); the Schur check cannot catch a
  wrong elimination because a singleton-only phase has no fill.
- The suite has 30 tests; the Numerics target had no failing name before the group
  (LU-01's review added `ReviewLU01Tests.swift`: one test red on purpose,
  `rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros`).
- Your test file is `tree/Tests/ZTronLPNumericsTests/ReviewLU02Tests.swift` (suites
  `ReviewLU02FindingTests`, red, one test per finding, and `ReviewLU02ConfirmationTests`,
  green).
