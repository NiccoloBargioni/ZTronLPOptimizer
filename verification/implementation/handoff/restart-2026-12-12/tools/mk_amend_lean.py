import json, pathlib
spec = pathlib.Path("SPECIFICATION-v0.2.md").read_text()
lines = spec.split("\n")
# §6.5 step 2: the sentence that argues the relaxation (lines 1450-1453, 1-based)
old1 = "\n".join(lines[1449:1453])
assert old1.startswith("   The cut is relaxed by δ, not refused for it: a feasible integer point has its own"), old1
assert old1.rstrip().endswith("such point, whatever the size of δ."), old1
new1 = """   The cut is relaxed by δ, not refused for it: at a feasible integer point the row reads
   k + P − N = f₀ + η, with k an integer, P and N the nonnegative parts that the cut
   weighs by 1/f₀ and 1/(1 − f₀), and |η| ≤ δ; whichever side of 0 the integer k lies on,
   Σ γ_j·t_j ≥ 1 − δ/min(f₀, 1 − f₀) follows, at every such point and whatever the size
   of δ (`verification/lean/GomoryWholeRow.lean`, W4 and W5). (The first wording argued
   through "the point's own fraction, within δ of f₀". That premise is false where the
   exact right-hand side and the computed one lie on either side of an integer: 1.99 and
   2.01 are 0.02 apart and their fractions 0.98 apart, `W8_note_fraction_can_wrap`. The
   conclusion never needed it.)"""
old2 = "Each γ_j is computed on the entry's value and then raised\n   by e′_j / min(f₀, 1 − f₀), with e′_j = |low_j| + error_j."
assert spec.count(old2) == 1, spec.count(old2)
new2 = old2 + """ Every operation of this
   rounds toward the weaker cut, on the one f₀ the right-hand side is taken from: γ, e′_j
   and the quotient upward, min(f₀, 1 − f₀) downward, the right-hand side downward (W6c
   asks for a coefficient at least the exact γ of the computed entry plus the exact
   e′_j / min(f₀, 1 − f₀))."""
old3 = "is violated by 7.9e-8 and 2.0e-5 to 1e-2 relative"
assert spec.count(old3) == 1
new3 = "is violated by 7.9e-8 and 2.03e-5 to 1e-2 relative (exactly 1/12582913 and 1/49153: `verification/lean/CutAccounting.lean`, S3; the row first said 2.0e-5, which is 1.7% off and was refuted there)"
note = ("The Lean round before CUT-05.7 (owner 2026-12-12: 'Resume work on CUTs … Any mathematical claim gets a LEAN proof in exact arithmetic; every finding gets a red test …; critical and high severity findings are fixed (maximum 2 cycles of fixes each on an Opus 5.5 subagent, max effort)'). Two Opus 5.5 · high agents, core Lean 4.36, no Mathlib, both files compiled again by the session (exit 0; only propext, Classical.choice, Quot.sound): verification/lean/GomoryWholeRow.lean (36 theorems, W1 to W11: the row identity for any multiplier, the shift, the exact elimination and its computed quotient, the disjunction with an error, the cut of a whole row relaxed by δ, γ Lipschitz and nonnegative, the cut as computed, the error of β, integrality, no line above a V, the code's shape with dropped terms; 194,557 tokens, 12.7 minutes) and verification/lean/CutAccounting.lean (93 theorems, A1 to A5: the (high, low, error) accounting of a dot product and of β, the bounds of a logical, small terms dropped or raised with their exact costs, the cleaning of §6.7, the numbers of the Defect, Healthy and gap scenarios of proto2.py; 185,170 tokens, 12.9 minutes). Refuted: row CUT-05.16's '2.0e-5 to 1e-2 relative' at K = 2^40 (exactly 1/49153 = 2.0345e-5; S3_gap_K40_refuted): the row now says 2.03e-5. A false premise in §6.5 step 2 (the point's own fraction within δ of f₀: W8_note_fraction_can_wrap), the conclusion true by W4/W5: the sentence is rewritten. Stated in §6.5 step 3 now: the rounding directions W6c needs. Noted, not changed: the tie rule is 'raise' in §6.5 and 'drop' in §6.7 (both valid, A3/A4; rows CUT-05.13 and CUT-05.14 build them so); '5e5' of §6.7 is exact only in rationals (the guard of 1e6 stays); δ's sum runs over the logicals too (an eliminated row's logical carries ε); the elimination's own update rounds and row CUT-05.10 already accounts for it. Amendment: handoff/amendments/amend_cut05_lean_round.json.")
json.dump({"step": "CUT-05.7", "replace": [{"old": old1, "new": new1}, {"old": old2, "new": new2}, {"old": old3, "new": new3}], "note": note},
          open("verification/implementation/handoff/amendments/amend_cut05_lean_round.json", "w"), ensure_ascii=False, indent=1)
print("written")
