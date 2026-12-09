# Fix of amend_prp01_round2.py after its check (1 checker on Opus 5.5: 4 blocking, 4 minor;
# 2026-12-04). The continuous crossing test's room is never negative (D-S, taken here: with the
# rule's room −0.5 the test reported F1's bound that `tighten` set, so F1's verdicts contradicted
# it); the initializer's integer bounds are integers or infinite also except at a reading infinite
# the other way (τ = −∞ with t left out); D-O's term moves E to the next double up instead of
# vanishing; D-Q in §8.2 and PRP-01.4; the τ part in its factor form (τ = −∞); F1c; F4 at 5 for a
# continuous x0 too; a NaN τ in PRP-01.1; D-M's cost referenced from §8.2. The decisions file is
# corrected to match (D-O, D-P, D-S, the defect tests F1 and F4).
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
D = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, the allowance: the τ part in its factor form, D-O's term, D-Q, D-M's cost ----------
rep("""  and the underflow of its products (the absolute term). The τ part is
  (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for τ < 0: a negative τ admits less,
  and the factor 1 + 3r + γ_i would make it more negative still. The rule's products
  a_ij·x_j and its r·Σ can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no
  relative term covers; the absolute term covers the row's n_i products, the slack's two
  and the entry's own, and above 2⁻¹⁰⁰⁰ it vanishes in the rounding. An implied upper
  bound of column k with a_ik > 0 is (ru + E′ − L′)/a_ik, L′ and E′ taken without that one
  entry (a second entry of k stays in both, at the bound the activity uses; γ_i and the
  absolute term still count all n_i entries), the numerator N widened by (2r + γ_i)·|N|
  for k's own term, everything rounded outward; the other three cases are its mirrors. E′
  is taken in constant time per entry, so that one `tighten` stays O(row length): E's sums
  over the row, kept those of the bounds the activities use as bounds are set, less the
  entry's own terms, each subtraction rounded upward (PRP-01.4).
""", """  and the underflow of its products (the absolute term). The τ part is
  (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for τ < 0, computed in that factor
  form (at τ = −∞ it is −∞, where τ·S + (3r + γ_i)·|τ|·S would be NaN): a negative τ admits
  less, and the factor 1 + 3r + γ_i would make it more negative still. The rule's products
  a_ij·x_j and its r·Σ can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no
  relative term covers; the absolute term covers the row's n_i products, the slack's two
  and the entry's own. Where E is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than
  one ulp of it, and the upward rounding moves E to the next double up: at every τ, such
  an E or E′ is one ulp above its value without the term. An implied upper bound of column
  k with a finite a_ik > 0 is (ru + E′ − L′)/a_ik, L′ and E′ taken without that one entry
  (a second entry of k stays in both, at the bound the activity uses; γ_i and the absolute
  term still count all n_i entries), the numerator N widened by (2r + γ_i)·|N| for k's own
  term, everything rounded outward; the other three cases are its mirrors, and an entry
  whose coefficient is 0, NaN or infinite offers no bound (PRP-01.2; a row with an
  infinite one is outside the promise already, its Σ |a_ij·x_j| overflowing wherever
  x_j ≠ 0). E′ is taken in constant time per entry, so that one `tighten` stays O(row
  length): E's sums over the row, kept those of the bounds the activities use as bounds
  are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4, with
  what that may cost).
""")

# ---- §8.2, the initializer: a reading infinite the other way (τ = −∞, t left out) -------------
rep("""  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers or infinite, unless τ is NaN.
""", """  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers or infinite, unless τ is NaN or, with t left out, a reading
  is infinite the other way (at τ = −∞, or at a τ so negative that the reading overflows),
  which keeps the bound as given.
""")

# ---- §8.2, propagate: the room of the continuous crossing test is never negative (D-S) --------
rep("""  test only while Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a column that is crossed: for a continuous
  column `lower − (τ + r·|lower|) > upper + (τ + r·|upper|)`, evaluated in doubles in that
  order (the rule's two bound tests), for an integer one `lower > upper`, for either
  `lower == +∞` or `upper == −∞`. A continuous column crossed by less is no finding and is
  used as it stands: the incumbent rule admits a value that far outside each bound. A row's
""", """  test only while Σ_j |a_ij·x_j| ≤ |rl| + |ru|); a column that is crossed: for a continuous
  column `lower − ρ(lower) > upper + ρ(upper)`, with the room ρ(b) = τ + r·|b| taken as 0
  when it is below 0 (a NaN kept), evaluated in doubles in that order (the rule's two bound
  tests, their room never below 0), for an integer one `lower > upper`, for either
  `lower == +∞` or `upper == −∞`. A continuous column crossed by less is no finding and is
  used as it stands: the incumbent rule admits a value up to τ + r·|b| outside a bound as
  given, and a bound that `tighten` set holds at every admitted point. The room is never
  negative because a negative τ only narrows the bounds as given: with the rule's own room,
  `x ≤ 1` on [0, 10] at τ = −0.5 was reported crossed once `tighten` set
  x ≤ 0.5000000000055518, although x = 0.5 is admitted. A row's
""")

# ---- PRP-01.1: a NaN τ ---------------------------------------------------------------------------
rep("any other result that is not finite (NaN, or infinite the other way) keeps the bound as given; with t ≥ 1e-6",
    "any other result that is not finite (NaN, or infinite the other way) keeps the bound as given (a NaN τ is outside the promise, §8.2); with t ≥ 1e-6")

# ---- PRP-01.4: D-Q, the τ part in its factor form, D-O's term ----------------------------------
rep("Every implied bound carries the allowance of its row (§8.2): for a = a_ik > 0 the upper bound is",
    "Every implied bound carries the allowance of its row (§8.2): for a finite a = a_ik > 0 the upper bound is")
rep("(the τ part is (1 + 3r + γ_i)·τ·S′ for τ ≥ 0 and (1 − 3r − γ_i)·τ·S′ for τ < 0, where the rule admits less;",
    "(the τ part is (1 + 3r + γ_i)·τ·S′ for τ ≥ 0 and (1 − 3r − γ_i)·τ·S′ for τ < 0, where the rule admits less, computed in that factor form, −∞ at τ = −∞;")
rep("the absolute term for the rule's products and its r·Σ, which can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, and which vanishes in the rounding above 2⁻¹⁰⁰⁰;",
    "the absolute term for the rule's products and its r·Σ, which can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each (where E′ is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, and the upward rounding moves E′ to the next double up, at every τ);")
rep("the lower bound and a < 0 are the mirrors, with the maximum activity.",
    "the lower bound and a < 0 are the mirrors, with the maximum activity; an entry whose coefficient is 0, NaN or infinite offers no bound (PRP-01.2).")

# ---- PRP-01.4 tests: F1c (an implied bound at τ = −0.5), F4 at 5 for a continuous x0 too --------
rep("is at least 0.5 (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ it is below); on `∞·x0 + x1 ≤ 1` with x0 an integer in [0, 5] and x1 in [0, 1] a `tighten` leaves the upper bound of x0 at 5, and that of a continuous x0 above 5e-324 (an entry with an infinite coefficient offers no bound)",
    "is at least 0.5 (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ it is below), and a `tighten` of `x + y ≤ 2.5` with x and y continuous in [0, 10] leaves both upper bounds at least 1.5000000000044411, at 1.5000000000133245 to 1e-15 (the point (1.5000000000044411, 0.5) is admitted; with that factor they are 1.5000000000000002); on `∞·x0 + x1 ≤ 1` with x0 in [0, 5] and x1 in [0, 1] a `tighten` leaves the upper bound of x0 at 5, x0 integer or continuous (an entry with an infinite coefficient offers no bound; before, x0 got [0, 0] or [0, 5e-324])")

# ---- PRP-01.5: the crossing test's room (D-S); F1's verdicts with their bounds ------------------
rep("or when a column is crossed: `lower − (τ + r·abs(lower)) > upper + (τ + r·abs(upper))`, evaluated in doubles in that order (the rule's two bound tests), for a continuous column, `lower > upper` for an integer one,",
    "or when a column is crossed: `lower − ρ(lower) > upper + ρ(upper)` for a continuous column, with the room ρ(b) = τ + r·abs(b) taken as 0 when it is below 0 (a NaN kept), evaluated in doubles in that order (the rule's two bound tests, their room never below 0: a bound that `tighten` set holds at every admitted point, and a negative τ only narrows the bounds as given), `lower > upper` for an integer one,")
rep("at a feasibility tolerance of −0.5, `x ≤ 1` with x continuous in [0, 10] is `.consistent` (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ the row test reports it), and at −1e-7 so is `x ≤ 2e-7` with x in [0, 1] (x = 1e-7 is admitted);",
    "at a feasibility tolerance of −0.5, `x ≤ 1` with x continuous in [0, 10] is `.consistent` with x in [0, 0.5000000000055518] to 1e-15 and a `work` of 2 (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ the row test reports it, and with the rule's room of −0.5 the crossing test reports the bound `tighten` set), and at −1e-7 so is `x ≤ 2e-7` with x in [0, 1], with x in [0, 1.0000000000111034e-07] to 1e-22 and a `work` of 2 (x = 1e-7 is admitted);")

# ---- PRP-01.8: the measure of a kept continuous coordinate is the crossing test's room (D-S) ----
rep("a continuous coordinate within τ + r·abs(bound), and the result",
    "a continuous coordinate within the room max(0, τ + r·abs(bound)) of §8.2's crossing test, and the result")

spec = src

# ---- The decisions file: D-O and D-P corrected, D-S, the defect tests F1 and F4 ----------------
src = io.open(D, encoding="utf-8").read()
rep("""(n_i the row's stored entries, as in γ_i), which covers the row's n_i products, the slack's
two and the entry's own; above 2⁻¹⁰⁰⁰ it vanishes in the rounding. (The fuzzer's experiment:
""", """(n_i the row's stored entries, as in γ_i), which covers the row's n_i products, the slack's
two and the entry's own. It does not vanish in the rounding (corrected after the check of the
amendment): where E is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, and
the upward rounding moves every such E and E′ to the next double up, at every τ. 11 of the 106
`near()` values of the Propagation tests move by one ulp, all within their tolerances, three
with a margin of only 2 to 8 times (PropagationTests.swift:298, :302, :1617); no verdict, queue
or work changes outside the τ = 0 instances the term was made for. (The fuzzer's experiment:
""")
rep("""(within τ + r·abs(bound)) has no meaning. §8.2's "The working bounds the initializer gives an
integer column are integers" becomes "integers or infinite, unless τ is NaN".
""", """(within τ + r·abs(bound)) has no meaning. §8.2's "The working bounds the initializer gives an
integer column are integers" becomes "integers or infinite, unless τ is NaN or, with t left out,
a reading is infinite the other way" (at τ = −∞, or a τ so negative that the reading overflows,
the bound is kept as given: τ = −∞ with an integrality tolerance of 1.5 keeps [3.2, 3.8];
corrected after the check of the amendment, which said "unless τ is NaN" only).
""")
rep("""pinned what the spec now states).

Row PRP-01.2's test""", """pinned what the spec now states).

**D-S. The room of the continuous crossing test is never negative** (taken with the fix of the
amendment, `amendments/amend_prp01_round2_fix1.py`, by the owner's principle; to be reported to
the owner with D-M to D-R). D-N alone does not make F1 green: the tighten sets
x ≤ 0.5000000000055518, which keeps x = 0.5, and D-G's crossing test then applies the rule's room
τ + r·abs(b), about −0.5, to that bound and answers `.infeasible(row: 0)` at work 2. The rule's
room belongs to the bounds as given; a bound that `tighten` set holds at every admitted point,
and a negative τ only narrows the bounds as given. Each bound's room is now ρ(b) = τ + r·abs(b)
evaluated in doubles, taken as 0 when it is below 0 (a NaN kept: `c < 0 ? 0 : c`), and a
continuous column is crossed when `lower − ρ(lower) > upper + ρ(upper)`; for τ ≥ 0 nothing
changes. It only weakens: given bounds [0, 0.8] at τ = −0.5, where the rule admits nothing, are
no longer reported crossed (`.consistent` does not say a point exists). Measured on the prototype
(`crossing="room0"`) and on a Swift build of D-N to D-Q with this test (the check's
`c4-secondR0.patch`): F1's two instances `.consistent` at work 2, PropagationTests and
PropagationTestsDefects 37 of 37, RowActivityTests 19 of 19, the fuzzer's reproducers 2 of 2.
The alternative, the rule's room for bounds as given and 0 for bounds that `tighten` set, needs a
provenance flag per bound; not taken. The measure of a kept continuous coordinate (PRP-01.8, and
the tests' helper `keeps`) becomes max(0, τ + r·abs(bound)): with τ + r·abs(bound) it rejects
F1's admitted points.

Row PRP-01.2's test""")
rep("""- F1 (D-N): τ = −0.5, `x ≤ 1`, x continuous in [0, 10]: `.consistent` (x = 0.5 admitted);
  τ = −1e-7, `x ≤ 2e-7` on [0, 1]: `.consistent` (x = 1e-7 admitted); an implied bound at a
  negative τ that keeps an admitted point.
""", """- F1 (D-N, D-S): τ = −0.5, `x ≤ 1`, x continuous in [0, 10]: `.consistent` (x = 0.5 admitted),
  x in [0, 0.5000000000055518]; τ = −1e-7, `x ≤ 2e-7` on [0, 1]: `.consistent` (x = 1e-7
  admitted), x in [0, 1.0000000000111034e-07]; an implied bound at a negative τ that keeps an
  admitted point: `x + y ≤ 2.5` at τ = −0.5, x and y continuous in [0, 10], both upper bounds at
  least 1.5000000000044411 (the first build gives 1.5000000000000002; green on D-N alone). Points
  are compared with the bounds directly, or with the room max(0, τ + r·abs(b)).
""")
rep("""- F4 (D-Q): `∞·x0 + x1 ≤ 1`, x0 an integer in [0, 5], x1 in [0, 1]: a tighten leaves x0's upper
  bound at 5 (and a continuous x0's above 5e-324).
""", """- F4 (D-Q): `∞·x0 + x1 ≤ 1`, x0 an integer in [0, 5], x1 in [0, 1]: a tighten leaves x0's upper
  bound at 5, x0 integer or continuous (the first build gives [0, 0] and [0, 5e-324]).
""")
io.open(P, "w", encoding="utf-8").write(spec)
io.open(D, "w", encoding="utf-8").write(src)

line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Fix of the amendment after the first build (1 checker on Opus 5.5: 4 blocking, 4 minor; all taken). D-S (taken here, by the owner's principle; to be reported with D-M to D-R): the continuous crossing test's room is ρ(b) = τ + r·|b| taken as 0 when below 0 (a NaN kept), §8.2 and PRP-01.5; with the rule's room of −0.5 the test reported F1's bound x ≤ 0.5000000000055518 that tighten set (prototype and Swift: .infeasible(row: 0) at work 2), so F1's .consistent contradicted the crossing clause; a bound tighten set holds at every admitted point and a negative τ only narrows the bounds as given; it only weakens (given [0, 0.8] at τ = −0.5 no longer reported); PRP-01.8's measure becomes max(0, τ + r·abs(bound)). §8.2: the initializer's integer bounds are integers or infinite unless τ is NaN or, with t left out, a reading is infinite the other way (τ = −∞ with integrality 1.5 keeps [3.2, 3.8]); D-O's term does not vanish above 2⁻¹⁰⁰⁰ but moves every such E and E′ to the next double up at every τ (E′ of x + y ≤ 4 at 1e-7: 2.000000000013324e-07 → 2.0000000000133243e-07); D-Q stated (an entry whose coefficient is 0, NaN or infinite offers no bound; the a_ik > 0 formula is for a finite a_ik); the τ part is computed in its factor form (−∞ at τ = −∞, where the sum form is NaN); D-M's cost referenced. PRP-01.1: a NaN τ outside the promise. PRP-01.4: finite a, no bound from 0, NaN, ∞, the factor form, D-O's wording; tests F1c (x + y ≤ 2.5 at τ = −0.5: uppers ≥ 1.5000000000044411, at 1.5000000000133245; first build 1.5000000000000002) and F4 at 5 for a continuous x0 too. PRP-01.5: F1 pinned at x in [0, 0.5000000000055518] and [0, 1.0000000000111034e-07], work 2. Decisions file: D-O and D-P corrected, D-S added, defect tests F1 and F4 updated. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
