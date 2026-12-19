# CUT-08.1 to CUT-08.5: the author's report (Fable 5.2 · high; 175,878 tokens, 26 tool calls, 23.4 minutes)

CUT-08.1 to CUT-08.5: built, tested, all five kits delivered. Nothing committed, nothing downloaded, no other agents, nothing read or written in /Users/admin/Documents/ZTronLPOptimizer. Total 22 minutes (12:37 to 12:59).

FINAL STATE (scratch copy /private/tmp/claude-501/s/496794050816/scratchpad/pkg)
- `swift build --build-tests -Xswiftc -warnings-as-errors`: complete, 0 warnings.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: green, 215 tests (192 + 23 of mine).
- `CutReviewFindingTests --no-parallel`: unchanged, 54 tests failing, 79 issues.
- `bash Scripts/lint.sh`: exit 1 with its two `lint:` lines, both about Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift (C3 and C6). The log also carries the C3 listing, which names Sources/ZTronLPNumerics/Sparse.swift:329 as an occurrence, not a failure. I did not run the lint before my change to compare.
- Code: /private/tmp/claude-501/s/496794050816/scratchpad/pkg/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift
- Tests: /private/tmp/claude-501/s/496794050816/scratchpad/pkg/Tests/ZTronLPBranchAndBoundTests/CutTests+Knapsack.swift
- Kits: /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-08.1/ … CUT-08.5/, each with files/ (the two files as they stand after that step), red.log, stub.diff, green.log; CUT-08.5 also findings.log, build.log, lint.log.
- I also wrote into the group folder /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-08/: `gen/` (the two generator scripts, run.sh, the nil stub, the unfiltered logs) and `.start`. The brief did not name that folder for writing.

WHAT WAS BUILT
`struct KnapsackRow: Sendable` (top level; `items: [(column: Int32, weight: Double, complemented: Bool)]`, `capacity`) and
`KnapsackCoverCuts.knapsackRow(row i: Int, upperSide: Bool, lp: CompiledLP, bounds: GomoryCuts.Bounds? = nil, integer: [Bool]? = nil) -> KnapsackRow?`
plus `KnapsackCoverCuts.productUpward` (a product rounded upward for factors of either sign; `Tableau.productUpward` is for non-negative factors only). The doc comments cite K1, K2, K3, K4, K5, K6 and K8 by name.

PER STEP
I wrote the five steps in one pass (about 8 minutes for all code and tests) and cut them into stages, so I cannot give honest writing minutes per step. Each red/green pair took about 1 minute to run.

| Step | Tests (cumulative) | Red run | Against |
|---|---|---|---|
| 08.1 | 4 | 4 tests failed, 5 issues | a function answering nil |
| 08.2 | 8 | 4 failed, 4 issues | step 1 code |
| 08.3 | 11 | 5 failed, 18 issues (3 new + 2 rewritten) | step 2 code |
| 08.4 | 18 | 7 failed, 13 issues (all 7 new) | step 3 code |
| 08.5 | 23 | 7 failed, 13 issues (5 new + 2 rewritten) | step 4 code |

Every nil-expecting test carries a contrast case in the same test, so none passes against the stub by accident.

- 08.1 (upper side over binaries): `aPureKnapsackIsExtracted`, `theItemsAreTheRowsColumnsInTheirOrder`, `aStoredZeroIsNoItemAndNeedsNoBound` (a stored 0 on a free continuous column), `anUpperSideWithoutABoundGivesNoRow`.
- 08.2 (lower side negated): `bothSidesOfARangedRowAreExtracted`, `aRowWithOnlyALowerSideGivesOnlyThatRow`, `anEqualityRowGivesTwoRows`, `aLowerSideWithoutABoundGivesNoRow`.
- 08.3 (complementing): `negativeCoefficientsAreComplemented`, `theCapacityTakesEveryComplementedCoefficient` (both sides), `theCapacityIsRoundedUpward` (0.1 + 0.7: nearest is 0.7999999999999999, below the exact sum; expected 0.8).
- 08.4 (substitution): `aBoundedContinuousColumnIsSubstituted`, `anUnboundedColumnSkipsTheRow` (both signs, both missing sides), `eachSignOfTheCoefficientTakesItsOwnBound` (both sides), `anIntegerColumnWithOtherBoundsIsSubstituted` ([0, 3]), `aBinaryFixedByTheBoundsHandedInIsSubstituted` (fixed at 1, at 0, and a NaN bound), `aSubstitutedProductIsRoundedUpward`, `theOtherBoundWouldCutOffAFeasiblePoint` (K8).
- 08.5 (the three nil reasons): `rowsWithoutACoverAreSkipped`, `aRowWithoutABinaryLeftGivesNoRow`, `aNegativeCapacityGivesNoRow` (−1 nil, 0 a row), `weightsThatSumToAtMostTheCapacityGiveNoRow` (equal nil, one unit above nil, one unit below a row), `theKnapsackRowHoldsWhereTheProblemRowDoes`.
- The generated test: seed 0x0805, 300 rows, both sides, integers and halves. It compares each result with the row worked in the test in scaled integers, and checks `Σ w·x̂ ≤ capacity` at every 0/1 point and bound corner that satisfies the side. Its non-vacuity floors (≥ 80 rows returned, ≥ 400 points) come from the first run's counts (98 and 446), not from derivation; I lowered the points floor from a guessed 500 after that run.

FOUND WRONG IN THE ROWS AND THE BRIEF (reported, not worked around)
1. **Row CUT-08.4's "done when" contradicts row CUT-08.5.** `3x + 4y + w ≤ 9`, w in [1, 5], gives the knapsack row `3x + 4y ≤ 8` (K7b), but 3 + 4 = 7 ≤ 8, so the finished function returns nil for it. "Gives capacity 8" holds only until step 5. In kit 4 the test expects the row's example as written. In kit 5 it expects nil for that example and shows capacity 8 on `3x + 4y + 2z + w ≤ 9` (9 > 8), with a comment saying so.
2. **The K8 example has the same problem.** `3x + w ≤ 4` gives `3x ≤ 3`, and 3 ≤ 3 is nil after step 5, so "the point satisfies the row returned" cannot be checked on it. Kit 4 checks it as asked. Kit 5 expects nil there and checks the same fact on `3x + 2y + w ≤ 4` (weights 3, 2, capacity 3, point x = 1, y = 0, w = 1; the other bound gives −1).
3. **Row CUT-08.2's interim state breaks the struct's invariant.** After steps 1 and 2 a returned row can have weights below 0. The kit 1 and 2 doc comments say so.
4. **For CUT-09, not mine:** this function does not certify a cover. Whoever takes one must establish `Σ_C w > capacity` without rounding the sum upward, or a rounded sum could claim a cover that is not one. A capacity of exactly 0 with items is also returned (every single item is then a cover).

TESTS REWRITTEN (none deleted)
- At step 3: `bothSidesOfARangedRowAreExtracted` and `anEqualityRowGivesTwoRows`. The step 2 forms expected the lower side as weights −1, −1, −1 with capacity −2, and −3, −4, −5 with capacity −7. From kit 3 on the same negated rows come back complemented: weights 1, 1, 1 with capacity 1 (K7c), and 3, 4, 5 with capacity 5. Each comment records the earlier expectation.
- At step 5: the two in findings 1 and 2 above.

CHOICES WHERE THE ROWS WERE SILENT (reading not taken in brackets)
- **Bounds:** `bounds: GomoryCuts.Bounds?`, of which only the first n entries are read; the default reads `lp.xl` and `lp.xu` directly, with no `bounds(of:)` call. [Two arrays `lower:` / `upper:`.] Bounds of a node give a row of that node only; documented.
- **Integer flags:** `integer: [Bool]?` with at least n flags, default `lp.integerMask()`. Precondition `lp.scaling == nil`, as elsewhere in the lane.
- **Binary:** an integer flag and bounds exactly 0 and 1. Anything else is substituted.
- **Stages 1 and 2:** a binary's signed coefficient passes through as its weight, as row 08.2 words it. [Nil for a negative coefficient until step 3.] A non-binary column gives nil until step 4.
- **Rounding of the capacity:** every product and every sum upward. Weights are the stored entries or their exact negations.
- **The "weights fit" test:** the sum of the weights is rounded upward, so nil is given only where the exact sum is at most the stored capacity, which is where K5 applies. [Sum to nearest or downward, which would drop rows that have a cover.] Either way is safe: nil is no cut, and a returned row holds by K1 to K3 whatever this test said.
- **NaN:** a NaN side, coefficient, or either bound of a column with a non-zero entry gives nil, even if that bound is not the one used. [Refuse only on the bound read.] An infinite coefficient and a non-finite capacity also give nil.
- **A stored 0** is skipped before its column is looked at.
- **Order of items:** the matrix's order of the row's entries, which is ascending column, so among ties the first item is the lower column.
- **Negative capacity** is tested on the stored (upward) value.
- **No new constant;** `Tableau.smallestCertifiedProduct` is reused.

NOT DONE / NOT TESTED
- No test for a NaN or infinite stored coefficient, a NaN row side, a capacity that overflows, or the preconditions. Those nil paths exist in the code and are untested.
- The intermediate stages were built and tested by the plain `swift test` (no warnings in their logs); only the final state was built with `-warnings-as-errors`.
- No cover search and no cut, as told.
