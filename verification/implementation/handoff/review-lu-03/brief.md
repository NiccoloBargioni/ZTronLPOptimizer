# Brief: code review of group LU-03 (the pivot search with a threshold, of the sparse LU factorization), the whole group

You are the reviewer the specification names for this group (row LU-03.5: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu03/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 5, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`. Read and
  build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; put every
  source file back byte for byte (originals in `REVIEW/scratch/`, `cmp` at the end; say
  so in the report). One build at a time; other agents build other copies.
- `REVIEW/group.diff`: the group's whole diff (three files).
- `REVIEW/spec.md`: the rows of LU-01 to LU-04 and design §5.2.
- `REVIEW/authors/`: the brief and the report of the author (`report-lu03.md`: 11 open
  choices, 3 findings of its own); the report and the review of group LU-02
  (`report-lu02.md`, `review-lu02.md`: do not report its points again).
- `REVIEW/tree/verification/lean/SparseLUElimination.lean` (compiled): E5 (the fill of one
  step is at most (rows with an entry in j − 1)·(entries of row i − 1): the Markowitz
  count), E6 (with |a_ij| ≥ u·|a_kj| for every active k every multiplier is at most 1/u;
  the largest entry of a position always passes for u ≤ 1), E8 (a), (b), (d) (a zero
  pivot eliminates nothing; the tolerance rule refuses an invertible matrix: a
  judgement).

## What was built

In `SparseLU.Workspace`: `sparsestPositions(limit:floor:)`, `entry(row:position:)`,
`columnMax(_:)`, `choosePivot(pivotThreshold:singularityTolerance:)` (Markowitz count
among the four sparsest USABLE positions, threshold 0.1, ties by larger magnitude, lower
row, lower position), two constants. Nothing eliminates yet: LU-04 will call
`choosePivot` after `runSingletons()`.

## Judge first

1. **The choice is the rule's.** Write the whole rule of §5.2's phase 2 a second time, in
   the test, on `denseMatrix()` and the activity flags alone (your own words, not the
   author's reference), and compare with `choosePivot` on matrices of your own (seeded;
   nuclei of the `mixedBasis` family after `runSingletons()`, dense blocks, entries of
   mixed size, ties built on purpose, positions with a tiny or zero or NaN `columnMax`,
   stored zeros, a column named twice, 1 × 1, nothing active), for several thresholds
   and tolerances, and under 20 shuffles of the entries inside the rows and inside the
   position lists: the same (row, position), value for value.
2. **Stability (E6):** the entry chosen satisfies `|a_ij| ≥ threshold·columnMax(j)` over
   the ACTIVE rows (what `columnMax` reads: are stale entries of `positionRows`, which
   LU-02 leaves lazily, skipped? build a state after singleton pivots where a stale
   entry is the largest of its list, and show `columnMax` does not see it); so every
   multiplier LU-04 will form is at most 10: check on your matrices by forming them.
3. **The open choices** (1 to 11), each in a line, sound or not, and what the other
   reading costs. Above all: 1 (the four sparsest USABLE positions: row LU-03.5 as
   worded would report a false "singular": the author's F2; is the author's reading
   what HiGHS-like codes do, and does `nil` now mean exactly "no usable position"?),
   2 (an entry below the tolerance is no candidate even in a usable position: can this
   leave a usable position without any candidate, i.e. `nil` from a matrix that is not
   singular by the rule? the author says never: prove or refute with a matrix),
   3 (strict "below"), 5 (no default for `singularityTolerance` in `choosePivot`), 6 (the
   last tie cannot be seen with the present walk order), 9 (a NaN is never chosen and
   never hides a usable entry).
4. **The author's findings:** F1 (the search is not "O(active) per pivot": `columnMax`
   walks the position's list and reads each row; with choice 1 the scan may look into
   every active position): **measure it and write the bare failing test** (the owner's
   rule: a finding that "cannot be tested" gets its test attempt): a count of entries
   visited by a scratch counter that you remove again, or a ratio of times, best of
   three, robust to a loaded machine, on a family where the cost shows (many active
   positions of the same small count; a position list with long rows); grade it by what
   it means for a factorization of m pivots (LU-20 will add count buckets). F3: the
   comment "A usable position always has a candidate" holds only for a threshold of at
   most 1: a wording finding with its test if you confirm it.
5. **The rows:** each row's "done when" met as worded? (`sparsestPositions(limit:)` "in
   one scan"; `noUsablePositionGivesNil`; "the choice does not depend on insertion
   order".) Kit `LU-03.2` was made on a red tree by the author's error; the step's kit
   is `LU-03.2b`: nothing for you to do but to know why two kits exist.
6. **What LU-04 inherits:** from LU-02's review: `runSingletons()` does not seed the
   queues (a caller that forgets `seedSingletonQueues()` takes no singleton); from this
   group: `choosePivot` is not mutating and reads the counts LU-02 keeps: after an
   elimination with fill and drops (LU-04.3, LU-04.4), which invariants must LU-04
   restore so that `choosePivot` stays right (counts, `positionRows` holding every
   active entry, no duplicate of a row in a position's list)? List them: they go into
   LU-04's brief.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user once the
later groups call this code: a pivot that violates the threshold (growth), a zero or
NaN pivot chosen, or `nil` on a matrix the rule calls nonsingular (a false "singular"
that sends the simplex to a repair) is high; a choice that depends on the order of
entries is medium (determinism across platforms is promised); a cost that is not what
§5.2 says is medium unless you show it is large on LP-like bases; a false sentence in a
doc comment or a row not met as worded is medium; the rest low.

Mutants: name the one-line changes the group's tests let pass and run those you can (the
threshold compared with `>`; `columnMax` over all rows instead of the active ones; the
Markowitz count without the −1s; the tie by smaller magnitude; `limit` 3 instead of 4;
the floor dropped from the scan; the floor dropped from the candidates; lower row
replaced by higher row).

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPNumericsTests/ReviewLU03Tests.swift` with two suites:
   `ReviewLU03FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewLU03ConfirmationTests` (a green test for each thing you checked and found sound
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

- The suite `SparseLUTests` has 48 tests; the Numerics target has two tests red on
  purpose besides yours if `ReviewLU02Tests.swift` is in the tree (it is: three finding
  tests of LU-02's review: cost of row singletons, a row's wording, the unseeded run)
  and LU-01's `rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros`.
- Step 1 took 8 min 29 s on the wall (the author: about 40 s outside builds and runs).
- Your test file is `tree/Tests/ZTronLPNumericsTests/ReviewLU03Tests.swift` (suites
  `ReviewLU03FindingTests`, red, one test per finding, and `ReviewLU03ConfirmationTests`,
  green).
