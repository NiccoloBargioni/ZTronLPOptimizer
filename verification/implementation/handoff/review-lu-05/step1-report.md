# Review of step LU-05.1 (the initializer from a basis, the stored factors), this step alone

Reviewer: `claude-opus-5-6` (the row names Opus 5.5 · high).
Tests: `tree/Tests/ZTronLPNumericsTests/ReviewLU05Step1Tests.swift`: 8 tests, 2 red (the
findings), 6 green (`review.log`).

The step does what its row says. Finding 1 is about the rule of §5.2 that the step carries
out; finding 2 is one sentence of the step's own.

## Findings

**1. High for LU-06/LU-08, nothing to repair in this step alone. `SparseLU(basic:lp:)` throws
`.singular` on bases that `DenseLUBasis` factors and solves exactly; the author's G2 says the
two have the same rule, and they do not.** `SparseLU.swift`, `init(basic:lp:…)` through the
floor `singularityTolerance * largest` in `factorize`; against `Dense.swift:194` and `:212`.
- The sparse floor is 1e-11 · (largest ENTRY of B). The dense one is 1e-11 · `largestPivot`,
  the largest |U_kk| (the diagonal alone). The comment on `DenseLUBasis.singularityTolerance`
  ("this · max|U|"), which the author read, and §5.2's "as `DenseLUBasis`" both hide that.
- Ran it: the big-M basis [[−1, 1e12], [0, 1]] (logical of row 0; column (1e12, 1)). Dense:
  pivots −1 and 1, accepted; for (3, 2) it gives (2e12 − 3, 2), exact. Sparse: floor 10,
  both pivots refused, `.singular`. At 1e11 both accept.
- Ran it, random search: matrices of order 2 to 6 with one logical and a largest entry
  above 1e11: of 13,259, dense alone accepts 1,041, sparse alone 12, both 1, neither 12,205.
  On 400 LP-like bases per spread: up to 4 decades either side, no basis that dense accepts
  is refused; at 6 decades 20 are (smallest condition estimate 4e11).
- G2's own basis, diag(1e12, −1): the author's reading is right there. The dense path throws
  too (`singular(positions: [1], rows: [1])`), and both turn between 1e11 and 1.1e11.
- What a user would see: today, nothing. After LU-08, a basis that works today is "repaired"
  (columns replaced by logicals), or, with empty lists, the engine goes back to the
  all-logical basis (`SimplexEngine.refactorize`). It needs an entry above 1e11 times a pivot
  after scaling, so it is rare; big-M rows on an unscaled LP are the likely place.
- Smallest repair, at LU-06 and the owner's to choose, since §5.2 has to change with it: a
  floor relative to the largest pivot taken, as the dense code does, or to the largest entry
  of the pivot's own position. I have measured neither.
- Test: `aBasisTheDenseFactorizationSolvesIsNotThrownAsSingular`.

**2. Medium by the brief's rule (a false sentence), small in effect. The doc of
`init(basic:lp:…)` does not name every cause of the throw.** `SparseLU.swift`, "both lists
empty, which says that B is singular, or was made so by the tolerances". Ran it: it is also
thrown for
- [[2, 1], [1, 2]] with `pivotThreshold` 1.5, infinite or NaN: no entry passes, and nothing
  checks the argument. LU-07.1 makes `pivotThreshold` a public property, so a caller's 1.5
  would turn every basis with a nucleus into a "singular" one;
- 1e308 · [[1, 1], [−1, 1]] at the defaults: the one update overflows (the dense path
  refuses this one too).
- Smallest repair: name the two causes in the sentence, and
  `precondition(pivotThreshold > 0 && pivotThreshold <= 1)` here or in LU-07.1.
- Test: `theDocOfTheThrowNamesEveryCause` (red while the sentence stands).

## The mutants

All run, on `SparseLUTests` (94 tests), in one build that chose the mutant by an environment
variable. Changes are to the initializer's defaults unless said.

| Mutant | `SparseLUTests` | My confirmation suite |
|---|---|---|
| threshold 0.2 | dies (36 issues) | not run |
| threshold 0.099 | dies (7) | not run |
| drop 0 | dies (11) | not run |
| drop 1e-13 | dies (5) | not run |
| drop 1e-11 | dies (7) | not run |
| **singularity 0** | **survives** | dies |
| **singularity 1e-14** (the drop constant in its place) | **survives** | dies |
| **singularity 1e-9** | **survives** | dies |
| no throw when one pivot short and m > 12 (contrived) | survives | dies |

So the group's tests do not pin the initializer's default singularity tolerance: they check
the constant, and the argument when it is passed, but no matrix tells the default apart.
`theDefaultsAreTheRowsNumbers` pins it to the last bit. A gap of the tests, not a defect; my
test closes it. That test had a wrong example for the drop tolerance (mine) when the mutants
ran; the kills above come from its singularity lines and from
`theSameBasisIsTheSameMatrixForBothFactorizations`, not from that example.

The source was put back afterwards: `cmp` clean for `SparseLU.swift` and `Constants.swift`.

## Checked and found sound

- **The row as worded.** The signature, the typed throw, the defaults (read from the three
  constants, not written again), the empty `.singular`. `theInitializerKeepsMPivots` asserts
  m pivots, rows a permutation and positions a permutation on all 76 matrices.
- **What is copied out.** The five fields are what `factorize` left, in pivot order, with
  empty etas and pivot-only U rows kept (read; the group's test compares bit for bit). The
  arrays are shared, not copied (ran: same buffers).
- **What later groups need** (read). LU-06.1/06.2: the workspace is still a local at the
  throw. LU-07.2: `factorNonzeros` can be counted from `etas` and `uRows`, but the row says
  "etas plus U rows plus m pivots" and `uRows` already holds the pivots: counting them again
  would be m too many. LU-10: both nested arrays are there to flatten.
- **Same basis, same matrix as the dense path; the general pivot order.** 60 LP-like bases,
  order 5 to 64, with rows, columns and positions shuffled apart: the same verdict from both;
  the factors expanded from the fields alone give B to 1e-12; `ftran` and `btran` agree with
  the dense solves to 1e-8. Over 90 % of the pivots have row ≠ position. This matters because
  `matrixLP` with `mixedBasis` puts the large entry of position p in row p: on 40 matrices I
  built like the author's family (not the same densities), 16 had no pivot off the diagonal.
- **The other reading, seen from the dense side.** At 4 decades of spread the sparse
  factorization accepts 126 of 400 bases that the dense one refuses, with residuals of the
  same size where both solve. That is a difference LU-08 will show, not an error.
- **The initializers.** The type is internal, so no caller outside the module can reach
  `init(m:)` or `init(factors:)`. Their docs say what they are. Solving on such factors gives
  0 where no pivot is, with no trap (ran).
- **Arguments** (ran on [[2, 1], [1, 2]]). Threshold −1, 0, 1: exact factors. Drop −1, 0,
  NaN: exact factors; infinity: throws. Singularity −1, 0: factors; 1, infinity, NaN:
  throws. Nothing traps. A large finite drop tolerance was not tried.
- **Preconditions.** `basic.count != m` stops both paths with the same message (read). An
  index out of range stops the workspace (`ReviewLU01Tests`). A column named twice throws
  (ran, on the 60 bases).
- **G1**: confirmed. The dense path factors 1e-15 · [[2, 1], [1, 2]]; the sparse one throws
  there and factors it at 1e-14. I would call it medium: with a largest entry of 1e-3 or more
  the floor is at least the drop tolerance, so a value that is dropped could not have been a
  pivot anyway (reasoned, not run).
- **Comments of the three constants**: still true. They name the workspace functions and not
  the initializer as a user (the author's open choice 13).
- **Nothing before the group changed**: the diff adds to `SparseLU.swift` and appends to
  `SparseLUTests.swift`; the older tests are unedited.

## For other groups

- LU-08.1 passes `tolerances.dropZero` as the drop tolerance. In `DenseLUBasis` that number
  touches only the eta file; here it would also act inside the factorization, so a user who
  raises it gets less exact factors, not only thinner etas (read).

## Not checked

- No release build, no timing, no basis of the corpus, no order above 64 in my own tests.
- Finding 1 on a real LP or through the engine; how often scaling leaves such a ratio.
- A CSC column with a repeated row (`ReviewLU01Tests` pins what the workspace does with it).
- The solves beyond their use as a check of the factors (steps 2 to 5).

## The runs

- `review.log`: my file alone, 8 tests, 2 issues (the two findings), 0.11 s of tests, 4.2 CPU
  seconds with the launcher. It is long because a failed source test prints the source.
- `scratch/numerics.log`: `ZTronLPNumericsTests` in full on the restored source: 241 tests, 14
  red: the 12 that are red on purpose and my 2.
- `scratch/probe.log`: the random searches of finding 1 (the probe suite is not kept).
