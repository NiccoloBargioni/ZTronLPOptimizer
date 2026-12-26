# Review of step TRE-02.2 (`DualProofRow`, `fromRay(_:lp:)`)

Reviewer: claude-opus-5-6. Tests: `tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step2Tests.swift`
(15 tests, 7 s in debug), output `review.log`: 2 red (the findings), 13 green. All names used
exist in kit TRE-02.8 (read, not built there).

## Findings

**No critical, no high.**

**1. Medium. "For any y for which it exists" and "the exact one up to about one unit in the last
place of each number" are false once terms cancel over about 32 decades.**
`Sources/ZTronLPBranchAndBound/DualProofPool.swift`, comment of `fromRay` lines 28-29 and 44-46,
code lines 60-83. RAN: `theRowOfAnyMultipliersHoldsAtAFeasiblePointWhateverTheirSpan`.
`CompensatedSum` keeps its low part in one double: what lies below 2^-106 of the largest term is
lost, by another amount in p than in ρ. Five equations x = 3 and w >= 1 with multipliers
(2^106, 2^53, -1.5, -2^53, -2^106, 2^17): exact row -1.5x + 131072w >= 131067.5; stored
-2x + 131072w >= 131068, which the feasible point (3, 1) misses by 2 (allowed 2.6e-4 by the brief's
measure, 1.3e-4 by step 3's relaxation). `farkasCheck` certifies this ray at the node w = 0
(value 131068, noise 27744), so step 6's check does not stop it.
Why not critical: it takes multipliers that no engine was seen to give. The error is about
u²·Σ|y_i·b_i|; to reach 1e-9 that sum has to be about 1e23. The 446 engine rays measured here have
a largest multiplier between 0.125 and 1.
Smallest repair: the sentence ("to about u²·Σ|terms|, on top of one rounding"). In code: `nil` when
(2·terms·u)²·Σ|y_i·b_i| (the second-order term `farkasCheck` already computes) exceeds
1e-9·(1 + |ρ|), and the same for each p_j against 1e-12 of the largest coefficient.

**2. Low. Two theorem names that do not exist.** Same file, line 32 (`R3_with_cuts`) and line 34
(`R3b`). RAN: `theCommentOfFromRayNamesTheoremsThatExist`. `DualProofs.lean` has `R3b_with_cuts`,
`R3b_rho_without_cut_cuts_a_point` and `R3b_cut_multiplier_instance`. Later kits do the same
(read, by search in kit TRE-02.8): `R4_clean`, `R4b`, `R4c`, `R4d_cutoff_bounds_fail`, `R4f_relax`,
`R4h_cleaned_may_not_close` are not theorems of the file; it has `R4a_drop`, `R4d_missing_bound`,
`R4c_wrong_end`, `R4e_cutoff_bound_breaks_enumeration`, `R4b_relaxation`,
`R4g_cleaned_row_may_not_close`. Repair: the names.

**3. Low (a gap in the tests, closed by the confirmation suite, so no red test). The step's tests do
not hold the rule they are named for.** RAN: 10 of 11 mutants leave the 7 tests of
`DualProofTests` green (table below). The one that matters is mutant 8, a negative multiplier that
reads the LOWER bound where there is one: it gives rows that cut feasible points on >= and ranged
rows, and `theRowOfAnyMultipliersHoldsAtEveryFeasiblePoint` stays green, because its models have no
ranged row and its multipliers never stand on the wrong side of an inequality. Whether a test of a
later step catches it I did not check. Repair: take over the confirmation tests.

## The author's first finding, in numbers at this step (known, not counted)

RAN: `theOptimumOfASearchCanMissTheRowOfARayByMoreThanOneTolerance`. Pure integer model, x and w
binary, z1..z3 in [0, 1000], rows z1-z2-0.002x >= r, z2-z3-0.002x >= r, z3-z1-0.002x-w >= r with
r = -0.002+8e-8, objective -x-0.5w. The point x = 1, w = 0, z = 0 misses each row by 8e-8, is admitted
at 1e-7, and the search (no option on) returns it: -1. The engine's own ray at the node w >= 1 is
(16, 16, 16) and its row is -0.096x - 16w >= -0.09599616 (plus terms of 1e-15 on z): the point
misses it by 3.84e-6, more than one tolerance even in the row's largest coefficient (1.6e-6).
Read with one tolerance the row says x <= 1 - 3.9e-5, for an integer x <= 0. So this row, in the
pool, excludes the optimum the plain search returns.
What I can NOT say: that a search with `dualProofs` on returns 0 here; the pool is not in my tree.
And a limit on its weight: with -300w for the objective the search WITHOUT any option returns 0
itself, although the point with -1 is admitted. Points feasible only by the tolerance are not found
reliably today either. The whole-group reviewer can run both models as they stand.

## Found sound (each a green test)

- **Valid for any y** (`theRowOfAnyMultipliersHoldsOnThreeHundredModels`): 300 integer models with
  equations, >=, <=, ranged and free rows; dense, sparse, huge (1e14), tiny (1e-13), 12-decade and
  40-decade multipliers of both signs; 3,702 feasible points, 1,588 rows (752 with a zeroed
  multiplier), 212 refusals. No miss (worst 9.1e-8 of the allowance), every refusal and no other as
  the rule written a second time predicts, p and ρ both equal to the exact values of the ZEROED
  multipliers to 1 unit in the last place; columns ascending, no duplicate, no stored zero,
  `usesCutoff` false, `lastActive` 0.
- **Rounding of ρ** (`theConstantIsFarInsideTheRelaxation`): 2,000 cases, 20 rows, whole bounds to
  1e6, |y| over 12 decades, half with near-cancelling pairs. Worst ρ_computed - ρ_exact 1.2e-4 (on
  large constants), at most 1.07e-7 of 1e-9·(1 + |ρ|): seven decades of room. A plain sum would pass
  that margin 1.3e5 times over. Nothing is rounded outward in `fromRay`; its comment says so.
  Read, not run: the rounding of the p_j is not covered by that margin when columns are very wide
  (p of size 1 at x of size 1e10 is off by about 1e-6); the comment claims no more, but step 3's
  "pays for the roundings of the sums that made it" does.
- **Negligible** is relative to the largest multiplier, the threshold 1e-9 included, at scales 2^-900
  to 1e12; free rows take neither sign (`negligibleIsRelativeAndTheThresholdIsIncluded`).
- **Missing** means ±infinity only. ±1e20 and the largest double are numbers (the MPS and LP readers
  turn 1e20 into infinity before a `CompiledLP` exists); overflow in ρ or p gives `nil`
  (`largeBoundsAreNumbersAndOverflowRefuses`).
- Ranged rows and equations, wrong length, not finite, no rows, all-zero y, the specification's
  example and each multiplier alone by hand.
- **Rays of the engine** (`theRowsOfTheEnginesRaysHoldAndCloseTheirNodes`): 446 rays on 40 models, both
  methods, all certified; every one gives a row, valid at every enumerated point, violated on its
  node's box, gap equal to the check's value.
- **Cut rows** (`aRayOnACutRowIsReadWithTheCutsRow`; the author had not run one): an LP with a clique cut
  appended by `appendingRows`, a node infeasible only through the cut: the row holds at every
  integer point; the ray against the LP without the cut gives `nil`. The caller (read, kit TRE-02.6
  and `BranchAndBound.swift`): `TreeSearch.lp` is `searchLP`, the cut loop's LP, and the workers are
  made on the same one, so nothing is shortened.
- `largestActivity` is never "not a number" on boxes with missing bounds.

## Mutants (one build, switched by an environment variable)

| # | Mutant | `DualProofTests` | killed by (confirmation suite) |
|---|---|---|---|
| 1 | ρ by a plain sum | green | `bothSumsAreCompensated`, 2 more |
| 2 | p by a plain sum | green | `bothSumsAreCompensated`, 1 more |
| 3 | negligible absolute, 1e-9 | green | `negligibleIsRelative…`, 1 more |
| 4 | `<` for `<=` at the threshold | green | `negligibleIsRelative…` |
| 5 | coefficients up to 1e-9 left out | green | `aSmallCoefficientIsStored`, 2 more |
| 6 | overflow in p not refused | green | `largeBoundsAreNumbers…` |
| 7 | overflow in ρ not refused | green | `largeBoundsAreNumbers…` |
| 8 | negative multiplier reads the lower bound if there is one | green | `aRangedRowIsRead…`, `theExampleByHand`, 300 models |
| 9 | p from the unzeroed y | RED | `negligibleIsRelative…`, 300 models |
| 10 | `lastActive` 7 | green | `theExampleByHand`, 300 models |
| 11 | every negligible multiplier zeroed in p, not in ρ | green | `aRangedRowIsRead…`, 2 more |

`theOptimumOfASearch…` was red in these runs, on the unchanged code too: a premise of mine (the cost
-300) that I then corrected; it is counted for no mutant.

## State of the tree

`DualProofPool.swift` and `NodeLPStrategy.swift` equal `scratch/` (`cmp`); `Sources` equals the kit's files.
After that the final run was made and `DualProofTests` passes (7 of 7). No job left.

## Not checked

- Any search with the pool, cleaning or `tightenExtra` (steps 3 to 8 are not in this tree).
- Mixed models; a real cut loop feeding a search with `dualProofs`; engine rays on corpus models, whose
  multipliers may span more than the 446 seen here; the release build; the cost on a large model.
