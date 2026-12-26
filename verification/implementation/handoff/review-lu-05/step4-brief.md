# Brief: code review of step LU-05.4 (`solveUTranspose`, the Uᵀ part of `btran`), this step alone

You are the reviewer the specification names for this step (row LU-05.4: "Opus 5.5 ·
high, this step"). Four other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches. **State
your exact model id in the first line of your final message.**

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review`,
`MINE` = `REVIEW/step4`.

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
  row is LU-05.4.
- `REVIEW/authors/`: the author's brief (`brief-lu05.md`) and report (`report-lu05.md`:
  read the section of step 4, the 14 open choices and the findings G1 to G6); the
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
- `solveUTranspose`: for t = 1…m, `v_t = c[j_t] / u_t`, `c[j] −= v·v_t` over row t,
  `w[i_t] = v_t` (S4 of the proofs: the first loop of `btran`). **The index:** c is
  indexed by BASIS POSITION (`c[j_t]`), the U row's entries name positions j, and the
  result w is indexed by ROW (`w[i_t]`). Check with Uᵀ expanded densely by your own code
  from the U rows and the pivots, in a pivot order where rows and positions differ, on
  100 seeded factorizations: `Uᵀ`-system solved to 1e-14 on the hand example of the row
  and to what you measure on the family.
- Open choice 11: it returns v in a NEW vector by row and leaves c reduced (`c[j_t]` holds
  what v_t was divided from); the Lean model keeps v_t in `c[t]`. Is the function's doc
  true about what c holds afterwards? Does any caller (step 5's `btran`) read c after the
  call? An allocation per call: with step 3's reviewer measuring `ftran`'s, give only the
  count of allocations per `btran` (this one plus the permutation's), no timing.
- **The zero pivot** (open choice 6: skipped in both solves; row 4 does not say it, §5.3
  says both): `v_t` for a zero `u_t`: 0, and `w[i_t]` keeps 0? The U row's own entry in
  j_t is passed over by position: if it were NOT passed over, `c[j_t]` would be changed
  by its own pivot: write the mutant and say which test kills it.
- Open choice 4: internal, not `private` as the row says (as in step 2: one line, the same
  grade as step 2's reviewer will give; do not write a second test for the same word if
  your finding is only that: name it "as step 2").
- A U row entry that is ±infinity or NaN; a `c` that is not finite; wrong length;
  factors short of m.
- The row's test `theUTransposePartInvertsUTranspose` "on the 4 × 4 hand example, to
  1e-14": met as worded? Does it pin the index space (a mutant that writes `w[j_t]`
  instead of `w[i_t]` must be killed: on the hand example rows and positions may coincide:
  check)?
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you
   can; say "ran" or "read" for each).
4. Anything the step makes false elsewhere (doc comments, another test's description, the
   comments of the three constants in `Constants.swift`).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU05Step4Tests.swift` with two suites:
   `ReviewLU05Step4FindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment saying what fails and by how much; a finding about a sentence
   gets a test that reads the source file and fails while the sentence stands; a cost
   finding gets a count or a ratio of times that is robust on a loaded machine) and
   `ReviewLU05Step4ConfirmationTests` (a green test for each thing you checked and found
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
