# Review of step CUT-21.1 (Opus 5.5 · high, 2026-12-18; 99,282 tokens, 12 tool uses, 4.0 min; read the step's own cut of the files, the bytes the step applies)

## Review of CUT-21.1 (`startRows`, `slack`, `isTight`, `fractionality`; registry entries; 6 tests)

I found no critical or high findings. Every base `startRows` returns is a side of a stored row, so a cut's validity is not at stake.

I found 1 medium and 6 low findings. Four of them are tests that let a mutant through.

### Medium

**M1. Tightness depends on the right-hand side only, so a tight inequality with large terms and a small side is refused because of rounding alone.**
- Where: `after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift:1225-1227` (`isTight`), and `Constants.swift:181`.
- Input: the row `a₀z₀ + a₁z₁ + a₂z₂ + a₃z₃ − t ≤ 0`.
  - a = (42182615595.78746, 51133214255.66065, 81884987531.17117, 34204824444.48873).
  - z = (0.5263037448063002, 0.47755954205652185, 0.9546968469613308, 0.8043499769193377).
  - t = 152308012099.53043, the nearest double to the exact activity. That is the best point any solver can return.
- Result: `slack` sums to nearest and returns 3.05e-5, against a tolerance of 1e-6·max(1, 0) = 1e-6. The row is refused.
- Expected: the row is used, because it is tight. The solver's own rule (`Simplex.swift:895`) is 1e-7·max(1, Σ|a·x|), about 1.5e4 here.
- Scale: terms around 1e9 stay below 1e-6. Above roughly Σ|a·x| ≈ 1e10 the noise passes 1e-6.
- What saves equalities: the test is one-sided, and the two sides of an equality have opposite slacks, so at least one side always passes.
- What does not: big-M and knapsack rows with ≤ 0 or ≥ 0.
- Why medium and not high: this is the row's own literal formula, and the doc comment on `mirRowTightness` admits it ("read more strictly than the solver"). It is a question about the specification, not a coding error.
- Search script: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/scratch/big2.py`

### Low

**L1. Test gap: dropping `abs` from the tolerance survives.**
- Where: `MIRCutTests.swift:1971` ff. (`tightIsRelativeToTheSideAndOneSided`).
- Every test with |rhs| > 1 has a positive rhs. The negative ones (−0.9, −1.4 in `bothSidesOfATightEqualityStart`) all have slack exactly 0.
- So the mutant `max(1, base.rhs)` passes. That mutant would refuse healthy `≥` rows with a large side.
- Input that kills it: `z ≥ 1000.5` (base rhs −1000.5) at x = 1000.5 + 5e-4. Expected: tight. Under the mutant: not tight.

**L2. Test gap: `<` for `<=` in `isTight` survives.**
- No test has a slack exactly equal to the tolerance.
- Killing input: `isTight(MIRBase(columns: [0], coefficients: [1], rhs: 0), at: [-1e-6])`. Slack and tolerance are then both exactly 1e-6 as doubles (checked); expected true.

**L3. Test gap: `>=` for `>` in `guard most > minFractionality` survives.**
- No test has a fractionality exactly 1e-6. 2 + 5e-7 and 2 + 2e-6 are both far from the boundary.
- `fractionality(1e-6)` is exactly 1e-6 (checked), so a row `z ≤ 1e-6` at x = [1e-6] kills it. Expected: left out.

**L4. `theRowCountsByItsMostFractionalColumn` cannot fail for the defect it names.**
- Where: `MIRCutTests.swift:2020`.
- In row 0 (columns 0, 1, 3) the most fractional integer column, z₀ = 0.5, is also the first one.
- So a mutant that counts a row by its first integer column, or its first fractional one, passes every CUT-21.1 test. Every other test row has only one integer column.
- The fix is to put the most fractional column after a less fractional one, e.g. z₀ = 0.25 and z₁ = 0.5.

**L5. A test comment is false for infinite values.**
- Where: `MIRCutTests.swift:2028`, "A value that is not finite makes its rows not tight".
- That holds only for NaN, the only case tested. +∞ on a positive coefficient (or −∞ on a negative one) gives slack = rhs − ∞ = −∞. `isTight` then reads the side as violated, so it counts as tight.
- Input: the test's model with x = [+∞, 0.5, 0.25, 0.25].
  - Expected (per the comment): row 0 not tight, result [1].
  - Actual: row 0 is tight and z₁ = 0.5 is fractional, so the result is [0, 1].
- With −∞ the same row is not tight (slack +∞).
- A finite product that overflows (a = 1e300, x = 1e10) behaves like +∞.
- Nothing traps, and an LP point should never carry ∞. The finding is the sentence and the asymmetry.

**L6. The cost line in the doc comment is false as written.**
- Where: `MIRCuts.swift:1259`, "Cost: O(n + m + nnz): … and a sort of those kept".
- The sort of up to 2m bases costs O(m log m), which O(n + m + nnz) does not cover. The Gomory precedent states its O(k·log k) separately.
- Minor.

**L7. Reading (a) uses a fixed 1e-6, while the search uses `tolerances.integrality`, which the user can set.**
- Where: `Constants.swift:189` and `TreeSearch.swift:256`.
- With integrality set to 1e-9, a column at 2 + 5e-7 is fractional to the search (it branches on it) but no start row takes it.
- Harmless for validity. It means a healthy row is left out under a non-default tolerance.

### The four readings

- **(a) "fractional" means more than 1e-6 from the nearest integer.** Consistent with the search's test `abs(v − v.rounded()) > integrality` (`TreeSearch.swift:256`) and with the default 1e-6 (`Strategy.swift:20`). Questionable only as in L7.
- **(b) a base counts by its most fractional integer column.** This is the natural reading of "most fractional first" for a row holding several integer columns. I have no objection.
- **(c) ties are counted in units of 1e-9; the upper side comes before the lower.** A sound reading of "ties", and identical in method to `gomoryCandidates`.
  - The doc's example holds in doubles (checked with Fraction): 1.4 − 1 = 0.39999999999999991, giving 399999999.99999991 units, which rounds to 400000000. 0.4 gives 400000000.00000006 units, also 400000000. 0.400000003 gives 400000003.
  - A distance more fractional by less than about 5e-10 can lose to a lower row. That is inherent in the reading, as in the Gomory round.
  - Upper side before lower is not in the row. It only orders the two sides of one equality, which share a key, so it is a harmless tie-break.
- **(d) the extra `integer:` parameter.** It matches the precedent of `mirCut`, and its precondition is checked.
- **HiGHS and SCIP.** I do not know for certain what either does for start rows. My unverified recollection: SCIP's aggregation separator limits row slack with absolute parameters (`maxslack`, `maxslackroot`) and scores start rows by density, slack and fractionality, not by fractionality alone. Do not rely on this without reading the source.

### Checked and found sound

- **Validity:** every returned base is an element of `mirBases(row:lp:)`, which is `B1_bases_hold` (`MIRSubstitution.lean:73`). Nothing in this step depends on tightness for validity.
- **rhs is never infinite:** `mirBases` builds a side only when `ru` or `rl` is finite. A row with an entry that is not finite returns no base, and entries that are exactly 0 are skipped. So 0·∞ cannot occur, and an empty row has no base.
- **Empty row:** with a finite side, its slack is `rhs`. It may be tight but has no integer column, so it is left out.
- **NaN in x:** the slack is NaN and `NaN <= tol` is false, so the row is not tight. `fractionality` of a NaN or ∞ is `nil`, and `most` stays finite.
- **The key cannot trap:** `most` is in (1e-6, 0.5], so the count is between about 1000 and 5e8. `Int(…)` cannot trap and no NaN reaches the comparator.
- **The order:** the comparator is lexicographic on (units descending, row, side), a strict total order on unique keys, so the unstable `sort` still gives a deterministic result.
- **Mutants that the tests kill:** dropping `max(1, …)` (killed by 0.5 − 8e-7), two-sided tightness (0.75), ascending order, ties to the higher row, lower side before upper (the base coefficients are compared), dropping the count (`1.4 − 1 < 0.4`), ignoring the integer flags, the distance measured from the floor, and taking the maximum over all columns instead of integer ones (row 4 of the first model).
- **Test arithmetic, in doubles:**
  - These sums give slack exactly 0: 0.9 + 0.5 = 1.4, 0.4 + 0.5 = 0.9, and −0.9 − 0.5 = −1.4 against −1.4.
  - Tightness cases:
    - z ≤ 0.5: 0.5 − 8e-7 gives slack 8.0000000002e-7 (≤ 1e-6, and > 5e-7). 0.5 − 2e-6 gives 2.000000000002e-6.
    - z ≤ 1000.5: 1000.5 − 5e-4 gives 4.99999999988e-4, under the tolerance 1.0005e-3. 1000.5 − 2e-3 gives 1.99999999995e-3.
  - Fractionality: 2 + 5e-7 gives 5.0000000007e-7; 2 + 2e-6 and 3 − 2e-6 give 1.99999999984e-6.
  - Orders: 0.9 gives fractionality 0.09999999999999998, which is 100000000 units. With t = 0.25 every row has slack of at least 0.25.
  - Every expected order in the six tests follows from these numbers.
- **Constants:** both registry values (1e-6) match what the code uses.

### Not checked

- I did not build or run anything. Mutant survival is argued from the test inputs, not executed.
- I did not read `aggregate-model.py`, `MIRAggregation.lean` or `MIRRounding.lean`: CUT-21.1 relies on none of them.
- I did not check how the node LP's actual vertex residuals compare with 1e-6 on MIPLIB rows. M1 is from constructed data only.
- The rest of `NOTES.md`, and the later steps CUT-21.2 onward.

Scratch files are under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/scratch/`: `chk.py` (the test arithmetic), and `big.py` and `big2.py` (the search behind M1).
