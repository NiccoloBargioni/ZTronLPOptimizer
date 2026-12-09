# Second fix of amend_prp01_round2.py, after the check of amend_prp01_round2_fix1.py (1 checker on
# Opus 5.5: 1 blocking, 4 minor; 2026-12-04). D-S's reason also breaks D-N's τ part: for τ < 0, E
# and E′ still gave each continuous entry τ·abs(a_ij), which assumes the column lies |τ| inside its
# bound; that holds at a bound as given, not at one that `tighten` or `setBounds` set (a hole from
# D-A on). D-T, taken here by the owner's principle: for τ < 0, S = u_i (S′ = u_i), a continuous
# column's room 0 in E as in D-S's crossing test. F1c re-pinned (2.0000000000122142), two tests
# of the hole added to PRP-01.5. The minor ones: the NaN-τ measure is ρ(bound); D-O's absolute term
# added last and the one-ulp claim for a finite E; the crossing clause's ρ(b) and what
# `.consistent` does not claim at τ < 0; F1a's implied bound at its largest admitted value. The
# decisions file gets D-T and the corrections of D-N, D-O, D-S and of the defect tests F1.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
D = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, the allowance: S = u_i for τ < 0 (D-T); the absolute term added last (D-O) ----------
rep("""  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, and
  S = u_i + Σ |a_ij| over the entries of continuous columns,
  E = τ·S + (3r + γ_i)·|τ|·S + (3r + γ_i)·Σ |a_ij·b_j| + (n_i + 3)·2⁻¹⁰⁷⁴,
  summed upward, infinite when a b_j is: the row's own tolerance, what the continuous
  columns may be outside their bounds, the rounding the rule allows on the row and on the
  columns, the rounding of the rule's own sums (γ_i, below r up to about 2·10⁴ entries),
  and the underflow of its products (the absolute term). The τ part is
  (1 + 3r + γ_i)·τ·S for τ ≥ 0 and (1 − 3r − γ_i)·τ·S for τ < 0, computed in that factor
  form (at τ = −∞ it is −∞, where τ·S + (3r + γ_i)·|τ|·S would be NaN): a negative τ admits
  less, and the factor 1 + 3r + γ_i would make it more negative still. The rule's products
  a_ij·x_j and its r·Σ can fall below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no
  relative term covers; the absolute term covers the row's n_i products, the slack's two
  and the entry's own. Where E is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than
  one ulp of it, and the upward rounding moves E to the next double up: at every τ, such
  an E or E′ is one ulp above its value without the term. An implied upper bound of column
""", """  γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, and
  S = u_i + Σ |a_ij| over the entries of continuous columns for τ ≥ 0, S = u_i for τ < 0,
  E = τ·S + (3r + γ_i)·|τ|·S + (3r + γ_i)·Σ |a_ij·b_j| + (n_i + 3)·2⁻¹⁰⁷⁴,
  summed upward with the absolute term added last, infinite when a b_j is: the row's own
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
""")

# ---- §8.2, outside the promise: the measure of a kept continuous point at a NaN τ ---------------
rep("""  no point at all, and the measure of a kept continuous point, within τ + r·|bound|, has
  no meaning).
""", """  no point at all, and the measure of a kept continuous point, within the room ρ(bound) of
  `propagate`'s crossing test, has no meaning).
""")

# ---- §8.2, propagate: the crossing clause's reason in ρ(b); what `.consistent` does not claim ----
rep("""  used as it stands: the incumbent rule admits a value up to τ + r·|b| outside a bound as
  given, and a bound that `tighten` set holds at every admitted point. The room is never
  negative because a negative τ only narrows the bounds as given: with the rule's own room,
  `x ≤ 1` on [0, 10] at τ = −0.5 was reported crossed once `tighten` set
  x ≤ 0.5000000000055518, although x = 0.5 is admitted. A row's
""", """  used as it stands: the incumbent rule admits a value up to ρ(b) outside a bound as given,
  and a bound that `tighten` or `setBounds` set holds at every admitted point the promise
  covers. The room is never negative because a negative τ only narrows the bounds as given
  (for the same reason E's τ part gives the continuous columns no part for τ < 0): with the
  rule's own room, `x ≤ 1` on [0, 10] at τ = −0.5 was reported crossed once `tighten` set
  x ≤ 0.5000000000055518, although x = 0.5 is admitted. So at τ < 0 the test can pass bounds
  that admit no point (given [0, 0.8] at τ = −0.5, where the rule asks 0.5 ≤ x ≤ 0.3), which
  `.consistent` does not claim. A row's
""")

# ---- PRP-01.4: S′ = u_i for τ < 0 (D-T); the absolute term added last (D-O) ----------------------
rep("with S′ = u_i + Σ abs(a_ij) over the row's other stored entries of continuous columns, summed upward, infinite when a b_j is (the τ part is",
    "with S′ = u_i + Σ abs(a_ij) over the row's other stored entries of continuous columns for τ ≥ 0 and S′ = u_i for τ < 0 (a continuous column's room is then 0, as in the crossing test of PRP-01.5: a bound that `tighten` or `setBounds` set holds at every admitted point the promise covers, which may lie on it; at a bound as given, a room τ + r·abs(b) above 0 is at most r·abs(b), in the magnitude term), summed upward with the absolute term added last, infinite when a b_j is (the τ part is")
rep("(where E′ is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, and the upward rounding moves E′ to the next double up, at every τ)",
    "(where E′ is finite and above about 2⁻¹⁰⁰⁰ in magnitude the term, added last, is less than one ulp of it, and the upward rounding moves E′ to the next double up, at every τ)")

# ---- PRP-01.4 tests: F1a at its largest admitted value; F1c re-pinned under D-T -----------------
rep("is at least 0.5 (x = 0.5 is admitted; with the factor 1 + 3r + γ_i on the negative τ it is below), and a `tighten` of `x + y ≤ 2.5` with x and y continuous in [0, 10] leaves both upper bounds at least 1.5000000000044411, at 1.5000000000133245 to 1e-15 (the point (1.5000000000044411, 0.5) is admitted; with that factor they are 1.5000000000000002);",
    "is at least 0.5000000000011102, at 0.5000000000055518 to 1e-15 (0.5000000000011102 is the largest admitted x; with the factor 1 + 3r + γ_i on the negative τ the bound is below 0.5), and a `tighten` of `x + y ≤ 2.5` with x and y continuous in [0, 10] leaves both upper bounds at least 1.5000000000044411, at 2.0000000000122142 to 1e-15 (the point (1.5000000000044411, 0.5) is admitted, with the largest x; the other column's room is 0, its lower bound 0 one that `tighten` could have set; with τ·abs(a_ij) for it they are 1.5000000000133245, and with that factor 1.5000000000000002);")

# ---- PRP-01.5 tests: the hole of D-T, through the row test and through an implied bound ---------
rep("with x in [0, 1.0000000000111034e-07] to 1e-22 and a `work` of 2 (x = 1e-7 is admitted);",
    "with x in [0, 1.0000000000111034e-07] to 1e-22 and a `work` of 2 (x = 1e-7 is admitted); at −1e-7 the rows `x ≤ 3` and `x ≥ 3 − 2e-7` with x continuous in [0, 10] are `.consistent` in both orders, with x in [2.9999998999866757, 2.999999900013324] to 1e-15 and a `work` of 7 (x = 2.9999999 is admitted; with τ·abs(a_ij) for a continuous entry in E the second row's test narrows by 1e-7 once more the bound the first one's `tighten` set, `.infeasible(row: 1)` at a `work` of 3), and at −0.5 the rows `x ≤ 3` and `−x + y ≤ 0` with x and y continuous in [0, 10] are `.consistent` in both orders, with y ≤ 2.000000000043304 to 1e-15 (the point (2.5, 2) is admitted; with that term y ≤ 1.5000000000444138, and the first build gives 1.500000000024428);")

spec = src

# ---- The decisions file: D-N, D-O and D-S corrected, D-T, the defect tests F1 -------------------
src = io.open(D, encoding="utf-8").read()
rep("""magnitude term), which (1 − 3r − γ_i)·τ·S covers with the spare that the rule's own rounding
of τ·u_i and of each c_j needs.
""", """magnitude term), which (1 − 3r − γ_i)·τ·S covers with the spare that the rule's own rounding
of τ·u_i and of each c_j needs. (Corrected by D-T: c_j ≤ 0 narrows a bound as given only; for
τ < 0, S = u_i.)
""")
rep("""two and the entry's own. It does not vanish in the rounding (corrected after the check of the
amendment): where E is above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, and
the upward rounding moves every such E and E′ to the next double up, at every τ. 11 of the 106
""", """two and the entry's own. It does not vanish in the rounding (corrected after the check of the
amendment): it is added last, after the other parts are summed upward, and where E is finite and
above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, so the upward rounding
moves every such E and E′ to the next double up, at every τ. 11 of the 106
""")
rep("""room belongs to the bounds as given; a bound that `tighten` set holds at every admitted point,
and a negative τ only narrows the bounds as given. Each bound's room is now ρ(b) = τ + r·abs(b)
""", """room belongs to the bounds as given; a bound that `tighten` set holds at every admitted point,
and a negative τ only narrows the bounds as given (the same reason takes the continuous columns
out of E's τ part at τ < 0, D-T; D-S alone left them there). Each bound's room is now
ρ(b) = τ + r·abs(b)
""")
rep("""F1's admitted points.

Row PRP-01.2's test""", """F1's admitted points.

**D-T. At τ < 0 a continuous column has no room in E either** (taken with the second fix of the
amendment, `amendments/amend_prp01_round2_fix2.py`, by the owner's principle; to be reported to
the owner with D-M to D-S). The check of the first fix found that D-S's reason also breaks D-N's
τ part, a hole there since D-A: for τ < 0, E and E′ still gave each continuous entry τ·abs(a_ij),
which assumes that the column lies |τ| inside its bound. That holds at a bound as given, not at
one that `tighten` or `setBounds` set, at which an admitted point may lie. On the prototype with
D-N to D-S (Swift rounding, running sums): at τ = −1e-7 the rows `x ≤ 3` and `x ≥ 3 − 2e-7`, x
continuous in [0, 10], admit x = 2.9999999, but each row's test narrows by 1e-7 once more the
bound the other's `tighten` set (x ≤ 2.999999900013324): `.infeasible(row: 1)` at work 3 in both
orders, as on the first build; at τ = −0.5, `x ≤ 3` and `−x + y ≤ 0` admit (2.5, 2), but y gets
y ≤ 1.5000000000444138 (the first build 1.500000000024428). Now, for τ < 0, S = u_i and S′ = u_i:
the τ part is (1 − 3r − γ_i)·τ·u_i, the row's own tolerance only. A continuous column's room is
max(0, τ + r·abs(b)), as in D-S's test, and where it is above 0 (a bound as given, |τ| below
r·abs(b)) it is at most r·abs(b), which D-N's derivation already puts in the magnitude term. For
τ ≥ 0 nothing changes. It only weakens, by τ·abs(a_ij) per continuous entry at a bound as given
(`x + y ≤ 2.5` at τ = −0.5: x ≤ 2.0000000000122142 instead of 1.5000000000133245, the largest
admitted x being 1.5000000000044411), and refuses nothing; at τ = −∞ the τ part stays −∞. The
checker's other reading, which keeps the share (3r + γ_i)·|τ|·Σ abs(a_ij) over the continuous
entries, is not taken: that share covers no room any more, and at τ = −∞ it makes E NaN. The
alternative, τ·abs(a_ij) kept for a bound as given, needs the provenance flag per bound that D-S
did not take. Measured on the prototype with D-N to D-S and this E (a scratch patch of
`amended.py`, which is unchanged): F1's `x ≤ 1` and `x ≤ 2e-7` keep their bounds and work (their
E′ has no other continuous entry; E over the whole row moves, −0.999999999993338 →
−0.499999999996669 at τ = −0.5, −1.9999999999866758e-07 → −9.999999999933379e-08 at τ = −1e-7);
the two instances above `.consistent` in both orders, x in [2.9999998999866757,
2.999999900013324] at work 7, and y ≤ 2.000000000043304 (the largest admitted y is
2.000000000015543); τ ≥ 0 bit for bit on 300 problems; a fuzz of the promise at τ < 0, with
caller's bounds and both orders of the rows, 2,500 problems with 0 violations (D-N to D-S: 18 in
300), and 3,000 with |τ| below r·abs(b) with 0 violations.

Row PRP-01.2's test""")
rep("""  admitted point: `x + y ≤ 2.5` at τ = −0.5, x and y continuous in [0, 10], both upper bounds at
  least 1.5000000000044411 (the first build gives 1.5000000000000002; green on D-N alone). Points
  are compared with the bounds directly, or with the room max(0, τ + r·abs(b)).
""", """  admitted point: `x + y ≤ 2.5` at τ = −0.5, x and y continuous in [0, 10], both upper bounds at
  least 1.5000000000044411, at 2.0000000000122142 (D-T; the first build gives 1.5000000000000002,
  D-N alone 1.5000000000133245); the implied upper bound of `x ≤ 1` at τ = −0.5 at least
  0.5000000000011102 (the largest admitted x), at 0.5000000000055518. Points are compared with
  the bounds directly, or with the room max(0, τ + r·abs(b)).
- F1e (D-T): τ = −1e-7, rows `x ≤ 3` and `x ≥ 3 − 2e-7`, x continuous in [0, 10]: `.consistent`
  in both orders (x = 2.9999999 admitted), x in [2.9999998999866757, 2.999999900013324], work 7
  (the first build: `.infeasible(row: 1)` at work 3); τ = −0.5, rows `x ≤ 3` and `−x + y ≤ 0`, x
  and y continuous in [0, 10]: `.consistent` in both orders, y ≤ 2.000000000043304 ((2.5, 2)
  admitted; the first build gives 1.500000000024428).
""")
io.open(P, "w", encoding="utf-8").write(spec)
io.open(D, "w", encoding="utf-8").write(src)

line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Second fix of the amendment after the first build (1 checker on Opus 5.5: 1 blocking, 4 minor; all taken). D-T (taken here, by the owner's principle; to be reported with D-M to D-S): for τ < 0, S = u_i in E and S′ = u_i in E′, the continuous columns out of the τ part (their room 0, as in D-S's crossing test): τ·abs(a_ij) assumed each continuous column |τ| inside its bound, which holds at a bound as given and not at one tighten or setBounds set (a hole since D-A; prototype with D-N to D-S: x ≤ 3 and x ≥ 3 − 2e-7 at τ = −1e-7 .infeasible(row: 1) at work 3 in both orders although x = 2.9999999 is admitted; x ≤ 3, −x + y ≤ 0 at τ = −0.5 gave y ≤ 1.5000000000444138 although (2.5, 2) is admitted). With D-T: .consistent, x in [2.9999998999866757, 2.999999900013324], work 7; y ≤ 2.000000000043304; τ ≥ 0 bit for bit (300 of 300); fuzz at τ < 0: 0 violations in 2,500 + 3,000 problems (D-N to D-S: 18 in 300). §8.2: S per sign of τ and D-T's reason; D-O's term added last and its one-ulp claim for a finite E; the NaN-τ measure is ρ(bound); the crossing reason in ρ(b), tighten or setBounds, and at τ < 0 the test may pass bounds that admit no point, which .consistent does not claim. PRP-01.4: S′ per sign of τ, D-O's wording; tests F1a's implied upper ≥ 0.5000000000011102 at 0.5000000000055518, F1c re-pinned at 2.0000000000122142 (≥ 1.5000000000044411; D-N alone 1.5000000000133245, first build 1.5000000000000002). PRP-01.5: the two D-T instances added. Decisions file: D-N, D-O, D-S corrected, D-T added, defect tests F1 and F1e. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
