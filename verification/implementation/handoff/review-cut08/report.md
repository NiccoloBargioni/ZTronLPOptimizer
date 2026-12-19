# Review of group CUT-08 (Opus 5.5 · high, 2026-12-12; 155,045 tokens, 38 tool calls, 16.0 minutes)

The reviewer's report, as it came back.

CUT-08 review (KnapsackCoverCuts.knapsackRow / productUpward). Time used: about 35 minutes.

VERDICT
I found no invalid row. On 40,000 sides from my own generator, 4,678 rows were returned; none was violated, either by the exact LP maximum over the box or at 58,289 enumerated 0/1 points and bound corners. In 1.2 million exact checks, productUpward and sumUpward never came out below the exact value. The rows' contract is met, except for the two contradictions the author already reported, which are real. The real weaknesses are in the tests: a survivor (M14) changes validity, and three other survivors change behaviour. There are also strength losses where "binary" is read narrowly, and gaps between the proof and the doc comments.

FINDINGS (most severe first)

1. medium · test gap (validity-relevant). Mutant M14 removes the `|| p.magnitude < Tableau.smallestCertifiedProduct` clause from productUpward. It survives all 215 lane tests, yet my checker finds 14 returned rows whose capacity is below the exact one (14 LP violations). Ran.
   - Smallest test that kills it (reasoned, not run): row `3x + 1.5·2⁻⁶⁰⁰·w ≤ 0`, with x binary and w continuous in [−2⁻⁵⁰⁰, 0]. The weakening bound is l = −2⁻⁵⁰⁰, so the exact capacity is 1.5·2⁻¹¹⁰⁰, which rounds to 0.
   - Expected: a row with weights [3] and capacity 0x1p-1074. The mutant gives capacity 0, which is below the exact capacity.

2. medium · the code / the specification (strength). "Binary" means an integer flag with bounds exactly 0 and 1. Integer columns whose integer range is {0, 1} are substituted instead of being treated as binaries, and fractional bounds of integer columns are not rounded to integers before substituting.
   - `3x + 4y + 5z ≤ 8` with z integer in [0, 1.5]: z is substituted at l = 0, which leaves 3 + 4 ≤ 8, so nil. Read as binary, it gives weights 3, 4, 5 with capacity 8.
   - `3x + 4y − 5z ≤ 3` with z integer in [−0.5, 1]: nil, against weights 3, 4, 5̄ with capacity 8.
   - On my rows, 170 "weights fit" nils and 27 "no binary" nils have a cover under that reading.
   - Valid but weaker. §6.6 does not define a binary; it should say so. Reasoned from the code plus a Python exact count; not run as a Swift test.

3. medium · proof gap. The rounding is not in KnapsackRow.lean, which is all over Rat. Three claims rest on prose only:
   - productUpward is never below the exact product (FMA remainder exact from 2⁻⁹⁶⁸; subnormal stepping; the −∞ → −MAX case);
   - sumUpward / TwoSum is exact, including near overflow;
   - "upward total > capacity iff a cover may exist", and NaN handling.
   I found these true by test: 600,000 products and 600,000 sums, compared in exact Fractions, with zero below the exact value. Exact-arithmetic K1–K6 cover the rest.

4. medium · test gap. Mutant M17 (drop `!l.isNaN, !u.isNaN`) survives. The existing NaN case at CutTests+Knapsack.swift:271 reaches nil by another path.
   - Kill test: `3x + 4y + w ≤ 5`, with x, y binary and w in [1, NaN]. Expected nil, which is the author's chosen behaviour; the mutant returns weights 3, 4 with capacity 4.
   - Whether nil is right is the owner's call; §6.6 would use this row. Low impact.

5. medium · test gap. Mutant M21 (accept an infinite coefficient: `guard !a.isNaN`) survives. It returns rows with an item of weight +∞.
   - Kill test: `∞·x + 1·y ≤ 1` over binaries. Expected nil.
   - This confirms the author's "NaN and infinite entries untested" as a real gap.

6. low · wording.
   - The struct doc says flatly "the weights sum to more than it". In exact terms that is false; the method doc admits it.
     Instance: `x + 2⁻⁵³·y + 2⁻⁵³·z ≤ 1 + 2⁻⁵²` over binaries. The exact sum of the weights equals the capacity, but the upward-rounded sum is above it, so the row is returned with no cover. 35 of my 4,678 returned rows are like this.
   - "No column is there twice" is likewise only true under the aT assumption. The raw SparseCSC init or `transpose:` can hold repeated entries: 325 of my returned rows had a duplicate column. They were still valid.

7. low · the code. A cover is lost to rounding of the capacity: 168 nils of 40,000 sides have a cover in exact arithmetic.
   - Instance: lower side of `1e-300 ≤ 0.3x`, x binary. The exact capacity is 0.3 − 1e-300 < 0.3, so x̄ alone is a cover. The stored capacity is 0.3, so nil.
   - Only 3 of the 168 had ordinary data, each with an excess near 1e-16, e.g. `−2 ≤ −3x₀ + 7x₁ + 3w`, w fixed at the double nearest 1/3. These are cuts of no practical value.

8. low · unreachable/rare. If the capacity overflows, the row is refused (nil) even when a cover exists.
   - Instance: `1e308x + 1e308z − 1e308y ≤ 1.5e308`. The exact capacity is 2.5e308 and the weights sum to 3e308.

9. low · equivalent mutants (correctly surviving):
   - M02 (`a >= 0`; a ≠ 0 here);
   - M20 (drop `capacity.isFinite`: +∞ fails `total > capacity` and NaN fails `>= 0`);
   - M23 (`!side.isNaN`; an infinite side makes the capacity infinite, then nil);
   - M24 (total starting at 0 is exact).

ANSWERS
1. Validity. My generator (work/gen.py, seed 8): 20,000 one-row instances and 40,000 sides. They cover:
   - both sides; equality, ranged and free rows;
   - binaries of both signs; integer columns that are not binary, including [0, 1.5], [−0.5, 1], [0, 0] and [1, 1];
   - continuous columns with huge, tiny, subnormal, negative, equal, one-sided infinite and NaN bounds;
   - entries 0.1, 1/3, 1e300, 5e-324, ±0 and ±∞/NaN, with repeated and explicit-zero stored entries (raw SparseCSC);
   - handed-in bounds that differ from the problem's on 30% of instances.
   The harness is Tests/…/ReviewKnapsackHarness.swift. The checker (work/check.py) computes in exact Fractions the LP maximum of Σw·x̂ − capacity subject to the side over the box (by duality breakpoints), plus every 0/1-and-corner point. Result: 4,678 rows returned, 0 LP violations, 0 point violations out of 58,289 points, 0 capacities below the exact one. The checker is not vacuous: rounding mutants M10–M14 each produced 14 to 995 violations.
2. Rounding. 600,000 productUpward pairs (both signs, subnormal, near 2⁻⁹⁶⁸, overflowing, zero) and 600,000 sumUpward pairs (near overflow, ±MAX): 0 results below the exact value. No such pair exists that I could find.
   The "weights sum" test gives nil only when the exact sum is at most the stored capacity, so no cut is lost relative to the stored capacity. Relative to the exact capacity, 168 sides are lost (finding 7). 35 rows are returned without a cover (finding 6). That does not matter for validity, provided CUT-09 certifies its covers.
3. Contract.
   - Rows 08.1–08.5 are met by the code.
   - Both contradictions are real. 3 + 4 ≤ 8 makes row 08.4's example nil after step 5, and K8's `3x ≤ 3` is nil too. Row 08.4's example should gain an item (e.g. `3x + 4y + 2z + w ≤ 9`, capacity 8, as the author did), or say the capacity is checked before step 5.
   - Points the rows are silent on:
     - a binary's definition (finding 2);
     - a binary fixed by the handed-in bounds is substituted (exact, fine);
     - single items and capacity 0 are returned (correct: covers of size 1);
     - an equality row gives two calls and two rows;
     - a free row gives nil;
     - out-of-range row indices and a scaled problem hit preconditions (crash, not nil);
     - an infinite bound on the side that does not weaken the row is accepted (correct per §6.6; row 08.4's wording "an infinite bound gives nil" is looser than the code).
4. Healthy rows refused. Of 40,000 sides, 4,678 were returned. Nil reasons (exact classification):
   - side infinite or NaN: 15,998
   - unbounded weakening bound: 5,172
   - weights fit: 7,542
   - no binary: 3,505
   - capacity < 0: 2,618
   - NaN or infinite entry, or NaN bound: 319
   - rounding with an exact cover: 168
   §6.6 would use some of these: the 168, the 5 NaN-bound-not-read cases, and about 197 under the relaxed binary reading. None of the refusals comes from an infinite bound on the side that does not weaken the row; capacity 0 is returned.
   Bundled problems: only Tests/ZTronLPCoreTests/Golden/facility-location.mps has binaries; the netlib fixtures are LPs and there is no .corpora in the copy. By reading, all 7 rows give nil correctly: supply rows `−60·open + Σship ≤ 0` complement to weight 60 with capacity 60, so the weights fit; demand rows have no binary. I did not run it (the probe file work/ReviewKnapsackProbes.swift was written but not run).
5. Tests. 24 mutants were run against the lane filter plus my harness; the source was restored after each (verified).
   - Killed: M01, M03–M13, M15, M16, M18, M19, M22. M08 (single item refused) is killed only by the generated test; M09–M13 each by a single test.
   - Survived: M02, M20, M23, M24 (equivalent), and M14, M17, M21 (behaviour changes; kill tests in findings 1, 4, 5).
   - Grading the author's untested items:
     - NaN or infinite entries: real gap (M21);
     - a NaN bound that is not read: real gap (M17);
     - a capacity that overflows: not a gap, because M20 is equivalent;
     - the preconditions: low.
6. Docs and proof.
   - False or overstated: "weights sum to more than it" and "no column twice" (finding 6).
   - Rounding, productUpward, TwoSum and NaN rest on no K theorem (finding 3).
   - K6's "no point satisfies the side" needs K1 composed with K6. That is trivial, but not stated.
   - The Lean file compiles clean with core Lean (checked).
   - The cost doc is accurate.
7. For CUT-09 and the caller.
   - Do not assume the exact weights exceed the capacity; certify any cover's Σ_C w > capacity exactly, not by a rounded-up sum.
   - Items can repeat a column, even in both complemented and plain forms, if the matrix has duplicates.
   - Weights can be subnormal, so (1 − x̂)/w can overflow to ∞; break ties by column.
   - Items come in the order of aT (ascending column), not by weight.
   - Capacity can be 0.
   - A row can come from node bounds and is then valid only at that node.
   - Cost: O(row length) when `integer:` is handed in. Otherwise each call allocates and fills an n-array (lp.integerMask()). With a million columns that is about 1 MB and O(n) per call, so O(m·n) over all rows and sides. coverCuts must compute the flags once and pass them.

NOT CHECKED
- The probe tests and the facility-location run were reasoned, not executed.
- The validity of cover cuts over linked or duplicate columns was reasoned only.
- Scaled problems were not exercised beyond the precondition.
- No Lean of my own.

Files: /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-08/work/ (gen.py, check.py, extra.py, checkround.py, mutate.py, mutants.txt, ReviewKnapsackProbes.swift); harness files in /private/tmp/claude-501/s/496794050816/scratchpad/pkgreview8/Tests/ZTronLPBranchAndBoundTests/ReviewKnapsackHarness.swift and ReviewRoundingHarness.swift.
