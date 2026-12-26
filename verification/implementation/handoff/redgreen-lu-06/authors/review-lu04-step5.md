# Review of step LU-04.5 (`factorize`, `fillRatio`, the `canBePivot` change), this step alone

Reviewer: claude-opus-5-6. Tree: `step5/tree`, debug builds only. Test file:
`tree/Tests/ZTronLPNumericsTests/ReviewLU04Step5Tests.swift`: 10 tests, 3 red (4 issues), 7 green.
Output: `review.log` (the two suites, then the whole Numerics target: 221 tests, 13 red: my 3 and
the 10 known ones; `SparseLUTests` all green). **Time: 36 s on the wall in the final run, at a load of about
800, over the brief's 30 s**; 21 s at load 135 with a heavier version of the same family.
Line numbers are those of `tree/Sources/ZTronLPNumerics/SparseLU.swift`.

## Findings

No critical or high finding: no wrong factors of a finite matrix away from overflow, no
zero, NaN or infinite pivot, no spin, no false "singular".

1. **Medium. `factorize` can return m with factors that are not finite** (lines 639-644, 658).
   The doc says "m when B is factored. Fewer than m says ... or because entries are not finite".
   No non-finite value is ever a *pivot*, but one can go into a U row (or an eta) beside a
   finite pivot, and the count is then m. Ran it, both at the default arguments:
   - a finite, nonsingular 6 x 6 with entries 1e300 to 1.5e308: one step makes
     1.5e308 + 0.75e308 = infinity in row 0; another position of row 0 is then a singleton,
     and row 0 goes to U with the infinity. 6 pivots of 6, 1 value of the factors infinite.
   - `[[2, NaN], [0, 3]]`: 2 pivots of 2, the NaN in U.
   A solve on such factors gives NaN with no `.singular`. Medium and not high because `Compile`
   refuses non-finite coefficients, so a user gets here only with an overflow (entries near
   1e308). The comment of the step's test `anEntryThatIsNotFiniteIsNeverAPivot` ("the
   factorization ends short of m") is false for the same reason: true of its matrices only.
   Smallest repair: the sentence ("m pivots do not say that every value is finite"). Or, in
   code: one pass over the factors at the end, and LU-05.1 throws when it finds one.
   Test: `aCountOfMSaysThatTheFactorsAreFinite` (2 issues). It accepts the code repair; if only
   the sentence is changed, the test has to change with it.

2. **Medium by the brief's rule (a false sentence), small in effect. The doc of `fillRatio`**
   (lines 108-109): "It is 1 when no step fills, above 1 with fill, and below 1 when entries
   cancel". Neither of the first two holds alone. A 5 x 5 integer matrix with one fill has
   ratio 16/17, and E7's second example has no fill and 6/7. So a ratio of at most 1 does not
   say that nothing filled. This is not F1 (rows that expect at least 1): the number is right,
   its description is not. Repair: "1 when nothing fills and nothing cancels; each fill raises
   it, each cancelled entry lowers it". Test: `theCommentOfFillRatioSaysAboveOneWithFill`; the
   numbers are pinned green in `aStepThatFillsAndCancelsCanLeaveTheRatioBelowOne`.

3. **Medium by the same rule, small in effect. Two comments were not brought along with the
   `canBePivot` change.** `eliminate` (lines 545-546) lists what it refuses without the
   infinity. `sparsestPositions` (lines 363-365) calls usable the positions "whose largest active
   entry is not zero and not below `floor`": an infinite largest entry is neither, and the
   position is refused. Only `canBePivot` and `choosePivot` were updated. Repair: "and finite"
   in both. Test: `theCommentsOfTheCallersNameTheInfinity`.

## The author's findings that fall in this step

- **F1** confirmed. It is not rare on matrices with small integer entries: 2 of 50 completely
  factored matrices of the order test have a ratio below 1. `fillRatio` itself is what §5.2 and
  the rows that read it need: with the pivots (LU-21.3's k² for a dense block is
  k(k-1)/2 + k(k+1)/2), and equal at the end of a complete run to DEF-07.1's running counter.
  Short of m they differ (that counter includes what is left active; this ratio does not).
  The ">= 1" of LU-04.6 and LU-07.3 should go.
- **F2** not looked at again (step 4's drops).
- **F3** confirmed and made narrower (next section, Determinism).

## Checked and found sound

- **The loop ends** (read). Every turn takes at least one pivot or leaves. The search and the
  step ask the same `canBePivot` with the same product `singularityTolerance * largest`, and
  nothing changes between them, so `eliminate` cannot refuse a pivot of `choosePivot`. No such
  state exists through `factorize`.
- **`largest`** is that of B as built, in both phases and in the step, as §5.2 says.
- **Open choice 13**: seed once, then `runSingletons(singularityTolerance:)`, is the right
  reading. Taking the row literally (no seed) is LU-02's known finding.
- **`canBePivot`**: the same answer as LU-02's on finite values and NaN, 12 values by 8 floors
  (`theJudgeOfFiniteValuesIsTheOneOfLU02`). One correction to the author's report: `columnMax` did
  not change. It does not ask `canBePivot` and still returns infinity.
  A position with an infinite entry has no candidate, so its finite entries are lost to the
  search: right, since any finite pivot there gives an infinite multiplier. A row *singleton* in
  such a position is still taken (it has no threshold): finding 1's second way in, by reading.
- **Determinism, factored completely: the claim holds.**
  - Argument (mine, on paper, not in Lean). Two singletons compete only when two positions have
    their one entry in the same row, or two rows in the same position. Taking either leaves the
    other empty, and nothing can fill it, so the count ends short of m. In a run that reaches m
    this never happens: each singleton phase then takes the same set of pivots whatever the
    order, and each U row and multiplier reads the same values. The search breaks ties by
    index, and an update is computed entry by entry.
  - Ran: 60 integer matrices (order 4 to 26, ties, cancellations, 19 with a row named twice in
    a list), 20 shuffles each of rows and lists. The 50 complete ones: the same factors bit for
    bit; 98 of all 1,200 shuffles took the pivots in another order.
  - On the 10 singular ones the factors differed in 38 shuffles (F3), but the count, the fill
    ratio and the number of entries left never did.
  - Test: `aCompleteFactorizationDoesNotDependOnTheOrderOfTheLists`.
  - So the comment needs only "for a matrix factored completely".
- **The reviewer's family** (`theCountIsMWhereTheDenseFactorizationSaysNonsingular`): 60 random
  matrices of order 4 to 160 (half dominant, half with uniform entries) and 48 LP-like bases.
  Wherever `DenseLUBasis` finds no singularity there are m pivots. The worst relative
  reconstruction error is 1.9e-14, the worst multiplier of a step that updates is 10, and
  that of a row singleton 1e6 (no threshold there, LU-02's open choice 2).
  - **The two factorizations disagree the other way on 7 LP-like bases**: dense refuses, sparse
    factors. Exact rational arithmetic on their entries says none is singular; the condition
    numbers are 5e12 to 2e17. The sparse code follows §5.2's rule there. LU-08 should expect
    very ill-conditioned bases to be accepted that `DenseLUBasis` sends to repair today.
- **Exits**: counts, flags, lists, queues, scatter, U triangular, etas naming only later rows:
  consistent on every matrix above, complete or short.
- **Arguments** (`unusualArgumentsNeitherTrapNorSpin`, 14 sets): nothing traps or spins. A NaN
  or infinite singularity tolerance gives 0 pivots. A threshold that is NaN or above 1 stops
  after the singletons, so a healthy matrix is short of m and the doc's list of reasons does not
  name it: LU-03's finding 3 passed through, not counted again. LU-05.1 is the place to check it.
- **m = 0, a second call**: as the author's tests say (read).
- **The row's "done when"** is met as worded.

## Mutants (one instrumented build, each run on `SparseLUTests` and on my confirmations)

| # | Mutant | `SparseLUTests` | Mine |
|---|---|---|---|
| 1 | nonzeros of B without the pivots taken before the call | **survived** | killed |
| 2 | the step's floor absolute, not times `largest` | **survived** | killed |
| 3 | the step's floor 0 | survived (equivalent: the search has asked) | survived |
| 4 | the queues seeded again at every turn | survived (same factors, O(m) more a turn) | survived |
| 5 | search: equal count and magnitude, first seen wins | killed, also by `theFactorsDoNotDependOnInsertionOrder` | killed |
| 6 | search: last tie, first seen wins | survived (equivalent: positions come in index order) | survived |
| 7 | `canBePivot` accepts an infinity | killed | survived |
| 8 | rows before positions | killed | survived (deterministic too) |
| 9 | search: magnitudes not compared | killed, also by the order test | killed |
| 10 | drop tolerance times `largest` | killed | survived |

So `theFactorsDoNotDependOnInsertionOrder` does fail on wrong code (5 and 9). Both mutants are in
the search, not in this step; I found no order-dependent mutant of this step's own lines.
`pivotsTakenBeforeTheCallCountInTheRatioAndInTheResult` kills 1 and
`theFloorOfTheStepIsRelativeToTheLargestEntryOfB` kills 2.

The mutants ran before my last edit of the test file, which only changed how the 60 random
matrices are spread over the sizes. `SparseLU.swift` was put back: `cmp` with
`kits/LU-04.5` is clean for it and for `Constants.swift`, and the tree was rebuilt.

## Not checked

- No release build, no timing, no real basis of the corpus, no order above 160.
- The infinite multiplier of a row singleton (finding 1) by reading only.
- The determinism argument is not in Lean.
- F2, and what lists that name rows twice cost on a large nucleus.
- HiGHS was not consulted.
