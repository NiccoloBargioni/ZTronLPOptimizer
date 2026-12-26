# Review of step LU-05.4 (`solveUTranspose`, the Uᵀ part of `btran`), this step alone

Reviewer: claude-opus-5-6. Tree: `step4/tree`, debug builds (one release measurement, on a copy
of the four solve functions outside the package). Test file:
`tree/Tests/ZTronLPNumericsTests/ReviewLU05Step4Tests.swift`: 6 tests, all green, one suite
(`ReviewLU05Step4ConfirmationTests`); there is no finding suite. Output: `review.log` (0.41 s in
the tests; 4.9 CPU seconds for the whole command). Lines are those of
`tree/Sources/ZTronLPNumerics/SparseLU.swift` after step 5.

## Findings

No critical, high or medium finding.

1. **Low, as step 2.** Line 824: the function is internal, the row says private (open choice 4;
   the author's G3). The doc says why. No test, as the brief asks.

Two remarks, not findings:

- The doc (lines 811-820) does not say that a U row is applied also when its v_t is zero.
  `solveL`'s doc says it of an eta, with the reason (the sign of a zero, the NaN of 0 · ∞). No
  test of the group pins it here (mutant 4). It matters when LU-18 adds the sparse kernels, which
  will pass over zeros. One sentence is enough. My test pins the behaviour.
- "`c[j_t]` holds ... u_t · v_t up to the rounding" (line 813) is about the pivots that were
  divided. For a skipped zero pivot c[j_t] keeps what was there (−1 in the author's own test)
  while u_t · v_t is 0. It cannot happen after `init(basic:lp:…)`, and the next paragraph covers
  the skip.

## Checked and found sound

- **The row, as worded** (read, and ran its test): the three assignments are the row's, in its
  order. "To 1e-14 on the 4 × 4 hand example" is met. In that example row ≠ position at every
  step, so the test does pin the index space: mutants 2 and 3 are killed by it alone.
  What it cannot see: its row-to-position map is its own inverse (0 ↔ 3, 1 ↔ 2). On the 36
  `mixedBasisCases` only 421 of 2,432 pivots have row ≠ position (measured; the 40 matrices of
  LU-04.6 were not counted).
- **The general pivot order, exactly**
  (`aKnownSolutionComesBackExactlyWhenRowsAndPositionsAreUnrelated`): 100 hand-written U of
  order 3 to 40, row order and position order drawn apart, whole entries, pivots a power of two,
  c = Uᵀ·v formed by my own dense expansion. v comes back equal, by row, and c[j_t] = u_t · v_t
  exactly. At least 90 of the 100 pairings are not their own inverse.
- **Through the initializer** (`theEquationsHoldOnBasesWithShuffledRows`): 100 bases of order 4
  to 60 with shuffled rows, 2,987 of 3,084 pivots with row ≠ position, every U with entries off
  the pivot. Largest miss of one equation: 1.75e-16 of the sum of the magnitudes of its terms.
- **Open choice 11**: the doc is true about c (exact test above; also after `btran` was added).
  `btran` does not read c after the call: it swaps the vector away (read).
- **Allocations**: 1 per `btran` and 1 per `solveUTranspose`, optimized, at m = 40, 160 and 640
  (counted with `malloc_logger` on a copy of the source text compiled with `-O`). There is no
  second one for the permutation: v is written by row directly, and the swap allocates nothing.
  Unoptimized, it is about one per entry (unspecialized iterators), so times or allocation counts
  of a debug build say nothing about the solve.
- **Cost**: one visit per U entry plus m (read), as §5.3 and §5.7 say.
- **The zero pivot**: v_t = 0 and w[i_t] stays 0, also for −0; the row takes nothing from c.
  Unreachable after `init(basic:lp:…)` (`canBePivot`, read). A *small* pivot is divided by:
  exact at 2^-30, 2^-60 and ±2^-500 (`aSmallPivotIsNotTakenForAZeroOne`).
- **An infinity or a NaN in a U row**: no trap, not hidden
  (`aURowIsAppliedAlsoForAZeroResult`). A c that is not finite: the author's test. I found no NaN
  made from finite input short of an overflow.
- **Factors short of m, no pivot at all, m = 0**
  (`factorsShortOfMLeaveZerosInTheRowsWithoutAPivot`): rows without a pivot give 0, c in a
  position without a pivot keeps what the rows left there, no trap.
- **Wrong length**: the precondition; the exit test of `btran` (step 5) goes through it.
- **Nothing before the group changed**: `kits/base` against `LU-05.5` only adds code and rewrites
  two comment lines; no line of the older tests is changed or removed. The whole
  Numerics target: 239 tests, 12 red, all of them the known ones; `SparseLUTests` green (94).
- **Elsewhere**: the comments of the three constants are not touched by this step. The doc's
  reference to the proofs (S4; S5 (a) in the general order) is right: `gUTpass` keeps two vectors
  as the code does.

## Mutants (all ran: one instrumented build, chosen by an environment variable)

| # | Mutant | `SparseLUTests` | Mine |
|---|---|---|---|
| 1 | the pivot's own entry not passed over | killed (`theUTransposePartInvertsUTranspose`, `theUTransposePartSkipsAZeroPivot…`) | killed |
| 2 | `w[j_t]` for `w[i_t]` | killed | killed |
| 3 | `c[i_t]` for `c[j_t]` | killed | killed |
| 4 | pass over the row when v_t = 0 | **survived** | killed (`aURowIsApplied…`) |
| 5 | skip a pivot below 1e-9 | **survived** | killed (`aSmallPivot…`) |
| 6 | zero pivot not skipped | killed | killed |
| 7 | stop at a zero pivot | killed | killed |
| 8 | u_t from the U row's entry, not `pivots[t].value` | killed | survived |
| 9 | t = m…1 | killed | killed |
| 10 | c · (1/u) for c / u | **survived** | killed (`aPivotIsDividedBy…`) |
| 11 | length `>= m` accepted | killed (exit test of `btran`) | survived |
| 12 | v_t written into c[j_t] too | killed | killed |

Mutant 1 leaves v right and spoils only c, so it is seen only by the checks of what c keeps;
`btran`'s result does not change. Mutant 5 is the one that would matter: it returns 0 for a row of
a healthy basis of small entries. Mutant 10 changes last bits only, except for subnormal pivots.

`SparseLU.swift` was put back: `cmp` is clean against `scratch/SparseLU.swift` and
`kits/LU-05.5`; `Constants.swift` was not edited. The tree was rebuilt before the final run.

## Not checked

- No release build of the package, no timing, no order above 60 in my family, no corpus basis.
- An overflow inside the solve on finite input (entries or c near 1e300).
- A U row that names a position twice (the build and the fill do not make one; read only).
- G1 and G2 do not fall in this step. HiGHS was not consulted. No Lean was run.
- The lint of my file (the tree has no `.swift-format` configuration).
