# Brief: code review of step LU-05.1 (the type's initializer `init(basic:lp:pivotThreshold:dropTolerance:singularityTolerance:)` and the stored factors), this step alone

You are the reviewer the specification names for this step (row LU-05.1: "Opus 5.5 ·
high, this step"). Four other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review`,
`MINE` = `REVIEW/step1`.

- `MINE/tree/`: your own frozen copy of the package **after step 5** (steps 1 to 5 of the
  group; step 6, two tests, is being written elsewhere), with a build that was warm before
  the copy. Read and build only here (`cd MINE/tree && swift test --filter
  ZTronLPNumericsTests.SparseLUTests`; 94 tests, green). The machine is heavily shared
  with other builds and with an iOS Simulator of the owner's: be patient (a build can take
  ten minutes), run one build at a time, prefer reading and test code to source mutants.
  To run a mutant you may edit a file under `MINE/tree/Sources` and must put it back byte
  for byte (originals in `MINE/scratch/`, `cmp` at the end; say so in the report).
- `MINE/step.diff`: this step's diff (the kit of the step before against this step's kit).
  `REVIEW/kits/LU-05.1` … `LU-05.5`: the two files as each step left them (cumulative),
  and `REVIEW/kits/base/`: the two files before the group. `REVIEW/group.diff`: the whole
  group's diff, for context.
- `REVIEW/spec.md`: the rows of LU-04 to LU-08 and LU-10, and design §5.2 to §5.7. Your
  row is LU-05.1.
- `REVIEW/authors/`: the author's brief (`brief-lu05.md`) and report (`report-lu05.md`:
  read the section of step 1, the 14 open choices and the findings G1 to G6); the
  reports of LU-04 (`report-lu04.md`, `report-lu04.6.md`) and the five step reviews of
  LU-04 (`review-lu04-step1.md` … `step5.md`: do not report their points again);
  `lean-REPORT.md`: the report of the proofs.
- `MINE/tree/verification/lean/SparseLUSolves.lean` (compiled): S1 (the column sweep over
  the etas is the forward substitution), S2 (the back substitution solves U x = y), S3
  (with B = L U the result of `ftran` solves B x = b and is the only solution), S4 (the
  two loops of `btran` solve the transposed system), S5 (the all-logical basis), S6, S7
  (singular bases, the product-form update: later groups), S8 (where the claims stop: (a)
  a skipped zero pivot does not solve; (b) a tolerance relative to the largest entry
  refuses the −1 of a logical beside a large entry; a dropped entry of U is an error
  spread over its eta). S1 to S4 are proved in the identity pivot order and the general
  order only on an example: **the general pivot order (the permutation: which vector is
  indexed by basis position and which by row) is carried by tests alone, so it is yours
  to check hard.**
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left, nothing in `/tmp`, no download. Do
  not call `lean`, `lake` or `elan`.

## What to look for

`SparseLU` is called by no engine yet (LU-08 wires it in, replacing the dense
`BasisFactorization` behind the same calls); grade each finding critical, high, medium or
low by what can happen to a user once the later groups call this code: a solve that
returns a wrong vector on a nonsingular basis (a value, an index: position against row),
a trap, a NaN made from finite input, or a throw of `.singular` on a basis the rule calls
nonsingular is high; a result that depends on something determinism forbids, or a cost
that is not what §5.3 and §5.7 say (a solve is O(nonzeros of the factors + m)), is medium
unless you show it is large on LP-like bases; a false sentence in a doc comment or a row
not met as worded is medium; the rest low. **Nothing that existed before the group may
change** (the tests of LU-01 to LU-04 pass unedited: confirm; a behaviour change there is
at least high).

1. Does the step do what its row says, as worded? Where the author took another reading
   (its "open choices"), is that reading safe, and what does the other reading cost?
2. This step's own risks:
- **What is copied out of the `Workspace`** (open choice 1): `m`, `pivots`, `etas`,
  `uRows`, `fillRatio`, all `let`, and the workspace is let go. Is every stored field what
  `factorize` left, in pivot order (the t-th eta and the t-th U row belong to the t-th
  pivot; singleton pivots taken before the nucleus included; an eta with no entry and a U
  row with only its pivot are still there, so that the three arrays have m entries)? Is
  anything the later groups need lost with the workspace (rows LU-06.1/06.2: `unpivoted()`
  needs the workspace of a factorization that ended SHORT of m, at the throw: the author
  says it is still a local there: confirm in the code; LU-07 and LU-10: read their rows
  in `REVIEW/spec.md`)?
- **The three initializers** (open choice 2): `init(basic:lp:…)`, the internal
  `init(factors: Workspace)` that asks nothing, and `init(m:)` kept for LU-01.1's test.
  Can a caller outside the module reach a `SparseLU` whose factors are short of m or of no
  matrix, and what do `ftran` and `btran` then return (read steps 3 and 5 in the tree for
  this one point)? Is `init(m:)` public? What does its doc say it is?
- **The defaults** are the three constants of `Constants.swift` (0.1, 1e-14, 1e-11), read
  and not written a second time (rule D14)? What do arguments that are NaN, negative,
  zero or above 1 do (a precondition, a throw, a wrong factorization)?
- **The throw** (open choice 3): exactly `.singular(positions: [], rows: [])` whatever left
  the count short. Typed throws: `throws(NumericalError)`. `basic.count != m` is a
  precondition: what does the dense `DenseLUBasis`/`BasisFactorization` initializer do
  for the same input (the row says LU-08 will call this one as it calls that one today)?
  A basis index out of range, a column named twice (structurally singular: throws?), a
  logical column: which index names it and is its entry −1 (compare with how the dense
  initializer reads `basic` and `lp`: the SAME basis must mean the same matrix in both:
  build 30 LP-like bases with logicals and structurals, factor with both, and compare
  `denseSolve`/the dense factorization's solve with the sparse factors expanded by your
  own code)?
- **G1 and G2** (the author's findings through the initializer): confirm or correct, grade.
  G2 is the proofs' S8 (b): a −1 of a logical beside an entry of 1e12 is refused by a
  tolerance relative to the largest entry of B. The author says `DenseLUBasis` has the
  same rule "by its code (read, not run)": RUN it: does the dense path throw on the same
  basis? If it does not, LU-08 would turn a basis that works today into a repair: that
  is high for LU-08; say it as a line "for LU-06/LU-08".
- The row's test `theInitializerKeepsMPivots`: "rows and positions are each a
  permutation": is it asserted as worded, on all the LU-04 matrices (the family of 40 and
  `mixedBasisCases()`)?
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description, the
   comments of the three constants in `Constants.swift`).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU05Step1Tests.swift` with two suites:
   `ReviewLU05Step1FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio of times that is robust on a loaded machine) and
   `ReviewLU05Step1ConfirmationTests` (a green test for each thing you checked and found
   sound that the group's tests do not pin, and one that kills each surviving mutant).
   Use only what the tree's test target can see (`@testable import ZTronLPNumerics`; the
   helpers of `SparseLUTests.swift` are private to that file: write your own). Run it;
   keep the output in `MINE/review.log`. Under 30 seconds in debug in all, measured on a
   quiet run (the machine is loaded: say the CPU seconds too). If you have neither a
   finding nor a confirmation worth a test, write no file and say so.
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
  `ReviewLU02Tests` (3), `ReviewLU03Tests` (3), and `SparseLUFindingTests` (5: F1
  `fillRatio` below 1, F2 the absolute drop tolerance, F3 the pivots of a singular matrix
  depend on the order inside a row; and this group's author's G1: F2 through the
  initializer, G2: diag(1e12, −1) with a logical is thrown as `.singular`, the proofs' S8
  (b)). You may confirm or correct G1 and G2 where they fall in your step; do not write a
  second test for the same fact. The step reviews of LU-04 found more (an absolute drop
  tolerance that loses accuracy silently; `factorize` returning m with a non-finite U;
  position lists that grow): their reports are in `REVIEW/authors/`, not to be repeated.
- The author's times are wall clock on a heavily loaded machine: do not judge them.
- Step 1 reviews the type and its initializers; step 2 `solveL`; step 3 `ftran`; step 4
  `solveUTranspose`; step 5 `btran`. A point that belongs to another step: one line in
  your report under "for step N", no test.
