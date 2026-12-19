<!-- Review of step CUT-20.2 by an Opus 5.5 · high sub-agent, 2026-12-18 (121,158 tokens, 19 tool uses, 7.5 min). The reviewer's final message, saved by the session; the reviewer read frozen copies of the step's files and wrote nothing in the project. -->

Review of CUT-20.2 (`MIRCuts.mirRow`, `quotientDownward`, the window constants and the tests)

Method: I wrote a line-for-line Python port of `mirRow` and `quotientDownward`, with an exact fused multiply-add emulated in `Fraction`. I checked every stored number against the formula computed in exact fractions of the doubles. I also ported the five `mirRow` tests and ran them against the mutants you listed plus a few more. Scripts are in /private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/scratch/ (sim.py, tests.py, search.py, extreme.py, qd.py). No Swift was built or run, and nothing was written to the project.

**No critical or high finding in the code.** The code as built produced no stored row stronger than the formula in:
- 60,000 random inputs, including decimal data and non-dyadic δ;
- 36,000 accepted rows from 80,000 extreme inputs: subnormal and huge δ, a′ and b′, −0.0, 2⁵²+0.5, 2⁵³, tiny â in (−1, 0), and b′ placed close to the window's ends.

Findings, most severe first:

1. **Medium (tests). `theStoredRowIsNotStrongerThanTheFormula` cannot fail for most of the directions it is named for.** File: Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift:1161. Its seven witnesses catch only three single flips: β̂ to nearest (witness 2), the weight quotients to nearest (witnesses 4 and 6), and g upward or to nearest (caught by `aFractionThatIsNoDoubleIsRoundedDown`). All five `mirRow` tests pass with each of these flips, and each one produces rows stronger than the exact formula on many random inputs. Smallest witness for each (row a′·x̄ − 1·s ≤ b′, divisor δ):
   - **f to nearest:** a′ = −4, b′ = −0.3, δ = 1. The weight comes out 3.333333333333333 against the exact 3.33333333333333345… The point x̄ = 0, s = 0.3 satisfies the row (−0.3 ≤ −0.3) but violates the stored cut (−0.9999999999999999 ≤ −1 is false), so this is a real invalid cut. The code as built gives 3.3333333333333344, which is valid.
   - **f downward:** a′ = −1.45, b′ = −0.45, δ = 1. The coefficient is above the formula's. Note the only test row with β̂ in (−1, 0) and an inexact 1 + β̂ is b′ = −1e-20, where f is refused either way.
   - **ratio a′/δ to nearest:** a′ = −3.6, b′ = −3.95, δ = 3. Coefficient −1.631578947368421, above the formula's.
   - **excess g − f upward:** a′ = −3.05, b′ = 0.1, δ = 1.
   - **share to nearest:** a′ = −3.05, b′ = −3.9, δ = 1.
   - **n + share to nearest:** a′ = −3.3, b′ = −3.9, δ = 1.
   - **1 − f on the wrong side, in the share only:** a′ = 0.1, b′ = 0.05, δ = 1.
   - **1 − f on the wrong side, in the weight only:** a′ = −4, b′ = 0.05, δ = 1. Weight 1.0526315789473684, below the formula's.

   The witnesses were chosen so that the formula done *entirely* to nearest is on the wrong side; I confirmed that for all seven. They were not chosen to make each single rounding decisive, which is what the test's name promises.

2. **Medium (tests). The "uncertain" branch of `quotientDownward` is never exercised.** File: Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift:1205, function at Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift:717. The 2,000 random pairs lie in [0.001, 1000], and `quotientDownward(1e-320, 1e10)` takes the `q == 0` shortcut, so deleting `|| uncertain` passes every test. The branch is needed: in 300,000 extreme pairs, removing it returned a quotient above the exact one 10,484 times. Example: x = 1.4551804149449e-310, y = 1.726160611769185e-116. Here q·y is below 2⁻⁹⁶⁸, the remainder underflows to 0, and q to nearest (above the exact value) is kept. Such a ratio can reach `mirRow` through a′/δ with subnormal data.

3. **Medium/low (could be argued high under your "healthy row refused" rule). Two-decimal right-hand sides at the window's ends are refused.** File: MIRCuts.swift:679. With δ = 1, 74 of the 100 rows x̄ ≤ k + 0.95 for k = 0…99 are refused (k = 2–7, 32–35, …), and likewise 74 of 100 rows x̄ ≤ k + 0.05 (3.05 has the double fraction 0.0499999999999998, below the double 0.05). The specification's letter on decimal data (f = 0.95, or 0.05) accepts them.
   - The doc gives the 3.95 case, but attributes it to "the window is read on the computed f". With δ = 1 the computed f equals the exact fraction of the double. The refusal comes from how the decimal is stored as a double, not from the upward rounding.
   - The computed-f effect itself is only one unit in the last place of β wide. Example: b′ = −114.15, δ = 3 has the exact fraction 0.9499999999999981 and is refused.
   - The test checks only the 0.05 end at 0.05 itself, which is exact. Nothing at the 0.05 end like 3.05 is tested.

4. **Low (false doc sentence). "What is given away" (MIRCuts.swift:659–663) is wrong twice.**
   - **(a) The size of the loss.** The loss is not "a few units in the last place of β, taken over 1 − f". It is in units of the last place of â and of the coefficient itself, and through f it can be up to 1/(1 − f)² (400×) one unit of β.
     - a′ = 2⁵⁰ + 0.75, b′ = 0.3, δ = 1: stored 1125899906842624.5, formula 1125899906842624.857…, loss 0.143. One unit in the last place of β is 5.6e-17.
     - a′ = 1e9/3, b′ = 0.25, δ = 1/3: loss 5.8e-7.
   - **(b) The exactness claim.** "(dyadic data, a divisor that is a power of 2) … the row stored is the formula's, exactly" is false on two counts:
     - (g − f)/(1 − f) and w/(1 − f) are generally not doubles even for dyadic data. Example: a′ = 0.5, b′ = 0.25, δ = 1 gives a coefficient of 1/3 and a weight of 4/3, stored rounded.
     - The uncertain step perturbs exact quotients of tiny data. Example: a′ = δ = 2⁻¹⁰⁰⁰, b′ = 2⁻¹⁰⁰¹, w = 2⁻¹⁰⁰⁰ stores 0.9999999999999997 (not 1), −1.0000000000000007 for −δ, and a weight of 2.0000000000000013 (not 2).

     The direction is right in all of these; only the wording is false.

5. **Low (false doc sentence). `quotientDownward` (MIRCuts.swift:710) says "never above the exact quotient", but on overflow it returns +inf, which is above the exact quotient.** Example: `quotientDownward(1e300, 1e-300)` = inf, and the test pins this at line 1205+. The correct downward answer is `greatestFiniteMagnitude`. Unlike `Tableau.quotientUpward`, for which inf is the right side, this is not a true mirror. Every caller in `mirRow` rejects non-finite results (`ratio.isFinite`, `beta.isFinite`; `share` cannot overflow), so there is no effect today. It would matter for a future caller.

**Checked and found sound:**
- **The directions, in exact fractions.**
  - β̂ ≥ b′/δ for either sign, including underflow (stepped up for b′ ≥ 0; −0 for a negative b′, then refused).
  - k = ⌊β̂⌋ is an integer, f ≥ β̂ − k ≥ 0, so k + f ≥ b′/δ.
  - β̂ − k is exact for β̂ ≥ 0 and for k ≤ −2 (Sterbenz); it can round only for β̂ in (−1, 0), where f can reach 1 and the window then refuses it.
  - Per term, n + g ≤ â ≤ a′/δ, with 0 ≤ g < 1 always (g = −0.0 where â is an integer), and n an integer.
  - excess = (g − f) rounded down ≥ 0, `restUpward` ≥ 1 − f ≥ `restDownward` > 0, share rounded down, sum rounded down: these are exactly D3's hypotheses. The weight is D4's.
  - When accepted, k = ⌊b′/δ⌋ exactly (β̂ crosses an integer only by landing on it, which gives f = 0 and a refusal), so the `MIRRow.rhs = ⌊β⌋` doc holds. n = ⌊a′/δ⌋ except in the tiny-data case of finding 4(b).
  - Inputs covered: a′ < 0; a′/δ an integer only after rounding (stored m − ulp/(1 − f) ≤ formula); â = −1e-20 (−2.2e-16 ≤ −2e-20); β̂ < 0; f = 0.05 and 0.95 exactly; δ in {subnormal, 1e-300, 1e300, 1.7e308}; −0.0 as a′, b′ and w.
- **`quotientDownward` for x ≥ 0, y > 0:** never above the exact quotient whenever its result is finite (300,000 pairs including subnormal operands and quotients). Underflow to 0 is safe. The 2⁻⁹⁶⁸ threshold is the right one: above it the remainder is a nonzero multiple of at least 2⁻¹⁰⁷³ and keeps its sign. NaN passes through. The signed variants are correct.
- **Lean.** D5 is stated for any integer k, any f in [0, 1) with b/δ ≤ k + f, and any n and g with n + g ≤ a/δ and 0 ≤ g < 1. So computing k from β̂ rather than b′/δ, and putting the computed f inside G and the weights, are both covered. D3, D4 and M3 match the code's operations one for one, with G defined as `n + if g ≤ f then 0 else …`. Nothing the code relies on is uncovered except the caller's promises: that x̄ are integers ≥ 0 and t ≥ 0 (CUT-19's job), and that `weight ≥ 0`, which the code guards.
- **The `>=` for `>` mutant in `g > f`** is equivalent: at g = f the share is 0.
- **Window mutants** (either end exclusive) are killed.
- **The tests' own arithmetic:** the worked example; the δ = 3 row is exact; the seven witnesses' expected numbers are right, and on each one the formula done entirely to nearest is on the wrong side; the T5 point x̄₁ = 1e20, x̄₂ = 3 is right.
- **The constants doc's "at most 20 times the row's"** holds in magnitude: |G| ≤ |ā|/(1 − f).

**Not checked:** I did not open NOTES.md from line 7029, CutPool.swift, Cut.swift or Cuts.swift. I did not read sections K, U and T of the Lean file beyond their statement names, and did not recompile it. My port assumes Swift's `rounded(.down)`, `nextUp`/`nextDown` and `addingProduct` behave as IEEE (`addingProduct` emulated exactly); this matters only in edge cases. I did not check how the cut is evaluated later in floating point (CUT-21/22).
