# Review of step CUT-09.4 (Opus 5.5 · high, 2026-12-12; 160,992 tokens, 48 tool calls, 22.5 minutes)

The reviewer's report, as it came back.

CUT-09.4 review (`coverCut(_:cover:extension:)`): report

VERDICT
I found no invalid cut. My own generator made 135,368 calls and coverCut returned 76,275 cuts. I checked each one in exact arithmetic at every 0/1 point of the knapsack row, 4,327,625 row points in all, and none was violated. Every stored form (columns, coefficients, `lower`, family) matched V7_map_back. The defenses map onto the hypotheses of V8_chain, and 15 of my 18 mutants are killed. The main finding is the author's B, measured: only covers whose exact weights exceed the capacity by less than 1e-15 relative are refused, at about 1 to 2 per 10,000 covers of the pass, and never on whole weights of ordinary size. The test suite pins that refusal as expected behaviour. Everything else is low: a false doc sentence ("not on whole weights below 2⁵³"), two survivors that change behaviour only on hand-built rows, and an O(n) cost per call.

FINDINGS (most severe first)

1. medium · the code / test gap: a cover the pass certified is refused (the author's B, graded).
   - What: coverCut recertifies the cover with its own downward sum in the order given. minimalCover certified it in another grouping, so a true cover can come back `nil`.
   - Instance with ordinary-looking data: items 1.4, 1.2, 0.4, 0.8 on columns 0 to 3, none complemented, capacity `1.4 + 1.2 + 0.8` as computed in doubles (3.3999999999999995), point x = (1, 1, 0.8246007794123266, 1).
     - greedyCover gives [0, 1, 3, 2], and coverCut certifies it.
     - minimalCover gives [0, 1, 3], and coverCut answers `nil`.
     - The exact sum of the stored doubles 1.4 + 1.2 + 0.8 is above the capacity.
   - How I know: ran it in Swift (scratch test ReviewScratch94b).
   - Measured on my generator, 18,456 minimal covers, all true covers in exact arithmetic. Refused: 0 with whole weights, 4 of 3,744 with tenths, 1 of 3,740 with random doubles, 10 of 3,738 with capacities ±1 ulp, 8 of 3,480 with tiny weights mixed in.
   - A Python port of the three steps over about 140,000 covers each of tenths and hundredths: no refusals when the capacity is the nearest double of a decimal. Where the capacity is a floating sum of a subset of the weights: 29 of 69,348 (tenths) and 16 of 70,833 (hundredths).
   - Every refused healthy cover I found, 573 in all (the 23 above plus 550 of my own lists), exceeds the capacity by less than 1e-15 relative. In decimal terms such a cover's weights equal the capacity: it is a cover only through representation error, and its cut would cut off points that are feasible within tolerance.
   - So: a cut lost, never an invalid one. It is not "ordinary data" in the rubric's sense, hence medium rather than high. It does still touch the owner's rule that a defense must not refuse a healthy case.
   - The test `aSetThatIsNotCertifiedACoverGivesNoCut` asserts this refusal (`coverCut(pass, cover: [1,2,3]) == nil` with weights 1, 1, u/2, u/2 and capacity 1). It is the only test that kills mutant M15, which sums in ascending weight order. Any repair must flip that line, and it belongs with the findings as a failing test of the rule.
   - Repairs:
     - Falling back to greedyCover's cover is always certified, because it is the same computation in the same order. It needs nothing beyond V4 but gives a weaker cut. It belongs in coverCuts (CUT-09.5), not here.
     - An exact comparison of the sum with the capacity (an error-free expansion of the cover's weights) is complete: V4 applies with s equal to the exact sum. It rests on facts about doubles that the Lean files do not state; they would need a named hypothesis like those in UpwardRounding.lean.
     - A second-order sum (sum plus a remainder rounded downward) needs an error bound that is not in the Lean files either.
     - Summing in ascending weight order is not complete: it certified only 40 of the 550 refused own covers.
     - My recommendation: the fallback now, the exact comparison if the owner wants none lost.

2. low · wording (doc comment and author report B): "Not on whole weights below 2⁵³, whose sums are exact" is false.
   - The sums can pass 2⁵³ even when every weight is below it.
   - Instance: weights 2⁵³−1, 1, 1, 1, 1 on columns 0 to 4, capacity 2⁵³, x all 0, grown cover [1, 2, 3, 0, 4].
     - coverCut certifies the grown cover.
     - minimalCover gives [2, 3, 0, 4], whose exact sum is 2⁵³+2, above the capacity; coverCut answers `nil`.
   - How I know: ran it in Swift.
   - The fix is wording: "whole weights whose total is at most 2⁵³".

3. low · test gap: mutant M1 (`weight >= 0` changed to `> 0`) survives.
   - It refuses a row with a zero weight, which can only be hand-built: knapsackRow stores no 0.
   - Smallest killing test: `coverCut(KnapsackRow(items: [(0,3,false),(1,4,false),(2,0,false)], capacity: 6), cover: [0,1], extension: [])` should give columns [0, 1], coefficients [−1, −1], lower −1 (it does today).

4. low · the specification / defense: the weight check refuses more than V8_chain needs.
   - V8 needs nonnegative weights only on R (hR). The weights of C need no sign (V1/V2, since m = max(0, the heaviest of C) ≥ 0 by construction), and X weighs at least m ≥ 0.
   - Mutant M17 survives; it checks NaN only on C ∪ X and the sign only on R, and it is still valid.
   - The doc's "hR and hm0" is off: hm0 holds by the code's `heaviest` starting at 0.0, not by the weight check.
   - This is reachable only from hand-built rows, so nothing healthy is lost in practice.

5. low · the code, an unreachable corner: a hand-built row with a capacity below 0 and an empty cover gives a cut with no term, `0 ≥ 1`.
   - Instance: `KnapsackRow(items: [(0, 1, false)], capacity: −1)`, cover [], extension [] gives columns [], lower 1.0. I ran it.
   - It is valid only vacuously (no point satisfies that row).
   - knapsackRow never returns a capacity below 0, and KnapsackRow's own contract says the capacity is at least 0. `guard !cover.isEmpty` would close it.

6. low · cost: O(n) per call, with an allocation.
   - Each call scans every weight (`allSatisfy`) and allocates and zero-fills an n-entry `seen` array.
   - Measured on a 10⁶-item row with a cover of 10, debug build: 66 ms per call, against 191 ms for one greedyCover (a sort) and 112 ms for one extended.
   - Asymptotically it does not dominate, since knapsackRow and greedyCover are O(n) and O(n log n) on the same row, but it is two full passes for 10 items.
   - O(|C|+|X|) is possible: a Set or a sorted check for duplicates, and the sign check only where needed, or trusting knapsackRow's invariant.
   - I did not measure a release build.

7. low · test gap: the amended claim "valid with no need of minimality" has no enumeration test.
   - `theCoverCutHoldsAtEveryPointOfTheKnapsackRow` runs only on minimalCover's output.
   - Suggested: in that loop, also check `coverCut(k, cover: grown, extension: extended(k, cover: grown))`.
   - My generator did this: 18,456 grown, non-minimal covers, all valid.

8. Seen in other steps (one line each):
   - Doubled columns: KnapsackRow's doc says "no column twice" while the brief and tests use doubled columns (author's E, row 08.x).
   - Debug timings of greedyCover and extended on 10⁶ items are above for CUT-09.1/09.3; nothing else seen.

ANSWERS

Q1 (no invalid cut). Rows of 1 to 10 items in five kinds: whole weights, tenths, random doubles, weights within ±2 ulp of 1, 0.1, 0.3, 0.7, 1/3 and 2, and tiny weights (k·2⁻⁵³) mixed with whole ones.
- Capacities: the sum of a random subset, then +1 ulp, −1 ulp, ×0.9 floored, or as is.
- 30% of rows had fewer columns than items (a column held twice, plain or complemented); items complemented with probability 0.4.
- Lists: the pipeline (greedy with its extension; minimal with its extension; minimal alone) and 4 lists of my own per row, with duplicates, positions out of range, overlap between cover and extension, items too light, and non-covers.
- Totals: 20,000 rows, 135,368 calls, 76,275 cuts, 0 violations at 4,327,625 row points, checked in scaled exact integers.
- Of my own lists, coverCut refused all 7,044 out of range, all 24,442 with a position twice, all 3,308 with a light item and all 23,703 non-covers, and returned 20,953 cuts from 21,503 healthy lists (the 550 refused are finding 1).
- Checker sanity: raising `lower` by 1 on 200 cuts flagged 152 violations and 200 form mismatches.

Q2 (the cut as stored). All 76,275 cuts match V7: +1 or −1 per item negated into ≥ form, `lower = −(|C| − 1 − complemented items of E)`, family knapsackCover, integer coefficients. Ran in Swift:
- A column twice plain, weights 3 and 3, capacity 5: −2x₇ ≥ −1.
- Twice complemented: 2x₇ ≥ 1.
- Plain and complemented together: no term, 0 ≥ 0 (as tested).
- A cover of one item: tested.
- A cut without terms: valid, and only infeasible-looking (0 ≥ 1) under a capacity below 0 (finding 5).

Q3 (defenses).
- Position out of range or given twice: tested, needed (the C ++ X ++ R split; a position twice makes a wrong cut, as the test's own example shows). Kills M10, M11; out of range traps without the guard.
- Cover not certified: needed (V4's hs and hs'); tested by M4, M5, M6, M15. It refuses healthy covers per finding 1.
- Extension item too light: needed (hmX); tested by M7, M8, M18; refuses nothing healthy.
- Weight below 0 or NaN: needed for R (hR); tested (M2, M3); over-broad on C (finding 4), zero weight untested (M1).
- B measured above; smallest ordinary-looking instance is the 1.4 / 1.2 / 0.4 / 0.8 row of finding 1.

Q4 (cost). See finding 6: O(n) per call, plus 1 MB allocated and zeroed for n = 10⁶; 66 ms per call in debug.

Tests / mutants (18 run, lane filter, 263 tests each, source restored and diffed after):
- M1 `>=0` to `>0`: survives (finding 3).
- M2 no weight guard: aWeightBelowZeroGivesNoCut fails.
- M3 NaN passes the weight guard: aWeightBelowZeroGivesNoCut fails.
- M4 cover test `>=`: aSetThatIsNotCertifiedACoverGivesNoCut fails.
- M5 sum to nearest: aSetThatIsNotCertifiedACoverGivesNoCut fails.
- M6 sum upward: aSetThatIsNotCertifiedACoverGivesNoCut fails.
- M7 extension `>`: aCoverOfOneItemAndAColumnHeldTwice and theCoverCutHoldsAtEveryPointOfTheKnapsackRow fail.
- M8 heaviest taken as the minimum: anExtensionItemLighter… fails.
- M9 heaviest starts at −∞: survives, equivalent (weights already ≥ 0).
- M10 no duplicate check in the cover: aPositionGivenTwice fails.
- M11 extension positions not marked: aPositionGivenTwice fails.
- M12 rhs `+ complemented`: 4 tests fail.
- M13 complemented counted over the cover only: twoComplemented… and the enumeration test fail.
- M14 coefficient signs swapped: 6 tests fail.
- M15 sum in ascending weight order: only the pinned-refusal line fails (finding 1).
- M16 rhs size(E): 4 tests fail.
- M17 weight check only where V8 needs it: survives, a valid alternative (finding 4).
- M18 no extension weight check: anExtensionItemLighter… fails.

Done when: `theCoverCutMapsBackThroughComplementation` states the row (stored −x + y ≥ 0, that is x − y ≤ 0; V9c from the LP `3x − 2y ≤ 2`). The rhs with complemented extension items is stated in twoComplemented…. "No need of minimality" is not enumerated (finding 7).

Docs and proof: false sentences are findings 2 and 4 ("hm0"). The rest of the doc is true of the code. sumDownward's correctness rests on TwoSum without overflow, which UpwardRounding.lean takes as hypotheses; an overflowing sum gives +∞, which still certifies correctly against a finite capacity (reasoned).

NOT CHECKED
- I did not recompile the Lean files and wrote no Lean.
- Infinite weights only by one case (a cover [∞] with extension [4] gives `nil`).
- No release-build timing.
- Rows coming through knapsackRow from real matrices were not in my generator (hand-built KnapsackRow only).
- The ordinary-data rates come from a Python port of greedy/minimal/coverCut, cross-checked against Swift on the two instances above.

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.4/work/:
- the dump and its checker: dump.txt, check.py
- the Python ports: sim.py, search.py, search2.py
- the mutant runner, its results and one log per mutant: mutants.py, mutants.out, mut-*.log

The scratch tests are in pkgr94/Tests/ZTronLPBranchAndBoundTests/: ReviewScratch94Tests.swift and ReviewScratch94bTests.swift.
