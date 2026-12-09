# Amendment after the first build of the PRP-01 fix pass and its verification (orchestrator,
# 2026-12-04): decisions D-M to D-R of DECISIONS-PRP-01-fix-pass.md. E's τ part sign-aware
# (D-N), the absolute term for underflow (D-O), what E′ from the running sums may cost (D-M), a
# feasibility tolerance that is not finite (D-P), a coefficient that is not finite (D-Q), the
# rounding of ru + E and rl − E in the row test (D-R), and the hand value of PRP-01.2's test.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, the promise: E's τ part sign-aware (D-N), the absolute term (D-O) ------------------
rep("""  uses for the entry's column, n_i the number of the row's stored entries and
  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up,
  E = (1 + 3r + γ_i)·τ·(u_i + Σ |a_ij| over the entries of continuous columns) +
  (3r + γ_i)·Σ |a_ij·b_j|,
  summed upward, infinite when a b_j is: the row's own tolerance, what the continuous
  columns may be outside their bounds, the rounding the rule allows on the row and on the
  columns, and the rounding of the rule's own sums (γ_i, below r up to about 2·10⁴
  entries). An implied upper bound of column k with a_ik > 0 is (ru + E′ − L′)/a_ik, L′ and
  E′ taken without that one entry (a second entry of k stays in both, at the bound the
  activity uses; γ_i still counts all n_i entries), the numerator N widened by
  (2r + γ_i)·|N| for k's own term, everything rounded outward; the other three cases are
  its mirrors. E′ is taken in constant time per entry, so that one `tighten` stays
  O(row length): E's sums over the row, kept those of the bounds the activities use as
  bounds are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4).
""", """  uses for the entry's column, n_i the number of the row's stored entries,
  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, and
  S = u_i + Σ |a_ij| over the entries of continuous columns,
  E = τ·S + (3r + γ_i)·|τ|·S + (3r + γ_i)·Σ |a_ij·b_j| + (n_i + 3)·2⁻¹⁰⁷⁴,
  summed upward, infinite when a b_j is: the row's own tolerance, what the continuous
  columns may be outside their bounds, the rounding the rule allows on the row and on the
  columns, the rounding of the rule's own sums (γ_i, below r up to about 2·10⁴ entries),
  and the underflow of its products (the absolute term). The τ part is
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
""")

# ---- §8.2, the initializer: a reading that is not finite (D-P) --------------------------------
rep("""  out otherwise. A result of 0 is +0; a result that is not finite keeps the bound as given.
""", """  out otherwise. A result of 0 is +0; a lower result of −∞ and an upper result of +∞ are
  taken (at τ = +∞ the rule admits every value); any other result that is not finite (NaN,
  or infinite the other way) keeps the bound as given.
""")
rep("""  an integer column are integers.
  Outside the promise:""", """  an integer column are integers or infinite, unless τ is NaN.
  Outside the promise:""")

# ---- §8.2, outside the promise: a NaN τ (D-P) -------------------------------------------------
rep("""  (it has no value, `CompiledLP.boundsCross`; the rule computes ∞ − ∞ there and admits
  every value).
""", """  (it has no value, `CompiledLP.boundsCross`; the rule computes ∞ − ∞ there and admits
  every value); a NaN τ (the rule then admits every value of a column and, through a row,
  no point at all, and the measure of a kept continuous point, within τ + r·|bound|, has
  no meaning).
""")

# ---- §8.2, propagate: ru + E rounded up, rl − E rounded down (D-R) ----------------------------
rep("""  Infeasibility is: a row whose minimum activity, rounded outward, is above ru + E, or whose
  maximum is below rl − E (E over all its stored entries; an infinite activity decides
  nothing); a row whose sides contradict each other (a side infinite the wrong way, or
""", """  Infeasibility is: a row whose minimum activity, rounded outward, is above ru + E rounded
  up, or whose maximum is below rl − E rounded down (E over all its stored entries; that
  rounding keeps `.infeasible` sound; an infinite activity decides nothing); a row whose
  sides contradict each other (a side infinite the wrong way, or
""")

# ---- PRP-01.1: D-P's clause; τ = +∞ in its test ------------------------------------------------
rep("a result of 0 is +0, one that is not finite keeps the bound as given; with t ≥ 1e-6",
    "a result of 0 is +0, a lower result of −∞ and an upper result of +∞ are taken (at τ = +∞ the rule admits every value), any other result that is not finite (NaN, or infinite the other way) keeps the bound as given; with t ≥ 1e-6")
rep("(that tolerance is left out), a continuous column keeps its bounds bit for bit",
    "(that tolerance is left out), with a feasibility tolerance of +∞ one given as [5, 3] starts at [−∞, +∞] (x = 4 is admitted), a continuous column keeps its bounds bit for bit")

# ---- PRP-01.2: the allowance (PRP-01.4), D-Q, the hand value of x + y ≤ 4 ---------------------
rep("rule M1 of §7.3 for one entry, from the row's activity without that column; a side whose residual activity is infinite gives ∓∞.",
    "rule M1 of §7.3 for one entry, from the row's activity without that column, carrying the row's allowance (PRP-01.4); a side whose residual activity is infinite gives ∓∞; an entry whose coefficient is 0, NaN or infinite gives no bound (from an infinite one the bound would be ±5e-324, and [0, 0] for an integer column, a value at which the rule computes ∞·0 = NaN and rejects every point; such a row is outside the promise already, its Σ abs(a_ij·x_j) overflowing wherever x_j ≠ 0, and `CompiledLP.appendingRows` refuses such coefficients).")
rep("`impliedBoundsMatchHandComputation`: `x + y ≤ 4`, x, y ≥ 0 gives x ≤ 4;",
    "`impliedBoundsMatchHandComputation`: `x + y ≤ 4`, x, y ≥ 0 gives x ≤ 4.000000200017767 to 1e-14 (4 plus the row's allowance without x, about 2τ, widened by (2r + γ_i)·abs(N));")

# ---- PRP-01.4: E′'s τ part (D-N) and absolute term (D-O) --------------------------------------
rep("and E′ = (1 + 3r + γ_i)·τ·(u_i + Σ abs(a_ij) over the row's other stored entries of continuous columns) + (3r + γ_i)·Σ abs(a_ij·b_j) over its other stored entries, summed upward, infinite when a b_j is (b_j the bound the minimum uses for the entry's column; a second entry of the same column stays in L′ and E′; n_i the number of the row's stored entries, the one left out included; γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, for the rule's own sums in doubles; u_i",
    "and E′ = τ·S′ + (3r + γ_i)·abs(τ)·S′ + (3r + γ_i)·Σ abs(a_ij·b_j) over its other stored entries + (n_i + 3)·2⁻¹⁰⁷⁴, with S′ = u_i + Σ abs(a_ij) over the row's other stored entries of continuous columns, summed upward, infinite when a b_j is (the τ part is (1 + 3r + γ_i)·τ·S′ for τ ≥ 0 and (1 − 3r − γ_i)·τ·S′ for τ < 0, where the rule admits less; b_j the bound the minimum uses for the entry's column; a second entry of the same column stays in L′ and E′; n_i the number of the row's stored entries, the one left out included, in γ_i and in the absolute term; γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, for the rule's own sums in doubles; the absolute term for the rule's products and its r·Σ, which can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, and which vanishes in the rounding above 2⁻¹⁰⁰⁰; u_i")

# ---- PRP-01.4: what E′ from the running sums may cost (D-M) -----------------------------------
rep("E′ so taken is at least the exact sum, as the one-pass value is; the two may differ in their last places, and `impliedBounds(row:entry:)` may take either.",
    "E′ so taken is at least the exact sum, as the one-pass value is, but it keeps the rounding of the sums it subtracts from: where one term dominates a sum (an entry at a bound like −10²⁰) it can exceed the one-pass value by up to (3r + γ_i)·2·ulp of the largest magnitude sum the call held, and its τ part by (1 + 3r + γ_i)·abs(τ)·2·ulp(u_i + Σ abs(a_ij)); that loosens a bound by more than τ only on a row whose Σ abs(a_ij·b_j) is above about 3·10¹⁹, and refuses nothing (a double-double running sum would remove it, at a second word per sum); `impliedBounds(row:entry:)` may take either.")

# ---- PRP-01.4 tests: a negative τ (F1), a coefficient that is not finite (F4), underflow (F2) --
rep("adds 6 to `work` (the row's 2, and the column's 2 for each of the two entries that change it)",
    "adds 6 to `work` (the row's 2, and the column's 2 for each of the two entries that change it); at a feasibility tolerance of −0.5 the implied upper bound of x on `x ≤ 1`, x continuous in [0, 10], is at least 0.5 (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ it is below); on `∞·x0 + x1 ≤ 1` with x0 an integer in [0, 5] and x1 in [0, 1] a `tighten` leaves the upper bound of x0 at 5, and that of a continuous x0 above 5e-324 (an entry with an infinite coefficient offers no bound)")
rep("(the point of ones is admitted; without γ_i the row test reports it)",
    "(the point of ones is admitted; without γ_i the row test reports it); at a feasibility tolerance of 0, a `tighten` of `0.2·x ≤ 0` with x continuous in [0, ∞) keeps x = 1e-323 (the rule rounds 0.2·1e-323 to 0 and admits it; without the absolute term the upper bound is 0), one of `d·x ≤ 0` with d = 5e-324 and x in [0, 1] leaves the upper bound at least 0.5 (d·0.5 rounds to 0), and one of `0.5·x ≤ 0` leaves it at least 5e-324")

# ---- PRP-01.5: ru + E rounded up, rl − E rounded down (D-R) -----------------------------------
rep("is above ru + E or the maximum below rl − E (E = `rowAllowance` over all the row's stored entries; an activity that is infinite decides nothing)",
    "is above ru + E rounded up or the maximum below rl − E rounded down (E = `rowAllowance` over all the row's stored entries; that rounding keeps `.infeasible` sound; an activity that is infinite decides nothing)")

# ---- PRP-01.5 tests, theVerdictsFollowTheRuleAsComputed: F1, F2, F3 ---------------------------
rep("(u_i is 1, as in the rule)",
    "(u_i is 1, as in the rule); at a feasibility tolerance of −0.5, `x ≤ 1` with x continuous in [0, 10] is `.consistent` (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ the row test reports it), and at −1e-7 so is `x ≤ 2e-7` with x in [0, 1] (x = 1e-7 is admitted); at a feasibility tolerance of 0, `0.2·x ≤ 0` and `x ≥ 1e-323` with x continuous in [0, ∞) are not `.infeasible` in either order of the two rows (x = 1e-323 is admitted: the rule rounds 0.2·1e-323 to 0), and `d·x ≤ 0` with d = 5e-324 and `x ≥ 0.25`, x in [0, 1], is `.consistent` (x = 0.25 is admitted: d·0.25 rounds to 0); at a feasibility tolerance of +∞ an integer column given as [5, 3] starts at [−∞, +∞] and is `.consistent` (x = 4 is admitted: at τ = +∞ the rule admits every value)")

io.open(P, "w", encoding="utf-8").write(src)
line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment after the first build of the fix pass and its verification (5 verifiers on Opus 5.5: review, fuzzer of the promise, differential run against the prototype, mutation testing, edge cases; every blocking finding a hole of the rule itself), decisions D-M to D-R (orchestrator). §8.2: E = τ·S + (3r + γ_i)·|τ|·S + (3r + γ_i)·Σ|a_ij·b_j| + (n_i + 3)·2⁻¹⁰⁷⁴, S = u_i + Σ|a_ij| over continuous entries: the τ part (1 − 3r − γ_i)·τ·S for τ < 0 (D-N; the factor 1 + 3r + γ_i made a negative τ more negative, x ≤ 1 on [0, 10] at τ = −0.5 was reported although x = 0.5 is admitted), the absolute term for products that underflow (D-O; 0.2·x ≤ 0 at τ = 0 set x ≤ 0 although x = 1e-323 is admitted); the initializer takes a lower reading of −∞ and an upper of +∞, any other non-finite reading keeps the bound (D-P; τ = +∞ kept an integer column [5, 3] crossed), its integer bounds are integers or infinite unless τ is NaN, and a NaN τ is outside the promise; the row test compares with ru + E rounded up and rl − E rounded down (D-R, mutants M67 and M68). PRP-01.1: D-P's clause, τ = +∞ starts [5, 3] at [−∞, +∞]. PRP-01.2: impliedBounds carries the allowance, x + y ≤ 4 gives x ≤ 4.000000200017767 (to 1e-14), an entry whose coefficient is 0, NaN or infinite gives no bound (D-Q). PRP-01.4: E′'s τ part and absolute term; 'may differ in their last places' replaced by D-M's bound (up to (3r + γ_i)·2·ulp of the largest magnitude sum, more than τ only above about 3·10¹⁹); tests F1 (implied bound at τ = −0.5), F2 (underflow), F4 (infinite coefficient). PRP-01.5: D-R; tests F1, F2 and F3 under theVerdictsFollowTheRuleAsComputed. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
