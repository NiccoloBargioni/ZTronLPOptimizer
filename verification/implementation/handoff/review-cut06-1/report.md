# Review of CUT-06.1 (`substituteStructurals`), Opus 5.5 · high, 2026-12-12

The reviewer's report as it came (122,336 tokens, 15 tool calls, 6.7 minutes; read-only on frozen copies). Its scratch programs are kept in `models/`: `sub.swift` (the code with a mutant switch), `fuzz.py`, `twosum.py`.

CUT-06.1 review: `GomoryCuts.Substitution.substituteStructurals(of:)`

Verdict: I found no critical defect. For every finite input whose sums stay below about 2^1021, the two error bounds hold against exact fractions: about 180,000 cases, adversarial ones included, with 0 violations, and the row's hand values are right. The weak spots are the test and the edges of the contract. Nine of the 19 mutants I ran survive the step's test. The `abs` of both addition remainders and every upward sum except one are unpinned, so "in magnitude, summed upward" is only half asserted. The filter `column < coefficient.count` drops a term silently, and the errors come out NaN rather than +∞, which a later `E > 0` check reads as "no error".

Findings, most severe first

1. medium · test gap · new/GomoryCuts.swift:1396 (`abs(remainder)` in `add`) and :1407 (`abs(Tableau.sumRemainder(...))` in `addToConstant`). With either `abs` removed the test still passes: every addition remainder in the test is ≥ 0. Without the `abs` the error goes negative and the bound becomes false. In the fuzz, 4,391 and 1,929 of 20,022 cases broke the bound for these two mutants. Input that kills both (ran it):
 `substituted([(0, 1, true, 1), (0, 0x1p-53, true, 1)], structuralColumns: 1)` should give coefficient [-1], coefficientError [0x1p-53], constant -1, constantError 0x1p-53. The mutants give -0x1p-53 for one error or the other.

2. medium · test gap · new/GomoryCuts.swift:1397, 1407 and 1409 (`Tableau.sumUpward`, three of the four places). Each survives the test when replaced by a plain `+`: no sum of errors in the test rounds. The fuzz finds false bounds for all three (1,741, 135 and 961 cases of 20,022). Inputs that kill them (ran):
 - `:1397` (in `add`): `[(0,1,false,0),(0,0x1p-53,false,0),(0,0x1p-110,false,0)]`, n=1, gives coefficientError [(0x1p-53).nextUp].
 - `:1407` (the product's and the addition's remainders inside one term): `[(0,0x1p-110,false,1),(1,0.1,false,3)]`, n=2, gives constantError (0x1p-55).nextUp.
 - `:1409` (across terms): `[(0,0.1,false,3),(1,0x1p-110,false,1)]`, n=2, gives constantError (0x1p-55).nextUp.
 - The fourth place, `:1404` (the charge of the smallest double), is an equivalent mutant: there `lost` ≤ 2^-1022, so adding 2^-1074 is exact. Reasoned, and no violation in the fuzz.

3. medium · test gap · new/GomoryCuts.swift:1403 (`gamma != 0, bound != 0`). If the charge is also made when a factor is 0, the mutant survives, and the test has no bound of 0, the most common bound there is. It is strength only (2^-1074 per term). Kill (ran): the K2 input above, whose bounds are 0, must give constant 0 and constantError 0.

4. medium · the code / shape · new/GomoryCuts.swift:1428 (`for term in row.terms where Int(term.column) < coefficient.count`).
 - The only knowledge of n is `coefficient.count`, and the documented precondition is not checked.
 - If n is too small, structural terms vanish without a trace: `Substitution(structuralColumns: 1)` with `[(1, 2, false, 0)]` gives coefficient [0] and constant 0. Since γ ≥ 0 and t ≥ 0, dropping a term makes the cut stronger, so it would be invalid.
 - If n is too large, logical terms n..n'-1 are substituted as if they were structural.
 - CUT-06.2 or 06.3 should check `coefficient.count == lp.n`, or n should be stored. Reasoned.

5. low · the code / wording · new/GomoryCuts.swift:1392–1410 with new/Tableau.swift:185. Every non-finite error comes out NaN, never +∞, unlike `addProduct`'s convention ("+∞, never a NaN", Tableau.swift:258).
 - NaN is "not finite", so the doc's sentence holds. But `E > 0` is false for NaN. CUT-06.4 as worded ("a coefficient with coefficientError E > 0 moves") would neither move nor refuse such a coefficient.
 - Worse, a finite value with a NaN error is reachable from finite inputs, through the spurious overflow of 2Sum (point F). Ran:
   `[(0, 0x1.1d98a62559b1ep+1021, false, 0), (0, 0x1.fffffffffffffp+1023, true, 0)]`, n=1, gives coefficient -0x1.b899d676a9938p+1023 (finite) with coefficientError NaN.
   `[(0,1,false,0x1.1d98a62559b1ep+1021),(0,1,true,0x1.fffffffffffffp+1023)]` gives a finite constant with constantError NaN.
 - This breaks the type's contract ("at least what they are off by") and the doc's claim that only a non-finite γ or bound gives a non-finite error. Magnitudes of 2^1021 or more are not reachable from `gomoryRow` in practice, hence low.
 - The cheap fix would be `if !error.isFinite { error = .infinity }`, as `addProduct` does. A test of `== .infinity` would then pin it; today the test asserts only `!isFinite`.

6. low · wording · new/GomoryCuts.swift (type doc).
 - "Both remainders are exact, so the bound is one" says more than the code does: the fused remainder is exact only from 2^-968 on, which the next sentence qualifies, and the 2Sum remainder is exact only without its spurious intermediate overflow.
 - "A product below 2⁻⁹⁶⁸ … the smallest double is charged" omits the zero-factor exemption the code makes: a 0 product is below 2^-968 and is not charged.
 - Tableau.swift:181–184 ("exactly … Not a number when s overflowed or an operand is not finite") misses the case of a finite s with an overflowed intermediate.
 - "O(1) per term" is true.

7. low · test gap · `<` against `<=` at the threshold (:1403). The mutant survives. It is conservative only: it charges 2^-1074 on a product of exactly 2^-968, which is certified. Kill if wanted (ran): `[(0, 0x1p-484, false, 0x1p-484)]` gives constant 0x1p-968 and constantError 0.

8. low · shape. A second call of `substituteStructurals` on the same value adds every term again: coefficients double and errors grow. There is no guard. Reasoned.

Answers A to G

A. Bounds. A Swift copy of the code (compiled with swiftc, results as bit patterns), checked in Python fractions.
- Cases: 180,066 on the unmutated code (3 × 40,022 plus 2 × 30,022). This includes 22 hand cases:
- products of exactly 2^-968, just above it, and just below it with mantissas 1+2^-52 and 2-2^-52;
- products that underflow to 0 and subnormal products;
- MAX·2 and MAX·(1+2^-52), MAX + MAX on one column, and ±MAX cancelling;
- 0·inf, inf·0, NaN in γ and in the bound, inf on both sides, ±0, a zero γ.
- Generators: about 30% straddle 2^-968 (exponent sum -971 to -966), about 15% are near overflow, and about 15% are cancellations (the same γ at lower then at upper).
- Result: 0 cases where a finite error is below |exact − value|, 0 cases where a non-finite input gives a finite error, and 0 single-term coefficients with a nonzero error.
- Proof notes:
- The fused remainder is exact whenever |fl(γb)| ≥ 2^-968: then e_γ + e_b ≥ -970, so γb is a multiple of 2^-1074. This holds also when the exact product is just below 2^-968 and rounds up, and with a subnormal factor.
- Below the threshold, |r − fl(r)| ≤ 2^-1075, because |r| ≤ 2^-1022. So the smallest double is enough, also for an underflow to 0 and for a subnormal remainder of a normal product.
- Recording versus what was rounded away: the recorded error is Σ|remainders| rounded upward, plus 2^-1074 per tiny product. It exceeds the actual error only where signed remainders cancel, which is by design (for example 2^-54 against 0 in the test).
- Infinities and NaN: the error is always non-finite, but NaN (finding 5).

B. Row claims.
- Checked in exact arithmetic: 2·(x₁−1) + 3·(4−x₂) = 2x₁ − 3x₂ + 10, so C = -10 and the right-hand side is 1 + C = -9. 0.1 is 3602879701896397/2^55, and 3·fl(0.1) − fl(0.3…04) = -2^-55. Both match the test and the Lean.
- "Never read again from the problem" holds by the signature, which takes only the row. The test cannot do more than note it.
- "One ±γ_j is exact" is asserted (tenth, atUpper, plain).
- "In magnitude" is asserted only for the product remainder. "Summed upward" is not asserted at all (findings 1 and 2).

C. Mutants. All 19 were run on a transcription of `structuralShiftsAreSubstituted` with a mutant switch. M19 and M20 were modelled as a trap on the out-of-range index (in the real code, Swift's array index traps), not run as a real crash.
- Killed by the step's test:
- M1, coefficient sign at upper wrong;
- M2, constant sign wrong;
- M4, `abs` of the product remainder removed;
- M5, coefficient addition remainder not recorded;
- M6, underflow charge removed;
- M7, product remainder not recorded;
- M15, constant addition remainder not recorded;
- M17, bound taken with the wrong sign;
- M19, filter changed to `<=` (traps on column 4 of 4);
- M20, filter removed (traps).
- Survived:
- M3, `abs` of the coefficient sum remainder;
- M16, `abs` of the constant sum remainder;
- M11, M13 and M14, `sumUpward` replaced by `+` at :1397, :1407 and :1409;
- M12, the same at :1404 (equivalent);
- M8, the charge also made when a factor is 0;
- M9, `<=` at the threshold (conservative).
- With my five extra assertions (findings 1–3 and 7), every survivor is killed except M12. The fuzz also confirms that M3, M4, M6, M7, M11, M13, M14, M15 and M16 produce false bounds; M8, M9 and M12 never do.

D. Shape for the next steps.
- CUT-06.3 and 06.4 can read the public vars as they stand. A coefficient that cancels to exactly 0 with a nonzero error is kept by 06.3's rule ("coefficient or coefficientError not zero") and is moved by 06.4. That is fine.
- CUT-06.2 needs a new adder: `add` takes an exact value and has no product remainder or underflow charge for γ·a_ik. That is additive, not a rework. `private` is visible to an extension only in the same file. `addToConstant` is reusable for γ·bound.
- Two risks: the silent filter and the unstored n (finding 4), and NaN errors meeting `E > 0` in 06.4 (finding 5). A second call is not guarded (finding 8).

E. Docs and Lean.
- All five cited names exist. `const` = Σ sgn·γ·b with sgn = -1 at upper, the doc's C with the same sign. F3a is Σγt = Σcx − C. F3b is `r ≤ Σγt ↔ r + C ≤ Σcx`, so "≥ r becomes ≥ r + C" is right.
- F3_test_CUT_06_1 uses columns 0 and 1 where the test uses 1 and 2; the numbers are the same.
- The remainder theorems prove the midpoint and the evenness that the rounding needs.
- Wording issues are in finding 6.

F. `sumRemainder` is Knuth's 2Sum (six operations).
- Exact in the subnormal range: 200,000 random pairs, all exact.
- Not exact for every finite pair whose sum does not overflow. Of 997,520 near-MAX pairs, 15 had a finite sum but `s − x` overflowed to ±∞, and the remainder came out NaN. This is the known spurious overflow of 2Sum (Boldo, Graillat and Muller, 2017). Example: x = 0x1.1d98a62559b1ep+1021, y = -0x1.fffffffffffffp+1023.
- When the sum overflows or an operand is not finite, it returns NaN. `abs` and `sumUpward` pass the NaN on, so the error is NaN (finding 5).

G. Nothing else found that makes a bound false or loses a term, apart from findings 4 and 5. There is no over-recording by a wide margin beyond the deliberate counting of remainders that cancel.

What I did not check: the package build and its real test run (I used the transcription only), the Lean compile (as instructed), whether Swift or the compiler could contract `gamma * bound` into a fused multiply-add (I assume not, as is Swift's default), and anything outside the step's diff, such as how `gomoryRow` bounds γ in practice. My scratch files are in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06.1/work/: sub.swift (harness with mutant switch), fuzz.py and twosum.py.
