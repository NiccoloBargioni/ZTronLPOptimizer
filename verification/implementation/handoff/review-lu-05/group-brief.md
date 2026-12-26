# Brief: code review of group LU-05 (the base solves of the sparse LU factorization), the whole group

You are the reviewer the specification names for this group (row LU-05.6: "Fable 5.2 ·
xhigh, the whole group"). **State your exact model id in the first line of your final
message.** You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it moves on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`, download nothing, and do not call `lean`, `lake` or `elan`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review`,
`MINE` = `REVIEW/group`.

- `MINE/tree/`: a frozen copy of the package after step 6 (the whole group), cloned from a
  warm debug build (your first build compiles the test files added since). Read and build
  only here (`cd MINE/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`: 96
  tests, green). The machine is heavily shared (other builds, an iOS Simulator of the
  owner's): one build at a time, be patient, prefer reading and test code to source
  mutants. To run a mutant you may edit a file under `MINE/tree/Sources` and must put it
  back byte for byte (originals in `MINE/scratch/`, `cmp` at the end; say so in the
  report).
- `REVIEW/group.diff`: the diff of steps 1 to 5 (sources and tests); step 6 added only
  the end of `Tests/ZTronLPNumericsTests/SparseLUTests.swift`
  (`theAllLogicalBasisSolvesExactly`, `anEmptyBasisSolvesNothing`).
  `REVIEW/kits/LU-05.1` … `LU-05.6`: the files as each step left them; `REVIEW/kits/base/`:
  before the group.
- `REVIEW/spec.md`: the rows of LU-04 to LU-08 and design §5.2 to §5.8.
- `REVIEW/authors/`: the author's brief and report (`report-lu05.md`: 14 open choices,
  findings G1 and G2; the report of step 6 is its last section or beside it), the proofs'
  report (`lean-REPORT.md`), and the papers of LU-04.
- **The five step reviews are done** (one reviewer per step, each on its step alone):
  `MINE/steps/step<k>-report.md`, and their tests are in the tree:
  `Tests/ZTronLPNumericsTests/ReviewLU05Step<k>Tests.swift` (finding suites red on
  purpose: step 1: 2 tests, step 2: 2, step 3: 1; steps 4 and 5 have confirmations only).
  **Do not report their findings again and do not redo their checks**; read the reports
  first. What they found is listed at the end of this brief. The Numerics target is red
  on purpose in: LU-01's wording test, LU-02's three, LU-03's three, the author's five
  (`SparseLUFindingTests`: F1 to F3 of LU-04, G1 and G2 of this group), and those five
  step-review tests.
- `MINE/tree/verification/lean/SparseLUSolves.lean` (S1 to S8: the column sweep over the
  etas is the forward substitution; the back substitution solves U x = y; with B = L U
  `ftran` solves B x = b and is the only solution; the two loops of `btran` solve the
  transposed system; the all-logical basis returns the negated right-hand side,
  permuted; where the claims stop: a skipped zero pivot does not solve, a tolerance
  relative to the largest entry refuses the −1 of a logical, a dropped entry of U is an
  error spread over its eta; S1 to S4 in the identity pivot order, the general order on
  an example) and `SparseLUElimination.lean`.

## What a group review is for

The step reviewers each saw one step. You judge what only shows across the steps and at
the group's edge:

1. **The two solves as a pair, end to end, against the matrix itself.** On bases of your
   own (seeded; not the group's family and not the step reviewers': LP-like bases cut
   from a constraint matrix with logicals, with singletons, a nucleus, a few long rows
   and columns, magnitudes over several decades; order up to 2,000): B·ftran(b) = b and
   Bᵀ·btran(c) = c with B built by your own code from the columns, as a componentwise
   backward error (|B x − b| against |B||x| + |b|), not only a forward error; the largest
   you see against m·ε; and the same after a row scaling and a column scaling by powers
   of two (the results must scale exactly: a difference is a finding about the
   tolerances, see point 3). The general pivot order is proved on an example only
   (S1 to S4 are in the identity order): your bases must have row ≠ position at most
   pivots: say the share.
2. **Against `DenseLUBasis`, as LU-08 will switch between them.** For each base where
   both factor: the two `ftran` and the two `btran` agree to the conditioning's
   allowance (say how you bounded it). List every convention that differs and that the
   engine could see when LU-08 swaps one for the other: the order of the result
   (position or row), in place or returned, a signed zero, what a non-finite input does,
   what happens before a factorization exists, the type of the error thrown and what it
   carries, the cost of a call that solves for a unit vector (hypersparse or not).
   Steps 3 and 5 listed some: complete the list; do not grade a difference that the
   rows of LU-07 and LU-08 already name.
3. **The false "singular", as ONE picture.** Three findings stand about it: G1 (a
   well-conditioned basis of entries about 1e-15 is thrown: the absolute drop tolerance
   of LU-04), G2 (diag(1e12, −1) is thrown: the floor relative to the largest entry of
   B; the dense path refuses that one too) and step 1's (the big-M basis
   [[−1, 1e12], [0, 1]] is thrown where the dense path solves exactly: the sparse floor
   is 1e-11 × the largest ENTRY of B, the dense one 1e-11 × the largest PIVOT). Do not
   report them again. Measure what the engine will meet: on LP-like bases whose columns
   are scaled by 10^k, k drawn from [−s, s] for s = 0, 2, 4, 6, 8 (200 bases each,
   nonsingular by an exact or a much more careful test of your own), the share thrown
   by the sparse path, by the dense path, by both; and for the bases only the sparse
   path throws, what rule would have accepted them all and still refused your truly
   singular ones (the dense rule; a floor relative to the pivot's own column or row;
   HiGHS's: read what it does if a copy of its source is at
   `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`, `highs/util/HFactor.cpp`,
   `kHighsTiny`, `pivot_tolerance`, and say the lines): **one recommendation with its
   cost in tests, not built.** The owner's rule: a defense must not refuse a healthy
   case; it is weakened by the measured error; the cost is reported with numbers.
4. **Cost, as the engine will call it.** `ftran` and `btran` per call on LP-like bases of
   order 1,000 to 20,000, for a dense right-hand side and for a unit vector, against
   the nonzeros of L and U (does the work follow the factors' nonzeros or m? step 3
   measured the allocation alone at about 2 % of a solve at m = 20,000: do not repeat
   it), and against `DenseLUBasis` on the orders it can still hold. A table. Say
   whether a hypersparse solve (LU-17, LU-18) will have what it needs from these loops
   or must replace them.
5. **The open choices 1 to 14 and G1 to G6 of the author**, each in a line: sound or not,
   and what the other reading costs. Where a step reviewer judged one: "as step k's
   review". Judge again only what crosses steps: the copy of the factors out of the
   `Workspace` (memory at order 20,000: bytes held twice and for how long), the empty
   `.singular(positions: [], rows: [])` that LU-06 replaces (does anything in the tree
   already read those lists?), and `init(m:)` ("factors of no matrix": can a caller of
   LU-07 or LU-08 mistake it for the all-logical basis? step 3 saw `ftran` on it return
   zeros silently).
6. **Nothing older changed.** `REVIEW/group.diff` shows only additions to
   `SparseLUTests.swift`, and the source changes of LU-04's code are comments only
   (step 3 saw two comment lines replaced: check the whole group: any changed line of
   `factorize`, `eliminate`, the primitives is at least high). `ReviewLU01Tests`,
   `ReviewLU02Tests`, `ReviewLU03Tests` fail exactly where they failed before the group
   (7 tests).
7. **Step 6's tests** (`theAllLogicalBasisSolvesExactly`: 1,224 solves, bit-exact
   negation including the sign of zero; `anEmptyBasisSolvesNothing`): do they meet the
   row as worded? Then the mutants: the step reviewers ran 36 between them and killed
   every survivor with a test of their own (listed below). Name the mutants of the
   GROUP that the whole suite with their tests still lets pass (in the initializer's
   copying of the factors, in the permutation between position and row at the two ends
   of each solve, in the order of the etas in `btran`), and kill them.

## Grades

`SparseLU` is called by no engine yet (LU-08 wires it in). Grade by what can happen to a
user once the later groups call this code: a solve that does not solve (beyond the
conditioning's allowance), a result in the wrong index space, a trap, or a false
"singular" on a basis that is healthy by the dense path's rule is high; a cost that does
not follow the factors' nonzeros is medium unless you show it is large on LP-like bases
(then high); a false sentence in a doc comment or a row not met as worded is medium; the
rest low. A change of behaviour of LU-01 to LU-04 is at least high.

## What you hand back

1. **Tests, in the frozen tree** (they are copied into the checkout as they are):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU05GroupTests.swift` with two suites:
   `ReviewLU05GroupFindingTests` (one bare failing test per NEW finding, red on the tree
   as it is, with a comment that says what fails and by how much; a wording finding gets
   a test that reads the source file and fails while the stale sentence is there; a cost
   finding a test robust to a loaded machine: a count or a ratio, best of three) and
   `ReviewLU05GroupConfirmationTests` (a green test for each thing you checked and found
   sound that no existing test pins, and for each surviving mutant a test that kills
   it). Run both; keep the output in `MINE/review.log`. Under two minutes in debug in all.
2. **`MINE/report.md`** (writing this file is part of the task): findings first, the most
   serious first, each with a grade, the file and line, what happens with the numbers,
   how you know (ran it / read it), the smallest repair you would make, and the name of
   its test; then points 1 to 7; the tables of points 3 and 4; then what LU-06, LU-07 and
   LU-08 inherit (a list for their briefs); then the mutants; then plainly what you did
   not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per point, the counts of your test file, what you did not check. No
   padding: no finding is an answer too.

## What the step reviews found (not to be reported again)

- Step 1 (the initializer): (1) HIGH for LU-06/LU-08: it throws `.singular` on bases
  `DenseLUBasis` solves (see point 3; on LP-like bases spread up to 4 decades either side
  no such refusal; at 6 decades 20 of 400)
  (`aBasisTheDenseFactorizationSolvesIsNotThrownAsSingular`). (2) medium, wording: the
  doc of the throw says B is singular "or was made so by the tolerances"; it also comes
  for `pivotThreshold` 1.5, infinite or NaN, and for an update that overflows
  (`theDocOfTheThrowNamesEveryCause`). Closed gap: the default singularity tolerance
  was not pinned (`theDefaultsAreTheRowsNumbers`). Sound: on 60 shuffled LP-like bases
  the verdicts match dense, the factors give B to 1e-12, both solves match dense to
  1e-8. For LU-07.2: `uRows` already holds the pivots ("plus m pivots" would count them
  twice). For LU-08.1: `tolerances.dropZero` would also act inside the factorization.
- Step 2 (`solveL`): (1) medium: the row says "private function", `solveL` is internal
  (`rowLU052SaysPrivateWhereTheFunctionIsInternal`). (2) low: §5.3 says the solves "skip
  a pivot whose value is zero"; `solveL` skips nothing; §5.8 and LU-17.4 use such a skip
  for a zero y[i_t] (`section53SaysAZeroValueIsSkippedWhereTheLPartSkipsNothing`). The
  author's "no multiplier is infinite after `init`" is false: a finite 6 × 6 near 1e308
  gives one (LU-04 step 5's open finding, not counted again;
  `anInfiniteMultiplierOfTheInitializerIsNotHidden` pins it green). 9 mutants, 4
  survived the group's tests (skip of a tiny y[i_t], fused multiply-add, tiny results
  set to 0, the last eta left out): all killed by the reviewer's tests.
- Step 3 (`ftran`): 1 medium, wording: the doc says "a row and a position with the same
  index belong to different pivots"; they can belong to the same one
  (`theCommentOfFtranSaysARowAndAPositionOfOneIndexBelongToDifferentPivots`). Sound: 200
  shuffled LP-like bases, miss 1.8e-13 against known solutions; in 41 of the group's 76
  matrices every pivot has row = position. A mutant that skips pivots below 1e-9
  survived the group's tests (`aSmallPivotIsNotSkipped` kills it). A U row holding j_t
  twice (hand-built only) gives a wrong value.
- Step 4 (`solveUTranspose`): no finding with a test (low: internal for private, as step
  2). Remark: the doc does not say that a U row is applied also when v_t = 0 (matters
  for LU-18). 12 mutants, 3 survived the group's tests (passing over a row when
  v_t = 0, skipping a pivot below 1e-9, multiplying by 1/u): killed.
- Step 5 (`btran`): no finding. 398 solves on 200 permuted bases against the reviewer's
  own elimination on Bᵀ: 7.1e-11; cᵀ·ftran(b) = btran(c)ᵀ·b to 1.0e-15; against
  `DenseLUBasis` on 48 of 50 bases: 1.5e-9 at worst (ill-conditioned); cost linear.
  3 mutants survived the group's tests (the eta sum in reverse order; collected and
  subtracted once; results below 1e-11 set to 0): killed. For LU-08: a NaN in c stays
  in the rows tied to it; zeros can come back as −0; `DenseLUBasis` before `refactor`
  is a silent no-op, `SparseLU` has no such state; the caller's buffer is replaced, not
  written in place.

## What the review of group LU-04 leaves for this group

That review is back (`MINE/steps/lu04-group-report.md`: read its finding 1, its point 4
with the cost table and its last sections). Not to be reported again; what it means here:

- **Its finding 1 is the same rule as point 3 above, seen from the factorization:**
  B = [[1, 2e6], [2e-6, 1]] (condition 3 once scaled) gets 1 pivot of 2 where
  `DenseLUBasis` factors it; of 210 LP-like bases with magnitudes 1e-6 to 1e6, 10 end
  short and the dense path factors 8 of them; 0 of 210 once each position is scaled to
  a largest entry of 1; complete pivoting with the same floor is short too (the rule,
  not the elimination). And the two rules differ BOTH ways (step 5 of LU-04: 7 of 48
  LP-like bases the dense path refuses are factored by the sparse one, backward
  stable). Its proposed repair, not built and not measured: the floor of a position
  relative to the largest entry of THAT position in B. **Your point 3 measures that
  proposal beside the others** (thrown by sparse, by dense, by the per-position floor,
  by HiGHS's rule as you read it; and the truly singular ones each still refuses).
- For the solves: `pivots[t]`, `lEtas[t]`, `uRows[t]` are in the pivot order and
  `lEtas[t].pivotRow` equals `pivots[t].row`; **a U row holds its pivot's own entry, at
  any slot** (the sums of `ftran` and `solveUTranspose` must leave position j_t out: the
  step reviewers checked that they do); nothing in an eta or a U row is sorted; a count
  of m can come with a NaN or an infinity in the factors (LU-04 step 5's finding; its
  review says "LU-05.1 is the place for one check of the factors": the initializer was
  built without one: say in one line what a caller of `ftran` then sees and whether
  point 2's list should hold it).
- Accuracy of the factors against `DenseLU`: backward error up to 1.6e-14 against
  3.7e-16, growth up to 260: your point 1's backward errors should be read against it.
- The cost table of the FACTORIZATION is there (point 4 of that report): yours is of the
  solves only.
