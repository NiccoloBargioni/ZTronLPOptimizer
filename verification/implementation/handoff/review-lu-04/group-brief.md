# Brief: code review of group LU-04 (elimination and fill of the sparse LU factorization), the whole group

You are the reviewer the specification names for this group (row LU-04.6: "Fable 5.2 ·
xhigh, the whole group"). **State your exact model id in the first line of your final
message.** You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it moves on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`, download nothing, and do not call `lean`, `lake` or `elan`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu04/review`,
`MINE` = `REVIEW/group`.

- `MINE/tree/`: a frozen copy of the package after step 6 (the whole group), with a warm
  debug build. Read and build only here
  (`cd MINE/tree && swift test --filter ZTronLPNumericsTests.SparseLUTests`: 75 tests,
  green). The machine is heavily shared (other builds, an iOS Simulator of the owner's):
  one build at a time, be patient, prefer reading and test code to source mutants. To run
  a mutant you may edit a file under `MINE/tree/Sources` and must put it back byte for
  byte (originals in `MINE/scratch/`, `cmp` at the end; say so in the report).
- `REVIEW/group.diff`: the diff of steps 1 to 5 (sources and tests); step 6 added only
  the end of `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (`denseFactors()`,
  `denseProduct()`, `randomSparseFamily()`, `theFactorsReconstructTheBasis`).
  `REVIEW/kits/LU-04.1` … `LU-04.5`: the files as each step left them;
  `REVIEW/kits/base-ZTronLPNumerics/`: the sources before the group.
- `REVIEW/spec.md`: the rows of LU-01 to LU-06 and design §5.2 to §5.4.
- `REVIEW/authors/`: the author's brief and report (`report-lu04.md`: "First: two
  primitives of LU-02 were changed", 13 open choices, findings F1 to F5), the report of
  step 6 (`report-lu04.6.md`), the reviews of LU-02 and LU-03.
- **The five step reviews are done** (one reviewer per step, each on its step alone):
  `MINE/steps/step<k>-report.md`, and their tests are in the tree:
  `Tests/ZTronLPNumericsTests/ReviewLU04Step<k>Tests.swift` (suites
  `ReviewLU04Step<k>FindingTests`, red on purpose, and `…ConfirmationTests`, green). **Do
  not report their findings again and do not redo their checks**; read the reports first.
  What they found is listed at the end of this brief. The Numerics target is red on purpose
  in: LU-01's wording test, LU-02's three, LU-03's three, the author's three
  (`SparseLUFindingTests`), and the step reviewers' finding suites.
- `MINE/tree/verification/lean/SparseLUElimination.lean` (E1 to E8: one step leaves the
  Schur complement and keeps the solutions; singletons; fill; the threshold bounds every
  multiplier by 1/u; a zero pivot eliminates nothing; a dropped entry is an error of
  exactly its size) and `SparseLUSolves.lean` (what LU-05 to LU-07 will assume of the
  factors: S1 to S8).

## What a group review is for

The step reviewers each saw one step. You judge what only shows across the steps and at
the group's edge:

1. **The factors, end to end.** `factorize` on matrices of your own (seeded; not the
   group's family: LP-like bases with many logical and singleton columns, a dense nucleus,
   mixed magnitudes 1e-6 to 1e6, structurally and numerically singular ones, 1 × 1, empty,
   stored zeros, a column named twice, bases with a few long rows): with m pivots the
   product of the factors equals B up to the drops (bound the miss by the sum of what
   was dropped: E8), every multiplier is at most 1/threshold in magnitude, no pivot is
   zero, NaN or infinite, the pivot order is a permutation, the counts and lists the
   later groups read (`uRows`, etas, pivot positions and rows) are what LU-05's brief
   will assume (read `REVIEW/spec.md` rows LU-05.1 to LU-05.5: does anything LU-05 needs
   not exist or mean something else, e.g. the order of the etas, a U row that holds its
   pivot, a position's pivot row?). With fewer than m pivots: is the matrix really
   singular by the rule (rank by a dense elimination with the same tolerance, your own
   code), and are the pivots taken a valid partial factorization (LU-06 repairs from
   them)?
2. **Against the dense LU.** For square nonsingular B compare the solve through your own
   dense expansion of the factors with `DenseLU` of the package: the same solution to the
   conditioning's allowance, on the family and on yours.
3. **Determinism.** The same B with the entries of each column in another order, and
   with the columns permuted and permuted back: the same pivots and factors, value for
   value, for a nonsingular B (the author's F3 limits this for singular ones: do not
   report F3 again; say whether the limit is wider than F3 says).
4. **Cost.** §5.2 promises work in the order of the nonzeros and the fill. Measure
   `factorize` on LP-like bases of order 1,000 to 20,000 (mostly singletons, nucleus up
   to a few hundred): seconds, `fillRatio`, and the entries visited if you can count
   them without leaving a counter in the tree. The reviews of LU-02 and LU-03 and step 3
   of this group already hold three cost findings (row singletons on a long row, the
   search's `columnMax`, the growing position lists): do not report them again; say what
   they cost TOGETHER on your bases (a number per basis), since LU-08 decides with it
   whether the sparse path may replace the dense one, and LU-20 (count buckets) which of
   them it must repair.
5. **The open choices 1 to 13 and F1 to F5**, each in a line: sound or not, and what the
   other reading costs. The step reviewers judged those of their own step: for these one
   line "as step k's review" is enough. Judge again only: 5 with 6 and 7 together (the
   drop rule as a whole against HiGHS's: step 4's review and F2 are about the same
   absolute 1e-14: say what the group should do about it as ONE recommendation with its
   cost in tests, not build it), 10 (a second `factorize`), 11 (non-finite input:
   what does a caller see?), 13 (seed once).
6. **The two changed LU-02 primitives** (`pivotRowSingleton`, `canBePivot`): steps 2 and 5
   reviewed them; you confirm only that no test of LU-01 to LU-03 was edited or removed
   (`REVIEW/group.diff` must show only additions in `SparseLUTests.swift`) and that
   `ReviewLU01Tests`, `ReviewLU02Tests`, `ReviewLU03Tests` fail exactly where their own
   reports say they fail (7 tests in all).
7. **Step 6's test** (`theFactorsReconstructTheBasis`): does it meet its row as worded (40
   matrices, m from 4 to 160, the densities of `randomBasesMatchDenseSolve`, 1e-10
   relative, `fillRatio ≥ 1` and finite)? Is `denseProduct()` an independent expansion or
   does it share a mistake with the code it checks (a helper that reads the factors the
   way the code wrote them proves little: a mutant that changes the order of the etas in
   `factorize` AND nothing else must be killed)? Name the mutants of the group that the
   whole suite, with the step reviewers' tests, still lets pass, and kill them.

## Grades

`SparseLU` is called by no engine yet (LU-08 wires it in). Grade by what can happen to a
user once the later groups call this code: factors that do not reconstruct B beyond the
drops, a zero, NaN or infinite pivot taken, a multiplier above 1/threshold, a trap, a
loop that does not end, or a false "singular" on a matrix the rule calls nonsingular is
high; a result that depends on the order of entries where determinism is promised, or a
cost that is not what §5.2 says, is medium unless you show it is large on LP-like bases
(then high); a false sentence in a doc comment or a row not met as worded is medium; the
rest low. A change of behaviour of LU-01 to LU-03 on finite matrices is at least high.

## What you hand back

1. **Tests, in the frozen tree** (they are copied into the checkout as they are):
   `MINE/tree/Tests/ZTronLPNumericsTests/ReviewLU04GroupTests.swift` with two suites:
   `ReviewLU04GroupFindingTests` (one bare failing test per finding, red on the tree as
   it is, with a comment that says what fails and by how much; a wording finding gets a
   test that reads the source file and fails while the stale sentence is there; a cost
   finding a test robust to a loaded machine: a count or a ratio, best of three) and
   `ReviewLU04GroupConfirmationTests` (a green test for each thing you checked and found
   sound that no existing test pins, and for each surviving mutant a test that kills it).
   Run both; keep the output in `MINE/review.log`. Under two minutes in debug in all.
2. **`MINE/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then points 1 to 7; then
   the cost table of point 4; then what LU-05, LU-06 and LU-08 inherit (a list for their
   briefs); then the mutants; then plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per point, the counts of your test file, what you did not check. No
   padding: no finding is an answer too. If writing `report.md` is refused, put the whole
   report in the final message and say so.

## What the step reviews found (not to be reported again)

- Step 1 (scatter): 1 low: the comment of `Workspace` names `expectConsistent` as the
  check of an invariant list that now holds the scatter line, and the helper reads none
  of the three arrays (`theNamedCheckOfTheInvariantReadsTheScatter`). Confirmed:
  `clearPivotRow` walks the row, not m; `scatterLoaded` is needed.
- Step 2 (`eliminate`, first half): no finding. `pivotRowSingleton` is LU-02's function
  state for state; `eliminate` accepts exactly what `canBePivot` accepts and a refusal
  changes nothing. Noted for step 5: `factorize` can return m with a NaN in U (rows
  (1, NaN), (0, 2) give 2 of 2) while its comment lists non-finite entries as a cause of
  fewer than m; the refusal list in the comment of `eliminate` does not name the
  infinity `canBePivot` refuses. A pivot row holding its position twice gives wrong
  factors (only a hand-built `SparseCSC` can reach it).
- Step 3 (fill): 1 medium, cost: a position's list grows without bound when a row loses
  and regains its entry (1,351 namings at order 153 on a matrix built for it; 15.8 s
  against 2.1 s at order 252 in debug); not on the group's family
  (`aPositionsListStaysWithinTwiceTheOrder`). Confirmed: every step equals a dense step
  on 300 matrices, 2,751 steps.
- Step 4 (drops): 1 medium: the absolute drop tolerance 1e-14 loses accuracy without
  reporting it before F2's false "singular" starts (a 3 × 3 with one column of about
  1e-9: 3 of 3 pivots and a residual of 5e-6; matrices times 1e-12 miss B by 2.4e-3 of
  its largest entry) (`theDropToleranceLosesAccuracyWithoutReportingIt`); a tolerance
  relative to the entry before the update repairs it and F2's 2 × 2 with the group's
  tests green (tried, taken out). F2 confirmed: starts between c = 2^-47 and 2^-48.
- Step 5 (`factorize`, `fillRatio`, `canBePivot`): 3 medium. (1) `factorize` can return m
  with factors that are not finite although its doc blames non-finite entries only for a
  count below m: a finite nonsingular 6 × 6 whose update overflows (entries 1e300 to
  1.5e308) gives 6 of 6 with an infinity in U; [[2, NaN], [0, 3]] gives 2 of 2; pivots
  themselves are always finite (`aCountOfMSaysThatTheFactorsAreFinite`). (2) wording: the
  `fillRatio` doc says "1 when no step fills, above 1 with fill"; a 5 × 5 with one fill
  gives 16/17 (`theCommentOfFillRatioSaysAboveOneWithFill`). (3) wording: the comments of
  `sparsestPositions` and `eliminate` omit the infinity `canBePivot` now refuses
  (`theCommentsOfTheCallersNameTheInfinity`). Confirmed: the loop cannot spin; `canBePivot`
  is unchanged on finite values; determinism for a matrix factored completely (50
  matrices × 20 shuffles, bit for bit); 60 random and 48 LP-like bases: m pivots wherever
  `DenseLUBasis` finds no singularity, B back to 1.9e-14, multipliers at most 10. **For
  LU-08, to look at closer (point 2):** 7 LP-like bases that `DenseLUBasis` refuses are
  factored here; exact arithmetic says they are nonsingular (condition 5e12 to 2e17).

The step reviewers' test files take up to about 40 s together on the loaded machine; yours
is beside them. The whole Numerics target is red in 10 older tests (LU-01: 1, LU-02: 3,
LU-03: 3, the author's 3) and in the step reviewers' finding suites (step 1: 1 test, step
3: 1, step 4: 1, step 5: 3) before you add yours.
