<!-- Review of step CUT-20.4 by an Opus 5.5 · high sub-agent, 2026-12-18 (116,800 tokens, 18 tool uses, 6.9 min). The reviewer's final message, saved by the session; the reviewer read frozen copies of the step's files and wrote nothing in the project. -->

Review of CUT-20.4 (`bestMIRRow` / `bestRounding`, `MIRRow.violation` / `efficacy`, `mirHalvings`, tests under `// MARK: CUT-20.4`)

I read only the frozen files and wrote nothing in the project. To check the tests, I modelled `mirRow`, `divisors` and `bestRounding` in Python with exact directed rounding through `Fraction`, plus five mutants. The scripts are in /private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/scratch/ (model.py and run1.py to run5.py).

No critical or high finding: every row returned is a `mirRow` of `r`, so it is valid whichever divisor is picked.

FINDINGS

1. MEDIUM: reading (a) applies the tie rule to the choice of which divisor gets halved, and that can lose a more efficacious cut. The tie rule also fails to fire under rounding.
   - Where: MIRCuts.swift, the list loop of `bestRounding` (`tried.efficacy == held.efficacy && tried.delta > held.delta`). It is pinned by `amongEqualEfficaciesTheLargerDivisorWins`.
   - What the row says: "the highest positive efficacy wins, ties to the larger δ". Grammatically the tie rule belongs to the final winner, not to "the best one" that is halved.
   - Exact case, the test's own point A: `−x̄₁ + 1.5x̄₂ + 1.75x̄₃ ≤ 0.75`, uppers (3, 3, 1), x̄* = (1.25, 0.5, 1), list [1, 1.5].
     - δ = 1 and δ = 1.5 give the identical row, efficacy 0.25/√3 = 0.14434. The code takes 1.5 as best.
     - Its parts 0.75, 0.375 and 0.1875 give no row, so the answer is δ = 1.5 at efficacy 0.14434.
     - A part of the other tied divisor, δ = 0.5, gives `−2x̄₁ + 3x̄₂ + 3x̄₃ ≤ 1`: violation 1, norm √22, efficacy 0.21320. It is never tried. A strict `>` with the first-of-list kept (what I recall SCIP and HiGHS doing; I did not check that here) would return it.
   - In doubles, two divisors that give the same exact row get efficacies that differ in the last bits, so the "larger δ" rule is decided by rounding noise.
     - Input: a′ = (0.9, −1, 1.2), uppers 5, b′ = 1.8, x̄* = (3.5, 0.875, 2.5), list [0.9, 1.2, 1].
     - δ = 1.2 and δ = 1 both round exactly to `0.5x̄₁ − x̄₂ + x̄₃ ≤ 1`. The computed efficacies are 1.5833333333333328 and 1.5833333333333333.
     - So δ = 1 wins against the rule, its part 0.25 is halved in, and the answer is δ = 0.25 at efficacy 1.9114.
     - Under the rule as written, the answer would be δ = 1.2 at efficacy 1.5833 (its parts give no row).
   - This is the questionable one of the four readings. It needs your decision, or the owner's (an open choice).

2. MEDIUM, forward hazard for CUT-20.5: `bestRounding` throws away the best row when its efficacy is ≤ 0.
   - CUT-20.5 keeps a complementation flip "when the efficacy of `bestMIRRow` rises by more than 1e-9". §6.10 step 4 says the change is kept "when the efficacy rises".
   - With answers gated at > 0, a flip that raises a non-violated best row (say from −0.1 to −0.01) reads as nil → nil and is not kept. A row that needs two flips to become violated is then lost.
   - `bestRounding` should expose the unclipped best, or CUT-20.5 should not be built on the clipped one.
   - I did not construct a two-flip instance; CUT-20.5 is not built.

3. LOW, test gap: "halves the wrong divisor" and "compounds the halvings" are not pinned. I ran every input of the four CUT-20.4 tests through the mutants.
   - Killed:
     - `>=` among the parts (by `doubled`)
     - returning a non-positive efficacy (by the points x̄₁ = 0.25 and 0.5)
     - the list without its tie rule (point A of the ties test)
     - "halve the first divisor of the list" (point A)
   - Survive every test, with identical answers:
     - (i) compounding: `winner.delta / part`, so the parts become δ/2, δ/8, …
     - (ii) halving the last divisor of the list
     - (iii) halving the largest δ of the list
   - One input kills all three: a′ = (3, 0.75, 1.25), uppers (3, 5, 5), b′ = 1, x̄* = (0, 3.125, 2.625), list [0.75, 1.25].
     - Correct: δ = 0.1875, efficacy 1.38559, row `16x̄₁ + 4x̄₂ + 6.5x̄₃ ≤ 5`.
     - Compounding: δ = 0.01171875, efficacy 1.38657.
     - Last-of-list or largest δ: δ = 0.625, efficacy 1.46768.
   - Note that both mutants find a more efficacious cut than the rule.
   - `theMostEfficaciousDivisorWins` cannot catch (ii) or (iii): in both of its point orders, none of 1.75's parts beats 1.25's row.

4. LOW, false doc sentence: `MIRRow.efficacy` says "nil where the norm is 0 (a row without a coefficient cuts nothing off)".
   - A row with every coefficient 0 and rhs < 0 is `0 ≤ k` with k < 0, which cuts off every point.
   - The test builds exactly that: `empty`, rhs −1, violation +1 at the point, efficacy nil.
   - It cannot come out of `bestRounding`: the divisor's own term always has |G| ≥ 1 (see below).

5. LOW: the norm overflows for coefficients or weights above about 1.34e154, and the row is refused (pinned by the `huge` test).
   - Input: a′ = (1, 1e160), δ = 1. The second coefficient's square is +∞, so the efficacy is nil and the row is passed over.
   - The quotient violation/norm is perfectly representable if the norm is computed with scaling (divide by the largest |coefficient|).
   - This needs a ratio above 1e154 between coefficients of one row, so it is unrealistic. It is still a healthy row refused that a scaled norm would keep.

6. LOW: reading (d) and its doc. The behaviour is defensible: as far as I recall, SCIP and HiGHS also stop when no divisor gives a row (bestdelta unset); I did not check their source here.
   - The doc's parenthetical gives only "fraction outside the window, or the list was empty" as reasons.
   - A list divisor is also passed over when β or a coefficient is not finite, or the efficacy is nil (norm overflow, item 5). That is again a case where a part could have given a row.
   - The test `whenNoDivisorGivesARowNothingIsHalved` checks out exactly: δ = 4 has fraction 0.03125. The parts δ = 2, 1, 0.5 all give violated rows of efficacy 0.03125, and the answer is nil.

THE FOUR READINGS
- (a) The best is the highest efficacy whatever its sign: yes. The row's own test needs it, since δ = 1 is not violated and δ/2 is. Extending the tie rule to the choice of the divisor to halve is the questionable part (item 1).
- (b) `best/2`, `best/4`, `best/8`, each a division of the best divisor itself, a part replacing the holder only where strictly higher: matches the row and §6.10 ("the best of them divided by 2, 4 and 8"). Strict `>` with the parts in descending order does give the larger δ among equal parts and the list's best.
- (c) Only an efficacy above 0: matches "highest positive efficacy".
- (d) See item 6.

CHECKED AND FOUND SOUND
- Ties:
  - List: `tried.delta > held.delta` on bit-equal efficacies does what it says. Divisors are distinct, so no equal δ.
  - Parts: strict `>`, with `[2, 4, 8]` giving the parts in descending order.
  - NaN, ±∞ and −0.0: `efficacy` returns nil unless `norm > 0 && norm.isFinite && efficacy.isFinite`, so NaN and infinities never enter the comparisons. A −0.0 efficacy fails `> 0`.
- Norm underflow: it cannot reach `bestRounding`. Every tried δ is |a′_p|/2^k for some term p, so that term's G is exactly ±2^k.
  - This holds through the directed quotients: on the tiny-δ "uncertain" path, G ≈ 1 − ε via the g > f branch.
  - So the norm is ≥ about 1, and a 1e-170 coefficient elsewhere only loses precision in a negligible square.
- `first.delta / part`: exact unless the result is subnormal; δ/8 underflowing to 0 is refused by `delta > 0` in `mirRow`. The doc's "exact but for underflow" is true.
- Preconditions: `bestRounding` checks both counts before `divisors` (integer count) and `violation` (both counts). Every `mirRow` is term-for-term with `r`, so a caller passing a point of the same relaxed row cannot trip one.
- Sign of the violation: Σ G·x̄* − Σ ω·t* − rhs is above 0 where violated, as the doc says.
- Cost line: at most `maxDivisors` + 3 roundings. True.
- Test comment arithmetic, checked in exact fractions and through the double model:
  - `halvingIsTried`: −2/3, −1/24, `2x̄₁ − x̄₂ ≤ 0`, 0.25/√5 bit-equal, δ/4 and δ/8 give no row, the 1/4 and 1/2 points.
  - `theMostEfficaciousDivisorWins`: 0.6, 0.05/√1.36, 0.25/√2, the three parts `2.5x̄₁ + 2x̄₂ ≤ 3`, `5.5x̄₁ + 4x̄₂ ≤ 7`, `11x̄₁ + 8x̄₂ ≤ 14` (the first two stored 1 ulp below, as directed rounding should), and the exchanged point.
  - `amongEqualEfficaciesTheLargerDivisorWins`: both rows `−x̄₁ + x̄₂ + x̄₃ ≤ 0`, bit-identical; lists [1, 1.5] and [1.5, 1]; violations 0.25 and 1.25. In `doubled`, 0.25/√5 and 0.5/√20 are bit-equal because √(4x) = 2√x exactly.
  - `theEfficacyIsTheViolationOverTheNorm`: violation 4, efficacy 4/13 exactly, violation −13 and efficacy −1.
  - Every comment is correct. Every `==` on doubles holds in my model, which assumes Swift does not fuse `activity += c*x` into an FMA.
- Registry entry `mirHalvings`: sits with the other §6.10 constants and has a `Protects:` line. No negative-exponent literal, so the lint is not involved.

NOT CHECKED
- I did not build or run Swift; every outcome comes from the Python model of the code, not from the code running.
- I did not open the Lean files: this block cites no new lemma, and validity rests on `mirRow` (CUT-20.2).
- I did not check SCIP or HiGHS source; what I say about them is from memory.
- I did not read NOTES.md from line 7029, nor CutPool, Cut.swift or Cuts.swift.
- I did not construct a concrete two-flip case for item 2.
- I did not check that the project checkout matches the frozen copies; it does not yet contain CUT-20.x.
