# Brief: give UNB-01's review tests their models back (test only; owed since PRE-23)

You edit two test files of a Swift 6 LP/MILP solver package (tests in Swift Testing) in a
scratch copy. **State your exact model id in the first line of your final message.**

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (a copy of the
  owner's checkout as it stands; its debug build is older than its sources: the first
  build is long, and the machine is shared with other builds and an iOS Simulator: be
  patient, one build at a time, note slow builds).
- **Write only** in `PKG/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01GroupTests.swift` and
  `PKG/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step3Tests.swift`, in `S/logs` and
  `S/authors` (scratch probes in `S/authors/scratch-unb01/`). **No source file changes.**
  Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No git
  command that changes anything, no download, no sub-agent, no background job, nothing in
  `/tmp`. Do not call `lean`, `lake` or `elan`.

## What happened

Group UNB-01 (the search behind an unbounded root relaxation) was reviewed, and the
reviews left test files with finding tests (red on purpose: four HIGH findings of the
default search) and confirmation tests (green). Then group PRE-23 put the presolve rule
M3 (`.integerRows`: a row whose coefficients are all g times an integer has its bounds
rounded to multiples of g; crossed bounds mean `.infeasible`) into the default rule set.
M3 decides several of those tests' models at the root (`2x − 2y = 1` has no integer
point: `.infeasible` by presolve), so 14 more issues appeared in the two files and one
finding test turned green **without its defect being repaired**. Every new answer is
right; the tests lost their models. The table is in `S/authors/review-pre-23.md`, section
"UNB-01 review suites", with what to do per test; the findings themselves are in
`S/authors/review-unb-01-group.md` (the group review's report) and §13.17 item 69 of
`/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md`.

## What to do (the owner's rule: a finding keeps a red test that fails for the finding's
reason; a confirmation is green; a test is not bent to pass)

Run first, before any edit: `cd PKG && swift test --filter
ZTronLPBranchAndBoundTests.ReviewUNB01 > S/logs/unb01-before.log 2>&1`, and list per
suite the failing test names and issue counts (expected: 29 issues in all; group finding
suite 3 red, group confirmation and step-3 confirmation with new failures).

Then, test by test as the table says:

1. Tests that need **a search for a point that does not end** on a model with no integer
   point (`theReviewersTwoModelsUnderEachRepair`,
   `nodeLimitsAndARestartOnThePathOfTheSearchForAPoint`,
   `whatACallerSeesOfASearchForAPointThatDoesNotEnd`,
   `theSearchForAPointHasWhatIsLeftOfTheCallersTime`,
   `aCancellationEndsTheSearchForAPointWithTheOldAnswer`): give them the model behind a
   continuous column, as step PRE-23.5b did for the group's own suite (read
   `UnboundedRelaxationTests.infeasibleBehindAContinuousColumn` in
   `PKG/Tests/ZTronLPBranchAndBoundTests/UnboundedRelaxationTests.swift` and use the same
   construction: a continuous column in the row so that M3 does not apply, with bounds
   that keep the row without an integer-feasible point), **or**, where the test is about
   the search and not about presolve, `presolveRules: Rules.all.subtracting(.integerRows)`
   (use the parameter name the API has; read how step 5b's edits did it:
   `git -C /Users/admin/Documents/ZTronLPOptimizer` is read-only for you, so grep the
   tests for `.integerRows`). Prefer the model: it tests the default. Before you rely on
   a new model, check by a probe that it has the property the test needs (unbounded
   root relaxation, no integer point, the search does not end by itself, M3 and the
   other default rules do not decide it) and that the test's ORIGINAL assertions hold on
   it as they did before PRE-23 (same statuses; node counts and times may be other
   numbers: re-record a pinned count only if the pin is a record, and say each one).
2. `answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup` (111 hashes of whole
   answers "as before UNB-01", helper `groupFingerprint`): give the runs
   `presolveRules: Rules.all.subtracting(.integerRows)` so that the hashes are again
   those recorded before the group; do NOT re-record the hashes. If some still differ,
   stop on that test, leave it red and report which.
3. `theSearchForAPointOnTheReviewsFamily` (kind 1: proved 8, open 17 at 500 nodes): the
   kind-1 part gets the rule set without `.integerRows`; the rest stays on the default.
4. `everyDefiniteAnswerBehindAnUnboundedRootCertifiesItself`: keep the default (the test
   is about the default); move its floors to what the default gives now (unbounded 567,
   infeasible 280, undecided 126 were measured: measure again, and set each floor a
   little below the measured count as the original did: say old and new floors).
5. The finding test `aPointThatMissesARowOfWholeNumbersByOneDoesNotMakeAModelUnbounded`
   (green now, defect not repaired): the PRE-23 review wrote a red twin,
   `aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded`
   (`2x − 2y + s = 1`, s in [0, ½]) in
   `PKG/Tests/ZTronLPBranchAndBoundTests/ReviewPRE23SearchTests.swift`: do not duplicate
   it. In `ReviewUNB01GroupTests.swift` keep the old test as it is and add one comment
   line above it saying that M3 decides its model since PRE-23 and naming the twin.
6. Anything else in the two files that fails and is not one of the four findings of item
   69: say what and why; edit only if it lost its model the same way.

After the edits: the same filter again into `S/logs/unb01-after.log`. **Done when:** the
finding suites are red exactly for the findings of item 69 that still have their models
(list them by name with their issue counts and say which finding each shows), every
confirmation test is green, and no assertion was weakened (a floor moved, a count
re-recorded, a model replaced: each listed with old and new). Then run `swift test
--filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests` once (must be green as
before) and make the kit: `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh
S PKG UNB-01.owed` with the real paths (not chained after a test run with `;`).

Clock: this is one package of work, not a 5-minute step: aim for 20 minutes outside
builds; at 40 minutes stop and report where it stands.

**Your final message: at most 35 lines**: model id; the counts before and after per
suite; per test one line (what it got: a model, a rule set, a floor; old → new); the
finding tests that are red and what each shows; what you did not check. Anything longer
in `S/authors/report-unb01-owed.md`.
