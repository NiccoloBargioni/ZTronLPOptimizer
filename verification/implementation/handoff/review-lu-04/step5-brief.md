# Brief: code review of step LU-04.5 (`factorize` and `fillRatio`), this step alone

You are the reviewer the specification names for this step (row LU-04.5: "Opus 5.5 ·
high, this step"). Four other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu04/review`,
`MINE` = `REVIEW/step5`.

- `MINE/tree/`: your own frozen copy of the package **after step 5** (steps 1 to 5 of the
  group; step 6, a test helper, is being written elsewhere), with a warm debug build.
  Read and build only here (`cd MINE/tree && swift test --filter
  ZTronLPNumericsTests.SparseLUTests`; 74 tests, green). The machine is shared with other
  builds and with an iOS Simulator of the owner's: be patient, run one build at a time,
  prefer reading and test code to source mutants. To run a mutant you may edit a file
  under `MINE/tree/Sources` and must put it back byte for byte (originals in
  `MINE/scratch/`, `cmp` at the end; say so in the report).
- `MINE/step.diff`: this step's diff (the kit of the step before against this step's kit).
  `REVIEW/kits/LU-04.1` … `LU-04.5`: the files as each step left them (cumulative), and
  `REVIEW/kits/base-ZTronLPNumerics/`: the sources before the group. `REVIEW/group.diff`:
  the whole group's diff, for context.
- `REVIEW/spec.md`: the rows of LU-01 to LU-06 and design §5.2 to §5.4. Your row is
  LU-04.5.
- `REVIEW/authors/`: the author's brief (`brief-lu04.md`) and report (`report-lu04.md`:
  read "First: two primitives of LU-02 were changed", the section of step 5 with its
  "Not yet in this step", the 13 open choices and the findings F1 to F5), and the
  reviews of the groups before (`review-lu02.md`, `review-lu03.md`: do not report their
  points again).
- `MINE/tree/verification/lean/SparseLUElimination.lean` (compiled): E1 (one step zeroes
  the pivot column, leaves the Schur complement, and the row is recovered from the
  reduced row, its multiplier and the U row), E2 (a step keeps the solutions), E3, E4
  (a position singleton changes nothing; a row singleton only clears its column), E5
  (fill needs an entry in the pivot column and one in the pivot row), E6 (the threshold
  0.1 bounds every multiplier by 10), E8 (a zero pivot eliminates nothing; the tolerance
  refuses an invertible matrix: a judgement; a dropped entry is an error of exactly its
  size; without a threshold a multiplier is unbounded).
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left, nothing in `/tmp`, no download. Do
  not call `lean`, `lake` or `elan`.

## What to look for

`SparseLU` is called by no engine yet (LU-08 wires it in); grade each finding critical,
high, medium or low by what can happen to a user once the later groups call this code:
factors that do not reconstruct B beyond the drops (a wrong solve), a zero, NaN or
infinite pivot taken, a multiplier above 1/threshold, a trap or a loop that does not
end, or a false "singular" on a matrix the rule calls nonsingular is high; a result
that depends on the order of entries where determinism is promised, or a cost that is
not what §5.2 says, is medium unless you show it is large on LP-like bases; a false
sentence in a doc comment or a row not met as worded is medium; the rest low. **Nothing
that existed before the group may change on finite matrices** (LU-01 to LU-03's tests
pass unedited: confirm; a behaviour change there is at least high).

1. Does the step do what its row says, as worded? Where the author took another reading
   (its "open choices"), is that reading safe, and what does the other reading cost?
2. This step's own risks:
- The loop: `seedSingletonQueues()`, then `runSingletons(singularityTolerance:)`,
  `choosePivot`, `eliminate` with the floor `singularityTolerance · largest`, until m
  pivots, `nil`, or a refusal. Can it spin (a refusal by `eliminate` of a pivot
  `choosePivot` returned: build the state if one exists, e.g. the floor computed from a
  different `largest` than the search's)? Is `largest` the largest magnitude of B as
  given, or of the active matrix now (growth by 10 per step: which does §5.2 mean, and
  which does LU-03's `choosePivot` use)? Is the row's "alternate `runSingletons()`" met
  (open choice 13)?
- **A second primitive of LU-02 changed: `canBePivot` now refuses an infinity.** It
  changes `pivotPositionSingleton`, `pivotRowSingleton`, `columnMax`, `choosePivot` on a
  matrix that holds one. Is anything that existed before changed on FINITE matrices
  (it must not be, by one bit)? And is "an infinite entry is no pivot" right for
  `columnMax` (an infinite entry in a position: is the threshold test of the finite
  entries then against infinity, so that the position has no candidate at all, and
  `factorize` returns short of m for a matrix that is singular only by an overflow)?
- **Determinism**: the author measured the same factors under 6 shuffles of 31
  workspaces and found it false on a singular matrix (F3: the pivots of rows (1,2,3),
  (0,4,5), (0,0,0) depend on the order inside row 0; the doc comment of `factorize`
  claims it without the condition; a red test exists). Judge the claim for a matrix
  factored COMPLETELY: prove it from the code or refute it with a matrix (20 shuffles of
  the entries inside the rows AND inside the position lists, on matrices with ties built
  on purpose, with drops, with fill into stale namings); the test
  `theFactorsDoNotDependOnInsertionOrder` was never seen to fail on a wrong
  implementation: name the mutant that it kills, or the one it lets pass.
- `fillRatio` (open choice 9, finding F1: below 1 when entries cancel; rows LU-04.6 and
  LU-07.3 and DEF-07 expect ≥ 1): is it what §5.2 and the rows that read it (LU-07.3,
  LU-09, DEF-07: grep `fillRatio` in `REVIEW/spec.md` and in the tree's
  `SPECIFICATION-v0.2.md`) need: nonzeros of the factors over nonzeros of B, with or
  without the pivots, with or without the singleton pivots taken before the call?
- Called twice; m = 0; short of m (what is left active is what LU-06 reads: are
  `rowActive` / `positionActive` and the counts consistent, `expectConsistent`, at every
  exit?); non-finite entries (no trap, no spin); arguments that are NaN, negative or
  above 1 (the author did not check: what happens?).
- The whole group's result on your own family: 60 seeded sparse matrices of order 4 to
  160 (densities of `randomBasesMatchDenseSolve`) and LP-like bases (`mixedBasisCases`):
  m pivots where the dense LU with partial pivoting of the tree
  (`DenseLU`/`BasisFactorization`) says nonsingular, the rows of B recovered to 1e-10
  relative, every multiplier at most 10. (Step 6, another agent's, adds `denseProduct()`
  and a family of 40 to the suite: yours is the reviewer's check, written apart.)
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, the invariant written on
   `Workspace`, another test's description).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU04Step5Tests.swift` with two suites:
   `ReviewLU04Step5FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio of times that is robust on a loaded machine) and
   `ReviewLU04Step5ConfirmationTests` (a green test for each thing you checked and found
   sound that the group's tests do not pin, and one that kills each surviving mutant).
   Use only what the tree's test target can see (`@testable import ZTronLPNumerics`; the
   helpers of `SparseLUTests.swift` are private to that file: write your own). Run it;
   keep the output in `MINE/review.log`. Under 30 seconds in debug in all. If you have
   neither a finding nor a confirmation worth a test, write no file and say so.
2. `MINE/report.md`: findings first, the most serious first, each with a grade, file and
   line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make, and its test's name; then what you checked and found sound; the
   mutants; plainly what you did not check.
3. Your final message: **at most 25 lines**: your model id; one line per finding (grade,
   where, what, its test); the counts of your test file (tests, red, green); what you
   did not check. No finding is an answer too; do not pad. If writing `MINE/report.md`
   is refused, give the whole report in the final message instead and say so.

## To know

- Red on purpose in the tree, known, not to be reported: `ReviewLU01Tests` (1),
  `ReviewLU02Tests` (3: the cost of row singletons, a row's wording, the unseeded run),
  `ReviewLU03Tests` (3: two cost findings, one wording), and the author's own
  `SparseLUFindingTests` (3: F1 `fillRatio` below 1, F2 the absolute drop tolerance, F3
  the pivots of a singular matrix depend on the order inside a row). You may confirm or
  correct F1 to F3 where they fall in your step; do not write a second test for the
  same fact.
- The author's times are wall clock on a loaded machine (one build of 610 s at load
  403): do not judge them.
- Step 1 reviews the scatter; step 2 the first half; step 3 the update and fill; step 4
  the drops; step 5 `factorize`, `fillRatio` and the `canBePivot` change. A point that
  belongs to another step: one line in your report under "for step N", no test.
