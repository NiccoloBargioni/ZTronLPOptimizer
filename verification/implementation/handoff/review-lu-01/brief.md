# Brief: code review of group LU-01 (the active matrix of a sparse LU factorization, from a basis), the whole group

You are the reviewer the specification names for this group (row LU-01.5: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu01/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 5, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`. Read and
  build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you must put
  every source file back byte for byte (keep the originals in `REVIEW/scratch/` and `cmp`
  at the end; say in the report that you did). Run one build at a time; other agents build
  different copies on the machine.
- `REVIEW/group.diff`: the group's whole diff (two new files, 346 lines).
- `REVIEW/spec.md`: the rows of LU-01, and of LU-02 to LU-04 (what will be built on this),
  and design §5.2.
- `REVIEW/authors/`: the author's brief and report (`report-lu01.md`: 9 open choices).
- `REVIEW/logs/`: the red and green run of each step.
- `REVIEW/tree/verification/lean/SparseLUElimination.lean`: the proofs the next groups
  rest on (E8 (d): a pivot of value 0 eliminates nothing, so a stored zero must never
  become a pivot).

## What was built

`Sources/ZTronLPNumerics/SparseLU.swift`: `struct SparseLU: Sendable` (stored `m`) and the
internal `SparseLU.Workspace`: `rows: [[Entry]]` (position, value), `positionRows`,
`rowCount`, `colCount`, `largest`, `init(m:)`, `init(basic:lp:)` (the columns `basic` of
[A −I]: a structural column's entries, a logical column n + i as the one entry −1 in
row i), `denseMatrix()`. Nothing uses it yet. This is a small group: the review is short
if the code is sound; do not pad.

## Judge first

1. **Is the workspace the basis matrix, entry for entry, for every basis a caller can
   hand in?** By comparison with `basisMatrix` (the tests' helper) on bases of your own:
   every mix of structural and logical columns, a column named twice, a matrix with
   stored zeros (of either sign), with duplicate entries in a CSC column if `SparseCSC`
   can hold them (read `SparseCSC`: does it promise sorted, unique row indices? if not,
   what do `rows`, the counts and `denseMatrix()` do with a repeated (row, position)?),
   an empty column, a 1 × 1, m = 0, a basis shorter or longer than m, an index out of
   range (what happens: a trap, a wrong matrix?).
2. **The open choices** (the author's 1 to 9): each in a line, sound or not, and what the
   other reading costs the groups that follow. Above all 4 (a stored zero is not an
   entry: against row 2's letter, with row 4's), 5 (`largest` with a NaN or an infinity
   in the matrix: what do LU-03's singularity test and LU-04 then see?), 9
   (`denseMatrix()` adds entries that share a position), and 8 (a precondition the rows
   do not name).
3. **Counts and order:** `rowCount[i] == rows[i].count`, `colCount[p] ==
   positionRows[p].count`, both ascending, for every basis; is any of it relied on
   without being stated (a comment that says "ascending" where nothing keeps it so after
   LU-02 removes entries is a sentence to flag for the next group, not a finding here)?
4. **Cost:** building is O(nonzeros of the basis + m); nothing allocates per entry beyond
   the row arrays' growth; nothing is quadratic (a basis of 20,000 logical columns and one
   of 2,000 dense-ish columns: time them in debug and say the numbers).
5. **Nothing existing changed:** only the two new files; the Numerics target's other
   tests pass as before; `@testable import` is used by this suite alone: does it change
   what a release build of the tests needs (`swift build -c release --build-tests` with
   `@testable` fails without `-enable-testing`: say whether the package's release test
   runs, which other groups rely on, still build; run it if it takes under ten minutes,
   else say what you read)?

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user. Nothing
calls this code yet, so a wrong matrix is high only if a caller of the next groups can
reach it with a healthy basis; a crash on a healthy basis is high; a release test build
that no longer compiles is high (it blocks other groups' checks); a false sentence in a
doc comment or a row not met as worded is medium; the rest low.

1. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: the logical entry +1; the logical entry
   in row p instead of row i; `positionRows` filled with p instead of i; `largest`
   without the magnitude; counts taken before the zero is left out; `denseMatrix()`
   transposed).
2. **The doc comments and the rows**: a sentence that is false; a row's "done when" that
   the tests do not meet as worded.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPNumericsTests/ReviewLU01Tests.swift` with two suites:
   `ReviewLU01FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewLU01ConfirmationTests` (a green test for each thing you checked and found sound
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

- The author's numbers: 13 tests in `SparseLUTests`, the Numerics target 104 passing
  before and 117 after, no failing name in it; no finding of its own.
- Your test file is `tree/Tests/ZTronLPNumericsTests/ReviewLU01Tests.swift` (suites
  `ReviewLU01FindingTests`, red, one test per finding, and `ReviewLU01ConfirmationTests`,
  green). It may use `@testable import ZTronLPNumerics` as the group's suite does, unless
  your finding is about that.
