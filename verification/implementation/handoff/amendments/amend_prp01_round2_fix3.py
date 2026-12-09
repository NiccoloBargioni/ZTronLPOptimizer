# Third fix of amend_prp01_round2.py, after the second build of the fix pass and its verification
# (5 verifiers and their refuters on Opus 5.5, 2026-12-04: no break of the promise; fuzz 1,540,000
# problems, differential 51,444, mutation 177 mutants). The decisions are the orchestrator's:
# D-M stays (the running sums stay doubles), its cost restated as a bound derived from the
# algorithm (DM-1, C4R2-F1: the stated 2·ulp and 3·10¹⁹ were false; DM-2: an absolute part;
# C4R2-F2: the overflow of S); D-U (C4R2-F3, R2-m1): at τ = ±0 the τ part is 0 whatever S, and the
# non-finite corners of E stated once in §8.2; the sides test at τ < 0 unchanged, §13.17 item 10.
# Also taken: the amendment check's four wording points, R2-m4 (a NaN given bound), and the
# refutation of D-S and D-T (per-evaluation "only weakens", the room in doubles inside the third r,
# the measure at finite bounds only). Two row tests for D-U. The decisions file gets D-M corrected
# in place, D-U, the refined D-P, D-S and D-T, and the section on the second build.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
D = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, the allowance: "for τ ≥ 0" (check 3), D-U, the room max(0, τ + r·|b|) (check 2) and in
# doubles (refutation 2), "the next double above" (check 4), the non-finite corners of E (D-U) ----
rep("""  summed upward with the absolute term added last, infinite when a b_j is: the row's own
  tolerance, what the continuous columns may be outside their bounds, the rounding the rule
  allows on the row and on the columns, the rounding of the rule's own sums (γ_i, below r up
  to about 2·10⁴ entries), and the underflow of its products (the absolute term). The τ part
  is (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for τ < 0, computed in that factor
  form (at τ = −∞ it is −∞, where τ·S + (3r + γ_i)·|τ|·S would be NaN): a negative τ admits
  less, and the factor 1 + 3r + γ_i would make it more negative still. For τ < 0 the
  continuous columns have no part in it, their room 0 as in `propagate`'s crossing test: the
  rule's τ + r·|b| narrows a bound as given, but a bound that `tighten` or `setBounds` set
  holds at every admitted point the promise covers, which may lie on it, and the propagator
  does not tell the two apart (with τ·|a_ij| for each continuous entry, the rows `x ≤ 3` and
  `x ≥ 3 − 2e-7` at τ = −1e-7 were `.infeasible` in both orders although x = 2.9999999 is
  admitted: each row's test narrowed by 1e-7 once more the bound the other's `tighten` set);
  where τ + r·|b| is above 0 at a bound as given, it is at most r·|b|, in the magnitude
  term. The rule's products a_ij·x_j and its r·Σ can fall below 2⁻¹⁰²² and round by up to
  2⁻¹⁰⁷⁵ each, which no relative term covers; the absolute term covers the row's n_i
  products, the slack's two and the entry's own. Where E is finite and above about 2⁻¹⁰⁰⁰
  in magnitude the term, added last, is less than one ulp of it, and the upward rounding
  moves E to the next double up: at every τ, such an E or E′ is one ulp above its value
  without the term. An implied upper bound of column
""", """  summed upward with the absolute term added last, infinite when a b_j is: the row's own
  tolerance, what the continuous columns may be outside their bounds (for τ ≥ 0), the
  rounding the rule allows on the row and on the columns, the rounding of the rule's own
  sums (γ_i, below r up to about 2·10⁴ entries), and the underflow of its products (the
  absolute term). The τ part is (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for
  τ < 0, computed in that factor form (at τ = −∞ it is −∞, where τ·S + (3r + γ_i)·|τ|·S
  would be NaN): a negative τ admits less, and the factor 1 + 3r + γ_i would make it more
  negative still. At τ = ±0 the τ part is 0, whatever S: the exact τ·S is 0, S being a sum
  of finite coefficients, and only the double S, overflowing (coefficients near 10³⁰⁸),
  would make it 0·∞ = NaN. For τ < 0 the continuous columns have no part in it: their room
  is max(0, τ + r·|b|), as in `propagate`'s crossing test, never the rule's negative
  τ + r·|b|, which narrows a bound as given, while a bound that `tighten` or `setBounds` set
  holds at every admitted point the promise covers, which may lie on it, and the propagator
  does not tell the two apart (with τ·|a_ij| for each continuous entry, the rows `x ≤ 3` and
  `x ≥ 3 − 2e-7` at τ = −1e-7 were `.infeasible` in both orders although x = 2.9999999 is
  admitted: each row's test narrowed by 1e-7 once more the bound the other's `tighten` set);
  where τ + r·|b| is above 0 (a bound as given, |τ| below r·|b|), computed in doubles it is
  at most r·|b| rounded to the nearest double, and the rule's own b − room rounds by up to
  half an ulp of b more: about (r + 2⁻⁵³)·|b| in all, which the third r of the magnitude
  term covers (one r is the rule's r·Σ, one the room r·|b|). The rule's products a_ij·x_j
  and its r·Σ can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no relative term
  covers; the absolute term covers the row's n_i products, the slack's two and the entry's
  own. Where E is finite and above about 2⁻¹⁰⁰⁰ in magnitude the term, added last, is less
  than one ulp of it, and the upward rounding moves E to the next double up: at every τ,
  such an E or E′ is the next double above its value without the term. E is +∞, which
  gives no bound and fails no row, when a term is counted infinite (an infinite b_j, a
  coefficient that is not finite, an upward product that overflows), at τ = +∞, or when a
  sum of finite terms overflows at a τ above −∞ (S at τ > 0, the magnitude sum at any such
  τ); at τ = −∞ the τ part is −∞, and so is E unless a term is counted (+∞) or the
  magnitude sum overflows too (NaN; at τ = −∞ the rule admits no point of a problem with a
  row); a NaN τ is outside the promise (E is NaN, or +∞ when a term is counted). An E that
  is NaN gives no bound and fails no row. An implied upper bound of column
""")

# ---- §8.2, E′ in constant time: what D-M's cost is, in a word (PRP-01.4 states it) -------------
rep("""  are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4, with
  what that may cost).
""", """  are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4 bounds
  what that may cost: E′ keeps up to a last place of the sums for each upward step after a
  dominant term, counted by n_i and by the bounds the call changed, and is +∞ where a
  running sum overflows; a weakening, never a refusal).
""")

# ---- §8.2, the initializer: a NaN given bound (R2-m4) ---------------------------------------
rep("""  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers or infinite, unless τ is NaN or, with t left out, a reading
  is infinite the other way (at τ = −∞, or at a τ so negative that the reading overflows),
  which keeps the bound as given.
""", """  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers or infinite, unless τ is NaN, the given bound is NaN (a
  bound that is not finite is kept as given), or, with t left out, a reading is infinite
  the other way (at τ = −∞, or at a τ so negative that the reading overflows), which keeps
  the bound as given.
""")

# ---- §8.2, outside the promise: the measure at finite bounds only (refutation 3) -------------
rep("""  no point at all, and the measure of a kept continuous point, within the room ρ(bound) of
  `propagate`'s crossing test, has no meaning).
""", """  no point at all, and the measure of a kept continuous point, within the room ρ(bound) of
  `propagate`'s crossing test, has no meaning). A kept continuous point is measured within
  ρ(bound) of each finite bound only: an infinite bound keeps every value (at τ = −∞,
  ρ(±∞) = −∞ + ∞ is NaN, and the rule admits a point only in a problem without rows whose
  columns are free).
""")

# ---- §8.2, propagate: "only weakens" per evaluation (refutation 1) ----------------------------
rep("""  that admit no point (given [0, 0.8] at τ = −0.5, where the rule asks 0.5 ≤ x ≤ 0.3), which
  `.consistent` does not claim. A row's
""", """  that admit no point (given [0, 0.8] at τ = −0.5, where the rule asks 0.5 ≤ x ≤ 0.3), which
  `.consistent` does not claim. This room and E's τ part at τ < 0 weaken each evaluation
  only: at the same working bounds no E, E′, implied bound, row test or crossing test is
  tighter for them; the end state of `propagate` can still differ either way, through the
  thresholds of `tighten` (a bound refused on one path may be taken on the other), which no
  admitted point notices. A row's
""")

# ---- §13.17, item 10: the sides test at τ < 0 (the edges' spec question) ----------------------
rep("""   upper bound −∞ it computes ∞ − ∞ and admits every value. Should `admits` be tightened, or
   do these three stay outside every promise (§8.2 says so for the propagator)?
""", """   upper bound −∞ it computes ∞ − ∞ and admits every value. Should `admits` be tightened, or
   do these three stay outside every promise (§8.2 says so for the propagator)?
10. **The sides test at a negative feasibility tolerance.** For τ < 0 the threshold
    2·τ·u_i + 2r·(|rl| + |ru|) + 2·ulp(max(|rl|, |ru|)) of `propagate`'s sides test (§8.2)
    is negative on a row whose sides are small, so every such equality row is reported:
    `x − y = 0` with x and y in [0, 10⁶] at τ = −10⁻⁷ is `.infeasible(row: 0)` although
    (10⁵, 10⁵) is admitted (and at τ = −0.5 so is the same row on [0, 10¹²], where
    (1.2·10¹¹, 1.2·10¹¹) is). It is outside the promise by the sides exception (there
    Σ_j |a_ij·x_j| = 2·10⁵ is above |rl| + |ru| = 0), which at τ ≥ 0 touches only rows whose
    sides really cross. The option: 2·max(τ, 0)·u_i in the threshold, which only weakens the
    test (it reports fewer rows; τ ≥ 0 is left as it is). Should the test stay as it is at
    τ < 0, or take the option?
""")

# ---- PRP-01.1: a NaN given bound (R2-m4) ------------------------------------------------------
rep("keeps the bound as given (a NaN τ is outside the promise, §8.2); with t ≥ 1e-6",
    "keeps the bound as given (a NaN τ is outside the promise, §8.2); a given bound that is not finite, NaN too, is kept as given, so an integer column's working bounds are integers or infinite unless τ is NaN, the given bound is NaN, or, with t left out, a reading is infinite the other way; with t ≥ 1e-6")

# ---- PRP-01.4: the room (check 2, refutation 2); D-U in E′; D-M's cost; the D-U test ----------
rep("for τ ≥ 0 and S′ = u_i for τ < 0 (a continuous column's room is then 0, as in the crossing test of PRP-01.5: a bound that `tighten` or `setBounds` set holds at every admitted point the promise covers, which may lie on it; at a bound as given, a room τ + r·abs(b) above 0 is at most r·abs(b), in the magnitude term)",
    "for τ ≥ 0 and S′ = u_i for τ < 0 (a continuous column's room is then max(0, τ + r·abs(b)), as in the crossing test of PRP-01.5, never the rule's negative τ + r·abs(b): a bound that `tighten` or `setBounds` set holds at every admitted point the promise covers, which may lie on it; at a bound as given, a room τ + r·abs(b) above 0, computed in doubles, is at most r·abs(b) rounded to the nearest double, and the rule's own b − room rounds by up to half an ulp of b more, about (r + 2⁻⁵³)·abs(b) in all, which the third r of the magnitude term covers)")
rep("computed in that factor form, −∞ at τ = −∞; b_j the bound",
    "computed in that factor form, −∞ at τ = −∞, and 0 at τ = ±0 whatever S′: the exact τ·S′ is 0, and an S′ that overflows would make it 0·∞ = NaN; b_j the bound")
rep("E′ so taken is at least the exact sum, as the one-pass value is, but it keeps the rounding of the sums it subtracts from: where one term dominates a sum (an entry at a bound like −10²⁰) it can exceed the one-pass value by up to (3r + γ_i)·2·ulp of the largest magnitude sum the call held, and its τ part by (1 + 3r + γ_i)·abs(τ)·2·ulp(u_i + Σ abs(a_ij)); that loosens a bound by more than τ only on a row whose Σ abs(a_ij·b_j) is above about 3·10¹⁹, and refuses nothing (a double-double running sum would remove it, at a second word per sum); `impliedBounds(row:entry:)` may take either.",
    "E′ so taken is at least the exact sum, as the one-pass value is, but it keeps the rounding of the sums it subtracts from, every upward step after a dominant term keeping up to an ulp of it: per side, E′ of an entry exceeds the one-pass value by at most (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P), the factors as E rounds them, H the largest value the magnitude sum of that side held in the call so far, k the bounds the call changed before the entry (each entry of the column counting), j ≤ k + 1 the terms taken out (the entry's own and the k old ones) whose products are below 2⁻⁹⁶⁸, S the running u_i + Σ abs(a_ij) over the continuous entries, P the largest of abs(E′), abs(its τ part) and its magnitude part, an ulp never below 2⁻¹⁰⁷⁴. The magnitude part counts the n_i − 1 upward additions of the start, two for each replaced term and one for taking the entry's own out, each less than an ulp of H, and what the k + 1 terms taken out leave (put in rounded up, taken out rounded down): up to an ulp of H each, two for a product below 2⁻⁹⁶⁸, which is stepped one place outward even when exact; the τ part, for τ > 0 only (S′ = u_i on both paths for τ < 0, and the τ part is 0 at τ = ±0), counts the n_i additions of S and the subtraction of abs(a_ik), each less than an ulp of S; the last, the absolute part, is E′'s own four upward roundings, which the one-pass value need not take, each less than an ulp of P and up to 1.5 for a product below 2⁻⁹⁶⁸ (on `5e-324·x ≤ 0` with x in [1, 100] the magnitude sum keeps 2·2⁻¹⁰⁷⁴ where the one-pass sum is 0, E′ is 2⁻¹⁰⁷⁴ more, and the upper bound 14.000000000000002 against 13.000000000000002, a whole unit of x). Measured on the prototype, running against one pass, the excess is 0.909 of that bound at n_i = 21 and H = 10¹⁹, 0.982 at 201 and 10¹⁸, 0.998 at 1001 and 10¹⁸, 0.999 for a τ part, 0.2 on `5e-324·x ≤ 0`, and at most 0.875 on 1,239,388 E′ of 80,000 random rows. A bound moves by the excess over abs(a_ik), widened by 2r + γ_i, and by the last places of its own numerator; with ulp(H) ≤ 2⁻⁵²·H the magnitude part passes τ·abs(a_ik) only where H is above τ·abs(a_ik)·2⁵²/((3r + γ_i)·(n_i + 3k + 1 + j)), for k = j = 0 and abs(a_ik) = 1 about τ·2¹⁰⁴/(3·10⁴·(n_i + 1)), 6.8·10¹⁹/(n_i + 1) at τ = 10⁻⁷ (2.7·τ at H = 10¹⁹ and n_i = 21, 8.7·τ at 10¹⁸ and 1001), the τ part only where (n_i + 1)·ulp(S) is above about abs(a_ik), and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5. Where a running sum overflows (S, with coefficients near 10³⁰⁸, or a magnitude sum of finite terms), E′ is +∞ where the one-pass value may be finite: on `1e308·x0 + 1e308·x1 ≤ 1` with x0 in [0, ∞) and x1 in [0, 1e-300], x0 gets no bound at τ = 1e-7, where `impliedBounds` gives 1.000000000011104e-07. It refuses nothing (a double-double running sum would remove it, at a second word per sum); `impliedBounds(row:entry:)` may take either.")
rep("and one of `0.5·x ≤ 0` leaves it at least 5e-324;",
    "and one of `0.5·x ≤ 0` leaves it at least 5e-324; at a feasibility tolerance of 0, a `tighten` of `1e308·x0 + 1e308·x1 ≤ 1` with x0 continuous in [0, ∞) and x1 continuous in [0, 1e-300] gives x0 a finite upper bound, 1.000000000004442e-308, the value of `impliedBounds` (at least 1.00000000000222e-308, the largest admitted x0), and leaves x1 at [0, 1e-300], with a `work` of 3 (the τ part is 0 at τ = 0 whatever S′: with 0·∞ from the running S = 1 + 2·10³⁰⁸, which overflows, E′ is NaN and x0 keeps +∞ at a `work` of 2);")

# ---- PRP-01.5: the crossing reason (check 1); D-U in E; the D-U test --------------------------
rep("their room never below 0: a bound that `tighten` set holds at every admitted point, and a negative τ only narrows the bounds as given)",
    "their room never below 0: a bound that `tighten` or `setBounds` set holds at every admitted point the promise covers, and a negative τ only narrows the bounds as given)")
rep("(E = `rowAllowance` over all the row's stored entries; that rounding keeps `.infeasible` sound; an activity that is infinite decides nothing)",
    "(E = `rowAllowance` over all the row's stored entries, its τ part 0 at τ = ±0 whatever S, PRP-01.4; that rounding keeps `.infeasible` sound; an activity that is infinite, or an E that is NaN, decides nothing)")
rep("is `.consistent` (x = 0.25 is admitted: d·0.25 rounds to 0);",
    "is `.consistent` (x = 0.25 is admitted: d·0.25 rounds to 0); at a feasibility tolerance of 0, the row `1e308·x + 1e308·y ≤ 1e8` with x and y continuous in [1e-300, 2e-300] is `.infeasible(row: 0)` at a `work` of 0 with no bound changed (its minimum activity 2e8 is far above ru + E = 100000000.00133239, and the rule admits no point; the τ part is 0 at τ = 0 whatever S: with 0·∞ from S = 1 + 2·10³⁰⁸, which overflows, E is NaN, the row test decides nothing, and the result is `.consistent` at a `work` of 2);")

# ---- PRP-01.8: the measure at finite bounds only (refutation 3) -------------------------------
rep("a continuous coordinate within the room max(0, τ + r·abs(bound)) of §8.2's crossing test, and",
    "a continuous coordinate within the room max(0, τ + r·abs(bound)) of §8.2's crossing test of each finite bound (an infinite bound keeps every value: at τ = −∞ its room is NaN), and")

spec = src

# ---- The decisions file: D-M corrected in place, D-P, D-S and D-T refined, D-U, the round ------
src = io.open(D, encoding="utf-8").read()
rep("""**D-M. What D-L's E′ may cost.** E′ from the running sums is at least the exact sum, but it
keeps the rounding of the sums it subtracts from: when one term dominates a sum (an entry at
a bound like −10²⁰), E′ of that entry can exceed the one-pass value by up to
(3r + γ_i)·2·ulp of the largest magnitude sum the call held, and the τ part by
(1 + 3r + γ_i)·|τ|·2·ulp(u_i + Σ abs(a_ij)). That loosens a bound by more than τ only on a row
whose Σ abs(a_ij·b_j) is above about 3·10¹⁹ (measured: 26 of the 26,558 differential problems,
all built with magnitudes of 10¹²·10¹²; 7 integer bounds one unit looser). It is a weakening by
the rounding of our own sums, never a refusal; PRP-01.4's "may differ in their last places"
is replaced by this bound. Exact sums (a double-double running sum) would remove it at the
cost of a second word per sum; not now.
""", """**D-M. What D-L's E′ may cost** (corrected in place after the second build's verification; see
the note at the end). E′ from the running sums is at least the exact sum, as the one-pass value
is, but it keeps the rounding of the sums it subtracts from, and every upward step after a
dominant term keeps up to an ulp of it. Derived from the algorithm as PRP-01.4 states it (the
sums once per call over the stored entries, upward; an old term out rounded down, a new one in
rounded up; E′ the sums less the entry's terms), E′ of an entry exceeds the one-pass value, per
side, by at most

  (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P),

the factors as E rounds them; H the largest value the magnitude sum of that side held in the
call so far; k the bounds the call changed before the entry (each entry of the column
counting); j ≤ k + 1 the terms taken out (the entry's own and the k old ones) whose products
are below 2⁻⁹⁶⁸; S the running u_i + Σ abs(a_ij) over the continuous entries; P the largest of
abs(E′), abs(its τ part) and its magnitude part; an ulp never below 2⁻¹⁰⁷⁴. The derivation:
both values assemble E from two sums by operations that are monotone and round up, and the
one-pass sums are at least the exact sums of the same rounded terms, so the excess is at most
the running sums' own excess times the factors, plus the running E′'s four roundings.
- The magnitude part: the n_i − 1 additions of the start (the first is exact), two for each
  replaced term and one for taking the entry's own out, each less than an ulp of its result,
  which is at most H; and what the k + 1 terms taken out leave, the product rounded up less
  the product rounded down: at most an ulp of the product, so of H, and two for a product
  below 2⁻⁹⁶⁸, which `Rounded.product` steps one place outward from the nearest even when
  it is exact (in up, out down; for a subnormal product exactly 2·2⁻¹⁰⁷⁴).
- The τ part, for τ > 0 only: the n_i additions of S (from u_i) and the subtraction of
  abs(a_ik), each less than an ulp of S; a replace does not touch S. For τ < 0, S′ = u_i on
  both paths (D-T); at τ = ±0 the τ part is 0 (D-U).
- The absolute part: E′'s two products and two sums, rounded up, which the one-pass value need
  not repeat, each less than an ulp of P, and up to 1.5 for a product below 2⁻⁹⁶⁸; so a
  magnitude sum that the stepping left at 2·2⁻¹⁰⁷⁴ gives E′ 2⁻¹⁰⁷⁴ more where the one-pass sum
  is 0 (DM-2: on `5e-324·x ≤ 0`, x in [1, 100], the upper bound 14.000000000000002 against
  13.000000000000002 at τ = 1e-7, and 13 against 12 for an integer x at τ = 0).

Where the loosening passes τ: a bound moves by the excess over abs(a_ik), widened by 2r + γ_i,
and by the last places of its own numerator. With ulp(H) ≤ 2⁻⁵²·H the magnitude part over
abs(a_ik) passes τ only where H > τ·abs(a_ik)·2⁵²/((3r + γ_i)·(n_i + 3k + 1 + j)); for
k = j = 0 and abs(a_ik) = 1, with 3r = 3·10⁴·2⁻⁵² and γ_i ≪ 3r, that is
τ·2¹⁰⁴/(3·10⁴·(n_i + 1)), about 6.8·10¹⁹/(n_i + 1) at τ = 10⁻⁷. The τ part passes it only
where (n_i + 1)·ulp(S) is above about abs(a_ik), whatever τ (S dominated by a coefficient far
larger than a_ik), and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5
(9·10⁷·abs(a_ik) at τ = 10⁻⁷), a bound that carries far more already. Where a running sum
overflows (S, with coefficients near 10³⁰⁸, or a magnitude sum of finite terms), its ulp is
infinite and so is E′, where the one-pass value may be finite: C4R2-F2's
`1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in [0, 1e-300], leaves x0 without a bound at
τ = 1e-7, where `impliedBounds` gives 1.000000000011104e-07 (at τ = 0 E′ was NaN; with D-U the
bound is 1.000000000004442e-308, the one-pass value).

Measured on the prototype (rule="second", allowance="running" against "onepass", Swift
rounding, every E′ against the one-pass E′ at the same bounds; scratch `R3-amend/dm_bound.py`),
the excess over this bound: DM-1 0.909 (n_i = 21, H = 10¹⁹; the bound loosens by 2.73·τ),
DM-1b 0.982 (201, 10¹⁸; 1.70·τ), C4R2-F1 0.998 (1001, 10¹⁸; 8.67·τ), DM-1t 0.546 and
C4R2-F1's τ part 0.999, DM-2 0.200 (both instances, a whole unit of x each), the edges run's
other crafted rows 0.918, 0.980 and 0.920 (1001 entries at 10¹⁵, 101 at 10¹⁹ with 13.7·τ,
10,001 at 10¹⁵); on 80,000 random rows (about a third with a dominant term and bounds that
move during the call), 1,239,388 E′ with 0 above the bound, the largest ratio 0.875 (0.833
among the 165,175 with k > 0). It is a weakening by the rounding of our own sums, never a
refusal; the running sums stay doubles. Exact sums (a double-double running sum) would remove
it at the cost of a second word per sum; not now. (Note: D-M first stated (3r + γ_i)·2·ulp of
the largest magnitude sum, (1 + 3r + γ_i)·|τ|·2·ulp(u_i + Σ abs(a_ij)) for the τ part, and a
loosening of more than τ only above Σ abs(a_ij·b_j) ≈ 3·10¹⁹, then measured on 26 of the
26,558 differential problems, all at magnitudes of 10¹²·10¹², 7 integer bounds one unit looser.
That was false: the verification of the second build measured 10 times it at n_i = 21, 99
times at 201, 16.8 times at 40 in the differential run, and 460, 500 and 4600 times on crafted
rows, sound everywhere; it had no absolute part (DM-2) and did not name the overflow of S
(C4R2-F2). PRP-01.4's sentence is replaced by the bound above.)
""")
rep("""a reading is infinite the other way" (at τ = −∞, or a τ so negative that the reading overflows,
the bound is kept as given: τ = −∞ with an integrality tolerance of 1.5 keeps [3.2, 3.8];
corrected after the check of the amendment, which said "unless τ is NaN" only).
""", """a reading is infinite the other way" (at τ = −∞, or a τ so negative that the reading overflows,
the bound is kept as given: τ = −∞ with an integrality tolerance of 1.5 keeps [3.2, 3.8];
corrected after the check of the amendment, which said "unless τ is NaN" only). After the
second build's verification (R2-m4) it reads "unless τ is NaN, the given bound is NaN, or ...":
a NaN bound of the problem is kept bit for bit, as every bound that is not finite (§8.2 and
PRP-01.1).
""")
rep("""changes. It only weakens: given bounds [0, 0.8] at τ = −0.5, where the rule admits nothing, are
no longer reported crossed (`.consistent` does not say a point exists). Measured on the prototype
""", """changes. It only weakens, per evaluation (refined after the second build's verification): at
the same working bounds no crossing test is tighter with it; given bounds [0, 0.8] at
τ = −0.5, where the rule admits nothing, are no longer reported crossed (`.consistent` does
not say a point exists). The end state of `propagate` is not monotone in it: the thresholds of
`tighten` make the fixed point depend on the path, so it can come out tighter or looser, which
no admitted point notices (see D-T). Measured on the prototype
""")
rep("""the tests' helper `keeps`) becomes max(0, τ + r·abs(bound)): with τ + r·abs(bound) it rejects
F1's admitted points.
""", """the tests' helper `keeps`) becomes max(0, τ + r·abs(bound)): with τ + r·abs(bound) it rejects
F1's admitted points. It is taken at finite bounds only (after the second build's
verification): an infinite bound keeps every value, since at τ = −∞ its room is −∞ + ∞ = NaN
and `v >= lower − NaN` is false, which would reject a point on a free column of a problem
without rows, the only point the rule admits at τ = −∞.
""")
rep("""max(0, τ + r·abs(b)), as in D-S's test, and where it is above 0 (a bound as given, |τ| below
r·abs(b)) it is at most r·abs(b), which D-N's derivation already puts in the magnitude term. For
τ ≥ 0 nothing changes. It only weakens, by τ·abs(a_ij) per continuous entry at a bound as given
(`x + y ≤ 2.5` at τ = −0.5: x ≤ 2.0000000000122142 instead of 1.5000000000133245, the largest
admitted x being 1.5000000000044411), and refuses nothing; at τ = −∞ the τ part stays −∞. The
""", """max(0, τ + r·abs(b)), as in D-S's test, and where it is above 0 (a bound as given, |τ| below
r·abs(b)) it is at most r·abs(b), which D-N's derivation already puts in the magnitude term
(refined after the second build's verification: computed in doubles the room is at most
r·abs(b) rounded to the nearest double, and the rule's own b − room rounds by up to half an
ulp of b more, about (r + 2⁻⁵³)·abs(b) in all, which the third r of the magnitude factor
covers; the refutation checked 273,000 admitted points outside a given bound by a positive
room, 0 violations, and a magnitude factor of r instead of 3r fails 760 times in 7,000
problems, 2r none). For τ ≥ 0 nothing changes. It only weakens, per evaluation, by
τ·abs(a_ij) per continuous entry at a bound as given (`x + y ≤ 2.5` at τ = −0.5:
x ≤ 2.0000000000122142 instead of 1.5000000000133245, the largest admitted x being
1.5000000000044411), and refuses nothing; at τ = −∞ the τ part stays −∞. Per evaluation means
at the same working bounds: no E, E′, implied bound, row test or crossing test is tighter
with D-S and D-T; the end state of `propagate` can differ either way, because the thresholds
of `tighten` make the fixed point depend on the path (the refutation after the second build:
15 of 63,000 fuzz problems at τ < 0; minimized, at τ = −0.5 the rows
`−0.025767·x0 + 0.0625·x1 ≥ 140737488355.953` and `−0.0625·x1 ≤ −140737488355.8905`, x0 in
[−2.928, ∞), x1 in (−∞, 2251799813685], end at x1 ≥ 2251799813684.746 with S and T and
2251799813684.745 without, and admit no point), which no admitted point notices. The
""")
rep("""300), and 3,000 with |τ| below r·abs(b) with 0 violations.

Row PRP-01.2's test""", """300), and 3,000 with |τ| below r·abs(b) with 0 violations.

**D-U. At τ = ±0 the τ part is 0, whatever S** (orchestrator, after the second build's
verification, 2026-12-04; to be reported to the owner with D-M to D-T). C4R2-F3 and R2-m1: with
every coefficient finite, S = u_i + Σ abs(a_ij) over the continuous entries can overflow as a
double (coefficients near 10³⁰⁸), and at τ = ±0 the τ part was then 0·∞ = NaN, so E and E′ were
NaN, giving no bound and no row test, where the exact τ·S is 0 (S is a sum of finite
coefficients). Now the τ part at τ = ±0 is 0 whatever S, in E, in E′ and in the running sums.
Elsewhere a non-finite E stays as built: +∞ (no bound, no failure) when a term is counted
infinite (an infinite b_j, a coefficient that is not finite, an upward product that
overflows), at τ = +∞, or when a sum of finite terms overflows at a τ above −∞ (S at τ > 0, a
magnitude sum at any such τ); at τ = −∞ the τ part is −∞, and E is −∞, or +∞ if a term is
counted, or NaN when the magnitude sum overflows too (the rule admits nothing at τ = −∞ in a
problem with a row); a NaN τ is outside the promise (E NaN, or +∞ when a term is counted).
§8.2 states these corners once. D-U lets the propagator decide where E was NaN, and it is
sound there: the τ part it drops is exactly 0. Measured on the prototype with a scratch patch
of D-U (`R3-amend/du_tests.py`, `du_fuzz.py`; amended.py is unchanged), at τ = 0 and at −0:
`1e308·x + 1e308·y ≤ 1e8`, x and y continuous in [1e-300, 2e-300], is `.infeasible(row: 0)` at
work 0 (E = 0.001332378651852651, minimum activity 2e8 above ru + E = 100000000.00133239; the
rule admits no point), `.consistent` at work 2 without D-U; a `tighten` of
`1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in [0, 1e-300], gives x0 ≤ 1.000000000004442e-308,
the one-pass value, at work 3 (running E′ 5·2⁻¹⁰⁷⁴; the largest admitted x0 is
1.00000000000222e-308), +∞ at work 2 without D-U; a fuzz at τ = ±0 with coefficients near
10³⁰⁸, 6,000 problems in both row orders, 33,126 admitted points, 2,600 runs that D-U changes,
0 violations. The mutants M221 and M223 of the second build's mutation run, which differ from
it only where S overflows at τ = ±0, become equivalent under D-U. The docs of `rowAllowance`
and `propagate` that R2-m1 and C4R2-F3 found wrong are to be rewritten with it.

Row PRP-01.2's test""")
rep("""requeue strictness at τ = 0), and the cost test takes the least of three timings; they go into
`PropagationTests+Mutants.swift` once each is shown to kill its mutant on the final code.
""", """requeue strictness at τ = 0), and the cost test takes the least of three timings; they go into
`PropagationTests+Mutants.swift` once each is shown to kill its mutant on the final code.

## After the second build and its verification (2026-12-04)

The author (Opus 5.5) built D-M to D-T in Propagation.swift and PropagationTests.swift
(RowActivity.swift unchanged; RowActivityTests exit 0): build exit 0, the filter
`PropagationTests` 42 of 42 (PropagationTests 20, PropagationTestsDefects 17 and
PropagationTestsFixFindings 5, the last two unchanged), every value of rows PRP-01.1 to 01.5
came out (19 of 19); one `tighten` of a row of 10⁵ entries 0.30 s in debug (3·10⁵: 1.08 s,
linear); a scratch differential against the prototype, 18,000 problems, 0 differences in
bounds, verdicts, queues and work (82 E values in 29 problems differ, all at τ = −∞ with an
overflowing product: Swift +∞, the prototype's one-pass NaN). Five verifiers, each on its own
clone (Opus 5.5), and two refuters per finding:
- Review clause by clause (c5): 0 blocking, 4 minor (R2-m1 to R2-m4); 42 of 42; its own fuzz
  of the promise, 300,000 problems and 149,574 admitted points in both row orders, 0
  violations outside the sides exception; the 8 findings of the review of PRP-01.6 fixed.
- Fuzzer of the promise (c1): 1,540,000 problems with 21,375,906 admitted points (21.4
  million), 0 violations (an admitted point not kept, `.infeasible` with an admitted point, a
  set bound that excludes one; 59,290 problems hold an admitted point whose product
  underflows), 0 in the side checks (determinism, the work limit, 1,116,404 zero entries
  offering no bound, the shape of `impliedBounds`); 24,000 problems with coefficients that are
  not finite, 24,000 at a NaN τ and 24,000 with odd values: no crash; six mutants, each
  removing one decision (D-O, D-T, D-S, D-N's factor, D-P, D-Q), all caught.
- Differential against the prototype (c2): 51,444 problems; against allowance="running",
  51,294 bit for bit and 150 that differ in E values only (1,195 values, Swift +∞ and the
  prototype's one-pass NaN, with an overflowing product at τ = −∞ or a NaN τ); against
  "onepass", 1,047 differ in their states and Swift is never tighter (1,771 bound values
  looser, 0 tighter); E′ at or above the exact value at every entry of 49,144 problems; 227
  million points tried, 9.15 million admitted, 202 problems with findings, all outside the
  promise. Findings DM-1 (filed blocking) and DM-2 (minor).
- Edge cases (c4): C4R2-F1 and C4R2-F2 (filed blocking; neither breaks the promise) and
  C4R2-F3 (minor); 240,000 problems at τ < 0 with 101,969 admitted points and 0 violations,
  22,718 at τ = −0 bit for bit with +0, 171,582 admitted points at underflow with 0 bad,
  137,280 runs at the edges of D-P with 0 crashes, the cost of `tighten` linear (10⁶ ÷ 10⁵
  between 9.8 and 11.4); one question for the spec (below).
- Mutation testing (c3): 177 mutants (115 of round one remapped, 62 new). With the 21
  property tests of the scratch `PropagationTests+Mutants.swift` and the recheck's four
  (killers of M24 and M27, and spec-only replacements of `absoluteTermIsAddedLast` and
  `rowTestAllowanceCarriesTheAbsoluteTerm`, which pinned more than the spec, as the conforming
  variants V1 and V2 showed): 161 killed, 9 equivalent (M90, M97, M101, M201, M222, M250, M251,
  M255, M256) and 7 survivors: M23 and M26 (sound: they change only D-L's excess, which only a
  pin of that excess would see), M53 (sound, one ulp looser: only a bit pattern would kill
  it), M221 and M223 (they differ only where E was NaN at τ = ±0 with S overflowing; under D-U
  they are equivalent), M25 and M28 (unresolved: no distinguishing input found; the deficit is
  under one ulp, inside the factor's upward slack and D-O's term, but equivalence is not
  proven).
- The check of `amendments/amend_prp01_round2_fix2.py`: pass, 0 blocking, 4 minor wording
  points; the refutation of D-S and D-T: no counterexample in 133,000 + 39,000 problems, 3
  minor points.

What was done with each (`amendments/amend_prp01_round2_fix3.py`, the orchestrator's decisions):
- DM-1 and C4R2-F1 (each refuter: a false sentence, not a defect of the code; one of C4R2-F1's:
  not blocking): D-M corrected in place, its cost derived from the algorithm and checked on
  every measured instance (all ratios at most 1), in PRP-01.4 and in a word in §8.2; the
  running sums stay doubles.
- DM-2: the absolute part of that bound.
- C4R2-F2 (one refuter: a false sentence; the other: not a defect): the overflow of a running
  sum is part of D-M's cost (E′ +∞ where the one-pass value may be finite; it refuses nothing).
- C4R2-F3 and R2-m1: D-U, and the non-finite corners of E stated once in §8.2; the docs of
  `rowAllowance` and `propagate`, and the copy of D-M's sentence in the doc of `tighten(row:)`,
  are for the next build.
- R2-m2 (no test pins D-N's factor at τ < 0 or D-R's directions) and the mutation tester's T1 to
  T9: for `PropagationTests+Mutants.swift`, with its scratch tests and the recheck's.
- R2-m3 (`keeps` in the defect tests measures τ + r·abs(bound); its 13 uses are at τ ≥ 0, where
  that equals max(0, τ + r·abs(bound))): the file stays unchanged.
- R2-m4: §8.2 and PRP-01.1 name a NaN given bound (D-P).
- The amendment check's four points: PRP-01.5's crossing reason says "`tighten` or `setBounds`
  set ... the promise covers"; "their room 0" reads max(0, τ + r·|b|), in §8.2 and PRP-01.4;
  E's part for what the continuous columns may be outside their bounds is "for τ ≥ 0", and
  D-M's τ part is for τ > 0 only; "one ulp above its value without the term" reads "the next
  double above".
- The refutation's three points: D-S's and D-T's "only weakens" is per evaluation (D-S, D-T,
  §8.2); the room of a bound as given, in doubles, reaches about (r + 2⁻⁵³)·abs(b), inside the
  third r (D-T, §8.2, PRP-01.4); the measure of a kept continuous coordinate is taken at finite
  bounds only (D-S, §8.2, PRP-01.8).
- The edges' question (at τ < 0 the sides test answers `.infeasible` for every equality row with
  small sides): the test is unchanged; §13.17 item 10 puts it, with the option
  2·max(τ, 0)·u_i, to the owner.
- New row tests for D-U, to be built with it: PRP-01.4 (the `tighten` of
  `1e308·x0 + 1e308·x1 ≤ 1`) and PRP-01.5 (`1e308·x + 1e308·y ≤ 1e8` `.infeasible(row: 0)`),
  values in D-U.
""")
io.open(P, "w", encoding="utf-8").write(spec)
io.open(D, "w", encoding="utf-8").write(src)

line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Third fix of the amendment, after the second build (D-M to D-T) and its verification: 5 verifiers and their refuters, no break of the promise (fuzz 1,540,000 problems, 21.4 million admitted points, 0 violations; differential 51,444 problems, bit for bit with the prototype where it should be; mutation 177 mutants: 161 killed, 9 equivalent, 7 survivors). Decisions by the orchestrator. D-M stays (the running sums stay doubles), its cost restated as a bound derived from PRP-01.4's algorithm (DM-1, C4R2-F1: the stated 2·ulp and 3·10¹⁹ were false, 10× to 4600× measured): E′ − one-pass ≤ (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P), with an absolute part (DM-2) and the overflow of S (C4R2-F2: E′ +∞ where the one-pass value may be finite); prototype ratios excess/bound 0.909 (DM-1), 0.982 (DM-1b), 0.546 (DM-1t), 0.998 and 0.999 (C4R2-F1), 0.200 (DM-2), 0.918/0.980/0.920 (crafted), max 0.875 on 1,239,388 E′ of 80,000 random rows; a bound loosens by more than τ only from H ≈ 6.8·10¹⁹/(n_i + 1) on (k = 0, abs(a_ik) = 1, τ = 1e-7). D-U (C4R2-F3, R2-m1): at τ = ±0 the τ part is 0 whatever S; the non-finite corners of E stated once in §8.2. The sides test at τ < 0 unchanged: §13.17 item 10, for the owner. Also taken: the amendment check's 4 wording points (PRP-01.5's crossing reason, room max(0, τ + r·|b|), for τ ≥ 0, the next double above), R2-m4 (a NaN given bound, §8.2 and PRP-01.1), and the refutation of D-S/D-T (only weakens per evaluation; the room in doubles about (r + 2⁻⁵³)·|b|, inside the third r; the measure at finite bounds only, §8.2 and PRP-01.8). Row tests for D-U: PRP-01.4 tighten of 1e308·x0 + 1e308·x1 ≤ 1 at τ = 0 gives x0 ≤ 1.000000000004442e-308 at work 3 (without: +∞, work 2); PRP-01.5 1e308·x + 1e308·y ≤ 1e8 on [1e-300, 2e-300]² at τ = 0 is .infeasible(row: 0) at work 0 (without: .consistent, work 2); values from the prototype with a scratch patch of D-U (amended.py unchanged). Decisions file: D-M corrected in place with a note, D-P, D-S and D-T refined, D-U added after D-T, section 'After the second build and its verification (2026-12-04)'. The work ran on Opus 5.5 at the owner's request. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
