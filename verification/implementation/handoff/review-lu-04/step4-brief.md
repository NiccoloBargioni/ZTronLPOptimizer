# Brief: code review of step LU-04.4 (drops (an entry below `dropTolerance` leaves with its counts; singletons are queued)), this step alone

You are the reviewer the specification names for this step (row LU-04.4: "Opus 5.5 ·
high, this step"). Four other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu04/review`,
`MINE` = `REVIEW/step4`.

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
  LU-04.4.
- `REVIEW/authors/`: the author's brief (`brief-lu04.md`) and report (`report-lu04.md`:
  read "First: two primitives of LU-02 were changed", the section of step 4 with its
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
- The rule (open choices 5 to 7): `value == 0 || value.magnitude < dropTolerance`, strict,
  absolute, applied to an update in place AND to fill (HiGHS tests only an existing
  entry, `HFactor.cpp` `buildKernel` 2.4.2, and inserts fill of any size: read it at
  `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS/highs/util/HFactor.cpp`
  if it is still there). Is each reading safe? E8 (c): a drop is an error of exactly the
  dropped value in the recovered row: confirm on your own matrices that the factors miss
  B by the sum of the drops and by nothing else.
- **The author's finding F2 (judge and grade it; the owner's rule: a defense must not
  refuse a healthy case, weaken by the measured error instead):** an absolute 1e-14
  against a relative singularity tolerance: 1e-15·[[2,1],[1,2]] (condition 3) ends with 1
  pivot of 2. Find how small the entries of a well-conditioned matrix must be for a
  false "singular" (a family c·M for c = 1e-6 … 1e-16 and M well conditioned with fill),
  say whether a basis reaches this type scaled (read where `BasisFactorization` /
  the simplex builds its basis from the scaled LP in the tree; `SparseLU` is not called
  by any engine yet), and what a relative rule (tolerance times the largest entry of B,
  or of the row) would change on the group's tests. Do not write the repair; the test
  for F2 exists (`SparseLUFindingTests.aWellConditionedMatrixOfSmallEntriesIsFactored`):
  add a confirmation that pins where the false "singular" starts.
- Removal: "the entries after it move up, in order": slots of later entries shift: does
  anything hold a slot index across a removal (the walk in `subtractPivotRow` itself:
  an index that skips the entry after a removed one; `takePivot`'s `slot`)? The
  position's list is not touched (the stale naming of step 3's open choice 4): then a
  later fill in the same place names the row twice AND both queues can hold it twice:
  is a pivot taken once only (run `runSingletons` on that state)?
- The queues after drops: a row or a position that reaches count 1 by a drop is queued;
  one that reaches 0 while active is not, and `choosePivot` gives `nil` (the singular
  case of LU-06): can a count reach 1, be queued, and then reach 0 or 2 before the queue
  is read (a stale queue entry): what does `runSingletons` do with it?
- A NaN or an infinity is not dropped (open choice 7): what does the step do with a row
  whose update overflows (the kit of this step, `REVIEW/kits/LU-04.4`, still lets an
  infinity be a pivot: step 5's `canBePivot` change closes it; do not report that again,
  but say if a NaN can be dropped or can make a count wrong).
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, the invariant written on
   `Workspace`, another test's description).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU04Step4Tests.swift` with two suites:
   `ReviewLU04Step4FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio of times that is robust on a loaded machine) and
   `ReviewLU04Step4ConfirmationTests` (a green test for each thing you checked and found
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
