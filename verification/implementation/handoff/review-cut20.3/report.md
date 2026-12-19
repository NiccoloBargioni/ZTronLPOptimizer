<!-- Review of step CUT-20.3 by an Opus 5.5 · high sub-agent, 2026-12-18 (94,416 tokens, 10 tool uses, 2.5 min). The reviewer's final message, saved by the session; the reviewer read frozen copies of the step's files and wrote nothing in the project. -->

Review of CUT-20.3 (`MIRCuts.divisors(_:at:)`, `MIRPoint`, two registry entries, three tests)

I found nothing critical or high. There are two false doc sentences (low), one note on what "no tolerance" costs (low, and it is mainly CUT-20.5's concern), and one test gap that is equivalent in practice.

FINDINGS

1. LOW: a doc comment names a function that does not exist. `after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift:739`, the doc of `MIRPoint`, says "`MIRCuts.point(of:x:lp:)` reads one from a point of the problem." No such function is in the frozen tree, in the project's `Sources`, or in SPECIFICATION-v0.2.md (grep for `point(of` finds only this line). No CUT-20 row names it either: 20.4 and 20.5 take a point but say nothing of building one. The sentence is false as it stands. Either the function is owed by a later step and the doc should say so, or the sentence goes.

2. LOW: the doc's example of non-transitivity is wrong in part. `MIRCuts.swift`, the paragraph "Distinct", says: "of three coefficients 1e-9 apart in a chain, the first and the third are both returned when the first is met before the second, and only one of them when the second is met first." I enumerated all six orders in python for 1, m = 1+0.8e-9, e = 1+1.6e-9 (the test's numbers: |m−1| and |e−m| are within the tolerance, |e−1| is not):
   - 1,m,e → [1, e]; 1,e,m → [1, e]; e,1,m → [e, 1]
   - m,1,e → [m]; m,e,1 → [m]
   - e,m,1 → [e, 1]
   The order e,m,1 returns both ends even though the first is not met before the second, so the stated condition is not what decides it. The true rule is "both ends unless the middle one is met first". Also, when the middle one is met first the result is the middle one, which is neither of "them" (the first and the third). The test's comment, "both returned when the middle one comes last, and the middle one alone when it comes first", is true but covers only two of the cases. The code is fine; only the sentence is wrong.

   A smaller inaccuracy in the same doc: "A term without an upper bound (`upper` is `+∞`) needs `x̄*_j > 0` alone" is false for x̄* = +∞, because `+∞ < +∞` is false and the term is left out. This is harmless, since an infinite x̄* is not a point.

3. LOW: what "strictly between, no tolerance" costs (the row's letter is what is built). After CUT-19.6, x̄ is measured from the nearer rounded bound. So x̄* for a column sitting at a bound is either exactly 0 (left out) or LP noise such as 1e-12, which counts as eligible.
   - For this function the cost is small. Noise values sort last because the largest x̄* comes first, so they never push out a genuinely interior term's divisor. They only fill slots left over when there are fewer than 6 distinct genuine divisors, which costs one extra `mirRow` each (O(row) work, at most 6 in total).
   - Validity is never at stake. Every returned divisor is finite and > 0, and `mirRow` takes any such δ.
   - A truly interior value is never refused: x̄* > 0 and x̄* < upper hold exactly.
   - The real cost is downstream. If CUT-20.5 uses the same eligibility, each noise term triggers one full `bestMIRRow` (6 + 3 roundings) in the complementation pass. At a point with many near-bound integer columns (an interior-point solution without crossover is the extreme case: every column is interior by about 1e-9), that pass becomes O(terms² · 9). Worth handing to CUT-20.5; nothing to repair here.
   - Example: integer terms with coefficients [2, 3], uppers [1, 1], x̄* = [0.5, 1e-12] gives [2, 3]. A tolerance of 1e-9 would give [2].

4. LOW (test gap; equivalent in practice, not a defect): the test does not pin "relative to the larger". The mutant `1e-9·min(c, d)` instead of `max` passes every test of the step (my simulation, below). The two readings differ only where 1e-9·c < |d − c| ≤ 1e-9·d, a window of about 1e-18·c, far below one ulp of c. They can differ only through the rounding of the product at a few isolated doubles. It is practically unpinnable; I mention it so the silence is not read as coverage.

WHAT I CHECKED AND FOUND SOUND

- **Crashes:**
  - The comparator `a != b ? a > b : i < j` only sees values that passed `value > 0 && value < upper`. So no NaN (NaN > 0 is false), no +∞ (∞ < upper is false whether upper is finite or +∞), and no −0. On those values the comparator is a strict total order on (value, index), so the sort is well defined.
  - The only trap is the documented precondition on `point.integer.count`. `point.slack` is not read, so its length does not matter.
- **Coefficients:**
  - 0 and −0.0 are out (`!= 0`).
  - NaN and ±∞ are out (`isFinite`).
  - A subnormal is accepted and handed on as δ > 0. `mirRow` then returns nil through its own finiteness guards (β or a ratio overflows). I found no crash.
  - For magnitudes below about 5e-315, `1e-9·max` underflows to 0 or to a subnormal, so distinctness falls back to near-exact equality. This is harmless, since such δ give no row.
  - No overflow in `abs(c − d)` for two positive finite numbers.
  - `abs` is applied, so a negative a′ gives a positive δ (the test's −7 → 7 and −3 → 3).
- **Bounds:**
  - Negative `upper` (crossed bounds) admits nothing (tested).
  - NaN `upper` admits nothing, and cannot come from `substituteIntegers`: `range` is finite or +∞ there.
  - `upper` below the true range at 2⁵³ and above can only leave a term out, which loses a divisor, never validity.
- **Rules against the spec:**
  - Order: x̄* descending, ties by position, as documented.
  - Distinctness: the first taken wins, and is what is returned.
  - Cap: counts distinct divisors and stops at 6.
  - All three match §6.10 step 4 and row CUT-20.3. Integral interior values (e.g. x̄* = 3 with upper 10) are eligible, which is the letter ("strictly between its bounds", not "fractional").
- **Test comments against the code:** I checked by hand every expected list in the three tests (the nine-term order 4,6,2,5,7,8; [2,3]; [5,2,3,7]; the eligibility cases; the distinctness cases). The comments describe the inputs correctly, and the arithmetic holds in doubles:
  - 1 vs 1+5e-10: one divisor. 1+5e-10 vs 1+4e-9: two.
  - 1000 vs 1000+5e-7: one, relative. 1000 vs 1000+4e-6: two.
  - The 0.8e-9 chain behaves as asserted.
- **Mutants** (python model of the function run on every #expect of the three tests; all killed except min-vs-max above):

  | Mutant | Killed by |
  |---|---|
  | ascending order | 10 cases |
  | ties by descending position | the 1.5,1.5,1.5 case |
  | cap 5, cap 7 | the nine-term case |
  | absolute tolerance | the 1000 case |
  | no tolerance (exact equality) | 5 cases |
  | `>= 0` at the lower bound | 3 cases |
  | `<=` at the upper bound | 2 cases |
  | last of a group returned instead of the first | 5 cases |
  | `abs` dropped | 4 cases |
  | `!= 0` dropped | the 0/∞/NaN case |
  | `isFinite` dropped | the 0/∞/NaN case |

  Dropping the tie-break altogether would survive only by the stability of Swift's sort; it is equivalent.
- **Registry:** `mirMaxDivisors = 6` and `mirDivisorTolerance = 1e-9` match the row. The note that 1e-9 is an inference, not the spec's stated reason, is honest. Nothing else lists the constants, so nothing else needed updating.
- **The doc's "Cost" sentence** is true: each candidate is compared with at most 5 divisors already taken.

WHAT I DID NOT CHECK

- I did not build or run Swift. The mutant results come from a python model of the function: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/scratch/mut.py` (and `div.py` in the same directory).
- I did not read the Lean files. This step cites no theorem of its own and relies only on `mirRow` accepting any finite δ > 0, which I checked in the code.
- I did not check CUT-20.4 or 20.5, which do not exist yet, or how they will call `divisors`.
- I did not search for specific doubles where the min and max readings of the tolerance differ through the rounding of the product.
