# Brief: code review of group IO-02 (indicator constraints as big-M rows), the whole group

You are the reviewer the specification names for this group (row IO-02.7: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/io02/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 7, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPCoreTests.MPSIndicatorTests`. Read and
  build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you must put
  every source file back byte for byte (keep the originals in `REVIEW/scratch/` and `cmp`
  at the end; say in the report that you did). Run one build at a time; other agents build
  different copies on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against the final state).
- `REVIEW/spec.md`: the group's rows, and design §9.3.
- `REVIEW/authors/`: the author's brief (`brief-io02.md`, with what the Lean proofs
  settle) and report (`report-io02.md`: its "Open choices" (11), the steps with two
  repair kits 6b and 7b, the corpus run, "Not checked").
- `REVIEW/lean/`: `IndicatorRows.lean` (compiled, the group's proofs) and its `REPORT.md`;
  the older proofs are in `REVIEW/tree/verification/lean/`.
- `REVIEW/logs/`: the red and green run of each step, the corpus run.
- HiGHS does not read the section `INDICATORS` (its MPS reader refuses it), so it is no
  reference for the reading; `/opt/homebrew/bin/highs` can still solve a model you write
  out with the rewritten rows, as a check of an optimum.

## What was built

The MPS reader (`Sources/ZTronLPCore/IO/MPSFormat.swift`) parses the section `INDICATORS`
(lines `IF row column value`), validates each indicator when the whole file is read (the
row exists, is not of type N, carries one indicator; the column is an integer column
whose bounds are each 0 or 1), and rewrites the row with a big M taken from the row's
activity bounds over the box of its other columns (`Sources/ZTronLPCore/IO/IndicatorRows.swift`:
`bigM`, `rewrittenAtMost`, `rewrittenAtLeast`, `rows`): a `≤` row with value 1 becomes
`aᵀx + M·z ≤ b + M`, with value 0 `aᵀx − M·z ≤ b`; a `≥` row the mirror; an equality or a
ranged row its `≤` half in place and a new row `<name>_ge`. A row whose needed activity
bound is infinite is refused as unsupported, naming the row. **A file without the section
must read exactly as before.**

## Judge first

1. **A rewritten row that cuts off a point the indicator allows, or lets through a point
   it forbids** (high: a model that is read wrongly is solved wrongly by every engine;
   say whether any default path reads such a file: the facade's `MPSFormat.parse` is the
   default reader). By exact arithmetic on models of your own (a few thousand seeded
   indicator rows: every row type, both values, coefficients and bounds that do not sum
   exactly in doubles (0.1, 1/3, 1e15 beside 1, negative, mixed signs), the binary in its
   own row with either sign, a fixed binary, a column with coefficient 0, an integer
   column beside continuous ones, equal lower and upper bounds, a bound of 0 width): for
   every vertex of the box and for z in {0, 1}, compare the rewritten row(s), evaluated
   in exact rational arithmetic from the doubles the reader stored, with "z ≠ value or
   the row holds" in exact arithmetic from the doubles of the file. The allowed
   difference is one-sided: the rewritten row may let through a point that misses the
   row by rounding (say by how much at most), and must never cut off a point the
   indicator allows. A model that fails is worth more than an argument.
2. **The rounding** (the author's open choices 2 and 3; `IndicatorRows.lean` I6: an M
   below the exact one cuts off a box vertex): is the M the code computes never below the
   exact one, for every way `RowActivity` can sum (its compensated sums, its
   "above"/"below" variants, a contribution it counts as infinite, a term that
   underflows, a sum that overflows to infinity)? Is `fl(b + M)` with the coefficient
   rounded the other way always on the safe side, for both row types and both values,
   also where b and M have opposite signs or differ by 2^53?
3. **The binary in its own row** (`IndicatorRows.lean` I8, refuted as the rows word it):
   the author built the proved M. Check all four cases (`≤`/`≥` × value 0/1) with the
   binary's own coefficient of either sign, and the case of a binary fixed by BOUNDS
   (repair kit 6b: `x − z ≤ 4` with z fixed at 1 needs 6, not 5).
4. **Fixed binaries are accepted against row IO-02.2's letter** (open choice 1: 9 of the
   39 corpus files need it). Sound? What does the rewrite do for an indicator whose
   binary is fixed at the value that switches it off (the row is never enforced: is it
   left as a row that holds on the whole box, or dropped?) and at the value that
   switches it on (the row is the row)?
5. **The other open choices** (4 to 11): each in a line, sound or not, and what the other
   reading costs. Above all 5 (a ranged row read as an equality's two halves), 6 (a
   name that collides gets `_` appended: can two indicator rows then get the same new
   name, or a new name equal to a column's?), 8 (rows of type N), 10 (a contribution
   above 1e15 counts as infinite), 11 (an existing test changed in step 1).
6. **Unchanged without the section:** read the diff for every line that runs on a file
   without `INDICATORS`; run the group's fingerprint test and one of your own over every
   `.mps` the tree's tests hold. And **the appended rows**: after an append, is every
   table the parser fills by row index still right (RHS, RANGES, negative RHS on N rows,
   row names for errors, the writer writing the problem back)?
7. **Errors:** every malformed line and every invalid indicator gives an error that names
   the line or the row and never a crash (a fuzz of a few thousand mutated sections:
   missing fields, extra fields, unknown row or column, a huge value, a NaN, an empty
   name, the section twice, the section before ROWS, before COLUMNS, after ENDATA).

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: a file
read into a problem that is not the file's problem (a point cut off, a constraint lost)
is high, and critical if it happens on a file without the section; a crash or a hang on
a file is high; a healthy file refused, a false sentence in a doc comment or a row not
met as worded is medium; the rest low.

1. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: `maxActivity − b` without the max with 0;
   the `≥` row with the `≤` row's sign; value 0 with value 1's right-hand side; the
   equality's two halves with one M; the binary's own coefficient ignored; the rounding
   downward; validation skipped for the bounds; the new row appended without its name).
2. **The doc comments and the rows**: a sentence that is false after the group (the
   author names `README.md` lines 236 and 566: check that they are in the tree and write
   their source-reading tests); a row's "done when" that the tests do not meet as worded
   (row IO-02.2's letter on bounds [0, 1] is one: known, open choice 1).

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewIO02Tests.swift` with two suites:
   `ReviewIO02FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewIO02ConfirmationTests` (a green test for each thing you checked and found sound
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

- The group has nine kits: the seven steps and two repairs by the author before the
  review (6b: fixed binaries accepted, `binaryBounds` handed to `RowActivity`; 7b: a side
  `b − M = 0` no longer comes out as −0). The tree is the state after 7b.
- The author's corpus run (39 files of MIPLIB 2017 with the section, 682,631 indicators):
  39 read, none unsupported; on the 25 files under 11 MB the read problem was compared
  with an exact rational rewrite by the author's script: 145,563 indicators, 0
  differences. The corpus is not in your folder: you work on models you write.
- Failing on purpose in the tree, known, not to be reported again: the finding suites of
  earlier groups (`…FindingTests`), 79 names in the Core target.
- Your test file is `tree/Tests/ZTronLPCoreTests/ReviewIO02Tests.swift` (suites
  `ReviewIO02FindingTests`, red, one test per finding, and `ReviewIO02ConfirmationTests`,
  green). A finding about a sentence gets a test that reads the source file and fails
  while the sentence stands.
