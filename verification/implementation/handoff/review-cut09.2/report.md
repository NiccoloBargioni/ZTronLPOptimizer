# Review of step CUT-09.2 (Opus 5.5 · high, 2026-12-12; 143,817 tokens, 39 tool calls, 14.6 minutes)

The reviewer's report, as it came back.

CUT-09.2 review (minimalCover). Report at about 32 minutes. Four mutants were still pending and are listed under "What I did not check".

VERDICT
I found nothing wrong with validity. On 2,141 results from my own generator, every result is an ordered sub-list of the cover it was given, and every result's exact weights exceed the stored capacity whenever the cover given was a cover. The pass matches Lean's `pass` line by line, with lower bounds in place of exact sums. The Lean files never proved that a pass using lower-bound tests still returns a cover. I wrote and compiled that proof myself (finding 4). The serious weakness is the tests: three survivors (M04, M05, M08) change which side of a sum is rounded, and they return sets that are not covers. Only the re-check in coverCut keeps those from becoming invalid cuts. The row's sentence "otherwise minimal for the downward sums" is true only in the pass's own grouping. The doc's "whole weights below 2⁵³" is false.

FINDINGS (most severe first)

1. medium · test gap. Three mutants that weaken the pass's soundness survive all 249 lane tests (run). On my rows they return non-covers: the exact weight equals the capacity, or falls below it.
   - M05: the suffix sum rounded upward. 123 results changed, 47 of them not covers. Example: r52-uniform, exact weight minus capacity = −3·2⁻⁵¹.
   - M04: the suffix sum rounded to nearest. 40 results changed, 4 not covers (example r310).
   - M08: the kept sum rounded to nearest. 22 results changed, 1 not a cover.
   The step as built is sound, and coverCut's own downward re-check means no invalid cut reaches the output (critical ruled out). But nothing in 09.2's tests pins the rounding direction of its two chains. The only test that touches rounding (theDropIsDecidedOnDownwardSums) kills the mutants that round the test sum or the kept sum upward (M06, M09), not these three.
   Smallest tests that kill them (worked by hand; the expected values are those of the code as built):
   (a) Kills M05.
     - Row: positions 0..3 on columns 0..3, weights [1, 2⁻⁵³, 2⁻⁵³, 1], none complemented, capacity 1 + 2⁻⁵².
     - x = [1, 0.5, 0.25, 0], so the visit order is 3, 2, 1, 0.
     - minimalCover(cover [0, 1, 2, 3]) must be [0, 3].
     - M05 gives [0, 1, 2], whose exact weight 1 + 2⁻⁵² equals the capacity (V4_upward_is_not_enough).
   (b) Kills M04 (verified by hand only for the mutant; the as-built [0, 3] is also by hand).
     - Weights [1 + 2⁻⁵², 2⁻⁵³, 3·2⁻⁵³, 1], capacity 1 + 3·2⁻⁵², x = [1, 0.5, 0.25, 0], cover [0, 1, 2, 3].
     - Expected [0, 3].
     - Nearest suffix sums give 1 + 2⁻⁵⁰ > capacity, so M04 drops position 3 first and returns [0, 1, 2]. Its exact weight equals the capacity (V4_nearest_is_not_enough).
   (c) Kills M08 (run, instance r334):
     - Items (column, weight, complemented), at positions 0, 2, 3, 5, 6:
       - position 0: (0, 1 + 2⁻⁵², false)
       - position 2: (2, 2⁻⁵², false)
       - position 3: (3, 2⁻⁵³, false)
       - position 5: (4, 3·2⁻⁵³, false)
       - position 6: (6, 3·2⁻⁵³, true)
     - Capacity 1 + 3·2⁻⁵². Point x0 = 0.25, x2 = 0.5, x3 = 0.25, x4 = 0.25, x6 = 1.
     - Cover [2, 3, 5, 6, 0]. Expected [2, 3, 5, 0].
     - M08 gives [3, 5, 0], whose exact weight equals the capacity.
   A generic close: a seeded test with weights from {1, 1 + 2⁻⁵², 2⁻⁵³, 2⁻⁵², 3·2⁻⁵³} and capacities one ulp around a subset sum, checking "the exact weight exceeds the capacity" in scaled integers.

2. medium · specification and cost (author's C and B, graded for this step).
   (i) "Minimal" fails exactly far more often than the row suggests. In my run (exact pass with the row's order in rationals, the pass as built on doubles, compared):
     - 80 of 2,141 results are not minimal for the exact weights: 5 of 520 greedy covers, 75 of 1,621 of my own.
     - By kind: ulp 36, tiny 29, mixed 10, decimal 4, and the whole-weight case of finding 3.
     - 129 results differ from Lean's exact pass.
     - Mostly the capacity is within an ulp of a subset sum, which is not ordinary data. But mixed magnitudes such as weights 1e16, 1, 3 lose items with a margin of 0.7 to 3.0: whole items not dropped (r8, r112).
   (ii) The row's "minimal for the downward sums" is not well defined, and is false for other groupings. What the code guarantees: for each kept j, sumDown(the weights kept before j, chained in visit order; the downward suffix chain of every item visited after j, dropped ones included) ≤ capacity.
     Proposed wording for the row: "otherwise, for each item kept, the lower bound the pass computed at its visit (the weights kept before it, summed downward in visit order, plus the downward suffix sum of the items after it) is at most the capacity. Without it the exact weights may still exceed the capacity, by no more than the rounding of those sums."
   (iii) Author's B is confirmed by count. On 7 results, the cover given was certified by a sequential downward sum but the result is not (r5 and r334 among them; 2 from greedyCover). The 4th step's sequential re-check would refuse them: a cut lost. Only ulp-edge data. Medium (cut lost, not ordinary).

3. low · wording (doc of minimalCover). "minimal for the exact weights wherever the sums are exact (whole weights below 2⁵³…)" is false: whole weights below 2⁵³ do not make the sums exact. Run, instance h-whole53:
   - Weights [2⁵³−1, 2⁵³−1, 1, 1], capacity 2⁵⁴−2, x = [0.5, 0.5, 0, 0.25], cover [0, 1, 2, 3].
   - The code returns [0, 1, 2, 3] (exact weight 2⁵⁴ > capacity).
   - Without position 2 the exact weight is 2⁵⁴−1 > capacity: not minimal.
   It should say "whole weights whose total is at most 2⁵³". The row's own "(knapsacks with whole weights)" needs the same qualifier. Strength only.

4. medium · proof gap, now closed in my work folder. The doc rests "a cover by the last test that dropped an item" on V4 plus V5. But V5 is about the exact `pass`, and nothing in the Lean files covers a pass whose test is a lower bound. I wrote /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.2/work/PassLB.lean (core Lean 4.36, exit 0; axioms propext, Classical.choice, Quot.sound only). It defines `passT` with any test t, proves `passT_cover` and `passT_from_cover`, and proves `passT_not_minimal`. In words: if every "yes" of the test implies cap < wsum kept + wsum rest, then the result of a pass from a cover is a cover, whatever the weights. And a sound but inexact test (weights 1, 1, ε, ε, capacity 1) keeps [1, ε, ε], which is not minimal. The code's test is such a t, because its inputs are functions of the lists kept and rest. The soundness of each test is U6/U4b. The claim is true, and the proof is now written.

5. low · the code, a precondition (author's 7). A position given twice is "weighed twice". Run, h-duppos:
   - Weights [3, 1], capacity 5, x = [1, 0], cover [0, 0, 1].
   - Result [0, 0]: it drops position 1 on the strength of 3 + 3 > 5, though {0} weighs 3 ≤ 5. A real cover {0, 1} (4 ≤ 5, not a cover in fact) … in short: the result is garbage when the precondition is broken.
   - coverCut refuses duplicates, and greedyCover never makes them. Unreachable from the pipeline: low.

6. low · cost. after[0] is computed and never read (mutant M14 is equivalent for this reason). One wasted addition. Otherwise as the doc says.

Nothing found outside my step beyond the author's own B and C.

ANSWERS
Q1. Generator: /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.2/work/gen.py, seed 0x9202, plus 8 hand-made cases.
   - Rows: 538. Kinds: whole 1–20; whole 2⁵⁰–2⁵³; multiples of 2⁴⁸; decimals 0.1–3.3; uniform; ulp-size weights; tiny/subnormal; huge up to 1.7e308; mixed magnitudes.
   - Capacities: zero; a fraction of the total rounded up; a subset sum exactly, one ulp below, one ulp above.
   - 30% complemented; 15% with a column held twice. Points in [0, 1], a little outside (±1e-9, 1 + 2⁻⁵², −2⁻⁶⁰), and with ties.
   - Covers: greedyCover (538 calls: 520 covers, 18 nil) plus up to three of my own covers per row, random subsets in random order that exceed the capacity exactly (1,614).
   - Swift dump: /private/tmp/claude-501/s/496794050816/scratchpad/pkgr92/Tests/ZTronLPBranchAndBoundTests/ZReview92Scratch.swift. Exact checker: /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.2/work/check.py (Fractions).
   - Results: 2,141. Every one is an ordered sub-list of the cover given, with no repeats. Every one with a real cover given is a cover in exact rationals.
   - The only "failures" are the hand cases outside the contract: duplicate position (finding 5); empty cover → [] (not a cover, capacity ≥ 0, which coverCut refuses); a non-cover → returned unchanged, as documented; NaN at a cover column → nil, as designed.
Q2. 80 of 2,141 results have an item removable in exact arithmetic (finding 2). Zero among the whole-weight rows whose sums stay ≤ 2⁵³. One whole-weight case above that (finding 3). The row's sentence is not true as written; wording proposed in 2(ii).
Q3. The order is checked: largest slack first; ties by column, then position, then place. The pass goes on past an item it keeps (M11, stop-at-first, is killed).
   - Line by line against `pass`: visit[v] is j; after[v+1] is a downward lower bound of wsum rest over all later items, dropped or not, as in Lean; kept is a downward lower bound of wsum kept; drop iff sumDown(kept, after[v+1]) > capacity, which is Lean's `cap < wsum kept + wsum rest`.
   - Every test is about the set kept ∪ rest, and the last drop certifies the result (PassLB).
   - The 129 differences from the exact pass are all from rounding.
   - Cost for 10⁶ items: about 3·10⁶ sumDownward calls (n suffix, n tests, ≤ n kept; about 7 flops each), plus 10⁶ subtractions, plus one O(n log n) comparison sort. Memory about 25 MB: slack 8 MB, visit 8 MB, after 8 MB, keep 1 MB, plus the sort's buffer and the output.
Q4. Inputs the row does not speak of:
   - A non-cover comes back unchanged (run).
   - A position twice: wrong result (finding 5).
   - Out of range: traps. This is a documented precondition, unreachable from greedyCover. Low; I agree with the author's choice.
   - Empty cover → [] (run).
   - NaN at a cover column → nil (run). NaN at another column → not read, result [1, 2] (run).
   - ±∞ in x: no NaN, order total, result valid (run, h-inf-x).
   - Plain and complemented items on one column: handled by position (run).
   - A point shorter than the columns traps (by reading; not run).

TESTS: MUTANTS (run, lane filter plus my dump; source restored after each)
   - M01 slack ascending: killed (DownwardSums, OrderTies, PassGoesOn).
   - M02 column tie reversed: killed (OrderTies).
   - M03 position tie reversed: survives. It changes 6 results on rows where a column is held twice. Smallest kill: weights [2, 2, 2], columns [0, 0, 1], capacity 3, x = [1, 1] (all three slacks 0), cover [0, 1, 2]. The visit order is 0, 1, 2, so position 0 is dropped and the result is [1, 2]. Under M03 the order is 1, 0, 2 and the result is [0, 2]. (Hand-derived.)
   - M04 suffix nearest: survives (finding 1).
   - M05 suffix upward: survives (finding 1).
   - M06 test upward: killed (DownwardSums).
   - M07 `>=`: not run. The process was killed by SIGTERM with an empty log.
   - M08 kept nearest: survives (finding 1).
   - M09 kept upward: killed (DownwardSums).
   - M10 test includes itself: killed (5 tests).
   - M11 stop at the first kept: killed (CoverIsMinimal, PassGoesOn).
   - M12 output in visit order: killed (3 tests).
   - M13 suffix misses the last item: killed (4 tests).
   - M14 (suffix misses after[0]): equivalent by reading.
   - M15 to M18: still running at report time.
   "Done when" against its test: theCoverIsMinimal states what the row asks (example plus 100 random knapsacks, checked in integers). But it only feeds covers from greedyCover, and only whole weights 1–20, so the "always a cover" half of the amendment is untested under rounding.

DOCS AND PROOF
   - The false sentence is finding 3.
   - "Minimal for the downward sums" is ambiguous (finding 2).
   - "A cover by the last test that dropped an item" rested on no Lean theorem until PassLB (finding 4).
   - The other citations are accurate: V5_one_pass_minimal, V5_stopping_is_not_minimal, U6, U4b, V1. Note that V5 needs a cover as input, which the doc correctly leaves to the caller.

WHAT I DID NOT CHECK
   - Mutants M07 and M15 to M18: their results are not in.
   - Suggested tests (a), (b) and the M03 test were worked by hand, not run as tests.
   - Lean files of the brief were not recompiled.
   - The trap on a short x was not run.
   - Covers above about 12 items, and the million-item cost, were not run (reasoned only).
   - No other step was reviewed.

Leftovers in the package copy: ZReview92Scratch.swift is still there. The mutant runner (/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.2/work/mutants.py) may still be running and restores KnapsackCoverCuts.swift after each mutant.
