# Brief: code review of step LU-05.3 (`ftran`), this step alone

You are the reviewer the specification names for this step (row LU-05.3: "Opus 5.5 ·
high, this step"). Four other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review`,
`MINE` = `REVIEW/step3`.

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
  row is LU-05.3.
- `REVIEW/authors/`: the author's brief (`brief-lu05.md`) and report (`report-lu05.md`:
  read the section of step 3, the 14 open choices and the findings G1 to G6); the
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
- `ftran(_ rhs: inout [Double])`: the L part, then for t = m…1
  `x[j_t] = (y[i_t] − Σ v·x[j]) / u_t` over U row t; **the result is indexed by BASIS
  POSITION, the right-hand side by ROW.** This is the step where the permutation is
  applied (open choice 5: a scratch vector of m zeros allocated by every solve and swapped
  in at the end). Check hard, by your own dense solve of `B x = b` with B built by YOUR
  code from `basic` and the LP's columns (logical columns included, entry −1): 200 seeded
  bases with permuted columns, LP-like, with singleton pivots and a nucleus; the answer
  must sit at the basis position of each column, to 1e-8 relative AND, on well-conditioned
  bases, far tighter (say what you measured); a swap of two basis positions in `basic`
  must swap the same two entries of x and nothing else.
- **A zero pivot value is skipped** (row 3, §5.3; open choice 6: dead through `init`; the
  proofs' S8 (a): a skipped zero pivot does NOT solve): what does `ftran` return then, and
  can any public path reach it (factors short of m cannot be built through
  `init(basic:lp:)`, which throws; `init(m:)`?)? u_t is `pivots[t].value`, and the U
  row's own entry in j_t is passed over by comparing positions: a U row that holds j_t
  twice (LU-04's reviews: only a hand-built `SparseCSC` reaches it)?
- **Open choice 5 against §5.7** ("in place"): an allocation of m doubles per solve. The
  simplex calls `ftran` once or twice per iteration: measure the cost on m = 20,000 with
  an all-logical basis plus a small nucleus (time of 1,000 solves with and without the
  allocation: you may write the in-place cycle variant as a mutant in your tree, measure,
  and put the source back), and grade by the ratio. A cost finding needs a test that is
  robust on a loaded machine (a ratio, best of three) or none: then say so.
- Open choice 9: the sums run in storage order, so the last bits depend on the order of
  the entries inside a U row (62 of 76 results differ when every U row and eta is
  reversed). Determinism is promised for the same input on the same build: is the storage
  order itself a function of the input alone (LU-04's step-5 review: yes for a matrix
  factored completely)? One line.
- Open choice 12: a right-hand side that is not finite spreads without a trap. Confirm.
- The row's test `ftranMatchesDenseSolve`: 1e-8 relative against `denseSolve` "on the basis
  matrix, for the matrices of LU-04": open choice 8 reads "relative" as
  `max|x − x_ref| / max|x_ref|`: a per-entry relative error would be stricter: what is
  the largest per-entry miss on entries that are not tiny? Is the test's B the matrix the
  initializer factored (the same reading of `basic` and logicals), or could both be wrong
  the same way (the test builds B through the same helper the initializer uses)?
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description, the
   comments of the three constants in `Constants.swift`).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU05Step3Tests.swift` with two suites:
   `ReviewLU05Step3FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio of times that is robust on a loaded machine) and
   `ReviewLU05Step3ConfirmationTests` (a green test for each thing you checked and found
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
