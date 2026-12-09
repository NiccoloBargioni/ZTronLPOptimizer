# Fourth fix of amend_prp01_round2.py, after the check of the third (amend_prp01_round2_fix3.py,
# 2026-12-04): 2 blocking and 3 minor points, no break of the promise and no rule to change; all
# taken here, text only. (1) The threshold of D-M's absolute part had no floor: an ulp is never
# below 2⁻¹⁰⁷⁴, so the part passes τ·abs(a_ik) also where τ·abs(a_ik) is below about 5·2⁻¹⁰⁷⁴,
# whatever P (DM-2's own `5e-324·x ≤ 0`, P = 6·2⁻¹⁰⁷⁴, against a stated 4.45·10⁻³¹⁶). (2) "E′ is
# +∞ where a running sum overflows" held for S only at τ > 0, against D-U: restricted to a τ above
# −∞, with τ = −∞ (NaN) and τ ≤ 0 (the overflow of S costs nothing) said. (3) The room's
# (r + 2⁻⁵³)·|b| lies inside two of the three r, not the third alone. (4) D-U's "amended.py is
# unchanged" was stale. (5) The prototype's one-pass NaN at τ = −∞ with an overflowing product:
# no change (known; the running path mirrors Swift). Values re-run on amended.py (rule="second",
# with U): scratch R4-fix4/verify.py, R3-check/instances.py and corners.py.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
D = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, the allowance: the room's (r + 2⁻⁵³)·|b| inside two of the three r (point 3) --------
rep("""  half an ulp of b more: about (r + 2⁻⁵³)·|b| in all, which the third r of the magnitude
  term covers (one r is the rule's r·Σ, one the room r·|b|). The rule's products a_ij·x_j
""", """  half an ulp of b more: about (r + 2⁻⁵³)·|b| in all, inside two of the three r of the
  magnitude term (one r is the rule's r·Σ, a second the room's r·|b|, and the third takes
  the 2⁻⁵³·|b| of the rounding with room to spare). The rule's products a_ij·x_j
""")

# ---- §8.2, E′ in constant time: +∞ where a running sum overflows, at a τ above −∞ (point 2) ----
rep("""  dominant term, counted by n_i and by the bounds the call changed, and is +∞ where a
  running sum overflows; a weakening, never a refusal).
""", """  dominant term, counted by n_i and by the bounds the call changed, and is +∞ where a
  running sum overflows at a τ above −∞, S at τ > 0 or a magnitude sum at any such τ (at
  τ = −∞ such a magnitude sum makes it NaN; at τ ≤ 0 the overflow of S costs nothing); a
  weakening, never a refusal).
""")

# ---- PRP-01.4: the room (point 3); the absolute part's floor (point 1); the overflow (point 2) --
rep("about (r + 2⁻⁵³)·abs(b) in all, which the third r of the magnitude term covers)",
    "about (r + 2⁻⁵³)·abs(b) in all, inside two of the three r of the magnitude term: one r is the rule's r·Σ, a second the room's r·abs(b), and the third takes the 2⁻⁵³·abs(b) of the rounding with room to spare)")
rep("and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5. Where a running sum overflows (S, with coefficients near 10³⁰⁸, or a magnitude sum of finite terms), E′ is +∞ where the one-pass value may be finite: on `1e308·x0 + 1e308·x1 ≤ 1` with x0 in [0, ∞) and x1 in [0, 1e-300], x0 gets no bound at τ = 1e-7, where `impliedBounds` gives 1.000000000011104e-07. It refuses nothing",
    "and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5, or where τ·abs(a_ik) is below about 5·2⁻¹⁰⁷⁴, whatever P (an ulp is never below 2⁻¹⁰⁷⁴: at τ = 10⁻⁷, abs(a_ik) below about 2.5·10⁻³¹⁶; on `5e-324·x ≤ 0`, where P = 6·2⁻¹⁰⁷⁴, a whole unit of x). Where a running sum overflows at a τ above −∞ (S at τ > 0, with coefficients near 10³⁰⁸, or a magnitude sum of finite terms at any such τ), E′ is +∞ where the one-pass value may be finite: on `1e308·x0 + 1e308·x1 ≤ 1` with x0 in [0, ∞) and x1 in [0, 1e-300], x0 gets no bound at τ = 1e-7, where `impliedBounds` gives 1.000000000011104e-07; at τ = −∞ such a magnitude sum makes E′ NaN, no bound either, where the one-pass value may be −∞ (the rule admits no point there). At τ ≤ 0 the overflow of S costs nothing: the τ part is 0 at τ = ±0 (on the same row x0 then gets 1.000000000004442e-308, the one-pass value), and S′ = u_i on both paths for τ < 0 (9.99999900004442e-309 on both at τ = −1e-7). It refuses nothing")

spec = src

# ---- The decisions file: D-M, D-T and D-U corrected in place, the summary, the check's section --
src = io.open(D, encoding="utf-8").read()
rep("""where (n_i + 1)·ulp(S) is above about abs(a_ik), whatever τ (S dominated by a coefficient far
larger than a_ik), and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5
(9·10⁷·abs(a_ik) at τ = 10⁻⁷), a bound that carries far more already. Where a running sum
overflows (S, with coefficients near 10³⁰⁸, or a magnitude sum of finite terms), its ulp is
infinite and so is E′, where the one-pass value may be finite: C4R2-F2's
`1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in [0, 1e-300], leaves x0 without a bound at
τ = 1e-7, where `impliedBounds` gives 1.000000000011104e-07 (at τ = 0 E′ was NaN; with D-U the
bound is 1.000000000004442e-308, the one-pass value).
""", """where (n_i + 1)·ulp(S) is above about abs(a_ik), whatever τ (S dominated by a coefficient far
larger than a_ik), and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5
(9·10⁷·abs(a_ik) at τ = 10⁻⁷, a bound that carries far more already), or where τ·abs(a_ik) is
below about 5·2⁻¹⁰⁷⁴, whatever P, since an ulp is never below 2⁻¹⁰⁷⁴ (abs(a_ik) below about
2.5·10⁻³¹⁶ at τ = 10⁻⁷: DM-2's `5e-324·x ≤ 0`, where P = 6·2⁻¹⁰⁷⁴ and the bound moves by a
whole unit of x, 10⁷·τ; the check of the third fix found the first condition stated alone).
Where a running sum overflows at a τ above −∞ (S at τ > 0, with coefficients near 10³⁰⁸, or a
magnitude sum of finite terms at any such τ), its ulp is infinite and so is E′, where the
one-pass value may be finite: C4R2-F2's `1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in
[0, 1e-300], leaves x0 without a bound at τ = 1e-7, where `impliedBounds` gives
1.000000000011104e-07; at τ = −∞ a magnitude sum that overflows makes E′ −∞ + ∞ = NaN, no
bound either, where the one-pass value may be −∞ (the rule admits no point there). At τ ≤ 0
the overflow of S costs nothing (the check of the third fix: this sentence first named S
without a τ, against D-U): at τ = ±0 the τ part is 0 (D-U; on the same row x0 gets
1.000000000004442e-308, the one-pass value, where E′ was NaN before D-U), and for τ < 0
S′ = u_i on both paths (x0 ≤ 9.99999900004442e-309 on both at τ = −1e-7).
""")
rep("""Measured on the prototype (rule="second", allowance="running" against "onepass", Swift
rounding, every E′ against the one-pass E′ at the same bounds; scratch `R3-amend/dm_bound.py`),
""", """Measured on the prototype (rule="second", allowance="running" against "onepass", Swift
rounding, every E′ against the one-pass E′ at the same bounds; scratch `R3-amend/dm_bound.py`;
rule="second" has carried D-U since, and a re-run on it gives the same ratios: every instance
has a finite S or τ ≠ 0),
""")
rep("""ulp of b more, about (r + 2⁻⁵³)·abs(b) in all, which the third r of the magnitude factor
covers; the refutation checked 273,000 admitted points outside a given bound by a positive
room, 0 violations, and a magnitude factor of r instead of 3r fails 760 times in 7,000
problems, 2r none). For τ ≥ 0 nothing changes.""", """ulp of b more, about (r + 2⁻⁵³)·abs(b) in all, inside two of the three r of the magnitude
factor: one r is the rule's r·Σ, a second the room's r·abs(b), and the third takes the
2⁻⁵³·abs(b) of the rounding with room to spare (reworded after the check of the third fix:
"which the third r covers" claimed more than r·abs(b) of one r); the refutation checked
273,000 admitted points outside a given bound by a positive room, 0 violations, and a
magnitude factor of r instead of 3r fails 760 times in 7,000 problems, 2r none). For τ ≥ 0
nothing changes.""")
rep("""sound there: the τ part it drops is exactly 0. Measured on the prototype with a scratch patch
of D-U (`R3-amend/du_tests.py`, `du_fuzz.py`; amended.py is unchanged), at τ = 0 and at −0:
""", """sound there: the τ part it drops is exactly 0. Measured on the prototype with a scratch patch
of D-U (`R3-amend/du_tests.py`, `du_fuzz.py`), at τ = 0 and at −0:
""")
rep("""and `propagate` that R2-m1 and C4R2-F3 found wrong are to be rewritten with it.
""", """and `propagate` that R2-m1 and C4R2-F3 found wrong are to be rewritten with it. amended.py
carries D-U now (rule="second" includes U, SECOND_DECISIONS = "ABCDFGNOPQSTU"; the second build
as built is SECOND_DECISIONS − {U}); the values above and D-M's, re-run on it, are unchanged
(corrected after the check of the third fix, which found "amended.py is unchanged" stale).
""")
rep("""- C4R2-F2 (one refuter: a false sentence; the other: not a defect): the overflow of a running
  sum is part of D-M's cost (E′ +∞ where the one-pass value may be finite; it refuses nothing).
""", """- C4R2-F2 (one refuter: a false sentence; the other: not a defect): the overflow of a running
  sum at a τ above −∞ (S at τ > 0, a magnitude sum at any such τ) is part of D-M's cost (E′ +∞
  where the one-pass value may be finite; it refuses nothing).
""")
rep("""§8.2); the room of a bound as given, in doubles, reaches about (r + 2⁻⁵³)·abs(b), inside the
  third r (D-T, §8.2, PRP-01.4); the measure of a kept continuous coordinate is taken at finite
  bounds only (D-S, §8.2, PRP-01.8).""", """§8.2); the room of a bound as given, in doubles, reaches about (r + 2⁻⁵³)·abs(b), inside the
  second and third r (D-T, §8.2, PRP-01.4); the measure of a kept continuous coordinate is
  taken at finite bounds only (D-S, §8.2, PRP-01.8).""")
rep("""- New row tests for D-U, to be built with it: PRP-01.4 (the `tighten` of
  `1e308·x0 + 1e308·x1 ≤ 1`) and PRP-01.5 (`1e308·x + 1e308·y ≤ 1e8` `.infeasible(row: 0)`),
  values in D-U.
""", """- New row tests for D-U, to be built with it: PRP-01.4 (the `tighten` of
  `1e308·x0 + 1e308·x1 ≤ 1`) and PRP-01.5 (`1e308·x + 1e308·y ≤ 1e8` `.infeasible(row: 0)`),
  values in D-U.

## The check of the third fix (2026-12-04)

The check of `amendments/amend_prp01_round2_fix3.py`, against the prototype (amended.py, which
carries D-U): 2 blocking and 3 minor points, no break of the promise and no rule to change; all
taken, text only, by `amendments/amend_prp01_round2_fix4.py`:
- D-M's threshold for the absolute part (blocking): it passes τ·abs(a_ik) also where
  τ·abs(a_ik) is below about 5·2⁻¹⁰⁷⁴, whatever P, an ulp never being below 2⁻¹⁰⁷⁴ (DM-2's own
  `5e-324·x ≤ 0`: P = 6·2⁻¹⁰⁷⁴ against the stated threshold 4.45·10⁻³¹⁶, E′ 3·10⁻³²³ against
  2.5·10⁻³²³ one-pass, the upper bound 14.000000000000002 against 13.000000000000002); in D-M
  and PRP-01.4.
- The overflow of S (blocking): "E′ is +∞ where a running sum overflows" held for S only at
  τ > 0, against D-U (at τ = ±0 the τ part is 0; for τ < 0, S′ = u_i). Restricted to a τ above
  −∞ (S at τ > 0, a magnitude sum at any such τ), with τ = −∞ (NaN) and τ ≤ 0 (the overflow of
  S costs nothing) said, in §8.2, PRP-01.4, D-M and the summary above. Re-run: on
  `1e308·x0 + 1e308·x1` with x in [0, 1e-300], E′ is 2.5·10⁻³²³ on both paths at τ = ±0, +∞
  against 1.0000000000066624·10³⁰¹ one-pass at τ = 1e-7, −9.999999999933378·10⁻⁸ on both at
  τ = −1e-7; with x in [−1, 1] (the magnitude sum overflowing) +∞ at τ = 0 and ±1e-7, NaN
  against −∞ one-pass at τ = −∞.
- The room's (r + 2⁻⁵³)·abs(b) (minor): inside two of the three r, the third taking the
  2⁻⁵³·abs(b); in §8.2, PRP-01.4, D-T and the summary above.
- "amended.py is unchanged" in D-U (minor): stale; amended.py carries D-U, and the values of
  D-U and of D-M re-run on it are unchanged (D-M's ratios 0.909, 0.982, 0.546, 0.998, 0.999,
  0.200, 0.918, 0.980).
- The prototype's one-pass `row_allowance` at τ = −∞ with an upward product that overflows
  (minor, no change): NaN where §8.2 and Swift's `rowAllowance` give +∞, known since the
  second build's differential; the prototype's running sums, which mirror Swift, match every
  corner of §8.2 and D-U.
""")
io.open(P, "w", encoding="utf-8").write(spec)
io.open(D, "w", encoding="utf-8").write(src)

line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Fourth fix of the amendment, after the check of the third (2 blocking, 3 minor; no rule changes, text only). (1) D-M's absolute part passes τ·abs(a_ik) also where τ·abs(a_ik) < about 5·2⁻¹⁰⁷⁴, whatever P (an ulp is never below 2⁻¹⁰⁷⁴; at τ = 1e-7, abs(a_ik) < 2.5e-316; DM-2's 5e-324·x ≤ 0: P = 6·2⁻¹⁰⁷⁴ vs the stated threshold 4.45e-316, E′ 3e-323 vs 2.5e-323, upper 14.000000000000002 vs 13.000000000000002), PRP-01.4 and D-M. (2) 'E′ is +∞ where a running sum overflows' restricted to a τ above −∞ (S at τ > 0, a magnitude sum at any such τ); at τ = −∞ such a magnitude sum makes E′ NaN (one-pass may be −∞); at τ ≤ 0 the overflow of S costs nothing (τ part 0 at ±0 by D-U; S′ = u_i for τ < 0): §8.2, PRP-01.4, D-M and the decisions summary; prototype: 1e308·x0 + 1e308·x1 with x in [0, 1e-300] E′ 2.5e-323 on both paths at τ = ±0, +∞ vs 1.0000000000066624e301 at 1e-7, −9.999999999933378e-08 on both at −1e-7; C4R2-F2's row gives x0 ≤ 9.99999900004442e-309 on both at τ = −1e-7. (3) The room's (r + 2⁻⁵³)·abs(b) lies inside two of the three r (the rule's r·Σ, the room's r·abs(b), and the third takes the 2⁻⁵³·abs(b)): §8.2, PRP-01.4, D-T, summary. (4) D-U's 'amended.py is unchanged' was stale (also the third fix's note): amended.py carries D-U (rule=\"second\" = ABCDFGNOPQSTU; the second build as built is that minus U); D-U's and D-M's values re-run on it unchanged (ratios 0.909, 0.982, 0.546, 0.998, 0.999, 0.200, 0.918, 0.980). (5) The prototype's one-pass NaN at τ = −∞ with an overflowing product: no change (known; its running path mirrors Swift). Decisions file: D-M, D-T, D-U corrected in place, section 'The check of the third fix (2026-12-04)'. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
