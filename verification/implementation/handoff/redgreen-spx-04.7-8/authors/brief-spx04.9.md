# Brief: step SPX-04.9 (test only): the two conclusions against each other, and what moved

You write one test-only step of a Swift 6 LP/MILP solver package in a scratch copy. The
row names "Fable 5.2 · high". **State your exact model id in the first line of your final
message.**

## Read first (the repository `/Users/admin/Documents/ZTronLPOptimizer` is read only)

`HH` = `/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff`.

1. `SPECIFICATION-v0.2.md`: the rows SPX-04.5 to SPX-04.9 under "##### SPX-04" (row 9 is
   yours), design §5.11, §13.17 item 55 (g) to (j).
2. `HH/redgreen-spx-04.7-8/authors/report-spx04.7-8.md` (the author of steps 7 and 8: what
   the switch does in the dual and the primal loop; **its finding: with the new default
   the dual method answers `infeasible` on `0.7·z ≥ 7e8, z ≤ 1e9` and both methods on
   `0.7·z ≥ 7e11, z ≤ 1e12`, where the old conclusion and HiGHS say optimal**; the 8
   names of the simplex target and the 16 of the branch-and-bound target that move with
   the default, in `HH/redgreen-spx-04.7-8/logs/`; its open choices; "Not checked").
3. `HH/heu-run-2026-12-20/kit/notes-SPX-04.7-open.md`, `notes-SPX-04.6.md`, `COMMON.md`
   (the lane's rules), and `HH/heu-run-2026-12-20/HANDOFF.md`, paragraph "THIRD PAUSE",
   item 1 (what step 9 was asked to do: restate
   `NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` with the
   switch, which also prints the table of item 55 (j) for before and after; netlib in
   release).

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg`: the repository's
  `Sources` and `Tests` as of now with the kit `SPX-04.8-findings` over them (steps 7 and
  8 and the author's red finding file). `S/base` is the repository's state without the
  steps: the kit script compares with it; do not touch it. The debug build is older than
  the sources: the first build is long. The machine is shared (other builds, an iOS
  Simulator of the owner's): one build at a time; a slow build is noted with its
  seconds.
- **Write only under `PKG/Tests`, `S/logs` and `S/authors`** (scratch probes in
  `S/authors/scratch9/`). **No source file changes: the step is tests.** Never write into
  the repository. No git command that changes anything. No downloads. Do not call
  `lean`, `lake` or `elan`. No sub-agent, no review, no mutation run, no background job
  left, nothing in `/tmp`.
- Do not bend a test to pass. A test of another group is not edited, with the
  exceptions the row and this brief name (pins of counts and of last bits that were
  recorded under the old conclusion and move only because the default changed: each is
  either given `.afterRefactoring` explicitly, so that it stays the record it was, or
  re-recorded under the new default; say which for each and why; prefer giving the old
  conclusion explicitly where the test is not about the default).

## The row

"**Test of the two conclusions against each other and of what moved.** Done when
`theTwoConclusionsGiveTheSameAnswer`: 40 random LPs, the 30 nodes of step 3 and the
plunge of step 5, both methods: same status, objective to 1e-9; on netlib, all 13
instances in release (debug: the three smallest): same status, objective to 1e-9
relative, the factorizations of both listed.
`aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations` passes and leaves the
findings suite. `ZTronLPSimplexTests` and `ZTronLPBranchAndBoundTests` run before and
after the three steps: every regular test that changes is listed with its cause."

## What to do

1. **Before and after.** "Before" is the repository as it stands (`S/base`): the names
   that fail there. The author of steps 7 and 8 ran both targets after step 8 under both
   defaults (`S/logs/bb-names-after-8.txt`, `bb-names-old-default-after-8.txt`,
   `bb-names-moved-with-the-default.txt`, and the simplex ones in
   `HH/redgreen-spx-04.7-8/logs/`), but the repository has moved since (a presolve rule
   joined the default; review files were added): run `--filter ZTronLPSimplexTests` and
   `--filter ZTronLPBranchAndBoundTests` in PKG now (logs `S/logs/simplex-after-8b.log`,
   `bb-after-8b.log`; names with
   `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`). For
   "before" on today's repository you have no built copy: take the failing names from
   the same two runs with the default switched to `.afterRefactoring` by ONE scratch
   edit of the default's line in `Simplex.swift` that you put back byte for byte (`cmp`
   against the kit's file; the author before you did the same: its report says where
   the line is), logs `-old-default-8b`. The names that differ between the two are what
   moved with the default: list each with its cause (a count of factorizations, a last
   bit of an objective, an iteration count, a status), in `S/authors/report-spx04.9.md`.
   A STATUS or an objective beyond 1e-9 that differs is a finding, not a record: a bare
   red test in `Tests/ZTronLPSimplexTests/KeptFactorsFindingTests.swift` (the author's
   file; append) unless one is there for the same cause.
2. **`theTwoConclusionsGiveTheSameAnswer`** (in `HotStartTests+KeptFactors.swift`, suite
   `HotStartTests`): as the row says, `.onKeptFactors` against `.afterRefactoring`, both
   methods (`.dual`, `.primal`): 40 random LPs (seeded; the family the suite already
   uses), the 30 nodes of step 3, the plunge of step 5; same status, objective to 1e-9
   (say absolute or relative as the suite does); on netlib the three smallest in debug
   and all 13 in release, objective to 1e-9 relative, **and the factorization counts of
   both conclusions printed per instance** (a table in the test's output: instance,
   method, status, objective, factorizations old/new, iterations old/new). If an instance
   differs in status or objective beyond the tolerance: do not bend: keep the row's test
   as worded, red, and report the instance and both answers (it is then the owner's
   decision, like the author's finding). **Run the release part once**:
   `swift test -c release --filter ZTronLPSimplexTests.HotStartTests` (log
   `S/logs/SPX-04.9-release.log`; a release build takes long on this machine: outside
   the clock) and copy the table into the report.
3. **`aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`** "passes and leaves
   the findings suite": the author's report says the row's sentence cannot hold as
   written (3 and 5 factorizations against 1 and 2). Measure it under the new default;
   if it passes, move it from its findings suite into `HotStartTests` (say from which
   file); if it does not, leave it where it is, red, and report the counts under both
   conclusions and what the sentence would have to say: the session amends the row.
4. **`NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization`**:
   restate with the switch (under `.afterRefactoring` it holds as recorded; under the
   default a hot node LP that pivots and concludes builds none unless the interval or
   the fill rule asks): both halves in the test, and the table of item 55 (j) printed
   for before and after.
5. **The moved pins of step 1's list** (8 simplex names, 16 branch-and-bound names when
   the author measured; today's list is yours): for each, the smallest edit that keeps
   the test a true record (see "the rules"); list old and new values. Do not touch a
   finding suite of another group; a finding test that turned GREEN by the default is
   named, not edited.
6. **The author's finding at 1e9 and 1e12** stays red in `KeptFactorsFindingTests.swift`,
   and its two older pins (`theAnswersOnTheModelsRunOnHiGHS(.dual)`,
   `everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`) stay red for the
   same cause: do not edit them; count how many of YOUR 40 LPs, nodes, plunge children
   and netlib instances show the same thing (expected: none; if any does, that is the
   number the owner needs).
7. See red first: `theTwoConclusionsGiveTheSameAnswer` against a deliberately wrong
   expectation of yours in a scratch edit (for instance the factorization counts
   required equal), output kept as `S/logs/SPX-04.9-red.log`, restored; then green:
   `cd PKG && swift test --filter ZTronLPSimplexTests.HotStartTests > S/logs/SPX-04.9-green.log 2>&1`.
   Then the whole `ZTronLPSimplexTests` and `ZTronLPBranchAndBoundTests` once more
   (`-after-9`) and the names against step 1's: only what you listed has moved.
   Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your
   files.
8. The kit: `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh
   /private/tmp/claude-501/s/642156962994/scratchpad/spx47
   /private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg SPX-04.9` (on a green tree
   apart from the finding suites; not chained after a test run with `;`).

Clock: the package is 5 minutes and 8 a hard stop for WRITING the row's test (item 2,
debug part); the long runs (both targets, the release build, the moved pins) are outside
it: say the minutes of each. At 60 minutes in all, stop and report where it stands.

**Your final message: at most 40 lines**: model id; the row's test (counts, the largest
objective difference seen, the factorization table's totals old against new); the plunge
test (passes or not, the counts); every name that moved with the default and what it
got; findings; what you did not check. Everything longer in
`S/authors/report-spx04.9.md`.
