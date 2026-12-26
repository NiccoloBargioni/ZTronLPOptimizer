# Brief: code review of group CUT-23 (clique cuts), the whole group

You are the reviewer the specification names for this group (row CUT-23.6: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/cut23/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 6, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPBranchAndBoundTests.CliqueCutTests`. Read
  and build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you must
  put every source file back byte for byte (keep the originals in `REVIEW/scratch/` and
  `cmp` at the end; say in the report that you did). Run one build at a time; other agents
  build different copies on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 6).
- `REVIEW/spec.md`: the group's rows with its Note, design §6.11, and §6.7 (the cleaning
  of cuts).
- `REVIEW/authors/`: the author's brief (`brief-23.md`, with what the Lean proofs settle)
  and report (`report-23.md`: its sections "Open choices" (10), "Findings", "What I saw of
  the presolve's table", "What I did not check"), the brief of the test-only step 6, and
  the reports of the two groups before (`prb01-report.md`, `prb02-report.md`: probing and
  the clique table) with the review of the table (`prb02-review.md`).
- `REVIEW/lean/`: `CliqueCuts.lean` (compiled, the group's proofs) and its `REPORT.md`;
  the older proofs are in `REVIEW/tree/verification/lean/` (`CliqueTable.lean`).
- `REVIEW/logs/`: the red and green run of each step.
- HiGHS v1.16.1's source: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`
  (`highs/mip/HighsCliqueTable.cpp`, `separateCliques`, for how it separates);
  `/opt/homebrew/bin/highs` runs a model.

## What was built

`CutFamily.clique`, `Cuts.clique` (false by default, off in `.none`); `enum CliqueCuts`:
`orderedLiterals(table:x:)` (the literals of the table's cliques with value above 0.05, by
decreasing value), `growClique(from:among:table:)` (greedy by adjacency), `cliqueCut(_:)`
(plain +1, complemented −1, `≤ 1 − number complemented`), `cliqueCuts(lp:x:table:limit:)`
(each ordered literal a seed; a clique seen before or contained in a clique of origin
`.row` is skipped; kept when violated by more than 1e-6); in the loop a fourth family:
`separate(… cliques:)`, `runCutLoop(… gate:, cliques:)` with the given table or one built
once from the rows of the problem handed in; the search passes `pre.cliqueTable` when
`cuts.clique`; the runner accepts the name `clique`; and a test by enumeration (another
agent). **The family is off by default: a search without it must be what it was, to the
bit.**

## Judge first

1. **A cut that cuts off a feasible point** (high: the family is not the default; it
   would be critical if a default path could reach it: say whether one can). On models of
   your own beyond the group's (a few thousand seeded: set packing, set partitioning,
   mixed with continuous columns and general integers beside the binaries, rows with
   complemented literals `x − y ≤ 0`, covers, equalities; under `presolve: .boundsOnly`
   and `.reduce`; with the other families on as well; with a handmade table that holds
   probing and merged cliques, and one with a clique that holds x and x̄): every clique
   cut the separator returns holds at every point of `IntegerEnumeration.feasiblePoints`,
   and the search with `clique` on ends `.optimal` at `IntegerEnumeration.optimum`. A
   model that fails is worth more than an argument.
2. **Which problem and which indices.** Under `.reduce` the table is the presolve's, in
   reduced indices, and the loop runs on the reduced problem: is there a path where a
   table in one index space meets an `x` or an `lp` in the other (the root loop, a loop
   at a node if there is one, after a restart, when the presolve solved or emptied the
   problem, when `pre.cliqueTable` is `nil` or empty)? The table built in the loop: from
   which problem exactly, and can cut rows already appended get into it?
3. **Columns that are no longer binary when the cut is made.** The table was built on
   bounds as they were; the search tightens bounds (a column fixed at a node, a bound
   moved by reduced-cost fixing or by the root's bound tightening). The author's choice 3
   reads a literal only on an integer column with bounds inside 0 to 1 at the time: is
   that enough for validity at every node of the tree, given that the pool's cuts are
   global? (`CliqueCuts.lean` K5: three literals on columns that are not binary break it.)
4. **The author's open choices** (`report-23.md`, 1 to 10): each in a line, sound or not,
   and what the other reading costs. Above all 1 and 2 (clique cuts go through
   `Cut.clean`, are not relaxed, and can be dropped by efficacy or length: does the
   cleaning ever CHANGE a clique cut's coefficients or side so that it is no longer the
   proved cut?), 6 ("built once" per `runCutLoop`), 9 (three existing tests edited: is
   each edit only what the rows change, or does one hide a regression?), 10 (the runner's
   manifest).
5. **Unchanged without the family:** read the diff for every line that runs when
   `options.clique` is false (the pool's rank order with a new family in it; the
   summary's dictionary; `separate`'s order of families; the runner's parsing of names),
   and run the group's fingerprint test plus one of your own on models with the other
   three families on.
6. **Cost and limits:** the author's own finding (a separating round costs the square of
   the literals and takes no gate: `CliqueCutFindingTests`, known, do not report again;
   but say whether the round's cost can make a time limit miss by more than the other
   families do, with a number); the table built in the loop (`addRows` on the loop's
   problem: PRB-02's known quadratic shapes): is it built when `clique` is off? under a
   deadline that has already passed?
7. **Determinism:** twenty runs with `deterministic: true` identical (step 6 tests it on
   small models): is there a dictionary or set iteration in the separator, the "seen
   before" test or the table that could order cuts differently from run to run?

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: critical is
a wrong answer in a default path; a wrong answer with the family on, or an answer lost
(crash, hang, a stopped process), is high; a limit not honoured, a false sentence in a doc
comment or a row not met as worded is medium; the rest low.

1. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: the order of literals ascending; the
   floor at 0.5; `growClique` adding a literal adjacent to all but one member; the
   complement test removed; the right-hand side without the count of complemented
   literals; the "seen before" test comparing unsorted lists; the row-clique skip
   inverted; the violation test with `≥`; `limit` ignored; the table built at every
   round; the reduced table used with original indices).
2. **The doc comments and the rows**: a sentence that is false after the group (the
   author names one: the comment of `separate(…gate:)`); a row's "done when" that the
   tests do not meet as worded.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPBranchAndBoundTests/ReviewCUT23Tests.swift` with two suites:
   `ReviewCUT23FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewCUT23ConfirmationTests` (a green test for each thing you checked and found sound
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

- Step 6's result (Sonnet 5.5 · high): `cliqueCutsAreValidByEnumeration`, 200 models in
  release (7 to 12 binaries: odd cycles with chords, K4 or K5 by pairwise rows, random
  rows), fractional root on 170, a clique cut applied in the loop on 168; 694 cuts against
  95,708 point checks, 400 optima, twenty identical runs on all 200: 0 failed. Its cuts
  are read from `CutLoop.runCutLoop` on the unpresolved root LP with `cliques: nil`; **the
  search's own cuts (presolved path, `pre.cliqueTable` under `.reduce`) are covered only
  by the optimum and the twenty runs**: that gap is yours (judge-first 1 and 2).
- Failing on purpose in the tree, known, not to be reported again:
  `CliqueCutFindingTests` (2: the separator's cost, the runner's manifest),
  `CliqueTableFindingTests`, `ReviewPRB02FindingTests`, `ProbingFindingTests`,
  `ReviewPRB01FindingTests`, `AutomaticPortfolioFindingTests` and
  `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds` (another group's),
  and the finding suites of earlier groups (`…FindingTests`). The wall-clock tests of
  Feasibility Jump come and go with the machine's load.
- The tree also holds another group built today (`Automatic` as a portfolio): not yours.
- Your test file is `tree/Tests/ZTronLPBranchAndBoundTests/ReviewCUT23Tests.swift` (suites
  `ReviewCUT23FindingTests`, red, one test per finding, and `ReviewCUT23ConfirmationTests`,
  green). A finding about a sentence gets a test that reads the source file and fails
  while the sentence stands.
