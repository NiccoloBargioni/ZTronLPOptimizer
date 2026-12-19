# The last wording pass of the PRP-01 fix pass: the points left in
# handoff/prp01-round3/closing-round-workflow.js (FIX5) when the owner paused the lane on
# 2026-12-04, taken on 2026-12-17 when the owner asked for what is left of PRP-01. Text only, no
# rule changes. Values re-run on handoff/precheck-prp01/amended.py (rule="second",
# activity="swift", rounding="swift"), running and one-pass. Writes nothing unless every old
# string occurs exactly once.
#   usage: python3 -I amend_prp01_round2_fix5.py check | write
import datetime, io, json, sys
R = "/Users/admin/Documents/ZTronLPOptimizer/"
P = R + "SPECIFICATION-v0.2.md"
D = R + "verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = R + "verification/implementation/STEPS.jsonl"
text = {p: io.open(p, encoding="utf-8").read() for p in (P, D)}
def rep(path, old, new, count=1):
    assert text[path].count(old) == count, (old[:70], text[path].count(old))
    text[path] = text[path].replace(old, new)

# 1. D-M's bound: the τ term read alone is negative at τ < 0.
rep(P, "ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P)", "ulp(H) + max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S) + 5·ulp(P)")
rep(D, "ulp(H) + (1 + 3r + γ_i)·τ·(n_i + 1)·ulp(S) + 5·ulp(P)", "ulp(H) + max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S) + 5·ulp(P)")

# 2. The corners where E is +∞: a product of E's own that overflows at a finite τ (CR3-m2).
rep(P, """an upward product that overflows), at τ = +∞, or when a
  sum of finite terms overflows at a τ above −∞ (S at τ > 0, the magnitude sum at any such
  τ); at τ = −∞""", """an upward product that overflows), at τ = +∞, when a
  sum of finite terms overflows at a τ above −∞ (S at τ > 0, the magnitude sum at any such
  τ), or when a product with one of the two factors overflows at a finite τ > 0 (the factor
  times τ, or that times S) or at any finite τ (the factor times Σ |a_ij·b_j|); at τ = −∞""")
rep(D, """overflows), at τ = +∞, or when a sum of finite terms overflows at a τ above −∞ (S at τ > 0, a
magnitude sum at any such τ); at τ = −∞""", """overflows), at τ = +∞, when a sum of finite terms overflows at a τ above −∞ (S at τ > 0, a
magnitude sum at any such τ), or when a product with one of the two factors overflows at a
finite τ > 0 (the factor times τ, or that times S) or at any finite τ (the factor times the
magnitude sum; CR3-m2: on x0 + x1 ≤ 1, x in [0, 1], τ = 1e308, E and E′ are +∞ with S = 3 and
S′ = 2); at τ = −∞""")

# 3. D-M's j: an exact zero product is not stepped.
rep(P, "the terms taken out (the entry's own and the k old ones) whose products are below 2⁻⁹⁶⁸", "the terms taken out (the entry's own and the k old ones) whose products are nonzero and below 2⁻⁹⁶⁸")
rep(D, "the terms taken out (the entry's own and the k old ones) whose products\nare below 2⁻⁹⁶⁸;", "the terms taken out (the entry's own and the k old ones) whose products\nare nonzero and below 2⁻⁹⁶⁸;")

# 4. The measure of a kept continuous coordinate: a missing bound, not any infinite one.
rep(P, """each finite bound only: an infinite bound keeps every value (at τ = −∞,
  ρ(±∞)""", """each finite bound only: a missing bound (−∞ below, +∞ above) keeps every value, and one
  infinite the wrong way is a crossing and keeps none (at τ = −∞,
  ρ(±∞)""")
rep(P, "of each finite bound (an infinite bound keeps every value: at τ = −∞ its room is NaN)", "of each finite bound (a missing bound, −∞ below or +∞ above, keeps every value: at τ = −∞ its room is NaN)")
rep(D, "verification): an infinite bound keeps every value, since", "verification): a missing bound (−∞ below, +∞ above) keeps every value, since")

# 5. PRP-01.5's D-U instance: the value is the sum rounded up (to nearest it ends in 237).
rep(P, "far above ru + E = 100000000.00133239,", "far above ru + E rounded up = 100000000.00133239,")
rep(D, "minimum activity 2e8 above ru + E = 100000000.00133239; the", "minimum activity 2e8 above ru + E rounded up = 100000000.00133239; the")

# 6. "13 against 12": the one-pass value is a last place above 12 and is rounded down.
rep(D, "and 13 against 12 for an integer x at τ = 0)", "and 13 against 12 for an integer x at τ = 0, where the\n  one-pass implied value is 12.000000000000002 and the integer bound that value rounded down)")

# 9. The scripts the decisions cite were kept.
rep(D, "rounding, every E′ against the one-pass E′ at the same bounds; scratch `R3-amend/dm_bound.py`;", "rounding, every E′ against the one-pass E′ at the same bounds;\n`evidence-prp01/amend-round3/dm_bound.py`;")
rep(D, "of D-U (`R3-amend/du_tests.py`, `du_fuzz.py`)", "of D-U (`evidence-prp01/amend-round3/du_tests.py`, `du_fuzz.py`)")
rep(D, "(scratch `mut/PropagationTests+Kills.swift`)", "(`evidence-prp01/mutation/PropagationTests+Kills.round1.swift.txt`)")
text[D] = text[D].rstrip("\n") + """

## The last wording pass (2026-12-17)

The points left at the pause of 2026-12-04, by `amendments/amend_prp01_round2_fix5.py`; text
only, no rule changes. D-M's τ term is written with max(τ, 0); the corners where E is +∞ name a
product with a factor that overflows (CR3-m2); D-M's j counts nonzero products; a missing bound
keeps every value, not any infinite one; PRP-01.5's 100000000.00133239 is the sum rounded up;
D-M's "13 against 12" says what the one-pass value is; the scripts are cited where they were
kept. No sentence of §8.2, a row or a decision said that a NaN bound is never reported (CR3-m1):
only the code's documentation did.
"""
note = ("The wording pass left at the pause of 2026-12-04 (amend_prp01_round2_fix5.py), taken when the owner asked for what is left of "
        "PRP-01 before CUT-12. Text only, no rule changes: max(τ, 0) in the bound of E′ over its one-pass value (PRP-01.4), the corners where E "
        "is +∞ name an overflowing product with a factor (§8.2), j counts nonzero products, a missing bound (not any infinite one) keeps every "
        "value (§8.2, PRP-01.8), 100000000.00133239 is ru + E rounded up (PRP-01.5). Values re-run on precheck-prp01/amended.py. Of the closing "
        "round the mutation run (61 of 191 mutants) stays not run: no row asks for it.")
if sys.argv[1:] == ["write"]:
    for p, s in text.items(): io.open(p, "w", encoding="utf-8").write(s)
    with io.open(J, "a", encoding="utf-8") as f:
        f.write(json.dumps({"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "text": note}, ensure_ascii=False) + "\n")
    print("written")
else:
    print("ok, nothing written")
