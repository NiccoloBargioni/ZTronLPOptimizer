# Review of step CUT-09.3 (Opus 5.5 · high, 2026-12-12; 140,923 tokens, 43 tool calls, 15.2 minutes)

The reviewer's report, as it came back.

CUT-09.3 review: `KnapsackCoverCuts.extended(_:cover:)`. Reviewer: Opus 5.5. About 29 minutes.

VERDICT
On every input the knapsack row contract allows, `extended` does what row CUT-09.3 and §6.6 step 2 ask. My own generator ran 198,169 checked cases with 0 failures, and an exact end-to-end enumeration found 0 violations. Nothing I found can produce an invalid cut. The most serious finding is in the specification, not the code: the extension can push a cover cut past the §6.7 term limit, and then the whole cut is lost where the cover alone would have been kept. This is the author's item G, which they left untested; I reproduced it. The other findings are a test gap (no test ever expects position 0 to be added), a Lean claim used without proof (I closed it), and doc wording for NaN weights, which no row from `knapsackRow` can reach.

FINDINGS (most severe first)

1. HIGH · specification (author's item G, graded and reproduced here).
   - What: §6.6 step 2 extends unconditionally. §6.7 then rejects any cut with more than max(100, n/2) terms. There is no fallback to the cover alone, so a light cover in a row of heavy items loses its cut on ordinary data.
   - Instance (ran it, scratch test `Review093TermLimit` in the package copy): n = 200 binaries, one row 6x0 + 5x1 + 7·(x2 + … + x199) ≤ 10, at x* = (1, 0.8, 0, …, 0).
     - knapsackRow → greedyCover → minimalCover give the cover [0, 1].
     - `extended` adds 198 items.
     - The extended cut, built by hand the way CUT-09.4 describes (Σ x ≤ 1, `.knapsackCover`), comes back `nil` from `Cut.clean(minEfficacy: 1e-5)`: 200 terms > 100.
     - The cover-only cut x0 + x1 ≤ 1 is kept, with efficacy 0.5657.
   - `coverCut` does not exist in this copy, so this shows what step 4 would get; I did not run step 4 itself.
   - Repair, for the spec owner: fall back to the cover alone, or extend only up to the limit. Both stay valid by V2 with a smaller X.

2. MEDIUM · test gap (ran).
   - Mutant M7, which starts the scan at position 1 (`k.items.indices.dropFirst().filter`), survives all 253 lane tests. No test expects position 0 in the answer.
   - Smallest test that kills it: weights [9, 5, 6], capacity 10, cover [1, 2] → expected [0]. The current code returns [0] (ran).
   - Mutant M15 (`dropLast`), killed by reasoning only: the tests expect the last position, 3, in [3] and [2, 3].

3. MEDIUM (by the rubric: a true claim without a proof) · proof gap, now closed.
   - V2_extension is stated over C ++ X ++ R, with E(C) = cover followed by extension and R the rest. The row is summed in position order.
   - Applying V2 to it needs the sum to be unchanged under a permutation of the items. KnapsackCover.lean only asserts this in its header ("sums do not depend on it") and proves no lemma for it.
   - I proved it in core Lean, exit 0: `lsum_perm` (`l.Perm l' → lsum l f = lsum l' f`), axioms propext, Classical.choice, Quot.sound. File: /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.3/work/lean/Perm.lean. It should be added to KnapsackCover.lean.

4. LOW · wording, unreachable corner (ran).
   - The doc says items are added at "at least the largest weight in the cover". With a NaN cover weight there is no largest. `Swift.max(h, w)` is `w >= h ? w : h`, which skips the NaN, so the code uses the largest non-NaN weight, or −∞ when every cover weight is NaN.
   - Instances:
     - [nan, 6, 5, 7, 9] with cover [0, 1] → [3, 4]
     - [nan, 6, 5, 2⁻¹⁰⁷⁴, 9] with cover [0] → [1, 2, 3, 4]
     - [6, 5, nan, 9] with cover [0, 1] → [3]
   - Unreachable: `knapsackRow` stores finite weights, and `greedyCover` answers `nil` on a NaN key. Per the author's report, `coverCut` refuses NaN weights.
   - The doc should say that the cover's weights are taken to be numbers.

5. LOW · code/spec corner (ran).
   - Negative weights in a hand-built row: [−3, −2, −1, 0.5] with cover [0, 1] → [2, 3], with m = −2. That breaks V2's `0 ≤ m`.
   - Unreachable from `knapsackRow`, whose weights are above 0. Per the author, `coverCut` refuses weights below 0.

6. LOW · equivalent mutants. M3 (start `heaviest` at 0) and M5 (`max` arguments swapped) survive. They differ only for weights ≤ 0 or NaN, which the contract excludes.

7. LOW · precondition (the author's choice 7).
   - A position out of range traps at `inCover[position]`. Every caller in the chain passes positions from `greedyCover`/`minimalCover`, which are always in range, so a trap is acceptable for a documented precondition. Grade: low.
   - A position given twice in the cover is answered without complaint. "E(C) = cover followed by what is returned" then holds a duplicate. Per the author's report `coverCut` refuses it, and `minimalCover` never produces one. Low.

ANSWERS

1. The rule, by my own check (ran; scratch suite `Review093` in /private/tmp/claude-501/s/496794050816/scratchpad/pkgr93/Tests/ZTronLPBranchAndBoundTests/ZReview093Tests.swift):
   - 200,000 cases (seed 0x09035EED): 198,169 checked against an independent oracle, 0 failures. The properties checked: not in the cover, no position twice, weight ≥ the cover's largest, every qualifying item returned, ascending order.
   - Coverage among them: 43,956 empty covers, 15,540 covers with a position twice, 94,931 rows with a column held twice, 149,187 rows with complemented items, 69,723 rows with subnormal weights, 46,178 rows with +∞ weights.
   - Planted items: 120,210 exactly equal to the cover's largest, 119,438 one ulp below, 119,751 one ulp above.
   - The other 1,831 cases had a NaN in the cover. All matched the "largest non-NaN" reading (finding 4).
   - End to end, in exact integers: weights k·2⁻⁴⁰, 3,000 certified covers, cover + extension. At 218,659 binary points of the row, Σ_E x̂ ≤ |C| − 1 held with 0 violations.

2. What V2_extension needs:
   - `w ≤ m` on the cover holds by construction (m is the maximum), except for NaN weights.
   - `m ≤ w` on the extension holds exactly: weights are compared as stored, with no rounding.
   - `0 ≤ m` holds when the weights are above 0 and the cover is not empty.
   - An empty cover returns []. It is not a cover, so the "cut" Σ ≤ −1 must be refused downstream, which the author says `coverCut` does.
   - A list that is not a cover is extended anyway; validity then rests on `coverCut`'s certification.
   - A cover with a position twice makes V2's |C| wrong. Refused downstream.

3. Inputs the row does not speak of:
   - A position out of range traps (low, finding 7).
   - The answer comes in ascending position; the tests pin this (M11, which reverses the order, is killed).
   - It returns the added items only. That matches CUT-09.4's `coverCut(_:cover:extension:)`, which needs the cover apart for size(C) − 1.

4. Cost: O(n + |C|), with one array of n Bools allocated.
   - Release build (standalone -O copy of the function): about 0.64 ms per call for n = 10⁶ and |C| = 10 with 1,999 items returned, and about 1.7 ms with 499,995 returned.
   - Debug build, in the package: 180 ms per call.
   - This is below `greedyCover`'s O(n log n) sort on the same row. Low.

TESTS
Mutants run against the lane filter (`ZTronLPBranchAndBoundTests.CutTests`, 253 tests):

| Mutant | Change | Result |
|---|---|---|
| M1 | `>=` → `>` | killed: anItemAsHeavy…, nothingIsAddedTwice |
| M2 | drop `!inCover` | killed: 4 tests |
| M3 | `heaviest` starts at 0 | survives (equivalent) |
| M4 | `max` → `min` | killed: 3 tests |
| M5 | `max` arguments swapped | survives (equivalent) |
| M6 | no empty-cover guard | killed: nothingIsAddedTwice |
| M7 | scan starts at position 1 | survives (finding 2) |
| M8 | cover loop drops its last entry | killed: 3 tests |
| M9 | `>= heaviest.nextUp` | killed: 2 tests |
| M10 | `>= heaviest.nextDown` | killed: anItemAsHeavy… |
| M11 | answer reversed | killed: 2 tests |

- Not finished when I stopped, so reasoned only:
  - M13 (`Double.maximum`, NaN-propagating): survives; it changes behaviour only on NaN.
  - M16 (the first cover position is not marked as in the cover): killed by `theExtensionAddsHeavyItems` with cover [1, 0].
- The "done when" check: `theExtensionAddsHeavyItems` on 5a + 5b + 6c + 9d ≤ 10 with cover {a, c} expects [3], which is exactly "adds d and not b". The test states what the row asks.

DOCS AND PROOF
- One sentence is false of the code, and only for NaN cover weights (finding 4).
- "Cost: O(items of the row)" should add the cover's length; it is right in substance.
- The V2 citation is correct. The rearrangement V2 relies on was unproved and is now proved (finding 3).
- The doc's "another item on the same column can be [added]": V2 covers it, since values are per item and any binary values are allowed.

NOT CHECKED
- `coverCut`/`coverCuts`: they are not in this copy. Their refusals (NaN, negative weight, position twice, empty cover) come from the author's report only.
- Mutants M12 and M14–M16 were not run. M13 and M16 were still running in the background when I stopped; the script puts the source back when it finishes.
- The full package suite was not run, and the delivered Lean files were not recompiled.

In another step, one line: §6.7's term limit applied to the extended cut (finding 1) is something `coverCuts` (CUT-09.5) should handle or document.

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.3/work/:
- mutate.py
- mutants.txt
- mutants2.txt
- mut_*.log
- lean/Perm.lean
- cost/main.swift
- ZReview093TermLimitTests.swift

