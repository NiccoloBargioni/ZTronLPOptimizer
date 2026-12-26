# Brief: code review of group PRB-02 (the clique table), the whole group

You are the reviewer the specification names for this group (row PRB-02.6: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/prb02/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 6, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPCoreTests.CliqueTableTests`. Read and build
  here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you must put every
  source file back byte for byte (keep the originals in `REVIEW/scratch/` and `cmp` at the
  end; say in the report that you did). Run one build at a time; another agent may be
  building a different copy on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 6).
- `REVIEW/spec.md`: the group's rows with its Note, and design §7.9.
- `REVIEW/authors/`: the author's brief (`brief-02.md`, with what the Lean proofs settle
  and the session's readings 1 to 5) and report (`report-02.md`: its sections "Open
  choices" (9 of them), "Finding", "Not checked"), the brief of the test-only step 6, and
  `prb01-report.md` (the group before: probing, whose edges the table takes).
- `REVIEW/lean/`: `CliqueTable.lean` (compiled, the group's proofs) and its `REPORT.md`;
  the older proofs are in `REVIEW/tree/verification/lean/`.
- `REVIEW/logs/`: the red and green run of each step.
- HiGHS v1.16.1's source: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`
  (`highs/mip/HighsCliqueTable.cpp` for how it stores, merges and queries cliques);
  `/opt/homebrew/bin/highs` runs a model.

## What was built

`public struct CliqueTable: Sendable` (Core): sorted cliques of `Literal`s, each with an
origin (`.row`, `.probing`, `.merged`); `add`, `cliquesOf(_:)`, `adjacent(_:_:)`;
`addRows(of:)` (a row of entries exactly +1 and −1 over binary columns that passes the
count test is a clique after complementing, on either side); `add(edges:)` and
`mergeEdges()` (two-literal cliques grown by literals adjacent to all members, at most
`cliqueMergeLimit` = 32 tried, contained cliques removed); `Presolve.cliqueTable`, built at
the end of a `.reduceMILP` run from the reduced problem's rows and the probing edges in
reduced column indices, `nil` in the other modes; and a test by enumeration (another agent).

## Judge first

1. **Soundness of every stored clique and of `adjacent`**, by enumeration on models of
   your own beyond the group's (mixed models with continuous columns beside the binaries,
   integer columns in [0, 3], equality rows, rows with a coefficient that is not ±1, a side
   within a rounding of the count, an infeasible model; a few thousand seeds; all rule sets
   that a `.reduceMILP` run can have, with and without `.probing`): no feasible point of
   the REDUCED problem has two adjacent literals at 1; every stored clique sums to at most
   1 at every feasible point; every literal of the table is on a column that is binary in
   the reduced problem. A model that fails is worth more than an argument.
2. **Index spaces**: the probing edges are in the given problem's column indices, the
   table in reduced ones. A column removed between probing and the end, a column fixed by
   the pass after probing, a column that is no longer binary: is each edge on it dropped?
   Is there a path by which an original index is read as a reduced one (or the reverse)?
3. **The author's open choices** (`report-02.md`, 1 to 9): each in a line, sound or not,
   and what the other reading costs. Above all 2 (a clique with x and x̄ is stored when a
   caller adds it), 3 (the count test as an exact comparison of doubles), 4 (what counts
   as "tried" in the merge), 6 (`mergeEdges` removes contained cliques of every origin:
   does a clique cut separator that skips cliques "contained in a clique of origin
   `.row`" still see the row's origin after a merge?), 7 (the empty table for an
   infeasible run).
4. **The merge**: is its result independent of the order in which edges and rows were
   added (the author tested the order of edges only)? Does removing contained cliques ever
   lose an adjacency (`CliqueTable.lean` C4: only a clique contained in a DIFFERENT one
   may go)? Is a second call a no-op? Can a clique grow by a literal whose column it
   already holds?
5. **Cost**: the author's own finding (quadratic in the cliques that share their lowest
   literal: `CliqueTableFindingTests`, known, do not report again). Is there another path
   that is quadratic or worse on a shape a real model has (a set-partitioning model with
   thousands of rows; a dense implication graph from probing), and does anything of the
   table's building run after the last `stop` question of `Presolve.run`?
6. **Unchanged elsewhere**: a presolve run in a mode other than `.reduceMILP` has
   `cliqueTable == nil` and is otherwise unchanged; a `.reduceMILP` run is unchanged in
   everything but the new property (read the diff; the author's hash test covers 320
   models).

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: critical is
a wrong answer in a default path (nothing reads the table yet: the clique cuts of CUT-23
will, and they are off by default); an unsound clique or adjacency (a pair called adjacent
that a feasible point has both at 1) is high, since a cut built on it cuts off a feasible
point; an answer lost (crash, hang, a stopped process) is high; a false sentence in a doc
comment or a row not met as worded is medium; the rest low.

1. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: the ≥ side's test with the wrong count;
   complementing the wrong sign; `adjacent(a, a)` true; a duplicate literal kept twice;
   the merge adding a literal adjacent to all but one member; an edge on a removed column
   kept with a stale index; the containment removal dropping the last copy).
2. **The doc comments and the rows**: a sentence that is false after the group; a row's
   "done when" that the tests do not meet as worded.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewPRB02Tests.swift` with two suites:
   `ReviewPRB02FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewPRB02ConfirmationTests` (a green test for each thing you checked and found sound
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

- Step 6's result (Sonnet 5.5 · high): `theTableIsSoundByEnumeration`, 200 models in
  release (6 to 10 binary columns, rows of +1/−1 only), 27 infeasible, tables not empty on
  156, a probing or merged clique on 107; 751 cliques (433 row, 250 probing, 68 merged),
  2044 adjacent pairs against 76,788 points, 675 packing pairs: 0 failed. It was never
  seen catching a wrong table (its red run asked that no adjacent pair exists): a mutant
  of the table that it lets pass is worth a line.
- Failing on purpose in the tree, known, not to be reported again:
  `CliqueTableFindingTests` (1, the author's timing finding), `ProbingFindingTests` (1),
  `ReviewPRB01FindingTests` (3, doc comments of the group before), and the finding suites
  of earlier groups (`Review…FindingTests`, `…FindingTests`).
- The group after this one (CUT-23, clique cuts, being built now in another copy) reads
  `Presolve.cliqueTable` under the search's `presolve: .reduce`, and otherwise builds a
  table itself with `addRows(of:)` on the problem the cut loop runs on. Its separator
  takes every literal of the table's cliques as a possible seed, asks `adjacent`, and
  skips a clique "contained in a clique of origin `.row`". Anything in the table's
  behaviour that would make such a cut invalid is the finding to look for first.
- Your test file is `tree/Tests/ZTronLPCoreTests/ReviewPRB02Tests.swift` (suites
  `ReviewPRB02FindingTests`, red, one test per finding, and `ReviewPRB02ConfirmationTests`,
  green). A finding about a sentence gets a test that reads the source file and fails
  while the sentence stands.
