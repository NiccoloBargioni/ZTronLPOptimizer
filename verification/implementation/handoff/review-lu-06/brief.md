# Brief: code review of group LU-06 (singular bases in the sparse LU factorization), the whole group

You are the reviewer the specification names for this group (row LU-06.5: "Opus 5.5 ·
high, the whole group"). **State your exact model id in the first line of your final
message.** You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it moves on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`, download nothing, and do not call `lean`, `lake` or `elan`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 5 (the whole group), cloned from
  a warm debug build. Read and build only here
  (`cd REVIEW/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`: 109 tests,
  green). The machine is shared: one build at a time. To run a mutant you may edit a file
  under `REVIEW/tree/Sources` and must put it back byte for byte (originals in
  `REVIEW/scratch/`, `cmp` at the end; say so in the report).
- `REVIEW/group.diff`: the diff of the group (the source `SparseLU.swift`, the tests, the
  authors' finding file). `REVIEW/kits/LU-06.1`, `LU-06.2`, `LU-06.3`, `LU-06.4b` (the step
  4 kit), `LU-06.5`: the files as each step left them; `REVIEW/kits/base/`: before.
- `REVIEW/spec.md`: the rows of LU-04 to LU-08 and design §5.2 to §5.8.
- `REVIEW/authors/`: the brief (`brief-lu06.md`, with three sections added at its end as
  the steps went), the authors' report (`report-lu06.md`: steps 1, 2 and 4 by one model,
  3 and 5 by another; open choices; findings H1 to H4 and I1 to I3; the two tables of
  step 4), the review of step LU-05.1 (`review-lu05-step1.md`) and of group LU-04
  (`review-lu04-group.md`).
- `REVIEW/tree/verification/lean/SparseLUSolves.lean`: S6 (a singular basis leaves as many
  active rows as positions without a pivot; a replaced position with the logical of an
  active row keeps the pivots taken and adds one), S8 (where the claims stop: (b) a
  tolerance relative to the largest entry refuses the −1 of a logical, (c) the repair
  needs the pairing with an ACTIVE row).
- The Numerics target is red on purpose in 14 tests: LU-01's wording test, LU-02's three,
  LU-03's three, and seven in `SparseLUFindingTests` (F1 to F3 of LU-04, G1 and G2 of
  LU-05, H1 and I1 of this group).

## What the group built

`Workspace.unpivoted()` (positions without a pivot and rows still active, each ascending,
paired by rank) and the initializer's throw `.singular(positions:rows:)` with those lists
(step 2 changed the LU-05.1 test that expected the empty placeholder: seven places,
`REVIEW/authors/…` names the diff); three test steps: the repair by the logicals of the
reported rows (3), the two other singular cases of the dense path's tests with the table
of false "singular" under column scaling (4), no false alarm on 60 healthy bases (5).

## Judge, in this order

1. **The report is what LU-08's engine needs to repair.** `SimplexEngine.repairBasis`
   (`Sources/ZTronLPSimplex/SimplexEngine.swift`, about line 601: read it) consumes the
   dense path's report today. For the sparse report on singular bases of your own (seeded;
   not the authors' cases: LP-like bases with repeated columns, dependent columns, a zero
   column, a zero row among structurals, rank m − k for k up to 5, with logicals already
   in the basis): (a) every reported position has no pivot and every reported row is
   active, the lists have equal length, ascending, no index twice; (b) replacing each
   reported position by the logical of its paired row gives a basis that factors in ONE
   round, or say how often a second round is needed (the review of group LU-04 saw 625 of
   626: find such a case or say you did not) and that a round always makes progress;
   (c) **a reported row whose logical is ALREADY basic** (S8 (c); H3 and I2 of the
   authors: `repairBasis` then takes "any nonbasic logical"): can `unpivoted()` report a
   row whose logical sits at another basis position? If the logical of row r is basic at
   position q, then q's column is −e_r: is row r then always pivoted (so never
   reported) unless position q itself is the one without a pivot? Decide it by argument
   and by a test on your family; G2's case (diag(1e12, −1): reported [1]/[1], the logical
   already there) is the known exception by the floor: say whether there are others.
2. **The pairing by rank.** The row says "paired in order". Is any pairing as good (the
   authors say every pairing repaired every case they ran, and that "several positions"
   rests on S6 (b) applied once per position, on paper)? Find a basis where pairing by
   rank repairs and another pairing does not, or the other way round, or say that on
   your family (how many cases) every pairing repairs. Does the order of the report
   depend on the order of entries inside a column or a row list (F3 of LU-04: which rows
   are left can)? Determinism: the same basis twice, and with shuffled entry order.
3. **Step 2's change of the LU-05.1 test**: seven changed places: does each still assert
   at least what it asserted (a throw of the exact error), now with the lists? Was any
   assertion weakened? The test's name still says "…ThrowsAnEmptySingularWhenShort": a
   false name is a finding (medium, wording) unless the doc comment above it is enough for
   you: say.
4. **Step 4's two tables** (pinned as strings in two tests): recompute three rows of your
   choice with code of your own (one at 1e+12, one at 1e−12, one of the added rows):
   the same numbers? The claim "the two paths never disagree on this family (largest
   entry = largest pivot there)": true as measured? The columns "structural columns
   lost" and "fell back to all-logical" come from a COPY of the engine's repair loop
   inside the test: is the copy faithful to `repairBasis` (read both)? If not, the two
   columns are a finding about the test.
5. **Findings H1 and I1 are about the DENSE path, today's default factorization:** H1
   (`DenseLUBasis` reports positions [9, 11] for a basis one short of full rank; position
   11 is a healthy column) and I1 (`DenseLUBasis` refuses diag(1e12, −1) and every basis
   with one column times 1e±12). Confirm each by running it; for H1 say what the engine's
   repair then does (a healthy structural column thrown out: one line); grade them as the
   authors did or say why not. Do not write their tests a second time.
6. **No false alarm (step 5)**: the row's 60 bases are far from the floor. Add what the
   row does not ask: 200 well-conditioned LP-like bases of your own with logicals (entries
   0.01 to 100, condition below 1e6 by your own estimate): none throws? If one throws,
   that is a finding (high: a false "singular" on a healthy basis inside ordinary
   magnitudes).
7. **Mutants** of `unpivoted()` and of the throw (rows for positions, an off-by-one in a
   list, the lists unsorted, an inactive row reported, the pairing reversed, the throw
   with the lists of BEFORE the last singleton pass): which does the suite let pass? Kill
   the survivors with tests.

## Grades

`SparseLU` is called by no engine yet (LU-08 wires it in). Grade by what can happen once it
is: a report that names a pivoted position or row, lists of unequal length, a repair that
does not end, or a false "singular" on a healthy basis of ordinary magnitudes is high; a
report that depends on entry order where determinism is promised is medium; a table in a
test that does not match what it claims to copy, a weakened older assertion, a false name
or sentence, a row not met as worded is medium; the rest low. Findings already red in
`SparseLUFindingTests` or in the reviews named above are not reported again.

## What you hand back

1. **Tests, in the frozen tree** (copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPNumericsTests/ReviewLU06Tests.swift` with two suites:
   `ReviewLU06FindingTests` (one bare failing test per NEW finding, red on the tree as it
   is, with a comment that says what fails and by how much) and
   `ReviewLU06ConfirmationTests` (a green test for each thing you checked and found sound
   that no existing test pins, and one that kills each surviving mutant). Run both; keep
   the output in `REVIEW/review.log`. Under a minute in debug in all.
2. **`REVIEW/report.md`** (writing this file is part of the task): findings first, the most
   serious first, each with a grade, the file and line, the numbers, how you know (ran it
   / read it), the smallest repair you would make, and the name of its test; then points
   1 to 7; then what LU-07 and LU-08 inherit (a list for their briefs: what the engine's
   repair must do with a sparse report that it does not do with a dense one); then the
   mutants; then plainly what you did not check.
3. **Final message: at most 35 lines**: model id; one line per finding (grade, where, what,
   its test); one line per point; the counts of your test file; what you did not check.
