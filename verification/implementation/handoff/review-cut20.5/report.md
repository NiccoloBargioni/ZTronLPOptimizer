<!-- Review of step CUT-20.5 by an Opus 5.5 · high sub-agent, 2026-12-18 (120,875 tokens, 23 tool uses, 5.2 min). The reviewer's final message, saved by the session; the reviewer read frozen copies of the step's files and wrote nothing in the project. -->

Review of CUT-20.5 (complementation pass). This was a read-only review: I built and ran nothing. I did the arithmetic exactly with python3 -I and Fraction, using scratch files under /private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/scratch/ (a.py and b.py).

I found nothing critical or high. There is 1 medium finding and 3 low ones.

FINDINGS

1. MEDIUM: the pass costs quadratic time per row and has no cap.
   - Where: MIRCuts.swift lines 977-990 and the doc line at 974.
   - What happens: each eligible term (0 < x̄* < upper) costs one full `bestRounding`. That is a sort of the divisors (O(n log n)) plus up to 9 roundings and 9 efficacies (O(n) each). Over the n eligible terms that is about n·(n log n + 9n).
   - Concrete input: a row with 20,000 integer terms strictly between their bounds. That comes to roughly 6e10 elementary operations for one base row, which is minutes. A smaller row of 2,000 terms is about 0.5 s. These are my estimates; I measured nothing.
   - Why it matters: nothing in §6.10, the row or the separator handed over so far limits the number of terms. At an LP vertex the number of fractional integers is bounded only by the size of the basis, and an aggregation of up to 5 rows (CUT-21) only makes rows longer.
   - The doc's cost sentence is true, but it does not warn about this.
   - Reference practice: as I recall HiGHS (cmirCutGenerationHeuristic) and SCIP, they evaluate each flip at the best δ already found, which is O(n) per flip. I did not check this against their source: I could not find the HiGHS source on disk in my budget. Here every flip re-searches all the divisors, which costs about 10 times more. The row text asks for "the efficacy of `bestMIRRow`", so the code follows the row. The finding is the unbounded cost, not a deviation from the row. CUT-22 could cap the terms per pass, or the pass could evaluate at the best δ only.

2. LOW: a sentence of the doc comment is false.
   - Where: MIRCuts.swift lines 970-972. It says: "A term the first substitution left at a multiple of the divisor gives the same cut both ways (K5_multiple, K5_cut_coefficient), and is not kept."
   - The step's own hand-built row contradicts it. Take `x̄₁ + 2x̄₂ ≤ 4.5` at (2.25, 1). The best divisor is δ = 1, and x̄₁'s coefficient 1 is a multiple of it. Turned at δ = 1, the row gives `−x̄₁′ + 2x̄₂ ≤ 1`, which is `x̄₁ + 2x̄₂ ≤ 4` again: the same cut.
   - Yet the change is kept, because the turned row's δ = 2 cut reaches 0.25/√2 = 0.1768 against 0.25/√5 = 0.1118.
   - K5 only says the cut for that one δ is unchanged. The turn changes the cuts for the other divisors, and it changes the order and cut-off of the divisor list (x̄* becomes R − x̄*). So a multiple-of-δ term can be kept.
   - Correct wording: "gives the same cut for that δ; it is kept only if another divisor gains."

3. LOW: `theSideOfATurnedRowIsRoundedUpward` cannot fail for a side rounded to nearest by one fused multiply-add.
   - Where: MIRCutTests.swift line 1444.
   - In its case 0.3 − 0.1·3, the exact side −2⁻⁵⁵ is itself a double.
   - So `r.rhs.addingProduct(-a, R)`, which is one rounding to nearest, returns −2.7755575615628914e-17, the value expected. That implementation does not keep the side at or above the exact one in general, yet it passes.
   - The test only catches the unfused `r.rhs - a*R`, which gives −5.55e-17.
   - A case that separates them: rhs = 1.0, coefficient 0.1, upper 3.
     - Exact side: 1 − 3·Fraction(0.1) = 0.69999999999999998335…
     - To nearest (fused or not): 0.7, which is 0.69999999999999995559…, below the exact side (exact − 2⁻⁵⁵, checked in Fraction).
     - Stored upward it must be 0.7000000000000001.
   - The two other cases I tried, (1, 0.1, 7) and (0.5, 0.1, 3), are also below exact when rounded to nearest.

4. LOW: no test exercises the 1e-9 gain itself.
   - Where: MIRCuts.swift line 986 and MIRCutTests.swift lines 1501-1600.
   - Replacing `> held + complementationGain` with `> held` passes both hand-built cases:
     - In `complementingNeverLowersTheEfficacy` the tie for column 1 is exact: 0.25/√2 both ways, since the violations are 0.25 exactly.
     - In `whatThePassLeavesAlone` (2x̄ ≤ 1 at 1/6), the turned efficacy comes out lower: 0.16666666666666663 against 0.16666666666666666, exactly 2⁻⁵⁵ less (computed in doubles as the code does). So that mutant does not keep it either.
   - Whether the 200 random rows catch the mutant depends on whether some flip rises by less than 1e-9 by rounding alone.
   - That is plausible: the term that gives the best δ always has ā = ±1, a K5 multiple. Flipping it changes only the stored side and β by rounding, and that is exactly the case the constant's doc describes.
   - But nobody has measured it. One hand-built row where the flip of the best-δ term rises by one ulp would make the gain tested.

CHECKED AND FOUND SOUND

- **Validity (K1, K2, K3):**
  - The turn is the exact identity x̄ = R − x̄′ (K1). The coefficient is negated exactly, and the side b′ − a′·R is held to second order with `Tableau.addProduct` and stored by the CUT-19 `storedUpward`. That is the same pattern as `substituteIntegers`, so the stored side is not below the exact one and the turned row is implied by r at every point.
  - x̄′ ≥ 0 and integer needs R to be the range exactly (K2). The check `0 ≤ upper < 2⁵³` is sufficient: L and U are integer-valued doubles (from `rounded(.down)` and `rounded(.up)`), and rounding to nearest is monotone. If the exact U − L were ≥ 2⁵³, fl(U − L) would be ≥ 2⁵³ and refused. Below that the exact integer is a double, so `upper` equals it.
  - Crossing bounds (upper < 0), NaN, +∞ and overflow to +∞ are all refused. upper = 0 is accepted and harmless: x̄ ≡ 0, and the pass never reaches it because it needs 0 < x̄* < 0.
  - `complemented` toggles to "U − x" or "x − L" consistently, given R = U − L exactly.
  - A side that is infinite, a NaN coefficient (error becomes ∞) and an overflowing product all give nil.
- **Bounds that have moved:** a turned term makes the cut depend on the other bound (U for a shifted term). That is valid at every point within the [L, U] the substitution read. A cut built from node bounds and stored globally, or a way back (CUT-20.6) that reads moved bounds, is the same open issue as CUT-19's closing-review finding 2(a) (a term does not hold its bound). The pass adds no new kind of exposure, but more terms now depend on U.
- **The pass:**
  - It goes in the order of `integerTerms`.
  - Eligibility is read on the current row and point. For term p these are its original values, because only earlier indices change.
  - Each term is visited once, so no term is turned twice.
  - It terminates: one loop over the terms.
  - nil counts as 0, so a row without a rounding can gain one, as intended. A tie or a nil candidate against a nil held rounding is not kept.
  - The returned efficacy is never below `bestMIRRow`'s on the input: it starts there and only rises, each time by more than 1e-9.
  - The row, the point and `best` returned belong together: `best` is `bestRounding(turned.row, turned.point)` of the kept pair, or the initial one when nothing was kept.
  - The doc sentence "nil … then nothing was kept" is true.
- **The tests:**
  - `complementingNeverLowersTheEfficacy` fails for:
    - a pass that keeps every change, or keeps changes that lower the efficacy (`after >= before`, and `after > before + 1e-9` per turned row);
    - a comparison with `>=` (with nil against nil it would keep turns on rows without a rounding, which the turned-row check rejects; and the exact tie on column 1 of the hand-built row would be kept);
    - a pass that forgets to move the point (`passed.point.integer[p] == was.upper − x̄*`, and the hand-built point (0.75, 1)).
  - I checked the hand-built row's arithmetic by hand, with the divisor order and the halvings:
    - As given: δ = 1 gives 0.25/√5 and δ = 2 gives −0.25.
    - Column 0 turned: rhs 1.5, divisors [2, 1]; δ = 2 gives β = 0.75, coefficients (−1, 1), rhs 0, efficacy 0.25/√2.
    - Both turned: rhs −4.5; δ = 2 gives β = −2.25, k = −3, coefficients (−1, −1), the same 0.25/√2 exactly. Halvings 0.5 and 0.25 give f = 0 and are refused.
    - Every value is dyadic, so the `==` comparisons hold exactly.
  - `oneTermIsSubstitutedTheOtherWay`: 7.5 − 12 = −4.5, 7.5 + 12 = 19.5, the point 6 − 2 = 4, and twice turned gives the row back. 2⁵³ − 1 is accepted, and the overflow case (1e300·1e15) gives nil.
  - `theSideOfATurnedRowIsRoundedUpward`: its constants are right (0.3 = 10808639105689190·2⁻⁵⁵, 3·0.1 = 10808639105689191·2⁻⁵⁵), apart from finding 3.
- **Registry and lint:** the new constant has a doc and a "Protects:" line, and its reason is accurate (the best-δ term always gives a K5 tie broken only by rounding). The literal 2⁵³ in MIRCuts.swift has no negative exponent, so lint rule D14 does not apply.

NOT CHECKED

- I ran nothing. The "measured" counts in the test comment (31/13/18 and 127/57/72) and the `rows/4`, `rows/10` floors are unverified, and so is whether any random row exercises the gain (finding 4).
- The Lean file was not recompiled; I read the K statements only.
- I did not check HiGHS or SCIP source for their flip rule or threshold (finding 1 cites them from memory).
- I did not read `Tableau.sumUpward` or `renormalized` beyond what CUT-19 already reviewed.
- How CUT-21 and CUT-22 will produce `upper` or cap the terms is not built yet, so not checked.
