# Review of group LU-04, the whole group (row LU-04.6)

Model: `claude-fable-5-2`. Frozen tree: `/private/tmp/claude-501/s/642156962994/scratchpad/lu04/review/group/tree`.
Tests: `tree/Tests/ZTronLPNumericsTests/ReviewLU04GroupTests.swift` (10 tests: 1 finding, red; 9
confirmations, green; 5.8 s in debug). Output: `review.log`. Nothing is repaired.

## Findings

One of my own. The findings of the five step reviews and the author's F1 to F5 are not listed again.

1. **Medium. A well conditioned basis whose entries spread over twelve orders of magnitude is
   reported singular, where `DenseLUBasis` factors it.**
   `Sources/ZTronLPNumerics/SparseLU.swift:665` (`let floor = singularityTolerance * largest`),
   the same product at `:326` (`runSingletons`) and `:446` (`choosePivot`), judged by `:208` (`canBePivot`); design §5.2, "Singularity".
   - B = [[1, 2e6], [2e-6, 1]] is [[1, 2], [2, 1]] (condition number 3) with row 1 times 1e-6 and
     position 1 times 1e6. `factorize` at the defaults takes 2e6 first (two candidates with the
     same Markowitz count, the larger wins) and is left with 1.5e-6, below the floor
     1e-11 · 2e6 = 2e-5: **1 pivot of 2**. `DenseLUBasis` factors it (pivots 1 and −3) and
     `DenseLU` solves it to 1e-15.
   - Ran it wider (a temporary sweep, `scratch/sweep1.log`): of 210 LP-like bases with
     magnitudes 1e-6 to 1e6 (rows and positions scaled by 10^±3), **10 end short of m; `DenseLUBasis`
     factors 8 of the 10.** With every position scaled to a largest entry of 1: 0 of 210 short.
     Of 105 bases of the other kinds (entries of order 1; LP coefficients 0.01 to 100): 0 short.
   - It is not a false "singular" by the rule: on all 10, and on the 2 × 2, my dense elimination
     with complete pivoting and the same floor is short too. The elimination is right; the rule
     is what refuses. That is why it is medium and not high.
   - Why it is a finding all the same: the owner's rule on healthy cases, and LU-08. Step 5's
     review found the two factorizations disagree one way (7 of its 48 LP-like bases: dense
     refuses, sparse factors) and pinned "wherever `DenseLUBasis` finds no singularity there are m
     pivots" on its own family. On spread magnitudes that sentence does not hold: they disagree
     both ways.
   - Can such a basis arrive? Not with every column scaled to about 1. Step 4's review found that
     integer columns keep the factor 1 and that the simplex's second run is unscaled; I did not
     check that again (I only read that `ScalingMode.none` exists and the default is
     `.geometricEquilibration`).
   - Smallest repair, not built and not measured: the floor of a position relative to the largest
     entry of that position in B (one array of m values filled by the build), which is what an
     absolute tolerance on a column-scaled matrix does. Or no code: say in §5.2 and in LU-08 that
     the two rules differ, and let the sweep decide.
   - Test: `ReviewLU04GroupFindingTests.aWellConditionedBasisOfSpreadMagnitudesIsFactoredAsTheDenseBasisFactorsIt`
     (red: 1 pivot, 2 expected). The facts around it are pinned green in
     `aBasisOfSpreadMagnitudesIsShortByTheRuleAndFactoredOnceItsPositionsAreScaled`.

No high finding: no factors that miss B beyond the drops, no zero, NaN or infinite pivot, no
multiplier of an updating step above 1 / threshold, no trap, no loop that does not end, no
"singular" on a matrix the rule calls nonsingular, no change of LU-01 to LU-03 on finite matrices.

## The seven points

### 1. The factors end to end: sound

Bases of my own, through `init(basic:lp:)`: 66 LP-like ones of order 1 to 144 in the test (330 in
a wider run), 4 of order 4,000, 86 of order 1,000 to 20,000 in the release harness; logical
columns and position singletons, row singletons, a nucleus (none, sparse, filling, dense;
dominant or not), long rows of three kinds, three kinds of values, stored zeros in every second
basis. 126 singular ones in the test (630 wider), six ways of being singular. The edges: m = 0,
1 × 1, a stored zero alone, no entry, all logical, a structural and a logical column named twice.

- **The records are what LU-05 will read**, on every basis: the pivots are a partial permutation;
  eta t belongs to pivot t and names only rows pivoted later or never, each once; U row t holds
  its pivot once and otherwise positions pivoted later or never; the flags, queues and scatter
  are clean at the end.
- **The whole factorization is the dense elimination with the same pivots, bit for bit**: every
  pivot, multiplier and U row, the counts and what is left active (`g4Replay`, my own dense code).
- **Threshold**: 5,087 searched pivots in the wider run, each at least 0.1 of its position's
  largest entry (weakest exactly 0.1). Multipliers of a step that updates: at most 10.0.
- **Row singletons have no threshold** (LU-02's rule, as step 5 noted): multipliers to 146,962 on
  my bases. They update nothing, so they bring no growth; the backward error in point 2 includes
  these bases.
- **No usable singleton is ever left to the search** (checked before every searched pivot): the
  queues miss nothing.
- **The miss is the drops and rounding**: |B − L·U − active − (sum of the drops)| is at most 0.1
  · (pivots + 1) units of the rounding of one operation; the miss itself at most 6.1e-15 of the
  largest entry of B.
- **The count is the rank by the rule**: equal to the rank of my dense elimination with complete
  pivoting wherever that rank does not hang on the tolerance (52 of 66, 90 of 126), between its
  two ranks (floor × 100, floor / 100) elsewhere. Wider run: the same on 960 bases.
- **Short of m**: nothing usable is left; as many rows as positions are left; complete pivoting
  with the same floor is short too. **The pivots taken are a valid partial factorization**: the
  positions left, replaced by the logical columns of the rows left (ascending, paired), give a
  basis that factors: 124 of 124 at once. Wider: 625 of 626; the one is of mixed magnitudes and
  needs a second round.

Tests: `theFactorsOfTheReviewersBasesAreTheDenseEliminationWithTheSamePivots`,
`aCountShortOfMIsTheRankByTheRuleAndTheRepairFactors`, `theEdgesFactorAsTheRuleSays`,
`basesOfOrderFourThousandAreFactoredCompletely`.

### 2. Against the dense LU: sound, less accurate than `DenseLU` by a factor of up to 44

104 bases factored completely (the 40 of step 6's family, rebuilt, and 64 of mine), each solved
both ways (B·x = b and the transposed system) through my own dense expansion of the factors and
by `DenseLU`:

- the two solutions differ by at most 21 · condition · ε: within the conditioning's allowance;
- **backward error through the sparse factors: at most 1.6e-14; through `DenseLU`: 3.7e-16**;
- growth (largest entry of |L|·|U| over the largest of B): up to 260; 189 on the basis with the
  worst backward error, which is one of the group's own family (seed 46025, m = 104).

That is the price of the threshold 0.1 and is far inside the 1e-8 of rows LU-05.3 and LU-05.5.

The 7 bases of step 5: the sparse factors are backward stable on them (2.1e-16, the same as
`DenseLU`'s), their condition estimates are 1.2e12 to 4e17. `DenseLUBasis` compares the pivots of U
with the largest entry of U, §5.2 compares a position with the largest entry of B: two rules, and
finding 1 is the same difference the other way.

Tests: `theSolveThroughTheFactorsIsTheDenseSolveToTheConditioningsAllowance`,
`theBasesTheDenseBasisRefusesAreFactoredBackwardStable`.

### 3. Determinism: sound; the limit is F3's, seen in the rows

102 bases (65 complete, 37 short), through `init(basic:lp:)`:

- The problem's columns in another order, the basis naming them back: every record the same, in
  order (102 of 102).
- The entries of each column stored in another order (3 orders each): **complete bases: the same
  factors bit for bit** (195 of 195). Short bases: count and fill ratio the same in 111 of 111; in
  8 of 111 other pivots and **other rows left** (never other positions).
- Not wider than F3 in kind: count and fill ratio never moved. One thing to add to it: through
  the initializer a row is always in ascending position, so the order F3 names cannot vary; what
  can vary is the order of the rows in a position's list, and then it is the row LU-06 pairs that
  changes. `CompiledLP` keeps the rows of a column sorted, so a real caller does not reach it.
- The basis positions permuted and named back: the same count (102 of 102), other factors in 50:
  the ties go to the lower index, as §5.2 says.

Test: `theFactorsDoNotDependOnTheOrderOfTheProblemsColumnsOrOfTheirEntries`.

### 4. Cost: the three known findings together

Release numbers come from a standalone copy of the same source text compiled with `swiftc -O`
(counters under `#if`, none left in the tree); `factorize` alone, best of 3, on a loaded machine.
"Work" is the entries the elimination must visit (nonzeros of B, of L and U, the update walks);
"extra" is what the three findings add (row-singleton search, the scan over m, the entry reads
of `columnMax` and the search).

| order | basis | nnz(B) | fill | factorize | dgetrf | work | row-singleton search | scan | entry reads | extra / work |
|---|---|---|---|---|---|---|---|---|---|---|
| 1,000 | no nucleus | 2,093 | 1.00 | 0.1 ms | 7.5 ms | 4,186 | 0 | 0 | 0 | 0 |
| 1,000 | nucleus 100, sparse | 2,462 | 1.39 | 0.5 ms | 25 ms | 22,866 | 1,089 | 99,000 | 175,718 | 12 |
| 1,000 | nucleus 300, sparse | 3,056 | 3.00 | 10.5 ms | 7.9 ms | 250,921 | 981 | 299,000 | 3.16 M | 14 |
| 1,000 | nucleus 300, filling | 4,800 | 7.34 | 75 ms | 6.9 ms | 3.40 M | 1,470 | 299,000 | 41.6 M | 12 |
| 1,000 | nucleus 300, dense | 91,844 | 1.00 | 160 ms | 24 ms | 18.2 M | 23,581 | 299,000 | 108.5 M | 6 |
| 2,000 | nucleus 100, 3 long rows late | 11,553 | 1.08 | 2.6 ms | 161 ms | 39,429 | 4.39 M | 198,000 | 194,501 | 121 |
| 2,000 | nucleus 300, dense | 94,058 | 1.00 | 128 ms | 162 ms | 18.2 M | 62,375 | 598,000 | 108.5 M | 6 |
| 5,000 | no nucleus | 10,400 | 1.00 | 0.4 ms | 3.17 s | 20,800 | 0 | 0 | 0 | 0 |
| 5,000 | nucleus 100, sparse | 11,321 | 1.08 | 1.4 ms | 3.54 s | 38,584 | 7,010 | 495,000 | 160,358 | 17 |
| 5,000 | nucleus 100, 3 long rows in the nucleus | 29,185 | 1.03 | 62 ms | 2.63 s | 93,133 | 30.5 M | 495,000 | 475,532 | 338 |
| 5,000 | nucleus 300, dense | 100,770 | 1.00 | 106 ms | 1.63 s | 18.2 M | 184,041 | 1.50 M | 108.5 M | 6 |
| 20,000 | no nucleus | 41,879 | 1.00 | 2.3 ms | not run | 83,758 | 0 | 0 | 0 | 0 |
| 20,000 | nucleus 100, sparse | 44,167 | 1.02 | 4.1 ms | not run | 104,807 | 51,908 | 1.98 M | 166,643 | 21 |
| 20,000 | nucleus 300, sparse | 44,889 | 1.15 | 25 ms | not run | 386,120 | 33,178 | 5.98 M | 3.41 M | 24 |
| 20,000 | nucleus 300, filling | 46,868 | 1.67 | 75 ms | not run | 3.60 M | 47,953 | 5.98 M | 39.6 M | 13 |
| 20,000 | nucleus 300, dense | 133,959 | 1.00 | 191 ms | not run | 18.3 M | 746,445 | 5.98 M | 108.5 M | 6 |
| 20,000 | nucleus 100, 3 long rows late | 116,114 | 1.01 | **0.40 s** | not run | 247,728 | **481 M** | 1.98 M | 192,191 | 1,952 |
| 20,000 | nucleus 300, 3 long rows in the nucleus | 116,515 | 1.07 | **0.61 s** | not run | 753,139 | **488 M** | 5.98 M | 6.60 M | 664 |

All 86 rows: `scratch/harness/timed.log` and `counted.log`.

- **Together, per basis:** nothing where singletons take everything; 6 to 25 times the
  elimination's own work wherever there is a nucleus; up to 1,950 times where long rows are taken
  by row singletons.
- **Which one where:** the entry reads (LU-03) with any nucleus, most of the time of a filling or
  dense one (35 to 190 ms); the scan over m (LU-03) on a small nucleus in a large basis (5.98 M of
  about 10 M visits at order 20,000, nucleus 300); the row-singleton search (LU-02), square in the long row, the only
  one that reaches a large time: **0.40 to 0.79 s at order 20,000 against 4 to 25 ms without the
  long rows.** Step 3's growing lists: at most 873 stale namings of 16,702: nothing here.
- **Against the dense LU (LU-08):** slower only at order 1,000 with a nucleus of 300 that fills or
  is dense (52 to 160 ms against 7 to 24 ms); 1.3 to 3 times faster at 2,000 on the same; 15 to
  8,000 times faster at 5,000.

### 5. Open choices and F1 to F5

1. `scatterLoaded`: as step 1's review (safe).
2. `eliminate` returns `Bool`, has a floor: as step 2's review (safe).
3. Queues written once, at the end: as step 2's review; and no usable singleton reached the
   search on any basis of mine.
4. Fill appended without a search: as step 3's review (its cost finding).
5. with 6 and 7, **one recommendation**: take HiGHS's rule, made no harsher on small entries. An
   entry that existed is dropped when the update leaves exactly zero or less than
   `dropTolerance · min(1, |entry before|)`; fill is kept unless it is exactly zero. It never
   drops what HiGHS's absolute test keeps and equals it for entries of magnitude 1 and above; it
   is step 4's proposal with its second half. **Measured as a mutant, not built:** on my 66 bases
   the factors are bit for bit those of today; **6 existing tests turn red and need new pins**
   (`fillBelowTheDropToleranceIsNotAppended`, `everyStepIsTheStepWrittenASecondTime`,
   `theFactorsMissBByTheSumOfTheDropsAndNothingElse`, `unusualArgumentsNeitherTrapNorSpin`, and
   step 4's two pins made for this, `theFalseSingularStartsWhereTheEntriesReachTheDropTolerance`
   and `aToleranceRelativeToTheLargestEntryStillDropsInASmallColumn`), 1 of mine (its replay holds
   today's rule), and **2 open findings turn green** (F2's and step 4's). One of my 124 singular
   cases then needs a second repair round. Two others measured and not recommended: relative to
   the larger operand (9 existing tests red, both findings green); relative to the largest entry
   of B (2 red, F2's green, step 4's finding stays red, and the miss on my bases grows from
   1.2e-15 to 9.8e-15 of the largest entry).
8. No default arguments: as step 5's review.
9. `fillRatio`: as step 5's review (its comment finding).
10. A second `factorize`: sound. The flag protects the count and the fill ratio; a second call
    with other arguments returns the old count and changes nothing, also after a short count
    (pinned by `factorizeStopsWhereNoPivotIsLeftAndRunsOnce`; the mutant I thought of there is
    killed by it). What it costs: a caller who asks again with a looser tolerance is not told that
    nothing ran.
11. Non-finite input: a caller sees a count and nothing else. An infinity in B: 0 pivots, because
    the floor is infinite, so every position is left and LU-06 would replace the whole basis. A NaN
    in B: short of m, or m with a NaN in U (step 5's finding). Both are pinned by
    `anEntryThatIsNotFiniteIsNeverAPivot`. `Compile` refuses such coefficients (step 5), so only an
    overflow gets here. LU-05.1 is the place for one check of the factors.
12. Tests in `SparseLUTests.swift`: as step 5's review.
13. Seed once: sound. Seeding once is complete (point 1: no singleton left to the search);
    seeding every turn would cost m per step.

F1: as step 5's review (confirmed). F2: as step 4's review (confirmed, medium). F3: as step 5's
review; point 3 adds the rows. F4: as step 1's review (confirmed). F5: as step 5's review and
LU-02's red test.

### 6. The two changed LU-02 primitives: confirmed

`group.diff` has one hunk in `SparseLUTests.swift`, additions only, 0 lines removed; its first
1,603 lines are kit LU-04.5's. `ReviewLU01Tests`, `ReviewLU02Tests`, `ReviewLU03Tests` fail in
exactly the 7 tests their reports name (1, 3, 3), and `SparseLUTests` is green (75).

One thing seen on the way: LU-02's `rowSingletonsCostTheSquareOfALongRow` came out **green once in
19 runs** of mine, on a loaded machine, in a run that cannot touch it. It is a ratio of two times
with the bound 8 (24.5 in a quiet run). A finding kept as a failing test should not flicker.

### 7. Step 6's test

- **It meets its row as worded**: 40 matrices of order 4, 8, …, 160, the densities of
  `randomBasesMatchDenseSolve` by size, the product equal to B to 1e-10 of its largest entry
  (measured 5.3e-15), the fill ratio finite and at least 1 (1.0 to 4.24). It asks more: m pivots,
  L unit lower and U upper triangular in the pivot order. 32 of the 40 have multipliers, 27 fill.
- **`denseProduct()` is independent**: its own code, L and U formed dense by the index t of the
  pivot. The two mutants that change only the order of the etas (all reversed; two neighbours
  swapped) are killed by `theFactorsReconstructTheBasis` itself. It does not read an eta's
  `pivotRow`, which LU-05.2 will: the mutant that writes another row there passes this test and
  is killed by 21 others.

## Mutants

One source with a switch in the tree, then put back: `cmp` with `scratch/SparseLU.swift` and
`scratch/Constants.swift` is clean, and the restored tree was rebuilt before the final run. Run
against `SparseLUTests`, `SparseLUFindingTests` and every review suite (154 tests).

| # | Mutant | Whole suite with the step reviews | Mine |
|---|---|---|---|
| 1 | the etas reversed at the end of `factorize` | killed (13 tests, `theFactorsReconstructTheBasis` among them) | killed |
| 2 | two neighbouring etas swapped | killed (12, the same one among them) | killed |
| 3 | pivots, etas and U rows reversed together | killed (11; in step 6's test by its shape checks) | killed |
| 4 | `largest` follows the active matrix | killed by one test, through an infinity | killed |
| **8** | **`largest` follows the finite growth of the active matrix** | **survives** | **killed** by `theFloorIsThatOfBAlsoAfterAnEntryHasGrownPastItsLargest` |
| 5 | the singleton phase only before the first step | killed | killed |
| 7 | the search asked without the floor | killed | killed |
| 9 | the step queues no row singleton | killed | killed |
| 10 | the step queues no position singleton | killed | not by mine |
| 11 | the threshold halved | killed | killed |
| 13 | the drop tolerance of the call ignored | killed | not by mine |
| 14 | the eta of an updating step names another pivot row | killed (21, not by step 6's test) | killed |
| 15 | the singleton phase without the floor | killed | killed |

One survivor of 13, killed. Mutants 6, 16, 17, 18 are the drop rules of point 5, measurements.

## What LU-05, LU-06 and LU-08 inherit

- **LU-05.** `pivots[t]`, `lEtas[t]`, `uRows[t]` in the pivot order, `lEtas[t].pivotRow` equal to
  `pivots[t].row` on every basis. **A U row holds its pivot's own entry, at any slot**: the sums of
  LU-05.3 and LU-05.4 must leave position j_t out (the Lean model S5 does). Nothing maps a
  position to its pivot step. Nothing in an eta or a U row is sorted. A count of m can come with a
  NaN or an infinity in the factors (step 5's finding).
- **LU-06.** Short of m: as many rows as positions are left and nothing usable among them; the
  pairing of LU-06.1 repairs at once on 124 of 124 (625 of 626 wider), so the repair must allow a
  second round. Which rows are left can depend on the order inside a position's list (point 3).
- **LU-08.** The cost table. Finding 1: the sparse and the dense rule for "singular" differ both
  ways on spread magnitudes. Accuracy: backward error up to 1.6e-14 against 3.7e-16, growth to 260.

## What I did not check

- No release build of the package: the release numbers are from a standalone copy of the same
  source text. No basis of a real model: every basis is generated.
- I did not open the HiGHS source: what it does is from the author's and step 4's reports.
- Whether an unscaled basis reaches the type (finding 1): step 4's statement, not checked again.
- The repair of finding 1 is not built or measured. The recommended drop rule is measured on the
  sparse LU tests only, not in a solve.
- Orders above 20,000, a nucleus above 300, `dgetrf` above order 5,000. The timings are from a
  loaded machine.
- The rest of the Numerics target and the other targets: I ran the sparse LU and review suites
  (154 tests; red on the restored tree in the 16 known tests and my 1).
- Lean was not compiled (by the brief).

I changed no file of the owner's checkout and did not read it. In the frozen tree I added one test
file; `SparseLU.swift` was edited for the mutant runs and put back byte for byte. No sub-agent, no
`git` command that writes, nothing downloaded, no background job left.
